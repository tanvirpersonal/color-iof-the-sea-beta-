shader_type spatial;
// Plants bend in the wind: the higher the leaf, the further it moves.
render_mode cull_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D leaf : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float wind = 0.3;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = root.x * 0.13 + root.z * 0.17 + float(INSTANCE_ID) * 1.7;
	float bend = max(VERTEX.y, 0.0) * 0.035 * wind;
	VERTEX.x += (sin(TIME * (1.2 + wind * 2.0) + phase) + wind) * bend;
	VERTEX.z += sin(TIME * 1.7 + phase * 1.3) * bend * 0.6;
	VERTEX.y += sin(TIME * 6.0 + phase + VERTEX.x * 3.0) * bend * 0.15;
}

void fragment() {
	vec4 c = texture(leaf, UV) * tint * COLOR;
	// Thin out leaves that are right in front of the camera
	float near = smoothstep(4.0, 10.0, length(VERTEX));
	if (c.a < 0.4 || near < fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.0058))))) {
		discard;
	}
	ALBEDO = c.rgb;
	ROUGHNESS = 0.9;
}
