// Lighting of things held in front of the camera. The world's shadow map is not used: walking under trees, the
// shadows of single branches switched the whole gun between full sun and shade several times a second. Instead
// Weapons fades view_sun between sunlit (1) and the shade of a building or a cellar (0).
global uniform float view_sun;

void light() {
	vec3 l = LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? view_sun : 1.0) * max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += l / PI;
	// GGX, as in the standard material
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, h), 0.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.002);
	float d = ndh * ndh * (a * a - 1.0) + 1.0;
	float ldh = max(dot(LIGHT, h), 0.1);
	vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
	SPECULAR_LIGHT += l * f0 * a * a / (PI * d * d * ldh * ldh * (a * 4.0 + 2.0));
}