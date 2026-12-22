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
		_icons.pulse(text.begins_with("Crunch"))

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
	var mid := chart.size / 2.0
	var half := minf(chart.size.x / 2.9, chart.size.y * 0.47)
	var sheet := Rect2(mid - Vector2(half * 1.4, half), Vector2(half * 2.8, half * 2.0))
	var ink := Color(0.22, 0.13, 0.05)
	var faint := Color(ink, 0.16)
	var font := ThemeDB.fallback_font
	chart.draw_rect(sheet.grow(8), Color(0.24, 0.14, 0.07))
	chart.draw_rect(sheet, Color(0.83, 0.73, 0.52))
	var scale := half / 650.0  # 650 m from the ship to the top edge
	for i in range(-5, 6):
		var x := mid.x + i * 250.0 * scale
		var y := mid.y + i * 250.0 * scale
		if x > sheet.position.x and x < sheet.end.x:
			chart.draw_line(Vector2(x, sheet.position.y), Vector2(x, sheet.end.y), faint, 1.0)
		if y > sheet.position.y and y < sheet.end.y:
			chart.draw_line(Vector2(sheet.position.x, y), Vector2(sheet.end.x, y), faint, 1.0)
	var found := 0
	var taken: Array[Rect2] = []  # labels already written, so names never overlap
	var labels := []  # written after every island, so no coast covers a name
	for point in _points:
		if point.known:
			found += 1
		var p: Vector2 = mid + point.at * scale
		var inside := sheet.grow(-34.0).has_point(p)
		# Unknown places far off are not shown; known ones are held at the edge
		if not inside and not point.known:
			continue
		p = p.clamp(sheet.position + Vector2(20, 44), sheet.end - Vector2(150, 40))  if not inside else p
		if not point.known:
			chart.draw_circle(p, 13, Color(ink, 0.2))
			chart.draw_string(font, p + Vector2(-5, 7), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
			continue
		if inside and point.coast.size() > 2:
			var shore := PackedVector2Array()
			var land := PackedVector2Array()
			for c in point.coast:
				shore.append(p + c * scale)
				land.append(p + c * scale * 0.65)
			chart.draw_colored_polygon(shore, Color(0.93, 0.85, 0.62))
			chart.draw_colored_polygon(land, Color(0.42, 0.52, 0.27))
			shore.append(shore[0])
			chart.draw_polyline(shore, ink, 1.5, true)
		var red := Color(0.7, 0.05, 0.05)
		if point.mapped:
			chart.draw_line(p - Vector2(8, 8), p + Vector2(8, 8), red, 4.0)
			chart.draw_line(p - Vector2(8, -8), p + Vector2(8, -8), red, 4.0)
		elif point.kind == "port":
			chart.draw_circle(p, 7, red)
		elif point.kind != "island":
			chart.draw_circle(p, 4, ink)
		var box := Rect2(p + Vector2(11, -18), Vector2(font.get_string_size(point.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, 34))
		while taken.any(func(other): return other.intersects(box)):
			box.position.y += 8.0
		taken.append(box)
		p.y = box.position.y + 18.0
		var far := "%d m%s" % [int(point.at.length()), point.note]
		labels.append([p, point.name, far])
	for label in labels:
		chart.draw_string(font, label[0] + Vector2(11, -4), label[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
		chart.draw_string(font, label[0] + Vector2(11, 12), label[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(ink, 0.8))
	var dir := Vector2(-sin(_heading), -cos(_heading))
	chart.draw_colored_polygon(PackedVector2Array([mid + dir * 16, mid + dir.rotated(2.5) * 11, mid + dir.rotated(-2.5) * 11]), Color(0.6, 0.05, 0.05))
	var rose := Vector2(sheet.end.x - 56, sheet.position.y + 62)
	for i in 4:
		var d := Vector2.UP.rotated(i * PI / 2.0)
		chart.draw_colored_polygon(PackedVector2Array([rose + d * 34, rose + d.orthogonal() * 6, rose - d.orthogonal() * 6]), Color(0.6, 0.05, 0.05) if i == 0 else ink)
	chart.draw_string(font, rose + Vector2(-6, -38), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	chart.draw_string(font, sheet.position + Vector2(16, 30), "SEA CHART   %d places known" % found, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
	chart.draw_string(font, Vector2(sheet.position.x + 16, sheet.end.y - 14), "red dot: port    X: treasure    ?: not yet found", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
	var bar := Vector2(sheet.end.x - 30 - 250.0 * scale, sheet.end.y - 18)
	chart.draw_line(bar, bar + Vector2(250.0 * scale, 0), ink, 4.0)
	chart.draw_string(font, bar + Vector2(0, -8), "250 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
