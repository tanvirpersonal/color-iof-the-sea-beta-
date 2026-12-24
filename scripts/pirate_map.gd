class_name PirateMap
# Draws the interactive sea chart as an antique parchment pirate map with pan, zoom, and waypoint pins.

const INK := Color(0.24, 0.13, 0.05)
const RED := Color(0.68, 0.08, 0.05)
const BLUE := Color(0.14, 0.34, 0.50)

static var _paper: NoiseTexture2D

static func cleanup() -> void:
	_paper = null

static func _make_paper() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.008
	noise.fractal_octaves = 6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.46, 0.25))
	ramp.set_color(1, Color(0.93, 0.83, 0.6))
	ramp.add_point(0.45, Color(0.83, 0.70, 0.46))
	_paper = NoiseTexture2D.new()
	_paper.noise = noise
	_paper.color_ramp = ramp
	_paper.width = 512
	_paper.height = 384

static func layout(size: Vector2, zoom := 1.0) -> Dictionary:
	var mid := size / 2.0
	var half := minf(size.x / 2.9, size.y * 0.47)
	var sheet := Rect2(mid - Vector2(half * 1.4, half), Vector2(half * 2.8, half * 2.0))
	var inner := sheet.grow(-18.0)
	var scale := (half / 560.0) * clampf(zoom, 0.4, 2.5)
	return {"mid": mid, "half": half, "sheet": sheet, "inner": inner, "scale": scale}

static func screen_to_world(screen_pos: Vector2, size: Vector2, ship: Vector2, pan: Vector2, zoom: float) -> Vector2:
	var L := layout(size, zoom)
	return ship + pan + (screen_pos - L.mid) / L.scale

static func _text(c: CanvasItem, at: Vector2, text: String, px: int, col := INK, centred := false) -> void:
	var font := ThemeDB.fallback_font
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2.0
	c.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0.9, 0.8, 0.57, 0.9))
	c.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

# Torn, burnt parchment
static func _sheet(c: CanvasItem, r: Rect2) -> void:
	if _paper == null:
		_make_paper()
		_paper.changed.connect(c.queue_redraw)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var edge := PackedVector2Array()
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var inward := (b - a).normalized().orthogonal() * -1.0
		for j in 30:
			edge.append(a.lerp(b, j / 30.0) + inward * rng.randf_range(0.0, 7.0))
	var uvs := PackedVector2Array()
	for p in edge:
		uvs.append((p - r.position) / r.size)
	c.draw_rect(r.grow(14), Color(0.12, 0.07, 0.04, 0.95))
	c.draw_colored_polygon(edge, Color.WHITE, uvs, _paper)
	edge.append(edge[0])
	for width in [22.0, 12.0, 5.0]:
		c.draw_polyline(edge, Color(0.3, 0.14, 0.03, 0.22), width, true)

static func _compass(c: CanvasItem, mid: Vector2, size: float) -> void:
	c.draw_arc(mid, size * 0.72, 0, TAU, 64, INK, 1.5, true)
	c.draw_arc(mid, size * 0.62, 0, TAU, 64, INK, 1.0, true)
	for i in 16:
		var d := Vector2.UP.rotated(i * TAU / 16.0)
		var reach := size if i % 4 == 0 else (size * 0.75 if i % 2 == 0 else size * 0.5)
		var side := d.orthogonal() * size * 0.11
		c.draw_colored_polygon(PackedVector2Array([mid + d * reach, mid + side, mid]), RED if i % 4 == 0 else INK)
		c.draw_colored_polygon(PackedVector2Array([mid + d * reach, mid - side, mid]), Color(0.93, 0.84, 0.62))
		c.draw_polyline(PackedVector2Array([mid + side, mid + d * reach, mid - side]), INK, 1.0, true)
	for pair in [["N", Vector2.UP], ["E", Vector2.RIGHT], ["S", Vector2.DOWN], ["W", Vector2.LEFT]]:
		_text(c, mid + pair[1] * (size + 11.0) + Vector2(0, 6), pair[0], 16, RED if pair[0] == "N" else INK, true)

static func _waves(c: CanvasItem, at: Vector2) -> void:
	for k in 2:
		var o := at + Vector2(k * 7.0, k * 6.0)
		c.draw_arc(o, 5.0, PI, TAU, 8, Color(INK, 0.38), 1.2, true)
		c.draw_arc(o + Vector2(10, 0), 5.0, PI, TAU, 8, Color(INK, 0.38), 1.2, true)

