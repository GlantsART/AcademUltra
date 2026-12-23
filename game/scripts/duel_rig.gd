extends RefCounted
## The champion's fighting body. Her GLB limbs are rigid, so they are cut along their own edge loops
## into joints (waist, elbows, knees, ankles) and get fists. A punch then travels as a real one does:
## foot -> hips -> chest -> shoulder -> elbow -> fist, and the fist lands exactly when the rules
## (duel.gd) say so. All poses are in the model's space: -Z is forward, +X is her right.
const Duel := preload("res://scripts/duel.gd")
const M := Duel.Move

## Pose channels. Every pose is one PackedVector3Array.
enum { HIP, PELVIS, CHEST, HEAD, FIST_L, FIST_R, ARM_L, ARM_R, FOOT_L, FOOT_R, HEEL, TURN, COUNT }
# HIP: shift of the pelvis. PELVIS, CHEST: euler, the chest on top of the pelvis. HEAD: euler, independent
# of the torso, because her eyes stay on Anton. FIST: from the shoulder line, in chest space.
# ARM: x elbow raised, y palm down, z aimed at Anton. FOOT: on the ground. HEEL: xy raised heels,
# z sole of the kicking foot. TURN: xy yaw of the feet.

## How much earlier than the fist a channel arrives, seconds. This is what makes the blow whole.
const LEAD := [0.045, 0.045, 0.022, 0.0, 0.0, 0.0, 0.0, 0.0, 0.055, 0.045, 0.045, 0.045]

const WAIST := Vector3(0, 0.877, 0.048)
const SHOULDERS := Vector3(0, 1.132, 0.038)
const ELBOW := Vector3(0.266, 0.952, 0.015)
const WRIST := Vector3(0.312, 0.80, -0.086)
const KNEE_Y := 0.432
const ANKLE_Y := 0.09
const UPPER := 0.255          # elbow and wrist lengths of a grown-up: the GLB sleeve is shorter
const LOWER := 0.235
const FIST := 0.06            # wrist to the middle of the fist
const TOE := Vector3(0, -0.08, -0.115)   # the ball of the foot from the ankle: heels rise around it
const STOP := 0.36            # m from the eye where the fist stops
const SKIN := Color("d9ae91")
const NAIL := Color("d6be94")
const KNUCKLE := Color("c98775")
const BLOOD := Color("9a0f0f")
const EXTENDED := 0.94        # of the arm at the moment of contact: straight, but not locked

var granny: Granny
var shown := PackedVector3Array()
var _from := PackedVector3Array()
var _action := -1
var _age := 0.0
var _clock := 0.0
var _phase := 0.0
var _stride := Vector3.ZERO
var _walk := 0.0
var _side := 1.0
var _power := 1.0
var _aim := Vector3(0, 1.4, -1.2)
var _lunge := 0.0
var _chest: MeshInstance3D
var _fore: Array[MeshInstance3D] = []
var _shin: Array[MeshInstance3D] = []
var _foot: Array[MeshInstance3D] = []
var _rest_arm: Array[Basis] = []    # rest directions of the four arm bones: L upper, L lower, R upper, R lower
var _rest_leg: Array[Basis] = []
var _leg_len: Array[Vector2] = []
var _ankle: Array[Vector3] = []
var _material: StandardMaterial3D
var _coat := ShaderMaterial.new()

var _stance := _key(Vector3(0, -0.07, 0.0), Vector3(-0.10, -0.42, 0), Vector3(-0.12, -0.16, 0), Vector3.ZERO,
	Vector3(-0.08, 0.08, -0.36), Vector3(0.07, 0.09, -0.21), Vector3(0.12, 0.25, 0), Vector3(0.12, 0.25, 0),
	Vector3(-0.12, 0, -0.17), Vector3(0.15, 0, 0.17), Vector3(0, 0.35, 0), Vector3(-0.05, -0.55, 0))


func _init(g: Granny) -> void:
	granny = g
	_build()
	shown = _akimbo()
	_from = shown
	_apply(shown)


# ---------------------------------------------------------------- poses

