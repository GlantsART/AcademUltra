shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;
// UV2.x: variation per window, or negative for clear lobby glass. UV2.y: roller blind drop.
// Looking out of a classroom, the winter street is visible through the same opening.
void fragment() {
	float seed = UV2.x;
	float grazing = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	if (seed < 0.0) {
		ALBEDO = vec3(0.18, 0.31, 0.38) + grazing * 0.32;
		ALPHA = 0.19 + 0.36 * grazing;
	} else {
		// Simplified winter reflection: bright snow below the dark tree line,
		// blue sky above. The horizon stays level across the two wings.
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float elevation = ray.y + 0.10 * (UV.y - 0.5);
		float sky = smoothstep(-0.04, 0.37, elevation);
		float snow = 1.0 - smoothstep(-0.52, -0.07, elevation);
		vec3 reflection = mix(vec3(0.040, 0.051, 0.061), vec3(0.235, 0.325, 0.425), sky);
		reflection += vec3(0.125, 0.155, 0.19) * snow;
		reflection *= 0.72 + seed * 0.49;
		reflection += vec3(0.081, 0.106, 0.13) * grazing;
		bool down = UV.y > 1.0 - UV2.y;
		if (FRONT_FACING) {
			ALBEDO = down ? mix(reflection, vec3(0.155, 0.235, 0.18), 0.62) : reflection;
			ALBEDO *= 1.0 - 0.32 * smoothstep(0.92, 1.0, UV.y);
			ALPHA = down ? 0.98 : mix(0.84 + 0.12 * grazing, 1.0, smoothstep(24.0, 62.0, length(VERTEX)));
		} else {
			ALBEDO = down ? vec3(0.53, 0.63, 0.59) : vec3(0.30, 0.46, 0.58);
			ALPHA = down ? 0.82 : 0.08 + 0.18 * grazing;
		}
	}
}
