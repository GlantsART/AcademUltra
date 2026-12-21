extends RefCounted
const Landscape := preload("res://scripts/ending_landscape.gd")
const Roads := preload("res://scripts/ending_roads.gd")

const FAR_MESH := ["far_pine", "far_spruce", "far_birch"]
const SPECIES_NAMES := ["pine", "spruce", "birch"]
const SPECIES := [0, 0, 1, 2]  # map kinds pine_tall, pine_mid, spruce, birch
const FAR_SCALE := [0.9844, 0.5870, 0.9917, 0.9901]  # glb height / far mesh height: 20.18/20.5, 12.03/20.5, 9.52/9.6, 10.00/10.1
const SHARE := [0.488, 0.182, 0.083, 0.247]  # kind shares of the map's trees (akadem_proto.json)
const S_RANGE := [Vector2(0.8, 1.15), Vector2(0.8, 1.2), Vector2(0.75, 1.3), Vector2(0.8, 1.3)]  # map scale s, min..max
const RADIUS := 2700.0
const CELL := 14.0
const CHUNK_CELLS := 28
const EDGE_DENS := 0.02  # trees per m² at the rect edge, ±10% noise
const FAR_DENS := 0.009  # natural sparse forest, times forest_at²
const BAND_START := Vector2(130.0, 250.0)  # band fades out from here, noise-driven
const BLEND_END := 350.0
const SEED := 20261221

var _parts: Array = []  # [species, chunk centre, PackedFloat32Array with 12 floats per tree]


## Worker-thread safe: CPU data only. Call attach() on the main thread afterwards.
func plant(land: Landscape, ground_rect: Rect2, roads: Roads) -> void:
	_parts.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var n_edge := _noise(1.0 / 220.0, SEED)
	var n_start := _noise(1.0 / 300.0, SEED + 1)
	var span := CELL * CHUNK_CELLS
	var k_max := ceili(RADIUS / span)
	for cy in range(-k_max, k_max):
		for cx in range(-k_max, k_max):
			var centre := Vector2((cx + 0.5) * span, (cy + 0.5) * span)
			if centre.length() > RADIUS + span or ground_rect.encloses(Rect2(cx * span, cy * span, span, span)):
				continue
			var bufs := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			for j in range(cy * CHUNK_CELLS, (cy + 1) * CHUNK_CELLS):
				for i in range(cx * CHUNK_CELLS, (cx + 1) * CHUNK_CELLS):
					var o := Vector2(i, j) * CELL
					var c := o + Vector2.ONE * (CELL * 0.5)
					var dc := c.length()
					if dc > RADIUS or ground_rect.has_point(c):
						continue
					var r := _rect_dist(ground_rect, c)
					var dens: float
					if r >= BLEND_END:
						dens = _outer(land, c, dc)
					else:
						dens = EDGE_DENS * (1.0 + 0.1 * n_edge.get_noise_2d(c.x, c.y))
						var start := lerpf(BAND_START.x, BAND_START.y, 0.5 + 0.5 * n_start.get_noise_2d(c.x, c.y))
						var w := smoothstep(start, BLEND_END, r)
						if w > 0.0:
							dens = lerpf(dens, _outer(land, c, dc), w)
					var e := dens * CELL * CELL
					var n := int(e) + (1 if rng.randf() < e - floorf(e) else 0)
					for _k in n:
						var p := o + Vector2(rng.randf(), rng.randf()) * CELL
						if ground_rect.has_point(p) or p.length() > RADIUS or not roads.is_clear(p):
							continue
						var y: float = land.height_at(p)
						var kind := _kind(rng.randf())
						var ks: Vector2 = S_RANGE[kind]
						var sc: float = rng.randf_range(ks.x, ks.y) * FAR_SCALE[kind]
						var a := rng.randf() * TAU
						var ca := sc * cos(a)
						var sa := sc * sin(a)
						var q := p - centre
						var sp: int = SPECIES[kind]
						var b: PackedFloat32Array = bufs[sp]
						bufs[sp] = PackedFloat32Array()  # b is now the only reference, so append does not copy
						b.append_array(PackedFloat32Array([ca, 0.0, sa, q.x, 0.0, sc, 0.0, y, -sa, 0.0, ca, q.y]))
						bufs[sp] = b
			for sp in 3:
				if not bufs[sp].is_empty():
					_parts.append([sp, centre, bufs[sp]])


## Main thread only: builds the MultiMeshes from the buffers of plant(). One-shot: the buffers are released.
func attach(parent: Node3D, trees: ShaderMaterial) -> void:
	for part: Array in _parts:
		var sp: int = part[0]
		var centre: Vector2 = part[1]
		var buf: PackedFloat32Array = part[2]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = AkademKit.mesh(FAR_MESH[sp])
		mm.instance_count = buf.size() / 12
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "EndingForest_%s_%d_%d" % [SPECIES_NAMES[sp], int(centre.x), int(centre.y)]
		mmi.multimesh = mm
		mmi.position = Vector3(centre.x, 0.0, centre.y)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.material_override = trees
		parent.add_child(mmi)
	_parts.clear()


## Forest density beyond the band: forest_at squared, fading out towards RADIUS.
static func _outer(land: Landscape, c: Vector2, dc: float) -> float:
	var f: float = land.forest_at(c)
	return FAR_DENS * f * f * (1.0 - smoothstep(2150.0, RADIUS, dc))


static func _noise(freq: float, seed_value: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_VALUE
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.frequency = freq
	n.seed = seed_value
	return n


static func _kind(u: float) -> int:
	var acc := 0.0
	for k in SHARE.size():
		acc += SHARE[k]
		if u < acc:
			return k
	return SHARE.size() - 1


## Distance from p to the rectangle in the x/z plane; 0 inside it.
static func _rect_dist(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
	return Vector2(dx, dz).length()
