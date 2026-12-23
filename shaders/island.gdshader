shader_type spatial;
// Island ground: coral sand, lush jungle grass and stratified cliff rock with tiered mobile sampling.
uniform int ground_quality = 2; // 0 = fast mobile, 1 = balanced, 2 = full
uniform sampler2D sand_coral : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D sand_coral_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock_normal : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 at;
varying vec3 wnorm;
varying float cam_dist;

void vertex() {
	at = VERTEX;
	wnorm = normalize(NORMAL);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cam_dist = distance(wp, CAMERA_POSITION_WORLD);
}

void fragment() {
	float grass_w = smoothstep(1.4, 2.8, at.y);
	float rock_w = smoothstep(0.20, 0.44, 1.0 - wnorm.y);
	vec2 uv_sand = at.xz / 6.0;
	vec2 uv_grass = at.xz / 7.5;

	vec3 c = vec3(0.0);
	if (rock_w < 0.995) {
		if (grass_w <= 0.005) {
			c = texture(sand_coral, uv_sand).rgb;
		} else if (grass_w >= 0.995) {
			c = texture(jungle_grass, uv_grass).rgb;
		} else {
			c = mix(texture(sand_coral, uv_sand).rgb, texture(jungle_grass, uv_grass).rgb, grass_w);
		}
	}
	if (rock_w > 0.005) {
		vec3 rock;
		if (ground_quality == 0) {
			vec2 ruv = (abs(wnorm.x) > abs(wnorm.z) ? at.zy : at.xy) / 9.0;
			rock = texture(cliff_rock, ruv).rgb;
		} else {
			vec3 blend = abs(wnorm);
			blend = blend * blend;
			blend = blend * blend;
			blend /= max(blend.x + blend.y + blend.z, 0.0001);
			rock = texture(cliff_rock, at.zy / 9.0).rgb * blend.x
				+ texture(cliff_rock, at.xz / 9.0).rgb * blend.y
				+ texture(cliff_rock, at.xy / 9.0).rgb * blend.z;
		}
		c = mix(c, rock, rock_w);
	}

	if (ground_quality >= 2 || (ground_quality == 1 && cam_dist < 95.0)) {
		vec3 n_base;
		if (grass_w <= 0.005) {
			n_base = texture(sand_coral_normal, uv_sand).rgb;
		} else if (grass_w >= 0.995) {
			n_base = texture(jungle_grass_normal, uv_grass).rgb;
		} else {
			n_base = mix(texture(sand_coral_normal, uv_sand).rgb, texture(jungle_grass_normal, uv_grass).rgb, grass_w);
		}
		if (rock_w > 0.005) {
			vec3 n_rock = texture(cliff_rock_normal, (abs(wnorm.x) > abs(wnorm.z) ? at.zy : at.xy) / 9.0).rgb;
			n_base = mix(n_base, n_rock, rock_w);
		}
		NORMAL_MAP = n_base;
		NORMAL_MAP_DEPTH = 0.72;
	}

	float wet = 1.0 - smoothstep(-0.15, 0.95, at.y);
	c *= mix(0.86, 1.06, COLOR.g);
	c *= mix(1.0, 0.56, wet);

	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.24, wet * (1.0 - rock_w * 0.5));
	SPECULAR = mix(0.25, 0.6, wet);
}
