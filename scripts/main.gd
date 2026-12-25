extends Node3D

var quality := 2  # graphics preset, see quality.gd
var CELL := 2.0  # finest water vertex spacing
var _water_far := 1500.0
var gfx_opts := {"auto_scale": true, "fps_cap": 0}
var _target_scale := 1.0
var _cur_scale := 1.0
var _gov_frames := 0
var _gov_elapsed := 0.0
var _low_fps_streak := 0
var _bg_paused := false

var _time := 0.0
var _sounds := preload("res://scripts/ship_sounds.gd").new()
var _last_delta := 0.0
var _flow := Vector2.ZERO
var _blow := Vector2.ZERO
var _wind_dir := Vector2(0.56, 0.82)
var _hud := preload("res://scripts/hud.gd").new()
var _water: MeshInstance3D
var _water_mat := ShaderMaterial.new()
var _sky_mat := ShaderMaterial.new()
var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var _ship := preload("res://scripts/ship.gd").new()
var _wake := preload("res://scripts/wake.gd").new()
var _islands := preload("res://scripts/islands.gd").new()
var _wildlife := preload("res://scripts/wildlife.gd").new()
var _flotsam := preload("res://scripts/flotsam.gd").new()
var _camera := preload("res://scripts/camera_rig.gd").new()
var _weather := preload("res://scripts/weather.gd").new()
var _ui := preload("res://scripts/ui.gd").new()
var _adventure := preload("res://scripts/adventure.gd").new()
var _player := preload("res://scripts/player.gd").new()
var _mobile := OS.has_feature("mobile")
var _touch: Control
var _station := "helm"  # "helm" while steering, "cannon" while manning gun, "" while walking
var _cursor_free := false
var _action := Callable()
var _horizon_col := Color(0.66, 0.76, 0.87)

var _ambience: Node
var _fog_banks: Node3D
var _combat_naval: Node3D
var _combat_ground: Node3D
var _view_gun := Node3D.new()  # the barrel in front of the gunner's eye
var _meadow: Node3D
var _kingdom: Node3D
var _builder := preload("res://scripts/builder.gd").new()

