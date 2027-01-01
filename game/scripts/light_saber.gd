class_name LightSaber
extends Node3D
## The blue light sword from SUNC's reception desk (Order67), in Anton's hand: a child of the camera.
##   LMB  a cut: everything in an arc before him; three swings in turn, held: one after another
##   Q    a throw: it spins like a disc, cuts whoever it meets and flies back, from a wall or at the end of its reach
##   E    the choke: every granny in the area before him hangs by her throat for a moment and drops dead
## Input and hits run in the physics step (after Player, its parent's parent), poses in _process.

const BLADE := 0.98            # m, the blade's length
const SWING := 0.36            # s, one cut
const HIT := Vector2(0.05, 0.25)   # the part of it that cuts
const REACH := 2.8
const ARC := 0.42              # cos of half the arc
const THROW_REACH := 15.0
const THROW_OUT := 23.0        # m/s
const THROW_BACK := 29.0
const THROW_CD := 1.0          # after it is back in his hand
const THROW_MAX_TIME := 3.0    # back in his hand by then, whatever happens
const DISC_R := 1.2            # the spinning sword cuts this far from its middle
const SPIN := 26.0             # rad/s
const CHOKE_R := 9.0
const CHOKE_COS := 0.8         # ~37 degrees either side
const CHOKE_TIME := 1.45
const CHOKE_CD := 7.0
const CHOKE_MISS_CD := 1.2     # nobody in the area: the hand is free again soon
const BLUE := Color(0.10, 0.40, 1.0)
const TRAIL := 9               # frames of the swing drawn behind the blade

# the sword in his hand: where the grip is (camera space) and where the blade points
const REST := [Vector3(0.30, -0.30, -0.50), Vector3(-0.06, 0.87, -0.48)]
const SWINGS := [
	[Vector3(0.36, -0.12, -0.44), Vector3(0.72, 0.62, -0.25), Vector3(-0.17, -0.26, -0.52), Vector3(-0.88, -0.02, -0.48)],
	[Vector3(-0.17, -0.20, -0.44), Vector3(-0.86, 0.34, -0.30), Vector3(0.36, -0.22, -0.52), Vector3(0.84, 0.10, -0.52)],
	[Vector3(0.12, 0.02, -0.42), Vector3(0.10, 0.88, 0.42), Vector3(0.05, -0.33, -0.54), Vector3(-0.04, -0.30, -0.95)],
]
const ELBOW_R := Vector3(0.46, -0.92, 0.10)
const ELBOW_L := Vector3(-0.44, -0.90, 0.10)
const HAND_L := Vector3(-0.23, -0.17, -0.56)

enum Fly { NONE, OUT, BACK }

var player: Player
var kills := 0
var _cut_ms := 0               # the last cut heard: a dozen at once sound as one
var _sword: Node3D             # in his hand
var _hand: Node3D
var _arm: Node3D
var _left: Node3D              # the choking hand, its fingers and its sleeve
var _left_arm: Node3D
var _fingers: Array[Node3D] = []
var _light: OmniLight3D
var _trail: MeshInstance3D
var _trail_mesh := ImmediateMesh.new()
var _trail_pts: Array[PackedVector3Array] = []
var _swing_t := -1.0
var _swing_i := 0
var _swing_hit := {}           # those this swing has already met
var _sparked := false
var _choke_t := -1.0
var _choke_cd := 0.5           # the E that took the sword must not choke at once
var _throw_cd := 0.3
var _draw_t := 0.0             # the blade comes out
var _fly := Fly.NONE
var _fly_dir := Vector3.FORWARD
var _fly_len := 0.0
var _fly_t := 0.0
var _disc: Node3D              # the thrown sword, in the world
var _disc_spin: Node3D
var _disc_sound: AudioStreamPlayer3D
var _sway := Vector3.ZERO
var _last_cam := Basis.IDENTITY
var _bob := 0.0
var _hud: SaberHud


# ------------------------------------------------------------------ the model

