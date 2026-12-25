extends Node3D
# Phase 2A — Naval Broadside Cannon Combat, Ballistic Round-Shot, VFX, Sinking Enemy AI Raiders,
# and Floating War-Plunder Salvage Crates.

const GRAVITY := 17.5
const MUZZLE_SPEED := 92.0
const CANNON_RELOAD := 3.0
const BROADSIDE_RELOAD := 4.6
const MAX_ENEMIES := 2
const PORT_POS := Vector2(265.0, -185.0)
const SANCTUARY := 520.0  # the starting waters lie about 320m from port, so keep a wide margin

var main: Node
var manned_idx := -1  # -1 = not manning individual gun, 0..N-1 = manning ship.model.cannons[manned_idx]
var aim_yaw := 0.0    # horizontal traverse inside gunport (-0.42..0.42 rad)
var aim_pitch := 0.07 # elevation (-0.10..0.34 rad)

var balls: Array[Dictionary] = []
var effects: Array[Dictionary] = []
var salvo_queue: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var loot_crates: Array[Dictionary] = []

var _spawn_timer := 6.0
var _rng := RandomNumberGenerator.new()

# Shared lightweight GPU meshes & materials (0 multi-light overhead on mobile)
var _ball_mesh := SphereMesh.new()
var _puff_mesh := SphereMesh.new()
var _splinter_mesh := BoxMesh.new()
var _ball_mat := StandardMaterial3D.new()
var _flash_mat := StandardMaterial3D.new()
var _smoke_mat := StandardMaterial3D.new()
var _water_mat := StandardMaterial3D.new()
var _wood_mat := StandardMaterial3D.new()

func setup(owner_node: Node) -> void:
	main = owner_node
	_rng.seed = 1692
	_ball_mesh.radius = 0.22
	_ball_mesh.height = 0.44
	_ball_mesh.radial_segments = 10
	_ball_mesh.rings = 6

	_puff_mesh.radius = 0.55
	_puff_mesh.height = 1.10
	_puff_mesh.radial_segments = 10
	_puff_mesh.rings = 5

	_splinter_mesh.size = Vector3(0.14, 0.08, 0.65)

	_ball_mat.albedo_color = Color(0.14, 0.13, 0.12)
	_ball_mat.metallic = 0.75
	_ball_mat.roughness = 0.42
	_ball_mat.emission_enabled = true
	_ball_mat.emission = Color(1.0, 0.42, 0.10)
	_ball_mat.emission_energy_multiplier = 0.55

	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.74, 0.28, 0.92)
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_smoke_mat.albedo_color = Color(0.78, 0.76, 0.73, 0.62)
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.roughness = 0.98

	_water_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_water_mat.albedo_color = Color(0.86, 0.96, 1.0, 0.82)
	_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_wood_mat.albedo_color = Color(0.46, 0.28, 0.12)
	_wood_mat.roughness = 0.88

func is_manning_cannon() -> bool:
	return manned_idx >= 0 and main != null and manned_idx < main._ship.model.cannons.size()

func enter_cannon(idx: int) -> void:
	if idx < 0 or idx >= main._ship.model.cannons.size():
		return
	manned_idx = idx
	aim_yaw = 0.0
	aim_pitch = 0.07
	main._station = "cannon"
	main._camera.spyglass = false
	main._ambience.spyglass_click(true)
	var c: Dictionary = main._ship.model.cannons[idx]
	main._player.position = c.stand_pos
	main._ui.say("Manning %s — Aim & Left-Click / Space to FIRE, E to leave" % String(c.label))

func exit_cannon() -> void:
	if manned_idx < 0:
		return
	manned_idx = -1
	if main._station == "cannon":
		main._station = ""
	main._ambience.spyglass_click(false)

func adjust_aim(drag: Vector2) -> void:
	aim_yaw = clampf(aim_yaw - drag.x * 0.0032, -0.42, 0.42)
	aim_pitch = clampf(aim_pitch - drag.y * 0.0028, -0.10, 0.34)

func adjust_aim_keys(input: Vector2, delta: float) -> void:
	aim_yaw = clampf(aim_yaw - input.x * delta * 0.85, -0.42, 0.42)
	aim_pitch = clampf(aim_pitch - input.y * delta * 0.65, -0.10, 0.34)

func gunner_camera_pose(ship) -> Array:
	var c: Dictionary = ship.model.cannons[manned_idx]
	var side_sign := float(c.side)
	var eye_world: Vector3 = ship.body.to_global(c.eye_local)
	# Look outward along Port (-X -> yaw +PI/2) or Starboard (+X -> yaw -PI/2)
	var base_yaw := PI * 0.5 if side_sign < 0.0 else -PI * 0.5
	var local_rot := Basis.from_euler(Vector3(aim_pitch, base_yaw + aim_yaw, 0.0), EULER_ORDER_YXZ)
	var view_basis: Basis = ship.body.global_basis.orthonormalized() * local_rot
	return [eye_world, view_basis]

