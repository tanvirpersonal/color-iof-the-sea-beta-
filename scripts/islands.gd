extends Node3D
# Infinite world: noise terrain islands, detailed Blender landmarks, swaying foliage,
# coastal boulders, and bobbing eerie ghost ships.

const CELL := 520.0
var RANGE := 2 if OS.has_feature("mobile") else 3
var RES := 32 if OS.has_feature("mobile") else 46  # terrain grid per real-scale island
var _veg_share := 0.5 if OS.has_feature("mobile") else 1.0
var _shader_tier := 1
var _tree_lod := 165.0
var _imp_far := 820.0

const CHEST := preload("res://models/chest.glb")
const BARREL := preload("res://models/barrel.glb")
const PORT_HAVEN := preload("res://models/port_haven.glb")
const RUINS_TEMPLE := preload("res://models/ruins_temple.glb")
const SHIPWRECK_SHORE := preload("res://models/shipwreck_shore.glb")
const BEACON_SHADER := preload("res://shaders/beacon.gdshader")
const MEADOW_GRASS_SHADER := preload("res://shaders/meadow_grass.gdshader")
const TRAIL_SIZE := 128
const MEADOW_NEAR := 28.0
const MEADOW_FAR := 125.0
const MEADOW_FAR_DENSITY := 0.0

var _cells := {}  # Vector2i -> Node3D or null
var _cells_rev := 0
var _water_isl_cache := PackedVector4Array()
var _water_isl_pos := Vector2(1e9, 1e9)
var _water_isl_rev := -1
var _coast_pos := Vector2(1e9, 1e9)
var _coast_rev := -1
var _batches: Array[MultiMeshInstance3D] = []
var _island_lights: Array[OmniLight3D] = []
var _queue: Array[Vector2i] = []
var _center := Vector2i(999999, 999999)
var _noise := FastNoiseLite.new()
var _ground := ShaderMaterial.new()
var _meadow_mat := ShaderMaterial.new()
var _meadow_chunks: Array[Dictionary] = []
var _trail_img := Image.create(TRAIL_SIZE, TRAIL_SIZE, false, Image.FORMAT_RF)
var _trail_tex: ImageTexture
var _trail_fade := 0.0
var _trail_island_key := Vector2i(999999, 999999)
var _kit := {}

var _lighthouse_pivot: Node3D
var _lighthouse_beam_mat: ShaderMaterial
var _lighthouse_light: OmniLight3D
var _idols := {}  # id_str -> Node3D
var _ghosts: Array[Node3D] = []
var kingdom_hook := Callable()

func _ready() -> void:
	_noise.frequency = 0.013
	_noise.fractal_octaves = 4
	_ground.shader = preload("res://shaders/island.gdshader")
	var folder := "res://assets/04_islands_environment/"
	for n in ["sand_coral", "jungle_grass", "cliff_rock"]:
		_ground.set_shader_parameter(n, load(folder + n + "_albedo.png"))
		_ground.set_shader_parameter(n + "_normal", load(folder + n + "_normal.png"))
	_trail_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_trail_tex = ImageTexture.create_from_image(_trail_img)
	_meadow_mat.shader = MEADOW_GRASS_SHADER
	_meadow_mat.set_shader_parameter("trail", _trail_tex)
	_meadow_mat.set_shader_parameter("base_color", Color("#286624"))
	_meadow_mat.set_shader_parameter("tip_color", Color("#9fd84a"))
	_meadow_mat.set_shader_parameter("near_dist", MEADOW_NEAR)
	_meadow_mat.set_shader_parameter("far_dist", MEADOW_FAR)
	_meadow_mat.set_shader_parameter("far_density", MEADOW_FAR_DENSITY)
	_kit = IslandKit.get_kit()

func apply_quality(preset: Dictionary) -> void:
	var new_range := int(preset.get("island_range", 3))
	RES = int(preset.get("island_res", 38))
	_veg_share = float(preset.get("veg", 0.7))
	_shader_tier = int(preset.get("shader_tier", 1))
	_tree_lod = float(preset.get("tree_lod", 165.0))
	_imp_far = 560.0 if _shader_tier == 0 else (820.0 if _shader_tier == 1 else 1150.0)
	_ground.set_shader_parameter("ground_quality", _shader_tier)
	if new_range != RANGE:
		RANGE = new_range
		_center = Vector2i(999999, 999999)

func _register_light(light: OmniLight3D, fade_begin := 42.0) -> void:
	light.distance_fade_enabled = true
	light.distance_fade_begin = fade_begin
	light.distance_fade_length = 18.0
	_island_lights.append(light)

func update(pos: Vector3) -> void:
	var c := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	if c != _center:
		_center = c
		for key in _cells.keys():
			if absi(key.x - c.x) > RANGE or absi(key.y - c.y) > RANGE:
				var node: Node3D = _cells[key]
				if node:
					_ghosts.erase(node)
					var id_key := Game.key_text(key)
					_idols.erase(id_key)
					if key == Vector2i.ZERO:
						_lighthouse_pivot = null
						_lighthouse_light = null
					node.queue_free()
				_cells.erase(key)
				_cells_rev += 1
		_queue.clear()
		for x in range(c.x - RANGE, c.x + RANGE + 1):
			for y in range(c.y - RANGE, c.y + RANGE + 1):
				if not _cells.has(Vector2i(x, y)):
					_queue.append(Vector2i(x, y))
		_queue.sort_custom(func(a, b): return (a - c).length_squared() < (b - c).length_squared())
	# At most one island per frame, so the game never stutters
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		_cells[key] = _make(key)
		_cells_rev += 1
		if _cells[key]:
			break

