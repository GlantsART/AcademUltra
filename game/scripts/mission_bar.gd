class_name MissionBar
extends Node3D
## Stage 5, the Co.Mein bar (the set: BarSet). Anton opens the door (E), goes down to the bar and drinks a glass
## of cider at the counter (E). It goes to his head (Player.get_drunk: the edges of the view swim, now and then he
## lurches aside, his shots go wide) and right then the grannies raid the bar: a middling crowd from the street,
## down the stairs; the hard part is fighting drunk. When the raid is beaten he sobers up in waves
## (Player.sober_up), comes out and gets on the yellow scooter by the porch (E): the stage is over and the route
## goes on along улица Ильича (route points with "ride", see Director).
## The director hands the route point to this node (route "mission": "bar") and calls tick() every frame.

const OPEN_R := 2.6          # the door opens from this close (from the street in front of it)
const DRINK_R := 1.6         # the glass is in reach (horizontally, from the glass)
const SCOOTER_R := 2.3
const NEAR_R := 70.0         # closer than this to the door no stray grannies spawn (before the raid)
const RAID_CAP := 9          # alive at once
const RAID_PACK := Vector2i(2, 4)
const RAID_WAVE := Vector2(1.8, 3.0)
const RAID_DELAY := 3.4      # seconds from the last gulp to the raid
const SPAWN_DIST := Vector2(24.0, 44.0)   # from the door
const SPAWN_ANG := 80.0      # degrees either side of straight out of the door
const SOBER_TIME := 26.0
const NEAR_PLAYER := 16.0    # nobody appears closer to him than this when he fights in the street
const STRAY_AFTER := 14.0     # a raid granny still outside this long after she came is lost...
const STRAY_R := 14.0         # ...if she is this far from the door: she is put back before the porch
const DRINK_TIME := 2.4
const GULPS := [0.75, 1.15, 1.55]
const GLASS_SCALE := 1.15
const GLASS_HEIGHT := 0.165 * GLASS_SCALE
const DOOR_OPEN := 1.66      # rad: the door (in the porch's right side) swings out into the street

enum St { APPROACH, INSIDE, DRINK, TIPSY, RAID, SOBER, DONE }

var director: Director
var state := St.APPROACH
var total := 22
var scooter: Scooter
var _kit: Dictionary
var _t := 0.0
var _glass: Node3D           # the glass in his hand while he drinks (first person)
var _liquid: Node3D
var _noticed := false
var _toast := false
var _gulps := 0
var _stray_t := 2.0


func setup(d: Director, wp: Dictionary, kit: Dictionary) -> void:
	director = d
	_kit = kit
	scooter = kit["scooter"]
	total = int(wp.get("arena_kills", total))


func _ready() -> void:
	name = "MissionBar"
	_point_marker(_kit["door_out"])
	# the glass hangs on the camera, which flies off with his head
	director.player.died.connect(func(_cause: String) -> void:
		if is_instance_valid(_glass):
			_glass.queue_free())


func wants_ambient() -> bool:
	return state == St.APPROACH and _flat(director.player.global_position, _kit["door_out"]) > NEAR_R


## Where the HUD arrow and the marker point (INF: nowhere, the director's own point).
func goal() -> Vector3:
	match state:
		St.APPROACH:
			return _kit["door_out"]
		St.INSIDE:
			return _kit["cider_pos"]
		St.SOBER:
			return scooter.global_position
	return Vector3.INF


## No arrow while he drinks and the cider goes to his head.
func arrow_hidden() -> bool:
	return state == St.DRINK or state == St.TIPSY


func _point_marker(p: Vector3) -> void:
	director._marker.visible = true
	director._marker.global_position = Vector3(p.x, 40.0, p.z)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func tick(delta: float) -> void:
	var p := director.player
	var pos := p.global_position
	match state:
		St.APPROACH:
			var d := _flat(pos, _kit["door_out"])
			if not _noticed and d < 19.0:
				director.reach_mission()
				_noticed = true
				Dialogue.play(self, ["bar_enter"])
			Game.hud.set_objective_sub("%d м" % int(d))
			Game.hud.set_prompt("[{interact}] Открыть дверь" if d < OPEN_R and pos.y > -0.5 else "")
		St.INSIDE:
			var cellar := director.map.in_cellar(pos)
			director._marker.visible = not cellar
			var near := cellar and _flat(pos, _kit["cider_pos"]) < DRINK_R
			Game.hud.set_prompt("[{interact}] Выпить сидра" if near else "")
			Game.hud.set_objective_sub("" if cellar else "%d м" % int(_flat(pos, _kit["cider_pos"])))
		St.DRINK:
			_drink_anim(delta)
		St.TIPSY:
			_t += delta
			if _t >= RAID_DELAY:
				_start_raid()
		St.RAID:
			_stray_t -= delta
			if _stray_t <= 0.0:
				_stray_t = 2.0
				_return_strays()
		St.SOBER:
			var d := _flat(pos, scooter.global_position)
			director._marker.visible = not director.map.in_cellar(pos)
			Game.hud.set_objective_sub("%d м" % int(d) if d > SCOOTER_R else "")
			Game.hud.set_prompt("[{interact}] Сесть на самокат" if d < SCOOTER_R and pos.y > -0.5 else "")


