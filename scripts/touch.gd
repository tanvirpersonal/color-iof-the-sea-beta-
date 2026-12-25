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

const TOOLS := -100  # not a key: opens the tool bar
const TOUCH_JUMP := -101
const TOUCH_FIRE := -102
var tools_open := false
var use_icon := ""  # what the USE button does right now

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
	if build_mode:
		return []  # the build screen has its own buttons; the joystick and look stay
	var margins := _safe_margins()
	var w := size.x - margins.y
	var h := size.y
	if chart_open:
		return [[KEY_M, "CLOSE", Vector2(w - 86, 76), 56.0]]
	# Top right: only menu, map and a toggle for the rest
	var out := [
		[KEY_ESCAPE, "MENU", Vector2(w - 46, 46), 30.0],
		[KEY_M, "MAP", Vector2(w - 116, 46), 30.0],
		[TOOLS, "TOOLS", Vector2(w - 186, 46), 30.0]]
	if tools_open:  # a slim bar, like a weapon selector
		var tools := [[KEY_C, "1ST"], [KEY_Q, "SPY"], [KEY_0, "SKY"], [KEY_T, "TIME"]]
		if not ashore:
			tools.append([KEY_V, "SWAP"])
		for i in tools.size():
			out.append([tools[i][0], tools[i][1], Vector2(size.x * 0.5 + (i - 2) * 72.0, 114), 28.0])
	# Thumb cluster, bottom right
	if can_use:
		out.append([KEY_E, "USE", Vector2(w - 86, h - 96), 52.0])
	out.append([TOUCH_FIRE, "PLACE" if build_mode else "FIRE", Vector2(w - 82, h - 218), 42.0])
	if (combat_mode == "walk" or ashore) and not build_mode:
		out.append([TOUCH_JUMP, "JUMP", Vector2(w - 178, h - 176), 36.0])
	out.append([KEY_L if ashore else KEY_X, "LIGHT" if ashore else "ANCHOR", Vector2(w - 188, h - 62), 34.0])
	if not ashore:
		out.append([KEY_F, "SAIL", Vector2(w - 264, h - 62), 34.0])
	# Slot bar, bottom centre
	var slots := []
	if not ashore and not build_mode and combat_mode != "walk":
		slots = [[KEY_P, "HELM" if combat_mode == "cannon" else "CANNON"]]
		if combat_mode == "cannon":
			slots.append([KEY_O, "SIDE"])
	elif not ashore and not build_mode:
		slots = [[KEY_P, "CANNON"], [KEY_K, "WEAP"], [KEY_H, "HEAL"]]
		if weapon != 0:
			slots.append([KEY_G, "AIM"])
	elif build_mode:
		slots = [[KEY_R, "ROT"], [KEY_Z, "NEXT"], [KEY_B, "DONE"]]
	elif combat_mode == "walk" or ashore:
		slots = [[KEY_K, "WEAP"], [KEY_H, "HEAL"]]
		if weapon != 0:
			slots.append([KEY_G, "AIM"])
	for i in slots.size():
		out.append([slots[i][0], slots[i][1], Vector2(size.x * 0.5 + (i - (slots.size() - 1) * 0.5) * 74.0, h - 44), 30.0])
	return out

func _process(_delta: float) -> void:
	if menu_open or chart_open:
		release()
	if menu_open or chart_open:
		tools_open = false
	var st := [can_use, menu_open, chart_open, ashore, build_mode, combat_mode, weapon, _stick_finger, _stick, tools_open, use_icon]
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
	if build_mode:
		release()  # the build screen handles every finger
		return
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
				if button[0] == TOOLS:
					tools_open = not tools_open
				else:
					tools_open = false
					pressed.emit(button[0])
				queue_redraw()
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
	if tools_open:  # backing strip behind the tool bar
		draw_rect(Rect2(size.x * 0.5 - 184, 80, 368, 68), Color(0.02, 0.05, 0.1, 0.55))
	var fire_icon := "repair" if build_mode else ("cannon" if combat_mode in ["helm", "cannon"] else ("rifle" if weapon == 2 else "sword"))
	var icons := {
		KEY_ESCAPE: "menu", KEY_M: "map", KEY_C: "eye", KEY_Q: "spyglass", KEY_V: "swap", KEY_0: "cloud",
		KEY_T: "moon", KEY_X: "anchor", KEY_L: "lantern", KEY_F: "sail", KEY_E: "use",
		KEY_SPACE: fire_icon, TOUCH_FIRE: fire_icon, TOUCH_JUMP: "up", KEY_K: "rifle" if weapon == 1 else "sword", KEY_G: "aim", KEY_H: "heart",
		KEY_P: "wheel" if combat_mode == "cannon" else "cannon", KEY_O: "swap", KEY_N: "repair", KEY_R: "swap", KEY_Z: "chest", KEY_B: "repair", TOOLS: "more",
	}
	for button in _buttons():
		# The fire button is plain white with a dark icon
		var fire: bool = button[0] == KEY_SPACE or button[0] == TOUCH_FIRE
		draw_circle(button[2], button[3], Color(1, 1, 1, 0.92) if fire else Color(0.02, 0.05, 0.1, 0.44))
		draw_arc(button[2], button[3], 0, TAU, 32, Color.WHITE if fire else Color(1, 0.85, 0.5, 0.82), 2.0)
		var icon: String = use_icon if button[0] == KEY_E and use_icon != "" else icons[button[0]]
		Icons.draw(self, "close" if chart_open else icon, button[2], button[3] * 0.52,
			Color(0.08, 0.1, 0.14) if fire else Color.WHITE)
	if menu_open or chart_open:
		return
	if build_mode:
		return
	var margins := _safe_margins()
	var origin := _stick_origin if _stick_finger >= 0 else Vector2(162.0 + margins.x, size.y - 162.0)
	draw_circle(origin, STICK_RADIUS, Color(0, 0, 0, 0.25))
	draw_arc(origin, STICK_RADIUS, 0, TAU, 36, Color(1, 0.85, 0.5, 0.6), 3.0)
	draw_circle(origin + _stick * STICK_RADIUS, 42, Color(1, 0.9, 0.65, 0.65))
