shader_type spatial;
// Island ground: sand, jungle grass and cliff rock textures, mixed by height and slope.
uniform sampler2D sand_coral : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 at;
varying float up;

void vertex() {
	at = VERTEX;
	up = NORMAL.y;
}

void fragment() {
	vec3 sand = texture(sand_coral, at.xz / 6.0).rgb;
	vec3 grass = texture(jungle_grass, at.xz / 7.0).rgb;
	vec2 side = abs(at.x) > abs(at.z) ? at.zy : at.xy;
	vec3 rock = texture(cliff_rock, side / 9.0).rgb;
	vec3 c = mix(sand, grass, smoothstep(1.5, 2.6, at.y));
	c = mix(c, rock, smoothstep(0.22, 0.45, 1.0 - up));
	// Wet sand darkens towards the water line
	c *= mix(0.55, 1.0, smoothstep(-0.2, 0.8, at.y));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
