class_name FpvDrone
extends Node3D
## FPV kamikaze drone sent by CheeseWatch. It appears far away and high up, buzzes, homes in on the player's head
## through everything (no collisions), and blows up on it: Player.kill("drone"). It cannot be outrun: after MAX_TIME
## it lunges and, if need be, snaps onto the head. If the player is already dead or has left on foot play (car,
## ending) it just blows up harmlessly. The invulnerability of dashes does not protect: this is a punishment.

const SPAWN_DIST := 60.0       # horizontal distance at the start
const SPAWN_UP := 25.0         # and height above the player's head
const SPAWN_ARC := 50.0        # degrees either side of the player's look direction
const START_SPEED := 8.0
const MAX_SPEED := 35.0
const ACCEL := 13.0            # m/s^2
const TURN := 55.0             # m/s^2 the velocity may be steered by (the swing of the turns)
const HIT_DIST := 1.2
const MAX_TIME := 8.0          # after this the kill is guaranteed
const LUNGE_TIME := 6.5        # from here the speed rises well above MAX_SPEED
const LUNGE_SPEED := 70.0
const HINT := "Сверху что-то жужжит…"
const BUZZ_DB := 4.0

var player: Player
var _vel := Vector3.ZERO
var _speed := START_SPEED
var _t := 0.0
var _done := false
var _bank := 0.0
var _last_dir := Vector3.ZERO
var _seed := randf() * TAU
var _model: Node3D
var _props: Array[Node3D] = []
var _led: Node3D
var _buzz: AudioStreamPlayer3D


func _ready() -> void:
	process_physics_priority = 90  # after the player has moved: the eye position is the current one
	_model = JudgmentModels.drone()
	add_child(_model)
	for i in 4:
		_props.append(JudgmentModels.drone_part(_model, "Prop_%d" % i))   # index i = prop i (null if missing)
	_led = JudgmentModels.drone_part(_model, "Led")
	_buzz = AudioStreamPlayer3D.new()
	_buzz.name = "Buzz"
	_buzz.bus = "Effects"
	_buzz.stream = Audio.get_stream("drone_buzz_loop", true)
	_buzz.unit_size = 28.0   # audible from 60 m
	_buzz.max_distance = 300.0
	_buzz.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_buzz.volume_db = BUZZ_DB
	_buzz.pitch_scale = 0.8
	add_child(_buzz)
	if _buzz.stream:
		_buzz.play()


## Puts the drone 60 m away, 25 m above the head, in front of the player (within ±SPAWN_ARC of his horizontal look
## direction, random side) so that he sees it dive in, and lets it go.
func start(target: Player) -> void:
	player = target
	var ahead := target.forward()
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.1 else Vector3.FORWARD
	var dir := ahead.rotated(Vector3.UP, deg_to_rad(randf_range(-SPAWN_ARC, SPAWN_ARC)))
	var eye := target.eye_position()
	global_position = eye + dir * SPAWN_DIST + Vector3.UP * SPAWN_UP
	_last_dir = (eye - global_position).normalized()
	_vel = _last_dir * START_SPEED
	_orient(1.0 / 60.0)
	if Game.hud:
		Game.hud.flash_message(HINT, 3.0, true)


func _physics_process(delta: float) -> void:
	if _done:
		return
	if not _target_valid():
		_explode(false)
		return
	if Game.state != Game.State.PLAY and Game.state != Game.State.INTRO:
		_explode(false)  # he got into the car / the ending is on: nobody to punish
		return
	_t += delta
	var aim := player.eye_position()
	var to := aim - global_position
	var dist := to.length()
	# speed up, lunge at the end; a little swing that dies away towards the target
	var top := LUNGE_SPEED if _t >= LUNGE_TIME else MAX_SPEED
	_speed = move_toward(_speed, top, ACCEL * (3.0 if _t >= LUNGE_TIME else 1.0) * delta)
	var wobble := clampf((dist - 4.0) / 25.0, 0.0, 1.0)
	var swing := Vector3(sin(_t * 6.1 + _seed), sin(_t * 4.3 + _seed * 2.0) * 0.6, cos(_t * 5.2 + _seed)) * 2.2 * wobble
	var want := (to + swing).normalized() * _speed
	_vel = _vel.move_toward(want, TURN * delta)
	var from := global_position
	global_position += _vel * delta
	_orient(delta)
	_animate(delta, dist)
	# a hit also counts when the player and the drone fly through each other within one tick
	if _segment_dist(from, global_position, player.eye_position()) < HIT_DIST or _t >= MAX_TIME:
		if _t >= MAX_TIME:
			global_position = player.eye_position() + (global_position - player.eye_position()).limit_length(1.0)
		_explode(true)


