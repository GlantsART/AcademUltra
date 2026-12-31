extends Node3D
## A brine jar in flight, and the puddle it leaves. No class_name: kinds/jar.gd preloads this file.
## Ballistic flight (gravity 20). Breaks on the first wall or floor, or near his chest (no harm).

const CENTER := Vector3(0.0, -0.101, -0.039)  # the jar's centre in the frame of its Weapon (grip = origin)
const GRAVITY := 20.0
const CHEST_HIT := 0.55    # a jar this close to his chest breaks on him
const PUDDLE_R := 3.4      # brine slows him inside this radius (mire) while his feet are in it
const PUDDLE_LIFE := 6.0
const PUDDLE_MELT := 1.5   # the last seconds it fades out
const MAX_PUDDLES := 6
const SHARDS := 18

static var _puddles: Array[Node3D] = []
static var _tex: Texture2D
static var _drop: BoxMesh
static var _drop_mat: StandardMaterial3D
static var _shard: BoxMesh
static var _shard_mat: StandardMaterial3D

var origin := Vector3.ZERO
var vel := Vector3.ZERO
var player: Player
var _flight := 0.9
var _t := 0.0
var _axis := Vector3.UP
var _spin := 9.0


## Starts the flight from `from` with launch velocity `v`. `src` is the jar's Weapon: its mesh and look.
func launch(from: Vector3, v: Vector3, T: float, p: Player, src: MeshInstance3D) -> void:
	origin = from
	vel = v
	_flight = T
	player = p
	_axis = Vector3(randf() - 0.5, randf() + 0.2, randf() - 0.5).normalized()
	_spin = randf_range(6.0, 11.0)
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	var b := src.global_basis
	mi.transform = Transform3D(b, -(b * CENTER))   # the mesh turns about the jar's centre
	mi.layers = Models.MOVING
	if src.mesh:
		for i in src.mesh.get_surface_count():
			var m := src.get_surface_override_material(i)
			if m:
				mi.set_surface_override_material(i, m)
	add_child(mi)
	global_position = from
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_t += delta
	var from := global_position
	var to := origin + vel * _t + Vector3.DOWN * (GRAVITY * 0.5 * _t * _t)
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_VEHICLE)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_break(hit["position"], hit["normal"])
		return
	global_position = to
	global_basis = Basis(_axis, _spin * _t)
	if is_instance_valid(player) and to.distance_to(player.global_position + Vector3.UP * 0.9) < CHEST_HIT:
		_break(to, Vector3.UP)
		return
	if _t >= _flight + 0.2:   # safety: it should have met the floor already
		_break(to, Vector3.UP)


func _break(at: Vector3, normal: Vector3) -> void:
	set_physics_process(false)
	spill(at, normal, player)
	queue_free()


## Brine from a broken jar: a splash at `at`, and a puddle on the floor under it.
## Nothing where there is no floor within 3 m below (or the floor is steep).
static func spill(at: Vector3, normal: Vector3, p: Player) -> void:
	var root := Effects.root
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	Audio.play_at("jar_smash", at, 2.0)
	_splash(root, at)
	var from := at + normal * 0.12
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, Game.LAYER_WORLD | Game.LAYER_VEHICLE)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.6:
		return
	_puddle(root, hit["position"], p)


## The puddles still there (tests and the view).
static func puddles() -> Array[Node3D]:
	_prune()
	return _puddles.duplicate()


static func puddle_count() -> int:
	return puddles().size()


static func _prune() -> void:
	var alive: Array[Node3D] = []
	for n in _puddles:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			alive.append(n)
	_puddles = alive


static func _puddle(root: Node3D, at: Vector3, p: Player) -> void:
	_prune()
	while _puddles.size() >= MAX_PUDDLES:   # the oldest one goes
		_puddles.pop_front().queue_free()
	var node := Puddle.new()
	node.player = p
	root.add_child(node)
	node.global_position = at + Vector3.UP * 0.02
	var d := Decal.new()
	d.texture_albedo = _texture()
	d.size = Vector3(PUDDLE_R * 2.2, 0.5, PUDDLE_R * 2.2)
	d.cull_mask = 1 | BarSet.VIS_IN   # the ground and still things: not Models.MOVING (grannies, hands)
	d.normal_fade = 0.0
	d.upper_fade = 0.2
	d.lower_fade = 0.3
	d.position = Vector3(0.0, 0.125, 0.0)
	d.rotation = Vector3(0.0, randf() * TAU, 0.0)
	node.add_child(d)
	node.decal = d
	var shards := MultiMesh.new()
	shards.transform_format = MultiMesh.TRANSFORM_3D
	shards.mesh = _shard_mesh()
	shards.instance_count = SHARDS
	for i in SHARDS:
		var a := randf() * TAU
		var r := sqrt(randf()) * PUDDLE_R * 0.7
		var b := Basis.from_euler(Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(-0.2, 0.2)))
		shards.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, 0.01, sin(a) * r)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = shards
	mmi.layers = 1 | BarSet.VIS_IN
	node.add_child(mmi)
	_puddles.append(node)


