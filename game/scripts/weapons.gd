class_name Weapons
extends Node3D
## The two regular guns have infinite reserve ammo. Slot four is a finite pickup, slot three the knife.

signal ammo_changed(weapon_name: String, mag: int, mag_size: int, reloading: bool)

const VIEW_SHADER := preload("res://scripts/viewmodel.gdshader")
const FLASH_SHADER := preload("res://scripts/flash.gdshader")
const Rig := preload("res://scripts/reload_rig.gd")
const Poses := preload("res://scripts/inspect_rig.gd")
const Special := preload("res://scripts/raid_weapon.gd")
const KNIFE_SLOT := 2
const SPECIAL_SLOT := 3
const KNIFE_SLASH := 55.0    # damage of a slash
const KNIFE_THRUST := 110.0  # and of the thrust (under GIB_DAMAGE)
const KNIFE_RANGE := 2.5     # m from the eye
const BLEND := 0.12          # s: the gun catches up with its usual pose after a reload interrupts an inspection
var special: Special

## "reload" of the shotgun is for one hand, on the scooter; with both hands it is loaded by the cartridge (Rig).
const DEFS := [
	{
		"id": "shotgun", "title": "Дробовик", "pellets": 10, "spread_deg": 5.0, "damage": 34.0,
		"knockback": 1.9, "interval": 0.82, "mag": 6, "reload": 1.45, "range": 70.0, "auto": false,
		"offset": Vector3(0.16, -0.2, -0.5), "recoil": 0.085, "kick": 0.11, "sound": "shotgun_shot",
	},
	{
		"id": "ak74", "title": "АК-74", "pellets": 1, "spread_deg": 1.1, "damage": 34.0,
		"interval": 0.095, "mag": 30, "reload": Rig.AK_TIME, "range": 160.0, "auto": true,
		"offset": Vector3(0.15, -0.19, -0.46), "recoil": 0.018, "kick": 0.035, "sound": "ak_shot",
	},
	{
		"id": "knife_m9", "title": "Нож M9", "melee": true, "mag": 0, "reload": 0.0, "auto": true,
		"offset": Poses.KNIFE_REST[0],
	},
]

var player: Player
var current := 0
var mags: Array[int] = []
var models: Array[Node3D] = []
var _parts: Array[Dictionary] = []   # per weapon: pump, magazine nodes and their rest positions, knife nodes
var _cooldown := 0.0
var _reload_t := -1.0
var _switch_t := 0.0
var _holstered := false
var _kick := 0.0
var _sway := Vector3.ZERO
var _drift := Vector3.ZERO   # sway and walking bob, set in the physics step
var _sun := 1.0              # the sun on the gun (view_sun of the viewmodel shaders)
var _sun_goal := 1.0
var _spread_bloom := 0.0
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _flash_t := 0.0
var _pump_t := -1.0
var _first_shot_seen := {}   # weapon id -> true once its first shot was logged this scene
## Riding the scooter: the left hand is on the handlebar. Shotgun only, no blast jumps, reloading takes twice as
## long (no animation for a one-handed reload yet).
var one_handed := false
var _rigs: Array[Rig] = []   # per weapon: the left hand and what it carries
var _reload_mag := 0         # rounds in the gun when the reload began
var _shells_in := 0          # cartridges put in during this reload
var _shells_end := -1.0      # reload time at which the loading ends and the hand goes back
var _shells_w := 0.0         # how far the gun was turned at that moment
var _shells_left := false    # the drawn hand has begun its way back
var _shells_stop := false    # a shot interrupts the loading
var _fire_queued := false    # and is fired as soon as the hand is back
var _reload_queued := false  # R during the pump stroke: reload right after it
var _reload_sounds := 0      # sounds of the AK reload already played
var _endless := false        # the developer's endless ammo, as last seen
# inspection (T): its time, the next sound of it, and the pose it leaves when a reload interrupts it
var _inspect_t := -1.0
var _inspect_ev := 0
var _inspect_out := 0.0
var _pose_prev := Transform3D.IDENTITY
var _hand_prev := Transform3D.IDENTITY
var _pose_idx := -1
var _idle_t := 0.0
var _elbows_in := 0.0  # how far an inspection has the elbows drawn in (0 at rest)
var _sleeve_k := 0.0   # how far the right arm of a gun is aimed at the elbow (0 at rest, 1 in use)
# knife: the swing under way (-1 none), its kind (0 slash right to left, 1 left to right, 2 thrust), whether it has hit
var _swing_t := -1.0
var _swing_kind := 0
var _swing_hit := false
var _knife_n := 0            # swings in the chain; a pause of 0.9 s starts it over
var _knife_idle := 0.0       # s since the last swing ended
var swing_count := 0         # knife swings started (for tests)
# T again during the knife's inspection, or within AGAIN s after it, spins the knife
const AGAIN := 1.0
var _spinning := false       # the show under way is the spin
var _since_show := INF       # s since the last show of the knife ended by itself
var _draw_t := INF           # s since the knife was drawn: the draw is seen longer than it holds the hand
var _knife_mode := -1        # what the knife was last seen doing, and the pose to come from when that changes
var _knife_shown: Array = []
var _knife_from: Array = []
var _knife_ease := 1.0

