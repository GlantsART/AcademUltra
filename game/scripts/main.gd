extends Node3D
## Entry point: bright winter day, the real Akademgorodok (AkademMap), player, car, director, HUD.

const Tutorial := preload("res://scripts/tutorial.gd")
# loaded with the level, not in a fight
const KINDS := [preload("res://scripts/kinds/jar.gd"), preload("res://scripts/kinds/moon.gd"), preload("res://scripts/kinds/elder.gd"), preload("res://scripts/kinds/basin.gd")]
const KIND_LOOKS := [preload("res://scripts/kinds/jar_shot.gd"), preload("res://scripts/kinds/moon_bottle.gd"), preload("res://scripts/kinds/rally_fx.gd")]

var map: MapBuilder
var player: Player
var car: GetawayCar
var hud: Hud
var director: Director


func _ready() -> void:
	randomize()
	Game.main = self
	await Game.load_progress(5)
	Audio.prepare_game()
	Models.prepare_grannies()
	Effects.reset(self)
	_build_environment()

	map = AkademMap.new()
	map.name = "Map"
	add_child(map)
	await Game.load_progress(12)
	await map.build()
	Game.map = map
	await Game.load_progress(88)
	Audio.finish_game_load()
	_warm_bar()

	hud = Hud.new()
	hud.name = "HUD"
	add_child(hud)
	Game.hud = hud

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.global_position = map.spawn_xf.origin + Vector3(0, 0.2, 0)
	var yaw := map.spawn_xf.basis.get_euler().y
	player.set_look(yaw, -0.05)
	Game.player = player

	car = GetawayCar.new()
	car.name = "Niva"
	add_child(car)
	car.global_transform = Transform3D(map.getaway_xf.basis, map.getaway_xf.origin + Vector3(0, 0.6, 0))
	Game.car = car
	await Game.load_progress(96)

	director = Director.new()
	director.name = "Director"
	director.setup(map, player, car)
	Game.director = director
	add_child(director)

	var stuck := StuckWatch.new()
	stuck.name = "StuckWatch"
	add_child(stuck)

	var cheese := CheeseWatch.new()
	cheese.name = "CheeseWatch"
	add_child(cheese)

	if Tutorial.wanted():
		var tutorial := Tutorial.new()
		tutorial.name = "Tutorial"
		add_child(tutorial)

	await Game.load_progress(100)
	Game.finish_loading()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not OS.get_cmdline_user_args().is_empty():
		var dbg: Node = load("res://scripts/debug_tools.gd").new()
		dbg.name = "Debug"
		add_child(dbg)


# The first view towards the bar, even from across town, compiles ~30
# surface pipelines at once. Draw those materials once during the nav bake.
# This viewport shares the world, never replaces the player's camera and
# releases its render target immediately after the first draw.
func _warm_bar() -> void:
	if DisplayServer.get_name() == "headless" or not map.mission_props.has("bar"):
		return
	var view := SubViewport.new()
	view.size = Vector2i(64, 64)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.position = (map.mission_props.bar.center as Vector3) + Vector3.UP * 28
	camera.rotation.x = -PI * 0.5
	camera.fov = 104
	camera.far = 55
	# The glass in his hand: the first material with this shader compiles it, 20-40 ms at the first sip.
	var glass := MeshInstance3D.new()
	glass.mesh = BarSet.cider_mesh(true)
	glass.material_override = MissionBar._view_mat()
	glass.position.z = -1.0
	camera.add_child(glass)
	# what the new kinds of grannies bring along: the same
	var looks := Node3D.new()
	looks.position.z = -4.0
	camera.add_child(looks)
	for kind: GDScript in KIND_LOOKS:
		kind.warm(looks)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# low winter sun, warm, from the south-east
	sun.rotation = Vector3(deg_to_rad(-24.0), deg_to_rad(140.0), 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	# two cascades over 150 m: the real district has far more to draw than the old one (iGPU budget)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_fade_start = 0.85
	sun.light_volumetric_fog_energy = 1.8
	add_child(sun)

	var env := Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.36, 0.58, 0.88)
	psky.sky_horizon_color = Color(0.83, 0.89, 0.97)
	psky.ground_horizon_color = Color(0.85, 0.89, 0.95)
	psky.ground_bottom_color = Color(0.9, 0.93, 0.97)
	psky.sun_angle_max = 25.0
	psky.sun_curve = 0.12
	sky.sky_material = psky
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.05
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	# aerial haze + volumetric fog for sun shafts through trees and between houses
	env.fog_enabled = true
	env.fog_light_color = Color(0.82, 0.88, 0.97)
	env.fog_density = 0.0009
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.15
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0055
	env.volumetric_fog_albedo = Color(0.95, 0.96, 1.0)
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_detail_spread = 1.5
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and Game.state != Game.State.DEAD and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not get_tree().paused:
		get_viewport().set_input_as_handled()
		get_tree().paused = true
		var menu = preload("res://scenes/menu.tscn").instantiate()
		menu.resume_mode = true
		add_child(menu)
		menu._pause()
