shader_type spatial;
// Additive muzzle flash drawn on top of the world (same depth trick as the viewmodel).
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform float intensity = 3.0;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.95);
}

void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x);
	float star = 0.55 + 0.45 * pow(abs(cos(ang * 3.0)), 6.0);
	float a = clamp(1.0 - r / star, 0.0, 1.0);
	ALBEDO = color.rgb * intensity * a * a;
}
