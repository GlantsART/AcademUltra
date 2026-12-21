shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, depth_test_disabled;

// The camera, the destruction front and this volume all use the same clock.
// Lengths below are in district radii; the city itself is still drawn at full resolution.
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler3D turbulence : repeat_enable, filter_linear;
uniform sampler3D billows : repeat_enable, filter_linear;
uniform vec3 center;
uniform float radius;
uniform float age = -3.0;
uniform float wave;
uniform vec3 plume; // height of the core, horizontal radius, transition from ball to vortex
// Baked plume (EndingSequence.BAKED_ATLAS): each layer holds colour c / (1 + c) in RGB and opacity in A,
// cropped to bake_crop of a frame rendered from the pose of that layer (bake_poses, one column per layer).
// The script blends layers bake_layers.x and .y by bake_mix. bake_pass > 0 renders the layers instead: 1 colour, 2 opacity.
uniform int bake_pass = 0;
uniform bool use_baked = false;
uniform sampler2DArray bake_atlas : filter_linear, repeat_disable;
uniform sampler2D bake_poses : filter_nearest, repeat_disable;
uniform vec4 bake_crop = vec4(0.0, 0.0, 1.0, 1.0);
uniform ivec2 bake_layers;
uniform float bake_mix;
uniform float bake_aspect = 1.7777778;

const vec3 SUN = vec3(0.587, 0.407, -0.700);
const vec3 AMBER = vec3(1.0, 0.31, 0.062);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float grain(vec3 p) {
	return textureLod(turbulence, p, 0.0).r - 0.5;
}

float sq(float x) {
	return x * x;
}

// A warm horizon seen through ice haze. Fade out the farthest ridges in the
// same air as the sky, keeping the snow and the silhouettes in town distinct.
vec3 winter_sky(vec3 ray) {
	float glare = pow(max(dot(ray, SUN), 0.0), 5.0);
	vec3 horizon = vec3(0.47, 0.64, 0.89) + glare * vec3(0.78, 0.42, 0.21);
	vec3 sky = mix(horizon, vec3(0.023, 0.098, 0.25), smoothstep(-0.04, 0.45, ray.y));
	if (ray.y > 0.0) {
		vec3 uv = ray.xzy / (ray.y + 0.13);
		float streaks = grain(uv * vec3(0.12, 0.21, 0.2))
				+ 0.42 * grain(uv * vec3(0.4, 0.63, 0.5));
		sky += (0.075 + 0.29 * glare) * smoothstep(-0.09, 0.26, streaks) * smoothstep(0.0, 0.13, ray.y);
	}
	return sky + glare * glare * vec3(0.89, 0.55, 0.26);
}

// Turbulent density field. The outer part of the rising fireball rolls down
// and back under itself. Below it, material feeds the column from the ground.
// Returns signed thickness, eddies, and the amount of incandescent material.
vec3 cloud_field(vec3 p, bool shadow) {
	float rise = plume.x;
	float size = plume.y;
	float roll = plume.z;
	p.x -= 0.067 * sq(p.y) * roll;
	vec3 q = (p - vec3(0.0, rise, 0.0)) / size;
	float r = length(q.xz);
	float cap = 1.0 - length(vec2(r * (1.0 + 0.21 * roll), (q.y - 0.115 * roll) * (1.0 + 0.84 * roll)));
	float rim = 0.45 - length(vec2(r - 0.675, (q.y - 0.015) * 1.16));
	cap = mix(cap, max(cap, rim), roll);
	float waist = 0.224 + 0.32 * exp(-p.y * 6.0) + 0.17 * smoothstep(-0.9, -0.26, q.y);
	float stem = min((waist - r) * 1.65, -q.y);
	float skirt = 0.61 - length(vec2(r * 0.52, p.y * 2.58 / size));
	float body = max(cap, max(stem, skirt));
	if (body < -0.64) {
		return vec3(body, 0.0, 0.0);
	}

	// Advect the centre upward and the rim downward without collapsing the
	// lateral coordinates at the outer edge of the vortex.
	vec3 flow = q;
	float edge = smoothstep(0.10, 1.0, r) * smoothstep(-1.05, -0.2, q.y);
	float base = 1.0 - smoothstep(-1.04, -0.52, q.y);
	flow.y += age * (0.108 * edge - 0.094);
	flow.xz *= 1.0 - 0.21 * roll * clamp(q.y, -0.65, 0.8);
	// Dust spreads mainly along the surface rather than following the cap upward.
	flow.xz *= 1.0 + base * 0.21;
	vec3 uv = flow * 0.274 + vec3(0.13, 0.42, 0.76);
	float coarse = grain(uv);
	float lobe = 0.47 - textureLod(billows, uv * 1.42 + coarse * 0.039, 0.0).r;
	float curls = (0.58 + 0.18 * base) * coarse + (0.65 - 0.14 * base) * lobe;
	if (shadow) {
		return vec3(body + curls, 0.0, 0.0);
	}
	float detail = grain(uv * 3.02 + vec3(coarse * 0.19, -age * 0.041, lobe * 0.12));
	curls += 0.39 * detail + 0.19 * grain(q * 2.63 + detail * 0.14 - age * 0.06);
	curls *= 1.0 - smoothstep(1.13, 1.66, r);
	float heat = smoothstep(-0.24, 0.13, cap) + 0.28 * smoothstep(-0.15, 0.24, stem);
	return vec3(body + curls, curls + 0.64 * detail + 0.38 * coarse, min(heat, 1.0));
}

