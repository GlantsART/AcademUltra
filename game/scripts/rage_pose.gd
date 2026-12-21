extends RefCounted
## Pose the actual segmented GLB in camera space. The meshes that leave the
## hands are the same ones the weapons hit, handed straight to the debris pool.
const View := preload("res://scripts/duel_view.gd")
const Shape := preload("res://scripts/sonya.gd")
var cam: Camera3D
var g: Granny
var view: View
var start: Transform3D
var clock := 0.0
var spine: Node3D
var recoil: Vector3
var sleeves: Array[MeshInstance3D] = []


func begin(camera: Camera3D, target: Granny, hands: View) -> void:
	cam = camera
	g = target
	view = hands
	clock = 0
	spine = null
	start = g.global_transform
	var weapon := Models.find(g.model, "Weapon")
	if weapon:
		weapon.hide()
	if sleeves.is_empty():
		_make_hands()
	view.boot.hide()
	for glove in view.gloves:
		glove.hide()
	for sleeve in sleeves:
		sleeve.hide()


## The boxing gloves have a short, rigid forearm. Use separate articulated
## cuffs and curled fingers when reaching around a torso or grasping a limb.
func _make_hands() -> void:
	for i in 2:
		var side := i*2-1
		var b := AkademKit.Builder.new()
		b.blob(Vector3.ZERO, Vector3(0.077, 0.082, 0.058), Scooter.GLOVE, 10)
		for j in 4:
			var y := 0.052 - 0.034*j
			var knuckle := Vector3(-side*0.048, y, -0.018)
			var tip := knuckle+Vector3(-side*(0.058-absf(y)*0.32), 0.012, -0.041)
			Shape.rod(b, Vector3(side*0.026, y*0.85, 0.017), knuckle, 0.023, 0.021, Scooter.KNUCKLE)
			b.blob(knuckle, Vector3.ONE*0.023, Scooter.KNUCKLE)
			Shape.rod(b, knuckle, tip, 0.021, 0.017, Scooter.GLOVE)
			Shape.rod(b, tip, tip+Vector3(0,-0.005,-0.047), 0.017, 0.013, Color("26323b"))
		Shape.rod(b, Vector3(side*0.03, 0.033, 0), Vector3(-side*0.018, 0.096, -0.015), 0.031, 0.022, Scooter.GLOVE)
		b.box(Vector3(side*0.022, 0, 0.047), Vector3(0.064, 0.062, 0.014), Color("29383e"))
		b.box(Vector3(side*0.022, 0, 0.055), Vector3(0.04, 0.009, 0.004), Color("bc9952"))
		view.gloves[i].mesh = b.commit()
		b = AkademKit.Builder.new()
		b.cyl(Vector3.ZERO, 0.052, 0.059, 0.092, 10, Scooter.GLOVE)
		b.cyl(Vector3.UP*0.074, 0.065, 0.068, 0.078, 10, Scooter.CUFF)
		b.cyl(Vector3.UP*0.095, 0.068, 0.07, 0.01, 10, Color("496c5e"))
		b.cyl(Vector3.UP*0.143, 0.072, 0.082, 0.054, 10, Scooter.CLOTH)
		b.cyl(Vector3.UP*0.197, 0.082, 0.074, 0.027, 10, Scooter.CUFF)
		b.cyl(Vector3.UP*0.224, 0.074, 0.104, 0.776, 10, Scooter.CLOTH)
		sleeves.append(view._piece(b))


func _hold(offset := Vector3.ZERO, twist := 0.0) -> Transform3D:
	var rot := Vector3(0.025*sin(clock*13), PI+0.041*sin(clock*9), twist+0.025*sin(clock*17))
	var centre := Vector3(0.012*sin(clock*8), -0.064+0.009*sin(clock*21), -1.27)
	return (cam.global_transform * Transform3D(Basis.from_euler(rot), centre + offset)
		.translated_local(Vector3.DOWN*0.86*g.model.scale.y))


