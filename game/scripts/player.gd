class_name Player
extends CharacterBody3D
## First-person student Anton: fast Ultrakill-like movement, dash with i-frames, two guns.

signal died(cause: String)

const WALK := 9.5
const ACCEL_GROUND := 80.0
const ACCEL_AIR := 20.0
const FRICTION := 12.0
const JUMP_V := 7.2
const GRAVITY := 22.0
const DASH_SPEED := 27.0
const DASH_TIME := 0.18
const DASH_CHARGES := 3
const DASH_REGEN := 1.0
const EYE_HEIGHT := 1.62

var head: Node3D
var camera: Camera3D
var weapons: Weapons
var controls_enabled := false
var is_dead := false
var dash_charges := float(DASH_CHARGES)
var invulnerable_until := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _dash_t := 0.0
var _dash_dir := Vector3.ZERO
var _step_acc := 0.0
var _bob_t := 0.0
var _trauma := 0.0
var _recoil := 0.0
var _land_dip := 0.0
var _was_on_floor := true
var _fov_base := 80.0
var _look_delta := Vector2.ZERO
var _snow: GPUParticles3D


func _ready() -> void:
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD | Game.LAYER_VEHICLE
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)

	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_HEIGHT
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = _fov_base
	camera.near = 0.03
	camera.far = 2500.0
	head.add_child(camera)
	camera.make_current()

	weapons = Weapons.new()
	weapons.name = "Weapons"
	weapons.player = self
	camera.add_child(weapons)
	_make_snowfall()


func _make_snowfall() -> void:
	_snow = GPUParticles3D.new()
	_snow.amount = 900
	_snow.lifetime = 6.0
	_snow.preprocess = 6.0
	_snow.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(28, 1, 28)
	pm.direction = Vector3(0.3, -1, 0.1)
	pm.spread = 15.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, -0.4, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	_snow.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1, 1, 1, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.material = m
	_snow.draw_pass_1 = qm
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow.local_coords = false
	_snow.position = Vector3(0, 12, 0)
	add_child(_snow)


func set_look(yaw: float, pitch := 0.0) -> void:
	_yaw = yaw
	_pitch = pitch
	rotation.y = _yaw
	head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and controls_enabled:
		var m := event as InputEventMouseMotion
		_yaw -= m.relative.x * Game.mouse_sensitivity
		_pitch = clampf(_pitch - m.relative.y * Game.mouse_sensitivity, -1.5, 1.5)
		_look_delta += m.relative
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not controls_enabled:
		return
	if event.is_action_pressed("weapon_1"):
		weapons.switch_to(0)
	elif event.is_action_pressed("weapon_2"):
		weapons.switch_to(1)
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			weapons.switch_to(1 - weapons.current)
	if event.is_action_pressed("reload"):
		weapons.reload()
	if event.is_action_pressed("interact") and Game.director:
		Game.director.on_interact()


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	var now := Time.get_ticks_msec() / 1000.0
	dash_charges = minf(DASH_CHARGES, dash_charges + delta / DASH_REGEN)

	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_y := Basis(Vector3.UP, _yaw)
	var wish := (basis_y * Vector3(input.x, 0, input.y))
	if wish.length() > 1.0:
		wish = wish.normalized()

	if controls_enabled and Input.is_action_just_pressed("dash") and dash_charges >= 1.0:
		dash_charges -= 1.0
		_dash_t = DASH_TIME
		_dash_dir = wish.normalized() if wish.length() > 0.1 else -(basis_y.z)
		invulnerable_until = now + DASH_TIME + 0.12
		Audio.play("dash", -4.0)
		camera.fov = _fov_base + 12.0

	if _dash_t > 0.0:
		_dash_t -= delta
		velocity = _dash_dir * DASH_SPEED
		velocity.y = 0.0
		if _dash_t <= 0.0:
			velocity = _dash_dir * WALK * 1.1
	else:
		var on_floor := is_on_floor()
		var hv := Vector3(velocity.x, 0, velocity.z)
		var target := wish * WALK
		var accel := ACCEL_GROUND if on_floor else ACCEL_AIR
		if on_floor and wish.length() < 0.05:
			hv = hv.move_toward(Vector3.ZERO, FRICTION * WALK * delta)
		else:
			hv = hv.move_toward(target, accel * delta)
		velocity.x = hv.x
		velocity.z = hv.z
		if not on_floor:
			velocity.y -= GRAVITY * delta
		elif controls_enabled and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_V
			Audio.play("jump", -8.0)

	move_and_slide()

	# landing / footsteps
	var on_floor_now := is_on_floor()
	if on_floor_now and not _was_on_floor:
		_land_dip = 0.12
		Audio.play("land", -8.0)
	_was_on_floor = on_floor_now
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if on_floor_now and hspeed > 1.0:
		_step_acc += hspeed * delta
		_bob_t += hspeed * delta * 1.3
		if _step_acc > 2.3:
			_step_acc = 0.0
			Audio.play(Audio.pick("footstep_snow", 4), -12.0, 0.1)
	_update_camera(delta, hspeed, input)


func _update_camera(delta: float, hspeed: float, input: Vector2) -> void:
	rotation.y = _yaw
	_recoil = lerpf(_recoil, 0.0, delta * 10.0)
	head.rotation.x = clampf(_pitch + _recoil, -1.55, 1.55)
	_land_dip = lerpf(_land_dip, 0.0, delta * 8.0)
	var bob := sin(_bob_t * 2.0) * 0.045 * clampf(hspeed / WALK, 0.0, 1.0)
	head.position.y = EYE_HEIGHT + bob - _land_dip
	var tilt := -input.x * 0.035
	camera.rotation.z = lerpf(camera.rotation.z, tilt, delta * 8.0)
	camera.fov = lerpf(camera.fov, _fov_base, delta * 6.0)
	_trauma = maxf(_trauma - delta * 1.6, 0.0)
	var s := _trauma * _trauma
	camera.h_offset = randf_range(-1, 1) * 0.08 * s
	camera.v_offset = randf_range(-1, 1) * 0.08 * s
	weapons.sway(_look_delta, hspeed / WALK, _bob_t, delta)
	_look_delta = Vector2.ZERO


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## Shotgun blast at your own feet: launch upwards (plus a bit away from the shot).
func blast_jump(dir: Vector3, power: float) -> void:
	if is_dead:
		return
	_dash_t = 0.0
	var up := maxf(dir.y, 0.0) * power
	velocity.y = maxf(velocity.y, 0.0) * 0.5 + maxf(up, power * 0.75)
	velocity.x += dir.x * power * 0.9
	velocity.z += dir.z * power * 0.9
	_land_dip = -0.08
	add_trauma(0.25)
	Audio.play("jump", -4.0)


func add_recoil(pitch: float) -> void:
	_recoil += pitch
	_pitch = clampf(_pitch + pitch * 0.35, -1.5, 1.5)


func is_invulnerable() -> bool:
	return Time.get_ticks_msec() / 1000.0 < invulnerable_until or is_dead or not controls_enabled


func eye_position() -> Vector3:
	return head.global_position


func forward() -> Vector3:
	return -camera.global_basis.z


## cause: "granny" | "forest" | "explosion"
func kill(cause: String, attacker: Node3D = null) -> void:
	if is_dead:
		return
	is_dead = true
	controls_enabled = false
	weapons.visible = false
	velocity = Vector3.ZERO
	_snow.reparent(get_parent())
	died.emit(cause)
	DeathSequence.play(self, cause, attacker)
