class_name Quality
# Graphics presets. The choice is kept apart from the save, so "New voyage" keeps it.

const PATH := "user://graphics.cfg"
const NAMES := ["Low", "Medium", "High", "Ultra"]
# cell: finest water spacing (m); particles: share of rain, spray and wind streaks
const PRESETS := [
	{"cell": 4.0, "msaa": Viewport.MSAA_DISABLED, "scale": 0.7, "shadow": 0.0, "particles": 0.18},
	{"cell": 3.0, "msaa": Viewport.MSAA_2X, "scale": 1.0, "shadow": 0.0, "particles": 0.38},
	{"cell": 2.0, "msaa": Viewport.MSAA_2X, "scale": 1.0, "shadow": 120.0, "particles": 1.0},
	{"cell": 1.4, "msaa": Viewport.MSAA_4X, "scale": 1.0, "shadow": 220.0, "particles": 1.35},
]

static func load_level() -> int:
	var file := ConfigFile.new()
	var fallback := 1 if OS.has_feature("mobile") else 2
	if file.load(PATH) != OK:
		return fallback
	return clampi(int(file.get_value("graphics", "level", fallback)), 0, PRESETS.size() - 1)

static func save_level(level: int) -> void:
	var file := ConfigFile.new()
	file.set_value("graphics", "level", level)
	file.save(PATH)
