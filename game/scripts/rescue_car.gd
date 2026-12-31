extends Node3D
## The same coupe is seen from below, from the passenger seat and from the pavement.
const Driver := preload("res://scripts/sonya.gd")
const B := AkademKit.Builder
const RED := Color("e51546")
const PINK := Color("ff4362")
const DARK := Color("820e30")
const CARBON := Color("151523")
const TRIM := Color("353349")
const CHROME := Color("c2cde5")
const CYAN := Color("80f8ff")
var body := Node3D.new()
var driver := Driver.new()
var door := Node3D.new()
var wheels: Array[Node3D] = []
var lamps := Node3D.new()
var cabin := Node3D.new()
var wheel_angle := 0.0


func _ready() -> void:
	add_child(body)
	body.add_child(lamps)
	body.add_child(cabin)
	body.add_child(door)
	cabin.add_child(driver)
	driver.position.x = -0.4
	_shell()
	_doors()
	_interior()
	for side in [-1.0, 1.0]:
		for z in [-1.39, 1.42]:
			_wheel(side, z)


func _shell() -> void:
	var b := B.new()
	var light := B.new()
	b.box(Vector3(0, 0.214, 0), Vector3(1.79, 0.13, 4.46), CARBON, Transform3D.IDENTITY, false)
	# Full-width nose and rear deck with bevelled body panels.
	var sections := [Vector3(0.88, 0.47, -2.29), Vector3(1, 0.71, -1.68), Vector3(0.94, 0.755, -0.66),
		Vector3(0.96, 0.83, 0.87), Vector3(1.025, 0.84, 1.45), Vector3(0.94, 0.745, 2.17)]
	for i in range(1, sections.size()):
		if i == 3:
			continue
		var a: Vector3 = sections[i-1]
		var c: Vector3 = sections[i]
		var n := Vector3(0, c.z-a.z, a.y-c.y).normalized()
		b.quad(Vector3(-a.x, a.y, a.z), a, c, Vector3(-c.x, c.y, c.z), n, RED)
		for side in [-1.0, 1.0]:
			for stripe in [0.036, 0.285]:
				var w := 0.218 if stripe < 0.1 else 0.026
				b.quad(Vector3(stripe*side, a.y+0.004, a.z), Vector3((stripe+w)*side, a.y+0.004, a.z),
					Vector3((stripe+w)*side, c.y+0.004, c.z), Vector3(stripe*side, c.y+0.004, c.z), n, CARBON)
			var p := a * Vector3(side, 1, 1)
			var q := c * Vector3(side, 1, 1)
			b.quad(p, q, Vector3(q.x, 0.24, q.z), Vector3(p.x, 0.24, p.z), Vector3.RIGHT*side, RED)
			Driver.rod(b, p, q, 0.036, 0.047, PINK)
	b.box(Vector3(0, 0.362, -2.24), Vector3(1.8, 0.219, 0.13), RED)
	b.box(Vector3(0, 0.345, -2.317), Vector3(1.32, 0.17, 0.038), CARBON)
	b.box(Vector3(0, 0.21, -2.287), Vector3(1.94, 0.07, 0.26), CARBON, Transform3D.IDENTITY, false)
	b.box(Vector3(0, 0.493, 2.124), Vector3(1.9, 0.51, 0.12), DARK)
	b.box(Vector3(0, 0.537, 2.19), Vector3(1.89, 0.222, 0.04), CARBON)
	b.box(Vector3(0, 1.051, 1.976), Vector3(2.02, 0.053, 0.267), CARBON, Transform3D.IDENTITY, false)
	b.box(Vector3(0, 1.063, 2.107), Vector3(2.03, 0.02, 0.032), RED)
	b.box(Vector3(0, 1.317, 0.354), Vector3(1.56, 0.067, 0.89), CARBON, Transform3D.IDENTITY, false)
	for s in [-1.0, 1.0]:
		Driver.rod(b, Vector3(s*0.872, 0.73, -0.71), Vector3(s*0.746, 1.31, -0.069), 0.047, 0.042, RED)
		Driver.rod(b, Vector3(s*0.75, 1.31, -0.07), Vector3(s*0.751, 1.31, 0.81), 0.046, 0.045, PINK)
		Driver.rod(b, Vector3(s*0.749, 1.31, 0.79), Vector3(s*0.896, 0.802, 1.65), 0.084, 0.128, RED)
		b.box(Vector3(s*0.94, 0.224, 0), Vector3(0.19, 0.134, 2.32), DARK, Transform3D.IDENTITY, false)
		b.box(Vector3(s*0.664, 0.93, 1.98), Vector3(0.051, 0.25, 0.17), TRIM)
		b.box(Vector3(s*1.018, 1.051, 1.99), Vector3(0.025, 0.151, 0.36), RED)
		b.box(Vector3(s*0.65, 0.496, -2.249), Vector3(0.493, 0.114, 0.172), CARBON)
		light.box(Vector3(s*0.65, 0.516, -2.341), Vector3(0.451, 0.043, 0.021), CYAN)
		light.box(Vector3(s*0.863, 0.467, -2.34), Vector3(0.032, 0.103, 0.023), CYAN)
		light.box(Vector3(s*0.923, 0.169, 0), Vector3(0.048, 0.024, 2.05), CYAN, Transform3D.IDENTITY, false)
		for x in [0.531, 0.775]:
			Driver.rod(light, Vector3(s*x, 0.55, 2.21), Vector3(s*x, 0.55, 2.23), 0.09, 0.09, Color("ff122e"), 14)
			Driver.rod(b, Vector3(s*x, 0.55, 2.23), Vector3(s*x, 0.55, 2.241), 0.052, 0.052, CARBON, 14)
			Driver.rod(b, Vector3(s*x, 0.28, 2.08), Vector3(s*x, 0.28, 2.28), 0.097, 0.092, CHROME, 14)
			Driver.rod(b, Vector3(s*x, 0.28, 2.28), Vector3(s*x, 0.28, 2.29), 0.075, 0.075, CARBON, 14)
		# Vent channels, apron and mechanical detail visible as the car passes overhead.
		Driver.rod(b, Vector3(s*0.345, 0.144, -1.98), Vector3(s*0.554, 0.143, 2.086), 0.054, 0.054, TRIM)
		for i in 7:
			b.box(Vector3(s*0.664, 0.151, i*0.18 - 0.54), Vector3(0.288, 0.03, 0.055), TRIM, Transform3D.IDENTITY, false)
	# Sloping rear glass
	b.quad(Vector3(-0.75, 1.312, 0.80), Vector3(0.75, 1.312, 0.8), Vector3(0.9, 0.83, 1.67),
		Vector3(-0.9, 0.83, 1.67), Vector3(0, 0.86, 0.5), Color("273450"))
	for s in [-1.0, 1.0]:
		_arch(b, s, -1.39, 0.44)
		_arch(b, s, 1.42, 0.455)
	var shell := Driver.mesh_on(body, b)
	var paint := AkademKit.material().duplicate() as StandardMaterial3D
	paint.roughness = 0.33
	paint.metallic = 0.23
	shell.material_override = paint
	var glow := Driver.mesh_on(lamps, light)
	var mat := AkademKit.material().duplicate() as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = mat


