// Waves made by the ship itself. ship = x, z, heading, power (0 = stopped, 1 = fast)
uniform vec4 ship = vec4(0.0);

float ship_wave(vec2 p, float t) {
	vec2 rel = p - ship.xy;
	vec2 f = vec2(-sin(ship.z), -cos(ship.z));
	float along = dot(rel, f);
	float x = dot(rel, vec2(-f.y, f.x));
	float back = 10.0 - along; // distance behind the bow
	// Far away there is nothing to add, and the sums below would overflow
	if (length(rel) > 160.0) {
		return 0.0;
	}
	back = max(back, -4.0);
	// Two arms of swell opening in a V from the bow
	float arm = abs(x) - (3.0 + back * 0.36);
	float env = exp(-arm * arm / (8.0 + back * 0.6)) * smoothstep(-3.0, 4.0, back) * exp(-back / 50.0);
	float h = env * cos(arm * 0.7 - t * 2.0) * 0.8 * ship.w;
	// Cross waves trailing inside the V
	float inside = 1.0 - smoothstep(-6.0, 0.0, arm);
	h += cos(back * 0.55 - t * 1.5) * 0.22 * inside * smoothstep(14.0, 24.0, back) * exp(-back / 45.0) * ship.w;
	// Rings spreading from the rocking hull
	float d = length(vec2(x * 2.0, along));
	h += sin(d * 0.8 - t * 2.6) * 0.09 * smoothstep(8.0, 12.0, d) * exp(-max(d - 12.0, 0.0) / 10.0) * (1.0 - ship.w * 0.7);
	return h * (1.0 - smoothstep(110.0, 160.0, length(rel)));
}
