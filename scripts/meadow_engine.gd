extends Node3D
# Direct integration of the Stylized Meadow (gl_compatibility) grass & wildflower engine for real-scale islands!
# Streams a deterministic 10m x 10m chunk grid around the Captain ashore:
# - Lush 7-blade star tufts (~550 tufts per 10x10m meadow chunk on High/Ultra, scaled for Android Low, 0 cost at sea!)
# - Zero-pop smooth distance grow (INSTANCE_ID + visible_instance_count) & distant blade thickening
# - Live boot-parting around the Captain + persistent 128x128 fading footpath trail texture
# - Scattered sunlit ivory meadow wildflowers.

const CHUNK := 10.0
const GRID_R := 4          # 9x9 chunks = 90m x 90m lush meadow carpet around player!
const NEAR := 15.0         # full blade density inside 15m
const FAR := 44.0          # thins smoothly out to 44m
const FAR_DENSITY := 0.20
const TRAIL_SIZE := 128
const TRAIL_SPAN := 84.0

var main: Node
var _grass_mat := ShaderMaterial.new()
var _flower_mat := StandardMaterial3D.new()
var _blade_mesh: ArrayMesh
var _flower_mesh: SphereMesh

var _chunks := {}  # Vector2i(cx, cz) -> Dictionary {node, flower_node, mm, rect}
var _center_cell := Vector2i(999999, 999999)
var _active_island_key := Vector2i(999999, 999999)
var _per_chunk := 280
var _grid_r := 3

var _trail_img := Image.create(TRAIL_SIZE, TRAIL_SIZE, false, Image.FORMAT_RF)
var _trail_tex: ImageTexture
var _trail_origin := Vector2.ZERO
var _trail_cells := {}  # Vector2i -> float (sparse active cells: O(active) instead of O(16384)!)
var _trail_dirty := false
var _trail_upload_timer := 0.0
var _fade_timer := 0.0
var _last_lod_eye := Vector2(1e9, 1e9)
var _last_chunk_count := -1
var _env_timer := 0.0

func setup(owner_node: Node) -> void:
	main = owner_node
	_blade_mesh = _build_blade_mesh()
	_flower_mesh = SphereMesh.new()
	_flower_mesh.radius = 0.035
	_flower_mesh.height = 0.04
	_flower_mesh.radial_segments = 8
	_flower_mesh.rings = 4

	_flower_mat.albedo_color = Color("#fffdf2")
	_flower_mat.roughness = 0.9

	_trail_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_trail_tex = ImageTexture.create_from_image(_trail_img)

	_grass_mat.shader = preload("res://shaders/meadow_grass.gdshader")
	_grass_mat.set_shader_parameter("trail", _trail_tex)
	_grass_mat.set_shader_parameter("base_color", Color("#24551f"))
	_grass_mat.set_shader_parameter("tip_color", Color("#7dac3e"))
	_grass_mat.set_shader_parameter("near_dist", NEAR)
	_grass_mat.set_shader_parameter("far_dist", FAR)
	_grass_mat.set_shader_parameter("far_density", FAR_DENSITY)
	apply_quality(Quality.PRESETS[main.quality])

func apply_quality(preset: Dictionary) -> void:
	var veg := float(preset.get("veg", 0.55))
	var new_r := 3 if veg <= 0.65 else GRID_R
	# Scales cleanly from 120 tufts/chunk on Very Low -> ~270 on Medium (Intel iGPU) -> 460 on Ultra
	var new_count := clampi(int(lerpf(120.0, 460.0, veg)), 110, 480)
	if new_count != _per_chunk or new_r != _grid_r:
		_per_chunk = new_count
		_grid_r = new_r
		clear_chunks()
	_grass_mat.set_shader_parameter("per_chunk", float(_per_chunk))

func _build_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := float(i) * TAU / 7.0
		var side := Vector3(cos(a), 0.0, sin(a)) * 0.065
		var root := Vector3(sin(a), 0.0, -cos(a)) * (0.10 if i % 2 == 0 else 0.26)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(root - side)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(root + side)
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(root * 1.9 + Vector3(0.0, 0.46 if i % 2 == 0 else 0.32, 0.0))
	return st.commit()

# ---- build mode: the same grass over the whole island ----

const OVER_SIZE := 2.3  # bigger tufts, seen from above, so fewer are needed
var _over: Node3D
var _over_key := Vector2i(999999, 999999)
var _over_left := 0
var _over_rng := RandomNumberGenerator.new()

