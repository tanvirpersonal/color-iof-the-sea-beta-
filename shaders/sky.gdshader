shader_type sky;

uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float cloud_time = 0.0;
uniform float bolt = 0.0; // random seed of the current lightning bolt
uniform vec3 light_dir = vec3(0.0, 0.3, -1.0);
uniform vec3 horizon_color : source_color;
uniform vec3 zenith_color : source_color;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

vec3 stars(vec3 d, float scale, float amount) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	float h = hash(cell);
	float dot_ = smoothstep(0.42, 0.05, length(fract(p) - 0.5));
	float twinkle = 0.7 + 0.3 * sin(cloud_time * (1.0 + h * 4.0) + h * 40.0);
	vec3 tint = mix(vec3(0.65, 0.78, 1.0), vec3(1.0, 0.85, 0.65), hash(cell + 3.1));
	return tint * dot_ * step(1.0 - amount, h) * twinkle;
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 col = mix(horizon_color, zenith_color, pow(up, 0.45));
	vec3 l = normalize(light_dir);
	float s = max(dot(EYEDIR, l), 0.0);
	col += vec3(0.9, 0.32, 0.12) * dusk * pow(s, 4.0) * (1.0 - up) * (1.0 - storm);
	col += vec3(0.55, 0.12, 0.25) * dusk * exp(-up * 7.0) * 0.35 * (1.0 - storm);

	vec2 uv = EYEDIR.xz / (up + 0.12) * 0.12 + cloud_time * vec2(0.004, 0.0015);
	float n = texture(cloud_noise, uv).r * 0.65 + texture(cloud_noise, uv * 2.7 + 0.3).r * 0.35;
	float cover = smoothstep(mix(0.58, 0.12, storm), mix(0.85, 0.62, storm), n) * smoothstep(0.0, 0.1, up);
	float clear = (1.0 - cover) * (1.0 - storm);

	if (night > 0.01) {
		// Milky way: a tilted band with coloured dust and crowded stars
		vec3 axis = normalize(vec3(0.75, 0.45, 0.4));
		float band = exp(-pow(dot(EYEDIR, axis) * 3.5, 2.0));
		float dust = texture(cloud_noise, EYEDIR.xy * 1.3 + 0.2).r;
		vec3 milky = mix(vec3(0.12, 0.05, 0.24), vec3(0.04, 0.17, 0.27), dust) * band * smoothstep(0.3, 0.8, dust);
		vec3 starry = stars(EYEDIR, 130.0, 0.035) * 1.6 + stars(EYEDIR, 320.0, 0.03 + band * 0.12);
		// Soft green-violet aurora low in the north
		float wave = texture(cloud_noise, vec2(EYEDIR.x * 0.9 + cloud_time * 0.003, 0.5)).r;
		float curtain = exp(-pow((up - 0.2 - wave * 0.2) * 9.0, 2.0)) * smoothstep(0.1, -0.7, EYEDIR.z);
		vec3 aurora = mix(vec3(0.02, 0.35, 0.22), vec3(0.2, 0.05, 0.35), smoothstep(0.2, 0.45, up)) * curtain * wave;
		col += (milky * 1.3 + starry * smoothstep(0.0, 0.08, up) + aurora) * night * clear;
		// Moon with craters and halo
		float disc = smoothstep(0.99935, 0.99950, s);
		float crater = texture(cloud_noise, EYEDIR.xy * 14.0).r;
		col += (vec3(0.95, 0.97, 1.0) * disc * (0.65 + crater * 0.7) * 1.6
			+ vec3(0.25, 0.35, 0.55) * (pow(s, 300.0) * 0.5 + pow(s, 18.0) * 0.12)) * night * clear;
	}
	col += vec3(1.0, 0.75, 0.45) * (smoothstep(0.9994, 0.9997, s) * 4.0 + pow(s, 50.0) * 0.35) * (1.0 - night) * clear;

	vec3 lit = mix(horizon_color * 1.25 + 0.08, horizon_color * 1.4 + 0.01, night);
	lit = mix(lit, vec3(0.95, 0.42, 0.32), dusk * 0.6);
	vec3 cloud = mix(lit, horizon_color * 0.25, clamp(storm * 1.2 * n + storm * 0.3, 0.0, 1.0));
	cloud += vec3(0.3, 0.4, 0.6) * pow(s, 30.0) * night * 0.5 * (1.0 - storm);
	col = mix(col, cloud, cover * mix(1.0, 0.75, night * (1.0 - storm)));

	// Forked lightning
	if (flash > 0.05 && bolt > 0.0) {
		float x = atan(EYEDIR.x, -EYEDIR.z) - (fract(bolt * 7.31) - 0.5) * 2.0;
		float jag = (texture(cloud_noise, vec2(up * 2.2, bolt)).r - 0.5) * 0.5 + (texture(cloud_noise, vec2(up * 9.0, bolt + 0.4)).r - 0.5) * 0.09;
		float d = abs(x - jag);
		col += vec3(0.7, 0.75, 1.0) * (smoothstep(0.006, 0.0, d) * 3.0 + exp(-d * 30.0) * 0.35) * flash * step(up, 0.5);
	}
	COLOR = col + vec3(0.45, 0.5, 0.7) * flash * (0.2 + cover * n);
}