static func _serpent(c: CanvasItem, at: Vector2) -> void:
	for i in 3:
		var hump := at + Vector2(i * 30.0, 0)
		c.draw_arc(hump, 13.0, PI, TAU, 16, INK, 6.0, true)
		c.draw_line(hump + Vector2(-19, 2), hump + Vector2(19, 2), Color(INK, 0.45), 1.0)
	var head := at + Vector2(-30, -14)
	c.draw_polyline(PackedVector2Array([at + Vector2(-14, 0), head + Vector2(8, 8), head]), INK, 6.0, true)
	c.draw_colored_polygon(PackedVector2Array([head + Vector2(4, -7), head + Vector2(-16, -1), head + Vector2(3, 6)]), INK)
	c.draw_circle(head + Vector2(-2, -2), 1.8, Color(0.95, 0.85, 0.6))
	c.draw_polyline(PackedVector2Array([at + Vector2(73, 0), at + Vector2(88, -12), at + Vector2(84, -2), at + Vector2(96, -6)]), INK, 3.0, true)

static func _island(c: CanvasItem, p: Vector2, point: Dictionary, scale: float) -> void:
	var shore := PackedVector2Array()
	var land := PackedVector2Array()
	for v in point.coast:
		shore.append(p + v * scale)
		land.append(p + v * scale * 0.68)
	if shore.is_empty():
		return
	shore.append(shore[0])
	# Rings of water lines round the coast, the old way of showing shallows
	for ring in [[1.42, 0.18], [1.22, 0.35]]:
		var line := PackedVector2Array()
		for v in shore:
			line.append(p + (v - p) * ring[0])
		c.draw_polyline(line, Color(INK, ring[1]), 1.0, true)
	c.draw_colored_polygon(shore.slice(0, -1), Color(0.89, 0.74, 0.43))
	c.draw_colored_polygon(land, Color(0.47, 0.49, 0.22))
	c.draw_polyline(shore, INK, 2.2, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(point.name)
	for i in 3:
		var at: Vector2 = p + land[rng.randi() % land.size()].direction_to(p) * -rng.randf_range(4.0, 11.0)
		if i == 0:  # a mountain, shaded on one side
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-9, 5), at + Vector2(0, -10), at + Vector2(9, 5)]), Color(0.72, 0.58, 0.36))
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -10), at + Vector2(9, 5), at + Vector2(1, 5)]), Color(0.4, 0.26, 0.14))
			c.draw_polyline(PackedVector2Array([at + Vector2(-9, 5), at + Vector2(0, -10), at + Vector2(9, 5)]), INK, 1.3, true)
		else:  # a palm
			var top := at + Vector2(3, -10)
			c.draw_line(at, top, INK, 2.0, true)
			for leaf in [Vector2(-8, 1), Vector2(-5, -5), Vector2(3, -6), Vector2(8, 0)]:
				c.draw_line(top, top + leaf, Color(0.18, 0.3, 0.08), 2.0, true)

static func _ghost(c: CanvasItem, p: Vector2) -> void:
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-11, 2), p + Vector2(11, 2), p + Vector2(7, 9), p + Vector2(-7, 9)]), INK)
	c.draw_line(p + Vector2(0, 2), p + Vector2(0, -13), INK, 1.5)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(1, -12), p + Vector2(10, -3), p + Vector2(1, -1)]), Color(INK, 0.55))

static func _pin(c: CanvasItem, p: Vector2, label: String) -> void:
	# Brass & crimson cartographer's waypoint pin
	c.draw_line(p, p + Vector2(0, -18), INK, 2.5, true)
	c.draw_circle(p + Vector2(0, -21), 8.0, RED)
	c.draw_arc(p + Vector2(0, -21), 8.0, 0, TAU, 20, Color(0.95, 0.82, 0.42), 2.2, true)
	c.draw_circle(p + Vector2(-2, -23), 2.2, Color(1, 0.9, 0.7))
	if label != "":
		_text(c, p + Vector2(0, -33), label, 13, RED, true)

