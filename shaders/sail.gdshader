shader_type spatial;
render_mode cull_disabled;

uniform float wind = 0.5;
uniform float depth = 1.2;
uniform vec3 cloth : source_color = vec3(0.78, 0.70, 0.54);

float belly(vec2 uv) {
	return sin(uv.x * PI) * sin(uv.y * PI * 0.85 + 0.15);
}

float shape(vec2 uv) {
	float flutter = sin(TIME * (3.0 + wind * 5.0) + uv.x * 9.0 + uv.y * 6.0) * 0.05 * wind * uv.y;
	return -(belly(uv) * depth * (0.45 + 0.55 * min(wind, 1.0)) + flutter * sin(uv.x * PI));
}

void vertex() {
	VERTEX.z += shape(UV);
	float du = (shape(UV + vec2(0.02, 0.0)) - shape(UV - vec2(0.02, 0.0))) / 0.04;
	float dv = (shape(UV + vec2(0.0, 0.02)) - shape(UV - vec2(0.0, 0.02))) / 0.04;
	NORMAL = normalize(vec3(-du / UV2.x, dv / UV2.y, 1.0));
}

void fragment() {
	float seams = 1.0 - 0.16 * step(0.93, fract(UV.x * 8.0));
	float reef = 1.0 - 0.14 * (1.0 - smoothstep(0.0, 0.014, abs(UV.y - 0.28)))
		- 0.12 * (1.0 - smoothstep(0.0, 0.012, abs(UV.y - 0.56)));
	float stain = sin(UV.x * 23.0 + sin(UV.y * 11.0)) * sin(UV.y * 17.0 + UV.x * 5.0);
	float edge = step(0.016, UV.x) * step(UV.x, 0.984) * step(0.014, UV.y) * step(UV.y, 0.978);
	ALBEDO = cloth * seams * reef * (0.93 + 0.07 * stain) * mix(0.55, 1.0, edge);
	ROUGHNESS = 0.92;
	BACKLIGHT = cloth * 0.38;
}
