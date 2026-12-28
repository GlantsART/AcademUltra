shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Facades of the Akademgorodok buildings: windows, panel seams, plinths, shop fronts, glass, tiles.
// Flat colours only (game style). Data per vertex, written by akadem_world.gd:
//   UV      = (u: metres along the wall from its start corner, v: metres above the ground)
//   UV2     = (wall length, wall top)
//   COLOR   = wall colour (linear), a = building seed 0..1
//   CUSTOM0 = (floor height, bay width, window width, window height); S_MODERN: z = start of its door span
//   CUSTOM1 = (style, plinth height, ground floor mode, part base height)
//   CUSTOM2 = accent colour (linear), a = 1 for a pitched roof (thin eave instead of a parapet)
//   CUSTOM3 = plinth colour (linear), a = strength of horizontal floor bands in the accent colour (above 1.5: the street floor in the accent colour instead); S_MODERN: a = end of its door span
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
const int S_MODERN = 12;   // light stone panels in vertical strips, windows 1-3 modules wide, staggered per floor
const int S_BRICK = 13;    // dark red brick, scattered windows of three sizes, French balconies
const int S_MASONRY = 14;  // ordinary brick houses: half-brick bond, soft mortar, plain window grid
const int S_TILED = 15;    // ordinary windows on a 0.3 m square tile grid with dark joints (S_TILES is a blank cube)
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

