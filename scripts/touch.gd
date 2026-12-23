extends Control
# Android controls: left thumb joystick, right side buttons (incl. Spyglass & Lantern), drag to look, pinch to zoom.

const STICK_RADIUS := 110.0
const ACTIONS := ["turn_left", "turn_right", "sail_up", "sail_down"]

signal pressed(key: int)

var camera: Node3D
var can_use := false
var menu_open := false
var chart_open := false
var ashore := false

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick := Vector2.ZERO
var _look := {}  # finger -> position

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# [key, label, centre, radius]
func _buttons() -> Array:
	if menu_open:
		return []
	var w := size.x
	var h := size.y
	if chart_open:
		return [[KEY_M, "CLOSE", Vector2(w - 90, 80), 60.0]]
	var out := [
		[KEY_ESCAPE, "MENU", Vector2(w - 64, 58), 42.0],
		[KEY_M, "MAP", Vector2(w - 156, 58), 42.0],
		[KEY_C, "1ST", Vector2(w - 248, 58), 42.0],
		[KEY_Q, "SPY", Vector2(w - 340, 58), 42.0],
		[KEY_V, "SWAP", Vector2(w - 432, 58), 42.0],
		[KEY_0, "SKY", Vector2(w - 524, 58), 42.0],
		[KEY_T, "TIME", Vector2(w - 616, 58), 42.0],
		[KEY_L if ashore else KEY_X, "LIGHT" if ashore else "ANCHOR", Vector2(w - 280, h - 90), 58.0],
		[KEY_F, "SAIL", Vector2(w - 420, h - 90), 58.0]]
	if can_use:
		out.append([KEY_E, "USE", Vector2(w - 118, h - 146), 82.0])
	return out

func _process(_delta: float) -> void:
	if menu_open or chart_open:
		release()
	queue_redraw()

func release() -> void:
	if _stick_finger >= 0 or not _look.is_empty():
		_stick_finger = -1
		_look.clear()
		_set_stick(Vector2.ZERO)

func _set_stick(value: Vector2) -> void:
	_stick = value
	var amounts := [-value.x, value.x, -value.y, value.y]
	for i in 4:
		if amounts[i] > 0.0:
			Input.action_press(ACTIONS[i], amounts[i])
		else:
			Input.action_release(ACTIONS[i])

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var at: Vector2 = make_input_local(event).position
		if not event.pressed:
			if event.index == _stick_finger:
				_stick_finger = -1
				_set_stick(Vector2.ZERO)
			_look.erase(event.index)
			return
		for button in _buttons():
			if at.distance_to(button[2]) <= button[3]:
				pressed.emit(button[0])
				return
		if menu_open or chart_open:
			return
		if at.x < size.x * 0.4 and at.y > size.y * 0.35 and _stick_finger < 0:
			_stick_finger = event.index
			_stick_origin = at
		else:
			_look[event.index] = at
	elif event is InputEventScreenDrag:
		var at: Vector2 = make_input_local(event).position
		if event.index == _stick_finger:
			var v := (at - _stick_origin) / STICK_RADIUS
			# Small dead zone, so steering does not also trim the sails
			_set_stick(Vector2(v.x if absf(v.x) > 0.25 else 0.0, v.y if absf(v.y) > 0.25 else 0.0).limit_length())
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
	var icons := {
		KEY_ESCAPE: "menu", KEY_M: "map", KEY_C: "eye", KEY_Q: "spyglass", KEY_V: "swap", KEY_0: "cloud",
		KEY_T: "moon", KEY_X: "anchor", KEY_L: "lantern", KEY_F: "sail", KEY_E: "use"
	}
	for button in _buttons():
		draw_circle(button[2], button[3], Color(0.02, 0.05, 0.1, 0.44))
		draw_arc(button[2], button[3], 0, TAU, 40, Color(1, 0.85, 0.5, 0.82), 2.0)
		Icons.draw(self, "close" if chart_open else icons[button[0]], button[2], button[3] * 0.52)
	if menu_open or chart_open:
		return
	var origin := _stick_origin if _stick_finger >= 0 else Vector2(170, size.y - 170)
	draw_circle(origin, STICK_RADIUS, Color(0, 0, 0, 0.25))
	draw_arc(origin, STICK_RADIUS, 0, TAU, 48, Color(1, 0.85, 0.5, 0.6), 3.0)
	draw_circle(origin + _stick * STICK_RADIUS, 44, Color(1, 0.9, 0.65, 0.65))