## Sounds a shot can trigger (incl. hits and kills): loaded in _ready, never on the first shot.
const SHOT_SOUNDS := [
	"shotgun_shot", "ak_shot", "shotgun_pump", "shotgun_reload", "shell_insert", "ak_mag_out", "ak_mag_in", "weapon_switch",
	"dry_fire", "jump", "head_pop", "limb_rip", "knife_stab", "knife_draw", "knife_flip",
]
const SHOT_SOUND_VARIANTS := {"hit_flesh": 3, "gore_splat": 3, "granny_scream": 4, "granny_death": 2, "knife_swing": 3, "knife_hit": 3, "knife_wall": 2}


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("view_sun", _sun)   # it outlives the scene: a death in a cellar left 0
	for s in SHOT_SOUNDS:
		Audio.get_stream(s)
	for s in SHOT_SOUND_VARIANTS:
		for i in int(SHOT_SOUND_VARIANTS[s]):
			Audio.get_stream("%s_%d" % [s, i + 1])
	for d in DEFS:
		mags.append(int(d["mag"]))
		var m := Models.instance(String(d["id"]))
		add_child(m)
		_prepare_viewmodel(m)
		m.scale = Vector3.ONE * 0.8
		m.position = d["offset"]
		m.visible = false
		models.append(m)
		var info := {}
		var pump := Models.find_prefix(m, "Pump")
		var mag := Models.find_prefix(m, "Magazine")
		if pump:
			info["pump"] = pump
			info["pump_rest"] = pump.position
		if mag:
			info["mag"] = mag
			info["mag_rest"] = mag.position
		if bool(d.get("melee", false)):
			var hand := Models.find_prefix(m, "Hand_R")
			var open := -1
			if hand is MeshInstance3D:
				open = (hand as MeshInstance3D).find_blend_shape_by_name("Open")
			info["hand"] = hand
			info["knife"] = Models.find_prefix(m, "Knife")
			info["open"] = open
		var muzzle := Models.find_prefix(m, "Muzzle")
		if muzzle == null:
			muzzle = Node3D.new()
			muzzle.position = Vector3(0, 0.06, -0.75)
			m.add_child(muzzle)
		info["muzzle"] = muzzle
		# the right arm, when the model has one (guns and the knife): the elbow at rest is where the sleeve's own axis
		# points from the wrist, as Rig._init does for the left arm; the arm is aimed at it (_aim_sleeve, _animate_knife)
		var sr := Models.find_prefix(m, "Sleeve_R")
		if sr:
			var knife := bool(d.get("melee", false))
			var rest_m := Transform3D((Poses.knife_rest().basis if knife else Basis.IDENTITY).scaled(Vector3.ONE * Poses.SCALE), d["offset"])
			var wrist := rest_m * sr.transform.origin
			info["sleeve_r"] = sr
			info["sleeve_rest"] = sr.transform
			info["wrist_rest"] = wrist
			# the arm is as long as its mesh, so the cut end of the sleeve sits at the elbow, out of the frame
			var arm_len: float = (sr as MeshInstance3D).get_aabb().end.z if sr is MeshInstance3D else Rig.FOREARM
			info["elbow_rest"] = Poses.ELBOW if knife else wrist + (rest_m.basis.orthonormalized() * sr.transform.basis.z).normalized() * arm_len * Poses.SCALE
		_parts.append(info)
		_rigs.append(Rig.new(m))
		info["elbow_l"] = _rigs[-1]._elbow
	models[current].visible = true

	_flash = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.45, 0.45)
	var fm := ShaderMaterial.new()
	fm.shader = FLASH_SHADER
	qm.material = fm
	_flash.mesh = qm
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.75, 0.4)
	_flash_light.omni_range = 9.0
	_flash_light.light_energy = 0.0
	add_child(_flash_light)
	_emit_ammo()