float sunlight(vec3 p) {
	// Two taps toward the sun resolve billow shadows at different scales.
	float h = (p.y - plume.x) / plume.y;
	float tap = plume.y * mix(0.63, 1.0, smoothstep(-1.04, -0.52, h));
	float near_d = cloud_field(p + SUN * (0.074 * tap), false).x;
	float far_d = cloud_field(p + SUN * (0.32 * tap), true).x;
	float light = exp(-13.0 * max(near_d + 0.044, 0.0) - 8.0 * max(far_d + 0.08, 0.0));
	return light * (0.26 + 0.74 * smoothstep(0.0, 0.31, p.y / plume.y));
}

vec3 radiance(vec3 p, vec3 field, float light) {
	float up = smoothstep(-0.5, 0.6, (p.y - plume.x) / plume.y);
	vec3 ash = mix(vec3(0.026, 0.022, 0.024), vec3(0.086, 0.084, 0.092), up);
	ash += mix(vec3(0.25, 0.205, 0.18), vec3(1.19, 1.0, 0.83), up) * light;

	// Uneven cooling opens dark seams on top first; the underside glows through
	// them for several seconds after the overexposed white core has gone.
	float heat = 1.36 - 0.119 * age - 0.59 * up - 1.08 * field.y + 0.74 * field.x;
	heat -= 0.88 * (1.0 - field.z);
	heat = max(heat, 0.0);
	float heat3 = heat * sq(heat);
	vec3 fire = vec3(5.8 * heat3, 1.28 * heat3 * sq(heat), 0.071 * heat3 * sq(heat3));
	float afterglow = exp(-max(age - 1.5, 0.0) * 0.51);
	return ash * (1.0 - 0.68 * afterglow) + fire * (1.0 + 5.0 * exp(-age * 1.95))
			+ AMBER * afterglow * (1.0 - up) * 0.1;
}

