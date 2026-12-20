shader_type canvas_item;

void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	COLOR.a *= 1.0 - smoothstep(1.0 - fwidth(radius)*0.5, 1.0, radius);
}
