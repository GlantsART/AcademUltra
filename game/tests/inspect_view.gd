extends Node3D
## Frames of the inspection of the three weapons, of the knife's swings and draw, as the player sees them, without the
## level:
##   godot --path game --resolution 640x400 res://tests/inspect_view.tscn -- --out=<abs dir>
## Writes 24 frames per sequence: <name>_NN.png (shotgun_inspect, ak74_inspect, knife_inspect, knife_spin, knife_slash_rl,
## knife_slash_lr, knife_thrust, knife_draw), and quits.

const FRAMES := 24
const Poses := preload("res://scripts/inspect_rig.gd")


func _ready() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fa3b5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b8c6d6")
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.03
	add_child(cam)
	cam.make_current()
	var w := Weapons.new()
	cam.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	await _wait(2)

	# shotgun and AK: the inspection, sampled over its length
	for gun in 2:
		w._switch_t = 0.0
		w.switch_to(gun)
		w._switch_t = 0.0
		var label := "shotgun_inspect" if gun == 0 else "ak74_inspect"
		var length := Poses.duration(gun)
		for i in FRAMES:
			w._inspect_t = length * i / (FRAMES - 1.0)
			await _snap(w, "%s/%s_%02d.png" % [out, label, i])
		w._inspect_t = -1.0
		w._reset_parts()

	# knife: the inspection, the swings (slash right to left, left to right, thrust) and the draw
	w._switch_t = 0.0
	w.switch_to(Weapons.KNIFE_SLOT)
	w._switch_t = 0.0
	for i in FRAMES:
		w._inspect_t = Poses.duration(Weapons.KNIFE_SLOT) * i / (FRAMES - 1.0)
		await _snap(w, "%s/knife_inspect_%02d.png" % [out, i])
	w._spinning = true
	for i in FRAMES:
		w._inspect_t = Poses.duration(3) * i / (FRAMES - 1.0)
		await _snap(w, "%s/knife_spin_%02d.png" % [out, i])
	w._spinning = false
	w._inspect_t = -1.0
	var kinds := [["knife_slash_rl", 0], ["knife_slash_lr", 1], ["knife_thrust", 2]]
	for k in kinds:
		for i in FRAMES:
			w._swing_t = Poses.KNIFE_SWING * i / (FRAMES - 1.0)
			w._swing_kind = int(k[1])
			await _snap(w, "%s/%s_%02d.png" % [out, k[0], i])
		w._swing_t = -1.0
	for i in FRAMES:
		w._draw_t = Poses.DRAW_TIME * i / (FRAMES - 1.0)
		await _snap(w, "%s/knife_draw_%02d.png" % [out, i])
	get_tree().quit()


func _snap(w: Weapons, path: String) -> void:
	w._sleeve_k = 1.0   # the snapshot is not a game step: the right arm is taken as already aimed (the blend ramps in the game)
	w._knife_ease = 1.0
	w._knife_from = []
	w._animate(0.0)
	await _wait(2)
	var img := get_viewport().get_texture().get_image()
	img.resize(640, 400, Image.INTERPOLATE_LANCZOS)   # the project stretches the view to 1280x720: 640x400 frames
	img.save_png(path)


func _wait(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw
