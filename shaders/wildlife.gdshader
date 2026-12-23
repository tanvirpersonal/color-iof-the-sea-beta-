shader_type spatial;
// Animated vertex shader for soaring seabirds (mode 0) and undulating reef mantas (mode 1)
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.92, 0.92, 0.90);
uniform vec3 glow_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float glow_strength = 0.0;
uniform float speed = 5.5;
uniform float amp = 0.24;
uniform float mode = 0.0; // 0 = wing flap, 1 = manta undulate

void vertex() {
	float id_phase = float(INSTANCE_ID) * 2.17 + MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.11;
	float span = abs(VERTEX.x);
	if (mode < 0.5) {
		// Gull wings flap smoothly in cycles with brief soaring glides
		float cycle = sin(TIME * speed + id_phase);
		float glide = smoothstep(-0.3, 0.4, sin(TIME * 0.7 + id_phase * 0.5));
		VERTEX.y += cycle * smoothstep(0.08, 0.9, span) * amp * (0.35 + 0.65 * glide);
	} else {
		// Manta ray graceful sine-wave wing undulation
		float wave = sin(TIME * speed - VERTEX.z * 2.2 - span * 2.4 + id_phase);
		VERTEX.y += wave * smoothstep(0.15, 1.4, span) * amp;
	}
}

void fragment() {
	ALBEDO = base_color;
	ROUGHNESS = mode < 0.5 ? 0.78 : 0.34;
	EMISSION = glow_color * glow_strength;
}
