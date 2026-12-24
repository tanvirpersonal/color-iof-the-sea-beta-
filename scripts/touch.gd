extends Control
# Android controls: left thumb joystick, right side buttons (safe-area & aspect-ratio aware across all phones/tablets),
# drag to look, pinch to zoom, and dirty-only redrawing so idle touch UI costs 0 CPU/GPU per frame.

const STICK_RADIUS := 106.0
const ACTIONS := ["turn_left", "turn_right", "sail_up", "sail_down"]

signal pressed(key: int)

var camera: Node3D
var can_use := false
var menu_open := false
var chart_open := false
var ashore := false
var build_mode := false
var combat_mode := "helm"  # "helm", "cannon", "walk"
var weapon := 0

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick := Vector2.ZERO
var _look := {}  # finger -> position
var _prev_state := []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _safe_margins() -> Vector2:
	# Respect Android camera punch-holes, notches, and rounded display corners
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0 or size.x <= 0.0:
		return Vector2.ZERO
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector2.ZERO
	var sx := size.x / float(win.x)
	var left_pad := clampf(float(safe.position.x) * sx, 0.0, 72.0)
	var right_pad := clampf(float(win.x - (safe.position.x + safe.size.x)) * sx, 0.0, 72.0)
	return Vector2(left_pad, right_pad)

# [key, label, centre, radius]
func _buttons() -> Array:
	if menu_open:
		return []
	var margins := _safe_margins()
	var w := size.x - margins.y
	var h := size.y
	if chart_open:
		return [[KEY_M, "CLOSE", Vector2(w - 86, 76), 56.0]]
	# Compact spacing automatically adapts on narrower 16:9 phones so top buttons never collide with HUD chips
	var avail := maxf(w - 490.0, 420.0)
	var step := clampf(avail / 7.0, 68.0, 88.0)
	var r_top := clampf(step * 0.46, 31.0, 40.0)
	var x0 := w - r_top - 18.0
	var out := [
		[KEY_ESCAPE, "MENU", Vector2(x0, 56), r_top],
		[KEY_M, "MAP", Vector2(x0 - step, 56), r_top],
		[KEY_C, "1ST", Vector2(x0 - step * 2.0, 56), r_top],
		[KEY_Q, "SPY", Vector2(x0 - step * 3.0, 56), r_top],
		[KEY_N if ashore else KEY_V, "BUILD" if ashore else "SWAP", Vector2(x0 - step * 4.0, 56), r_top],
		[KEY_0, "SKY", Vector2(x0 - step * 5.0, 56), r_top],
		[KEY_T, "TIME", Vector2(x0 - step * 6.0, 56), r_top],
		[KEY_L if ashore else KEY_X, "LIGHT" if ashore else "ANCHOR", Vector2(w - 268, h - 88), 50.0],
		[KEY_F, "SAIL", Vector2(w - 388, h - 88), 50.0],
		[KEY_SPACE, "PLACE" if build_mode else "FIRE", Vector2(w - 112, h - 278 if can_use else h - 142), 46.0]]
	if build_mode:
		out.append([KEY_R, "ROT", Vector2(w - 246, h - 210), 48.0])
		out.append([KEY_Z, "NEXT", Vector2(w - 360, h - 210), 46.0])
		out.append([KEY_B, "DONE", Vector2(w - 246, h - 322), 48.0])
	elif combat_mode == "walk" or ashore:
		out.append([KEY_K, "WEAP", Vector2(w - 246, h - 210), 48.0])
		out.append([KEY_H, "HEAL", Vector2(w - 360, h - 210), 46.0])
		if weapon != 0:
			out.append([KEY_G, "AIM", Vector2(w - 246, h - 322), 48.0])
	if can_use:
		out.append([KEY_E, "USE", Vector2(w - 112, h - 132), 70.0])
	return out

func _process(_delta: float) -> void:
	if menu_open or chart_open:
		release()
	var st := [can_use, menu_open, chart_open, ashore, build_mode, combat_mode, weapon, _stick_finger, _stick]
	if st != _prev_state:
		_prev_state = st
		queue_redraw()

