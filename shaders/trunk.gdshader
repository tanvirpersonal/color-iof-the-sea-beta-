shader_type spatial;
// Synchronized GTA 6-style hierarchical tree trunk bend (matches foliage.gdshader gust wave exactly!)
// + per-instance organic bark tone variation via world-position hash.

uniform sampler2D bark_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float wind = 0.3;
uniform vec2 wind_dir = vec2(0.56, 0.82);

varying float inst_var;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	inst_var = hash21(floor(root.xz * 2.0));
	// Travelling world-space wind gust wave (exact same phase & amplitude as foliage.gdshader!)
	float gust_phase = dot(root.xz, wind_dir) * 0.042 - TIME * (1.15 + wind * 1.45);
	float gust = 0.55 + 0.45 * sin(gust_phase) + 0.25 * sin(gust_phase * 2.1 + inst_var * 6.283);
	float h_flex = pow(max(VERTEX.y, 0.0) * 0.11, 1.75);
	float bend = h_flex * (0.08 + wind * 0.42) * gust;
	// Bend smoothly in local space aligned with world wind direction
	vec3 local_w = (inverse(MODEL_MATRIX) * vec4(wind_dir.x, 0.0, wind_dir.y, 0.0)).xyz;
	VERTEX.x += local_w.x * bend;
	VERTEX.z += local_w.z * bend;
}

void fragment() {
	vec3 tex = texture(bark_tex, UV).rgb;
	vec3 col = tex * tint.rgb * COLOR.rgb * mix(0.86, 1.14, inst_var);
	ALBEDO = col;
	ROUGHNESS = 0.90;
	SPECULAR = 0.12;
}
