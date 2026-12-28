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
const DRAW_TIME := 0.3
const WRIST := Vector3(0.043, -0.035, 0.043)    # the knife's wrist (its Sleeve_R origin), in the hand's space
const ELBOW := Vector3(0.46, -0.60, -0.04)      # its elbow at rest, view space: out of the picture
const MAG_EYE := Vector3(-0.10, 0.03, -0.30)    # the AK magazine is shown here, view space, in front of the gun
const MAG_TURN := Vector3(0.2, -0.5, 0.0)       # and turned so that the top round shows
const HAND_LAG := 0.05                          # s: the shotgun's left hand follows the gun this late


## Shotgun, [time, origin (view space), rotation]: its left side to the eyes, rolled over to the loading port, the thumb
## in the port, back up, the pump, home.
const SHOTGUN_GUN := [
	[0.00, Vector3.ZERO, Vector3.ZERO],
	[0.48, Vector3(-0.03, 0.13, -0.05), Vector3(0.12, 1.22, 0.16)],
	[0.70, Vector3(-0.04, 0.12, -0.05), Vector3(0.08, 1.14, 0.08)],
	[1.30, Vector3(-0.03, 0.13, -0.04), Vector3(0.10, 1.08, 0.03)],
	[1.72, Vector3(-0.04, 0.17, 0.02), Vector3(0.10, 1.06, -1.48)],
	[1.90, Vector3(-0.04, 0.165, 0.02), Vector3(0.09, 1.04, -1.38)],
	[2.34, Vector3(-0.03, 0.17, 0.02), Vector3(0.07, 0.98, -1.42)],
	[2.68, Vector3(-0.05, 0.13, 0.0), Vector3(0.20, 0.74, 0.10)],
	[3.16, Vector3(-0.05, 0.12, 0.0), Vector3(0.17, 0.70, 0.06)],
	[3.56, Vector3(0.004, -0.012, 0.01), Vector3(-0.03, -0.04, -0.03)],
	[3.80, Vector3.ZERO, Vector3.ZERO],
]
## AK: its left side while the magazine is out, a jolt when it is in, a look at the bolt on the right side, home.
const AK_GUN := [
	[0.00, Vector3.ZERO, Vector3.ZERO],
	[0.50, Vector3(0.03, 0.07, -0.08), Vector3(0.14, 1.06, -0.10)],
	[0.72, Vector3(0.02, 0.06, -0.08), Vector3(0.10, 0.98, -0.16)],
	[1.25, Vector3(0.03, 0.05, -0.09), Vector3(0.08, 0.95, -0.14)],
	[2.80, Vector3(0.05, 0.03, -0.10), Vector3(0.10, 0.88, -0.20)],
	[3.26, Vector3(0.02, 0.06, -0.08), Vector3(0.14, 0.94, -0.18)],
	[3.42, Vector3(0.02, 0.08, -0.07), Vector3(0.18, 0.90, -0.10)],
	[3.88, Vector3(-0.07, 0.07, -0.04), Vector3(0.14, -0.72, 0.16)],
	[4.20, Vector3(-0.07, 0.07, -0.04), Vector3(0.12, -0.66, 0.10)],
	[4.60, Vector3(0.004, -0.010, 0.01), Vector3(-0.02, 0.03, -0.02)],
	[4.80, Vector3.ZERO, Vector3.ZERO],
]

