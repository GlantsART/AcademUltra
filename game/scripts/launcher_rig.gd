extends RefCounted
## The granny with the grenade launcher: how she aims and how she reloads. The tube goes down in front of her with
## its cone on the ground, she takes a grenade from the bag behind her left hip, puts it into the muzzle and
## shoulders the tube again. Her arms are rigid: each one is turned so that the hand meets what it holds.
## Points are in metres of a granny of scale 1, in her own space: -Z forward, +X to her right.
const FX := preload("res://scripts/rescue_fx.gd")
const TIME := 7.5              # the whole reload
const DOWN := [0.15, 1.25]     # the tube leaves the shoulder
const TO_BAG := [0.7, 1.95]    # the left hand
const TO_MUZZLE := [2.05, 3.6]
const PUSH := [3.8, 4.6]       # the grenade goes in
const UP := [5.0, 6.4]
const SEAT := 1.01             # the grenade in the tube, metres ahead of the tube's origin
const OUT := 0.24              # and how far from there it meets the muzzle
const MUZZLE := Vector3(-0.15, 1.13, -0.40)   # the tube on the ground: its mouth and where it points
const LEAN := Vector3(-0.694, 0.72, 0.0)
const BAG_HAND := Vector3(-0.37, 0.72, 0.29)
const HAND := Vector3(0.143, -0.45, -0.169)   # shoulder to palm of the right arm at rest
const GIVE := 0.07             # the shoulder follows a hand that is a little too near or too far

var granny: Granny
var tube: Node3D
var round_mesh: Node3D
var _torso: Node3D
var _rest: Vector3             # the tube on the shoulder, in the torso's space
var _size := 1.0


func _init(g: Granny, launcher: Node3D, grenade: Node3D) -> void:
	granny = g
	tube = launcher
	round_mesh = grenade
	_torso = g.parts["Torso"]
	_rest = tube.position
	_size = g.model.scale.y
	FX.grenade_bag(g).reparent(_torso)


static func _span(age: float, times: Array) -> float:
	return smoothstep(times[0], times[1], age)


## `age`: seconds of the reload, 0: the tube is empty, TIME: loaded and aimed at `aim`.
func pose(age: float, aim: Vector3) -> void:
	if not granny.parts.has("Torso"):
		return
	var body := granny.global_transform.scaled_local(Vector3.ONE * _size)
	var turn := granny.global_basis.orthonormalized()
	var at := _torso.global_transform * _rest
	var aimed := Basis.looking_at(aim - at)
	var low := turn * Basis.looking_at(LEAN)
	var down := _span(age, DOWN) - _span(age, UP)
	# a push of the grenade moves the tube a little as well
	var nudge := 0.025 * smoothstep(4.35, 4.55, age) * (1.0 - smoothstep(4.55, 4.85, age))
	var ground := body * MUZZLE - turn * LEAN * (0.93 + nudge)
	tube.global_transform = Transform3D(Basis(aimed.get_rotation_quaternion().slerp(low.get_rotation_quaternion(), down)),
		at.lerp(ground, down))

	# The right hand: the grip on the shoulder, the wood of the tube on the ground.
	_hold("Arm_R", tube.global_transform * Vector3(0, -0.17, -0.32).lerp(Vector3(0, 0, -0.43), down))

	# The left one: tube - bag - muzzle - tube, around the body and not through it.
	var out := OUT * (1.0 - _span(age, PUSH))
	var seat := tube.global_transform.translated_local(Vector3.FORWARD * (SEAT + out))
	var on_tube := tube.global_transform * Vector3(-0.03, -0.15, -0.36)
	var on_grenade := seat * Vector3(0, 0, -0.12) + turn * Vector3(0, 0, 0.09)
	var bag := body * BAG_HAND
	var target := on_tube
	if age < TO_MUZZLE[0]:
		target = on_tube.bezier_interpolate(body * Vector3(-0.55, 1.0, -0.45), body * Vector3(-0.8, 0.8, 0.0), bag, _span(age, TO_BAG))
	elif age < 4.7:
		target = bag.bezier_interpolate(body * Vector3(-0.8, 0.75, 0.1), body * Vector3(-0.75, 1.2, -0.35), on_grenade, _span(age, TO_MUZZLE))
	else:
		target = on_grenade.lerp(on_tube, smoothstep(4.7, 5.9, age))
	var palm := _hold("Arm_L", target)

	round_mesh.visible = age >= TO_MUZZLE[0]
	if not round_mesh.visible:
		return
	var carried := Basis.looking_at(Vector3.UP, turn.z).get_rotation_quaternion()
	carried = carried.slerp(seat.basis.get_rotation_quaternion(), smoothstep(2.3, 3.5, age))
	var in_hand := palm + Basis(carried) * Vector3(0, 0, 0.12) - turn * Vector3(0, 0, 0.09)
	# it is wider than the bag: grows while the hand draws it out
	var drawn := lerpf(0.4, 1.0, smoothstep(TO_MUZZLE[0], 2.65, age))
	round_mesh.global_transform = Transform3D(Basis(carried).scaled(Vector3.ONE * drawn), in_hand.lerp(seat.origin, smoothstep(3.0, 3.75, age)))


## Turns an arm so that its palm comes to `target`. Returns where the palm really is.
func _hold(arm: String, target: Vector3) -> Vector3:
	if not granny.parts.has(arm):   # shot off
		return target
	var rest: Transform3D = granny.rest[arm]
	var hand := HAND * Vector3(-1 if arm == "Arm_L" else 1, 1, 1)
	var to := _torso.global_transform.affine_inverse() * target - rest.origin
	var dir := to.normalized()
	var shift := dir * clampf(to.length() - hand.length(), -GIVE, GIVE)
	var swing := Quaternion(hand.normalized(), dir)
	granny.parts[arm].transform = Transform3D(Basis(swing) * rest.basis, rest.origin + shift)
	return _torso.global_transform * (rest.origin + shift + dir * hand.length())
