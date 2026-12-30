shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Facades of the Akademgorodok buildings: windows, panel seams, plinths, shop fronts, glass, tiles.
// Flat colours only (game style). Data per vertex, written by akadem_world.gd:
//   UV      = (u: metres along the wall from its start corner, v: metres above the ground)
//   UV2     = (wall length, wall top)
//   COLOR   = wall colour (linear), a = building seed 0..1
//   CUSTOM0 = (floor height, bay width, window width, window height); S_MODERN: (floor height, module 0.82,
//             sill above the floor, window height)
//   CUSTOM1 = (style + 16 on windowless patches, plinth height, ground floor mode, part base height)
//   CUSTOM2 = accent colour (linear), a = 1 for a pitched roof (thin eave instead of a parapet)
//   CUSTOM3 = plinth colour (linear), a = floor bands (2: accent ground floor, 3: Ilyicha 10, 4: Ilyicha 23); S_MODERN: a = pattern offset in metres
// Style numbers match tools/akadem/style.py.
//
// Nothing here is sampled at a point: every rectangle, bar and seam is integrated over the piece of
// the wall under the pixel (a box, separate along u and v, cut at the wall's edges). Repeating parts
// are integrated over all their periods, so they turn into their own average with no fade distance.
// Per-window random colours cannot be integrated; they go to their mean before a pixel can span two.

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
const int S_MODERN = 12;   // No. 4 and 4/3 (SUNC): white panels with ribs, windows from bit masks of 0.82 m modules
const int S_BRICK = 13;    // dark red brick, scattered windows of three sizes, French balconies (No. 4/1, 4/2)
const int S_MASONRY = 14;  // ordinary brick houses: half-brick bond, soft mortar, plain window grid
const int S_TILED = 15;    // ordinary windows on a 0.3 m square tile grid with dark joints (S_TILES is a blank cube)
const float DORM_WIDE = 1.7;   // dormitory wide window = 1.7 x the narrow one (style.DORM_WIDE)
const float MODULE = 0.82;     // S_MODERN panel module (metres); windows are runs of ones in the masks below
const int GF_SHOP = 1;
const int GF_DARK = 2;
const int GF_BLANK = 3;     // no ground floor windows, glass or panes: the ground row starts at the first floor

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
varying flat vec4 cw;      // wall colour + seed. Interpolated, the seed's rounding noise flips the hashes below
varying flat vec2 lt;
varying vec3 wpos;         // world position of the wall point (roof stars, see star_blank)

// Blue roof stars on the walls (akadem_world roofprops kind 4; kit roof_4 stands 0.35 m in front of the wall).
// The wall within STAR_R of a star has no windows: a blind wall, as in the photos. Positions are game metres.
const vec3 STAR_1 = vec3(-298.72, 16.3, -403.18);    // No. 4, east wall of the north block
const vec3 STAR_2 = vec3(-234.16, 8.5, -438.83);     // No. 4/3, north wall
const float STAR_R = 1.5;