## Fists are written as seen from outside, then turned into the space of the rotated chest.
static func _key(hip: Vector3, pelvis: Vector3, chest: Vector3, head: Vector3, fist_l: Vector3, fist_r: Vector3,
		arm_l: Vector3, arm_r: Vector3, foot_l: Vector3, foot_r: Vector3, heel := Vector3.ZERO, turn := Vector3.ZERO) -> PackedVector3Array:
	var yaw := pelvis.y + chest.y
	return PackedVector3Array([hip, pelvis, chest, head, fist_l.rotated(Vector3.UP, -yaw), fist_r.rotated(Vector3.UP, -yaw),
		arm_l, arm_r, foot_l, foot_r, heel, turn])


## Hands on hips while Anton talks.
func _akimbo() -> PackedVector3Array:
	var s := sin(_clock * 1.7)
	return _key(Vector3(0.012 * s, 0, 0), Vector3(0.03, 0.04 * s, 0.02 * s), Vector3(0.05, 0.05 * s, 0.015 * s),
		Vector3(0.10 + 0.05 * sin(_clock * 3.1), 0.08 * s, -0.10 * s),
		Vector3(-0.235, -0.27, -0.03), Vector3(0.235, -0.27, -0.03), Vector3(1.0, 0.6, 0), Vector3(1.0, 0.6, 0),
		Vector3(-0.14, 0, -0.02), Vector3(0.14, 0, 0.02), Vector3.ZERO, Vector3(0.25, -0.25, 0))


func _block() -> PackedVector3Array:
	return _key(Vector3(0, -0.12, 0.04), Vector3(-0.12, -0.26, 0), Vector3(-0.22, -0.02, 0), Vector3(-0.16, 0, 0),
		Vector3(-0.085, 0.20, -0.25), Vector3(0.075, 0.21, -0.23), Vector3(0.0, 0.0, 0), Vector3(0.0, 0.0, 0),
		Vector3(-0.13, 0, -0.17), Vector3(0.15, 0, 0.17), Vector3(0, 0.3, 0), Vector3(-0.05, -0.5, 0))


# Left straight: the lead shoulder first goes back, then shoots forward together with the step.
func _jab_load() -> PackedVector3Array:
	return _key(Vector3(0.04, -0.11, 0.07), Vector3(-0.02, -0.16, -0.02), Vector3(-0.05, 0.20, -0.07), Vector3(-0.04, 0, -0.05),
		Vector3(-0.27, 0.05, -0.06), Vector3(0.08, 0.13, -0.22), Vector3(0.45, 0.2, 0), Vector3(0.05, 0.1, 0),
		Vector3(-0.12, 0, -0.17), Vector3(0.15, 0, 0.18), Vector3(0.45, 0, 0), Vector3(-0.05, -0.55, 0))


func _jab_hit() -> PackedVector3Array:
	return _key(Vector3(-0.02, -0.08, -0.05 - _lunge), Vector3(-0.17, -0.62, 0), Vector3(-0.15, -0.52, 0.05), Vector3(-0.10, 0, 0.06),
		Vector3(-0.05, 0.20, -0.5), Vector3(0.05, 0.12, -0.19), Vector3(0.55, 1, 1), Vector3(0.05, 0.1, 0),
		Vector3(-0.10, 0, -0.24 - _lunge), Vector3(0.15, 0, 0.19 - _lunge * 0.8), Vector3(0, 0.8, 0), Vector3(-0.15, -0.35, 0))


# Right cross: the whole body winds up over the rear leg...
func _heavy_load(t: float) -> PackedVector3Array:
	var shake := 0.012 * sin(_clock * 43.0) * smoothstep(0.55, 1.0, t)
	return _key(Vector3(0.06, -0.11 - 0.05 * t, 0.09), Vector3(0.0, -0.66 - 0.16 * t, -0.03), Vector3(0.02, -0.40 - 0.16 * t, -0.10),
		Vector3(-0.08, 0, -0.08), Vector3(-0.10, 0.10, -0.42),
		Vector3(0.20 + shake, 0.13 + shake, 0.20 + 0.06 * t), Vector3(0.15, 0.6, 0), Vector3(0.85, 0.3, 0),
		Vector3(-0.12, 0, -0.20), Vector3(0.17, 0, 0.23), Vector3(0.35, 0, 0), Vector3(-0.05, -0.8, 0))


