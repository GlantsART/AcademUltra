class_name EndingSequence
extends Node
## Top-down view of the district: the bomb goes off — fireball, shockwave, houses torn apart,
## mushroom cloud. Win: caption "Родной Академ спасён". Timeout: the player is caught in it.

var map: MapBuilder
var car: GetawayCar
var won := true
var cam: Camera3D
var t := 0.0
var center := Vector3.ZERO
var radius := 300.0
var k := 1.0   # the blast was tuned on a 300 m district; bigger maps scale its clouds and speeds
var _fire: MeshInstance3D
var _fire_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D
var _boomed := false
var _shake := 0.0
var _cam_base := Vector3.ZERO
var _destroyed := {}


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
	k = maxf(radius / 300.0, 1.0)
	if not won and Game.player and not Game.player.is_dead and car == null:
		# caught on foot: show the blast from where the player stands, then die
		Audio.play("explosion_big", 6.0, 0.0)
		Game.hud.white_flash(2.5)
		Game.player.kill("explosion", null)
		return
	if car:
		car.active = false
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.fov = 60.0
	add_child(cam)
	_cam_base = center + Vector3(-radius * 0.9, radius * 1.15, radius * 1.1)
	cam.global_position = _cam_base
	cam.look_at(center, Vector3.UP)
	cam.make_current()
	# no haze from up here: the whole district must be readable
	for n in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (n as WorldEnvironment).environment
		env.volumetric_fog_enabled = false
		env.fog_density = 0.0002
		if k > 1.5:
			env.fog_enabled = false   # from 1.5 km away even thin fog washes the town out
	for mmi in map.find_children("MM_*", "MultiMeshInstance3D", false, false):
		(mmi as MultiMeshInstance3D).visibility_range_end = 0.0
	var sun := get_tree().root.find_child("Sun", true, false) as DirectionalLight3D
	if sun:
		sun.directional_shadow_max_distance = 1200.0
	Game.hud.hide_gameplay()
	Audio.stop_music()
	Audio.stop_loop("car_engine_loop")
	Audio.stop_loop("granny_mutter_loop")
	Game.hud.flash_message("3…", 1.0)
	get_tree().create_timer(1.0).timeout.connect(func(): Game.hud.flash_message("2…", 1.0))
	get_tree().create_timer(2.0).timeout.connect(func(): Game.hud.flash_message("1…", 1.0))


func _process(delta: float) -> void:
	if cam == null:
		return
	t += delta
	# slow orbit
	var ang := t * 0.06
	var off := _cam_base - center
	var p := center + Basis(Vector3.UP, ang) * off
	_shake = maxf(_shake - delta * 0.5, 0.0)
	p += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 6.0
	cam.global_position = p
	cam.look_at(center + Vector3.UP * 40.0, Vector3.UP)

	if t > 3.0 and not _boomed:
		_boom()
	if _boomed:
		var bt := t - 3.0
		var fr := radius * 0.55 * (1.0 - exp(-bt * 1.6))
		_fire.scale = Vector3(fr, fr * 0.75, fr)
		_fire.position.y = fr * 0.15 + bt * 12.0 * k
		var heat := clampf(1.0 - bt / 7.0, 0.0, 1.0)
		_fire_mat.emission_energy_multiplier = 6.0 * heat + 0.2
		_fire_mat.albedo_color = Color(1.0, 0.4 + 0.2 * heat, 0.08 * heat).lerp(Color(0.3, 0.26, 0.25), clampf(1.0 - heat * 1.3, 0.0, 1.0))
		var rr := radius * 2.4 * clampf(bt / 3.5, 0.0, 1.0)
		_ring.scale = Vector3(rr, 1.0, rr)
		_ring_mat.albedo_color.a = clampf(1.0 - bt / 3.5, 0.0, 1.0) * 0.8
		_light.light_energy = 60.0 * heat
		_destroy_buildings(rr)
		if bt > 7.5 and Game.state != Game.State.WON:
			Game.set_state(Game.State.WON)
			if won:
				Audio.play("music_victory", 0.0, 0.0)
				var tm := int(Game.play_time)
				Game.hud.show_victory(Game.TEXT_WIN, "Время: %d:%02d   ·   Бабок упокоено: %d" % [tm / 60, tm % 60, Game.kills])
			else:
				Game.hud.show_death(Game.TEXT_TIMEOUT, 0.2)


