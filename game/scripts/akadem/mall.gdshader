shader_type spatial;
render_mode cull_back;

// UV is in metres, except for a single framed glass pane (0–1).
// UV2 selects the finish and carries a stable seed for glazing.
varying flat vec2 finish;

void vertex() {
	finish = UV2;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 g = fract(p);
	g *= g * (3.0 - 2.0 * g);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), g.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), g.x), g.y);
}

// Integrate a repeating line over the pixel footprint. Near the sampling limit,
// widen that footprint to a full period, where the integral is the exact mean.
float line_coverage(float at, float half_width, float span) {
	span = span < 1.0 ? mix(span, 1.0, smoothstep(0.46, 0.95, span)) : ceil(span - 0.001);
	vec2 p = at + 0.5 + span * vec2(-0.5, 0.5);
	vec2 cell = floor(p);
	vec2 ink = clamp(p - cell - 0.5 + half_width, 0.0, 2.0 * half_width);
	return clamp(((cell.y - cell.x) * 2.0 * half_width + ink.y - ink.x) / span, 0.0, 1.0);
}

float aa_noise(vec2 p, vec2 footprint) {
	float span = max(footprint.x, footprint.y);
	if (span >= 1.1) {
		return 0.5;
	}
	return mix(noise(p), 0.5, smoothstep(0.35, 1.1, span));
}

vec3 glass_reflection(vec3 ray) {
	float heading = atan(ray.x, ray.z);
	float span = max(fwidth(heading), 0.002);
	float tree_top = 0.045 + 0.14 * noise(vec2(heading * 8.0, 2.4));
	tree_top += 0.065 * aa_noise(vec2(heading * 35.0, 1.2), vec2(span * 35.0, 0.0));
	float sky = smoothstep(tree_top - span - 0.008, tree_top + span + 0.022, ray.y);
	float ray_span = fwidth(ray.y);
	if (sky >= 1.0) {
		return vec3(0.22, 0.31, 0.41);
	}
	float snow = 1.0 - smoothstep(-0.72, -0.18, ray.y);
	float crown = aa_noise(vec2(heading * 21.0, ray.y * 15.0), vec2(span * 21.0, ray_span * 15.0));
	vec3 trees = vec3(0.048, 0.074, 0.066) * (0.44 + 1.08 * crown);
	return mix(trees + vec3(0.16, 0.19, 0.23) * snow, vec3(0.22, 0.31, 0.41), sky);
}

// Approximate the fractured edge by the distances to the two closest stone centres.
vec2 stone_cells(vec2 p) {
	vec2 cell = floor(p);
	vec2 at = fract(p);
	float first = 4.0;
	float second = 4.0;
	float tint = 0.5;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 id = cell + offset;
			vec2 shift = vec2(hash(id), hash(id + 41.3)) * 0.72 + 0.14;
			vec2 d = offset + shift - at;
			float sq = dot(d, d);
			if (sq < first) {
				second = first;
				first = sq;
				tint = hash(id + 7.6);
			} else {
				second = min(second, sq);
			}
		}
	}
	return vec2(sqrt(second) - sqrt(first), tint);
}

