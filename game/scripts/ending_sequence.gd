class_name EndingSequence
extends Node
## The aerial shot starts on the snowy district and pulls back as the cloud rises.

const Panorama := preload("res://scripts/ending_panorama.gd")
const COUNTDOWN := 3.0
const BLAST_DURATION := 7.5
const BLAST_SOUND := "explosion_finale"  # Stereo mix includes the front passing the camera at +4.53 s.
const BLAST_DB := 0.0  # mastered to -1 dBTP; the wind at -20 dB still fits under full scale
const FOOT_DB := -8.0  # on foot the death sounds and music_death play on top of the blast
## The volumetric cloud is rendered once (tools/blast/bake_blast.py runs res://tools/bake_blast.tscn) into a
## VRAM-compressed texture array. The JSON locates each individually cropped frame in the array.
const BAKED_ATLAS := "res://assets/blast/ending_blast.webp"
const BAKED_INFO := "res://assets/blast/ending_blast.json"
const BAKE_FPS := 60
const BAKE_FRAMES := int(BLAST_DURATION * BAKE_FPS) + 1  # includes both endpoints
const BAKE_SIZE := Vector2i(1600, 900)

## Set by the bake tool before the ending starts: 1 renders the cloud colour, 2 its opacity.
static var bake_pass := 0

var map: MapBuilder
var car: GetawayCar
var won := true
var cam: Camera3D
var t := 0.0
var center := Vector3.ZERO
var radius := 300.0
var blast: ShaderMaterial
var _trees: ShaderMaterial
var _boomed := false
var destroyed_count := 0
var _impacts: Array[Vector2] = []  # distance (m), index in map.buildings
var _baked := false


static func play(world: Node3D, m: MapBuilder, c: GetawayCar, did_win: bool) -> void:
	var e := EndingSequence.new()
	e.name = "Ending"
	e.map = m
	e.car = c
	e.won = did_win
	world.add_child(e)
	e._begin()


func _begin() -> void:
	var r := MapBuilder._rect_of(map.town_poly)
	center = Vector3(r.get_center().x, 0, r.get_center().y)
	if map is AkademMap:
		center = AkademTerrain.ground(center)
	radius = maxf(r.size.x, r.size.y) * 0.55
	if not won and Game.player and not Game.player.is_dead and car == null:
		# caught on foot: show the blast from where the player stands, then die
		Audio.play(BLAST_SOUND, BLAST_DB + FOOT_DB, 0.0)
		Game.hud.white_flash(2.5)
		Game.player.kill("explosion", null)
		return
	if car:
		car.active = false
	_freeze_player()
	cam = Camera3D.new()
	cam.near = 2.0
	cam.far = 10000.0
	add_child(cam)
	cam.make_current()
	Audio.get_stream(BLAST_SOUND)  # Cache the sample before detonation.
	_prepare_blast()
	_prepare_aerial_view()
	_queue_impacts()
	_frame_shot(-COUNTDOWN)
	Game.hud.hide_gameplay()
	Audio.stop_music()
	Audio.stop_loop("car_engine_loop")
	Audio.stop_loop("granny_mutter_loop")
	Game.hud.flash_message("3…", COUNTDOWN, true)


## An alive player stays where they are, with no input, weapons, sounds or damage: the switches of
## Director._enter_car, which the drone and granny checks read too (process_mode, is_invulnerable()).
func _freeze_player() -> void:
	if not is_instance_valid(Game.player):
		return
	var p := Game.player as Player
	if p == null or p.is_dead:
		return
	p.controls_enabled = false  # also stops slide, slam and piss; is_invulnerable() is true from now on
	p.visible = false  # hides the whole subtree: viewmodel, muzzle flash and its light, snow
	p.process_mode = Node.PROCESS_MODE_DISABLED  # no input, no Weapons._physics_process, no drone hits


