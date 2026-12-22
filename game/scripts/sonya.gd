extends Node3D
## Seated driver. All dimensions are in metres, the face looks down -Z.
const B := AkademKit.Builder
const SKIN := Color("ffc5ac")
const HOOD := Color("262536")
const INK := Color("170f1e")
const HAIR := [Color("f484a1"), Color("ffadbc"), Color("cc547b"), Color("ff92ac")]
var head := Node3D.new()
var mouth := Node3D.new()
var sleeve := Node3D.new()
var palm := Node3D.new()
var lids: Array[Node3D] = []


static func mesh_on(root: Node3D, b: B) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = b.commit()
	obj.layers = Models.MOVING
	root.add_child(obj)
	return obj


static func rod(b: B, a: Vector3, end: Vector3, r: float, r2: float, color: Color, sides := 8) -> void:
	var xf := Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(end))), a)
	b.cyl(Vector3.ZERO, r, r2, a.distance_to(end), sides, color, true, xf)


func _ready() -> void:
	var b := B.new()
	b.blob(Vector3(0, 0.68, 0.23), Vector3(0.215, 0.31, 0.157), HOOD, 14)
	b.blob(Vector3(0, 0.867, 0.26), Vector3(0.239, 0.127, 0.165), Color("363345"), 14)
	rod(b, Vector3(0, 0.84, 0.17), Vector3(0, 1.026, 0.15), 0.067, 0.061, SKIN)
	for side in [-1.0, 1.0]:
		rod(b, Vector3(side * 0.04, 0.864, 0.092), Vector3(side * 0.063, 0.644, 0.06), 0.006, 0.004, Color("ddd6df"))
		rod(b, Vector3(side * 0.1, 0.45, 0.19), Vector3(side * 0.12, 0.45, -0.39), 0.115, 0.09, INK)
	# Left hand stays on the steering wheel.
	rod(b, Vector3(-0.16, 0.84, 0.21), Vector3(-0.26, 0.671, -0.04), 0.091, 0.072, HOOD)
	rod(b, Vector3(-0.26, 0.671, -0.04), Vector3(-0.15, 0.813, -0.278), 0.076, 0.051, HOOD)
	b.blob(Vector3(-0.15, 0.828, -0.306), Vector3(0.051, 0.066, 0.04), SKIN, 10)
	mesh_on(self, b)
	add_child(head)
	add_child(sleeve)
	add_child(palm)
	head.position = Vector3(0, 1.063, 0.154)
	_face()
	_hair()
	b = B.new()
	b.blob(Vector3.ZERO, Vector3.ONE * 0.094, HOOD, 10)
	var elbow := Vector3(0.054, -0.158, -0.196)
	rod(b, Vector3.ZERO, elbow, 0.091, 0.074, HOOD)
	b.blob(elbow, Vector3.ONE*0.075, HOOD, 10)
	rod(b, elbow, Vector3(0, 0, -0.464), 0.075, 0.048, Color("343142"))
	rod(b, Vector3(0, 0, -0.45), Vector3(0, 0, -0.51), 0.054, 0.045, INK)
	mesh_on(sleeve, b)
	b = B.new()
	b.blob(Vector3.ZERO, Vector3(0.05, 0.056, 0.026), SKIN, 10)
	for i in 4:
		var x := (i - 1.5) * 0.021
		rod(b, Vector3(x, 0.023, 0), Vector3(x * 1.3, 0.116 - absf(x) * 0.8, -0.012), 0.011, 0.008, SKIN)
	rod(b, Vector3(-0.028, 0, 0), Vector3(-0.071, 0.043, 0.004), 0.016, 0.012, SKIN)
	mesh_on(palm, b)
	pose(0, 0, 0, false)


