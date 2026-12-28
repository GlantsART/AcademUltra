class_name Effects
extends RefCounted
## Blood, decals, impacts. Effects.root must be set by main.gd.

const MoveFx := preload("res://scripts/movement_effects.gd")
const MAX_DECALS := 260
const BLOOD_DEPTH := 0.4
# Piss puddles: a fresh one is PISS_SIZE wide and widens up to PISS_MAX_GROWTH times that in
# PISS_GROW_TIME seconds of the stream hitting it. The decal box deepens a little as it widens.
const PISS_SIZE := 0.68
const PISS_DEPTH := 0.16
const PISS_MAX_DEPTH := 0.24
const PISS_MAX_GROWTH := 3.0
const PISS_GROW_TIME := 9.0
const PISS_META := &"piss"  # serial of the puddle living in a decal, removed when the pool reuses it
# Marks: bullet and pellet holes, knife cuts and stabs. Own pool and own random stream (see bullet_mark).
const MAX_MARKS := 220
const MARK_BULLET := 0
const MARK_PELLET := 1
const MARK_CUT := 2
const MARK_STAB := 3
const MARK_VARIANTS := 3
const MARK_DEPTH := 0.8         # decal box depth along the normal (m): the visible trunks and car bodies stand up to ~0.3 m out of or behind
                                # their colliders; what faces away from the hit is left out by normal_fade
const MARK_LIFT := 0.0          # box centre above the hit point along the normal
const MARK_FADE_BEGIN := 35.0   # from this distance (m) a mark fades; gone 10 m further
const BULLET_SIZE := 0.2        # decal width of a bullet hole (m): the hole itself is ~6 cm, seen from 5-10 m
const PELLET_SIZE := 0.09       # a pellet: the hole is ~3.5 cm
const CUT_WIDTH := 0.07         # knife cut: the groove is a part of it
const STAB_SIZE := Vector2(0.13, 0.08)

static var root: Node3D
static var _decals: Array[Decal] = []
static var _next_decal := 0
static var _ground_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1)
static var _splat_textures: Array[Texture2D] = []
static var _piss_texture: Texture2D
static var _piss_serial := 0
static var _blood_mesh: BoxMesh
static var _marks: Array[Decal] = []
static var _mark_next := 0
static var _mark_tex: Array = []   # [snow 0/1][kind][variant] -> Texture2D
static var _mark_rng := RandomNumberGenerator.new()
# Small fixed pools for impacts and blood (reuse impact nodes and meshes across shots).
const POOL_PUFF := 12
const POOL_SPARK := 12
const POOL_BLOOD := 16
const POOL_BLOOD_BIG := 8
const POOL_TRACER := 6
# Only idle slots are bounded. A busy pool expands instead of replacing a live effect.
const SPARE_SPURTS := 32
const SPARE_DEBRIS := 64
const TRACER_FADE := 0.07
static var _puff_pool: Array[CPUParticles3D] = []
static var _spark_pool: Array[CPUParticles3D] = []
static var _blood_pool: Array[CPUParticles3D] = []
static var _blood_big_pool: Array[CPUParticles3D] = []
static var _puff_i := 0
static var _spark_i := 0
static var _blood_i := 0
static var _blood_big_i := 0
static var _tracers: _TracerPool


