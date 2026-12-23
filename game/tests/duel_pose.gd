extends Node3D
## Checks the champion's fighting body and, with a folder, draws every move as a strip of frames.
## godot --headless --path game res://tests/duel_pose.tscn
## godot --path game res://tests/duel_pose.tscn -- --strips=D:/some/folder
const Duel := preload("res://scripts/duel.gd")
const Rig := preload("res://scripts/duel_rig.gd")
const M := Duel.Move
const EYE := Vector3(0, 1.62, 0)
const DT := 1.0 / 60.0
var errors := 0
var folder := ""
var boss: Granny
var rig: Rig


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--strips="):
			folder = a.trim_prefix("--strips=")
	Models.prepare_grannies()
	boss = Granny.new()
	boss.setup(3, null)
	add_child(boss)
	boss.set_physics_process(false)
	Models.find(boss.model, "Weapon").visible = false
	boss.model.scale = Vector3.ONE * 1.13
	boss.global_position = Vector3(0, 0, -1.46)
	boss.rotation.y = PI          # she looks along -Z of her own, at the origin
	rig = Rig.new(boss)
	run.call_deferred()


func fist(i: int) -> Vector3:
	var fore := rig._fore[i]
	return fore.global_transform * (rig._rest_arm[i * 2 + 1] * Vector3(0, -Rig.LOWER - Rig.FIST, 0))


func shoulder_yaw() -> float:
	return rig.shown[Rig.PELVIS].y + rig.shown[Rig.CHEST].y


func step(f: Duel.Fighter, walk := Vector3.ZERO) -> void:
	f.advance(DT)
	rig.fight(f, DT, walk, EYE)


func strike(move: int, windup: float, hand: int, title: String) -> void:
	var f := Duel.Fighter.new(100)
	for i in 30:
		step(f)
	if move == M.HEAVY:
		f.start(M.CHARGE)
		for i in 45:
			step(f)
	f.start(move, windup)
	var closest := INF
	var at := 0.0
	var yaw0 := 0.0
	var turn := 0.0
	var jump := 0.0
	var last := fist(hand)
	while f.action == move:
		step(f)
		if f.action != move:
			break
		if f.age < windup - 0.10 or yaw0 == 0.0:
			yaw0 = shoulder_yaw()
		var d := fist(hand).distance_to(EYE)
		jump = maxf(jump, fist(hand).distance_to(last))
		last = fist(hand)
		if d < closest - 0.002:
			closest = d
			at = f.age
			turn = shoulder_yaw() - yaw0
	print("  %s: fist %.2f m from the eye at %.3f s, contact %.3f s, shoulders turned %.0f deg, max step %.2f m" % [title, closest, at, windup, rad_to_deg(turn), jump])
	check(closest < 0.5, title + " reaches Anton's face")
	check(absf(at - windup) < 0.035, title + " lands together with the damage")
	# Her left shoulder goes forward on a negative turn, the right one on a positive turn.
	check((turn < -0.4) if hand == 0 else (turn > 0.4), title + " is driven by the shoulder of the same arm")
	check(jump < 0.45, title + " never teleports the hand")


func run() -> void:
	strike(M.JAB, 0.38, 0, "jab")
	strike(M.HEAVY, 0.15, 1, "heavy")
	strike(M.COUNTER, 0.09, 1, "counter")
	# Every cut piece starts at its own joint: no sleeve floats beside the body.
	var pieces: Array = [boss.parts["Arm_L"], boss.parts["Arm_R"], boss.parts["Leg_L"], boss.parts["Leg_R"]]
	pieces.append_array(rig._fore + rig._shin + rig._foot)
	check(pieces.all(func(m): return m.mesh.get_aabb().grow(0.03).has_point(Vector3.ZERO) and m.mesh.get_aabb().size.length() < 0.6), "limbs are attached at the joints")
	# Bones keep their length: nothing is stretched to reach any more.
	check(boss.parts["Arm_L"].transform.basis.get_scale().is_equal_approx(Vector3.ONE), "arms are not scaled")
	# A standing foot of the walk cycle sticks to the snow.
	var f := Duel.Fighter.new(100)
	var slide := 0.0
	var planted := 0
	for i in 240:
		var before: Array[Vector3] = [rig._foot[0].global_position, rig._foot[1].global_position]
		boss.global_position += Vector3(0.9, 0, 0) * DT
		step(f, Vector3(0.9, 0, 0))
		if i > 60:
			slide += minf(before[0].distance_to(rig._foot[0].global_position), before[1].distance_to(rig._foot[1].global_position))
			planted += 1
	print("  supporting foot slides %.4f m per frame at %.4f m of movement" % [slide / planted, 0.9 * DT])
	check(slide / planted < 0.9 * DT * 0.4, "supporting foot does not skate")
	boss.global_position = Vector3(0, 0, -1.46)
	f.start(M.JAB, 0.38)
	var t0 := Time.get_ticks_usec()
	for i in 200:
		rig.fight(f, DT, Vector3.ZERO, EYE)
	print("  one frame of the rig costs %.3f ms" % ((Time.get_ticks_usec() - t0) / 200000.0))
	if folder != "":
		await strips()
	get_tree().quit(errors)


