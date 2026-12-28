shader_type canvas_item;
// A menu button that freezes over. The quad is larger than the button by "pad" on every side.
uniform vec2 size = vec2(318.0, 61.0);
uniform float pad = 24.0;
uniform float frost = 0.0;                      // 0 at rest .. 1 frozen
uniform vec4 plate = vec4(0.106, 0.165, 0.251, 1.0);

const vec3 SNOW = vec3(.949, .980, 1.);
const vec3 FROST = vec3(.788, .925, 1.);
const vec3 ICE = vec3(.361, .769, .961);
const vec3 DEEP = vec3(.110, .373, .620);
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

// Same frozen paint as menu.gdshader: depth 0 at the edge .. 1 inside, vert 0 top .. 1 bottom.
vec4 ice_body(vec2 p, float vert, float depth, float fr) {
	float n = vnoise(p / 13.) * .6 + vnoise(p / 5.) * .4;
	float front = fr * 1.6 - .3 + (n - .5) * .5;
	float ice = 1. - smoothstep(front - .03, front + .03, depth);
	vec3 body = mix(DEEP * .8, ICE, smoothstep(.45, 1., vert));
	vec3 facet = voronoi(p / 24.);
	body *= .88 + .2 * facet.z;
	body = mix(body, FROST, (1. - smoothstep(0., .05, facet.y - facet.x)) * .55);
	vec3 crystal = voronoi(p / 6.);
	float rim = 1. - smoothstep(0., .12, abs(depth - front));
	body = mix(body, SNOW, rim * (.55 + .45 * step(.5, crystal.z)));
	body = mix(body, FROST, (1. - smoothstep(0., .35, depth)) * .5);
	return vec4(body, ice);
}

void fragment() {
	vec2 p = UV * (size + 2.0 * pad) - pad;
	// the same torn parallelogram as the brush of the menu: slanted left and right edges
	float skew = min(size.y * 0.27, 44.0);
	float xl = skew * (1.0 - p.y / size.y) + (vnoise(vec2(p.y * 0.4, 1.7)) - 0.5) * 5.0;
	float xr = size.x - skew * p.y / size.y + (vnoise(vec2(p.y * 0.4, 5.1)) - 0.5) * 5.0;
	float yt = (vnoise(vec2(p.x * 0.09, 9.0)) - 0.5) * 4.0;
	float yb = size.y + (vnoise(vec2(p.x * 0.09, 14.0)) - 0.5) * 4.0;
	float sd = min(min(p.x - xl, xr - p.x), min(p.y - yt, yb - p.y));
	float body = smoothstep(-0.7, 0.7, sd);
	vec3 rgb = plate.rgb;
	if (frost > 0.001 && body > 0.001) {
		float depth = clamp(sd / (size.y * 0.5), 0.0, 1.0);
		vec4 b = ice_body(p, clamp(p.y / size.y, 0.0, 1.0), depth, frost);
		rgb = mix(plate.rgb, b.rgb, b.a);
		// snow cap on the top edge
		float cap_h = smoothstep(0.3, 1.0, frost) * (3.0 + 7.0 * vnoise(vec2(p.x / 11.0, 3.0)));
		float cap_y = yt + cap_h;
		vec3 cap = mix(SNOW, ICE, smoothstep(cap_y - 2.5, cap_y - 0.5, p.y));
		rgb = mix(rgb, cap, 1.0 - smoothstep(cap_y - 0.5, cap_y + 0.5, p.y));
		// a slow glint over the ice
		float ph = fract(TIME / 4.0);
		float q = (p.x - (ph / 0.3 * size.x - 20.0) - 0.3 * (p.y - size.y * 0.5)) / 8.0;
		rgb = mix(rgb, SNOW, step(ph, 0.3) * exp(-q * q) * b.a * 0.6);
	}
	float alpha = body * plate.a;
	// icicles hang from the lower edge, down into the pad
	if (frost > 0.6) {
		float cell = 19.0;
		float id = floor(p.x / cell);
		float h = hash(vec2(id, 2.2));
		float root = (id + 0.3 + 0.4 * hash(vec2(id, 4.4))) * cell;
		float len = min((4.0 + 12.0 * h) * smoothstep(0.6, 1.0, frost), pad - 2.0);
		if (root > 3.0 && root < size.x - skew - 3.0) {
			float t = p.y - (size.y - 3.0);
			if (t >= 0.0 && t <= len) {
				float tn = t / max(len, 1e-3);
				float w = mix(2.4, 0.4, tn) * (0.8 + 0.4 * h);
				float cov = 1.0 - smoothstep(-0.2, 0.6, abs(p.x - root) - w);
				vec3 icol = mix(DEEP, ICE, smoothstep(0.0, 0.7, tn));
				icol = mix(icol, SNOW, smoothstep(0.7, 1.0, tn) * 0.7);
				rgb = mix(rgb, icol, cov);
				alpha = max(alpha, cov);
			}
		}
	}
	COLOR = vec4(rgb, alpha);
}
