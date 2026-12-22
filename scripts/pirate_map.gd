class_name PirateMap
# Draws the sea chart as an old pirate map. All artwork is made here in code.

const INK := Color(0.24, 0.13, 0.05)
const RED := Color(0.62, 0.07, 0.04)

static var _paper: NoiseTexture2D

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
		_text(c, mid + pair[1] * (size + 11.0) + Vector2(0, 6), pair[0], 16, INK, true)

static func _waves(c: CanvasItem, at: Vector2) -> void:
	for k in 2:
		var o := at + Vector2(k * 7.0, k * 6.0)
		c.draw_arc(o, 5.0, PI, TAU, 8, Color(INK, 0.4), 1.2, true)
		c.draw_arc(o + Vector2(10, 0), 5.0, PI, TAU, 8, Color(INK, 0.4), 1.2, true)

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

static func draw(c: CanvasItem, size: Vector2, points: Array, heading: float, trail: Array, ship: Vector2) -> void:
	var mid := size / 2.0
	var half := minf(size.x / 2.9, size.y * 0.47)
	var sheet := Rect2(mid - Vector2(half * 1.4, half), Vector2(half * 2.8, half * 2.0))
	var inner := sheet.grow(-18.0)
	var scale := half / 560.0
	_sheet(c, sheet)
	c.draw_rect(inner, INK, false, 2.0)
	c.draw_rect(inner.grow(-4), INK, false, 1.0)
	var rose := Vector2(inner.end.x - 74, inner.position.y + 80)
	# Sailing lines fanning out from the compass
	for i in 32:
		var far := rose + Vector2.UP.rotated(i * TAU / 32.0) * size.x
		var t := 1.0
		while t > 0.02 and not inner.has_point(rose.lerp(far, t)):
			t -= 0.01
		c.draw_line(rose, rose.lerp(far, t), Color(INK, 0.13), 1.0)
	# Wave marks stay fixed to the sea, so they move as the ship does
	var first := Vector2i((ship / 210.0).floor())
	for x in range(-6, 7):
		for y in range(-4, 5):
			var cell := first + Vector2i(x, y)
			var world := Vector2(cell) * 210.0 + Vector2(hash(cell) % 120, hash(cell * 3) % 120)
			var at := mid + (world - ship) * scale
			if inner.grow(-24).has_point(at):
				_waves(c, at)
	_serpent(c, Vector2(inner.position.x + 75, inner.end.y - 62))
	# The route already sailed, as a red dotted line
	for i in range(1, trail.size()):
		var a := mid + (Vector2(trail[i - 1][0], trail[i - 1][1]) - ship) * scale
		var b := mid + (Vector2(trail[i][0], trail[i][1]) - ship) * scale
		if inner.has_point(a) and inner.has_point(b) and a.distance_to(b) < 80.0:
			c.draw_dashed_line(a, b, RED, 2.0, 5.0)
	var found := 0
	var labels := []
	var taken: Array[Rect2] = [Rect2(rose - Vector2(70, 75), Vector2(140, 150))]  # keep the compass clear
	for point in points:
		if point.known:
			found += 1
		var p: Vector2 = mid + point.at * scale
		var inside := inner.grow(-30.0).has_point(p)
		if not inside:
			if not point.known:
				continue
			p = p.clamp(inner.position + Vector2(24, 90), inner.end - Vector2(180, 60))
			if point.known:
				c.draw_circle(p, 5, INK)  # off the sheet: held at its edge
		if not point.known:
			_text(c, p + Vector2(0, 9), "?", 28, Color(INK, 0.65), true)
			continue
		if point.kind == "derelict":
			_ghost(c, p)
		elif inside:
			_island(c, p, point, scale)
		if point.mapped:
			for d in [Vector2(11, 11), Vector2(11, -11)]:
				c.draw_line(p - d, p + d, RED, 5.0, true)
		elif point.kind == "port":
			c.draw_circle(p, 8, RED)
			c.draw_arc(p, 12, 0, TAU, 24, RED, 2.0, true)
		var wide := ThemeDB.fallback_font.get_string_size(point.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var box := Rect2(p + Vector2(14, -6), Vector2(wide, 32))
		while taken.any(func(other): return other.intersects(box)):
			box.position.y += 8.0
		taken.append(box)
		labels.append([box.position, point.name, "%d m%s" % [int(point.at.length()), point.note]])
	for label in labels:
		_text(c, label[0] + Vector2(0, 13), label[1], 16)
		_text(c, label[0] + Vector2(0, 28), label[2], 12)
	# Our ship
	var dir := Vector2(-sin(heading), -cos(heading))
	var side := dir.orthogonal()
	c.draw_colored_polygon(PackedVector2Array([mid + dir * 18, mid + side * 8 + dir * 4, mid + side * 7 - dir * 12, mid - side * 7 - dir * 12, mid - side * 8 + dir * 4]), INK)
	c.draw_line(mid - side * 11 + dir * 2, mid + side * 11 + dir * 2, Color(0.93, 0.86, 0.68), 3.0, true)
	_compass(c, rose, 46.0)
	var title := Rect2(inner.position + Vector2(14, 14), Vector2(290, 56))
	c.draw_rect(title, Color(0.91, 0.8, 0.56))
	c.draw_rect(title, INK, false, 2.0)
	c.draw_rect(title.grow(-4), INK, false, 1.0)
	_text(c, title.position + Vector2(145, 27), "COLOR OF THE SEA", 22, RED, true)
	_text(c, title.position + Vector2(145, 46), "%d places charted" % found, 13, INK, true)
	var bar := Vector2(inner.end.x - 24 - 250.0 * scale, inner.end.y - 18)
	for i in 5:
		c.draw_rect(Rect2(bar + Vector2(i * 50.0 * scale, 0), Vector2(50.0 * scale, 6)), INK, i % 2 == 0)
	_text(c, bar + Vector2(0, -6), "250 m", 13)