## Container (child of root, freed with it) for every pooled node, and the tracer pool itself:
## one shared unit-length box, one material per slot, fade driven by _process
## (no Tween / timer per shot, so a reused slot can never be hidden by a stale tween).
class _TracerPool extends Node3D:
	var spurts: Array[CPUParticles3D] = []
	var debris: Array[RigidBody3D] = []
	var meshes: Array[MeshInstance3D] = []
	var mats: Array[StandardMaterial3D] = []
	var ages: Array[float] = []
	var next := 0
	var active := 0

	func _ready() -> void:
		set_process(false)

	func retire_spurt(p: CPUParticles3D) -> void:
		if spurts.size() >= Effects.SPARE_SPURTS:
			p.queue_free()
			return
		p.reparent(self, false)
		spurts.append(p)

	func retire_debris(rb: RigidBody3D, part: Node3D) -> void:
		# Keep only the collider. A short-lived piece may still carry an active emitter.
		if rb.get_child_count() != 2 or debris.size() >= Effects.SPARE_DEBRIS:
			rb.queue_free()
			return
		part.queue_free()
		# DISABLE_MODE_REMOVE takes the body out of the physics space entirely.
		rb.process_mode = Node.PROCESS_MODE_DISABLED
		# Jolt applies the initial torque before the next transform sync. Match the
		# identity orientation and unit scale of a newly added body at that point.
		rb.transform = Transform3D.IDENTITY
		rb.force_update_transform()
		debris.append(rb)

	func fire(from: Vector3, to: Vector3, length: float) -> void:
		var i := next
		next = (next + 1) % meshes.size()
		var mi := meshes[i]
		if not is_instance_valid(mi):
			return
		var d := (to - from) / length
		var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
		var b := Basis.looking_at(d, up).scaled_local(Vector3(1.0, 1.0, length))
		mi.global_transform = Transform3D(b, (from + to) * 0.5)
		mats[i].albedo_color.a = 1.0
		if ages[i] < 0.0:
			active += 1
		ages[i] = 0.0
		mi.visible = true
		set_process(true)

	func _process(delta: float) -> void:
		for i in meshes.size():
			if ages[i] < 0.0:
				continue
			# alpha first, then age: a fresh tracer is drawn at full alpha for at least one frame
			var a := 1.0 - ages[i] / Effects.TRACER_FADE
			if a <= 0.0:
				ages[i] = -1.0
				active -= 1
				if is_instance_valid(meshes[i]):
					meshes[i].visible = false
			else:
				mats[i].albedo_color.a = a
				ages[i] += delta
		if active <= 0:
			set_process(false)


static func reset(new_root: Node3D) -> void:
	_free_pools()
	root = new_root
	_decals.clear()
	_next_decal = 0
	_marks.clear()
	_mark_next = 0
	_mark_rng.randomize()
	if _mark_tex.is_empty():
		_build_marks()
	if _splat_textures.is_empty():
		for i in 5:
			_splat_textures.append(_make_splat(i))
		_piss_texture = _make_splat(5, Color(1.0, 0.78, 0.04))
	var blood_mat := StandardMaterial3D.new()
	blood_mat.albedo_color = Color(0.6, 0.02, 0.02)
	blood_mat.roughness = 0.3
	blood_mat.emission_enabled = true
	blood_mat.emission = Color(0.25, 0.0, 0.0)
	_blood_mesh = _drop_box(blood_mat)
	_build_pools()


static func _drop_box(mat: Material) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(0.06, 0.06, 0.06)
	m.material = mat
	return m


static func _free_pools() -> void:
	if is_instance_valid(_tracers):
		_tracers.queue_free()  # takes every pooled child with it
	_puff_pool = []
	_spark_pool = []
	_blood_pool = []
	_blood_big_pool = []
	_puff_i = 0
	_spark_i = 0
	_blood_i = 0
	_blood_big_i = 0
	_tracers = null


static func _build_pools() -> void:
	if not is_instance_valid(root):
		return
	_tracers = _TracerPool.new()
	_tracers.name = "FxPool"
	root.add_child(_tracers)
	for i in 12:
		_tracers.debris.append(_new_debris())
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color(1.0, 0.8, 0.4)
	var spark_mesh := _drop_box(spark_mat)
	# snow puffs share the small faceted crumb (with near-camera dither fade) used by the movement fx
	var crumb := MoveFx.crumb_mesh()
	for i in POOL_PUFF:
		_puff_pool.append(_make_pooled(14, 4.0, 40.0, 0.7, 1.2, 8.0, crumb))
	for i in POOL_SPARK:
		_spark_pool.append(_make_pooled(10, 7.0, 35.0, 0.35, 0.5, 6.0, spark_mesh))
	for i in POOL_BLOOD:
		_blood_pool.append(_make_pooled(24, 6.0, 55.0, 1.3, 1.0, 14.0, _blood_mesh))
	for i in POOL_BLOOD_BIG:
		_blood_big_pool.append(_make_pooled(80, 9.0, 55.0, 1.3, 1.4, 14.0, _blood_mesh))
	# tracers: shared unit-length box (length comes from scale), own material per slot
	var tm := BoxMesh.new()
	tm.size = Vector3(0.025, 0.025, 1.0)
	for i in POOL_TRACER:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.85, 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_tracers.add_child(mi)
		_tracers.meshes.append(mi)
		_tracers.mats.append(m)
		_tracers.ages.append(-1.0)


## Idle one-shot CPU emitter, same parameters as the former per-hit GPU burst.
static func _make_pooled(amount: int, speed: float, spread: float, life: float, scale_v: float, gravity: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.local_coords = false
	p.direction = Vector3(0, 0, -1)
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -gravity, 0)
	p.scale_amount_min = 0.5 * scale_v
	p.scale_amount_max = 1.6 * scale_v
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracers.add_child(p)
	return p


