extends Node3D
# Living sea ecosystem: wheeling seabirds, bow-riding dolphins, breaching humpback whale, and reef manta rays.

const WILDLIFE_SHADER := preload("res://shaders/wildlife.gdshader")
const GULL_SCENE := preload("res://models/seagull.glb")
const DOLPHIN_SCENE := preload("res://models/dolphin.glb")
const WHALE_SCENE := preload("res://models/whale.glb")
const MANTA_SCENE := preload("res://models/manta.glb")

signal whale_breached(pos: Vector3)

var _gulls: Array[Dictionary] = []
var _dolphins: Array[Dictionary] = []
var _mantas: Array[Dictionary] = []
var _manta_mats: Array[ShaderMaterial] = []

var _whale: Node3D
var _whale_spout: GPUParticles3D
var _whale_timer := 18.0
var _whale_phase := -1.0  # -1 = submerged/waiting, 0..1 = surfacing & breaching arc
var _whale_origin := Vector3.ZERO
var _whale_dir := Vector3.FORWARD
var _whale_spouted := false

var _dolphin_timer := 6.0
var _dolphin_active := 0.0
var _dolphin_side := 1.0
var _max_gulls := 8 if OS.has_feature("mobile") else 12

func _ready() -> void:
	_setup_gulls()
	_setup_dolphins()
	_setup_whale()
	_setup_mantas()

func _apply_wildlife_shader(scene: Node, mode: float, speed: float, amp: float, glow_col := Color.BLACK) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if not mesh_inst.mesh:
			continue
		for s in mesh_inst.mesh.get_surface_count():
			var src := mesh_inst.mesh.surface_get_material(s) as BaseMaterial3D
			var col := src.albedo_color if src else Color.WHITE
			var sm := ShaderMaterial.new()
			sm.shader = WILDLIFE_SHADER
			sm.set_shader_parameter("base_color", col)
			sm.set_shader_parameter("mode", mode)
			sm.set_shader_parameter("speed", speed)
			sm.set_shader_parameter("amp", amp)
			if src and src.emission_enabled:
				sm.set_shader_parameter("glow_color", glow_col if glow_col != Color.BLACK else src.emission)
				sm.set_shader_parameter("glow_strength", 0.5)
				mats.append(sm)
			mesh_inst.set_surface_override_material(s, sm)
	return mats

func _setup_gulls() -> void:
	for i in 12:
		var gull := GULL_SCENE.instantiate() as Node3D
		_apply_wildlife_shader(gull, 0.0, randf_range(5.2, 6.8), randf_range(0.22, 0.30))
		gull.scale = Vector3.ONE * randf_range(0.85, 1.25)
		add_child(gull)
		_gulls.append({
			"node": gull,
			"angle": randf() * TAU,
			"radius": randf_range(24.0, 72.0),
			"height": randf_range(13.0, 29.0),
			"speed": randf_range(0.22, 0.42) * (1.0 if i % 2 == 0 else -1.0),
			"bob_phase": randf() * TAU,
			"ship_follower": i < 4,
		})

func _setup_dolphins() -> void:
	for i in 4:
		var d := DOLPHIN_SCENE.instantiate() as Node3D
		d.scale = Vector3.ONE * randf_range(0.95, 1.2)
		d.visible = false
		add_child(d)
		_dolphins.append({
			"node": d,
			"offset_side": (i % 2 * 2 - 1) * randf_range(6.0, 12.0),
			"offset_fwd": randf_range(-4.0, 14.0),
			"phase": i * 1.45,
			"rate": randf_range(1.75, 2.2),
		})