## Replace imported materials with the always-on-top viewmodel shader, keep colours.
func _prepare_viewmodel(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh:
			for i in mi.mesh.get_surface_count():
				var src: Material = mi.get_active_material(i)
				var sm := ShaderMaterial.new()
				sm.shader = VIEW_SHADER
				if src is BaseMaterial3D:
					var b := src as BaseMaterial3D
					sm.set_shader_parameter("albedo", b.albedo_color)
					sm.set_shader_parameter("roughness", b.roughness)
					sm.set_shader_parameter("metallic", b.metallic)
					if b.emission_enabled:
						sm.set_shader_parameter("emission", b.emission)
						sm.set_shader_parameter("emission_energy", b.emission_energy_multiplier)
				mi.set_surface_override_material(i, sm)
	for c in n.get_children():
		_prepare_viewmodel(c)


func def() -> Dictionary:
	if current == SPECIAL_SLOT:
		return Special.DEFS[special.held]
	return DEFS[current]


func _cancel_animation() -> void:
	if current == SPECIAL_SLOT:
		special.stop()
	_cancel_inspect(false)
	_since_show = INF
	_draw_t = INF
	_swing_t = -1.0
	_knife_n = 0
	_reload_t = -1.0
	_pump_t = -1.0
	_fire_queued = false
	_reload_queued = false
	_reset_parts()


func set_holstered(value: bool) -> void:
	_holstered = value
	visible = not value
	if value:
		_cancel_animation()
		_emit_ammo()
	else:
		_switch_t = 0.18
		_draw_t = 0.0


func switch_to(i: int) -> void:
	if i < 0 or i >= models.size() or _holstered or i == current or _switch_t > 0.0 or (one_handed and i != 0):
		return
	_cancel_animation()
	models[current].visible = false
	current = i
	models[current].visible = true
	_switch_t = 0.3
	_draw_t = 0.0
	_cooldown = maxf(_cooldown, 0.25)
	Audio.play("knife_draw" if i == KNIFE_SLOT else "weapon_switch", -6.0)
	_emit_ammo()


func equip_special(item: int) -> void:
	_cancel_animation()
	models[current].hide()
	if not special:
		special = Special.new()
		add_child(special)
		models.append(special)
		mags.append(0)
		_parts.append({})
	current = SPECIAL_SLOT
	special.equip(item)
	special.show()
	_switch_t = 0.3
	_cooldown = 0.25
	Audio.play("weapon_switch", -4)
	_emit_ammo()


## The left hand goes to the handlebar (on) or back to the pump (off); the shotgun comes out if the AK was in hand.
func set_one_handed(on: bool) -> void:
	one_handed = on
	if on:
		_cancel_inspect(false)
	if on and current != 0:
		_cancel_animation()
		models[current].visible = false
		current = 0
		models[current].visible = true
		_switch_t = 0.25
		_emit_ammo()
	_rigs[0].show_hand(not on)
	if current == 0 and _reload_t >= 0.0:   # the other way of loading: start over with what is in the gun
		_cancel_animation()
		_emit_ammo()


func _reload_time() -> float:
	return float(def()["reload"]) * (2.0 if one_handed else 1.0)


func _by_shell() -> bool:
	return current == 0 and not one_handed and _rigs[0].ready()


func reload() -> void:
	if current == KNIFE_SLOT or current == SPECIAL_SLOT:
		return
	var d := def()
	if _holstered or _reload_t >= 0.0 or mags[current] >= int(d["mag"]):
		return
	if _pump_t >= 0.0:
		_reload_queued = true
		return
	_cancel_inspect(true)   # a reload of a half-empty gun ends the inspection; a full one does not
	_reload_queued = false
	_fire_queued = false
	_reload_t = 0.0
	_reload_mag = mags[current]
	_reload_sounds = 0
	_shells_in = 0
	_shells_end = -1.0
	_shells_left = false
	_shells_stop = false
	if current == 0 and not _by_shell():
		Audio.play("shotgun_reload", -2.0, 0.0)
	_emit_ammo()


## Endless ammo (developer mode): everything is full while it is on, a reload under way (or asked for) ends at once.
func _update_endless() -> void:
	var on: bool = Game.cheat(&"endless_ammo")
	if on:
		if _reload_t >= 0.0:
			_cancel_animation()
		_reload_queued = false
		for i in DEFS.size():
			mags[i] = int(DEFS[i]["mag"])
		if special:
			special.fill()
	if on != _endless:
		_endless = on
		_emit_ammo()


## Shotgun: every cartridge counts as soon as it is in the tube. A shot ends the loading early.
func _load_shells(clicked: bool) -> void:
	var full := int(DEFS[0]["mag"])
	if clicked and mags[0] > 0:
		_shells_stop = true
		_fire_queued = true
	if _shells_end < 0.0:
		var cycle := (_reload_t - Rig.SHELL_IN) / Rig.SHELL_CYCLE
		if cycle >= _shells_in + Rig.SHELL_SEATED and mags[0] < full:
			_shells_in += 1
			mags[0] += 1
			Audio.play("shell_insert", -4.0, 0.04)
			_emit_ammo()
		var done := mags[0] >= full or _shells_stop
		var part := cycle - floorf(cycle)
		if done and (cycle < 0.0 or part >= Rig.SHELL_FREE or part < Rig.SHELL_AIM):
			_shells_end = _reload_t
			_shells_w = smoothstep(0.0, Rig.SHELL_IN, _reload_t)
	elif _reload_t >= _shells_end + Rig.SHELL_OUT * (0.7 if _shells_stop else 1.0):
		_reload_t = -1.0
		_reset_parts()
		if _reload_mag == 0:   # nothing in the chamber: work the pump
			_pump_t = 0.14
			_cooldown = maxf(_cooldown, 0.44)
		_emit_ammo()


## Game logic (timers, shooting, ray queries, world changes) runs in the physics step,
## after Player (parent) has moved and updated the camera.
func _physics_process(delta: float) -> void:
	_update_sun(delta)
	_update_endless()
	_cooldown -= delta
	_switch_t = maxf(_switch_t - delta, 0.0)
	_spread_bloom = maxf(_spread_bloom - delta * 3.0, 0.0)
	var d := def()

	var may_shoot := player != null and player.controls_enabled and not player.duel and player.mount == null and not _holstered
	if not may_shoot:
		_cancel_inspect(false)
		_swing_t = -1.0
	_inspect_step(delta)
	if _reload_queued and _pump_t < 0.0:
		reload()
	if _reload_t >= 0.0:
		_reload_t += delta
		if current == 1:
			for i in 2:
				if _reload_sounds == i and _reload_t >= [Rig.AK_UNLOCK, Rig.AK_SEATED - 0.05][i]:
					_reload_sounds += 1
					Audio.play(["ak_mag_out", "ak_mag_in"][i], -3.0, 0.02)
		if _by_shell():
			_load_shells(may_shoot and Input.is_action_just_pressed("fire"))
		elif _reload_t >= _reload_time():
			_reload_t = -1.0
			mags[current] = int(d["mag"])
			_reset_parts()
			_emit_ammo()

	var ready_to_fire := may_shoot and _reload_t < 0.0 and _switch_t <= 0.0
	if current == SPECIAL_SLOT:
		if special.trigger(delta, ready_to_fire and _cooldown <= 0.0):
			_emit_ammo()
		return
	if current == KNIFE_SLOT:
		_knife_step(delta, may_shoot)
		return
	if ready_to_fire:
		var clicked: bool = Input.is_action_just_pressed("fire") or _fire_queued
		var want: bool = clicked or (bool(d["auto"]) and Input.is_action_pressed("fire"))
		if want and _cooldown <= 0.0:
			_fire_queued = false
			if mags[current] > 0:
				_fire()
			else:
				_cooldown = 0.3
				Audio.play("dry_fire", -6.0)
				reload()


## The sun on the gun: off in the shade of a building and in a cellar, with a soft change. Trees do not count.
func _update_sun(delta: float) -> void:
	if Engine.get_physics_frames() % 6 == 0 and player:
		var sun := Game.main.get_node_or_null("Sun") as DirectionalLight3D if is_instance_valid(Game.main) else null
		var map := Game.map as MapBuilder
		if map and map.in_cellar(player.global_position):
			_sun_goal = 0.0
		elif sun:
			var from := player.eye_position()
			var q := PhysicsRayQueryParameters3D.create(from, from + sun.global_basis.z * 150.0, Game.LAYER_NAV)
			var akadem := map as AkademMap
			if akadem and akadem.world and akadem.world.boundary_body:
				q.exclude = [akadem.world.boundary_body.get_rid()]   # the invisible wall gives no shade
			_sun_goal = 1.0 if get_world_3d().direct_space_state.intersect_ray(q).is_empty() else 0.0
	if _sun != _sun_goal:
		_sun = move_toward(_sun, _sun_goal, delta * 2.5)
		RenderingServer.global_shader_parameter_set("view_sun", _sun)


func _process(delta: float) -> void:
	# flash: expiry is checked before subtracting, so a shot made in the physics step
	# is always drawn for at least one frame, even at very low FPS
	if _flash.visible:
		if _flash_t <= 0.0:
			_flash.visible = false
			_flash_light.light_energy = 0.0
		else:
			_flash_t -= delta
	_animate(delta)


## Hang diagnostics (debug builds only, not a profiler): each weapon's first shot per scene logs
## its stage boundaries. begin / post_emit_ammo / frame_post_draw always; pre_rays / post_rays
## only with --verbose, because printing is noticeable when stdout is redirected.
func _first_shot_begin(id: String) -> bool:
	if not OS.is_debug_build() or _first_shot_seen.has(id):
		return false
	_first_shot_seen[id] = true
	_first_shot_log("begin", id)
	return true


func _first_shot_log(stage: String, id: String, extra := "") -> void:
	print("FIRST_SHOT %s id=%s t=%d%s" % [stage, id, Time.get_ticks_msec(), extra])


func draw_reaction_shotgun() -> void:
	set_holstered(false)
	_switch_t = 0.0
	switch_to(0)
	_switch_t = 0.22
	if mags[0] == 0:
		mags[0] = 1
		Audio.play("shotgun_reload", -5.0)


## Aimed by the mission after a close grab. Reuse the normal weapon animation,
## report and ammunition without triggering movement from a downward shot.
func fire_reaction_shot(g: Granny, point: Vector3) -> void:
	_cancel_inspect(false)
	var muzzle := _shot_effects(def())
	var dir := player.camera.global_position.direction_to(point)
	Effects.tracer(muzzle, point)
	g.take_hit("Torso", Granny.GIB_DAMAGE, dir, point)
	g.knockback(dir, 12.0)
	_emit_ammo()


func _shot_effects(d: Dictionary) -> Vector3:
	_cooldown = float(d["interval"])
	if not Game.cheat(&"endless_ammo"):
		mags[current] -= 1
	_kick = float(d["kick"])
	player.add_recoil(float(d["recoil"]) * randf_range(0.8, 1.2))
	player.add_trauma(0.18 if d["id"] == "shotgun" else 0.05)
	Audio.play(String(d["sound"]), -1.0 if d["id"] == "shotgun" else -4.0, 0.05)
	if d["id"] == "shotgun":
		_pump_t = 0.0
	if Game.director and Game.director.has_method("on_player_fired"):
		Game.director.on_player_fired()

	var muzzle: Node3D = _parts[current]["muzzle"]
	_flash.global_position = muzzle.global_position
	_flash.global_basis = player.camera.global_basis
	_flash.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	_flash.scale = Vector3.ONE * (1.6 if d["id"] == "shotgun" else 1.0)
	_flash.visible = true
	_flash_light.global_position = muzzle.global_position
	_flash_light.light_energy = 4.0
	_flash_t = 0.05
	return muzzle.global_position


func _fire() -> void:
	var d := def()
	var wid := String(d["id"])
	var trace := _first_shot_begin(wid)
	if _inspect_t >= 0.0 or _inspect_out > 0.0:   # the shot comes out of the usual pose, the flash at the muzzle
		_cancel_inspect(false)
		_inspect_out = 0.0
		_animate(0.0)
	var muzzle := _shot_effects(d)
	if trace and OS.is_stdout_verbose():
		_first_shot_log("pre_rays", wid)

	var cam := player.camera
	var from := cam.global_position
	var space := get_world_3d().direct_space_state
	var spread := deg_to_rad(float(d["spread_deg"]) + _spread_bloom) * (1.0 + player.drunk * 0.8)
	var hits := {}
	var pushes := {}   # granny id -> [granny, pellet count, summed direction]
	var aim_dir := -cam.global_basis.z
	var off := player.drunk_aim()   # drunk: the shot goes off the sight
	if off != Vector2.ZERO:
		aim_dir = aim_dir.rotated(cam.global_basis.y, off.x).rotated(cam.global_basis.x, off.y)
	var map := Game.map as MapBuilder
	for i in int(d["pellets"]):
		var dir := aim_dir
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		dir = dir.rotated(cam.global_basis.x, sin(a) * r).rotated(cam.global_basis.y, cos(a) * r)
		var to := from + dir * float(d["range"])
		var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_HITBOX)
		q.collide_with_areas = true
		q.exclude = [player.get_rid()]
		var res := space.intersect_ray(q)
		var end := to
		if res:
			end = res.position
			var col: Object = res.collider
			if col is Area3D and col.has_meta("granny"):
				var g = col.get_meta("granny")
				if is_instance_valid(g):
					var part := String(col.get_meta("part"))
					var key := "%d_%s" % [g.get_instance_id(), part]
					hits[key] = hits.get(key, [g, part, 0.0, dir, res.position])
					hits[key][2] += float(d["damage"])
					var gid: int = g.get_instance_id()
					pushes[gid] = pushes.get(gid, [g, 0, Vector3.ZERO])
					pushes[gid][1] += 1
					pushes[gid][2] += dir
			else:
				Effects.bullet_mark(res.position, res.normal, col, d["id"] == "shotgun", res.shape)
				if res.position.y < 0.15 and not (map and map.in_cellar(res.position)):
					Effects.snow_puff(res.position, res.normal)
				else:
					Effects.sparks(res.position, res.normal)
		# cars that drive do not stop the bullets, but they keep the holes
		var car := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, end, Game.LAYER_VEHICLE))
		if car:
			Effects.bullet_mark(car.position, car.normal, car.collider, d["id"] == "shotgun")
		if d["id"] == "ak74" or i % 3 == 0:
			Effects.tracer(muzzle, end)
	if trace and OS.is_stdout_verbose():
		_first_shot_log("post_rays", wid, " hits=%d" % hits.size())
	# apply grouped damage so a shotgun blast acts as one big hit per body part
	var any_hit := false
	for k in hits:
		var h: Array = hits[k]
		if is_instance_valid(h[0]):
			h[0].take_hit(h[1], h[2], h[3], h[4])
			any_hit = true
	# the blast throws grannies (and what is left of them) back
	var kb := float(d.get("knockback", 0.0))
	if kb > 0.0:
		for gid in pushes:
			var p: Array = pushes[gid]
			if is_instance_valid(p[0]):
				var dist: float = from.distance_to(p[0].global_position)
				var falloff := clampf(1.3 - dist / 22.0, 0.35, 1.2)
				p[0].knockback((p[2] as Vector3).normalized(), minf(float(p[1]) * kb * falloff, 17.0))
	if any_hit and Game.hud:
		Game.hud.hit_marker()
	if d["id"] == "shotgun" and not one_handed:
		_shotgun_jump(cam, space)
	if d["id"] == "ak74":
		_spread_bloom = minf(_spread_bloom + 0.35, 3.0)
	_emit_ammo()
	if trace:
		_first_shot_log("post_emit_ammo", wid)
		if DisplayServer.get_name() != "headless":
			RenderingServer.frame_post_draw.connect(_first_shot_log.bind("frame_post_draw", wid), CONNECT_ONE_SHOT)


