extends CanvasLayer
# Nautical mahogany-and-brass menus, scrollable Captain's Log / Port screens, and interactive Sea Chart.

signal chart_pin_set(world_pos: Vector2)
signal chart_pin_clear()

var hud := _label(20)
var prompt := _label(26)
var message := _label(30)
var panel := PanelContainer.new()
var chart := Control.new()
var touch := false

var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()
var _points: Array = []
var _heading := 0.0
var trail: Array = []
var ship_at := Vector2.ZERO
var waypoint: Array = []
var chart_pan := Vector2.ZERO
var chart_zoom := 1.0
var _chart_dragging := false
var _chart_down_pos := Vector2.ZERO
var _chart_moved := false

var _btn_normal: StyleBoxFlat
var _btn_hover: StyleBoxFlat
var _btn_pressed: StyleBoxFlat
var _btn_disabled: StyleBoxFlat

func _ready() -> void:
	hud.position = Vector2(20, 16)
	_place(prompt, Control.PRESET_CENTER_BOTTOM, -60)
	_place(message, Control.PRESET_CENTER_TOP, 110)
	add_child(hud)

	chart.set_anchors_preset(Control.PRESET_FULL_RECT)
	chart.mouse_filter = Control.MOUSE_FILTER_STOP
	chart.visible = false
	chart.draw.connect(_draw_chart)
	chart.gui_input.connect(_on_chart_input)
	add_child(chart)

	_setup_styles()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.visible = false
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(560, 0)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	_scroll.add_child(_rows)
	panel.add_child(_scroll)
	add_child(panel)

func _setup_styles() -> void:
	var pbox := StyleBoxFlat.new()
	pbox.bg_color = Color(0.09, 0.065, 0.045, 0.94)
	pbox.border_color = Color(0.84, 0.67, 0.34, 0.95)
	pbox.set_border_width_all(3)
	pbox.set_corner_radius_all(14)
	pbox.content_margin_left = 22
	pbox.content_margin_right = 22
	pbox.content_margin_top = 18
	pbox.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", pbox)

	_btn_normal = _make_btn_style(Color(0.17, 0.125, 0.085, 0.96), Color(0.70, 0.54, 0.28, 0.85))
	_btn_hover = _make_btn_style(Color(0.28, 0.20, 0.12, 0.98), Color(0.95, 0.78, 0.42, 1.0))
	_btn_pressed = _make_btn_style(Color(0.36, 0.26, 0.14, 1.0), Color(1.0, 0.86, 0.50, 1.0))
	_btn_disabled = _make_btn_style(Color(0.11, 0.09, 0.075, 0.65), Color(0.35, 0.29, 0.21, 0.45))

func _make_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(2)
	b.set_corner_radius_all(8)
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 8
	b.content_margin_bottom = 8
	return b

func _label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	return label

func _place(label: Label, preset: int, y: float) -> void:
	add_child(label)
	label.set_anchors_and_offsets_preset(preset)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position.y += y

var _icons: Control

# The icon HUD replaces the legacy text labels on the sailing screen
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
	_chart_dragging = false

# options: [[text, callable, enabled], ...]
# If callable is invalid/null, renders as a subtle parchment note/section line!
func menu(title: String, options: Array, subtitle := "") -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var head := _label(23)
	head.text = title
	head.add_theme_color_override("font_color", Color(0.96, 0.84, 0.54))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(head)
	if subtitle != "":
		var sub := Label.new()
		sub.text = subtitle
		sub.add_theme_font_size_override("font_size", 15)
		sub.add_theme_color_override("font_color", Color(0.84, 0.78, 0.66))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows.add_child(sub)
	var sep := HSeparator.new()
	_rows.add_child(sep)

	for option in options + [["Close" if touch else "Close (Esc)", close, true]]:
		var cb = option[1]
		if cb == null or (cb is Callable and not cb.is_valid()):
			var info := Label.new()
			info.text = option[0]
			info.add_theme_font_size_override("font_size", 15)
			info.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_rows.add_child(info)
			continue
		var button := Button.new()
		button.text = option[0]
		button.add_theme_font_size_override("font_size", 17 if touch else 16)
		button.add_theme_color_override("font_color", Color(0.97, 0.93, 0.84))
		button.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.84))
		button.add_theme_color_override("font_disabled_color", Color(0.55, 0.50, 0.43))
		button.add_theme_stylebox_override("normal", _btn_normal)
		button.add_theme_stylebox_override("hover", _btn_hover)
		button.add_theme_stylebox_override("pressed", _btn_pressed)
		button.add_theme_stylebox_override("disabled", _btn_disabled)
		button.custom_minimum_size.y = 54 if touch else 40
		button.disabled = not option[2]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(cb)
		_rows.add_child(button)

	chart.visible = false
	panel.visible = true
	var max_h := get_viewport().get_visible_rect().size.y * 0.74
	var est_h := mini(int(max_h), 120 + (options.size() + 1) * (62 if touch else 48))
	_scroll.custom_minimum_size = Vector2(minf(580.0, get_viewport().get_visible_rect().size.x - 80.0), est_h)
	panel.reset_size()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

func show_chart(points: Array, heading: float, wp := [], reset_view := true) -> void:
	_points = points
	_heading = heading
	waypoint = wp
	if reset_view:
		chart_pan = Vector2.ZERO
		chart_zoom = 1.0
	panel.visible = false
	chart.visible = true
	chart.queue_redraw()

func recenter_chart() -> void:
	chart_pan = Vector2.ZERO
	chart_zoom = 1.0
	if chart.visible:
		chart.queue_redraw()

func _on_chart_input(event: InputEvent) -> void:
	if not chart.visible:
		return
	var L := PirateMap.layout(chart.size, chart_zoom)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			chart_zoom = clampf(chart_zoom * 1.18, 0.45, 2.4)
			chart.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			chart_zoom = clampf(chart_zoom / 1.18, 0.45, 2.4)
			chart.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			chart_pin_clear.emit()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_chart_dragging = true
				_chart_down_pos = event.position
				_chart_moved = false
			else:
				if _chart_dragging and not _chart_moved and L.inner.has_point(event.position):
					var world_p := PirateMap.screen_to_world(event.position, chart.size, ship_at, chart_pan, chart_zoom)
					chart_pin_set.emit(world_p)
				_chart_dragging = false
	elif event is InputEventMouseMotion and _chart_dragging:
		if event.position.distance_to(_chart_down_pos) > 6.0:
			_chart_moved = true
		if _chart_moved:
			chart_pan -= event.relative / L.scale
			chart.queue_redraw()

func _draw_chart() -> void:
	PirateMap.draw(chart, chart.size, _points, _heading, trail, ship_at, chart_pan, chart_zoom, waypoint)
