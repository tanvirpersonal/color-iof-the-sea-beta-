extends Control
# Minecraft-style build screen: a hotbar of blueprints, big thumb buttons and a crosshair.
# Works with fingers and with the mouse. Only visible while kingdom build mode is on.

const SHORT := {"palisade_wall": "WALL", "fort_gate": "GATE", "bastion_tower": "TOWER", "shore_cannon": "CANNON",
	"crew_house": "HOUSE", "captains_keep": "KEEP", "harbor_dock": "DOCK", "cargo_vault": "VAULT"}
const ICON := {"palisade_wall": "repair", "fort_gate": "anchor", "bastion_tower": "spyglass", "shore_cannon": "cannon",
	"crew_house": "lantern", "captains_keep": "star", "harbor_dock": "sail", "cargo_vault": "chest"}

var main: Node
var _seen := []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _process(_delta: float) -> void:
	var kg = main._kingdom
	var on: bool = kg != null and bool(kg.build_mode) and not main._ui.is_open()
	if visible != on:
		visible = on
	if not on:
		return
	var state := [kg.selected_type, kg.preview_valid, kg.preview_reason, kg.res_dict().duplicate(), int(main._adventure.game.data.gold), size]
	if state != _seen:
		_seen = state
		queue_redraw()

func _slot(i: int) -> Rect2:
	var count: int = main._kingdom.ORDER.size()
	var side := minf(92.0, (size.x - 420.0) / count)
	return Rect2((size.x - side * count) / 2.0 + side * i, size.y - side - 10.0, side, side)

# name -> rectangle
func _buttons() -> Dictionary:
	var w: float = size.x - 24.0 - (main._touch._safe_margins().y if main._touch else 0.0)  # clear of notches
	var h := size.y
	return {
		"PLACE": Rect2(w - 150, h - 250, 150, 120),
		"ROTATE": Rect2(w - 290, h - 222, 126, 92),
		"BREAK": Rect2(w - 150, h - 362, 150, 92),
		"GATHER": Rect2(w - 290, h - 328, 126, 92),
		"EXIT": Rect2(w - 88, 14, 88, 64),
	}

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var touch := event is InputEventScreenTouch
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION
	if not (touch or click) or not event.pressed:
		return
	var at: Vector2 = make_input_local(event).position
	var kg = main._kingdom
	var buttons := _buttons()
	for label in buttons:
		if buttons[label].has_point(at):
			get_viewport().set_input_as_handled()
			match label:
				"PLACE": kg.place_current_blueprint()
				"ROTATE": kg.rotate_blueprint()
				"BREAK": kg.demolish_nearest_structure()
				"GATHER": kg.gather()
				"EXIT": kg.exit_build_mode()
			return
	for i in kg.ORDER.size():
		if _slot(i).has_point(at):
			get_viewport().set_input_as_handled()
			kg.select_structure(kg.ORDER[i])
			return

# Bevelled stone-grey box, the familiar block-game look
func _box(r: Rect2, fill := Color(0.22, 0.22, 0.24, 0.82), lit := false) -> void:
	draw_rect(r, fill)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Color(1, 1, 1, 0.35))
	draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(1, 1, 1, 0.35))
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 4), Vector2(r.size.x, 4)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(r.position + Vector2(r.size.x - 4, 0), Vector2(4, r.size.y)), Color(0, 0, 0, 0.55))
	if lit:
		draw_rect(r.grow(2), Color.WHITE, false, 4.0)

func _label(at: Vector2, text: String, px: int, col := Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
	draw_string(font, at + Vector2(2, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _draw() -> void:
	var kg = main._kingdom
	var res: Dictionary = kg.res_dict()
	var mid := size / 2.0
	draw_line(mid - Vector2(12, 0), mid + Vector2(12, 0), Color(1, 1, 1, 0.85), 3.0)
	draw_line(mid - Vector2(0, 12), mid + Vector2(0, 12), Color(1, 1, 1, 0.85), 3.0)
	# Materials, top centre
	var have := [["WOOD", int(res.get("wood", 0))], ["STONE", int(res.get("stone", 0))], ["IRON", int(res.get("iron", 0))], ["GOLD", int(main._adventure.game.data.gold)]]
	for i in have.size():
		var r := Rect2(mid.x - 236 + i * 120, 14, 112, 56)
		_box(r)
		_label(r.position + Vector2(56, 24), have[i][0], 15, Color(0.85, 0.85, 0.85))
		_label(r.position + Vector2(56, 47), str(have[i][1]), 20)
	# What is in the hand, and whether it can go here
	var spec: Dictionary = kg.CATALOG[kg.selected_type]
	var ok: bool = kg.preview_valid and kg.can_afford(spec.cost)
	var line_y := _slot(0).position.y - 14.0
	_label(Vector2(mid.x, line_y - 26), "%s  (%s)" % [spec.name, kg.cost_text(spec.cost)], 20)
	_label(Vector2(mid.x, line_y), "Ready to place" if ok else String(kg.preview_reason), 17, Color(0.5, 1.0, 0.55) if ok else Color(1.0, 0.5, 0.45))
	for i in kg.ORDER.size():
		var id: String = kg.ORDER[i]
		var r := _slot(i)
		var can: bool = kg.can_afford(kg.CATALOG[id].cost)
		_box(r, Color(0.22, 0.22, 0.24, 0.85) if can else Color(0.3, 0.12, 0.12, 0.85), id == kg.selected_type)
		Icons.draw(self, ICON[id], r.get_center() - Vector2(0, 9), r.size.x * 0.22, Color.WHITE if can else Color(1, 1, 1, 0.45))
		_label(Vector2(r.get_center().x, r.end.y - 10), SHORT[id], 14)
	var buttons := _buttons()
	for label in buttons:
		var r: Rect2 = buttons[label]
		var fill := Color(0.22, 0.22, 0.24, 0.82)
		if label == "PLACE":
			fill = Color(0.2, 0.55, 0.22, 0.9) if ok else Color(0.3, 0.3, 0.3, 0.85)
		elif label == "EXIT":
			fill = Color(0.55, 0.18, 0.16, 0.9)
		_box(r, fill)
		_label(r.get_center() + Vector2(0, 7), label, 22 if label == "PLACE" else 18)
