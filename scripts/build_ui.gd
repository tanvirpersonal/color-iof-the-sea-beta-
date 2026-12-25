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

const CARD := Vector2(92, 106)
const NAVY := Color(0.045, 0.08, 0.125, 0.92)
const GILT := Color(0.86, 0.66, 0.30)
const CREAM := Color(1.0, 0.93, 0.78)

# A row of picture cards along the bottom
func _slot(i: int) -> Rect2:
	var total: float = main._kingdom.ORDER.size() * (CARD.x + 5.0) - 5.0
	return Rect2(Vector2((size.x - total) / 2.0 + i * (CARD.x + 5.0), size.y - CARD.y - 10.0), CARD)

# name -> rectangle: a control panel on the left, the big green key bottom right
func _buttons() -> Dictionary:
	var left := 14.0 + _edges().x
	var out := {}
	var y := 222.0
	for label in ["ROTATE", "BREAK", "GATHER", "VIEW", "EXIT"]:
		out[label] = Rect2(left + 8.0, y, 140, 50)
		y += 56.0
	out["PLACE"] = Rect2(size.x - 206.0 - _edges().y, size.y - 84.0, 192, 72)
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
	# Mouse: hold the right button and drag to turn and tilt
	if real_mouse and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		kg.turn_view(-event.relative.x * 0.008)
		kg.tilt_view(event.relative.y * 0.3)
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
					# Pinch zooms, twisting turns the island, sliding both up or down tilts
					kg.zoom_view(old.distance_to(p) / maxf(at.distance_to(p), 1.0))
					if old.distance_to(p) > 40.0:
						kg.turn_view(wrapf((at - p).angle() - (old - p).angle(), -PI, PI))
					kg.tilt_view((at.y - old.y) * 0.15)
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
				"VIEW": kg.turn_view(PI / 4.0)
				"EXIT": kg.exit_build_mode()
			return true
	for i in kg.ORDER.size():
		if _slot(i).has_point(at):
			kg.select_structure(kg.ORDER[i])
			return true
	return _slot(0).merge(_slot(kg.ORDER.size() - 1)).grow(8).has_point(at)

