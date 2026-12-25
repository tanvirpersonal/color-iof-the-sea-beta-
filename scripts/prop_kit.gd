class_name PropKit
# Extra buildings for creative build mode, made from simple shapes.

static var _mats := {}

static func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.88
		_mats[c] = m
	return _mats[c]

static func _add(root: Node3D, mesh: Mesh, c: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	mi.position = pos
	mi.rotation_degrees = rot
	root.add_child(mi)

static func _box(root: Node3D, size: Vector3, c: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	_add(root, MeshKit.box(size), c, pos, rot)

static func _cyl(root: Node3D, top: float, bottom: float, h: float, c: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	_add(root, MeshKit.cylinder(top, bottom, h, 10), c, pos, rot)

# Plaster walls, timber corners and a two-sided tiled roof
static func _cottage(root: Node3D, w: float, d: float, h: float, wall: Color, roof: Color) -> void:
	var wood := Color(0.28, 0.17, 0.09)
	_box(root, Vector3(w + 0.3, 1.2, d + 0.3), Color(0.42, 0.40, 0.36), Vector3(0, -0.35, 0))
	_box(root, Vector3(w, h, d), wall, Vector3(0, 0.25 + h * 0.5, 0))
	for x in [-w * 0.5, w * 0.5]:
		for z in [-d * 0.5, d * 0.5]:
			_box(root, Vector3(0.24, h, 0.24), wood, Vector3(x, 0.25 + h * 0.5, z))
	var rise := d * 0.34
	var slope := Vector2(d * 0.5 + 0.35, rise)
	for s in [-1.0, 1.0]:
		_box(root, Vector3(w + 0.7, 0.18, slope.length()), roof, Vector3(0, 0.25 + h + rise * 0.5, s * slope.x * 0.5),
			Vector3(rad_to_deg(atan2(rise, slope.x)) * s, 0, 0))
	for i in 4:  # stepped gables under the roof
		_box(root, Vector3(w - 0.1, rise / 4.0, d * (1.0 - (i + 0.5) / 4.0)), wall, Vector3(0, 0.25 + h + (i + 0.5) * rise / 4.0, 0))
	_box(root, Vector3(0.9, 1.5, 0.12), wood, Vector3(0, 1.0, d * 0.5 + 0.04))
	for x in [-w * 0.3, w * 0.3]:
		_box(root, Vector3(0.7, 0.6, 0.1), Color(1.0, 0.8, 0.35), Vector3(x, 1.4, d * 0.5 + 0.04))

static func build(type: String, root: Node3D) -> void:
	var wood := Color(0.42, 0.27, 0.14)
	var dark := Color(0.26, 0.16, 0.08)
	var stone := Color(0.55, 0.53, 0.50)
	match type:
		"barracks":
			_cottage(root, 6.4, 4.0, 2.6, Color(0.66, 0.56, 0.42), Color(0.55, 0.16, 0.10))
			_cyl(root, 0.07, 0.07, 3.0, dark, Vector3(3.6, 1.5, 2.0))
			_box(root, Vector3(1.0, 0.65, 0.06), Color(0.65, 0.08, 0.06), Vector3(4.1, 2.6, 2.0))
		"storage":
			_cottage(root, 4.2, 4.2, 2.4, wood, Color(0.22, 0.20, 0.24))
			for p in [Vector3(2.7, 0.5, 1.4), Vector3(2.7, 0.5, 0.4), Vector3(2.75, 1.45, 0.9)]:
				_cyl(root, 0.4, 0.4, 0.95, dark, p)
		"farm":
			_box(root, Vector3(5.6, 0.7, 5.6), Color(0.30, 0.18, 0.09), Vector3(0, -0.2, 0))
			for i in 4:
				for j in 5:
					_cyl(root, 0.06, 0.38, 0.6, Color(0.20, 0.50, 0.12), Vector3(-1.9 + i * 1.27, 0.45, -2.0 + j * 1.0))
			for i in 7:
				for z in [-2.8, 2.8]:
					_box(root, Vector3(0.14, 0.8, 0.14), wood, Vector3(-2.8 + i * 0.93, 0.4, z))
					_box(root, Vector3(0.14, 0.8, 0.14), wood, Vector3(z, 0.4, -2.8 + i * 0.93))
		"market":
			_box(root, Vector3(4.6, 0.6, 3.6), wood, Vector3(0, -0.15, 0))
			for x in [-2.0, 2.0]:
				for z in [-1.5, 1.5]:
					_cyl(root, 0.1, 0.1, 2.7, dark, Vector3(x, 1.5, z))
			for i in 6:
				_box(root, Vector3(0.82, 0.12, 4.0), Color(0.9, 0.86, 0.75) if i % 2 == 0 else Color(0.7, 0.16, 0.12), Vector3(-2.05 + i * 0.82, 2.95, 0))
			_box(root, Vector3(3.4, 0.9, 0.8), wood, Vector3(0, 0.6, 1.0))
			for i in 6:
				_cyl(root, 0.18, 0.22, 0.3, Color(0.95, 0.55 + 0.05 * i, 0.1), Vector3(-1.4 + i * 0.56, 1.2, 1.0))
		"windmill":
			_cyl(root, 1.3, 2.1, 6.0, Color(0.72, 0.64, 0.50), Vector3(0, 2.6, 0))
			_cyl(root, 0.05, 1.7, 1.6, Color(0.55, 0.16, 0.10), Vector3(0, 6.4, 0))
			for i in 4:
				var a := i * 90.0 + 45.0
				var dir := Vector3(cos(deg_to_rad(a)), sin(deg_to_rad(a)), 0)
				_box(root, Vector3(3.4, 0.8, 0.08), Color(0.88, 0.84, 0.72), Vector3(0, 5.0, 1.85) + dir * 1.8, Vector3(0, 0, a))
			_cyl(root, 0.3, 0.3, 0.6, dark, Vector3(0, 5.0, 1.7), Vector3(90, 0, 0))
		"stone_wall":
			_box(root, Vector3(6.0, 4.2, 1.1), stone, Vector3(0, 0.6, 0))
			_box(root, Vector3(6.0, 0.3, 1.45), Color(0.45, 0.43, 0.40), Vector3(0, 2.8, 0))
			for i in 5:
				_box(root, Vector3(0.7, 0.6, 1.3), stone, Vector3(-2.4 + i * 1.2, 3.25, 0))
		"decor":
			for i in 8:
				var a := i * TAU / 8.0
				_box(root, Vector3(0.45, 0.35, 0.45), stone, Vector3(cos(a), 0.15, sin(a)))
			for a in [0.0, 60.0, 120.0]:
				_cyl(root, 0.14, 0.14, 1.5, dark, Vector3(0, 0.25, 0), Vector3(90, a, 0))
			_cyl(root, 0.0, 0.45, 1.1, Color(1.0, 0.45, 0.05), Vector3(0, 0.85, 0))
			_cyl(root, 0.0, 0.25, 0.7, Color(1.0, 0.85, 0.2), Vector3(0.15, 0.9, 0.2))