static func _fire_pooled(p: CPUParticles3D, pos: Vector3, dir: Vector3, amount := 0) -> void:
	if not is_instance_valid(p) or not p.is_inside_tree():
		return
	if amount > 0 and p.amount != amount:
		p.amount = amount
	var b := Basis.IDENTITY
	if dir.length() > 0.01:
		var d := dir.normalized()
		var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
		b = Basis.looking_at(d, up)
	p.global_transform = Transform3D(b, pos)
	p.restart()
	p.emitting = true


## Procedural splat texture: a blob with droplets around it.
static func _make_splat(seed_i: int, tint := Color(0.55, 0.02, 0.03)) -> Texture2D:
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
				img.set_pixel(x, y, Color(tint.r * shade, tint.g, tint.b, v * 0.95))
	return ImageTexture.create_from_image(img)


static func blood_burst(pos: Vector3, dir: Vector3, amount := 40, big := false) -> void:
	if is_instance_valid(root):
		if big and not _blood_big_pool.is_empty():
			_fire_pooled(_blood_big_pool[_blood_big_i], pos, dir, amount)
			_blood_big_i = (_blood_big_i + 1) % _blood_big_pool.size()
		elif not big and not _blood_pool.is_empty():
			_fire_pooled(_blood_pool[_blood_i], pos, dir, amount)
			_blood_i = (_blood_i + 1) % _blood_pool.size()
	# stains on the snow around the hit
	var n := 3 if big else 1
	for i in n:
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * (1.5 if big else 0.7) + dir * randf_range(0.5, 2.5)
		ground_splat(_before_wall(pos, pos + off), randf_range(0.8, 1.8) * (1.5 if big else 1.0))


## Blood does not fly through walls: the point `to`, or a spot just in front of the wall on the way there.
static func _before_wall(from: Vector3, to: Vector3) -> Vector3:
	if not is_instance_valid(root):
		return to
	_ground_ray.from = from
	_ground_ray.to = to
	var hit := root.get_world_3d().direct_space_state.intersect_ray(_ground_ray)
	return to if hit.is_empty() else (hit.position as Vector3) + (hit.normal as Vector3) * 0.15


static func _new_spurt() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 0.9
	p.spread = 14.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.local_coords = false
	p.mesh = _blood_mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Continuous spurting from a stump for a few seconds; follows the node it is attached to.
static func blood_spurt(attach: Node3D, local_pos: Vector3, local_dir: Vector3, duration := 2.5) -> void:
	if not is_instance_valid(_tracers) or attach == null:
		return
	# Construction and restart each consume one random seed. Do exactly one of
	# them per spurt so pooling doesn't change the game's random sequence.
	var fresh := _tracers.spurts.is_empty()
	var p: CPUParticles3D = _new_spurt() if fresh else _tracers.spurts.pop_back()
	p.direction = local_dir.normalized()
	if fresh:
		attach.add_child(p)
	else:
		p.reparent(attach, false)
	p.position = local_pos
	if not fresh:
		p.restart()
	var tw := p.create_tween()
	tw.tween_interval(duration)
	tw.tween_callback(func(): p.emitting = false)
	tw.tween_interval(1.2)
	tw.tween_callback(_tracers.retire_spurt.bind(p))


## A stain on the floor under `pos`. The decal is a shallow box that skips steep faces, so it does not climb walls,
## trunks and benches; whatever moves is on another visual layer (Models.MOVING). No floor below: no stain.
static func ground_splat(pos: Vector3, size := 1.2) -> void:
	if root == null or _splat_textures.is_empty():
		return
	var space := root.get_world_3d().direct_space_state
	var texture: Texture2D = _splat_textures.pick_random()
	_ground_ray.from = pos + Vector3(0, 0.4, 0)
	_ground_ray.to = pos + Vector3(0, -12.0, 0)
	var hit := space.intersect_ray(_ground_ray)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.6:
		return
	_place_splat(hit.position, size, BLOOD_DEPTH, texture).normal_fade = 0.6


## The stream already hit the floor; use a shallow projection so it doesn't stain nearby legs.
## Returns the puddle's decal, or null. Its serial is in the PISS_META meta (a puddle is the decal
## plus that serial, see grow_piss).
static func piss_splat(at: Vector3) -> Decal:
	if not is_instance_valid(root) or not _piss_texture:
		return null
	var d := _place_splat(at, PISS_SIZE, PISS_DEPTH, _piss_texture)
	_piss_serial += 1
	d.set_meta(PISS_META, _piss_serial)
	return d


