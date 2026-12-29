extends Node3D
## The real Akademgorodok map (stage 2: buildings, yards and streets dressed): walk around, teleport, top-down map.
## Run:  Godot --path game res://scenes/akadem_proto.tscn
## Debug: append  -- --tp=<keypoint id> --map --fly --walk --nohud --labels --shot=D:/x.png --frames=120
##        free camera: --at=x,y,z --look=x,y,z

var world: AkademWorld
var walker: ProtoWalker
var map_cam: Camera3D
var hud_left: Label
var hud_right: Label
var hud_layer: CanvasLayer
var marker: MeshInstance3D
var map_mode := false
var env: Environment
var _t_bench := 0
var _args := {}
var _frame := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_environment()
	world = AkademWorld.new()
	world.name = "Akadem"
	add_child(world)
	world.build()

	walker = ProtoWalker.new()
	walker.name = "Walker"
	add_child(walker)
	walker.global_position = world.spawn_xf.origin + Vector3(0, 0.3, 0)
	walker.set_look(world.spawn_xf.basis.get_euler().y, -0.05)

	map_cam = Camera3D.new()
	map_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_cam.size = 700.0
	map_cam.far = 2000.0
	map_cam.rotation = Vector3(-PI / 2, 0, 0)
	add_child(map_cam)

	marker = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 9.0
	cone.height = 22.0
	cone.radial_segments = 3
	cone.material = AkademWorld._glow_mat(Color(1, 0.1, 0.1))
	marker.mesh = cone
	marker.rotation = Vector3(-PI / 2, 0, 0)  # tip points forward (-Z)
	marker.visible = false
	walker.add_child(marker)
	marker.position = Vector3(0, 120, 0)

	_hud()
	if _args.has("fly"):
		walker.set_flying(true)
	if _args.has("tp"):
		_teleport_id(String(_args["tp"]))
	if _args.has("at"):  # free camera for checks: --at=x,y,z --look=x,y,z
		var a := String(_args["at"]).split_floats(",")
		var l := String(_args.get("look", "0,0,0")).split_floats(",")
		walker.set_flying(true)
		walker.global_position = Vector3(a[0], a[1], a[2])
		walker.look_at_point(Vector3(l[0], l[1], l[2]))
	if _args.has("fov"):  # vertical fov of the view: 42 for a landscape 16:9 photo, 68 for a portrait 9:16 one
		walker.camera.fov = float(_args["fov"])
	if _args.has("novsync"):  # perf checks
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _args.has("noshadow"):
		for n in get_children():
			if n is DirectionalLight3D:
				n.shadow_enabled = false
	if _args.has("notrees"):
		for n in world.details_root.get_children():
			if String(n.name).begins_with("Tree"):
				n.visible = false
	if _args.has("walk"):
		walker.auto_forward = true
	if _args.has("map"):
		_set_map(true)
	if _args.has("nohud"):
		hud_layer.visible = false
	if _args.has("labels"):
		world.labels_root.visible = true
	if not _args.has("shot"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(150.0), 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	# two cascades over 150 m: the iGPU budget goes to trees, not to re-drawing them four times
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	env = Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.36, 0.58, 0.88)
	psky.sky_horizon_color = Color(0.83, 0.89, 0.97)
	psky.ground_horizon_color = Color(0.85, 0.89, 0.95)
	psky.ground_bottom_color = Color(0.9, 0.93, 0.97)
	sky.sky_material = psky
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.9, 0.97)
	env.fog_density = 0.0006
	env.fog_sky_affect = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_layer = layer
	hud_left = Label.new()
	hud_left.position = Vector2(16, 12)
	hud_left.add_theme_font_size_override("font_size", 17)
	hud_left.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_left.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud_left)
	hud_right = Label.new()
	hud_right.anchor_left = 1.0
	hud_right.anchor_right = 1.0
	hud_right.offset_left = -470
	hud_right.offset_top = 12
	hud_right.add_theme_font_size_override("font_size", 16)
	hud_right.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_right.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud_right)
	var cross := Label.new()
	cross.text = "+"
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.add_theme_font_size_override("font_size", 22)
	layer.add_child(cross)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if map_mode and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			map_cam.size = maxf(80.0, map_cam.size * 0.85)
		elif map_mode and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			map_cam.size = minf(2400.0, map_cam.size / 0.85)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		KEY_F:
			walker.set_flying(not walker.flying)
		KEY_M, KEY_TAB:
			_set_map(not map_mode)
		KEY_L:
			world.labels_root.visible = not world.labels_root.visible
		KEY_B:
			world.beacons_root.visible = not world.beacons_root.visible
		KEY_H:
			hud_layer.visible = not hud_layer.visible
		KEY_F12:
			_screenshot("user://akadem_%d.png" % Time.get_unix_time_from_system())
		_:
			var n: int = event.physical_keycode - KEY_0
			if n >= 0 and n <= 9:
				var idx := 9 if n == 0 else n - 1
				if idx < world.keypoints.size():
					_teleport(world.keypoints[idx])