# Animates Port Haven's rotating lighthouse beacon, glowing temple idols, and bobbing ghost ships
func animate(delta: float, time: float, storm: float, looted: Dictionary) -> void:
	var dark := maxf(Nature.night(), maxf(Nature.dusk() * 0.75, storm))
	if is_instance_valid(_lighthouse_pivot):
		_lighthouse_pivot.rotation.y += delta * 0.55
		_lighthouse_pivot.visible = dark > 0.04
		if _lighthouse_beam_mat and _lighthouse_pivot.visible:
			_lighthouse_beam_mat.set_shader_parameter("intensity", lerpf(0.05, 0.55, dark))
		if is_instance_valid(_lighthouse_light):
			_lighthouse_light.visible = dark > 0.08
			_lighthouse_light.light_energy = lerpf(0.6, 3.6, dark)

	# Cull island landmark OmniLights during bright daylight (and clean freed refs)
	var show_lamps := dark > 0.12
	var li := _island_lights.size() - 1
	while li >= 0:
		var lm := _island_lights[li]
		if not is_instance_valid(lm):
			_island_lights.remove_at(li)
		else:
			lm.visible = show_lamps
		li -= 1

	for id_str in _idols.keys():
		var idol = _idols[id_str]
		if not is_instance_valid(idol):
			_idols.erase(id_str)
			continue
		if looted.has(id_str):
			idol.visible = false
		else:
			idol.visible = true
			idol.rotation.y = time * 0.9
			idol.position.y = 2.25 + sin(time * 2.2) * 0.14

	for g in _ghosts:
		if not is_instance_valid(g):
			continue
		var p := g.position
		var h := Waves.height(p.x, p.z, time)
		g.position.y = h - 0.55
		var hulk := g.get_child(0) as Node3D
		if hulk:
			hulk.rotation.x = 0.05 + sin(time * 0.8 + p.x * 0.02) * 0.06
			hulk.rotation.z = 0.22 + cos(time * 0.65 + p.z * 0.02) * 0.08

# Up to 8 nearest real islands as Vector4(x, z, radius, active) for water.gdshader shallows & surf
func nearest_water_islands(ship_pos: Vector3) -> PackedVector4Array:
	var sp2 := Vector2(ship_pos.x, ship_pos.z)
	if _water_isl_rev == _cells_rev and sp2.distance_squared_to(_water_isl_pos) < 100.0 and _water_isl_cache.size() == 8:
		return _water_isl_cache
	_water_isl_pos = sp2
	_water_isl_rev = _cells_rev
	var list := []
	for island in _cells.values():
		if island == null or not island.has_meta("radius"):
			continue
		var d := Vector2(island.position.x - ship_pos.x, island.position.z - ship_pos.z).length_squared()
		list.append([d, island.position.x, island.position.z, float(island.get_meta("radius"))])
	list.sort_custom(func(a, b): return a[0] < b[0])
	var out := PackedVector4Array()
	out.resize(8)
	for i in 8:
		if i < list.size():
			out[i] = Vector4(list[i][1], list[i][2], list[i][3], 1.0)
		else:
			out[i] = Vector4.ZERO
	_water_isl_cache = out
	return out

const COAST_STEPS := 64
var _coasts := {}  # island key -> distance to the waterline in every direction
var _coast_img := Image.create(COAST_STEPS, 8, false, Image.FORMAT_RH)
var _coast_tex := ImageTexture.create_from_image(_coast_img)
var _coast_rows: Array = []

func _coastline(data: Dictionary) -> PackedFloat32Array:
	if not _coasts.has(data.key):
		var out := PackedFloat32Array()
		for i in COAST_STEPS:
			var a := (float(i) + 0.5) / COAST_STEPS * TAU
			var r: float = data.radius * 1.5
			while r > 0.0 and height(data, cos(a) * r, sin(a) * r) < 0.0:
				r -= 2.0
			out.append(r + 1.0)
		_coasts[data.key] = out
	return _coasts[data.key]

# One row per island, in the same order as nearest_water_islands()
func coast_map(ship_pos: Vector3) -> ImageTexture:
	var sp2 := Vector2(ship_pos.x, ship_pos.z)
	if _coast_rev == _cells_rev and sp2.distance_squared_to(_coast_pos) < 100.0:
		return _coast_tex
	_coast_pos = sp2
	_coast_rev = _cells_rev
	var list := []
	for island in _cells.values():
		if island != null and island.has_meta("radius"):
			var d := Vector2(island.position.x - ship_pos.x, island.position.z - ship_pos.z).length_squared()
			list.append([d, island.get_meta("info")])
	list.sort_custom(func(a, b): return a[0] < b[0])
	var rows := []
	for i in mini(8, list.size()):
		rows.append(list[i][1].key)
	if rows != _coast_rows:
		_coast_rows = rows
		for row in rows.size():
			var coast := _coastline(list[row][1])
			for i in COAST_STEPS:
				_coast_img.set_pixel(i, row, Color(coast[i], 0, 0))
		_coast_tex.update(_coast_img)
	return _coast_tex

# Stops the ship from running over land. Returns the speed of a crash, or 0.
func collide(ship: Node3D) -> float:
	var forward := Vector3(-sin(ship.heading), 0, -cos(ship.heading))
	var size: float = ship.body.scale.x
	var crash := 0.0
	for island in _cells.values():
		if island == null or not island.has_meta("radius"):
			continue
		var data: Dictionary = island.get_meta("info")
		if Vector2(ship.position.x - island.position.x, ship.position.z - island.position.z).length() > data.radius * 1.3 + 14.0:
			continue
		var sp: Dictionary = ship.model.spec()
		for offset in [float(sp.bow_probe), 0.0, -float(sp.stern_probe)]:
			var p: Vector3 = ship.position + forward * offset * size - island.position
			if height(data, p.x, p.z) > -0.8:
				ship.position += Vector3(p.x, 0, p.z).normalized() * 0.5
				crash = maxf(crash, ship.speed)
				ship.speed = minf(ship.speed, 1.5)
	return crash

