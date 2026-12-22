// Low-poly PS1-style surface: vertex snapping (wobbly geometry) + blocky grime.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float emission = 0.0;
uniform float grime = 0.3;
uniform float snap = 120.0;

varying vec3 wpos;

float h3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (snap > 0.0 && clip.w > 0.0) {
		vec3 ndc = clip.xyz / clip.w;
		ndc.xy = floor(ndc.xy * snap + 0.5) / snap;
		clip.xyz = ndc * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	float n = h3(floor(wpos * 9.0)) * 0.6 + h3(floor(wpos * 2.3)) * 0.4;
	vec3 c = albedo.rgb * COLOR.rgb * (1.0 - grime + grime * n);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = albedo.rgb * COLOR.rgb * emission;
}