## The sword: grip at the origin, blade along +Y. view: drawn over the world, as the guns are.
static func build(view: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "LightSword"
	var squeeze := 0.92 if view else 0.0
	var b := AkademKit.Builder.new()
	var steel := Color("9ca6ae")
	var dark := Color("23282d")
	var brass := Color("b58a45")
	b.cyl(Vector3(0, -0.135, 0), 0.022, 0.022, 0.25, 10, steel)
	b.cyl(Vector3(0, -0.155, 0), 0.016, 0.026, 0.022, 10, brass)
	for i in 5:
		b.cyl(Vector3(0, -0.118 + i * 0.03, 0), 0.0265, 0.0265, 0.017, 10, dark)
	b.cyl(Vector3(0, 0.05, 0), 0.028, 0.028, 0.02, 10, brass)
	b.cyl(Vector3(0, 0.085, 0), 0.021, 0.034, 0.045, 10, dark)
	b.box(Vector3(0, 0.035, 0.028), Vector3(0.018, 0.03, 0.014), Color("d23a30"))
	var hilt := MeshInstance3D.new()
	hilt.name = "Hilt"
	hilt.mesh = b.commit()
	if view:
		hilt.material_override = _view_mat()
	root.add_child(hilt)
	var blade := Node3D.new()
	blade.name = "Blade"
	blade.position.y = 0.125
	root.add_child(blade)
	# a white-hot core in two shells of blue light
	for shell: Array in [[0.0125, Color(0.80, 0.92, 1.0), 2.6, 1.0, 0.0], [0.027, BLUE, 2.4, 0.80, 0.9], [0.058, BLUE, 1.7, 0.36, 2.2]]:
		var m := CapsuleMesh.new()
		m.radius = shell[0]
		m.height = BLADE + shell[0] * 2.0
		m.radial_segments = 12
		m.rings = 3
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/saber.gdshader")
		mat.set_shader_parameter("color", shell[1])
		mat.set_shader_parameter("energy", shell[2])
		mat.set_shader_parameter("alpha", shell[3])
		mat.set_shader_parameter("edge", shell[4])
		mat.set_shader_parameter("squeeze", squeeze)
		mat.render_priority = blade.get_child_count()
		m.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position.y = BLADE * 0.5
		blade.add_child(mi)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func lamp(energy := 1.6, reach := 5.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color(0.25, 0.52, 1.0)
	l.light_energy = energy
	l.omni_range = reach
	l.light_volumetric_fog_energy = 0.0
	return l


static func _view_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/viewmodel_vc.gdshader")
	m.set_shader_parameter("glow", 0.16)
	return m


func _piece(b: AkademKit.Builder, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = _view_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## A sleeve from the wrist (the origin) along -Z to the elbow.
func _sleeve() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var b := AkademKit.Builder.new()
	b.box(Vector3(0, 0, -0.085), Vector3(0.105, 0.105, 0.08), Scooter.CUFF, Transform3D.IDENTITY, false)
	b.box(Vector3(0, 0, -0.42), Vector3(0.125, 0.125, 0.62), Scooter.CLOTH, Transform3D.IDENTITY, false)
	_piece(b, n)
	return n


func _ready() -> void:
	name = "LightSaber"
	_sword = build(true)
	add_child(_sword)
	# the right glove, closed round the grip (the grip's own frame)
	_hand = Node3D.new()
	add_child(_hand)
	var b := AkademKit.Builder.new()
	b.box(Vector3(0.012, -0.035, 0.048), Vector3(0.088, 0.112, 0.05), Scooter.GLOVE, Transform3D.IDENTITY, false)
	for i in 4:
		b.box(Vector3(-0.004, 0.006 - i * 0.028, -0.032), Vector3(0.086, 0.025, 0.036), Scooter.KNUCKLE, Transform3D.IDENTITY, false)
		b.box(Vector3(0.042, 0.006 - i * 0.028, 0.004), Vector3(0.024, 0.025, 0.07), Scooter.GLOVE, Transform3D.IDENTITY, false)
	b.box(Vector3(-0.036, 0.022, 0.012), Vector3(0.026, 0.034, 0.078), Scooter.GLOVE, Transform3D.IDENTITY, false)
	_piece(b, _hand)
	_arm = _sleeve()
	# the left one: open, palm forward, the fingers close while it chokes
	_left = Node3D.new()
	add_child(_left)
	b = AkademKit.Builder.new()
	b.box(Vector3.ZERO, Vector3(0.1, 0.105, 0.042), Scooter.GLOVE, Transform3D.IDENTITY, false)
	_piece(b, _left)
	for i in 5:
		var f := Node3D.new()
		var thumb := i == 4
		f.position = Vector3(0.052, -0.022, -0.006) if thumb else Vector3((i - 1.5) * 0.026, 0.05, -0.004)
		f.rotation.z = -0.9 if thumb else (1.5 - i) * 0.10
		_left.add_child(f)
		b = AkademKit.Builder.new()
		b.box(Vector3(0, 0.042, 0), Vector3(0.023, 0.088 if not thumb else 0.07, 0.027), Scooter.KNUCKLE, Transform3D.IDENTITY, false)
		_piece(b, f)
		_fingers.append(f)
	_left_arm = _sleeve()
	_left.visible = false
	_left_arm.visible = false
	_light = lamp(1.5, 6.0)
	_light.position = Vector3(0.05, 0.1, -0.75)
	add_child(_light)
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	var tm := ShaderMaterial.new()
	tm.shader = preload("res://scripts/saber_trail.gdshader")
	_trail.material_override = tm
	add_child(_trail)
	_last_cam = player.camera.global_basis
	_hud = SaberHud.new()
	_hud.saber = self
	if Game.hud:
		Game.hud.root.add_child(_hud)
	player.died.connect(func(_cause: String): queue_free())
	Audio.play("saber_on", -1.0, 0.0)
	Audio.start_loop("saber_hum_loop", -25.0)
	for s in ["saber_swing_1", "saber_swing_2", "saber_swing_3", "saber_cut", "force_choke", "neck_snap"]:
		Audio.get_stream(s)
	_pose(0.0)


func _exit_tree() -> void:
	Audio.stop_loop("saber_hum_loop")
	if is_instance_valid(_disc):
		_disc.queue_free()
	if is_instance_valid(_hud):
		_hud.queue_free()


# ------------------------------------------------------------------ what he does

func in_hand() -> bool:
	return _fly == Fly.NONE


## How ready the throw and the choke are, 0..1 (the HUD).
func throw_ready() -> float:
	return 0.0 if not in_hand() else clampf(1.0 - _throw_cd / THROW_CD, 0.0, 1.0)


func choke_ready() -> float:
	return clampf(1.0 - _choke_cd / CHOKE_CD, 0.0, 1.0)


## The developer's endless ammunition: the throw and the choke need no rest.
func _rest(time: float) -> float:
	return 0.0 if Game.cheat(&"endless_ammo") else time


func _physics_process(delta: float) -> void:
	if _draw_t > 0.5:   # (the E that took the sword is over) a rest begun before the switch ends too
		_choke_cd = _rest(_choke_cd)
		_throw_cd = _rest(_throw_cd)
	_choke_cd = maxf(_choke_cd - delta, 0.0)
	if _fly != Fly.NONE:
		_fly_step(delta)
	else:
		_throw_cd = maxf(_throw_cd - delta, 0.0)
	if _swing_t >= 0.0:
		var before := _swing_t
		_swing_t += delta
		if _swing_t > HIT.x and before < HIT.y:
			_cut_arc()
		if _swing_t >= SWING:
			_swing_t = -1.0
	if player.is_dead or not player.controls_enabled or not Game.is_playing():
		return
	if Input.is_action_pressed("fire") and _swing_t < 0.0 and in_hand():
		_start_swing()
	if Input.is_action_just_pressed("saber_throw") and in_hand() and _throw_cd <= 0.0:
		_throw()
	if Input.is_action_just_pressed("interact") and _choke_cd <= 0.0:
		_choke()


func _start_swing() -> void:
	_swing_i = (_swing_i + 1) % SWINGS.size()
	_swing_t = 0.0
	_swing_hit.clear()
	_sparked = false
	_trail_pts.clear()
	Audio.play("saber_swing_%d" % (_swing_i + 1), -5.0, 0.07)


func _cut_arc() -> void:
	var eye := player.eye_position()
	var fwd := player.forward()
	for g: Granny in _near(REACH + 1.0):
		if _swing_hit.has(g):
			continue
		var to := g.global_position - player.global_position
		if absf(to.y) > 1.9:
			continue
		to.y = 0.0
		var d := to.length()
		if d > REACH or (d > 0.8 and to.normalized().dot(fwd) < ARC) or not _clear(eye, g.global_position + Vector3.UP * 0.9):
			continue
		_swing_hit[g] = true
		_kill(g, to.normalized() if d > 0.05 else fwd, _swing_i == 1)
	# the tip over a wall or a desk: sparks
	if not _sparked:
		var q := PhysicsRayQueryParameters3D.create(eye, eye - player.camera.global_basis.z * 1.9, Game.LAYER_WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			_sparked = true
			Effects.sparks(hit.position, hit.normal)


func _kill(g: Granny, dir: Vector3, neck: bool) -> void:
	var at := g.global_position + Vector3.UP * (1.35 if neck else 0.95) * g.size
	kills += 1
	g.cut(dir, neck)
	Effects.sparks(at, -dir)
	if Time.get_ticks_msec() - _cut_ms > 60:
		_cut_ms = Time.get_ticks_msec()
		Audio.play_at("saber_cut", at, 1.0)
	player.add_trauma(0.16 if g.size == 1.0 else 0.03)
	if Game.hud:
		Game.hud.hit_marker()


func _near(r: float) -> Array:
	return Game.director.nearby_grannies(player.global_position, r) if Game.director else []


func _clear(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ Q: the throw

func _throw() -> void:
	_fly = Fly.OUT
	_fly_len = 0.0
	_fly_t = 0.0
	_swing_t = -1.0
	_fly_dir = -player.camera.global_basis.z
	_disc = Node3D.new()
	_disc.name = "ThrownSaber"
	player.get_parent().add_child(_disc)
	_disc.global_position = player.camera.global_position   # exactly along the crosshair, as the shots
	_disc_spin = Node3D.new()
	_disc.add_child(_disc_spin)
	var s := build(false)
	s.rotation.z = PI / 2          # flat; spins about the middle of the whole sword
	s.position.x = BLADE * 0.5
	_disc_spin.add_child(s)
	var ring := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.66
	disc.bottom_radius = 0.66
	disc.height = 0.012
	disc.radial_segments = 20
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/saber.gdshader")
	mat.set_shader_parameter("color", BLUE)
	mat.set_shader_parameter("energy", 1.6)
	mat.set_shader_parameter("alpha", 0.22)
	disc.material = mat
	ring.mesh = disc
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc_spin.add_child(ring)
	_disc.add_child(lamp(2.0, 6.0))
	_disc_sound = AudioStreamPlayer3D.new()
	_disc_sound.bus = "Effects"
	_disc_sound.stream = Audio.get_stream("saber_spin_loop", true)
	_disc_sound.unit_size = 7.0
	_disc.add_child(_disc_sound)
	_disc_sound.play()
	Audio.play("saber_swing_3", -3.0, 0.03)
	_sword.visible = false
	_light.visible = false
	_trail_pts.clear()


func _fly_step(delta: float) -> void:
	_fly_t += delta
	_disc_spin.rotate_y(-SPIN * delta)
	_disc_spin.position.y = -0.3 * (1.0 - smoothstep(0.0, 0.12, _fly_t))   # seen leaving his hand, not his eyes
	var from := _disc.global_position
	var to := from
	if _fly == Fly.OUT:
		to = from + _fly_dir * THROW_OUT * delta
		var q := PhysicsRayQueryParameters3D.create(from, to + _fly_dir * 0.35, Game.LAYER_WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		_fly_len += from.distance_to(to)
		if hit:
			Effects.sparks(hit.position, hit.normal)
			Audio.play_at("saber_cut", hit.position, -8.0, 0.15)
			to = from
			_fly = Fly.BACK
		elif _fly_len >= THROW_REACH:
			_fly = Fly.BACK
	else:
		# back to his hand, through whatever he has put between them meanwhile
		var hand := player.eye_position() + Vector3.DOWN * 0.3
		to = from.move_toward(hand, THROW_BACK * delta)
		if to.distance_to(hand) < 0.6 or _fly_t > THROW_MAX_TIME:
			_catch()
			return
	_disc.global_position = to
	var dir := to - from
	for g: Granny in Game.director.nearby_grannies(to, 4.0) if Game.director else []:
		var feet := g.global_position
		if to.y < feet.y - 0.1 or to.y > feet.y + 1.85:
			continue
		var at := Geometry2D.get_closest_point_to_segment(Vector2(feet.x, feet.z), Vector2(from.x, from.z), Vector2(to.x, to.z))
		if at.distance_to(Vector2(feet.x, feet.z)) < DISC_R and _clear(to, Vector3(feet.x, clampf(to.y, feet.y + 0.4, feet.y + 1.4), feet.z)):
			_kill(g, Vector3(dir.x, 0.0, dir.z).normalized(), to.y > feet.y + 1.15)


func _catch() -> void:
	_fly = Fly.NONE
	_throw_cd = _rest(THROW_CD)
	_disc.queue_free()
	_disc = null
	_sword.visible = true
	_light.visible = true
	_sway.y -= 0.05
	player.add_trauma(0.08)
	Audio.play("weapon_switch", -10.0, 0.1)


# ------------------------------------------------------------------ E: the choke

func _choke() -> void:
	var eye := player.eye_position()
	var fwd := player.forward()
	var caught := 0
	for g: Granny in _near(CHOKE_R):
		var to := g.global_position - player.global_position
		if absf(to.y) > 2.2 or g.state == Granny.S.CHOKED:
			continue
		to.y = 0.0
		if (to.length() > 0.8 and to.normalized().dot(fwd) < CHOKE_COS) or not _clear(eye, g.global_position + Vector3.UP * 1.1):
			continue
		g.choke(CHOKE_TIME + (0.0 if g.size == 1.0 else randf() * 0.25))   # the small ones drop one after another
		kills += 1
		caught += 1
	_choke_t = 0.0
	_choke_cd = _rest(CHOKE_CD if caught > 0 else CHOKE_MISS_CD)
	Audio.play("force_choke", 2.0 if caught > 0 else -7.0, 0.03)
	if caught > 0:
		player.add_trauma(0.3)
		if Game.hud:
			Game.hud.hit_marker()


# ------------------------------------------------------------------ poses

func _process(delta: float) -> void:
	_draw_t += delta
	_pose(delta)
	_draw_trail()


static func _aim(dir: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, dir.normalized()))


func _pose(delta: float) -> void:
	# sway behind the turn of the view, bob with the steps
	var cam := player.camera.global_basis
	var turn := (_last_cam.inverse() * cam).get_euler()
	_last_cam = cam
	var goal := Vector3(turn.y, -turn.x, 0.0).limit_length(0.12) * 0.55
	_sway = _sway.lerp(goal, minf(delta * 9.0, 1.0))
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if player.is_on_floor() else 0.0
	_bob += speed * delta * 1.3
	var bob := Vector3(cos(_bob) * 0.011, absf(sin(_bob)) * 0.015, 0) * clampf(speed / Player.WALK, 0.0, 1.0)

	var pos: Vector3 = REST[0]
	var aim := _aim(REST[1])
	if _swing_t >= 0.0:
		var s: Array = SWINGS[_swing_i]
		var a := _aim(s[1])
		var c := _aim(s[3])
		var u := _swing_t / SWING
		if u < 0.16:
			var k := smoothstep(0.0, 0.16, u)
			pos = pos.lerp(s[0], k)
			aim = aim.slerp(a, k)
		elif u < 0.68:
			var k := 1.0 - pow(1.0 - (u - 0.16) / 0.52, 2.4)
			pos = (s[0] as Vector3).lerp(s[2], k)
			# by way of straight ahead: the blade sweeps the view and never flips past his shoulder
			var mid := _aim(Vector3(0.0, 0.18, -1.0))
			aim = a.slerp(mid, k * 2.0) if k < 0.5 else mid.slerp(c, k * 2.0 - 1.0)
		else:
			var k := smoothstep(0.68, 1.0, u)
			pos = (s[2] as Vector3).lerp(pos, k)
			aim = c.slerp(aim, k)
	pos += _sway + bob
	pos.y -= 0.4 * (1.0 - smoothstep(0.0, 0.25, _draw_t))
	_sword.transform = Transform3D(aim, pos)
	_sword.get_node("Blade").scale.y = clampf((_draw_t - 0.18) / 0.22, 0.01, 1.0)
	if in_hand():
		_hand.transform = _sword.transform
	else:
		_hand.transform = Transform3D(_aim(Vector3(-0.1, 0.9, -0.55)), pos + Vector3(-0.03, 0.06, -0.06))   # reaching after it
	_reach(_arm, _hand.transform * Vector3(0.01, -0.04, 0.055), ELBOW_R)

	_left.visible = _choke_t >= 0.0
	_left_arm.visible = _left.visible
	if _choke_t >= 0.0:
		_choke_t += delta
		var up := smoothstep(0.0, 0.16, _choke_t) * (1.0 - smoothstep(CHOKE_TIME, CHOKE_TIME + 0.3, _choke_t))
		var grip := smoothstep(0.1, CHOKE_TIME, _choke_t)
		var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.0035 * up
		_left.position = HAND_L + Vector3(0, -0.5 * (1.0 - up), 0.08 * (1.0 - up)) + shake
		_left.rotation = Vector3(-0.35 + 0.15 * grip, -0.25, 0.12)
		for i in _fingers.size():
			_fingers[i].rotation.x = -lerpf(0.25, 1.15, grip) if i < 4 else -0.35 * grip
		_reach(_left_arm, _left.transform * Vector3(0, -0.05, 0.01), ELBOW_L)
		if _choke_t > CHOKE_TIME + 0.3:
			_choke_t = -1.0


func _reach(arm: Node3D, wrist: Vector3, elbow: Vector3) -> void:
	arm.transform = Transform3D(Basis.looking_at(elbow - wrist, Vector3.RIGHT), wrist)


## The light the blade leaves behind in a swing: a strip between its last places, fading with age.
func _draw_trail() -> void:
	_trail_mesh.clear_surfaces()
	if _swing_t >= 0.0 and _sword.visible and _swing_t > SWING * 0.14 and _swing_t < SWING * 0.72:
		_trail_pts.push_front(PackedVector3Array([_sword.transform * Vector3(0, 0.3, 0), _sword.transform * Vector3(0, 0.125 + BLADE, 0)]))
	elif not _trail_pts.is_empty():
		_trail_pts.pop_back()
	if _trail_pts.size() > TRAIL:
		_trail_pts.resize(TRAIL)
	if _trail_pts.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _trail_pts.size():
		var a := 1.0 - float(i) / (_trail_pts.size() - 1)
		for p in _trail_pts[i]:
			_trail_mesh.surface_set_color(Color(1, 1, 1, a))
			_trail_mesh.surface_add_vertex(p)
	_trail_mesh.surface_end()
