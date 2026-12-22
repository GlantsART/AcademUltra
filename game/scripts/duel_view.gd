extends Node3D
## First-person gloves and boot, and the champion's rigid GLB limbs.
const Duel := preload("res://scripts/duel.gd")
const M := Duel.Move
var gloves: Array[MeshInstance3D] = []
var boot: MeshInstance3D
var material := ShaderMaterial.new()
var clock := 0.0


func _piece(b: AkademKit.Builder) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = b.commit()
	m.layers = Models.MOVING
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func _ready() -> void:
	material.shader = preload("res://scripts/viewmodel_vc.gdshader")
	material.set_shader_parameter("glow", 0.18)
	for side: float in [-1.0, 1.0]:
		var b := AkademKit.Builder.new()
		b.box(Vector3(0, -0.01, 0.0), Vector3(0.118, 0.12, 0.114), Scooter.GLOVE)
		for j in 4:
			var x := (j - 1.5) * 0.031
			b.box(Vector3(x, 0.026 - absf(x) * 0.24, -0.018), Vector3(0.028, 0.105, 0.116), Scooter.KNUCKLE)
		b.box(Vector3(0, -0.007, 0.057), Vector3(0.09, 0.05, 0.012), Color("29383e"))
		b.box(Vector3(0, -0.007, 0.065), Vector3(0.055, 0.012, 0.006), Color("bc9952"))
		b.box(Vector3(-side * 0.06, -0.018, -0.011), Vector3(0.045, 0.062, 0.099), Scooter.GLOVE)
		b.box(Vector3(0, -0.082, 0.061), Vector3(0.129, 0.09, 0.13), Scooter.CUFF)
		b.box(Vector3(0, -0.255, 0.136), Vector3(0.145, 0.34, 0.154), Scooter.CLOTH,
			Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0, 0, -0.036)))
		gloves.append(_piece(b))
	var leg := AkademKit.Builder.new()
	leg.box(Vector3(0, -0.11, 0.38), Vector3(0.17, 0.2, 0.71), Color("364354"))
	leg.box(Vector3(0, 0, 0), Vector3(0.157, 0.26, 0.18), Color("352f2a"))
	leg.box(Vector3(0, 0, -0.088), Vector3(0.164, 0.28, 0.042), Color("191c20"))
	for k in 5:
		leg.box(Vector3(0, -0.11 + k * 0.052, -0.112), Vector3(0.15, 0.022, 0.025), Color("434441"))
	boot = _piece(leg)


func pose(dt: float, f: Duel.Fighter) -> void:
	clock += dt
	var swing := f.swing()
	var block := f.action == M.GUARD
	var foot := swing if f.action == M.KICK else 0.0
	boot.visible = foot > 0.03
	boot.position = Vector3(0.13, -0.84 + foot * 0.61, -0.45 - foot * 0.43)
	boot.rotation.x = -0.42 * foot
	for i in 2:
		var s := i * 2.0 - 1.0
		var rest := Vector3(s * 0.25, -0.184 + sin(clock * 4 + s) * 0.009, -0.46)
		var rot := Vector3(0.0, -s * 0.25, -s * 0.22)
		if block:
			rest = Vector3(s * 0.088, -0.054, -0.31)
			rot.z = s * 0.36
		elif f.action == M.CHARGE and i == 1:
			var t := minf(1, f.age / Duel.CHARGE_TIME)
			rest += Vector3(0.014, t * 0.082, t * 0.086)
			rot.z -= t * 0.84
		elif (f.action == M.JAB and i == 0) or (f.action in [M.HEAVY, M.COUNTER] and i == 1):
			rest = rest.lerp(Vector3(s * 0.034, -0.023, -0.72), swing)
			rot.x -= swing * 1.15
			rot.z += swing * s * 0.72
		elif f.action == M.STUN:
			rest.y -= 0.14
		gloves[i].position = gloves[i].position.lerp(rest, minf(1, dt * 32))
		gloves[i].rotation = gloves[i].rotation.lerp(rot, minf(1, dt * 32))


static func spectator(g: Granny, dt: float, t: float, player_pos: Vector3) -> void:
	g._animate(dt, 0.0)
	var shove := 1.0 - smoothstep(0.68, 1.25, g.global_position.distance_to(player_pos))
	var cheer := smoothstep(0.25, 0.9, sin(t * 2.5))
	var torso: Transform3D = g.rest.Torso
	g.parts.Torso.transform = Transform3D(Basis(Vector3.RIGHT, -shove * 0.36) * torso.basis, torso.origin)
	for arm in ["Arm_L", "Arm_R"]:
		var tr: Transform3D = g.rest[arm]
		var angle := lerpf(0.12 + (cheer * 2.18 if arm == "Arm_L" else 0.0), 1.72, shove)
		g.parts[arm].transform = Transform3D(Basis(Vector3.RIGHT, angle) * tr.basis, tr.origin)


static func opponent(g: Granny, f: Duel.Fighter, dt: float, speed: float) -> void:
	g._animate(dt, speed)
	var swing := f.swing()
	var charge := minf(f.age / Duel.CHARGE_TIME, 1.0) if f.action == M.CHARGE else 0.0
	var lean := -0.16 - swing * 0.29
	if f.action == M.STUN:
		lean = 0.36 * (1.0 - f.age / f.duration)
	elif f.action == M.KICK:
		lean = 0.22
	var prep := smoothstep(0.0, 0.2, f.age) * (1.0 - swing) if f.action == M.JAB and not f.landed else 0.0
	var twist := charge * 0.84 - prep * 0.46 - swing * (0.67 if f.action == M.HEAVY else -0.45)
	var torso: Transform3D = g.rest.Torso
	g.parts.Torso.transform = Transform3D(Basis.from_euler(Vector3(lean, twist, 0)) * torso.basis, torso.origin)
	for left in [false, true]:
		var key := "Arm_L" if left else "Arm_R"
		var s := -1.0 if left else 1.0
		var tr: Transform3D = g.rest[key]
		var palm := Vector3(s * 0.14, -0.43, -0.17)
		var end := Vector3(-s * 0.13, 0.02, -0.34)
		if f.action == M.GUARD:
			end = Vector3(-s * 0.19, 0.28, -0.28)
		elif left and prep > 0 and swing == 0:
			end = end.lerp(Vector3(-0.28, 0.21, -0.12), prep)
		elif not left and charge > 0:
			end = end.lerp(Vector3(0.26, 0.29, 0.1), charge)
		elif (left and f.action == M.JAB) or (not left and f.action in [M.HEAVY, M.COUNTER]):
			end = end.lerp(Vector3(-s * 0.2, 0.19, -0.84), swing)
		tr.basis = Basis(Quaternion(palm.normalized(), end.normalized())).scaled(Vector3.ONE * end.length() / palm.length())
		g.parts[key].transform = tr
	if f.action == M.KICK:
		var leg: Transform3D = g.rest.Leg_R
		var lift := smoothstep(0.0, f.windup, f.age) * (1 - smoothstep(f.windup, f.windup + 0.35, f.age))
		g.parts.Leg_R.transform = Transform3D(Basis(Vector3.RIGHT, 0.86 * lift + 0.89 * swing) * leg.basis, leg.origin)
