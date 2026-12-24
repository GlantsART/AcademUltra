shader_type canvas_item;
// The body of one difficulty button (difficulty_card.gd). "p" is in pixels from the button's top left corner;
// the quad is larger than the button by "pad" on every side for the spikes, the smoke and the dripping blood.

uniform int style = 0;          // the level: 0 knitted, 1 brush stroke, 2 claws in the dark, 3 blood
uniform vec2 size = vec2(800.0, 150.0);
uniform float pad = 70.0;
uniform float heat = 0.0;       // 0..1: pointed at

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

// The menu's own torn stroke, thicker.
vec4 brush(vec2 p) {
	float lean = (0.5 - p.y / size.y) * 44.0;
	float rough = 1.0 + heat * 0.7;
	float bristle = noise(vec2(p.y * 0.34, 3.0)) * 46.0 + noise(vec2(p.y * 1.1, 9.0)) * 18.0;
	float left = p.x - lean - bristle * 0.55 * rough;
	float right = size.x - lean * 0.6 - p.x - bristle * rough + 34.0 * heat;
	float edge = noise(vec2(p.x * 0.045, 1.0)) * 13.0 + noise(vec2(p.x * 0.3, 5.0)) * 4.0;
	float inside = min(min(left, right), min(p.y - edge * rough + 4.0, size.y - p.y - edge * rough + 4.0));
	float streak = fbm(vec2(p.x * 0.006, p.y * 0.32));
	vec3 color = mix(vec3(0.5, 0.02, 0.05), vec3(0.95, 0.09, 0.14), smoothstep(0.28, 0.62, streak));
	color *= 0.82 + 0.3 * heat;
	float dry = smoothstep(0.66, 0.74, noise(vec2(p.x * 0.012 + 4.0, p.y * 0.55))) * smoothstep(size.x * 0.45, size.x, p.x);
	return vec4(color, smoothstep(0.0, 1.6, inside) * (1.0 - dry * 0.85));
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
	if (style == 0) {
		COLOR = knitted(p);
	} else if (style == 1) {
		COLOR = brush(p);
	} else if (style == 2) {
		COLOR = dark(p);
	} else {
		COLOR = blood(p);
	}
}
