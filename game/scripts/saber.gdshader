shader_type spatial;
// The light sword's blade. Mixed, not added: in SUNC's white halls an additive glow would vanish against the walls.
// squeeze: 0 in the world, 0.92 in his hand (the same depth trick as viewmodel.gdshader).
render_mode blend_mix, unshaded, cull_back, shadows_disabled, depth_draw_opaque;

uniform vec4 color : source_color = vec4(0.08, 0.36, 1.0, 1.0);
uniform float energy = 2.2;
uniform float alpha = 1.0;
uniform float edge = 0.0;      // 0: solid (the core), above: the glow fades towards its outline
uniform float squeeze = 0.0;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, squeeze);
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = color.rgb * energy * (0.96 + 0.04 * sin(TIME * 47.0));
	ALPHA = alpha * (edge > 0.0 ? pow(facing, edge) : 1.0);
}
