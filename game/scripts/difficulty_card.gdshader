shader_type canvas_item;
// The body of one difficulty button (difficulty_card.gd). "p" is in pixels from the button's top left corner;
// the quad is larger than the button by "pad" on every side for the icicles, the spikes, the smoke and the blood.

uniform int style = 0;          // the level: 0 knitted, 1 ice stroke, 2 claws in the dark, 3 blood
uniform vec2 size = vec2(800.0, 150.0);
uniform float pad = 70.0;
uniform float heat = 0.0;       // 0..1: pointed at (the ice stroke freezes, the others get a white frost)
// the colours of menu_palette.gd, set by difficulty_card.gd
uniform vec4 ice = vec4(0.361, 0.769, 0.961, 1.0);
uniform vec4 deep = vec4(0.110, 0.373, 0.620, 1.0);
uniform vec4 frost = vec4(0.788, 0.925, 1.0, 1.0);
uniform vec4 snow = vec4(0.949, 0.980, 1.0, 1.0);

// Integer hash of a cell: exact at any distance from the origin. The float fract(sin(...)) hash lost its precision
// and left seams and blocks on the big shapes.
uint hash_cell(ivec2 c) {
	uvec2 q = uvec2(c);
	uint h = q.x * uint(1664525) + q.y * uint(1013904223);
	h = (h ^ (h >> uint(16))) * uint(2146121005);
	h = (h ^ (h >> uint(15))) * uint(2147000001);
	return h ^ (h >> uint(16));
}

float hash(vec2 p) {
	return float(hash_cell(ivec2(floor(p)))) / 4294967295.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.53 + noise(p * 2.1 + 7.3) * 0.27 + noise(p * 4.3 + 1.7) * 0.2;
}

