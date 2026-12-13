// Portraits: dithered 5-tone palette with a red accent channel.
shader_type canvas_item;
uniform vec3 p0 : source_color = vec3(0.03, 0.015, 0.015);
uniform vec3 p1 : source_color = vec3(0.24, 0.07, 0.06);
uniform vec3 p2 : source_color = vec3(0.62, 0.48, 0.42);
uniform vec3 p3 : source_color = vec3(0.95, 0.90, 0.84);

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[x + y * 4] / 16.0;
}

void fragment() {
	vec4 c = COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec2 px = floor(FRAGCOORD.xy / 2.0);
	float lq = clamp(floor(l * 7.0 + bayer4(px) - 0.5 + 0.5) / 7.0, 0.0, 1.0);
	vec3 g;
	if (lq < 0.33) g = mix(p0, p1, lq / 0.33);
	else if (lq < 0.66) g = mix(p1, p2, (lq - 0.33) / 0.33);
	else g = mix(p2, p3, (lq - 0.66) / 0.34);
	float red = clamp((c.r - max(c.g, c.b)) * 2.0, 0.0, 1.0);
	g = mix(g, vec3(0.75, 0.08, 0.06) * (0.5 + l), red);
	g *= 0.86 + 0.14 * sin(FRAGCOORD.y * 1.5708);
	COLOR = vec4(g, c.a);
}