func manned_reload_left() -> float:
	if not is_manning_cannon():
		return 0.0
	return float(main._ship.model.cannons[manned_idx].reload)

func fire_manned_cannon() -> bool:
	if not is_manning_cannon():
		return false
	var ship = main._ship
	var c: Dictionary = ship.model.cannons[manned_idx]
	if float(c.reload) > 0.01:
		main._ui.say("Reloading cannon... (%.1fs)" % float(c.reload))
		return false
	var side_sign := float(c.side)
	var base_yaw := PI * 0.5 if side_sign < 0.0 else -PI * 0.5
	var local_dir := -Basis.from_euler(Vector3(aim_pitch, base_yaw + aim_yaw, 0.0), EULER_ORDER_YXZ).z.normalized()
	var world_dir: Vector3 = (ship.body.global_basis.orthonormalized() * local_dir).normalized()
	var muzzle_world: Vector3 = ship.body.to_global(c.muzzle_local)
	ship.model.trigger_cannon_recoil(manned_idx, CANNON_RELOAD)
	_spawn_shot(muzzle_world, world_dir, ship, true)
	main._camera.add_shake(0.42)
	main._ambience.cannon_fire(1.0)
	return true

# Determines which broadside (-1 Port, +1 Starboard) the camera is currently looking toward
func aimed_broadside_side(ship, cam) -> int:
	var ray: Array = cam.aim_ray()
	var look_dir: Vector3 = ray[1]
	var ship_right := Vector3(cos(ship.heading), 0.0, -sin(ship.heading))
	return 1 if look_dir.dot(ship_right) >= 0.0 else -1

func broadside_reload_left(side: int) -> float:
	return main._ship.port_reload if side < 0 else main._ship.stbd_reload

# --- Third-person aiming: look at the sea and the guns are laid on that spot ---

const AIM_SCREEN_HEIGHT := 0.27  # the aim spot sits above the ship on screen
const MAX_RANGE := 260.0
const TRAVERSE := 0.42

var _sight: Control
var _path := PackedVector2Array()
var _sight_colour := Color.WHITE

func _third_person_aim() -> bool:
	return main._station == "helm" and not main._adventure.ashore and not main._camera.first_person and not main._camera.spyglass

# Where the line of sight through the aim spot meets the sea
func aim_point() -> Vector3:
	var cam: Camera3D = main._camera._camera
	var view := cam.get_viewport().get_visible_rect().size
	var spot := Vector2(view.x * 0.5, view.y * AIM_SCREEN_HEIGHT)
	var from := cam.project_ray_origin(spot)
	var dir := cam.project_ray_normal(spot)
	var ship: Vector3 = main._ship.position
	var flat := Vector2(dir.x, dir.z).normalized()
	var hit := Vector2(from.x, from.z) + flat * MAX_RANGE * 2.0
	if dir.y < -0.005:
		var t := from.y / -dir.y
		hit = Vector2(from.x + dir.x * t, from.z + dir.z * t)
	var off := hit - Vector2(ship.x, ship.z)
	if off.dot(flat) < 0.0:
		off = flat * 25.0
	off = off.normalized() * clampf(off.length(), 25.0, MAX_RANGE)
	return Vector3(ship.x + off.x, 1.2, ship.z + off.y)

# Elevation (x) and traverse (y) that carry a ball from this gun to the target
func _lay_gun(ship, c: Dictionary, target: Vector3) -> Vector2:
	var muzzle: Vector3 = ship.body.to_global(c.muzzle_local)
	var ship_vel: Vector3 = Vector3(-sin(ship.heading), 0.0, -cos(ship.heading)) * float(ship.speed)
	var aim := target
	var elev := 0.0
	var v2 := MUZZLE_SPEED * MUZZLE_SPEED
	for pass_ in 3:  # allow for the speed the ship lends the ball
		var d := maxf(Vector2(aim.x - muzzle.x, aim.z - muzzle.z).length(), 1.0)
		var root_ := v2 * v2 - GRAVITY * (GRAVITY * d * d + 2.0 * (aim.y - muzzle.y) * v2)
		elev = clampf(atan((v2 - sqrt(maxf(root_, 0.0))) / (GRAVITY * d)), -0.2, 0.34)
		aim = target - ship_vel * (d / (MUZZLE_SPEED * cos(elev)))
	var local: Vector3 = ship.body.global_basis.orthonormalized().inverse() * (aim - muzzle)
	var base_yaw := PI * 0.5 if float(c.side) < 0.0 else -PI * 0.5
	var yaw := wrapf(atan2(-local.x, -local.z) - base_yaw, -PI, PI)
	return Vector2(elev, clampf(yaw, -TRAVERSE, TRAVERSE))