# The knife, absolute poses in view space: [time, origin of the fist, where the blade points, where the edge looks].
const KNIFE_REST := [Vector3(0.20, -0.20, -0.38), Vector3(-0.34, 1.0, -0.50), Vector3(-0.90, -0.1, -0.50)]
const SLASH_RL := [
	[0.06, Vector3(0.36, -0.03, -0.35), Vector3(0.30, 1.0, -0.10), Vector3(-0.7, 0.1, -1.0)],      # cocked on the right
	[0.11, Vector3(0.05, -0.07, -0.38), Vector3(-0.60, 0.75, -0.60), Vector3(-1.0, -0.6, -0.3)],   # through the centre
	[0.18, Vector3(-0.25, -0.20, -0.36), Vector3(-1.0, -0.05, -0.35), Vector3(-0.3, -1.0, 0.1)],   # follow-through
	[0.29, Vector3(-0.05, -0.31, -0.36), Vector3(-0.8, 0.55, -0.5), Vector3(-0.7, -0.5, -0.4)],
]
const SLASH_LR := [
	[0.06, Vector3(-0.16, -0.10, -0.35), Vector3(-1.0, 0.55, -0.15), Vector3(0.1, -0.5, -1.0)],    # cocked on the left
	[0.11, Vector3(0.08, -0.08, -0.38), Vector3(-0.20, 1.0, -0.45), Vector3(1.0, 0.0, -0.5)],      # through the centre
	[0.18, Vector3(0.36, -0.14, -0.37), Vector3(0.90, 0.60, -0.35), Vector3(0.8, -0.8, -0.3)],     # follow-through
	[0.29, Vector3(0.30, -0.24, -0.38), Vector3(0.10, 1.0, -0.5), Vector3(-0.5, -0.1, -1.0)],
]
const THRUST := [
	[0.06, Vector3(0.24, -0.16, -0.24), Vector3(-0.25, 0.30, -1.0), Vector3(-0.5, -1.0, -0.2)],    # drawn back
	[0.11, Vector3(0.07, -0.11, -0.47), Vector3(-0.22, 0.36, -1.0), Vector3(-0.4, -1.0, -0.1)],    # the lunge
	[0.17, Vector3(0.08, -0.12, -0.45), Vector3(-0.24, 0.40, -1.0), Vector3(-0.4, -1.0, -0.1)],
	[0.30, Vector3(0.19, -0.21, -0.36), Vector3(-0.32, 0.80, -0.75), Vector3(-0.8, -0.5, -0.5)],
]
const DRAW := [
	[0.00, Vector3(0.30, -0.48, -0.30), Vector3(-1.0, -0.45, -0.2), Vector3(0.3, -1.0, -0.4)],     # from below, turned
	[0.17, Vector3(0.18, -0.16, -0.39), Vector3(-0.10, 1.0, -0.30), Vector3(-1.0, 0.0, -0.3)],     # overshoots
]
const INSPECT_KNIFE := [
	[0.42, Vector3(0.07, -0.08, -0.33), Vector3(-0.05, 1.0, 0.02), Vector3(-1.0, 0.0, -0.15)],     # flat to the eyes
	[0.62, Vector3(0.08, -0.09, -0.33), Vector3(-0.14, 1.0, -0.02), Vector3(-1.0, 0.0, -0.05)],
	[1.05, Vector3(0.13, -0.07, -0.33), Vector3(-1.0, 0.22, 0.0), Vector3(0.2, 1.0, 0.45)],       # turned over: the other side
	[1.42, Vector3(0.14, -0.07, -0.33), Vector3(-1.0, 0.12, -0.05), Vector3(0.1, 1.0, -0.50)],     # a glint runs along it
	[1.80, Vector3(0.09, -0.10, -0.36), Vector3(-0.10, 1.0, 0.0), Vector3(-1.0, 0.0, -0.10)],      # up for the spin
	[2.50, Vector3(0.09, -0.11, -0.37), Vector3(-0.10, 1.0, 0.0), Vector3(-1.0, 0.0, -0.10)],
	[3.30, Vector3(0.08, -0.12, -0.38), Vector3(-0.10, 1.0, 0.0), Vector3(-1.0, 0.0, -0.10)],
	[3.62, Vector3(0.21, -0.23, -0.36), Vector3(-0.50, 0.85, -0.70), Vector3(-0.9, -0.3, -0.4)],   # settles
]
const SPIN := [1.72, 2.42]                      # s: twice round the finger
const TOSS := [2.62, 3.24]                      # s: in the air


## Length of the inspection of weapon `id` (0 shotgun, 1 AK, 2 knife), s.
static func duration(id: int) -> float:
	return [3.8, 4.8, 3.85][id]