const BLAST_DEG: Array[float] = [35.0, 45.0, 60.0, 90.0]  # aim angle below the horizon
const BLAST_UH: Array[Vector2] = [Vector2(4.0, 8.0), Vector2(6.0, 6.0), Vector2(8.0, 4.0), Vector2(10.0, 0.0)]  # (up, horizontal) m/s per anchor
const BLAST_REACH_DROP := 3.4  # m below the camera in which a surface must lie for an airborne blast jump


## Airborne shots need a surface within the same vertical drop at any allowed angle.
func _shotgun_jump(cam: Camera3D, space: PhysicsDirectSpaceState3D) -> void:
	var aim := -cam.global_basis.z
	if aim.y > -0.55:
		return
	if not player.is_on_floor():
		var to := cam.global_position + aim * (BLAST_REACH_DROP / -aim.y)
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, to, Game.LAYER_WORLD)
		q.exclude = [player.get_rid()]
		if space.intersect_ray(q).is_empty():
			return
	player.blast_jump(blast_impulse(aim))


## Shotgun blast impulse in world space (m/s) for a shot along `aim`: piecewise-linear in degrees below the horizon
## between the BLAST_DEG anchors (constant below the first). The horizontal part points opposite to the shot (none when
## straight down); Player.blast_jump adds the vector as is.
static func blast_impulse(aim: Vector3) -> Vector3:
	var deg := clampf(rad_to_deg(asin(clampf(-aim.y, 0.0, 1.0))), BLAST_DEG[0], BLAST_DEG[-1])
	var uh: Vector2 = BLAST_UH[-1]  # Vector2(up, horizontal)
	for i in range(1, BLAST_DEG.size()):
		if deg <= BLAST_DEG[i]:
			uh = BLAST_UH[i - 1].lerp(BLAST_UH[i], inverse_lerp(BLAST_DEG[i - 1], BLAST_DEG[i], deg))
			break
	var away := Vector3(-aim.x, 0.0, -aim.z).normalized()
	return Vector3(away.x * uh.y, uh.x, away.z * uh.y)


