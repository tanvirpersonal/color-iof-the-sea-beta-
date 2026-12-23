class_name ShipModel
# Loads the Blender-built pirate ship (res://models/pirate_ship.glb), applies procedural wood & PBR
# materials, ship class/theme customization, animated sails, flag, bow/stern lamps, and dropping anchor.

# z, half width, rail height, keel height (shared with tools/make_ship.py and wake.gd)
const STATIONS := [
	[-9.0, 0.05, 3.1, 1.0], [-7.5, 1.3, 2.75, -0.5], [-5.5, 2.3, 2.35, -1.2], [-2.5, 2.75, 1.95, -1.4],
	[1.0, 2.8, 1.95, -1.4], [4.0, 2.65, 2.5, -1.2], [6.0, 2.4, 3.2, -0.6], [7.0, 2.1, 3.6, 0.2]]
const MASTS := [[-3.6, 15.5, 7.4], [1.8, 18.0, 8.4], [6.3, 12.5, 4.6]]
const TIERS := [[0.55, 1.0, 0.22], [0.77, 0.76, 0.17], [0.96, 0.54, 0.14]]
const SHIP_SCENE := preload("res://models/pirate_ship.glb")
const ANCHOR_SCENE := preload("res://models/anchor_prop.glb")
const WOOD := preload("res://shaders/wood.gdshader")
const SAIL := preload("res://shaders/sail.gdshader")
const FLAG := preload("res://shaders/flag.gdshader")

const THEMES := {
	"ivory": {
		"name": "Weathered Ivory (Classic)", "price": 0,
		"sail": Color(0.78, 0.70, 0.54), "hull": Color(0.28, 0.15, 0.068),
		"trim": Color(0.48, 0.075, 0.05), "lamp": Color(1.0, 0.64, 0.24),
	},
	"crimson": {
		"name": "Crimson Corsair", "price": 180,
		"sail": Color(0.68, 0.18, 0.14), "hull": Color(0.18, 0.08, 0.05),
		"trim": Color(0.65, 0.08, 0.05), "lamp": Color(1.0, 0.52, 0.18),
	},
	"royal": {
		"name": "Royal Admiral", "price": 260,
		"sail": Color(0.88, 0.87, 0.82), "hull": Color(0.10, 0.16, 0.26),
		"trim": Color(0.14, 0.24, 0.44), "lamp": Color(1.0, 0.76, 0.36),
	},
	"emerald": {
		"name": "Emerald Reef", "price": 240,
		"sail": Color(0.82, 0.78, 0.62), "hull": Color(0.12, 0.24, 0.18),
		"trim": Color(0.08, 0.36, 0.28), "lamp": Color(0.95, 0.78, 0.32),
	},
	"phantom": {
		"name": "Midnight Phantom", "price": 420,
		"sail": Color(0.42, 0.56, 0.58), "hull": Color(0.08, 0.09, 0.10),
		"trim": Color(0.10, 0.32, 0.32), "lamp": Color(0.32, 0.95, 0.78),
	},
}

var root: Node3D
var sails: Array[Node3D] = []
var cloth: Array[ShaderMaterial] = []
var lamps: Array[OmniLight3D] = []
var jib_sail: MeshInstance3D
var _jib_mat: StandardMaterial3D
var yards: Array[Node3D] = []  # turn with the wind
var wheel: Node3D
var anchor_rig: Node3D
var anchor_chain: MeshInstance3D

# Where the captain stands to use things (ship coordinates, x and z)
const STATIONS_USE := {
	"helm": Vector2(0, 5.2), "sails": Vector2(1.2, 1.8), "anchor": Vector2(0, -5.6),
	"chart": Vector2(-1.3, -0.4), "gangway": Vector2(2.0, -2.6)}

var _hull := _wood(Color(0.28, 0.15, 0.068), 0.24, 1, true)
var _timber := _wood(Color(0.22, 0.12, 0.055), 0.28, 1)
var _deck := _wood(Color(0.47, 0.34, 0.19), 0.25, 0)
var _spar := _wood(Color(0.34, 0.20, 0.09), 1.8, 1)
var _gold := _pbr(Color(0.85, 0.65, 0.26), 0.28, 0.88)
var _iron := _pbr(Color(0.17, 0.17, 0.19), 0.46, 0.85)
var _rope := _pbr(Color(0.42, 0.32, 0.18), 0.92, 0.0)
var _bone := _pbr(Color(0.82, 0.77, 0.64), 0.74, 0.0)
var _paper := _pbr(Color(0.77, 0.67, 0.47), 0.90, 0.0)
var _red := _pbr(Color(0.48, 0.075, 0.05), 0.68, 0.0)
var _dark := _pbr(Color(0.02, 0.018, 0.016), 0.94, 0.0)
var _glow := _pbr(Color(1.0, 0.64, 0.24), 0.35, 0.0)

