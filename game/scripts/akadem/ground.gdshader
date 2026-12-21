shader_type spatial;
// The district's ground: the map texture (or a flat colour for the plane beyond it). A rectangle of it can be
// left out (AkademWorld.cut_ground): the stairwell down to the Co.Mein bar's cellar.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool use_tex = true;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.95;
uniform vec2 hole_o = vec2(0.0);        // the rectangle's frame: origin and its x axis, in world xz
uniform vec2 hole_t = vec2(1.0, 0.0);
uniform vec4 hole_r = vec4(0.0);        // x0, z0, x1, z1 in that frame (all 0: no hole)

varying vec2 wxz;

void vertex() {
	wxz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 d = wxz - hole_o;
	vec2 l = vec2(dot(d, hole_t), dot(d, vec2(-hole_t.y, hole_t.x)));
	if (l.x > hole_r.x && l.x < hole_r.z && l.y > hole_r.y && l.y < hole_r.w) {
		discard;
	}
	ALBEDO = use_tex ? texture(albedo_tex, UV).rgb : albedo.rgb;
	ROUGHNESS = roughness;
}