# ---------------------------------------------------------------- pictures

func strips() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a9bfcc")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c8d6e2")
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	ground.mesh = plane
	ground.material_override = Models.mat(Color("dfe8ef"))
	add_child(ground)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	get_window().size = Vector2i(400, 480)
	for view in ["side", "eyes"]:
		if view == "side":
			cam.fov = 36
			cam.look_at_from_position(Vector3(2.9, 1.35, 0.25), Vector3(0, 0.88, -1.12))
		else:
			cam.fov = 75
			cam.look_at_from_position(EYE, Vector3(0, 1.45, -1.46))
		for row: Array in [
				["jab", M.JAB, 0.38, [0.02, 0.15, 0.25, 0.30, 0.34, 0.38, 0.47, 0.6, 0.76]],
				["heavy", M.HEAVY, 0.15, [-0.65, -0.4, -0.02, 0.07, 0.11, 0.15, 0.25, 0.4, 0.7]],
				["kick", M.KICK, 0.5, [0.1, 0.25, 0.35, 0.42, 0.46, 0.5, 0.6, 0.75, 1.0]],
				["counter", M.COUNTER, 0.09, [-0.25, -0.15, -0.02, 0.04, 0.07, 0.09, 0.16, 0.25, 0.45]],
				["other", M.GUARD, 0.0, []]]:
			await strip(view, row)


func strip(view: String, row: Array) -> void:
	var images: Array[Image] = []
	var f := Duel.Fighter.new(100)
	for i in 40:
		step(f)
	if row[0] == "other":
		images.append(await shot())
		f.start(M.GUARD, 1.0)
		for i in 12:
			step(f)
		images.append(await shot())
		for i in 2:
			f.start(M.IDLE)
			for j in 20:
				step(f)
			f.start(M.DODGE)
			for j in 6:
				step(f, Vector3(5.3 * (1 - i * 2), 0, 0))
			images.append(await shot())
		for t in [0.18, 0.35]:
			f.start(M.IDLE)
			for j in 20:
				step(f)
			f.start(M.STUN, t)
			f.duration = t
			for j in 5:
				step(f)
			images.append(await shot())
		f.start(M.IDLE)
		for j in 40:
			step(f, Vector3(0, 0, 3))
		images.append(await shot())
		rig.talk(DT)
		images.append(await shot())
		for j in 40:
			rig.fall(DT)
		boss.model.rotation.x = PI / 2
		boss.model.position.y = 0.24
		images.append(await shot())
		boss.model.rotation.x = 0
		boss.model.position.y = 0
	else:
		if row[0] == "heavy":
			f.start(M.CHARGE)
			f.duration = 0.72
		elif row[0] == "counter":
			f.start(M.DODGE)
		else:
			f.start(row[1], row[2])
		var t := -f.duration if row[0] in ["heavy", "counter"] else 0.0
		for at: float in row[3]:
			while t < at - 0.001:
				if t < -0.001 and t + DT >= -0.001:
					f.start(row[1], row[2])
					t = 0.0
				else:
					step(f)
					t += DT
			images.append(await shot())
	var sheet := Image.create(400 * images.size(), 480, false, Image.FORMAT_RGB8)
	for i in images.size():
		images[i].convert(Image.FORMAT_RGB8)
		sheet.blit_rect(images[i], Rect2i(0, 0, 400, 480), Vector2i(400 * i, 0))
	sheet.save_png("%s/%s_%s.png" % [folder, row[0], view])


func shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()
