extends Control
# Sailing screen: compass, wind and speed, time and weather, little map, next place, hull, sail, gold.

var main: Node
var _icon := ""
var _usable := false
var _pulse := 0.0
var _hurt := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

var _note := ""

func pulse(hurt: bool, text: String) -> void:
	_note = text
	_pulse = 3.0
	_hurt = hurt

func set_prompt(text: String, usable: bool) -> void:
	_usable = usable
	_icon = ""
	for pair in [["wheel", "wheel"], ["sails", "sail"], ["anchor", "anchor"], ["chart", "map"], ["ashore", "down"],
			["row back", "boat"], ["chest", "chest"], ["search", "chest"], ["harbour", "coin"], ["Gangway", "down"]]:
		if text.contains(pair[0]):
			_icon = pair[1]
			break

func _process(delta: float) -> void:
	_pulse = maxf(_pulse - delta, 0.0)
	queue_redraw()

func _bar(at: Vector2, icon: String, value: float, col: Color) -> void:
	Icons.draw(self, icon, at, 13.0)
	draw_line(at + Vector2(24, 0), at + Vector2(174, 0), Color(0, 0, 0, 0.35), 8.0)
	draw_line(at + Vector2(24, 0), at + Vector2(24 + 150 * clampf(value, 0.0, 1.0), 0), col, 8.0)

const CHIP := Color(0.06, 0.08, 0.12, 0.62)
const GOLD := Color(0.85, 0.68, 0.36)
const RANGE := 420.0  # metres from the ship to the rim of the little map

func _chip(rect: Rect2, fill := CHIP) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(10)
	draw_style_box(box, rect)

func _text(at: Vector2, text: String, px: int, col := Color.WHITE, centred := false) -> void:
	var font := ThemeDB.fallback_font
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

# North stays up; the needle points where the bow does
func _compass(mid: Vector2, heading: float) -> void:
	draw_circle(mid, 50.0, CHIP)
	draw_arc(mid, 50.0, 0, TAU, 64, GOLD, 3.0, true)
	for i in 8:
		var d := Vector2.UP.rotated(i * PI / 4.0)
		var reach := 34.0 if i % 2 == 0 else 22.0
		draw_colored_polygon(PackedVector2Array([mid + d * reach, mid + d.orthogonal() * 5.0, mid - d.orthogonal() * 5.0]), Color(GOLD, 0.65))
	var bow := Vector2(-sin(heading), -cos(heading))
	draw_colored_polygon(PackedVector2Array([mid + bow * 38.0, mid + bow.orthogonal() * 7.0, mid - bow.orthogonal() * 7.0]), Color.WHITE)
	draw_colored_polygon(PackedVector2Array([mid - bow * 38.0, mid - bow.orthogonal() * 7.0, mid + bow.orthogonal() * 7.0]), Color(0.12, 0.12, 0.15))
	for pair in [["N", Vector2.UP], ["E", Vector2.RIGHT], ["S", Vector2.DOWN], ["W", Vector2.LEFT]]:
		var at: Vector2 = mid + pair[1] * 52.0
		draw_circle(at, 10.0, Color(0.06, 0.08, 0.12, 0.9))
		_text(at + Vector2(0, 6), pair[0], 16, Color.WHITE, true)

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
	var sky: String = main._weather.state
	_chip(Rect2(at + Vector2(0, 56), Vector2(150, 36)))
	draw_circle(at + Vector2(20, 76), 7.0, Color(0.85, 0.88, 0.92))
	draw_circle(at + Vector2(30, 72), 9.0, Color(0.85, 0.88, 0.92))
	if storm > 0.25:
		for x in [18.0, 26.0, 34.0]:
			draw_line(at + Vector2(x, 82), at + Vector2(x - 3, 88), Color(0.55, 0.75, 1.0), 2.0)
	_text(at + Vector2(50, 80), sky, 16)

func _minimap(mid: Vector2, ship, places: Array, target: Dictionary) -> void:
	var r := 78.0
	draw_circle(mid, r, Color(0.05, 0.26, 0.34, 0.88))
	for data in places:
		var rel := Vector2(data.pos.x - ship.position.x, data.pos.z - ship.position.z) * (r / RANGE)
		var size_ := maxf(data.radius * r / RANGE, 3.0)
		if rel.length() + size_ > r:
			continue
		var shore := PackedVector2Array()
		var land := PackedVector2Array()
		if data.kind == "derelict":
			draw_circle(mid + rel, 3.0, Color(0.7, 0.7, 0.75))
			continue
		for c in main._islands.outline(data):
			shore.append(mid + rel + c * (r / RANGE))
			land.append(mid + rel + c * (r / RANGE) * 0.65)
		draw_colored_polygon(shore, Color(0.82, 0.74, 0.5))
		draw_colored_polygon(land, Color(0.27, 0.5, 0.22))
	if target:
		var to := Vector2(target.pos.x - ship.position.x, target.pos.z - ship.position.z) * (r / RANGE)
		var mark := mid + to.limit_length(r - 10.0)
		draw_line(mid, mark, Color(1, 1, 1, 0.35), 1.5, true)
		draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -9), mark + Vector2(9, 0), mark + Vector2(0, 9), mark + Vector2(-9, 0)]), Color(1, 0.82, 0.25))
	var bow := Vector2(-sin(ship.heading), -cos(ship.heading))
	draw_colored_polygon(PackedVector2Array([mid + bow * 13.0, mid - bow * 8.0 + bow.orthogonal() * 8.0, mid - bow * 8.0 - bow.orthogonal() * 8.0]), Color.WHITE)
	draw_arc(mid, r, 0, TAU, 80, GOLD, 4.0, true)
	draw_circle(mid + Vector2(0, -r), 11.0, Color(0.06, 0.08, 0.12, 0.95))
	_text(mid + Vector2(0, -r + 6), "N", 16, Color.WHITE, true)