func release() -> void:
	if _stick_finger >= 0 or not _look.is_empty():
		_stick_finger = -1
		_look.clear()
		_set_stick(Vector2.ZERO)

func _set_stick(value: Vector2) -> void:
	if _stick == value:
		return
	_stick = value
	var amounts := [-value.x, value.x, -value.y, value.y]
	for i in 4:
		if amounts[i] > 0.0:
			Input.action_press(ACTIONS[i], amounts[i])
		else:
			Input.action_release(ACTIONS[i])
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var at: Vector2 = make_input_local(event).position
		if not event.pressed:
			if event.index == _stick_finger:
				_stick_finger = -1
				_set_stick(Vector2.ZERO)
				queue_redraw()
			_look.erase(event.index)
			return
		for button in _buttons():
			if at.distance_to(button[2]) <= button[3] * 1.12:
				pressed.emit(button[0])
				return
		if menu_open or chart_open:
			return
		if at.x < size.x * 0.42 and at.y > size.y * 0.32 and _stick_finger < 0:
			_stick_finger = event.index
			_stick_origin = at
			queue_redraw()
		else:
			_look[event.index] = at
	elif event is InputEventScreenDrag:
		var at: Vector2 = make_input_local(event).position
		if event.index == _stick_finger:
			var v := (at - _stick_origin) / STICK_RADIUS
			# Small dead zone, so steering does not also trim the sails
			_set_stick(Vector2(v.x if absf(v.x) > 0.22 else 0.0, v.y if absf(v.y) > 0.22 else 0.0).limit_length())
		elif _look.has(event.index):
			var old: Vector2 = _look[event.index]
			_look[event.index] = at
			if _look.size() == 1:
				camera.look(at - old)
			else:
				for other in _look:
					if other != event.index:
						var p: Vector2 = _look[other]
						camera.zoom((old.distance_to(p) - at.distance_to(p)) / 40.0)
						break

func _draw() -> void:
	var fire_icon := "repair" if build_mode else ("cannon" if combat_mode in ["helm", "cannon"] else ("rifle" if weapon == 2 else "sword"))
	var icons := {
		KEY_ESCAPE: "menu", KEY_M: "map", KEY_C: "eye", KEY_Q: "spyglass", KEY_V: "swap", KEY_0: "cloud",
		KEY_T: "moon", KEY_X: "anchor", KEY_L: "lantern", KEY_F: "sail", KEY_E: "use",
		KEY_SPACE: fire_icon, KEY_K: "rifle" if weapon == 1 else "sword", KEY_G: "aim", KEY_H: "heart",
		KEY_N: "repair", KEY_R: "swap", KEY_Z: "chest", KEY_B: "close",
	}
	for button in _buttons():
		# The fire button is plain white with a dark icon
		var fire: bool = button[0] == KEY_SPACE
		draw_circle(button[2], button[3], Color(1, 1, 1, 0.92) if fire else Color(0.02, 0.05, 0.1, 0.44))
		draw_arc(button[2], button[3], 0, TAU, 32, Color.WHITE if fire else Color(1, 0.85, 0.5, 0.82), 2.0)
		Icons.draw(self, "close" if chart_open else icons[button[0]], button[2], button[3] * 0.52,
			Color(0.08, 0.1, 0.14) if fire else Color.WHITE)
	if menu_open or chart_open:
		return
	var margins := _safe_margins()
	var origin := _stick_origin if _stick_finger >= 0 else Vector2(162.0 + margins.x, size.y - 162.0)
	draw_circle(origin, STICK_RADIUS, Color(0, 0, 0, 0.25))
	draw_arc(origin, STICK_RADIUS, 0, TAU, 36, Color(1, 0.85, 0.5, 0.6), 3.0)
	draw_circle(origin + _stick * STICK_RADIUS, 42, Color(1, 0.9, 0.65, 0.65))
