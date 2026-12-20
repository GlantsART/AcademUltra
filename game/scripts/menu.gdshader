shader_type canvas_item;
uniform int hovered = -1;
uniform bool saved = false;
uniform sampler2D yard : source_color, filter_linear;

// Preserve the lettering and use the first paint stroke as a reusable mask.
void fragment() {
	vec2 size = vec2(1672.,941.);
	vec2 p = UV * size;
	vec4 c = texture(TEXTURE,UV);
	// Keep the original UI, title and shooter. The crowd is drawn separately.
	float blend = smoothstep(935.,985.,p.x) * smoothstep(144.,218.,p.y);
	c = mix(c,texture(yard,UV),blend);
	if (p.x < 460. && p.y > 342. && p.y < 870.) {
		int row = clamp(int((p.y-347.)/102.),0,4);
		float dy = p.y - 398. - float(row)*102.;
		float width = row == 2 ? 362. : (row == 4 ? 327. : 440.);
		float x = p.x * 440./width;
		float mask = texture(TEXTURE,vec2(x,398.+dy)/size).r;
		float stroke = smoothstep(.12,.83,mask);
		float letters = smoothstep(.14,.92,c.g);
		if (row == 1) {
			letters = smoothstep(.18,.41,c.g);
		}
		if (row == 0) {
			// Neutralise the baked scarlet fringe, including antialiased edges.
			c.rgb = mix(c.rgb,vec3(.025),smoothstep(.03,.32,c.r-c.b));
		}
		if (x < 454. && abs(dy)<50.) {
			vec3 ink = hovered == row ? vec3(.94,.045,.09) : vec3(.046,.043,.055);
			c.rgb = mix(c.rgb,ink,stroke);
			if (abs(dy)<25. && p.x > 63. && p.x < width-42.) {
				vec3 type_color = row == 1 && !saved ? vec3(.39,.38,.42) : vec3(.99,.98,.96);
				c.rgb = mix(c.rgb,type_color,letters);
			}
		}
	}
	COLOR = c;
}
