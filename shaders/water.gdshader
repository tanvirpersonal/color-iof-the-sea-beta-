shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_schlick_ggx;

uniform vec4 waves[6];
uniform vec4 islands[8]; // xy = island center xz, z = radius, w = 1 if active
uniform sampler2D coast_map : filter_linear, repeat_enable; // waterline radius by angle, one row per island
uniform vec4 ship_hull = vec4(0.0); // x = half_beam, y = bow_len, z = stern_len, w = 1 if active
uniform int water_quality = 2; // 0 = fast mobile, 1 = balanced, 2 = full
uniform float wave_time = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform vec3 horizon_color : source_color;
uniform vec3 zenith_color : source_color;
uniform float night = 0.0;
uniform vec3 light_dir = vec3(0.0, 0.3, -1.0);
uniform vec3 light_color : source_color = vec3(1.0);
uniform vec2 wind_dir = vec2(0.0, 1.0);
uniform float wind_power = 0.4;
uniform vec2 flow = vec2(0.0);
uniform vec2 blow = vec2(0.0); // distance the wind has pushed the ripples
uniform sampler2D ripple_normal : filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
#include "res://shaders/shipwave.gdshaderinc"

varying vec3 world_pos;
varying vec3 wave_normal;
varying float crest;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fade = 1.0 - smoothstep(250.0, 700.0, distance(p.xz, CAMERA_POSITION_WORLD.xz));
	vec3 offset = vec3(0.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	float squeeze = 0.0;
	int wave_n = water_quality == 0 ? 3 : (water_quality == 1 ? 4 : 6);
	for (int i = 0; i < 6; i++) {
		if (i >= wave_n) {
			break;
		}
		vec2 d = waves[i].xy;
		float k = waves[i].z;
		float a = waves[i].w * fade;
		float ph = k * dot(d, p.xz) - sqrt(9.8 * k) * wave_time;
		offset += vec3(d.x * 0.75 * a * cos(ph), a * sin(ph), d.y * 0.75 * a * cos(ph));
		n.xz -= d * k * a * cos(ph);
		n.y -= 0.75 * k * a * sin(ph);
		squeeze += k * a * sin(ph);
	}
	vec2 sdiff = p.xz - ship.xy;
	float sw_lim2 = water_quality == 0 ? 4900.0 : 25600.0;
	if (dot(sdiff, sdiff) < sw_lim2) {
		offset.y += ship_wave(p.xz + offset.xz, wave_time);
	}
	VERTEX += offset;
	world_pos = p + offset;
	wave_normal = n;
	crest = squeeze;
}