void vertex() {
	c0 = CUSTOM0;
	c1 = CUSTOM1;
	c2 = CUSTOM2;
	c3 = CUSTOM3;
	cw = COLOR;
	lt = UV2;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

bool star_blank(vec3 p) {
	return (distance(p.xz, STAR_1.xz) < STAR_R && abs(p.y - STAR_1.y) < STAR_R)
		|| (distance(p.xz, STAR_2.xz) < STAR_R && abs(p.y - STAR_2.y) < STAR_R);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// The footprint w metres wide around x, cut at the ends of the wall
vec2 span(float x, float w, float lo, float hi) {
	return vec2(max(x - w * 0.5, lo), min(x + w * 0.5, hi));
}

// Footprint for a pattern of period p. Near two pixels per period a box still leaves a beat (moire),
// a box of whole periods gives the exact mean, so the width slides to the next whole period.
float settle(float w, float p) {
	float n = w / p;
	return p * (n < 1.0 ? mix(n, 1.0, smoothstep(0.45, 0.85, n)) : ceil(n - 0.001));
}

// Share of the footprint f = (from, to) that lies in a..b
float cover(vec2 f, float a, float b) {
	return clamp((min(f.y, b) - max(f.x, a)) / (f.y - f.x), 0.0, 1.0);
}

// The footprint in a row of n cells of size p starting at `from`: (place in the first cell, place in the
// last cell, cells between, 1 / footprint). share() then integrates a..b of every cell.
vec4 wrap(vec2 f, float from, float p, float n) {
	vec2 t = clamp(f - from, 0.0, n * p);
	vec2 k = floor(t / p);
	return vec4(t - k * p, k.y - k.x, 1.0 / (f.y - f.x));
}

float share(vec4 s, float a, float b) {
	vec2 t = clamp(s.xy - a, 0.0, b - a);
	return max(s.z * (b - a) + t.y - t.x, 0.0) * s.w;
}

// Lines of half width hw at x0 + k * p, no ends
float lines(vec2 f, float x0, float p, float hw) {
	f = (f.x + f.y) * 0.5 + vec2(-0.5, 0.5) * settle(f.y - f.x, p);
	float from = x0 + (floor((f.x - x0) / p) - 0.5) * p;
	return share(wrap(f, from, p, 1e6), p * 0.5 - hw, p * 0.5 + hw);
}

// Either of two crossing patterns
float either(float a, float b) {
	return a + b - a * b;
}

// Random 0..1 per cell of width p, integrated along the footprint; row picks the other hash input
float tone(vec2 f, float p, float row) {
	vec2 k = floor(f / p);
	float t = k.y > k.x ? clamp((f.y - k.y * p) / (f.y - f.x), 0.0, 1.0) : 0.0;
	return mix(mix(hash12(vec2(k.x, row)), hash12(vec2(k.y, row)), t), 0.5, smoothstep(0.6, 1.0, (f.y - f.x) / p));
}

// S_MODERN window masks of No. 4 (photos 29.12.2026): bit m = module m counted from the far end of the wall,
// modules 0..29 in lo, 30..59 in hi. Row 3 is row 2 moved by 23 modules (see build_akadem.py, sunc_walls).
bool module_on(int row, int m) {
	int k = int(mod(float(m), 60.0));
	uint bits = row == 0 ? (k < 30 ? 0x39E9F1F4u : 0x1F5B49BAu)
		: (row == 1 ? (k < 30 ? 0x29D9E2ECu : 0x1F5EC9EBu) : (k < 30 ? 0x2979F1BCu : 0x0A5B59BAu));
	return ((bits >> uint(k < 30 ? k : k - 30)) & 1u) == 1u;
}

vec3 window_glass(float h1, float h2, float lost) {
	vec3 g = mix(glass_color, sky_glass, h2 * 0.45);
	if (h1 < 0.13) {
		g = mix(vec3(0.95, 0.74, 0.38), vec3(0.98, 0.86, 0.55), h2);   // warm curtains / lamp light
	} else if (h1 < 0.2) {
		g = vec3(0.86, 0.84, 0.79);                                   // tulle
	} else if (h1 < 0.25) {
		g = mix(vec3(0.78, 0.42, 0.3), vec3(0.62, 0.7, 0.52), h2);    // coloured curtains
	}
	// the mean of the four kinds with their probabilities
	return mix(g, vec3(0.221, 0.191, 0.136) + 0.75 * mix(glass_color, sky_glass, 0.225), lost);
}

// Glass of a dark-framed window: hv = its tone, wy from the sill, h = height
vec3 dark_glass(float hv, float wy, float h, float w) {
	vec3 gc = mix(glass_color * 0.75, sky_glass, 0.18 + 0.3 * hv);
	// reveal shadow under the head
	return gc * (1.0 - 0.3 * mix(smoothstep(h - 0.35, h - 0.08, wy), 0.155 / (h - 0.12), smoothstep(0.1, 0.35, w)));
}

void fragment() {
	float L = lt.x;
	float top = lt.y;
	bool no_windows = c1.x >= 16.0;
	int style = int(floor(c1.x)) % 16;
	// fraction .5 in c1.x: a blank-panel end with four panels and windows at 0.39 of its length
	bool ends4 = fract(c1.x) > 0.25;
	float plinth = c1.y;
	int gf = int(c1.z + 0.5);
	float base = c1.w;
	float fh = max(c0.x, 2.0);
	float bay = max(c0.y, 0.8);
	float ww = c0.z;
	float wh = c0.w;
	vec3 wall = cw.rgb;
	float seed = cw.a;
	vec3 acc = c2.rgb;
	bool pitched = c2.a > 0.5;
	vec3 plc = c3.rgb;
	float bands = c3.a;
	bool hotel = style == S_MASONRY && bands == 3.0;
	bool hotel_end = hotel && L < 14.0;
	bool tower = bands == 4.0 && style != S_MODERN;
	if (hotel && !hotel_end) {
		bay = L / 9.0;
	}
	// Dormitory variants share the band code across styles; brick -4/-5 stay separate from Ilyicha 21.
	int dorm = bands < -0.5 ? int(-bands + 0.5) : 0;
	bool ilyich_tower = dorm == 4 && style == S_TILED;
	bool ilyich_annex = dorm == 5 && style == S_PLAIN;
	// S_MODERN: module index from the far end of the wall; there bands is the pattern's start offset (metres)
	float mx = (L - UV.x + bands) / MODULE;
	int mi = int(floor(mx + 0.001));

	// The pixel's footprint on the wall, in metres. Edge samples of MSAA can lie outside the wall.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 px = sqrt(dx * dx + dy * dy) * 1.2 + 0.001;
	float u = clamp(UV.x, 0.0, L);
	float v = clamp(UV.y, base, top);
	vec2 fu = span(u, px.x, 0.0, L);
	vec2 fv = span(v, px.y, base, top);
	vec2 bold = min(px * 0.375, 0.025);     // thin lines are drawn slightly heavier than their nominal width

	bool ilyich_end = ilyich_tower && abs(L - 13.28) < 0.1;
	float ilyich_tile = 0.0;
	if (ilyich_tower) {
		ilyich_tile = ilyich_end ? smoothstep(6.0, 6.65, v) : 1.0;
		wall = mix(wall, vec3(0.584, 0.515, 0.423), ilyich_tile);   // #C9BEAE, original wall below 6 m
	}
	vec3 col = wall;
	float rough = 0.9;
	float metal = 0.0;
	vec3 emit = vec3(0.0);

	bool street = base < 0.2;               // the part stands on the ground
	float y0 = hotel ? 4.65 : (street ? plinth : base);
	float para = hotel ? 1.95 : (tower ? 2.95 : (pitched ? 0.3 : 0.55));
	float ytop = top - para;
	float nf = max(1.0, floor((ytop - y0) / fh + 0.2));
	float g0 = street && gf != 0 && !hotel ? 1.0 : 0.0;    // ground floor without ordinary windows
	bool blank = street && gf == GF_BLANK;       // and without glass or panes: the ground row is wall
	float fi = floor((v - y0) / fh);
	float ly = v - y0 - fi * fh;
	float wf = clamp(fi, g0, max(nf - 1.0, g0)); // floor of the nearest window
	float nb = hotel && !hotel_end ? 9.0 : floor(L / bay);
	float margin = (L - nb * bay) * 0.5;
	float uu = u - margin;
	float bi = clamp(floor(uu / bay), 0.0, max(nb - 1.0, 0.0));
	float lx = uu - (bi + 0.5) * bay;
	// dormitory windows in pairs: wide on bays 0, 1 of every four; bay 1 stays narrow except for No. 4
	bool wide = dorm > 0 && style == S_PANEL && mod(bi, 4.0) < 2.0 && !(dorm != 2 && bi > 0.5 && bi < 1.5);
	float sill = (fh - wh) * 0.55;
	float wy = v - y0 - wf * fh - sill;
	float in_floors = cover(fv, y0, y0 + nf * fh);
	vec2 ff = span(v, settle(px.y, fh), base, top);
	vec4 su = wrap(span(u, settle(px.x, bay), 0.0, L), margin, bay, nb);  // bays
	vec4 sv = wrap(ff, y0, fh, nf);                                       // floors
	vec4 sw = g0 > 0.5 ? wrap(ff, y0 + fh, fh, nf - 1.0) : sv;            // floors with windows

	// --- horizontal floor bands (brick houses on Морской, schools); bands > 1.5: the street floor in the accent colour
	if (style != S_MODERN && style != S_BRICK && !hotel && !tower) {
		if (bands > 1.5) {
			if (street) {
				col = mix(col, acc, cover(fv, 0.0, y0 + fh));
			}
		} else if (bands > 0.01) {
			col = mix(col, acc, share(sv, 0.0, 0.16) * bands);
		}
	}

	// No. 4: light cornice band under the roof edge
	if (dorm == 2 && v > top - 0.6) {
		col = vec3(0.485, 0.457, 0.392);   // #B9B4A8, linear as the other shader colours
	}

	// --- main pattern
	if (ilyich_annex) {
		// Eight bays before the blank grey end of the long side; the other walls use the full run.
		float frontage = L > 28.0 ? 20.4 : L;
		float count = floor(frontage / bay);
		float start = (frontage - count * bay) * 0.5;
		float left = (bay - ww) * 0.5;
		float right = left + ww;
		vec3 frame = vec3(0.687, 0.687, 0.644);   // #D8D8D2
		vec2 cell_size = vec2(0.8, 0.375);
		vec2 cell = fract((vec2(u, v) - vec2(0.0, 2.05)) / cell_size) - 0.5;
		vec2 aa = px / cell_size;
		float relief = 1.0 - smoothstep(0.18, 0.7, max(aa.x, aa.y));
		float side = smoothstep(-aa.x - aa.y, aa.x + aa.y, abs(cell.x) - abs(cell.y));
		float face = mix(mix(-0.18, 0.12, smoothstep(-aa.y, aa.y, cell.y)),
			mix(0.05, -0.05, smoothstep(-aa.x, aa.x, cell.x)), side);
		float joint = either(lines(fu, 0.0, cell_size.x, 0.012), lines(fv, 2.05, cell_size.y, 0.012));
		vec3 panels = wall * (1.0 + (face - 0.24 * joint) * relief);
		col = mix(acc, panels, cover(fv, 2.05, 3.55));
		col = mix(col, plc, cover(fv, 0.0, 0.65));
		if (!no_windows && count > 0.0) {
			vec4 aw = wrap(span(u, settle(px.x, bay), 0.0, L), start, bay, count);
			float opening = share(aw, left, right) * cover(fv, 0.65, 0.65 + wh);
			float pane_w = ww * 0.25;
			float glass = share(aw, left + 0.06, right - 0.06);
			for (int i = 1; i <= 3; i++) {
				float mullion = left + float(i) * pane_w;
				glass -= share(aw, mullion - 0.023, mullion + 0.023);
			}
			glass *= cover(fv, 0.71, 0.59 + wh);
			float win_x = u - start - left;
			float diag = mod(mod(win_x, bay), 2.0 * pane_w) - pane_w;
			float grille = abs(abs(diag) - (v - 0.65) * pane_w / wh);
			float spread = px.x + px.y * pane_w / wh;
			grille = (1.0 - smoothstep(0.012, 0.012 + spread, grille))
				* (1.0 - smoothstep(0.04, 0.18, spread));
			vec3 gl = mix(glass_color * 0.64, vec3(0.254, 0.262, 0.231), grille);    // #8A8C84 grille
			float ledge = share(aw, left - 0.04, right + 0.04) * cover(fv, 0.60, 0.65);
			col = col * (1.0 - opening - ledge) + frame * (opening + ledge - glass) + gl * glass;
		}
		col = mix(vec3(0.195, 0.191, 0.168), col, cover(fu, 0.0, frontage));   // #7A7972
		col = mix(col, vec3(0.102, 0.030, 0.023), cover(fv, 3.55, top));        // #5A302A
	} else if (style == S_PLAIN || style == S_PANEL || style == S_STAINED || style == S_BLANK_PANEL || style == S_MASONRY
			|| style == S_TILED || tower) {
		bool ends = style == S_BLANK_PANEL;  // coloured end wall of a panel house: white seams, two windows per floor
		float w = ends ? ww * (ends4 ? 0.72 : 0.85) : (wide ? ww * DORM_WIDE : ww);   // four-panel ends: narrower windows, see wall_glazing
		bool windows = ends ? L > 7.5 : nb > 0.5;
		if (style == S_MASONRY || style == S_TILED || tower) {
			// detail = 1 close, 0 far: tone and joints fade to the wall colour (shared by both styles)
			float detail = 1.0 - smoothstep(0.08, 0.25, max(px.x, px.y));
			if (style == S_MASONRY || tower) {
				// running bond: courses 0.075 m, bricks 0.26 m, joints 0.01 m wide at any distance (no bold);
				// lines() box-integrates them over the pixel
				float row = floor(v / 0.075);
				float bu = floor(u / 0.26 + mod(row, 2.0) * 0.5);
				// random tone is not box-integrated: it fades early, before a course is a pixel
				float tone_fade = 1.0 - smoothstep(0.025, 0.07, max(px.x, px.y));
				col *= 1.0 + 0.06 * tone_fade * (hash12(vec2(bu + seed * 91.0, row)) - 0.5);
				vec3 mortar = hotel || tower ? col * 0.57 : mix(col, vec3(0.8, 0.78, 0.74), 0.3);
				float joint = either(lines(fv, 0.0, 0.075, 0.005),
					mix(lines(fu, 0.0, 0.26, 0.005), lines(fu, 0.13, 0.26, 0.005),
						(hotel ? 0.2 : 1.0) * share(wrap(fv, 0.0, 0.15, 1e6), 0.075, 0.15)));
				col = mix(col, mortar, joint * (hotel || tower ? 0.95 : 0.6) * detail);
			} else {
				// tiles: 0.3 m square grid, thin dark joints
				float half_joint = mix(0.004, 0.007, ilyich_tile);
				float joint = either(lines(fv, 0.0, 0.3, half_joint), lines(fu, 0.0, 0.3, half_joint));
				vec3 grout = mix(mix(col, vec3(0.3, 0.31, 0.33), 0.25), col * 0.64, ilyich_tile);
				col = mix(col, grout, joint * detail);
			}
		}
		if (style == S_PANEL && nb > 0.5 && !tower) {
			float s = either(share(sv, 0.0, 0.025 + bold.y) * cover(fu, margin, margin + nb * bay),
				(share(su, 0.0, 0.025 + bold.x) + share(su, bay - 0.025 - bold.x, bay)) * in_floors);
			col = mix(col, dorm > 0 ? acc : mix(wall, seam_color, 0.55), s);   // dormitory seams: the accent colour
		} else if (ends) {
			float pw = ends4 ? L / 4.0 : L / max(1.0, floor(L / 3.2 + 0.5));
			col = mix(col, seam_color, either(share(sv, 0.0, 0.03 + bold.y), lines(fu, 0.0, pw, 0.03 + bold.x) * in_floors));
		}
		// dormitory details under the windows, drawn before the glass (windows keep their place)
		if (dorm == 2 && wide && in_floors > 0.5 && ly > 0.02 && ly < sill - 0.03 && abs(lx) < w * 0.5) {
			col = vec3(0.270, 0.058, 0.034);   // No. 4: #8E4434 dark panel under each wide window, up to the seam
		}
		if (dorm == 2 && L < 9.0 && u < 1.35 && in_floors > 0.5) {
			col = vec3(0.156, 0.168, 0.122);   // No. 4: #6E7262 glass blocks at the inner corner of the short end
		}
		if (dorm == 3 && bi == 2.0 && in_floors > 0.5 && abs(lx) < 0.3) {
			col = acc;                         // No. 6: white ribbed insert in bay 2
		}
		if (tower && style != S_MASONRY) {
			// Broad faces have loggias at both ends. The existing bevels carry the return glazing at the same heights.
			bool bevel = style == S_PANEL || style == S_TILED;
			float left = bevel ? 1.0 : cover(fu, 0.0, 2.9);
			float right = bevel ? 0.0 : cover(fu, L - 2.9, L);
			float loggia = share(sw, 0.66, 2.38);
			float rails = share(sw, 0.61, 0.69) + share(sw, 2.31, 2.38);
			float posts = lines(fu, 0.0, 0.58, 0.026 + bold.x) * left
				+ lines(fu, L, 0.58, 0.026 + bold.x) * right;
			vec3 balcony_glass = mix(glass_color * 0.61, sky_glass, 0.26 + 0.31 * tone(fu, 0.58, wf + seed * 9.0));
			col = mix(col, wall * 0.71, (left + right) * share(sw, 0.08, 0.61));
			col = mix(col, balcony_glass, (left + right) * loggia);
			col = mix(col, frame_color * 0.82, posts * loggia + (left + right - posts) * rails);
			if (!bevel) {
				float strips = cover(fu, L * 0.5 - 0.06, L * 0.5 + 0.06)
					+ cover(fu, L * 0.5 - 0.40, L * 0.5 - 0.28) + cover(fu, L * 0.5 + 0.28, L * 0.5 + 0.40);
				col = mix(col, mix(acc, frame_color, 0.32), strips * cover(fv, y0 + g0 * fh + 0.2, ytop - 0.24));
				for (int i = 0; i < 2; i++) {
					float c = L * (i == 0 ? 0.355 : 0.645);
					float lo = c - ww * 0.5;
					float hi = c + ww * 0.5;
					float x = cover(fu, lo, hi);
					float pane_x = cover(fu, lo + 0.06, c - 0.03) + cover(fu, c + 0.03, hi - 0.06);
					float pane_y = share(sw, sill + 0.06, sill + wh * 0.72 - 0.028)
						+ share(sw, sill + wh * 0.72 + 0.028, sill + wh - 0.06);
					float ledge = cover(fu, lo - 0.04, hi + 0.04) * share(sw, sill - 0.07, sill);
					col = mix(col, frame_color, x * share(sw, sill, sill + wh) + ledge);
					col = mix(col, balcony_glass, pane_x * pane_y);
				}
			}
		} else if (hotel) {
			// Each end has one narrow window and a dark vented insert between rows.
			// Each long-wall bay has two three-pane windows, split by a dark pier.
			float left = (bay - ww) * 0.5;
			float mid = bay * 0.5;
			float right = left + ww;
			vec3 glass = mix(glass_color, sky_glass, 0.26 + 0.2 * tone(fu, hotel_end ? L : bay, wf + seed * 9.0));
			if (dorm == 7) {
				// SUNC canteen, inset storey (bands -7): dark glass in the ribbon windows (review circle 2, 29.12.2026)
				glass = vec3(0.035, 0.045, 0.05) + sky_glass * 0.04;
			}
			if (hotel_end) {
				float c = L * 0.5;
				float x = cover(fu, c - 0.52, c + 0.52);
				float y = share(sw, sill - 0.14, sill + wh + 0.14);
				float vx = cover(fu, c - 0.46, c - 0.026) + cover(fu, c + 0.026, c + 0.46);
				float vy = share(sw, sill - 0.08, sill + wh + 0.08);
				float slot = share(sw, sill + wh + 0.14, fh + sill - 0.14);
				float rib = lines(fu, c, 0.075, 0.014);
				col = mix(col, vec3(0.067, 0.043, 0.035) * (1.0 - 0.23 * rib), x * slot);
				col = mix(col, frame_color, x * y);
				col = mix(col, glass, vx * vy);
			} else {
				float y = share(sw, sill, sill + wh);
				float x = share(su, left, right);
				float inside = share(su, left + 0.06, right - 0.06);
				float mullions = share(su, mid - 0.28, mid + 0.28)
					+ share(su, mid - 1.30, mid - 1.24) + share(su, mid - 0.80, mid - 0.74)
					+ share(su, mid + 0.74, mid + 0.80) + share(su, mid + 1.24, mid + 1.30);
				float pane = share(sw, sill + 0.06, sill + wh - 0.06);
				float pier = share(su, mid - 0.18, mid + 0.18);
				float ledge = share(sw, sill - 0.07, sill);
				col = mix(col, acc, ledge * 0.75);
				col = mix(col, frame_color, x * y);
				col = mix(col, glass, max(0.0, inside - mullions) * pane);
				col = mix(col, vec3(0.045, 0.057, 0.06), pier * y);
				float vent = share(su, mid - 0.055, mid + 0.055) * cover(fv, top - 1.45, top - 0.96);
				col = mix(col, vec3(0.06, 0.065, 0.07), vent);
			}
		} else if (ilyich_end && v >= 6.0) {
			vec4 sb = wrap(span(u, settle(px.x, bay), 0.0, L), margin, bay, 2.0);
			vec4 sl = wrap(ff, y0 + 2.0 * fh, fh, 7.0);
			if (!no_windows) {
				float unit = share(sb, 0.55, 2.50);
				float door = share(sb, 0.60, 1.15) * share(sl, 0.09, 2.20);
				float window = share(sb, 1.23, 2.45) * share(sl, 0.84, 2.20);
				float frame = unit * share(sl, 0.78, 2.26) + share(sb, 0.55, 1.23) * share(sl, 0.03, 0.78);
				col = col * (1.0 - frame) + frame_color * (frame - door - window)
					+ glass_color * (door + window);
			}
			// Recess shade: soft jambs and a short falloff below the underside of each 0.14 m slab.
			float niche = cover(fu, 1.0, 6.9);
			float jambs = 1.0 - smoothstep(0.03, 0.76 + px.x * 0.5, min(u - 1.0, 6.9 - u));
			float under_slab = mod(y0 - 0.14 - v, fh);
			float slab_shade = (1.0 - smoothstep(0.04, 0.58, under_slab))
				* (1.0 - smoothstep(0.13, 0.50, px.y)) * cover(fv, 6.0, 24.22);
			slab_shade *= share(sb, 0.15, 2.85);   // only under the two projecting plates
			float hood_shade = cover(fv, 25.8, 26.58) * smoothstep(25.8, 26.42, v);
			col *= 1.0 - (0.32 + 0.18 * jambs + 0.22 * slab_shade + 0.32 * hood_shade) * niche * ilyich_tile;
			col = mix(col, wall * 0.65, niche * cover(fv, 26.58, 26.70));
		} else if (ilyich_tower && abs(L - 7.8) < 0.1) {
			float strip = cover(fu, 0.0, 2.5) * cover(fv, 3.8, top);
			vec3 panel = mix(vec3(0.687, 0.638, 0.546), vec3(0.397, 0.366, 0.314),
				lines(fv, 3.8, 1.46, 0.014));
			col = mix(col, panel, strip);
			if (!no_windows) {
				vec4 row = wrap(ff, 4.68, fh, 7.0);
				float frame = cover(fu, 2.95, 3.65) * share(row, 0.0, 1.20);
				float pane = cover(fu, 3.00, 3.60) * share(row, 0.055, 1.145);
				col = col * (1.0 - frame) + frame_color * (frame - pane) + glass_color * pane;
			}
		} else if (windows) {
			const float FW = 0.075;
			float hb = 0.035 + bold.x;
			// u: whole window, glass without the mullion, sill
			float x0 = (bay - w) * 0.5;
			vec3 a;
			float gap = bay - w;
			if (ends) {
				float off = ends4 ? L * 0.41 : L * 0.5 - min(L * 0.22, 2.6);
				float c = u < L * 0.5 ? off : L - off;
				lx = abs(u - c);
				bi = clamp(floor((c - margin) / bay), 0.0, max(nb - 1.0, 0.0));
				gap = L - 2.0 * off - w;
				a = vec3(cover(fu, off - w * 0.5, off + w * 0.5) + cover(fu, L - off - w * 0.5, L - off + w * 0.5),
					cover(fu, off - w * 0.5 + FW, off - hb) + cover(fu, off + hb, off + w * 0.5 - FW)
						+ cover(fu, L - off - w * 0.5 + FW, L - off - hb) + cover(fu, L - off + hb, L - off + w * 0.5 - FW),
					cover(fu, off - w * 0.5 - 0.08, off + w * 0.5 + 0.08) + cover(fu, L - off - w * 0.5 - 0.08, L - off + w * 0.5 + 0.08));
			} else {
				a = vec3(share(su, x0, x0 + w), share(su, x0 + FW, bay * 0.5 - hb) + share(su, bay * 0.5 + hb, x0 + w - FW),
					share(su, x0 - 0.08, x0 + w + 0.08));
			}
			// v: the same, the glass without the transom
			hb = 0.035 + bold.y;
			vec3 b = vec3(share(sw, sill, sill + wh), share(sw, sill + FW, sill + wh * 0.7 - hb)
				+ share(sw, sill + wh * 0.7 + hb, sill + wh - FW), share(sw, sill - 0.09, sill));
			a *= b;
			if (a.x + a.z > 0.0) {
				float lost = max(smoothstep(gap * 0.4, gap, px.x), smoothstep((fh - wh) * 0.4, fh - wh, px.y));
				float h1 = hash12(vec2(bi + seed * 131.0, wf + seed * 17.0));
				float h2 = hash12(vec2(wf * 3.1 + seed * 7.0, bi * 1.7 + 11.0));
				vec3 gc = ends ? window_glass(h2, h1, lost) : window_glass(h1, h2, lost);
				// inset shadow under the lintel and on one jamb
				gc *= 1.0 - 0.28 * mix(smoothstep(wh - 0.32, wh - 0.1, wy), 0.135 / (wh - 0.15), smoothstep(0.08, 0.3, px.y));
				if (!ends) {
					gc *= 1.0 - 0.2 * mix(smoothstep(-w * 0.5 + 0.25, -w * 0.5 + 0.08, lx), 0.09 / (w - 0.15), smoothstep(0.08, 0.3, px.x));
				}
				col = col * (1.0 - a.x - a.z) + frame_color * (a.x - a.y + 0.92 * a.z) + gc * a.y;
			}
		}
		if (style == S_STAINED) {
			const float P = 0.55;
			float pw = min(L * 0.3, 3.6);
			float m = cover(fu, L * 0.5 - pw, L * 0.5 + pw) * cover(fv, blank ? y0 + fh : y0 + 0.6, ytop - 0.8);
			if (m > 0.0) {
				// four panes under the pixel at most, then the mean colour
				vec4 k = floor(vec4(fu, fv) / P);
				vec2 t = clamp((vec2(fu.y, fv.y) - k.yw * P) / vec2(fu.y - fu.x, fv.y - fv.x), 0.0, 1.0) * step(k.xz + 0.5, k.yw);
				vec3 sg = vec3(0.0);
				for (int i = 0; i < 4; i++) {
					bvec2 hi = bvec2((i & 1) == 1, i > 1);
					float weight = (hi.x ? t.x : 1.0 - t.x) * (hi.y ? t.y : 1.0 - t.y);
					if (weight > 0.0) {
						float hc = hash12(vec2(hi.x ? k.y : k.x, hi.y ? k.w : k.z) + seed * 51.0);
						sg += weight * (hc < 0.2 ? vec3(0.75, 0.15, 0.12) : hc < 0.4 ? vec3(0.12, 0.32, 0.7) :
							hc < 0.6 ? vec3(0.95, 0.72, 0.15) : hc < 0.75 ? vec3(0.2, 0.55, 0.3) : vec3(0.85, 0.88, 0.9));
					}
				}
				sg = mix(sg, vec3(0.607, 0.54, 0.464), smoothstep(0.6 * P, P, max(px.x, px.y)));
				float pane = (1.0 - lines(fu, 0.0, P, 0.033)) * (1.0 - lines(fv, 0.0, P, 0.033));
				col = mix(col, mix(vec3(0.15), sg, pane), m);
				emit += sg * 0.25 * m * pane;
			}
		}
	} else if (style == S_RIBBON) {
		float m = cover(fu, 0.6, L - 0.6) * share(sw, sill, sill + wh);
		vec3 g = mix(glass_color, sky_glass, 0.25 + 0.2 * tone(fu, 1.6, wf + seed * 9.0));
		col = mix(col, mix(g, frame_color, lines(fu, 0.8, 1.6, 0.04 + bold.x)), m);
	} else if (style == S_CURTAIN || style == S_PYLON) {
		float gm = 1.0;
		if (style == S_PYLON) {
			gm = cover(fu, L * 0.29, L * 0.71);
			// stone pylons with tile joints
			col *= 1.0 - 0.1 * either(lines(fv, 0.45, 0.9, 0.015 + bold.y), lines(fu, 0.6, 1.2, 0.015 + bold.x));
		}
		vec3 g = mix(acc * 0.6 + glass_color * 0.4, sky_glass, clamp(v / max(top, 1.0), 0.0, 1.0) * 0.45);
		if (style == S_CURTAIN) {
			g = mix(wall, sky_glass, clamp(v / max(top, 1.0), 0.0, 1.0) * 0.4 + 0.08 * tone(fu, 1.5, fi));
		}
		float mul = either(lines(fu, 0.75, 1.5, 0.035 + bold.x), lines(fv, y0 - 0.15, fh, 0.12 + bold.y));
		vec3 frame = style == S_CURTAIN ? acc : frame_color * 0.8;
		if (no_windows) {
			gm = 0.0;
		}
		col = mix(col, mix(g, frame, mul), gm * cover(fv, blank ? y0 + fh : 0.25, top - 0.15));
		rough = mix(rough, 0.25, gm);
		metal = mix(0.0, 0.25, gm);
	} else if (style == S_GARAGE) {
		float x0 = (bay - ww) * 0.5;
		float rib = lines(vec2(lx - px.x * 0.5, lx + px.x * 0.5), 0.14, 0.28, 0.02 + bold.x);
		col = mix(col, mix(acc, acc * 0.75, rib), share(su, x0, x0 + ww) * cover(fv, 0.05, wh));
		col = mix(col, acc * 0.6, share(su, x0 - 0.08, x0 + ww + 0.08) * cover(fv, wh, wh + 0.1));
	} else if (style == S_TILES) {
		col = mix(col, acc, either(lines(fv, 0.6, 1.2, 0.02 + bold.y), lines(fu, 0.6, 1.2, 0.02 + bold.x)));
	} else if (style == S_STRIPS) {
		float x0 = (bay - ww) * 0.5;
		float lost = max(smoothstep((bay - ww) * 0.4, bay - ww, px.x), smoothstep(0.1, 1.0, px.y));
		float h2 = mix(hash12(vec2(fi * 3.1 + seed * 7.0, bi * 1.7 + 11.0)), 0.5, lost);
		vec3 g = mix(glass_color, sky_glass, 0.3 + 0.25 * h2);
		col = mix(col, mix(g, acc, lines(fv, y0 + 0.1, fh, 0.05 + bold.y)), share(su, x0, x0 + ww) * cover(fv, blank ? y0 + fh : y0 + 0.5, ytop - 0.9));
	} else if (style == S_SHOP) {
		float sh = min(top - 1.3, 3.1);
		float m = cover(fu, 0.5, L - 0.5) * cover(fv, 0.45, sh);
		float mul = either(lines(fu, 1.0, 2.0, 0.05 + bold.x), cover(fv, sh * 0.78 - 0.04 - bold.y, sh * 0.78 + 0.04 + bold.y));
		vec3 g = mix(shop_inside, sky_glass, 0.35 * smoothstep(0.5, sh, v));
		col = mix(col, mix(g, vec3(0.25, 0.27, 0.3), mul), m);
		emit += shop_inside * 0.18 * m * (1.0 - mul);
		// fascia in the accent colour (brand stripe)
		col = mix(col, acc, cover(fv, sh + 0.2, top - 0.05));
	} else if (style == S_MODERN) {
		// No. 4 and 4/3 (SUNC), photos 29.12.2026: white panels with a rib on every 0.82 m module. Windows from the
		// bit masks: dark glass in a thin black frame, white sill ledge, no shadow above the head. The dark base
		// (below the plinth) has tall windows from 0.3 m, vent grilles and the east entrance (gf 4).
		// Edges are antialiased by the pixel footprint (px), never mixed to a half value: no dashes.
		// ww = sill above the floor, wh = window height, bands = pattern offset (metres), see module_on.
		float x0 = mod(L + bands, MODULE);                       // the module grid, anchored at the far end
		float fm = mx - floor(mx);                               // place in the module, 0..1 from the far end
		float dl = fm * MODULE;                                  // distance to the module edge on the far side
		float dr = (1.0 - fm) * MODULE;                          // and to the near side
		float pxu = max(px.x, 0.002);
		float pyv = max(px.y, 0.002);
		bool base_zone = street && v < plinth;
		if (base_zone) {
			col = mix(plc * 0.6, plc * 0.45, lines(fu, 0.35, 0.7, 0.012 + bold.x));   // plates of the dark base
		} else {
			col = mix(col, acc, 0.7 * lines(fu, x0, MODULE, 0.02 + bold.x) * in_floors);
			col = mix(col, acc, 0.5 * lines(fv, y0, fh, 0.02 + bold.y) * in_floors);
		}
		int rw;
		int mo;
		float yb;
		float h;
		// above the last whole floor (the blank band under the roof): no window row, so no cut slit at the top
		float beyond = 0.0;
		if (base_zone) {
			rw = 1;
			mo = 11;
			yb = 0.3;
			h = 2.6;
		} else {
			int f = int(clamp(floor((v - y0) / fh), 0.0, 3.0));
			beyond = floor((v - y0) / fh) > nf - 0.5 ? 1.0 : 0.0;
			rw = min(f, 2);
			mo = f == 3 ? 23 : 0;
			yb = y0 + float(f) * fh + ww;
			h = wh;
		}
		int mc = mi + mo;
		float on_c = module_on(rw, mc) ? 1.0 : 0.0;
		float on_p = module_on(rw, mc - 1) ? 1.0 : 0.0;
		float on_n = module_on(rw, mc + 1) ? 1.0 : 0.0;
		float a_l = on_p > 0.5 ? 1.0 : clamp(dl / pxu + 0.5, 0.0, 1.0);
		float a_r = on_n > 0.5 ? 1.0 : clamp(dr / pxu + 0.5, 0.0, 1.0);
		float a_u = on_c * min(a_l, a_r);
		if (no_windows || star_blank(wpos)) {
			a_u = 0.0;
		}
		float yy = v - yb;
		float a_v = clamp(yy / pyv + 0.5, 0.0, 1.0) * clamp((h - yy) / pyv + 0.5, 0.0, 1.0);
		float a_w = a_u * a_v * (1.0 - beyond);
		// black frame on the outer edges of a window run and on its head; the sill is the white ledge below
		float fb = 0.06;
		float fe_l = on_p < 0.5 ? 1.0 - smoothstep(fb - 0.5 * pxu, fb + 0.5 * pxu, dl) : 0.0;
		float fe_r = on_n < 0.5 ? 1.0 - smoothstep(fb - 0.5 * pxu, fb + 0.5 * pxu, dr) : 0.0;
		float fe_t = 1.0 - smoothstep(fb - 0.5 * pyv, fb + 0.5 * pyv, h - yy);
		float frame = max(max(fe_l, fe_r), fe_t);
		float hw = hash12(vec2(float(mc) + seed * 37.0, float(rw) * 3.7 + yb * 1.1));
		vec3 gl = mix(vec3(0.045, 0.065, 0.075), vec3(0.05, 0.12, 0.1), step(0.7, hw));      // greenish in some
		gl = mix(gl, vec3(0.06, 0.085, 0.11), step(0.4, hw) * (1.0 - step(0.7, hw)));        // bluish in others
		gl *= 1.0 - 0.45 * smoothstep(h - 0.45, h, yy);                                       // deep reveal under the head
		col = mix(col, gl, a_w * (1.0 - frame));
		col = mix(col, vec3(0.02, 0.022, 0.025), a_w * frame);
		float ledge = a_u * clamp((yy + 0.1) / pyv + 0.5, 0.0, 1.0) * clamp(-yy / pyv + 0.5, 0.0, 1.0) * (1.0 - beyond);
		col = mix(col, vec3(0.86, 0.88, 0.9), ledge);
		if (base_zone && !no_windows && on_c < 0.5 && hash12(vec2(float(mi), 9.0)) > 0.55) {
			// white vent grille in a niche of the base, 0.2 .. 0.62 m wide, 0.2 .. 0.5 m high, with slats
			float vm = clamp((dl - 0.2) / pxu + 0.5, 0.0, 1.0) * clamp((0.62 - dl) / pxu + 0.5, 0.0, 1.0)
				* clamp((v - 0.2) / pyv + 0.5, 0.0, 1.0) * clamp((0.5 - v) / pyv + 0.5, 0.0, 1.0);
			col = mix(col, mix(vec3(0.9, 0.9, 0.9), vec3(0.35, 0.35, 0.36), lines(fv, 0.2, 0.06, 0.012 + bold.y)), vm);
		}
		if (gf == 4 && base_zone && mi >= 45 && mi <= 52) {
			// No. 4 east entrance: wide dark glass to 3.0 m, mullion at each module edge, a transom at 2.55 m,
			// two door leaves on modules 48 and 49. No canopy, no collision.
			float mull = 1.0 - smoothstep(0.025, 0.025 + pxu, min(dl, dr));
			float tr = 1.0 - smoothstep(0.03, 0.03 + pyv, abs(v - 2.55));
			float door = (mi == 48 || mi == 49) ? clamp((2.4 - v) / pyv + 0.5, 0.0, 1.0) : 0.0;
			vec3 eg = vec3(0.03, 0.04, 0.045) + sky_glass * 0.03;
			col = mix(col, vec3(0.02, 0.022, 0.025), max(mull, tr));
			col = mix(col, mix(eg, vec3(0.06, 0.07, 0.075), door), 1.0 - max(mull, tr));
		}
	} else if (style == S_BRICK) {
		// running-bond bricks with a tone per brick, faint mortar; detail fades out with distance
		float fine = 1.0 - smoothstep(0.024, 0.07, max(px.x, px.y));
		float row = floor(v / 0.078);
		float bu = floor(u / 0.26 + mod(row, 2.0) * 0.5);
		vec3 seamc = vec3(0.42, 0.36, 0.33);
		if (dorm >= 4 && dorm <= 6) {
			// four brick tones (No. 4/1, 4/2 and the new dormitory; photo 29.12.2026: dark red-brown with mixed tones): #6E3A30 50 %,
			// #4A2622 25 %, #8A4A3A 12 %, #5C5058 13 %, dark seams #2E1F1D
			float tb = hash12(vec2(bu + seed * 91.0, row));
			vec3 bk = tb < 0.5 ? vec3(0.155, 0.042, 0.030) : (tb < 0.75 ? vec3(0.069, 0.019, 0.015)
				: (tb < 0.87 ? vec3(0.251, 0.072, 0.045) : vec3(0.107, 0.082, 0.095)));
			col = mix(vec3(0.14, 0.05, 0.04), bk, fine);           // far away: the mean of the four
			seamc = vec3(0.027, 0.012, 0.010);
		} else if (fine > 0.0) {
			col = wall * mix(1.0, 0.84 + 0.28 * hash12(vec2(bu + seed * 91.0, row)), fine);
		}
		if (fine > 0.0) {
			// upright joints of the even and odd rows, by their share in the pixel
			float joints = mix(lines(fu, 0.0, 0.26, 0.005 + bold.x), lines(fu, 0.13, 0.26, 0.005 + bold.x),
				share(wrap(fv, 0.0, 0.156, 1e6), 0.078, 0.156));
			col = mix(col, seamc, either(lines(fv, 0.0, 0.078, 0.005 + bold.y), joints) * fine * 0.6);
		}
		// decorative columns of lighter bricks on some piers (not on the dark No. 4/1 and 4/2)
		float kp = floor(uu / bay + 0.5);
		float hp = (dorm >= 4 && dorm <= 6) ? 0.0 : step(0.68, hash12(vec2(kp + seed * 5.0, 41.0)));
		float deco = mix(cover(fu, margin + kp * bay - 0.26, margin + kp * bay + 0.26) * hp, 0.32 * 0.52 / bay, smoothstep(0.5, 1.0, px.x / bay));
		col = mix(col, mix(wall, vec3(0.86, 0.72, 0.6), 0.4), deco * mix(0.25, mod(bu + row, 2.0), fine) * in_floors);
		// windows: three sizes, jittered inside the bay; tall ones are French balconies with a black rail
		bool ground_floor = wf < 0.5 && street;
		float tall = fh - 0.55;
		vec4 b = vec4(share(sw, sill, sill + wh), share(sw, sill + 0.06, sill + wh - 0.06),
			share(sw, 0.12, 0.12 + tall), share(sw, 0.18, 0.06 + tall));
		vec4 a = vec4(0.0);     // window, glass, rail, glass of tall windows
		float rel = 0.0;        // No. 4/1: brick field around each window (relief rim)
		float k = bi;
		for (int i = 0; i < 2; i++) {
			if (k > -0.5 && k < nb - 0.5) {
				float hw = hash12(vec2(k + seed * 37.0, wf * 2.3 + 1.0));
				float kind = hw < 0.1 ? 0.0 : (hw < 0.38 ? 1.0 : (hw < 0.78 ? 2.0 : 3.0));
				if (dorm == 5) {
					// No. 4/1: the same window on every floor of a bay, wide and narrow alternate (photo 29.12.2026)
					kind = mod(k, 2.0) < 0.5 ? 2.0 : 1.0;
				}
				if (dorm == 6) {
					// New dormitory: two square windows close together, then one narrow sash.
					kind = mod(k, 3.0) < 1.5 ? 2.0 : 1.0;
				}
				if (ground_floor && dorm != 6) {
					kind = hw < 0.5 ? 3.0 : 2.0;
				}
				float hwid = kind < 1.5 ? 0.425 : (kind < 2.5 ? 0.725 : 0.65);
				// No. 4/1: columns aligned on the bay axis, no jitter
				float jit = (dorm == 5 || dorm == 6) ? 0.0 : (hash12(vec2(k * 3.1 + seed, wf + 19.0)) - 0.5) * max(bay - 2.0 * hwid - 0.6, 0.0);
				float c = margin + (k + 0.5) * bay + jit;
				if (dorm == 6) {
					c += mod(k, 3.0) < 0.5 ? 0.42 : (mod(k, 3.0) < 1.5 ? -0.42 : 0.0);
				}
				if (dorm == 5 && kind > 0.5) {
					rel = max(rel, cover(fu, c - hwid - 0.1, c + hwid + 0.1) * share(sw, sill - 0.1, sill + wh + 0.1));
				}
				vec2 s = vec2(cover(fu, c - hwid, c + hwid), cover(fu, c - hwid + 0.06, c + hwid - 0.06));
				if (kind > 2.5) {
					a += vec4(s * b.zw, 0.0, s.y * b.w);
					if (!ground_floor) {
						a.z += cover(fu, c - hwid - 0.05, c + hwid + 0.05) * either(share(sw, 1.04, 1.1),
							lines(fu, c, 0.12, 0.012 + bold.x * 0.4) * share(sw, 0.12, 1.07));
					}
				} else if (kind > 0.5) {
					a.xy += s * b.xy;
				}
			}
			k += lx < 0.0 ? -1.0 : 1.0;
			if (px.x < 0.5 && abs(lx) < bay * 0.5 - 0.25) {
				break;          // the neighbour is out of reach
			}
		}
		float lost = max(smoothstep(0.5, 1.0, px.x / bay), smoothstep(0.25, 0.6, px.y));
		if (lost > 0.0) {
			vec2 low = (ground_floor ? vec2(0.725, 0.665) : vec2(0.818, 0.7364)) / bay * b.xy;
			vec2 high = (ground_floor ? vec2(0.65, 0.59) : vec2(0.286, 0.2596)) / bay * b.zw;
			a = mix(a, vec4(low + high, ground_floor ? 0.0 : 0.308 / bay * (share(sw, 1.04, 1.1) + 0.2 * share(sw, 0.12, 1.04)), high.y), lost);
		}
		if (no_windows) {
			a = vec4(0.0);
			rel = 0.0;
		}
		float high = a.w / max(a.y, 1e-4);
		float h2 = mix(hash12(vec2(wf * 3.1 + seed * 7.0, bi * 1.7 + 11.0)), 0.5, max(lost, smoothstep(0.2, 0.6, px.x)));
		vec3 gc = mix(dark_glass(h2, wy, wh, px.y), dark_glass(h2, wy + sill - 0.12, tall, px.y), high);
		if (dorm == 6) {
			vec3 tint = h2 < 0.4 ? vec3(0.022, 0.033, 0.044)
				: (h2 < 0.72 ? vec3(0.046, 0.072, 0.083) : vec3(0.085, 0.106, 0.119));
			gc = mix(tint, vec3(0.047, 0.065, 0.076), lost);
		} else if (dorm == 4 || dorm == 5) {
			gc = gc * 0.18 + vec3(0.004, 0.006, 0.008);   // No. 4/1, 4/2: dark glass in black frames (photo 29.12.2026)
			col = mix(col, vec3(0.27, 0.12, 0.09), rel * 0.5 * (1.0 - a.x));   // lighter brick rim round the windows
		}
		col = col * (1.0 - a.x) + acc * (a.x - a.y) + gc * a.y;
		col = mix(col, acc * 0.6, a.z);
		// No. 4/1: the tall dark glass of the wing (edge 5 has gf 5): from 4 m up to the parapet, 1.2 to 7.2 m
		if (gf == 5 && dorm >= 4 && dorm <= 6 && v > 4.0 && v < top - 0.6) {
			float cz = cover(fu, 1.2, 7.2) * cover(fv, 4.0, top - 0.6);
			vec3 cg = mix(vec3(0.03, 0.04, 0.05), sky_glass * 0.4, 0.3);
			float cm = either(lines(fu, 1.2, 1.5, 0.03 + bold.x), lines(fv, 4.0, 1.5, 0.03 + bold.y));
			col = mix(col, mix(cg, acc, cm), cz);
		}
	}

	// --- ground floor modes on multi-storey walls
	if (street && gf == GF_SHOP && style != S_SHOP) {
		float sh = y0 + fh - 0.35;
		float m = cover(fu, 0.6, L - 0.6) * cover(fv, 0.4, sh);
		float mul = either(lines(fu, 1.1, 2.2, 0.05 + bold.x), cover(fv, sh * 0.8 - 0.04 - bold.y, sh * 0.8 + 0.04 + bold.y));
		col = mix(col, mix(shop_inside, vec3(0.22, 0.24, 0.27), mul), m);
		emit += shop_inside * 0.16 * m * (1.0 - mul);
	} else if (street && gf == GF_DARK) {
		float mul = lines(fu, 1.3, 2.6, 0.05 + bold.x);
		col = mix(col, mix(vec3(0.12, 0.14, 0.16), vec3(0.3, 0.32, 0.34), mul), cover(fv, 0.0, y0 + fh * 0.95));
	}

	// --- plinth, parapet / eave, snow on the edge
	if (street && gf != GF_DARK && style != S_CURTAIN && style != S_MODERN && !ilyich_annex) {
		col = mix(col, plc, cover(fv, 0.0, plinth));
	}
	if (tower) {
		float ledge = cover(fv, ytop - 0.09, ytop + 0.04);
		float mark = min(max(px.x, px.y), 0.2) * 0.5;
		float radius = length(vec2(u - L * 0.72, v - top + 1.62));
		float hole = L > 6.0 ? 1.0 - smoothstep(0.29 - mark, 0.36 + mark, radius) : 0.0;
		col = mix(col, acc, cover(fv, ytop, top));
		col = mix(col, acc * 0.55, cover(fv, top - 0.18, top));
		col = mix(col, frame_color * 0.88, ledge);
		col = mix(col, vec3(0.047, 0.038, 0.034), hole);
	} else if (ilyich_tower) {
		col = mix(col, wall * 0.58, cover(fv, top - 0.25, top));
	} else if (style != S_CURTAIN && style != S_PYLON && !hotel && !ilyich_annex) {
		vec3 pc = pitched ? frame_color * 0.95 : mix(wall, acc, 0.35) * 0.86;
		if (style == S_MODERN) {
			pc = wall * 0.95;
		}
		col = mix(col, pc, cover(fv, ytop, top));
	}
	if (!pitched) {
		col = mix(col, snow_color, cover(fv, top - 0.09, top));
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
