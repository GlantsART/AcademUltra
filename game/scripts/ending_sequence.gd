class_name EndingSequence
extends Node
## The aerial shot starts on the snowy district and pulls back as the cloud rises.

const Panorama := preload("res://scripts/ending_panorama.gd")
const COUNTDOWN := 3.0
const BLAST_DURATION := 7.5
const BLAST_SOUND := "explosion_finale"  # Stereo mix includes the front passing the camera at +4.53 s.
const BLAST_DB := 0.0  # mastered to -1 dBTP; the wind at -20 dB still fits under full scale
const FOOT_DB := -8.0  # on foot the death sounds and music_death play on top of the blast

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
	Game.set_state(Game.State.WON)
	if won:
		Audio.play_music("music_victory", false, -10.0)
		var tm := int(Game.play_time)
		Game.hud.show_victory(Game.TEXT_WIN, "Время: %d:%02d   ·   Бабок упокоено: %d" % [tm / 60, tm % 60, Game.kills])
	else:
		Game.hud.show_death(Game.TEXT_TIMEOUT, 0.2)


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


## All distances here are relative to the size of the town. The same moving front
## lights the snow, hits each block, then briefly buffets the retreating camera.
func _frame_shot(age: float) -> void:
	var seconds := maxf(age, 0.0)
	var expansion := 1.0 - exp(-seconds * 3.25)
	var wave := 0.33 * expansion + 0.585 * seconds
	var lift := 0.19 * (1.0 - exp(-seconds * 2.0)) + 0.15 * seconds
	var size := 0.037 + 0.315 * expansion + 0.066 * seconds
	var roll := smoothstep(0.65, 3.9, seconds)
	blast.set_shader_parameter("plume", Vector3(lift, size, roll))
	blast.set_shader_parameter("wave", wave)
	blast.set_shader_parameter("age", age)
	if _trees:
		_trees.set_shader_parameter("wave", wave)
	if age > 0.0 and destroyed_count < _impacts.size():
		_destroy_buildings(radius * wave)

	var approach := 1.0 - smoothstep(-COUNTDOWN, 0.0, age)
	var pullback := smoothstep(0.0, BLAST_DURATION, seconds)
	var distance := 2.38 + 0.26 * approach + 0.92 * pullback
	var angle := -0.27 + age * 0.056
	var height := 1.13 + 0.15 * approach - 0.17 * pullback
	var orbit := Vector3(sin(angle) * distance, height, cos(angle) * distance)
	var aim := Vector3(0.045 * roll, 0.02 + 0.65 * lift, 0.0)
	var tremor := 0.008 * exp(-seconds * 2.1) + 0.015 * exp(-absf(wave - distance) * 9.0)
	aim += Vector3(sin(seconds * 51.0), sin(seconds * 38.0), 0.0) * tremor
	cam.fov = 55.0 - 4.0 * pullback
	cam.global_position = center + orbit * radius
	cam.look_at(center + aim * radius, Vector3.UP)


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
	var dur := randf_range(2.2, 3.4)
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "position", b.position + Vector3(0, -depth, 0) + dir * 6.0, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(b, "rotation", b.rotation + Vector3(randf_range(-0.12, 0.12), 0.0, randf_range(-0.12, 0.12)), dur)


## A single timer clears the fragments from each block after they fall through the snow.
func _shards(b: Node3D, dir: Vector3) -> void:
	var box := Models.local_aabb(b)
	if box.size == Vector3.ZERO:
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
