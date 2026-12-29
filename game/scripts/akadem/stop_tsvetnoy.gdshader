shader_type spatial;
render_mode cull_back;

// UV is in metres, with the origin at the bottom left of each face.
// Surface kind is packed in vertex alpha (kind / 255).
varying flat int finish;
varying vec3 local_pos;

void vertex() {
	finish = int(round(COLOR.a * 255.0));
	local_pos = VERTEX;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), t.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), t.x), t.y);
}

// Thin repeating line of the given pitch, anti-aliased by the pixel footprint.
float seam(float p, float pitch, float width, float footprint) {
	float phase = abs(fract(p / pitch + 0.5) - 0.5) * pitch;
	float mask = 1.0 - smoothstep(max(0.0, width - footprint), width + footprint, phase);
	return mix(mask, min(1.0, 2.0 * width / pitch), smoothstep(0.23, 0.76, footprint / pitch));
}

bool inside(vec2 p, float x0, float x1, float y0, float y1) {
	return p.x >= x0 && p.x < x1 && p.y >= y0 && p.y < y1;
}

float oval(vec2 p, vec2 c, vec2 size) {
	return length((p - c) / size);
}

// Five rows of five bits, read from the top left. Only the lettering used on the stops.
const uint G_A = 0x0e8fe31u;
const uint G_B = 0x1e8fa3eu;
const uint G_C = 0x0f8420fu;
const uint G_D = 0x1c9465cu;
const uint G_E = 0x1f87a1fu;
const uint G_F = 0x1f87a10u;
const uint G_G = 0x1f84210u;
const uint G_I = 0x119d731u;
const uint G_K = 0x12a6292u;
const uint G_L = 0x074a531u;
const uint G_M = 0x11dd631u;
const uint G_O = 0x0e8c62eu;
const uint G_P = 0x1e8fa10u;
const uint G_R = 0x1e8fa92u;
const uint G_S = 0x0f8383eu;
const uint G_T = 0x1f21084u;
const uint G_U = 0x118bc3eu;
const uint G_X = 0x1151151u;
const uint G_CH = 0x118bc21u;
const uint G_SH = 0x15ad6bfu;
const uint G_DD = 0x0e52bf1u;
const uint G_SOFT = 0x1087a3eu;
const uint G_Y = 0x118f6bdu;
const uint G_ZERO = 0x0e9d72eu;
const uint G_ONE = 0x046108eu;
const uint G_TWO = 0x0e8991fu;
const uint G_NINE = 0x0e8bc3eu;
const uint G_DOT = 0x0000004u;
const uint G_DASH = 0x0003800u;

// Words: 0 SVITOK, 1 OPEN, 2 HOURS, 3 GRILL, 4 SHAWARMA, 5 HOTDOGS, 6 FOOD, 7 MASTER.
uint glyph(int word, int i) {
	if (word == 0) {
		return i == 0 ? G_C : (i == 1 ? G_B : (i == 2 ? G_I : (i == 3 ? G_T : (i == 4 ? G_O : G_K))));
	}
	if (word == 1) {
		return i == 0 ? G_O : (i == 1 ? G_T : (i == 2 ? G_K : (i == 3 ? G_P : (i == 4 ? G_Y : (i == 5 ? G_T : G_O)))));
	}
	if (word == 2) {
		if (i == 0) return G_NINE;
		if (i == 1 || i == 7) return G_DOT;
		if (i == 2 || i == 3 || i == 8 || i == 9) return G_ZERO;
		if (i == 4) return G_DASH;
		if (i == 5) return G_TWO;
		if (i == 6) return G_ONE;
	}
	if (word == 3) {
		return i == 0 ? G_G : (i == 1 ? G_P : (i == 2 ? G_I : (i == 3 ? G_L : G_SOFT)));
	}
	if (word == 4) {
		return i == 0 ? G_SH : (i == 1 ? G_A : (i == 2 ? G_U : (i == 3 ? G_P : (i == 4 ? G_M : G_A))));
	}
	if (word == 5) {
		if (i == 0) return G_X;
		if (i == 1 || i == 5) return G_O;
		if (i == 2) return G_T;
		if (i == 3) return G_DASH;
		if (i == 4) return G_DD;
		if (i == 6) return G_G;
		if (i == 7) return G_I;
	}
	if (word == 6) {
		return i == 0 ? G_F : (i == 1 ? G_O : (i == 2 ? G_O : G_D));
	}
	if (word == 7) {
		return i == 0 ? G_M : (i == 1 ? G_A : (i == 2 ? G_S : (i == 3 ? G_T : (i == 4 ? G_E : G_R))));
	}
	return 0u;
}

