extends CanvasLayer
# HUD text, messages, menus and the sea chart.

var hud := _label(20)
var prompt := _label(26)
var message := _label(30)
var panel := PanelContainer.new()
var chart := Control.new()
var touch := false
var _rows := VBoxContainer.new()
var _points: Array = []  # [offset from ship in metres, label, color]
var _heading := 0.0
var trail: Array = []  # where the ship has been, [x, z] in metres
var ship_at := Vector2.ZERO

func _ready() -> void:
	hud.position = Vector2(20, 16)
	_place(prompt, Control.PRESET_CENTER_BOTTOM, -60)
	_place(message, Control.PRESET_CENTER_TOP, 110)
	add_child(hud)
	chart.set_anchors_preset(Control.PRESET_FULL_RECT)
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.visible = false
	chart.draw.connect(_draw_chart)
	add_child(chart)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.visible = false
	_rows.custom_minimum_size.x = 520
	panel.add_child(_rows)
	add_child(panel)

func _label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 7)
	return label

func _place(label: Label, preset: int, y: float) -> void:
	add_child(label)
	label.set_anchors_and_offsets_preset(preset)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position.y += y

var _icons: Control

# The icon HUD replaces all the text on the sailing screen
func attach(icons: Control) -> void:
	_icons = icons
	hud.visible = false
	prompt.visible = false
	message.visible = false

func say(text: String) -> void:
	if _icons:
		_icons.pulse(text.begins_with("Crunch"), text)

func is_open() -> bool:
	return panel.visible or chart.visible

func close() -> void:
	panel.visible = false
	chart.visible = false

# options: [[text, callable, enabled], ...]
func menu(title: String, options: Array) -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var head := _label(24)
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rows.add_child(head)
	for option in options + [["Close" if touch else "Close (Esc)", close, true]]:
		var button := Button.new()
		button.text = option[0]
		if touch:
			button.custom_minimum_size.y = 58
		button.disabled = not option[2]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(option[1])
		_rows.add_child(button)
	chart.visible = false
	panel.visible = true
	panel.reset_size()

func show_chart(points: Array, heading: float) -> void:
	_points = points
	_heading = heading
	panel.visible = false
	chart.visible = true
	chart.queue_redraw()

# North is up, the ship is in the middle
func _draw_chart() -> void:
	PirateMap.draw(chart, chart.size, _points, _heading, trail, ship_at)