func show_overview(on: bool, island: Dictionary) -> void:
	if not on or island.is_empty():
		if _over and _over.visible:
			_over.visible = false
			for pair in [["near_dist", NEAR], ["far_dist", FAR], ["per_chunk", float(_per_chunk)]]:
				_grass_mat.set_shader_parameter(pair[0], pair[1])
		if island.is_empty() and _over:
			_over.queue_free()
			_over = null
			_over_key = Vector2i(999999, 999999)
		return
	var ikey: Vector2i = island.get("key", Vector2i.ZERO)
	if ikey != _over_key or _over == null:
		if _over:
			_over.queue_free()
		_over = Node3D.new()
		add_child(_over)
		_over_key = ikey
		_over_rng.seed = hash(ikey)
		# One tuft per few square metres of the island, fewer on weak phones
		var area := PI * pow(float(island.radius), 2.0)
		var most := int(lerpf(16000.0, 60000.0, float(Quality.PRESETS[main.quality].get("veg", 0.7))))
		_over_left = mini(int(area / 2.2), most)
	_over.visible = true
	for pair in [["near_dist", 4000.0], ["far_dist", 5000.0], ["per_chunk", 1000000.0]]:
		_grass_mat.set_shader_parameter(pair[0], pair[1])
	if _over_left > 0:
		_grow_overview(island, mini(_over_left, 3000))  # a slice a frame