float letters(vec2 uv, int word) {
	if (!inside(uv, 0.0, 1.0, 0.0, 1.0)) {
		return 0.0;
	}
	int count = word == 1 ? 7 : (word == 2 ? 11 : (word == 3 ? 5 : (word == 5 ? 8 : (word == 6 ? 4 : 6))));
	float x = uv.x * float(count);
	int index = int(x);
	int column = int(fract(x) * 6.0);
	int row = int((1.0 - uv.y) * 5.0);
	if (column == 5 || row >= 5) {
		return 0.0;
	}
	uint g = glyph(word, index);
	return float((g >> uint(24 - row * 5 - column)) & 1u);
}

// Stylised food for the Svitok wall: a few dark and golden blobs with a glaze.
vec3 print_food(vec2 p, vec2 c, vec2 scale, float seed) {
	vec2 q = (p - c) / scale;
	float n = noise(q * 5.0 + seed);
	float shape = length(q + 0.19 * (n - 0.5));
	float glaze = noise(vec2(q.x * 2.2 + q.y * 8.0, q.y * 7.0) + seed);
	float cover = 1.0 - smoothstep(0.86, 1.01, shape);
	vec3 food = mix(vec3(0.57, 0.25, 0.09), vec3(0.96, 0.77, 0.39), smoothstep(0.15, 0.78, n));
	food = mix(food, vec3(0.24, 0.32, 0.12), smoothstep(0.48, 0.73, glaze) * (1.0 - smoothstep(0.55, 1.0, shape)));
	food = mix(food, vec3(0.97, 0.93, 0.69), smoothstep(0.12, 0.72, -q.y - q.x * 0.35) * 0.65);
	return food * cover;
}

// Svitok pane: red frame, dark glass with coloured food prints, white logo badges.
// kind 27 = wide bay, 26 = door bay, 3 = plain bay.
vec3 svitok(vec2 p, int kind, vec2 px) {
	float pitch = kind == 27 ? 1.20 : (kind == 26 ? 0.815 : 1.22);
	float bay = floor((p.x + 0.04) / pitch);
	vec2 uv = vec2(fract((p.x + 0.04) / pitch), p.y);
	vec3 red = vec3(0.65, 0.112, 0.14);
	bool door = kind == 26 && inside(p, 0.65, 1.56, 0.055, 2.13);
	if (!door && (p.y < 0.57 || p.y > 2.24 || uv.x < 0.035 || uv.x > 0.965)) {
		return red * (1.0 - 0.16 * seam(p.x, 0.12, 0.012, px.x)) * (p.y < 0.57 ? 0.91 : 1.0);
	}
	if (door) {
		uv.x = (p.x - 0.65) / 0.91;
	}
	vec3 ink = mix(vec3(0.075, 0.105, 0.105), vec3(0.17, 0.21, 0.19), noise(uv * 5.0));
	if (kind == 26 && inside(p, 2.44, 3.19, 0.57, 2.24) &&
			(abs(p.x - 2.80) < 0.025 || abs(p.y - 1.41) < 0.026)) {
		return vec3(0.86, 0.81, 0.69);
	}
	ink += print_food(uv, vec2(0.38, 0.86), vec2(0.47, 0.25), bay + 2.0);
	ink += print_food(uv, vec2(0.72, 1.25), vec2(0.26, 0.19), bay + 7.0) * 0.64;
	ink += print_food(uv, vec2(0.21, 2.00), vec2(0.30, 0.22), bay + 4.0) * step(0.35, hash(vec2(bay, 1.3)));
	float h = 1.76 - mod(bay, 2.0) * 0.17;
	float r = oval(uv, vec2(0.55, h), vec2(0.27, 0.246));
	vec3 badge = mod(bay, 2.0) == 0.0 ? vec3(0.81, 0.25, 0.16) : vec3(0.91, 0.54, 0.15);
	ink = mix(ink, badge * (0.93 + 0.07 * r), 1.0 - smoothstep(0.96, 1.03, r));
	ink = mix(ink, vec3(1.0, 0.95, 0.83), letters((uv - vec2(0.31, h - 0.031)) / vec2(0.49, 0.072), 0));
	if (door) {
		ink *= 0.49;
		if (uv.x < 0.077 || uv.x > 0.962 || p.y > 2.06) {
			ink = vec3(0.23, 0.24, 0.22);
		}
		if (inside(uv, 0.77, 0.83, 0.88, 1.16)) {
			ink = vec3(0.64, 0.62, 0.53);
		}
	} else if (kind == 26 && p.x < 0.65) {
		float yellow = max(letters((uv - vec2(0.14, 1.43)) / vec2(0.61, 0.115), 1),
			letters((uv - vec2(0.11, 1.25)) / vec2(0.66, 0.075), 2));
		ink = mix(ink, vec3(0.99, 0.83, 0.22), yellow);
	}
	return ink;
}