## Size of a puddle after `age` seconds of being hit: area grows linearly from 1x to
## PISS_MAX_GROWTH^2 x over PISS_GROW_TIME, so the width grows ~sqrt and reaches the limit.
static func piss_size(age: float) -> float:
	var area := lerpf(1.0, PISS_MAX_GROWTH * PISS_MAX_GROWTH, clampf(age / PISS_GROW_TIME, 0.0, 1.0))
	return PISS_SIZE * sqrt(area)


## Grows the puddle `d` to its size at `age`. Returns false, changing nothing, when the decal is gone
## or was taken over by the pool for another stain (blood, a newer puddle): then it is not this puddle.
static func grow_piss(d: Decal, serial: int, age: float) -> bool:
	if not is_instance_valid(d) or d.get_meta(PISS_META, 0) != serial:
		return false
	var size := piss_size(age)
	var depth := lerpf(PISS_DEPTH, PISS_MAX_DEPTH, (size - PISS_SIZE) / (PISS_SIZE * (PISS_MAX_GROWTH - 1.0)))
	# The box stays on the same ground level while it gets deeper, so a slope doesn't cut the edge off.
	d.global_position.y += (depth - d.size.y) * 0.25
	d.size = Vector3(size, depth, size)
	return true


static func _place_splat(at: Vector3, size: float, depth: float, texture: Texture2D) -> Decal:
	var d: Decal
	if _decals.size() >= MAX_DECALS:
		d = _decals[_next_decal]
		if not is_instance_valid(d):
			d = Decal.new()
			root.add_child(d)
			_decals[_next_decal] = d
		_next_decal = (_next_decal + 1) % MAX_DECALS
	else:
		d = Decal.new()
		root.add_child(d)
		_decals.append(d)
	d.remove_meta(PISS_META)  # a reused decal is no longer anyone's puddle
	d.texture_albedo = texture
	d.size = Vector3(size, depth, size)
	d.modulate = Color(1, 1, 1, 1)
	d.cull_mask = 1 | BarSet.VIS_IN   # everything still, also in the cellar; not Models.MOVING
	d.normal_fade = 0.0
	d.global_position = at + Vector3.UP * (depth * 0.25)
	d.rotation = Vector3(0, randf() * TAU, 0)
	d.upper_fade = 0.2
	d.lower_fade = 0.3
	return d


## Marks: a bullet or pellet hole, a knife cut or stab on the surface that was hit. Own pool and own random
## stream (never randf: the game's random sequence stays the same). Still geometry takes them, and a car
## (LAYER_VEHICLE) too: a moving car's body carries its marks along. What the getaway car can knock down (fences, bus
## stops) keeps them on its own collision shape (`shape`: its index in the ray's result) and takes them away with it.
## People, guns in hand, debris and the map's boundary take none.

## One bullet, or one pellet of a shot, at `point`. The hole turns by a random angle around the normal.
static func bullet_mark(point: Vector3, normal: Vector3, collider: Object, pellet := false, shape := -1) -> void:
	var n := normal.normalized()
	var t := _any_tangent(n).rotated(n, _mark_rng.randf() * TAU)
	var size := PELLET_SIZE if pellet else BULLET_SIZE
	_place_mark(point, n, collider, MARK_PELLET if pellet else MARK_BULLET, t, Vector2(size, size), shape)


## A cut along `along` (the blade's world direction, projected onto the surface), or a short stab.
static func knife_mark(point: Vector3, normal: Vector3, collider: Object, along: Vector3, stab := false, shape := -1) -> void:
	var n := normal.normalized()
	var t := along - n * along.dot(n)
	t = t.normalized() if t.length() > 0.05 else _any_tangent(n)
	if stab:
		_place_mark(point, n, collider, MARK_STAB, t, STAB_SIZE, shape)
	else:
		var length := _mark_rng.randf_range(0.45, 0.6)
		_place_mark(point, n, collider, MARK_CUT, t, Vector2(length, CUT_WIDTH), shape)


static func _any_tangent(n: Vector3) -> Vector3:
	var t := n.cross(Vector3.UP)
	if t.length() < 0.01:
		t = n.cross(Vector3.RIGHT)
	return t.normalized()


