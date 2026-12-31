extends GrannyKind

const LOAD := 0.72
const LIMIT := 340.0
const RIGHT_GRIP := Vector3(-0.062, 0.264, -0.352)
const LEFT_GRIP := Vector3(-0.062, -0.264, 0.352)
const PALM := Vector3(0.138, -0.437, -0.21)
const ROLL := 2.498092  # Turn the upper handle to her right.
const JUMPS := [Granny.S.WINDUP, Granny.S.LEAP, Granny.S.PREP, Granny.S.VAULT]

static var _shapes: Dictionary[String, BoxShape3D] = {}

var _basin: Node3D
var _area: Area3D
var _damage := 0.0
var _clang := 0.0
var _kick := 0.0
var _lift := 0.0
var _lower := 0.0


func setup() -> void:
	_basin = Models.find(g.model, "Weapon")
	if not _basin:
		return
	_basin.reparent(g.parts.Torso)
	# The original bounds include child meshes: the basin on the arm, arms and head on the torso.
	var box := Models.bounds((g.parts.Torso as MeshInstance3D).mesh)
	g.boxes.Torso = box
	_box("Torso", box.size - Vector3(0, 0.05, 0), box.get_center() - Vector3.UP * 0.025)
	g.boxes.Arm_R = Models.bounds((g.parts.Arm_R as MeshInstance3D).mesh)
	for arm: String in ["Arm_L", "Arm_R"]:
		var palm := PALM
		if arm == "Arm_L":
			palm.x = -palm.x
		_box(arm, Vector3(0.17, 0.61, 0.18), palm * 0.5)
		g.hitboxes[arm].get_child(0).basis = Basis(Quaternion(Vector3.DOWN, palm.normalized()))
	_area = Granny._new_hitbox("Weapon")
	_area.set_meta("granny", g)
	g.hitboxes.Weapon = _area
	_basin.add_child(_area)
	_area.rotation.x = -ROLL
	_box("Weapon", Vector3(0.14, 0.65, 0.51), Vector3.ZERO)
	g.limb_shot.connect(_limb_shot)
	g.speed *= LOAD
	_guard()
	animate(0.0)


func _box(part: String, size: Vector3, center: Vector3) -> void:
	if not _shapes.has(part):
		var shape := BoxShape3D.new()
		shape.size = size
		_shapes[part] = shape
	var cs := g.hitboxes[part].get_child(0) as CollisionShape3D
	cs.shape = _shapes[part]
	cs.position = center


func _guard() -> void:
	g.leap_range = 3.5
	g.windup_time = 0.55


func joined_raid() -> void:
	if _basin:
		if g.steroid:  # Only a heavy raider gets a new speed.
			g.speed *= LOAD
		_guard()


func hit(part: String, damage: float, dir: Vector3, point: Vector3) -> bool:
	if part != "Weapon" or not _basin:
		return false
	if _clang <= 0.0:
		Audio.play_at(Audio.pick("basin_clang", 2), point)
		_clang = 0.08
	Effects.sparks(point, -dir)
	_kick = 1.0
	_damage += damage
	if damage >= 130.0 or _damage >= LIMIT:
		_drop()
	return true


func _limb_shot(_part: String) -> void:
	if not g.parts.has("Arm_R") and not g.parts.has("Arm_L"):
		_drop()


func blinded() -> void:
	_drop()


func died() -> void:
	_drop()


func _drop() -> void:
	if not _basin:
		return
	g.limb_shot.disconnect(_limb_shot)
	g.hitboxes.erase("Weapon")
	_basin.remove_child(_area)
	_area.queue_free()   # not at once: the laser goes through a list of the hitboxes it met
	Audio.play_at("basin_drop", _basin.global_position)
	var torso := _basin.get_parent()
	var push := g.velocity * 0.5 + g.global_basis * Vector3(2, 3, -2)
	if not Effects.make_debris(_basin, push):
		_basin.queue_free()
	_basin = null
	# Shatter and run_over made the torso debris before died(), with the basin still attached.
	if torso.get_parent() is RigidBody3D:
		var cs := torso.get_parent().get_child(0) as CollisionShape3D
		var box: AABB = g.boxes.Torso
		cs.position = box.get_center()
		(cs.shape as BoxShape3D).size = box.size
	if g.legs_left() > 0:  # Crawling has its own fixed speed.
		g.speed /= LOAD
	g.leap_range = 4.5 if g.raider else Granny.LEAP_RANGE
	g.windup_time = 0.52 if g.raider else 0.32


func animate(delta: float) -> void:
	if not _basin or not g.is_alive():
		return
	_clang -= delta
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	var idle := g.state == Granny.S.WANDER or g.state == Granny.S.AMBUSH
	var crawl := g.legs_left() == 0
	_lift = move_toward(_lift, 0.0 if idle or crawl else 1.0, delta / 0.3)
	_lower = move_toward(_lower, 1.0 if g.state in JUMPS else 0.0, delta * 8.0)
	var lift := smoothstep(0.0, 1.0, _lift)
	var lean := clampf(g.parts.Torso.basis.z.y, 0.0, 0.45)
	var one := float(g.lost.has("Arm_L")) - float(g.lost.has("Arm_R"))
	var shake := _kick * sin(_kick * TAU)
	var wobble := 0.11 * sin(g._phase * 1.7) if _damage >= LIMIT * 0.5 else 0.0
	var height := 0.32 + lean * 0.33 - absf(one) * 0.24
	var at := Vector3(-one * 0.12, lerpf(height, 0.06, _lower), -0.43)
	at.z += shake * 0.035
	var pitch := lean * 0.5 + shake * 0.12
	if g.state == Granny.S.LEAP:
		pitch += 0.4
		at.y -= 0.08
	var tilt := Basis.from_euler(Vector3(pitch, one * 0.18, one * 0.52 + wobble))
	var front := tilt * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, ROLL)
	_basin.transform = Transform3D(front, at)
	if lift < 1.0:
		var side := -1.0 if one < 0.0 else 1.0
		var low := Vector3(side * 0.42, -0.39, 0.16 if crawl else 0.12)
		if not crawl:
			low += Vector3(0, 0.34, -0.34) * clampf(-g.model.position.y / Granny.SIT_DROP, 0.0, 1.0)
		# Mirror the grip on the other side if the right arm is gone.
		var rest := Basis.IDENTITY if side > 0.0 else Basis(Vector3.LEFT, Vector3(0, 0.28, 0.96), Vector3(0, 0.96, -0.28))
		_basin.transform = Transform3D(rest, low).interpolate_with(_basin.transform, lift)
		_basin.position += Vector3(side * 0.13, 0, -0.23) * sin(PI * lift)
	_hold("Arm_R", RIGHT_GRIP, 1.0)
	_hold("Arm_L", LEFT_GRIP, 1.0 if one < 0.0 else lift)


func _hold(arm: String, grip: Vector3, weight: float) -> void:
	if not g.parts.has(arm) or weight == 0.0:
		return
	var node := g.parts[arm]
	var pose := node.transform
	var target := _basin.to_global(grip)
	var palm := g.reach(arm, target, PALM)
	var shift := (target - palm).limit_length(0.055)
	node.global_position += shift
	if weight == 1.0 and _lift < 1.0:
		_basin.global_position += palm + shift - target
	if weight < 1.0:
		node.transform = pose.interpolate_with(node.transform, weight)
