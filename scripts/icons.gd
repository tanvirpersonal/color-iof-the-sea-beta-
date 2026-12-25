class_name Icons
# Small vector icons drawn in code for crisp HUD and touch controls.

static func draw(c: CanvasItem, name: String, p: Vector2, r: float, col := Color.WHITE) -> void:
	var w := maxf(r * 0.14, 2.0)
	var line := func(points: Array):
		var out := PackedVector2Array()
		for q in points:
			out.append(p + q * r)
		c.draw_polyline(out, col, w, true)
	match name:
		"menu":
			for y in [-0.6, 0.0, 0.6]:
				line.call([Vector2(-0.8, y), Vector2(0.8, y)])
		"more":
			for x in [-0.65, 0.0, 0.65]:
				c.draw_circle(p + Vector2(x, 0) * r, r * 0.2, col)
		"close":
			line.call([Vector2(-0.7, -0.7), Vector2(0.7, 0.7)])
			line.call([Vector2(0.7, -0.7), Vector2(-0.7, 0.7)])
		"map":
			line.call([Vector2(-1, -0.6), Vector2(-0.33, -0.85), Vector2(0.33, -0.6), Vector2(1, -0.85), Vector2(1, 0.6), Vector2(0.33, 0.85), Vector2(-0.33, 0.6), Vector2(-1, 0.85), Vector2(-1, -0.6)])
			line.call([Vector2(-0.33, -0.85), Vector2(-0.33, 0.6)])
			line.call([Vector2(0.33, -0.6), Vector2(0.33, 0.85)])
		"cloud":
			line.call([Vector2(-0.7, 0.5), Vector2(-1, 0.1), Vector2(-0.6, -0.2), Vector2(-0.3, -0.7), Vector2(0.35, -0.7), Vector2(0.6, -0.2), Vector2(1, 0.1), Vector2(0.7, 0.5), Vector2(-0.7, 0.5)])
		"moon":
			var points: Array = []
			for i in 13:
				points.append(Vector2.from_angle(PI * 0.25 + i * PI * 1.5 / 12.0) * 0.9)
			for i in 7:
				points.append(points[12].lerp(points[0], i / 6.0) - Vector2(sin(i * PI / 6.0) * 0.75, 0))
			line.call(points)
		"anchor":
			c.draw_arc(p + Vector2(0, -0.7) * r, r * 0.22, 0, TAU, 16, col, w, true)
			line.call([Vector2(0, -0.48), Vector2(0, 0.9)])
			line.call([Vector2(-0.45, -0.2), Vector2(0.45, -0.2)])
			line.call([Vector2(-0.8, 0.2), Vector2(-0.55, 0.7), Vector2(0, 0.9), Vector2(0.55, 0.7), Vector2(0.8, 0.2)])
		"wheel":
			c.draw_arc(p, r * 0.6, 0, TAU, 24, col, w, true)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0)
				line.call([d * 0.2, d])
		"sail":
			line.call([Vector2(0, -1), Vector2(0, 0.6)])
			line.call([Vector2(0.1, -0.85), Vector2(0.8, 0.35), Vector2(0.1, 0.35), Vector2(0.1, -0.85)])
			line.call([Vector2(-0.9, 0.6), Vector2(-0.6, 0.95), Vector2(0.6, 0.95), Vector2(0.9, 0.6), Vector2(-0.9, 0.6)])
		"down":
			line.call([Vector2(0, -0.8), Vector2(0, 0.6)])
			line.call([Vector2(-0.5, 0.15), Vector2(0, 0.65), Vector2(0.5, 0.15)])
			line.call([Vector2(-0.8, 0.95), Vector2(0.8, 0.95)])
		"up":
			line.call([Vector2(0, 0.75), Vector2(0, -0.65)])
			line.call([Vector2(-0.52, -0.15), Vector2(0, -0.7), Vector2(0.52, -0.15)])
			line.call([Vector2(-0.75, 0.9), Vector2(0.75, 0.9)])
		"boat":
			line.call([Vector2(-1, 0), Vector2(1, 0), Vector2(0.55, 0.6), Vector2(-0.55, 0.6), Vector2(-1, 0)])
			line.call([Vector2(-0.5, -0.7), Vector2(0.2, 0)])
		"chest":
			line.call([Vector2(-0.85, -0.1), Vector2(-0.85, 0.7), Vector2(0.85, 0.7), Vector2(0.85, -0.1), Vector2(-0.85, -0.1), Vector2(-0.6, -0.65), Vector2(0.6, -0.65), Vector2(0.85, -0.1)])
			line.call([Vector2(0, -0.1), Vector2(0, 0.25)])
		"coin":
			c.draw_arc(p, r * 0.8, 0, TAU, 24, col, w, true)
			c.draw_arc(p, r * 0.4, 0, TAU, 16, col, w, true)
		"hull":
			line.call([Vector2(0, -0.9), Vector2(0.8, -0.55), Vector2(0.65, 0.4), Vector2(0, 0.95), Vector2(-0.65, 0.4), Vector2(-0.8, -0.55), Vector2(0, -0.9)])
		"star":
			var points: Array = []
			for i in 11:
				points.append(Vector2.from_angle(i * TAU / 10.0 - PI / 2.0) * (1.0 if i % 2 == 0 else 0.45))
			line.call(points)
		"spyglass":
			line.call([Vector2(-0.85, 0.45), Vector2(0.65, -0.45)])
			line.call([Vector2(-0.65, 0.75), Vector2(0.85, -0.15)])
			line.call([Vector2(-0.85, 0.45), Vector2(-0.65, 0.75)])
			line.call([Vector2(0.65, -0.45), Vector2(0.85, -0.15)])
			line.call([Vector2(-0.15, 0.03), Vector2(0.05, 0.33)])
		"lantern":
			line.call([Vector2(-0.45, -0.45), Vector2(0.45, -0.45), Vector2(0.35, 0.65), Vector2(-0.35, 0.65), Vector2(-0.45, -0.45)])
			line.call([Vector2(-0.25, -0.75), Vector2(0.25, -0.75)])
			c.draw_circle(p + Vector2(0, 0.1) * r, r * 0.2, col)
		"pin":
			c.draw_circle(p + Vector2(0, -0.35) * r, r * 0.42, col)
			line.call([Vector2(0, 0.05), Vector2(0, 0.9)])
		"swap":
			line.call([Vector2(-0.75, -0.35), Vector2(0.75, -0.35), Vector2(0.35, -0.75)])
			line.call([Vector2(0.75, -0.35), Vector2(0.35, 0.05)])
			line.call([Vector2(0.75, 0.35), Vector2(-0.75, 0.35), Vector2(-0.35, 0.75)])
			line.call([Vector2(-0.75, 0.35), Vector2(-0.35, -0.05)])
		"eye":
			var top_arc: Array = []
			var bot_arc: Array = []
			for i in 9:
				var u := float(i) / 8.0 * 2.0 - 1.0
				var y := (1.0 - u * u) * 0.52
				top_arc.append(Vector2(u * 0.9, -y))
				bot_arc.append(Vector2(u * 0.9, y))
			line.call(top_arc)
			line.call(bot_arc)
			c.draw_arc(p, r * 0.28, 0, TAU, 16, col, w, true)
			c.draw_circle(p, r * 0.12, col)
		"cannon":
			line.call([Vector2(-0.85, 0.1), Vector2(0.85, -0.35), Vector2(0.92, -0.05), Vector2(-0.75, 0.45), Vector2(-0.85, 0.1)])
			c.draw_arc(p + Vector2(-0.25, 0.52) * r, r * 0.30, 0, TAU, 14, col, w, true)
			c.draw_circle(p + Vector2(-0.92, 0.28) * r, r * 0.13, col)
		"sword":
			line.call([Vector2(-0.72, 0.72), Vector2(0.78, -0.78)])
			line.call([Vector2(-0.55, 0.15), Vector2(-0.15, 0.55)])
			c.draw_arc(p + Vector2(-0.52, 0.52) * r, r * 0.22, -PI * 0.25, PI * 0.75, 10, col, w, true)
		"rifle":
			line.call([Vector2(-0.9, 0.45), Vector2(-0.35, 0.15), Vector2(0.92, -0.45)])
			line.call([Vector2(-0.9, 0.45), Vector2(-0.72, 0.72), Vector2(-0.28, 0.25)])
			line.call([Vector2(-0.15, 0.05), Vector2(-0.08, -0.22)])
		"skull":
			c.draw_arc(p + Vector2(0, -0.15) * r, r * 0.58, PI * 0.82, TAU + PI * 0.18, 18, col, w, true)
			line.call([Vector2(-0.34, 0.28), Vector2(-0.34, 0.68), Vector2(0.34, 0.68), Vector2(0.34, 0.28)])
			c.draw_circle(p + Vector2(-0.22, -0.15) * r, r * 0.13, col)
			c.draw_circle(p + Vector2(0.22, -0.15) * r, r * 0.13, col)
		"repair":
			line.call([Vector2(-0.75, 0.75), Vector2(0.35, -0.35)])
			line.call([Vector2(0.05, -0.65), Vector2(0.68, -0.02), Vector2(0.48, 0.18), Vector2(-0.15, -0.45), Vector2(0.05, -0.65)])
		"aim":
			c.draw_arc(p, r * 0.68, 0, TAU, 24, col, w, true)
			for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				line.call([d * 0.32, d * 0.92])
		"heart":
			line.call([Vector2(0, 0.78), Vector2(-0.82, -0.05), Vector2(-0.52, -0.68), Vector2(0, -0.30), Vector2(0.52, -0.68), Vector2(0.82, -0.05), Vector2(0, 0.78)])
		_:  # use
			c.draw_arc(p, r * 0.75, 0, TAU, 24, col, w, true)
			c.draw_circle(p, r * 0.3, col)
