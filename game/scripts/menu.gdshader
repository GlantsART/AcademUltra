shader_type canvas_item;
// The poster. The title is ice; each of the six buttons freezes when it is chosen (frost[row] 0..1).
// The artwork has five buttons. One more row stands above them: the captions of the first two moved up by a row,
// and the third row, free now, takes its caption from "word".
uniform float frost[6];
uniform bool saved = false;
uniform sampler2D yard : source_color, filter_linear;
// The poster itself, read raw for the masks (same image as TEXTURE).
uniform sampler2D art : filter_linear;
uniform sampler2D word : filter_linear;

const vec2 SIZE = vec2(1672., 941.);
const int ROWS = 6;
const float TOP = 296.;   // the middle line of the first row
const float STEP = 102.;
const vec3 SNOW = vec3(.949, .980, 1.);
const vec3 FROST = vec3(.788, .925, 1.);
const vec3 ICE = vec3(.361, .769, .961);
const vec3 DEEP = vec3(.110, .373, .620);
const vec3 INK = vec3(.039, .071, .125);
const vec3 DIM = vec3(.561, .651, .741);
const vec3 REST = vec3(.032, .050, .088);
const vec3 OUTLINE = vec3(.020, .040, .090);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), u.x), mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), u.x), u.y);
}

// x: distance to the nearest cell, y: to the second, z: random value of that cell.
vec3 voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 9.;
	float d2 = 9.;
	float id = 0.;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vec2(hash(n + g), hash(n + g + 17.3));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash(n + g + 5.1);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2), id);
}

// Frozen paint: dark ice under the letters, facets, cracks and a ragged frost front.
// depth: 0 at the edge .. 1 inside; vert: 0 top .. 1 bottom; returns rgb and the frozen share in a.
vec4 ice_body(vec2 p, float vert, float depth, float fr) {
	float n = vnoise(p / 13.) * .6 + vnoise(p / 5.) * .4;
	float front = fr * 1.6 - .3 + (n - .5) * .5;
	float ice = 1. - smoothstep(front - .03, front + .03, depth);
	vec3 body = mix(DEEP * .8, ICE, smoothstep(.45, 1., vert));
	vec3 facet = voronoi(p / 36.);
	body *= .88 + .2 * facet.z;
	body = mix(body, FROST, (1. - smoothstep(0., .05, facet.y - facet.x)) * .55);
	vec3 crystal = voronoi(p / 7.);
	float rim = 1. - smoothstep(0., .12, abs(depth - front));
	body = mix(body, SNOW, rim * (.55 + .45 * step(.5, crystal.z)));
	body = mix(body, FROST, (1. - smoothstep(0., .35, depth)) * .5);
	return vec4(body, ice);
}

// Scarlet lettering as coverage. Red must beat green and blue by far, so the orange windows stay.
float scarlet(vec2 uv) {
	vec4 s = texture(art, uv);
	return clamp((s.r - 1.8 * max(s.g, s.b) - .06) / .6, 0., 1.);
}

// The thin scarlet fringe of the artwork's red paint loses its red; the orange windows (green well above blue) keep it.
vec3 unred(vec3 c) {
	return c.r - c.g > 2. * (c.g - c.b) + .015 ? vec3(min(c.r, max(c.g, c.b)), c.g, c.b) : c;
}

vec3 title_ice(vec2 p, vec3 base, vec2 uv) {
	float cov = scarlet(uv);
	vec2 o = vec2(2.) / SIZE;
	float hi = clamp(cov - scarlet(uv - o), 0., 1.);
	float lo = clamp(cov - scarlet(uv + o), 0., 1.);
	float shade = scarlet(uv - vec2(3., 4.) / SIZE) * (1. - cov);
	vec3 bg = unred(base);
	if (cov + shade > 0.) {
		bg = vec3(min(base.r, max(base.g, base.b)), base.g, base.b);
		bg = mix(bg, INK * .4, shade * .85);
	}
	float t = clamp((p.y - 8.) / 122., 0., 1.);
	vec3 fill = mix(SNOW, ICE, smoothstep(0., .45, t));
	fill = mix(fill, DEEP, smoothstep(.55, 1., t));
	vec3 facet = voronoi(p / 30.);
	fill *= .9 + .18 * facet.z;
	fill = mix(fill, FROST, (1. - smoothstep(0., .07, facet.y - facet.x)) * .6);
	// a slow glint crosses the title now and then
	float ph = fract(TIME / 6.);
	float q = (p.x - (ph / .35 * 2000. - 200.) - .35 * (p.y - 60.)) / 14.;
	fill = mix(fill, SNOW, step(ph, .35) * exp(-q * q) * .85);
	fill = mix(fill, FROST, hi * .75);
	fill = mix(fill, DEEP * .6, lo * .7);
	return mix(bg, fill, cov);
}

float row_width(int r) {
	return r == 3 ? 362. : (r == 5 ? 327. : 440.);
}

// Red-stroke mask of row r at poster point q: every row takes the shape of the first stroke.
// The stroke ends at its own width: beyond it the poster is the backpack, the boots, the snow.
float stroke_at(vec2 q, int r) {
	float w = row_width(r);
	float x = q.x * 440. / w;
	float m = smoothstep(.12, .83, texture(art, vec2(x, q.y - float(r - 1) * STEP) / SIZE).r);
	return m * (1. - smoothstep(w + 2., w + 8., q.x)) * smoothstep(-2., 2., q.x);
}

