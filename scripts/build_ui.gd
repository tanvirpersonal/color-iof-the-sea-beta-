extends Control
# Build screen: small buttons at the two sides, the middle left clear. Drag to move over the
# island, pinch to zoom, tap the ground to jump there.
# Works with fingers and with the mouse. Only visible while kingdom build mode is on.

const SHORT := {"palisade_wall": "WALL", "fort_gate": "GATE", "bastion_tower": "TOWER", "shore_cannon": "CANNON",
	"crew_house": "HOUSE", "captains_keep": "KEEP", "harbor_dock": "DOCK", "cargo_vault": "VAULT"}
const ICON := {"palisade_wall": "repair", "fort_gate": "anchor", "bastion_tower": "spyglass", "shore_cannon": "cannon",
	"crew_house": "lantern", "captains_keep": "star", "harbor_dock": "sail", "cargo_vault": "chest"}

var main: Node
var _seen := []
var _fingers := {}  # finger -> position
var _start := Vector2.ZERO
var _travel := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _process(delta: float) -> void:
	var kg = main._kingdom
	var on: bool = kg != null and bool(kg.build_mode) and not main._ui.is_open()
	if visible != on:
		visible = on
		_fingers.clear()
	if kg == null or not kg.build_mode:
		return
	# Runs after main, so this camera and the hiding win over the captain's
	kg.show_people(false)
	queue_redraw()
	var keys := Vector2(Input.get_axis("turn_left", "turn_right"), Input.get_axis("sail_up", "sail_down"))
	if keys != Vector2.ZERO and on:
		kg.pan(-keys * 600.0 * delta)
	kg.apply_view()
	var state := [kg.selected_type, kg.preview_valid, kg.preview_reason, kg.res_dict().duplicate(), int(main._adventure.game.data.gold), size]
	if state != _seen:
		_seen = state
		queue_redraw()

func _edges() -> Vector2:
	return main._touch._safe_margins() if main._touch else Vector2.ZERO  # notches

# Two narrow columns of blueprints on the left
func _slot(i: int) -> Rect2:
	var side := 66.0
	var at := Vector2(10.0 + _edges().x + (i % 2) * (side + 6.0), size.y / 2.0 - side * 2.0 - 9.0 + (i / 2) * (side + 6.0))
	return Rect2(at, Vector2(side, side))

# name -> rectangle, a slim column on the right
func _buttons() -> Dictionary:
	var right := size.x - 10.0 - _edges().y
	var out := {"EXIT": Rect2(right - 80, 10, 80, 46)}
	var y := size.y - 96.0
	out["PLACE"] = Rect2(right - 86, y, 86, 86)
	for label in ["ROTATE", "BREAK", "GATHER", "VIEW"]:
		y -= 60.0
		out[label] = Rect2(right - 80, y, 80, 52)
	return out

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var kg = main._kingdom
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				kg.rotate_blueprint()
				get_viewport().set_input_as_handled()
				return
			KEY_ESCAPE, KEY_B:
				kg.exit_build_mode()
				get_viewport().set_input_as_handled()
				return
			KEY_SPACE, KEY_ENTER:
				kg.place_current_blueprint()
				get_viewport().set_input_as_handled()
				return
	var real_mouse: bool = event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION
	if real_mouse and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		kg.zoom_view(0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1)
		get_viewport().set_input_as_handled()
		return
	var finger := 100
	var down := false
	var up := false
	var moved := false
	if event is InputEventScreenTouch:
		finger = event.index
		down = event.pressed
		up = not event.pressed
	elif event is InputEventScreenDrag:
		finger = event.index
		moved = true
	elif real_mouse and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		down = event.pressed
		up = not event.pressed
	elif real_mouse and event is InputEventMouseMotion:
		moved = true
	else:
		return
	var at: Vector2 = make_input_local(event).position
	if down:
		get_viewport().set_input_as_handled()
		if _press_button(at):
			return
		if _fingers.is_empty():
			_start = at
			_travel = 0.0
		else:
			_travel = 100.0  # two fingers are never a tap
		_fingers[finger] = at
	elif moved and _fingers.has(finger):
		var old: Vector2 = _fingers[finger]
		_fingers[finger] = at
		_travel += old.distance_to(at)
		if _fingers.size() == 1:
			kg.pan(at - old)
		else:
			for other in _fingers:
				if other != finger:
					var p: Vector2 = _fingers[other]
					kg.zoom_view(old.distance_to(p) / maxf(at.distance_to(p), 1.0))
					break
	elif up and _fingers.has(finger):
		_fingers.erase(finger)
		if _travel < 14.0:
			kg.tap_view(get_global_transform() * _start)

