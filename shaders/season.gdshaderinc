// Climate by latitude, so every island material agrees without extra settings:
// snowy far to the north (-z), autumn to the south (+z), tropical around Port Haven.
vec3 season_tint(vec3 col, vec3 world) {
	float wobble = sin(world.x * 0.004) * 90.0;
	float snow = smoothstep(850.0, 1050.0, -world.z + wobble);
	float autumn = smoothstep(650.0, 850.0, world.z + wobble);
	float lum = dot(col, vec3(0.3, 0.6, 0.1));
	float green = clamp((col.g - max(col.r, col.b)) * 6.0 + 0.2, 0.0, 1.0);
	// Leaves and grass turn amber; sand and rock keep their colour
	vec3 amber = mix(vec3(2.3, 0.85, 0.2), vec3(2.6, 1.6, 0.25), fract(floor(world.x / 9.0) * 0.37 + floor(world.z / 9.0) * 0.61)) * lum;
	col = mix(col, amber, autumn * green);
	// Snow settles on everything above the tide line, keeping some shading
	vec3 frost = vec3(0.50, 0.58, 0.70) * (0.45 + lum * 2.2);
	return mix(col, min(frost, vec3(0.92)), snow * 0.8 * smoothstep(0.6, 2.2, world.y));
}
