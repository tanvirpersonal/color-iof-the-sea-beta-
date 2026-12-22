shader_type spatial;
// Expanding ring where a drop hits, riding the same waves as water.gdshader
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 waves[6];
uniform float wave_time = 0.0;

varying float age;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX * (0.25 + age), 1.0)).xyz;
	p.y = 0.0;
	vec3 offset = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec2 d = waves[i].xy;
		float k = waves[i].z;
		float a = waves[i].w;
		float ph = k * dot(d, p.xz) - sqrt(9.8 * k) * wave_time;
		offset += vec3(d.x * 0.75 * a * cos(ph), a * sin(ph), d.y * 0.75 * a * cos(ph));
	}
	vec3 world = p + offset + vec3(0.0, 0.06, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.55, 0.8, r) * (1.0 - smoothstep(0.8, 1.0, r));
	ALBEDO = vec3(0.8, 0.86, 0.92);
	ALPHA = ring * (1.0 - age) * 0.6;
}
