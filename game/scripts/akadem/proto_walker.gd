class_name ProtoWalker
extends CharacterBody3D
## Minimal first-person walker for the grey-box: same base speed as the game's Player (9.5 m/s),
## Shift = sprint, F = fly (noclip), Space/C = up/down while flying.

const WALK := 9.5
const SPRINT := 18.0
const FLY := 40.0
const JUMP_V := 7.2
const GRAVITY := 22.0
const EYE := 1.62

var camera: Camera3D
var flying := false
var auto_forward := false  # debug: hold W
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	camera = Camera3D.new()
	camera.position.y = EYE
	camera.fov = 80.0
	camera.far = 3000.0
	camera.current = true
	add_child(camera)


func set_look(yaw: float, pitch := 0.0) -> void:
	_yaw = yaw
	_pitch = pitch
	rotation = Vector3(0, _yaw, 0)
	camera.rotation = Vector3(_pitch, 0, 0)


func look_at_point(target: Vector3) -> void:
	var d := target - (global_position + Vector3(0, EYE, 0))
	var pitch := atan2(d.y, Vector2(d.x, d.z).length()) if flying else -0.03
	set_look(atan2(-d.x, -d.z), pitch)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.0022
		_pitch = clampf(_pitch - event.relative.y * 0.0022, -1.5, 1.5)
		set_look(_yaw, _pitch)


func set_flying(on: bool) -> void:
	flying = on
	collision_mask = 0 if on else 1
	velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W) or auto_forward))
	var fast := Input.is_physical_key_pressed(KEY_SHIFT)
	if flying:
		var cam := camera.global_transform.basis
		var dir := cam.x * input.x + cam.z * input.y
		dir.y += float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_C))
		velocity = dir.normalized() * FLY * (3.0 if fast else 1.0) if dir.length() > 0.01 else Vector3.ZERO
		global_position += velocity * delta
		return
	var wish := (global_transform.basis * Vector3(input.x, 0, input.y))
	wish.y = 0
	wish = wish.normalized() * (SPRINT if fast else WALK)
	var k := 1.0 - exp(-(14.0 if is_on_floor() else 3.0) * delta)
	velocity.x = lerpf(velocity.x, wish.x, k)
	velocity.z = lerpf(velocity.z, wish.z, k)
	velocity.y -= GRAVITY * delta
	if is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = JUMP_V
	move_and_slide()
