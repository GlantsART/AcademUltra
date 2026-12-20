shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D poster : source_color, filter_linear;
uniform sampler2D regions : filter_nearest;
varying vec3 normal_world;
varying float turn;

void vertex() {
	normal_world = MODEL_NORMAL_MATRIX * NORMAL;
	turn = 1.0 - clamp(MODEL_MATRIX[2].z, 0.0, 1.0);
}

void fragment() {
	// Рисунок на лицевых гранях закреплён в UV и поворачивается вместе с моделью.
	vec3 n = normalize(normal_world);
	float key = max(dot(n, normalize(vec3(-0.58,0.9,0.42))),0.0);
	float rim = max(dot(n, normalize(vec3(-0.75,0.66,-0.48))),0.0);
	vec3 light = vec3(.43,.44,.59) + vec3(.92,.86,.83)*key;
	vec3 edge = vec3(.16,.24,.48)*pow(rim,5.0);
	vec3 painted = texture(poster,UV).rgb * mix(vec3(1.),light,turn*.62);
	// Не переносить на объём соседние части рисунка и пиксели фона.
	float mask = COLOR.a * (1.-step(0.016,abs(texture(regions,UV).r-UV2.x)));
	ALBEDO = mix(COLOR.rgb*light,painted,mask) + edge*(1.0-mask*.85);
}
