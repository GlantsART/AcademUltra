extends RefCounted
## The left hand of a two-handed gun: on the fore-end (it follows the pump), and through the reloads.
## Transforms are in the space of the gun model; "view" is the space of Weapons, i.e. of the camera.
## The fingers are shape keys of Hand_L (Shell, Push, Mag; none = the grip), see blender/scripts/common_weapons.py.

const POSES: Array[String] = ["Shell", "Push", "Mag"]
const GRIP := Vector3.ZERO           # weights of POSES
const SHELL := Vector3(1, 0, 0)
const PUSH := Vector3(0, 1, 0)
const MAG := Vector3(0, 0, 1)
## The wrist in the hand's space for the grip and what each pose adds to it; the sleeve starts there.
const WRIST := Vector3(-0.043, -0.035, 0.043)
const WRIST_SHELL := Vector3(-0.003, -0.015, 0.023)
const WRIST_PUSH := Vector3(-0.007, -0.037, 0.019)
const WRIST_MAG := Vector3(-0.035, 0.023, -0.015)
const FOREARM := 0.42
const ELBOW_FOLLOW := 0.45           # how much of the hand's way the elbow makes

## Shotgun, seconds. The cartridges go in one by one, each cycle is pocket - port - push - pocket.
const SHELL_IN := 0.28
const SHELL_CYCLE := 0.38
const SHELL_OUT := 0.30
const SHELL_SEATED := 0.74           # part of the cycle: the cartridge counts from here on
const SHELL_FREE := 0.84             # and here the hand has left the port
const SHELL_AIM := 0.45              # up to here an interrupted cycle is simply dropped
const SHELL_SOUND := 0.52            # the scrape begins, the latch clicks when the cartridge is seated
## AK, seconds.
const AK_GRAB := 0.28
const AK_UNLOCK := 0.34
const AK_ROCKED := 0.48
const AK_POCKET := 0.74
const AK_FRESH := 0.82
const AK_LUG := 1.12
const AK_SEATED := 1.25
const AK_LET_GO := 1.33
const AK_TIME := 1.8
const AK_IN_LEAD := 0.19             # ak_mag_in: from its start to the click of the latch

const SHELL_GUN_POS := Vector3(-0.03, 0.05, 0.10)
const SHELL_GUN_ROT := Vector3(0.16, 0.52, -1.18)
const AK_GUN_POS := Vector3(-0.03, 0.06, 0.06)
const AK_GUN_ROT := Vector3(0.22, 0.24, -0.38)
const SHELL_POCKET := Vector3(-0.13, -0.43, -0.44)   # view space, below the picture
const MAG_POCKET := Vector3(-0.17, -0.55, -0.44)

const PORT := Vector3(0, 0.032, -0.086)        # the cartridge's brass when it lies in the port
const TUBE := Vector3(0, 0.032, -0.153)        # and when it is in the tube
const LUG := Vector3(0, 0.045, -0.141)         # the magazine turns about its front lug
const MAG_HOLD := Vector3(0, -0.092, -0.012)   # the hand on the magazine, from the magazine's origin
const MAG_HOLD_TILT := 1.95

var gun: Node3D
var hand: Node3D
var sleeve: Node3D
var item: Node3D       # the cartridge or the magazine
var top_round: Node3D  # the upper cartridge of the magazine
var _mesh: MeshInstance3D
var _keys: Array[int] = []
var _rest: Transform3D
var _item_rest: Transform3D
var _elbow: Vector3    # view space
var _wrist_rest: Vector3
var _fingers := GRIP
var _from: Transform3D # where an ending reload took the hand from
var _from_fingers := GRIP


func _init(model: Node3D) -> void:
	gun = model
	hand = Models.find_prefix(model, "Hand_L")
	sleeve = Models.find_prefix(model, "Sleeve_L")
	item = Models.find_prefix(model, "Shell")
	if item:
		item.hide()
	else:
		item = Models.find_prefix(model, "Magazine")
		top_round = Models.find_prefix(model, "Round")
		if item:
			_item_rest = item.transform
			if top_round:
				top_round.reparent(item)
	if hand:
		_rest = hand.transform
		_mesh = hand as MeshInstance3D
	if _mesh:
		for pose in POSES:
			_keys.append(_mesh.find_blend_shape_by_name(pose))
	if sleeve:
		_wrist_rest = gun.transform * (_rest * WRIST)
		_elbow = _wrist_rest + (gun.basis.orthonormalized() * sleeve.basis.z).normalized() * FOREARM * gun.scale.x