// Intersect a finite cylinder first. March only the interval between the
// entrance and the nearest building or hillside, integrating front to back.
// Returns the emitted light and the remaining transmittance.
vec4 march_plume(vec3 eye, vec3 ray, float limit, float jitter) {
	float bound = 1.57 * plume.y + 0.13 * plume.z;
	float a = dot(ray.xz, ray.xz);
	float b = dot(eye.xz, ray.xz);
	float det = b * b - a * (dot(eye.xz, eye.xz) - bound * bound);
	if (det <= 0.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	float t = max(0.0, (-b - sqrt(det)) / a);
	float end = min(limit, (-b + sqrt(det)) / a);
	float top = plume.x + plume.y * (1.45 - 0.47 * plume.z);
	vec2 slab = (vec2(0.0, top) - eye.y) / (abs(ray.y) < 0.00001 ? 0.00001 : ray.y);
	t = max(t, min(slab.x, slab.y));
	end = min(end, max(slab.x, slab.y));
	float dt = plume.y * 0.03;
	t += dt * jitter;
	vec3 sum = vec3(0.0);
	float transmittance = 1.0;
	float light = 1.0;
	for (int i = 0; i < 72; i++) {
		if (t > end || transmittance < 0.012) {
			break;
		}
		vec3 p = eye + ray * t;
		vec3 field = cloud_field(p, false);
		if (field.x > -0.055) {
			float density = smoothstep(-0.055, 0.16, field.x) * smoothstep(0.0, 2.0 * dt, limit - t);
			float alpha = 1.0 - exp(-density * mix(0.48, 1.10, smoothstep(0.0, 0.44, p.y / plume.y)));
			// Reuse the last shadow estimate deep inside an opaque billow.
			if (transmittance > 0.34) {
				light = sunlight(p);
			}
			sum += transmittance * alpha * radiance(p, field, light);
			transmittance *= 1.0 - alpha;
		}
		// Skip empty space away from the turbulent boundary.
		t += max(dt, (-field.x - 0.12) * 0.19 * plume.y);
	}
	return vec4(sum, transmittance);
}

float to_linear(float c) {
	return c * (c * (c * 0.305306 + 0.682171) + 0.012523);
}

// One baked layer, rendered from the pose stored in its column. Rays are reprojected through the point
// where they pass the plume axis, so the camera shake and any screen aspect line up with the bake.
vec4 baked_layer(int k, vec3 eye, vec3 ray) {
	vec3 bx = texelFetch(bake_poses, ivec2(k, 0), 0).xyz;
	vec3 by = texelFetch(bake_poses, ivec2(k, 1), 0).xyz;
	vec3 bz = texelFetch(bake_poses, ivec2(k, 2), 0).xyz;
	vec4 from = texelFetch(bake_poses, ivec2(k, 3), 0);
	float a = dot(ray.xz, ray.xz);
	float along = a > 1e-6 ? max(-dot(eye.xz, ray.xz) / a, 0.05) : 1.0;
	vec3 d = eye + ray * along - from.xyz;
	vec3 c = vec3(dot(d, bx), dot(d, by), dot(d, bz));
	if (c.z > -1e-4) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec2 ndc = c.xy / (-c.z * from.w);
	vec2 uv = (vec2(0.5 + 0.5 * ndc.x / bake_aspect, 0.5 - 0.5 * ndc.y) - bake_crop.xy) / bake_crop.zw;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);  // the crop has an empty margin, so this edge is invisible
	}
	vec4 code = textureLod(bake_atlas, vec3(uv, float(k)), 0.0);
	vec3 glow = vec3(to_linear(code.r), to_linear(code.g), to_linear(code.b));
	return vec4(glow / max(1.0 - glow, vec3(0.02)), 1.0 - clamp(to_linear(code.a), 0.0, 1.0));
}

vec4 baked_plume(vec3 eye, vec3 ray) {
	vec4 a = baked_layer(bake_layers.x, eye, ray);
	return bake_mix > 0.0 ? mix(a, baked_layer(bake_layers.y, eye, ray), bake_mix) : a;
}

// Offline: four jittered marches per pixel, so the bake carries no dither noise.
vec4 bake_layer(vec3 eye, vec3 ray, float limit) {
	vec4 m = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		m += march_plume(eye, ray, limit, (float(i) + 0.5) / 4.0);
	}
	m *= 0.25;
	return bake_pass == 1 ? vec4(m.rgb / (1.0 + m.rgb), 1.0) : vec4(vec3(1.0 - m.a), 1.0);
}