func _setup_whale() -> void:
	_whale = WHALE_SCENE.instantiate() as Node3D
	_whale.scale = Vector3.ONE * 1.15
	_whale.visible = false
	add_child(_whale)

	# Vertical mist blow-spout when the whale surfaces
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 14.0
	pm.initial_velocity_min = 8.0
	pm.initial_velocity_max = 13.5
	pm.gravity = Vector3(0, -6.5, 0)
	pm.scale_min = 0.6
	pm.scale_max = 2.0
	var mist := SphereMesh.new()
	mist.radius = 0.32
	mist.height = 0.64
	mist.radial_segments = 6
	mist.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.88, 0.94, 0.98, 0.48)
	mist.material = mat
	_whale_spout = GPUParticles3D.new()
	_whale_spout.process_material = pm
	_whale_spout.draw_pass_1 = mist
	_whale_spout.amount = 65
	_whale_spout.lifetime = 1.4
	_whale_spout.one_shot = true
	_whale_spout.explosiveness = 0.55
	_whale_spout.local_coords = false
	_whale_spout.emitting = false
	_whale_spout.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 45, 60))
	add_child(_whale_spout)

func _setup_mantas() -> void:
	for i in 5:
		var m := MANTA_SCENE.instantiate() as Node3D
		var mats := _apply_wildlife_shader(m, 1.0, randf_range(2.2, 3.0), 0.24, Color(0.12, 0.78, 0.92))
		_manta_mats.append_array(mats)
		m.scale = Vector3.ONE * randf_range(0.95, 1.35)
		m.visible = false
		add_child(m)
		_mantas.append({
			"node": m,
			"angle": i * TAU / 5.0,
			"ring_offset": randf_range(8.0, 26.0),
			"speed": randf_range(0.10, 0.17) * (1.0 if i % 2 == 0 else -1.0),
		})

func set_density(share: float, max_gulls := -1) -> void:
	_whale_spout.amount = maxi(12, roundi(65 * share))
	if max_gulls > 0:
		_max_gulls = clampi(max_gulls, 2, 12)

