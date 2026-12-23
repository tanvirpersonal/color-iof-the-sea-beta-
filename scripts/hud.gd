extends Control
# Sailing & ashore HUD: compass (N/wind/current/target), wind & speed, time & weather,
# minimap, lookout/voyage/waypoint tag, context prompt pill, ashore tracker, and brass spyglass lens.

var main: Node
var _icon := ""
var _prompt_text := ""
var _usable := false
var _pulse := 0.0
var _hurt_flash := 0.0
var _note := ""
var _stats := false  # performance read-out: F3, or tap with three fingers

func _input(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3) or (event is InputEventScreenTouch and event.pressed and event.index == 2):
		_stats = not _stats
var _t := 0.0
var _spy_info := {}  # {name, subtitle, dist, progress, discovered}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func pulse(hurt: bool, text: String) -> void:
	_note = text
	_pulse = 3.6
	if hurt:
		_hurt_flash = 0.55

func set_prompt(text: String, usable: bool) -> void:
	_usable = usable
	_prompt_text = text
	_icon = ""
	for pair in [["wheel", "wheel"], ["sails", "sail"], ["anchor", "anchor"], ["chart", "map"], ["map table", "map"], ["ashore", "down"],
			["row back", "boat"], ["chest", "chest"], ["search", "chest"], ["salvage", "chest"], ["haul", "chest"],
			["bell", "coin"], ["harbour", "coin"], ["Gangway", "down"]]:
		if text.contains(pair[0]):
			_icon = pair[1]
			break

func set_spyglass_target(info: Dictionary) -> void:
	_spy_info = info

func _process(delta: float) -> void:
	_t += delta
	_pulse = maxf(_pulse - delta, 0.0)
	_hurt_flash = maxf(_hurt_flash - delta, 0.0)
	queue_redraw()

func _bar(at: Vector2, icon: String, value: float, col: Color, icon_col := Color.WHITE) -> void:
	Icons.draw(self, icon, at, 13.0, icon_col)
	draw_line(at + Vector2(24, 0), at + Vector2(174, 0), Color(0, 0, 0, 0.42), 8.0)
	draw_line(at + Vector2(24, 0), at + Vector2(24 + 150 * clampf(value, 0.0, 1.0), 0), col, 8.0)

const CHIP := Color(0.06, 0.08, 0.12, 0.66)
const GOLD := Color(0.88, 0.70, 0.36)
const RED := Color(0.88, 0.24, 0.20)
const RANGE := 420.0  # metres from the ship to the rim of the little map

func _chip(rect: Rect2, fill := CHIP, border := Color(GOLD, 0.35)) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	draw_style_box(box, rect)

func _text(at: Vector2, text: String, px: int, col := Color.WHITE, centred := false) -> void:
	var font := ThemeDB.fallback_font
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