## `tangent` is the decal's X axis (perpendicular to `n`), `size` is (X, Z) in metres.
static func _place_mark(point: Vector3, n: Vector3, collider: Object, kind: int, tangent: Vector3, size: Vector2, shape: int) -> void:
	var col := collider as CollisionObject3D
	if not is_instance_valid(root) or _mark_tex.is_empty() or col == null:
		return
	if col.collision_layer & (Game.LAYER_ENEMY | Game.LAYER_HITBOX | Game.LAYER_PLAYER | Game.LAYER_DEBRIS):
		return
	var akadem := Game.map as AkademMap
	if akadem and akadem.world and akadem.world.boundary_body == col:
		return
	var map := Game.map as MapBuilder
	var snow := point.y < 0.15 and n.y > 0.7 and not (map and map.in_cellar(point))
	var texs: Array = _mark_tex[1 if snow else 0][kind]
	var parent: Node3D = root
	var cull := 1 | BarSet.VIS_IN
	if col.collision_layer & Game.LAYER_VEHICLE:
		cull |= Models.MOVING
		if col is RigidBody3D or col is AnimatableBody3D:
			parent = col
	elif col.collision_layer & Game.LAYER_BREAKABLE:
		if shape < 0:
			return
		parent = col.shape_owner_get_owner(col.shape_find_owner(shape)) as Node3D
		if parent == null:
			return
	var d: Decal
	if _marks.size() < MAX_MARKS:
		d = Decal.new()
		_marks.append(d)
		parent.add_child(d)
	else:
		var i := _mark_next
		_mark_next = (_mark_next + 1) % MAX_MARKS
		d = _marks[i]
		if not is_instance_valid(d):   # its body was freed, the decal went with it
			d = Decal.new()
			_marks[i] = d
			parent.add_child(d)
		elif d.get_parent() != parent:
			d.reparent(parent, false)
	d.texture_albedo = texs[_mark_rng.randi() % texs.size()]
	d.size = Vector3(size.x, MARK_DEPTH, size.y)
	d.cull_mask = cull
	d.normal_fade = 0.35   # less on round trunks than on a corner
	# the surface can sit close to either edge of the box: fade only a little at both
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.distance_fade_enabled = true
	d.distance_fade_begin = MARK_FADE_BEGIN
	d.distance_fade_length = 10.0
	var x := tangent.normalized()
	d.global_transform = Transform3D(Basis(x, n, x.cross(n)), point + n * MARK_LIFT)


## Textures are painted once (the first level load) and kept in static memory.
static func _build_marks() -> void:
	_mark_tex = []
	for snow in 2:
		var kinds := []
		for kind in 4:
			var list := []
			for v in MARK_VARIANTS:
				var rng := RandomNumberGenerator.new()
				rng.seed = 7000 + snow * 1000 + kind * 100 + v
				var img: Image
				match kind:
					MARK_BULLET:
						img = _paint_hole(0.3, 0.12, 2, snow == 1, rng)
					MARK_PELLET:
						img = _paint_hole(0.4, 0.1, 0, snow == 1, rng)
					MARK_CUT:
						img = _paint_slit(256, 64, 0.42, snow == 1, rng)
					_:
						img = _paint_slit(128, 64, 0.2, snow == 1, rng)
				list.append(ImageTexture.create_from_image(img))
			kinds.append(list)
		_mark_tex.append(kinds)


## Round hole (texture radius 1 = half the decal): dark core with a jagged edge, a chipped light rim and
## `cracks` short cracks. On snow: a bluish dent with a pale edge, no chips.
static func _paint_hole(hole: float, chip: float, cracks: int, snow: bool, rng: RandomNumberGenerator) -> Image:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var core := Color(0.16, 0.20, 0.29) if snow else Color(0.03, 0.028, 0.026)
	var rim := Color(0.82, 0.88, 0.97) if snow else Color(0.72, 0.68, 0.62)
	var p0 := rng.randf() * TAU
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var ca: Array[float] = []
	var cl: Array[float] = []
	for i in cracks:
		ca.append(rng.randf() * TAU)
		cl.append(rng.randf_range(0.42, 0.6))
	for y in range(8, 120):
		var v := (y + 0.5) / 64.0 - 1.0
		for x in range(8, 120):
			var u := (x + 0.5) / 64.0 - 1.0
			var r := sqrt(u * u + v * v)
			if r > 0.62:
				continue
			var a := atan2(v, u)
			var rr := hole * (1.0 + 0.13 * sin(3.0 * a + p0) + 0.08 * sin(7.0 * a + p1) + 0.05 * sin(13.0 * a + p2))
			var rw := chip * (0.45 + 0.55 * absf(sin(5.0 * a + p1)))
			if r < rr:
				img.set_pixel(x, y, Color(core.r, core.g, core.b, 0.95))
			elif r < rr + rw:
				img.set_pixel(x, y, Color(rim.r, rim.g, rim.b, 0.8 * (1.0 - (r - rr) / rw)))
			else:
				for i in cracks:
					var da := fposmod(a - ca[i] + PI, TAU) - PI
					if r < cl[i] and absf(da) * r < 0.03 * (1.0 - r / cl[i]) + 0.003:
						img.set_pixel(x, y, Color(core.r, core.g, core.b, 0.8))
						break
	img.generate_mipmaps()
	return img


