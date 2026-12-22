shader_type spatial;
// A soft streak that turns to face the camera around its falling direction
render_mode unshaded, cull_disabled, depth_draw_never;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(MODEL_MATRIX[1].xyz);
	vec3 side = normalize(cross(axis, CAMERA_POSITION_WORLD - pos));
	float size = 0.6 + 0.8 * fract(float(INSTANCE_ID) * 0.618);
	vec3 world = pos + side * VERTEX.x * size + axis * VERTEX.y * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	// Bright near the falling head, fading along the tail
	float along = smoothstep(0.0, 0.85, UV.y) * (1.0 - smoothstep(0.92, 1.0, UV.y));
	ALBEDO = vec3(0.72, 0.8, 0.9);
	ALPHA = across * along * 0.55;
}
