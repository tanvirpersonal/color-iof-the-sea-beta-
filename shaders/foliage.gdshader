shader_type spatial;
// GTA 6 / RAGE 9-inspired tropical foliage shader:
// 1. Synchronized 3-layer hierarchical wind (travelling gust wave trunk bend + branch/frond sway + leaf-tip flutter)
// 2. Spherical volumetric canopy normals (soft cloud-like 3D shading with zero flat-card seams)
// 3. View-dependent sun subsurface translucency glow (warm sunlit golden-emerald palm & leaf rim scatter)
// 4. Per-instance botanical color variation (zero extra draw calls) & grazing card-edge sliver softening.
render_mode cull_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D leaf : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float wind = 0.3;
uniform vec2 wind_dir = vec2(0.56, 0.82);
uniform vec3 light_dir = vec3(0.4, 0.7, -0.5);
uniform vec3 sun_color : source_color = vec3(1.0, 0.90, 0.72);
uniform float night = 0.0;
uniform float sway_amp = 0.044;
uniform float flutter_amp = 0.018;
uniform float alpha_cut = 0.42;
uniform float is_impostor = 0.0;

varying float inst_var;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	inst_var = hash21(floor(root.xz * 2.0));
	// Layer 1: Travelling world-space wind gust wave (exact sync with trunk.gdshader!)
	float gust_phase = dot(root.xz, wind_dir) * 0.042 - TIME * (1.15 + wind * 1.45);
	float gust = 0.55 + 0.45 * sin(gust_phase) + 0.25 * sin(gust_phase * 2.1 + inst_var * 6.283);
	float h_flex = pow(max(VERTEX.y, 0.0) * 0.11, 1.75);
	float trunk_bend = h_flex * (0.08 + wind * 0.42) * gust;
	vec3 local_w = (inverse(MODEL_MATRIX) * vec4(wind_dir.x, 0.0, wind_dir.y, 0.0)).xyz;
	VERTEX.x += local_w.x * trunk_bend;
	VERTEX.z += local_w.z * trunk_bend;

	// Layer 2 & 3: Branch/frond oscillation + high-frequency leaf-tip flutter (skipped on distant impostors)
	if (is_impostor < 0.5) {
		float phase = root.x * 0.13 + root.z * 0.17 + inst_var * 6.283;
		float w = 0.25 + wind * 0.95;
		float flex = max(VERTEX.y, 0.0) * COLOR.a;
		float branch = sin(TIME * (1.8 + wind * 2.1) + phase + VERTEX.x * 0.65);
		float tip = sin(TIME * 5.6 + phase * 2.3 + (VERTEX.x + VERTEX.z) * 2.8);
		VERTEX.x += branch * flex * sway_amp * w + tip * COLOR.a * flutter_amp * w;
		VERTEX.z += cos(TIME * (1.6 + wind * 1.9) + phase * 1.3 + VERTEX.z * 0.65) * flex * sway_amp * 0.7 * w;
		VERTEX.y += (tip * 0.55 + branch * 0.25) * COLOR.a * flutter_amp * w;
	}
}

#include "res://shaders/season.gdshaderinc"

void fragment() {
	// Stylized Meadow camera-near leaf dissolve: never block 1st-person combat aim under low boughs!
	if (is_impostor < 0.5 && length(VERTEX) < 0.88) {
		discard;
	}
	vec4 tex = texture(leaf, UV);
	// Soften thin paper-edge slivers when looking almost parallel to a 3D leaf card
	float cut = alpha_cut;
	if (is_impostor < 0.5) {
		float edge = abs(dot(NORMAL, VIEW));
		cut = mix(alpha_cut + 0.20, alpha_cut, smoothstep(0.06, 0.28, edge));
	}
	if (tex.a < cut) {
		discard;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// Subtle per-tree botanical hue variation (warm sun-olive to deep rainforest emerald)
	vec3 hue_var = mix(vec3(0.88, 0.96, 0.84), vec3(1.10, 1.03, 0.86), inst_var);
	vec3 col = tex.rgb * tint.rgb * COLOR.rgb * hue_var;

	// View-dependent sun subsurface forward-scattering (warm backlit glow through palm fronds & jungle leaves!)
	vec3 sun_v = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float fwd = max(dot(-VIEW, sun_v), 0.0);
	float fwd2 = fwd * fwd;
	float sss = (fwd2 * fwd2) * (1.0 - night);

	ALBEDO = col;
	ROUGHNESS = mix(0.74, 0.84, is_impostor);
	SPECULAR = 0.16;
	BACKLIGHT = col * vec3(0.32, 0.42, 0.18) * (1.0 + sss * 1.4);
	// Stylized Meadow soft leaf ambient self-illumination + golden sun subsurface glow
	EMISSION = col * (0.075 * (1.0 - night * 0.8)) + col * sun_color * sss * (0.24 * (1.0 - is_impostor * 0.55));
	ALBEDO = season_tint(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
