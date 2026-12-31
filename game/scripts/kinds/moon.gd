extends GrannyKind

const Bottle := preload("res://scripts/kinds/moon_bottle.gd")
const IGNITE_RANGE := 7.5
const FUSE_TIME := 1.2
const CHARGE_SPEED := 1.1
const CARRY := Vector3(0.065, -0.08, -0.46)
const RAISED := Vector3(0.18, 0.38, -0.29)

static var _bottle_shape: SphereShape3D
static var _arm_shape: BoxShape3D

var _bottle: Bottle
var _grip: Vector3
var _wet := false
var _lift := 0.0


func setup() -> void:
	joined_raid()
	var mesh := Models.find(g.model, "Weapon") as MeshInstance3D
	if not mesh:
		return
	_grip = mesh.position
	_bottle = Bottle.new()
	_bottle.name = "MoonBottle"
	_bottle.source = g
	mesh.add_child(_bottle)
	if _bottle_shape == null:
		_bottle_shape = SphereShape3D.new()
		_bottle_shape.radius = 0.128
	var area := Granny._new_hitbox("Weapon")
	area.set_meta("granny", g)
	var shape := area.get_child(0) as CollisionShape3D
	shape.shape = _bottle_shape
	shape.position = Bottle.BELLY
	mesh.add_child(area)
	g.hitboxes["Weapon"] = area
	# The core's right arm box also includes its accessory at rest.
	var arm := g.parts["Arm_R"] as MeshInstance3D
	var bounds := Models.bounds(arm.mesh)
	if _arm_shape == null:
		_arm_shape = BoxShape3D.new()
		_arm_shape.size = (bounds.size * 1.1).max(Vector3.ONE * 0.12)
	var arm_hit := (g.hitboxes["Arm_R"] as Area3D).get_child(0) as CollisionShape3D
	arm_hit.shape = _arm_shape
	arm_hit.position = bounds.get_center()
	g.boxes["Arm_R"] = bounds
	g.limb_shot.connect(_limb_shot)
	animate(0.0)


func joined_raid() -> void:
	g.leap_range = 0.0


func chase(delta: float, goal: Vector3, dist: float) -> bool:
	if not _bottle or g.target.is_dead:
		return false
	var toward := g.target.global_position - g.global_position
	if not _bottle.burning():
		if _wet or g.blinded or toward.length_squared() >= IGNITE_RANGE * IGNITE_RANGE:
			return false
		if g._grab(toward):
			return true
		if not Bottle.clear_ray(g.get_world_3d().direct_space_state, g.global_position + Vector3.UP * 0.9,
				Bottle.player_center(g.target)):
			return false
		# The scene timer counts the ignition tick as its first step.
		_bottle.ignite(FUSE_TIME + delta)
	g.state = Granny.S.ACT
	g._state_t = 0.0
	act(delta, goal, dist)
	return true


func act(delta: float, _goal: Vector3, _dist: float) -> float:
	var toward := (g.target.global_position - g.global_position).slide(Vector3.UP)
	var speed := g.speed * g.pace * g.slow * g.rally * (1.0 - g._flinch * 0.8) * CHARGE_SPEED
	var dir := (toward.normalized() + g._separation() * 0.25).limit_length()
	var run := dir * minf(speed, toward.length() / delta)
	g._face(toward, delta * 10.0)
	g.velocity.x = run.x
	g.velocity.z = run.z
	return run.length()


func animate(delta: float) -> void:
	if not _bottle or not g.is_alive():
		return
	_lift = move_toward(_lift, float(_bottle.burning()), delta * 6.0)
	var arm: Node3D = g.parts["Arm_R"]
	var goal := arm.global_position + g.global_basis * CARRY.lerp(RAISED, _lift)
	g.reach("Arm_R", goal, _grip)
	_bottle.mesh.global_basis = g.global_basis.orthonormalized().scaled(g.model.scale)


func hit(part: String, _damage: float, _dir: Vector3, _point: Vector3) -> bool:
	if part != "Weapon" or not _bottle:
		return false
	_bottle.by_shot = true
	_bottle.explode()
	return true


func wet() -> void:
	if not _bottle or not _bottle.burning():
		return
	_wet = true
	_bottle.extinguish()
	_ordinary()
	g._leap_cd = maxf(g._leap_cd, 1.5)   # taken aback: no jump the moment the fuse is out


func blinded() -> void:
	wet()


func _limb_shot(part: String) -> void:
	if part != "Arm_R":
		return
	_drop()
	_ordinary()


## No fuse any more: she jumps at him like the others.
func _ordinary() -> void:
	g.leap_range = 4.5 if g.raider else Granny.LEAP_RANGE
	if g.state == Granny.S.ACT:
		g.state = Granny.S.CHASE
		g._state_t = 0.0


## Dead with the bottle: it goes off when she hits the ground (or when it does, torn out of her hand).
func died() -> void:
	if not _bottle or _bottle.spent:
		return
	var bottle := _bottle
	_bottle = null
	bottle.fall(g.parts.has("Arm_R"))


func _drop() -> void:
	if not _bottle:
		return
	var bottle := _bottle
	_bottle = null
	if g.hitboxes.has("Weapon"):
		g.hitboxes["Weapon"].queue_free()
		g.hitboxes.erase("Weapon")
	bottle.drop()