func _press_button(at: Vector2) -> bool:
	var kg = main._kingdom
	var buttons := _buttons()
	for label in buttons:
		if buttons[label].has_point(at):
			match label:
				"PLACE": kg.place_current_blueprint()
				"ROTATE": kg.rotate_blueprint()
				"BREAK": kg.demolish_nearest_structure()
				"GATHER": kg.gather()
				"VIEW": kg.view_yaw = fposmod(kg.view_yaw + PI / 4.0, TAU)
				"EXIT": kg.exit_build_mode()
			return true
	for i in kg.ORDER.size():
		if _slot(i).has_point(at):
			kg.select_structure(kg.ORDER[i])
			return true
	return false

# Clean nautical panels: deep navy glass, thin brass edge, teal selection.
func _box(r: Rect2, fill := Color(0.035, 0.075, 0.095, 0.88), lit := false) -> void:
	draw_rect(r, fill)
	draw_rect(r, Color(0.72, 0.58, 0.31, 0.72), false, 1.0)
	if lit:
		draw_rect(r.grow(2), Color(0.22, 0.88, 0.78, 0.95), false, 2.0)

func _draw_grid(kg) -> void:
	var cam: Camera3D = main._camera._camera
	var focus: Vector3 = kg.view_focus
	var extent := 28.0
	var step := kg.SNAP_GRID
	var grid_col := Color(0.36, 0.88, 0.82, 0.24)
	var major_col := Color(0.84, 0.72, 0.43, 0.34)
	for i in range(-14, 15):
		var offset := float(i) * step
		var col := major_col if posmod(i, 5) == 0 else grid_col
		var a := Vector3(focus.x - extent, focus.y + 0.10, focus.z + offset)
		var b := Vector3(focus.x + extent, focus.y + 0.10, focus.z + offset)
		var c := Vector3(focus.x + offset, focus.y + 0.10, focus.z - extent)
		var d := Vector3(focus.x + offset, focus.y + 0.10, focus.z + extent)
		draw_line(cam.unproject_position(a), cam.unproject_position(b), col, 1.0, true)
		draw_line(cam.unproject_position(c), cam.unproject_position(d), col, 1.0, true)

func _label(at: Vector2, text: String, px: int, col := Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
	draw_string(font, at + Vector2(2, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _draw() -> void:
	var kg = main._kingdom
	var res: Dictionary = kg.res_dict()
	var spec: Dictionary = kg.CATALOG[kg.selected_type]
	var ok: bool = kg.preview_valid and kg.can_afford(spec.cost)
	_draw_grid(kg)
	var mid := size.x / 2.0
	var have := "Wood %d   Stone %d   Iron %d   Gold %d" % [int(res.get("wood", 0)), int(res.get("stone", 0)), int(res.get("iron", 0)), int(main._adventure.game.data.gold)]
	_box(Rect2(mid - 218, 8, 436, 58))
	_label(Vector2(mid, 29), "KINGDOM BUILDER", 15, Color(0.92, 0.78, 0.48))
	_label(Vector2(mid, 52), have, 14)
	_box(Rect2(mid - 210, size.y - 66, 420, 54))
	_label(Vector2(mid, size.y - 43), "%s  ·  %s  ·  %d°" % [spec.name, kg.cost_text(spec.cost), kg.build_rot_steps * 45], 15)
	_label(Vector2(mid, size.y - 21), "VALID PLACEMENT" if ok else String(kg.preview_reason), 13, Color(0.35, 1.0, 0.68) if ok else Color(1.0, 0.48, 0.38))
	for i in kg.ORDER.size():
		var id: String = kg.ORDER[i]
		var r := _slot(i)
		var can: bool = kg.can_afford(kg.CATALOG[id].cost)
		_box(r, Color(0.2, 0.2, 0.22, 0.7) if can else Color(0.3, 0.12, 0.12, 0.7), id == kg.selected_type)
		Icons.draw(self, ICON[id], r.get_center() - Vector2(0, 8), 14.0, Color.WHITE if can else Color(1, 1, 1, 0.45))
		_label(Vector2(r.get_center().x, r.end.y - 8), SHORT[id], 12)
	var buttons := _buttons()
	for label in buttons:
		var r: Rect2 = buttons[label]
		var fill := Color(0.035, 0.075, 0.095, 0.88)
		if label == "PLACE":
			fill = Color(0.08, 0.38, 0.32, 0.94) if ok else Color(0.18, 0.20, 0.21, 0.88)
		elif label == "EXIT":
			fill = Color(0.42, 0.12, 0.10, 0.92)
		_box(r, fill)
		var shown := "CONFIRM" if label == "PLACE" else ("CANCEL" if label == "EXIT" else label)
		_label(r.get_center() + Vector2(0, 6), shown, 15 if label == "PLACE" else 13)