# ...and unwinds: the rear heel turns out, the hips open, the shoulder follows the fist.
func _heavy_hit() -> PackedVector3Array:
	return _key(Vector3(-0.04, -0.09, -0.08 - _lunge), Vector3(-0.20, 0.34, 0), Vector3(-0.18, 0.62, -0.06), Vector3(-0.12, 0, -0.10),
		Vector3(-0.10, 0.10, -0.17), Vector3(0.05, 0.2, -0.5), Vector3(0.05, 0.1, 0), Vector3(0.75, 1, 1),
		Vector3(-0.13, 0, -0.24 - _lunge), Vector3(0.14, 0, 0.20 - _lunge * 0.8), Vector3(0, 1, 0), Vector3(-0.1, 0.1, 0))


func _heavy_follow() -> PackedVector3Array:
	return _key(Vector3(-0.07, -0.17, -0.12 - _lunge), Vector3(-0.26, 0.44, 0.03), Vector3(-0.26, 0.84, 0.10), Vector3(-0.10, 0.15, 0),
		Vector3(-0.12, 0.10, -0.15), Vector3(-0.22, -0.03, -0.40), Vector3(0.05, 0.1, 0), Vector3(0.7, 1, 0),
		Vector3(-0.13, 0, -0.24 - _lunge), Vector3(0.14, 0, 0.12 - _lunge * 0.8), Vector3(0, 1, 0), Vector3(-0.1, 0.15, 0))


func _kick_chamber() -> PackedVector3Array:
	return _key(Vector3(-0.07, -0.02, 0.0), Vector3(0.10, -0.10, 0.04), Vector3(-0.02, -0.12, 0.03), Vector3(-0.05, 0, 0),
		Vector3(-0.12, 0.09, -0.32), Vector3(0.12, 0.05, -0.20), Vector3(0.15, 0.25, 0), Vector3(0.3, 0.25, 0),
		Vector3(-0.08, 0, 0.0), Vector3(0.08, 0.36, -0.13), Vector3(0, 0, 0.35), Vector3(0.2, 0, 0))


func _kick_hit() -> PackedVector3Array:
	var reach := clampf(-_aim.z - 0.12, 0.55, 1.35)
	return _key(Vector3(-0.07, -0.05, -0.10 - _lunge), Vector3(0.36, 0.30, 0.04), Vector3(-0.06, 0.10, 0.02), Vector3(0.02, 0, 0),
		Vector3(-0.16, 0.05, -0.30), Vector3(0.27, -0.13, -0.17), Vector3(0.3, 0.25, 0), Vector3(0.3, 0.4, 0),
		Vector3(-0.08, 0, -0.03 - _lunge), Vector3(0.05, 0.66, -reach), Vector3(0.5, 0, 1.0), Vector3(0.45, 0, 0))


## Slip under the punch. The right hand is already cocked: a counter starts from here.
func _dodge() -> PackedVector3Array:
	var d := _side
	return _key(Vector3(d * 0.13, -0.17, 0.0), Vector3(-0.12, -0.50, -d * 0.16), Vector3(-0.22, -0.32, -d * 0.30), Vector3(-0.08, 0, -d * 0.22),
		Vector3(-0.10, 0.12, -0.27), Vector3(0.12, 0.08, -0.08), Vector3(0.05, 0.1, 0), Vector3(0.35, 0.2, 0),
		Vector3(-0.15 + d * 0.05, 0, -0.16), Vector3(0.17 + d * 0.05, 0, 0.17), Vector3(0.3, 0.6, 0), Vector3(-0.05, -0.5, 0))


## The head snaps first, the shoulders and loose arms trail behind it.
func _hurt() -> PackedVector3Array:
	var d := _side
	var full := _key(Vector3(-d * 0.03, -0.09, 0.17), Vector3(0.16, -0.30 + d * 0.16, 0), Vector3(0.30, -0.05 + d * 0.36, d * 0.12), Vector3(0.50, d * 0.60, d * 0.16),
		Vector3(-0.30, -0.02, -0.24), Vector3(0.30, -0.08, -0.12), Vector3(0.45, 0.6, 0), Vector3(0.5, 0.6, 0),
		Vector3(-0.12, 0, -0.12), Vector3(0.16, 0, 0.27), Vector3(0.0, 0.1, 0), Vector3(-0.05, -0.6, 0))
	return _mix(_stance, full, _power)