func _teleport_id(id: String) -> void:
	for k in world.keypoints:
		if String(k.get("id")) == id:
			_teleport(k)
			return
	push_warning("no keypoint " + id)


func _teleport(k: Dictionary) -> void:
	var p: Array = k["p"]
	var look: Array = k.get("look", p)
	walker.velocity = Vector3.ZERO
	var at := Vector3(p[0], 0.3, p[1])
	if walker.flying:  # hover above and behind the stand point
		var back := Vector3(p[0] - look[0], 0, p[1] - look[1]).normalized()
		at += back * 50.0 + Vector3.UP * 45.0
	walker.global_position = at
	walker.look_at_point(Vector3(look[0], 8.0, look[1]))


func _set_map(on: bool) -> void:
	map_mode = on
	map_cam.current = on
	walker.camera.current = not on
	env.fog_enabled = not on
	marker.visible = on


func _process(_delta: float) -> void:
	var pos := walker.global_position
	if map_mode:
		map_cam.global_position = Vector3(pos.x, 400.0, pos.z)
	var hs := Vector2(walker.velocity.x, walker.velocity.z).length()
	var lines := PackedStringArray([
		"АКАДЕМГОРОДОК — прототип карты (этап 2: ассеты)",
		"WASD — идти, Shift — бег, Пробел — прыжок, F — полёт %s (Пробел/C — вверх/вниз)" % ("ВКЛ" if walker.flying else "выкл"),
		"M/Tab — карта сверху (колесо — масштаб), L — подписи %s, B — маяки %s, H — скрыть текст, F12 — скриншот, Esc — мышь" % [
			"вкл" if world.labels_root.visible else "выкл", "вкл" if world.beacons_root.visible else "выкл"],
		"X %.0f  Z %.0f  скорость %.1f м/с%s" % [pos.x, pos.z, hs, "" if world.in_play(pos) else "   ЗА ГРАНИЦЕЙ ЗОНЫ"],
	])
	hud_left.text = "\n".join(lines)
	var rows := PackedStringArray(["Телепорт / расстояние (пешком 9.5 м/с):"])
	for i in world.keypoints.size():
		if i > 9:
			break
		var k: Dictionary = world.keypoints[i]
		var at: Array = k.get("beacon", k["p"])
		var d := Vector2(pos.x, pos.z).distance_to(Vector2(at[0], at[1]))
		rows.append("%d  %s — %d м, ~%d с" % [(i + 1) % 10, k.get("name", ""), int(d), int(d / 9.5)])
	hud_right.text = "\n".join(rows)
	_frame += 1
	var last := int(_args.get("frames", "90"))
	if _args.has("shot") and _frame == last - 60:
		_t_bench = Time.get_ticks_usec()
	if _args.has("shot") and _frame == last:
		var avg := 60.0 / maxf((Time.get_ticks_usec() - _t_bench) / 1e6, 1e-6)
		print("FPS ", Engine.get_frames_per_second(), " avg60 %.1f" % avg, " pos ", walker.global_position, " in_play ", world.in_play(walker.global_position),
			" prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" objs ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		_screenshot(String(_args["shot"]))
		get_tree().quit()


func _screenshot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SHOT ", path)
