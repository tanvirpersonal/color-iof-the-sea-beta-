extends Node3D
# Infinite world: noise terrain islands, detailed Blender landmarks, swaying foliage,
# coastal boulders, and bobbing eerie ghost ships.

const CELL := 280.0
var RANGE := 2 if OS.has_feature("mobile") else 3
var RES := 24 if OS.has_feature("mobile") else 36  # terrain grid per island
var _veg_share := 0.5 if OS.has_feature("mobile") else 1.0
var _shader_tier := 1

const PALM := preload("res://models/palm.glb")
const CHEST := preload("res://models/chest.glb")
const BARREL := preload("res://models/barrel.glb")
const BOULDER := preload("res://models/boulder.glb")
const PORT_HAVEN := preload("res://models/port_haven.glb")
const RUINS_TEMPLE := preload("res://models/ruins_temple.glb")
const SHIPWRECK_SHORE := preload("res://models/shipwreck_shore.glb")
const BEACON_SHADER := preload("res://shaders/beacon.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")

var _cells := {}  # Vector2i -> Node3D or null
var _batches: Array[MultiMeshInstance3D] = []
var _island_lights: Array[OmniLight3D] = []
var _queue: Array[Vector2i] = []
var _center := Vector2i(999999, 999999)
var _noise := FastNoiseLite.new()
var _ground := ShaderMaterial.new()
var _leaves: Array[ShaderMaterial] = []
var _plants := {}  # name -> Mesh
var _rock: Mesh
var _palm_mesh: Mesh

var _lighthouse_pivot: Node3D
var _lighthouse_beam_mat: ShaderMaterial
var _lighthouse_light: OmniLight3D
var _idols := {}  # id_str -> Node3D
var _ghosts: Array[Node3D] = []

