extends RefCounted
## Same low-poly meshes on the belt and in Anton's hands. Muzzle along -Z.
const B := AkademKit.Builder
const Shape := preload("res://scripts/sonya.gd")
const INK := Color("161a22")
const STEEL := Color("545e69")
const GUN := Color("343b45")
const EDGE := Color("84909b")
const RED := Color("bd3923")
const BRASS := Color("e79d35")
const FIRE := 0
const DRUM := 1
const EYES := 2


static func make(item: int, in_hand := false) -> MeshInstance3D:
	var b := B.new()
	match item:
		FIRE: _torch(b)
		DRUM: _launcher(b)
		EYES: _glasses(b)
	if in_hand:
		_hand(b, -0.37 if item == DRUM else -0.30)
	var model := MeshInstance3D.new()
	model.mesh = b.commit()
	model.layers = Models.MOVING
	if in_hand:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/viewmodel_vc.gdshader")
		mat.set_shader_parameter("glow", 0.21)
		mat.set_shader_parameter("roughness", 0.48)
		model.material_override = mat
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return model


static func _tube(b: B, y: float, start: float, end: float, r: float, color: Color, x := 0.0) -> void:
	var center := Vector3(x, y, start)
	Shape.rod(b, center, Vector3(x, y, end), r, r, color, 16)
	# Builder caps only the far end. Lenses and muzzles also face the aisle.
	for i in 16:
		var a := Vector2.from_angle(i * TAU / 16) * r
		var c := Vector2.from_angle((i+1) * TAU / 16) * r
		b.tri(center, center + Vector3(a.x,a.y,0), center + Vector3(c.x,c.y,0), Vector3.FORWARD, color)


static func _block(b: B, at: Vector3, size: Vector3, color: Color, tilt := 0.0) -> void:
	b.box(Vector3.ZERO, size, color, Transform3D(Basis(Vector3.RIGHT, tilt), at), false)


static func _launcher(b: B) -> void:
	# Six chambers around a lowered axle. The top one meets the barrel.
	_tube(b, -0.083, -0.155, 0.062, 0.122, GUN)
	for i in 6:
		var a := i * TAU / 6
		var y := -0.083 + 0.083 * cos(a)
		var x := 0.083 * sin(a)
		_tube(b, y, -0.15, 0.06, 0.052, STEEL, x)
		_tube(b, y, 0.06, 0.075, 0.041, INK, x)
		_tube(b, y, 0.075, 0.077, 0.034, BRASS, x)
	for z: float in [-0.17, 0.056]:
		_tube(b, -0.083, z, z+0.022, 0.136, GUN)
		_tube(b, -0.083, z+0.007, z+0.012, 0.137, EDGE)
	_block(b, Vector3(0, 0.026, 0.04), Vector3(0.083, 0.093, 0.48), GUN)
	_block(b, Vector3(0,-0.056,0.139), Vector3(0.074,0.13,0.127), STEEL)
	_block(b, Vector3(0,-0.132,0.2), Vector3(0.061,0.17,0.071), INK, -0.32)
	_tube(b, 0.029, 0.218, 0.466, 0.043, INK)
	_block(b, Vector3(0,0.024,0.38), Vector3(0.078,0.09,0.21), STEEL)
	_block(b, Vector3(0,-0.029,0.471), Vector3(0.087,0.211,0.047), GUN, -0.1)
	Shape.rod(b, Vector3(0,-0.119,0.46), Vector3(0,0,0.285), 0.023, 0.027, INK)
	_tube(b, 0, -0.53, -0.16, 0.051, STEEL)
	_tube(b, 0, -0.544, -0.466, 0.057, GUN)
	_tube(b, 0, -0.546, -0.544, 0.043, INK)
	for i in 11:
		for x: float in [-0.047,0.047]:
			_block(b, Vector3(x,0,-0.21-i*0.022), Vector3(0.012,0.043,0.012), INK, 0.21)
	_block(b, Vector3(0, -0.065, -0.335), Vector3(0.063,0.042,0.25), INK)
	for i in 22:
		_block(b, Vector3(0,0.081,0.18-0.029*i), Vector3(0.057,0.019,0.016), STEEL)
	for z: float in [-0.44,0.137]:
		_block(b, Vector3(0,0.104,z), Vector3(0.019,0.045,0.016), INK)
		_block(b, Vector3(0,0.125,z+0.01), Vector3(0.012,0.009,0.005), Color("acf75c"))
	for i in 7:
		b.cyl(Vector3(0,-0.235+i*0.023,-0.37),0.034,0.03,0.024,10,INK)
	for x: float in [-0.047,0.047]:
		for z: float in [-0.17,0.09,0.199]:
			Shape.rod(b, Vector3(x,0.037,z), Vector3(x*1.12,0.037,z), 0.012,0.012,EDGE)


