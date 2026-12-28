extends RefCounted
## Repaints the "Ярче!" store after it is placed, to match the shop on Терешковой 19А (2GIS photo):
## graphite fascia, green sign letters with four green lines beside them, grey siding on the walls.
## Only materials change, plus one visual child without collision. Bounds, door and collision stay as they are.
## Material names are the Blender names from blender/scripts/bld_yarche.py (glb keeps them).

const GRAPHITE := "#343B3D"
const SIGN_GREEN := "#4CC22E"
const SIDING := "#8E99A3"

# Sign letters span x ±3.98 m, y 2.97…4.37 (glb). The lines start beside them and stop short of the corners.
const LETTERS_HALF := 3.98
const LINE_GAP := 0.3
const LINE_END := 10.6
const LINE_Y := [3.02, 3.46, 3.90, 4.34]   # centres, m
const LINE_THICK := 0.07

const FASCIA := {
	"Yarche_Sunflower": GRAPHITE,
	"Yarche_GroceryGreen": GRAPHITE,
	"Yarche_AppleGreen": GRAPHITE,
	"Yarche_CherryType": SIGN_GREEN,
}
const SHELL := {
	"Yarche_Sunflower": GRAPHITE,
	"Yarche_GroceryGreen": GRAPHITE,  # the plinth under the shop glazing is not green in the photo
}

const SIDING_SHADER := """
shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.557, 0.600, 0.639, 1.0);
uniform vec4 seam_color : source_color = vec4(0.4, 0.44, 0.47, 1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.8;
uniform float course = 0.2;
uniform float fade_start = 25.0;
uniform float fade_end = 70.0;

varying float wall_y;

void vertex() {
	wall_y = VERTEX.y;
}

void fragment() {
	float h = wall_y / course;
	float dist = min(fract(h), 1.0 - fract(h));
	float px = dist / max(fwidth(h), 0.0001);
	float seam = 1.0 - smoothstep(0.5, 1.5, px);
	float fade = 1.0 - smoothstep(fade_start, fade_end, length(VERTEX));
	ALBEDO = mix(base_color.rgb, seam_color.rgb, seam * fade);
	ROUGHNESS = roughness_value;
}
"""

static var _siding_shader: Shader


## Call after _finish_yarche: the door and the local bounds are already set by then.
static func apply(store: Node3D) -> void:
	var fascia := Models.find(store, "GroceryFascia") as MeshInstance3D
	var shell := Models.find(store, "ShopShell") as MeshInstance3D
	if fascia == null or shell == null:
		return   # fallback stand-in: its front is not the glb front
	_repaint(fascia, FASCIA)
	_repaint(shell, SHELL)
	store.add_child(_inlay())


static func _repaint(mi: MeshInstance3D, colours: Dictionary) -> void:
	for i in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if src == null:
			continue
		var key := String(src.resource_name)
		if key == "Yarche_IvoryEnamel":   # only the shop walls use it
			mi.set_surface_override_material(i, _siding())
		elif colours.has(key):
			var m := src.duplicate() as StandardMaterial3D
			m.albedo_color = Color.html(colours[key])
			mi.set_surface_override_material(i, m)


static func _siding() -> ShaderMaterial:
	if _siding_shader == null:
		_siding_shader = Shader.new()
		_siding_shader.code = SIDING_SHADER
	var m := ShaderMaterial.new()
	m.shader = _siding_shader
	m.set_shader_parameter("base_color", Color.html(SIDING))
	m.set_shader_parameter("seam_color", Color.html(SIDING).darkened(0.25))
	return m


## Graphite cover over the red-backing border around the frieze, then the green lines at the sign's sides.
## Store-local axes: x across, y up, front is -Z (the glb's Blender +Y).
static func _inlay() -> MeshInstance3D:
	var b := AkademKit.Builder.new()
	var graphite := AkademKit.c(GRAPHITE)
	var green := AkademKit.c(SIGN_GREEN)
	b.box(Vector3(0, 3.64, -8.33), Vector3(22.06, 1.80, 0.05), graphite, Transform3D.IDENTITY, false)
	var x0 := LETTERS_HALF + LINE_GAP
	var mid := (x0 + LINE_END) * 0.5
	var span := LINE_END - x0
	for s: float in [-1.0, 1.0]:
		for y: float in LINE_Y:
			b.box(Vector3(s * mid, y, -8.39), Vector3(span, LINE_THICK, 0.02), green, Transform3D.IDENTITY, false)
	var mi := MeshInstance3D.new()
	mi.name = "FasciaInlay"
	mi.mesh = b.commit()
	return mi