func build(parent: Node3D) -> void:
	root = parent
	_glow.emission_enabled = true
	_glow.emission = Color(1.0, 0.58, 0.18)
	_glow.emission_energy_multiplier = 1.8

	var palette := {
		"hull": _hull, "timber": _timber, "deck": _deck, "spar": _spar,
		"gold": _gold, "iron": _iron, "rope": _rope, "bone": _bone,
		"paper": _paper, "red": _red, "dark": _dark, "glow": _glow,
	}

	var scene: Node3D = SHIP_SCENE.instantiate()
	root.add_child(scene)
	_apply_materials(scene, palette)

	var found_wheel := scene.find_child("Wheel", true, false) as Node3D
	if found_wheel:
		wheel = found_wheel
	else:
		wheel = Node3D.new()
		root.add_child(wheel)

	_build_sails(scene)
	_build_fore_and_aft_sails()
	_build_flag()
	_build_lamps()
	_build_anchor()

func apply_style(ship_id: String, theme_id: String) -> void:
	var theme: Dictionary = THEMES.get(theme_id, THEMES["ivory"])
	var sail_col: Color = theme.sail
	var hull_col: Color = theme.hull
	var trim_col: Color = theme.trim
	var lamp_col: Color = theme.lamp
	# Subtle ship-class character so Sloop, Brigantine, and Galleon read distinctly
	if ship_id == "sloop":
		sail_col = sail_col.lightened(0.06)
	elif ship_id == "galleon":
		_gold.albedo_color = Color(0.95, 0.74, 0.28)
		_gold.roughness = 0.22
	else:
		_gold.albedo_color = Color(0.85, 0.65, 0.26)
		_gold.roughness = 0.28
	_hull.set_shader_parameter("base", hull_col)
	_red.albedo_color = trim_col
	_glow.albedo_color = lamp_col
	_glow.emission = lamp_col
	for m in cloth:
		if m.shader == SAIL:
			m.set_shader_parameter("cloth", sail_col)
	if _jib_mat:
		_jib_mat.albedo_color = sail_col
		_jib_mat.backlight = sail_col * 0.36
	for lamp in lamps:
		lamp.light_color = lamp_col
	# Sloop keeps topgallant sails tucked for a sleeker silhouette; Brig/Galleon fly all tiers
	for i in sails.size():
		sails[i].visible = not (ship_id == "sloop" and i % 3 == 2)

func set_anchor_drop(drop: float) -> void:
	if not anchor_rig:
		return
	# drop: 0 = stowed at starboard cathead, 1 = lowered deep into the waves
	var depth := lerpf(0.0, 9.0, clampf(drop, 0.0, 1.0))
	anchor_rig.position = Vector3(2.25, 2.35 - depth, -6.35)
	anchor_rig.rotation = Vector3(0.0, 0.35, lerpf(-0.42, 0.0, clampf(drop * 2.5, 0.0, 1.0)))
	if anchor_chain:
		anchor_chain.visible = depth > 0.15
		anchor_chain.scale.y = maxf(depth, 0.05)
		anchor_chain.position = Vector3(2.25, 2.35 - depth * 0.5, -6.35)

func _build_anchor() -> void:
	anchor_rig = ANCHOR_SCENE.instantiate() as Node3D
	anchor_rig.scale = Vector3.ONE * 0.72
	root.add_child(anchor_rig)
	anchor_chain = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 1.0
	cyl.radial_segments = 6
	anchor_chain.mesh = cyl
	anchor_chain.material_override = _iron
	root.add_child(anchor_chain)
	set_anchor_drop(0.0)

