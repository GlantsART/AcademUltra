class_name Minigun
extends Node3D
## Minigun on a tripod (stage 4, the defence of dormitory No.4). The player stands behind it (Player.set_mount):
## the mouse sets where the gun should point, the gun follows a little slower than the mouse can turn, and the
## view goes with the gun. Hold the fire button: the barrels spin up, then it fires RPS rounds a second without
## reloading. Front of the node is -Z; origin on the ground under the tripod.

const YAW_LIMIT := deg_to_rad(80.0)     # either side of the direction it was set up in
const PITCH_MIN := deg_to_rad(-20.0)
const PITCH_MAX := deg_to_rad(25.0)
const TURN_RATE := deg_to_rad(140.0)    # rad/s: noticeably heavier than the mouse, but it keeps up with a crowd
const RPS := 25.0
const SPIN_UP := 0.35                   # s from rest to full speed (firing starts there)
const SPIN_DOWN := 0.9
const DAMAGE := 40.0                    # a torso takes 3 rounds, a limb or a head 1
const SPREAD_DEG := 1.4
const RANGE := 220.0
const SEAT_BACK := 0.95                 # the player stands this far behind the pivot
const USE_DIST := 2.4                   # how close he must be to take it

var user: Player = null
var yaw := 0.0                          # current turn from the set-up direction (rad, + = left)
var pitch := 0.0
var shots := 0                          # rounds fired (tests)
var _want_yaw := 0.0
var _want_pitch := 0.0
var _model: Node3D
var _yaw_node: Node3D
var _gun: Node3D
var _barrels: Node3D
var _muzzle: Node3D
var _spin := 0.0
var _shot_acc := 0.0
var _firing := false
var _flash: MeshInstance3D
var _light: OmniLight3D
var _flash_t := 0.0
var _body: StaticBody3D


func _ready() -> void:
	_model = Models.instance("minigun")
	add_child(_model)
	_yaw_node = Models.find_prefix(_model, "Yaw")
	_gun = Models.find_prefix(_model, "Gun")
	_barrels = Models.find_prefix(_model, "Barrels")
	_muzzle = Models.find_prefix(_model, "Muzzle")
	if _yaw_node == null:   # stand-in model: everything turns together
		_yaw_node = _model
	if _gun == null:
		_gun = _yaw_node
	if _muzzle == null:
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0, 1.12, -1.0)
		_gun.add_child(_muzzle)
	# the tripod column is solid (bullets pass through the gun itself, the shots start at the eye anyway)
	_body = StaticBody3D.new()
	_body.collision_layer = Game.LAYER_WORLD
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.3
	cyl.height = 1.0
	cs.shape = cyl
	cs.position.y = 0.5
	_body.add_child(cs)
	add_child(_body)

	_flash = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.6, 0.6)
	var fm := ShaderMaterial.new()
	fm.shader = Weapons.FLASH_SHADER
	qm.material = fm
	_flash.mesh = qm
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.75, 0.4)
	_light.omni_range = 12.0
	_light.light_energy = 0.0
	add_child(_light)


func can_use(p: Player) -> bool:
	return user == null and p.global_position.distance_to(seat_position()) < USE_DIST


func mount(p: Player) -> void:
	user = p
	_want_yaw = yaw
	_want_pitch = pitch
	p.set_mount(self)
	Audio.play("weapon_switch", -2.0, 0.0)


func dismount() -> void:
	if user:
		user.set_mount(null)
	user = null
	_stop_fire_sound()


## Where the player stands: behind the pivot, going round the tripod as the gun turns.
func seat_position() -> Vector3:
	return global_transform * (Basis(Vector3.UP, yaw) * Vector3(0, 0, SEAT_BACK))


func view_yaw() -> float:
	return global_rotation.y + yaw


func view_pitch() -> float:
	return pitch


func aim_input(rel: Vector2) -> void:
	_want_yaw = clampf(_want_yaw - rel.x * Game.mouse_sensitivity, -YAW_LIMIT, YAW_LIMIT)
	_want_pitch = clampf(_want_pitch - rel.y * Game.mouse_sensitivity, PITCH_MIN, PITCH_MAX)


