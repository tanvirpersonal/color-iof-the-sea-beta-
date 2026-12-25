extends RefCounted
# The people of the sea, built in code: captain, crew guards and raiders.
# Same joints as the old model (LegL, LegR, ArmL, ArmR, Head, HandLantern), facing -Z.
# Each joint is one vertex-coloured mesh, so a whole person costs about six draws.

const SKIN := Color("d99a6c")
const LEATHER := Color("4a2c17")
const BOOT := Color("2a1a10")
const GOLD := Color("e6b84a")
const LINEN := Color("efe6cf")
const HAIR := Color("2e1b0e")
const TROUSERS := Color("3a3a46")

# coat colour, hat ("tricorn", "bandana" or "cap"), beard, eyepatch, plume
const STYLES := {
	"captain": [Color("8e1f24"), "tricorn", true, false, true],
	"guard": [Color("23487a"), "cap", false, false, false],
	"raider": [Color("6b2a1c"), "bandana", true, true, false],
	"gunner": [Color("3b4048"), "bandana", false, false, false],
	"raider_captain": [Color("20161c"), "tricorn", true, true, true],
}

# Faces: skin, hair, eyes, nose size, brow slant (+ is fierce), scar, earring
const LOOKS := {
	"captain": [Color("d8986a"), Color("2a170a"), Color("2f6f8f"), 1.0, 10.0, true, true],
	"guard": [Color("e8b185"), Color("8a4f22"), Color("4a6b32"), 0.88, -2.0, false, false],
	"raider": [Color("b9774d"), Color("17100c"), Color("5a3a1c"), 1.16, 17.0, true, true],
	"gunner": [Color("8d5a3a"), Color("120d0b"), Color("3d2614"), 1.05, 8.0, false, true],
	"raider_captain": [Color("c58a68"), Color("5a5654"), Color("7a2020"), 1.1, 20.0, true, true],
}

static var _cloth: StandardMaterial3D
static var _cache := {}  # style -> {joint: ArrayMesh}

static func make(style := "captain") -> Node3D:
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.vertex_color_use_as_albedo = true
		_cloth.vertex_color_is_srgb = true
		_cloth.roughness = 0.82
		_cloth.rim_enabled = true
		_cloth.rim = 0.25
	if not _cache.has(style):
		_cache[style] = _sculpt(STYLES[style])
	var root := Node3D.new()
	root.name = "CaptainRoot"
	var joints := {"Body": Vector3.ZERO, "Head": Vector3(0, 1.46, 0), "LegL": Vector3(-0.13, 0.8, 0),
		"LegR": Vector3(0.13, 0.8, 0), "ArmL": Vector3(-0.3, 1.36, 0), "ArmR": Vector3(0.3, 1.36, 0)}
	for joint in joints:
		var pivot := Node3D.new()
		pivot.name = joint
		pivot.position = joints[joint]
		root.add_child(pivot)
		var mesh := MeshInstance3D.new()
		mesh.mesh = _cache[style][joint]
		mesh.material_override = _cloth
		pivot.add_child(mesh)
	var lantern := Node3D.new()
	lantern.name = "HandLantern"
	lantern.position = Vector3(0, -0.6, -0.08)
	lantern.visible = false
	root.get_node("ArmL").add_child(lantern)
	MeshKit.add(lantern, MeshKit.box(Vector3(0.13, 0.03, 0.13)), Color(0.2, 0.17, 0.12), Vector3(0, -0.01, 0))
	MeshKit.add(lantern, MeshKit.box(Vector3(0.11, 0.03, 0.11)), Color(0.2, 0.17, 0.12), Vector3(0, -0.19, 0))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.8, 0.4)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.65, 0.2)
	glow.emission_energy_multiplier = 2.0
	var flame := MeshKit.add(lantern, MeshKit.box(Vector3(0.08, 0.14, 0.08)), Color.WHITE, Vector3(0, -0.1, 0))
	flame.material_override = glow
	return root

# ---- shaping ----

static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 14
	m.rings = 7
	return m