## False for the stand-in models without a jointed hand.
func ready() -> bool:
	return sleeve != null and item != null and _keys.size() == POSES.size() and not _keys.has(-1)


func show_hand(on: bool) -> void:
	if hand:
		hand.visible = on
	if sleeve:
		sleeve.visible = on


func reset() -> void:
	if item and top_round:
		item.transform = _item_rest
		item.show()
		top_round.show()
	elif item:
		item.hide()
	hold()


## The hand on the fore-end, moved along with the pump.
func hold(pump := Vector3.ZERO) -> void:
	if hand:
		_place(_rest.translated(pump), GRIP)


func shell_gun(weight: float) -> Array[Vector3]:
	return [SHELL_GUN_POS * weight, SHELL_GUN_ROT * weight]


## The hand is turned about the cartridge so that the palm, not its back, is towards the player.
## Time from the start of the reload; the gun has to be in its place already.
func load_shell(t: float) -> void:
	var pocket := _pocket(SHELL_POCKET, Vector3(0.5, -0.2, -0.2))
	if t < SHELL_IN:
		item.hide()
		_track(t / SHELL_IN, [
			[0.0, _rest, GRIP],
			[0.35, _at(_rest.origin + Vector3(-0.05, -0.06, 0.05), Vector3(0.1, 0, 0)), GRIP],
			[1.0, pocket, SHELL]])
		return
	var p := fposmod(t - SHELL_IN, SHELL_CYCLE) / SHELL_CYCLE
	var lift := _track(p, [
		[0.0, pocket, SHELL],
		[0.38, _at(Vector3(-0.012, -0.046, -0.056), Vector3(0.42, -0.10, 1.0)), SHELL],
		[0.58, _at(PORT + Vector3(0, -0.012, 0.004), Vector3(0.16, 0, 0.8)), SHELL * 0.4 + PUSH * 0.6],
		[0.64, _at(PORT, Vector3(0, 0, 0.6)), PUSH],
		[0.76, _at(TUBE, Vector3(0, 0, 0.4)), PUSH],
		[SHELL_FREE, _at(Vector3(-0.02, -0.045, -0.125), Vector3(0.12, 0, 0.4)), PUSH],
		[1.0, pocket, SHELL]])
	item.visible = p < 0.76
	item.transform = lift


## The gun goes with every cartridge a little: up and forward under the thumb.
static func shell_nudge(t: float) -> float:
	if t < SHELL_IN:
		return 0.0
	var p := fposmod(t - SHELL_IN, SHELL_CYCLE) / SHELL_CYCLE
	return sin(clampf((p - 0.52) / 0.36, 0.0, 1.0) * PI)


## Call once when the loading ends, then let_go() with the share of the way back.
func leave() -> void:
	_from = hand.transform
	_from_fingers = _fingers
	item.hide()


func let_go(p: float) -> void:
	_track(p, [
		[0.0, _from, _from_fingers],
		[0.5, _at(_from.origin.lerp(_rest.origin, 0.55) + Vector3(-0.035, -0.045, 0), Vector3(0.08, 0, 0)), _from_fingers * 0.3],
		[1.0, _rest, GRIP]])


func ak_gun(t: float) -> Array[Vector3]:
	var w := smoothstep(0.0, 0.32, t) * (1.0 - smoothstep(AK_LET_GO, AK_TIME - 0.02, t))
	var pos := AK_GUN_POS * w
	var rot := AK_GUN_ROT * w
	# the magazine takes the gun along when it breaks loose and when it snaps in
	var pull := _bump(t, AK_UNLOCK, 0.20)
	var snap := _bump(t, AK_SEATED - 0.05, 0.20)
	pos.y += snap * 0.012 - pull * 0.012
	rot += Vector3(0.035 * snap - 0.035 * pull, 0, 0.05 * snap - 0.04 * pull)
	return [pos, rot]


