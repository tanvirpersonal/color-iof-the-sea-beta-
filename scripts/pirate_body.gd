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
	_part(head, MeshKit.cylinder(0.065, 0.075, 0.1, 10), SKIN.darkened(0.12), Vector3(0, 0.02, 0))
	_part(head, _ball(0.165), SKIN, Vector3(0, 0.17, 0), Vector3.ZERO, Vector3(0.95, 1.05, 0.95))
	_part(head, _ball(0.17), HAIR, Vector3(0, 0.18, 0.035), Vector3.ZERO, Vector3(1.02, 1.0, 0.95))
	_part(head, _ball(0.036), SKIN.darkened(0.08), Vector3(0, 0.155, -0.165), Vector3.ZERO, Vector3(0.9, 1.1, 1))
	for s in [-1.0, 1.0]:
		_part(head, _ball(0.024), Color.WHITE, Vector3(0.056 * s, 0.2, -0.145), Vector3.ZERO, Vector3(1, 0.85, 0.6))
		_part(head, _ball(0.013), Color("1c120c"), Vector3(0.055 * s, 0.199, -0.161))
		_part(head, MeshKit.box(Vector3(0.075, 0.022, 0.025)), HAIR, Vector3(0.06 * s, 0.245, -0.15), Vector3(0, 0, 10.0 * s))
		_part(head, _ball(0.036), SKIN, Vector3(0.155 * s, 0.17, 0))
	if style[3]:
		_part(head, _ball(0.042), Color("14100e"), Vector3(0.058, 0.2, -0.15), Vector3.ZERO, Vector3(1.1, 0.95, 0.55))
		_part(head, MeshKit.box(Vector3(0.34, 0.018, 0.018)), Color("14100e"), Vector3(0, 0.245, -0.135), Vector3(0, 0, -17))
	if style[2]:
		_part(head, _ball(0.12), HAIR, Vector3(0, 0.055, -0.065), Vector3.ZERO, Vector3(1.05, 0.95, 0.72))
		for s in [-1.0, 1.0]:
			_part(head, _pill(0.022, 0.1), HAIR, Vector3(0.042 * s, 0.11, -0.158), Vector3(0, 0, 68.0 * s))
	else:
		_part(head, MeshKit.box(Vector3(0.075, 0.016, 0.02)), Color("7a3b30"), Vector3(0, 0.095, -0.152))
	match style[1]:
		"tricorn":
			var felt := Color("1d1612")
			_part(head, MeshKit.cylinder(0.31, 0.3, 0.03, 3), felt, Vector3(0, 0.3, 0.01), Vector3(0, 180, 0), Vector3(1.08, 1, 1.02))
			_part(head, MeshKit.cylinder(0.325, 0.31, 0.012, 3), GOLD, Vector3(0, 0.32, 0.01), Vector3(0, 180, 0), Vector3(1.06, 1, 1.0))
			_part(head, MeshKit.cylinder(0.27, 0.28, 0.02, 3), felt, Vector3(0, 0.328, 0.01), Vector3(0, 180, 0))
			_part(head, _ball(0.155), felt, Vector3(0, 0.33, 0.01), Vector3.ZERO, Vector3(1, 0.85, 1))
			_part(head, MeshKit.cylinder(0.157, 0.157, 0.035, 14), dark, Vector3(0, 0.345, 0.01))
		"bandana":
			_part(head, _ball(0.172), coat.lightened(0.18), Vector3(0, 0.235, 0.012), Vector3(-12, 0, 0), Vector3(1.02, 0.68, 1.03))
			_part(head, _pill(0.035, 0.16), coat.lightened(0.18), Vector3(0.05, 0.19, 0.19), Vector3(30, 0, -25))
		"cap":
			_part(head, _ball(0.17), dark, Vector3(0, 0.25, 0.01), Vector3.ZERO, Vector3(1.04, 0.62, 1.04))
			_part(head, MeshKit.cylinder(0.175, 0.175, 0.035, 14), GOLD, Vector3(0, 0.25, 0.01))
	if style[4]:
		_part(head, _pill(0.035, 0.34), Color("d8332c"), Vector3(0.17, 0.45, 0.06), Vector3(28, 0, -38), Vector3(0.6, 1, 1))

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