// About 0 at the stroke edge, 1 deep inside.
float depth_at(vec2 q, int r) {
	float d = 0.;
	for (int k = 1; k <= 4; k++) {
		float rad = 6. * float(k);
		float m = 1.;
		for (int a = 0; a < 6; a++) {
			float an = float(a) * 1.0472;
			m = min(m, stroke_at(q + rad * vec2(cos(an), sin(an)), r));
		}
		d += m;
	}
	return d * .25;
}

// An icicle hanging from the lower edge of row r: x = coverage, y = 0 at the root .. 1 at the tip.
vec2 icicle_at(vec2 q, int r) {
	if (r < 0) {
		return vec2(0.);
	}
	if (frost[r] < .6) {
		return vec2(0.);
	}
	float cy = TOP + float(r) * STEP;
	float cell = 22.;
	float id = floor(q.x / cell);
	float h = hash(vec2(id, float(r) + .5));
	float root = (id + .25 + .5 * hash(vec2(id, 7.3 + float(r)))) * cell;
	if (stroke_at(vec2(root, cy + 36.), r) < .5) {
		return vec2(0.);
	}
	float len = max((4. + 12. * h) * smoothstep(.6, 1., frost[r]), 1e-3);
	float t = q.y - (cy + 36.);
	if (t < 0. || t > len) {
		return vec2(0.);
	}
	float tn = t / len;
	float w = mix(2.4, .4, tn) * (.8 + .4 * h);
	float dx = abs(q.x - root) - w;
	return vec2(1. - smoothstep(-.2, .6, dx), tn);
}

// Coverage of the caption of row r at poster point q; low, high: how bright its letters are in the artwork.
float glyph(vec2 q, int r, float low, float high) {
	if (r == 2) {
		return texture(word, vec2(q.x / 440., (q.y - TOP - 2. * STEP) / 88. + .5)).r;
	}
	return smoothstep(low, high, texture(art, (r < 2 ? q + vec2(0., STEP) : q) / SIZE).g);
}

void fragment() {
	vec2 p = UV * SIZE;
	vec4 c = texture(TEXTURE, UV);
	// Keep the original UI, title and shooter. The crowd is drawn separately.
	float blend = smoothstep(935., 985., p.x) * smoothstep(144., 218., p.y);
	c = mix(c, texture(yard, UV), blend);
	if (p.y < 156. && p.x > 150. && p.x < 1580.) {
		c.rgb = title_ice(p, c.rgb, UV);
	}
	if (p.x < 470. && p.y > 238. && p.y < 880.) {
		int row = clamp(int((p.y - TOP + 51.) / STEP), 0, ROWS - 1);
		float cy = TOP + float(row) * STEP;
		float dy = p.y - cy;
		float width = row_width(row);
		float stroke = stroke_at(p, row);
		float fr = frost[row];
		float letters = row == 1 ? glyph(p, 1, .18, .41) : glyph(p, row, .14, .92);
		if (row == 1) {
			// Neutralise the baked scarlet fringe, including antialiased edges.
			c.rgb = unred(mix(c.rgb, vec3(.025), smoothstep(.03, .32, c.r - c.b)));
		}
		if (stroke > .001) {
			vec3 paint = REST;
			if (fr > .001) {
				float depth = depth_at(p, row);
				vec4 b = ice_body(p, (dy + 42.) / 84., depth, fr);
				paint = mix(REST, b.rgb, b.a);
				// frost cap on the top edge
				float cap_y = cy - 42. + smoothstep(.3, 1., fr) * (3. + 8. * vnoise(vec2(p.x / 19., float(row) * 5.)));
				vec3 cap = mix(SNOW, ICE, smoothstep(cap_y - 2.5, cap_y - .5, p.y));
				paint = mix(paint, cap, 1. - smoothstep(cap_y - .5, cap_y + .5, p.y));
				// a slow glint over the ice
				float ph = fract(TIME / 5. + float(row) * .37);
				float q = (p.x - (30. + ph / .3 * width) - .3 * dy) / 9.;
				paint = mix(paint, SNOW, step(ph, .3) * exp(-q * q) * b.a * .6);
			}
			c.rgb = mix(c.rgb, paint, stroke);
			float halo = max(max(glyph(p + vec2(2.5, 0.), row, .14, .92), glyph(p - vec2(2.5, 0.), row, .14, .92)),
				max(glyph(p + vec2(0., 2.5), row, .14, .92), glyph(p - vec2(0., 2.5), row, .14, .92)));
			// dark blue outline around the letters
			c.rgb = mix(c.rgb, OUTLINE, clamp(halo - letters, 0., 1.) * stroke * .85);
		}
		if (abs(dy) < 25. && p.x > 63. && p.x < width - 42.) {
			vec3 type_color = row == 1 && !saved ? DIM : SNOW;
			c.rgb = mix(c.rgb, type_color, letters);
		}
		// icicles of this row and of the row above, they may hang into the gap between buttons
		vec2 ic = icicle_at(p, row);
		vec2 up = icicle_at(p, row - 1);
		if (up.x > ic.x) {
			ic = up;
		}
		if (ic.x > 0.) {
			vec3 icol = mix(DEEP, ICE, smoothstep(0., .7, ic.y));
			icol = mix(icol, SNOW, smoothstep(.7, 1., ic.y) * .7);
			c.rgb = mix(c.rgb, icol, ic.x);
		}
	}
	COLOR = c;
}
