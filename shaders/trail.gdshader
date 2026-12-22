shader_type spatial;
// One unbroken foam trail from the bow to far astern, riding the same waves as water.gdshader
// UV.x: -1..1 across, UV.y: age 0..1, UV2.x: strength when that water was cut
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 waves[6];
uniform float wave_time = 0.0;
uniform float light = 1.0;
#include "res://shaders/shipwave.gdshaderinc"
varying vec2 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.3 + 7.1) * 0.3 + noise(p * 5.1 + 3.7) * 0.15;
}

void vertex() {
	vec3 p = VERTEX;
	at = p.xz;
	vec3 offset = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec2 d = waves[i].xy;
		float k = waves[i].z;
		float a = waves[i].w;
		float ph = k * dot(d, p.xz) - sqrt(9.8 * k) * wave_time;
		offset += vec3(d.x * 0.75 * a * cos(ph), a * sin(ph), d.y * 0.75 * a * cos(ph));
	}
	vec3 world = vec3(p.x, offset.y + ship_wave(p.xz + offset.xz, wave_time) + 0.12, p.z);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float age = UV.y;
	// Swirl the pattern so it never looks stamped
	vec2 warp = vec2(fbm(at * 0.35 + wave_time * 0.15), fbm(at * 0.35 - wave_time * 0.12)) * 2.2;
	float n = fbm(at * 0.9 + warp);
	float x = abs(UV.x);
	float edges = exp(-pow((x - 0.7) * 4.5, 2.0));
	float churn = (1.0 - smoothstep(0.0, 0.75, x)) * smoothstep(0.04, 0.14, age) * (1.0 - age);
	float body = max(edges, churn);
	float lace = smoothstep(0.34 + age * 0.22, 0.72 + age * 0.15, n);
	ALBEDO = vec3(0.78, 0.85, 0.89) * light;
	ALPHA = body * lace * (1.0 - smoothstep(0.35, 1.0, age)) * (1.0 - smoothstep(0.85, 1.0, x)) * UV2.x * 0.8;
}
