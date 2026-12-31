extends GrannyKind
## Banshchitsa (variant 4). Keeps 12-20 m from him and throws four jars of brine in a high arc.
## The jar in her hand is a target too: a shot there breaks it and knocks her back.

const JarShot := preload("res://scripts/kinds/jar_shot.gd")
const JARS := 4
const NEAR := 12.0           # from here out she throws; closer, only with no room behind her
const FAR := 20.0            # further than this: an ordinary run
const CLOSE := 9.0           # closer than this she backs off at full pace (else at half)
const WINDUP := 0.8          # from the first sound to the throw
const LEAD := 0.5            # s of his walk the aim counts on
const HOLD_MIN := 2.5        # the pause after a throw
const HOLD_MAX := 3.5
const NO_ROOM := 4.0         # s with a roof over the throw: she gives the jars up and runs at him
const SHOW_BEFORE := 0.5     # the jar is back in her hand this long before a windup
const RELEASE_H := 2.1       # height of the release above her feet (the raised hand)
const PALM := Vector3(0.143, -0.45, -0.169)   # right hand on the arm, as Granny.reach
const HITBOX := Vector3(0.2, 0.26, 0.2)

static var _shape: BoxShape3D

var jars := JARS
var throws := 0
var last_windup := 0.0       # s from the start of the windup to the last throw
var done := false            # no jars left (or none to start with): an ordinary granny now

var weapon: MeshInstance3D
var _hitbox: Area3D
var _t := 0.0                # time in the windup
var _cool := 0.0             # s until the next windup may start
var _no_room_t := 0.0
var _throw_t := 0.0          # the arm's swing down after a throw
var _aim_dir := Vector3.FORWARD
var _sway := 0.0
var _stance := 1.0           # which side she stands sideways to the line


func setup() -> void:
	_stance = 1.0 if randf() < 0.5 else -1.0
	weapon = Models.find(g.model, "Weapon") as MeshInstance3D
	if weapon == null or not g.parts.has("Arm_R") or weapon.get_parent() != g.parts["Arm_R"]:
		_finish()
		return
	weapon.position = PALM   # the grip (origin of Weapon) in the palm
	if _shape == null:
		_shape = BoxShape3D.new()
		_shape.size = HITBOX
	var area := Granny._new_hitbox("Weapon")
	area.set_meta("granny", g)
	area.position = JarShot.CENTER
	(area.get_child(0) as CollisionShape3D).shape = _shape
	weapon.add_child(area)
	g.hitboxes["Weapon"] = area
	_hitbox = area
	_hold(false)
	g.leap_range = 0.0


func joined_raid() -> void:
	if not done:
		g.leap_range = 0.0


func chase(delta: float, _goal: Vector3, _dist: float) -> bool:
	# distance and sight are from him, also on a raid route (there the goal is a waypoint)
	if done or g.blinded or g.standoff > 0.0:
		return false
	var p := g.target.global_position
	var to := p - g.global_position
	to.y = 0.0
	var d := to.length()
	if d > FAR or d < 0.05 or not g._clear_to(p):
		return false
	if g._grab(to):
		return true
	var dn := to / d
	var side := Vector3(-dn.z, 0.0, dn.x) * _stance
	var run := g.speed * g.pace * g.slow * g.rally
	var want := Vector3.ZERO
	var stuck := false
	if d < NEAR:
		# back off, facing him; a wall behind: step sideways, or stand and throw
		g._face(dn, delta * 6.0)
		var sp := run * (0.6 if d < CLOSE else 0.3)
		if not _blocked(-dn):
			want = -dn * sp
		elif not _blocked(side):
			want = side * sp
		elif not _blocked(-side):
			want = -side * sp
		else:
			stuck = true
	else:
		# 12-20 m: stands sideways to the line and shuffles
		_sway += delta * 1.3
		g._face(side, delta * 4.0)
		want = side * sin(_sway) * run * 0.1
	if jars > 0 and _cool <= 0.0 and (stuck or d >= NEAR):
		if _arc_ok():
			_no_room_t = 0.0
			_start_windup()
			return true
		_no_room_t += delta
		if _no_room_t > NO_ROOM:
			_finish()
			return false
	g.velocity.x = lerpf(g.velocity.x, want.x, delta * 6.0)
	g.velocity.z = lerpf(g.velocity.z, want.z, delta * 6.0)
	return true


func act(delta: float, _goal: Vector3, _dist: float) -> float:
	if done:
		_cancel()
		return 0.0
	_t += delta
	var to := g.target.global_position - g.global_position
	to.y = 0.0
	if to.length() > 0.01:
		_aim_dir = to.normalized()
		g._face(_aim_dir, delta * 12.0)   # the body turned to him
	g.velocity.x = lerpf(g.velocity.x, 0.0, delta * 10.0)
	g.velocity.z = lerpf(g.velocity.z, 0.0, delta * 10.0)
	if _t >= WINDUP:
		_throw()
	return Vector2(g.velocity.x, g.velocity.z).length()