func _limp() -> PackedVector3Array:
	return _key(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(0.0, 0.35, 0), Vector3(-0.60, -0.12, 0.04), Vector3(0.58, 0.06, 0.04),
		Vector3(0.7, 0.3, 0), Vector3(0.7, 0.3, 0), Vector3(-0.15, 0, 0.0), Vector3(0.17, 0, 0.0), Vector3.ZERO, Vector3(0.4, -0.5, 0))


static func _mix(a: PackedVector3Array, b: PackedVector3Array, t: float) -> PackedVector3Array:
	var out := a.duplicate()
	for i in COUNT:
		out[i] = a[i].lerp(b[i], t)
	return out


## Play poses at given times. `hit` is the index of the blow: that stretch accelerates into the target
## and each channel arrives with its own lead over the fist.
func _play(times: Array, poses: Array, hit := -1) -> PackedVector3Array:
	var out := shown.duplicate()
	for c in COUNT:
		var k := 1
		var lead: float = LEAD[c] if hit > 0 else 0.0
		var t0: float = times[0]
		var t1 := 0.0
		while true:
			t1 = times[k] - (lead if k == hit else 0.0)
			if _age < t1 or k == times.size() - 1:
				break
			t0 = t1
			k += 1
		var t := clampf((_age - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0)
		if k == hit:
			t = pow(t, 1.9)                  # fastest at the moment of contact
		elif k == hit + 1 and hit > 0:
			t = 1.0 - (1.0 - t) * (1.0 - t)  # and spends itself afterwards
		else:
			t = t * t * (3.0 - 2.0 * t)
		out[c] = (poses[k - 1][c] as Vector3).lerp(poses[k][c], t)
	return out


# ---------------------------------------------------------------- driving

func talk(dt: float) -> void:
	_clock += dt
	shown = _akimbo()
	_apply(shown)


## `walk`: her world velocity. `eye`: where Anton's face is.
func fight(f: Duel.Fighter, dt: float, walk: Vector3, eye: Vector3) -> void:
	_clock += dt
	if f.action != _action or f.age < _age:
		_from = shown
		_action = f.action
		if f.action == M.STUN:
			_side = -_side
			_power = 1.0 if f.duration > 0.3 else 0.68
	_age = f.age
	var model := granny.model
	var moving := model.global_basis.inverse() * walk
	if f.action == M.DODGE and absf(moving.x) > 0.3:
		_side = signf(moving.x)
	_aim = model.to_local(eye)
	_aim -= (_aim - SHOULDERS).normalized() * STOP / model.global_basis.get_scale().y
	_aim.y -= 0.13
	_lunge = 0.0
	match f.action:
		M.JAB: _lunge = _step_in(_jab_hit(), 0)
		M.HEAVY, M.COUNTER: _lunge = _step_in(_heavy_hit(), 1)
		M.KICK: _lunge = clampf(-_aim.z - 0.95, 0.0, 0.5)

	var w := f.windup
	var pose: PackedVector3Array
	match f.action:
		M.GUARD:
			pose = _play([0.0, 0.11], [_from, _block()])
		M.CHARGE:
			var t := minf(f.age / Duel.CHARGE_TIME, 1.0)
			pose = _play([0.0, 0.42], [_from, _heavy_load(t)])
		M.JAB:
			pose = _play([0.0, maxf(w - 0.13, 0.01), w, w + 0.07, f.duration], [_from, _jab_load(), _jab_hit(), _jab_hit(), _stance], 2)
		M.HEAVY:
			pose = _play([0.0, w, w + 0.16, w + 0.27, f.duration], [_from, _heavy_hit(), _heavy_follow(), _heavy_follow(), _stance], 1)
		M.COUNTER:
			pose = _play([0.0, w, w + 0.13, f.duration], [_from, _heavy_hit(), _heavy_follow(), _stance], 1)
		M.KICK:
			pose = _play([0.0, maxf(w - 0.15, 0.01), w, w + 0.09, w + 0.27, f.duration],
				[_from, _kick_chamber(), _kick_hit(), _kick_hit(), _kick_chamber(), _stance], 2)
		M.DODGE:
			pose = _play([0.0, 0.08, 0.17, f.duration], [_from, _dodge(), _dodge(), _stance])
		M.STUN:
			pose = _play([0.0, 0.06, 0.09, f.duration + 0.06], [_from, _hurt(), _hurt(), _stance])
			pose[HEAD] = pose[HEAD].lerp(_hurt()[HEAD], smoothstep(0.0, 0.035, f.age) * (1.0 - smoothstep(0.05, f.duration, f.age)))
		_:
			pose = _play([0.0, 0.17], [_from, _stance])
	shown = pose
	_apply(_alive(pose, f, dt, moving))


## Step in just as far as the straight arm needs. The rules decide whether it was enough.
func _step_in(hit: PackedVector3Array, i: int) -> float:
	var pelvis := Transform3D(Basis.from_euler(hit[PELVIS]), granny.rest["Torso"].origin + hit[HIP])
	var to := _aim - _shoulder(_chest_of(pelvis, hit), i, 1.0)
	var arm := (UPPER + LOWER + FIST) * EXTENDED
	return clampf(-to.z - sqrt(maxf(arm * arm - to.x * to.x - to.y * to.y, 0.01)), -0.12, 0.55)


## Footwork, bounce, breathing and the jolt of a caught blow on top of the pose.
func _alive(base: PackedVector3Array, f: Duel.Fighter, dt: float, moving: Vector3) -> PackedVector3Array:
	var pose := base.duplicate()
	var free := f.ready() or f.action == M.CHARGE
	moving.y = 0.0
	_stride = _stride.lerp(moving if free else Vector3.ZERO, minf(1.0, dt * 14.0))
	var speed := _stride.length()
	_walk = smoothstep(0.15, 0.8, speed)
	var step := clampf(0.12 + speed * 0.11, 0.14, 0.46)
	_phase = fposmod(_phase + dt * speed / (2.0 * step), 1.0)
	if _walk > 0.0:
		for i in 2:
			# Half the cycle the foot stands still on the snow, half it swings to the next place.
			var p := fposmod(_phase + i * 0.5, 1.0)
			var along := 0.5 - 2.0 * p if p < 0.5 else -0.5 + smoothstep(0.5, 1.0, p)
			pose[FOOT_L + i] += _stride / maxf(speed, 0.01) * step * along * _walk
			pose[FOOT_L + i].y += 0.07 * sin(TAU * (p - 0.5)) * _walk if p > 0.5 else 0.0
		pose[HIP].y -= 0.018 * cos(TAU * 2.0 * _phase) * _walk
		pose[PELVIS] += Vector3(_stride.z * 0.025, 0.08 * sin(TAU * _phase) * _walk, -_stride.x * 0.02)
	if free:
		var bounce := sin(_clock * 8.5) * (1.0 - _walk)
		var sway := sin(_clock * 2.6)
		pose[HIP] += Vector3(sway * 0.022, bounce * 0.013, 0)
		pose[CHEST] += Vector3(0.015 * bounce, 0.04 * sway, -0.03 * sway)
		pose[HEAD] += Vector3(0, 0, -0.05 * sway)
		for i in 2:
			pose[FIST_L + i] += Vector3(0.010 * cos(_clock * 4.3 + i * 2.0), 0.014 * sin(_clock * 4.3 + i * 2.0), 0)
	if f.action == M.GUARD:
		var jolt := minf(f.push.length() / 3.0, 1.3)
		pose[HIP].z += 0.07 * jolt
		pose[CHEST].x += 0.16 * jolt
		pose[FIST_L] += Vector3(0, 0.0, 0.06) * jolt
		pose[FIST_R] += Vector3(0, 0.0, 0.05) * jolt
	return pose


## Knocked out: every joint gives way while the mission tips the model over.
func fall(dt: float) -> void:
	if _action != M.size():
		_action = M.size()
		_from = shown
		_age = 0.0
	_age += dt
	if _age - dt > 0.5:
		return
	shown = _play([0.0, 0.5], [_from, _limp()])
	_apply(shown)


# ---------------------------------------------------------------- solving

## Bone frame: -Y runs along the bone, -Z looks towards `front`.
static func _bone(along: Vector3, front: Vector3) -> Basis:
	var y := -along.normalized()
	var z := -(front - y * front.dot(y))
	if z.length_squared() < 0.0001:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	return Basis(y.cross(z), y, z)


## Two bones from `a` to `t`. Returns the middle joint and the end that is really reached.
static func _bend(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Array[Vector3]:
	var d := t - a
	var length := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.995)
	var dir := d.normalized()
	var x := (l1 * l1 - l2 * l2 + length * length) / (2.0 * length)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	return [a + dir * x + (pole - dir * pole.dot(dir)).normalized() * h, a + dir * length]


func _chest_of(pelvis: Transform3D, p: PackedVector3Array) -> Transform3D:
	return pelvis * Transform3D(Basis.from_euler(p[CHEST]), WAIST - granny.rest["Torso"].origin)


## The shoulder blade slides forward with a straight punch.
func _shoulder(chest: Transform3D, i: int, aimed: float) -> Vector3:
	var joint: Vector3 = chest * (granny.rest["Arm_L" if i == 0 else "Arm_R"].origin + granny.rest["Torso"].origin - WAIST)
	return joint + (_aim - joint).normalized() * 0.045 * aimed


func _apply(p: PackedVector3Array) -> void:
	var parts := granny.parts
	var rest := granny.rest
	var hip_rest := rest["Torso"].origin
	var pelvis := Transform3D(Basis.from_euler(p[PELVIS]), hip_rest + p[HIP])
	var chest := _chest_of(pelvis, p)
	var inv := pelvis.affine_inverse()
	parts["Torso"].transform = pelvis
	_chest.transform = inv * chest
	var neck := chest * (rest["Head"].origin + hip_rest - WAIST)
	# The neck follows the shoulders a little, the gaze stays.
	var gaze := Basis.from_euler(p[HEAD]) * Basis.IDENTITY.slerp(chest.basis.orthonormalized(), 0.22)
	parts["Head"].transform = inv * Transform3D(gaze, neck)
	for i in 2:
		var s := i * 2.0 - 1.0
		var arm: String = ["Arm_L", "Arm_R"][i]
		var a := p[ARM_L + i]
		var joint := _shoulder(chest, i, a.z)
		var target := (chest * (SHOULDERS - WAIST + p[FIST_L + i])).lerp(_aim, a.z)
		var pole := chest.basis * Vector3(s * 0.30, -1, 0.30).lerp(Vector3(s, 0.05, 0.25), a.x)
		var solved := _bend(joint, target, UPPER, LOWER + FIST, pole)
		var back := chest.basis * Vector3(s, 0.1, -0.15).lerp(Vector3(s * 0.15, 1, 0), a.y)
		var upper := Transform3D(_bone(solved[0] - joint, pole) * _rest_arm[i * 2].inverse(), joint)
		var lower := Transform3D(_bone(solved[1] - solved[0], back) * _rest_arm[i * 2 + 1].inverse(), solved[0])
		parts[arm].transform = inv * upper
		_fore[i].transform = upper.affine_inverse() * lower

		var leg: String = ["Leg_L", "Leg_R"][i]
		var from: Vector3 = pelvis * (rest[leg].origin - hip_rest)
		var heel: float = p[HEEL][i]
		var kick: float = p[HEEL].z if i == 1 else 0.0
		var foot := Basis(Vector3.UP, p[TURN][i]) * Basis(Vector3.RIGHT, kick * 1.35 - heel * 0.62)
		var level := Basis(Vector3.UP, p[TURN][i])
		var ankle := p[FOOT_L + i] + Vector3(0, ANKLE_Y, 0) + level * TOE - foot * TOE if kick <= 0.0 else p[FOOT_L + i] + Vector3(0, ANKLE_Y, 0)
		var knee := _bend(from, ankle, _leg_len[i].x, _leg_len[i].y, level * Vector3(s * 0.12, 0, -1))
		var thigh := Transform3D(_bone(knee[0] - from, level * Vector3.FORWARD) * _rest_leg[i * 2].inverse(), from)
		var shin := Transform3D(_bone(knee[1] - knee[0], level * Vector3.FORWARD) * _rest_leg[i * 2 + 1].inverse(), knee[0])
		parts[leg].transform = thigh
		_coat.set_shader_parameter(["hip_l", "hip_r"][i], inv * from)
		_coat.set_shader_parameter(["knee_l", "knee_r"][i], inv * knee[0])
		_shin[i].transform = thigh.affine_inverse() * shin
		_foot[i].transform = shin.affine_inverse() * Transform3D(foot, knee[1])


# ---------------------------------------------------------------- cutting the model

func _build() -> void:
	var torso := granny.parts["Torso"] as MeshInstance3D
	var origin := granny.rest["Torso"].origin
	_material = (torso.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
	_material.albedo_color = Color.WHITE
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	var cloth: Color = _triangles(torso, origin)[0][4]
	# The belt hides the seam. Both halves turn inside it.
	var cut := _cut(torso, origin, [origin, WAIST], [Basis.IDENTITY, Basis.IDENTITY], cloth,
		func(lo: float, _hi: float, _c: Color) -> int: return 1 if lo > 0.874 else 0)
	cut[1].blob(Vector3.ZERO, Vector3(0.187, 0.075, 0.146), cloth, 12)
	torso.mesh = cut[0].commit()
	_coat.shader = preload("res://scripts/duel_coat.gdshader")
	_coat.set_shader_parameter("roughness_value", _material.roughness)
	torso.material_override = _coat
	var head := granny.parts["Head"] as MeshInstance3D
	head.mesh = _cut(head, Vector3.ZERO, [Vector3.ZERO], [Basis.IDENTITY], SKIN, func(_lo: float, _hi: float, _c: Color) -> int: return 0)[0].commit()
	head.material_override = _material
	_chest = _mesh(torso, "Chest", cut[1])
	for i in 2:
		var s := i * 2.0 - 1.0
		var mirror := Vector3(s, 1, 1)
		var arm := granny.parts[["Arm_L", "Arm_R"][i]] as MeshInstance3D
		var shoulder := granny.rest[["Arm_L", "Arm_R"][i]].origin + origin   # Granny hangs the arms on the torso
		var bones := [ELBOW * mirror - shoulder, (WRIST - ELBOW) * mirror]
		var frames: Array[Basis] = [_bone(bones[0], Vector3.FORWARD), _bone(bones[1], Vector3(s, 0, 0))]
		_rest_arm.append_array(frames)
		var sleeve: Color = _triangles(arm, shoulder)[0][4]
		var a := _cut(arm, shoulder, [shoulder, ELBOW * mirror],
			[_stretch(frames[0], UPPER / bones[0].length()), _stretch(frames[1], LOWER / bones[1].length())], sleeve,
			func(lo: float, _hi: float, c: Color) -> int: return -1 if _near(c, SKIN) or _near(c, NAIL) else 0 if lo > 0.951 else 1)
		a[1].blob(Vector3.ZERO, Vector3(0.060, 0.060, 0.062), sleeve, 8)
		a[0].blob(Vector3(-s * 0.012, -0.004, 0), Vector3(0.058, 0.056, 0.060), sleeve, 8)
		_add_fist(a[1], Transform3D(frames[1], Vector3.ZERO), s)
		arm.mesh = a[0].commit()
		arm.material_override = _material
		_fore.append(_mesh(arm, "Forearm", a[1]))

		var leg := granny.parts[["Leg_L", "Leg_R"][i]] as MeshInstance3D
		var hip := granny.rest[["Leg_L", "Leg_R"][i]].origin
		var knee := Vector3(s * 0.107, KNEE_Y, -0.030 if i == 0 else 0.013)
		var ankle := Vector3(s * 0.107, ANKLE_Y, -0.006 if i == 0 else 0.037)
		_rest_leg.append_array([_bone(knee - hip, Vector3.FORWARD), _bone(ankle - knee, Vector3.FORWARD)])
		_leg_len.append(Vector2(hip.distance_to(knee), knee.distance_to(ankle)))
		var sock: Color = _triangles(leg, hip)[0][4]
		var b := _cut(leg, hip, [hip, knee, ankle], [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY], sock,
			func(lo: float, hi: float, _c: Color) -> int: return 2 if hi < 0.111 else 0 if lo > 0.431 else 1)
		b[1].blob(Vector3.ZERO, Vector3(0.056, 0.056, 0.058), sock, 8)
		leg.mesh = b[0].commit()
		leg.material_override = _material
		_shin.append(_mesh(leg, "Shin", b[1]))
		_foot.append(_mesh(_shin[i], "Foot", b[2]))


static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.03


static func _stretch(frame: Basis, by: float) -> Basis:
	return frame * Basis.from_scale(Vector3(1, by, 1)) * frame.inverse()


func _mesh(parent: Node3D, title: String, b: AkademKit.Builder) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = title
	m.mesh = b.commit()
	m.material_override = _material
	m.layers = Models.MOVING
	parent.add_child(m)
	return m


## [a, b, c, normal, colour] of every triangle, in the model's rest space.
static func _triangles(part: MeshInstance3D, origin: Vector3) -> Array:
	var out := []
	for k in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(k)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var painted := arrays[Mesh.ARRAY_COLOR] != null
		var flat := (part.mesh.surface_get_material(k) as StandardMaterial3D).albedo_color
		for t in range(0, idx.size(), 3):
			var i := idx[t]
			var col: Color = arrays[Mesh.ARRAY_COLOR][i] if painted else flat
			out.append([v[i] + origin, v[idx[t + 1]] + origin, v[idx[t + 2]] + origin,
				(n[i] + n[idx[t + 1]] + n[idx[t + 2]]).normalized(), col])
	return out


## `patch` covers the raw stumps: nothing is torn off in this fight, and bent joints would show them.
## The lofts have edge loops at every joint, so no triangle ever has to be split.
static func _cut(part: MeshInstance3D, origin: Vector3, pivots: Array, shapes: Array, patch: Color, pick: Callable) -> Array[AkademKit.Builder]:
	var out: Array[AkademKit.Builder] = []
	for i in pivots.size():
		out.append(AkademKit.Builder.new())
	for t: Array in _triangles(part, origin):
		var k: int = pick.call(minf(t[0].y, minf(t[1].y, t[2].y)), maxf(t[0].y, maxf(t[1].y, t[2].y)), t[4])
		if k < 0:
			continue
		var b: Basis = shapes[k]
		var at: Vector3 = pivots[k]
		out[k].tri(b * (t[0] - at), b * (t[1] - at), b * (t[2] - at), (b.inverse().transposed() * t[3]).normalized(), patch if _near(t[4], BLOOD) else t[4])
	return out


## A clenched fist at the end of the sleeve: the back of the hand looks along -Z of the bone.
static func _add_fist(b: AkademKit.Builder, frame: Transform3D, s: float) -> void:
	var y := -LOWER
	b.cyl(Vector3(0, y - 0.035, 0), 0.036, 0.034, 0.06, 8, SKIN, false, frame)
	b.box(Vector3(0, y - 0.052, -0.004), Vector3(0.092, 0.066, 0.060), SKIN, frame, false)
	for j in 4:
		var x := (j - 1.5) * 0.0245 * s       # from the index finger (inside) to the little one
		var r := [0.0, 0.004, 0.0, -0.007][j] as float
		b.box(Vector3(x, y - 0.093 - r, -0.006), Vector3(0.0225, 0.034, 0.050), SKIN, frame, false)
		b.box(Vector3(x, y - 0.086 - r * 0.6, -0.031), Vector3(0.017, 0.022, 0.012), KNUCKLE, frame, false)
		b.box(Vector3(x, y - 0.076 - r * 0.5, 0.030), Vector3(0.0225, 0.050, 0.026), SKIN.darkened(0.08), frame, false)
	var thumb := frame * Transform3D(Basis(Vector3.BACK, s * 0.5), Vector3(-s * 0.022, y - 0.072, 0.050))
	b.box(Vector3.ZERO, Vector3(0.068, 0.025, 0.024), SKIN, thumb, false)
	b.box(Vector3(s * 0.027, 0, 0.012), Vector3(0.015, 0.017, 0.004), NAIL, thumb, false)
	b.box(Vector3(-s * 0.049, y - 0.050, 0.022), Vector3(0.024, 0.052, 0.032), SKIN, frame, false)