# The sight is drawn on the screen, so masts and waves can never hide it
func _build_marker() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_sight = Control.new()
	_sight.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sight.draw.connect(_draw_sight)
	layer.add_child(_sight)

func _draw_sight() -> void:
	if _path.is_empty():
		return
	var end := _path[_path.size() - 1]
	for pass_ in [[Color(0, 0, 0, _sight_colour.a * 0.6), 7.0], [_sight_colour, 3.5]]:
		_sight.draw_arc(end, 24.0, 0, TAU, 32, pass_[0], pass_[1], true)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_sight.draw_line(end + d * 16.0, end + d * 36.0, pass_[0], pass_[1], true)

# Target sight, shown while an enemy is within reach
func _update_marker() -> void:
	if _sight == null:
		_build_marker()
	var ship = main._ship
	var threat := false
	for e in enemies:
		if is_instance_valid(e.ship) and not e.ship.sinking and e.ship.position.distance_to(ship.position) < MAX_RANGE + 60.0:
			threat = true
	_path.clear()
	_sight.visible = threat and _third_person_aim() and not main._ui.is_open()
	if not _sight.visible:
		return
	var side := aimed_broadside_side(ship, main._camera)
	var target := aim_point()
	var right := Vector3(cos(ship.heading), 0.0, -sin(ship.heading)) * float(side)
	var off := Vector3(target.x - ship.position.x, 0.0, target.z - ship.position.z)
	var swing := right.signed_angle_to(off, Vector3.UP)
	var in_arc := absf(swing) <= TRAVERSE
	if not in_arc:  # show where the balls will really go
		off = right.rotated(Vector3.UP, clampf(swing, -TRAVERSE, TRAVERSE)) * off.length()
		target = Vector3(ship.position.x + off.x, target.y, ship.position.z + off.z)
	_sight_colour = Color(1.0, 0.85, 0.3, 0.95) if in_arc else Color(1.0, 0.3, 0.2, 0.9)
	if broadside_reload_left(side) > 0.05:
		_sight_colour.a = 0.45
	var cam: Camera3D = main._camera._camera
	if not cam.is_position_behind(target):
		_path.append(cam.unproject_position(target))
	_sight.queue_redraw()

# Captain's helm broadside order: ripples a staggered volley down all ready guns on Port or Starboard!
func fire_broadside(side: int, pitch_override := -99.0) -> bool:
	var ship = main._ship
	if ship.sinking:
		return false
	var rel: float = ship.port_reload if side < 0 else ship.stbd_reload
	if rel > 0.05:
		main._ui.say("%s broadside reloading (%.1fs)" % ["Port" if side < 0 else "Starboard", rel])
		return false
	var ray: Array = main._camera.aim_ray()
	var look_dir: Vector3 = ray[1]
	var elev := pitch_override if pitch_override > -10.0 else clampf(asin(clampf(look_dir.y, -0.35, 0.45)) + 0.08, 0.02, 0.30)
	var fired_any := false
	var delay := 0.0
	for i in ship.model.cannons.size():
		var c: Dictionary = ship.model.cannons[i]
		if int(c.side) != side:
			continue
		if float(c.reload) > 0.25:
			continue
		salvo_queue.append({
			"ship": ship,
			"idx": i,
			"elev": elev + _rng.randf_range(-0.014, 0.014),
			"yaw_jitter": _rng.randf_range(-0.035, 0.035),
			"delay": delay,
			"is_player": true,
			"target": aim_point() if _third_person_aim() and pitch_override < -10.0 else null,
		})
		delay += 0.07
		fired_any = true
	if fired_any:
		if side < 0:
			ship.port_reload = BROADSIDE_RELOAD
		else:
			ship.stbd_reload = BROADSIDE_RELOAD
		main._ui.say("%s broadside — FIRE!" % ("Port" if side < 0 else "Starboard"))
	return fired_any

