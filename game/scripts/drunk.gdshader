shader_type canvas_item;
// Drunk view (stage 5, the cider in Co.Mein): the edges of the screen blur and swim, a ghost copy of the picture
// drifts off to the side, the corners darken. amount 0 = sober (the layer is hidden then), 1 = drunk.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
uniform float t = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;   // width / height
	float r = length(vec2(c.x * aspect, c.y)) / (0.5 * length(vec2(aspect, 1.0)));   // 0 centre, 1 corner
	float edge = smoothstep(0.22, 0.92, r);
	float a = clamp(amount, 0.0, 1.0);
	// the picture swims, more at the edges
	vec2 swim = vec2(sin(t * 1.13 + uv.y * 7.0), cos(t * 0.87 + uv.x * 6.0)) * 0.0045 * a * (0.35 + edge);
	// double vision: a ghost copy slides off to the side and back
	vec2 ghost = vec2(0.011 + 0.013 * sin(t * 0.61), 0.006 * sin(t * 0.43 + 1.3)) * a * (0.2 + edge);
	float lod = edge * 4.2 * a;
	vec3 base = textureLod(screen_tex, uv + swim, lod).rgb;
	vec3 shade = textureLod(screen_tex, uv + swim + ghost, lod + 0.6).rgb;
	vec3 col = mix(base, shade, a * (0.16 + 0.26 * edge));   // the middle stays readable: he can still aim
	// warm and a little washed out, the corners darker
	col = mix(col, col * vec3(1.07, 0.99, 0.88) + vec3(0.02, 0.01, 0.0), a * 0.55);
	col *= 1.0 - edge * edge * 0.5 * a;
	COLOR = vec4(col, 1.0);
}
