shader_type spatial;
// Stylized Meadow interactive pop-free island grass engine (gl_compatibility):
// - Smooth INSTANCE_ID distance grow + distant blade thickening (zero LOD popping!)
// - Multi-harmonic rolling meadow wind waves
// - Live Captain boot parting + persistent 128x128 trampled footpath trail texture
// - Silky upward terrain normal + base-to-tip sunlit gradient & meadow patch variation.
render_mode cull_disabled, specular_disabled;

uniform vec3 base_color : source_color = vec3(0.16, 0.39, 0.14);
uniform vec3 tip_color : source_color = vec3(0.60, 0.83, 0.28);
uniform sampler2D trail : filter_linear, repeat_disable, hint_default_black;
uniform vec3 actor_pos = vec3(0.0, -999.0, 0.0);
uniform vec2 trail_center = vec2(0.0);
uniform float trail_span = 160.0;
uniform float per_chunk = 480.0;
uniform float near_dist = 15.0;
uniform float far_dist = 44.0;
uniform float far_density = 0.20;
uniform float wind_power = 0.35;

varying float h;
varying float patch;

void vertex() {
	h = 1.0 - UV.y;
	// Exact Stylized Meadow smooth distance grow: blades grow organically as you approach, zero popping!
	float d = distance(MODEL_MATRIX[3].xz, CAMERA_POSITION_WORLD.xz);
	float density = mix(1.0, far_density, smoothstep(near_dist, far_dist, d));
	float grow = clamp((density * 1.1 - float(INSTANCE_ID) / max(per_chunk, 1.0)) / 0.1, 0.0, 1.0);
	VERTEX.xz *= 1.0 + (1.0 - density) * 1.5; // thicken distant tufts so meadow stays full
	VERTEX *= grow;

	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w_amp = 0.75 + wind_power * 1.15;
	float wind = (sin(TIME * 1.85 + w.x * 0.35 + w.z * 0.22) + 0.42 * sin(TIME * 3.35 + w.x * 1.3)) * w_amp;

	vec2 tuv = (w.xz - trail_center) / max(trail_span, 1.0) + 0.5;
	float in_bounds = step(0.01, tuv.x) * step(tuv.x, 0.99) * step(0.01, tuv.y) * step(tuv.y, 0.99);
	float t = texture(trail, clamp(tuv, vec2(0.0), vec2(1.0))).r * in_bounds;

	vec2 away = w.xz - actor_pos.xz;
	float near = (1.0 - smoothstep(0.32, 1.55, length(away))) * step(abs(w.y - actor_pos.y), 2.5);

	vec3 off = vec3(wind * 0.13, 0.0, wind * 0.07) * h * h;
	off.xz += normalize(away + vec2(0.001)) * near * h * 0.62;
	off.y -= max(t * 0.78, near * 0.62) * VERTEX.y;
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * off);

	patch = sin(w.x * 0.21) * sin(w.z * 0.17) * 0.5 + 0.5;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

#include "res://shaders/season.gdshaderinc"

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = mix(base_color, tip_color, h) * mix(0.82, 1.14, patch);
	ALBEDO = season_tint(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