## E: the door, the glass, the scooter.
func interact() -> bool:
	var pos := director.player.global_position
	match state:
		St.APPROACH:
			if _flat(pos, _kit["door_out"]) < OPEN_R:
				_open_door()
				return true
		St.INSIDE:
			if director.map.in_cellar(pos) and _flat(pos, _kit["cider_pos"]) < DRINK_R:
				_drink()
				return true
		St.SOBER:
			if _flat(pos, scooter.global_position) < SCOOTER_R:
				_ride()
				return true
	return false


func _open_door() -> void:
	director.reach_mission()
	state = St.INSIDE
	var hinge: Node3D = _kit["door"]
	for c in hinge.find_children("*", "CollisionShape3D", true, false):
		(c as CollisionShape3D).set_deferred("disabled", true)
	var tw := hinge.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(hinge, "rotation:y", DOOR_OPEN, 0.7)
	Audio.play_at("door_open", hinge.global_position + Vector3.UP, 0.0, 0.05)
	Game.hud.set_prompt("")
	Game.hud.set_objective("Спустись в бар и подойди к стойке")
	_point_marker(_kit["cider_pos"])


## He takes the glass off the counter and drinks it down in a few gulps, the guns put away.
func _drink() -> void:
	state = St.DRINK
	_t = 0.0
	_gulps = 0
	(_kit["cider"] as Node3D).visible = false
	var p := director.player
	p.piss.stop()   # takes the guns out again: before they are put away
	p.hands_busy = true
	p.weapons.set_holstered(true)
	Game.hud.set_prompt("")
	Game.hud.set_objective("Сидр…")
	Game.hud.set_objective_sub("")
	director._marker.visible = false
	_glass = Node3D.new()
	_glass.name = "CiderView"
	p.camera.add_child(_glass)
	var mi := MeshInstance3D.new()
	mi.mesh = BarSet.cider_mesh(true)
	mi.layers = Models.MOVING
	mi.material_override = _view_mat()
	(mi.material_override as ShaderMaterial).set_shader_parameter("glow", 0.45)   # the cellar is dim: keep the cider amber
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * GLASS_SCALE
	_glass.add_child(mi)
	_liquid = mi
	_glass_pose(0.0)
	_toast = true
	Dialogue.play(self, ["bar_toast"], func(): _toast = false)


static func _view_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/viewmodel_vc.gdshader")
	return m


## The glass in his hand: comes up from below the view, tips to his mouth, the cider goes, back down.
func _glass_pose(t: float) -> void:
	var up := smoothstep(0.0, 0.45, t) * (1.0 - smoothstep(DRINK_TIME - 0.45, DRINK_TIME, t))
	var tip := smoothstep(0.35, GULPS[0], t) * (1.0 - smoothstep(DRINK_TIME - 0.6, DRINK_TIME - 0.25, t))
	# Keep the rim at the mouth while the base rises with each gulp.
	var angle := 68.0
	for gulp in GULPS:
		angle += 14.0 * smoothstep(gulp - 0.12, gulp + 0.1, t)
	var rim := Vector3(0.1, -0.5 + 0.3 * up + GLASS_HEIGHT, -0.42)
	rim = rim.lerp(Vector3(0.02, -0.105, -0.165), tip)
	_glass.rotation = Vector3(deg_to_rad(angle) * tip, -0.46 * tip, 0.12 * tip)
	_glass.position = rim - _glass.basis.y * GLASS_HEIGHT


func _drink_anim(delta: float) -> void:
	if _toast:
		_t = minf(_t + delta, 0.35)
		_glass_pose(_t)
		return
	_t += delta
	_glass_pose(_t)
	# three gulps while it is tipped up
	if _gulps < GULPS.size() and _t >= GULPS[_gulps]:
		_gulps += 1
		Audio.play("cider_gulp", -3.0, 0.08)
		director.player.add_trauma(0.05)
		if _gulps == GULPS.size() and is_instance_valid(_liquid):
			_liquid.mesh = BarSet.cider_mesh(false)
	if _t >= DRINK_TIME:
		_glass.queue_free()
		_glass = null
		(_kit["cider_empty"] as Node3D).visible = true
		var p := director.player
		p.hands_busy = false
		p.weapons.set_holstered(false)
		p.get_drunk(5.0)
		Dialogue.play(self, ["bar_dizzy"])
		Audio.play("hiccup", -4.0, 0.05)
		state = St.TIPSY
		_t = 0.0
		Game.hud.set_objective("Ох, крепкий…")


