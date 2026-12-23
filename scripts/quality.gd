class_name Quality
# Graphics and audio settings. Kept apart from the save, so "New voyage" keeps user preferences.

const PATH := "user://graphics.cfg"
const NAMES := ["Low", "Medium", "High", "Ultra"]
# cell: finest water spacing (m); particles: share of rain, spray and wind streaks
const PRESETS := [
	{"cell": 4.0, "msaa": Viewport.MSAA_DISABLED, "scale": 0.7, "shadow": 0.0, "particles": 0.18, "glow": false},
	{"cell": 3.0, "msaa": Viewport.MSAA_2X, "scale": 1.0, "shadow": 0.0, "particles": 0.38, "glow": true},
	{"cell": 2.0, "msaa": Viewport.MSAA_2X, "scale": 1.0, "shadow": 120.0, "particles": 1.0, "glow": true},
	{"cell": 1.4, "msaa": Viewport.MSAA_4X, "scale": 1.0, "shadow": 220.0, "particles": 1.35, "glow": true},
]

static func load_level() -> int:
	var file := ConfigFile.new()
	var fallback := 1 if OS.has_feature("mobile") else 2
	if file.load(PATH) != OK:
		return fallback
	return clampi(int(file.get_value("graphics", "level", fallback)), 0, PRESETS.size() - 1)

static func save_level(level: int) -> void:
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value("graphics", "level", level)
	file.save(PATH)

static func load_audio() -> Dictionary:
	var file := ConfigFile.new()
	var out := {"master": 1.0, "music": 0.75, "muted": false}
	if file.load(PATH) == OK:
		out.master = clampf(float(file.get_value("audio", "master", 1.0)), 0.0, 1.0)
		out.music = clampf(float(file.get_value("audio", "music", 0.75)), 0.0, 1.0)
		out.muted = bool(file.get_value("audio", "muted", false))
	return out

static func save_audio(settings: Dictionary) -> void:
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value("audio", "master", settings.get("master", 1.0))
	file.set_value("audio", "music", settings.get("music", 0.75))
	file.set_value("audio", "muted", settings.get("muted", false))
	file.save(PATH)
