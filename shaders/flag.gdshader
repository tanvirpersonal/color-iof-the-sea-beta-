shader_type spatial;
render_mode cull_disabled;

uniform float wind = 0.5;

void vertex() {
	float a = TIME * (5.0 + wind * 8.0) - UV.x * 9.0;
	VERTEX.x += sin(a) * 0.22 * UV.x;
	VERTEX.y += sin(a * 0.7) * 0.06 * UV.x;
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

float femur_bone(vec2 p, vec2 a, vec2 b) {
	vec2 ba = b - a;
	float len = length(ba);
	vec2 dir = ba / len;
	vec2 nrm = vec2(-dir.y, dir.x);
	float t = clamp(dot(p - a, dir) / len, 0.0, 1.0);
	// Waisted bone shaft flaring toward condyles
	float flare = exp(-pow(t / 0.16, 2.0)) + exp(-pow((1.0 - t) / 0.16, 2.0));
	float r = 0.024 + 0.016 * flare;
	float d = seg_dist(p, a, b) - r;
	// Double condyle knobs at both epiphyses
	d = min(d, length(p - (a - dir * 0.012 + nrm * 0.032)) - 0.036);
	d = min(d, length(p - (a - dir * 0.012 - nrm * 0.032)) - 0.036);
	d = min(d, length(p - (b + dir * 0.012 + nrm * 0.032)) - 0.036);
	d = min(d, length(p - (b + dir * 0.012 - nrm * 0.032)) - 0.036);
	return d;
}

void fragment() {
	// p.x in [-0.8..0.8], p.y in [-0.5 (top)..0.5 (bottom)]
	vec2 p = (UV - 0.5) * vec2(1.62, 1.0);
	float aa = 0.010;

	// Crossed anatomical femur bones behind the skull
	float d_bones = min(
		femur_bone(p, vec2(-0.42, -0.24), vec2(0.42, 0.28)),
		femur_bone(p, vec2(-0.42, 0.28), vec2(0.42, -0.24))
	);
	float m_bones = 1.0 - smoothstep(-aa, aa, d_bones);

	// Anatomical Pirate Skull: cranium + flared cheekbones + maxilla + mandible
	vec2 q = vec2(abs(p.x), p.y);
	float d_cranium = length((p - vec2(0.0, -0.14)) * vec2(0.95, 1.08)) - 0.205;
	float d_cheeks = length((q - vec2(0.115, -0.02)) * vec2(1.0, 1.45)) - 0.095;
	float d_maxilla = max(q.x - 0.115, abs(p.y - 0.07) - 0.075) - 0.018;
	float d_jaw = max(q.x - (0.098 - max(0.0, p.y - 0.15) * 0.25), abs(p.y - 0.175) - 0.052) - 0.018;
	float d_skull = min(min(d_cranium, d_cheeks), min(d_maxilla, d_jaw));
	float m_skull = 1.0 - smoothstep(-aa, aa, d_skull);

	// Black gap halo separating foreground skull cleanly from background crossbones
	float m_halo = 1.0 - smoothstep(-aa, aa, d_skull - 0.022);

	// Scowling angled pirate eye sockets
	vec2 ep = q - vec2(0.082, -0.075);
	vec2 er = vec2(ep.x * 0.94 + ep.y * 0.34, -ep.x * 0.34 + ep.y * 0.94);
	float d_eyes = length(er * vec2(1.0, 1.25)) - 0.056;
	float m_eyes = 1.0 - smoothstep(-aa, aa, d_eyes);

	// Inverted-heart piriform nasal cavity
	vec2 np = vec2(q.x, p.y - 0.005);
	float nw = 0.012 + clamp((np.y + 0.035) * 0.55, 0.0, 0.036);
	float d_nose = max(np.x - nw, abs(np.y) - 0.036);
	d_nose = max(d_nose, -(length(p - vec2(0.0, 0.042)) - 0.014));
	float m_nose = 1.0 - smoothstep(-aa, aa, d_nose);

	// Mouth parting line & individual vertical teeth grooves
	float m_mouth = (1.0 - smoothstep(0.0, 0.009, abs(p.y - 0.135))) * step(q.x, 0.105);
	float teeth_zone = step(abs(p.y - 0.135), 0.036) * step(q.x, 0.095);
	float teeth_slots = (1.0 - smoothstep(0.0, 0.006, abs(fract(p.x / 0.034 + 0.5) - 0.5) * 0.034)) * teeth_zone;

	// Crimson pirate bandana across the skull forehead
	float band_y = -0.185 + 0.035 * p.x * p.x * 4.0;
	float d_band = max(abs(p.y - band_y) - 0.042, d_cranium - 0.012);
	float m_band = 1.0 - smoothstep(-aa, aa, d_band);

	float cloth_weave = 0.92 + 0.08 * sin(UV.x * 120.0) * sin(UV.y * 85.0);
	vec3 bg = vec3(0.012, 0.012, 0.014) * cloth_weave;
	vec3 ivory = vec3(0.84, 0.79, 0.67) * cloth_weave;
	vec3 crimson = vec3(0.52, 0.07, 0.045) * cloth_weave;

	float bone_mask = clamp(m_bones * (1.0 - m_halo) + m_skull, 0.0, 1.0);
	float cutouts = clamp(m_eyes + m_nose + m_mouth + teeth_slots * 0.85, 0.0, 1.0);
	vec3 col = mix(bg, ivory, bone_mask * (1.0 - cutouts));
	col = mix(col, crimson, m_band);

	ALBEDO = col;
	ROUGHNESS = 0.90;
}