// Distance to the button's rectangle, negative inside.
float box(vec2 p, float radius) {
	vec2 q = abs(p - size * 0.5) - size * 0.5 + radius;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

// Granny's own knitting: soft, warm, harmless.
vec4 knitted(vec2 p) {
	p.y += sin(p.x * 0.012 + TIME * 1.6) * (2.0 + 4.0 * heat);
	float d = box(p, 46.0) + sin((p.x + p.y) * 0.42) * 1.6;
	float column = mod(p.x, 20.0) - 10.0;
	float stitch = fract((p.y + abs(column) * 1.05) / 14.0);
	float wool = 0.74 + 0.26 * sin(stitch * PI) - 0.2 * smoothstep(7.5, 10.0, abs(column)) - 0.12 * smoothstep(2.0, 0.0, abs(column));
	float band = mod(floor((p.y + abs(column) * 1.05) / 14.0), 6.0);
	vec3 color = mix(vec3(0.46, 0.83, 0.77), vec3(0.98, 0.67, 0.76), step(3.5, band));
	color = mix(color, vec3(1.0, 0.95, 0.84), step(2.5, band) * step(band, 3.5));
	color *= wool * (0.8 + 0.25 * heat);
	vec2 q = abs(p - size * 0.5) - size * 0.5;
	float run = q.y > q.x ? p.x : p.y;
	float seam = smoothstep(2.8, 1.6, abs(box(p, 46.0) + 15.0)) * step(0.4, fract(run / 28.0));
	color = mix(color, vec3(1.0), seam * 0.9);
	return vec4(color, smoothstep(1.0, -1.0, d));
}

// Cells of a voronoi: x the distance to the nearest point, y to the second nearest, z the cell's own light.
vec3 voronoi(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float light = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 site = o + vec2(hash(cell + o), hash(cell + o + vec2(17.0, 5.0)));
			float d = length(site - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				light = hash(cell + o + vec2(3.0, 9.0));
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(d1, d2, light);
}

// The edge of the torn stroke at x: its top and bottom wander a little.
float edge_at(float x) {
	return noise(vec2(x * 0.045, 1.0)) * 13.0 + noise(vec2(x * 0.3, 5.0)) * 4.0;
}

// Distance inside the torn stroke, negative outside: slanted, bristly sides and a ragged top and bottom.
float stroke(vec2 p) {
	float lean = (0.5 - p.y / size.y) * 44.0;
	float bristle = noise(vec2(p.y * 0.16, 3.0)) * 30.0 + noise(vec2(p.y * 0.7, 9.0)) * 8.0;
	float left = p.x - lean - bristle * 0.55;
	float right = size.x - lean * 0.6 - p.x - bristle;
	float edge = edge_at(p.x);
	return min(min(left, right), min(p.y - edge + 4.0, size.y - p.y - edge + 4.0));
}

// The menu's own torn stroke, now ice. At rest a plain faceted ice stroke; pointed at, it freezes: thin frost along
// its edges, fine cracks, a thin snow cap on top and icicles under the stroke where it is above them.
vec4 brush(vec2 p) {
	float inside = stroke(p);
	float alpha = smoothstep(0.0, 1.6, inside);
	// deep ice with a faceted grain; the middle, under the lettering, stays dark
	vec3 grain = voronoi(p / 26.0);
	vec3 color = mix(deep.rgb * 0.6, deep.rgb * 0.95, smoothstep(0.15, 0.85, p.y / size.y));
	color *= 0.86 + 0.26 * grain.z;
	color = mix(color, frost.rgb, (1.0 - smoothstep(0.0, 0.05, grain.y - grain.x)) * 0.2);
	vec4 spike = vec4(0.0);
	if (heat > 0.001) {
		// cracks: thin lines on the borders of a bigger voronoi
		vec3 split = voronoi(p / 58.0);
		float fissure = 1.0 - smoothstep(0.0, 0.03, split.y - split.x);
		color = mix(color, frost.rgb, fissure * heat * 0.8);
		// frost: a narrow ragged band along the edge
		float band = heat * (2.5 + 4.0 * noise(p * 0.05));
		float rime = 1.0 - smoothstep(band - 1.0, band + 1.0, inside);
		color = mix(color, frost.rgb, rime * 0.85);
		// snow cap: thin and uneven on the top edge
		float top = p.y - edge_at(p.x) + 4.0;
		float thick = heat * (1.5 + 3.0 * noise(vec2(p.x * 0.04, 8.0)));
		float cap = 1.0 - smoothstep(thick - 0.8, thick + 0.8, top);
		color = mix(color, snow.rgb, cap * 0.9);
		// icicles: short, hanging from the lower edge only where the stroke is above them
		float column = floor(p.x / 27.0);
		for (int k = -1; k <= 1; k++) {
			float col = column + float(k);
			float cx = (col + 0.2 + 0.6 * hash(vec2(col, 6.0))) * 27.0;
			float root = size.y + 4.0 - edge_at(cx);
			float over = step(2.0, stroke(vec2(cx, root - 5.0)));
			float len = (3.0 + 15.0 * hash(vec2(col, 9.0))) * heat * step(0.4, hash(vec2(col, 2.0))) * over;
			float half_w = 1.5 + 2.0 * hash(vec2(col, 4.0));
			float w = half_w * clamp((root + len - p.y) / max(len, 0.001), 0.0, 1.0);
			float a = (1.0 - smoothstep(w - 0.5, w + 0.5, abs(p.x - cx))) * step(root - 3.0, p.y) * step(p.y, root + len) * step(0.5, len);
			float lit = clamp(0.5 + (cx - p.x) / max(half_w, 0.5) * 0.5, 0.0, 1.0);
			if (a > spike.a) {
				spike = vec4(mix(ice.rgb, snow.rgb, lit * 0.6), a);
			}
		}
	}
	return vec4(mix(spike.rgb, color, alpha), max(alpha, spike.a));
}

// One pair of slit eyes looking out of the dark; "open" 0..1.
vec3 eyes(vec2 p, vec2 at, float scale, float open) {
	vec2 q = (p - at) / scale;
	q.x = abs(q.x) - 1.35;
	q.y += q.x * 0.35;
	float lid = open * 0.55 * (1.0 - q.x * q.x);
	float eye = smoothstep(0.0, 0.12, lid - abs(q.y)) * step(abs(q.x), 1.0);
	float slit = smoothstep(0.1, 0.2, abs(q.x) + abs(q.y) * 0.18);
	float glow = exp(-dot(q, q) * 1.1) * open * 0.35;
	return vec3(0.93, 1.0, 0.36) * (eye * slit + glow);
}

// Something breathes in the dark. Its claws have already been here.
vec4 dark(vec2 p) {
	float smoke = fbm(p * 0.016 + vec2(TIME * 0.22, -TIME * 0.34));
	float d = box(p, 6.0) + (smoke - 0.42) * (44.0 + 46.0 * heat);
	vec3 color = mix(vec3(0.025, 0.005, 0.06), vec3(0.3, 0.06, 0.52), smoothstep(0.35, 0.85, smoke) * (0.7 + 0.6 * heat));
	color += vec3(0.5, 0.12, 0.95) * exp(-abs(d) * 0.11) * (0.55 + 0.5 * heat);
	float blink = step(0.06, fract(TIME * 0.23)) * (0.35 + 0.65 * heat);
	color += eyes(p, vec2(size.x - 62.0, 38.0), 15.0, blink);
	color += eyes(p, vec2(size.x - 150.0, size.y - 26.0), 10.0, step(0.08, fract(TIME * 0.31 + 0.4)) * heat);
	color += eyes(p, vec2(size.x * 0.57, 20.0), 9.0, step(0.07, fract(TIME * 0.27 + 0.7)) * heat);
	color += eyes(p, vec2(46.0, size.y - 20.0), 11.0, step(0.05, fract(TIME * 0.19 + 0.2)) * heat);
	float alpha = smoothstep(2.0, -14.0, d);
	// four parallel gashes, torn right through the button
	for (int i = 0; i < 4; i++) {
		float along = (p.y + 34.0) / (size.y + 68.0);
		float middle = size.x - 330.0 + float(i) * 47.0 - along * 92.0 + sin(along * 5.0 + float(i)) * 7.0;
		float reach = clamp((along - 0.03 * float(i)) / 0.94, 0.0, 1.0);
		float width = sin(reach * PI) * (6.0 + 6.0 * heat) * (0.8 + 0.4 * noise(vec2(p.y * 0.2, float(i))));
		float off = abs(p.x - middle);
		float rim = smoothstep(width + 5.0, width, off) * step(0.02, reach) * step(reach, 0.98);
		color = mix(color, vec3(0.83, 0.55, 1.0) * (0.75 + 0.5 * heat), rim);
		alpha = max(alpha, rim);
		float hole = smoothstep(width, width - 2.5, off) * step(1.0, width);
		color = mix(color, vec3(0.0), hole);
	}
	return vec4(color, alpha);
}

// How deep the blood has run at x: columns "wide" pixels wide, each with its own depth and pace, rounded at the end.
float trickle(vec2 p, float level, float wide, float salt, float reach) {
	float cell = floor(p.x / wide);
	float seed = hash(vec2(cell, salt));
	float across = (fract(p.x / wide) - 0.5 - (seed - 0.5) * 0.3) * wide;
	float half_width = wide * (0.13 + 0.13 * hash(vec2(cell, salt + 3.0)));
	float tip = level + step(0.45, seed) * reach * (0.35 + 0.65 * seed) * (0.8 + 0.2 * sin(TIME * (0.6 + seed) + seed * 40.0));
	float a = abs(across) / half_width;
	float bulb = tip - a * a * half_width;
	return smoothstep(1.0, -1.0, p.y - bulb) * smoothstep(1.0, 0.8, a);
}

// A spiked plate, shot through, with blood running down it and off its edge.
vec4 blood(vec2 p) {
	float tooth = abs(fract(p.x / 34.0) - 0.5) * 2.0;
	float side = abs(fract(p.y / 38.0) - 0.5) * 2.0;
	float spike = 24.0 + 10.0 * heat;
	float d = max(max(-p.y, p.y - size.y) - tooth * spike, max(-p.x, p.x - size.x) - side * spike * 1.3);
	d = max(d, box(p, 0.0) - spike);
	float scratch = noise(vec2(p.x * 0.02 + p.y * 0.05, p.y * 0.9 - p.x * 0.4));
	vec3 color = vec3(0.085, 0.07, 0.078) + 0.09 * smoothstep(0.62, 0.9, scratch);
	color += vec3(0.34, 0.3, 0.32) * smoothstep(5.0, 0.0, abs(d + 2.5));
	float alpha = smoothstep(1.0, -1.0, d);
	// bullet holes
	for (int i = 0; i < 6; i++) {
		vec2 at = vec2(hash(vec2(float(i), 2.0)), hash(vec2(float(i), 5.0))) * (size - 50.0) + 25.0;
		vec2 q = p - at;
		float r = length(q);
		float ray = abs(sin(atan(q.y, q.x) * 3.5 + float(i)));
		color += vec3(0.5) * smoothstep(0.93, 1.0, ray) * smoothstep(34.0, 9.0, r);
		color = mix(color, vec3(0.42, 0.38, 0.38), smoothstep(12.0, 10.0, r));
		color = mix(color, vec3(0.0), smoothstep(8.5, 7.0, r));
	}
	// blood runs down it in uneven streams; pointed at, it floods the plate and pours off the lower edge
	float level = size.y * (0.02 + 0.5 * noise(vec2(p.x * 0.017, 2.0)) + 0.12 * noise(vec2(p.x * 0.07, 6.0)));
	level = mix(level, size.y * 0.97 + 9.0 * noise(vec2(p.x * 0.05, 4.0)), heat);
	float wet = smoothstep(1.5, -1.5, p.y - level);
	wet = max(wet, trickle(p, level - 3.0, 47.0, 11.0, 58.0));
	wet = max(wet, trickle(p, level - 3.0, 29.0, 23.0, 38.0));
	// on the plate it stays on the metal, below the edge it hangs free
	wet *= max(alpha, step(size.y * 0.8, p.y) * step(8.0, p.x) * step(p.x, size.x - 8.0));
	float flow = fbm(vec2(p.x * 0.045, p.y * 0.011 - TIME * 0.22));
	vec3 red = mix(vec3(0.27, 0.0, 0.01), vec3(0.74, 0.012, 0.028), smoothstep(0.25, 0.75, flow));
	red += vec3(1.0, 0.55, 0.5) * 0.3 * smoothstep(0.63, 0.78, fbm(vec2(p.x * 0.11 + 5.0, p.y * 0.02 - TIME * 0.3)));
	color = mix(color, red * (0.9 + 0.25 * heat), wet * (0.93 + 0.07 * heat));
	return vec4(color, max(alpha, wet));
}

void fragment() {
	vec2 p = UV * (size + 2.0 * pad) - pad;
	vec4 c;
	if (style == 0) {
		c = knitted(p);
	} else if (style == 1) {
		c = brush(p);
	} else if (style == 2) {
		c = dark(p);
	} else {
		c = blood(p);
	}
	if (style != 1 && heat > 0.001) {
		// the other three: a thin white frost along the edge when pointed at
		// the spikes of the blood plate stand out of its box: only their tips are white
		float e = -box(p, style == 0 ? 46.0 : (style == 2 ? 4.0 : 0.0)) + (noise(p * 0.11) - 0.5) * 8.0 + (style == 3 ? 27.0 : 0.0);
		float band = (1.0 - smoothstep(0.5, 4.0 + 6.0 * noise(p * 0.04), e)) * heat;
		c.rgb = mix(c.rgb, mix(frost.rgb, snow.rgb, noise(p * 0.7)), band * 0.7 * c.a);
	}
	COLOR = c;
}