# ------------------------------------------------------------------ the knife

## Swing of the knife: a slash right to left, a slash left to right, and every third one a thrust.
func _knife_start() -> void:
	_fire_queued = false
	_cancel_inspect(false)
	_since_show = INF
	if _knife_idle > 0.9:
		_knife_n = 0   # a pause starts the chain over: the next swing is a slash again
	_swing_kind = _knife_n % 3
	_knife_n += 1
	_swing_t = 0.0
	_swing_hit = false
	_cooldown = Poses.KNIFE_SWING
	swing_count += 1
	var thrust := _swing_kind == 2
	player.add_recoil(0.02 if thrust else 0.01)
	player.add_trauma(0.07 if thrust else 0.04)
	Audio.play("knife_swing_%d" % (_swing_kind + 1), -6.0, 0.05)


func _knife_step(delta: float, may: bool) -> void:
	if _swing_t >= 0.0:
		_swing_t += delta
		if not _swing_hit and _swing_t >= Poses.KNIFE_HIT:
			_swing_hit = true
			_knife_hit()
		if _swing_t >= Poses.KNIFE_SWING:
			_swing_t = -1.0
			_knife_idle = 0.0
	else:
		_knife_idle += delta
	if not may or _swing_t >= 0.0 or _cooldown > 0.0 or _switch_t > 0.0:
		return
	if _fire_queued or Input.is_action_pressed("fire") or Input.is_action_just_pressed("fire"):
		_knife_start()