# North stays up; red N, white wind tick, blue current tick, gold star / red waypoint tick on rim
func _compass(mid: Vector2, ship, target: Dictionary, has_custom: bool) -> void:
	var heading: float = ship.heading
	draw_circle(mid, 50.0, CHIP)
	draw_arc(mid, 50.0, 0, TAU, 64, GOLD, 3.0, true)
	for i in 8:
		var d := Vector2.UP.rotated(i * PI / 4.0)
		var reach := 34.0 if i % 2 == 0 else 22.0
		var col := Color(RED, 0.85) if i == 0 else Color(GOLD, 0.65)
		draw_colored_polygon(PackedVector2Array([mid + d * reach, mid + d.orthogonal() * 5.0, mid - d.orthogonal() * 5.0]), col)

	# White wind direction pip & blue ocean current pip on rim
	var w := Nature.wind()
	var wd := Vector2(w.x, w.z).normalized()
	draw_circle(mid + wd * 44.0, 4.0, Color(0.95, 0.98, 1.0, 0.9))
	var cur := Nature.current(ship.position)
	if cur.length_squared() > 0.01:
		var cd := Vector2(cur.x, cur.z).normalized()
		draw_circle(mid + cd * 44.0, 4.0, Color(0.32, 0.72, 1.0, 0.9))

	# Target bearing marker on rim (gold star or crimson pin)
	if not target.is_empty():
		var rel := Vector2(target.pos.x - ship.position.x, target.pos.z - ship.position.z)
		if rel.length() > 1.0:
			var td := rel.normalized()
			Icons.draw(self, "pin" if has_custom else "star", mid + td * 44.0, 6.5, RED if has_custom else Color(1.0, 0.86, 0.30))

	var bow := Vector2(-sin(heading), -cos(heading))
	draw_colored_polygon(PackedVector2Array([mid + bow * 37.0, mid + bow.orthogonal() * 6.5, mid - bow.orthogonal() * 6.5]), Color.WHITE)
	draw_colored_polygon(PackedVector2Array([mid - bow * 37.0, mid - bow.orthogonal() * 6.5, mid + bow.orthogonal() * 6.5]), Color(0.12, 0.12, 0.15))
	for pair in [["N", Vector2.UP], ["E", Vector2.RIGHT], ["S", Vector2.DOWN], ["W", Vector2.LEFT]]:
		var at: Vector2 = mid + pair[1] * 52.0
		draw_circle(at, 10.0, Color(0.06, 0.08, 0.12, 0.92))
		_text(at + Vector2(0, 6), pair[0], 15, RED if pair[0] == "N" else Color.WHITE, true)

# Wind (arrow shows where it blows compared with the bow) and the ship's speed
func _speeds(at: Vector2, ship) -> void:
	_chip(Rect2(at, Vector2(150, 78)))
	var wind := Nature.wind()
	var off := angle_difference(atan2(wind.x, wind.z), atan2(-sin(ship.heading), -cos(ship.heading)))
	var d := Vector2.UP.rotated(off)
	var mid := at + Vector2(28, 21)
	draw_line(mid - d * 13.0, mid + d * 6.0, Color.WHITE, 3.0, true)
	draw_colored_polygon(PackedVector2Array([mid + d * 15.0, mid + d * 3.0 + d.orthogonal() * 7.0, mid + d * 3.0 - d.orthogonal() * 7.0]), Color.WHITE)
	_text(at + Vector2(56, 28), "%d kn" % roundi(Nature.wind_power * 30.0), 20)
	draw_line(at + Vector2(10, 39), at + Vector2(140, 39), Color(1, 1, 1, 0.2), 1.0)
	Icons.draw(self, "sail", at + Vector2(28, 58), 13.0)
	_text(at + Vector2(56, 65), "%.1f kn" % (absf(ship.speed) * 1.94), 20)