func change_magazine(t: float, was_empty: bool) -> void:
	var pocket := _pocket(MAG_POCKET, Vector3(0.3, 0.0, -0.3))
	var mag_pocket := pocket * _hold().affine_inverse()
	var mag := _item_rest
	if t < AK_POCKET:
		mag = _path(t, [
			[AK_UNLOCK, _item_rest],
			[AK_ROCKED, _rocked(0.42)],
			[AK_ROCKED + 0.09, _rocked(0.50).translated(Vector3(-0.015, -0.075, -0.01))],
			[AK_POCKET, mag_pocket]])
	elif t < AK_SEATED:
		mag = _path(t, [
			[AK_FRESH, mag_pocket],
			[AK_LUG - 0.10, _rocked(0.55).translated(Vector3(-0.015, -0.075, -0.012))],
			[AK_LUG, _rocked(0.42)],
			[AK_SEATED, _item_rest]])
	item.transform = mag
	if top_round:
		top_round.visible = t >= (AK_POCKET + AK_FRESH) * 0.5 or not was_empty
	var held := mag * _hold()
	if t < AK_GRAB:
		_track(t / AK_GRAB, [
			[0.0, _rest, GRIP],
			[0.45, _at(Vector3(-0.055, -0.020, -0.225), Vector3(0.75, 0, 0)), MAG * 0.5],
			[1.0, held, MAG]])
	elif t < AK_LET_GO:
		_place(held, MAG)
	else:
		_track((t - AK_LET_GO) / 0.30, [
			[0.0, held, MAG],
			[0.5, _at(Vector3(-0.060, -0.020, -0.215), Vector3(0.75, 0, 0)), MAG * 0.5],
			[1.0, _rest, GRIP]])


static func _bump(t: float, from: float, length: float) -> float:
	return sin(clampf((t - from) / length, 0.0, 1.0) * PI)


static func _at(pos: Vector3, rot: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)


static func _hold() -> Transform3D:
	return _at(MAG_HOLD, Vector3(MAG_HOLD_TILT, 0, 0))


## The magazine swung forward about its front lug.
func _rocked(angle: float) -> Transform3D:
	return Transform3D(Basis(), LUG) * Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO) * Transform3D(Basis(), -LUG) * _item_rest


func _pocket(pos: Vector3, rot: Vector3) -> Transform3D:
	return Transform3D(gun.basis.orthonormalized().inverse() * Basis.from_euler(rot), gun.transform.affine_inverse() * pos)


## A smooth way through the keys [time, transform, ...]: no stop in between, a soft start and end.
static func _path(t: float, keys: Array) -> Transform3D:
	var n := keys.size()
	if t <= float(keys[0][0]):
		return keys[0][1]
	for i in range(1, n):
		var t1 := float(keys[i][0])
		if t > t1:
			continue
		var t0 := float(keys[i - 1][0])
		var k := (t - t0) / (t1 - t0)
		var a: Transform3D = keys[i - 1][1]
		var b: Transform3D = keys[i][1]
		var d := t1 - t0
		# speeds at both ends of the piece, limited so that short pieces do not overshoot
		var va := Vector3.ZERO if i == 1 else _speed(keys, i - 1) * d
		var vb := Vector3.ZERO if i == n - 1 else _speed(keys, i) * d
		var reach := a.origin.distance_to(b.origin) * 1.5
		va = va.limit_length(reach)
		vb = vb.limit_length(reach)
		var k2 := k * k
		var k3 := k2 * k
		var pos := a.origin * (2 * k3 - 3 * k2 + 1) + va * (k3 - 2 * k2 + k) + b.origin * (3 * k2 - 2 * k3) + vb * (k3 - k2)
		var turn := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), smoothstep(0.0, 1.0, k))
		return Transform3D(Basis(turn), pos)
	return keys[n - 1][1]


static func _speed(keys: Array, i: int) -> Vector3:
	return ((keys[i + 1][1] as Transform3D).origin - (keys[i - 1][1] as Transform3D).origin) / (float(keys[i + 1][0]) - float(keys[i - 1][0]))


func _track(t: float, keys: Array) -> Transform3D:
	var x := _path(t, keys)
	var fingers: Vector3 = keys[-1][2]
	for i in range(1, keys.size()):
		if t <= float(keys[i][0]):
			fingers = (keys[i - 1][2] as Vector3).lerp(keys[i][2], smoothstep(float(keys[i - 1][0]), float(keys[i][0]), t))
			break
	_place(x, fingers)
	return x


func _place(x: Transform3D, fingers: Vector3) -> void:
	hand.transform = x
	if not sleeve:
		return
	if fingers != _fingers:
		_fingers = fingers
		for i in _keys.size():
			if _keys[i] >= 0:
				_mesh.set_blend_shape_value(_keys[i], fingers[i])
	var wrist := x * (WRIST + WRIST_SHELL * fingers.x + WRIST_PUSH * fingers.y + WRIST_MAG * fingers.z)
	var elbow := _elbow + (gun.transform * wrist - _wrist_rest) * ELBOW_FOLLOW
	var away := wrist - gun.transform.affine_inverse() * elbow
	var up := gun.basis.orthonormalized().inverse() * Vector3.UP
	if away.normalized().cross(up).length_squared() > 0.001:
		sleeve.transform = Transform3D(Basis.looking_at(away, up), wrist)