func _tag(mid: Vector2, ship, target: Dictionary) -> void:
	var title: String = target.name
	var far: float = Vector2(target.pos.x - ship.position.x, target.pos.z - ship.position.z).length()
	var wide := maxf(ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 56.0, 150.0)
	var left := minf(mid.x - wide / 2.0, size.x - wide - 10.0)
	_chip(Rect2(left, mid.y, wide, 52), Color(0.88, 0.75, 0.52, 0.93))
	var ink := Color(0.2, 0.13, 0.06)
	Icons.draw(self, "star", Vector2(left + 22, mid.y + 18), 9.0, ink)
	_text(Vector2(left + 40, mid.y + 24), title, 18, ink)
	_text(Vector2(left + 40, mid.y + 44), "%.1f km" % (far / 1000.0) if far >= 1000.0 else "%d m" % int(far), 15, ink)

func _key_hints() -> void:
	var rows := [["W  S", "Sails up / down"], ["A  D", "Turn"], ["Drag", "Look around"], ["E", "Interact"]]
	for i in rows.size():
		var at := Vector2(28, size.y - 150 + i * 34)
		_chip(Rect2(at, Vector2(230, 28)))
		_text(at + Vector2(12, 20), rows[i][0], 15, GOLD)
		_text(at + Vector2(70, 20), rows[i][1], 15)

func _draw() -> void:
	if main == null or main._ui.is_open():
		return
	var ship = main._ship
	var game: Game = main._adventure.game
	var touch: bool = main._ui.touch
	_compass(Vector2(78, 78), ship.heading)
	_speeds(Vector2(146, 38), ship)
	_bar(Vector2(34, 164), "hull", game.data.hp / game.max_hull(), Color(0.95, 0.4, 0.35))
	_bar(Vector2(34, 194), "sail", ship.sail, Color(0.95, 0.88, 0.65))
	Icons.draw(self, "coin", Vector2(34, 224), 12.0, Color(1, 0.8, 0.25))
	_text(Vector2(58, 231), str(int(game.data.gold)), 20, Color(1, 0.9, 0.6))
	if ship.anchored:
		Icons.draw(self, "anchor", Vector2(34, 258), 14.0)
	# Point to the nearest place not yet discovered, or home to port
	var places: Array = main._adventure.nearby(3)
	var target := {}
	for data in places:
		if not game.data.found.has(Game.key_text(data.key)) and (target.is_empty() or data.pos.distance_to(ship.position) < target.pos.distance_to(ship.position)):
			target = data
	if target.is_empty():
		for data in places:
			if data.kind == "port":
				target = data
	# Touch buttons take the top and bottom right, so things move to make room
	_sky_chips(Vector2(316, 30) if touch else Vector2(size.x - 170, 28))
	var map_mid := Vector2(size.x - 100, 215) if touch else Vector2(size.x - 108, size.y - 108)
	_minimap(map_mid, ship, places, target)
	if target:
		_tag(Vector2(size.x - 110, 315 if touch else 140), ship, target)
	if not touch:
		_key_hints()
	if _icon:
		var at := Vector2(size.x / 2.0, size.y - 72)
		draw_circle(at, 34.0, Color(0.02, 0.05, 0.1, 0.45))
		Icons.draw(self, _icon, at, 19.0, Color.WHITE if _usable else Color(1, 1, 1, 0.45))
		if _usable and not main._ui.touch:
			_text(at + Vector2(-6, 56), "E", 18, Color(1, 1, 1, 0.8))
	if _pulse > 0.0:
		var fade := minf(_pulse, 1.0)
		if _hurt:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.9, 0.1, 0.05, fade * 0.25))
		# A small note near the top says what happened
		var wide := ThemeDB.fallback_font.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 28.0
		_chip(Rect2(size.x / 2.0 - wide / 2.0, 24, wide, 32), Color(CHIP, CHIP.a * fade))
		_text(Vector2(size.x / 2.0, 46), _note, 16, Color(1, 0.92, 0.7, fade), true)
