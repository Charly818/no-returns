// Final screen pass: low-res sampling, ordered dither, palette grading, CRT, glitch.
shader_type canvas_item;

uniform vec2 res = vec2(400.0, 225.0);
uniform vec3 pal0 : source_color = vec3(0.02, 0.012, 0.01);
uniform vec3 pal1 : source_color = vec3(0.17, 0.09, 0.05);
uniform vec3 pal2 : source_color = vec3(0.66, 0.46, 0.24);
uniform vec3 pal3 : source_color = vec3(0.97, 0.88, 0.70);
uniform float keep_color = 0.3;
uniform float gain = 1.0;
uniform float glitch = 0.0;
uniform float flash = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0);
uniform float darken = 0.0;
uniform float noise_amt = 0.05;
uniform float vignette = 0.6;
uniform float pulse = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[x + y * 4] / 16.0;
}

vec3 ramp(float l) {
	l = clamp(l, 0.0, 1.0);
	if (l < 0.33) return mix(pal0, pal1, l / 0.33);
	if (l < 0.66) return mix(pal1, pal2, (l - 0.33) / 0.33);
	return mix(pal2, pal3, (l - 0.66) / 0.34);
}

void fragment() {
	vec2 uv = UV;
	vec2 cc = uv - 0.5;
	uv = 0.5 + cc * (1.0 + 0.12 * dot(cc, cc));
	float t = TIME;
	float row = floor(uv.y * res.y / 3.0);
	float on = step(1.0 - glitch * 0.7, hash(vec2(row, floor(t * 24.0))));
	uv.x += glitch * on * (hash(vec2(row * 1.7, floor(t * 30.0))) - 0.5) * 0.3;
	uv.y += glitch * 0.02 * (hash(vec2(floor(t * 17.0), 3.0)) - 0.5);
	vec2 px = floor(uv * res);
	vec2 suv = (px + 0.5) / res;
	float ca = (0.7 + glitch * 5.0) / res.x;
	vec3 col;
	col.r = texture(TEXTURE, suv + vec2(ca, 0.0)).r;
	col.g = texture(TEXTURE, suv).g;
	col.b = texture(TEXTURE, suv - vec2(ca, 0.0)).b;
	col *= gain;
	float d = bayer4(px) - 0.5;
	float levels = 12.0;
	float l = pow(clamp(dot(col, vec3(0.299, 0.587, 0.114)), 0.0, 1.0), 0.85);
	float lq = floor(l * levels + d + 0.5) / levels;
	vec3 graded = ramp(lq);
	vec3 orig = floor(col * levels + d + 0.5) / levels;
	vec3 o = mix(graded, orig, keep_color);
	o += (hash(px + fract(t) * 91.0) - 0.5) * (noise_amt + glitch * 0.4);
	o *= 1.0 - vignette * dot(cc, cc) * 2.4;
	o = mix(o, vec3(0.6, 0.0, 0.0), pulse * smoothstep(0.1, 0.5, length(cc)));
	o *= 0.84 + 0.16 * sin(FRAGCOORD.y * 1.5708);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) o = vec3(0.0);
	o = mix(o, flash_color, flash);
	o *= 1.0 - darken;
	COLOR = vec4(o, 1.0);
}
