shader_type spatial;
// Detailed multi-biome tropical island terrain:
// wet glistening tide-line, dry rippled coral sand, multi-tone emerald jungle meadow,
// stratified coastal cliffs with mossy ledges, and safe world-space bump perturbation (zero tangent NaNs!).
uniform int ground_quality = 2; // 0 = fast mobile, 1 = balanced, 2 = full
uniform sampler2D sand_coral : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D sand_coral_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D jungle_grass_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D cliff_rock_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 haze_color : source_color = vec3(0.66, 0.76, 0.87);

varying vec3 at;
varying vec3 world_p;
varying vec3 wnorm;
varying float cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	at = VERTEX;
	wnorm = normalize(NORMAL);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cam_dist = distance(world_p, CAMERA_POSITION_WORLD);
}

#include "res://shaders/season.gdshaderinc"

void fragment() {
	// Macro world-space variation breaks up tiling completely from both sea and shore!
	float macro = vnoise(world_p.xz * 0.045);
	float micro = vnoise(world_p.xz * 0.28);
	// Vertex color encodes biome & micro-relief:
	// COLOR.r = biome sand/rock warmth (0 = dark volcanic, 0.5 = emerald classic, 1.0 = bright coral cay)
	// COLOR.g = ambient occlusion / shade variation
	// COLOR.b = mossiness / highland lushness
	float biome = COLOR.r;
	float ao = mix(0.76, 1.12, COLOR.g);
	float lush = COLOR.b;

	float height_var = at.y + (macro - 0.5) * 1.15;
	float grass_w = smoothstep(1.35, 3.05, height_var);
	float slope = 1.0 - wnorm.y;
	float rock_w = smoothstep(0.18, 0.42, slope + (macro - 0.5) * 0.09);

	vec2 uv_sand = world_p.xz / 5.5;
	vec2 uv_grass = world_p.xz / 6.8;

	vec3 c = vec3(0.0);
	if (rock_w < 0.995) {
		if (grass_w <= 0.005) {
			c = texture(sand_coral, uv_sand).rgb;
			// Warm golden-ivory coral beach variation + subtle wind-swept sand ripples
			float ripple = sin(world_p.x * 2.2 + world_p.z * 1.4 + macro * 5.0) * 0.025;
			vec3 sand_tint = mix(vec3(0.74, 0.68, 0.58), vec3(1.12, 1.05, 0.92), biome);
			c = c * sand_tint * (0.94 + micro * 0.12 + ripple);
		} else if (grass_w >= 0.995) {
			c = texture(jungle_grass, uv_grass).rgb;
			// Multi-tone tropical meadow: sunlit chartreuse ridges + deep emerald shaded hollows
			vec3 sunny = vec3(1.10, 1.08, 0.80);
			vec3 deep_moss = vec3(0.62, 0.84, 0.56);
			c *= mix(deep_moss, sunny, clamp(macro * 0.75 + micro * 0.35, 0.0, 1.0)) * mix(0.85, 1.08, lush);
		} else {
			vec3 sand_c = texture(sand_coral, uv_sand).rgb * mix(vec3(0.74, 0.68, 0.58), vec3(1.12, 1.05, 0.92), biome);
			vec3 grass_c = texture(jungle_grass, uv_grass).rgb * mix(vec3(0.64, 0.85, 0.56), vec3(1.08, 1.06, 0.78), macro);
			// Rich sandy-soil border where beach meets tropical meadow
			float edge_dirt = sin(grass_w * 3.14159) * 0.24;
			c = mix(sand_c, grass_c, grass_w);
			c = mix(c, vec3(0.36, 0.28, 0.18), edge_dirt);
		}
	}

	if (rock_w > 0.005) {
		vec3 rock;
		if (ground_quality == 0) {
			vec2 ruv = (abs(wnorm.x) > abs(wnorm.z) ? world_p.zy : world_p.xy) / 8.5;
			rock = texture(cliff_rock, ruv).rgb;
		} else {
			vec3 blend = abs(wnorm);
			blend = blend * blend;
			blend = blend * blend;
			blend /= max(blend.x + blend.y + blend.z, 0.0001);
			rock = texture(cliff_rock, world_p.zy / 8.5).rgb * blend.x
				+ texture(cliff_rock, world_p.xz / 8.5).rgb * blend.y
				+ texture(cliff_rock, world_p.xy / 8.5).rgb * blend.z;
		}
		// Horizontal coastal sedimentary / volcanic rock strata bands
		float strata = 0.84 + 0.28 * sin(at.y * 2.1 + macro * 4.0) * sin(at.y * 0.75 + micro * 2.5);
		vec3 rock_tint = mix(vec3(0.56, 0.55, 0.58), vec3(1.04, 0.96, 0.84), biome);
		rock *= rock_tint * strata;
		// Emerald moss clings naturally to upward-facing cliff ledges above the tide line
		float moss_ledge = smoothstep(0.58, 0.86, wnorm.y) * smoothstep(2.2, 5.0, at.y) * smoothstep(0.35, 0.75, macro) * lush;
		rock = mix(rock, vec3(0.16, 0.34, 0.14) * (0.85 + micro * 0.3), moss_ledge * 0.75);
		c = mix(c, rock, rock_w);
	}

	// Safe world-space bump perturbation (constructs orthonormal TBN from wnorm — ZERO tangent NaNs ever!)
	if (ground_quality >= 2 || (ground_quality == 1 && cam_dist < 110.0)) {
		vec3 n_tex;
		if (rock_w > 0.55) {
			n_tex = texture(cliff_rock_normal, (abs(wnorm.x) > abs(wnorm.z) ? world_p.zy : world_p.xy) / 8.5).rgb;
		} else if (grass_w > 0.5) {
			n_tex = texture(jungle_grass_normal, uv_grass).rgb;
		} else {
			n_tex = texture(sand_coral_normal, uv_sand).rgb;
		}
		vec2 nm = (n_tex.xy * 2.0 - 1.0) * (rock_w > 0.5 ? 0.58 : 0.42);
		vec3 up_ref = abs(wnorm.y) < 0.96 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
		vec3 t_dir = normalize(cross(up_ref, wnorm));
		vec3 b_dir = cross(wnorm, t_dir);
		vec3 world_n = normalize(wnorm + t_dir * nm.x + b_dir * nm.y);
		NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	}

	// Wet glistening dark coral sand & wave-washed rock near the tide line
	float wet = 1.0 - smoothstep(-0.2, 1.05, at.y + sin(TIME * 1.4 + world_p.x * 0.15) * 0.08);
	// Subtle bright sea-foam salt line right at y = 0.05..0.35
	float foam_rim = (1.0 - smoothstep(0.0, 0.45, abs(at.y - 0.12))) * smoothstep(0.42, 0.78, micro) * 0.16;
	c *= ao;
	c *= mix(1.0, 0.52, wet);
	c += vec3(0.86, 0.90, 0.92) * foam_rim;
	// Stylized Meadow mountain atmospheric perspective: distant island bases blend softly into horizon haze
	float haze_amt = smoothstep(230.0, 980.0, cam_dist) * (0.22 + 0.52 * (1.0 - smoothstep(-2.0, 22.0, at.y)));
	c = mix(c, haze_color, clamp(haze_amt, 0.0, 0.76));

	ALBEDO = c;
	ROUGHNESS = mix(0.93 - rock_w * 0.08, 0.22, wet * (1.0 - rock_w * 0.35));
	SPECULAR = mix(0.24, 0.65, wet);
	ALBEDO = season_tint(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