static func _pill(r: float, tall: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = tall
	m.radial_segments = 12
	m.rings = 4
	return m

# Adds one shape to a joint's list: [mesh, colour, position, rotation in degrees, scale]
static func _part(list: Array, mesh: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> void:
	list.append([mesh, col, Transform3D(Basis.from_euler(rot * PI / 180.0) * Basis.from_scale(sc), pos)])

static func _weld(list: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for item in list:
		var arrays: Array = (item[0] as PrimitiveMesh).get_mesh_arrays()
		var at: Transform3D = item[2]
		var tilt: Basis = at.basis.inverse().transposed()
		var base := verts.size()
		for v in arrays[Mesh.ARRAY_VERTEX]:
			verts.append(at * v)
			colours.append(item[1])
		for n in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((tilt * n).normalized())
		for i in arrays[Mesh.ARRAY_INDEX]:
			indices.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh

static func _ring(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 14
	m.ring_segments = 6
	return m

static func _lock(wide: float, long: float) -> CylinderMesh:  # a tapering strand of hair
	return MeshKit.cylinder(wide, wide * 0.12, long, 7)

# The head, feature by feature. Its middle is at y 0.17 and it looks along -Z.
static func _face(head: Array, style: Array, dark: Color, coat: Color) -> void:
	var look: Array = LOOKS[STYLES.find_key(style)]
	var skin: Color = look[0]
	var hair: Color = look[1]
	var shade := skin.darkened(0.14)
	var rosy := skin.lerp(Color("c75a4a"), 0.22)
	var lip := skin.lerp(Color("8f2f2a"), 0.45)
	var nose: float = look[3]

	# neck, skull, jaw, chin and cheeks
	_part(head, MeshKit.cylinder(0.068, 0.078, 0.11, 12), shade, Vector3(0, 0.02, 0.005))
	_part(head, _ball(0.165), skin, Vector3(0, 0.175, 0), Vector3.ZERO, Vector3(0.93, 1.05, 0.95))
	_part(head, _ball(0.1), skin, Vector3(0, 0.098, -0.042), Vector3.ZERO, Vector3(1.22, 0.78, 1.08))
	_part(head, _ball(0.032), skin, Vector3(0, 0.058, -0.112), Vector3.ZERO, Vector3(1.3, 0.85, 1))
	for s in [-1.0, 1.0]:
		_part(head, _ball(0.043), skin.lerp(rosy, 0.18), Vector3(0.076 * s, 0.14, -0.096), Vector3.ZERO, Vector3(1, 0.78, 0.5))

	# eyes: socket, white, iris, pupil, glint, lids and brows
	for s in [-1.0, 1.0]:
		var x: float = 0.056 * s
		if not (style[3] and s > 0.0):
			_part(head, _ball(0.033), shade, Vector3(x, 0.197, -0.132), Vector3.ZERO, Vector3(1.15, 0.8, 0.55))
			_part(head, _ball(0.024), Color("f3ede4"), Vector3(x, 0.195, -0.143), Vector3.ZERO, Vector3(1.12, 0.74, 0.6))
			_part(head, _ball(0.0135), look[2], Vector3(x * 0.98, 0.194, -0.1545), Vector3.ZERO, Vector3(1, 1, 0.45))
			_part(head, _ball(0.0068), Color("0c0806"), Vector3(x * 0.98, 0.194, -0.1605), Vector3.ZERO, Vector3(1, 1, 0.45))
			_part(head, _ball(0.0028), Color.WHITE, Vector3(x * 0.98 - 0.005, 0.199, -0.1632))
			_part(head, _pill(0.0075, 0.064), shade, Vector3(x, 0.212, -0.152), Vector3(0, 8.0 * s, 90))
			_part(head, _pill(0.0048, 0.052), skin, Vector3(x, 0.178, -0.151), Vector3(0, 8.0 * s, 90))
		var slant: float = look[4] * s
		_part(head, _pill(0.0092, 0.056), hair, Vector3(0.04 * s, 0.234 - look[4] * 0.0004, -0.155), Vector3(0, 8.0 * s, 90.0 + slant))
		_part(head, _pill(0.0072, 0.046), hair, Vector3(0.082 * s, 0.237 + look[4] * 0.0002, -0.141), Vector3(0, 26.0 * s, 90.0 - 8.0 * s))

	# nose: bridge, tip and wings
	_part(head, _pill(0.017 * nose, 0.082), skin, Vector3(0, 0.172, -0.152), Vector3(20, 0, 0))
	_part(head, _ball(0.0255 * nose), rosy, Vector3(0, 0.14, -0.167))
	for s in [-1.0, 1.0]:
		_part(head, _ball(0.0165 * nose), skin, Vector3(0.022 * s * nose, 0.136, -0.156))
		_part(head, _ball(0.0058), Color("4a2418"), Vector3(0.012 * s * nose, 0.126, -0.17), Vector3.ZERO, Vector3(1, 0.6, 1))

	# mouth
	_part(head, _pill(0.0058, 0.062), lip.darkened(0.2), Vector3(0, 0.1, -0.154), Vector3(0, 0, 90))
	_part(head, _pill(0.0082, 0.046), lip, Vector3(0, 0.087, -0.155), Vector3(0, 0, 90))

	# ears, with a gold ring for those who wear one
	for s in [-1.0, 1.0]:
		_part(head, _ball(0.038), skin, Vector3(0.153 * s, 0.17, 0.004), Vector3(0, 14.0 * s, 0), Vector3(0.48, 1.15, 0.85))
		_part(head, _ball(0.02), shade.darkened(0.12), Vector3(0.168 * s, 0.17, -0.004), Vector3.ZERO, Vector3(0.35, 1.2, 0.8))
	if look[6]:
		_part(head, _ring(0.017, 0.026), GOLD, Vector3(-0.162, 0.112, 0.002), Vector3(90, 90, 0))

	if look[5]:  # an old sabre cut across the cheek
		var scar := skin.lerp(Color("f2c0b0"), 0.6)
		_part(head, MeshKit.box(Vector3(0.008, 0.075, 0.006)), scar, Vector3(-0.088, 0.152, -0.1375), Vector3(0, 34, -38))
		for i in 3:
			_part(head, MeshKit.box(Vector3(0.026, 0.005, 0.006)), scar, Vector3(-0.104 + i * 0.017, 0.133 + i * 0.019, -0.136 - i * 0.002), Vector3(0, 34, -38))

	# hair: crown, sideburns and locks down the back
	_part(head, _ball(0.168), hair, Vector3(0, 0.198, 0.032), Vector3.ZERO, Vector3(0.99, 0.98, 0.95))
	for s in [-1.0, 1.0]:
		_part(head, _lock(0.024, 0.11), hair, Vector3(0.14 * s, 0.14, -0.052), Vector3(-8, 0, 4.0 * s))
	for i in 7:
		var across := (i - 3) / 3.0
		_part(head, _lock(0.036, 0.2 - absf(across) * 0.04), hair.lightened(0.06 if i % 2 == 0 else 0.0),
			Vector3(across * 0.12, 0.08, 0.15 - absf(across) * 0.055), Vector3(-12, 0, across * 14.0))

	if style[3]:  # eyepatch and its strap
		var black := Color("14100e")
		_part(head, _ball(0.037), black, Vector3(0.058, 0.196, -0.147), Vector3(0, -12, 0), Vector3(1.12, 0.95, 0.5))
		_part(head, _ball(0.007), GOLD, Vector3(0.058, 0.2, -0.167))
		_part(head, _ring(0.152, 0.163), black, Vector3(0, 0.226, 0), Vector3(-9, 0, -17), Vector3(0.99, 1, 1.0))

	if style[2]:  # moustache with curled tips, then a beard of many strands
		for s in [-1.0, 1.0]:
			_part(head, _pill(0.0155, 0.062), hair, Vector3(0.032 * s, 0.113, -0.166), Vector3(0, 14.0 * s, 72.0 * s))
			_part(head, _pill(0.0095, 0.042), hair, Vector3(0.069 * s, 0.108, -0.154), Vector3(0, 30.0 * s, 96.0 * s))
			_part(head, _ball(0.0085), hair, Vector3(0.089 * s, 0.117, -0.144))
		_part(head, _ball(0.078), hair, Vector3(0, 0.048, -0.066), Vector3.ZERO, Vector3(1.35, 0.72, 1.05))
		for s in [-1.0, 1.0]:
			_part(head, _pill(0.028, 0.11), hair, Vector3(0.112 * s, 0.092, -0.07), Vector3(20, 0, 30.0 * s))
		for i in 9:
			var across := (i - 4) / 4.0
			var long := 0.12 - absf(across) * 0.055
			_part(head, _lock(0.028, long), hair.lightened(0.09 if i % 2 == 0 else 0.0),
				Vector3(across * 0.096, 0.038 - long * 0.36 + absf(across) * 0.032, -0.135 + across * across * 0.055), Vector3(12, 0, across * 24.0))
		_part(head, _ball(0.041), hair, Vector3(0, 0.048, -0.116), Vector3.ZERO, Vector3(1.4, 0.78, 0.85))
		if style[4]:  # the captains braid theirs and tie it with gold
			for s in [-1.0, 1.0]:
				for i in 3:
					_part(head, _ball(0.017 - i * 0.002), hair, Vector3(0.036 * s, -0.02 - i * 0.024, -0.14))
				_part(head, _ring(0.008, 0.016), GOLD, Vector3(0.036 * s, -0.09, -0.14))
	else:  # a shade of stubble
		_part(head, _ball(0.033), skin.lerp(hair, 0.16), Vector3(0, 0.054, -0.112), Vector3.ZERO, Vector3(1.33, 0.82, 1.02))

	match style[1]:
		"tricorn":
			var felt := Color("241a14")
			_part(head, MeshKit.cylinder(0.3, 0.29, 0.022, 3), felt, Vector3(0, 0.3, 0.008), Vector3(0, 180, 0), Vector3(1.05, 1, 1.02))
			for yaw in [0.0, 120.0, 240.0]:  # the three turned-up sides
				var out := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw)))
				var tilt := Vector3(30, yaw, 0)
				var up := Basis.from_euler(tilt * PI / 180.0).y
				var foot := Vector3(0, 0.305, 0.008) + out * 0.148
				_part(head, MeshKit.box(Vector3(0.4, 0.086, 0.018)), felt, foot + up * 0.043, tilt)
				_part(head, _pill(0.009, 0.41), GOLD, foot + up * 0.09, Vector3(30, yaw, 90))
			_part(head, _ball(0.15), felt.lightened(0.04), Vector3(0, 0.335, 0.008), Vector3.ZERO, Vector3(1, 0.9, 1))
			_part(head, MeshKit.cylinder(0.153, 0.153, 0.032, 16), dark, Vector3(0, 0.352, 0.008))
			_part(head, _ball(0.022), GOLD, Vector3(0.1, 0.357, -0.108), Vector3.ZERO, Vector3(1, 1, 0.5))
		"bandana":
			var wrap := coat.lightened(0.2)
			_part(head, _ball(0.173), wrap, Vector3(0, 0.248, 0.014), Vector3(-10, 0, 0), Vector3(1.0, 0.66, 1.02))
			_part(head, _ring(0.148, 0.174), wrap.darkened(0.15), Vector3(0, 0.262, 0.002), Vector3(-10, 0, 0), Vector3(0.98, 1.3, 1.0))
			_part(head, _ball(0.032), wrap, Vector3(0.07, 0.235, 0.17))
			for s in [-1.0, 1.0]:
				_part(head, _lock(0.028, 0.14), wrap, Vector3(0.07 + 0.028 * s, 0.17, 0.19), Vector3(20, 0, 22.0 * s))
		"cap":
			_part(head, _ball(0.172), dark, Vector3(0, 0.276, 0.01), Vector3.ZERO, Vector3(1.02, 0.6, 1.04))
			_part(head, MeshKit.cylinder(0.168, 0.17, 0.038, 18), coat, Vector3(0, 0.276, 0.01))
			_part(head, _ball(0.02), GOLD, Vector3(0, 0.278, -0.162), Vector3.ZERO, Vector3(1, 1, 0.5))
	if style[4]:  # a plume of three feathers
		for i in 3:
			_part(head, _pill(0.03 - i * 0.005, 0.27 - i * 0.05), Color("d8332c").lightened(i * 0.12),
				Vector3(0.17 + i * 0.012, 0.44 - i * 0.022, 0.05 + i * 0.045), Vector3(24.0 + i * 16.0, 0, -34.0 - i * 8.0), Vector3(0.5, 1, 1))

static func _sculpt(style: Array) -> Dictionary:
	var coat: Color = style[0]
	var dark := coat.darkened(0.3)
	var body := []
	var flat := Vector3(1, 1, 0.72)
	_part(body, MeshKit.cylinder(0.25, 0.19, 0.46, 14), coat, Vector3(0, 1.17, 0), Vector3.ZERO, flat)
	_part(body, _pill(0.12, 0.62), coat, Vector3(0, 1.35, 0), Vector3(0, 0, 90), Vector3(0.85, 1, 0.9))
	_part(body, MeshKit.cylinder(0.19, 0.2, 0.16, 14), TROUSERS, Vector3(0, 0.86, 0), Vector3.ZERO, Vector3(1, 1, 0.75))
	_part(body, MeshKit.cylinder(0.21, 0.21, 0.09, 14), LEATHER, Vector3(0, 0.95, 0), Vector3.ZERO, Vector3(1, 1, 0.76))
	_part(body, MeshKit.box(Vector3(0.11, 0.09, 0.03)), GOLD, Vector3(0, 0.95, -0.165))
	# coat tails, open at the front so the legs swing free
	_part(body, MeshKit.box(Vector3(0.38, 0.46, 0.04)), dark, Vector3(0, 0.71, 0.17), Vector3(-10, 0, 0))
	for s in [-1.0, 1.0]:
		_part(body, MeshKit.box(Vector3(0.04, 0.4, 0.24)), coat, Vector3(0.21 * s, 0.74, 0.05), Vector3(0, 0, 9.0 * s))
		_part(body, MeshKit.box(Vector3(0.05, 0.4, 0.03)), GOLD, Vector3(0.085 * s, 1.21, -0.172), Vector3(-5, 0, -7.0 * s))
		for i in 3:
			_part(body, _ball(0.017), GOLD, Vector3(0.13 * s, 1.26 - i * 0.1, -0.166 + i * 0.008))
		_part(body, _ball(0.1), GOLD.darkened(0.15), Vector3(0.29 * s, 1.43, 0), Vector3.ZERO, Vector3(1, 0.4, 1))
	_part(body, MeshKit.box(Vector3(0.1, 0.34, 0.04)), LINEN, Vector3(0, 1.22, -0.155), Vector3(-5, 0, 0))
	_part(body, MeshKit.box(Vector3(0.06, 0.72, 0.02)), LEATHER, Vector3(0.0, 1.16, -0.185), Vector3(-4, 0, 38))

	var head := []
	_face(head, style, dark, coat)

	var out := {"Body": _weld(body), "Head": _weld(head)}
	for s in [-1.0, 1.0]:
		var leg := []
		_part(leg, _pill(0.095, 0.48), TROUSERS, Vector3(0, -0.19, 0))
		_part(leg, MeshKit.cylinder(0.095, 0.075, 0.36, 12), BOOT, Vector3(0, -0.57, 0))
		_part(leg, MeshKit.cylinder(0.122, 0.102, 0.09, 12), LEATHER, Vector3(0, -0.4, 0))
		_part(leg, _pill(0.082, 0.27), BOOT, Vector3(0, -0.728, -0.055), Vector3(90, 0, 0), Vector3(1, 1, 0.85))
		out["LegL" if s < 0.0 else "LegR"] = _weld(leg)
		var arm := []
		_part(arm, _pill(0.082, 0.34), coat, Vector3(0.012 * s, -0.13, 0), Vector3(0, 0, 5.0 * s))
		_part(arm, _pill(0.068, 0.3), coat, Vector3(0.026 * s, -0.37, 0))
		_part(arm, MeshKit.cylinder(0.078, 0.095, 0.1, 12), dark, Vector3(0.03 * s, -0.47, 0))
		_part(arm, MeshKit.cylinder(0.098, 0.098, 0.022, 12), GOLD, Vector3(0.03 * s, -0.52, 0))
		_part(arm, _ball(0.062), SKIN, Vector3(0.03 * s, -0.58, 0), Vector3.ZERO, Vector3(0.9, 1.1, 1))
		out["ArmL" if s < 0.0 else "ArmR"] = _weld(arm)
	return out
