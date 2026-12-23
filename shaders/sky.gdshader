shader_type sky;

uniform int sky_quality = 2; // 0 = fast mobile (2 reads), 1 = balanced (5 reads), 2 = full (10 reads)
uniform float storm = 0.0;
uniform float cloudiness = 0.2;
uniform float mist = 0.0;
uniform vec3 mist_color : source_color = vec3(0.64, 0.70, 0.76);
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
	// Warm golden-hour atmospheric scattering around sun & horizon
	if (dusk > 0.005) {
		col += vec3(0.95, 0.36, 0.14) * dusk * pow(s, 3.2) * (1.0 - up * 0.8) * (1.0 - storm);
		col += vec3(0.55, 0.14, 0.28) * dusk * exp(-up * 6.5) * 0.42 * (1.0 - storm);
	}

	// High-altitude windswept cirrus wisps (skipped on fast mobile tier 0)
	if (sky_quality >= 1 && storm < 0.98) {
		vec2 cuv = EYEDIR.xz / (up + 0.22) * 0.08 + cloud_time * vec2(0.0022, 0.0009);
		float cirrus = texture(cloud_noise, cuv * vec2(1.4, 3.6)).r;
		if (sky_quality >= 2) {
			cirrus *= texture(cloud_noise, cuv * 4.1 + 0.2).r;
		} else {
			cirrus = cirrus * cirrus * 1.15;
		}
		float cirrus_m = smoothstep(0.32, 0.68, cirrus) * smoothstep(0.05, 0.35, up) * (1.0 - storm) * 0.35;
		vec3 cirrus_col = mix(horizon_color * 1.2 + 0.08, vec3(1.0, 0.56, 0.34), dusk * 0.75) * mix(1.0, 0.15, night);
		col = mix(col, cirrus_col, cirrus_m);
	}

	// Main cumulus cloud layer
	vec2 uv = EYEDIR.xz / (up + 0.12) * 0.12 + cloud_time * vec2(0.004, 0.0015);
	float n = 0.0;
	float edge = mix(0.72, 0.16, cloudiness);
	float shade = 0.0;
	if (sky_quality == 0) {
		n = texture(cloud_noise, uv).r * 0.66 + texture(cloud_noise, uv * 2.7 + 0.3).r * 0.34;
		shade = smoothstep(edge, edge + 0.46, n) * 0.64;
	} else if (sky_quality == 1) {
		float w = texture(cloud_noise, uv * 1.7).r - 0.5;
		uv += vec2(w, -w * 0.8) * 0.11;
		n = texture(cloud_noise, uv).r * 0.64 + texture(cloud_noise, uv * 2.7 + 0.3).r * 0.36;
		float thick = texture(cloud_noise, uv + l.xz * 0.035).r;
		shade = clamp((thick - n) * 3.8 + smoothstep(edge, edge + 0.55, n) * 0.6, 0.0, 1.0);
	} else {
		vec2 warp = vec2(texture(cloud_noise, uv * 1.7).r, texture(cloud_noise, uv * 1.7 + 0.5).r) - 0.5;
		uv += warp * 0.12;
		n = texture(cloud_noise, uv).r * 0.55 + texture(cloud_noise, uv * 2.7 + 0.3).r * 0.3 + texture(cloud_noise, uv * 7.0).r * 0.15;
		vec2 sunward = uv + l.xz * 0.035;
		float thick = texture(cloud_noise, sunward).r * 0.55 + texture(cloud_noise, sunward * 2.7 + 0.3).r * 0.3 + texture(cloud_noise, sunward * 7.0).r * 0.15;
		shade = clamp((thick - n) * 6.0 + smoothstep(edge, edge + 0.55, n) * 0.6, 0.0, 1.0);
	}
	float cover = smoothstep(edge, edge + 0.28, n) * smoothstep(0.0, 0.1, up);
	float clear = (1.0 - cover) * (1.0 - storm);

	if (night > 0.01) {
		vec3 axis = normalize(vec3(0.75, 0.45, 0.4));
		float band = exp(-pow(dot(EYEDIR, axis) * 3.5, 2.0));
		float dust = texture(cloud_noise, EYEDIR.xy * 1.3 + 0.2).r;
		vec3 milky = mix(vec3(0.12, 0.05, 0.24), vec3(0.04, 0.17, 0.27), dust) * band * smoothstep(0.3, 0.8, dust);
		vec3 starry = stars(EYEDIR, 130.0, 0.042) * 1.7;
		vec3 aurora = vec3(0.0);
		if (sky_quality >= 1) {
			starry += stars(EYEDIR, 320.0, 0.03 + band * 0.12);
			float wave = texture(cloud_noise, vec2(EYEDIR.x * 0.9 + cloud_time * 0.003, 0.5)).r;
			float curtain = exp(-pow((up - 0.2 - wave * 0.2) * 9.0, 2.0)) * smoothstep(0.1, -0.7, EYEDIR.z);
			aurora = mix(vec3(0.02, 0.35, 0.22), vec3(0.2, 0.05, 0.35), smoothstep(0.2, 0.45, up)) * curtain * wave;
		}
		if (sky_quality >= 2) {
			float slot = floor(cloud_time * 0.14);
			float phase = fract(cloud_time * 0.14);
			float active = step(0.86, phase) * step(0.45, hash(vec3(slot, 1.7, 3.3)));
			if (active > 0.5 && up > 0.12) {
				float mt = (phase - 0.86) / 0.14;
				float az = hash(vec3(slot, 5.1, 2.0)) * 6.28318;
				vec3 m_start = normalize(vec3(cos(az), 0.45 + hash(vec3(slot, 9.2, 1.1)) * 0.35, sin(az)));
				vec3 m_dir = normalize(vec3(-sin(az) * 0.7, -0.45, cos(az) * 0.7));
				vec3 head = normalize(m_start + m_dir * mt * 0.45);
				vec3 tail = normalize(m_start + m_dir * max(mt - 0.12, 0.0) * 0.45);
				vec3 ba = head - tail;
				float proj = clamp(dot(EYEDIR - tail, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
				float md = length(EYEDIR - (tail + ba * proj));
				float streak = smoothstep(0.0045, 0.0, md) * proj * sin(mt * 3.14159);
				col += vec3(0.85, 0.94, 1.0) * streak * 2.4 * night * clear;
			}
		}

		col += (milky * 1.3 + starry * smoothstep(0.0, 0.08, up) + aurora) * night * clear;
		float disc = smoothstep(0.99935, 0.99950, s);
		float crater = disc > 0.0 ? texture(cloud_noise, EYEDIR.xy * 14.0).r : 0.5;
		col += (vec3(0.95, 0.97, 1.0) * disc * (0.65 + crater * 0.7) * 1.6
			+ vec3(0.25, 0.35, 0.55) * (pow(s, 300.0) * 0.5 + pow(s, 18.0) * 0.14)) * night * clear;
	}
	col += vec3(1.0, 0.78, 0.48) * (smoothstep(0.9994, 0.9997, s) * 4.2 + pow(s, 45.0) * 0.42 + pow(s, 8.0) * 0.10) * (1.0 - night) * clear;

	vec3 lit = mix(horizon_color * 1.25 + 0.08, horizon_color * 1.4 + 0.01, night);
	lit = mix(lit, vec3(0.98, 0.45, 0.30), dusk * 0.65);
	vec3 cloud = mix(lit, horizon_color * 0.25, clamp(storm * 1.2 * n + storm * 0.3, 0.0, 1.0));
	cloud += vec3(0.3, 0.4, 0.6) * pow(s, 30.0) * night * 0.5 * (1.0 - storm);
	cloud *= 1.0 - shade * 0.42;
	cloud += horizon_color * pow(s, 8.0) * (1.0 - smoothstep(edge, edge + 0.3, n)) * 0.68 * (1.0 - storm);
	col = mix(col, cloud, cover * mix(0.97, 0.75, night * (1.0 - storm)));

	if (rainbow > 0.01) {
		vec3 anti = normalize(vec3(-l.x, -0.25, -l.z));
		float t = (acos(clamp(dot(EYEDIR, anti), -1.0, 1.0)) - 0.70) / 0.07;
		if (t > 0.0 && t < 1.0) {
			vec3 hue = clamp(abs(mod((1.0 - t) * 4.5 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
			col += hue * sin(t * 3.14159) * 0.25 * rainbow * smoothstep(0.0, 0.08, up);
		}
	}

	if (flash > 0.05 && bolt > 0.0) {
		float x = atan(EYEDIR.x, -EYEDIR.z) - (fract(bolt * 7.31) - 0.5) * 2.0;
		float jag = (texture(cloud_noise, vec2(up * 2.2, bolt)).r - 0.5) * 0.5 + (texture(cloud_noise, vec2(up * 9.0, bolt + 0.4)).r - 0.5) * 0.09;
		float d = abs(x - jag);
		col += vec3(0.7, 0.75, 1.0) * (smoothstep(0.006, 0.0, d) * 3.0 + exp(-d * 30.0) * 0.35) * flash * step(up, 0.5);
	}
	float veil = smoothstep(0.0, 0.7, mist) * (1.0 - 0.7 * smoothstep(0.02, 0.75, up));
	col = mix(col, mist_color, veil);
	if (mist > 0.01) {
		col += mist_color * pow(s, 24.0) * mist * 0.5;
	}
	COLOR = col + vec3(0.45, 0.5, 0.7) * flash * (0.2 + cover * n);
}
