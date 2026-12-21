shader_type spatial;

// COLOR.r = forest_at (0..1). COLOR.g = полоса у края: 0 до 150 м (чистый белый как GroundMap), 1 от 450 м.

uniform vec4 snow_color : source_color = vec4(0.925, 0.941, 0.965, 1.0);  // #ecf0f6
uniform vec4 taiga_color : source_color = vec4(0.045, 0.075, 0.068, 1.0);
uniform vec4 shrub_color : source_color = vec4(0.42, 0.50, 0.50, 1.0);
uniform vec4 rock_color : source_color = vec4(0.30, 0.32, 0.36, 1.0);
uniform vec4 hollow_tint : source_color = vec4(0.72, 0.80, 0.92, 1.0);
uniform float crown_size = 7.0;       // м, шаг сетки крон (гаснет на дальнем плане)
uniform float crown_contrast = 0.6;

varying float v_forest;
varying float v_band;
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
	v_band = COLOR.g;
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec2 xz = v_pos.xz;
	float broad = 0.5 * vnoise(xz / 260.0) + 0.5 * vnoise(xz / 70.0);   // ветровые полосы
	float fine = vnoise(xz / 4.0);
	vec3 snow = snow_color.rgb * (0.975 + 0.025 * broad);

	// подлесок (0.30..0.45) и тайга (0.45..1)
	float shrub_w = smoothstep(0.30, 0.45, v_forest) * (1.0 - smoothstep(0.45, 0.60, v_forest));
	vec3 shrub = mix(snow, shrub_color.rgb, smoothstep(0.35, 0.75, fine) * 0.75);
	float dense_w = smoothstep(0.45, 0.60, v_forest);

	// кроны: одна случайная на клетку сетки, с пропусками; гаснут, когда пиксель крупнее кроны
	vec2 cell = floor(xz / crown_size);
	vec2 local = fract(xz / crown_size) - 0.5;
	vec2 off = vec2(hash21(cell), hash21(cell + 7.3)) * 0.5 - 0.25;
	float present = step(0.2, hash21(cell + 3.7));
	float vis = 1.0 - smoothstep(crown_size * 0.12, crown_size * 0.30, fwidth(xz.x));
	float rr = length(local - off);
	float crown = (1.0 - smoothstep(0.22, 0.38, rr)) * present * vis;
	float cap = (1.0 - smoothstep(0.0, 0.16, rr)) * present * vis;
	vec3 taiga = taiga_color.rgb * (0.8 + 0.4 * fine);
	taiga = mix(taiga, taiga * 0.5, crown * crown_contrast * 0.5);
	taiga = mix(taiga, snow * 0.92, cap * 0.55);
	taiga = mix(taiga, snow, smoothstep(0.66, 0.80, broad) * 0.45);

	vec3 col = mix(snow, shrub, shrub_w);
	col = mix(col, taiga, dense_w);

	// обнажения на крутых склонах и синева в лощинах
	float steep = 1.0 - clamp(normalize(v_nrm).y, 0.0, 1.0);
	col = mix(col, rock_color.rgb, smoothstep(0.35, 0.65, steep) * 0.7);
	float low = 1.0 - smoothstep(-30.0, -8.0, v_pos.y);
	col = mix(col, col * hollow_tint.rgb, low * 0.35);

	col = mix(snow, col, v_band);   // у края карты — белый, палитра проявляется к 450 м
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
}
