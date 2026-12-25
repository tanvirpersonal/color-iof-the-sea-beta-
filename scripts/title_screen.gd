extends Node
# Splash, main menu and loading screen over a looping island video.
# The world is loaded asynchronously in paced micro-steps behind these screens,
# keeping the 3D scene hidden until shader warmup so video & UI stay buttery smooth.

const SAVE_PATH := "user://save.json"
const SHIP_NAMES := {"brig": "Brigantine", "sloop": "Sloop", "galleon": "Galleon"}
const FONT := preload("res://assets/10_title/title_font.ttf")
const VIDEO := preload("res://assets/10_title/island_bay.ogv")
const TIPS := [
	"Step ashore on any island and press BUILD to raise your own base!",
	"Drag the screen to aim, then press FIRE.",
	"Sail south for autumn islands, north for snow.",
	"The wind is behind you? You will sail faster.",
	"Drop the anchor before you row ashore."]

enum { SPLASH, MENU, LOADING }

var _layer := CanvasLayer.new()
var _canvas := Control.new()
var _video := VideoStreamPlayer.new()
var _art := Control.new()  # logo, loading bar and tip, drawn over the video
var _menu_box := VBoxContainer.new()
var _panel := PanelContainer.new()
var _panel_box := VBoxContainer.new()
var _screen := SPLASH
var _load_time := 0.0
var _tip := ""

var _t := 0.0
var _frames := 0
var _stage := 0
var _progress := 0.0
var _display_prog := 0.0
var _status_text := "Preparing voyage..."
var _load_done := false
var _play_requested := false
var _fading_out := false
var _fade_alpha := 1.0
var _confirm_erase := false

var _has_save := false
var _save_summary := ""
var _saved_ship_model := "galleon_16c"
var _quality_lvl := 2

# Background async loader state + frame pacing to eliminate video/UI stutter
var _thread_paths: Array[String] = []
var _thread_idx := 0
var _thread_active := ""
var _kept_resources: Array[Resource] = []
var _main_packed: PackedScene
var _main_node: Node
var _island_built := 0
var _island_goal := 9
var _warmup_frames := 0
var _prev_master_mute := false
var _cooldown_frames := 0
var _pending_prewarm_path := ""
var _pending_prewarm_scene: PackedScene

# Cached draw objects & layout state (zero per-frame allocations!)
var _last_canvas_size := Vector2(-1, -1)
var _board_box := StyleBoxFlat.new()
var _track_box := StyleBoxFlat.new()
var _fill_box := StyleBoxFlat.new()
var _wave_buf := PackedVector2Array()

func _ready() -> void:
	_init_cached_styles()
	_layer.layer = 25
	add_child(_layer)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.clip_contents = true
	_canvas.gui_input.connect(_on_touch)
	_layer.add_child(_canvas)
	_video.stream = VIDEO
	_video.loop = true
	_video.expand = true
	_video.volume_db = -80.0
	_video.buffering_msec = 250
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_video)
	_video.play()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	_canvas.add_child(_art)
	_quality_lvl = Quality.load_level()
	_inspect_save()
	_tip = TIPS[randi() % TIPS.size()]
	_build_menu()
	_fit_video()

func _init_cached_styles() -> void:
	_board_box.bg_color = Color(0.36, 0.19, 0.08)
	_board_box.border_color = Color(0.17, 0.08, 0.03)
	_board_box.set_border_width_all(6)
	_board_box.set_corner_radius_all(22)

	_track_box.bg_color = Color(0.03, 0.09, 0.19, 0.95)
	_track_box.border_color = Color(0.5, 0.72, 0.95)
	_track_box.set_border_width_all(2)
	_track_box.set_corner_radius_all(14)

	_fill_box.bg_color = Color(0.12, 0.72, 0.98)
	_fill_box.set_corner_radius_all(11)

	_wave_buf.resize(25)

func _fit_video() -> void:
	var size_: Vector2 = _canvas.size
	if size_.x <= 0.0 or size_.y <= 0.0 or size_.is_equal_approx(_last_canvas_size):
		return
	_last_canvas_size = size_
	var cover := maxf(size_.x / 1280.0, size_.y / 720.0)
	_video.size = Vector2(1280, 720) * cover
	_video.position = (size_ - _video.size) * 0.5

