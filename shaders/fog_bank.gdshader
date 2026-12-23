shader_type spatial;
// A drifting wisp of sea fog: soft edged, torn by moving noise, thin close to the camera.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 color : source_color = vec4(0.7, 0.75, 0.8, 1.0);
uniform float amount = 0.0;

varying float seed;

void vertex() {
	seed = fract(MODEL_MATRIX[3].x * 0.0137 + float(VERTEX_ID) * 0.0);
	// Always turned to face the camera, but kept upright
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(vec3(VIEW_MATRIX[0][0], 0.0, VIEW_MATRIX[2][0]));
	vec3 world = centre + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec2 drift = vec2(TIME * 0.012, TIME * 0.004);
	float n = texture(noise, UV * vec2(1.4, 0.7) + drift).r * 0.65 + texture(noise, UV * vec2(3.5, 1.8) - drift * 1.7).r * 0.35;
	// Round at the ends, flat and soft at the bottom, wispy at the top
	float shape = smoothstep(0.5, 0.1, abs(UV.x - 0.5)) * smoothstep(1.0, 0.65, UV.y) * smoothstep(0.05, 0.75, UV.y);
	ALBEDO = color.rgb;
	ALPHA = shape * smoothstep(0.3, 0.75, n) * amount * smoothstep(12.0, 45.0, length(VERTEX));
}