func _sky_chips(at: Vector2) -> void:
	var hour := Nature.clock * 24.0
	var part := "Night"
	if hour >= 5.0 and hour < 8.0:
		part = "Sunrise"
	elif hour >= 8.0 and hour < 16.5:
		part = "Day"
	elif hour >= 16.5 and hour < 19.5:
		part = "Sunset"
	_chip(Rect2(at, Vector2(150, 48)))
	draw_circle(at + Vector2(26, 24), 10.0, Color(0.8, 0.85, 1.0) if part == "Night" else Color(1, 0.8, 0.2))
	_text(at + Vector2(50, 21), part, 16)
	_text(at + Vector2(50, 40), "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)], 16)
	var storm: float = main._weather.storm
	var sky: String = main._weather.title()
	_chip(Rect2(at + Vector2(0, 56), Vector2(150, 36)))
	draw_circle(at + Vector2(20, 76), 7.0, Color(0.85, 0.88, 0.92))
	draw_circle(at + Vector2(30, 72), 9.0, Color(0.85, 0.88, 0.92))
	if storm > 0.25:
		for x in [18.0, 26.0, 34.0]:
			draw_line(at + Vector2(x, 82), at + Vector2(x - 3, 88), Color(0.55, 0.75, 1.0), 2.0)
	_text(at + Vector2(50, 80), sky, 16)

func _minimap(mid: Vector2, ship, places: Array, target: Dictionary, has_custom: bool) -> void:
	var r := 78.0
	draw_circle(mid, r, Color(0.05, 0.26, 0.34, 0.88))
	for data in places:
		var rel := Vector2(data.pos.x - ship.position.x, data.pos.z - ship.position.z) * (r / RANGE)
		var size_ := maxf(data.radius * r / RANGE, 3.0)
		if rel.length() + size_ > r:
			continue
		if data.kind == "derelict":
			draw_circle(mid + rel, 3.2, Color(0.55, 0.92, 0.84))
			continue
		var shore := PackedVector2Array()
		var land := PackedVector2Array()
		for c in main._islands.outline(data):
			shore.append(mid + rel + c * (r / RANGE))
			land.append(mid + rel + c * (r / RANGE) * 0.65)
		draw_colored_polygon(shore, Color(0.82, 0.74, 0.5))
		draw_colored_polygon(land, Color(0.27, 0.5, 0.22))
	if not target.is_empty():
		var to := Vector2(target.pos.x - ship.position.x, target.pos.z - ship.position.z) * (r / RANGE)
		var mark := mid + to.limit_length(r - 10.0)
		var col := RED if has_custom else Color(1, 0.82, 0.25)
		draw_line(mid, mark, Color(col, 0.5), 1.8, true)
		draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -8), mark + Vector2(8, 0), mark + Vector2(0, 8), mark + Vector2(-8, 0)]), col)
	var bow := Vector2(-sin(ship.heading), -cos(ship.heading))
	draw_colored_polygon(PackedVector2Array([mid + bow * 13.0, mid - bow * 8.0 + bow.orthogonal() * 8.0, mid - bow * 8.0 - bow.orthogonal() * 8.0]), Color.WHITE)
	draw_arc(mid, r, 0, TAU, 80, GOLD, 4.0, true)
	draw_circle(mid + Vector2(0, -r), 11.0, Color(0.06, 0.08, 0.12, 0.95))
	_text(mid + Vector2(0, -r + 6), "N", 15, RED, true)

func _tag(mid: Vector2, ship, target: Dictionary, kind_label: String, is_custom: bool) -> void:
	var title: String = target.name
	var far: float = Vector2(target.pos.x - ship.position.x, target.pos.z - ship.position.z).length()
	var sub := "%.1f km" % (far / 1000.0) if far >= 1000.0 else "%d m" % int(far)
	if kind_label != "":
		sub += "  ·  " + kind_label
	var wide := maxf(
		maxf(ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x,
			ThemeDB.fallback_font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x) + 56.0,
		168.0
	)
	var left := minf(mid.x - wide / 2.0, size.x - wide - 12.0)
	var bg := Color(0.92, 0.78, 0.56, 0.94) if not is_custom else Color(0.95, 0.82, 0.68, 0.95)
	_chip(Rect2(left, mid.y, wide, 54), bg, Color(RED, 0.85) if is_custom else Color(0.35, 0.22, 0.08, 0.7))
	var ink := Color(0.18, 0.11, 0.05)
	Icons.draw(self, "pin" if is_custom else "star", Vector2(left + 22, mid.y + 20), 9.0, RED if is_custom else ink)
	_text(Vector2(left + 40, mid.y + 24), title, 17, ink)
	_text(Vector2(left + 40, mid.y + 44), sub, 14, Color(0.32, 0.18, 0.08))