func _ready() -> void:
	_setup_input()
	_setup_sky()
	_setup_water()
	add_child(_islands)
	add_child(_ship)
	add_child(_wake)
	add_child(_wildlife)
	add_child(_flotsam)
	add_child(_camera)
	add_child(_weather)
	add_child(_ui)
	_ui.add_child(_hud)
	_hud.main = self
	_ui.attach(_hud)
	if _mobile or DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args():
		_touch = preload("res://scripts/touch.gd").new()
		_touch.camera = _camera
		_touch.pressed.connect(_press)
		_ui.add_child(_touch)
		_ui.touch = true
	add_child(_sounds)
	_ship.body.add_child(_player)
	_stand_at("helm")
	_fog_banks = preload("res://scripts/fog_banks.gd").new()
	add_child(_fog_banks)
	_ambience = preload("res://scripts/ambience.gd").new()
	add_child(_ambience)
	add_child(_adventure)
	_adventure.setup(self)
	_combat_naval = preload("res://scripts/combat_naval.gd").new()
	add_child(_combat_naval)
	_combat_naval.setup(self)
	_build_view_gun()
	_combat_ground = preload("res://scripts/combat_ground.gd").new()
	add_child(_combat_ground)
	_combat_ground.setup(self)
	_meadow = preload("res://scripts/meadow_engine.gd").new()
	add_child(_meadow)
	_meadow.setup(self)
	_kingdom = preload("res://scripts/kingdom.gd").new()
	add_child(_kingdom)
	_kingdom.setup(self)
	add_child(_builder)
	_builder.setup(self)
	_islands.kingdom_hook = _kingdom.on_island_spawned
	_player.stepped.connect(_ambience.footstep)
	_wildlife.whale_breached.connect(func(_pos): _ambience.whale_call())
	_flotsam.collected.connect(_adventure.on_flotsam_collected)
	_weather.thunder_clapped.connect(func(power): _camera.add_shake(power * 0.45))
	get_tree().auto_accept_quit = true
	get_tree().quit_on_go_back = false  # Android Back button opens/closes menus instead of force-quitting!
	gfx_opts = Quality.load_options()
	apply_gfx_options()
	get_viewport().size_changed.connect(_on_viewport_resized)
	set_quality(Quality.load_level())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_press(KEY_ESCAPE)
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_bg_paused = true
		if _adventure:
			_adventure.save()
		var idx := AudioServer.get_bus_index("Master")
		if idx >= 0:
			AudioServer.set_bus_mute(idx, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_bg_paused = false
		if _ambience:
			_ambience.apply_audio(_ambience.audio_cfg)

func _on_viewport_resized() -> void:
	_target_scale = Quality.effective_3d_scale(quality, get_viewport().get_visible_rect().size)
	_cur_scale = clampf(_cur_scale, maxf(0.42, _target_scale * 0.68), _target_scale)
	get_viewport().scaling_3d_scale = _cur_scale

func apply_gfx_options() -> void:
	Engine.max_fps = int(gfx_opts.get("fps_cap", 0))
	if not bool(gfx_opts.get("auto_scale", true)):
		_cur_scale = _target_scale
		if is_inside_tree():
			get_viewport().scaling_3d_scale = _cur_scale

func _exit_tree() -> void:
	PirateMap.cleanup()
	MeshKit.cleanup()
	IslandKit.cleanup()

var _tune_in := 0.0
var _env_timer := 1.0
var _nearby_timer := 1.0
var _nearby_cache: Array = []

# Once a second, spend less on detail that the dark, rain or fog would hide anyway,
# and smoothly govern 3D render scale on mobile devices to hold smooth frame rates.
func _tune_detail(delta: float) -> void:
	if delta > 0.0 and not _bg_paused:
		_gov_frames += 1
		_gov_elapsed += delta
	_tune_in -= delta
	if _tune_in > 0.0:
		return
	_tune_in = 1.0
	var night: float = Nature.night()
	var hidden := clampf(maxf(maxf(_weather.fog, _weather.storm * 0.8), night * 0.7), 0.0, 1.0)
	var preset: Dictionary = Quality.PRESETS[quality]
	# Thick cloud and fog leave no sharp shadows to draw
	_sun.shadow_enabled = preset.shadow > 0.0 and _weather.storm < 0.7 and _weather.fog < 0.6 and night < 0.7
	_sun.directional_shadow_max_distance = maxf(preset.shadow * (1.0 - 0.5 * hidden), 1.0)
	get_viewport().mesh_lod_threshold = (3.0 if quality <= 1 else 2.0) + 4.0 * hidden
	var base_limit := 300.0 if _weather.fog > 0.7 else (420.0 if quality == 0 else 0.0)
	_islands.set_detail(1.0 - 0.45 * hidden, base_limit)
	_wildlife.set_density(preset.particles * (1.0 - 0.6 * hidden), int(preset.gulls))

	# Dynamic 3D resolution governor (active gameplay only, skipped in headless tests)
	if _gov_elapsed >= 0.75 and DisplayServer.get_name() != "headless":
		var fps := float(_gov_frames) / _gov_elapsed
		_gov_frames = 0
		_gov_elapsed = 0.0
		if bool(gfx_opts.get("auto_scale", true)):
			var cap := int(gfx_opts.get("fps_cap", 0))
			var goal := float(cap) if (cap > 0 and cap <= 90) else 58.0
			var min_s := maxf(0.42, _target_scale * 0.66)
			if fps < goal * 0.84 and _cur_scale > min_s + 0.01:
				_cur_scale = maxf(_cur_scale - 0.06, min_s)
				get_viewport().scaling_3d_scale = _cur_scale
			elif fps >= goal * 0.96 and _cur_scale < _target_scale - 0.01:
				_cur_scale = minf(_cur_scale + 0.03, _target_scale)
				get_viewport().scaling_3d_scale = _cur_scale
			# Emergency auto-stepdown on ultra-budget devices if unpicked preset still struggles < 22 FPS
			if fps < 22.0 and quality > 0 and not Quality.has_user_level():
				_low_fps_streak += 1
				if _low_fps_streak >= 4:
					_low_fps_streak = 0
					set_quality(quality - 1)
					Quality.save_level(quality, false)
					_ui.say("Auto-tuned graphics to %s for smoother play" % Quality.NAMES[quality])
			else:
				_low_fps_streak = 0

func set_quality(level: int) -> void:
	quality = clampi(level, 0, Quality.PRESETS.size() - 1)
	var preset: Dictionary = Quality.PRESETS[quality]
	var prev_cell := CELL
	var prev_far := _water_far
	CELL = float(preset.cell)
	_water_far = float(preset.get("water_far", 1500.0))
	if _water.mesh == null or not is_equal_approx(prev_cell, CELL) or not is_equal_approx(prev_far, _water_far):
		_water.mesh = _water_mesh()
	var stier := int(preset.get("shader_tier", 1))
	_water_mat.set_shader_parameter("water_quality", stier)
	_sky_mat.set_shader_parameter("sky_quality", stier)
	get_viewport().msaa_3d = preset.msaa
	_target_scale = Quality.effective_3d_scale(quality, get_viewport().get_visible_rect().size)
	_cur_scale = _target_scale
	get_viewport().scaling_3d_scale = _cur_scale
	_sun.shadow_enabled = preset.shadow > 0.0
	_sun.directional_shadow_max_distance = maxf(preset.shadow, 1.0)
	_islands.apply_quality(preset)
	if _meadow:
		_meadow.apply_quality(preset)
	_ship.model.set_detail_distance(float(preset.get("ship_detail", 40.0)))
	_weather.set_density(preset.particles)
	_wake.set_density(preset.particles, int(preset.get("wake_across", 6)), float(preset.get("wake_life", 4.8)))
	_wildlife.set_density(preset.particles, int(preset.get("gulls", 8)))
	if _fog_banks:
		_fog_banks.set_bank_count(int(preset.get("fog_banks", 12)))
	_trim_shadows(_ship)
	_trim_shadows(_player)
	# Two shadow slices instead of four, and simpler shapes for distant models
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	get_viewport().mesh_lod_threshold = 3.0 if quality <= 1 else 2.0

# Ropes, lamps and other small parts are too thin to leave a shadow anyone would notice
func _trim_shadows(node: Node) -> void:
	for part in node.find_children("*", "MeshInstance3D", true, false):
		if part.mesh and part.get_aabb().get_longest_axis_size() < 1.5:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	# The world holds still while a menu or the chart is open (or app is backgrounded on Android)
	var paused: bool = _ui.is_open() or _bg_paused
	if paused:
		delta = 0.0
	_time += delta
	_last_delta = delta
	Nature.update(delta, _weather.storm)
	_weather.update(delta, _ship.position)
	_update_look(_weather.storm, _weather.flash)
	var player_local := Vector3.INF if _adventure.ashore else _player.position
	var roaming := (_station != "helm" or _camera.first_person) and not _adventure.ashore
	_ship.sail_step(delta, _time, player_local, roaming)
	_wake.update(delta, _ship, _time, _weather.storm)
	_water_mat.set_shader_parameter("ship", _wake.ship_data)
	_water_mat.set_shader_parameter("ship_hull", Vector4.ZERO if _adventure.ashore else _ship.model.hull_cutout_uniform(_ship.body.scale.x))
	_sounds.update(delta, _ship, _weather.storm)
	_islands.update(_ship.position)
	_islands.animate(delta, _time, _weather.storm, _adventure.game.data.looted)
	_water_mat.set_shader_parameter("islands", _islands.nearest_water_islands(_ship.position))
	_water_mat.set_shader_parameter("coast_map", _islands.coast_map(_ship.position))
	_nearby_timer += delta
	if _nearby_timer >= 0.20 or _nearby_cache.is_empty():
		_nearby_timer = 0.0
		_nearby_cache = _adventure.nearby(1)
	var nearby_places := _nearby_cache
	_wildlife.update(delta, _time, _ship, nearby_places, _weather.storm)
	_flotsam.update(delta, _time, _ship, _islands, _adventure.game.data.flotsam)
	var crash: float = 0.0 if paused else _islands.collide(_ship)
	_adventure.update(delta, crash)
	# Water follows the ship, snapped to the grid so waves do not shimmer
	_water.position = Vector3(snappedf(_ship.position.x, CELL), 0, snappedf(_ship.position.z, CELL))
	_camera.ads = _combat_ground.is_ads()
	_camera.gunner_look = _combat_naval.adjust_aim if (_station == "cannon" and _combat_naval.is_manning_cannon()) else Callable()
	_camera.step(delta, _ship.speed / maxf(_ship.max_speed, 1.0))
	_update_captain(delta)
	_combat_naval.update(delta, _time)
	if not _builder.active:
		_combat_ground.update(delta)  # nobody fights while you build
	_kingdom.update(delta, _time)
	_adventure.update_spyglass(delta)
	_env_timer += delta
	if _env_timer >= 0.10:
		_env_timer = 0.0
		_islands.set_environment(Nature.wind_power, _wind_dir, Nature.light_dir(), _sun.light_color, Nature.night(), _horizon_col)
	# Building looks at the whole island, so the close-up carpet round the captain
	# (a visible patch from above) gives way to grass laid over all of it
	var building := bool(_kingdom.build_mode)
	_islands.set_overview(_kingdom.view_dist + float(_adventure.island.get("radius", 150.0)) * 2.0 if building else 0.0)
	_meadow.show_overview(building, _adventure.island if _adventure.ashore else {})
	_meadow.update(delta, _camera._camera.global_position, _player.global_position, _adventure.ashore and not building, _adventure.island, Nature.wind_power, Nature.night())
	_tune_detail(delta)
	var close := 0.0
	for data in nearby_places:
		close = maxf(close, clampf(1.0 - (data.pos.distance_to(_ship.position) - data.radius) / 150.0, 0.0, 1.0))
	_ambience.update(delta, close, _weather.storm)

# Room taken by a phone's notch on the left
func _build_left() -> float:
	return _touch._safe_margins().x if _touch else 0.0

func _stand_at(station: String) -> void:
	_player.position = _ship.model.station_pos(station)
	_player.reset_motion()

func _update_captain(delta: float) -> void:
	var input := Vector2(Input.get_axis("turn_left", "turn_right"), Input.get_axis("sail_up", "sail_down"))
	if _builder.active:
		input = Vector2.ZERO  # these keys move the view instead
	if _ui.is_open():
		input = Vector2.ZERO
	_player.sprinting = Input.is_key_pressed(KEY_SHIFT)
	_camera.sprinting = _player.sprinting and input.length() > 0.1
	_player.set_first_person(_camera.first_person)
	# Release mouse cursor whenever a menu, chart, build mode, or Alt free-cursor is active
	if (_ui.is_open() or _builder.active or _ui.touch or _cursor_free) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ship.helm = Vector2.ZERO
	if not _adventure.ashore:
		# The captain stays man-sized however big the ship is
		_player.scale = Vector3.ONE / _ship.body.scale.x
	_camera.walking = _station != "helm" or _adventure.ashore
	var is_gunner: bool = _station == "cannon" and bool(_combat_naval.is_manning_cannon()) and not _adventure.ashore
	_view_gun.visible = is_gunner
	_player.set_first_person(_camera.first_person or is_gunner)
	var rifle_reloading: bool = _combat_ground.weapon == _combat_ground.WEAPON_RIFLE and _combat_ground.weapon_reload_ratio() < 0.99
	_player.set_combat_state(_combat_ground.weapon, _combat_ground.blocking, _combat_ground.aiming, rifle_reloading, _camera.spyglass, is_gunner)
	var combat_aim_lock: bool = (not _camera.first_person) and (_combat_ground.is_ads() or _combat_ground.blocking)
	var prompt := ""
	_action = Callable()
	if _adventure.ashore:
		var walk_yaw := _camera.yaw()
		var direction := Vector3(input.x, 0, input.y).limit_length().rotated(Vector3.UP, walk_yaw)
		_player.walk(delta, direction, _adventure.ground, 2.2, true, combat_aim_lock, walk_yaw)
		_player.update_visuals(delta, false, true)
		_adventure.explore(delta)
		var found_land: Array = _adventure.land_action()
		if _builder.active:
			var sp_info: Dictionary = _kingdom.CATALOG[_kingdom.selected_type]
			prompt = "Build: %s (%s)  ·  Space/Click: Place  ·  R: Rotate  ·  Z: Next  ·  B: Exit" % [
				String(sp_info.name), String(_kingdom.cost_text(sp_info.cost))]
		elif found_land:
			prompt = found_land[0]
			_action = found_land[1]
		elif String(_adventure.island.get("kind", "")) != "port" and not bool(_kingdom.is_claimed(_adventure.island.key)):
			prompt = "B / N: Claim %s & Found Pirate Kingdom" % String(_adventure.island.name)
		if _camera.first_person:
			_camera.follow_first_person(_player.position + Vector3(0, 1.62, 0), Basis.IDENTITY, _player.head_bob())
		else:
			_camera.follow_walk(_player.position + Vector3(0, 1.54, 0), 0.0, input, _player.rotation.y, combat_aim_lock)
			_camera.keep_clear(_adventure.terrain, 0.35)
	elif _station == "helm":
		_ship.helm = Vector2(-input.x, -input.y)
		_player.rotation.y = 0.0
		_player.update_visuals(delta, true, false)
		prompt = "Captain View (Helm)  ·  A/D steer, W/S sails  ·  E: walk ship & interior" if _camera.first_person else "A/D steer, W/S sails  ·  E: walk deck & interior"
		_action = func():
			_station = ""
			_camera.enter_walk_smooth(_player.rotation.y, _ship.heading)
		var near_flotsam := _flotsam.nearby_prompt(_ship)
		var near: Dictionary = _adventure.can_land()
		var ghost: Dictionary = _adventure.derelict_in_reach()
		if near and _ship.anchored:
			prompt = "E: go ashore on " + near.name
			_action = _adventure.go_ashore
		elif near_flotsam:
			prompt = "E: haul floating salvage aboard"
			_action = _flotsam.scoop.bind(near_flotsam.key)
		elif ghost and _ship.speed < 3.0:
			prompt = "E: board and search " + ghost.name
			_action = _adventure.loot.bind(ghost)
		elif near:
			prompt = "X: drop anchor to go ashore on " + near.name
		if _camera.first_person:
			var eye := _player.to_global(Vector3(0, 1.74, 0.08))
			_camera.follow_first_person(eye, _ship.body.global_basis, _player.head_bob())
		else:
			_camera.follow(Vector3(_ship.position.x, float(_ship.model.spec().cam_height), _ship.position.z), _ship.heading)
			_camera.keep_clear(Callable(), 1.65)
	elif is_gunner:
		# The ship still answers the wheel while gunning; dragging (or the mouse) aims
		_ship.helm = Vector2(-input.x, -input.y)
		_player.update_visuals(delta, false, false)
		var c_info: Dictionary = _ship.model.cannons[_combat_naval.manned_idx]
		var rel_t: float = float(_combat_naval.manned_reload_left())
		var status_t := ("Reloading %.1fs" % rel_t) if rel_t > 0.05 else "READY — Space / Click to FIRE"
		prompt = "%s (%s)  ·  Drag to aim  ·  A/D/W/S sail  ·  P: helm  ·  E: leave gun" % [String(c_info.label), status_t]
		_action = _combat_naval.exit_cannon
		# Outside the gunport, so nothing of the hull is in the way of the open sea
		var pose: Array = _combat_naval.gunner_camera_pose(_ship)
		var view: Basis = pose[1]
		var muzzle: Vector3 = _ship.body.to_global(c_info.muzzle_local)
		_camera.follow_gunner(muzzle - view.z * 0.9 + view.y * 0.7, view)
		# The barrel slides back with each shot, then runs out again
		var kick := clampf((rel_t - _combat_naval.CANNON_RELOAD + 0.45) / 0.45, 0.0, 1.0)
		_view_gun.position.z = kick * 0.45
	else:
		var deck_yaw := _camera.yaw()
		var move := Vector3(input.x, 0, input.y).limit_length().rotated(Vector3.UP, deck_yaw)
		var deck_fn := func(x: float, z: float) -> float:
			return _ship.model.deck_height(x, z, _player.position.y)
		_player.walk(delta, move, deck_fn, 2.8, false, combat_aim_lock, deck_yaw)
		_player.update_visuals(delta, false, false)
		var near_breach := _ship.model.nearest_active_breach(_player.position, _ship.breaches)
		var near_gun := _ship.model.nearest_cannon(_player.position)
		var found := _near_station()
		var ghost: Dictionary = _adventure.derelict_in_reach()
		var near_flotsam := _flotsam.nearby_prompt(_ship)
		if near_breach >= 0:
			prompt = "E: patch hull breach (%d oak planks)" % int(_adventure.game.data.get("planks", 0))
			_action = _combat_naval.patch_player_breach
		elif near_gun >= 0:
			var g_label: String = _ship.model.cannons[near_gun].label
			prompt = "E: man " + g_label
			_action = _combat_naval.enter_cannon.bind(near_gun)
		elif found == "ammo_crate":
			prompt = "E: restock rifle shot, bandages & oak planks"
			_action = _combat_naval.restock_from_ship_crate
		elif found == "" and ghost:
			if _ship.speed < 3.0:
				prompt = "E: board and search the ghost ship"
				_action = _adventure.loot.bind(ghost)
			else:
				prompt = "A ghost ship! Slow down to search it"
		elif found == "" and near_flotsam:
			prompt = "E: haul floating salvage aboard"
			_action = _flotsam.scoop.bind(near_flotsam.key)
		elif found == "chart":
			prompt = "E: inspect nautical map table (sea chart)"
			_action = _adventure.open_chart
		elif found == "cabin_chest":
			prompt = "E: inspect Captain's treasure chest (Log & Relics)"
			_action = _adventure.open_log.bind(false)
		elif found == "bell":
			prompt = "E: ring the ship's brass bell"
			_action = func():
				_player.play_oneshot("Interact", 1.1)
				_ambience.bell()
				_ui.say("All hands! The ship's bell rings across the sea.")
		elif found == "gangway":
			var land: Dictionary = _adventure.can_land()
			if land and _ship.anchored:
				prompt = "E: go ashore on " + land.name
				_action = _adventure.go_ashore
			elif land:
				prompt = "X: drop anchor first, then go ashore"
			else:
				prompt = "Gangway: anchor near an island to go ashore"
		elif found == "helm":
			prompt = "E: take the wheel"
			_action = func():
				_station = "helm"
				_stand_at("helm")
		elif found == "sails":
			prompt = "E: set sails (%d%%)" % roundi(_ship.sail * 100)
			_action = func():
				_player.play_oneshot("Interact", 1.15)
				_ship.sail = 0.0 if _ship.sail > 0.9 else minf(_ship.sail + 0.5, 1.0)
		elif found == "anchor":
			prompt = "E: raise anchor" if _ship.anchored else "E: drop anchor"
			_action = func():
				_player.play_oneshot("Interact", 1.1)
				_toggle_anchor()
		if _camera.first_person:
			var eye := _player.to_global(Vector3(0, 1.62, 0.0))
			_camera.follow_first_person(eye, _ship.body.global_basis, _player.head_bob())
		else:
			var min_deck_y := maxf(_player.global_position.y + 0.42, 1.15)
			_camera.follow_walk(_player.global_position + Vector3(0, 1.54, 0), _ship.heading, input, _player.rotation.y, combat_aim_lock)
			_camera.keep_clear(Callable(), min_deck_y)
	if _touch:
		_touch.can_use = _action.is_valid()
		_touch.use_icon = _hud._icon
		_touch.menu_open = _ui.panel.visible
		_touch.chart_open = _ui.chart.visible
		_touch.ashore = _adventure.ashore
		_touch.build_mode = _builder.active
		_touch.combat_mode = "cannon" if is_gunner else ("helm" if (_station == "helm" and not _adventure.ashore) else "walk")
		_touch.weapon = _combat_ground.weapon
		prompt = prompt.replace("X: drop", "ANCHOR: drop").replace("A/D steer, W/S sails", "Joystick: steer & sails").replace("E: ", "USE: ").replace("Space / Click", "FIRE")
	_hud.set_prompt("" if _ui.is_open() else prompt, _action.is_valid())

func _near_station() -> String:
	var here := Vector2(_player.position.x, _player.position.z)
	var table: Dictionary = _ship.model.stations_use()
	for station in table:
		var sp: Vector2 = table[station]
		var sy: float = _ship.model.station_pos(station).y
		if here.distance_to(sp) < 1.6 and absf(_player.position.y - sy) < 1.1:
			return station
	return ""

func _toggle_anchor() -> void:
	if _adventure.ashore:
		return
	_ship.anchored = not _ship.anchored
	_ambience.bell()
	_ui.say("Anchor dropped!" if _ship.anchored else "Anchor weighed — ready to sail!")

func _unhandled_input(event: InputEvent) -> void:
	if _ui.is_open():
		return
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var is_gunner: bool = _station == "cannon" and bool(_combat_naval.is_manning_cannon()) and not _adventure.ashore
			var desktop_live := not _ui.touch and not _builder.active and DisplayServer.get_name() != "headless"
			var was_captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			if desktop_live and not was_captured:
				_cursor_free = false
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				if not is_gunner:
					return  # first click enters GTA free-look cleanly without accidental swing/shot
			if is_gunner:
				_combat_naval.fire_manned_cannon()
			elif _adventure.ashore and _builder.active:
				pass  # the mouse drags the view; PLACE or Space builds
			elif _station == "helm" and not _adventure.ashore and _camera.first_person:
				_combat_naval.fire_broadside(_combat_naval.aimed_broadside_side(_ship, _camera))
			elif (_adventure.ashore or _station == "") and _combat_ground.weapon != 0:
				_combat_ground.primary_attack()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if _adventure.ashore and _builder.active:
				pass  # right drag turns the build view
			elif _adventure.ashore or _station == "":
				_combat_ground.set_secondary_hold(event.pressed)
				if event.pressed and _combat_ground.weapon != 0 and not _ui.touch and DisplayServer.get_name() != "headless":
					_cursor_free = false
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _fire_or_attack() -> void:
	if _adventure.ashore and _builder.active:
		_builder.place()
		return
	if not _adventure.ashore and _station == "cannon" and bool(_combat_naval.is_manning_cannon()):
		_combat_naval.fire_manned_cannon()
	elif not _adventure.ashore and _station == "helm":
		_combat_naval.fire_broadside(_combat_naval.aimed_broadside_side(_ship, _camera))
	else:
		if _combat_ground.weapon == 0:
			_combat_ground.equip(1)
		_combat_ground.primary_attack()

func _build_view_gun() -> void:
	_camera._camera.add_child(_view_gun)
	_view_gun.visible = false
	var iron := Color(0.07, 0.07, 0.08)
	var brass := Color(0.55, 0.40, 0.16)
	# Tipped up a little, breech near the eye and muzzle out ahead
	var barrel := Node3D.new()
	barrel.position = Vector3(0, -1.04, -1.5)  # low, so the target stays in view
	barrel.rotation_degrees.x = -84.0
	_view_gun.add_child(barrel)
	MeshKit.add(barrel, MeshKit.cylinder(0.17, 0.3, 1.9, 20), iron, Vector3.ZERO)
	for band in [[-0.75, 0.3], [-0.15, 0.265], [0.45, 0.228], [0.9, 0.215]]:
		MeshKit.add(barrel, MeshKit.cylinder(band[1], band[1], 0.09, 20), brass if band[0] > 0.8 else iron.lightened(0.08), Vector3(0, band[0], 0))
	MeshKit.add(barrel, MeshKit.cylinder(0.11, 0.11, 0.02, 16), Color.BLACK, Vector3(0, 0.96, 0))
	for side in [-1.0, 1.0]:  # the wooden cheeks of the carriage
		MeshKit.add(_view_gun, MeshKit.box(Vector3(0.14, 0.26, 0.9)), Color(0.24, 0.12, 0.05), Vector3(0.4 * side, -1.27, -1.05))

# Straight from the wheel to a gun and back, without walking the deck
func toggle_cannon_mode() -> void:
	if _adventure.ashore:
		return
	if _station == "cannon":
		_combat_naval.exit_cannon()
		_station = "helm"
		_stand_at("helm")
		return
	_man_side(_combat_naval.aimed_broadside_side(_ship, _camera))

func switch_gun_side() -> void:
	if _station == "cannon" and _combat_naval.is_manning_cannon():
		_man_side(-int(_ship.model.cannons[_combat_naval.manned_idx].side))

# Takes the middle gun of one broadside (-1 port, 1 starboard)
func _man_side(side: int) -> void:
	var guns := []
	for i in _ship.model.cannons.size():
		if int(_ship.model.cannons[i].side) == side:
			guns.append(i)
	if guns.is_empty():
		_ui.say("This ship has no gun on that side")
		return
	_combat_naval.enter_cannon(guns[guns.size() / 2])

func toggle_captain_view() -> void:
	var fp: bool = _camera.toggle_first_person(true)
	_player.set_first_person(fp)
	_ambience.spyglass_click(fp)
	if not _ui.touch and not _ui.is_open() and not _builder.active and not _cursor_free and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if fp:
		_ui.say("Captain View (1st-Person) — E to walk decks & interior, C for 3rd-Person")
	elif not _ui.touch:
		_ui.say("3rd-Person View — Mouse: Free-Look  ·  Scroll: Zoom  ·  Alt: Cursor")
	else:
		_ui.say("3rd-Person Follow View")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	_press(event.physical_keycode)

func _press(key: int) -> void:
	if key == KEY_ESCAPE:
		if _camera.spyglass:
			_camera.spyglass = false
			_ambience.spyglass_click(false)
		elif _builder.active:
			_builder.close()
		elif _ui.is_open():
			_ui.close()
		else:
			_adventure.open_pause()
	elif key == KEY_M:
		if _ui.chart.visible:
			_ui.close()
		else:
			_camera.spyglass = false
			_adventure.open_chart(true)
	elif key == KEY_R and _ui.chart.visible:
		_ui.recenter_chart()
	elif key == KEY_J:
		if _ui.panel.visible:
			_ui.close()
		else:
			_camera.spyglass = false
			_adventure.open_log(false)
	elif key == KEY_V:
		if _ui.panel.visible:
			_ui.close()
		else:
			_camera.spyglass = false
			_adventure.open_ship_swap(false)
	elif key == KEY_N:
		if _ui.panel.visible:
			_ui.close()
		else:
			_camera.spyglass = false
			_kingdom.open_kingdom_menu()
	elif _ui.is_open():
		return
	elif key == KEY_B:
		if _adventure.ashore:
			if _builder.active:
				_builder.close()
			else:
				_builder.open()
		else:
			_adventure.quick_swap_model()
	elif key == KEY_Z and _adventure.ashore and _builder.active:
		_builder.cycle(1)
	elif key == KEY_C:
		toggle_captain_view()
	elif key == KEY_ALT and not _ui.touch and not _builder.active and DisplayServer.get_name() != "headless":
		_cursor_free = not _cursor_free
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _cursor_free else Input.MOUSE_MODE_CAPTURED
		_ui.say("Cursor free — click world or press Alt for free-look" if _cursor_free else "Free-Look Camera active")
	elif key == KEY_P:
		toggle_cannon_mode()
	elif key == KEY_O:
		switch_gun_side()
	elif key == KEY_Q:
		_camera.spyglass = not _camera.spyglass
		_ambience.spyglass_click(_camera.spyglass)
	elif key == KEY_L:
		var is_on: bool = _player.toggle_lantern()
		_ambience.spyglass_click(is_on)
		_ui.say("Hand lantern lit" if is_on else "Hand lantern dimmed")
	elif key == KEY_T:
		Nature.clock = fposmod(Nature.clock + 0.25, 1.0)  # skip six hours
	elif key == KEY_E and _action.is_valid():
		_action.call()
	elif key == -101:
		# Mobile touch JUMP button
		if _adventure.ashore or _station == "":
			_player.request_jump()
	elif key == -102:
		# Mobile touch FIRE / ATTACK button (separate from JUMP)
		_fire_or_attack()
	elif key == KEY_SPACE:
		if (_adventure.ashore or _station == "") and not _builder.active:
			_player.request_jump()
		else:
			_fire_or_attack()
	elif key in [KEY_1, KEY_2, KEY_3] and _station == "helm" and not _adventure.ashore:
		# At the wheel there is no hand weapon to draw, so these pick the weather
		_weather.pick({KEY_1: "Clear", KEY_2: "Rain", KEY_3: "Storm"}[key])
	elif key == KEY_4:
		_weather.pick("Fog")
	elif key == KEY_1:
		_combat_ground.equip(1)
	elif key == KEY_2:
		_combat_ground.equip(2)
	elif key == KEY_3 or key == KEY_H:
		_combat_ground.use_bandage()
	elif key == KEY_K:
		_combat_ground.cycle_weapon()
	elif key == KEY_G:
		_combat_ground.toggle_secondary()
	elif key == KEY_R:
		if _adventure.ashore and _builder.active:
			_builder.rotate()
		else:
			_combat_ground.manual_reload()
	elif key == KEY_F:
		if _adventure.ashore or _station == "":
			_fire_or_attack()
		else:
			_ship.sail = 0.0 if _ship.sail > 0.05 else 1.0
	elif key == KEY_X:
		_toggle_anchor()
	elif key == KEY_0:
		if _touch:
			_weather.cycle()
		else:
			_weather.release()

func _setup_input() -> void:
	var keys := {
		"sail_up": [KEY_W, KEY_UP], "sail_down": [KEY_S, KEY_DOWN],
		"turn_left": [KEY_A, KEY_LEFT], "turn_right": [KEY_D, KEY_RIGHT]}
	for action in keys:
		if InputMap.has_action(action):
			continue  # already set up before a restart
		InputMap.add_action(action)
		for k in keys[action]:
			var event := InputEventKey.new()
			event.physical_keycode = k
			InputMap.action_add_event(action, event)

func _setup_sky() -> void:
	_sky_mat.shader = preload("res://shaders/sky.gdshader")
	_sky_mat.set_shader_parameter("cloud_noise", _noise(0.012, false))
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = _env
	add_child(world)
	_sun.rotation_degrees = Vector3(-20, 155, 0)
	_sun.light_color = Color(1.0, 0.87, 0.68)
	add_child(_sun)

# Colors and light for the current time and weather
func _update_look(storm: float, flash: float) -> void:
	var night := Nature.night()
	var dusk := Nature.dusk()
	var horizon := Color(0.66, 0.76, 0.87).lerp(Color(0.95, 0.55, 0.38), dusk).lerp(Color(0.055, 0.095, 0.19), night)
	var zenith := Color(0.10, 0.30, 0.66).lerp(Color(0.16, 0.14, 0.42), dusk).lerp(Color(0.004, 0.008, 0.032), night)
	horizon = horizon.lerp(Color(0.19, 0.22, 0.26).lerp(Color(0.035, 0.045, 0.07), night), storm)
	_horizon_col = horizon
	zenith = zenith.lerp(Color(0.06, 0.08, 0.11).lerp(Color(0.008, 0.01, 0.02), night), storm)
	var light := Color(1.0, 0.93, 0.8).lerp(Color(1.0, 0.55, 0.25), dusk).lerp(Color(0.55, 0.68, 1.0), night)
	var dir := Nature.light_dir()
	for mat in [_water_mat, _sky_mat]:
		mat.set_shader_parameter("storm", storm)
		mat.set_shader_parameter("flash", flash)
		mat.set_shader_parameter("night", night)
		mat.set_shader_parameter("light_dir", dir)
		mat.set_shader_parameter("horizon_color", horizon)
		mat.set_shader_parameter("zenith_color", zenith)
	_sky_mat.set_shader_parameter("dusk", dusk)
	_sky_mat.set_shader_parameter("bolt", _weather.bolt)
	_sky_mat.set_shader_parameter("cloud_time", _time * (1.0 + storm * 3.0))
	var wind := Nature.wind()
	_wind_dir = Vector2(wind.x, wind.z).normalized()
	# Accumulated here so that a change of wind or current never makes the water jump
	var c := Nature.current(_ship.position) * _last_delta
	_flow += Vector2(c.x, c.z)
	_water_mat.set_shader_parameter("flow", _flow)
	_blow += Vector2(wind.x, wind.z) * _last_delta
	_water_mat.set_shader_parameter("blow", _blow)
	_water_mat.set_shader_parameter("light_color", light)
	_water_mat.set_shader_parameter("wind_dir", _wind_dir)
	_water_mat.set_shader_parameter("wind_power", Nature.wind_power)
	_water_mat.set_shader_parameter("wave_time", _time)
	_water_mat.set_shader_parameter("waves", Waves.params())
	# Sea, sky and drifting banks share one fog colour, so there is no hard line at the horizon
	var mist := Color(0.64, 0.70, 0.76).lerp(Color(0.72, 0.56, 0.50), dusk).lerp(Color(0.10, 0.14, 0.16), night)
	var thick := smoothstep(0.0, 0.7, _weather.fog)
	_env.fog_light_color = horizon.lerp(mist, thick)
	_env.fog_density = lerpf(0.0009, 0.004, storm) + _weather.fog * _weather.fog * 0.007
	if _kingdom != null and bool(_kingdom.build_mode):
		_env.fog_density *= 0.25  # keep the far shore clear from up high
	_sky_mat.set_shader_parameter("mist_color", horizon.lerp(mist, thick))
	_fog_banks.update(_last_delta, _ship.position, Nature.wind(), _weather.fog, mist)
	_sky_mat.set_shader_parameter("cloudiness", _weather.cloud)
	_sky_mat.set_shader_parameter("mist", _weather.fog)
	_sky_mat.set_shader_parameter("rainbow", _weather.rainbow * (1.0 - night))
	_env.ambient_light_color = zenith.lerp(Color.WHITE, 0.45).lerp(Color(0.3, 0.42, 0.7), night)
	_env.ambient_light_energy = lerpf(lerpf(0.7, 0.95, night), 0.4, storm) + flash
	_sun.look_at_from_position(dir * 10.0, Vector3.ZERO)
	_sun.light_color = light
	_sun.light_energy = lerpf(lerpf(1.3, 0.65, night), 0.1, storm) * (1.0 - 0.4 * _weather.cloud * _weather.cloud - 0.3 * _weather.fog) + flash * 2.0

func _noise(frequency: float, as_normal: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.frequency = frequency
	noise.fractal_octaves = 3 if _mobile else 4
	var tex := NoiseTexture2D.new()
	var sz := 256 if _mobile else 512
	tex.width = sz
	tex.height = sz
	tex.seamless = true
	tex.as_normal_map = as_normal
	tex.bump_strength = 6.0
	tex.noise = noise
	return tex

# Dense grid near the ship, larger triangles far away (fast PackedArray build — zero SurfaceTool overhead!)
func _water_mesh() -> ArrayMesh:
	var coords: Array[float] = [0.0]
	var x := 0.0
	var step := CELL
	while x < _water_far:
		if x > 88.0:
			step *= 1.135
		x += step
		coords.append(x)
		coords.push_front(-x)
	var n := coords.size()
	var vcount := n * n
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(vcount)
	norms.resize(vcount)
	norms.fill(Vector3.UP)
	var vi := 0
	for z in coords:
		for cx in coords:
			verts[vi] = Vector3(cx, 0.0, z)
			vi += 1
	var icount := (n - 1) * (n - 1) * 6
	var indices := PackedInt32Array()
	indices.resize(icount)
	var ii := 0
	for j in n - 1:
		var row := j * n
		for i in n - 1:
			var v := row + i
			indices[ii] = v
			indices[ii + 1] = v + 1
			indices[ii + 2] = v + n
			indices[ii + 3] = v + 1
			indices[ii + 4] = v + n + 1
			indices[ii + 5] = v + n
			ii += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _setup_water() -> void:
	_water_mat.shader = preload("res://shaders/water.gdshader")
	_water_mat.set_shader_parameter("ripple_normal", _noise(0.018, true))
	_water_mat.set_shader_parameter("foam_noise", _noise(0.03, false))
	_water = MeshInstance3D.new()
	# Water mesh is built once cleanly in set_quality() at the active CELL size!
	_water.material_override = _water_mat
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water.extra_cull_margin = 8.0
	add_child(_water)