## The blade at its time: rays fan out in front of the eye (a sweep for the slashes, a narrow cone for the thrust).
## A granny takes one blow per swing, at most two grannies are touched, the nearest to the sight first. A wall stops
## the rays, so what stands behind it is safe. Nothing is reported to the director: the knife is silent.
func _knife_hit() -> void:
	var cam := player.camera
	var from := cam.global_position
	var fwd := -cam.global_basis.z
	var off := player.drunk_aim()   # drunk: the blade goes wide, as the shots do
	if off != Vector2.ZERO:
		fwd = fwd.rotated(cam.global_basis.y, off.x).rotated(cam.global_basis.x, off.y)
	var thrust := _swing_kind == 2
	var n := 3 if thrust else 5
	var span := 0.07 if thrust else 0.42
	var space := get_world_3d().direct_space_state
	var near := {}   # granny id -> [|offset from the sight|, granny, part, dir, point]
	var wall := {}
	var near_wall := INF
	for i in n:
		var u := 0.0 if n == 1 else lerpf(-1.0, 1.0, float(i) / float(n - 1))
		var dir := fwd.rotated(cam.global_basis.y, u * span)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * KNIFE_RANGE, Game.LAYER_WORLD | Game.LAYER_HITBOX)
		q.collide_with_areas = true
		q.exclude = [player.get_rid()]
		var res := space.intersect_ray(q)
		if res.is_empty():
			continue
		var col: Object = res.collider
		if col is Area3D and col.has_meta("granny"):
			var g = col.get_meta("granny")
			if is_instance_valid(g) and g.is_alive():
				var key: int = g.get_instance_id()
				if not near.has(key) or absf(u) < float(near[key][0]):
					near[key] = [absf(u), g, String(col.get_meta("part")), dir, res.position]
		elif wall.is_empty() or absf(u) < near_wall:   # the mark is where the blade was closest to the sight
			wall = res
			near_wall = absf(u)
	var list: Array = near.values()
	list.sort_custom(func(a, b): return a[0] < b[0])
	var dmg := KNIFE_THRUST if thrust else KNIFE_SLASH
	for h in list.slice(0, 2):
		var g = h[1]
		if not is_instance_valid(g) or not g.is_alive():
			continue
		# a thrust goes through an arm held in front of the body (not in the revenge: there the arms are the task)
		var part: String = "Torso" if thrust and not player.rage and String(h[2]).begins_with("Arm") else h[2]
		g.take_hit(part, dmg, h[3], h[4], "knife_stab" if thrust else Audio.pick("knife_hit", 3))
		if thrust:
			g.knockback(h[3], 3.0)
	if not list.is_empty():
		if Game.hud:
			Game.hud.hit_marker()
	elif not wall.is_empty():
		var at: Vector3 = wall.position
		var map := Game.map as MapBuilder
		if at.y < 0.15 and not (map and map.in_cellar(at)):
			Effects.snow_puff(at, wall.normal)
		else:
			Effects.sparks(at, wall.normal)
		# the cut follows the blade: down to the left, back to the right
		var along := cam.global_basis * (Vector3(-1.0, -0.45, 0.0) if _swing_kind == 0 else Vector3(1.0, -0.25, 0.0))
		Effects.knife_mark(at, wall.normal, wall.collider, along, thrust, wall.shape)
		Audio.play(Audio.pick("knife_wall", 2), -5.0, 0.05)


# ------------------------------------------------------------------ inspection

## T: looks the weapon over. Only when it is ready and nothing else is going on; a second T does not restart it, but
## with the knife (or within AGAIN s after its show) it spins the knife.
func inspect() -> void:
	var spin := current == KNIFE_SLOT and (_since_show <= AGAIN or (_inspect_t >= 0.0 and not _spinning))
	if (_inspect_t >= 0.0 and not spin) or _holstered or one_handed or current == SPECIAL_SLOT:
		return
	if _reload_t >= 0.0 or _switch_t > 0.0 or _pump_t >= 0.0 or _swing_t >= 0.0:
		return
	if player == null or not player.controls_enabled or player.duel != null or player.mount != null:
		return
	_spinning = spin
	_since_show = INF
	_inspect_t = 0.0
	_inspect_ev = 0
	_inspect_out = 0.0


func _inspect_step(delta: float) -> void:
	_since_show += delta
	if _inspect_t < 0.0:
		return
	_inspect_t += delta
	var show := current + int(_spinning)
	var ev: Array = Poses.events(show)
	while _inspect_ev < ev.size() and _inspect_t >= float(ev[_inspect_ev][0]):
		Audio.play(String(ev[_inspect_ev][1]), float(ev[_inspect_ev][2]), 0.03)
		_inspect_ev += 1
	if _inspect_t >= Poses.duration(show):
		_inspect_t = -1.0
		_since_show = 0.0
		_spinning = false
		_reset_parts()


## Ends the inspection. blend: the gun's pose on screen is kept and caught up with over BLEND (a reload).
func _cancel_inspect(blend: bool) -> void:
	if _inspect_t < 0.0 and (blend or _inspect_out <= 0.0):
		return
	_inspect_t = -1.0
	_spinning = false
	_inspect_out = BLEND if blend else 0.0
	if blend and current < models.size():
		_pose_prev = models[current].transform
		_pose_idx = current
		var rig: Rig = _rigs[current] if current < _rigs.size() else null
		if rig and rig.hand:
			_hand_prev = rig.hand.transform
	_reset_parts(blend)