func hit(part: String, _damage: float, dir: Vector3, point: Vector3) -> bool:
	if part != "Weapon" or done or g.lost.has("Arm_R"):
		return false
	# the jar breaks in her hand: the brine spills, she is knocked back, the jar is spent
	jars -= 1
	_hold(false)
	_cool = randf_range(HOLD_MIN, HOLD_MAX)
	JarShot.spill(point, Vector3.UP, g.target)
	g.knockback(dir, 4.0)
	if jars == 0:
		_finish()
	return true


func animate(delta: float) -> void:
	_cool = maxf(_cool - delta, 0.0)
	_throw_t = maxf(_throw_t - delta, 0.0)
	if g.lost.has("Arm_R") and _hitbox:   # it flies off with the arm and is freed with it
		g.hitboxes.erase("Weapon")
		_hitbox.queue_free()
		_hitbox = null
		_finish()
	if g.state == Granny.S.ACT:
		_aim_arm(g.global_position + Vector3.UP * 2.4 + _aim_dir * 0.25)   # straight up over her head
	elif _throw_t > 0.0:
		_aim_arm(g.global_position + Vector3.UP * 0.6 + _aim_dir * 1.2)   # the swing down after a throw
	if done:
		_hold(false)
	else:
		_hold(jars > 0 and _cool <= SHOW_BEFORE)


## A blind granny does not throw.
func blinded() -> void:
	_finish()


func _start_windup() -> void:
	g.state = Granny.S.ACT
	g._state_t = 0.0
	_t = 0.0
	Audio.play_at("jar_throw", g.global_position + Vector3.UP * 1.5, 0.0)


func _throw() -> void:
	if done or not is_instance_valid(weapon) or not is_instance_valid(Effects.root):
		_cancel()
		return
	var from := weapon.global_transform * JarShot.CENTER
	var aim := _aim(from)
	if not _arc_clear(from, aim["v"], aim["T"]):
		_cancel()   # something is in the way now: the jar stays in her hand
		_cool = 1.0
		return
	var s := JarShot.new()
	Effects.root.add_child(s)
	s.launch(from, aim["v"], aim["T"], g.target, weapon)
	jars -= 1
	throws += 1
	last_windup = _t
	_cool = randf_range(HOLD_MIN, HOLD_MAX)
	_throw_t = 0.35
	_hold(false)
	_cancel()
	if jars == 0:
		_finish()


func _cancel() -> void:
	g.state = Granny.S.CHASE
	g._state_t = 0.0


## No jars left, or the arm is gone, or she is blind: from now on an ordinary granny.
func _finish() -> void:
	done = true
	_hold(false)
	g.leap_range = 4.5 if g.raider else Granny.LEAP_RANGE


## Launch velocity and flight time from `from` to the ground where he will be in LEAD s.
## The flight is 0.9 s, or 1.1 s beyond 16 m; gravity 20.
func _aim(from: Vector3) -> Dictionary:
	var p := g.target
	var land := p.global_position + Vector3(p.velocity.x, 0.0, p.velocity.z) * LEAD
	var to := land - from
	var T := 0.9 if Vector2(to.x, to.z).length() <= 16.0 else 1.1
	return {"v": Vector3(to.x / T, (land.y - from.y + 10.0 * T * T) / T, to.z / T), "T": T}


func _arc_ok() -> bool:
	var from := g.global_position + Vector3.UP * RELEASE_H
	var aim := _aim(from)
	return _arc_clear(from, aim["v"], aim["T"])


## The first half of the arc (up to the top) is free of walls, roofs and beams.
func _arc_clear(from: Vector3, v: Vector3, T: float) -> bool:
	var space := g.get_world_3d().direct_space_state
	var prev := from
	for i in range(1, 7):
		var t := T * 0.5 * i / 6.0
		var p := from + v * t + Vector3.DOWN * (10.0 * t * t)
		var q := PhysicsRayQueryParameters3D.create(prev, p, Game.LAYER_WORLD | Game.LAYER_VEHICLE)
		if not space.intersect_ray(q).is_empty():
			return false
		prev = p
	return true


## Something solid within 1 m in direction dir (horizontal, unit), at her chest or her knees.
func _blocked(dir: Vector3) -> bool:
	for h: float in [0.35, 0.9]:
		var o := g.global_position + Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(o, o + dir, Game.LAYER_WORLD | Game.LAYER_VEHICLE)
		if not g.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return true
	return false


func _aim_arm(target: Vector3) -> void:
	if g.parts.has("Arm_R"):
		g.reach("Arm_R", target)


func _hold(on: bool) -> void:
	if is_instance_valid(weapon):
		weapon.visible = on
	if is_instance_valid(_hitbox):
		(_hitbox.get_child(0) as CollisionShape3D).disabled = not on
