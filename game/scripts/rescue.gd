class_name Rescue
extends Node3D
## Scripted pickup and flight. Only the player's movement tick is suspended;
## the first-person camera stays attached and follows the arc.

const ARRIVAL := 1.0
const DEPARTURE := 0.65
const MAX_EXTENSION := 3.0
const REDIRECT_SPEED := 60.0

var _player: Player
var _hero: Node3D
var _watch: StuckWatch
var _from: Vector3
var _to := Vector3.INF
var _relaxed := false
var _arrival_yaw: float
var _recheck := 0.0
var _approach: Vector3
var _grip: Vector3
var _layer: int
var _mask: int
var _elapsed := 0.0
var _duration := 0.0
var _departure_at := 0.0
var _released := false


func start(player: Player, watch: StuckWatch) -> void:
	_player = player
	_watch = watch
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
	_duration = ARRIVAL + clampf(1.5 + distance / 50.0, 1.5, 3.35)
	Game.hud.flash_message("Аркадий Паровозов спешит на помощь!")
	Audio.play("hero_whoosh", -2.0, 0.0)
	_hero = JudgmentModels.hero()
	add_child(_hero)
	# Sweep in from the upper right, pass overhead, then lift from behind.
	var side := (player.forward() + player.global_basis.x * 0.8).normalized()
	_grip = -player.forward() * 1.10 + Vector3.UP * 1.12
	_approach = _from + side * 36.0 + Vector3.UP * (20.0 + maxf(0, -_from.y))
	_hero.global_position = _approach
	_arrival_yaw = atan2(side.x, side.z)
	_hero.rotation.y = _arrival_yaw
	JudgmentModels.hero_pose_fly(_hero, 0.0)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or Game.player != _player or _player.is_dead \
			or Game.state not in [Game.State.INTRO, Game.State.PLAY]:
		queue_free()
		return
	_elapsed += delta
	if _released:
		var exit := clampf((_elapsed - _departure_at) / DEPARTURE, 0, 1)
		_hero.global_position = _to + _grip + Vector3.UP * 22.0 * exit + (_approach - _from) * exit * exit
		if exit < 0.08:
			JudgmentModels.hero_pose_carry(_hero, _elapsed)
		else:
			JudgmentModels.hero_pose_fly(_hero, _elapsed)
		if exit >= 1.0:
			queue_free()
		return
	_player._update_camera(delta, 0.0, Vector2.ZERO)
	if _elapsed < ARRIVAL:
		var t := _elapsed / ARRIVAL
		var overhead := smoothstep(0.72, 1.0, t)
		var reach := _from + _grip + Vector3.UP * 2.0 * (1.0 - overhead)
		_hero.global_position = _approach.lerp(reach, 1.0 - (1.0 - t) ** 2)
		_hero.rotation.y = lerp_angle(_arrival_yaw, _player.rotation.y, smoothstep(0.65, 0.9, t))
		if t < 0.84:
			JudgmentModels.hero_pose_fly(_hero, _elapsed)
		else:
			JudgmentModels.hero_pose_carry(_hero, _elapsed)
		_player.head.rotation.x = lerpf(_player.head.rotation.x, 0.25, smoothstep(0.0, 0.7, t))
		return
	if _elapsed - delta < ARRIVAL:
		_player.collision_layer = 0
		_player.collision_mask = 0
		_player.move_and_slide()  # clear the previous floor contact while suspended
		_hero.rotation.y = _player.rotation.y
	var u := clampf((_elapsed - ARRIVAL) / (_duration - ARRIVAL), 0.0, 1.0)
	# A missing destination means hover and retry. Never interpolate towards INF.
	_recheck -= delta
	if _recheck <= 0.0:
		if not _watch.is_safe_spot(_to, _relaxed):
			_plan()
		_recheck = 0.2
	if _to == Vector3.INF:
		_player.global_position.y = move_toward(_player.global_position.y, 30.0, 24.0 * delta)
	else:
		_carry(u, delta)
	var pitch := lerpf(0.25, -0.48, smoothstep(0.0, 0.55, u))
	_player.head.rotation.x = lerpf(pitch, _player.head.rotation.x, smoothstep(0.7, 1.0, u))
	_hero.global_position = _player.global_position + _grip
	JudgmentModels.hero_pose_carry(_hero, _elapsed)
	for arm: Node3D in [_hero.get_node("Arm_L"), _hero.get_node("Arm_R")]:
		arm.rotation.x -= 1.1  # reach down towards Anton's shoulders
	if u >= 1.0 and _player.global_position == _to:
		# Recompute the farthest fallback with live enemy positions. A changed
		# destination needs another leg, even on the very last physics tick.
		if _relaxed or not _watch.is_safe_spot(_to):
			_plan()
			_recheck = 0.2
		if _player.global_position != _to or not _watch.is_safe_spot(_player.global_position, _relaxed):
			return
		_departure_at = _elapsed
		_player.velocity = Vector3.ZERO
		_player.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 2.0
		_release()


func _plan(report := false) -> void:
	var landing := _watch.find_landing(_from, report)
	_to = landing.point
	_relaxed = landing.relaxed
	if not _watch.is_safe_spot(_to, _relaxed):
		_to = Vector3.INF
		# Even a spawn verified at startup might now be blocked by a vehicle.
		if _elapsed >= _duration + MAX_EXTENSION and _watch.is_safe_spot(_watch.verified_spawn, true):
			_to = _watch.verified_spawn
			_relaxed = true


func _carry(u: float, delta: float) -> void:
	var speed := maxf(REDIRECT_SPEED, _from.distance_to(_to) * 2.0 / (_duration - ARRIVAL))
	var remaining := _duration + MAX_EXTENSION - _elapsed
	if u >= 1.0 and _player.global_position.distance_to(_to) > speed * remaining:
		var below := _player.global_position
		below.y = 0.0
		if _watch.is_safe_spot(below):
			_to = below
			_relaxed = false
	var pos := _from.lerp(_to, smoothstep(0.1, 0.9, u))
	pos.y += (30.0 + absf(_from.y) * 0.5) * sin(PI * u) ** 2
	if u > 0.65:
		var offset := _to - _player.global_position
		pos.y = maxf(pos.y, minf(8.0, Vector2(offset.x, offset.z).length() * 0.4))
	if u >= 1.0 and _player.global_position.distance_to(_to) <= speed * delta:
		pos = _to
	_player.global_position = _player.global_position.move_toward(pos, speed * delta)


func _on_death(_cause: String) -> void:
	# Player emits died before DeathSequence takes ownership of the camera and mask.
	_release()
	queue_free()


func _exit_tree() -> void:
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