## A flared wing over a wheel: the hood and the deck are lower than the wheel's crest. It slopes into the body on
## the inside, the well behind the wheel is dark. `r`: the opening, 7 cm more than the wheel for the springs.
func _arch(b: B, s: float, z: float, r: float) -> void:
	const PARTS := 14
	for i in PARTS:
		var u := []
		for a: float in [lerpf(-0.22, PI + 0.22, float(i) / PARTS), lerpf(-0.22, PI + 0.22, (i + 1.0) / PARTS)]:
			u.append(Vector3(0, sin(a), cos(a)))
		var n: Vector3 = (u[0] + u[1]).normalized()
		var at := func(x: float, radius: float, k: int) -> Vector3:
			return Vector3(s*x, 0.371, z) + u[k]*radius
		var outer := r + 0.032
		b.quad(at.call(0.83, outer, 0), at.call(1.17, outer, 0), at.call(1.17, outer, 1), at.call(0.83, outer, 1), n, RED)
		b.quad(at.call(0.58, 0.34, 0), at.call(0.83, outer, 0), at.call(0.83, outer, 1), at.call(0.58, 0.34, 1), (n - Vector3(s*0.5, 0, 0)).normalized(), RED)
		b.quad(at.call(1.17, r, 0), at.call(1.17, outer, 0), at.call(1.17, outer, 1), at.call(1.17, r, 1), Vector3(s, 0, 0), PINK)
		b.quad(at.call(1.035, r, 0), at.call(1.17, r, 0), at.call(1.17, r, 1), at.call(1.035, r, 1), -n, CARBON)
		b.tri(Vector3(s*1.035, 0.371, z), at.call(1.035, r, 0), at.call(1.035, r, 1), Vector3(s, 0, 0), CARBON)


func _doors() -> void:
	door.position = Vector3(0.932, 0, -0.667)
	for s in [-1.0, 1.0]:
		var b := B.new()
		b.box(Vector3(0, 0.525, 0.77), Vector3(0.115, 0.489, 1.542), RED)
		b.box(Vector3(-s*0.066, 0.542, 0.77), Vector3(0.043, 0.438, 1.491), TRIM)
		b.box(Vector3(-s*0.112, 0.591, 0.78), Vector3(0.109, 0.093, 0.568), CARBON)
		b.box(Vector3(s*0.059, 0.633, 1.243), Vector3(0.023, 0.038, 0.207), CARBON)
		b.box(Vector3(0, 0.771, 0.77), Vector3(0.13, 0.038, 1.543), CARBON)
		b.box(Vector3(s*0.125, 0.859, 0.12), Vector3(0.284, 0.086, 0.16), DARK)
		b.box(Vector3(s*0.145, 0.859, 0.203), Vector3(0.228, 0.066, 0.01), CHROME)
		Driver.rod(b, Vector3(s*0.059, 0.35, 0), Vector3(s*0.062, 0.46, 1.53), 0.036, 0.095, CARBON)
		if s > 0:
			Driver.mesh_on(door, b)
		else:
			Driver.mesh_on(body, b).position = Vector3(-door.position.x, 0, door.position.z)