# The height of the ground as it is drawn. Once an island's mesh exists, everything
# stands on its triangles, not on the finer curve they were sampled from, so feet
# do not sink into hills and grass does not hang in the air.
func height(data: Dictionary, x: float, z: float) -> float:
	var grid: PackedFloat32Array = data.get("grid", PackedFloat32Array())
	if not grid.is_empty():
		var res: int = data.grid_res
		var wide: float = data.grid_size
		var gx := (x + wide / 2.0) / wide * res
		var gz := (z + wide / 2.0) / wide * res
		if gx >= 0.0 and gz >= 0.0 and gx < res and gz < res:
			var i := int(gx)
			var j := int(gz)
			var fx := gx - i
			var fz := gz - j
			var a := j * (res + 1) + i
			var h10 := grid[a + 1]
			var h01 := grid[a + res + 1]
			if fx + fz <= 1.0:  # the two triangles split as in the mesh
				return grid[a] + (h10 - grid[a]) * fx + (h01 - grid[a]) * fz
			var h11 := grid[a + res + 2]
			return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)
	return _shape(data, x, z)

func _shape(data: Dictionary, x: float, z: float) -> float:
	var offset: Vector2 = data.offset
	var n := _noise.get_noise_2d(x + offset.x, z + offset.y)
	var d: float = Vector2(x, z).length() / data.radius + _noise.get_noise_2d(z * 0.7 + offset.y, x * 0.7 + offset.x) * 0.45
	var land := clampf(1.0 - d, 0.0, 1.0)
	var base := -5.0 + smoothstep(0.0, 0.34, land) * 6.5
	if data.kind == "port":
		return base + pow(land, 1.65) * data.peak * maxf(0.28, 1.0 + n * 1.12)
	var biome: int = int(data.get("biome", 0))
	if biome == 1:
		# Volcanic Basalt Peak: dramatic ridged cliffs & terraced summit
		var ridge := 1.0 - absf(n)
		return base + pow(land, 1.48) * data.peak * (0.62 + ridge * 0.68) + sin(land * 9.5) * 0.38 * land
	elif biome == 2:
		# Golden Coral Cay: broad sunny beaches & rolling coastal dunes
		return base + pow(land, 1.85) * data.peak * 0.72 * maxf(0.32, 1.0 + n * 1.05)
	# Emerald Lagoon / Ancient Highland: gentle sandy shelf + lush terraced jungle hills
	var terrace := sin(land * 11.0) * 0.32 * smoothstep(0.25, 0.75, land)
	return base + pow(land, 1.68) * data.peak * maxf(0.28, 1.0 + n * 1.15) + terrace

func _slope(data: Dictionary, x: float, z: float) -> float:
	var h0 := height(data, x, z)
	var hx := absf(height(data, x + 2.0, z) - h0) * 0.5
	var hz := absf(height(data, x, z + 2.0) - h0) * 0.5
	return maxf(hx, hz)

# Biome vertex colors: R = sand/rock warmth, G = AO shade, B = lushness/moss
func _biome_color(biome: int, ao: float) -> Color:
	var warmth := 0.65 if biome == 0 else (0.14 if biome == 1 else (0.95 if biome == 2 else 0.46))
	var lush := 0.88 if biome == 0 else (0.52 if biome == 1 else (0.72 if biome == 2 else 0.98))
	return Color(warmth, clampf(ao, 0.0, 1.0), lush, 1.0)

const FIRST := ["Black", "Coral", "Skull", "Silent", "Golden", "Storm", "Parrot", "Mist", "Crimson", "Lost", "Turtle", "Moon"]
const LAST := ["Cay", "Isle", "Reef", "Rock", "Haven", "Point", "Atoll", "Key"]

var _info := {}