## The grannies come for the bar: a bang on the door upstairs, screams, then the packs from the street.
func _start_raid() -> void:
	state = St.RAID
	var door: Node3D = _kit["door"]
	Audio.play("door_bang", 2.0, 0.0)
	Audio.play_at(Audio.pick("granny_cackle", 2), door.global_position + Vector3.UP, 4.0)
	director.player.add_trauma(0.25)
	var opts := {"cap": RAID_CAP, "pack": RAID_PACK, "wave": RAID_WAVE, "first": 3, "hurry": 1, "spawner": _spawn_one}
	director.start_arena(_kit["center"], total, opts)
	Game.hud.flash_message("РЕЙД БАБОК НА CO.MEIN!", 3.0)
	Game.hud.set_objective("Отбейся от бабок (ты пьян)")
	Game.hud.set_objective_sub("")


## A raid granny that lost her way round the house (still outside, far from the door, long after she came) is put
## back in the street before the porch: the raid must not hang on one granny behind the building.
func _return_strays() -> void:
	var now := director.elapsed   # stands still in a pause
	var door: Vector3 = _kit["door_out"]
	for g in director.grannies:
		if not is_instance_valid(g) or not g.is_alive() or not g.arena or not g.has_meta("raid_t"):
			continue
		if now - float(g.get_meta("raid_t")) < STRAY_AFTER or director.map.in_cellar(g.global_position):
			continue
		if _flat(g.global_position, door) < STRAY_R or director._visible_from_player(g.global_position):
			continue
		var s: Vector3
		if director.map.in_cellar(director.player.global_position):
			s = director._snap_nav(door + (_kit["out"] as Vector3) * randf_range(4.0, 7.0)
				+ (_kit["along"] as Vector3) * randf_range(-3.0, 3.0))
		else:   # he is in the street himself: not beside him
			s = _street_spot(randf())
		if s != Vector3.INF and s.y > -0.5:
			g.global_position = s
			g.home = s
			g.velocity = Vector3.ZERO
			g.set_meta("raid_t", now)
			return   # one at a time


## One granny of the raid: out in the street in front of the porch, the pack from about the same side.
func _spawn_one(base: float) -> bool:
	var s := _street_spot(fposmod(base, TAU) / TAU)
	if s == Vector3.INF:
		return false
	var g := director.spawn_granny(s, director.pick_variant())
	g.arena = true
	g.set_meta("raid_t", director.elapsed)
	var to: Vector3 = _kit["door_out"] - s
	g.rotation.y = atan2(to.x, to.z) + PI
	return true


## A free place in front of the porch, t = 0..1 across the street; not by the player. INF: none found.
func _street_spot(t: float) -> Vector3:
	var out: Vector3 = _kit["out"]
	var from: Vector3 = _kit["door_out"]
	var p0 := director.player.global_position
	var outside := not director.map.in_cellar(p0)
	for attempt in 16:
		var ang := deg_to_rad(lerpf(-SPAWN_ANG, SPAWN_ANG, t) + randf_range(-8.0, 8.0) * (attempt + 1))
		var p := from + out.rotated(Vector3.UP, ang) * randf_range(SPAWN_DIST.x, SPAWN_DIST.y)
		if not director.map.in_town(p):
			t = randf()
			continue
		var s := director._snap_nav(p)
		if s == Vector3.INF or s.y < -0.5 or (outside and (s.distance_to(p0) < NEAR_PLAYER or not director.fair_spot(s))):
			t = randf()
			continue
		return s
	return Vector3.INF


## The director's arena is over: the raid is beaten. He sobers up slowly, in waves.
func arena_cleared() -> void:
	state = St.SOBER
	director.player.sober_up(SOBER_TIME)
	director.scooter = scooter
	Achievements.unlock(&"bar")
	Game.hud.flash_message("РЕЙД ОТБИТ!", 3.0)
	Game.hud.set_objective("Выйди на улицу: у входа жёлтый самокат")
	_point_marker(scooter.global_position)


func _ride() -> void:
	state = St.DONE
	Game.hud.set_prompt("")
	director.player.ride(scooter)
	director.finish_mission()


func _exit_tree() -> void:
	if is_instance_valid(_glass):
		_glass.queue_free()
