shader_type spatial;
// Thin motion-blurred drops that pick up the colour behind them
render_mode unshaded, cull_disabled, depth_draw_never;

varying float fade;

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 to_eye = CAMERA_POSITION_WORLD - pos;
	float dist = length(to_eye);
	vec3 side = normalize(cross(axis, to_eye));
	float h = hash(float(INSTANCE_ID));
	// Most drops are short and faint, a few are long and catch the light
	float len = mix(0.35, 1.25, h * h);
	// Widen with distance so far drops do not break up into dots
	float width = mix(0.7, 1.3, hash(float(INSTANCE_ID) + 7.0)) * max(1.0, dist / 20.0);
	// Fade drops that would smear across the lens, and thin out the distance
	fade = smoothstep(3.0, 12.0, dist) * (1.0 - smoothstep(60.0, 120.0, dist)) * mix(0.35, 1.0, hash(float(INSTANCE_ID) + 3.0));
	// Drifting curtains of heavier and lighter rain
	fade *= 0.65 + 0.35 * sin(pos.x * 0.13 + TIME * 1.7) * sin(pos.z * 0.11 - TIME * 1.1);
	vec3 world = pos + side * VERTEX.x * width + axis * VERTEX.y * len;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.7, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y));
	ALBEDO = vec3(0.62, 0.69, 0.78);
	ALPHA = across * along * fade * 0.55;
}