static func _torch(b: B) -> void:
	_tube(b, 0, -0.52, 0.24, 0.042, GUN)
	_tube(b, 0, -0.41, -0.12, 0.05, BRASS)
	for i in 9:
		_tube(b, 0, -0.395+i*0.028, -0.385+i*0.028, 0.055, INK)
	_tube(b, 0, -0.55, -0.427, 0.071, GUN)
	_tube(b, 0, -0.556, -0.535, 0.074, RED)
	_tube(b, 0, -0.558, -0.556, 0.055, INK)
	_tube(b, -0.073, -0.565, -0.45, 0.018, BRASS)
	for side: float in [-1, 1]:
		var x := side * 0.079
		_tube(b, -0.047, -0.126, 0.227, 0.07, RED, x)
		for z: float in [-0.125, 0.22]:
			b.blob(Vector3(x,-0.047,z), Vector3(0.07,0.07,0.046), RED, 12)
		for z: float in [-0.087, 0.14, 0.177]:
			_tube(b, -0.047, z, z+0.022, 0.073, INK if z < 0.17 else BRASS, x)
		Shape.rod(b, Vector3(x,-0.047,0.235), Vector3(x*0.5,-0.08,0.31),0.018,0.018,BRASS)
		Shape.rod(b, Vector3(x*0.5,-0.08,0.31),Vector3(0,-0.14,0.23),0.018,0.018,INK)
	for z: float in [-0.3, 0.22]:
		_block(b, Vector3(0,-0.127,z),Vector3(0.058,0.18,0.068),INK)
	_tube(b, 0.058, 0.08, 0.132, 0.05, INK)
	_tube(b, 0.058, 0.132, 0.135, 0.041, Color("fff0bc"))
	Shape.rod(b, Vector3(0,0.058,0.138),Vector3(0.023,0.082,0.138),0.004,0.003, RED)
	_block(b, Vector3(0,0.062,-0.09), Vector3(0.078,0.066,0.042),BRASS)


static func _glasses(b: B) -> void:
	# Two red lenses, an arched bridge and folded-down tips on the temples.
	_block(b, Vector3(0,0.035,0), Vector3(0.108,0.023,0.028), INK)
	for side: float in [-1, 1]:
		var x := side * 0.132
		_tube(b, 0,-0.035,0.013,0.112,INK,x)
		_tube(b, 0,-0.039,-0.034,0.098,BRASS,x)
		_tube(b, 0,-0.043,-0.038,0.091,Color("ab0c2c"),x)
		_tube(b, 0,-0.046,-0.042,0.077,Color("f81731"),x)
		_tube(b, 0,-0.050,-0.045,0.033,Color("ff8a5a"),x)
		Shape.rod(b,Vector3(x-0.05,0.018,-0.05),Vector3(x-0.012,0.061,-0.05),0.008,0.008,Color("ffebd8"))
		_block(b, Vector3(side*0.236,0.033,0.15),Vector3(0.028,0.034,0.35),INK)
		_block(b, Vector3(side*0.236,0.033,0.005),Vector3(0.036,0.044,0.055),BRASS)
		_block(b, Vector3(side*0.236,-0.015,0.366),Vector3(0.032,0.048,0.16),INK,0.74)


static func _hand(b: B, z: float) -> void:
	var grip := Vector3(-0.035, -0.142, z)
	Shape.rod(b, Vector3(-0.57,-0.47,0.22),grip,0.099,0.068,Scooter.CLOTH,10)
	b.blob(grip,Vector3(0.071,0.078,0.067),Scooter.GLOVE,10)
	for i in 4:
		_block(b, Vector3(-0.006,-0.093-i*0.031,z+0.033),Vector3(0.097,0.028,0.051),Scooter.KNUCKLE)
	_block(b, grip+Vector3(-0.008,0.058,0.021), Vector3(0.053,0.038,0.081),Scooter.GLOVE,-0.26)
