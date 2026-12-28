extends RefCounted
## Poses for the inspection of the three weapons, the knife's swings and draw. Keys [time, Transform3D] go through
## Rig._path: smooth, no stop between the keys. Times are seconds from the start of the animation: the physics step
## counts them, the frame draws them in between. Gun poses are deltas on top of the gun's usual pose.

const Rig := preload("res://scripts/reload_rig.gd")
const SCALE := 0.8                              # the viewmodels' scale (Weapons)
const PUMP := 0.12                              # the shotgun's fore-end stroke, m
const PUMP_AT := 2.72                           # s: the stroke begins and
const PUMP_TIME := 0.42                         # how long it takes (the clacks of shotgun_pump)
const KNIFE_SWING := 0.42                       # s: a swing lasts this long, the next one waits for it
const KNIFE_HIT := 0.10                         # s: the blade counts from here (the physics step)
const DRAW_TIME := 0.62                         # s: the knife spins out of the belt; usable before it is over
const WRIST := Vector3(0.046, -0.010, 0.052)    # the knife's wrist (its Sleeve_R origin), in the hand's space
const ARM := Vector3(0.040, -0.045, 0.130)      # where the forearm points when the wrist is straight, same space
const BEND := 0.90                              # rad: a wrist bends no further than this
const ELBOW := Vector3(0.44, -0.60, 0.02)       # the knife's elbow, view space: out of the picture
## Elbows of the guns while they are looked over: close to the eye, so the forearms go out of the picture at once
## instead of crossing it.
const ELBOW_R := Vector3(0.30, -0.54, -0.02)
const ELBOW_L := Vector3(-0.13, -0.54, -0.04)
const MAG_EYE := Vector3(-0.08, -0.055, -0.29)    # the AK magazine is shown here, view space, in front of the gun
const MAG_TURN := Vector3(0.2, -0.5, 0.0)       # and turned so that the top round shows
const HAND_LAG := 0.05                          # s: the shotgun's left hand follows the gun this late


## Shotgun, [time, origin (view space), rotation]: its left side to the eyes, rolled over to the loading port, the thumb
## in the port, back up, the pump, home.
const SHOTGUN_GUN := [
	[0.00, Vector3.ZERO, Vector3.ZERO],
	[0.48, Vector3(-0.03, 0.045, 0.03), Vector3(0.14, 1.16, 0.14)],
	[0.70, Vector3(-0.04, 0.035, 0.03), Vector3(0.10, 1.08, 0.06)],
	[1.30, Vector3(-0.03, 0.045, 0.04), Vector3(0.12, 1.02, 0.02)],
	[1.72, Vector3(-0.05, 0.075, 0.08), Vector3(0.12, 1.02, -1.40)],
	[1.90, Vector3(-0.05, 0.070, 0.08), Vector3(0.11, 1.00, -1.30)],
	[2.34, Vector3(-0.04, 0.075, 0.08), Vector3(0.09, 0.95, -1.34)],
	[2.68, Vector3(-0.05, 0.040, 0.05), Vector3(0.22, 0.70, 0.10)],
	[3.16, Vector3(-0.05, 0.030, 0.05), Vector3(0.19, 0.66, 0.06)],
	[3.56, Vector3(0.004, -0.012, 0.01), Vector3(-0.03, -0.04, -0.03)],
	[3.80, Vector3.ZERO, Vector3.ZERO],
]
## AK: its left side while the magazine is out, a jolt when it is in, a look at the bolt on the right side, home.
const AK_GUN := [
	[0.00, Vector3.ZERO, Vector3.ZERO],
	[0.50, Vector3(0.03, 0.015, 0.00), Vector3(0.16, 1.00, -0.08)],
	[0.72, Vector3(0.02, 0.005, 0.00), Vector3(0.12, 0.92, -0.14)],
	[1.25, Vector3(0.03, 0.000, -0.01), Vector3(0.10, 0.90, -0.12)],
	[2.80, Vector3(0.05, -0.015, -0.02), Vector3(0.12, 0.84, -0.18)],
	[3.26, Vector3(0.02, 0.010, 0.00), Vector3(0.16, 0.90, -0.16)],
	[3.42, Vector3(0.02, 0.025, 0.01), Vector3(0.20, 0.86, -0.08)],
	[3.88, Vector3(-0.07, 0.030, 0.02), Vector3(0.14, -0.66, 0.16)],
	[4.20, Vector3(-0.07, 0.030, 0.02), Vector3(0.12, -0.60, 0.10)],
	[4.60, Vector3(0.004, -0.010, 0.01), Vector3(-0.02, 0.03, -0.02)],
	[4.80, Vector3.ZERO, Vector3.ZERO],
]

