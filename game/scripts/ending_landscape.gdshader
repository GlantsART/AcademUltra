shader_type spatial;

// Red carries the stand density used to plant the trees. Green replaces
// progressively smaller crowns with filtered canopy colour on the hills.

uniform vec4 snow_color : source_color = vec4(0.925, 0.941, 0.965, 1.0);  // #ecf0f6
uniform vec4 taiga_color : source_color = vec4(0.165, 0.265, 0.238, 1.0);
uniform vec4 rock_color : source_color = vec4(0.30, 0.32, 0.36, 1.0);
uniform vec4 hollow_tint : source_color = vec4(0.72, 0.80, 0.92, 1.0);
uniform vec4 ground_rect;

varying float v_forest;
varying float v_canopy_lod;
varying vec3 v_pos;
varying vec3 v_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	v_forest = COLOR.r;
	v_canopy_lod = COLOR.g;
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec2 xz = v_pos.xz;
	if (xz.x >= ground_rect.x && xz.y >= ground_rect.y &&
			xz.x <= ground_rect.z && xz.y <= ground_rect.w) {
		discard;
	}
	// Keep the average shade as individual trees become smaller than a pixel.
	// Rotate the smaller patterns so they don't follow the terrain grid.
	float footprint = length(fwidth(xz));
	float broad = vnoise(xz / 135.0) - 0.5;
	vec2 uv = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * xz;
	float clump = (vnoise(uv / 23.0) - 0.5) * (1.0 - smoothstep(12.0, 54.0, footprint));
	float tips = (vnoise(xz / 5.0) - 0.5) * (1.0 - smoothstep(3.0, 15.0, footprint));
	float density = v_forest + 0.27 * broad + 0.48 * clump + 0.82 * tips;
	float trees = clamp(density, 0.0, 1.0) * smoothstep(0.0, 0.3, v_forest);
	vec3 snow = snow_color.rgb * (0.985 + 0.03 * broad);
	vec3 col = mix(snow, taiga_color.rgb, 0.92 * trees * v_canopy_lod);

	// обнажения на крутых склонах и синева в лощинах
	float steep = 1.0 - clamp(normalize(v_nrm).y, 0.0, 1.0);
	col = mix(col, rock_color.rgb, smoothstep(0.35, 0.65, steep) * 0.7);
	float low = 1.0 - smoothstep(-30.0, -8.0, v_pos.y);
	col = mix(col, col * hollow_tint.rgb, low * 0.35);

	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
}