// The pressure front sweeps snow off the surface and leaves a slower, dirty
// cloud behind. Intersections use the same radius as the collapsing buildings.
vec3 ground_wave(vec3 scene, vec3 p, vec3 ray, float jitter) {
	float d = length(p.xz);
	float grit = grain(p * 0.55) + 0.38 * grain(p * 2.4);
	float lag = wave - d + 0.046 * grit;
	float passed = smoothstep(-0.03, 0.09, lag);
	float burn = passed * (1.0 - smoothstep(0.86, 1.64, d + grit * 0.41));
	scene *= mix(vec3(1.0), vec3(0.055, 0.045, 0.038), burn);
	// Tiny, stationary pockets of fire show through the drifting ash.
	float fuel = grain(p * 4.8) + grit * 0.56;
	float embers = smoothstep(0.21, 0.43, fuel) * smoothstep(0.21, 0.8, lag);
	scene += vec3(2.8, 0.42, 0.035) * sq(embers) * sq(burn);
	vec2 to_cap = p.xz + SUN.xz * max(plume.x - p.y, 0.0) / SUN.y;
	to_cap.x -= 0.067 * sq(plume.x) * plume.z;
	float shade = 1.0 - smoothstep(0.55, 1.48, length(to_cap) / plume.y + grit * 0.35);
	scene *= 1.0 - 0.48 * shade * plume.z;
	float falloff = 1.0 / (0.14 + dot(p, p) + sq(plume.x));
	float warmth = (4.8 * exp(-age * 0.84) + 0.23 * exp(-age * 0.2)) * falloff;
	scene += (scene + 0.18) * AMBER * warmth;
	float strength = smoothstep(0.0, 0.36, age) * (1.0 - smoothstep(2.2, 4.9, age));
	if (strength > 0.0 && abs(lag) < 1.4) {
		// Look through a shallow layer above the local terrain. A ragged wall
		// of thrown-up snow follows the much thinner condensation front.
		float path = 0.19 / max(-ray.y, 0.22);
		float dust = 0.0;
		for (int i = 0; i < 9; i++) {
			float h = (float(i) + jitter) / 9.0;
			vec3 q = p - ray * path * h;
			float r = length(q.xz);
			float trail = wave - r - 0.12 * age;
			vec3 uv = q * (1.0 - 0.56 * wave / max(r, 0.1)) * 0.89;
			uv.y = h * 0.19 - age * 0.12;
			float eddy = grain(uv) + 0.45 * grain(q * 1.65 - age * 0.06);
			float body = 0.46 - h - sq(trail / (0.19 + 0.046 * age));
			dust += smoothstep(-0.22, 0.22, body + 1.8 * eddy);
		}
		vec3 snow = vec3(1.12, 1.10, 1.06) + AMBER * warmth;
		float front = exp(-sq(lag * 41.0));
		scene += snow * front * strength * (0.48 + grit);
		scene = mix(scene, snow * (1.09 - dust * 0.095), strength * (1.0 - exp(-dust * path)));
	}
	return scene;
}

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, mix(CLIP_SPACE_FAR, 1.0, depth));
	vec4 pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 offset = mat3(INV_VIEW_MATRIX) * (pos.xyz / pos.w);
	float distance_m = length(offset);
	vec3 ray = offset / distance_m;
	vec3 eye = (CAMERA_POSITION_WORLD - center) / radius;
	vec3 surface = eye + offset / radius;
	vec2 screen = SCREEN_UV;
	if (age > 0.0 && age < 4.9) {
		float range = length(surface.xz);
		float pulse = exp(-sq((wave - range) * 25.0)) * (1.0 - smoothstep(2.4, 4.9, age));
		vec3 radial = mat3(VIEW_MATRIX) * vec3(surface.x, 0.0, surface.z) / max(range, 0.01);
		screen -= radial.xy * vec2(0.005, -0.008) * pulse;
	}
	vec3 scene = textureLod(scene_color, screen, 0.0).rgb;
	// Compatibility reads a display-encoded buffer. Mix the flash and ash
	// with the snow in linear light on every renderer.
	if (OUTPUT_IS_SRGB) {
		scene = scene * (scene * (scene * 0.305306 + 0.682171) + 0.012523);
	}
	scene *= vec3(0.91, 0.94, 0.99);
	vec3 sky = winter_sky(ray);
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
	if (age > 0.0 && distance_m < 6000.0) {
		scene = ground_wave(scene, surface, ray, jitter);
	}
	float haze = smoothstep(1.75, 11.65, distance_m / radius);
	scene = mix(scene, sky, haze);
	if (age > 0.0) {
		// Brief optical bloom, followed by the exposure recovering more slowly.
		float flash = exp(-age * 12.0);
		float exposure = 0.78 - 0.68 * exp(-age * 0.43);
		scene *= exposure;
		vec4 cloud = vec4(0.0, 0.0, 0.0, 1.0);
		if (use_baked) {
			cloud = baked_plume(eye, ray);
		} else if (bake_pass == 0) {
			cloud = march_plume(eye, ray, distance_m / radius, jitter);
		}
		scene = cloud.rgb + scene * cloud.a;
		vec3 core = vec3(0.0, plume.x, 0.0) - eye;
		float halo = length(cross(ray, core)) / (plume.y + 0.09);
		scene += AMBER * exp(-1.35 * halo * halo) * 2.4 * exp(-age * 1.1);
		scene += flash * vec3(32.0, 25.0, 16.0);
	}
	vec2 corner = SCREEN_UV - 0.5;
	scene *= 1.0 - 0.48 * dot(corner, corner);
	if (OUTPUT_IS_SRGB) {
		// Roll off highlights before writing to the non-HDR framebuffer.
		vec3 bright = max(scene - 0.5, vec3(0.0));
		scene = min(scene, vec3(0.5)) + bright / (1.0 + 2.0 * bright);
		scene = max(1.055 * pow(max(scene, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
	}
	ALBEDO = scene;
	if (bake_pass > 0) {
		ALBEDO = age > 0.0 ? bake_layer(eye, ray, distance_m / radius).rgb : vec3(0.0);
	}
	ALPHA = 1.0;
}
