class_name Rescue
extends Node3D
## Scripted pickup and flight. Only the player's movement tick is suspended;
## the first-person camera stays attached and follows the arc.

const ARRIVAL := 1.4
const WAVE := 0.72
const DEPARTURE := 0.95
const PICKUP_DISTANCE := 2.0
const CARRY_DISTANCE := 1.98
# Leave room for the trailing cape and raised arm inside the 3 m landing circle.
const LAND_AHEAD := 2.2
const LAND_LEFT := 0.68
const LAND_TURN := -PI + atan2(LAND_LEFT, LAND_AHEAD)
# Bow the turn away from the view centre so the near glove misses the crosshair.
const TURN_CLEARANCE := 0.1
const MAX_EXTENSION := 3.0
const REDIRECT_SPEED := 60.0
# A granny this close to the landing moves it, once per flight. Closer than SHIELD_DISTANCE lengthens the shield.
const CROWD_DISTANCE := 25.0
const SHIELD_DISTANCE := 40.0

var _player: Player
var _hero: Node3D
var _chest_height: float
var _framing: float
var _caption: Label
var _watch: StuckWatch
var _from: Vector3
var _to := Vector3.INF
var _relaxed := false
var _arrival_yaw: float
var _arrival_pitch: float
var _flight_yaw: float
var _landing := 0.0
var _lift := 0.0
var _farewell: Vector3
var _away: Vector3
var _recheck := 0.0
var _layer: int
var _mask: int
var _elapsed := 0.0
var _duration := 0.0
var _departure_at := 0.0
var _released := false
# The current leg: a new landing starts a new leg where he is, so the path does not jump.
var _seg_from: Vector3
var _seg_t0 := 0.0
var _seg_end := 0.0
var _seg_lift := 0.0
var _seg_arc := 0.0
var _seg_wait := 0.1  # the first part of the leg he spends in place: only right after the pickup
var _crowd_moved := false


func start(player: Player, watch: StuckWatch) -> void:
	_player = player
	_watch = watch
	player.dismount()   # off the scooter first (it stays where it was)
	_from = player.global_position
	_layer = player.collision_layer
	_mask = player.collision_mask
	player.controls_enabled = false  # also grants invulnerability and stops slide effects
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player._dash_t = 0.0  # never resume a dash on landing
	player.died.connect(_on_death)
	_plan(true)
	var distance := _from.distance_to(_to) if _to != Vector3.INF else 0.0
	_duration = ARRIVAL + clampf(1.85 + distance / 50.0, 1.85, 3.35)
	# The ordinary message line crosses the hero's eyes during pickup.
	_caption = Game.hud._msg.duplicate() as Label
	_caption.text = "Аркадий Паровозов спешит на помощь!"
	Game.hud._center(_caption, 0.73)
	Game.hud.root.add_child(_caption)
	Audio.play("hero_whoosh", -2.0, 0.0)
	_hero = JudgmentModels.hero()
	add_child(_hero)
	_chest_height = _hero.get_node("Body").position.y
	# Frame the larger rig by varying the shot distance, never the limb scale.
	_framing = _chest_height / 0.82
	_arrival_yaw = player.rotation.y
	_arrival_pitch = player.head.rotation.x
	_flight_yaw = _arrival_yaw
	_lift = _pickup_lift()
	_seg_from = _from
	_seg_t0 = ARRIVAL
	_seg_end = _duration
	_seg_lift = _lift
	_seg_arc = 30.0 + absf(_from.y - AkademTerrain.at(_from)) * 0.5
	_approach(0.0)


## Clear the slab or closed roof before the close-up. Keep the original pickup
## point for planning and blend this early part of the lift into the same arc.
func _pickup_lift() -> float:
	var space := _player.get_world_3d().direct_space_state
	var lift := maxf(0.0, AkademTerrain.at(_from) - _from.y + 0.2) if _from.y < AkademTerrain.at(_from) else 0.0
	for offset: Vector2 in [Vector2.ZERO, Vector2(1.3, 0.325), Vector2(2.6, 0.65),
			Vector2(PICKUP_DISTANCE, 0.49) * _framing, Vector2(4.0, 0.65)]:
		var p := _from + _player.forward() * offset.x - _player.global_basis.x * offset.y
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 80, p + Vector3.UP * 0.2, StuckWatch.OBSTACLES)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			lift = maxf(lift, hit.position.y - _from.y + 0.25)
	return lift