// Glass with a frame, a bright reflection and a light sill line.
vec3 windows(vec2 p, float pitch, vec3 tint) {
	float x = fract(p.x / pitch);
	bool frame = x < 0.041 || x > 0.96 || p.y < 0.055 || p.y > 1.38 || abs(x - 0.35) < 0.019;
	if (frame) {
		return vec3(0.79, 0.76, 0.67);
	}
	float sill = step(0.49, noise(vec2(x * 3.8, p.y * 1.5)));
	float reflection = smoothstep(0.35, 1.27, p.y) * (0.48 + 0.52 * noise(p * vec2(3.0, 1.5)));
	return mix(tint, vec3(0.38, 0.47, 0.48), reflection * 0.56) * (0.79 + sill * 0.21);
}

vec3 wood(vec2 p, vec3 color, vec2 px) {
	float board = hash(vec2(floor(p.y / 0.145), 13.5));
	float groove = seam(p.y, 0.145, 0.008, px.y);
	float grain = noise(p * vec2(1.45, 38.0));
	float weather = noise(p * vec2(0.59, 5.4));
	return color * (0.84 + 0.23 * board + 0.15 * grain - 0.34 * groove) +
		vec3(0.13, 0.10, 0.065) * (0.15 + 0.32 * weather);
}

// Long menu board on the dark timber wing: a paper strip with meal pictures and red title bars.
vec3 wall_menu(vec2 p) {
	vec2 uv = (p - vec2(2.55, 0.73)) / vec2(5.69, 1.41);
	if (!inside(uv, 0.02, 0.98, 0.06, 0.94)) {
		return vec3(0.88, 0.85, 0.76);
	}
	float x = uv.x;
	float y = uv.y;
	if ((x > 0.038 && x < 0.074) || (x > 0.485 && x < 0.528)) {
		float word = letters((vec2(y, -x) - vec2(0.14, x < 0.1 ? -0.069 : -0.521)) /
			vec2(0.73, 0.024), x < 0.1 ? 3 : 4);
		return mix(vec3(0.68, 0.28, 0.22), vec3(0.95, 0.88, 0.77), word);
	}
	vec3 paper = vec3(0.81, 0.80, 0.73);
	float column = floor((x - 0.08) / 0.203);
	vec2 cell = vec2(fract((x - 0.08) / 0.203), fract(y * 3.2));
	float meal = oval(cell, vec2(0.39, 0.48), vec2(0.38, 0.35));
	if (x > 0.08 && (column < 2.0 || y < 0.33) && meal < 1.0) {
		paper = mix(vec3(0.37, 0.42, 0.40), vec3(0.68, 0.49, 0.26),
			noise(cell * 7.0 + column + floor(y * 3.2)) * (1.0 - meal * 0.51));
	} else if (cell.x > 0.12 && cell.x < 0.77 && fract(y * 26.0) < 0.19) {
		paper *= 0.68;
	}
	return paper * (0.95 + 0.05 * noise(uv * 11.0));
}