func update(delta: float, time: float, ship: Node3D, nearby_islands: Array, storm: float) -> void:
	if delta <= 0.0:
		return
	var ship_pos := ship.position
	var forward := Vector3(-sin(ship.heading), 0, -cos(ship.heading))
	var right := Vector3(cos(ship.heading), 0, -sin(ship.heading))

	# Closest real island (not derelict) for gulls & reef mantas
	var nearest := {}
	var best_d := 1e9
	for data in nearby_islands:
		if data.kind == "derelict":
			continue
		var d: float = Vector2(data.pos.x - ship_pos.x, data.pos.z - ship_pos.z).length()
		if d < best_d:
			best_d = d
			nearest = data

	# 1. Seabirds circling ship & nearest island (hide in heavy storm, cap count by mobile quality)
	var gull_vis := storm < 0.72
	for gi in _gulls.size():
		var g: Dictionary = _gulls[gi]
		var node: Node3D = g.node
		var active := gull_vis and gi < _max_gulls
		node.visible = active
		if not active:
			continue
		g.angle += g.speed * delta
		var center: Vector3 = ship_pos if (g.ship_follower or nearest.is_empty()) else nearest.pos
		var rad: float = g.radius if g.ship_follower else (nearest.radius * 0.75 + g.radius * 0.55)
		var x := center.x + cos(g.angle) * rad
		var z := center.z + sin(g.angle) * rad
		var y: float = g.height + sin(time * 1.1 + g.bob_phase) * 2.2
		var prev := node.position
		node.position = Vector3(x, y, z)
		var vel := node.position - prev
		if vel.length_squared() > 0.0001:
			node.rotation.y = atan2(-vel.x, -vel.z)
			node.rotation.z = clampf(-g.speed * 0.85, -0.45, 0.45)

	# 2. Playful dolphins leaping near the bow when sailing smoothly
	if _dolphin_active > 0.0:
		_dolphin_active -= delta
		for d in _dolphins:
			var node: Node3D = d.node
			node.visible = true
			var t: float = time * d.rate + d.phase
			var arc := sin(t)
			var base: Vector3 = ship_pos + forward * (11.0 + d.offset_fwd) + right * (d.offset_side * _dolphin_side)
			var wave_y := Waves.height(base.x, base.z, time)
			# Leap cleanly above the crest, then dive below
			var y := wave_y + arc * 2.35 - 0.55
			node.position = Vector3(base.x, y, base.z)
			var pitch := cos(t) * 0.62
			node.rotation = Vector3(pitch, ship.heading + sin(t * 0.5) * 0.08, 0.0)
	else:
		for d in _dolphins:
			d.node.visible = false
		_dolphin_timer -= delta
		if _dolphin_timer <= 0.0:
			_dolphin_timer = randf_range(16.0, 32.0)
			if ship.speed > 5.0 and storm < 0.55:
				_dolphin_active = randf_range(10.0, 16.0)
				_dolphin_side = 1.0 if randf() > 0.5 else -1.0

	# 3. Majestic open-water Humpback Whale
	if _whale_phase >= 0.0:
		_whale_phase += delta / 11.5
		if _whale_phase >= 1.0:
			_whale_phase = -1.0
			_whale.visible = false
			_whale_timer = randf_range(28.0, 55.0)
		else:
			_whale.visible = true
			var travel := (_whale_phase - 0.5) * 34.0
			var pos := _whale_origin + _whale_dir * travel
			var wave_y := Waves.height(pos.x, pos.z, time)
			var arc := sin(_whale_phase * PI)
			# Smooth arch up out of the deep and graceful tail-up dive
			pos.y = wave_y - 4.2 + arc * 6.0
			_whale.position = pos
			var pitch := cos(_whale_phase * PI) * 0.42
			_whale.rotation = Vector3(pitch, atan2(-_whale_dir.x, -_whale_dir.z), sin(_whale_phase * TAU) * 0.08)
			if not _whale_spouted and _whale_phase > 0.28:
				_whale_spouted = true
				_whale_spout.position = pos + _whale_dir * 4.5 + Vector3(0, 1.8, 0)
				_whale_spout.restart()
				_whale_spout.emitting = true
				whale_breached.emit(pos)
	else:
		_whale_timer -= delta
		if _whale_timer <= 0.0:
			_whale_timer = randf_range(22.0, 44.0)
			# Spawn in clear deep water ahead-side of ship, away from islands
			var side := 1.0 if randf() > 0.5 else -1.0
			var cand := ship_pos + forward * randf_range(55.0, 95.0) + right * side * randf_range(35.0, 70.0)
			var clear := true
			for data in nearby_islands:
				if data.kind != "derelict" and Vector2(cand.x - data.pos.x, cand.z - data.pos.z).length() < data.radius + 45.0:
					clear = false
					break
			if clear:
				_whale_origin = Vector3(cand.x, 0.0, cand.z)
				_whale_dir = forward.rotated(Vector3.UP, randf_range(-0.9, 0.9)).normalized()
				_whale_phase = 0.0
				_whale_spouted = false

	# 4. Graceful Reef Manta Rays gliding in turquoise shallows
	var show_mantas: bool = (not nearest.is_empty()) and best_d < float(nearest.radius) + 140.0
	if show_mantas:
		var bio_boost := lerpf(0.25, 1.35, Nature.night())
		for mat in _manta_mats:
			mat.set_shader_parameter("glow_strength", bio_boost)
	for m in _mantas:
		var node: Node3D = m.node
		node.visible = show_mantas
		if not show_mantas:
			continue
		m.angle += m.speed * delta
		var rad: float = nearest.radius * 0.98 + m.ring_offset
		var x: float = nearest.pos.x + cos(m.angle) * rad
		var z: float = nearest.pos.z + sin(m.angle) * rad
		var wave_y := Waves.height(x, z, time)
		var prev := node.position
		node.position = Vector3(x, wave_y - 0.55 + sin(time * 1.4 + m.angle) * 0.22, z)
		var vel := node.position - prev
		if vel.length_squared() > 0.0001:
			node.rotation.y = atan2(-vel.x, -vel.z)
			node.rotation.z = clampf(-m.speed * 1.2, -0.25, 0.25)

func active_targets() -> Array:
	var out := []
	if _whale_phase >= 0.0 and _whale.visible:
		out.append({"id": "wildlife_whale", "name": "Humpback Whale", "kind": "wildlife", "pos": _whale.position})
	if _dolphin_active > 0.0:
		out.append({"id": "wildlife_dolphin", "name": "Bottlenose Dolphin Pod", "kind": "wildlife", "pos": _dolphins[0].node.position})
	return out