func _inspect_save() -> void:
	_has_save = FileAccess.file_exists(SAVE_PATH)
	_save_summary = ""
	_saved_ship_model = "galleon_16c"
	if not _has_save:
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if parsed is Dictionary:
		var d: Dictionary = parsed
		var gold := int(d.get("gold", 0))
		var s_cls := String(d.get("ship", "brig"))
		var s_label: String = SHIP_NAMES.get(s_cls, "Brigantine")
		var charted := (d.get("found", {}) as Dictionary).size() if d.get("found") is Dictionary else 0
		_saved_ship_model = String(d.get("ship_model", "galleon_16c"))
		_save_summary = "%d Gold  ·  %s  ·  %d Islands Charted" % [gold, s_label, charted]

# ---------------- SCREENS ----------------

func _wood(text: String, action: Callable, hero := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 72 if hero else 56)
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", 36 if hero else 24)
	b.add_theme_color_override("font_color", Color(0.24, 0.12, 0.02) if hero else Color(1.0, 0.95, 0.85))
	b.add_theme_color_override("font_hover_color", Color(0.24, 0.12, 0.02) if hero else Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(0.24, 0.12, 0.02) if hero else Color.WHITE)
	var base := Color(1.0, 0.70, 0.10) if hero else Color(0.34, 0.18, 0.08)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = base.lightened(0.12) if state != "normal" else base
		box.border_color = Color(1.0, 0.86, 0.45) if hero else Color(0.16, 0.08, 0.03)
		box.set_border_width_all(4)
		box.border_width_bottom = 8
		box.set_corner_radius_all(14)
		box.shadow_color = Color(0, 0, 0, 0.35)
		box.shadow_size = 6
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	return b

func _build_menu() -> void:
	_menu_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_menu_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_menu_box.offset_left = -150
	_menu_box.offset_right = 150
	_menu_box.offset_top = -40
	_menu_box.offset_bottom = -26
	_menu_box.add_theme_constant_override("separation", 10)
	_menu_box.add_child(_wood("▶  PLAY", _on_play_pressed, true))
	_menu_box.add_child(_wood("Settings", _open_settings))
	_menu_box.add_child(_wood("Credits", _open_credits))
	if not OS.has_feature("web") and not OS.has_feature("ios"):
		_menu_box.add_child(_wood("Quit", func(): get_tree().quit()))
	_menu_box.visible = false
	_canvas.add_child(_menu_box)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.07, 0.12, 0.2, 0.96)
	back.border_color = Color(1.0, 0.8, 0.35)
	back.set_border_width_all(3)
	back.set_corner_radius_all(18)
	back.set_content_margin_all(28)
	_panel.add_theme_stylebox_override("panel", back)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel_box.add_theme_constant_override("separation", 14)
	_panel.add_child(_panel_box)
	_panel.visible = false
	_canvas.add_child(_panel)

func _show_panel(heading: String, lines: Array, buttons: Array) -> void:
	for child in _panel_box.get_children():
		_panel_box.remove_child(child)
		child.queue_free()
	for text in [heading] + lines:
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 32 if text == heading else 20)
		_panel_box.add_child(label)
	for b in buttons + [_wood("Back", _close_panel)]:
		_panel_box.add_child(b)
	_panel.visible = true
	_menu_box.visible = false

func _close_panel() -> void:
	_confirm_erase = false
	_panel.visible = false
	_menu_box.visible = true

func _open_settings() -> void:
	var buttons := [_wood("Graphics: %s" % String(Quality.NAMES[_quality_lvl]), _on_gfx_pressed)]
	if _has_save:
		buttons.append(_wood("Tap again to erase!" if _confirm_erase else "New Voyage", _on_new_voyage_pressed))
	_show_panel("Settings", [_save_summary] if _save_summary != "" else [], buttons)

func _open_credits() -> void:
	_show_panel("Credits", ["Color of the Sea", "A game by tanvir Rahman", "Made with Godot Engine"], [])

func _show_menu() -> void:
	_screen = MENU
	_menu_box.visible = true

func _refresh_buttons() -> void:
	pass

func _on_play_pressed() -> void:
	if _fading_out or _screen == LOADING:
		return
	_screen = LOADING
	_load_time = 0.0
	_play_requested = true
	_menu_box.visible = false
	_panel.visible = false

func _on_new_voyage_pressed() -> void:
	if not _confirm_erase:
		_confirm_erase = true
		_open_settings()
		return
	_confirm_erase = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	_inspect_save()
	if is_instance_valid(_main_node):
		_main_node.free()
		_main_node = null
		_load_done = false
		_stage = 2
		_progress = 0.40
	_on_play_pressed()

func _on_gfx_pressed() -> void:
	_quality_lvl = (_quality_lvl + 1) % Quality.NAMES.size()
	Quality.save_level(_quality_lvl, true)
	if is_instance_valid(_main_node):
		_main_node.set_quality(_quality_lvl)
	_open_settings()

