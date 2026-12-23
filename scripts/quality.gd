class_name Quality
# Multi-tier graphics, hardware auto-detection, dynamic 3D resolution governor, and audio settings.
# Stored in user://graphics.cfg so "New voyage" keeps device preferences.

const PATH := "user://graphics.cfg"
const CFG_VERSION := 2
const NAMES: Array[String] = ["Very Low", "Low", "Medium", "High", "Ultra"]

# Presets span 2GB entry-level Android phones (Very Low) through mid-range (Low/Medium) to flagships & desktop (High/Ultra):
# - cell / water_far: water mesh density & horizon radius
# - max_3d_h: caps internal 3D pixel height on high-DPI 1080p/1440p phones while keeping 2D UI razor-sharp!
# - shader_tier: 0 = fast mobile shaders, 1 = balanced, 2 = full volumetric/triplanar detail
# - island_res / island_range / veg: terrain grid resolution, active cell radius (2 -> 25 cells, 3 -> 49 cells), foliage share
# - ship_detail: visibility range (m) for fine deck/interior ornament meshes
const PRESETS := [
	{
		"cell": 5.0, "water_far": 1150.0, "msaa": Viewport.MSAA_DISABLED, "scale": 0.64, "max_3d_h": 480,
		"shadow": 0.0, "particles": 0.12, "glow": false, "shader_tier": 0,
		"island_res": 26, "island_range": 2, "veg": 0.32, "tree_lod": 100.0,
		"wake_across": 4, "wake_life": 3.0, "fog_banks": 6, "gulls": 4, "ship_detail": 20.0,
	},
	{
		"cell": 3.6, "water_far": 1350.0, "msaa": Viewport.MSAA_DISABLED, "scale": 0.78, "max_3d_h": 576,
		"shadow": 0.0, "particles": 0.25, "glow": false, "shader_tier": 0,
		"island_res": 32, "island_range": 2, "veg": 0.46, "tree_lod": 130.0,
		"wake_across": 5, "wake_life": 4.0, "fog_banks": 10, "gulls": 6, "ship_detail": 28.0,
	},
	{
		"cell": 2.8, "water_far": 1550.0, "msaa": Viewport.MSAA_DISABLED, "scale": 0.90, "max_3d_h": 720,
		"shadow": 0.0, "particles": 0.45, "glow": true, "shader_tier": 1,
		"island_res": 38, "island_range": 3, "veg": 0.66, "tree_lod": 165.0,
		"wake_across": 6, "wake_life": 4.8, "fog_banks": 12, "gulls": 8, "ship_detail": 38.0,
	},
	{
		"cell": 2.0, "water_far": 1800.0, "msaa": Viewport.MSAA_2X, "scale": 1.0, "max_3d_h": 900,
		"shadow": 115.0, "particles": 0.85, "glow": true, "shader_tier": 2,
		"island_res": 48, "island_range": 3, "veg": 0.90, "tree_lod": 220.0,
		"wake_across": 8, "wake_life": 5.5, "fog_banks": 16, "gulls": 12, "ship_detail": 56.0,
	},
	{
		"cell": 1.4, "water_far": 1900.0, "msaa": Viewport.MSAA_4X, "scale": 1.0, "max_3d_h": 0,
		"shadow": 220.0, "particles": 1.25, "glow": true, "shader_tier": 2,
		"island_res": 56, "island_range": 3, "veg": 1.0, "tree_lod": 260.0,
		"wake_across": 10, "wake_life": 6.0, "fog_banks": 18, "gulls": 12, "ship_detail": 85.0,
	},
]

# Auto-detect ideal starting quality tier from GPU renderer name, CPU core count, and platform
static func detect_level() -> int:
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var cores := OS.get_processor_count()
	var mobile := OS.has_feature("mobile")
	if mobile:
		if cores <= 4:
			return 0
		for low_tag in ["powervr", "mali-t", "mali-4", "mali-g3", "mali-g51", "mali-g52", "mali-g57",
				"adreno (tm) 3", "adreno (tm) 4", "adreno (tm) 5", "adreno 3", "adreno 4", "adreno 5",
				"610", "612", "videocore", "vivante", "llvmpipe", "swrast"]:
			if gpu.contains(low_tag):
				return 0
		for high_tag in ["adreno (tm) 73", "adreno (tm) 74", "adreno (tm) 75", "adreno (tm) 8",
				"adreno 73", "adreno 74", "adreno 75", "adreno 8",
				"immortalis", "mali-g710", "mali-g715", "mali-g720", "xclipse 9"]:
			if gpu.contains(high_tag):
				return 2
		return 1
	# Desktop: integrated GPUs default to Medium (2) for 60 FPS; discrete GPUs default to High (3)
	for igpu in ["intel", "hd graphics", "uhd graphics", "iris", "llvmpipe", "mesa", "vega 3", "vega 6", "vega 8"]:
		if gpu.contains(igpu) and not gpu.contains("arc"):
			return 2
	return 3

# Compute effective 3D render scale so high-DPI mobile screens never exceed preset's pixel budget
static func effective_3d_scale(level: int, viewport_size: Vector2) -> float:
	var p: Dictionary = PRESETS[clampi(level, 0, PRESETS.size() - 1)]
	var s := float(p.scale)
	var max_h := int(p.max_3d_h)
	if max_h > 0 and viewport_size.y > 1.0:
		var cap_scale := float(max_h) / viewport_size.y
		s = minf(s, cap_scale)
	return clampf(s, 0.42, 1.0)

static func load_level() -> int:
	var file := ConfigFile.new()
	var fallback := detect_level()
	if file.load(PATH) != OK:
		return fallback
	var ver := int(file.get_value("graphics", "version", 1))
	if ver < CFG_VERSION:
		# Migrate old 4-level index (0..3) cleanly: if user never manually picked, use hardware detection
		if not file.has_section_key("graphics", "level"):
			return fallback
		var old_lvl := int(file.get_value("graphics", "level", 1))
		return clampi(old_lvl + 1, 0, PRESETS.size() - 1)
	return clampi(int(file.get_value("graphics", "level", fallback)), 0, PRESETS.size() - 1)

static func has_user_level() -> bool:
	var file := ConfigFile.new()
	return file.load(PATH) == OK and int(file.get_value("graphics", "version", 1)) >= CFG_VERSION and file.has_section_key("graphics", "user_picked")

static func save_level(level: int, user_picked := true) -> void:
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value("graphics", "version", CFG_VERSION)
	file.set_value("graphics", "level", clampi(level, 0, PRESETS.size() - 1))
	if user_picked:
		file.set_value("graphics", "user_picked", true)
	file.save(PATH)

static func load_options() -> Dictionary:
	var file := ConfigFile.new()
	var default_cap := 60 if OS.has_feature("mobile") else 0
	var out := {"auto_scale": true, "fps_cap": default_cap}
	if file.load(PATH) == OK:
		out.auto_scale = bool(file.get_value("graphics", "auto_scale", true))
		out.fps_cap = int(file.get_value("graphics", "fps_cap", default_cap))
	return out

static func save_options(opts: Dictionary) -> void:
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value("graphics", "version", CFG_VERSION)
	file.set_value("graphics", "auto_scale", bool(opts.get("auto_scale", true)))
	file.set_value("graphics", "fps_cap", int(opts.get("fps_cap", 0)))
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
