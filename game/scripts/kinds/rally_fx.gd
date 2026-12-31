extends RefCounted
## Visuals of the elder: the rings from her megaphone and the marks over the grannies she has rallied.

const RING_LIFE := 0.6          # s
const DASHES := 7
const MARK := "RallyMark"       # node under a rallied granny

static var rings_sent := 0      # for tests
static var _ring_mesh_cache: ArrayMesh
static var _dash_mesh_cache: ArrayMesh
static var _dash_mat: StandardMaterial3D


class Ring extends MeshInstance3D:
	var dir := Vector3.FORWARD
	var age := 0.0
	var life := 0.6

	func _process(delta: float) -> void:
		age += delta
		var k := age / life
		if k >= 1.0:
			queue_free()
			return
		global_position += dir * delta * 2.0
		scale = Vector3.ONE * lerpf(0.3, 1.0, k)
		var m := material_override as StandardMaterial3D
		var c := m.albedo_color
		c.a = 1.0 - k
		m.albedo_color = c


## A ring from the megaphone bell, flying along dir and fading.
static func ring(at: Vector3, dir: Vector3) -> void:
	var root: Node3D = Effects.root
	if not is_instance_valid(root):
		return
	var r := Ring.new()
	r.mesh = _ring_mesh()
	r.material_override = _ring_material()
	r.dir = dir
	r.life = RING_LIFE
	Models.mark_moving(r)
	root.add_child(r)
	r.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.9 else Vector3.FORWARD), at)
	rings_sent += 1


## The mark over a rallied granny's head. One node per granny, reused; hidden when the rally ends.
static func show_mark(o: Granny, on: bool) -> void:
	var m := o.get_node_or_null(MARK) as MeshInstance3D
	if m == null:
		if not on:
			return
		m = MeshInstance3D.new()
		m.name = MARK
		m.mesh = _dash_mesh()
		m.material_override = _dash_material()
		Models.mark_moving(m)
		o.add_child(m)
	m.visible = on


## Each tick while rallied: keep the mark on the head and let it tremble a little.
static func beat(o: Granny, t: float) -> void:
	var m := o.get_node_or_null(MARK) as Node3D
	if m == null:
		return
	m.visible = o.parts.has("Head")
	if not m.visible:
		return
	var h: Node3D = o.parts["Head"]
	var b: AABB = o.boxes.get("Head", AABB())
	m.global_position = h.to_global(b.get_center())
	m.scale = Vector3.ONE * (1.0 + 0.1 * sin(t * 40.0 + float(o.get_instance_id() % 17)))


## Both looks are drawn once while the level loads.
static func warm(root: Node3D) -> void:
	for look: Array in [[_ring_mesh(), _ring_material()], [_dash_mesh(), _dash_material()]]:
		var mi := MeshInstance3D.new()
		mi.mesh = look[0]
		mi.material_override = look[1]
		root.add_child(mi)


static func _ring_mesh() -> ArrayMesh:
	if _ring_mesh_cache == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 28
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var o0 := Vector3(cos(a0), sin(a0), 0.0)
			var o1 := Vector3(cos(a1), sin(a1), 0.0)
			st.add_vertex(o0 * 0.8)
			st.add_vertex(o0)
			st.add_vertex(o1)
			st.add_vertex(o0 * 0.8)
			st.add_vertex(o1)
			st.add_vertex(o1 * 0.8)
		_ring_mesh_cache = st.commit()
	return _ring_mesh_cache


static func _ring_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.0, 0.85, 0.4, 0.9)
	return m


# Short radial dashes round the head, away from its centre so the aim stays clear.
static func _dash_mesh() -> ArrayMesh:
	if _dash_mesh_cache == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in DASHES:
			var a := TAU * i / DASHES + 0.3
			var d := Vector2(cos(a), sin(a))
			var n := Vector2(-d.y, d.x) * 0.04
			var p0 := d * 0.32
			var p1 := d * 0.55
			for v: Vector2 in [p0 - n, p0 + n, p1 + n, p0 - n, p1 + n, p1 - n]:
				st.add_vertex(Vector3(v.x, v.y, 0.0))
		_dash_mesh_cache = st.commit()
	return _dash_mesh_cache


static func _dash_material() -> StandardMaterial3D:
	if _dash_mat == null:
		_dash_mat = StandardMaterial3D.new()
		_dash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_dash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dash_mat.albedo_color = Color("ffb000")
	return _dash_mat
