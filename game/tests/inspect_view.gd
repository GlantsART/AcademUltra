extends Node3D
## Frames of the inspection of the shotgun and the AK as the player sees them, without the level:
##   godot --path game --resolution 640x400 res://tests/inspect_view.tscn -- --out=<abs dir>
## Writes 24 frames per sequence: <name>_NN.png (shotgun_inspect, ak74_inspect), and quits.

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
	get_tree().quit()


func _snap(w: Weapons, path: String) -> void:
	w._sleeve_k = 1.0   # the snapshot is not a game step: the right arm is taken as already aimed (the blend ramps in the game)
	w._animate(0.0)
	await _wait(2)
	var img := get_viewport().get_texture().get_image()
	img.resize(640, 400, Image.INTERPOLATE_LANCZOS)   # the project stretches the view to 1280x720: 640x400 frames
	img.save_png(path)


func _wait(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw
