extends Node
# Instant-open Animated Maritime Title & Background Async Loading Screen!
# Renders Frame 1 immediately (<30ms) with a 60 FPS procedural Caribbean dawn ocean, rocking 3-masted galleon
# silhouette, rotating brass compass rose, and Play / New Voyage / Graphics menu — while pre-loading 3D models
# on worker threads, time-slicing IslandKit, building nearby real-scale islands, and pre-warming OpenGL shaders
# behind the curtain so pressing PLAY enters a 100% ready, zero-freeze world!

const SAVE_PATH := "user://save.json"
const SHIP_NAMES := {"brig": "Brigantine", "sloop": "Sloop", "galleon": "Galleon"}

var _layer := CanvasLayer.new()
var _canvas := Control.new()
var _menu_box := VBoxContainer.new()
var _btn_play := Button.new()
var _btn_new := Button.new()
var _btn_gfx := Button.new()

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

# Background async loader state
var _thread_paths: Array[String] = []
var _thread_idx := 0
var _thread_active := ""
var _kept_resources: Array[Resource] = []
var _main_packed: PackedScene
var _main_node: Node
var _island_goal := 1
var _warmup_frames := 0
var _prev_master_mute := false

func _ready() -> void:
	_layer.layer = 25
	add_child(_layer)

	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_backdrop)
	_layer.add_child(_canvas)

	_quality_lvl = Quality.load_level()
	_inspect_save()
	_build_menu_ui()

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

func _make_btn_style(bg: Color, border: Color, border_w := 2) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(11)
	b.content_margin_left = 22
	b.content_margin_right = 22
	b.content_margin_top = 12
	b.content_margin_bottom = 12
	return b

func _style_button(btn: Button, hero: bool) -> void:
	var gold := Color(0.92, 0.75, 0.38, 0.96)
	var bg := Color(0.16, 0.10, 0.05, 0.92) if hero else Color(0.08, 0.10, 0.15, 0.86)
	var hov := Color(0.28, 0.18, 0.08, 0.97) if hero else Color(0.14, 0.18, 0.25, 0.94)
	var prs := Color(0.36, 0.24, 0.10, 1.0)
	var dis := Color(0.10, 0.09, 0.08, 0.76)
	btn.add_theme_stylebox_override("normal", _make_btn_style(bg, gold if hero else Color(gold, 0.55), 3 if hero else 2))
	btn.add_theme_stylebox_override("hover", _make_btn_style(hov, Color(1.0, 0.86, 0.48), 3 if hero else 2))
	btn.add_theme_stylebox_override("pressed", _make_btn_style(prs, Color(1.0, 0.90, 0.55), 3))
	btn.add_theme_stylebox_override("focus", _make_btn_style(hov, Color(1.0, 0.86, 0.48), 3 if hero else 2))
	btn.add_theme_stylebox_override("disabled", _make_btn_style(dis, Color(gold, 0.45), 2))
	btn.add_theme_font_size_override("font_size", 22 if hero else 17)
	btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82) if hero else Color(0.90, 0.88, 0.82))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.88))
	btn.add_theme_color_override("font_disabled_color", Color(0.98, 0.88, 0.62))
	btn.custom_minimum_size = Vector2(360, 56 if hero else 44)

func _build_menu_ui() -> void:
	_menu_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_menu_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_box.add_theme_constant_override("separation", 12)
	_menu_box.offset_left = -190
	_menu_box.offset_right = 190
	_menu_box.offset_top = 18
	_menu_box.offset_bottom = 220
	_canvas.add_child(_menu_box)

	_style_button(_btn_play, true)
	_btn_play.pressed.connect(_on_play_pressed)
	_menu_box.add_child(_btn_play)

	_style_button(_btn_new, false)
	_btn_new.pressed.connect(_on_new_voyage_pressed)
	_menu_box.add_child(_btn_new)

	_style_button(_btn_gfx, false)
	_btn_gfx.pressed.connect(_on_gfx_pressed)
	_menu_box.add_child(_btn_gfx)

	_refresh_buttons()

func _refresh_buttons() -> void:
	if _play_requested and not _load_done:
		_btn_play.text = "SETTING SAIL...  %d%%" % roundi(_display_prog * 100.0)
		_btn_play.disabled = true
	else:
		_btn_play.disabled = false
		_btn_play.text = ("▶   CONTINUE VOYAGE" if _has_save else "▶   PLAY  ·  SET SAIL")
	_btn_new.visible = _has_save and not _play_requested
	_btn_new.text = "CONFIRM ERASE & START NEW?" if _confirm_erase else "NEW VOYAGE"
	_btn_gfx.visible = not _play_requested
	_btn_gfx.text = "GRAPHICS:  %s" % String(Quality.NAMES[_quality_lvl]).to_upper()

func _on_play_pressed() -> void:
	if _fading_out:
		return
	_confirm_erase = false
	_play_requested = true
	_refresh_buttons()
	if _load_done:
		_begin_launch_fade()

func _on_new_voyage_pressed() -> void:
	if not _confirm_erase:
		_confirm_erase = true
		_refresh_buttons()
		return
	_confirm_erase = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	_inspect_save()
	# If background world was already instantiated with old save data, rebuild cleanly in background
	if is_instance_valid(_main_node):
		_main_node.free()
		_main_node = null
		_load_done = false
		_stage = 2
		_progress = 0.40
	_play_requested = true
	_refresh_buttons()

func _on_gfx_pressed() -> void:
	_confirm_erase = false
	_quality_lvl = (_quality_lvl + 1) % Quality.NAMES.size()
	Quality.save_level(_quality_lvl, true)
	if is_instance_valid(_main_node):
		_main_node.set_quality(_quality_lvl)
	_refresh_buttons()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or _fading_out:
		return
	var k: int = event.physical_keycode
	if k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
		_on_play_pressed()
	elif k == KEY_ESCAPE and _confirm_erase:
		_confirm_erase = false
		_refresh_buttons()

func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	_display_prog = move_toward(_display_prog, _progress, maxf(delta * 1.45, (_progress - _display_prog) * minf(delta * 8.0, 1.0)))
	if _play_requested and not _load_done:
		_btn_play.text = "SETTING SAIL...  %d%%" % roundi(_display_prog * 100.0)

	if not _load_done:
		_step_background_loader()
	elif _play_requested and not _fading_out:
		_begin_launch_fade()

	if _fading_out:
		_fade_alpha = move_toward(_fade_alpha, 0.0, delta * 2.4)
		_canvas.modulate = Color(1.0, 1.0, 1.0, _fade_alpha)
		if _fade_alpha <= 0.01:
			_finish_handoff()
			return

	_canvas.queue_redraw()

# ---------------- MULTI-STAGE NON-BLOCKING BACKGROUND WORLD LOADER ----------------

func _step_background_loader() -> void:
	# Guarantee Frame 1 & Frame 2 draw the Opening Screen immediately before any loading begins!
	if _frames < 3:
		_status_text = "Preparing ship & sea chart..."
		_progress = 0.03
		return

	match _stage:
		0:
			# Queue heavy 3D GLBs, terrain textures, audio & main scene onto Godot worker threads
			var ship_glb := "res://models/pirate_ship.glb" if _saved_ship_model == "classic" else "res://models/pirate_ship_16c.glb"
			_thread_paths = [
				ship_glb,
				"res://models/port_haven.glb",
				"res://models/ruins_temple.glb",
				"res://models/shipwreck_shore.glb",
				"res://models/captain.glb",
				"res://assets/04_islands_environment/sand_coral_albedo.png",
				"res://assets/04_islands_environment/jungle_grass_albedo.png",
				"res://assets/04_islands_environment/cliff_rock_albedo.png",
				"res://assets/09_audio_music/ocean_waves_loop.wav",
				"res://assets/09_audio_music/sea_shanty_theme.wav",
				"res://main.tscn",
			]
			_thread_idx = 0
			_thread_active = ""
			_stage = 1
		1:
			# Poll OS worker thread loading without blocking the 60 FPS title animation!
			if _thread_active == "":
				if _thread_idx >= _thread_paths.size():
					_stage = 2
					return
				_thread_active = _thread_paths[_thread_idx]
				ResourceLoader.load_threaded_request(_thread_active)
				_status_text = "Loading ships & island landmarks... (%d/%d)" % [_thread_idx + 1, _thread_paths.size()]
				return
			var arr := []
			var st := ResourceLoader.load_threaded_get_status(_thread_active, arr)
			var sub_p := float(arr[0]) if arr.size() > 0 else 0.5
			var base_p := (float(_thread_idx) + sub_p) / float(_thread_paths.size())
			_progress = lerpf(0.04, 0.40, clampf(base_p, 0.0, 1.0))
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var res := ResourceLoader.load_threaded_get(_thread_active)
				if res:
					_kept_resources.append(res)
					if _thread_active.ends_with("pirate_ship_16c.glb") or _thread_active.ends_with("pirate_ship.glb"):
						ShipModel.prewarm_scene(_thread_active, res as PackedScene)
					elif _thread_active == "res://main.tscn":
						_main_packed = res as PackedScene
				_thread_active = ""
				_thread_idx += 1
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_thread_active = ""
				_thread_idx += 1
		2:
			# Time-sliced procedural botanical textures, trees & GTA 6 impostor meshes (1 micro-step per frame!)
			_status_text = "Crafting tropical palms, jungle canopies & tree LODs..."
			var kit_p := IslandKit.build_next_step()
			_progress = lerpf(0.40, 0.66, kit_p)
			if IslandKit.is_built():
				_stage = 3
		3:
			# Instantiate live 3D Ocean, Sky & Galleon behind the opaque Title CanvasLayer (audio muted in standby)
			_status_text = "Rigging galleon, ocean waves & broadside cannons..."
			var master_idx := AudioServer.get_bus_index("Master")
			if master_idx >= 0:
				_prev_master_mute = AudioServer.is_bus_mute(master_idx)
				AudioServer.set_bus_mute(master_idx, true)
			if _main_packed == null:
				_main_packed = load("res://main.tscn") as PackedScene
			_main_node = _main_packed.instantiate()
			_main_node.process_mode = Node.PROCESS_MODE_DISABLED
			get_tree().root.add_child(_main_node)
			if _main_node.get("_ui"):
				_main_node._ui.visible = false
			# Seed island cell queue around starting/saved ship position so Stage 4 builds every nearby island!
			_main_node._islands.update(_main_node._ship.position)
			_island_goal = maxi(int(_main_node._islands._queue.size()), 1)
			_progress = 0.76
			_stage = 4
		4:
			# Pre-generate every surrounding real-scale island cell (1 cell per frame so UI stays smooth!)
			if not is_instance_valid(_main_node):
				_stage = 3
				return
			var q_left: int = _main_node._islands._queue.size()
			if q_left > 0:
				_status_text = "Charting surrounding archipelago & harbours..."
				_main_node._islands.update(_main_node._ship.position)
				var done_ratio := 1.0 - clampf(float(_main_node._islands._queue.size()) / float(maxi(_island_goal, 1)), 0.0, 1.0)
				_progress = lerpf(0.76, 0.94, done_ratio)
			else:
				# Pose water, waves, ship float & camera once cleanly before hidden GPU shader warmup
				_main_node._process(0.016)
				_warmup_frames = 0
				_stage = 5
		5:
			# Let OpenGL Compatibility render 3 hidden frames behind the Title Screen to compile all 3D shaders!
			_status_text = "Warming ocean & foliage shaders..."
			_warmup_frames += 1
			_progress = lerpf(0.94, 1.0, float(_warmup_frames) / 3.0)
			if _warmup_frames >= 3:
				_kept_resources.clear()
				if is_instance_valid(_main_node):
					_main_node.process_mode = Node.PROCESS_MODE_DISABLED
				_progress = 1.0
				_display_prog = 1.0
				_load_done = true
				_status_text = "World Ready (100%) — Press PLAY to Set Sail!"
				_refresh_buttons()

func _begin_launch_fade() -> void:
	if _fading_out or not is_instance_valid(_main_node):
		return
	_fading_out = true
	_menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main_node.process_mode = Node.PROCESS_MODE_INHERIT
	if _main_node.get("_ui"):
		_main_node._ui.visible = true
	# Restore configured audio bus state cleanly and strike ship's brass bell!
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, _prev_master_mute)
	if _main_node.get("_ambience"):
		_main_node._ambience.apply_audio(_main_node._ambience.audio_cfg)
		_main_node._ambience.bell()

func _finish_handoff() -> void:
	if is_instance_valid(_main_node):
		get_tree().current_scene = _main_node
	queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_main_node) and get_tree().current_scene != _main_node:
		_main_node.queue_free()

# ---------------- PROCEDURAL ANIMATED CARIBBEAN DAWN & GALLEON ARTWORK ----------------

func _draw_backdrop() -> void:
	var sz := _canvas.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var w := sz.x
	var h := sz.y
	var horizon_y := h * 0.62

	# 1. Multi-stop twilight-to-golden-dawn Caribbean sky gradient
	var sky_stops := [
		[0.0, Color(0.03, 0.06, 0.14)],
		[0.36, Color(0.08, 0.16, 0.30)],
		[0.54, Color(0.26, 0.24, 0.34)],
		[0.62, Color(0.84, 0.52, 0.26)],
	]
	for i in sky_stops.size() - 1:
		var y0 := h * float(sky_stops[i][0])
		var y1 := h * float(sky_stops[i + 1][0])
		var c0: Color = sky_stops[i][1]
		var c1: Color = sky_stops[i + 1][1]
		_canvas.draw_polygon(
			PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1 + 1.0), Vector2(0, y1 + 1.0)]),
			PackedColorArray([c0, c0, c1, c1])
		)

	# 2. Twinkling maritime stars in the upper twilight sky
	for i in 42:
		var sx := fposmod(sin(float(i) * 12.9898) * 43758.54, 1.0) * w
		var sy := fposmod(sin(float(i) * 78.233) * 19341.71, 1.0) * (horizon_y * 0.68)
		var tw := 0.35 + 0.65 * (0.5 + 0.5 * sin(_t * (1.4 + float(i % 5) * 0.45) + float(i)))
		_canvas.draw_circle(Vector2(sx, sy), 1.1 + float(i % 2) * 0.6, Color(1.0, 0.96, 0.86, tw * 0.72))

	# 3. Rising golden sun / dawn halo near the horizon
	var sun_p := Vector2(w * 0.74, horizon_y - h * 0.045)
	for r_i in [[145.0, 0.07], [92.0, 0.13], [52.0, 0.25], [26.0, 0.88]]:
		_canvas.draw_circle(sun_p, float(r_i[0]), Color(1.0, 0.76, 0.36, float(r_i[1])))

	# 4. Distant misty volcanic island silhouettes along the horizon
	var left_isl := PackedVector2Array([
		Vector2(-20, horizon_y + 2),
		Vector2(w * 0.06, horizon_y - h * 0.045),
		Vector2(w * 0.12, horizon_y - h * 0.075),
		Vector2(w * 0.18, horizon_y - h * 0.032),
		Vector2(w * 0.26, horizon_y + 2),
	])
	_canvas.draw_colored_polygon(left_isl, Color(0.16, 0.20, 0.28, 0.78))
	var right_isl := PackedVector2Array([
		Vector2(w * 0.80, horizon_y + 2),
		Vector2(w * 0.87, horizon_y - h * 0.038),
		Vector2(w * 0.93, horizon_y - h * 0.062),
		Vector2(w + 20, horizon_y - h * 0.018),
		Vector2(w + 20, horizon_y + 2),
	])
	_canvas.draw_colored_polygon(right_isl, Color(0.18, 0.21, 0.29, 0.72))

	# 5. Deep ocean gradient + animated rolling wave swells + golden sun glitter path
	var sea_top := Color(0.08, 0.26, 0.34)
	var sea_bot := Color(0.02, 0.07, 0.12)
	_canvas.draw_polygon(
		PackedVector2Array([Vector2(0, horizon_y), Vector2(w, horizon_y), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([sea_top, sea_top, sea_bot, sea_bot])
	)
	for row in 22:
		var u := float(row) / 21.0
		var wy := lerpf(horizon_y + 4.0, h - 12.0, u * u)
		var glint_w := lerpf(24.0, 140.0, u) + sin(_t * 2.2 + float(row) * 0.9) * 16.0
		var gx := sun_p.x + sin(_t * 1.6 + float(row) * 1.3) * (18.0 + u * 35.0)
		_canvas.draw_line(Vector2(gx - glint_w * 0.5, wy), Vector2(gx + glint_w * 0.5, wy),
			Color(1.0, 0.80, 0.42, lerpf(0.38, 0.08, u)), lerpf(1.5, 3.2, u))
		# Subtle dark-teal wave crests across full sea width
		var wx0 := fposmod(float(row) * 197.0 + _t * (14.0 + u * 26.0), w) - 120.0
		_canvas.draw_line(Vector2(wx0, wy), Vector2(wx0 + 110.0 + u * 140.0, wy),
			Color(0.22, 0.52, 0.60, 0.16 * (1.0 - u * 0.5)), 1.6)

	# 6. Rocking 3-Masted 16th-Century Galleon Silhouette on the Left-Horizon Bay!
	_draw_galleon_silhouette(Vector2(w * 0.23, horizon_y + h * 0.025), minf(w, h) / 720.0)

	# 7. Ornate Rotating Brass Compass Rose + Title Typography
	var gold := Color(0.95, 0.78, 0.40)
	var crest := Vector2(w * 0.5, h * 0.14)
	_canvas.draw_circle(crest, 28.0, Color(0.05, 0.07, 0.11, 0.72))
	_canvas.draw_arc(crest, 28.0, 0.0, TAU, 48, Color(gold, 0.85), 2.2, true)
	for i in 8:
		var ang := _t * 0.28 + float(i) * PI * 0.25
		var d := Vector2.from_angle(ang)
		var len_r := 23.0 if i % 2 == 0 else 14.0
		var p_col := Color(0.95, 0.32, 0.26) if i == 0 else gold
		_canvas.draw_colored_polygon(PackedVector2Array([crest + d * len_r, crest + d.orthogonal() * 4.0, crest - d.orthogonal() * 4.0]), p_col)

	_draw_centered_text("COLOR OF THE SEA", Vector2(w * 0.5, h * 0.265), 44, Color(1.0, 0.94, 0.76))
	_canvas.draw_line(Vector2(w * 0.5 - 175.0, h * 0.29), Vector2(w * 0.5 + 175.0, h * 0.29), Color(gold, 0.55), 1.6)
	_draw_centered_text("PIRATE EXPEDITION  ·  NAVAL WARFARE  ·  TROPICAL ARCHIPELAGO", Vector2(w * 0.5, h * 0.325), 14, Color(0.88, 0.84, 0.72, 0.92))
	if _save_summary != "":
		_draw_centered_text("Saved Voyage:  " + _save_summary, Vector2(w * 0.5, h * 0.365), 14, Color(0.98, 0.84, 0.48, 0.95))

	# 8. Bottom Nautical Background Loading Progress Bar & Live Status
	var bar_w := minf(w * 0.62, 560.0)
	var bar_h := 12.0
	var bar_x := w * 0.5 - bar_w * 0.5
	var bar_y := h - 54.0
	_draw_centered_text(_status_text, Vector2(w * 0.5, bar_y - 12.0), 14,
		Color(0.68, 0.98, 0.72) if _load_done else Color(0.94, 0.90, 0.80))

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.04, 0.06, 0.09, 0.82)
	track.border_color = Color(gold, 0.55)
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	_canvas.draw_style_box(track, Rect2(bar_x, bar_y, bar_w, bar_h))

	var fill_w := maxf((bar_w - 4.0) * clampf(_display_prog, 0.0, 1.0), 6.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.46, 0.88, 0.52, 0.95) if _load_done else Color(0.94, 0.74, 0.30, 0.95)
	fill.set_corner_radius_all(5)
	_canvas.draw_style_box(fill, Rect2(bar_x + 2.0, bar_y + 2.0, fill_w, bar_h - 4.0))

func _draw_galleon_silhouette(origin: Vector2, sc: float) -> void:
	var rock := sin(_t * 1.25) * 0.042
	var bob := sin(_t * 1.7) * 3.5 * sc
	var c := origin + Vector2(0.0, bob)
	var dark_hull := Color(0.06, 0.06, 0.09, 0.96)
	var sail_lit := Color(0.16, 0.17, 0.22, 0.94)
	var xf := func(pt: Vector2) -> Vector2:
		return c + (pt * sc * 1.15).rotated(rock)

	# Hull + high 16th-century stern castle + bowsprit
	var hull := PackedVector2Array([
		xf.call(Vector2(-68, -6)), xf.call(Vector2(-52, -26)), xf.call(Vector2(-32, -24)),
		xf.call(Vector2(-24, -12)), xf.call(Vector2(34, -12)), xf.call(Vector2(54, -20)),
		xf.call(Vector2(66, -15)), xf.call(Vector2(48, 4)), xf.call(Vector2(-54, 4)),
	])
	_canvas.draw_colored_polygon(hull, dark_hull)
	_canvas.draw_line(xf.call(Vector2(52, -16)), xf.call(Vector2(88, -28)), dark_hull, 2.6 * sc)

	# 3 Masts, square billowed sails & fluttering pennants
	for m in [[-30.0, 62.0, 22.0], [2.0, 82.0, 28.0], [34.0, 68.0, 24.0]]:
		var mx := float(m[0])
		var mh := float(m[1])
		var sw := float(m[2])
		_canvas.draw_line(xf.call(Vector2(mx, -10)), xf.call(Vector2(mx, -mh)), dark_hull, 2.4 * sc)
		var belly := 4.0 + sin(_t * 2.1 + mx) * 1.5
		var lower := PackedVector2Array([
			xf.call(Vector2(mx - sw * 0.5, -mh * 0.55)),
			xf.call(Vector2(mx + sw * 0.5, -mh * 0.55)),
			xf.call(Vector2(mx + sw * 0.56 + belly, -mh * 0.24)),
			xf.call(Vector2(mx - sw * 0.42 + belly * 0.5, -mh * 0.24)),
		])
		_canvas.draw_colored_polygon(lower, sail_lit)
		var upper := PackedVector2Array([
			xf.call(Vector2(mx - sw * 0.36, -mh * 0.88)),
			xf.call(Vector2(mx + sw * 0.36, -mh * 0.88)),
			xf.call(Vector2(mx + sw * 0.42 + belly * 0.7, -mh * 0.60)),
			xf.call(Vector2(mx - sw * 0.30 + belly * 0.4, -mh * 0.60)),
		])
		_canvas.draw_colored_polygon(upper, sail_lit)
		# Masthead pennant
		var flag_tip := Vector2(mx - 12.0, -mh + sin(_t * 5.0 + mx) * 2.5)
		_canvas.draw_line(xf.call(Vector2(mx, -mh)), xf.call(flag_tip), Color(0.78, 0.20, 0.16), 1.8 * sc)

	# Warm glowing stern & cabin lanterns
	for lp in [Vector2(-60, -24), Vector2(-46, -17), Vector2(-38, -17)]:
		var gl: Vector2 = xf.call(lp)
		_canvas.draw_circle(gl, 5.0 * sc, Color(1.0, 0.72, 0.28, 0.28))
		_canvas.draw_circle(gl, 2.0 * sc, Color(1.0, 0.90, 0.55, 0.95))

func _draw_centered_text(txt: String, at: Vector2, px: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := Vector2(at.x - tw * 0.5, at.y)
	_canvas.draw_string(font, p + Vector2(0, 2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.68 * col.a))
	_canvas.draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