# What is in a grid cell: {} or {kind, name, pos, radius, ...}. Same answer every time.
func info(key: Vector2i) -> Dictionary:
	if _info.has(key):
		return _info[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var out := {}
	var roll := rng.randf()
	var name := "%s %s" % [FIRST[rng.randi() % FIRST.size()], LAST[rng.randi() % LAST.size()]]
	if key == Vector2i.ZERO:
		# Real-life capital harbour island (~244m across, 26m peak) with wide 160m bay approach from start
		out = {"kind": "port", "name": "Port Haven", "pos": Vector3(265, 0, -185), "radius": 122.0, "peak": 26.0, "offset": Vector2(13, 7), "biome": 0}
	elif roll < 0.48:
		var kind: String = ["island", "island", "treasure", "treasure", "ruins", "wreck"][rng.randi() % 6]
		# Real-life Caribbean island scale: 190m to 390m across with towering 24m..88m peaks & base plateaus!
		var r := rng.randf_range(95.0, 195.0)
		var pos := Vector3((key.x + rng.randf_range(0.32, 0.68)) * CELL, 0, (key.y + rng.randf_range(0.32, 0.68)) * CELL)
		# Keep Port Haven's harbor approaches & starting sea channel clear of overlapping procedural islands
		if Vector2(pos.x - 265.0, pos.z + 185.0).length() >= r + 155.0 and Vector2(pos.x, pos.z).length() >= r + 95.0:
			var biome := 3 if kind == "ruins" else (rng.randi() % 4)
			out = {"kind": kind, "name": name, "radius": r, "peak": clampf(r * rng.randf_range(0.17, 0.30), 18.0, 52.0),
				"pos": pos, "offset": Vector2(rng.randf_range(-5000, 5000), rng.randf_range(-5000, 5000)), "biome": biome}
	elif roll < 0.58:
		var dpos := Vector3((key.x + rng.randf_range(0.2, 0.8)) * CELL, 0, (key.y + rng.randf_range(0.2, 0.8)) * CELL)
		if Vector2(dpos.x - 265.0, dpos.z + 185.0).length() >= 185.0 and Vector2(dpos.x, dpos.z).length() >= 90.0:
			out = {"kind": "derelict", "name": "Ghost ship of " + name, "radius": 0.0, "pos": dpos}
	if not out.is_empty():
		out.key = key
	_info[key] = out
	return out

# A spot on land between two heights that can be walked to from its beach (remembered)
func spot(data: Dictionary, low: float, high: float) -> Vector3:
	if data.has("sight"):
		var kept: Vector3 = data.sight
		kept.y = height(data, kept.x - data.pos.x, kept.z - data.pos.z)
		return kept
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(data.key) + 7
	# Port Haven greets sailors on the south-west bay facing the starting sea!
	var start := atan2(110.0, -170.0) if data.kind == "port" else rng.randf() * TAU
	data.sight = data.pos + Vector3(0, height(data, 0, 0), 0)
	var high_cap := minf(high, 5.2) if data.kind in ["port", "ruins", "wreck"] else high
	for i in 64:
		var offset := (i / 2.0 if i % 2 == 0 else -(i + 1) / 2.0) * TAU / 64.0 if data.kind == "port" else i * TAU / 64.0
		var dir := Vector2.from_angle(start + offset)
		var d: float = data.radius * 1.5
		while d > 0.0:
			var y := height(data, dir.x * d, dir.y * d)
			if y > low and y < high_cap and _slope(data, dir.x * d, dir.y * d) < 0.65:
				var found: Vector3 = data.pos + Vector3(dir.x * d, y, dir.y * d)
				if walkable(data, beach(data, dir), found):
					data.sight = found
					return found
				break
			if y >= high_cap:
				break  # a cliff, try another direction
			d -= 1.5
	return data.sight

func _make(key: Vector2i) -> Node3D:
	var data := info(key)
	if data.is_empty():
		return null
	var island := Node3D.new()
	island.position = data.pos
	island.set_meta("info", data)
	add_child(island)
	if data.kind == "derelict":
		_ghost_ship(island)
		return island
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 1
	var r: float = data.radius
	island.set_meta("radius", r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := r * 2.3
	var step := size / RES
	var heights := PackedFloat32Array()
	for j in RES + 1:
		for i in RES + 1:
			heights.append(_shape(data, i * step - size / 2.0, j * step - size / 2.0))
	var biome: int = int(data.get("biome", 0))
	for j in RES + 1:
		for i in RES + 1:
			var idx := j * (RES + 1) + i
			var h := heights[idx]
			var h_l := heights[j * (RES + 1) + maxi(i - 1, 0)]
			var h_r := heights[j * (RES + 1) + mini(i + 1, RES)]
			var h_d := heights[maxi(j - 1, 0) * (RES + 1) + i]
			var h_u := heights[mini(j + 1, RES) * (RES + 1) + i]
			var dx := h_r - h_l
			var dz := h_u - h_d
			var normal := Vector3(-dx, 2.0 * step, -dz).normalized()
			# Curvature-based ambient occlusion: shaded valleys, sunlit ridges
			var curv := clampf(0.56 + (h - (h_l + h_r + h_d + h_u) * 0.25) * 0.42 - rng.randf() * 0.08, 0.15, 1.0)
			st.set_normal(normal)
			st.set_uv(Vector2(float(i) / float(RES), float(j) / float(RES)))
			st.set_color(_biome_color(biome, curv))
			st.add_vertex(Vector3(i * step - size / 2.0, h, j * step - size / 2.0))
	for j in RES:
		for i in RES:
			var v := j * (RES + 1) + i
			for index in [v, v + 1, v + RES + 1, v + 1, v + RES + 2, v + RES + 1]:
				st.add_index(index)
	var info_now: Dictionary = island.get_meta("info")
	for d in [data, info_now]:
		d["grid"] = heights
		d["grid_res"] = RES
		d["grid_size"] = size
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.material_override = _ground
	island.add_child(ground)
	island.get_meta("info").solids = []
	_plant_palms(island, rng, r)
	var few := _veg_share
	var canopy_m: Mesh = _kit["canopy_tree"]
	var canopy_imp: Mesh = _kit["canopy_tree_imp"]
	var tall_m: Mesh = _kit["tall_tree"]
	var tall_imp: Mesh = _kit["tall_tree_imp"]
	var fern_m: Mesh = _kit["fern"]
	var bush_m: Mesh = _kit["bush"]
	var blade_m: Mesh = _kit["meadow_blade"]
	var flower_m: Mesh = _kit["meadow_flower"]
	var rock_m: Mesh = _kit["rock_crag"]
	var drift_m: Mesh = _kit["driftwood"]
	# Cap vegetation density factor cleanly on massive 390m real-life islands so Android stays 60 FPS!
	var rv := minf(r, 128.0)
	var tree_mult := 1.25 if biome in [0, 3] else (0.72 if biome == 2 else 0.92)
	_scatter_lod(island, rng, canopy_m, canopy_imp, int(rv * 1.45 * few * tree_mult), Vector2(2.4, r * 0.36), Vector2(0.85, 1.38), 0.55)
	_scatter_lod(island, rng, tall_m, tall_imp, int(rv * 0.85 * few * tree_mult), Vector2(3.6, r * 0.44), Vector2(0.88, 1.42), 0.58)
	_scatter(island, rng, fern_m, int(rv * 2.5 * few), Vector2(1.8, r * 0.30), Vector2(0.80, 1.50), 145.0, false, 0.0, -0.05)
	_scatter(island, rng, bush_m, int(rv * 1.35 * few), Vector2(1.7, r * 0.28), Vector2(0.82, 1.40), 130.0, false, 0.0, -0.08)
	var rock_mult := 1.45 if biome == 1 else 1.0
	_scatter(island, rng, rock_m, int(rv * 0.85 * few * rock_mult), Vector2(-0.6, r * 0.42), Vector2(0.80, 2.7), 280.0, true, 0.88, -0.35)
	_scatter(island, rng, drift_m, int(rv * 0.28 * few), Vector2(0.25, 1.35), Vector2(0.85, 1.45), 95.0, false, 0.0, -0.06)
	_add_sea_stacks(island, rng, data)
	_add_sight(island, data)
	if kingdom_hook.is_valid():
		kingdom_hook.call(island, data)
	return island

# The thing worth finding on an island — full Blender landmarks with lighting!
func _add_sight(island: Node3D, data: Dictionary) -> void:
	if data.kind == "island":
		return
	var local := spot(data, 1.0, maxf(3.0, data.radius * 0.15)) - island.position
	var sight := Node3D.new()
	sight.position = local
	# Face outward toward the sea/beach
	var face := Vector2(local.x, local.z)
	if face.length() > 0.5:
		sight.rotation.y = atan2(face.x, face.y)
	island.add_child(sight)
	match data.kind:
		"treasure":
			sight.add_child(CHEST.instantiate())
			for a in [45, -45]:
				MeshKit.add(sight, MeshKit.box(Vector3(2.6, 0.08, 0.32)), Color(0.58, 0.04, 0.03), Vector3(0, 0.06, 1.65), Vector3(0, a, 0))
			var barrel := BARREL.instantiate() as Node3D
			barrel.position = Vector3(-1.35, 0.42, -0.45)
			sight.add_child(barrel)
			var glint := OmniLight3D.new()
			glint.position = Vector3(0, 1.4, 0)
			glint.light_color = Color(1.0, 0.82, 0.30)
			glint.light_energy = 1.6
			glint.omni_range = 12.0
			_register_light(glint, 38.0)
			sight.add_child(glint)
		"ruins":
			var temple := RUINS_TEMPLE.instantiate() as Node3D
			sight.add_child(temple)
			# Mossy stone terrace foundation so temple never overhangs hillsides
			var r_plinth := MeshKit.add(sight, MeshKit.box(Vector3(10.5, 4.4, 10.5)), Color(0.36, 0.35, 0.31), Vector3(0, -2.15, 0))
			r_plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var idol := temple.find_child("GoldenIdol", true, false) as Node3D
			if idol:
				var glow := OmniLight3D.new()
				glow.position = Vector3(0, 0.6, 0)
				glow.light_color = Color(1.0, 0.78, 0.24)
				glow.light_energy = 2.0
				glow.omni_range = 14.0
				_register_light(glow, 42.0)
				idol.add_child(glow)
				_idols[Game.key_text(data.key)] = idol
		"wreck":
			var wreck := SHIPWRECK_SHORE.instantiate() as Node3D
			sight.add_child(wreck)
			var lantern := OmniLight3D.new()
			lantern.position = Vector3(0, 2.2, 0.6)
			lantern.light_color = Color(0.95, 0.66, 0.30)
			lantern.light_energy = 1.2
			lantern.omni_range = 11.0
			_register_light(lantern, 38.0)
			sight.add_child(lantern)
		"port":
			var port := PORT_HAVEN.instantiate() as Node3D
			sight.add_child(port)
			# Solid coral-stone retaining foundation wall beneath Port Haven so cottage/lighthouse never float on slopes
			var p_plinth := MeshKit.add(sight, MeshKit.box(Vector3(14.5, 5.2, 11.5)), Color(0.46, 0.43, 0.37), Vector3(0.5, -2.55, 0.0))
			p_plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			data.solids.append(Vector3(island.position.x + local.x, island.position.z + local.z, 6.2))
			# Warm harbour tavern porch lantern
			var hearth := OmniLight3D.new()
			hearth.position = Vector3(0, 2.8, -1.6)
			hearth.light_color = Color(1.0, 0.72, 0.34)
			hearth.light_energy = 2.2
			hearth.omni_range = 18.0
			_register_light(hearth, 52.0)
			port.add_child(hearth)
			# Weathered timber harbour jetty extending beside Port Haven's sandy harbour bay!
			var sea_dir := (face.normalized() if face.length() > 0.5 else Vector2(-0.84, 0.54)).rotated(-0.18)
			var shore_world := beach(data, sea_dir)
			var pier_lamp := IslandKit.build_harbour_pier(island, shore_world - island.position, sea_dir)
			_register_light(pier_lamp, 64.0)
			# Rotating volumetric coastal lighthouse beacon!
			var beacon_loc := port.find_child("LighthouseBeacon", true, false) as Node3D
			if beacon_loc:
				_lighthouse_pivot = Node3D.new()
				beacon_loc.add_child(_lighthouse_pivot)
				_lighthouse_light = OmniLight3D.new()
				_lighthouse_light.light_color = Color(1.0, 0.84, 0.45)
				_lighthouse_light.light_energy = 3.0
				_lighthouse_light.omni_range = 38.0
				_lighthouse_light.distance_fade_enabled = true
				_lighthouse_light.distance_fade_begin = 95.0
				_lighthouse_light.distance_fade_length = 30.0
				_lighthouse_pivot.add_child(_lighthouse_light)
				_lighthouse_beam_mat = ShaderMaterial.new()
				_lighthouse_beam_mat.shader = BEACON_SHADER
				_lighthouse_beam_mat.set_shader_parameter("intensity", 0.6)
				for dir_sign in [-1.0, 1.0]:
					var cone := CylinderMesh.new()
					cone.top_radius = 0.55
					cone.bottom_radius = 6.2
					cone.height = 56.0
					cone.radial_segments = 16
					cone.cap_top = false
					cone.cap_bottom = false
					var beam := MeshInstance3D.new()
					beam.mesh = cone
					beam.material_override = _lighthouse_beam_mat
					beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					beam.rotation_degrees = Vector3(90.0 * dir_sign, 0, 0)
					beam.position = Vector3(0, -1.2, 28.5 * dir_sign)
					_lighthouse_pivot.add_child(beam)

func _ghost_ship(island: Node3D) -> void:
	var hulk := Node3D.new()
	hulk.rotation = Vector3(0.05, hash(island.position) % 628 / 100.0, 0.22)
	hulk.position.y = -0.2
	island.add_child(hulk)
	var model := ShipModel.new()
	model.build(hulk, "classic")
	model.apply_style("brig", "phantom")
	for sail in model.sails:
		sail.scale.y = 0.25
	model.jib_sail.visible = false
	for idx in model.lamps.size():
		var lamp := model.lamps[idx]
		if idx == 0:
			lamp.light_color = Color(0.25, 0.95, 0.72)
			lamp.light_energy = 1.8
			lamp.omni_range = 18.0
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 60.0
			lamp.distance_fade_length = 22.0
		else:
			lamp.queue_free()
	_ghosts.append(island)

# MultiMesh draws tall arched palms & shoreline ocean-leaning coconut palms with GTA 6 Impostor LOD!
func _plant_palms(island: Node3D, rng: RandomNumberGenerator, r: float) -> void:
	var tall_spots: Array[Transform3D] = []
	var lean_spots: Array[Transform3D] = []
	var data: Dictionary = island.get_meta("info")
	var biome: int = int(data.get("biome", 0))
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, r * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	var rv := minf(r, 128.0)
	var palm_mult := 1.35 if biome == 2 else (0.78 if biome == 1 else 1.05)
	var total_tries := int(rv * 3.1 * lerpf(0.60, 1.0, _veg_share) * palm_mult)
	for i in total_tries:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * r * 1.12
		var y := height(data, p.x, p.y)
		if y > 1.25 and y < r * 0.24 and p.distance_to(clearing) > (24.0 if data.kind == "port" else 18.0):
			var sl := _slope(data, p.x, p.y)
			if sl > 1.15:
				continue
			var sc := rng.randf_range(0.84, 1.34)
			var y_root := y - 0.38 - sl * 0.55
			if y < 2.85 and rng.randf() < 0.65:
				# Shoreline palms curve gracefully outward toward the turquoise sea!
				var out_dir := p.normalized()
				var yaw := atan2(-out_dir.y, out_dir.x) + rng.randf_range(-0.45, 0.45)
				var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc)
				lean_spots.append(Transform3D(basis, Vector3(p.x, y_root, p.y)))
			else:
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
				tall_spots.append(Transform3D(basis, Vector3(p.x, y_root, p.y)))
			data.solids.append(Vector3(island.position.x + p.x, island.position.z + p.y, 0.42 * sc))
	_batch_lod(island, _kit["palm_tall"] as Mesh, _kit["palm_tall_imp"] as Mesh, tall_spots)
	_batch_lod(island, _kit["palm_lean"] as Mesh, _kit["palm_lean_imp"] as Mesh, lean_spots)

# Scatters 3D trees near the camera + ultra-cheap 4-triangle GTA 6 Impostor LODs on the horizon!
func _scatter_lod(island: Node3D, rng: RandomNumberGenerator, mesh_near: Mesh, mesh_imp: Mesh,
		tries: int, band: Vector2, size: Vector2, solid_r: float) -> void:
	if tries <= 0:
		return
	var data: Dictionary = island.get_meta("info")
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, data.radius * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	var spots: Array[Transform3D] = []
	for i in tries:
		var p: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * data.radius * 1.12
		var y := height(data, p.x, p.y)
		if y > band.x and y < band.y and p.distance_to(clearing) > (24.0 if data.kind == "port" else 18.0):
			var sl := _slope(data, p.x, p.y)
			if sl > 1.05:
				continue
			var sc := rng.randf_range(size.x, size.y)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
			spots.append(Transform3D(basis, Vector3(p.x, y - 0.52 - sl * 0.65, p.y)))
			if solid_r > 0.0:
				data.solids.append(Vector3(island.position.x + p.x, island.position.z + p.y, solid_r * sc))
	_batch_lod(island, mesh_near, mesh_imp, spots)

func _batch_lod(island: Node3D, mesh_near: Mesh, mesh_imp: Mesh, spots: Array[Transform3D]) -> void:
	if spots.is_empty():
		return
	for quarter in 4:
		var part := spots.filter(func(t): return int(t.origin.x > 0.0) + 2 * int(t.origin.z > 0.0) == quarter)
		if part.is_empty():
			continue
		var centre := Vector3.ZERO
		for t in part:
			centre += t.origin / part.size()
		# 1. Near full-3D tree batch (0 .. _tree_lod)
		var mm_near := MultiMesh.new()
		mm_near.transform_format = MultiMesh.TRANSFORM_3D
		mm_near.mesh = mesh_near
		mm_near.instance_count = part.size()
		# 2. Far 4-triangle GTA 6 Impostor batch (_tree_lod .. _imp_far)
		var mm_imp := MultiMesh.new()
		mm_imp.transform_format = MultiMesh.TRANSFORM_3D
		mm_imp.mesh = mesh_imp
		mm_imp.instance_count = part.size()
		for i in part.size():
			var xform := Transform3D(part[i].basis, part[i].origin - centre)
			mm_near.set_instance_transform(i, xform)
			mm_imp.set_instance_transform(i, xform)
		var n_near := MultiMeshInstance3D.new()
		n_near.multimesh = mm_near
		n_near.position = centre
		n_near.set_meta("lod_role", "near")
		n_near.visibility_range_end = _tree_lod
		n_near.visibility_range_end_margin = 16.0
		if _shader_tier <= 1:
			n_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		island.add_child(n_near)
		_batches.append(n_near)

		var n_imp := MultiMeshInstance3D.new()
		n_imp.multimesh = mm_imp
		n_imp.position = centre
		n_imp.set_meta("lod_role", "imp")
		n_imp.visibility_range_begin = maxf(_tree_lod - 14.0, 25.0)
		n_imp.visibility_range_begin_margin = 16.0
		n_imp.visibility_range_end = _imp_far
		n_imp.visibility_range_end_margin = 45.0
		n_imp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		island.add_child(n_imp)
		_batches.append(n_imp)

# Dramatic coastal rock sea-stacks jutting out of turquoise shallows around wild islands
func _add_sea_stacks(island: Node3D, rng: RandomNumberGenerator, data: Dictionary) -> void:
	var r: float = data.radius
	if data.kind == "port" or r < 38.0:
		return
	var biome: int = int(data.get("biome", 0))
	var count := 4 if biome == 1 else 2
	var spots: Array[Transform3D] = []
	for i in count:
		var ang := (float(i) / float(count)) * TAU + rng.randf_range(0.15, 0.9)
		var dist := r * rng.randf_range(1.16, 1.38)
		var p := Vector2.from_angle(ang) * dist
		if height(data, p.x, p.y) < -0.3:
			var sc := Vector3(rng.randf_range(0.85, 1.55), rng.randf_range(0.8, 1.65), rng.randf_range(0.85, 1.55))
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(sc)
			spots.append(Transform3D(basis, Vector3(p.x, -1.6, p.y)))
	if not spots.is_empty():
		_batch(island, _kit["sea_stack"] as Mesh, spots, 480.0, true)

# Spreads copies of a mesh over ground between two heights, away from the sight
func _scatter(island: Node3D, rng: RandomNumberGenerator, mesh: Mesh, tries: int, band: Vector2,
		size: Vector2, reach: float, shadow: bool, solid_r: float, y_sink: float) -> void:
	if tries <= 0:
		return
	var data: Dictionary = island.get_meta("info")
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, data.radius * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	var spots: Array[Transform3D] = []
	for i in tries:
		var p: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * data.radius * 1.15
		var y := height(data, p.x, p.y)
		if y > band.x and y < band.y and p.distance_to(clearing) > (17.5 if data.kind == "port" else 13.0):
			var sl := _slope(data, p.x, p.y)
			if sl > 1.35:
				continue
			var sc := rng.randf_range(size.x, size.y)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
			spots.append(Transform3D(basis, Vector3(p.x, y + y_sink * sc - sl * 0.42, p.y)))
			if solid_r > 0.0:
				data.solids.append(Vector3(island.position.x + p.x, island.position.z + p.y, solid_r * sc))
	_batch(island, mesh, spots, reach, shadow)

# Draws the copies in four quarters of the island, so the camera skips the quarters it cannot see
func _batch(island: Node3D, mesh: Mesh, spots: Array[Transform3D], reach: float, shadow: bool) -> void:
	for quarter in 4:
		var part := spots.filter(func(t): return int(t.origin.x > 0.0) + 2 * int(t.origin.z > 0.0) == quarter)
		if part.is_empty():
			continue
		var centre := Vector3.ZERO
		for t in part:
			centre += t.origin / part.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = part.size()
		for i in part.size():
			mm.set_instance_transform(i, Transform3D(part[i].basis, part[i].origin - centre))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = centre
		node.set_meta("reach", reach)
		if reach > 0.0:
			node.visibility_range_end = reach
			node.visibility_range_end_margin = 15.0
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		island.add_child(node)
		_batches.append(node)

# Stylized Meadow chunked grass scatter with INSTANCE_ID smooth-grow & visible_instance_count LOD!
func _scatter_meadow(island: Node3D, rng: RandomNumberGenerator, blade_mesh: Mesh, tries: int, band: Vector2) -> void:
	if tries <= 0:
		return
	var data: Dictionary = island.get_meta("info")
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, data.radius * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	var spots: Array[Transform3D] = []
	for i in tries:
		var p: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * data.radius * 1.08
		var y := height(data, p.x, p.y)
		if y > band.x and y < band.y and p.distance_to(clearing) > (7.5 if data.kind == "port" else 3.2):
			if _slope(data, p.x, p.y) > 0.98:
				continue
			var sc := rng.randf_range(0.95, 1.58)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
			spots.append(Transform3D(basis, Vector3(p.x, y - 0.04, p.y)))
	if spots.is_empty():
		return
	for quarter in 4:
		var part := spots.filter(func(t): return int(t.origin.x > 0.0) + 2 * int(t.origin.z > 0.0) == quarter)
		if part.is_empty():
			continue
		var centre := Vector3.ZERO
		for t in part:
			centre += t.origin / part.size()
		var chunk_r := 12.0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = blade_mesh
		mm.instance_count = part.size()
		for i in part.size():
			var rel_o: Vector3 = part[i].origin - centre
			chunk_r = maxf(chunk_r, Vector2(rel_o.x, rel_o.z).length())
			mm.set_instance_transform(i, Transform3D(part[i].basis, rel_o))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = centre
		node.material_override = _meadow_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = MEADOW_FAR + chunk_r + 35.0
		node.visibility_range_end_margin = 16.0
		island.add_child(node)
		_meadow_chunks.append({"node": node, "mm": mm, "radius": chunk_r})

# Updates Stylized Meadow interactive boot-parting, persistent footpath trail & visible_instance_count LOD
func update_meadow(delta: float, cam_world: Vector3, actor_world: Vector3, ashore: bool, active_island: Dictionary) -> void:
	_meadow_mat.set_shader_parameter("actor_pos", actor_world if ashore else Vector3(0.0, -999.0, 0.0))
	if ashore and not active_island.is_empty():
		var ikey: Vector2i = active_island.get("key", Vector2i.ZERO)
		var ipos: Vector3 = active_island.get("pos", Vector3.ZERO)
		var span := maxf(float(active_island.get("radius", 120.0)) * 2.1, 120.0)
		if ikey != _trail_island_key:
			_trail_island_key = ikey
			_trail_img.fill(Color(0.0, 0.0, 0.0, 1.0))
			_trail_tex.update(_trail_img)
		_meadow_mat.set_shader_parameter("trail_center", Vector2(ipos.x, ipos.z))
		_meadow_mat.set_shader_parameter("trail_span", span)
		if delta > 0.0:
			_trail_fade += delta
			if _trail_fade >= 0.30:
				_trail_fade = 0.0
				for x in TRAIL_SIZE:
					for y in TRAIL_SIZE:
						var v := _trail_img.get_pixel(x, y).r
						if v > 0.0:
							_trail_img.set_pixel(x, y, Color(maxf(v - 0.025, 0.0), 0.0, 0.0, 1.0))
			var uv := (Vector2(actor_world.x - ipos.x, actor_world.z - ipos.z) / span) + Vector2(0.5, 0.5)
			var c := Vector2i(int(uv.x * TRAIL_SIZE), int(uv.y * TRAIL_SIZE))
			for ox in range(-1, 2):
				for oy in range(-1, 2):
					var q := c + Vector2i(ox, oy)
					if q.x >= 0 and q.y >= 0 and q.x < TRAIL_SIZE and q.y < TRAIL_SIZE:
						var cur := _trail_img.get_pixel(q.x, q.y).r
						var stamp := 1.0 if (ox == 0 and oy == 0) else 0.68
						if stamp > cur:
							_trail_img.set_pixel(q.x, q.y, Color(stamp, 0.0, 0.0, 1.0))
			_trail_tex.update(_trail_img)

	var eye := Vector2(cam_world.x, cam_world.z)
	var max_per_chunk := 1.0
	var i := _meadow_chunks.size() - 1
	while i >= 0:
		var ch: Dictionary = _meadow_chunks[i]
		if not is_instance_valid(ch.node):
			_meadow_chunks.remove_at(i)
		else:
			var nd := ch.node as MultiMeshInstance3D
			var mm: MultiMesh = ch.mm
			var gp := nd.global_position
			var chunk_r := float(ch.get("radius", 65.0))
			var d := maxf(eye.distance_to(Vector2(gp.x, gp.z)) - chunk_r, 0.0)
			if d > MEADOW_FAR + 24.0:
				mm.visible_instance_count = 0
			else:
				var density := lerpf(1.0, 0.18, smoothstep(MEADOW_NEAR, MEADOW_FAR, d))
				mm.visible_instance_count = mini(ceili(float(mm.instance_count) * density * 1.08), mm.instance_count)
				max_per_chunk = maxf(max_per_chunk, float(mm.instance_count))
		i -= 1
	_meadow_mat.set_shader_parameter("per_chunk", max_per_chunk)

# The real coastline, as points around the island centre (for the maps)
func outline(data: Dictionary) -> PackedVector2Array:
	if not data.has("coast"):
		var points := PackedVector2Array()
		for i in 28:
			var dir := Vector2.from_angle(i * TAU / 28.0)
			var d: float = data.radius * 1.6
			while d > 3.0 and height(data, dir.x * d, dir.y * d) < 0.0:
				d -= 2.0
			points.append(dir * d)
		data.coast = points
	return data.coast

# How far the build camera has to see (0 = normal play). Bushes, rocks and
# full trees then cover the whole island instead of only what is near the eye.
var overview := 0.0

func set_overview(distance: float) -> void:
	if is_equal_approx(distance, overview):
		return
	var was := overview
	overview = distance
	var on := distance > 0.0
	if on != (was > 0.0):
		set_detail(1.0, 0.0)

# sight: 1 in clear daylight, smaller when night or bad weather hides the distance.
# limit: how far anything can be seen at all through fog (0 = no limit)
func set_detail(sight: float, limit: float) -> void:
	var lod_d := _tree_lod * lerpf(0.72, 1.0, sight)
	if limit > 0.0:
		lod_d = minf(lod_d, limit)
	var imp_end := minf(_imp_far, limit) if limit > 0.0 else _imp_far
	if overview > 0.0:  # looking down on the whole island: real trees everywhere
		sight = 1.0
		limit = 0.0
		lod_d = overview
		imp_end = maxf(_imp_far, overview + 40.0)
	var i := _batches.size() - 1
	while i >= 0:
		var node := _batches[i]
		if not is_instance_valid(node):
			_batches.remove_at(i)
		else:
			var role := String(node.get_meta("lod_role", ""))
			if role == "near":
				node.visibility_range_end = lod_d
				node.visibility_range_end_margin = 16.0
			elif role == "imp":
				node.visibility_range_begin = maxf(lod_d - 14.0, 25.0)
				node.visibility_range_begin_margin = 16.0
				node.visibility_range_end = maxf(imp_end, lod_d + 20.0)
				node.visibility_range_end_margin = 45.0
			else:
				var reach: float = float(node.get_meta("reach", 0.0)) * sight
				if limit > 0.0:
					reach = minf(reach, limit) if reach > 0.0 else limit
				if overview > 0.0 and reach > 0.0:
					reach = maxf(reach, overview)
				node.visibility_range_end = reach
				node.visibility_range_end_margin = 15.0
		i -= 1

func set_wind(amount: float) -> void:
	for mat in IslandKit.wind_materials():
		mat.set_shader_parameter("wind", amount)

func set_environment(wind_power: float, wind_dir: Vector2, light_dir: Vector3, sun_col: Color, night: float, horizon_col := Color(0.66, 0.76, 0.87)) -> void:
	_ground.set_shader_parameter("haze_color", horizon_col)
	_meadow_mat.set_shader_parameter("wind_power", wind_power)
	var day_tint := Color.WHITE.lerp(Color(0.32, 0.42, 0.62), night)
	_meadow_mat.set_shader_parameter("base_color", Color("#286624") * day_tint)
	_meadow_mat.set_shader_parameter("tip_color", Color("#9fd84a") * day_tint)
	for mat in IslandKit.wind_materials():
		mat.set_shader_parameter("wind", wind_power)
		mat.set_shader_parameter("wind_dir", wind_dir)
	for leaf in IslandKit.foliage_materials():
		leaf.set_shader_parameter("light_dir", light_dir)
		leaf.set_shader_parameter("sun_color", sun_col)
		leaf.set_shader_parameter("night", night)

func blocked(data: Dictionary, x: float, z: float) -> bool:
	for s in data.get("solids", []):
		if Vector2(x - s.x, z - s.y).length_squared() < s.z * s.z:
			return true
	return false

# Sandy point where the boat lands, coming in along a direction from the island centre
func beach(data: Dictionary, dir: Vector2) -> Vector3:
	var d: float = data.radius * 1.6
	while d > 0.0 and height(data, dir.x * d, dir.y * d) < 0.5:
		d -= 0.5
	return data.pos + Vector3(dir.x * d, height(data, dir.x * d, dir.y * d), dir.y * d)

# True if the straight walk from a to b has no cliff or water in the way
func walkable(data: Dictionary, a: Vector3, b: Vector3) -> bool:
	var steps := int(a.distance_to(b)) + 1
	var last := a.y
	for i in range(1, steps + 1):
		var p: Vector3 = a.lerp(b, float(i) / steps) - data.pos
		var h := height(data, p.x, p.z)
		if h < -0.2 or h - last > 1.4 or last - h > 0.9:
			return false
		last = h
	return true