func _process(delta: float) -> void:
	if cam == null:
		return
	# Keep the HUD on the same clock as the blast, even on a cold shader cache.
	var previous := int(t)
	t += minf(delta, 0.1) if t < COUNTDOWN else delta
	var age := t - COUNTDOWN
	if age < 0.0 and int(t) != previous:
		Game.hud.flash_message("%d…" % ceili(-age), COUNTDOWN, true)
	_frame_shot(minf(age, BLAST_DURATION))
	if age > 0.0 and not _boomed:
		_boom()
	if age < BLAST_DURATION:
		return
	set_process(false)
	if won:
		_epilogue()
	else:
		Game.set_state(Game.State.WON)
		Game.hud.show_death(Game.TEXT_TIMEOUT, 0.2)


func _epilogue() -> void:
	Audio.play_music("music_victory", false, -10.0)
	var tape := create_tween()
	tape.tween_interval(2.6)
	# Uneven capstan speed, two sudden catches and a final dropout.
	for beat in [[0.81, 0.83], [0.48, 0.24], [0.91, 0.13], [0.59, 0.44],
			[0.29, 0.12], [0.69, 0.09], [0.18, 1.25]]:
		tape.tween_property(Audio._music, "pitch_scale", beat[0], beat[1])
		tape.parallel().tween_property(Audio._music, "volume_db", -10.0 if beat[0] > 0.35 else -33.0, beat[1])
	await tape.finished
	Audio.stop_music()
	Audio._music.pitch_scale = 1.0
	cam.hide() # the blast quad belongs to the aerial camera
	# the aerial terrain and the district stay behind: the epilogue road has its own flat snow
	var land := get_node_or_null("Landscape")
	if land:
		land.hide()
	if map is AkademMap:
		(map as AkademMap).world.hide()
	var road := preload("res://scripts/epilogue_road.gd").new()
	road.name = "EpilogueRoad"
	road.position = Vector3(8000, 0, 0)
	add_child(road)
	car.global_transform = Transform3D(Basis.IDENTITY, road.global_position + Vector3(3, 0.32, 0))
	car.linear_velocity = Vector3.FORWARD * 24.0
	car.angular_velocity = Vector3.ZERO
	car.cam.far = 600.0
	car.enter(true)
	await get_tree().create_timer(0.65, false).timeout
	await Dialogue.play(self, ["final_blast", "final_lie"]).finished
	await Dialogue.call_agent(self, ["final_laugh", "final_secret", "final_thanks"]).finished
	await get_tree().create_timer(0.65, false).timeout
	await Dialogue.play(self, ["final_shock", "final_vow"]).finished
	car.active = false
	Audio.stop_loop("car_engine_loop")
	Game.set_state(Game.State.WON)
	var tm := int(Game.play_time)
	Game.hud.show_victory(Game.TEXT_WIN, "Время: %d:%02d   ·   Бабок убито: %d   ·   Смертей: %d" % [tm / 60, tm % 60, Game.kills, Game.deaths])


func _boom() -> void:
	_boomed = true
	Game.hud.flash_message("", 0.0, true)
	Audio.play(BLAST_SOUND, BLAST_DB, 0.0)


func _prepare_aerial_view() -> void:
	# Street-level fog would hide the whole town. The blast shader applies distant haze instead.
	var world_env := cam.get_world_3d().environment
	if world_env:
		var env := world_env.duplicate() as Environment
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.ssao_enabled = false
		cam.environment = env
	var sun := get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.directional_shadow_max_distance = 3700.0
		sun.directional_shadow_split_1 = 0.43
		sun.directional_shadow_fade_start = 0.95
	var panorama: Panorama
	if map is AkademMap:
		var district := map as AkademMap
		panorama = district.take_panorama()
		var land := Node3D.new()
		land.name = "Landscape"
		add_child(land)
		_trees = ShaderMaterial.new()
		_trees.shader = Panorama.TREE_SHADER
		_trees.set_shader_parameter("center", center)
		_trees.set_shader_parameter("radius", radius)
		district.world.prepare_aerial_view(_trees)
		panorama.attach(land, _trees)
	else:
		panorama = Panorama.new()
		for mmi in map.find_children("MM_*", "MultiMeshInstance3D", false, false):
			(mmi as MultiMeshInstance3D).visibility_range_end = 0.0
	panorama.bind_clouds(blast)


