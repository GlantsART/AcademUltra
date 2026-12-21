shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Разметка и обочины по UV: UV.x — поперёк дороги (м, от оси), UV.y — вдоль (м, от начала пути),
// UV2 = (полуширина проезжей части, внешний край обочины), COLOR.r = 1 для магистрали.
uniform vec3 asphalt : source_color = vec3(0.25, 0.26, 0.29);
uniform vec3 paint : source_color = vec3(0.96, 0.97, 0.98);
uniform vec3 snow : source_color = vec3(0.95, 0.97, 1.0);
uniform vec3 median_col : source_color = vec3(0.80, 0.83, 0.87);
uniform vec3 embank : source_color = vec3(0.78, 0.81, 0.85);
uniform vec3 ground_col : source_color = vec3(0.89, 0.91, 0.94);
uniform vec2 fade_centre = vec2(0.0, 1700.0);
uniform float fade_from = 3500.0;
uniform float fade_to = 6000.0;

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Полоса |d| < hl с краем шириной в пиксель. Линия тоньше пикселя даёт долю покрытия (слабая, но стабильная).
float band(float d, float hl, float px) {
	float w = max(hl, px);
	return (1.0 - smoothstep(w - px * 0.5, w + px * 0.5, abs(d))) * (hl / w);
}

// Пунктир по периоду с краями в пиксель; когда период меньше ~4 пикселей, плавно переходит к среднему duty.
float dash(float s, float period, float duty, float py) {
	float f = abs(fract(s / period + 0.5) - 0.5);
	float ay = py / period;
	float lit = 1.0 - smoothstep(0.5 * (duty - ay), 0.5 * (duty + ay), f);
	return mix(lit, duty, smoothstep(0.12, 0.35, ay));
}

void fragment() {
	// Размер пикселя в метрах поперёк и вдоль дороги: до всех ветвлений.
	float px = max(fwidth(UV.x), 1e-4);
	float py = max(fwidth(UV.y), 1e-4);
	float aa = px * 0.5;

	float r = abs(UV.x);
	float hw = UV2.x;
	float outer = UV2.y;
	float is_main = step(0.5, COLOR.r);

	// Регионы асфальт | обочина | откос с плавной границей в пиксель.
	float s_hw = smoothstep(hw - aa, hw + aa, r);
	float s_out = smoothstep(outer - aa, outer + aa, r);
	float on_asph = 1.0 - s_hw;
	vec3 col = asphalt * (1.45 - 0.45 * is_main) * on_asph + snow * (s_hw - s_out) + embank * s_out;

	// Разделитель магистрали (внутри асфальта).
	float median = is_main * on_asph * (1.0 - smoothstep(3.0 - aa, 3.0 + aa, r));
	col = mix(col, median_col, median);

	// Разметка: сплошной край, край у разделителя, пунктир между полосами, осевой пунктир местной дороги.
	float edge = band(r - (hw - 0.31), 0.19, px);
	float med_edge = is_main * band(r - 3.45, 0.25, px);
	float lane = is_main * band(r - 7.0, 0.25, px) * dash(UV.y, 16.0, 0.5, py);
	float axis = (1.0 - is_main) * band(r, 0.15, px) * dash(UV.y, 12.0, 0.5, py);
	float paint_k = max(max(edge, med_edge), max(lane, axis));
	col = mix(col, paint, paint_k * on_asph);

	float f = smoothstep(fade_from, fade_to, distance(w_pos.xz, fade_centre));
	ALBEDO = mix(col, ground_col, f);
	ROUGHNESS = 0.92;
}
