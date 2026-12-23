shader_type spatial;
// Soft atmospheric volumetric rotating beam for Port Haven's coastal lighthouse
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 beam_color : source_color = vec3(1.0, 0.86, 0.50);
uniform float intensity = 0.45;

void fragment() {
	// Cone UV.y runs 0 at lantern -> 1 at far end
	float along = smoothstep(0.0, 0.12, UV.y) * pow(1.0 - UV.y, 2.6);
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float a = along * edge * intensity;
	ALBEDO = beam_color * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
