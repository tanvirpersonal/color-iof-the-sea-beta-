shader_type sky;

uniform float storm = 0.0;
uniform float cloudiness = 0.2;
uniform float mist = 0.0;
uniform float rainbow = 0.0;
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

	// Cloud layer: warped noise gives ragged edges, a second look towards the sun gives volume
	vec2 uv = EYEDIR.xz / (up + 0.12) * 0.12 + cloud_time * vec2(0.004, 0.0015);
	vec2 warp = vec2(texture(cloud_noise, uv * 1.7).r, texture(cloud_noise, uv * 1.7 + 0.5).r) - 0.5;
	uv += warp * 0.12;
	float n = texture(cloud_noise, uv).r * 0.55 + texture(cloud_noise, uv * 2.7 + 0.3).r * 0.3 + texture(cloud_noise, uv * 7.0).r * 0.15;
	float edge = mix(0.72, 0.16, cloudiness);
	float cover = smoothstep(edge, edge + 0.28, n) * smoothstep(0.0, 0.1, up);
	vec2 sunward = uv + l.xz * 0.035;
	float thick = texture(cloud_noise, sunward).r * 0.55 + texture(cloud_noise, sunward * 2.7 + 0.3).r * 0.3 + texture(cloud_noise, sunward * 7.0).r * 0.15;
	float shade = clamp((thick - n) * 6.0 + smoothstep(edge, edge + 0.55, n) * 0.6, 0.0, 1.0);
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
	cloud *= 1.0 - shade * 0.42; // shaded undersides
	cloud += horizon_color * pow(s, 8.0) * (1.0 - smoothstep(edge, edge + 0.3, n)) * 0.6 * (1.0 - storm); // bright rims near the sun
	col = mix(col, cloud, cover * mix(0.97, 0.75, night * (1.0 - storm)));

	// Rainbow opposite the sun
	if (rainbow > 0.01) {
		vec3 anti = normalize(vec3(-l.x, -0.25, -l.z));
		float t = (acos(clamp(dot(EYEDIR, anti), -1.0, 1.0)) - 0.70) / 0.07;
		if (t > 0.0 && t < 1.0) {
			vec3 hue = clamp(abs(mod((1.0 - t) * 4.5 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
			col += hue * sin(t * 3.14159) * 0.22 * rainbow * smoothstep(0.0, 0.08, up);
		}
	}

	// Forked lightning
	if (flash > 0.05 && bolt > 0.0) {
		float x = atan(EYEDIR.x, -EYEDIR.z) - (fract(bolt * 7.31) - 0.5) * 2.0;
		float jag = (texture(cloud_noise, vec2(up * 2.2, bolt)).r - 0.5) * 0.5 + (texture(cloud_noise, vec2(up * 9.0, bolt + 0.4)).r - 0.5) * 0.09;
		float d = abs(x - jag);
		col += vec3(0.7, 0.75, 1.0) * (smoothstep(0.006, 0.0, d) * 3.0 + exp(-d * 30.0) * 0.35) * flash * step(up, 0.5);
	}
	// Sea mist swallows the horizon
	col = mix(col, horizon_color, mist * (1.0 - smoothstep(0.0, 0.45, up)));
	COLOR = col + vec3(0.45, 0.5, 0.7) * flash * (0.2 + cover * n);
}
