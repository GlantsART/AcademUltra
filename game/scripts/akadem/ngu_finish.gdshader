shader_type spatial;
render_mode cull_back;

// Opaque glazing. UV counts panes; UV2 = (finish from ngu_fronts.gd, variation).
// Bars and per-pane tones are integrated over the pixel's footprint `size` (in panes), so they
// melt into their average instead of crawling.
varying flat vec2 finish;   // interpolated, the rounding noise of the seed shows up in the hash

void vertex() {
	finish = UV2;
}

// Lines of half width `radius` on every whole number. The box slides to whole periods as the lines
// come close to the pixel grid: that is their exact mean, without moire.
float bars(float v, float radius, float size) {
	size = size < 1.0 ? mix(size, 1.0, smoothstep(0.45, 0.85, size)) : ceil(size - 0.001);
	vec2 t = v + 0.5 + vec2(-0.5, 0.5) * size;
	vec2 k = floor(t);
	t = clamp(t - k - 0.5 + radius, 0.0, 2.0 * radius);
	return clamp(((k.y - k.x) * 2.0 * radius + t.y - t.x) / size, 0.0, 1.0);
}

float either(float a, float b) {
	return a + b - a * b;
}

float hash(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

// The four cells a footprint of up to one cell can touch, and their shares
void cells(vec2 at, vec2 size, vec2 seed, out vec4 value, out vec4 weight) {
	vec2 lo = floor(at - size * 0.5);
	vec2 hi = floor(at + size * 0.5);
	vec2 t = clamp((at + size * 0.5 - hi) / size, 0.0, 1.0) * step(lo + 0.5, hi);
	value = vec4(hash(lo + seed), 0.0, 0.0, 0.0);
	if (t.x > 0.0) value.y = hash(vec2(hi.x, lo.y) + seed);
	if (t.y > 0.0) value.z = hash(vec2(lo.x, hi.y) + seed);
	if (t.x * t.y > 0.0) value.w = hash(hi + seed);
	weight = vec4((1.0 - t.x) * (1.0 - t.y), t.x * (1.0 - t.y), (1.0 - t.x) * t.y, t.x * t.y);
}

vec3 stained(float variation) {
	if (variation < 0.38) return vec3(0.07, 0.25, 0.19);
	if (variation > 0.73) return vec3(0.68, 0.45, 0.11);
	return mix(vec3(0.04, 0.22, 0.31), vec3(0.41, 0.13, 0.045), variation);
}

void fragment() {
	int kind = int(finish.x + 0.5);
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 size = sqrt(dx * dx + dy * dy) * 1.2 + 0.0002;
	float key = finish.y;
	ROUGHNESS = 0.86;
	if (kind == 8) {
		// Lattice of an air-conditioning unit: herringbone slats on a dark body. Own branch, the others are unchanged.
		vec2 at = UV * vec2(8.0, 6.0);
		float zig = abs(fract(at.x * 0.5) - 0.5) * 2.0; // every column turns the slats
		float slat = 1.0 - smoothstep(0.0, 0.2, abs(fract(at.y + zig * 0.5) - 0.5));
		color *= mix(0.5, 1.15, slat);
		ROUGHNESS = 0.6;
	} else if (kind == 9) {
		// Roller shutter: horizontal slats 5 cm apart and no vertical joints. UV is in metres here.
		float slat = bars(UV.y * 20.0, 0.3, size.y * 20.0);
		color *= 1.0 - 0.22 * slat;
		ROUGHNESS = 0.7;
	} else if (kind == 10) {
		// Ribbed insert in the wall colour: horizontal grooves 10 cm apart, darker in each groove.
		float rib = bars(UV.y * 10.0, 0.3, size.y * 10.0);
		color *= 1.0 - 0.22 * rib;
		ROUGHNESS = 0.8;
	} else if (kind == 1 || kind == 5) {
		vec2 scale = kind == 5 ? vec2(10.0, 4.0) : vec2(1.5, 2.6);
		size *= scale;
		// seams under a pixel wide are drawn up to twice as bold, or the tiles vanish across the street
		float seam = either(bars(UV.x * scale.x, 0.013 + min(size.x * 0.09, 0.013), size.x),
			bars(UV.y * scale.y, 0.017 + min(size.y * 0.09, 0.017), size.y));
		color *= 1.0 - seam * (kind == 5 ? 0.76 : 0.31);
		if (kind == 5) color *= 0.69;
	} else if (kind > 1) {
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float grazing = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 3.0);
		bool window = kind == 2 || kind == 3;     // one window per panel; the others count panes
		vec4 panes = vec4(0.0);
		vec4 part = vec4(1.0, 0.0, 0.0, 0.0);
		float lost = 0.0;                         // no single pane left under the pixel: use the mean
		if (window) {
			panes.x = hash(vec2(key * 53.0));
		} else {
			cells(UV, size, vec2(key * 53.0), panes, part);
			lost = smoothstep(0.6, 1.0, max(size.x, size.y));
		}
		float variation = mix(dot(panes, part), 0.5, lost);
		float sky = smoothstep(-0.015, 0.46, ray.y + 0.035 * variation);
		float snow = 1.0 - smoothstep(-0.53, -0.11, ray.y);
		vec3 glass = mix(vec3(0.025, 0.038, 0.05), vec3(0.19, 0.29, 0.43), sky);
		glass += vec3(0.13, 0.16, 0.18) * snow;
		glass *= 0.75 + 0.41 * variation;
		glass += grazing * vec3(0.105, 0.125, 0.15);
		vec2 frame = vec2(bars(UV.x, 0.025, size.x), bars(UV.y, 0.023, size.y));
		vec3 frame_color = vec3(0.021, 0.024, 0.032);
		if (window) {
			bool old = kind == 2;
			if (old) frame_color = vec3(0.76, 0.73, 0.66);
			frame.x += bars(UV.x - (old ? 0.34 : 0.5), 0.018, size.x);
			frame.y += bars(UV.y - 0.74, 0.018, size.y);
			glass = mix(glass, color * 0.52, key < 0.22 ? 0.65 : 0.12);
			glass *= 1.0 - 0.49 * mix(smoothstep(0.79, 1.0, UV.y), 0.105, smoothstep(0.1, 0.4, size.y));
		} else if (kind == 4) {
			// jagged tree line in the reflection, its steps as wide as a pixel at least
			vec4 trees;
			vec4 share;
			vec2 at = ray.xz * 35.0;
			vec2 span = fwidth(at) * 1.2 + 0.05;
			cells(at, min(span, 1.0), vec2(0.0), trees, share);
			float tree = mix(dot(trees, share), 0.5, smoothstep(0.6, 1.0, max(span.x, span.y))) * 0.13;
			float horizon = smoothstep(0.1 + tree, 0.19 + tree, ray.y);
			glass *= 0.42 + 0.44 * horizon;
			frame.y += bars(UV.y - 0.17, 0.012, size.y);
			glass *= 1.0 + 0.41 * mix(dot(step(0.95, panes), part), 0.05, lost);
		} else if (kind == 6) {
			glass = mix(stained(panes.x) * part.x + stained(panes.y) * part.y + stained(panes.z) * part.z
				+ stained(panes.w) * part.w, vec3(0.296, 0.276, 0.158), lost);
		} else {
			glass = color * (0.21 + sky * 0.4 + variation * 0.29) + grazing * 0.12;
			frame_color = vec3(0.07, 0.064, 0.036);
		}
		float solid = either(frame.x, frame.y);
		color = mix(glass, frame_color, solid);
		ROUGHNESS = 0.33 + solid * 0.48;
		EMISSION = glass * 0.21 * (1.0 - solid);
	}
	ALBEDO = color;
}