func _grow_overview(island: Dictionary, tries: int) -> void:
	_over_left -= tries
	var ipos: Vector3 = island.pos
	var reach := float(island.radius) * 1.1
	var sight := Vector2(1e9, 1e9)
	if String(island.get("kind", "")) != "island":
		var s: Vector3 = main._islands.spot(island, 1.0, maxf(3.0, float(island.radius) * 0.15))
		sight = Vector2(s.x - ipos.x, s.z - ipos.z)
	var grass: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	for i in tries:
		var p := Vector2.from_angle(_over_rng.randf() * TAU) * sqrt(_over_rng.randf()) * reach
		if p.distance_to(sight) < 7.0:
			continue
		var y: float = main._islands.height(island, p.x, p.y)
		if y < 1.32 or main._islands._slope(island, p.x, p.y) > 0.98:
			continue
		var sc := _over_rng.randf_range(0.75, 1.32) * OVER_SIZE
		var turn := Basis(Vector3.UP, _over_rng.randf() * TAU).scaled(Vector3(sc, sc * 0.6, sc))
		grass.append(Transform3D(turn, Vector3(p.x, y - 0.08, p.y)))
		if i % 22 == 0 and y > 1.75:
			flowers.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.8), Vector3(p.x, y + 0.34 * sc * 0.6, p.y)))
	for part in [[grass, _blade_mesh, _grass_mat], [flowers, _flower_mesh, _flower_mat]]:
		var spots: Array = part[0]
		if spots.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[1]
		mm.instance_count = spots.size()
		for i in spots.size():
			mm.set_instance_transform(i, spots[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = ipos
		node.material_override = part[2]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_over.add_child(node)

func clear_chunks() -> void:
	for cell in _chunks.keys():
		var ch: Dictionary = _chunks[cell]
		if is_instance_valid(ch.node):
			(ch.node as Node3D).queue_free()
		if is_instance_valid(ch.flower_node):
			(ch.flower_node as Node3D).queue_free()
	_chunks.clear()
	_center_cell = Vector2i(999999, 999999)

func update(delta: float, cam_pos: Vector3, player_pos: Vector3, ashore: bool, island: Dictionary, wind_power: float, night: float) -> void:
	if not ashore or island.is_empty():
		if not _chunks.is_empty():
			clear_chunks()
		return

	var ikey: Vector2i = island.get("key", Vector2i.ZERO)
	if ikey != _active_island_key:
		_active_island_key = ikey
		clear_chunks()
		_trail_origin = Vector2(player_pos.x, player_pos.z)
		_trail_cells.clear()
		_trail_img.fill(Color(0.0, 0.0, 0.0, 1.0))
		_trail_tex.update(_trail_img)
		_trail_dirty = false
		_last_lod_eye = Vector2(1e9, 1e9)
		_env_timer = 1.0

	# Keep Stylized Meadow palette responsive to day/sunset/night & wind (throttled to 10 Hz)
	_env_timer += delta
	if _env_timer >= 0.10:
		_env_timer = 0.0
		var day_tint := Color.WHITE.lerp(Color(0.32, 0.44, 0.66), night)
		_grass_mat.set_shader_parameter("base_color", Color("#24551f") * day_tint)
		_grass_mat.set_shader_parameter("tip_color", Color("#7dac3e") * day_tint)
		_grass_mat.set_shader_parameter("wind_power", wind_power)
		_grass_mat.set_shader_parameter("trail_center", _trail_origin)
		_grass_mat.set_shader_parameter("trail_span", TRAIL_SPAN)
		_flower_mat.albedo_color = Color("#fffdf2") * day_tint
	_grass_mat.set_shader_parameter("actor_pos", player_pos)

	# Recenter trail window smoothly if player hikes far across a 390m real-scale island
	if Vector2(player_pos.x, player_pos.z).distance_to(_trail_origin) > TRAIL_SPAN * 0.36:
		_trail_origin = Vector2(player_pos.x, player_pos.z)
		_trail_cells.clear()
		_trail_img.fill(Color(0.0, 0.0, 0.0, 1.0))
		_trail_dirty = true
		_grass_mat.set_shader_parameter("trail_center", _trail_origin)

	_update_trail(player_pos, delta)
	_stream_chunks(player_pos, island)
	_update_lod(Vector2(cam_pos.x, cam_pos.z))

func _stream_chunks(player_pos: Vector3, island: Dictionary) -> void:
	var cell := Vector2i(floori(player_pos.x / CHUNK), floori(player_pos.z / CHUNK))
	if cell != _center_cell:
		_center_cell = cell
		for k in _chunks.keys():
			if absi(k.x - cell.x) > _grid_r or absi(k.y - cell.y) > _grid_r:
				var old: Dictionary = _chunks[k]
				if is_instance_valid(old.node):
					(old.node as Node3D).queue_free()
				if is_instance_valid(old.flower_node):
					(old.flower_node as Node3D).queue_free()
				_chunks.erase(k)

	# Build at most 3 new chunks per frame so sprinting across hills stays completely stutter-free
	var built := 0
	for dz in range(-_grid_r, _grid_r + 1):
		for dx in range(-_grid_r, _grid_r + 1):
			var c := Vector2i(cell.x + dx, cell.y + dz)
			if not _chunks.has(c):
				_chunks[c] = _make_chunk(c, island)
				built += 1
				if built >= 3:
					return

func _make_chunk(cell: Vector2i, island: Dictionary) -> Dictionary:
	var corner := Vector2(float(cell.x) * CHUNK, float(cell.y) * CHUNK)
	var rect := Rect2(corner, Vector2(CHUNK, CHUNK))
	var ipos: Vector3 = island.pos
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) ^ 0x5A17

	var clearing_w := Vector2(1e9, 1e9)
	if String(island.get("kind", "")) != "island":
		var s_world: Vector3 = main._islands.spot(island, 1.0, maxf(3.0, float(island.radius) * 0.15))
		clearing_w = Vector2(s_world.x, s_world.z)
	var clear_rad := 7.0 if String(island.get("kind", "")) == "port" else 2.6

	var grass_xforms: Array[Transform3D] = []
	var flower_xforms: Array[Transform3D] = []
	var centre := Vector3(corner.x + CHUNK * 0.5, 0.0, corner.y + CHUNK * 0.5)

	for i in _per_chunk:
		var wx := corner.x + rng.randf() * CHUNK
		var wz := corner.y + rng.randf() * CHUNK
		if Vector2(wx, wz).distance_to(clearing_w) < clear_rad:
			continue
		var lx := wx - ipos.x
		var lz := wz - ipos.z
		var y: float = main._islands.height(island, lx, lz)
		if y < 1.32:
			continue
		var sl: float = main._islands._slope(island, lx, lz)
		if sl > 0.92:
			continue
		var sc := rng.randf_range(0.75, 1.32)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
		grass_xforms.append(Transform3D(b, Vector3(wx - centre.x, y - 0.03, wz - centre.z)))
		if i % 22 == 0 and y > 1.75:
			var fb := Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.75, 1.35))
			flower_xforms.append(Transform3D(fb, Vector3(wx - centre.x, y + 0.32 * sc, wz - centre.z)))

	if grass_xforms.is_empty():
		return {"node": null, "flower_node": null, "mm": null, "rect": rect}

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _blade_mesh
	mm.instance_count = grass_xforms.size()
	for i in grass_xforms.size():
		mm.set_instance_transform(i, grass_xforms[i])

	var gnode := MultiMeshInstance3D.new()
	gnode.multimesh = mm
	gnode.position = centre
	gnode.material_override = _grass_mat
	gnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gnode.visibility_range_end = FAR + 14.0
	gnode.visibility_range_end_margin = 10.0
	add_child(gnode)

	var fnode: MultiMeshInstance3D = null
	if not flower_xforms.is_empty():
		var fmm := MultiMesh.new()
		fmm.transform_format = MultiMesh.TRANSFORM_3D
		fmm.mesh = _flower_mesh
		fmm.instance_count = flower_xforms.size()
		for i in flower_xforms.size():
			fmm.set_instance_transform(i, flower_xforms[i])
		fnode = MultiMeshInstance3D.new()
		fnode.multimesh = fmm
		fnode.position = centre
		fnode.material_override = _flower_mat
		fnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fnode.visibility_range_end = FAR + 8.0
		add_child(fnode)

	return {"node": gnode, "flower_node": fnode, "mm": mm, "rect": rect}

