extends Node3D
# Wake behind the stern, hull foam collar, and bow spray — adapts automatically to whichever ship model is active!

const QUAD_CORNERS := [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]

var _sprays: Array[GPUParticles3D] = []
var _strip_timer := 0.0
var _life := 5.0  # seconds a stretch of foam lasts
var _across := 6
var _collar_segs := 20 if OS.has_feature("mobile") else 28
var ship_data := Vector4.ZERO  # for shaders/shipwave.gdshaderinc
var _path: Array[Dictionary] = []
var _strip := ImmediateMesh.new()
var _strip_mat := ShaderMaterial.new()
var _collar := MeshInstance3D.new()
var _collar_mat := ShaderMaterial.new()
var _built_model := ""

func rebuild_collar(model: ShipModel) -> void:
	_built_model = model.model_id
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_bow := -13.8 if model.model_id == "galleon_16c" else -8.0
	var z_stern := 12.6 if model.model_id == "galleon_16c" else 6.8
	for side in [-1.0, 1.0]:
		for i in _collar_segs:
			var quad: Array[Vector3] = []
			var uv: Array[Vector2] = []
			for j in [i, i + 1]:
				var t: float = float(j) / float(_collar_segs)
				var z := lerpf(z_bow, z_stern, t)
				var half: float = (model.galleon_half_beam(z, 0.2) * 0.96) if model.model_id == "galleon_16c" else (model._shape(z).x * 0.88)
				for out in [0.0, 1.0]:
					quad.append(Vector3(side * (half + out * 1.8), 0, z - (1.0 - t) * out * 0.9))
					uv.append(Vector2(out, t))
			for k in [0, 1, 2, 2, 1, 3]:
				st.set_uv(uv[k])
				st.add_vertex(quad[k])
	_collar.mesh = st.commit()

func _setup_collar() -> void:
	_collar_mat.shader = preload("res://shaders/hullfoam.gdshader")
	_collar.material_override = _collar_mat
	_collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_collar.extra_cull_margin = 12.0
	add_child(_collar)

func _setup_trail() -> void:
	_strip_mat.shader = preload("res://shaders/trail.gdshader")
	var node := MeshInstance3D.new()
	node.mesh = _strip
	node.material_override = _strip_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 20.0
	add_child(node)

# Remember where the bow has been and stretch one strip of foam along that path
func _update_trail(delta: float, ship: Node3D, time: float, light: float, forward: Vector3, right: Vector3) -> void:
	var size: float = ship.body.scale.x
	var sp: Dictionary = ship.model.spec()
	var bow_len: float = float(sp.wake_bow) * size
	var width_scale: float = float(sp.wake_half_width) / 2.75 * size
	var head := {"pos": ship.position + forward * bow_len * 0.88, "right": right, "age": 0.0,
		"power": clampf((ship.speed - 0.5) / 7.0, 0.0, 1.0)}
	for point in _path:
		point.age += delta
	while not _path.is_empty() and _path[-1].age > _life:
		_path.pop_back()
	var step_dist := lerpf(2.2, 1.2, clampf(float(_across - 4) / 6.0, 0.0, 1.0))
	if ship.speed > 0.45 and (_path.is_empty() or head.pos.distance_to(_path[0].pos) > step_dist):
		_path.push_front(head.duplicate())
	if _path.is_empty() and ship.speed <= 0.45:
		if _strip.get_surface_count() > 0:
			_strip.clear_surfaces()
		return
	_strip_mat.set_shader_parameter("waves", Waves.params())
	_strip_mat.set_shader_parameter("wave_time", time)
	_strip_mat.set_shader_parameter("light", light)
	_strip_timer += delta
	if _strip_timer < 0.032 and _strip.get_surface_count() > 0:
		return
	_strip_timer = 0.0
	_strip.clear_surfaces()
	var points: Array = [head] + _path
	if points.size() < 2:
		return
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size() - 1:
		for j in _across:
			for corner in QUAD_CORNERS:
				var point: Dictionary = points[i + corner[1]]
				var x: float = (j + corner[0]) * 2.0 / _across - 1.0
				var age: float = point.age / _life
				var half: float = (0.65 + 4.3 * smoothstep(0.0, 0.12, age) + 7.2 * age) * width_scale
				_strip.surface_set_uv(Vector2(x, age))
				_strip.surface_set_uv2(Vector2(point.power, 0))
				_strip.surface_add_vertex(point.pos + point.right * x * half)
	_strip.surface_end()

