extends RefCounted
## Continue the district's woods onto the hills. Blend the three local tree
## meshes into a single ten-triangle conifer as the terrain takes over.

const Landscape := preload("res://scripts/ending_landscape.gd")
const Roads := preload("res://scripts/ending_roads.gd")

const SPECIES_NAMES := ["pine", "spruce", "birch", "canopy"]
const CANOPY := 3
const SPECIES := [0, 0, 1, 2]  # map kinds: pine_tall, pine_mid, spruce, birch
const FAR_SCALE := [0.9844, 0.5870, 0.9917, 0.9901]  # glb height / far mesh height
const SHARE := [0.488, 0.182, 0.083, 0.247]  # kind shares of the map's trees (akadem_proto.json)
const S_RANGE := [Vector2(0.8, 1.15), Vector2(0.8, 1.2), Vector2(0.75, 1.3), Vector2(0.8, 1.3)]

const RADIUS := 5100.0
const CELL := 22.0
const CHUNK_CELLS := 28
const DENS_NEAR := 0.023  # trees per m² in a closed stand
const DENS_FAR := 0.0017
const FADE_START := 3350.0
const CANOPY_START := 1400.0
const CANOPY_FULL := 1850.0
const SEED := 20261221

class Batch:
	var species: int
	var centre: Vector2
	var transforms: PackedFloat32Array
	var bounds: AABB
	var multimesh: MultiMesh


var _parts: Array[Batch] = []
var _next := 0
var _meshes: Array[Mesh] = []


## Worker-thread safe: CPU data only. Upload and attach on the main thread.
func plant(land: Landscape, ground_rect: Rect2, roads: Roads) -> void:
	_parts.clear()
	_next = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var span := CELL * CHUNK_CELLS
	var k_max := ceili(RADIUS / span)
	for cy in range(-k_max, k_max):
		for cx in range(-k_max, k_max):
			var centre := Vector2((cx + 0.5) * span, (cy + 0.5) * span)
			if centre.length() > RADIUS + span or ground_rect.encloses(Rect2(cx * span, cy * span, span, span)):
				continue
			var bufs: Array[PackedFloat32Array] = []
			for sp in SPECIES_NAMES.size():
				bufs.append(PackedFloat32Array())
			var roots := AABB()
			for j in range(cy * CHUNK_CELLS, (cy + 1) * CHUNK_CELLS):
				for i in range(cx * CHUNK_CELLS, (cx + 1) * CHUNK_CELLS):
					var o := Vector2(i, j) * CELL
					if ground_rect.encloses(Rect2(o, Vector2(CELL, CELL))):
						continue
					var c := o + Vector2.ONE * (CELL * 0.5)
					var dc := c.length()
					if dc > RADIUS:
						continue
					var forest: float = land.forest_at(c)
					var lod: float = Landscape.canopy_lod(dc)
					var dens := forest * lerpf(DENS_NEAR, DENS_FAR, lod) * (1.0 - smoothstep(FADE_START, RADIUS, dc))
					var canopy_p := smoothstep(CANOPY_START, CANOPY_FULL, dc)
					var e := dens * CELL * CELL
					var n := int(e) + (1 if rng.randf() < e - floorf(e) else 0)
					for _k in n:
						var p := o + Vector2(rng.randf(), rng.randf()) * CELL
						if ground_rect.has_point(p) or p.length() > RADIUS or not roads.is_clear(p):
							continue
						var y: float = land.height_at(p)
						if y > Landscape.TREELINE and rng.randf() >= Landscape.tree_cover(y):
							continue
						var sp := CANOPY
						var sc: float
						if rng.randf() < canopy_p:
							sc = rng.randf_range(0.72, 1.23)
						else:
							var kind := _kind(rng.randf())
							sp = SPECIES[kind]
							var ks: Vector2 = S_RANGE[kind]
							sc = rng.randf_range(ks.x, ks.y) * FAR_SCALE[kind]
						var a := rng.randf() * TAU
						var ca := sc * cos(a)
						var sa := sc * sin(a)
						var q := p - centre
						roots = roots.expand(Vector3(q.x, y, q.y))
						bufs[sp].append_array(PackedFloat32Array([ca, 0.0, sa, q.x, 0.0, sc, 0.0, y, -sa, 0.0, ca, q.y]))
			# A 20.5 m pine at maximum scale can fall in any direction.
			var bounds := roots.grow(25.0)
			for sp in bufs.size():
				if bufs[sp].is_empty():
					continue
				var part := Batch.new()
				part.species = sp
				part.centre = centre
				part.transforms = bufs[sp]
				part.bounds = bounds
				_parts.append(part)


## Upload a few chunks per frame while driving. A zero budget finishes the rest
## immediately if the timer runs out or the player skips straight to the ending.
func upload(budget_usec := 0) -> bool:
	var start := Time.get_ticks_usec()
	if _meshes.is_empty():
		_meshes = [AkademKit.mesh("far_pine"), AkademKit.mesh("far_spruce"),
				AkademKit.mesh("far_birch"), _canopy_mesh()]
	while _next < _parts.size():
		var part := _parts[_next]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _meshes[part.species]
		mm.custom_aabb = part.bounds
		mm.instance_count = part.transforms.size() / 12
		mm.buffer = part.transforms
		part.transforms = PackedFloat32Array()
		part.multimesh = mm
		_next += 1
		if budget_usec > 0 and Time.get_ticks_usec() - start >= budget_usec:
			break
	return _next == _parts.size()


func attach(parent: Node3D, trees: ShaderMaterial) -> void:
	upload()
	for part in _parts:
		var centre := part.centre
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "EndingForest_%s_%d_%d" % [SPECIES_NAMES[part.species], int(centre.x), int(centre.y)]
		mmi.multimesh = part.multimesh
		mmi.position = Vector3(centre.x, 0.0, centre.y)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.material_override = trees
		parent.add_child(mmi)
	_parts.clear()


## Base mesh of the canopy tree: dark cone and a snow tip.
func _canopy_mesh() -> ArrayMesh:
	var b := AkademKit.Builder.new()
	b.cyl(Vector3(0, -0.4, 0), 3.8, 0.0, 16.4, 5, Color.html("#36594C"))
	b.cyl(Vector3(0, 11.0, 0), 1.5, 0.0, 5.0, 5, Color.html("#CDDBE2"))
	return b.commit()


static func _kind(u: float) -> int:
	var acc := 0.0
	for k in SHARE.size():
		acc += SHARE[k]
		if u < acc:
			return k
	return SHARE.size() - 1