func _approach(t: float) -> void:
	var level := smoothstep(0.0, 0.32, t)
	_player.set_look(_arrival_yaw, lerpf(_arrival_pitch, -0.16, level))
	# Finish the climb inside the approach, even from far below the slab.
	var rise := clampf(_lift / 39.0, 0.32, 1.0)
	_player.global_position.y = _from.y + _lift * smoothstep(0.0, rise, t * ARRIVAL)
	var far := (1.0 - minf(t / 0.82, 1.0)) ** 2
	var chest := _player.eye_position() + _player.forward() * (PICKUP_DISTANCE * _framing + 8.0 * far)
	chest -= _player.global_basis.x * (0.49 * _framing + 0.9 * far)
	chest.y += 2.2 * far - 0.12 * _framing + 0.04 * sin(TAU * t)
	var fly := 1.0 - smoothstep(0.18, 0.76, t)
	_pose(chest, -PI + 0.22, fly, smoothstep(0.68, 0.98, t))


func _pose(chest: Vector3, turn: float, fly: float, grip: float) -> void:
	JudgmentModels.hero_pose_carry(_hero, _elapsed, chest, _player.rotation.y + turn, fly, grip)


func _in_flight(u: float, delta: float) -> void:
	# Follow changes of course without snapping to a new target at touchdown.
	if _to != Vector3.INF:
		var dir := _to - _player.global_position
		if Vector2(dir.x, dir.z).length() > 0.5:
			var yaw := atan2(-dir.x, -dir.z)
			var rate := minf(4.0, absf(angle_difference(_flight_yaw, yaw)) * 8.0)
			_flight_yaw = rotate_toward(_flight_yaw, yaw, delta * rate * smoothstep(0.0, 0.15, u))
	# Late detours can extend the flight past u = 1. Turn to wave only on descent.
	var landing := smoothstep(0.76, 1.0, u)
	if _to == Vector3.INF:
		landing = 0.0
	else:
		landing = minf(landing, 1.0 - smoothstep(0.0, 16.0, _player.global_position.distance_to(_to)))
	_landing = move_toward(_landing, landing, delta * 5.0)
	if _player.global_position == _to and u >= 1.0:
		_landing = 1.0
	var fly := smoothstep(0.0, 0.21, u) * (1.0 - _landing)
	var pitch := lerpf(-0.16, -0.205, smoothstep(0.0, 0.22, u))
	_player.set_look(_flight_yaw, lerpf(pitch, -0.21, _landing))
	var ahead := lerpf(PICKUP_DISTANCE, CARRY_DISTANCE, fly)
	# Allow a little extra room for the boots as the hero turns sideways.
	ahead += 0.16 * sin(PI * fly)
	var chest := _player.eye_position() + _player.forward() * lerpf(ahead * _framing, LAND_AHEAD, _landing)
	var left := lerpf(0.49 * _framing, LAND_LEFT, _landing) + TURN_CLEARANCE * sin(PI * _landing)
	chest -= _player.global_basis.x * left
	chest.y += lerpf(-0.12, 0.415 + 0.015 * sin(_elapsed * 6.0), fly) * _framing
	chest.y = lerpf(chest.y, _player.global_position.y + _chest_height, _landing)
	var facing := lerpf(-PI + 0.22, LAND_TURN, _landing)
	_pose(chest, lerpf(facing, -0.22, fly), fly, 1.0 - smoothstep(0.0, 0.9, _landing))


func _depart(t: float) -> void:
	# Controls are live. Take off early instead of sliding the wave outside
	# the checked area when the player runs towards the hero.
	var gap := (_farewell - _player.eye_position()).dot(_away)
	if t < WAVE and gap >= LAND_AHEAD - 0.05:
		_hero.global_position = _farewell
		JudgmentModels.hero_wave(_hero, t / WAVE)
		return
	if t < WAVE:
		_departure_at = _elapsed - WAVE
		t = WAVE
	if gap < 1.8:
		_farewell += _away * (1.8 - gap)
	var exit := clampf((t - WAVE) / DEPARTURE, 0.0, 1.0)
	var turn := smoothstep(0.0, 0.32, exit)
	_hero.rotation.y = atan2(-_away.x, -_away.z) + lerpf(LAND_TURN, 0.0, turn)
	_hero.global_position = _farewell + Vector3.UP * (1.9 * exit + 10.0 * exit * exit) + _away * (26.0 * exit * exit)
	JudgmentModels.hero_pose_fly(_hero, _elapsed)
	_hero.rotation.x *= turn
	if exit >= 1.0:
		queue_free()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or Game.player != _player or _player.is_dead \
			or Game.state not in [Game.State.INTRO, Game.State.PLAY]:
		queue_free()
		return
	_elapsed += delta
	if is_instance_valid(_caption) and _elapsed >= 2.5:
		_caption.queue_free()
	if _released:
		_depart(_elapsed - _departure_at)
		return
	_player._update_camera(delta, 0.0, Vector2.ZERO)
	if _elapsed < ARRIVAL:
		_approach(_elapsed / ARRIVAL)
		return
	if _elapsed - delta < ARRIVAL:
		_player.collision_layer = 0
		_player.collision_mask = 0
		_player.move_and_slide()  # clear the previous floor contact while suspended
	var u := clampf((_elapsed - ARRIVAL) / (_duration - ARRIVAL), 0.0, 1.0)
	# A missing destination means hover and retry. Never interpolate towards INF.
	_recheck -= delta
	if _recheck <= 0.0:
		_review()
		_recheck = 0.2
	if _to == Vector3.INF:
		_player.global_position.y = move_toward(_player.global_position.y, AkademTerrain.at(_player.global_position) + 30.0, 24.0 * delta)
	else:
		_carry(delta)
	_in_flight(u, delta)
	if _to != Vector3.INF and _elapsed >= _seg_end and _player.global_position == _to:
		# Last look at the spot before touchdown. A new landing needs another leg.
		_review()
		if _player.global_position != _to or not _watch.is_safe_spot(_to, true):
			return
		_departure_at = _elapsed
		_farewell = _hero.global_position
		_away = _player.forward()
		_player.velocity = Vector3.ZERO
		var shield := 3.5 if _watch.granny_distance(_to) < SHIELD_DISTANCE else 2.0
		_player.invulnerable_until = Time.get_ticks_msec() / 1000.0 + shield
		_release()