static func draw(c: CanvasItem, size: Vector2, points: Array, heading: float, trail: Array, ship: Vector2,
		pan := Vector2.ZERO, zoom := 1.0, waypoint := []) -> void:
	var L := layout(size, zoom)
	var mid: Vector2 = L.mid
	var inner: Rect2 = L.inner
	var scale: float = L.scale
	var center_world := ship + pan

	_sheet(c, L.sheet)
	c.draw_rect(inner, INK, false, 2.0)
	c.draw_rect(inner.grow(-4), INK, false, 1.0)

	var rose := Vector2(inner.end.x - 74, inner.position.y + 80)
	# Rhumb / sailing lines fanning out from the compass
	for i in 32:
		var far := rose + Vector2.UP.rotated(i * TAU / 32.0) * size.x
		var t := 1.0
		while t > 0.02 and not inner.has_point(rose.lerp(far, t)):
			t -= 0.01
		c.draw_line(rose, rose.lerp(far, t), Color(INK, 0.12), 1.0)

	# Wave marks stay fixed to the sea, so they move smoothly as you pan or sail
	var first := Vector2i((center_world / 210.0).floor())
	for x in range(-7, 8):
		for y in range(-5, 6):
			var cell := first + Vector2i(x, y)
			var world := Vector2(cell) * 210.0 + Vector2(hash(cell) % 120, hash(cell * 3) % 120)
			var at := mid + (world - center_world) * scale
			if inner.grow(-24).has_point(at):
				_waves(c, at)
	_serpent(c, Vector2(inner.position.x + 75, inner.end.y - 78))

	# The route already sailed, as a red dotted line
	for i in range(1, trail.size()):
		var a := mid + (Vector2(trail[i - 1][0], trail[i - 1][1]) - center_world) * scale
		var b := mid + (Vector2(trail[i][0], trail[i][1]) - center_world) * scale
		if inner.has_point(a) and inner.has_point(b) and a.distance_to(b) < 90.0:
			c.draw_dashed_line(a, b, RED, 2.0, 5.0)

	var title := Rect2(inner.position + Vector2(14, 14), Vector2(290, 56))
	var safe_draw := inner.grow(-26.0)
	var scale_rect := Rect2(inner.end.x - 260, inner.end.y - 54, 250, 48)
	var legend_rect := Rect2(inner.position.x + 12, inner.end.y - 42, 490, 34)
	var taken: Array[Rect2] = [
		Rect2(rose - Vector2(72, 76), Vector2(144, 154)),
		title.grow(6.0),
		scale_rect,
		legend_rect,
	]

	var found := 0
	var labels := []
	for point in points:
		if point.known:
			found += 1
		var world_p: Vector2 = ship + point.at
		var p: Vector2 = mid + (world_p - center_world) * scale
		var inside := safe_draw.has_point(p)
		if not inside:
			# Only show clean directional border pips for key destinations (mapped X, Port, Kingdom, or Voyage)
			if point.mapped or point.kind == "port" or point.get("mission", false) or point.get("kingdom", false):
				var edge_p := mid + (p - mid).normalized() * minf(inner.size.x * 0.46, inner.size.y * 0.45)
				edge_p = edge_p.clamp(inner.position + Vector2(18, 18), inner.end - Vector2(18, 18))
				var pip_col := Color(0.95, 0.76, 0.18) if point.get("kingdom", false) else (RED if (point.mapped or point.kind == "port") else BLUE)
				c.draw_circle(edge_p, 6.5, pip_col)
				c.draw_arc(edge_p, 9.5, 0, TAU, 16, INK, 1.5, true)
			continue
		if not point.known:
			_text(c, p + Vector2(0, 9), "?", 26, Color(INK, 0.65), true)
			continue
		if point.kind == "derelict":
			_ghost(c, p)
		else:
			_island(c, p, point, scale)
		if point.get("kingdom", false):
			c.draw_arc(p, 15.0, 0, TAU, 28, Color(0.95, 0.74, 0.16), 3.2, true)
			c.draw_circle(p + Vector2(0, -15), 5.0, RED)
			c.draw_circle(p + Vector2(0, -15), 3.0, Color(1.0, 0.86, 0.28))
		elif point.mapped:
			for d in [Vector2(11, 11), Vector2(11, -11)]:
				c.draw_line(p - d, p + d, RED, 5.0, true)
		elif point.kind == "port":
			c.draw_circle(p, 7, RED)
			c.draw_arc(p, 11, 0, TAU, 24, RED, 2.0, true)
		elif point.get("mission", false):
			c.draw_arc(p, 14, 0, TAU, 24, BLUE, 3.0, true)
		var wide := maxf(
			ThemeDB.fallback_font.get_string_size(point.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x,
			ThemeDB.fallback_font.get_string_size("%d m%s" % [int(point.at.length()), point.note], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		)
		var box := Rect2(p + Vector2(14, -8), Vector2(wide + 8.0, 32))
		# Flip label to left of island if near right border
		if box.end.x > inner.end.x - 16.0:
			box.position.x = p.x - wide - 20.0
		var tries := 0
		while tries < 8 and taken.any(func(other): return other.intersects(box)):
			box.position.y += 10.0 if tries % 2 == 0 else -18.0
			tries += 1
		# Strictly keep every label inside the parchment border!
		if inner.grow(-10.0).encloses(box):
			taken.append(box)
			labels.append([box.position, point.name, "%d m%s" % [int(point.at.length()), point.note]])

	for label in labels:
		_text(c, label[0] + Vector2(0, 13), label[1], 15)
		_text(c, label[0] + Vector2(0, 27), label[2], 12)

	# Course line & Custom Waypoint Pin
	var ship_screen := mid + (ship - center_world) * scale
	if waypoint.size() >= 2:
		var wp_world := Vector2(float(waypoint[0]), float(waypoint[1]))
		var wp_screen := mid + (wp_world - center_world) * scale
		if inner.has_point(ship_screen) and inner.has_point(wp_screen):
			c.draw_dashed_line(ship_screen, wp_screen, Color(RED, 0.75), 2.5, 8.0)
		var wp_label: String = str(waypoint[2]) if waypoint.size() >= 3 else "Pinned Course"
		if safe_draw.has_point(wp_screen):
			_pin(c, wp_screen, wp_label)
		else:
			var edge_wp := mid + (wp_screen - mid).normalized() * minf(inner.size.x * 0.45, inner.size.y * 0.44)
			edge_wp = edge_wp.clamp(inner.position + Vector2(18, 18), inner.end - Vector2(18, 18))
			_pin(c, edge_wp, "")

	# Our ship
	if inner.grow(-10.0).has_point(ship_screen):
		var dir := Vector2(-sin(heading), -cos(heading))
		var side := dir.orthogonal()
		c.draw_colored_polygon(PackedVector2Array([
			ship_screen + dir * 18, ship_screen + side * 8 + dir * 4,
			ship_screen + side * 7 - dir * 12, ship_screen - side * 7 - dir * 12,
			ship_screen - side * 8 + dir * 4]), INK)
		c.draw_line(ship_screen - side * 11 + dir * 2, ship_screen + side * 11 + dir * 2, Color(0.93, 0.86, 0.68), 3.0, true)

	_compass(c, rose, 46.0)
	c.draw_rect(title, Color(0.91, 0.8, 0.56))
	c.draw_rect(title, INK, false, 2.0)
	c.draw_rect(title.grow(-4), INK, false, 1.0)
	_text(c, title.position + Vector2(145, 27), "COLOR OF THE SEA", 22, RED, true)
	_text(c, title.position + Vector2(145, 46), "%d places charted  ·  Zoom %.1fx" % [found, zoom], 13, INK, true)

	# Bottom-left interaction legend
	_text(c, Vector2(inner.position.x + 18, inner.end.y - 16),
		"Drag: Pan   ·   Wheel: Zoom   ·   Click: Set Pin   ·   Right-Click: Clear Pin   ·   R: Center", 13, Color(INK, 0.85))

	# Dynamic scale bar (matches zoom accurately!)
	var bar_metres := 500.0 if zoom < 0.7 else (100.0 if zoom > 1.6 else 250.0)
	var bar_px := bar_metres * scale
	var bar := Vector2(inner.end.x - 24 - bar_px, inner.end.y - 18)
	for i in 5:
		c.draw_rect(Rect2(bar + Vector2(i * bar_px / 5.0, 0), Vector2(bar_px / 5.0, 6)), INK, i % 2 == 0)
	_text(c, bar + Vector2(0, -6), "%d m" % int(bar_metres), 13)
