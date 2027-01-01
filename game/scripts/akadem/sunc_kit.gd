extends RefCounted
## Пирогова, 4. Metres in the long wing's frame: +X into the square, +Z south.
## The northern wing has its own grid, skewed by 7° (see the two edges of OSM w1023545310).

const HALF := 10.6
const END := 49.22
const STEP := END / 3.0         # the fifth floor ends here
const JOIN := 2.62             # the skewed seam goes from (-HALF, JOIN) to (HALF, 0)
const NORTH_W := 39.27
const NORTH_D := 20.68
const NORTH := Transform3D(Vector3(0.992419, 0, -0.1229), Vector3.UP,
	Vector3(0.1229, 0, 0.992419), Vector3(-13.878, 0, -17.814))
const GROUND := 0.10
const RISE := 3.8
const CEIL := RISE - 0.26
const DOOR_Z := END * 10.0 / 48.0
const DOOR_W := 3.6
const DOOR_H := 2.63
const SNOW := Color("f3f7fc")
const FRAME := Color("252b31")
const WHITE := Color("edece6")
const STEEL := Color("58636b")
const BLUE := Color("579eda")
const WOOD := Color("be8859")

# sunc_finish.gdshader: UV in metres (horizontal units on the facade are one panel).
enum Finish { STONE, PLINTH, PAVING, BRICK, SLATS, TERRAZZO }

## A batch of rectangular faces with UVs. The local origin is the lower left, +Z faces the viewer.
class Sheets:
	var st := SurfaceTool.new()

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func rect(xf: Transform3D, size: Vector2, data: Vector2, uv: Rect2) -> void:
		st.set_normal(xf.basis.z)
		st.set_uv2(data)
		for p: Vector2 in [Vector2.ZERO, Vector2.DOWN, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.RIGHT]:
			st.set_uv(uv.position + p * uv.size)
			st.add_vertex(xf * Vector3(p.x * size.x, p.y * size.y, 0))

	func commit(shader: Shader) -> ArrayMesh:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		st.index()
		var mesh := st.commit()
		mesh.surface_set_material(0, mat)
		return mesh


var root: Node3D
var shell := AkademKit.Builder.new()
var detail := AkademKit.Builder.new()
var inside := AkademKit.Builder.new()
var glow := AkademKit.Builder.new()
var luminous := AkademKit.material().duplicate() as StandardMaterial3D
var surfaces := Sheets.new()
var windows := Sheets.new()
var structure := StaticBody3D.new()
var fixtures := StaticBody3D.new()
var _shapes := {}  # Same desk, same shape on every floor.


func _init(parent: Node3D) -> void:
	root = parent
	luminous.emission_enabled = true
	luminous.emission = Color("fff3db")
	luminous.emission_energy_multiplier = 2.4
	structure.name = "WallsAndFloors"
	structure.collision_layer = Game.LAYER_WORLD | Game.LAYER_NAV
	fixtures.name = "RoofAndFixtures"
	fixtures.collision_layer = Game.LAYER_WORLD
	for body: StaticBody3D in [structure, fixtures]:
		body.collision_mask = 0


static func at(p: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), p)


func finish() -> void:
	# Assemble the compound colliders before registering them with physics.
	root.add_child(structure)
	root.add_child(fixtures)
	instance("Shell", shell.commit())
	instance("Finishes", surfaces.commit(preload("res://scripts/akadem/sunc_finish.gdshader")))
	instance("Glazing", windows.commit(preload("res://scripts/akadem/sunc_glass.gdshader")), Transform3D.IDENTITY, 0, false)
	instance("Square", detail.commit(), Transform3D.IDENTITY, 230)
	instance("Interior", inside.commit(), Transform3D.IDENTITY, 105)
	var lights := instance("LightStrips", glow.commit(), Transform3D.IDENTITY, 115, false)
	lights.material_override = luminous


func instance(title: String, mesh: Mesh, xf := Transform3D.IDENTITY, distance := 0.0, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = mesh
	mi.transform = xf
	mi.visibility_range_end = distance
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


func shape(p: Vector3, size: Vector3, xf := Transform3D.IDENTITY, nav := true) -> void:
	if not _shapes.has(size):
		var box := BoxShape3D.new()
		box.size = size
		_shapes[size] = box
	var cs := CollisionShape3D.new()
	cs.shape = _shapes[size]
	cs.transform = xf.translated_local(p)
	(structure if nav else fixtures).add_child(cs)


func solid(b: AkademKit.Builder, p: Vector3, size: Vector3, color: Color, xf := Transform3D.IDENTITY, nav := true) -> void:
	b.box(p, size, color, xf, false)
	shape(p, size, xf, nav)


## Top of an inclined box, endpoints in the XY plane, width along Z.
func slope(a: Vector3, b: Vector3, width: float, thickness: float, visible := true) -> void:
	var along := (b - a).normalized()
	var up := Vector3.UP.slide(along).normalized()
	var frame := Transform3D(Basis(along, up, along.cross(up)), (a + b) * 0.5 - up * thickness * 0.5)
	var size := Vector3(a.distance_to(b), thickness, width)
	shape(Vector3.ZERO, size, frame)
	if visible:
		# Leave the full tread above the soffit even at the back edge of each step.
		inside.box(Vector3.DOWN * 0.10, size, WHITE, frame, false)


func sheet(xf: Transform3D, w: float, h: float, kind: Finish, offset := Vector2.ZERO, scale := Vector2.ONE) -> void:
	var size := Vector2(w, h)
	surfaces.rect(xf, size, Vector2(kind, 0), Rect2(offset, size * scale))


func pane(xf: Transform3D, w: float, h: float, seed := 0.0, blind := 0.0) -> void:
	windows.rect(xf, Vector2(w, h), Vector2(seed, blind), Rect2(0, 0, 1, 1))


func label(xf: Transform3D, text: String, w: float, h: float, color: Color, distance := 22.0) -> Label3D:
	var world := root.get_parent() as AkademWorld
	var l := world._sign_label(text, h, w, color, text.count("\n") + 1, 0.002)
	l.transform = xf
	l.visibility_range_end = distance
	root.add_child(l)
	return l


func light(p: Vector3, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = p
	lamp.omni_range = reach
	lamp.light_color = Color("fff0d8")
	lamp.light_energy = energy
	lamp.light_specular = 0.16
	lamp.light_volumetric_fog_energy = 0.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 13.0
	lamp.distance_fade_length = 9.0
	root.add_child(lamp)