## The guns during an inspection: the gun's delta on its pose, the left hand and the parts through the rig.
func _apply_inspect(m: Node3D, rig: Rig, info: Dictionary) -> void:
	if _inspect_t < 0.0 or rig == null:
		return
	var t := _inspect_t + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var dl: Transform3D = Poses.gun_delta(current, t)
	m.transform = Transform3D(m.transform.basis * dl.basis, m.transform.origin + dl.origin)
	if rig.hand == null:
		return
	# the elbows come up to the eyes with the gun and go back with it
	_elbows_in = smoothstep(0.0, 0.45, t) * (1.0 - smoothstep(-0.55, 0.0, t - Poses.duration(current)))
	rig._elbow = (info["elbow_l"] as Vector3).lerp(Poses.ELBOW_L, _elbows_in)
	if current == 0:
		# the hand lags the gun a little and travels with the pump
		var ht := maxf(t - Poses.HAND_LAG, 0.0)
		rig._track(ht, Poses.shotgun_hand(rig._rest, Poses.pump(t)))
		if info.has("pump"):
			info["pump"].position = info["pump_rest"] + Vector3(0, 0, Poses.pump(t))
	else:
		var eye: Transform3D = m.transform.affine_inverse() * Poses.eye_view()
		var rows := Poses.ak_rows(rig, eye)
		rig.item.transform = Rig._path(t, rows[1])
		if rig.top_round:
			rig.top_round.visible = mags[current] > 0
		rig._track(t, rows[0])


## The gun's pose catches up with the one it should have (see BLEND).
func _blend_out(m: Node3D, rig: Rig) -> void:
	if _inspect_out <= 0.0 or _pose_idx != current:
		return
	var k := smoothstep(0.0, 1.0, 1.0 - _inspect_out / BLEND)
	m.transform = _pose_prev.interpolate_with(m.transform, k)
	if rig and rig.hand:
		rig._place(_hand_prev.interpolate_with(rig.hand.transform, k), rig._fingers)   # the sleeve goes along


## The knife in hand: the root pose, the blade in the hand and the open palm of what is going on (a swing, a show, the
## draw or the rest); a change from one to another is eased. The sleeve goes from the wrist to the elbow.
func _animate_knife(m: Node3D, info: Dictionary, delta: float) -> void:
	var frac := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var mode := 0
	var pose: Array
	if _swing_t >= 0.0:
		mode = 1 + _swing_kind
		pose = [Poses.swing(_swing_kind, _swing_t + frac), Transform3D.IDENTITY, 0.0]
	elif _inspect_t >= 0.0:
		mode = 5 if _spinning else 4
		pose = Poses.knife_spin(_inspect_t + frac) if _spinning else Poses.knife_inspect(_inspect_t + frac)
	elif _draw_t < Poses.DRAW_TIME:
		mode = 6
		pose = Poses.draw(_draw_t)
	else:
		var root := Poses.knife_rest()
		root.basis = Basis.from_euler(Vector3(sin(_idle_t * 1.3) * 0.012, sin(_idle_t * 0.9) * 0.01, 0.0)) * root.basis
		pose = [root, Transform3D.IDENTITY, 0.0]
	if mode != _knife_mode:
		_knife_from = _knife_shown if mode != 6 else []
		_knife_mode = mode
		_knife_ease = 0.0
	_knife_ease += delta / (0.04 if mode in [1, 2, 3] else 0.14)
	if _knife_ease < 1.0 and not _knife_from.is_empty():
		var k := smoothstep(0.0, 1.0, _knife_ease)
		pose = [(_knife_from[0] as Transform3D).interpolate_with(pose[0], k), (_knife_from[1] as Transform3D).interpolate_with(pose[1], k),
			lerpf(_knife_from[2], pose[2], k)]
	_knife_shown = pose
	var root: Transform3D = pose[0]
	m.transform = Transform3D(root.basis * Basis.from_scale(Vector3.ONE * Poses.SCALE), root.origin + _drift)
	var hand := info.get("hand") as MeshInstance3D
	if hand and int(info["open"]) >= 0:
		hand.set_blend_shape_value(int(info["open"]), pose[2])
	var knife_node: Node3D = info.get("knife")
	if knife_node:
		knife_node.transform = pose[1]
	var sleeve: Node3D = info.get("sleeve_r")
	if sleeve:
		var elbow: Vector3 = info["elbow_rest"] + (m.transform * Poses.WRIST - info["wrist_rest"]) * Rig.ELBOW_FOLLOW
		sleeve.transform = Poses.arm_in(m.transform, Poses.WRIST, elbow, sleeve.transform, Poses.ARM)


# ------------------------------------------------------------------ the pose

func _reset_parts(keep_elbows := false) -> void:
	var info: Dictionary = _parts[current]
	if info.has("pump"):
		info["pump"].position = info["pump_rest"]
	if info.has("mag"):
		info["mag"].position = info["mag_rest"]
		info["mag"].visible = true
	if current < _rigs.size():
		if not keep_elbows:
			_elbows_in = 0.0
			_rigs[current]._elbow = info["elbow_l"]
		_rigs[current].reset()


func sway(look: Vector2, speed01: float, bob_t: float, delta: float) -> void:
	var target := Vector3(-look.x * 0.0006, look.y * 0.0006, 0).limit_length(0.05)
	_sway = _sway.lerp(target, delta * 8.0)
	var bob := Vector3(cos(bob_t) * 0.012, absf(sin(bob_t)) * 0.016, 0) * clampf(speed01, 0.0, 1.0)
	_drift = _sway + bob