## Sounds of the inspection: [time, sound, volume dB].
static func events(id: int) -> Array:
	match id:
		0:
			return [[2.06, "shell_insert", -14.0], [PUMP_AT - 0.02, "shotgun_pump", -5.0]]
		1:
			return [[1.00, "ak_mag_out", -4.0], [3.22, "ak_mag_in", -3.0]]
	return [[SPIN[0], "knife_flip", -8.0], [TOSS[0], "knife_flip", -9.0], [TOSS[1] - 0.2, "knife_flip", -6.0]]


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


## Knife in hand at time t of the inspection: [root, hand, blade, open]. The root is absolute (view space); the hand and
## the blade are in the model's space; open is the hand's shape key (0 closed .. 1 open).
static func knife_inspect(t: float) -> Array:
	var root := Rig._path(t, _knife_keys(INSPECT_KNIFE, duration(2)))
	var s := clampf((t - SPIN[0]) / (SPIN[1] - SPIN[0]), 0.0, 1.0)
	var u := clampf((t - TOSS[0]) / (TOSS[1] - TOSS[0]), 0.0, 1.0)
	# the flat is towards the eyes: the blade turns in the picture. It spins in front of the fingers (-X is towards
	# the player) about the ring finger's end of the guard, then flies up and turns twice more.
	var turn := -TAU * 2.0 * smoothstep(0.0, 1.0, s) - TAU * 2.0 * u
	var out := smoothstep(0.0, 0.12, s) * (1.0 - smoothstep(0.88, 1.0, s))
	var pivot := Vector3(0, 0.035, 0)
	var spin := Basis(Vector3.RIGHT, turn)
	var blade := Transform3D(spin, pivot - spin * pivot + Vector3(-0.045 * out, 0.86 * u * (1.0 - u), 0))
	# the hand winds along with the spin, dips before the throw, goes up with it and gives way at the catch
	var dip := -0.030 * bump(t, TOSS[0] - 0.16, 0.20) + 0.030 * bump(t, TOSS[0], 0.24) - 0.034 * bump(t, TOSS[1] - 0.04, 0.24)
	var wind := Vector3(0, sin(turn), cos(turn) - 1.0) * 0.010 * out
	var hand := Transform3D(Basis.from_euler(Vector3(0.10 * sin(turn) * out, 0, 0)), wind + Vector3(0, dip, 0))
	if u <= 0.0 or u >= 1.0:   # in the hand: it goes where the hand goes
		blade.origin += hand.origin
	var open := maxf(smoothstep(0.0, 0.14, s) * (1.0 - smoothstep(0.84, 1.0, s)),
		smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.86, 1.0, u)))
	return [root, hand, blade, open]


## Swing of the knife at t: kind 0 right to left, 1 left to right, 2 thrust. Absolute view-space pose.
static func swing(kind: int, t: float) -> Transform3D:
	return Rig._path(t, _knife_keys([SLASH_RL, SLASH_LR, THRUST][kind], KNIFE_SWING))


## The knife comes out of the belt: elapsed time from 0 to DRAW_TIME.
static func draw(elapsed: float) -> Transform3D:
	return Rig._path(elapsed, _knife_keys(DRAW, DRAW_TIME))


## A right sleeve laid out as Rig._place lays out the left one: the sleeve's origin at the wrist (model space), its
## local +Z along the arm to the elbow (elbow in view space), with the model's up kept up. m: the model's transform in
## view space. fallback is returned when the arm cannot be aimed (it points straight up or down the view).
static func arm_in(m: Transform3D, wrist: Vector3, elbow_view: Vector3, fallback: Transform3D) -> Transform3D:
	var away := wrist - m.affine_inverse() * elbow_view
	var up := m.basis.orthonormalized().inverse() * Vector3.UP
	if away.normalized().cross(up).length_squared() <= 0.001:
		return fallback
	return Transform3D(Basis.looking_at(away, up), wrist)