func _face() -> void:
	var b := B.new()
	# Tapered jaw, cheekbones and brow.
	var profile := [
		Vector3(0.022, -0.136, 0.042), Vector3(0.065, -0.115, 0.083),
		Vector3(0.099, -0.059, 0.109), Vector3(0.108, -0.021, 0.112),
		Vector3(0.108, 0.039, 0.112), Vector3(0.102, 0.093, 0.105),
		Vector3(0.059, 0.136, 0.065), Vector3(0.001, 0.147, 0.001)]
	for j in range(1, profile.size()):
		for i in 24:
			var a := TAU * i / 24.0
			var n := TAU / 24.0
			var p := _point(profile[j-1], a)
			var q := _point(profile[j-1], a+n)
			var r := _point(profile[j], a+n)
			var s := _point(profile[j], a)
			b.quad(p, q, r, s, (s-p).cross(q-p).normalized(), SKIN)
	b.blob(Vector3(0, -0.046, -0.11), Vector3(0.014, 0.012, 0.021), Color("f2ac99"), 10)
	rod(b, Vector3(0, -0.046, -0.122), Vector3(0, 0.003, -0.108), 0.011, 0.005, SKIN)
	for side in [-1.0, 1.0]:
		var eye := Node3D.new()
		head.add_child(eye)
		lids.append(eye)
		eye.position = Vector3(side * 0.043, -0.006, -0.107)
		eye.rotation.y = -side * 0.32
		var e := B.new()
		e.blob(Vector3.ZERO, Vector3(0.025, 0.011, 0.006), Color("fff4ec"), 14)
		e.blob(Vector3(0.001, 0.001, -0.006), Vector3(0.010, 0.011, 0.003), Color("365355"), 12)
		e.blob(Vector3(0.001, 0.001, -0.008), Vector3(0.006, 0.008, 0.002), INK, 10)
		e.blob(Vector3(-0.002, 0.005, -0.01), Vector3.ONE * 0.0029, Color.WHITE)
		rod(e, Vector3(-side*0.019, 0.005, -0.005), Vector3(side*0.007, 0.011, -0.007), 0.001, 0.0035, INK)
		rod(e, Vector3(side*0.007, 0.011, -0.007), Vector3(side*0.031, 0.007, -0.005), 0.004, 0.001, INK)
		mesh_on(eye, e)
		rod(b, Vector3(side*0.018, 0.023, -0.111), Vector3(side*0.057, 0.032, -0.097), 0.004, 0.005, Color("723b3b"))
		rod(b, Vector3(side*0.057, 0.032, -0.097), Vector3(side*0.077, 0.023, -0.081), 0.005, 0.001, Color("723b3b"))
		# Low, thick black frames with rounded corners.
		var outline := [Vector2(0.009, 0.016), Vector2(0.088, 0.019), Vector2(0.092, 0.011), Vector2(0.086, -0.028),
			Vector2(0.078, -0.036), Vector2(0.024, -0.036), Vector2(0.014, -0.030), Vector2(0.008, 0.007)]
		for i in outline.size():
			var a: Vector2 = outline[i-1]
			var c: Vector2 = outline[i]
			var p := Vector3(a.x*side, a.y, -0.138 + a.x*0.19)
			var q := Vector3(c.x*side, c.y, -0.138 + c.x*0.19)
			rod(b, p, q, 0.0044, 0.0044, INK)
			b.blob(q, Vector3.ONE * 0.0047, INK)
		rod(b, Vector3(side*0.09, 0, -0.12), Vector3(side*0.114, -0.002, 0.015), 0.006, 0.004, INK)
		rod(b, Vector3(0, -0.076, -0.115), Vector3(side*0.032, -0.075, -0.106), 0.006, 0.002, Color("b94761"))
	rod(b, Vector3(-0.01, 0.008, -0.135), Vector3(0.01, 0.008, -0.135), 0.004, 0.004, INK)
	mesh_on(head, b)
	head.add_child(mouth)
	mouth.position = Vector3(0, -0.079, -0.114)
	b = B.new()
	b.blob(Vector3.ZERO, Vector3(0.026, 0.003, 0.005), Color("612136"), 10)
	b.blob(Vector3(0, -0.005, 0.001), Vector3(0.023, 0.004, 0.006), Color("e86678"), 12)
	mesh_on(mouth, b)


func _point(section: Vector3, a: float) -> Vector3:
	return Vector3(section.x * sin(a), section.y, -section.z * cos(a) + minf(0, section.y + 0.06) * 0.68)


func _hair() -> void:
	var b := B.new()
	b.blob(Vector3(0, 0.054, 0.035), Vector3(0.147, 0.139, 0.141), Color("a24563"), 18)
	for side in [-1.0, 1.0]:
		for i in 15:
			var a := i / 14.0 * 2.04
			var x: float = cos(a) * side
			var z := sin(a)
			var base := Vector3(x*0.022, 0.164, 0.014 + 0.033*z)
			var crown := Vector3(x*0.094, 0.127, -0.057+0.164*z)
			var temple := Vector3(x*0.131, -0.019, -0.065+0.185*z)
			var tip := Vector3(x*(0.17 + 0.035*sin(i)), -0.41 + 0.045*cos(i*3.0), -0.176 + 0.323*z)
			var col: Color = HAIR[i%4]
			rod(b, base, crown, 0.026, 0.042, Color("76364b").lerp(col, 0.4))
			rod(b, crown, temple, 0.045, 0.034, col)
			var curl := temple.lerp(tip, 0.68) + Vector3(side*0.047, 0, -0.026)
			rod(b, temple, curl, 0.035, 0.024, col)
			rod(b, curl, tip, 0.024, 0.001, col)
			rod(b, crown, temple + Vector3(0.051*side, -0.049, -0.012), 0.04, 0.001, HAIR[(i+1)%4])
		for i in 8:
			var u := i/7.0
			var top := Vector3(side*0.015, 0.167, -0.013)
			var fringe := Vector3(side*(0.007+0.077*u), 0.098, -0.11 + 0.036*u)
			var end := Vector3(side*(0.017+0.121*u), 0.047 - 0.036*u + sin(i*2.7)*0.012, -0.13+0.045*u)
			rod(b, top, fringe, 0.024, 0.022, Color("b45571"))
			rod(b, fringe, end, 0.024, 0.001, HAIR[i%4])
	mesh_on(head, b)


func pose(t: float, look: float, push: float, talking: bool) -> void:
	head.rotation = Vector3(-0.025 + sin(t*4)*0.028, -1.49*look + sin(t*2)*0.052, -0.08*look + 0.17*push)
	head.position.x = push*0.09
	head.position.y = 1.063 + 0.005*sin(t*3) - push*0.036
	mouth.scale.y = 1.0 + (absf(sin(t*18))*1.6 if talking else 0.0)
	for lid in lids:
		lid.scale.y = clampf(absf(fmod(t, 2.67) - 1.2) * 16.0, 0.05, 1.0)
	sleeve.position = Vector3(0.173 + push*0.05, 0.824, 0.193)
	palm.position = Vector3(0.142, 0.807, -0.31).lerp(Vector3(0.743, 0.958, 0.201), push)
	var reach := palm.position - sleeve.position
	sleeve.basis = Basis.looking_at(reach).scaled_local(Vector3(1, 1, reach.length() / 0.51))
	palm.rotation = Vector3(-0.3, -1.48 * push, -0.15)
