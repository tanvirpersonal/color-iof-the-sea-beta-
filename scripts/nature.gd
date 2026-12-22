class_name Nature
# Wind, ocean current and the day-night clock.

const DAY := 420.0  # seconds for a full day and night

static var clock := 0.72  # 0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset
static var wind_angle := 0.6
static var wind_power := 0.4
static var base_wind := 0.3  # set by the weather
static var _t := 0.0

static func update(delta: float, storm: float) -> void:
	_t += delta
	clock = fposmod(clock + delta / DAY, 1.0)
	wind_angle = 0.6 + sin(_t * 0.013) * 1.4 + sin(_t * 0.031) * 0.5
	# Gusts: two slow rhythms, stronger in rough weather
	var gust := sin(_t * 0.7) * 0.6 + sin(_t * 1.9 + 1.0) * 0.4
	wind_power = clampf(base_wind + gust * 0.06 * (1.0 + storm * 2.5), 0.1, 1.0)

# Direction the wind blows towards
static func wind() -> Vector3:
	return Vector3(sin(wind_angle), 0, cos(wind_angle))

# Drift of the water in metres per second. Broad, slow streams that vary over the map.
static func current(p: Vector3) -> Vector3:
	var a := sin(p.x / 310.0) * 2.0 + cos(p.z / 270.0) * 2.0
	return Vector3(cos(a), 0, sin(a)) * (0.8 + 0.6 * sin((p.x + p.z) / 190.0))

# 1 in deep night, 0 in daylight
static func night() -> float:
	return smoothstep(-0.12, 0.22, cos(clock * TAU))

# 1 around sunrise and sunset
static func dusk() -> float:
	return 1.0 - smoothstep(0.02, 0.38, absf(cos(clock * TAU)))

# Towards the sun by day and the moon by night. Kept low so it stays in view.
static func light_dir() -> Vector3:
	if night() > 0.5:
		return Vector3(-0.42, 0.25, -0.87).normalized()
	var h := 0.09 + 0.55 * maxf(-cos(clock * TAU), 0.0)
	return Vector3(-sin(clock * TAU) * 0.8, h, -0.6).normalized()
