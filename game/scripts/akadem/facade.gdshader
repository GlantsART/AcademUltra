shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Facades of the Akademgorodok buildings: windows, panel seams, plinths, shop fronts, glass, tiles.
// Flat colours only (game style). Data per vertex, written by akadem_world.gd:
//   UV      = (u: metres along the wall from its start corner, v: metres above the ground)
//   UV2     = (wall length, wall top)
//   COLOR   = wall colour (linear), a = building seed 0..1
//   CUSTOM0 = (floor height, bay width, window width, window height)
//   CUSTOM1 = (style, plinth height, ground floor mode, part base height)
//   CUSTOM2 = accent colour (linear), a = 1 for a pitched roof (thin eave instead of a parapet)
//   CUSTOM3 = plinth colour (linear), a = strength of horizontal floor bands in the accent colour
// Style numbers match tools/akadem/style.py.

const int S_PLAIN = 0;
const int S_PANEL = 1;
const int S_BLANK_PANEL = 2;
const int S_RIBBON = 3;
const int S_CURTAIN = 4;
const int S_GARAGE = 5;
const int S_TILES = 6;
const int S_STRIPS = 7;
const int S_PYLON = 8;
const int S_STAINED = 9;
const int S_BLANK = 10;
const int S_SHOP = 11;
const int S_MODERN = 12;   // light stone panels in vertical strips, windows 1-3 modules wide, staggered per floor
const int S_BRICK = 13;    // dark red brick, scattered windows of three sizes, French balconies
const int GF_SHOP = 1;
const int GF_DARK = 2;
const int GF_BLANK = 3;

uniform vec3 glass_color : source_color = vec3(0.2, 0.28, 0.37);
uniform vec3 sky_glass : source_color = vec3(0.56, 0.66, 0.78);
uniform vec3 frame_color : source_color = vec3(0.94, 0.94, 0.91);
uniform vec3 seam_color : source_color = vec3(0.96, 0.96, 0.94);
uniform vec3 shop_inside : source_color = vec3(0.97, 0.88, 0.66);
uniform vec3 snow_color : source_color = vec3(0.95, 0.97, 1.0);

varying flat vec4 c0;
varying flat vec4 c1;
varying flat vec4 c2;
varying flat vec4 c3;
varying flat vec2 lt;