void fragment() {
	vec2 uv = world_pos.xz;
	// Keep the ship's watertight interior (Lower Gun Deck & Cargo Hold) bone-dry!
	if (ship_hull.w > 0.5) {
		vec2 srel = uv - ship.xy;
		vec2 sf = vec2(-sin(ship.z), -cos(ship.z));
		float salong = dot(srel, sf);
		float sside = abs(dot(srel, vec2(-sf.y, sf.x)));
		if (salong > -ship_hull.z && salong < ship_hull.y) {
			float u = clamp((ship_hull.y - salong) / max(ship_hull.y + ship_hull.z, 0.1), 0.0, 1.0);
			float taper = u < 0.42 ? pow(u / 0.42, 0.58) : mix(1.0, 0.62, pow((u - 0.42) / 0.58, 1.5));
			if (sside < ship_hull.x * taper) {
				discard;
			}
		}
	}
	// Ripples run with the wind, the whole surface slides with the current
	vec2 run = blow;
	vec2 drift = uv - flow;
	vec3 r1 = texture(ripple_normal, (drift - run * 0.9) / 23.0 + wave_time * vec2(0.012, 0.007)).rgb * 2.0 - 1.0;
	vec2 rip = r1.xy;
	if (water_quality >= 1) {
		vec3 r2 = texture(ripple_normal, (drift - run * 1.6) / 7.0 + vec2(0.37, 0.11) - wave_time * vec2(0.035, -0.02)).rgb * 2.0 - 1.0;
		if (water_quality >= 2) {
			vec3 r3 = texture(ripple_normal, (uv + run * 0.4) / 2.6 + wave_time * vec2(-0.08, 0.09)).rgb * 2.0 - 1.0;
			r2.xy += r3.xy * 0.5 * (0.4 + wind_power);
		}
		rip += r2.xy;
	} else {
		rip *= 1.35;
	}
	float dist = length(VERTEX);
	float detail = mix(0.3, 1.0, wind_power) / (1.0 + dist * 0.006);
	vec3 n = normalize(normalize(wave_normal) + vec3(rip.x, 0.0, rip.y) * detail);

	// Slope of the ship's own waves (bounded so open-ocean & distant pixels skip 3x evaluations)
	float sw = 0.0;
	if (water_quality >= 1 && (water_quality >= 2 || dist < 115.0)) {
		vec2 sdiff = uv - ship.xy;
		float max_sw2 = water_quality == 1 ? 5625.0 : 25600.0;
		if (dot(sdiff, sdiff) < max_sw2) {
			sw = ship_wave(uv, wave_time);
			vec2 slope = vec2(ship_wave(uv + vec2(0.4, 0.0), wave_time) - sw, ship_wave(uv + vec2(0.0, 0.4), wave_time) - sw) / 0.4;
			n = normalize(n - vec3(slope.x, 0.0, slope.y) * 1.6);
		}
	}

	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 ldir = normalize(light_dir);
	float ndv = 1.0 - max(dot(n, view), 0.0);
	float ndv2 = ndv * ndv;
	float fresnel = 0.02 + 0.98 * (ndv2 * ndv2 * ndv);
	vec3 refl = reflect(-view, n);
	float sky_t = water_quality <= 1 ? sqrt(max(refl.y, 0.0)) : pow(max(refl.y, 0.0), 0.45);
	vec3 sky = mix(horizon_color, zenith_color, sky_t);

	float noise = texture(foam_noise, (drift - run * 1.2) / 11.0).r;
	float fine_foam = (water_quality >= 2 || (water_quality == 1 && dist < 140.0)) ? texture(foam_noise, drift / 3.2 + wave_time * 0.02).r : noise;

	// Tropical coastal shallows & animated shoreline surf (fast bounding reject skips >90% of ocean pixels!)
	float shallow = 0.0;
	float shore_foam = 0.0;
	float coast_wobble = (noise - 0.5) * 14.0;
	int max_isl = water_quality == 0 ? 3 : (water_quality == 1 ? 4 : 8);
	for (int i = 0; i < 8; i++) {
		if (i >= max_isl) {
			break;
		}
		if (islands[i].w > 0.5) {
			vec2 idiff = uv - islands[i].xy;
			float reach = islands[i].z * 1.5 + 68.0;
			float d2 = dot(idiff, idiff);
			if (d2 < reach * reach) {
				float coast = textureLod(coast_map, vec2(atan(idiff.y, idiff.x) / TAU, (float(i) + 0.5) / 8.0), 0.0).r;
				float edge_d = sqrt(d2) - coast + coast_wobble * 0.15;
				float s_band = 1.0 - smoothstep(-8.0, 46.0 + islands[i].z * 0.22, edge_d);
				shallow = max(shallow, s_band);
				float beach_edge = (1.0 - smoothstep(-3.0, 4.5, abs(edge_d))) * smoothstep(0.32, 0.68, fine_foam + 0.15);
				if (water_quality >= 1) {
					float surf_zone = (1.0 - smoothstep(-2.0, 14.0, edge_d)) * smoothstep(-14.0, -2.0, edge_d);
					float wave_ring = sin(edge_d * 0.55 + wave_time * 1.9 + noise * 4.5);
					float lap = smoothstep(0.25, 0.82, wave_ring) * surf_zone * smoothstep(0.28, 0.72, fine_foam + 0.2);
					shore_foam = max(shore_foam, max(lap * 0.75, beach_edge * 0.85));
				} else {
					shore_foam = max(shore_foam, beach_edge * 0.85);
				}
			}
		}
	}

	// Long wind streaks of foam in rough weather
	float streak = 0.0;
	if (storm > 0.52) {
		vec2 wdir = normalize(wind_dir + vec2(0.0001, 0.0));
		vec2 along = vec2(dot(uv - run * 3.0, wdir) / 60.0, dot(uv, vec2(-wdir.y, wdir.x)) / 5.0);
		streak = smoothstep(0.62, 0.85, texture(foam_noise, along).r) * smoothstep(0.55, 1.0, storm);
	}
	float limit = mix(0.33, 0.2, storm);
	float foam = smoothstep(limit, limit + 0.3, crest + (noise - 0.5) * 0.45);
	foam *= smoothstep(0.35, 0.65, fine_foam + foam * 0.3);
	foam = clamp(foam + streak * 0.45 + shore_foam * 0.82 + smoothstep(0.22, 0.55, sw) * smoothstep(0.4, 0.7, noise) * ship.w, 0.0, 1.0);

	vec3 deep = mix(vec3(0.004, 0.032, 0.060), vec3(0.008, 0.022, 0.028), storm);
	vec3 turquoise = mix(vec3(0.018, 0.34, 0.36), vec3(0.020, 0.11, 0.12), storm) * mix(1.0, 0.24, night);
	vec3 base_water = mix(deep, turquoise, shallow * 0.90);

	// Subsurface translucent emerald-cyan scattering through backlit wave crests
	float sb = max(dot(view, -ldir), 0.0);
	float sun_back = (sb * sb * sb) * (1.0 - night) * (1.0 - storm * 0.7);
	float scatter = clamp(world_pos.y * 0.26 + 0.22 + crest * 0.25, 0.0, 1.0) * max(dot(view, n), 0.0);
	vec3 water = base_water + vec3(0.005, 0.11, 0.10) * scatter + vec3(0.02, 0.18, 0.15) * sun_back * clamp(crest + 0.3, 0.0, 1.0);

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(water * (1.0 - fresnel), vec3(0.78, 0.84, 0.86) * (1.0 - night * 0.68), foam);
	ROUGHNESS = mix(0.07 + storm * 0.18, 0.88, foam);
	SPECULAR = 0.24;
	// Sun or moon glitter path
	float spec = max(dot(refl, ldir), 0.0);
	vec3 glitter = light_color * (pow(spec, 340.0) * 3.2 + pow(spec, 36.0) * 0.22) * (1.0 - storm * 0.92) * (1.0 - foam);
	// Glowing bioluminescent plankton on night crests & tropical shallows
	vec3 glow = vec3(0.0);
	if (night > 0.02) {
		float bio = night * (foam * smoothstep(0.50, 0.78, noise) + shallow * 0.16 * smoothstep(0.55, 0.82, fine_foam));
		glow = vec3(0.02, 0.32, 0.42) * bio;
	}
	EMISSION = sky * fresnel * (1.0 - foam * 0.85) + water * mix(0.55, 0.42, night) + vec3(0.003, 0.010, 0.022) * night * (1.0 - storm * 0.5) + foam * (horizon_color * 0.36 + flash * 0.32) + glitter + glow;
}