# The knife, absolute poses in view space: [time, origin of the fist, where the blade points, where the edge looks].
# The rest, the draw and the inspection follow the M9 of CS2: held low with the back of the hand up; drawn blade down in
# an open hand and spun up into the fist; looked over upright, first the palm side, then the back of the hand.
const KNIFE_REST := [Vector3(0.155, -0.165, -0.29), Vector3(-1.0, 0.50, -0.55), Vector3(0.45, 0.85, -0.45)]
const SHOW_A := [Vector3(0.095, -0.140, -0.25), Vector3(0.10, 1.0, -0.12), Vector3(-1.0, 0.1, -0.25)]   # palm side
const SHOW_B := [Vector3(0.130, -0.145, -0.25), Vector3(-0.42, 1.0, -0.15), Vector3(1.0, 0.3, -0.50)]  # back of the hand
const SLASH_RL := [
	[0.06, Vector3(0.30, -0.09, -0.29), Vector3(0.15, 1.0, -0.20), Vector3(-0.4, 0.2, -1.0)],      # cocked on the right
	[0.11, Vector3(0.05, -0.09, -0.32), Vector3(-0.55, 0.80, -0.50), Vector3(-0.6, 0.1, -1.0)],   # through the centre
	[0.18, Vector3(-0.18, -0.17, -0.31), Vector3(-1.0, 0.18, -0.30), Vector3(-0.1, 0.4, -1.0)],   # follow-through
	[0.29, Vector3(0.00, -0.24, -0.30), Vector3(-1.0, 0.45, -0.5), Vector3(0.2, 0.7, -0.8)],
]
const SLASH_LR := [
	[0.06, Vector3(-0.10, -0.12, -0.29), Vector3(-1.0, 0.55, -0.15), Vector3(0.1, 0.2, -1.0)],     # cocked on the left
	[0.11, Vector3(0.09, -0.10, -0.31), Vector3(-0.20, 1.0, -0.45), Vector3(0.9, 0.0, -0.7)],      # through the centre
	[0.18, Vector3(0.30, -0.14, -0.31), Vector3(0.70, 0.75, -0.40), Vector3(0.7, -0.4, -0.8)],     # follow-through
	[0.29, Vector3(0.24, -0.19, -0.30), Vector3(-0.35, 0.9, -0.6), Vector3(0.6, 0.3, -0.7)],
]
const THRUST := [
	[0.06, Vector3(0.20, -0.16, -0.21), Vector3(-0.45, 0.36, -1.0), Vector3(0.3, 0.9, -0.2)],      # drawn back
	[0.11, Vector3(0.07, -0.11, -0.39), Vector3(-0.30, 0.42, -1.0), Vector3(0.2, 1.0, 0.1)],       # the lunge
	[0.17, Vector3(0.08, -0.12, -0.37), Vector3(-0.32, 0.46, -1.0), Vector3(0.2, 1.0, 0.1)],
	[0.30, Vector3(0.155, -0.175, -0.29), Vector3(-0.75, 0.50, -0.8), Vector3(0.4, 0.9, -0.3)],
]
const DRAW := [
	[0.00, Vector3(0.10, -0.40, -0.25), Vector3(0.0, 1.0, -0.10), Vector3(-1.0, 0.0, -0.25)],      # from below
	[0.15, Vector3(0.095, -0.150, -0.26), Vector3(0.05, 1.0, -0.10), Vector3(-1.0, 0.0, -0.25)],     # the open palm
	[0.30, Vector3(0.105, -0.125, -0.26), Vector3(0.22, 1.0, -0.10), Vector3(-1.0, 0.1, -0.30)],
	[0.42, Vector3(0.125, -0.135, -0.27), Vector3(-0.10, 1.0, -0.25), Vector3(-0.2, 0.1, -1.0)],     # closes and turns over
	[0.54, Vector3(0.155, -0.172, -0.285), Vector3(-1.0, 0.44, -0.55), Vector3(0.45, 0.85, -0.45)],
]
const SPIN := [0.24, 1.42]                      # s: the knife goes round this long in the show of spinning,
const SPINS := 4                                # this many times