func _prepare_blast() -> void:
	blast = ShaderMaterial.new()
	blast.shader = Panorama.BLAST_SHADER
	blast.render_priority = 100
	blast.set_shader_parameter("center", center)
	blast.set_shader_parameter("radius", radius)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	quad.material = blast
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = Vector3(0, 0, -5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(mi)
	if bake_pass > 0:
		blast.set_shader_parameter("bake_pass", bake_pass)
	elif map is AkademMap:
		_prepare_baked()


## Start loading the baked cloud when the countdown starts, so the ending does not wait for it.
static func request_bake() -> void:
	if ResourceLoader.exists(BAKED_ATLAS) and ResourceLoader.load_threaded_get_status(BAKED_ATLAS) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(BAKED_ATLAS)


## Collect an unused request (no ending, or death on foot): the loader would otherwise keep it until exit.
static func release_bake() -> void:
	# Only a finished request: waiting for one still in flight would stall the restart, so the loader keeps that one.
	var status := ResourceLoader.load_threaded_get_status(BAKED_ATLAS)
	if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_FAILED:
		ResourceLoader.load_threaded_get(BAKED_ATLAS)


## The baked layers only fit the district they were rendered for; the old test map, or a missing or
## mismatched bake, keeps the live ray-march.
func _prepare_baked() -> void:
	# BAKED_INFO is plain data, exported through include_filter in export_presets.cfg, not as a resource.
	if not ResourceLoader.exists(BAKED_ATLAS) or not FileAccess.file_exists(BAKED_INFO):
		push_warning("EndingSequence: no baked cloud, ray-marching it live")
		return
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(BAKED_INFO))
	var atlas: TextureLayered
	if ResourceLoader.load_threaded_get_status(BAKED_ATLAS) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		atlas = load(BAKED_ATLAS) as TextureLayered
	else:
		atlas = ResourceLoader.load_threaded_get(BAKED_ATLAS) as TextureLayered
	if not info is Dictionary or atlas == null:
		push_warning("EndingSequence: no baked cloud, ray-marching it live")
		return
	var frames: Variant = info.get("frames")
	var page := Vector2i(atlas.get_width(), atlas.get_height())
	if not frames is Array or frames.size() != BAKE_FRAMES or info.get("fps") != BAKE_FPS \
			or info.get("size") != [float(BAKE_SIZE.x), float(BAKE_SIZE.y)] \
			or info.get("page_size") != [float(page.x), float(page.y)]:
		push_warning("EndingSequence: the baked cloud does not match this build, ray-marching it live")
		return
	# One column per frame: camera basis and origin, then source crop and destination in the array.
	var poses := Image.create_empty(BAKE_FRAMES, 6, false, Image.FORMAT_RGBAF)
	for k in BAKE_FRAMES:
		var f: Variant = frames[k]  # x, y, width, height, page, u, v (pixels)
		if not f is Array or f.size() != 7 or f[4] < 0 or f[4] >= atlas.get_layers() \
				or f[0] < 0 or f[1] < 0 or f[0] + f[2] > BAKE_SIZE.x or f[1] + f[3] > BAKE_SIZE.y \
				or f[2] <= 0 or f[3] <= 0 or f[5] < 0 or f[6] < 0 \
				or f[5] + f[2] > page.x or f[6] + f[3] > page.y:
			push_warning("EndingSequence: invalid baked frame %d, ray-marching live" % k)
			return
		var age := float(k) / BAKE_FPS
		var pose := _pose_at(age, Vector3.ZERO, 1.0)
		poses.set_pixel(k, 0, Color(pose.basis.x.x, pose.basis.x.y, pose.basis.x.z))
		poses.set_pixel(k, 1, Color(pose.basis.y.x, pose.basis.y.y, pose.basis.y.z))
		poses.set_pixel(k, 2, Color(pose.basis.z.x, pose.basis.z.y, pose.basis.z.z))
		var o := pose.origin
		poses.set_pixel(k, 3, Color(o.x, o.y, o.z, tan(deg_to_rad(_fov_at(age)) * 0.5)))
		poses.set_pixel(k, 4, Color(f[0], f[1], f[2], f[3]))
		poses.set_pixel(k, 5, Color(f[5], f[6], f[4]))
	_baked = true
	blast.set_shader_parameter("use_baked", true)
	blast.set_shader_parameter("bake_atlas", atlas)
	blast.set_shader_parameter("bake_poses", ImageTexture.create_from_image(poses))
	blast.set_shader_parameter("bake_dims", Vector4(BAKE_SIZE.x, BAKE_SIZE.y, 1.0 / page.x, 1.0 / page.y))


