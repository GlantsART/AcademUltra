extends RefCounted
const Driver := preload("res://scripts/sonya.gd")
const B := AkademKit.Builder


static func launcher(g: Granny) -> Node3D:
	var prop := Models.find(g.model, "Weapon")
	if prop:
		prop.hide()
	var b := B.new()
	var metal := Color("303138")
	var grip := Color("96502b")
	var olive := Color("596638")
	Driver.rod(b, Vector3.BACK*0.55, Vector3.FORWARD*0.89, 0.081, 0.072, metal, 16)
	Driver.rod(b, Vector3.BACK*0.32, Vector3.BACK*0.63, 0.077, 0.162, metal, 16)
	Driver.rod(b, Vector3.BACK*0.63, Vector3.BACK*0.64, 0.137, 0.137, Color.BLACK, 16)
	Driver.rod(b, Vector3.BACK*0.26, Vector3.FORWARD*0.16, 0.09, 0.09, grip)
	Driver.rod(b, Vector3.FORWARD*0.2, Vector3.FORWARD*0.66, 0.08, 0.082, olive)
	Driver.rod(b, Vector3.FORWARD*0.757, Vector3.FORWARD*0.926, 0.101, 0.101, metal, 16)
	Driver.rod(b, Vector3.FORWARD*0.926, Vector3.FORWARD*0.93, 0.074, 0.074, Color.BLACK, 16)
	for z in [-0.41, -0.22]:
		b.box(Vector3(0, -0.118, z), Vector3(0.058, 0.214, 0.079), grip)
	b.box(Vector3(0.035, 0.118, -0.27), Vector3(0.056, 0.154, 0.064), metal)
	Driver.rod(b, Vector3(0.035, 0.181, -0.09), Vector3(0.035, 0.181, -0.43), 0.055, 0.064, metal)
	Driver.rod(b, Vector3(0.035, 0.181, -0.43), Vector3(0.035, 0.181, -0.44), 0.043, 0.043, Color("dc4022"))
	var tube := Driver.mesh_on(g, b)
	tube.position = Vector3(0.245, 1.34, -0.116)
	tube.reparent(g.parts["Torso"])
	return tube


## The bag behind her left hip, where the grenades come from. In the granny's space, scale 1.
static func grenade_bag(g: Granny) -> Node3D:
	var b := B.new()
	var cloth := Color("6b5a3a")
	b.box(Vector3(0, 0, 0), Vector3(0.34, 0.31, 0.24), cloth, Transform3D.IDENTITY, false)
	b.box(Vector3(0, 0.10, 0.125), Vector3(0.36, 0.14, 0.02), Color("54452b"))
	b.box(Vector3(0, 0.05, 0.14), Vector3(0.05, 0.06, 0.02), Color("b99a55"))
	for side in [-1.0, 1.0]:   # spare ones look out
		Driver.rod(b, Vector3(side*0.085, 0.12, 0), Vector3(side*0.085, 0.31, 0), 0.075, 0.004, Color("728549"))
	var bag := Driver.mesh_on(g, b)
	bag.position = Vector3(-0.26, 0.56, 0.27) * g.model.scale.y
	bag.rotation.y = -0.35
	return bag


static func warhead(root: Node3D, fired := false) -> Node3D:
	var b := B.new()
	Driver.rod(b, Vector3.BACK*0.24, Vector3.ZERO, 0.075, 0.143, Color("647229"))
	Driver.rod(b, Vector3.ZERO, Vector3.FORWARD*0.33, 0.143, 0.004, Color("728549"))
	if fired:
		Driver.rod(b, Vector3.BACK*0.18, Vector3.BACK*0.86, 0.115, 0.01, Color("ff9329"))
	return Driver.mesh_on(root, b)


static func rocket(root: Node3D) -> Node3D:
	var missile := warhead(root, true)
	var glow := OmniLight3D.new()
	glow.omni_range = 2.9
	glow.light_energy = 6
	glow.light_color = Color("ff963b")
	missile.add_child(glow)
	return missile


## Low poly volumetric puffs. World-space particles stay behind moving wheels and the rocket.
static func plume(root: Node3D, tint: Color, size: float, speed: float, life: float, count: int, fire := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = count
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 43
	p.gravity = Vector3(0, speed*0.4, 0)
	p.initial_velocity_min = speed*0.45
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.54
	p.scale_amount_max = 1.28
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size*2.0
	sm.radial_segments = 7
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	p.mesh = sm
	p.color_ramp = Gradient.new()
	p.color_ramp.colors = PackedColorArray([Color("fff4b6") if fire else tint, tint, Color(tint, 0.0)])
	p.color_ramp.offsets = PackedFloat32Array([0, 0.4, 1])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	return p


static func ignite(root: Node3D) -> void:
	var flash := OmniLight3D.new()
	flash.position = Vector3.UP*1.36
	flash.light_color = Color("ff8739")
	flash.light_energy = 92.0
	flash.omni_range = 16.0
	root.add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 6.0, 0.84)
	tw.tween_property(flash, "omni_range", 4.0, 1.0)
	var blast := plume(root, Color("ff681c"), 1.29, 5.8, 1.07, 54, true)
	blast.spread = 86
	blast.position = Vector3.UP * 0.89
	blast.one_shot = true
	blast.explosiveness = 0.89
	blast.emitting = true
	for i in 3:
		var at := Vector3(0.27*cos(i*3.0), 0.67, (i-1)*1.26)
		var fire := plume(root, Color("ff5812"), 0.56, 2.48, 0.61, 24, true)
		fire.position = at
		fire.emitting = true
		var smoke := plume(root, Color(0.115, 0.093, 0.13, 0.71), 0.98, 3.8, 3.02, 35)
		smoke.position = at + Vector3.UP*0.91
		smoke.emitting = true
		Effects.sparks(root.to_global(at), Vector3.UP)
	for i in 13:
		var a := TAU*i/13
		var b := B.new()
		b.box(Vector3.ZERO, Vector3(randf_range(0.08, 0.53), 0.055, 0.24), Color("391d28") if i%2 else Color("ad2639"), Transform3D.IDENTITY, false)
		var shard := Driver.mesh_on(root, b)
		shard.position = Vector3.UP
		var end := Vector3(cos(a), 0, sin(a))*randf_range(2, 5)
		var spin := Vector3(randf_range(2, 9), a, 4)
		var arc := shard.create_tween()
		arc.tween_method(func(k: float):
			shard.position = end*k + Vector3.UP*(1.0-k+0.11+15.0*k*(1-k))
			shard.rotation = spin*k
		, 0.0, 1.0, randf_range(1.2, 1.86))