## Length of the inspection of weapon `id` (0 shotgun, 1 AK, 2 knife, 3 the knife's spin), s.
static func duration(id: int) -> float:
	return [3.8, 4.8, 5.0, 2.0][id]


## Sounds of the inspection: [time, sound, volume dB].
static func events(id: int) -> Array:
	match id:
		0:
			return [[2.06, "shell_insert", -14.0], [PUMP_AT - 0.02, "shotgun_pump", -5.0]]
		1:
			return [[1.00, "ak_mag_out", -4.0], [3.22, "ak_mag_in", -3.0]]
		3:
			var out := []
			for i in SPINS:   # the blade passes the fingers once a turn
				out.append([lerpf(SPIN[0], SPIN[1], (i + 0.35) / SPINS), "knife_flip", -9.0])
			return out
	return [[0.10, "knife_flip", -18.0]]


## Rows [time, origin, rotation] to keys [time, Transform3D].
static func _keys(rows: Array) -> Array:
	return rows.map(func(r: Array) -> Array: return [r[0], Rig._at(r[1], r[2])])


## The knife's pose from where the blade points and where its edge looks (made square to the blade).
static func _hold_knife(at: Vector3, blade: Vector3, edge: Vector3) -> Transform3D:
	var y := blade.normalized()
	var z := -(edge - y * edge.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


static func knife_rest() -> Transform3D:
	return _hold_knife(KNIFE_REST[0], KNIFE_REST[1], KNIFE_REST[2])


## The knife's rows to keys; it always ends at rest, and starts there unless the first row is at 0.
static func _knife_keys(rows: Array, length: float) -> Array:
	var out := rows.map(func(r: Array) -> Array: return [r[0], _hold_knife(r[1], r[2], r[3])])
	if float(rows[0][0]) > 0.0:
		out.push_front([0.0, knife_rest()])
	out.append([length, knife_rest()])
	return out


## 0 at t <= from, rises to 1 and falls back to 0 over `length` seconds.
static func bump(t: float, from: float, length: float) -> float:
	return sin(clampf((t - from) / length, 0.0, 1.0) * PI)


## Gun delta at time t: origin in view space, basis in the gun's own space.
static func gun_delta(id: int, t: float) -> Transform3D:
	var d: Transform3D = Rig._path(t, _keys(SHOTGUN_GUN if id == 0 else AK_GUN))
	# the pump's slam and the magazine's seating shove the gun
	var push := (bump(t, PUMP_AT + 0.10, 0.16) - bump(t, PUMP_AT + 0.30, 0.18)) * 0.014 if id == 0 else bump(t, 3.24, 0.18) * 0.016
	var sway := Basis.from_euler(Vector3(sin(t * 1.9), sin(t * 1.4 + 1.0), sin(t * 2.3)) * 0.012 * bump(t, 0.0, duration(id)))
	return Transform3D(d.basis * sway, d.origin + Vector3(push, push * 0.4, 0))


## Pump travel of the shotgun at t: hard back, held for a moment, hard forward.
static func pump(t: float) -> float:
	var u := (t - PUMP_AT) / PUMP_TIME
	return PUMP * smoothstep(0.0, 0.36, u) * (1.0 - smoothstep(0.52, 0.95, u))


## Left hand on the shotgun (gun space): on the fore-end, down to the loading port, the thumb feels the cartridge, back
## to the fore-end for the stroke (`travel`: where the pump is now).
static func shotgun_hand(rest: Transform3D, travel: float) -> Array:
	var held := rest.translated(Vector3(0, 0, travel))
	return [
		[0.00, held, Rig.GRIP],
		[1.36, held, Rig.GRIP],
		[1.60, Rig._at(Vector3(0.075, -0.085, -0.19), Vector3(0.25, 0, 0.9)), Rig.SHELL * 0.5],
		[1.78, Rig._at(Vector3(0.085, -0.085, -0.13), Vector3(0.30, 0, 1.0)), Rig.SHELL * 0.4 + Rig.PUSH * 0.6],
		[2.00, Rig._at(Rig.PORT + Vector3(0, -0.012, 0.004), Vector3(0.16, 0, 0.7)), Rig.PUSH],
		[2.14, Rig._at(Rig.PORT + Vector3(0, 0, -0.026), Vector3(0.05, 0, 0.6)), Rig.PUSH],
		[2.30, Rig._at(Rig.PORT + Vector3(-0.004, -0.020, 0.0), Vector3(0.15, 0, 0.6)), Rig.PUSH],
		[2.48, Rig._at(Vector3(-0.055, -0.065, -0.21), Vector3(0.12, 0, 0.3)), Rig.PUSH * 0.4],
		[2.64, held, Rig.GRIP],
		[3.80, held, Rig.GRIP],
	]


## Eye transform of the AK magazine in the gun's space, given the gun's pose (its `eye` in view space).
static func eye_view() -> Transform3D:
	return Transform3D(Basis.from_euler(MAG_TURN) * Basis.from_scale(Vector3.ONE * SCALE), MAG_EYE)


## The midpoint of two magazine poses, moved by `off`: the magazine swings round instead of cutting across.
static func _arc(a: Transform3D, b: Transform3D, off: Vector3) -> Transform3D:
	var m := a.interpolate_with(b, 0.5)
	return Transform3D(m.basis, m.origin + off)


## AK: the magazine comes out, goes to the eyes by an arc on the left below (top round up) and comes back from below
## into the well; the hand carries it. rig: the AK's Rig; eye: the magazine's eye pose in the gun's space.
## Returns [hand rows, magazine rows].
static func ak_rows(rig: Rig, eye: Transform3D) -> Array:
	var rest: Transform3D = rig._item_rest
	var hold := Rig._hold()
	var out_ := rig._rocked(0.42)
	var swing := rig._rocked(0.50).translated(Vector3(-0.015, -0.075, -0.01))
	var turned := eye * Transform3D(Basis.from_euler(Vector3(0.9, 0.3, 0.0)), Vector3.ZERO)
	var arc_out := _arc(swing, eye, Vector3(-0.10, -0.12, 0.0))
	var arc_in := _arc(turned, swing, Vector3(-0.10, -0.12, 0.0))
	var mags := [
		[0.00, rest],
		[0.95, rest],
		[1.10, out_],
		[1.25, swing],
		[1.50, arc_out],
		[1.85, eye],
		[2.15, eye],
		[2.50, turned],
		[2.80, turned],
		[3.00, arc_in],
		[3.22, swing],
		[3.30, rest],
		[4.80, rest],
	]
	var hand: Array = [
		[0.00, rig._rest, Rig.GRIP],
		[0.55, Rig._at(Vector3(-0.055, -0.020, -0.225), Vector3(0.75, 0, 0)), Rig.MAG * 0.5],
	]
	for row in mags:
		var t := float(row[0])
		if t >= 0.95 and t <= 3.30:
			hand.append([t, (row[1] as Transform3D) * hold, Rig.MAG])
	hand.append([3.42, rest * hold, Rig.MAG])
	hand.append([3.58, Rig._at(Vector3(-0.060, -0.020, -0.215), Vector3(0.75, 0, 0)), Rig.MAG * 0.5])
	hand.append([3.76, rig._rest, Rig.GRIP])
	hand.append([4.80, rig._rest, Rig.GRIP])
	return [hand, mags]


## The blade turned by `turn` in the plane of its flats, about the guard, in front of the fingers (`off`, towards the eyes).
static func _spun(turn: float, off: float) -> Transform3D:
	var pivot := Vector3(0, 0.040, 0)
	var spin := Basis(Vector3.RIGHT, turn)
	return Transform3D(spin, pivot - spin * pivot + Vector3(-off, 0, 0))


## The knife at time t of a show: [root, blade, open]. The root is absolute (view space), the blade is in the model's
## space, open is the hand's shape key (0 a fist .. 1 an open palm).
## The inspection: up, the palm side, over to the back of the hand, again the palm side, down.
static func knife_inspect(t: float) -> Array:
	var a := _hold_knife(SHOW_A[0], SHOW_A[1], SHOW_A[2])
	var b := _hold_knife(SHOW_B[0], SHOW_B[1], SHOW_B[2])
	# between the two the wrist turns with the edge going away from the eyes, never through them
	var side := _hold_knife(Vector3(0.110, -0.138, -0.25), Vector3(-0.12, 1.0, -0.12), Vector3(-0.1, 0.1, -1.0))
	var lift := _hold_knife(Vector3(0.135, -0.140, -0.27), Vector3(-0.50, 1.0, -0.30), Vector3(0.55, 0.4, -0.8))
	var glint := Transform3D(Basis.from_euler(Vector3(-0.10, 0.16, 0.0)) * a.basis, a.origin + Vector3(0, 0.006, 0))
	var glint_b := Transform3D(Basis.from_euler(Vector3(-0.06, -0.14, 0.03)) * b.basis, b.origin + Vector3(0, 0.005, 0))
	var root := Rig._path(t, [[0.0, knife_rest()], [0.20, lift], [0.38, side], [0.62, a], [1.15, glint], [1.60, a],
		[1.86, side], [2.12, b], [2.62, glint_b], [3.02, b], [3.28, side], [3.54, a], [4.00, glint], [4.36, a],
		[4.58, side], [4.76, lift], [5.0, knife_rest()]])
	return [root, Transform3D.IDENTITY, 0.0]


## The spin: the hand opens, the knife goes round the forefinger and is caught.
static func knife_spin(t: float) -> Array:
	var a := _hold_knife(SHOW_A[0], SHOW_A[1], SHOW_A[2])
	var side := _hold_knife(Vector3(0.120, -0.140, -0.26), Vector3(-0.20, 1.0, -0.15), Vector3(0.0, 0.2, -1.0))
	var up := a.translated(Vector3(0.0, 0.018, 0.0))
	var root := Rig._path(t, [[0.0, knife_rest()], [0.13, side], [0.28, a], [0.85, up], [1.38, a],
		[1.50, a.translated(Vector3(0, -0.016, 0))], [1.62, a], [1.80, side], [2.0, knife_rest()]])
	var s := clampf((t - SPIN[0]) / (SPIN[1] - SPIN[0]), 0.0, 1.0)
	var loose := smoothstep(0.0, 0.10, s) * (1.0 - smoothstep(0.92, 1.0, s))
	# it is flicked, runs, and slows down into the hand; the hand swings along a little
	var turn := TAU * SPINS * (s + 0.045 * sin(s * TAU))
	root = root * Transform3D(Basis.IDENTITY, Vector3(0, sin(turn), cos(turn)) * 0.005 * loose)
	return [root, _spun(turn, 0.040 * loose), loose]


## Swing of the knife at t: kind 0 right to left, 1 left to right, 2 thrust. Absolute view-space pose.
static func swing(kind: int, t: float) -> Transform3D:
	return Rig._path(t, _knife_keys([SLASH_RL, SLASH_LR, THRUST][kind], KNIFE_SWING))


## The knife comes out of the belt, as knife_spin: blade down in the open hand, once round into the fist.
static func draw(t: float) -> Array:
	var root := Rig._path(t, _knife_keys(DRAW, DRAW_TIME))
	var turn := lerpf(-PI * 1.10, 0.0, smoothstep(0.05, 0.32, t)) + 0.35 * bump(t, 0.24, 0.16)
	var loose := 1.0 - smoothstep(0.26, 0.38, t)
	return [root, _spun(turn, 0.040 * loose), loose]


## A right sleeve laid out as Rig._place lays out the left one: the sleeve's origin at the wrist (model space), its
## local +Z along the arm to the elbow (elbow in view space), with the model's up kept up. m: the model's transform in
## view space. straight: the arm of an unbent wrist (model space); the arm keeps within BEND of it (ZERO: no limit).
## fallback is returned when the arm cannot be aimed (it points straight up or down the view).
static func arm_in(m: Transform3D, wrist: Vector3, elbow_view: Vector3, fallback: Transform3D, straight := Vector3.ZERO) -> Transform3D:
	var arm := (m.affine_inverse() * elbow_view - wrist).normalized()
	if straight != Vector3.ZERO:
		var rest := straight.normalized()
		var bent := rest.angle_to(arm)
		if bent > BEND:
			arm = rest.rotated(rest.cross(arm).normalized(), BEND)
	var up := m.basis.orthonormalized().inverse() * Vector3.UP
	if arm.cross(up).length_squared() <= 0.001:
		return fallback
	return Transform3D(Basis.looking_at(-arm, up), wrist)