## Interpolate at presentation time, including on displays faster than the 60 Hz bake.
func _bake_blend(age: float) -> void:
	var frame := clampf(age * BAKE_FPS, 0.0, BAKE_FRAMES - 1)
	var lo := int(frame)
	blast.set_shader_parameter("bake_frames", Vector2i(lo, mini(lo + 1, BAKE_FRAMES - 1)))
	blast.set_shader_parameter("bake_mix", frame - lo)


## All distances here are relative to the size of the town. The same moving front
## lights the snow, hits each block, then briefly buffets the retreating camera.
func _frame_shot(age: float) -> void:
	var p := _plume_at(age)
	blast.set_shader_parameter("plume", Vector3(p.y, p.z, p.w))
	blast.set_shader_parameter("wave", p.x)
	blast.set_shader_parameter("age", age)
	if _baked:
		_bake_blend(age)
	if _trees:
		_trees.set_shader_parameter("wave", p.x)
	if age > 0.0 and destroyed_count < _impacts.size():
		_destroy_buildings(radius * p.x)
	cam.fov = _fov_at(age)
	cam.global_transform = _pose_at(age, center, radius)


## Front radius, height of the core, its horizontal size and the ball-to-vortex roll, in town radii.
static func _plume_at(age: float) -> Vector4:
	var seconds := maxf(age, 0.0)
	var expansion := 1.0 - exp(-seconds * 3.25)
	var wave := 0.33 * expansion + 0.585 * seconds
	var lift := 0.19 * (1.0 - exp(-seconds * 2.0)) + 0.15 * seconds
	var size := 0.037 + 0.315 * expansion + 0.066 * seconds
	return Vector4(wave, lift, size, smoothstep(0.65, 3.9, seconds))


static func _fov_at(age: float) -> float:
	return 55.0 - 4.0 * smoothstep(0.0, BLAST_DURATION, maxf(age, 0.0))


## Camera pose at `age`; with at = 0 and scale = 1 it is in town radii from the epicentre.
static func _pose_at(age: float, at: Vector3, scale: float) -> Transform3D:
	var seconds := maxf(age, 0.0)
	var p := _plume_at(age)
	var approach := 1.0 - smoothstep(-COUNTDOWN, 0.0, age)
	var pullback := smoothstep(0.0, BLAST_DURATION, seconds)
	var distance := 2.38 + 0.26 * approach + 0.92 * pullback
	var angle := -0.27 + age * 0.056
	var height := 1.13 + 0.15 * approach - 0.17 * pullback
	var orbit := Vector3(sin(angle) * distance, height, cos(angle) * distance)
	var aim := Vector3(0.045 * p.w, 0.02 + 0.65 * p.y, 0.0)
	var tremor := 0.008 * exp(-seconds * 2.1) + 0.015 * exp(-absf(p.x - distance) * 9.0)
	aim += Vector3(sin(seconds * 51.0), sin(seconds * 38.0), 0.0) * tremor
	return Transform3D(Basis.IDENTITY, at + orbit * scale).looking_at(at + aim * scale, Vector3.UP)


