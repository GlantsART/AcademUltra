shader_type spatial;
render_mode world_vertex_coords, specular_disabled;

uniform vec3 center;
uniform float radius;
uniform float wave;

vec3 bend(vec3 v, vec2 dir, float s, float c) {
	float x = dot(v.xz, dir);
	v.xz += dir * (v.y * s + x * (c - 1.0));
	v.y = v.y * c - x * s;
	return v;
}

// MODEL_MATRIX includes the individual tree transform. Rotate each crown away
// from the blast about its own roots, even when the trees share a MultiMesh.
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 offset = (root.xz - center.xz) / radius;
	float d = length(offset);
	float lag = wave - d;
	if (lag > 0.0 && d < 2.3) {
		vec2 dir = offset / max(0.001, d);
		float seed = fract(dot(fract(root.xz * vec2(0.173, 0.257)), vec2(53.1, 27.9)));
		float damage = 1.0 - smoothstep(1.10, 1.54, d + 0.43 * (seed - 0.5));
		float fall = smoothstep(0.0, 0.19 + seed * 0.17, lag);
		float gust = (1.0 - smoothstep(1.45, 2.3, d)) * (1.0 - smoothstep(0.22, 0.7, lag));
		float angle = fall * mix(0.32 * gust, 1.58, damage);
		float s = sin(angle);
		float c = cos(angle);
		VERTEX = root + bend(VERTEX - root, dir, s, c);
		VERTEX.y -= fall * damage * 0.9;
		NORMAL = bend(NORMAL, dir, s, c);
		COLOR.rgb *= 1.0 - 0.62 * damage * fall;
	}
}

void fragment() {
	// Match the sRGB vertex colours on the district's existing low-detail trees.
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4));
	ROUGHNESS = 0.85;
}
