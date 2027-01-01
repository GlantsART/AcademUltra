shader_type spatial;
render_mode cull_back;
// Architectural surfaces drawn in the local grid of each wing. UV2.x = SuncKit.Finish.

float hash_cell(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

// Fade joints finer than a pixel, particularly on the long view down the corridor.
float joint(vec2 p, vec2 px, vec2 half_width) {
	vec2 d = min(fract(p), 1.0 - fract(p));
	vec2 coverage = (1.0 - smoothstep(half_width - px, half_width + px, d))
		* min(vec2(1.0), 1.8 * half_width / px);
	return max(coverage.x, coverage.y);
}

void fragment() {
	int kind = int(UV2.x + 0.5);
	vec2 px = max(fwidth(UV) * 0.65, vec2(0.0001));
	vec3 c;
	ROUGHNESS = 0.86;
	if (kind < 2) {
		// Porcelain panels, staggered short courses only on the graphite ground floor.
		vec2 p = UV / vec2(1.0, 3.8);
		vec2 dx = px / vec2(1.0, 3.8);
		if (kind == 1) {
			p.y = 2.0 * p.y + step(0.5, hash_cell(vec2(floor(p.x), 9.0))) * 0.5;
			dx.y *= 2.0;
		}
		float value = hash_cell(floor(p));
		c = kind == 0 ? mix(vec3(0.705, 0.706, 0.683), vec3(0.866, 0.864, 0.844), value)
			: mix(vec3(0.028, 0.033, 0.037), vec3(0.051, 0.056, 0.062), value);
		c *= 1.0 - 0.68 * joint(p, dx, vec2(0.011, 0.0029));
	} else if (kind == 2 || kind == 3) {
		bool brick = kind == 3;
		vec2 size = brick ? vec2(0.34, 0.115) : vec2(0.48, 0.24);
		vec2 p = UV / size;
		p.x += 0.5 * mod(floor(p.y), 2.0);
		float value = hash_cell(floor(p));
		float j = joint(p, px / size, 0.004 / size);
		float fade = smoothstep(0.035, 0.19, max(px.x, px.y));
		value = mix(value, 0.5, fade);
		if (brick) {
			c = mix(vec3(0.081, 0.052, 0.046), vec3(0.46, 0.124, 0.044), value * value);
			c = mix(c, vec3(0.42, 0.367, 0.30), 0.67 * j);
		} else {
			// The paths to the doors and around the two wings have been cleared.
			// Leave a dusting of snow in the joints and in the quieter corners.
			vec3 stone = mix(vec3(0.36, 0.353, 0.346), vec3(0.55, 0.518, 0.465), value);
			float lane = min(abs(UV.y + 10.25) - 2.6, abs(UV.x - 14.45) - 2.2);
			lane = min(lane, abs(UV.x - 30.45) - 1.7 + max(-UV.y - 10.25, 0.0));
			float drift = smoothstep(-0.4, 3.3, lane + value * 1.2 + sin(UV.x * 1.8 + UV.y) * 0.35);
			c = mix(stone * (1.0 - 0.23 * j), vec3(0.855, 0.898, 0.955), drift * (0.79 + 0.21 * j));
			ROUGHNESS = 0.95;
		}
	} else if (kind == 4) {
		// Oak baffles below a dark suspended ceiling.
		float x = UV.x / 0.128;
		float board = smoothstep(0.30 - px.x * 8.0, 0.30 + px.x * 8.0, abs(fract(x) - 0.5));
		c = mix(vec3(0.012, 0.009, 0.008), vec3(0.30, 0.13, 0.045), board);
		c *= 0.86 + 0.22 * hash_cell(vec2(floor(x), 0.0));
	} else {
		float fleck = hash_cell(floor(UV * 47.0));
		c = vec3(0.49, 0.446, 0.405) * mix(0.76 + 0.48 * fleck, 1.0, smoothstep(0.006, 0.027, length(px)));
		c *= 1.0 - 0.11 * joint(UV / 1.2, px / 1.2, vec2(0.002));
		ROUGHNESS = 0.40;
	}
	ALBEDO = c;
}