func _ready() -> void:
	_noise.frequency = 0.025
	_noise.fractal_octaves = 4
	_ground.shader = preload("res://shaders/island.gdshader")
	var folder := "res://assets/04_islands_environment/"
	for n in ["sand_coral", "jungle_grass", "cliff_rock"]:
		_ground.set_shader_parameter(n, load(folder + n + "_albedo.png"))
		_ground.set_shader_parameter(n + "_normal", load(folder + n + "_normal.png"))
	for n in ["jungle_tree", "tropical_fern", "palm_cluster"]:
		var scene: Node = load("res://models/%s.glb" % n).instantiate()
		_plants[n] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate()
		scene.free()
		for k in _plants[n].get_surface_count():
			var old := _plants[n].surface_get_material(k) as BaseMaterial3D
			if old:
				var bendy := ShaderMaterial.new()
				bendy.shader = FOLIAGE_SHADER
				bendy.set_shader_parameter("tint", old.albedo_color)
				if old.albedo_texture:
					bendy.set_shader_parameter("leaf", old.albedo_texture)
				_plants[n].surface_set_material(k, bendy)
				_leaves.append(bendy)

	# Faceted Blender boulder with coastal cliff rock texture + normal map
	var b_scene := BOULDER.instantiate()
	_rock = (b_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate()
	b_scene.free()
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load(folder + "cliff_rock_albedo.png")
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3(0.4, 0.4, 0.4)
	stone.roughness = 0.94
	_rock.surface_set_material(0, stone)

	# Palm tree: keep bark rigid, make fronds sway gracefully in the wind with their leaf textures!
	var palm := PALM.instantiate()
	_palm_mesh = (palm.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate()
	palm.free()
	for k in _palm_mesh.get_surface_count():
		var old := _palm_mesh.surface_get_material(k) as BaseMaterial3D
		if old:
			var lname := old.resource_name.to_lower()
			if lname.contains("leaf") or lname.contains("frond"):
				var bendy := ShaderMaterial.new()
				bendy.shader = FOLIAGE_SHADER
				bendy.set_shader_parameter("tint", old.albedo_color)
				if old.albedo_texture:
					bendy.set_shader_parameter("leaf", old.albedo_texture)
				_palm_mesh.surface_set_material(k, bendy)
				_leaves.append(bendy)

func apply_quality(preset: Dictionary) -> void:
	var new_range := int(preset.get("island_range", 3))
	RES = int(preset.get("island_res", 30))
	_veg_share = float(preset.get("veg", 0.7))
	_shader_tier = int(preset.get("shader_tier", 1))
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
	var list := []
	for island in _cells.values():
		if island == null or not island.has_meta("radius"):
			continue
		var d := Vector2(island.position.x - ship_pos.x, island.position.z - ship_pos.z).length()
		list.append([d, island.position.x, island.position.z, float(island.get_meta("radius"))])
	list.sort_custom(func(a, b): return a[0] < b[0])
	var out := PackedVector4Array()
	for i in 8:
		if i < list.size():
			out.append(Vector4(list[i][1], list[i][2], list[i][3], 1.0))
		else:
			out.append(Vector4.ZERO)
	return out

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
		var pos := Vector3((key.x + rng.randf_range(0.35, 0.65)) * CELL, 0, (key.y + rng.randf_range(0.35, 0.65)) * CELL)
		# Keep Port Haven's harbor approaches clear of overlapping procedural islands
		if Vector2(pos.x - 170.0, pos.z + 110.0).length() >= r + 115.0:
			out = {"kind": kind, "name": name, "radius": r, "peak": r * rng.randf_range(0.15, 0.6),
				"pos": pos, "offset": Vector2(rng.randf_range(-5000, 5000), rng.randf_range(-5000, 5000))}
	elif roll < 0.54:
		var dpos := Vector3((key.x + rng.randf_range(0.2, 0.8)) * CELL, 0, (key.y + rng.randf_range(0.2, 0.8)) * CELL)
		if Vector2(dpos.x - 170.0, dpos.z + 110.0).length() >= 100.0:
			out = {"kind": "derelict", "name": "Ghost ship of " + name, "radius": 0.0, "pos": dpos}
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
	# Port Haven greets sailors on the south-west bay facing the starting sea!
	var start := atan2(110.0, -170.0) if data.kind == "port" else rng.randf() * TAU
	data.sight = data.pos + Vector3(0, height(data, 0, 0), 0)
	for i in 64:
		var offset := (i / 2.0 if i % 2 == 0 else -(i + 1) / 2.0) * TAU / 64.0 if data.kind == "port" else i * TAU / 64.0
		var dir := Vector2.from_angle(start + offset)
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
	var few := _veg_share
	_scatter(island, rng, _plants.jungle_tree, int(r * 1.6 * few), Vector2(2.2, r * 0.35), Vector2(0.8, 1.4))
	_scatter(island, rng, _plants.tropical_fern, int(r * 3.0 * few), Vector2(1.6, r * 0.3), Vector2(0.7, 1.5))
	_scatter(island, rng, _plants.palm_cluster, int(r * 0.25 * few), Vector2(0.8, 2.5), Vector2(0.8, 1.2))
	_scatter(island, rng, _rock, int(r * 0.75 * few), Vector2(-0.8, 1.5), Vector2(0.55, 2.3))
	_add_sight(island, data)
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
			# Warm harbour tavern porch lantern
			var hearth := OmniLight3D.new()
			hearth.position = Vector3(0, 2.8, -1.6)
			hearth.light_color = Color(1.0, 0.72, 0.34)
			hearth.light_energy = 2.2
			hearth.omni_range = 18.0
			_register_light(hearth, 52.0)
			port.add_child(hearth)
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

# MultiMesh draws all palms of an island in one go
func _plant_palms(island: Node3D, rng: RandomNumberGenerator, r: float) -> void:
	var spots: Array[Transform3D] = []
	var data: Dictionary = island.get_meta("info")
	# Keep a clearing around whatever there is to find
	var clearing := Vector2(1e9, 1e9)
	if data.kind != "island":
		var sight := spot(data, 1.0, maxf(3.0, r * 0.15)) - island.position
		clearing = Vector2(sight.x, sight.z)
	for i in int(r * 3.0 * lerpf(0.6, 1.0, _veg_share)):
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * r
		var y := height(island.get_meta("info"), p.x, p.y)
		if y > 1.2 and y < r * 0.2 and p.distance_to(clearing) > (17.0 if data.kind == "port" else 13.0):
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
			spots.append(Transform3D(basis, Vector3(p.x, y, p.y)))
	_batch(island, _palm_mesh, spots, 460.0, true)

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
		if y > band.x and y < band.y and p.distance_to(clearing) > (17.0 if data.kind == "port" else 13.0):
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(size.x, size.y))
			spots.append(Transform3D(basis, Vector3(p.x, y, p.y)))
	# Trunks and boulders are solid; ferns can be walked through
	if mesh != _plants.tropical_fern:
		for t in spots:
			var fat := (0.8 if mesh == _rock else 0.5) * t.basis.get_scale().x
			data.solids.append(Vector3(island.position.x + t.origin.x, island.position.z + t.origin.z, fat))
	# Small things stop being drawn far away, and ferns never cast shadows
	var reach := 190.0 if mesh == _plants.tropical_fern else (280.0 if mesh == _rock else 0.0)
	_batch(island, mesh, spots, reach, mesh != _plants.tropical_fern)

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

# sight: 1 in clear daylight, smaller when night or bad weather hides the distance.
# limit: how far anything can be seen at all through fog (0 = no limit)
func set_detail(sight: float, limit: float) -> void:
	var i := _batches.size() - 1
	while i >= 0:
		var node := _batches[i]
		if not is_instance_valid(node):
			_batches.remove_at(i)
		else:
			var reach: float = float(node.get_meta("reach", 0.0)) * sight
			if limit > 0.0:
				reach = minf(reach, limit) if reach > 0.0 else limit
			node.visibility_range_end = reach
			node.visibility_range_end_margin = 15.0
		i -= 1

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