## Queue impacts once, in metres from the epicentre. The building list stays fixed during the shot.
func _queue_impacts() -> void:
	for i in map.buildings.size():
		var b := map.buildings[i]
		if is_instance_valid(b):
			var offset := b.global_position - center
			_impacts.append(Vector2(Vector2(offset.x, offset.z).length(), i))
	_impacts.sort()


func _destroy_buildings(wave_r: float) -> void:
	while destroyed_count < _impacts.size() and _impacts[destroyed_count].x <= wave_r:
		var b := map.buildings[int(_impacts[destroyed_count].y)]
		destroyed_count += 1
		if not is_instance_valid(b):
			continue
		var g := b as GeometryInstance3D
		if _trees and g and g.material_override == _trees:
			continue  # The vertex shader fells individual trees, not entire rectangular chunks.
		# Street-level detail is already out of range at this altitude.
		if g and g.visibility_range_end > 0.0 and g.visibility_range_end < 0.8 * radius:
			g.hide()
			continue
		var dir := (b.global_position - center)
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.1 else Vector3.RIGHT
		if b.has_meta("sink"):
			_sink(b, dir, float(b.get_meta("sink")), b.has_meta("debris"))
			continue
		_shards(b, dir)
		# the house itself tips and sinks into the dust
		var tw := b.create_tween()
		var axis := dir.cross(Vector3.UP).normalized()
		tw.tween_property(b, "global_transform", Transform3D(Basis(axis, -0.5) * b.global_basis, b.global_position + Vector3(0, -12, 0) + dir * 8.0), 2.5).set_ease(Tween.EASE_IN)


## A block of the real map (several houses in one mesh), or street furniture, trees and signs: shoved away from the
## blast, tilted a little and sunk into the ground; blocks also throw debris.
func _sink(b: Node3D, dir: Vector3, depth: float, debris: bool) -> void:
	if debris:
		_shards(b, dir)
	# Seeded by the block's place, not randf(): the baked cloud is cut by these blocks while they sink,
	# so every playthrough must sink them exactly as the bake did.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(b.global_position.round()))
	var dur := rng.randf_range(2.2, 3.4)
	var tilt := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "position", b.position + Vector3(0, -depth, 0) + dir * 6.0, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(b, "rotation", b.rotation + tilt, dur)


## A single timer clears the fragments from each block after they fall through the snow.
func _shards(b: Node3D, dir: Vector3) -> void:
	var box := Models.local_aabb(b)
	if box.size == Vector3.ZERO or bake_pass > 0:  # random fragments would differ between the bake passes
		return
	var grp := Node3D.new()
	add_child(grp)
	var mesh := PrismMesh.new()
	mesh.material = Models.mat(Color(0.14, 0.12, 0.11).lerp(Color(0.4, 0.37, 0.33), randf()))
	for i in randi_range(5, 6):
		var rb := RigidBody3D.new()
		rb.collision_layer = 0
		rb.collision_mask = 0
		rb.gravity_scale = 3.2
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(randf_range(2, 7), randf_range(1, 3), randf_range(0.5, 1.5))
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		rb.add_child(mi)
		grp.add_child(rb)
		rb.global_position = b.global_transform * Vector3(randf_range(box.position.x, box.end.x), randf_range(2.0, maxf(box.end.y, 3.0)), randf_range(box.position.z, box.end.z))
		rb.linear_velocity = dir * randf_range(40, 95) + Vector3.UP * randf_range(24, 47)
		rb.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	get_tree().create_timer(3.8, false).timeout.connect(grp.queue_free)
