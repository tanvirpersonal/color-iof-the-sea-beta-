shader_type spatial;
render_mode cull_disabled;

uniform vec3 base : source_color = vec3(0.3, 0.17, 0.08);
uniform float plank = 0.26;
uniform int across_axis = 1;  // 0 = planks side by side (deck), 1 = stacked (hull)
uniform bool painted_hull = false;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float across = (across_axis == 0 ? local.x : local.y) / plank;
	float row = floor(across);
	float along = local.z / 3.2 + hash(vec2(row, 3.0));
	float grain = noise(vec2(local.z * 1.4 + row * 7.0, across * 9.0));
	float seam = smoothstep(0.0, 0.08, fract(across)) * smoothstep(0.0, 0.014, fract(along));
	float fine_grain = noise(vec2(local.z * 5.5 + row * 11.0, across * 28.0));
	vec3 col = base * (0.72 + 0.42 * hash(vec2(row, floor(along)))) * (0.76 + 0.36 * grain + 0.14 * fine_grain);
	col *= mix(0.24, 1.0, seam);
	float rough = mix(0.84, 0.62, fine_grain);
	if (painted_hull) {
		if (UV.y > 0.73 && UV.y < 0.88) {
			col = vec3(0.014, 0.013, 0.012) * (0.68 + 0.75 * grain) * mix(0.25, 1.0, seam);
			rough = 0.58;
		}
		// Tarred lower hull below the waterline & glossy wet timber near the waves
		float tar = 1.0 - smoothstep(0.22, 0.42, UV.y);
		col = mix(col, vec3(0.022, 0.019, 0.016) * (0.65 + 0.6 * grain) * mix(0.3, 1.0, seam), tar * 0.82);
		float wet = 1.0 - smoothstep(0.05, 0.62, local.y);
		col = mix(col, vec3(0.012, 0.019, 0.016) * (0.6 + grain), wet * 0.82);
		rough = mix(rough, 0.26, wet);
	}
	// Subtle plank-bevel normal perturbation for richer 3D wood relief
	float bevel = (smoothstep(0.0, 0.07, fract(across)) - smoothstep(0.93, 1.0, fract(across))) * 0.14;
	NORMAL = normalize(NORMAL + vec3(0.0, bevel, (fine_grain - 0.5) * 0.08));
	ALBEDO = col;
	ROUGHNESS = rough;
}
