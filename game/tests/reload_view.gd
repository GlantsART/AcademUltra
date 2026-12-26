extends Node3D
## Frames of the reloads as the player sees them, without the level:
##   godot --path game --resolution 640x360 res://tests/reload_view.tscn -- --out=<abs dir>
## Writes <weapon>_<nn>.png and quits.

const Rig := preload("res://scripts/reload_rig.gd")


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
	cam.near = 0.05
	add_child(cam)
	var w := Weapons.new()
	cam.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	for gun in 2:
		w._switch_t = 0.0
		w.switch_to(gun)
		w._switch_t = 0.0
		w._reload_mag = 0
		var times: Array[float] = [-1.0]
		var last := Rig.SHELL_IN + Rig.SHELL_CYCLE if gun == 0 else Rig.AK_TIME
		var n := 24
		for i in n:
			times.append(last * i / (n - 1))
		for i in times.size():
			w._reload_t = times[i]
			w._animate(0.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, Weapons.DEFS[gun]["id"], i])
		w._cancel_animation()
	get_tree().quit()
