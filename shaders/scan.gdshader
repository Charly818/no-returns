// Faint scanlines over the whole UI so text sits on the same CRT.
shader_type canvas_item;
void fragment() {
	float s = 0.5 + 0.5 * sin(FRAGCOORD.y * 1.5708);
	COLOR = vec4(0.0, 0.0, 0.0, 0.12 * s);
}