## Turns the gun towards a world point at once (set-up, tests).
func aim_at(p: Vector3) -> void:
	var local := global_transform.affine_inverse() * p
	var eye := Vector3(0, Player.EYE_HEIGHT, SEAT_BACK)
	var to := local - eye
	_want_yaw = clampf(atan2(-to.x, -to.z), -YAW_LIMIT, YAW_LIMIT)
	_want_pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), PITCH_MIN, PITCH_MAX)
	yaw = _want_yaw
	pitch = _want_pitch


func _physics_process(delta: float) -> void:
	if user and not is_instance_valid(user):
		user = null
	if user:
		yaw = move_toward(yaw, _want_yaw, TURN_RATE * delta)
		pitch = move_toward(pitch, _want_pitch, TURN_RATE * 0.8 * delta)
	_yaw_node.rotation.y = yaw
	if _gun != _yaw_node:
		_gun.rotation.x = pitch
	var trigger := user != null and user.controls_enabled and not user.is_dead and Input.is_action_pressed("fire")
	if trigger and _spin <= 0.0:
		Audio.play("minigun_spin_up", -2.0, 0.0)
	_spin = move_toward(_spin, 1.0 if trigger else 0.0, delta / (SPIN_UP if trigger else SPIN_DOWN))
	if _barrels:
		_barrels.rotate_object_local(Vector3.BACK, _spin * 38.0 * delta)
	if trigger and _spin >= 1.0:
		if not _firing:
			_firing = true
			Audio.start_loop("minigun_fire_loop", -3.0)
		_shot_acc += delta * RPS
		while _shot_acc >= 1.0:
			_shot_acc -= 1.0
			_fire_one()
	else:
		_shot_acc = 0.0
		_stop_fire_sound()


func _stop_fire_sound() -> void:
	if _firing:
		_firing = false
		Audio.stop_loop("minigun_fire_loop")
		Audio.play("minigun_spin_down", -4.0, 0.0)


func _process(delta: float) -> void:
	if _flash.visible:
		if _flash_t <= 0.0:
			_flash.visible = false
			_light.light_energy = 0.0
		else:
			_flash_t -= delta


func _fire_one() -> void:
	shots += 1
	var cam := user.camera
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var a := randf() * TAU
	var r := sqrt(randf()) * deg_to_rad(SPREAD_DEG)
	dir = dir.rotated(cam.global_basis.x, sin(a) * r).rotated(cam.global_basis.y, cos(a) * r)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, Game.LAYER_WORLD | Game.LAYER_HITBOX)
	q.collide_with_areas = true
	q.exclude = [user.get_rid(), _body.get_rid()]
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	var end := from + dir * RANGE
	if res:
		end = res.position
		var col: Object = res.collider
		if col is Area3D and col.has_meta("granny"):
			var g = col.get_meta("granny")
			if is_instance_valid(g):
				g.take_hit(String(col.get_meta("part")), DAMAGE, dir, res.position)
				if Game.hud:
					Game.hud.hit_marker()
		elif shots % 2 == 0:
			var map := Game.map as MapBuilder
			var snow: bool = res.position.y < 0.15 if not map is AkademMap else false
			if map is AkademMap and col is CollisionObject3D:
				var owner: Object = col.shape_owner_get_owner(col.shape_find_owner(res.shape))
				snow = owner != null and owner.get_meta(&"terrain", false) == true
			if snow and not (map and map.in_cellar(res.position)):
				Effects.snow_puff(res.position, res.normal)
			else:
				Effects.sparks(res.position, res.normal)
	if shots % 2 == 0:
		Effects.tracer(_muzzle.global_position, end)
	_flash.global_position = _muzzle.global_position
	_flash.global_basis = cam.global_basis
	_flash.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	_flash.scale = Vector3.ONE * randf_range(1.0, 1.5)
	_flash.visible = true
	_flash_t = 0.03
	_light.global_position = _muzzle.global_position
	_light.light_energy = 3.5
	user.add_trauma(0.03)
	user.add_recoil(0.003)
