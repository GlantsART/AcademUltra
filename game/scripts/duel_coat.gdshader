shader_type spatial;
// The champion's coat below the belt. Its front lies on the thighs (duel_rig.gd), so a bent or
// kicking leg lifts the cloth instead of coming through it.
render_mode cull_disabled;

uniform vec3 hip_l;     // both ends of the thighs, in the mesh's own space
uniform vec3 knee_l;
uniform vec3 hip_r;
uniform vec3 knee_r;
uniform float roughness_value = 0.82;

const float LEG = 0.088;                  // half a thigh and the cloth
const vec2 HEM = vec2(0.235, 0.150);      // the coat as it is modelled, seen from above
const float MIDDLE = 0.012;

vec3 lifted(vec3 v, vec3 hip, vec3 knee) {
	float down = max(hip.y - v.y, 0.0);
	vec3 dir = normalize(knee - hip);
	vec2 to = normalize(dir.xz + vec2(0.0, -0.08));   // where the leg goes
	vec3 out_dir = normalize(vec3(-dir.y * to.x, length(dir.xz), -dir.y * to.y));
	vec3 on_leg = hip + dir * down + out_dir * LEG;
	// The place on the untouched coat straight in front of this leg.
	vec2 p = (hip.xz - vec2(0.0, MIDDLE)) / HEM;
	vec2 q = to / HEM;
	float k = dot(p, q) / dot(q, q);
	float ahead = -k + sqrt(max(k * k - (dot(p, p) - 1.0) / dot(q, q), 0.0));
	vec3 move = on_leg - vec3(hip.x + to.x * ahead, v.y, hip.z + to.y * ahead);
	vec2 from_leg = v.xz - hip.xz;
	float near_leg = 1.0 - smoothstep(0.08, 0.27, abs(from_leg.x * to.y - from_leg.y * to.x));
	float front = smoothstep(-0.09, 0.08, dot(from_leg, to));
	return dot(move, out_dir) > 0.0 ? move * near_leg * front * smoothstep(0.0, 0.05, down) : vec3(0.0);
}

void vertex() {
	vec3 a = lifted(VERTEX, hip_l, knee_l);
	vec3 b = lifted(VERTEX, hip_r, knee_r);
	VERTEX += dot(a, a) > dot(b, b) ? a : b;
}

void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = roughness_value;
	// Flat facets of the bent cloth.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
}