func _update_trail(p: Vector3, dt: float) -> void:
	if dt <= 0.0:
		return
	_fade_timer += dt
	_trail_upload_timer += dt
	if _fade_timer >= 0.25:
		_fade_timer = 0.0
		if not _trail_cells.is_empty():
			var dead: Array[Vector2i] = []
			for q in _trail_cells.keys():
				var nv := maxf(float(_trail_cells[q]) - 0.02, 0.0)
				_trail_img.set_pixel(q.x, q.y, Color(nv, 0.0, 0.0, 1.0))
				if nv <= 0.001:
					dead.append(q)
				else:
					_trail_cells[q] = nv
			for q in dead:
				_trail_cells.erase(q)
			_trail_dirty = true
	var uv := (Vector2(p.x, p.z) - _trail_origin) / TRAIL_SPAN + Vector2(0.5, 0.5)
	var c := Vector2i(int(uv.x * TRAIL_SIZE), int(uv.y * TRAIL_SIZE))
	for ox in range(-1, 2):
		for oy in range(-1, 2):
			var q := c + Vector2i(ox, oy)
			if q.x >= 0 and q.y >= 0 and q.x < TRAIL_SIZE and q.y < TRAIL_SIZE:
				var stamp := 1.0 if (ox == 0 and oy == 0) else 0.7
				var prev := float(_trail_cells.get(q, 0.0))
				if stamp > prev + 0.01:
					_trail_cells[q] = stamp
					_trail_img.set_pixel(q.x, q.y, Color(stamp, 0.0, 0.0, 1.0))
					_trail_dirty = true
	if _trail_dirty and _trail_upload_timer >= 0.08:
		_trail_upload_timer = 0.0
		_trail_dirty = false
		_trail_tex.update(_trail_img)

func _update_lod(eye: Vector2) -> void:
	if eye.distance_squared_to(_last_lod_eye) < 2.25 and _chunks.size() == _last_chunk_count:
		return
	_last_lod_eye = eye
	_last_chunk_count = _chunks.size()
	for ch in _chunks.values():
		var mm = ch.mm
		if mm == null or not is_instance_valid(ch.node):
			continue
		var r: Rect2 = ch.rect
		var clamped := Vector2(clampf(eye.x, r.position.x, r.end.x), clampf(eye.y, r.position.y, r.end.y))
		var d := eye.distance_to(clamped)
		var density := lerpf(1.0, FAR_DENSITY, smoothstep(NEAR, FAR, d))
		(mm as MultiMesh).visible_instance_count = mini(ceili(float((mm as MultiMesh).instance_count) * density * 1.1), (mm as MultiMesh).instance_count)

func active_chunk_count() -> int:
	var n := 0
	for ch in _chunks.values():
		if ch.mm != null:
			n += 1
	return n

func sample_trail_at(world_pos: Vector3) -> float:
	var uv := (Vector2(world_pos.x, world_pos.z) - _trail_origin) / TRAIL_SPAN + Vector2(0.5, 0.5)
	var cx := clampi(int(uv.x * TRAIL_SIZE), 0, TRAIL_SIZE - 1)
	var cy := clampi(int(uv.y * TRAIL_SIZE), 0, TRAIL_SIZE - 1)
	return _trail_img.get_pixel(cx, cy).r