void fragment() {
	int kind = int(finish.x + 0.5);
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	vec2 footprint = max(fwidth(UV), vec2(0.0001));
	float detail = 1.0 - smoothstep(40.0, 145.0, length(VERTEX));
	ROUGHNESS = 0.79;
	if (kind == 1 || kind == 9) {
		// Folded sheets: wide flat web, narrow raised crown and steep cheeks.
		float pitch = kind == 1 ? 0.225 : 0.18;
		float rib = UV.x / pitch;
		float span = footprint.x / pitch;
		float crest = line_coverage(rib, 0.11, span);
		float crease = line_coverage(rib + 0.16, 0.026, span);
		float slope = (line_coverage(rib - 0.145, 0.045, span) -
			line_coverage(rib + 0.145, 0.045, span)) * detail;
		vec3 along = dFdx(VERTEX) * dFdy(UV.y) - dFdy(VERTEX) * dFdx(UV.y);
		float hand = dFdx(UV.x) * dFdy(UV.y) - dFdy(UV.x) * dFdx(UV.y);
		NORMAL = normalize(NORMAL - slope * normalize(along) * sign(hand) * 0.82);
		float sheet = 0.5 + (hash(vec2(floor(rib / 5.0), finish.y)) - 0.5) *
			(1.0 - smoothstep(0.12, 0.8, span)) * detail;
		float seam = line_coverage(rib / 5.0, 0.012, span / 5.0);
		if (kind == 1) {
			seam += line_coverage(UV.y / 1.68, 0.009, footprint.y / 1.68) *
				step(0.7, UV.y) * step(UV.y, 4.2);
		}
		color *= (0.92 + 0.23 * sheet + 0.11 * crest - 0.16 * crease - 0.29 * seam);
		float stain_weight = (1.0 - smoothstep(0.0, 2.0, UV.y)) * detail;
		if (stain_weight > 0.0) {
			float stains = aa_noise(UV * vec2(4.0, 0.44), footprint * vec2(4.0, 0.44));
			color *= 1.0 - 0.21 * stains * stain_weight;
		}
		METALLIC = kind == 1 ? 0.48 : 0.18;
		ROUGHNESS = 0.44 + 0.16 * sheet;
	} else if (kind == 2) {
		vec2 p = UV * vec2(3.7, 4.8);
		vec2 f = footprint * vec2(3.7, 4.8);
		float span = max(f.x, f.y);
		float close = 1.0 - smoothstep(0.14, 0.7, span);
		if (close > 0.001 && detail > 0.0) {
			p += 0.17 * vec2(aa_noise(p * 3.8, f * 3.8), aa_noise(p * 3.8 + 5.1, f * 3.8));
			vec2 chip = stone_cells(p);
			float seam = 1.0 - smoothstep(0.025 - span * 0.22, 0.08 + span * 0.55, chip.x);
			float relief = aa_noise(UV * 35.0, footprint * 35.0);
			color *= 1.0 + (0.40 * (chip.y - 0.50) + 0.20 * (relief - 0.5) - 0.30 * seam) * close * detail;
		}
		ROUGHNESS = 0.92;
	} else if (kind == 3 || kind == 4) {
		float scale = kind == 3 ? 1.92 : 5.6;
		vec2 p = UV * scale;
		vec2 f = footprint * scale;
		float seam = max(line_coverage(p.x, 0.012, f.x), line_coverage(p.y, 0.012, f.y));
		float variation = mix(hash(floor(p)), 0.5, smoothstep(0.14, 0.7, max(f.x, f.y)));
		float tint = 0.94 + 0.16 * variation - 0.29 * seam;
		if (detail > 0.0) {
			float dirt = aa_noise(UV * vec2(2.9, 0.43), footprint * vec2(2.9, 0.43));
			tint -= 0.12 * dirt * detail;
		}
		color *= tint;
	} else if (kind == 5 || kind == 6 || kind == 10 || kind == 11 || kind == 13) {
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float facing = clamp(dot(VIEW, NORMAL), 0.0, 1.0);
		float fresnel = pow(1.0 - facing, 2.4);
		float key = hash(vec2(finish.y, finish.y * 2.3));
		vec3 reflection = glass_reflection(ray);
		float interior = kind == 5 ? 0.60 : (kind == 10 ? 0.49 : ((kind == 11 || kind == 13) ? 0.02 : 0.025));
		// Off-angle reflections cover the dim backs, ceiling lights and display shelves.
		vec2 p = UV + vec2(VIEW.x * 0.17, VIEW.y * 0.13);
		float lit = smoothstep(0.25, 0.80, key);
		float lamp = 1.0 - smoothstep(0.016, 0.049 + footprint.y, abs(p.y - 0.83 - 0.09 * key));
		lamp *= smoothstep(0.08, 0.29, p.x) * (1.0 - smoothstep(0.49 + key * 0.18, 0.91, p.x));
		float shelves = line_coverage((p.y + key * 0.17) * 4.0, 0.039, footprint.y * 4.0) *
			(1.0 - smoothstep(0.49, 0.66, p.y)) * smoothstep(0.11, 0.25, p.x) * detail * step(0.62, key);
		vec2 at = p * vec2(8.0, 4.0) + finish.y * 37.0;
		float blocks = aa_noise(at, footprint * vec2(8.0, 4.0));
		float displays = smoothstep(0.2, 0.56, blocks) * (1.0 - smoothstep(0.31, 0.53, p.y));
		vec3 room = mix(vec3(0.043, 0.048, 0.047), vec3(0.148, 0.104, 0.063), key);
		room *= 0.48 + 0.63 * blocks + 0.36 * displays + 0.48 * shelves;
		room += vec3(0.74, 0.52, 0.27) * lamp * lit * detail * 0.48;
		float reflection_strength = kind == 6 ? 0.17 : (kind == 10 ? 0.56 : ((kind == 11 || kind == 13) ? 0.11 : 0.87));
		color = mix(room, reflection * reflection_strength * (0.72 + 0.46 * key), mix(1.0 - interior, 0.99, fresnel));
		color *= 0.82 + 0.18 * pow(COLOR.rgb, vec3(0.85));
		EMISSION = color * (0.20 + 0.38 * interior);
		if (kind == 11 || kind == 13) {
			// Impost lines in metres from the panel's bottom-left corner. Grid 11: 0.52 m bays, 1.29 m rows,
			// dark frames. Ribbon 13: 1.0 m bays, 2.1 m rows, white frames. line_coverage puts lines at
			// half-integers, so the +0.5 moves them onto the bay edges.
			float bay = kind == 13 ? 1.0 : 0.52;
			float row = kind == 13 ? 2.1 : 1.29;
			float bar = max(line_coverage(UV.x / bay + 0.5, 0.026 / bay, footprint.x / bay),
				line_coverage(UV.y / row + 0.5, 0.02 / row, footprint.y / row));
			vec3 frame = kind == 13 ? vec3(0.78, 0.80, 0.79) : vec3(0.30, 0.33, 0.35);
			color = mix(color, frame, bar);
			EMISSION *= 1.0 - bar;
		}
		METALLIC = 0.13;
		SPECULAR = kind == 6 ? 0.14 : 0.24;
		ROUGHNESS = 0.26 + 0.12 * key;
	} else if (kind == 12) {
		// Running-bond brick in metres: 0.25 x 0.075 m courses, 10 mm mortar, tone varies per brick.
		float course = floor(UV.y / 0.075);
		float offset = 0.5 * mod(course, 2.0);
		float mortar_h = line_coverage(UV.y / 0.075 + 0.5, 0.067, footprint.y / 0.075);
		float mortar_v = line_coverage(UV.x / 0.25 + offset + 0.5, 0.02, footprint.x / 0.25);
		float seam = max(mortar_h, mortar_v);
		float tone = hash(vec2(floor(UV.x / 0.25 + offset), course));
		color *= 0.82 + 0.30 * tone;
		color = mix(color, vec3(0.42, 0.40, 0.38), seam * 0.75);
		ROUGHNESS = 0.9;
	} else if (kind == 14) {
		// Small beige tiles with subdued joints.
		vec2 p = UV / 0.29;
		vec2 f = footprint / 0.29;
		float joint = max(line_coverage(p.x, 0.027, f.x), line_coverage(p.y, 0.027, f.y));
		color *= 0.93 + 0.14 * hash(floor(p));
		color = mix(color, color * 0.57, joint);
		ROUGHNESS = 0.8;
	} else if (kind == 15) {
		// Framed window in metres: green glass (COLOR), brown mullions every 1.0 m, transoms every 1.4 m.
		float bar = max(line_coverage(UV.x + 0.5, 0.035, footprint.x),
			line_coverage(UV.y / 1.4 + 0.5, 0.035 / 1.4, footprint.y / 1.4));
		color = mix(color * (0.92 + 0.12 * aa_noise(UV * 2.0, footprint * 2.0)),
			pow(vec3(0.30, 0.19, 0.12), vec3(2.2)), bar);
		SPECULAR = 0.4;
		ROUGHNESS = 0.25;
	} else if (kind == 16) {
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float fresnel = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 2.0);
		color = mix(color * 0.72, glass_reflection(ray), 0.10 + 0.32 * fresnel);
		EMISSION = color * 0.12;
		ROUGHNESS = 0.29;
		SPECULAR = 0.32;
	} else if (kind == 17) {
		float seam = line_coverage(UV.x / 0.16, 0.045, footprint.x / 0.16);
		color *= 0.96 - seam * 0.34;
		ROUGHNESS = 0.76;
	} else if (kind == 18) {
		EMISSION = color * 1.3;
		ROUGHNESS = 0.58;
	} else if (kind == 7) {
		float snow = smoothstep(0.22, 0.52, aa_noise(UV * 0.32, footprint * 0.32) * 0.7 +
			aa_noise(UV * 1.1, footprint * 1.1) * 0.3);
		float seam = line_coverage(UV.y * 0.83, 0.015, footprint.y * 0.83);
		float grain = aa_noise(UV * 34.0, footprint * 34.0);
		color *= (0.57 + 0.41 * snow + 0.11 * grain) * (1.0 - seam * (0.2 - 0.14 * snow));
		ROUGHNESS = 0.94;
	} else if (kind == 8) {
		float grooves = line_coverage(UV.y * 8.5, 0.09, footprint.y * 8.5);
		color *= 0.85 - 0.36 * grooves;
	} else {
		float tint = 0.94;
		if (detail > 0.0) {
			float grain = aa_noise(UV * 18.0, footprint * 18.0);
			float runoff = aa_noise(UV * vec2(6.0, 0.27), footprint * vec2(6.0, 0.27));
			tint += detail * (0.11 * grain - 0.15 * runoff);
		}
		color *= tint;
	}
	ALBEDO = color;
}