func _spawn_shot(muzzle_pos: Vector3, dir: Vector3, shooter_ship: Node3D, from_player: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ball_mesh
	mi.material_override = _ball_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = muzzle_pos
	add_child(mi)
	var ship_vel := Vector3.ZERO
	if is_instance_valid(shooter_ship):
		ship_vel = Vector3(-sin(shooter_ship.heading), 0.0, -cos(shooter_ship.heading)) * float(shooter_ship.speed)
	balls.append({
		"node": mi,
		"pos": muzzle_pos,
		"vel": dir.normalized() * MUZZLE_SPEED + ship_vel,
		"life": 4.2,
		"from_player": from_player,
		"shooter": shooter_ship,
	})
	_spawn_muzzle_blast(muzzle_pos, dir)

func _spawn_muzzle_blast(pos: Vector3, dir: Vector3) -> void:
	var flash := MeshInstance3D.new()
	flash.mesh = _puff_mesh
	flash.material_override = _flash_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.position = pos + dir * 0.45
	flash.scale = Vector3.ONE * 0.9
	add_child(flash)
	effects.append({"node": flash, "vel": dir * 4.5, "age": 0.0, "max_age": 0.14, "grow": 3.8})

	for k in 2:
		var smoke := MeshInstance3D.new()
		smoke.mesh = _puff_mesh
		smoke.material_override = _smoke_mat
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.position = pos + dir * (0.6 + float(k) * 0.65)
		smoke.scale = Vector3.ONE * (0.65 + float(k) * 0.35)
		add_child(smoke)
		effects.append({
			"node": smoke,
			"vel": dir * (5.5 - float(k) * 2.0) + Vector3(0.0, 1.4, 0.0),
			"age": 0.0,
			"max_age": 1.05 + float(k) * 0.35,
			"grow": 2.4,
		})

func _spawn_splash(pos: Vector3) -> void:
	for k in 2:
		var plume := MeshInstance3D.new()
		plume.mesh = _puff_mesh
		plume.material_override = _water_mat
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.position = pos + Vector3(0, 0.35 + float(k) * 0.6, 0)
		plume.scale = Vector3(0.65, 1.4 + float(k) * 0.8, 0.65)
		add_child(plume)
		effects.append({
			"node": plume,
			"vel": Vector3(0, 5.2 + float(k) * 2.4, 0),
			"age": 0.0,
			"max_age": 0.65 + float(k) * 0.2,
			"grow": 1.8,
			"gravity": 14.0,
		})
	if pos.distance_to(main._ship.position) < 220.0:
		main._ambience.water_splash()

func _spawn_wood_hit(pos: Vector3) -> void:
	var spark := MeshInstance3D.new()
	spark.mesh = _puff_mesh
	spark.material_override = _flash_mat
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark.position = pos
	spark.scale = Vector3.ONE * 0.75
	add_child(spark)
	effects.append({"node": spark, "vel": Vector3(0, 1.2, 0), "age": 0.0, "max_age": 0.18, "grow": 3.2})

	for k in 4:
		var sp := MeshInstance3D.new()
		sp.mesh = _splinter_mesh
		sp.material_override = _wood_mat
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.position = pos
		sp.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		add_child(sp)
		var burst := Vector3(_rng.randf_range(-6.0, 6.0), _rng.randf_range(3.0, 8.5), _rng.randf_range(-6.0, 6.0))
		effects.append({"node": sp, "vel": burst, "age": 0.0, "max_age": 0.75, "grow": 0.0, "gravity": 18.0})

# Spawns an Enemy AI Pirate Raider Ship in deep water around the player (used naturally and via menu/tests)
func spawn_raider_near(dist := 165.0, angle_offset := 0.55) -> Dictionary:
	var pship: Node3D = main._ship
	for attempt in 16:
		var ang: float = float(pship.heading) + angle_offset + float(attempt) * 0.39
		var cand: Vector3 = pship.position + Vector3(-sin(ang), 0.0, -cos(ang)) * dist
		cand.y = 0.0
		# Keep Port Haven's peaceful harbour sanctuary clear unless explicitly spawned nearby in open water
		var near_land := false
		for cell_node in main._islands._cells.values():
			if cell_node != null and cell_node.has_meta("info"):
				var info: Dictionary = cell_node.get_meta("info")
				if info.get("radius", 0.0) > 1.0:
					if Vector2(cand.x - info.pos.x, cand.z - info.pos.z).length() < float(info.radius) * 1.22 + 28.0:
						near_land = true
						break
		if near_land and attempt < 15:
			continue
		return _create_enemy_ship(cand, ang + PI)
	return {}

const RAIDER_NAMES := ["Crimson Viper", "Black Scourge", "Iron Kraken", "Dread Corsair", "Bloody Cutlass", "Reef Marauder"]

func _create_enemy_ship(pos: Vector3, heading_rad: float) -> Dictionary:
	var eship := preload("res://scripts/ship.gd").new()
	eship.position = pos
	eship.heading = heading_rad
	eship.max_speed = 18.5
	eship.turn_rate = 0.52
	eship.sail = 0.72
	add_child(eship)
	var use_galleon := _rng.randf() < 0.45
	var mid := "galleon_16c" if use_galleon else "classic"
	var theme := "crimson" if _rng.randf() < 0.7 else "phantom"
	eship.swap_model(mid, "brig", theme)
	var sc := 0.92 if use_galleon else 1.32
	eship.body.scale = Vector3.ONE * sc
	main._trim_shadows(eship)
	var max_hp := 130.0 if use_galleon else 100.0
	var rname: String = RAIDER_NAMES[_rng.randi() % RAIDER_NAMES.size()]
	var entry := {
		"name": rname,
		"ship": eship,
		"hp": max_hp,
		"max_hp": max_hp,
		"reload": 3.5,
		"smoke_t": 0.0,
		"rewarded": false,
		"half_len": (13.0 if use_galleon else 8.2) * sc,
		"half_beam": (4.4 if use_galleon else 2.8) * sc,
	}
	enemies.append(entry)
	return entry

func update(delta: float, time: float) -> void:
	if delta <= 0.0:
		return
	if is_manning_cannon() and (main._adventure.ashore or main._station != "cannon"):
		manned_idx = -1

	_step_salvo_queue(delta)
	_step_balls(delta, time)
	_step_effects(delta)
	_step_enemies(delta, time)
	_step_loot_crates(delta, time)
	_update_marker()

	# Flood emergency check on player ship
	var pship = main._ship
	if pship.flood >= 0.99 and not pship.sinking:
		_damage_player_ship(999.0, 1.0)

func _step_salvo_queue(delta: float) -> void:
	var i := salvo_queue.size() - 1
	while i >= 0:
		var item: Dictionary = salvo_queue[i]
		var d_left: float = float(item.delay) - delta
		if d_left > 0.0:
			item["delay"] = d_left
		else:
			var s_node = item.ship
			if is_instance_valid(s_node) and not s_node.sinking:
				var idx: int = int(item.idx)
				if idx >= 0 and idx < s_node.model.cannons.size():
					var c: Dictionary = s_node.model.cannons[idx]
					var side_sign := float(c.side)
					var base_yaw := PI * 0.5 if side_sign < 0.0 else -PI * 0.5
					var elev := float(item.elev)
					var yaw := float(item.yaw_jitter)
					if item.get("target") != null:
						var lay := _lay_gun(s_node, c, item.target)
						elev = lay.x + _rng.randf_range(-0.006, 0.006)
						yaw = lay.y + float(item.yaw_jitter) * 0.35
					var ldir := -Basis.from_euler(Vector3(elev, base_yaw + yaw, 0.0), EULER_ORDER_YXZ).z.normalized()
					var wdir: Vector3 = (s_node.body.global_basis.orthonormalized() * ldir).normalized()
					var mpos: Vector3 = s_node.body.to_global(c.muzzle_local)
					s_node.model.trigger_cannon_recoil(idx, BROADSIDE_RELOAD)
					_spawn_shot(mpos, wdir, s_node, bool(item.is_player))
					if bool(item.is_player):
						main._camera.add_shake(0.24)
						main._ambience.cannon_fire(1.0)
					else:
						var dist: float = (s_node as Node3D).position.distance_to((main._ship as Node3D).position)
						main._ambience.cannon_fire(clampf(1.0 - dist / 340.0, 0.12, 0.85))
			salvo_queue.remove_at(i)
		i -= 1

func _step_balls(delta: float, time: float) -> void:
	var i := balls.size() - 1
	while i >= 0:
		var b: Dictionary = balls[i]
		var pos: Vector3 = b.pos
		var vel: Vector3 = b.vel
		vel.y -= GRAVITY * delta
		var next := pos + vel * delta
		var life: float = float(b.life) - delta
		var hit := false

		if bool(b.from_player):
			for e in enemies:
				var eship = e.ship
				if is_instance_valid(eship) and not eship.sinking and _point_hits_ship(next, eship, float(e.half_len), float(e.half_beam)):
					_hit_enemy_ship(e, next, pos)
					hit = true
					break
		else:
			var pship = main._ship
			var sp: Dictionary = pship.model.spec()
			var sc: float = pship.body.scale.x
			if not pship.sinking and _point_hits_ship(next, pship, float(sp.wake_bow) * sc, float(sp.wake_half_width) * sc):
				var side_sign := 1.0 if pship.body.to_local(next).x >= 0.0 else -1.0
				_damage_player_ship(13.0, side_sign)
				_spawn_wood_hit(next)
				main._ambience.wood_impact()
				main._camera.add_shake(0.52)
				hit = true

		if not hit:
			var wave_y := Waves.height(next.x, next.z, time)
			if next.y <= wave_y:
				_spawn_splash(Vector3(next.x, wave_y, next.z))
				hit = true
			elif life <= 0.0:
				hit = true

		if hit:
			if is_instance_valid(b.node):
				(b.node as Node3D).queue_free()
			balls.remove_at(i)
		else:
			b["pos"] = next
			b["vel"] = vel
			b["life"] = life
			(b.node as Node3D).position = next
		i -= 1

func _point_hits_ship(world_pt: Vector3, ship_node: Node3D, half_len: float, half_beam: float) -> bool:
	var rel := world_pt - ship_node.position
	if absf(rel.y) > 7.5 or Vector2(rel.x, rel.z).length() > half_len + 2.5:
		return false
	var fwd := Vector3(-sin(ship_node.heading), 0.0, -cos(ship_node.heading))
	var right := Vector3(cos(ship_node.heading), 0.0, -sin(ship_node.heading))
	var along := absf(rel.dot(fwd))
	var across := absf(rel.dot(right))
	return along <= half_len and across <= half_beam + 0.65 and world_pt.y >= ship_node.position.y - 1.2 and world_pt.y <= ship_node.position.y + 6.4

func _hit_enemy_ship(e: Dictionary, hit_pos: Vector3, prev_pos: Vector3) -> void:
	_spawn_wood_hit(hit_pos)
	main._ambience.wood_impact()
	e["hp"] = maxf(float(e.hp) - 26.0, 0.0)
	var eship = e.ship
	if _rng.randf() < 0.28:
		eship.add_breach()
	if float(e.hp) <= 0.0 and not bool(e.rewarded):
		e["rewarded"] = true
		var side_hint := 1.0 if (hit_pos.x - prev_pos.x) >= 0.0 else -1.0
		eship.start_sinking(side_hint)
		var g: Game = main._adventure.game
		g.earn(140)
		g.data.stats["ships_sunk"] = int(g.data.stats.get("ships_sunk", 0)) + 1
		if main._kingdom:
			main._kingdom.add_resources(16, 0, 8)
		main._ambience.fanfare()
		main._ui.say("Sunk the %s! (+140 gold, +16 wood, +8 iron — haul war plunder!)" % String(e.name))
		_spawn_loot_crate(eship.position)
		main._adventure.save()

func _damage_player_ship(amount: float, side_sign: float) -> void:
	if Game.CREATIVE:
		return
	var g: Game = main._adventure.game
	var pship = main._ship
	g.data.hp = maxf(float(g.data.hp) - amount, 0.0)
	main._hud.pulse(true, "Cannon hit! Hull %d / %d" % [roundi(float(g.data.hp)), roundi(g.max_hull())])
	if amount >= 10.0 and amount < 500.0 and (float(g.data.hp) < g.max_hull() * 0.82) and _rng.randf() < 0.30 and pship.breaches < 4:
		pship.add_breach()
		main._ui.say("HULL BREACH in the Cargo Hold! Patch it with planks before we flood!")
	if float(g.data.hp) <= 0.0 and not pship.sinking:
		pship.start_sinking(side_sign)
		if is_manning_cannon():
			exit_cannon()
		main._hud.pulse(true, "Ship sinking! Rescuing crew to Port Haven...")

func _step_enemies(delta: float, time: float) -> void:
	var pship: Node3D = main._ship
	# Handle player ship rescue if fully sunk
	if pship.sinking and pship.sink_progress >= 0.96:
		_rescue_player_to_port_haven()

	# Natural open-sea Corsair Raider spawning (outside Port Haven's 330m safe harbour sanctuary)
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = 11.0
		if enemies.size() < MAX_ENEMIES and not main._adventure.ashore and not _in_sanctuary(pship.position):
			var spawned := spawn_raider_near(_rng.randf_range(240.0, 360.0), _rng.randf_range(-1.4, 1.4))
			if not spawned.is_empty():
				main._ui.say("Black sails on the horizon — %s spotted!" % String(spawned.name))

	var i := enemies.size() - 1
	while i >= 0:
		var e: Dictionary = enemies[i]
		var eship = e.ship
		if not is_instance_valid(eship):
			enemies.remove_at(i)
			i -= 1
			continue
		var dist: float = (eship as Node3D).position.distance_to(pship.position)
		if dist > 1050.0 or (eship.sinking and eship.sink_progress >= 0.99):
			eship.queue_free()
			enemies.remove_at(i)
			i -= 1
			continue

		if not eship.sinking:
			_steer_enemy_ai(e, eship, pship, dist, delta)
			# Crippled battle smoke below 45% HP
			if float(e.hp) < float(e.max_hp) * 0.45:
				e["smoke_t"] = float(e.smoke_t) - delta
				if float(e.smoke_t) <= 0.0:
					e["smoke_t"] = 0.42
					var sm := MeshInstance3D.new()
					sm.mesh = _puff_mesh
					sm.material_override = _smoke_mat
					sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					sm.position = eship.position + Vector3(0, 3.8, 0)
					sm.scale = Vector3.ONE * 1.1
					add_child(sm)
					effects.append({"node": sm, "vel": Vector3(0, 3.2, 0), "age": 0.0, "max_age": 1.6, "grow": 2.2})
			if eship.flood >= 0.99 and not bool(e.rewarded):
				_hit_enemy_ship(e, eship.position + Vector3(0, 1.5, 0), eship.position)

		eship.sail_step(delta, time)
		main._islands.collide(eship)
		i -= 1

func _steer_enemy_ai(e: Dictionary, eship, pship, dist: float, delta: float) -> void:
	var to_player := Vector2(pship.position.x - eship.position.x, pship.position.z - eship.position.z)
	var bearing := atan2(-to_player.x, -to_player.y)
	var desired_heading := bearing
	var sheltered := _in_sanctuary(pship.position)
	if sheltered:
		desired_heading = bearing + PI  # raiders break off under the harbour guns
	elif dist < 155.0 and not main._adventure.ashore and not pship.sinking:
		# Turn perpendicular to bring broadside cannons to bear!
		var port_broad := bearing - PI * 0.5
		var stbd_broad := bearing + PI * 0.5
		desired_heading = port_broad if absf(angle_difference(eship.heading, port_broad)) < absf(angle_difference(eship.heading, stbd_broad)) else stbd_broad
		if dist < 68.0:
			desired_heading += 0.45  # peel off slightly to avoid ramming deadlock

	# Simple island avoidance lookahead
	var fwd := Vector3(-sin(float(eship.heading)), 0.0, -cos(float(eship.heading)))
	var probe: Vector3 = (eship as Node3D).position + fwd * 48.0
	for cell_node in main._islands._cells.values():
		if cell_node != null and cell_node.has_meta("info"):
			var info: Dictionary = cell_node.get_meta("info")
			var r := float(info.get("radius", 0.0))
			if r > 1.0 and Vector2(probe.x - info.pos.x, probe.z - info.pos.z).length() < r * 1.15 + 24.0:
				var away := Vector2(eship.position.x - info.pos.x, eship.position.z - info.pos.z)
				desired_heading = atan2(-away.x, -away.y)
				break

	var diff := angle_difference(eship.heading, desired_heading)
	eship.helm.x = clampf(diff * 1.8, -1.0, 1.0)
	var target_sail := 0.85 if dist > 165.0 else (0.52 if dist > 75.0 else 0.30)
	if main._adventure.ashore:
		target_sail = 0.25
	eship.sail = move_toward(eship.sail, target_sail, delta * 0.35)

	# Fire broadside when player ship is within 195m and lined up off Port or Starboard beam
	e["reload"] = maxf(float(e.reload) - delta, 0.0)
	if float(e.reload) <= 0.0 and dist < 195.0 and not sheltered and not main._adventure.ashore and not pship.sinking:
		var ship_right := Vector2(cos(eship.heading), -sin(eship.heading))
		var dir2 := to_player.normalized()
		var dot_r := dir2.dot(ship_right)
		if absf(dot_r) > 0.84:
			var side := 1 if dot_r > 0.0 else -1
			var elev := clampf(dist / (MUZZLE_SPEED * MUZZLE_SPEED) * GRAVITY * 0.52, 0.02, 0.26)
			var d := 0.0
			var count := 0
			for idx in eship.model.cannons.size():
				var c: Dictionary = eship.model.cannons[idx]
				if int(c.side) == side and count < 3:
					salvo_queue.append({
						"ship": eship,
						"idx": idx,
						"elev": elev + _rng.randf_range(-0.02, 0.02),
						"yaw_jitter": _rng.randf_range(-0.05, 0.05),
						"delay": d,
						"is_player": false,
					})
					d += 0.11
					count += 1
			e["reload"] = 6.8

func _spawn_loot_crate(world_pos: Vector3) -> void:
	var crate := Node3D.new()
	crate.position = Vector3(world_pos.x, 0.0, world_pos.z)
	add_child(crate)
	MeshKit.add(crate, MeshKit.box(Vector3(1.5, 0.9, 1.1)), Color(0.42, 0.25, 0.10), Vector3(0, 0.15, 0))
	MeshKit.add(crate, MeshKit.box(Vector3(1.56, 0.12, 1.16)), Color(0.85, 0.68, 0.22), Vector3(0, 0.35, 0))
	loot_crates.append({"node": crate, "pos": crate.position, "life": 180.0})

func _step_loot_crates(delta: float, time: float) -> void:
	var pship = main._ship
	var i := loot_crates.size() - 1
	while i >= 0:
		var lc: Dictionary = loot_crates[i]
		lc["life"] = float(lc.life) - delta
		if not is_instance_valid(lc.node) or float(lc.life) <= 0.0:
			if is_instance_valid(lc.node):
				(lc.node as Node3D).queue_free()
			loot_crates.remove_at(i)
			i -= 1
			continue
		var nd := lc.node as Node3D
		var p := nd.position
		nd.position.y = Waves.height(p.x, p.z, time) - 0.15
		nd.rotation.y += delta * 0.45
		nd.rotation.z = sin(time * 1.8 + p.x) * 0.12
		if Vector2(p.x - pship.position.x, p.z - pship.position.z).length() < 16.0 and not pship.sinking:
			var g: Game = main._adventure.game
			g.earn(85)
			g.data["planks"] = mini(int(g.data.get("planks", 8)) + 3, 20)
			g.data["ammo_rifle"] = mini(int(g.data.get("ammo_rifle", 18)) + 6, 36)
			g.data.hp = minf(float(g.data.hp) + 25.0, g.max_hull())
			if main._kingdom:
				main._kingdom.add_resources(12, 6, 5)
			main._ambience.coin()
			main._ui.say("Hauled sunken war plunder! (+85 gold, +12 wood, +6 stone, +5 iron, +3 planks)")
			nd.queue_free()
			loot_crates.remove_at(i)
		i -= 1

func _rescue_player_to_port_haven() -> void:
	var pship = main._ship
	var g: Game = main._adventure.game
	_clear_hostiles()
	pship.reset_damage_state()
	pship.position = Vector3(135.0, 0.0, -110.0)
	pship.heading = -0.92
	pship.sail = 0.0
	pship.speed = 0.0
	pship.anchored = true
	g.data.hp = g.max_hull() * 0.75
	g.data["planks"] = maxi(int(g.data.get("planks", 0)), 5)
	main._stand_at("helm")
	main._station = "helm"
	main._ui.say("Rescued to Port Haven anchorage — ship refitted and ready to sail!")
	main._adventure.save()

func _in_sanctuary(pos: Vector3) -> bool:
	return Vector2(pos.x, pos.z).distance_to(PORT_POS) < SANCTUARY

# A rescued ship must not be followed into port by the raiders that sank it
func _clear_hostiles() -> void:
	for e in enemies:
		if is_instance_valid(e.ship):
			e.ship.queue_free()
	enemies.clear()
	salvo_queue.clear()
	for b in balls:
		if is_instance_valid(b.node):
			b.node.queue_free()
	balls.clear()
	_spawn_timer = 30.0

func _step_effects(delta: float) -> void:
	var i := effects.size() - 1
	while i >= 0:
		var fx: Dictionary = effects[i]
		var age: float = float(fx.age) + delta
		var max_age: float = float(fx.max_age)
		if not is_instance_valid(fx.node) or age >= max_age:
			if is_instance_valid(fx.node):
				(fx.node as Node3D).queue_free()
			effects.remove_at(i)
		else:
			var nd := fx.node as Node3D
			var vel: Vector3 = fx.vel
			if fx.has("gravity"):
				vel.y -= float(fx.gravity) * delta
				fx["vel"] = vel
			nd.position += vel * delta
			var grow := float(fx.get("grow", 0.0))
			if grow > 0.0:
				nd.scale += Vector3.ONE * (grow * delta)
			fx["age"] = age
		i -= 1

# Cargo Hold plank repair interaction
func patch_player_breach() -> void:
	var pship = main._ship
	var g: Game = main._adventure.game
	if pship.breaches <= 0:
		main._ui.say("Hull is watertight — no breaches to patch.")
		return
	var planks := int(g.data.get("planks", 0))
	if planks <= 0:
		main._ui.say("Out of oak planks! Restock at the supply crate, Port Haven, or salvage flotsam.")
		return
	g.data["planks"] = planks - 1
	pship.patch_breach()
	g.data.hp = minf(float(g.data.hp) + 14.0, g.max_hull())
	main._ambience.repair_hammer()
	main._ui.say("Hull breach patched! (%d breaches left · %d oak planks remaining)" % [pship.breaches, int(g.data["planks"])])
	main._adventure.save()

func restock_from_ship_crate() -> void:
	var g: Game = main._adventure.game
	g.data["ammo_rifle"] = maxi(int(g.data.get("ammo_rifle", 0)), 18)
	g.data["bandages"] = maxi(int(g.data.get("bandages", 0)), 3)
	g.data["planks"] = maxi(int(g.data.get("planks", 0)), 4)
	main._ambience.spyglass_click(true)
	main._ui.say("Restocked from magazine: %d Rifle Shot · %d Bandages · %d Oak Planks" % [
		int(g.data["ammo_rifle"]), int(g.data["bandages"]), int(g.data["planks"])])
	main._adventure.save()