func _animate(delta: float) -> void:
	var m: Node3D = models[current]
	var d := def()
	var info: Dictionary = _parts[current]
	_kick = lerpf(_kick, 0.0, delta * 14.0)
	_idle_t += delta
	var blend_left := _inspect_out
	_inspect_out = maxf(_inspect_out - delta, 0.0)
	if current == KNIFE_SLOT:
		_draw_t += delta
		_animate_knife(m, info, delta)
		return
	# from scratch every frame: the offsets below must not pile up between two physics steps
	m.position = (d["offset"] as Vector3) + _drift + Vector3(0, 0, _kick)
	var rot := Vector3(_kick * 2.2, 0, 0)
	var rig: Rig = _rigs[current] if current < _rigs.size() else null
	if rig and _inspect_t < 0.0 and blend_left > 0.0:
		_elbows_in *= _inspect_out / blend_left
		rig._elbow = (info["elbow_l"] as Vector3).lerp(Poses.ELBOW_L, _elbows_in)

	# switching: weapon comes up from below
	if _switch_t > 0.0:
		rot.x -= _switch_t * 2.5
		m.position.y -= _switch_t * 0.6

	# shotgun pump after each shot
	if _pump_t >= 0.0 and info.has("pump"):
		_pump_t += delta
		var t := _pump_t - 0.18
		if t > 0.0 and t < 0.4:
			if t - delta <= 0.0:
				Audio.play("shotgun_pump", -5.0, 0.03)
			var k := sin(t / 0.4 * PI)
			info["pump"].position = info["pump_rest"] + Vector3(0, 0, 0.13 * k)
			rot.x += 0.05 * k
		elif t >= 0.4:
			info["pump"].position = info["pump_rest"]
			_pump_t = -1.0

	if _reload_t < 0.0 or not rig:
		m.rotation = rot
		if rig:
			rig.hold(info["pump"].position - info["pump_rest"] if info.has("pump") else Vector3.ZERO)
	else:
		_reload_pose(m, rig, rot)
	_apply_inspect(m, rig, info)
	_blend_out(m, rig)
	_aim_sleeve(m, info, delta)


## The right arm of a gun: the model's own at rest; in an inspection, a reload or a draw it is aimed at the elbow.
func _aim_sleeve(m: Node3D, info: Dictionary, delta: float) -> void:
	if not info.has("sleeve_r"):
		return
	var sleeve: Node3D = info["sleeve_r"]
	var busy := _inspect_t >= 0.0 or _inspect_out > 0.0 or _reload_t >= 0.0 or _pump_t >= 0.0 or _switch_t > 0.0
	_sleeve_k = move_toward(_sleeve_k, 1.0 if busy else 0.0, delta * 4.0)
	var rest: Transform3D = info["sleeve_rest"]
	var elbow: Vector3 = (info["elbow_rest"] as Vector3).lerp(Poses.ELBOW_R, _elbows_in) \
		+ (m.transform * rest.origin - info["wrist_rest"]) * Rig.ELBOW_FOLLOW
	var aim := Poses.arm_in(m.transform, rest.origin, elbow, rest)
	sleeve.transform = rest.interpolate_with(aim, smoothstep(0.0, 1.0, _sleeve_k))


## The gun while it is being loaded: the logic runs in physics steps, the hand is drawn in between them.
func _reload_pose(m: Node3D, rig: Rig, rot: Vector3) -> void:
	var info: Dictionary = _parts[current]
	var t := _reload_t + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	if _by_shell():
		var back := 0.0
		var w := smoothstep(0.0, Rig.SHELL_IN, t)
		if _shells_end >= 0.0:
			back = clampf((t - _shells_end) / (Rig.SHELL_OUT * (0.7 if _shells_stop else 1.0)), 0.0, 1.0)
			w = _shells_w * (1.0 - smoothstep(0.0, 1.0, back))
		var gun := rig.shell_gun(w)
		var nudge := Rig.shell_nudge(t) * w
		m.position += gun[0] + Vector3(0, 0.006, -0.008) * nudge
		m.rotation = rot + gun[1] + Vector3(0.02, 0, 0.03) * nudge
		if _shells_end < 0.0:
			rig.load_shell(t)
		else:
			if not _shells_left:
				_shells_left = true
				rig.leave()
			rig.let_go(back)
	elif current == 1 and rig.ready():
		var gun := rig.ak_gun(t)
		m.position += gun[0]
		m.rotation = rot + gun[1]
		rig.change_magazine(t, _reload_mag == 0)
	else:
		# one hand on the scooter's handlebar (or a stand-in model): the gun only dips and shakes
		var p := _reload_t / _reload_time()
		var tilt := sin(clampf(p, 0, 1) * PI)
		m.position.y -= 0.06 * tilt + (absf(sin(p * PI * 6.0)) * 0.03 if p < 0.75 else 0.0)
		if info.has("pump") and p >= 0.78:
			info["pump"].position = info["pump_rest"] + Vector3(0, 0, 0.13 * maxf(sin((p - 0.78) / 0.22 * PI), 0.0))
		m.rotation = rot + Vector3(-0.25, 0.25, 0.55) * tilt


func _emit_ammo() -> void:
	var d := def()
	if current == SPECIAL_SLOT:
		var left := special.remaining()
		mags[current] = ceili(left)
		ammo_changed.emit(d.title, mags[current], int(d.capacity), false)
		Game.hud.set_special(d.title, special.readout(), left / d.capacity)
		return
	if bool(d.get("melee", false)):
		ammo_changed.emit(String(d["title"]), 0, 0, false)
		if Game.hud:
			Game.hud.set_melee(String(d["title"]))
		return
	ammo_changed.emit(String(d["title"]), mags[current], int(d["mag"]), _reload_t >= 0.0)
	if Game.hud:
		Game.hud.set_ammo(String(d["title"]), mags[current], int(d["mag"]), _reload_t >= 0.0)
