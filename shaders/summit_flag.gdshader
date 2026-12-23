shader_type spatial;
// Fluttering crimson summit flag or ship pennant in the breeze
render_mode cull_disabled;

uniform float wind = 0.5;
uniform vec3 flag_color : source_color = vec3(0.82, 0.10, 0.07);
uniform vec3 accent_color : source_color = vec3(0.95, 0.80, 0.28);

void vertex() {
	float t = clamp(UV.x, 0.0, 1.0);
	float a = TIME * (4.5 + wind * 7.0) - t * 8.0;
	VERTEX.z += sin(a) * 0.24 * t;
	VERTEX.y += sin(a * 0.8 + 1.1) * 0.06 * t;
}

void fragment() {
	// Small golden star/diamond emblem in the center of the crimson flag
	vec2 p = (UV - vec2(0.45, 0.5)) * vec2(1.6, 1.0);
	float star = smoothstep(0.22, 0.18, abs(p.x) + abs(p.y));
	float border = step(0.06, UV.y) * step(UV.y, 0.94);
	vec3 col = mix(flag_color, accent_color, max(star, 1.0 - border) * 0.85);
	ALBEDO = col;
	ROUGHNESS = 0.88;
	BACKLIGHT = col * 0.35;
}