## A groove along the texture (left to right): tapered to points at both ends, a light edge around it.
## `hw_max` is the half-width at the middle, in half-heights of the texture. On snow: a furrow.
static func _paint_slit(w: int, h: int, hw_max: float, snow: bool, rng: RandomNumberGenerator) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var core := Color(0.16, 0.20, 0.29) if snow else Color(0.03, 0.028, 0.026)
	var rim := Color(0.82, 0.88, 0.97) if snow else Color(0.72, 0.68, 0.62)
	var p0 := rng.randf() * TAU
	var p1 := rng.randf() * TAU
	for x in range(2, w - 2):
		var t := (x + 0.5) / float(w)
		var hw := hw_max * pow(sin(PI * t), 0.5) * (1.0 + 0.12 * sin(t * 37.0 + p0) + 0.06 * sin(t * 91.0 + p1))
		if hw < 0.02:
			continue
		for y in range(2, h - 2):
			var v := absf((y + 0.5) / (h * 0.5) - 1.0)
			if v < hw:
				img.set_pixel(x, y, Color(core.r, core.g, core.b, 0.95))
			elif v < hw + 0.22:
				img.set_pixel(x, y, Color(rim.r, rim.g, rim.b, 0.6 * (1.0 - (v - hw) / 0.22)))
	img.generate_mipmaps()
	return img


static func snow_puff(pos: Vector3, normal: Vector3) -> void:
	if _puff_pool.is_empty() or not is_instance_valid(root):
		return
	var p := _puff_pool[_puff_i]
	_puff_i = (_puff_i + 1) % _puff_pool.size()
	_fire_pooled(p, pos, normal)


static func sparks(pos: Vector3, normal: Vector3) -> void:
	if _spark_pool.is_empty() or not is_instance_valid(root):
		return
	var p := _spark_pool[_spark_i]
	_spark_i = (_spark_i + 1) % _spark_pool.size()
	_fire_pooled(p, pos, normal)


static func tracer(from: Vector3, to: Vector3) -> void:
	if not is_instance_valid(root) or not is_instance_valid(_tracers):
		return
	var len := from.distance_to(to)
	if len < 1.0 or not _tracers.is_inside_tree():
		return
	_tracers.fire(from, to, len)


static func _new_debris() -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.process_mode = Node.PROCESS_MODE_DISABLED
	rb.collision_layer = Game.LAYER_DEBRIS
	rb.collision_mask = Game.LAYER_WORLD | Game.LAYER_DEBRIS
	rb.mass = 4.0
	rb.angular_damp = 1.0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	rb.add_child(cs)
	_tracers.add_child(rb)
	return rb


## Converts a body part into a flying physics piece. The animated torso needs live bounds.
static func make_debris(part: Node3D, impulse: Vector3, life := 25.0, box := AABB()) -> RigidBody3D:
	if not is_instance_valid(_tracers) or part == null:
		return null
	if box.size == Vector3.ZERO:
		box = Models.local_aabb(part)
	var rb: RigidBody3D = _new_debris() if _tracers.debris.is_empty() else _tracers.debris.pop_back()
	var cs := rb.get_child(0) as CollisionShape3D
	(cs.shape as BoxShape3D).size = box.size.max(Vector3.ONE * 0.08)
	cs.position = box.get_center()
	rb.global_transform = part.global_transform
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.sleeping = false
	rb.process_mode = Node.PROCESS_MODE_INHERIT
	part.reparent(rb, true)
	rb.apply_central_impulse(impulse * rb.mass)
	rb.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 2.0)
	var tw := rb.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(_tracers.retire_debris.bind(rb, part))
	return rb