void vertex() {
	c0 = CUSTOM0;
	c1 = CUSTOM1;
	c2 = CUSTOM2;
	c3 = CUSTOM3;
	cw = COLOR;
	lt = UV2;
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
	int style = int(c1.x + 0.5);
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

	// The pixel's footprint on the wall, in metres. Edge samples of MSAA can lie outside the wall.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 px = sqrt(dx * dx + dy * dy) * 1.2 + 0.001;
	float u = clamp(UV.x, 0.0, L);
	float v = clamp(UV.y, base, top);
	vec2 fu = span(u, px.x, 0.0, L);
	vec2 fv = span(v, px.y, base, top);
	vec2 bold = min(px * 0.375, 0.025);     // thin lines are drawn slightly heavier than their nominal width

	vec3 col = wall;
	float rough = 0.9;
	float metal = 0.0;
	vec3 emit = vec3(0.0);

	bool street = base < 0.2;               // the part stands on the ground
	float y0 = street ? plinth : base;
	float para = pitched ? 0.3 : 0.55;
	float ytop = top - para;
	float nf = max(1.0, floor((ytop - y0) / fh + 0.2));
	float g0 = street && gf != 0 ? 1.0 : 0.0;    // ground floor without ordinary windows
	bool blank = street && gf == GF_BLANK;       // and without glass or panes: the ground row is wall
	float fi = floor((v - y0) / fh);
	float ly = v - y0 - fi * fh;
	float wf = clamp(fi, g0, max(nf - 1.0, g0)); // floor of the nearest window
	float nb = floor(L / bay);
	float margin = (L - nb * bay) * 0.5;
	float uu = u - margin;
	float bi = clamp(floor(uu / bay), 0.0, max(nb - 1.0, 0.0));
	float lx = uu - (bi + 0.5) * bay;
	float sill = (fh - wh) * 0.55;
	float wy = v - y0 - wf * fh - sill;
	float in_floors = cover(fv, y0, y0 + nf * fh);
	vec2 ff = span(v, settle(px.y, fh), base, top);
	vec4 su = wrap(span(u, settle(px.x, bay), 0.0, L), margin, bay, nb);  // bays
	vec4 sv = wrap(ff, y0, fh, nf);                                       // floors
	vec4 sw = g0 > 0.5 ? wrap(ff, y0 + fh, fh, nf - 1.0) : sv;            // floors with windows

	// --- horizontal floor bands (brick houses on Морской, schools); bands > 1.5: the street floor in the accent colour
	if (style != S_MODERN && style != S_BRICK) {
		if (bands > 1.5) {
			if (street) {
				col = mix(col, acc, cover(fv, 0.0, y0 + fh));
			}
		} else if (bands > 0.01) {
			col = mix(col, acc, share(sv, 0.0, 0.16) * bands);
		}
	}

	// --- main pattern
	if (style == S_PLAIN || style == S_PANEL || style == S_STAINED || style == S_BLANK_PANEL || style == S_MASONRY
			|| style == S_TILED) {
		bool ends = style == S_BLANK_PANEL;  // coloured end wall of a panel house: white seams, two windows per floor
		float w = ends ? ww * 0.85 : ww;
		bool windows = ends ? L > 7.5 : nb > 0.5;
		if (style == S_MASONRY || style == S_TILED) {
			// detail = 1 close, 0 far: tone and joints fade to the wall colour (shared by both styles)
			float detail = 1.0 - smoothstep(0.08, 0.25, max(px.x, px.y));
			if (style == S_MASONRY) {
				// running bond: courses 0.075 m, bricks 0.26 m, joints 0.01 m wide at any distance (no bold);
				// lines() box-integrates them over the pixel
				float row = floor(v / 0.075);
				float bu = floor(u / 0.26 + mod(row, 2.0) * 0.5);
				// random tone is not box-integrated: it fades early, before a course is a pixel
				float tone_fade = 1.0 - smoothstep(0.025, 0.07, max(px.x, px.y));
				col *= 1.0 + 0.06 * tone_fade * (hash12(vec2(bu + seed * 91.0, row)) - 0.5);
				vec3 mortar = mix(col, vec3(0.8, 0.78, 0.74), 0.3);
				float joint = either(lines(fv, 0.0, 0.075, 0.005),
					mix(lines(fu, 0.0, 0.26, 0.005), lines(fu, 0.13, 0.26, 0.005),
						share(wrap(fv, 0.0, 0.15, 1e6), 0.075, 0.15)));
				col = mix(col, mortar, joint * 0.6 * detail);
			} else {
				// tiles: 0.3 m square grid, thin dark joints
				float joint = either(lines(fv, 0.0, 0.3, 0.004), lines(fu, 0.0, 0.3, 0.004));
				col = mix(col, mix(col, vec3(0.3, 0.31, 0.33), 0.25), joint * detail);
			}
		}
		if (style == S_PANEL && nb > 0.5) {
			float s = either(share(sv, 0.0, 0.025 + bold.y) * cover(fu, margin, margin + nb * bay),
				(share(su, 0.0, 0.025 + bold.x) + share(su, bay - 0.025 - bold.x, bay)) * in_floors);
			col = mix(col, mix(wall, seam_color, 0.55), s);
		} else if (ends) {
			float pw = L / max(1.0, floor(L / 3.2 + 0.5));
			col = mix(col, seam_color, either(share(sv, 0.0, 0.03 + bold.y), lines(fu, 0.0, pw, 0.03 + bold.x) * in_floors));
		}
		if (windows) {
			const float FW = 0.075;
			float hb = 0.035 + bold.x;
			// u: whole window, glass without the mullion, sill
			float x0 = (bay - w) * 0.5;
			vec3 a;
			float gap = bay - w;
			if (ends) {
				float off = L * 0.5 - min(L * 0.22, 2.6);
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
		// bay = panel module. Vertical joints on every module, horizontal joints staggered by strip.
		float strip = floor(u / bay);
		float hoff = mod(strip, 2.0) * fh * 0.5;
		float jh = mix(lines(fv, y0, fh, 0.022 + bold.y), lines(fv, y0 + fh * 0.5, fh, 0.022 + bold.y),
			share(wrap(fu, 0.0, 2.0 * bay, 1e6), bay, 2.0 * bay));
		col *= 1.0 - 0.14 * either(lines(fu, 0.0, bay, 0.022 + bold.x), jh);
		// subtle tone per panel, like natural stone
		float hp = hash12(vec2(strip + seed * 7.0, floor((v - y0 + hoff) / fh)));
		col *= 0.97 + 0.06 * mix(hp, 0.5, max(smoothstep(0.1, 0.8, px.x), smoothstep(0.1, 1.2, px.y)));
		// windows: each floor is split into cells of three modules (shifted per floor); a cell holds
		// one window 1, 2 or 3 modules wide, or none
		float cell = 3.0 * bay;
		// the door's span on this wall (c0.z, c3.a from akadem_world.gd; empty when y <= x): no ground window crosses it
		vec2 door = vec2(c0.z, c3.a);
		bool ground_row = street && wf < 0.5;
		float shift = floor(hash12(vec2(wf + 2.0, seed * 13.0)) * 3.0) * bay;
		float at = (u + shift) / cell;
		float ci = floor(at);
		vec2 a = vec2(0.0);     // window, glass along u: this cell and the nearer neighbour
		for (int i = 0; i < 2; i++) {
			float hw = hash12(vec2(ci + seed * 29.0, wf * 1.7 + 3.0));
			float nmod = hw < 0.12 ? 0.0 : (hw < 0.42 ? 1.0 : (hw < 0.8 ? 2.0 : 3.0));
			float x0 = ci * cell + floor(hash12(vec2(ci * 1.3 + seed, wf + 7.0)) * (3.0 - nmod + 0.999)) * bay - shift;
			float x1 = x0 + nmod * bay;
			if (nmod > 0.5 && x0 > 0.3 && x1 < L - 0.3 && !(ground_row && door.y > door.x && x1 > door.x && x0 < door.y)) {
				a += vec2(cover(fu, x0 + 0.08, x1 - 0.08), cover(fu, x0 + 0.14, x1 - 0.14));
				for (float k = 1.0; k < nmod; k++) {
					a.y -= cover(fu, x0 + k * bay - 0.025 - bold.x, x0 + k * bay + 0.025 + bold.x);
				}
			}
			ci += at - floor(at) < 0.5 ? -1.0 : 1.0;
			if (px.x < 0.1 && abs(fract(at) - 0.5) < 0.4) {
				break;          // the neighbour is out of reach
			}
		}
		// mean over the random widths: 0.3, 0.38 and 0.2 of the cells hold 1, 2 and 3 modules
		vec2 mean = vec2(0.3 + 0.76 + 0.6 - 0.88 * 0.16 / bay, 0.3 + 0.76 + 0.6 - (0.88 * 0.28 + 0.78 * (0.05 + 2.0 * bold.x)) / bay) / 3.0;
		a = mix(a, mean, max(smoothstep(0.5, 1.0, px.x / cell), smoothstep((fh - wh) * 0.4, fh - wh, px.y)));
		a *= vec2(share(sw, sill, sill + wh), share(sw, sill + 0.06, sill + wh - 0.06));
		float h2 = mix(hash12(vec2(wf * 3.1 + seed * 7.0, strip * 1.7 + 11.0)), 0.5, smoothstep(0.1, 0.8, px.x));
		col = col * (1.0 - a.x) + acc * (a.x - a.y) + dark_glass(h2, wy, wh, px.y) * a.y;
	} else if (style == S_BRICK) {
		// running-bond bricks with a tone per brick, faint mortar; detail fades out with distance
		float fine = 1.0 - smoothstep(0.024, 0.07, max(px.x, px.y));
		float row = floor(v / 0.078);
		float bu = floor(u / 0.26 + mod(row, 2.0) * 0.5);
		if (fine > 0.0) {
			col = wall * mix(1.0, 0.84 + 0.28 * hash12(vec2(bu + seed * 91.0, row)), fine);
			// upright joints of the even and odd rows, by their share in the pixel
			float joints = mix(lines(fu, 0.0, 0.26, 0.005 + bold.x), lines(fu, 0.13, 0.26, 0.005 + bold.x),
				share(wrap(fv, 0.0, 0.156, 1e6), 0.078, 0.156));
			col = mix(col, vec3(0.42, 0.36, 0.33), either(lines(fv, 0.0, 0.078, 0.005 + bold.y), joints) * fine * 0.6);
		}
		// decorative columns of lighter bricks on some piers
		float kp = floor(uu / bay + 0.5);
		float hp = step(0.68, hash12(vec2(kp + seed * 5.0, 41.0)));
		float deco = mix(cover(fu, margin + kp * bay - 0.26, margin + kp * bay + 0.26) * hp, 0.32 * 0.52 / bay, smoothstep(0.5, 1.0, px.x / bay));
		col = mix(col, mix(wall, vec3(0.86, 0.72, 0.6), 0.4), deco * mix(0.25, mod(bu + row, 2.0), fine) * in_floors);
		// windows: three sizes, jittered inside the bay; tall ones are French balconies with a black rail
		bool ground_floor = wf < 0.5 && street;
		float tall = fh - 0.55;
		vec4 b = vec4(share(sw, sill, sill + wh), share(sw, sill + 0.06, sill + wh - 0.06),
			share(sw, 0.12, 0.12 + tall), share(sw, 0.18, 0.06 + tall));
		vec4 a = vec4(0.0);     // window, glass, rail, glass of tall windows
		float k = bi;
		for (int i = 0; i < 2; i++) {
			if (k > -0.5 && k < nb - 0.5) {
				float hw = hash12(vec2(k + seed * 37.0, wf * 2.3 + 1.0));
				float kind = hw < 0.1 ? 0.0 : (hw < 0.38 ? 1.0 : (hw < 0.78 ? 2.0 : 3.0));
				if (ground_floor) {
					kind = hw < 0.5 ? 3.0 : 2.0;
				}
				float hwid = kind < 1.5 ? 0.425 : (kind < 2.5 ? 0.725 : 0.65);
				float c = margin + (k + 0.5) * bay
					+ (hash12(vec2(k * 3.1 + seed, wf + 19.0)) - 0.5) * max(bay - 2.0 * hwid - 0.6, 0.0);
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
		float high = a.w / max(a.y, 1e-4);
		float h2 = mix(hash12(vec2(wf * 3.1 + seed * 7.0, bi * 1.7 + 11.0)), 0.5, max(lost, smoothstep(0.2, 0.6, px.x)));
		vec3 gc = mix(dark_glass(h2, wy, wh, px.y), dark_glass(h2, wy + sill - 0.12, tall, px.y), high);
		col = col * (1.0 - a.x) + acc * (a.x - a.y) + gc * a.y;
		col = mix(col, acc * 0.6, a.z);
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
	if (street && gf != GF_DARK && style != S_CURTAIN) {
		col = mix(col, plc, cover(fv, 0.0, plinth));
	}
	if (style != S_CURTAIN && style != S_PYLON) {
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
