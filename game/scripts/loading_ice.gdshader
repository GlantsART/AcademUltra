shader_type canvas_item;
// The red title "Загрузка..." of the loading poster turns to ice. Only the lettering: the pixels that are red, by how
// red they are, inside the title's box. The bandanas and the grannies keep their colour. Edges lose the red in the
// same measure as they lose the black, so no red fringe is left.

uniform vec2 art = vec2(1672.0, 941.0);                       // the poster in pixels
uniform vec4 snow = vec4(0.949, 0.980, 1.0, 1.0);             // top of the lettering (menu_palette.gd SNOW)
uniform vec4 ice = vec4(0.361, 0.769, 0.961, 1.0);            // bottom of the lettering (menu_palette.gd ICE)
uniform vec4 red = vec4(0.969, 0.008, 0.035, 1.0);            // the red of the title in the artwork

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec2 px = UV * art;
	float box = step(530.0, px.x) * step(px.x, 1170.0) * step(355.0, px.y) * step(px.y, 485.0);
	float redness = tex.r - max(tex.g, tex.b);
	float coverage = clamp(redness / (red.r - max(red.g, red.b)), 0.0, 1.0) * box;
	vec3 lettering = mix(snow.rgb, ice.rgb, smoothstep(370.0, 466.0, px.y));
	COLOR = vec4(clamp(tex.rgb - red.rgb * coverage + lettering * coverage, 0.0, 1.0), tex.a);
}
