shader_type spatial;
// First person, like viewmodel.gdshader, but coloured by the mesh's vertex colours (sRGB): the scooter's
// handlebar with Anton's left hand on it. Depth is squeezed towards the near plane: never hidden by walls.
render_mode cull_back, depth_draw_opaque, shadows_disabled;

#include "viewmodel_light.gdshaderinc"

uniform float roughness = 0.75;
uniform float glow = 0.0;           // self-light, for things held up in a dim room (the cider glass)

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.92);
}

void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	ROUGHNESS = roughness;
	EMISSION = ALBEDO * glow;
}