func _struggle(amount := 1.0) -> void:
	for key: String in g.parts:
		var tr: Transform3D = g.rest[key]
		var side := 1 if key.ends_with("L") else -1
		var twitch := sin(clock*15+side) * amount
		var rot := Vector3.ZERO
		if key.begins_with("Leg"):
			rot = Vector3(0.13 + 0.19*twitch, 0, -side*0.08)
		elif key.begins_with("Arm"):
			rot = Vector3(0.43 + 0.24*twitch, 0, -side*(0.46 + 0.17*twitch))
		elif key == "Head":
			rot = Vector3(0.06*twitch, 0.15*sin(clock*11), 0.07*twitch)
		tr.basis = Basis.from_euler(rot)*tr.basis
		g.parts[key].transform = tr


func _brace(i: int) -> Vector3:
	var torso: Node3D = g.parts.Torso
	return cam.to_local(torso.to_global(Vector3((1-2*i)*0.197, 0.086, -0.135)))


func _glove(i: int, grip: Vector3) -> void:
	var hand := view.gloves[i]
	var s := i*2-1
	hand.show()
	hand.position = grip
	# The sleeve runs from the wrist towards the matching shoulder.
	var elbow := Vector3(s*0.54, -0.71, -0.12)
	hand.rotation = Vector3(-0.15, -s*0.34, s*0.22)
	var wrist := grip + Vector3(s*0.028, -0.03, 0.019)
	var rot := Basis(Quaternion(Vector3.UP, wrist.direction_to(elbow)))
	var reach := wrist.distance_to(elbow)
	sleeves[i].show()
	sleeves[i].transform = Transform3D(rot.scaled_local(Vector3(1, reach, 1)), wrist)


func lift(k: float, windup := 0.0) -> void:
	g.model.position = g.model.position.lerp(Vector3.ZERO, k)
	g.model.rotation = g.model.rotation.lerp(Vector3.ZERO, k)
	_struggle()
	var swing := sin(PI*windup)
	var offset := Vector3(0.25*swing, 0.16*swing+0.07*windup, 0.18*swing-0.36*windup)
	g.global_transform = start.interpolate_with(_hold(offset, -0.28*swing), k)
	for i in 2:
		var from := Vector3((i*2-1)*0.32, -0.55, -0.54)
		_glove(i, from.lerp(_brace(i), smoothstep(0.15, 1.0, k)))


func pull(index: int, part: String, travel: float, effort: float) -> void:
	var head := index == 4
	var hand := 1 if head else index%2
	var side := hand*2-1
	var reach := smoothstep(0, 0.19, effort)
	var strain := smoothstep(0.12, 1.0, effort)
	var rock := sin(clock*18) * sin(PI*strain)
	# Three resisted tugs become a gradual separation. The supporting hand
	# follows the ribs as Anton braces his other arm against them.
	var load := maxf(0, strain + rock*0.09)
	var counter := Vector3(-side*0.095, 0.088 if index < 2 else -0.085, -0.065)*load
	if head:
		counter = Vector3(-0.06, -0.49, -0.09)*load
	g.global_transform = _hold(counter, side*(rock*0.094 - strain*0.083))
	_struggle(1+travel*0.42)
	var node: Node3D = g.parts[part]
	var tr: Transform3D = node.transform
	var grip: Vector3
	if head:
		if not spine:
			spine = _spine(node)
		var draw := smoothstep(0.32, 0.94, effort)
		tr.origin += Vector3(-0.095*draw, 0.63*draw, -0.042*draw)
		tr.basis = Basis.from_euler(Vector3(-0.14*load, rock*0.14, -0.13*draw))
		node.transform = tr
		spine.visible = draw > 0.01
		spine.scale.y = maxf(0.001, draw)
		grip = node.to_global(Vector3(-0.152, 0.145, -0.053))
	else:
		var angle := 0.53 if index < 2 else 1.93
		var swing := Basis.from_euler(Vector3(0.3, 0, -side*(angle*load+rock*0.16)))
		tr.basis = tr.basis.slerp(swing, reach)
		tr.origin += Vector3(-side, -0.86 if index < 2 else 0.78, -0.22) * (0.036*load + 0.11*pow(strain, 6))
		node.transform = tr
		grip = node.to_global(Vector3(0, -0.29, -0.078) if index < 2 else Vector3(-side*0.08, -0.295, -0.155))
	_glove(1-hand, _brace(1-hand))
	recoil = _brace(hand).lerp(cam.to_local(grip), reach)
	_glove(hand, recoil)