func _key_hints() -> void:
	var rows: Array
	if main._adventure.ashore:
		rows = [["W A S D", "Walk  (Shift: Sprint)"], ["C", "Captain 1st-person"], ["E / L", "Interact / Lantern"], ["Q / M", "Spyglass / Chart"]]
	elif main._station == "helm":
		rows = [["W S / A D", "Sails / Steer"], ["C / E", "1st-person / Walk ship"], ["V / B", "Swap ship mode"], ["Q / M / X", "Spy / Chart / Anchor"]]
	else:
		rows = [["W A S D", "Walk decks & interior"], ["C / E", "1st-person / Interact"], ["V / B", "Swap ship mode"], ["Q / L / M", "Spy / Lantern / Chart"]]
	for i in rows.size():
		var at := Vector2(24, size.y - 152 + i * 33)
		_chip(Rect2(at, Vector2(268, 27)))
		_text(at + Vector2(12, 19), rows[i][0], 14, GOLD)
		_text(at + Vector2(104, 19), rows[i][1], 14)

func _draw_spyglass() -> void:
	var blend: float = main._camera.spy_blend()
	if blend <= 0.02:
		return
	var mid := size / 2.0
	var r := minf(size.x, size.y) * 0.42
	# Dark outer mask around circular brass spyglass aperture
	var dark := Color(0.02, 0.02, 0.03, 0.94 * blend)
	var segs := 64
	var outer := maxf(size.x, size.y) * 1.2
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := mid + Vector2(cos(a0), sin(a0)) * r
		var p1 := mid + Vector2(cos(a1), sin(a1)) * r
		var q0 := mid + Vector2(cos(a0), sin(a0)) * outer
		var q1 := mid + Vector2(cos(a1), sin(a1)) * outer
		draw_colored_polygon(PackedVector2Array([p0, p1, q1, q0]), dark)
	# Concentric brass rim & optical glass reflection
	draw_arc(mid, r, 0, TAU, 96, Color(0.55, 0.40, 0.16, blend), 14.0, true)
	draw_arc(mid, r - 6.0, 0, TAU, 96, Color(0.92, 0.76, 0.40, blend), 3.0, true)
	draw_arc(mid, r + 6.0, 0, TAU, 96, Color(0.24, 0.16, 0.07, blend), 3.0, true)
	# Fine optical crosshair ticks
	var tick_col := Color(1.0, 0.92, 0.72, 0.45 * blend)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(mid + d * 18.0, mid + d * 46.0, tick_col, 1.5, true)
	draw_arc(mid, 12.0, 0, TAU, 24, tick_col, 1.2, true)
	var top_pill := Rect2(mid.x - 135, mid.y - r + 14, 270, 26)
	_chip(top_pill, Color(0.06, 0.05, 0.04, 0.78 * blend), Color(GOLD, 0.65 * blend))
	_text(Vector2(mid.x, mid.y - r + 32), "BRASS SPYGLASS  (Q to lower)", 14, Color(0.98, 0.90, 0.68, blend), true)

	if not _spy_info.is_empty():
		var name_t: String = _spy_info.name
		var sub_t: String = "%s  ·  %d m" % [_spy_info.subtitle, int(_spy_info.dist)]
		if not _spy_info.discovered:
			sub_t += "  ·  Identifying..."
		var w := maxf(ThemeDB.fallback_font.get_string_size(name_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x,
			ThemeDB.fallback_font.get_string_size(sub_t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x) + 42.0
		var box := Rect2(mid.x - w / 2.0, mid.y + r - 84, w, 58)
		_chip(box, Color(0.08, 0.06, 0.04, 0.88 * blend), Color(GOLD, 0.85 * blend))
		_text(Vector2(mid.x, box.position.y + 24), name_t, 19, Color(1.0, 0.90, 0.60, blend), true)
		_text(Vector2(mid.x, box.position.y + 44), sub_t, 14, Color(0.90, 0.88, 0.82, blend), true)
		var prog: float = _spy_info.get("progress", 0.0)
		if not _spy_info.discovered and prog > 0.01:
			draw_line(Vector2(box.position.x + 14, box.end.y - 5), Vector2(box.position.x + 14 + (box.size.x - 28) * prog, box.end.y - 5), GOLD, 3.0)

func _draw() -> void:
	if main == null:
		return
	var menu_up: bool = main._ui.is_open()
	var touch: bool = main._ui.touch
	if _stats:
		var sc_pct := roundi(get_viewport().scaling_3d_scale * 100.0)
		var q_name: String = str(Quality.NAMES[main.quality])
		var line := "%d FPS  ·  %s (%d%% 3D)  ·  %d draws  ·  %dk tris" % [Engine.get_frames_per_second(),
			q_name, sc_pct,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
		var sy := 22.0 if menu_up else (142.0 if touch else 112.0)
		var sw := ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 22.0
		_chip(Rect2(size.x / 2.0 - sw / 2.0, sy - 16.0, sw, 24.0), Color(0.03, 0.06, 0.08, 0.72), Color(0.4, 0.85, 0.5, 0.45))
		_text(Vector2(size.x / 2.0, sy + 1.0), line, 13, Color(0.65, 1.0, 0.68), true)
	if menu_up:
		return
	var ship = main._ship
	var game: Game = main._adventure.game
	var spy_b: float = main._camera.spy_blend()

	if spy_b > 0.05:
		_draw_spyglass()
	if spy_b > 0.7:
		# Keep notification banner visible even while using spyglass
		_draw_pulse()
		return

	# Decide primary compass/lookout target: active voyage > custom chart waypoint > nearest undiscovered > Port Haven
	var places: Array = main._adventure.nearby(3)
	var target := {}
	var kind_label := ""
	var is_custom := false

	var mission_t: Dictionary = main._adventure.target()
	if not mission_t.is_empty():
		target = mission_t
		var m: Dictionary = game.data.mission
		kind_label = "%ds left" % int(m.time) if m.type == "race" else ("Storm run" if m.type == "storm" else "Voyage")
		is_custom = true
	elif game.data.waypoint.size() >= 2:
		var wp: Array = game.data.waypoint
		target = {"name": str(wp[2]) if wp.size() >= 3 else "Pinned Course", "pos": Vector3(float(wp[0]), 0, float(wp[1]))}
		kind_label = "Chart Pin"
		is_custom = true
	else:
		for data in places:
			if not game.data.found.has(Game.key_text(data.key)) and (target.is_empty() or data.pos.distance_to(ship.position) < target.pos.distance_to(ship.position)):
				target = data
				kind_label = "Uncharted"
		if target.is_empty():
			for data in places:
				if data.kind == "port":
					target = data
					kind_label = "Harbour"

	_compass(Vector2(78, 78), ship, target, is_custom)
	_speeds(Vector2(146, 38), ship)

	var hp_ratio: float = game.data.hp / game.max_hull()
	var hull_low := hp_ratio < 0.25
	var pulse_col := Color(1.0, 0.32, 0.28) if (hull_low and sin(_t * 6.0) > 0.0) else Color.WHITE
	_bar(Vector2(34, 164), "hull", hp_ratio, Color(0.95, 0.36, 0.32) if hull_low else Color(0.92, 0.45, 0.36), pulse_col)
	_bar(Vector2(34, 194), "sail", ship.sail, Color(0.95, 0.88, 0.65))
	Icons.draw(self, "coin", Vector2(34, 224), 12.0, Color(1, 0.8, 0.25))
	_text(Vector2(58, 231), str(int(game.data.gold)), 20, Color(1, 0.9, 0.6))
	if ship.anchored:
		Icons.draw(self, "anchor", Vector2(34, 258), 14.0, GOLD)
		_text(Vector2(58, 264), "Anchored", 15, GOLD)
	elif hull_low:
		_text(Vector2(24, 260), "Hull low — visit Port Haven or find timber", 14, Color(1.0, 0.56, 0.48))

	# Touch buttons take the top and bottom right, so things move to make room
	_sky_chips(Vector2(316, 30) if touch else Vector2(size.x - 170, 28))
	var map_mid := Vector2(size.x - 100, 215) if touch else Vector2(size.x - 108, size.y - 108)
	_minimap(map_mid, ship, places, target, is_custom)
	if not target.is_empty():
		_tag(Vector2(size.x - 110, 315 if touch else 138), ship, target, kind_label, is_custom)

	# Ashore exploration tracker OR Captain View / Ship Interior Deck indicator!
	var badge_y := 102.0 if touch else 66.0
	if main._adventure.ashore and not main._adventure.island.is_empty():
		var isl_name: String = main._adventure.island.name
		var exp_status: String = main._adventure.explore_status()
		var header := "%s  —  %s" % [isl_name, exp_status]
		if main._camera.first_person:
			header = "Captain View  ·  " + header
		var w := ThemeDB.fallback_font.get_string_size(header, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 36.0
		_chip(Rect2(size.x / 2.0 - w / 2.0, badge_y, w, 34), Color(0.10, 0.08, 0.05, 0.82), Color(GOLD, 0.7))
		_text(Vector2(size.x / 2.0, badge_y + 23.0), header, 16, Color(0.98, 0.90, 0.68), true)
	elif main._camera.first_person or main._station != "helm":
		var zone: String = ship.model.deck_zone_name(main._player.position)
		var prefix := "Captain View  ·  " if main._camera.first_person else "Aboard  ·  "
		var header := prefix + zone
		var w := ThemeDB.fallback_font.get_string_size(header, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 34.0
		_chip(Rect2(size.x / 2.0 - w / 2.0, badge_y, w, 32), Color(0.08, 0.07, 0.05, 0.78), Color(GOLD, 0.65))
		_text(Vector2(size.x / 2.0, badge_y + 21.0), header, 15, Color(0.98, 0.91, 0.70), true)

	# Subtle center dot in 1st-person Captain View so looking at interactables feels crisp
	if main._camera.first_person and spy_b < 0.1:
		draw_circle(size / 2.0, 2.5, Color(1.0, 0.95, 0.80, 0.65))

	if not touch:
		_key_hints()

	# Bottom-center action icon + crisp readable prompt text pill!
	if _icon != "" or _prompt_text != "":
		var at := Vector2(size.x / 2.0, size.y - 74)
		if _icon != "":
			draw_circle(at, 32.0, Color(0.04, 0.07, 0.12, 0.68))
			draw_arc(at, 32.0, 0, TAU, 36, Color(GOLD, 0.85 if _usable else 0.35), 2.0, true)
			Icons.draw(self, _icon, at, 18.0, Color.WHITE if _usable else Color(1, 1, 1, 0.45))
			if _usable and not touch:
				_text(at + Vector2(0, 52), "E", 16, Color(1, 0.92, 0.72, 0.9), true)
		if _prompt_text != "":
			var pw := ThemeDB.fallback_font.get_string_size(_prompt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 30.0
			var py := at.y - 68.0 if _icon != "" else size.y - 58.0
			_chip(Rect2(size.x / 2.0 - pw / 2.0, py, pw, 30), Color(0.06, 0.08, 0.12, 0.76))
			_text(Vector2(size.x / 2.0, py + 21), _prompt_text, 15, Color(0.98, 0.94, 0.84), true)

	_draw_pulse()

func _draw_pulse() -> void:
	if _hurt_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.1, 0.05, (_hurt_flash / 0.55) * 0.24))
	if _pulse <= 0.0:
		return
	var fade := minf(_pulse, 1.0)
	var wide := ThemeDB.fallback_font.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 34.0
	_chip(Rect2(size.x / 2.0 - wide / 2.0, 22, wide, 34), Color(CHIP, 0.85 * fade), Color(GOLD, 0.7 * fade))
	_text(Vector2(size.x / 2.0, 45), _note, 16, Color(1, 0.93, 0.72, fade), true)