## A few drops flung up from the break, freed by a timer.
static func _splash(root: Node3D, at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 14
	p.lifetime = 0.6
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0.0, -12.0, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	if _drop == null:
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.albedo_color = Color(0.6, 0.68, 0.18)
		_drop = BoxMesh.new()
		_drop.size = Vector3(0.03, 0.03, 0.03)
		_drop.material = _drop_mat
	p.mesh = _drop
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = at
	p.emitting = true
	root.get_tree().create_timer(1.0, false).timeout.connect(p.queue_free)


## Paints and builds what a break needs while the level loads: the texture alone takes 50 ms.
static func warm(root: Node3D) -> void:
	_texture()
	var mi := MeshInstance3D.new()
	mi.mesh = _shard_mesh()
	root.add_child(mi)


static func _shard_mesh() -> BoxMesh:
	if _shard == null:
		_shard_mat = StandardMaterial3D.new()
		_shard_mat.albedo_color = Color(0.72, 0.86, 0.66)
		_shard_mat.roughness = 0.15
		_shard = BoxMesh.new()
		_shard.size = Vector3(0.09, 0.006, 0.05)
		_shard.material = _shard_mat
	return _shard


## One brine blob with splashes around it, painted once (same idea as Effects._make_splat). The solid part reaches
## 0.9 of PUDDLE_R, the tongues go on to its edge: he is slowed where he sees the brine.
static func _texture() -> Texture2D:
	if _tex == null:
		var size := 256
		var mid := Vector2.ONE * size * 0.5
		var rng := RandomNumberGenerator.new()
		rng.seed = 4217
		var blobs: Array = [[mid, 105.0]]
		for i in 26:   # tongues and drops round the edge
			var r := rng.randf_range(5.0, 20.0)
			var a := TAU * i / 26.0 + rng.randf_range(-0.1, 0.1)
			blobs.append([mid + Vector2.from_angle(a) * rng.randf_range(98.0, 124.0 - r), r])
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for b in blobs:
			var c: Vector2 = b[0]
			var r: float = b[1]
			for y in range(maxi(int(c.y - r) - 2, 0), mini(int(c.y + r) + 3, size)):
				for x in range(maxi(int(c.x - r) - 2, 0), mini(int(c.x + r) + 3, size)):
					var alpha := clampf((r - Vector2(x, y).distance_to(c)) / 3.0 + 0.5, 0.0, 1.0) * 0.85
					if alpha > img.get_pixel(x, y).a:
						var shade := 0.94 + 0.06 * rng.randf()
						img.set_pixel(x, y, Color(0.68 * shade, 0.66 * shade, 0.16, alpha))
		_tex = ImageTexture.create_from_image(img)
	return _tex

## The brine on the floor: fades in its last seconds, slows whoever stands in it, frees itself after PUDDLE_LIFE.
class Puddle extends Node3D:
	var player: Player
	var decal: Decal
	var _age := 0.0

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age >= PUDDLE_LIFE:
			set_physics_process(false)
			queue_free()
			return
		var c := decal.modulate
		c.a = clampf((PUDDLE_LIFE - _age) / PUDDLE_MELT, 0.0, 1.0)
		decal.modulate = c
		if not is_instance_valid(player):
			return
		var d := player.global_position - global_position
		if absf(d.y) < 0.5 and Vector2(d.x, d.z).length() < PUDDLE_R and _open():
			player.mire(0.25)

	## No wall between the middle of the puddle and him.
	func _open() -> bool:
		var up := Vector3.UP * 0.5
		return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			global_position + up, player.global_position + up, Game.LAYER_WORLD | Game.LAYER_VEHICLE)).is_empty()