func _panel(r: Rect2, fill := NAVY, border := Color(GILT, 0.75), width := 2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(10)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 5
	draw_style_box(box, r)

func _draw_grid(kg) -> void:
	var cam: Camera3D = main._camera._camera
	var focus: Vector3 = kg.view_focus
	var extent := 28.0
	var step: float = kg.SNAP_GRID
	var grid_col := Color(0.36, 0.88, 0.82, 0.24)
	var major_col := Color(0.84, 0.72, 0.43, 0.34)
	for i in range(-14, 15):
		var offset: float = float(i) * step
		var col := major_col if posmod(i, 5) == 0 else grid_col
		var a := Vector3(focus.x - extent, focus.y + 0.10, focus.z + offset)
		var b := Vector3(focus.x + extent, focus.y + 0.10, focus.z + offset)
		var c := Vector3(focus.x + offset, focus.y + 0.10, focus.z - extent)
		var d := Vector3(focus.x + offset, focus.y + 0.10, focus.z + extent)
		draw_line(cam.unproject_position(a), cam.unproject_position(b), col, 1.0, true)
		draw_line(cam.unproject_position(c), cam.unproject_position(d), col, 1.0, true)

func _label(at: Vector2, text: String, px: int, col := Color.WHITE, centred := true) -> void:
	var font := ThemeDB.fallback_font
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0, 0, 0, 0.75))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _draw() -> void:
	var kg = main._kingdom
	var res: Dictionary = kg.res_dict()
	var spec: Dictionary = kg.CATALOG[kg.selected_type]
	var ok: bool = kg.preview_valid and kg.can_afford(spec.cost)
	_draw_grid(kg)

	# Title banner
	var mid := size.x / 2.0
	_panel(Rect2(mid - 160, 10, 320, 56), NAVY, GILT, 3)
	Icons.draw(self, "repair", Vector2(mid - 118, 38), 17.0, GILT)
	_label(Vector2(mid + 16, 48), "Build Mode", 28, Color(1.0, 0.86, 0.48))

	# What is in hand, top right
	var info := Rect2(size.x - 334 - _edges().y, 10, 320, 92)
	_panel(info)
	_label(info.position + Vector2(16, 30), String(spec.name), 18, Color(1.0, 0.86, 0.48), false)
	_label(info.position + Vector2(16, 54), "%s  ·  %d°" % [kg.cost_text(spec.cost), kg.build_rot_steps * 45], 14, CREAM, false)
	_label(info.position + Vector2(16, 78), "Ready to build" if ok else String(kg.preview_reason).left(38), 14, Color(0.45, 1.0, 0.6) if ok else Color(1.0, 0.52, 0.42), false)

	# Materials, bottom left
	var bar := Rect2(14 + _edges().x, size.y - 92, 222, 80)
	_panel(bar)
	var have := [["Gold", int(main._adventure.game.data.gold), Color(1.0, 0.78, 0.22)], ["Wood", int(res.get("wood", 0)), Color(0.70, 0.44, 0.20)],
		["Stone", int(res.get("stone", 0)), Color(0.72, 0.72, 0.68)], ["Iron", int(res.get("iron", 0)), Color(0.50, 0.62, 0.78)]]
	for i in 4:
		var at := bar.position + Vector2(16 + (i % 2) * 108, 27 + (i / 2) * 34)
		draw_circle(at + Vector2(0, -1), 10.0, have[i][2])
		draw_arc(at + Vector2(0, -1), 10.0, 0, TAU, 20, Color(0, 0, 0, 0.6), 2.0, true)
		_label(at + Vector2(15, 6), "%s %d" % [have[i][0], have[i][1]], 14, CREAM, false)

	# Picture cards
	var first := _slot(0)
	var last := _slot(kg.ORDER.size() - 1)
	_panel(first.merge(last).grow(7), Color(0.03, 0.055, 0.09, 0.9), GILT, 2)
	for i in kg.ORDER.size():
		var id: String = kg.ORDER[i]
		var r := _slot(i)
		var can: bool = kg.can_afford(kg.CATALOG[id].cost)
		var chosen: bool = id == kg.selected_type
		_panel(r, Color(0.20, 0.16, 0.08, 0.96) if chosen else Color(0.08, 0.12, 0.17, 0.95),
			Color(1.0, 0.83, 0.30) if chosen else Color(GILT, 0.35), 4 if chosen else 1)
		draw_texture_rect(kg.icon(id), Rect2(r.position + Vector2(5, 3), Vector2(82, 82)), false, Color(1, 1, 1, 1.0 if can else 0.4))
		_label(Vector2(r.get_center().x, r.end.y - 9), String(SHORT[id]).capitalize(), 15, CREAM if can else Color(1.0, 0.55, 0.48))

	# Controls, left
	var buttons := _buttons()
	var side: Rect2 = buttons["ROTATE"].merge(buttons["EXIT"]).grow(8)
	_panel(side, Color(0.045, 0.08, 0.125, 0.82))
	var rows := {"ROTATE": ["swap", "Rotate", "R"], "BREAK": ["close", "Break", ""], "GATHER": ["chest", "Gather", ""],
		"VIEW": ["eye", "View", ""], "EXIT": ["close", "Cancel", "Esc"]}
	for key in rows:
		var r: Rect2 = buttons[key]
		var red: bool = key == "EXIT"
		_panel(r, Color(0.45, 0.11, 0.09, 0.95) if red else Color(0.10, 0.15, 0.21, 0.95), Color(GILT, 0.45), 1)
		Icons.draw(self, rows[key][0], Vector2(r.position.x + 24, r.get_center().y), 11.0, CREAM)
		_label(Vector2(r.position.x + 46, r.get_center().y + 6), rows[key][1], 17, CREAM, false)
		if rows[key][2] != "" and main._touch == null:
			_label(Vector2(r.end.x - 20, r.get_center().y + 5), rows[key][2], 12, GILT)

	# The big green BUILD key
	var build: Rect2 = buttons["PLACE"]
	_panel(build, Color(0.17, 0.50, 0.17, 0.97) if ok else Color(0.24, 0.27, 0.28, 0.95), Color(0.66, 0.90, 0.42) if ok else Color(GILT, 0.45), 3)
	var c := Vector2(build.position.x + 44, build.get_center().y)
	draw_polyline(PackedVector2Array([c + Vector2(-16, 0), c + Vector2(-4, 13), c + Vector2(20, -13)]), Color.WHITE, 7.0, true)
	_label(Vector2(build.position.x + 124, build.get_center().y + 11), "Build", 32)
