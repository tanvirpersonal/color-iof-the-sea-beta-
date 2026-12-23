shader_type spatial;
// Churning foam where the hull meets the sea, riding the same waves as the water
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 waves[6];
uniform vec4 ship_hull = vec4(0.0);
uniform float wave_time = 0.0;
uniform float strength = 0.5;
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

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 offset = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec2 d = waves[i].xy;
		float k = waves[i].z;
		float a = waves[i].w;
		float ph = k * dot(d, p.xz) - sqrt(9.8 * k) * wave_time;
		offset += vec3(d.x * 0.75 * a * cos(ph), a * sin(ph), d.y * 0.75 * a * cos(ph));
	}
	at = p.xz;
	vec3 world = vec3(p.x, offset.y + ship_wave(p.xz, wave_time) + 0.12, p.z);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	if (ship_hull.w > 0.5) {
		vec2 srel = at - ship.xy;
		vec2 sf = vec2(-sin(ship.z), -cos(ship.z));
		float salong = dot(srel, sf);
		float sside = abs(dot(srel, vec2(-sf.y, sf.x)));
		if (salong > -ship_hull.z && salong < ship_hull.y) {
			float u = clamp((ship_hull.y - salong) / max(ship_hull.y + ship_hull.z, 0.1), 0.0, 1.0);
			float taper = u < 0.42 ? pow(u / 0.42, 0.58) : mix(1.0, 0.62, pow((u - 0.42) / 0.58, 1.5));
			if (sside < ship_hull.x * taper) {
				discard;
			}
		}
	}
	float n = noise(at * 1.7 + wave_time * 0.9) * 0.6 + noise(at * 4.3 - wave_time * 1.4) * 0.4;
	// Dense against the planks, breaking up further out
	float edge = 1.0 - UV.x;
	ALBEDO = vec3(0.82, 0.88, 0.9) * light;
	float ends = smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.75, 1.0, UV.y));
	ALPHA = smoothstep(0.25, 0.85, n) * edge * edge * smoothstep(0.0, 0.25, UV.x) * ends * strength;
}