func _on_touch(event: InputEvent) -> void:
	if _screen == SPLASH and _t > 0.4 and (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_show_menu()

func _unhandled_input(event: InputEvent) -> void:
	if _fading_out or not (event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed() or event.is_echo():
		return
	if _screen == SPLASH:
		_show_menu()
	elif _screen == MENU:
		if event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
			_close_panel()
		elif event is InputEventKey and event.physical_keycode in [KEY_ENTER, KEY_SPACE] and not _panel.visible:
			_on_play_pressed()

# Smooth clamped progress sweep so bar feels responsive without artificial stalling
func _shown() -> float:
	return minf(_display_prog, _load_time / 0.9)

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)  # Clamp UI delta so any single load spike never jerks wheel/bar
	_t += dt
	_frames += 1
	_display_prog = move_toward(_display_prog, _progress, maxf(dt * 1.8, (_progress - _display_prog) * minf(dt * 10.0, 1.0)))
	_fit_video()

	if _screen == SPLASH and _t > 3.0:
		_show_menu()
	if _screen == LOADING:
		_load_time += dt
	if not _load_done:
		_step_background_loader()
	elif _play_requested and not _fading_out and _shown() >= 0.999:
		_begin_launch_fade()

	if _fading_out:
		_fade_alpha = move_toward(_fade_alpha, 0.0, dt * 3.0)
		_canvas.modulate = Color(1, 1, 1, _fade_alpha)
		if _fade_alpha <= 0.01:
			_finish_handoff()
			return
	_art.queue_redraw()

# ---------------- PACED NON-BLOCKING BACKGROUND WORLD LOADER ----------------

func _step_background_loader() -> void:
	# Let initial splash frames & video buffer settle cleanly before background loading begins
	if _frames < 6:
		_status_text = "Preparing ship & sea chart..."
		_progress = 0.03
		return

	# Yield 1-2 clean frames after any >8ms synchronous work step so video & wheel stay smooth!
	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	var t0 := Time.get_ticks_usec()

	match _stage:
		0:
			# Queue EVERY heavy GLB (including rigged 24-anim Captain & weapons!), terrain textures, audio & main scene on OS worker threads!
			var ship_glb := "res://models/pirate_ship.glb" if _saved_ship_model == "classic" else "res://models/pirate_ship_16c.glb"
			_thread_paths = [
				ship_glb,
				"res://models/pirate_captain_rigged.glb",
				"res://models/weapons/pirate_cutlass.glb",
				"res://models/weapons/flintlock_rifle.glb",
				"res://models/port_haven.glb",
				"res://models/ruins_temple.glb",
				"res://models/shipwreck_shore.glb",
				"res://assets/04_islands_environment/sand_coral_albedo.png",
				"res://assets/04_islands_environment/sand_coral_normal.png",
				"res://assets/04_islands_environment/jungle_grass_albedo.png",
				"res://assets/04_islands_environment/jungle_grass_normal.png",
				"res://assets/04_islands_environment/cliff_rock_albedo.png",
				"res://assets/04_islands_environment/cliff_rock_normal.png",
				"res://assets/09_audio_music/ocean_waves_loop.wav",
				"res://assets/09_audio_music/sea_shanty_theme.wav",
				"res://main.tscn",
			]
			_thread_idx = 0
			_thread_active = ""
			_pending_prewarm_path = ""
			_pending_prewarm_scene = null
			_stage = 1
		1:
			# If a ship prewarm was deferred from last frame, run it on its own isolated frame
			if _pending_prewarm_scene != null:
				ShipModel.prewarm_scene(_pending_prewarm_path, _pending_prewarm_scene)
				_pending_prewarm_path = ""
				_pending_prewarm_scene = null
				_cooldown_frames = 1
				return

			if _thread_active == "":
				if _thread_idx >= _thread_paths.size():
					_stage = 2
					return
				_thread_active = _thread_paths[_thread_idx]
				if ResourceLoader.exists(_thread_active):
					ResourceLoader.load_threaded_request(_thread_active, "", false)
					_status_text = "Loading ships, captain & islands... (%d/%d)" % [_thread_idx + 1, _thread_paths.size()]
				else:
					_thread_active = ""
					_thread_idx += 1
				return
			var arr := []
			var st := ResourceLoader.load_threaded_get_status(_thread_active, arr)
			var sub_p := float(arr[0]) if arr.size() > 0 else 0.5
			var base_p := (float(_thread_idx) + sub_p) / float(_thread_paths.size())
			_progress = lerpf(0.04, 0.44, clampf(base_p, 0.0, 1.0))
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var res := ResourceLoader.load_threaded_get(_thread_active)
				if res:
					_kept_resources.append(res)
					if _thread_active.ends_with("pirate_ship_16c.glb") or _thread_active.ends_with("pirate_ship.glb"):
						_pending_prewarm_path = _thread_active
						_pending_prewarm_scene = res as PackedScene
					elif _thread_active == "res://main.tscn":
						_main_packed = res as PackedScene
				_thread_active = ""
				_thread_idx += 1
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_thread_active = ""
				_thread_idx += 1
		2:
			# Time-sliced procedural botanical textures & tree meshes (paced with frame yield!)
			_status_text = "Crafting tropical palms & jungle canopies..."
			var kit_p := IslandKit.build_next_step()
			_progress = lerpf(0.44, 0.68, kit_p)
			if IslandKit.is_built():
				_stage = 3
		3:
			# Instantiate live 3D Ocean, Sky, Galleon & Captain HIDDEN (visible=false) so GPU never double-renders behind the video!
			_status_text = "Rigging galleon, captain & ocean waves..."
			var master_idx := AudioServer.get_bus_index("Master")
			if master_idx >= 0:
				_prev_master_mute = AudioServer.is_bus_mute(master_idx)
				AudioServer.set_bus_mute(master_idx, true)
			if _main_packed == null:
				_main_packed = load("res://main.tscn") as PackedScene
			_main_node = _main_packed.instantiate()
			_main_node.process_mode = Node.PROCESS_MODE_DISABLED
			_main_node.visible = false
			get_tree().root.add_child(_main_node)
			if _main_node.get("_ui"):
				_main_node._ui.visible = false
			_main_node._islands.update(_main_node._ship.position)
			# Pre-build ONLY the immediate surrounding 9 cells (3x3 around ship + Port Haven); distant horizon islands stream lazily in-game!
			_island_built = 0
			_island_goal = mini(maxi(int(_main_node._islands._queue.size()), 1), 9)
			_progress = 0.78
			_stage = 4
		4:
			# Paced island building while 3D viewport remains hidden (0 GPU overhead during build!)
			if not is_instance_valid(_main_node):
				_stage = 3
				return
			var q_left: int = _main_node._islands._queue.size()
			if q_left > 0 and _island_built < _island_goal:
				_status_text = "Charting surrounding archipelago..."
				_main_node._islands.update(_main_node._ship.position)
				_island_built += 1
				var done_ratio := clampf(float(_island_built) / float(maxi(_island_goal, 1)), 0.0, 1.0)
				_progress = lerpf(0.78, 0.94, done_ratio)
			else:
				_main_node._process(0.016)
				_warmup_frames = 0
				_stage = 5
		5:
			# Unhide 3D world for 2 brief warmup frames to compile ocean/foliage shaders, then hide again until PLAY!
			_status_text = "Warming ocean & foliage shaders..."
			if _warmup_frames == 0 and is_instance_valid(_main_node):
				_main_node.visible = true
			_warmup_frames += 1
			_progress = lerpf(0.94, 1.0, float(_warmup_frames) / 2.0)
			if _warmup_frames >= 2:
				_kept_resources.clear()
				if is_instance_valid(_main_node):
					_main_node.process_mode = Node.PROCESS_MODE_DISABLED
					# Keep 3D world hidden if player is still on Splash/Menu so Menu video runs at full 60 FPS!
					if not _play_requested:
						_main_node.visible = false
				_progress = 1.0
				_display_prog = 1.0
				_load_done = true
				_status_text = "World Ready (100%) — Press PLAY to Set Sail!"
				_refresh_buttons()

	# Pace heavy CPU steps: if a step took >8ms, give the video & UI 1-2 clean frames to breathe!
	var elapsed_ms := float(Time.get_ticks_usec() - t0) * 0.001
	if elapsed_ms > 18.0:
		_cooldown_frames = 2
	elif elapsed_ms > 8.0:
		_cooldown_frames = 1

func _begin_launch_fade() -> void:
	if _fading_out or not is_instance_valid(_main_node):
		return
	_fading_out = true
	_video.paused = true  # Stop CPU Theora decode during launch fade so handoff is silky smooth!
	_menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main_node.visible = true
	_main_node.process_mode = Node.PROCESS_MODE_INHERIT
	if _main_node.get("_ui"):
		_main_node._ui.visible = true
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, _prev_master_mute)
	if _main_node.get("_ambience"):
		_main_node._ambience.apply_audio(_main_node._ambience.audio_cfg)
		_main_node._ambience.bell()

