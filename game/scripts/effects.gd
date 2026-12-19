class_name Effects
extends RefCounted
## Blood, decals, impacts. Effects.root must be set by main.gd.

const MAX_DECALS := 260

static var root: Node3D
static var _decals: Array[Decal] = []
static var _splat_textures: Array[Texture2D] = []
static var _blood_drop_mat: StandardMaterial3D
static var _snow_drop_mat: StandardMaterial3D
static var _spark_mat: StandardMaterial3D
static var _drop_mesh: BoxMesh
static var _proc_cache := {}


static func reset(new_root: Node3D) -> void:
	root = new_root
	_decals.clear()
	if _splat_textures.is_empty():
		for i in 5:
			_splat_textures.append(_make_splat(i))
	_blood_drop_mat = StandardMaterial3D.new()
	_blood_drop_mat.albedo_color = Color(0.6, 0.02, 0.02)
	_blood_drop_mat.roughness = 0.3
	_blood_drop_mat.emission_enabled = true
	_blood_drop_mat.emission = Color(0.25, 0.0, 0.0)
	_snow_drop_mat = Models.mat(Color(1, 1, 1), 1.0)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.8, 0.4)
	_drop_mesh = BoxMesh.new()
	_drop_mesh.size = Vector3(0.06, 0.06, 0.06)


## Procedural splat texture: a blob with droplets around it.
static func _make_splat(seed_i: int) -> Texture2D:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + seed_i
	var blobs: Array = []
	blobs.append([Vector2(64, 64), rng.randf_range(22, 34)])
	for i in rng.randi_range(6, 12):
		var a := rng.randf() * TAU
		var d := rng.randf_range(20, 56)
		blobs.append([Vector2(64, 64) + Vector2(cos(a), sin(a)) * d, rng.randf_range(2, 9)])
	for y in size:
		for x in size:
			var v := 0.0
			for b in blobs:
				var c: Vector2 = b[0]
				var r: float = b[1]
				var dd := Vector2(x, y).distance_to(c)
				v = maxf(v, clampf((r - dd) / 3.0 + 0.5, 0.0, 1.0))
			if v > 0.0:
				var shade := 0.75 + 0.25 * rng.randf()
				img.set_pixel(x, y, Color(0.55 * shade, 0.02, 0.03, v * 0.95))
	return ImageTexture.create_from_image(img)


static func _particles(pos: Vector3, dir: Vector3, amount: int, speed: float, spread: float, life: float, mat: Material, scale_v := 1.0, gravity := 14.0) -> GPUParticles3D:
	if root == null:
		return null
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	var key := "%d_%.1f_%.1f_%.2f_%.1f" % [amount, speed, spread, scale_v, gravity]
	var pm: ParticleProcessMaterial
	if _proc_cache.has(key):
		pm = _proc_cache[key]
	else:
		pm = ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0, -1)
		pm.spread = spread
		pm.initial_velocity_min = speed * 0.4
		pm.initial_velocity_max = speed
		pm.gravity = Vector3(0, -gravity, 0)
		pm.scale_min = 0.5 * scale_v
		pm.scale_max = 1.6 * scale_v
		pm.damping_min = 1.0
		pm.damping_max = 3.0
		_proc_cache[key] = pm
	p.process_material = pm
	var mesh := _drop_mesh.duplicate() as BoxMesh
	mesh.material = mat
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = pos
	if dir.length() > 0.01:
		var d := dir.normalized()
		var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
		p.global_basis = Basis.looking_at(d, up)
	p.emitting = true
	var t := root.get_tree().create_timer(life + 0.5)
	t.timeout.connect(p.queue_free)
	return p


static func blood_burst(pos: Vector3, dir: Vector3, amount := 40, big := false) -> void:
	_particles(pos, dir, amount, 9.0 if big else 6.0, 55.0, 1.3, _blood_drop_mat, 1.4 if big else 1.0)
	# stains on the snow around the hit
	var n := 3 if big else 1
	for i in n:
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * (1.5 if big else 0.7) + dir * randf_range(0.5, 2.5)
		ground_splat(pos + off, randf_range(0.8, 1.8) * (1.5 if big else 1.0))


## Continuous spurting from a stump for a few seconds; follows the node it is attached to.
static func blood_spurt(attach: Node3D, local_pos: Vector3, local_dir: Vector3, duration := 2.5) -> void:
	if root == null or attach == null:
		return
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.direction = local_dir.normalized()
	pm.spread = 14.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0, -12, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	p.process_material = pm
	p.local_coords = false
	var mesh := _drop_mesh.duplicate() as BoxMesh
	mesh.material = _blood_drop_mat
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attach.add_child(p)
	p.position = local_pos
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(duration)
	tw.tween_callback(func(): p.emitting = false)
	tw.tween_interval(1.2)
	tw.tween_callback(p.queue_free)


static func ground_splat(pos: Vector3, size := 1.2) -> void:
	if root == null or _splat_textures.is_empty():
		return
	var space := root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 2.0, 0), pos + Vector3(0, -3.0, 0), 1)
	var hit := space.intersect_ray(q)
	var at := pos
	if hit:
		at = hit.position
	else:
		at.y = 0.0
	var d: Decal
	if _decals.size() >= MAX_DECALS:
		d = _decals.pop_front()
		if not is_instance_valid(d):
			d = Decal.new()
			root.add_child(d)
	else:
		d = Decal.new()
		root.add_child(d)
	d.texture_albedo = _splat_textures[randi() % _splat_textures.size()]
	d.size = Vector3(size, 1.2, size)
	d.modulate = Color(1, 1, 1, 1)
	d.cull_mask = 1
	d.global_position = at + Vector3(0, 0.3, 0)
	d.rotation = Vector3(0, randf() * TAU, 0)
	d.upper_fade = 0.2
	d.lower_fade = 0.3
	_decals.append(d)


static func snow_puff(pos: Vector3, normal: Vector3) -> void:
	_particles(pos, normal, 14, 4.0, 40.0, 0.7, _snow_drop_mat, 1.2, 8.0)


static func sparks(pos: Vector3, normal: Vector3) -> void:
	_particles(pos, normal, 10, 7.0, 35.0, 0.35, _spark_mat, 0.5, 6.0)


static func tracer(from: Vector3, to: Vector3) -> void:
	if root == null:
		return
	var len := from.distance_to(to)
	if len < 1.0:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, len)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.material = m
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.95 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.07)
	tw.tween_callback(mi.queue_free)


## Converts a body part into a flying physics piece.
static func make_debris(part: Node3D, impulse: Vector3, life := 25.0) -> RigidBody3D:
	if root == null or part == null:
		return null
	var xf := part.global_transform
	var box := Models.local_aabb(part)
	var rb := RigidBody3D.new()
	rb.collision_layer = Game.LAYER_DEBRIS
	rb.collision_mask = Game.LAYER_WORLD | Game.LAYER_DEBRIS
	rb.mass = 4.0
	rb.angular_damp = 1.0
	root.add_child(rb)
	rb.global_transform = xf
	part.reparent(rb, true)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = box.size.max(Vector3.ONE * 0.08)
	cs.shape = sh
	cs.position = box.get_center()
	rb.add_child(cs)
	rb.apply_central_impulse(impulse * rb.mass)
	rb.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 2.0)
	var tw := rb.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(rb.queue_free)
	return rb