## The first search starts at the pickup; later ones start at the current landing, so it moves as little as possible.
func _plan(report := false) -> void:
	var landing := _watch.find_landing(_from if _to == Vector3.INF else _to, report)
	var point: Vector3 = landing.point
	_relaxed = landing.relaxed
	if not _watch.is_safe_spot(point, _relaxed):
		point = Vector3.INF
		# Even a spawn verified at startup might now be blocked by a vehicle.
		if _elapsed >= _duration + MAX_EXTENSION and _watch.is_safe_spot(_watch.verified_spawn, true):
			point = _watch.verified_spawn
			_relaxed = true
	_land(point)


## Every 0.2 s and before touchdown. The landing moves when its spot is taken, or once per flight
## when a granny runs within 25 m of it.
func _review() -> void:
	if _to != Vector3.INF and _watch.is_safe_spot(_to, true):
		if _crowd_moved or _watch.granny_distance(_to) >= CROWD_DISTANCE:
			return
		_crowd_moved = true
	_plan()


func _land(point: Vector3) -> void:
	if point == _to:
		return
	_to = point
	if point == Vector3.INF or _elapsed < ARRIVAL:
		return
	_seg_from = _player.global_position
	_seg_t0 = _elapsed
	var way := Vector2(point.x - _seg_from.x, point.z - _seg_from.z).length()
	_seg_end = maxf(_duration, _elapsed + clampf(way / 30.0, 0.8, 4.0))
	_seg_lift = 0.0
	# Over the roofs again, unless it is a step aside; less of it when he is high already.
	_seg_arc = maxf(0.0, minf(30.0, way * 0.5) - (_seg_from.y - AkademTerrain.at(_seg_from)) * 0.5) if way > 8.0 else 0.0
	_seg_wait = 0.0


func _carry(delta: float) -> void:
	var span := _seg_end - _seg_t0
	var speed := maxf(REDIRECT_SPEED, _seg_from.distance_to(_to) * 2.0 / span)
	var remaining := maxf(_duration + MAX_EXTENSION - _elapsed, 0.0)
	if _elapsed >= _seg_end and _player.global_position.distance_to(_to) > speed * remaining:
		var below := _player.global_position
		below = AkademTerrain.ground(below)
		if _watch.is_safe_spot(below):
			_land(below)
			_relaxed = false
			return
	var c := clampf((_elapsed - _seg_t0) / span, 0.0, 1.0)
	var pos := _seg_from.lerp(_to, smoothstep(_seg_wait, 0.9, c))
	pos.y += _seg_lift * (1.0 - smoothstep(0.0, 0.5, c))
	pos.y += _seg_arc * sin(PI * c) ** 2
	if c > 0.65:
		var offset := _to - _player.global_position
		pos.y = maxf(pos.y, _to.y + minf(8.0, Vector2(offset.x, offset.z).length() * 0.4))
	if c >= 1.0 and _player.global_position.distance_to(_to) <= speed * delta:
		pos = _to
	_player.global_position = _player.global_position.move_toward(pos, speed * delta)


func _on_death(_cause: String) -> void:
	# Player emits died before DeathSequence takes ownership of the camera and mask.
	_release()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_caption):
		_caption.queue_free()
	_release()


func _release() -> void:
	if _released:
		return
	_released = true
	if Game.intervention == "rescue":
		Game.intervention = ""
	if is_instance_valid(_player) and Game.player == _player:
		_player.died.disconnect(_on_death)
		_player.collision_mask = _mask
		_player.set_physics_process(true)
		if _player.process_mode != Node.PROCESS_MODE_DISABLED:
			_player.collision_layer = _layer
			_player.controls_enabled = not _player.is_dead and Game.state in [Game.State.INTRO, Game.State.PLAY]
