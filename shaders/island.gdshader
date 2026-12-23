shader_type spatial;
// Island ground: coral sand, lush jungle grass and stratified cliff rock with normal maps & wet shore sheen.
uniform sampler2D sand_coral : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D sand_coral_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock_normal : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 at;
varying vec3 wnorm;

void vertex() {
	at = VERTEX;
	wnorm = normalize(NORMAL);
}

void fragment() {
	vec2 uv_sand = at.xz / 6.0;
	vec2 uv_grass = at.xz / 7.5;
	// Smooth triplanar blend for steep cliff faces so there are no corner seams
	vec3 blend = pow(abs(wnorm), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec3 rock_x = texture(cliff_rock, at.zy / 9.0).rgb;
	vec3 rock_z = texture(cliff_rock, at.xy / 9.0).rgb;
	vec3 rock_y = texture(cliff_rock, at.xz / 9.0).rgb;
	vec3 rock = rock_x * blend.x + rock_y * blend.y + rock_z * blend.z;

	vec3 sand = texture(sand_coral, uv_sand).rgb;
	vec3 grass = texture(jungle_grass, uv_grass).rgb;

	float grass_w = smoothstep(1.4, 2.8, at.y);
	float rock_w = smoothstep(0.20, 0.44, 1.0 - wnorm.y);

	vec3 c = mix(sand, grass, grass_w);
	c = mix(c, rock, rock_w);

	// Blend matching normal maps
	vec3 n_sand = texture(sand_coral_normal, uv_sand).rgb;
	vec3 n_grass = texture(jungle_grass_normal, uv_grass).rgb;
	vec3 n_rock = texture(cliff_rock_normal, (abs(wnorm.x) > abs(wnorm.z) ? at.zy : at.xy) / 9.0).rgb;
	vec3 n_map = mix(mix(n_sand, n_grass, grass_w), n_rock, rock_w);

	// Subtle macro color variation from vertex color + wet glistening shore near the waves
	float wet = 1.0 - smoothstep(-0.15, 0.95, at.y);
	c *= mix(0.86, 1.06, COLOR.g);
	c *= mix(1.0, 0.56, wet);

	ALBEDO = c;
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = 0.72;
	ROUGHNESS = mix(0.95, 0.24, wet * (1.0 - rock_w * 0.5));
	SPECULAR = mix(0.25, 0.6, wet);
}