func _spine(head: Node3D) -> Node3D:
	var b := AkademKit.Builder.new()
	var prev := Vector3.ZERO
	for i in 14:
		var u := float(i+1)/14
		var p := Vector3(0.034*sin(6*u), -0.58*u, 0.04*sin(4*u))
		Shape.rod(b, prev, p, 0.032, 0.029, Color("86202a"))
		var w := 0.038+0.009*sin(PI*u)
		b.blob(p, Vector3(w, 0.019, 0.041), Color("f0c59b"), 8)
		Shape.rod(b, p, p+Vector3(0, 0.012, 0.058), 0.022, 0.009, Color("d49072"))
		for side in [-1, 1]:
			Shape.rod(b, p, p+Vector3(side*(w+0.024), -0.012, 0), 0.015, 0.008, Color("e3a486"))
		prev = p
	return Shape.mesh_on(head, b)


func snap(index: int, part: String) -> void:
	var head := index == 4
	var side := 1 if head else (index%2)*2-1
	var away := cam.global_basis * Vector3(side*4, 2.8 if head or index >= 2 else 0.4, -3)
	var at: Vector3 = g.parts[part].global_position
	var socket: Node3D = g.parts.Torso if index >= 2 else g.model
	var joint: Vector3 = g.rest[part].origin
	Effects.blood_burst(at, away.normalized(), 36, head)
	Effects.blood_spurt(socket, joint, Vector3.UP if head else Vector3(-side, -0.5, 0), 1.1)
	g._detach(part, away)
	if head:
		g._die(-cam.global_basis.z, true)
		g.set_physics_process(true)


func recover(index: int, k: float) -> void:
	var hand := 1 if index == 4 else index%2
	var s := hand*2-1
	if index == 4:
		for i in 2:
			_glove(i, view.gloves[i].position - Vector3.UP*0.06*k)
		return
	_struggle()
	g.global_transform = _hold(Vector3(-s*0.085, 0, 0)*(1-k), -s*0.13*(1-k))
	_glove(1-hand, _brace(1-hand))
	_glove(hand, recoil.lerp(_brace(hand), k)+Vector3(s*0.22, -0.08, 0.18)*sin(k*PI))


func kick(k: float) -> void:
	view.boot.show()
	view.boot.position = Vector3(0.15, -0.71+0.45*k, -0.45-0.65*k)
	view.boot.rotation.x = -0.52*k
	_struggle()


func fly(from: Transform3D, landing: Vector3, k: float, duration: float, kicked: bool) -> void:
	var back := smoothstep(0.0, 0.23, k)
	if kicked:
		kick(1-back)
	else:
		for i in 2:
			_glove(i, view.gloves[i].position - Vector3.UP*back*0.065)
	if back == 1:
		view.hide()
	_struggle(2.1)
	var centre := (from * (Vector3.UP*0.86*g.model.scale.y)).lerp(landing, k)
	centre.y += 0.5*16.0*duration*duration*k*(1-k)
	var spin := Basis(cam.global_basis.x, (0.26 + TAU)*k) * from.basis
	g.global_transform = Transform3D(spin, centre).translated_local(Vector3.DOWN*0.86*g.model.scale.y)


func scorch() -> void:
	var ash := StandardMaterial3D.new()
	ash.albedo_color = Color("2a1b20")
	ash.emission_enabled = true
	ash.emission = Color("d33909")
	ash.emission_energy_multiplier = 0.8
	for part in g.model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = ash
	g.create_tween().tween_property(ash, "emission_energy_multiplier", 0.0, 0.84)


func burn(age: float) -> void:
	_struggle(1.9*(1.0-age/1.4))
	var fall := smoothstep(0.42, 1.22, age)
	g.model.rotation.x = -1.3*fall
	g.model.scale = Vector3.ONE * (1.0-0.98*smoothstep(0.94, 1.35, age))
