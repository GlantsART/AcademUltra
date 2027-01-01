extends RefCounted
## Poses for the inspection of the shotgun and the AK. Keys [time, Transform3D] go through
## Rig._path: smooth, no stop between the keys. Times are seconds from the start of the animation: the physics step
## counts them, the frame draws them in between. Gun poses are deltas on top of the gun's usual pose.

const Rig := preload("res://scripts/reload_rig.gd")
const SCALE := 0.8                              # the viewmodels' scale (Weapons)
const PUMP := 0.12                              # the shotgun's fore-end stroke, m
const PUMP_AT := 2.72                           # s: the stroke begins and
const PUMP_TIME := 0.42                         # how long it takes (the clacks of shotgun_pump)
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

## Length of the inspection of weapon `id` (0 shotgun, 1 AK), s.
static func duration(id: int) -> float:
	return [3.8, 4.8][id]


## Sounds of the inspection: [time, sound, volume dB].
static func events(id: int) -> Array:
	if id == 0:
		return [[2.06, "shell_insert_1", -14.0], [PUMP_AT - 0.02, "shotgun_pump", -5.0]]
	return [[1.00, "ak_mag_out", -4.0], [3.27 - Rig.AK_IN_LEAD, "ak_mag_in", -3.0]]


## Rows [time, origin, rotation] to keys [time, Transform3D].
static func _keys(rows: Array) -> Array:
	return rows.map(func(r: Array) -> Array: return [r[0], Rig._at(r[1], r[2])])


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


## A right sleeve laid out as Rig._place lays out the left one: the sleeve's origin at the wrist (model space), its
## local +Z along the arm to the elbow (elbow in view space), with the model's up kept up. m: the model's transform in
## view space. fallback is returned when the arm cannot be aimed (it points straight up or down the view).
static func arm_in(m: Transform3D, wrist: Vector3, elbow_view: Vector3, fallback: Transform3D) -> Transform3D:
	var arm := (m.affine_inverse() * elbow_view - wrist).normalized()
	var up := m.basis.orthonormalized().inverse() * Vector3.UP
	if arm.cross(up).length_squared() <= 0.001:
		return fallback
	return Transform3D(Basis.looking_at(-arm, up), wrist)