func _target_valid() -> bool:
	return player != null and is_instance_valid(player) and not player.is_dead \
		and player.process_mode != Node.PROCESS_MODE_DISABLED


## Nose along the velocity, banking into the turn.
func _orient(delta: float) -> void:
	var dir := _vel.normalized() if _vel.length() > 0.1 else _last_dir
	var turn := _last_dir.cross(dir).y / maxf(delta, 0.001)   # horizontal turn rate, rad/s
	_last_dir = dir
	_bank = lerpf(_bank, clampf(turn * 0.35, -0.9, 0.9), minf(delta * 6.0, 1.0))
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	var b := Basis.looking_at(dir, up)
	global_basis = b * Basis(Vector3.BACK, _bank)   # roll around the nose axis (local Z)


func _animate(delta: float, dist: float) -> void:
	for i in _props.size():
		if _props[i] == null:
			continue
		_props[i].rotate_object_local(Vector3.UP, (1.0 if i % 2 == 0 else -1.0) * 120.0 * delta)
	if _led:
		_led.visible = fmod(_t, 0.3) < 0.15
	# the buzz climbs as it closes in
	_buzz.pitch_scale = lerpf(1.45, 0.8, clampf(dist / 65.0, 0.0, 1.0))


## Distance from point q to the segment a-b.
func _segment_dist(a: Vector3, b: Vector3, q: Vector3) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	var k := 0.0 if len2 < 0.000001 else clampf((q - a).dot(ab) / len2, 0.0, 1.0)
	return q.distance_to(a + ab * k)


## Blast: sound, flash, fire and blood. harm: kill the player (otherwise a harmless pop).
func _explode(harm: bool) -> void:
	if _done:
		return
	_done = true
	if _buzz:
		_buzz.stop()
	_blast_fx(global_position)
	Audio.play("explosion_big", 3.0, 0.05)
	if harm and _target_valid():
		Effects.blood_burst(player.eye_position(), Vector3.UP, 60, true)
		player.add_trauma(1.0)
		if Game.hud:
			Game.hud.white_flash(0.5)
		player.kill("drone", self)   # DeathSequence reads our position right here: free only afterwards
	if Game.intervention == "drone" and not (player != null and is_instance_valid(player) and player.is_dead):
		Game.intervention = ""   # cancelled (car) or survived (developer god mode): the way is free again
	visible = false
	queue_free.call_deferred()


## Fireball, light and sparks; they live in the world (not on the drone, which goes away at once).
func _blast_fx(pos: Vector3) -> void:
	var world := get_parent()
	if world == null:
		return
	var fire := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.65, 0.2, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.08)
	mat.emission_energy_multiplier = 5.0
	sm.material = mat
	fire.mesh = sm
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(fire)
	fire.global_position = pos
	fire.scale = Vector3.ONE * 0.3
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 14.0
	light.omni_range = 18.0
	fire.add_child(light)
	var tw := fire.create_tween()
	tw.tween_property(fire, "scale", Vector3.ONE * 2.6, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.parallel().tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(fire.queue_free)
	Effects.sparks(pos, Vector3.UP)
	Effects.sparks(pos, -_vel.normalized() if _vel.length() > 0.1 else Vector3.FORWARD)
