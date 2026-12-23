extends Node3D
# Infinite world: noise terrain islands, built near the ship and removed when far.
# The same grid cell always gives the same island.

const CELL := 280.0
const RANGE := 3
const PALM := preload("res://models/palm.glb")
const CHEST := preload("res://models/chest.glb")
var RES := 28 if OS.has_feature("mobile") else 40  # terrain grid per island

var _cells := {}  # Vector2i -> Node3D or null
var _queue: Array[Vector2i] = []
var _center := Vector2i(999999, 999999)
var _noise := FastNoiseLite.new()
var _ground := ShaderMaterial.new()
var _leaves: Array[ShaderMaterial] = []
var _plants := {}  # name -> Mesh
var _rock := SphereMesh.new()
var _palm_mesh: Mesh

func _ready() -> void:
	_noise.frequency = 0.025
	_noise.fractal_octaves = 4
	_ground.shader = preload("res://shaders/island.gdshader")
	var folder := "res://assets/04_islands_environment/"
	for n in ["sand_coral", "jungle_grass", "cliff_rock"]:
		_ground.set_shader_parameter(n, load(folder + n + "_albedo.png"))
	for n in ["jungle_tree", "tropical_fern", "palm_cluster"]:
		var scene: Node = load("res://models/%s.glb" % n).instantiate()
		_plants[n] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
		for k in _plants[n].get_surface_count():
			var old := _plants[n].surface_get_material(k) as BaseMaterial3D
			if old:
				var bendy := ShaderMaterial.new()
				bendy.shader = preload("res://shaders/foliage.gdshader")
				bendy.set_shader_parameter("tint", old.albedo_color)
				if old.albedo_texture:
					bendy.set_shader_parameter("leaf", old.albedo_texture)
				_plants[n].surface_set_material(k, bendy)
				_leaves.append(bendy)
	_rock.radius = 1.0
	_rock.height = 1.4
	_rock.radial_segments = 7
	_rock.rings = 3
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load(folder + "cliff_rock_albedo.png")
	stone.roughness = 1.0
	_rock.material = stone
	var palm := PALM.instantiate()
	_palm_mesh = (palm.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	palm.free()

func update(pos: Vector3) -> void:
	var c := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	if c != _center:
		_center = c
		for key in _cells.keys():
			if absi(key.x - c.x) > RANGE or absi(key.y - c.y) > RANGE:
				if _cells[key]:
					_cells[key].queue_free()
				_cells.erase(key)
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
		if _cells[key]:
			break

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
		for offset in [8.0, 0.0, -7.0]:
			var p: Vector3 = ship.position + forward * offset * size - island.position
			if height(data, p.x, p.z) > -0.8:
				ship.position += Vector3(p.x, 0, p.z).normalized() * 0.5
				crash = maxf(crash, ship.speed)
				ship.speed = minf(ship.speed, 1.5)
	return crash

func height(data: Dictionary, x: float, z: float) -> float:
	var offset: Vector2 = data.offset
	var n := _noise.get_noise_2d(x + offset.x, z + offset.y)
	var d: float = Vector2(x, z).length() / data.radius + _noise.get_noise_2d(z * 0.7 + offset.y, x * 0.7 + offset.x) * 0.45
	var land := clampf(1.0 - d, 0.0, 1.0)
	return -5.0 + smoothstep(0.0, 0.35, land) * 6.5 + pow(land, 1.7) * data.peak * maxf(0.15, 1.0 + n * 2.0)

func _color(y: float, slope: float) -> Color:
	var sand := Color(0.62, 0.50, 0.30)
	var grass := Color(0.09, 0.22, 0.05)
	var rock := Color(0.20, 0.18, 0.16)
	if y < 1.8:
		return sand.darkened(clampf((0.8 - y) * 0.4, 0.0, 0.5))
	var c := sand.lerp(grass, clampf((y - 1.8) * 1.2, 0.0, 1.0))
	return c.lerp(rock, smoothstep(0.25, 0.5, slope))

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
		out = {"kind": "port", "name": "Port Haven", "pos": Vector3(170, 0, -110), "radius": 55.0, "peak": 9.0, "offset": Vector2(13, 7)}
	elif roll < 0.45:
		var kind: String = ["island", "island", "treasure", "treasure", "ruins", "wreck"][rng.randi() % 6]
		var r := rng.randf_range(30.0, 90.0)
		out = {"kind": kind, "name": name, "radius": r, "peak": r * rng.randf_range(0.15, 0.6),
			"pos": Vector3((key.x + rng.randf_range(0.35, 0.65)) * CELL, 0, (key.y + rng.randf_range(0.35, 0.65)) * CELL),
			"offset": Vector2(rng.randf_range(-5000, 5000), rng.randf_range(-5000, 5000))}
	elif roll < 0.54:
		out = {"kind": "derelict", "name": "Ghost ship of " + name, "radius": 0.0,
			"pos": Vector3((key.x + rng.randf_range(0.2, 0.8)) * CELL, 0, (key.y + rng.randf_range(0.2, 0.8)) * CELL)}
	if not out.is_empty():
		out.key = key
	_info[key] = out
	return out

# A spot on land between two heights that can be walked to from its beach (remembered)
func spot(data: Dictionary, low: float, high: float) -> Vector3:
	if data.has("sight"):
		return data.sight
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(data.key) + 7
	var start := rng.randf() * TAU
	data.sight = data.pos + Vector3(0, height(data, 0, 0), 0)
	for i in 64:
		var dir := Vector2.from_angle(start + i * TAU / 64.0)
		var d: float = data.radius * 1.5
		while d > 0.0:
			var y := height(data, dir.x * d, dir.y * d)
			if y > low and y < high:
				var found: Vector3 = data.pos + Vector3(dir.x * d, y, dir.y * d)
				if walkable(data, beach(data, dir), found):
					data.sight = found
					return found
				break
			if y >= high:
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
			heights.append(height(data, i * step - size / 2.0, j * step - size / 2.0))
	for j in RES + 1:
		for i in RES + 1:
			var h := heights[j * (RES + 1) + i]
			var dx := heights[j * (RES + 1) + mini(i + 1, RES)] - heights[j * (RES + 1) + maxi(i - 1, 0)]
			var dz := heights[mini(j + 1, RES) * (RES + 1) + i] - heights[maxi(j - 1, 0) * (RES + 1) + i]
			var normal := Vector3(-dx, 2.0 * step, -dz).normalized()
			st.set_normal(normal)
			st.set_color(_color(h, 1.0 - normal.y).darkened(rng.randf() * 0.18))
			st.add_vertex(Vector3(i * step - size / 2.0, h, j * step - size / 2.0))
	for j in RES:
		for i in RES:
			var v := j * (RES + 1) + i
			for index in [v, v + 1, v + RES + 1, v + 1, v + RES + 2, v + RES + 1]:
				st.add_index(index)
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.material_override = _ground
	island.add_child(ground)
	_plant_palms(island, rng, r)
	island.get_meta("info").solids = []
	var few := 0.5 if OS.has_feature("mobile") else 1.0
	_scatter(island, rng, _plants.jungle_tree, int(r * 1.6 * few), Vector2(2.2, r * 0.35), Vector2(0.8, 1.4))
	_scatter(island, rng, _plants.tropical_fern, int(r * 3.0 * few), Vector2(1.6, r * 0.3), Vector2(0.7, 1.5))
	_scatter(island, rng, _plants.palm_cluster, int(r * 0.25 * few), Vector2(0.8, 2.5), Vector2(0.8, 1.2))
	_scatter(island, rng, _rock, int(r * 0.7 * few), Vector2(-0.8, 1.2), Vector2(0.5, 2.4))
	_add_sight(island, data)
	return island

# The thing worth finding on an island
func _add_sight(island: Node3D, data: Dictionary) -> void:
	if data.kind == "island":
		return
	var local := spot(data, 1.0, maxf(3.0, data.radius * 0.15)) - island.position
	var sight := Node3D.new()
	sight.position = local
	island.add_child(sight)
	var wood := Color(0.22, 0.12, 0.05)
	var stone := Color(0.32, 0.31, 0.27)
	var gold := Color(0.75, 0.52, 0.1)
	match data.kind:
		"treasure":
			sight.add_child(CHEST.instantiate())
			for a in [45, -45]:
				MeshKit.add(sight, MeshKit.box(Vector3(2.4, 0.06, 0.3)), Color(0.5, 0.03, 0.02), Vector3(0, 0.06, 1.6), Vector3(0, a, 0))
		"ruins":
			for i in 8:
				var h := 1.5 + (i * 7 % 5) * 0.7
				var p := Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * 4.0
				MeshKit.add(sight, MeshKit.cylinder(0.35, 0.45, h), stone, p + Vector3(0, h / 2.0 - 0.3, 0))
			MeshKit.add(sight, MeshKit.box(Vector3(1.4, 1.0, 1.4)), stone, Vector3(0, 0.3, 0))
			MeshKit.add(sight, MeshKit.box(Vector3(0.4, 0.4, 0.4)), gold, Vector3(0, 1.1, 0), Vector3(45, 45, 0))
		"wreck":
			for i in 7:
				for side in [-1.0, 1.0]:
					MeshKit.add(sight, MeshKit.box(Vector3(0.25, 3.0, 0.3)), wood, Vector3(side * 1.8, 0.9, i * 1.1 - 3.3), Vector3(0, 0, -side * 30))
			MeshKit.add(sight, MeshKit.box(Vector3(0.5, 0.5, 9.0)), wood, Vector3(0, 0.1, 0))
			MeshKit.add(sight, MeshKit.cylinder(0.15, 0.3, 8.0), wood, Vector3(1.0, 1.6, 1.0), Vector3(0, 0, 62))
		"port":
			MeshKit.add(sight, MeshKit.box(Vector3(6, 3.5, 5)), Color(0.55, 0.45, 0.3), Vector3(0, 1.75, -5))
			MeshKit.add(sight, MeshKit.cylinder(0.1, 4.6, 2.6, 4), Color(0.4, 0.07, 0.04), Vector3(0, 4.8, -5), Vector3(0, 45, 0))
			MeshKit.add(sight, MeshKit.box(Vector3(1.1, 2.0, 0.2)), wood, Vector3(0, 1.0, -2.45))
			MeshKit.add(sight, MeshKit.box(Vector3(2.0, 1.0, 0.8)), wood, Vector3(0, 0.5, 0))
			MeshKit.add(sight, MeshKit.cylinder(0.15, 0.15, 12.0), wood, Vector3(5, 6, 0))
			MeshKit.add(sight, MeshKit.box(Vector3(3.0, 1.6, 0.1)), gold, Vector3(6.6, 11, 0))

func _ghost_ship(island: Node3D) -> void:
	var hulk := Node3D.new()
	hulk.rotation = Vector3(0.05, hash(island.position) % 628 / 100.0, 0.22)
	hulk.position.y = -0.6
	island.add_child(hulk)
	var model := ShipModel.new()
	model.build(hulk)
	for sail in model.sails:
		sail.scale.y = 0.25
	model.jib_sail.visible = false
	for lamp in model.lamps:
		lamp.visible = false

# MultiMesh draws all palms of an island in one go
func _plant_palms(island: Node3D, rng: RandomNumberGenerator, r: float) -> void:
	var spots: Array[Transform3D] = []
	var data: Dictionary = island.get_meta("info")
	# Keep a clearing around whatever there is to find
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, r * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	for i in int(r * 3.0):
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * r
		var y := height(island.get_meta("info"), p.x, p.y)
		if y > 1.2 and y < r * 0.2 and p.distance_to(clearing) > 11.0:
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
			spots.append(Transform3D(basis, Vector3(p.x, y, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _palm_mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	island.add_child(node)

# Spreads copies of a mesh over ground between two heights, away from the sight
func _scatter(island: Node3D, rng: RandomNumberGenerator, mesh: Mesh, tries: int, band: Vector2, size: Vector2) -> void:
	var data: Dictionary = island.get_meta("info")
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, data.radius * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	var spots: Array[Transform3D] = []
	for i in tries:
		var p: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * data.radius * 1.15
		var y := height(data, p.x, p.y)
		if y > band.x and y < band.y and p.distance_to(clearing) > 11.0:
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(size.x, size.y))
			spots.append(Transform3D(basis, Vector3(p.x, y, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		# Trunks and boulders are solid; ferns can be walked through
		if mesh != _plants.tropical_fern:
			var fat := (0.8 if mesh == _rock else 0.5) * spots[i].basis.get_scale().x
			data.solids.append(Vector3(island.position.x + spots[i].origin.x, island.position.z + spots[i].origin.z, fat))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	island.add_child(node)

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

func set_wind(amount: float) -> void:
	for leaf in _leaves:
		leaf.set_shader_parameter("wind", amount)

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