void vertex() {
	c0 = CUSTOM0;
	c1 = CUSTOM1;
	c2 = CUSTOM2;
	c3 = CUSTOM3;
	lt = UV2;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 1 inside |x| < hw (anti-aliased over w metres)
float inside1(float x, float hw, float w) {
	return 1.0 - smoothstep(hw - w, hw + w, abs(x));
}

// 1 for y0 < y < y1
float band(float y, float y0, float y1, float w) {
	return smoothstep(y0 - w, y0 + w, y) * (1.0 - smoothstep(y1 - w, y1 + w, y));
}

// thin line at x == 0
float line(float x, float hw, float w) {
	return 1.0 - smoothstep(hw, hw + w * 1.5, abs(x));
}

vec3 window_glass(float h1, float h2) {
	if (h1 < 0.13) {
		return mix(vec3(0.95, 0.74, 0.38), vec3(0.98, 0.86, 0.55), h2);   // warm curtains / lamp light
	} else if (h1 < 0.2) {
		return vec3(0.86, 0.84, 0.79);                                   // tulle
	} else if (h1 < 0.25) {
		return mix(vec3(0.78, 0.42, 0.3), vec3(0.62, 0.7, 0.52), h2);    // coloured curtains
	}
	return mix(glass_color, sky_glass, h2 * 0.45);
}

// Signed distance from x to the nearest multiple of p.
float grid_dist(float x, float p) {
	return (fract(x / p + 0.5) - 0.5) * p;
}

// Dark-framed modern window: lx centred, wy from the sill, w x h. Returns rgb + coverage.
vec4 dark_window(vec3 base_col, vec3 frame, float lx, float wy, float w, float h, float px, float hv) {
	float m = inside1(lx, w * 0.5, px) * band(wy, 0.0, h, px);
	float g = inside1(lx, w * 0.5 - 0.06, px) * band(wy, 0.06, h - 0.06, px);
	vec3 gc = mix(glass_color * 0.75, sky_glass, 0.18 + 0.3 * hv);
	gc = mix(gc, gc * 0.7, smoothstep(h - 0.35, h - 0.08, wy));   // reveal shadow under the head
	vec3 col = mix(base_col, frame, m);
	col = mix(col, gc, g);
	return vec4(col, m);
}

// A framed window. lx: centred x, wy: y from the sill. Returns rgb + coverage.
vec4 draw_window(vec3 base_col, float lx, float wy, float ww, float wh, float px, vec3 glass, bool mullion) {
	float m = inside1(lx, ww * 0.5, px) * band(wy, 0.0, wh, px);
	float fw = 0.075;
	float g = inside1(lx, ww * 0.5 - fw, px) * band(wy, fw, wh - fw, px);
	float bars = 0.0;
	if (mullion) {
		bars = max(line(lx, 0.035, px), line(wy - wh * 0.7, 0.035, px));
	}
	vec3 gc = glass * mix(1.0, 0.72, smoothstep(wh - 0.32, wh - 0.1, wy));     // inset shadow under the lintel
	gc = mix(gc, gc * 0.8, smoothstep(-ww * 0.5 + 0.25, -ww * 0.5 + 0.08, lx)); // and on one jamb
	vec3 col = mix(base_col, frame_color, m);
	col = mix(col, gc, g * (1.0 - bars));
	// sill
	float sill = inside1(lx, ww * 0.5 + 0.08, px) * band(wy, -0.09, 0.0, px);
	col = mix(col, frame_color * 0.92, sill);
	return vec4(col, max(m, sill));
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float L = lt.x;
	float top = lt.y;
	int style = int(c1.x + 0.5);
	float plinth = c1.y;
	int gf = int(c1.z + 0.5);
	float base = c1.w;
	float fh = max(c0.x, 2.0);
	float bay = max(c0.y, 0.8);
	float ww = c0.z;
	float wh = c0.w;
	vec3 wall = COLOR.rgb;
	float seed = COLOR.a;
	vec3 acc = c2.rgb;
	bool pitched = c2.a > 0.5;
	vec3 plc = c3.rgb;
	float bands = c3.a;

	float px = max(fwidth(u), fwidth(v)) * 0.6 + 0.0005;   // metres per pixel (for anti-aliasing)
	float far = smoothstep(0.09, 0.4, px);                  // fade small details far away

	vec3 col = wall;
	float rough = 0.9;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	float wfrac = 0.0;          // window share of the wall, for the distant average colour
	vec3 avg_glass = glass_color;

	float y0 = base > 0.2 ? base : plinth;
	float para = pitched ? 0.3 : 0.55;
	float ytop = top - para;
	float fv = v - y0;
	float fi = floor(fv / fh);
	float ly = fv - fi * fh;
	float nf = max(1.0, floor((ytop - y0) / fh + 0.2));
	bool in_floors = fv > 0.0 && fi < nf;
	int nb = int(floor(L / bay));
	float margin = (L - float(nb) * bay) * 0.5;
	float uu = u - margin;
	float bi = floor(uu / bay);
	float lx = uu - (bi + 0.5) * bay;
	bool in_bays = nb >= 1 && uu > 0.0 && uu < float(nb) * bay;
	float sill = (fh - wh) * 0.55;
	float h1 = hash12(vec2(bi + seed * 131.0, fi + seed * 17.0 + u * 0.0));
	float h2 = hash12(vec2(fi * 3.1 + seed * 7.0, bi * 1.7 + 11.0));
	bool ground_floor = fi < 0.5 && base < 0.2;

	// --- horizontal floor bands (brick houses on Морской, schools)
	if (bands > 0.01 && in_floors && style != S_MODERN && style != S_BRICK) {
		float b = band(ly, -0.16, 0.16, px) * bands;
		col = mix(col, acc, b);
	}

	// --- main pattern
	if (style == S_PLAIN || style == S_PANEL || style == S_STAINED) {
		if (style == S_PANEL) {
			vec3 sc = mix(wall, seam_color, 0.55);
			float s = max(line(ly, 0.025, px), line(abs(lx) - bay * 0.5, 0.025, px));
			col = mix(col, sc, s * (in_floors && in_bays ? 1.0 : 0.0) * (1.0 - far));
		}
		if (in_floors && in_bays && !(ground_floor && gf != 0)) {
			vec4 w = draw_window(col, lx, ly - sill, ww, wh, px, window_glass(h1, h2), true);
			col = w.rgb;
		}
		wfrac = nb >= 1 ? (ww * wh) / (bay * fh) : 0.0;
		if (style == S_STAINED) {
			float pw = min(L * 0.3, 3.6);
			float m = inside1(u - L * 0.5, pw, px) * band(v, y0 + 0.6, ytop - 0.8, px);
			vec2 cellp = floor(vec2(u, v) / 0.55);
			float hc = hash12(cellp + seed * 51.0);
			vec3 sg = hc < 0.2 ? vec3(0.75, 0.15, 0.12) : hc < 0.4 ? vec3(0.12, 0.32, 0.7) :
				hc < 0.6 ? vec3(0.95, 0.72, 0.15) : hc < 0.75 ? vec3(0.2, 0.55, 0.3) : vec3(0.85, 0.88, 0.9);
			vec2 f = fract(vec2(u, v) / 0.55);
			float lead = max(line(f.x - 0.5, 0.44, px / 0.55), line(f.y - 0.5, 0.44, px / 0.55));
			col = mix(col, mix(sg, vec3(0.15), 1.0 - lead), m);
			emit += sg * 0.25 * m * lead;
		}
	} else if (style == S_BLANK_PANEL) {
		// coloured end wall of a panel house: white seams, a pair of windows per floor
		float pw = L / max(1.0, floor(L / 3.2 + 0.5));
		float s = max(line(ly, 0.03, px), line(fract(u / pw + 0.5) * pw - pw * 0.5, 0.03, px));
		col = mix(col, seam_color, s * (in_floors ? 1.0 : 0.0) * (1.0 - far * 0.7));
		if (L > 7.5 && in_floors) {
			float off = L * 0.5 - min(L * 0.22, 2.6);
			float lx2 = min(abs(u - off), abs(u - (L - off)));
			if (!(ground_floor && gf != 0)) {
				vec4 w = draw_window(col, lx2, ly - sill, ww * 0.85, wh, px, window_glass(h2, h1), true);
				col = w.rgb;
			}
			wfrac = 2.0 * ww * 0.85 * wh / (L * fh);
		}
	} else if (style == S_RIBBON) {
		float m = band(u, 0.6, L - 0.6, px) * band(ly, sill, sill + wh, px) * (in_floors ? 1.0 : 0.0);
		float mul = line(fract(u / 1.6) * 1.6 - 0.8, 0.04, px);
		vec3 g = mix(glass_color, sky_glass, 0.25 + 0.2 * hash12(vec2(floor(u / 1.6), fi + seed * 9.0)));
		col = mix(col, mix(g, frame_color, mul), m * (ground_floor && gf != 0 ? 0.0 : 1.0));
		wfrac = wh / fh * 0.9;
	} else if (style == S_CURTAIN || style == S_PYLON) {
		float gm = 1.0;
		if (style == S_PYLON) {
			gm = inside1(u - L * 0.5, L * 0.21, px);
			// stone pylons with tile joints
			float tj = max(line(fract(v / 0.9) * 0.9 - 0.45, 0.015, px), line(fract(u / 1.2) * 1.2 - 0.6, 0.015, px));
			col = mix(col, col * 0.9, tj * (1.0 - far));
		}
		vec3 g = mix(acc * 0.6 + glass_color * 0.4, sky_glass, clamp(v / max(top, 1.0), 0.0, 1.0) * 0.45);
		if (style == S_CURTAIN) {
			g = mix(wall, sky_glass, clamp(v / max(top, 1.0), 0.0, 1.0) * 0.4 + 0.08 * hash12(vec2(floor(u / 1.5), fi)));
		}
		float mul = max(line(fract(u / 1.5) * 1.5 - 0.75, 0.035, px), line(ly - fh + 0.15, 0.12, px));
		vec3 frame = style == S_CURTAIN ? acc : frame_color * 0.8;
		vec3 gc = mix(g, frame, mul * (1.0 - far * 0.6));
		col = mix(col, gc, gm * band(v, y0 * 0.0 + 0.25, top - 0.15, px));
		rough = mix(rough, 0.25, gm);
		metal = mix(0.0, 0.25, gm);
		wfrac = 0.0;
	} else if (style == S_GARAGE) {
		float m = inside1(lx, ww * 0.5, px) * band(v, 0.05, wh, px) * (in_bays ? 1.0 : 0.0);
		float rib = line(fract(lx / 0.28) * 0.28 - 0.14, 0.02, px);
		col = mix(col, mix(acc, acc * 0.75, rib), m);
		col = mix(col, acc * 0.6, inside1(lx, ww * 0.5 + 0.08, px) * band(v, wh, wh + 0.1, px) * (in_bays ? 1.0 : 0.0));
	} else if (style == S_TILES) {
		float tj = max(line(fract(v / 1.2) * 1.2 - 0.6, 0.02, px), line(fract(u / 1.2) * 1.2 - 0.6, 0.02, px));
		col = mix(col, acc, tj * (1.0 - far));
	} else if (style == S_STRIPS) {
		float m = inside1(lx, ww * 0.5, px) * band(v, y0 + 0.5, ytop - 0.9, px) * (in_bays ? 1.0 : 0.0);
		float tr = line(ly - 0.1, 0.05, px);
		vec3 g = mix(glass_color, sky_glass, 0.3 + 0.25 * h2);
		col = mix(col, mix(g, acc, tr), m);
		wfrac = ww / bay * 0.8;
	} else if (style == S_SHOP) {
		float sh = min(top - 1.3, 3.1);
		float m = band(u, 0.5, L - 0.5, px) * band(v, 0.45, sh, px);
		float mul = max(line(fract(u / 2.0) * 2.0 - 1.0, 0.05, px), line(v - sh * 0.78, 0.04, px));
		vec3 g = mix(shop_inside, sky_glass, 0.35 * smoothstep(0.5, sh, v));
		col = mix(col, mix(g, vec3(0.25, 0.27, 0.3), mul), m);
		emit += shop_inside * 0.18 * m * (1.0 - mul);
		// fascia in the accent colour (brand stripe)
		col = mix(col, acc, band(v, sh + 0.2, top - 0.05, px));
		wfrac = 0.0;
	} else if (style == S_MODERN) {
		// bay = panel module. Vertical joints on every module, horizontal joints staggered by strip.
		float strip = floor(u / bay);
		float hoff = mod(strip, 2.0) * fh * 0.5;
		float jv = line(grid_dist(u, bay), 0.022, px);
		float jh = line(grid_dist(v - y0 + hoff, fh), 0.022, px);
		col = mix(col, col * 0.86, max(jv, jh) * (1.0 - far));
		// subtle tone per panel, like natural stone
		col *= 0.97 + 0.06 * hash12(vec2(strip + seed * 7.0, floor((v - y0 + hoff) / fh)));
		// windows: each floor is split into cells of three modules (shifted per floor); a cell holds
		// one window 1, 2 or 3 modules wide, or none
		float cw = 3.0 * bay;
		float shift = floor(hash12(vec2(fi + 2.0, seed * 13.0)) * 3.0) * bay;
		float ci = floor((u + shift) / cw);
		float hw = hash12(vec2(ci + seed * 29.0, fi * 1.7 + 3.0));
		float nmod = hw < 0.12 ? 0.0 : (hw < 0.42 ? 1.0 : (hw < 0.8 ? 2.0 : 3.0));
		float off = floor(hash12(vec2(ci * 1.3 + seed, fi + 7.0)) * (3.0 - nmod + 0.999));
		float x0 = ci * cw + off * bay - shift;
		float wwid = nmod * bay;
		float wy = ly - sill;
		bool fits = x0 > 0.3 && x0 + wwid < L - 0.3;
		if (nmod > 0.5 && in_floors && fits) {
			float lxw = u - (x0 + wwid * 0.5);
			vec4 w = dark_window(col, acc, lxw, wy, wwid - 0.16, wh, px, h2);
			col = w.rgb;
			float mull = line(grid_dist(u - x0, bay), 0.025, px) * inside1(lxw, wwid * 0.5 - 0.3, px) * band(wy, 0.0, wh, px);
			col = mix(col, acc, mull * (1.0 - far));
		}
		wfrac = 0.34;
	} else if (style == S_BRICK) {
		// running-bond bricks with a tone per brick, faint mortar; detail fades out with distance
		float fine = 1.0 - smoothstep(0.012, 0.035, px);
		float row = floor(v / 0.078);
		float bu = floor(u / 0.26 + mod(row, 2.0) * 0.5);
		float hb = hash12(vec2(bu + seed * 91.0, row));
		col = mix(col, wall * (0.84 + 0.28 * hb), fine);
		float mortar = max(line(grid_dist(v, 0.078), 0.005, px), line(grid_dist(u / 0.26 + mod(row, 2.0) * 0.5, 1.0) * 0.26, 0.005, px));
		col = mix(col, vec3(0.42, 0.36, 0.33), mortar * fine * 0.6);
		// decorative columns of lighter bricks on some piers
		float pier = grid_dist(uu, bay);
		float hp = hash12(vec2(floor(uu / bay + 0.5) + seed * 5.0, 41.0));
		float chk = mod(bu + row, 2.0);
		float deco = inside1(pier, 0.26, px) * step(0.68, hp) * chk * (in_floors ? 1.0 : 0.0);
		col = mix(col, mix(wall, vec3(0.86, 0.72, 0.6), 0.4), deco * mix(0.5, 1.0, fine));
		// windows: three sizes, jittered inside the bay; tall ones are French balconies with a black rail
		float hw = hash12(vec2(bi + seed * 37.0, fi * 2.3 + 1.0));
		float kind = hw < 0.1 ? 0.0 : (hw < 0.38 ? 1.0 : (hw < 0.78 ? 2.0 : 3.0));
		if (ground_floor) {
			kind = hw < 0.5 ? 3.0 : 2.0;
		}
		float wwid = kind < 1.5 ? 0.85 : (kind < 2.5 ? 1.45 : 1.3);
		float whh = kind < 2.5 ? wh : fh - 0.55;
		float jit = (hash12(vec2(bi * 3.1 + seed, fi + 19.0)) - 0.5) * max(bay - wwid - 0.6, 0.0);
		float lxw = lx - jit;
		float wy = kind < 2.5 ? ly - sill : ly - 0.12;
		if (kind > 0.5 && in_floors && in_bays) {
			vec4 w = dark_window(col, acc, lxw, wy, wwid, whh, px, h2);
			col = w.rgb;
			if (kind > 2.5 && !ground_floor) {
				float rail = band(wy, 0.92, 0.98, px) + line(grid_dist(lxw, 0.12), 0.012, px) * band(wy, 0.0, 0.95, px) * fine;
				col = mix(col, acc * 0.6, clamp(rail, 0.0, 1.0) * inside1(lxw, wwid * 0.5 + 0.05, px));
			}
		}
		wfrac = 0.22;
	}

	// --- ground floor modes on multi-storey walls
	if (base < 0.2 && gf == GF_SHOP && style != S_SHOP) {
		float sh = y0 + fh - 0.35;
		float m = band(u, 0.6, L - 0.6, px) * band(v, 0.4, sh, px);
		float mul = max(line(fract(u / 2.2) * 2.2 - 1.1, 0.05, px), line(v - sh * 0.8, 0.04, px));
		col = mix(col, mix(shop_inside, vec3(0.22, 0.24, 0.27), mul), m);
		emit += shop_inside * 0.16 * m * (1.0 - mul);
	} else if (base < 0.2 && gf == GF_DARK) {
		float m = band(v, 0.0, y0 + fh * 0.95, px);
		float mul = line(fract(u / 2.6) * 2.6 - 1.3, 0.05, px);
		col = mix(col, mix(vec3(0.12, 0.14, 0.16), vec3(0.3, 0.32, 0.34), mul), m);
	}

	// --- plinth, parapet / eave, snow on the edge
	if (base < 0.2 && gf != GF_DARK && style != S_CURTAIN) {
		col = mix(col, plc, 1.0 - smoothstep(plinth - px, plinth + px, v));
	}
	if (style != S_CURTAIN && style != S_PYLON) {
		vec3 pc = pitched ? frame_color * 0.95 : mix(wall, acc, 0.35) * 0.86;
		if (style == S_MODERN) {
			pc = wall * 0.95;
		}
		col = mix(col, pc, smoothstep(top - para - px, top - para + px, v));
	}
	col = mix(col, snow_color, smoothstep(top - 0.09 - px, top - 0.09 + px, v) * (pitched ? 0.0 : 1.0));

	// distant walls: average the pattern instead of shimmering
	vec3 avg = mix(wall, avg_glass, clamp(wfrac, 0.0, 0.6));
	if (style == S_CURTAIN || style == S_PYLON || style == S_SHOP || style == S_STAINED || gf != 0) {
		avg = col;
	}
	col = mix(col, avg, far * 0.85);

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