func _ready() -> void:
	_setup_trail()
	_setup_collar()
	_setup_spray()

# Drops flung up where the bow cuts the sea
func _setup_spray() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.07
	drop.height = 0.14
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.85, 0.92, 0.96, 0.7)
	drop.material = mat
	for side in [-1.0, 1.0]:
		var process := ParticleProcessMaterial.new()
		process.direction = Vector3(side * 0.8, 1.0, 0.2)
		process.spread = 25.0
		process.gravity = Vector3(0, -12.0, 0)
		process.scale_min = 0.4
		process.scale_max = 1.6
		var spray := GPUParticles3D.new()
		spray.process_material = process
		spray.draw_pass_1 = drop
		spray.amount = 300
		spray.lifetime = 0.8
		spray.randomness = 0.6
		spray.local_coords = false
		spray.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
		spray.emitting = false
		spray.set_meta("side", side)
		add_child(spray)
		_sprays.append(spray)

func update(delta: float, ship: Node3D, time: float, storm: float) -> void:
	if _built_model != ship.model.model_id:
		rebuild_collar(ship.model)
	var size: float = ship.body.scale.x
	var sp: Dictionary = ship.model.spec()
	var forward := Vector3(-sin(ship.heading), 0, -cos(ship.heading))
	var right := Vector3(cos(ship.heading), 0, -sin(ship.heading))
	var dim := lerpf(1.0, 0.3, Nature.night())
	_collar.position = Vector3(ship.position.x, 0, ship.position.z)
	_collar.rotation.y = ship.heading
	_collar.scale = Vector3(size, 1, size)
	_collar_mat.set_shader_parameter("waves", Waves.params())
	_collar_mat.set_shader_parameter("wave_time", time)
	_collar_mat.set_shader_parameter("light", lerpf(1.0, 0.45, storm) * dim)
	_collar_mat.set_shader_parameter("strength", clampf(0.55 + ship.speed / 20.0 + storm * 0.3, 0.0, 1.0))
	ship_data = Vector4(ship.position.x, ship.position.z, ship.heading, clampf((ship.speed - 1.0) / 10.0, 0.0, 1.0))
	var hull_cut: Vector4 = ship.model.hull_cutout_uniform(size)
	_collar_mat.set_shader_parameter("ship", ship_data)
	_strip_mat.set_shader_parameter("ship", ship_data)
	_collar_mat.set_shader_parameter("ship_hull", hull_cut)
	_strip_mat.set_shader_parameter("ship_hull", hull_cut)
	_update_trail(delta, ship, time, lerpf(1.0, 0.45, storm) * dim, forward, right)
	var bow_z := float(sp.wake_bow)
	var spray_side := 1.9 if ship.model.model_id == "galleon_16c" else 1.4
	for spray in _sprays:
		var side: float = spray.get_meta("side")
		var at: Vector3 = ship.position + (forward * bow_z + right * side * spray_side) * size
		spray.position = Vector3(at.x, Waves.height(at.x, at.z, time) + 0.25, at.z)
		spray.rotation.y = ship.heading
		spray.emitting = ship.speed > 3.0
		spray.amount_ratio = clampf(ship.speed / 14.0, 0.05, 1.0)
		var process: ParticleProcessMaterial = spray.process_material
		process.initial_velocity_min = 1.0 + ship.speed * 0.2
		process.initial_velocity_max = 2.0 + ship.speed * 0.45

func set_density(share: float, across := 6, life := 4.8) -> void:
	_across = clampi(across, 3, 10)
	_life = clampf(life, 2.5, 6.5)
	for spray in _sprays:
		spray.amount = maxi(8, roundi(300 * share))