func _boom() -> void:
	_boomed = true
	_shake = 1.0
	Audio.play("explosion_big", 6.0, 0.0)
	get_tree().create_timer(0.6).timeout.connect(func(): Audio.play("explosion_far", 2.0, 0.0))
	Game.hud.white_flash(1.8)

	_fire = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	_fire_mat = StandardMaterial3D.new()
	_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fire_mat.albedo_color = Color(1.0, 0.55, 0.12)
	_fire_mat.emission_enabled = true
	_fire_mat.emission = Color(1.0, 0.35, 0.05)
	_fire_mat.emission_energy_multiplier = 6.0
	# bright white-yellow core
	var core := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.62
	cm.height = 1.24
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(1.0, 0.95, 0.7)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.85, 0.4)
	core_mat.emission_energy_multiplier = 10.0
	cm.material = core_mat
	core.mesh = cm
	sm.material = _fire_mat
	_fire.mesh = sm
	_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fire)
	_fire.global_position = center
	_fire.add_child(core)
	var tw := core.create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(core, "scale", Vector3.ZERO, 3.0)

	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1.0, 0.95, 0.85, 0.8)
	tm.material = _ring_mat
	_ring.mesh = tm
	add_child(_ring)
	_ring.global_position = center + Vector3.UP * 2.0

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.3)
	_light.omni_range = radius * 3.0
	_light.light_energy = 60.0
	add_child(_light)
	_light.global_position = center + Vector3.UP * 60.0

	_mushroom()


func _mushroom() -> void:
	var p := GPUParticles3D.new()
	p.amount = 700
	p.lifetime = 9.0
	p.explosiveness = 0.15
	p.one_shot = true
	p.visibility_aabb = AABB(Vector3(-600, -50, -600) * k, Vector3(1200, 900, 1200) * k)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.15
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 40.0 * k
	pm.initial_velocity_max = 110.0 * k
	pm.gravity = Vector3(0, -6, 0) * k
	pm.damping_min = 6.0 * k
	pm.damping_max = 14.0 * k
	pm.scale_min = 18.0 * k
	pm.scale_max = 45.0 * k
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.7, 0.3))
	grad.set_color(1, Color(0.35, 0.33, 0.33, 0.0))
	grad.add_point(0.25, Color(0.9, 0.35, 0.1))
	grad.add_point(0.55, Color(0.45, 0.4, 0.4))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = m
	p.draw_pass_1 = sm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = center
	p.emitting = true


func _destroy_buildings(wave_r: float) -> void:
	for b in map.buildings:
		if not is_instance_valid(b) or _destroyed.has(b):
			continue
		var d := Vector2(b.global_position.x - center.x, b.global_position.z - center.z).length()
		if d > wave_r:
			continue
		_destroyed[b] = true
		var dir := (b.global_position - center)
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.1 else Vector3.RIGHT
		if b.has_meta("sink"):
			_sink(b, dir, float(b.get_meta("sink")), b.has_meta("debris"))
			continue
		# chunks fly out
		var box := Models.local_aabb(b)
		for i in 7:
			var rb := RigidBody3D.new()
			rb.collision_layer = 0
			rb.collision_mask = 0
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(randf_range(3, 9), randf_range(2, 6), randf_range(2, 6))
			bm.material = Models.mat(Color(0.82, 0.78, 0.7).darkened(randf_range(0.0, 0.5)))
			mi.mesh = bm
			rb.add_child(mi)
			add_child(rb)
			rb.global_position = b.global_transform * Vector3(randf_range(box.position.x, box.end.x), randf_range(2.0, box.end.y), randf_range(box.position.z, box.end.z))
			rb.linear_velocity = dir * randf_range(30, 80) + Vector3.UP * randf_range(30, 90)
			rb.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		# the house itself tips and sinks into the dust
		var tw := b.create_tween()
		var axis := dir.cross(Vector3.UP).normalized()
		tw.tween_property(b, "global_transform", Transform3D(Basis(axis, -0.5) * b.global_basis, b.global_position + Vector3(0, -12, 0) + dir * 8.0), 2.5).set_ease(Tween.EASE_IN)


## A whole block of the real map (several houses in one mesh), or street furniture, trees and signs:
## shoved away from the blast, tilted a little and sunk into the ground; blocks throw out debris.
func _sink(b: Node3D, dir: Vector3, depth: float, debris: bool) -> void:
	if debris:
		var box := Models.local_aabb(b)
		if box.size != Vector3.ZERO:
			for i in 6:
				var rb := RigidBody3D.new()
				rb.collision_layer = 0
				rb.collision_mask = 0
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(randf_range(4, 12), randf_range(3, 8), randf_range(3, 8))
				bm.material = Models.mat(Color(0.82, 0.78, 0.7).darkened(randf_range(0.0, 0.5)))
				mi.mesh = bm
				rb.add_child(mi)
				add_child(rb)
				rb.global_position = b.global_transform * Vector3(randf_range(box.position.x, box.end.x), randf_range(2.0, maxf(box.end.y, 3.0)), randf_range(box.position.z, box.end.z))
				rb.linear_velocity = dir * randf_range(30, 80) + Vector3.UP * randf_range(30, 90)
				rb.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	var t := randf_range(2.2, 3.4)
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "position", b.position + Vector3(0, -depth, 0) + dir * 6.0, t).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(b, "rotation", b.rotation + Vector3(randf_range(-0.12, 0.12), 0.0, randf_range(-0.12, 0.12)), t)
