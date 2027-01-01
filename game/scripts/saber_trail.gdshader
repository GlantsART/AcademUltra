shader_type spatial;
// The light left behind the light sword's blade in a swing (first person, just behind the sword itself).
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled, depth_draw_never;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.90);
}

void fragment() {
	ALBEDO = vec3(0.10, 0.42, 1.0) * 1.9;
	ALPHA = COLOR.a * COLOR.a * 0.5;
}