func _apply_materials(node: Node, palette: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src:
				var key := src.resource_name.split(".")[0]
				if palette.has(key):
					mi.set_surface_override_material(s, palette[key])
	for child in node.get_children():
		_apply_materials(child, palette)

func _wood(color: Color, plank: float, axis: int, painted := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WOOD
	m.set_shader_parameter("base", color)
	m.set_shader_parameter("plank", plank)
	m.set_shader_parameter("across_axis", axis)
	m.set_shader_parameter("painted_hull", painted)
	return m

func _pbr(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

# Attach animated square sails directly under the 9 sculpted Blender yardarms (Yard_0..Yard_8)
func _build_sails(scene: Node3D) -> void:
	var idx := 0
	for m in MASTS:
		var z: float = m[0]
		var top: float = m[1]
		var mw: float = m[2]
		var offsets := [-0.42, -0.68, -0.84]
		for t_i in TIERS.size():
			var tier: Array = TIERS[t_i]
			var y: float = top * tier[0] - 0.1
			var w: float = mw * tier[1]
			var h: float = top * tier[2]
			var yard := scene.find_child("Yard_%d" % idx, true, false) as Node3D
			if yard == null:
				yard = Node3D.new()
				yard.position = Vector3(0, y, z + offsets[t_i])
				root.add_child(yard)
			yards.append(yard)
			_attach_square_sail(yard, w, h, w * 0.9)
			idx += 1

func _attach_square_sail(yard: Node3D, width: float, height: float, foot_width: float) -> void:
	const N := 14
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N + 1:
		for i in N + 1:
			var u := float(i) / N
			var v := float(j) / N
			st.set_uv(Vector2(u, v))
			st.set_uv2(Vector2(width, height))
			st.add_vertex(Vector3((u - 0.5) * lerpf(width, foot_width, v), -v * height + sin(u * PI) * 0.36 * v * v, 0))
	for j in N:
		for i in N:
			var k := j * (N + 1) + i
			for index in [k, k + 1, k + N + 1, k + 1, k + N + 2, k + N + 1]:
				st.add_index(index)
	var mat := ShaderMaterial.new()
	mat.shader = SAIL
	mat.set_shader_parameter("depth", width * 0.19)
	cloth.append(mat)
	var pivot := Node3D.new()
	pivot.position.y = 0.04
	yard.add_child(pivot)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.extra_cull_margin = 3.5
	pivot.add_child(node)
	sails.append(pivot)

# Three layered bow staysails/jibs + the aft mizzen gaff spanker sail (toggled together via jib_sail.visible)
func _build_fore_and_aft_sails() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var headsails := [
		[Vector3(0, 9.55, -3.72), Vector3(0, 4.25, -11.85), Vector3(0, 3.85, -5.15)],
		[Vector3(0, 13.05, -3.92), Vector3(0, 4.72, -13.05), Vector3(0, 4.35, -8.15)],
		[Vector3(0, 15.35, -4.06), Vector3(0, 5.52, -15.25), Vector3(0, 4.85, -10.55)],
	]
	const N := 8
	for tri in headsails:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		for j in N:
			var v0 := float(j) / N
			var v1 := float(j + 1) / N
			for i in j + 1:
				var u00 := float(i) / maxi(j, 1) if j > 0 else 0.0
				var u10 := float(i) / (j + 1)
				var u11 := float(i + 1) / (j + 1)
				if j == 0:
					_add_staysail_tri(st, a, b, c, 0.0, 0.5, v1, u10, v1, u11)
				else:
					_add_staysail_tri(st, a, b, c, v0, u00, v1, u10, v1, u11)
					if i < j:
						var u01 := float(i + 1) / j
						_add_staysail_tri(st, a, b, c, v0, u00, v1, u11, v0, u01)

	# Mizzen gaff spanker sail between gaff and boom
	var boom_a := Vector3(0, 5.31, 6.45)
	var boom_b := Vector3(0, 5.48, 9.25)
	var gaff_a := Vector3(0, 7.30, 6.45)
	var gaff_b := Vector3(0, 9.08, 8.88)
	for j in N:
		var v0 := float(j) / N
		var v1 := float(j + 1) / N
		for i in N:
			var u0 := float(i) / N
			var u1 := float(i + 1) / N
			var p00 := _spanker_pt(gaff_a, gaff_b, boom_a, boom_b, u0, v0)
			var p10 := _spanker_pt(gaff_a, gaff_b, boom_a, boom_b, u1, v0)
			var p11 := _spanker_pt(gaff_a, gaff_b, boom_a, boom_b, u1, v1)
			var p01 := _spanker_pt(gaff_a, gaff_b, boom_a, boom_b, u0, v1)
			for pair in [[p00, Vector2(u0, v0)], [p10, Vector2(u1, v0)], [p11, Vector2(u1, v1)],
					[p00, Vector2(u0, v0)], [p11, Vector2(u1, v1)], [p01, Vector2(u0, v1)]]:
				st.set_uv(pair[1])
				st.add_vertex(pair[0])
	st.generate_normals()

	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	_jib_mat = StandardMaterial3D.new()
	_jib_mat.albedo_color = Color(0.76, 0.68, 0.53)
	_jib_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_jib_mat.roughness = 0.92
	_jib_mat.backlight_enabled = true
	_jib_mat.backlight = Color(0.28, 0.25, 0.19)
	node.material_override = _jib_mat
	root.add_child(node)
	jib_sail = node

func _staysail_pt(a: Vector3, b: Vector3, c: Vector3, v: float, u: float) -> Vector3:
	var p := a.lerp(b, v).lerp(a.lerp(c, v), u)
	var bulge := 0.42 * sin(v * PI) * sin(u * PI * 0.9 + 0.1)
	return p + Vector3(bulge, 0, -bulge * 0.22)

func _add_staysail_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		v0: float, u0: float, v1: float, u1: float, v2: float, u2: float) -> void:
	for pair in [[_staysail_pt(a, b, c, v0, u0), Vector2(u0, v0)],
			[_staysail_pt(a, b, c, v1, u1), Vector2(u1, v1)],
			[_staysail_pt(a, b, c, v2, u2), Vector2(u2, v2)]]:
		st.set_uv(pair[1])
		st.add_vertex(pair[0])

func _spanker_pt(ga: Vector3, gb: Vector3, ba: Vector3, bb: Vector3, u: float, v: float) -> Vector3:
	var p := ga.lerp(ba, v).lerp(gb.lerp(bb, v), u)
	var belly := 0.32 * sin(u * PI) * sin(v * PI * 0.9 + 0.1)
	var roach := 0.15 * sin(v * PI) * u
	return p + Vector3(belly, 0, roach)

func _build_flag() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.6, 1.6)
	quad.subdivide_width = 16
	quad.orientation = PlaneMesh.FACE_X
	var mat := ShaderMaterial.new()
	mat.shader = FLAG
	cloth.append(mat)
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = mat
	node.position = Vector3(0, 19.15, 2.66)
	root.add_child(node)

func _build_lamps() -> void:
	# Three stern lanterns + a warm mid-deck & bowsprit lantern so night sailing glows richly
	for pos in [
		Vector3(-1.68, 5.25, 6.85),
		Vector3(0.0, 5.45, 7.05),
		Vector3(1.68, 5.25, 6.85),
		Vector3(0.0, 4.6, -5.8),
	]:
		var lamp := OmniLight3D.new()
		lamp.position = pos
		lamp.light_color = Color(1.0, 0.64, 0.26)
		lamp.omni_range = 14.0
		root.add_child(lamp)
		lamps.append(lamp)

# Smooth hull shape at length position z: (half width, rail height, keel height)
func _shape(z: float) -> Vector3:
	var i := 0
	while i < STATIONS.size() - 2 and z > STATIONS[i + 1][0]:
		i += 1
	var a: Array = STATIONS[maxi(i - 1, 0)]
	var b: Array = STATIONS[i]
	var c: Array = STATIONS[i + 1]
	var d: Array = STATIONS[mini(i + 2, STATIONS.size() - 1)]
	var t := clampf((z - b[0]) / (c[0] - b[0]), 0.0, 1.0)
	return Vector3(cubic_interpolate(b[1], c[1], a[1], d[1], t), cubic_interpolate(b[2], c[2], a[2], d[2], t),
		cubic_interpolate(b[3], c[3], a[3], d[3], t))

# Height of the deck under a point, or -INF outside the walkable area
func deck_height(x: float, z: float) -> float:
	var sh := _shape(z)
	if z < -7.4 or z > 6.85 or absf(x) > sh.x * 0.88 - 0.14:
		return -INF
	for mast in [-3.6, 1.8, 6.3]:
		if Vector2(x, z - mast).length() < 0.44:
			return -INF
	if absf(x) < 2.02 and z >= 3.65:
		return 4.12
	var hx := maxf(sh.x, 0.3)
	var camber := 0.045 * maxf(0.0, 1.0 - pow(x / hx, 2.0))
	var floor_y := sh.y - 0.7 + camber
	if x > -2.16 and x < -1.03 and z > 1.85 and z < 3.65:
		return lerpf(floor_y, 4.12, (z - 1.85) / 1.8)
	return floor_y