// Food Master menu strip: a dark list on the left, a bun, a wrap and a bread roll on the right.
vec3 food_menu(vec2 p) {
	vec3 paper = vec3(0.91, 0.88, 0.65);
	if (p.x < 0.06 || p.x > 2.47) {
		return vec3(0.43, 0.38, 0.26);
	}
	if (p.x < 1.18) {
		float text = max(letters((p - vec2(0.16, 2.04)) / vec2(0.90, 0.12), 5),
			letters((p - vec2(0.16, 1.84)) / vec2(0.80, 0.12), 4));
		float rows = step(fract(p.y * 5.7), 0.22) * step(0.55, noise(p * vec2(8.0, 1.0)));
		if (inside(p, 0.17, 0.88, 0.26, 1.66)) {
			text = max(text, rows * 0.87);
		}
		return mix(paper, vec3(0.25, 0.26, 0.20), text);
	}
	vec2 q = p - vec2(1.81, 2.06);
	float triangle = abs(q.x + q.y * 0.63) + max(0.0, -q.y * 1.07);
	if ((triangle < 0.39 && q.y < 0.19) || oval(p, vec2(1.66, 2.03), vec2(0.23, 0.12)) < 1.0) {
		return vec3(0.89, 0.55, 0.19) * (0.71 + 0.29 * noise(p * 30.0));
	}
	float wrap = oval(p + vec2(0.0, 0.28 * (p.x - 1.8)), vec2(1.83, 1.31), vec2(0.50, 0.18));
	if (wrap < 1.0) {
		return mix(vec3(0.83, 0.87, 0.78), vec3(0.74, 0.49, 0.29),
			smoothstep(0.18, 0.73, noise(p * 21.0)) * (1.0 - smoothstep(1.56, 2.12, p.x)));
	}
	float bun = min(oval(p, vec2(1.65, 0.57), vec2(0.26, 0.20)),
		min(oval(p, vec2(1.94, 0.56), vec2(0.26, 0.23)), oval(p, vec2(2.06, 0.68), vec2(0.17, 0.20))));
	return mix(paper, vec3(0.92, 0.59, 0.22) * (0.98 - 0.27 * bun), 1.0 - smoothstep(0.91, 1.02, bun));
}

// Pedestrian crossing sign face: yellow frame, blue field, white figure.
vec3 crossing(vec2 p) {
	if (!inside(p, 0.092, 0.778, 0.092, 0.778)) {
		return vec3(0.92, 0.90, 0.20);
	}
	if (p.y < 0.22 || abs(p.x - 0.435) > (0.706 - p.y) * 0.61) {
		return vec3(0.11, 0.35, 0.67);
	}
	vec2 q = (p - vec2(0.43, 0.41)) * 4.0;
	bool person = length(q - vec2(0.11, 0.52)) < 0.102 ||
		inside(q, -0.11, 0.075, -0.02, 0.38) ||
		(q.y < 0.17 && q.y > -0.51 && (abs(q.x + q.y * 0.54) < 0.063 || abs(q.x - q.y * 0.64) < 0.061)) ||
		(q.y > 0.13 && q.y < 0.40 && abs(q.x - 0.41 + q.y * 1.27) < 0.067) ||
		(q.y < -0.44 && q.y > -0.64 && fract(q.y * 16.0) < 0.44 && abs(q.x) < 0.68);
	return person ? vec3(0.10, 0.13, 0.17) : vec3(0.95, 0.95, 0.90);
}

// Bus route sign: blue field, dark bus silhouette with a light window band.
vec3 bus(vec2 p) {
	if (!inside(p, 0.072, 0.458, 0.34, 0.78)) {
		return vec3(0.075, 0.40, 0.69);
	}
	bool dark = inside(p, 0.110, 0.417, 0.464, 0.579) ||
		oval(p, vec2(0.165, 0.456), vec2(0.040, 0.038)) < 1.0 ||
		oval(p, vec2(0.368, 0.456), vec2(0.040, 0.038)) < 1.0;
	if (inside(p, 0.130, 0.398, 0.519, 0.558) && fract(p.x * 16.8) > 0.15) {
		dark = false;
	}
	return dark ? vec3(0.12, 0.15, 0.16) : vec3(0.92, 0.94, 0.92);
}