func _interior() -> void:
	var b := B.new()
	b.box(Vector3(0, 0.601, -0.567), Vector3(1.795, 0.31, 0.297), CARBON)
	b.box(Vector3(0, 0.692, -0.406), Vector3(1.74, 0.016, 0.015), RED)
	b.box(Vector3(0, 0.425, 0.029), Vector3(0.192, 0.305, 1.045), TRIM)
	b.box(Vector3(0, 0.725, -0.396), Vector3(0.325, 0.208, 0.052), TRIM)
	b.box(Vector3(0, 0.725, -0.36), Vector3(0.29, 0.174, 0.022), CARBON)
	for i in 12:
		var h := 0.034 + 0.058*absf(sin(i*0.66))
		b.box(Vector3(i*0.021-0.12, 0.661+h*0.5, -0.344), Vector3(0.013, h, 0.014), CYAN if i < 8 else RED)
	Driver.rod(b, Vector3(0, 0.528, -0.142), Vector3(0, 0.683, -0.102), 0.022, 0.012, CHROME)
	b.blob(Vector3(0, 0.691, -0.102), Vector3.ONE * 0.041, CARBON)
	for s in [-1.0, 1.0]:
		b.box(Vector3(0.399*s, 0.371, 0.138), Vector3(0.5, 0.131, 0.56), CARBON)
		b.box(Vector3(0.399*s, 0.654, 0.479), Vector3(0.49, 0.591, 0.134), TRIM)
		b.box(Vector3(0.399*s, 1.019, 0.48), Vector3(0.302, 0.218, 0.124), CARBON)
		for j in [-0.22, 0.22]:
			b.box(Vector3(0.399*s+j, 0.656, 0.375), Vector3(0.071, 0.575, 0.141), DARK)
	b.box(Vector3(0, 0.717, 0.85), Vector3(1.66, 0.842, 0.16), CARBON)
	var hub := Vector3(-0.4, 0.748, -0.312)
	Driver.rod(b, hub-Vector3.BACK*0.21, hub, 0.058, 0.071, TRIM)
	for i in 24:
		var a := TAU*i/24.0
		var v := Vector3(cos(a), sin(a), -0.35*sin(a))*0.171
		var w := Vector3(cos(a+TAU/24), sin(a+TAU/24), -0.35*sin(a+TAU/24))*0.171
		Driver.rod(b, hub+v, hub+w, 0.019, 0.019, RED if i == 6 else CARBON)
		if i in [0, 12, 18]:
			Driver.rod(b, hub, hub+v, 0.021, 0.018, CHROME)
	Driver.mesh_on(cabin, b)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.136, 1.106, -0.207)
	fill.light_color = Color("fff2ed")
	fill.light_energy = 0.46
	fill.omni_range = 1.19
	cabin.add_child(fill)


func _wheel(s: float, z: float) -> void:
	var b := B.new()
	var out := Vector3.RIGHT*s
	Driver.rod(b, -out*0.154, out*0.15, 0.368, 0.368, Color("0b0d18"), 24)
	Driver.rod(b, out*0.15, out*0.159, 0.277, 0.277, CHROME, 24)
	Driver.rod(b, out*0.159, out*0.164, 0.25, 0.25, TRIM, 24)
	Driver.rod(b, out*0.164, out*0.19, 0.059, 0.059, RED, 12)
	for i in 10:
		var a := i*TAU/10
		Driver.rod(b, out*0.167, out*0.17 + Vector3(0, sin(a), cos(a))*0.266, 0.032, 0.013, CHROME, 5)
	var wheel := Driver.mesh_on(self, b)
	wheel.position = Vector3(s*0.956, 0.371, z)
	wheels.append(wheel)


func drive(dt: float, speed: float, steer: float) -> void:
	wheel_angle -= dt * speed / 0.37
	for wheel in wheels:
		wheel.rotation = Vector3(wheel_angle, steer if wheel.position.z < 0 else 0.0, 0)


func burn() -> void:
	cabin.hide()
	lamps.hide()
	door.hide()
	var charred := StandardMaterial3D.new()
	charred.albedo_color = Color("281c25")
	for piece in body.get_children():
		if piece is MeshInstance3D:
			piece.material_override = charred
	# burnt down to the rims: the body has sunk, the wheels stay under the wings
	for wheel in wheels:
		wheel.scale = Vector3.ONE * 0.86
		wheel.position.y = 0.3
	body.rotation.z = -0.1
	body.position.y = -0.095