func _finish_handoff() -> void:
	_video.stop()
	if is_instance_valid(_main_node):
		get_tree().current_scene = _main_node
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_main_node) and get_tree().current_scene != _main_node:
		_main_node.queue_free()

# ---------------- ART (ZERO PER-FRAME ALLOCATIONS) ----------------

func _text(text: String, at: Vector2, px: int, col: Color, outline := 8, centre := true) -> void:
	var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := at - Vector2(width * 0.5 if centre else 0.0, 0)
	_art.draw_string_outline(FONT, p + Vector2(0, 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, Color(0.12, 0.07, 0.04, 0.9))
	_art.draw_string(FONT, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _wheel(at: Vector2, r: float, turn: float) -> void:
	var gold := Color(0.93, 0.68, 0.22)
	var dark := Color(0.28, 0.14, 0.05)
	for i in 8:
		var d := Vector2.from_angle(turn + i * TAU / 8.0)
		_art.draw_line(at, at + d * r * 1.35, dark, r * 0.26, true)
		_art.draw_line(at, at + d * r * 1.3, gold, r * 0.15, true)
	_art.draw_arc(at, r * 0.85, 0, TAU, 32, dark, r * 0.3, true)
	_art.draw_arc(at, r * 0.85, 0, TAU, 32, gold, r * 0.18, true)
	_art.draw_circle(at, r * 0.28, dark)
	_art.draw_circle(at, r * 0.16, gold)

func _logo(mid: Vector2, k: float) -> void:
	_wheel(mid + Vector2(0, -92) * k, 46.0 * k, sin(_t * 0.6) * 0.15)
	_board_box.set_border_width_all(int(6 * k))
	_board_box.set_corner_radius_all(int(22 * k))
	_art.draw_style_box(_board_box, Rect2(mid + Vector2(-175, -70) * k, Vector2(350, 172) * k))
	_text("COLOR", mid + Vector2(0, 0) * k, int(78 * k), Color.WHITE, int(14 * k))
	_text("OF THE", mid + Vector2(0, 38) * k, int(36 * k), Color.WHITE, int(9 * k))
	for row in [[108.0, Color(0.05, 0.42, 0.82), 26.0], [120.0, Color(0.18, 0.66, 0.95), 17.0], [128.0, Color(0.85, 0.96, 1.0), 6.0]]:
		for i in 25:
			var x := -205.0 + i * (410.0 / 24.0)
			_wave_buf[i] = mid + Vector2(x, row[0] + sin(x * 0.055 + _t * 2.0) * 7.0 - pow(absf(x) / 205.0, 4) * 34.0) * k
		_art.draw_polyline(_wave_buf, row[1], row[2] * k, true)
	_text("SEA", mid + Vector2(0, 118) * k, int(104 * k), Color(1.0, 0.76, 0.12), int(16 * k))

func _draw_art() -> void:
	var w := _art.size.x
	var h := _art.size.y
	var k := minf(w / 1280.0, h / 720.0)
	if _screen == SPLASH:
		_logo(Vector2(w * 0.5, h * 0.34), 1.2 * k)
		var blink := 0.65 + 0.35 * sin(_t * 4.0)
		_text("—  Press Any Key...  —", Vector2(w * 0.5, h - 56), 30, Color(1, 1, 1, blink))
	elif _screen == MENU:
		if not _panel.visible:
			_logo(Vector2(w * 0.5, 138.0 * k + 8.0), 0.88 * k)
	else:
		_art.draw_rect(Rect2(0, h - 190, w, 190), Color(0.02, 0.07, 0.14, 0.45))
		_wheel(Vector2(78, 78), 30.0, _t * 1.8)
		_text("Loading...", Vector2(138, 76), 46, Color.WHITE, 8, false)
		_text(_status_text, Vector2(140, 112), 20, Color(0.92, 0.96, 1.0), 6, false)
		var done := clampf(_shown(), 0.0, 1.0)
		var bar := Rect2(w * 0.16, h - 112, w * 0.66, 28)
		_art.draw_style_box(_track_box, bar)
		_art.draw_style_box(_fill_box, Rect2(bar.position + Vector2(4, 4), Vector2(maxf((bar.size.x - 8) * done, 22.0), 20)))
		_wheel(Vector2(bar.position.x - 40, bar.get_center().y), 20.0, done * 12.0)
		_text("%d%%" % roundi(done * 100.0), Vector2(bar.end.x + 18, bar.end.y - 3), 30, Color.WHITE, 6, false)
		_text("Tip: " + _tip, Vector2(w * 0.5, h - 42), 22, Color.WHITE, 6)