void fragment() {
	vec2 p = UV;
	vec2 px = clamp(fwidth(p), vec2(0.001), vec2(0.20));
	vec3 col = COLOR.rgb;
	int k = finish;
	float relief = seam(p.x, 0.111, 0.012, px.x);
	ROUGHNESS = 0.80;
	SPECULAR = 0.28;
	if (k == 1) {
		// Sheet metal: flat web with a crisp rib pattern.
		col *= 0.95 - 0.24 * relief + 0.09 * seam(p.x + 0.025, 0.111, 0.021, px.x);
	} else if (k == 2) {
		// Snow.
		col *= 0.86 + 0.14 * noise(local_pos.xz * 0.72 + local_pos.y);
	} else if (k == 3 || k == 26 || k == 27) {
		// Svitok windows.
		col = svitok(p, k, px);
		ROUGHNESS = 0.64;
	} else if (k == 4) {
		// Red apron with sparse snow caught in the folds.
		float flakes = noise(p * vec2(23.0, 29.0));
		float snow = smoothstep(0.57, 0.79, flakes + 0.16 * noise(p * 4.8));
		snow *= 1.0 - smoothstep(0.015, 0.07, max(px.x, px.y));
		col = mix(col * (0.91 - 0.18 * relief), vec3(0.87, 0.88, 0.86), snow * 0.71);
	} else if (k == 5 || k == 6) {
		// Cream front with black door (5), cream return with shutter (6).
		col *= 0.98 - 0.17 * relief;
		if (p.y < 0.10 || p.y > 2.46 || p.x < 0.07 || (k == 5 && p.x > 2.29)) {
			col = vec3(0.31, 0.21, 0.18);
		}
		if (k == 5 && inside(p, 0.10, 0.99, 0.0, 2.14)) {
			col = vec3(0.078, 0.090, 0.094);
			if (inside(p, 0.17, 0.22, 0.90, 1.03)) {
				col = vec3(0.61, 0.62, 0.58);
			}
		}
		if (k == 6 && inside(p, 0.64, 2.05, 0.95, 2.01)) {
			col = vec3(0.69, 0.74, 0.75) * (0.94 - 0.25 * seam(p.y, 0.056, 0.008, px.y));
		}
	} else if (k == 7) {
		// Grey window between the two shops.
		col *= 0.92;
		if (inside(p, 0.08, 0.76, 0.64, 1.94)) {
			col = windows(p - vec2(0.08, 0.64), 0.34, vec3(0.65, 0.57, 0.40));
		} else if (p.x > 0.80 && p.y > 0.16 && p.y < 2.68) {
			float row = floor(p.y / 0.18);
			float stone = noise(vec2(p.x * 15.0, row + p.y * 3.0));
			col = mix(vec3(0.32, 0.26, 0.25), vec3(0.72, 0.64, 0.60), stone);
			col *= 1.0 - 0.43 * seam(p.y, 0.18, 0.013, px.y);
		}
	} else if (k == 8) {
		// Painted square panels and the long peach fascia.
		if (p.y >= 2.62) {
			col *= 0.95 - 0.17 * relief;
		} else {
			vec2 grid = floor(p / 0.535);
			float key = hash(grid + 3.7);
			col = key < (grid.y < 1.0 ? 0.66 : 0.34) ? vec3(0.80, 0.13, 0.17) :
				(key < 0.62 ? vec3(0.97, 0.69, 0.14) : (key < 0.84 ? vec3(0.97, 0.48, 0.11) :
				(key < 0.94 ? vec3(0.31, 0.59, 0.19) : vec3(0.89, 0.53, 0.49))));
			col *= 1.0 - 0.29 * max(seam(p.x, 0.535, 0.009, px.x), seam(p.y, 0.535, 0.009, px.y));
			if (inside(p, 4.89, 5.31, 1.22, 2.33)) {
				col = inside(p, 4.96, 5.24, 1.31, 2.25) ? vec3(0.36, 0.46, 0.43) : vec3(0.88, 0.86, 0.79);
			}
		}
	} else if (k == 9) {
		// The side bevels are fixed glazing above a low white skirt.
		if (inside(p, 0.11, 0.73, 0.44, 2.08)) {
			col = windows(p - vec2(0.11, 0.44), 0.62, vec3(0.18, 0.23, 0.20));
		}
	} else if (k >= 10 && k <= 13) {
		// Horizontal timber (10 plain, 11 wide window, 12 door and menu wall, 13 small window).
		col = wood(p, col, px);
		if (p.y < 0.18) {
			col *= 0.61;
		}
		if (k == 11 && inside(p, 0.30, 3.68, 0.66, 2.12)) {
			col = windows(p - vec2(0.30, 0.66), 1.13, vec3(0.43, 0.37, 0.24));
		}
		if (k == 12 && inside(p, 1.01, 1.91, 0.07, 2.19)) {
			col = inside(p, 1.12, 1.79, 1.02, 2.10) ? vec3(0.15, 0.19, 0.19) : vec3(0.87, 0.86, 0.80);
		}
		if (k == 12 && inside(p, 2.55, 8.24, 0.73, 2.14)) {
			col = wall_menu(p);
		}
		if (k == 13 && inside(p, 0.50, 1.78, 0.88, 2.03)) {
			col = windows(p - vec2(0.50, 0.88), 1.28, vec3(0.22, 0.23, 0.17));
		}
	} else if (k == 14) {
		col = food_menu(p);
	} else if (k == 15) {
		// Food Master frieze: white letters and a chef's hat.
		float ink = max(letters((p - vec2(0.16, 0.10)) / vec2(0.65, 0.225), 6),
			letters((p - vec2(1.24, 0.10)) / vec2(1.13, 0.225), 7));
		float hat = min(oval(p, vec2(1.015, 0.257), vec2(0.115, 0.083)),
			min(oval(p, vec2(0.938, 0.218), vec2(0.088, 0.069)), oval(p, vec2(1.104, 0.226), vec2(0.086, 0.073))));
		ink = max(ink, max(1.0 - smoothstep(0.94, 1.02, hat), float(inside(p, 0.951, 1.101, 0.113, 0.227))));
		col = mix(col, vec3(0.97, 0.93, 0.81), ink);
	} else if (k == 16) {
		// Food Master serving window.
		col *= 0.93 - 0.16 * relief;
		if (inside(p, 0.97, 3.56, 1.06, 2.24)) {
			col = windows(p - vec2(0.97, 1.06), 1.31, vec3(0.24, 0.26, 0.23));
		}
	} else if (k == 17 || k == 18) {
		// Green kiosk end (17) and side (18) with a light band.
		col *= 0.94 - 0.14 * relief;
		if (p.y > 2.78 || p.x < 0.075 || (k == 17 && p.x > 6.88)) {
			col = vec3(0.70, 0.75, 0.67);
		}
		if (k == 18 && p.y > 2.42 && p.y < 2.80 && p.x < 6.3) {
			col = vec3(0.73, 0.77, 0.62);
			if (inside(p, 3.08, 3.74, 2.48, 2.67)) {
				col = vec3(0.73, 0.43, 0.44);
			}
		}
	} else if (k == 19) {
		col = bus(p);
	} else if (k == 20) {
		col = crossing(p);
	} else if (k == 21) {
		// Yield triangle.
		float d = abs(p.x - 0.365) - (p.y - 0.015) * 0.59;
		if (d > 0.0) {
			discard;
		}
		col = (d < -0.047 && p.y < 0.577) ? vec3(0.94, 0.94, 0.90) : vec3(0.73, 0.10, 0.16);
	} else if (k == 22) {
		// No-entry disc.
		float d = length(p - vec2(0.395));
		if (d > 0.395) {
			discard;
		}
		col = mix(vec3(0.95, 0.95, 0.91), vec3(0.76, 0.12, 0.20), smoothstep(0.315, 0.336, d));
	} else if (k == 23) {
		// Bump sign: white hump on blue.
		if (p.y > 0.11 && p.y < 0.42 - abs(p.x - 0.305) * 1.18) {
			col = vec3(0.94, 0.94, 0.91);
			if (p.y < 0.17 + 0.068 * (1.0 - pow(clamp(abs(p.x - 0.305) / 0.14, 0.0, 1.0), 2.0))) {
				col = vec3(0.15, 0.18, 0.19);
			}
		}
	} else if (k == 25) {
		// Cast-iron fence rubbing.
		col *= 0.82 + 0.19 * noise(local_pos.xz * 9.5);
	} else if (k == 28) {
		// The middle face has a separate door down to the threshold.
		if (inside(p, 0.12, 1.13, 0.0, 2.13)) {
			col = vec3(0.51, 0.49, 0.45);
		}
		if (inside(p, 0.145, 1.105, 0.02, 2.10)) {
			col = vec3(0.81, 0.79, 0.73);
		}
		if (inside(p, 0.20, 1.05, 0.20, 2.02)) {
			vec2 glass_uv = (p - vec2(0.20, 0.20)) / vec2(0.85, 1.82);
			float reflection = smoothstep(0.36, 1.0, glass_uv.y) * noise(glass_uv * 4.0);
			col = mix(vec3(0.21, 0.23, 0.19), vec3(0.43, 0.45, 0.39), reflection);
		}
		if (inside(p, 0.19, 0.24, 0.90, 1.10) || inside(p, 0.20, 0.32, 0.99, 1.035)) {
			col = vec3(0.91, 0.89, 0.82);
		}
	}
	ALBEDO = pow(clamp(col, 0.0, 1.0), vec3(2.2));
}
