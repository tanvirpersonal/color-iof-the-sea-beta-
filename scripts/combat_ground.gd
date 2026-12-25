extends Node3D
# Phase 2B — Pirate Personal Weapons (1: Cutlass / Boarding Knife, 2: Flintlock Rifle / Musket),
# 1st-Person Viewmodels + 3rd-Person Hand Attachment, Parry/ADS, Bandage Healing, and Hostile Island Raiders!

const PirateBody := preload("res://scripts/pirate_body.gd")
const CUTLASS_PATH := "res://models/weapons/pirate_cutlass.glb"
const RIFLE_PATH := "res://models/weapons/flintlock_rifle.glb"

const WEAPON_NONE := 0
const WEAPON_CUTLASS := 1
const WEAPON_RIFLE := 2

const CUTLASS_COOLDOWN := 0.36
const CUTLASS_RANGE := 2.85
const CUTLASS_DMG := 36.0

const RIFLE_RELOAD_TIME := 2.15
const RIFLE_RANGE := 170.0
const RIFLE_DMG := 72.0

var main: Node
var weapon := WEAPON_NONE
var blocking := false
var aiming := false

var _slash_timer := 0.0
var _slash_anim := 0.0
var _combo_side := 1.0
var _rifle_reload := 0.0
var _rifle_kick := 0.0
var _sway_t := 0.0

# 1st-person viewmodel attached to Camera3D + 3rd-person right-hand weapon prop
var _vm_root: Node3D
var _vm_cutlass: Node3D
var _vm_rifle: Node3D
var _tp_cutlass: Node3D
var _tp_rifle: Node3D

# Hostile island pirate raiders + visual tracers/sparks
var raiders: Array[Dictionary] = []
var cleared_islands := {}  # key_text -> true when Raider Captain is defeated
var _fx: Array[Dictionary] = []
var _puff_mesh := SphereMesh.new()
var _flash_mat := StandardMaterial3D.new()
var _smoke_mat := StandardMaterial3D.new()
var _blood_mat := StandardMaterial3D.new()
var _rng := RandomNumberGenerator.new()
var _scene_cache := {}
var _sanitized_mats := {}

func setup(owner_node: Node) -> void:
	main = owner_node
	_rng.seed = 1715
	_puff_mesh.radius = 0.24
	_puff_mesh.height = 0.48
	_puff_mesh.radial_segments = 8
	_puff_mesh.rings = 4

	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.78, 0.30, 0.95)
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_smoke_mat.albedo_color = Color(0.82, 0.80, 0.78, 0.58)
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blood_mat.albedo_color = Color(1.0, 0.36, 0.18, 0.88)
	_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Attach 1st-person viewmodel holder directly to Camera3D
	_vm_root = Node3D.new()
	_vm_root.name = "FirstPersonWeapons"
	main._camera._camera.add_child(_vm_root)
	_vm_cutlass = _build_cutlass_mesh(1.0)
	_vm_rifle = _build_rifle_mesh(1.0)
	_disable_shadows(_vm_cutlass)
	_disable_shadows(_vm_rifle)
	_vm_root.add_child(_vm_cutlass)
	_vm_root.add_child(_vm_rifle)

	# Attach 3rd-person weapon props to Captain's right hand socket (GLB BoneAttachment3D or fallback ArmR)
	var hand_r: Node3D = main._player.right_hand_socket if main._player.right_hand_socket else main._player._arm_r
	if hand_r:
		var use_skel: bool = main._player.has_skeletal_rig()
		if not use_skel:
			_tp_cutlass = _build_cutlass_mesh(0.95)
			_tp_cutlass.position = Vector3(0.05, -0.52, -0.18)
			_tp_cutlass.rotation_degrees = Vector3(-65.0, 0.0, 0.0)
			hand_r.add_child(_tp_cutlass)

		_tp_rifle = _build_rifle_mesh(0.92)
		if use_skel:
			_tp_rifle.position = Vector3(0.02, 0.05, 0.04)
			_tp_rifle.rotation_degrees = Vector3(72.0, 12.0, -8.0)
		else:
			_tp_rifle.position = Vector3(0.05, -0.48, -0.24)
			_tp_rifle.rotation_degrees = Vector3(-75.0, 0.0, 0.0)
		hand_r.add_child(_tp_rifle)

	var saved_w := int(main._adventure.game.data.get("weapon", 0))
	equip(clampi(saved_w, 0, 2), true)

func _load_weapon_scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		if not ResourceLoader.exists(path):
			return null
		var packed := load(path) as PackedScene
		if packed == null:
			return null
		_scene_cache[path] = packed
	return _scene_cache[path]

func _sanitize_gl_compat_materials(root_node: Node) -> void:
	if root_node is MeshInstance3D:
		_sanitize_mesh_instance(root_node as MeshInstance3D)
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		_sanitize_mesh_instance(node as MeshInstance3D)

func _sanitize_mesh_instance(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat == null:
			mat = mi.mesh.surface_get_material(s)
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).normal_enabled:
			if not _sanitized_mats.has(mat):
				var dup := mat.duplicate() as StandardMaterial3D
				dup.normal_enabled = false
				_sanitized_mats[mat] = dup
			mi.set_surface_override_material(s, _sanitized_mats[mat])

func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_disable_shadows(c)

func _build_cutlass_mesh(sc: float) -> Node3D:
	var scene := _load_weapon_scene(CUTLASS_PATH)
	if scene != null:
		var root_glb := scene.instantiate() as Node3D
		if root_glb != null:
			_sanitize_gl_compat_materials(root_glb)
			root_glb.scale = Vector3.ONE * sc
			return root_glb

	var root_n := Node3D.new()
	root_n.scale = Vector3.ONE * sc
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.82, 0.85, 0.89)
	steel.metallic = 0.90
	steel.roughness = 0.20
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.86, 0.66, 0.24)
	brass.metallic = 0.85
	brass.roughness = 0.28
	# Leather grip & brass basket guard
	MeshKit.add(root_n, MeshKit.cylinder(0.022, 0.025, 0.16, 8), Color(0.20, 0.11, 0.06), Vector3(0, 0, 0.06), Vector3(90, 0, 0))
	var pommel := MeshKit.add(root_n, MeshKit.cylinder(0.030, 0.024, 0.035, 8), Color(0.86, 0.66, 0.24), Vector3(0, 0, 0.15), Vector3(90, 0, 0))
	pommel.material_override = brass
	var guard := MeshKit.add(root_n, MeshKit.box(Vector3(0.075, 0.13, 0.022)), Color(0.86, 0.66, 0.24), Vector3(0, -0.01, -0.025))
	guard.material_override = brass
	var knuckle := MeshKit.add(root_n, MeshKit.box(Vector3(0.022, 0.022, 0.15)), Color(0.86, 0.66, 0.24), Vector3(0, -0.065, 0.055))
	knuckle.material_override = brass
	# Slightly curvedpirate cutlass steel blade + clipped tip
	var blade1 := MeshKit.add(root_n, MeshKit.box(Vector3(0.010, 0.044, 0.44)), Color.WHITE, Vector3(0, 0.005, -0.25))
	blade1.material_override = steel
	var blade2 := MeshKit.add(root_n, MeshKit.box(Vector3(0.009, 0.040, 0.26)), Color.WHITE, Vector3(0, 0.022, -0.58), Vector3(5.5, 0, 0))
	blade2.material_override = steel
	return root_n

func _build_rifle_mesh(sc: float) -> Node3D:
	var scene := _load_weapon_scene(RIFLE_PATH)
	if scene != null:
		var root_glb := scene.instantiate() as Node3D
		if root_glb != null:
			_sanitize_gl_compat_materials(root_glb)
			root_glb.scale = Vector3.ONE * sc
			return root_glb

	var root_n := Node3D.new()
	root_n.scale = Vector3.ONE * sc
	var walnut := Color(0.30, 0.16, 0.08)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.34, 0.36, 0.40)
	steel.metallic = 0.88
	steel.roughness = 0.34
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.65, 0.24)
	brass.metallic = 0.86
	brass.roughness = 0.28
	# Walnut shoulder buttstock & long forestock
	MeshKit.add(root_n, MeshKit.box(Vector3(0.046, 0.105, 0.28)), walnut, Vector3(0, -0.042, 0.18), Vector3(-14, 0, 0))
	MeshKit.add(root_n, MeshKit.box(Vector3(0.042, 0.048, 0.64)), walnut, Vector3(0, -0.012, -0.26))
	# Octagonal flintlock barrel + ramrod + front iron sight post
	var barrel := MeshKit.add(root_n, MeshKit.cylinder(0.018, 0.022, 0.84, 8), Color.WHITE, Vector3(0, 0.020, -0.36), Vector3(90, 0, 0))
	barrel.material_override = steel
	var sight := MeshKit.add(root_n, MeshKit.box(Vector3(0.006, 0.020, 0.014)), Color.WHITE, Vector3(0, 0.042, -0.75))
	sight.material_override = brass
	var rear_notch := MeshKit.add(root_n, MeshKit.box(Vector3(0.022, 0.012, 0.012)), Color.WHITE, Vector3(0, 0.040, 0.02))
	rear_notch.material_override = steel
	# Brass barrel bands & flintlock hammer lockplate
	for bz in [-0.14, -0.38, -0.60]:
		var band := MeshKit.add(root_n, MeshKit.box(Vector3(0.048, 0.056, 0.020)), Color.WHITE, Vector3(0, 0.002, bz))
		band.material_override = brass
	var lock := MeshKit.add(root_n, MeshKit.box(Vector3(0.014, 0.036, 0.11)), Color.WHITE, Vector3(0.026, 0.004, 0.01))
	lock.material_override = brass
	var hammer := MeshKit.add(root_n, MeshKit.box(Vector3(0.010, 0.048, 0.018)), Color.WHITE, Vector3(0.032, 0.034, 0.02), Vector3(22, 0, 0))
	hammer.material_override = steel
	return root_n

func equip(slot: int, silent := false) -> void:
	if slot == weapon and not silent and slot != WEAPON_NONE:
		weapon = WEAPON_NONE
	else:
		weapon = clampi(slot, 0, 2)
	blocking = false
	aiming = false
	main._adventure.game.data["weapon"] = weapon
	if not silent:
		main._ambience.spyglass_click(weapon != WEAPON_NONE)
		match weapon:
			WEAPON_NONE:
				main._ui.say("Weapons holstered")
			WEAPON_CUTLASS:
				main._ui.say("Equipped Pirate Cutlass — Click/Space: Slash  ·  Right-Click/G: Parry")
			WEAPON_RIFLE:
				main._ui.say("Equipped Flintlock Rifle (%d shot) — Right-Click/G: Iron Sights  ·  Click/Space: Fire" % int(main._adventure.game.data.get("ammo_rifle", 0)))

func cycle_weapon() -> void:
	equip((weapon + 1) % 3)

func set_secondary_hold(active: bool) -> void:
	if weapon == WEAPON_CUTLASS:
		blocking = active
		aiming = false
	elif weapon == WEAPON_RIFLE:
		aiming = active and _rifle_reload <= 0.02
		blocking = false
	else:
		blocking = false
		aiming = false

func toggle_secondary() -> void:
	if weapon == WEAPON_CUTLASS:
		set_secondary_hold(not blocking)
	elif weapon == WEAPON_RIFLE:
		set_secondary_hold(not aiming)

func is_ads() -> bool:
	return weapon == WEAPON_RIFLE and aiming and _rifle_reload <= 0.05 and not main._camera.spyglass

func weapon_reload_ratio() -> float:
	if weapon == WEAPON_RIFLE and _rifle_reload > 0.0:
		return 1.0 - clampf(_rifle_reload / RIFLE_RELOAD_TIME, 0.0, 1.0)
	return 1.0

func manual_reload() -> void:
	if weapon != WEAPON_RIFLE:
		return
	var ammo := int(main._adventure.game.data.get("ammo_rifle", 0))
	if ammo <= 0:
		main._ui.say("Out of flintlock lead shot! Restock at ship's supply crate or Port Haven.")
		return
	if _rifle_reload <= 0.01:
		main._ui.say("Flintlock rifle is primed and ready (%d shot)." % ammo)

func use_bandage() -> bool:
	var g: Game = main._adventure.game
	var cur_hp := float(g.data.get("player_hp", 100.0))
	if cur_hp >= 99.5:
		main._ui.say("Captain is already at full health (100 HP).")
		return false
	var count := int(g.data.get("bandages", 0))
	if count <= 0:
		main._ui.say("No bandages left! Restock from the ship's supply crate or Port Haven.")
		return false
	g.data["bandages"] = count - 1
	g.data["player_hp"] = minf(cur_hp + 48.0, 100.0)
	main._ambience.coin()
	main._player.play_oneshot("HealBandage", 1.0)
	main._ui.say("Used bandage & rum tot (+48 HP · %d left)" % int(g.data["bandages"]))
	return true

func primary_attack() -> bool:
	if weapon == WEAPON_CUTLASS:
		return _swing_cutlass()
	elif weapon == WEAPON_RIFLE:
		return _fire_rifle()
	return false

func _swing_cutlass() -> bool:
	if _slash_timer > 0.01:
		return false
	blocking = false
	_slash_timer = CUTLASS_COOLDOWN
	_slash_anim = 1.0
	_combo_side = -_combo_side
	main._player.play_oneshot("CutlassSlash" if _combo_side > 0.0 else "CutlassSlashBackhand", 1.25, 0.34)
	main._ambience.sword_swing()

	var p_pos := _player_world_pos()
	var aim_fwd := _aim_forward_flat()
	var hit_any := false
	for r in raiders:
		if float(r.hp) <= 0.0 or not is_instance_valid(r.node):
			continue
		var rnode := r.node as Node3D
		var to_r := rnode.global_position - p_pos
		var flat := Vector3(to_r.x, 0.0, to_r.z)
		var dist := flat.length()
		if dist <= CUTLASS_RANGE and absf(to_r.y) < 2.2:
			if dist < 0.75 or flat.normalized().dot(aim_fwd) > 0.25:
				_damage_raider(r, CUTLASS_DMG, rnode.global_position + Vector3(0, 1.15, 0), flat.normalized() * 1.45)
				hit_any = true
	if hit_any:
		main._camera.add_shake(0.18)
	elif main._adventure.ashore and main._kingdom:
		main._kingdom.try_harvest_resources(p_pos + aim_fwd * 1.4, main._adventure.island)
	return true

func _fire_rifle() -> bool:
	if _rifle_reload > 0.01:
		main._ui.say("Ramming powder & ball... (%.1fs)" % _rifle_reload)
		return false
	var g: Game = main._adventure.game
	var ammo := int(g.data.get("ammo_rifle", 0))
	if ammo <= 0:
		main._ambience.spyglass_click(false)
		main._ui.say("Click! Out of rifle shot — restock at ship supply crate!")
		return false
	g.data["ammo_rifle"] = ammo - 1
	_rifle_reload = RIFLE_RELOAD_TIME
	_rifle_kick = 1.0
	aiming = false
	main._player.play_oneshot("RifleFire", 1.15, 0.36)
	main._ambience.rifle_fire()
	main._camera.add_shake(0.28)

	var ray: Array = main._camera.aim_ray()
	var origin: Vector3 = ray[0]
	var dir: Vector3 = ray[1]
	if not main._camera.first_person:
		# In 3rd-person, fire from the captain's shoulder toward the camera's forward aim point
		var target_pt := origin + dir * 75.0
		origin = _player_world_pos() + Vector3(0, 1.42, 0)
		dir = (target_pt - origin).normalized()

	var muzzle_pos: Vector3
	if main._camera.first_person and _vm_rifle != null:
		var muzzle := _vm_rifle.find_child("Muzzle", true, false) as Node3D
		muzzle_pos = muzzle.global_position if muzzle != null else _vm_rifle.to_global(Vector3(0, 0.02, -0.82))
	else:
		muzzle_pos = origin + dir * 0.85
	_spawn_gun_smoke(muzzle_pos, dir)

	# Ray-capsule intersection against all living raiders
	var best_r := {}
	var best_t := RIFLE_RANGE
	var headshot := false
	for r in raiders:
		if float(r.hp) <= 0.0 or not is_instance_valid(r.node):
			continue
		var rnode := r.node as Node3D
		var base := rnode.global_position
		# Check head sphere first, then torso cylinder
		var head_c := base + Vector3(0, 1.56, 0)
		var t_head := _ray_sphere(origin, dir, head_c, 0.34)
		if t_head > 0.0 and t_head < best_t:
			best_t = t_head
			best_r = r
			headshot = true
			continue
		var chest_c := base + Vector3(0, 0.96, 0)
		var t_body := _ray_sphere(origin, dir, chest_c, 0.56)
		if t_body > 0.0 and t_body < best_t:
			best_t = t_body
			best_r = r
			headshot = false

	if not best_r.is_empty():
		var hit_pt := origin + dir * best_t
		var dmg := 105.0 if headshot else RIFLE_DMG
		_damage_raider(best_r, dmg, hit_pt, dir * 1.1)
	return true

func _ray_sphere(ro: Vector3, rd: Vector3, centre: Vector3, radius: float) -> float:
	var oc := ro - centre
	var b := oc.dot(rd)
	var c := oc.dot(oc) - radius * radius
	var disc := b * b - c
	if disc < 0.0:
		return -1.0
	var t := -b - sqrt(disc)
	return t if t > 0.1 else -1.0

func _spawn_gun_smoke(pos: Vector3, dir: Vector3) -> void:
	var fl := MeshInstance3D.new()
	fl.mesh = _puff_mesh
	fl.material_override = _flash_mat
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl.position = pos
	fl.scale = Vector3.ONE * 0.65
	add_child(fl)
	_fx.append({"node": fl, "vel": dir * 2.5, "age": 0.0, "max": 0.10, "grow": 2.4})

	var sm := MeshInstance3D.new()
	sm.mesh = _puff_mesh
	sm.material_override = _smoke_mat
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sm.position = pos + dir * 0.25
	sm.scale = Vector3.ONE * 0.75
	add_child(sm)
	_fx.append({"node": sm, "vel": dir * 1.8 + Vector3(0, 0.85, 0), "age": 0.0, "max": 0.95, "grow": 1.8})

func _spawn_hit_spark(pos: Vector3) -> void:
	var sp := MeshInstance3D.new()
	sp.mesh = _puff_mesh
	sp.material_override = _blood_mat
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.position = pos
	sp.scale = Vector3.ONE * 0.55
	add_child(sp)
	_fx.append({"node": sp, "vel": Vector3(0, 1.1, 0), "age": 0.0, "max": 0.22, "grow": 1.6})

func _damage_raider(r: Dictionary, dmg: float, hit_pos: Vector3, knock: Vector3) -> void:
	_spawn_hit_spark(hit_pos)
	main._ambience.sword_parry() if weapon == WEAPON_CUTLASS else main._ambience.wood_impact()
	r["hp"] = maxf(float(r.hp) - dmg, 0.0)
	r["alert"] = true
	r["stagger"] = 0.32
	var rnode := r.node as Node3D
	if is_instance_valid(rnode):
		var next_p := rnode.position + Vector3(knock.x, 0.0, knock.z)
		if main._adventure.ashore:
			var gh: float = main._adventure.ground(next_p.x, next_p.z)
			if is_finite(gh) and gh > 0.1:
				rnode.position = Vector3(next_p.x, gh, next_p.z)
	if float(r.hp) <= 0.0:
		var is_cap := bool(r.is_captain)
		var reward := 75 if is_cap else 25
		var g: Game = main._adventure.game
		g.earn(reward)
		g.data.stats["raiders_defeated"] = int(g.data.stats.get("raiders_defeated", 0)) + 1
		if main._kingdom:
			if is_cap:
				main._kingdom.add_resources(15, 12, 8)
			else:
				main._kingdom.add_resources(6, 4, 2)
		if is_cap:
			var ikey := Game.key_text(main._adventure.island.key) if not main._adventure.island.is_empty() else ""
			if ikey != "":
				cleared_islands[ikey] = true
			main._ambience.fanfare()
			main._player.play_oneshot("CaptainSalute", 1.0)
			main._ui.say("Defeated %s! Island secured (+%d gold, +15 wood, +12 stone — press B to claim Kingdom!)" % [String(r.name), reward])
		else:
			main._ambience.coin()
			main._ui.say("%s felled! (+%d gold)" % [String(r.name), reward])

func damage_player(amount: float, from_melee: bool, attacker := {}) -> void:
	if Game.CREATIVE:
		return  # enemies can be fought, but cannot hurt the captain
	var g: Game = main._adventure.game
	var final_dmg := amount
	if from_melee and weapon == WEAPON_CUTLASS and blocking:
		final_dmg = amount * 0.18
		main._ambience.sword_parry()
		main._camera.add_shake(0.15)
		if not attacker.is_empty():
			attacker["stagger"] = 0.65
		main._ui.say("Parried blade!")
	else:
		main._camera.add_shake(0.36)
		main._player.play_oneshot("HitReact", 1.1, 0.35)
		main._hud.pulse(true, "Hit! Captain HP %d" % maxi(roundi(float(g.data.get("player_hp", 100.0)) - final_dmg), 0))
	var hp := maxf(float(g.data.get("player_hp", 100.0)) - final_dmg, 0.0)
	g.data["player_hp"] = hp
	if hp <= 0.0:
		main._player.play_oneshot("Knockdown", 1.0, 0.9)
		g.data["player_hp"] = 80.0
		if main._adventure.ashore:
			clear_garrison()
			main._adventure.board()
		main._ui.say("Knocked down in combat — crew hauled you back aboard ship!")

# ---------------- ISLAND CORSAIR GARRISON (ASHORE ENCOUNTERS) ----------------

func spawn_island_garrison(island: Dictionary) -> void:
	clear_garrison()
	if island.is_empty() or String(island.get("kind", "")) == "port":
		return
	if main._kingdom and bool(main._kingdom.is_claimed(island.key)):
		return
	var ikey := Game.key_text(island.key)
	if cleared_islands.has(ikey):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(island.key) + 99
	var centre: Vector3 = main._islands.spot(island, 1.4, maxf(4.5, float(island.radius) * 0.15))
	# Keep raiders a fair tactical distance from the player's rowboat beach landing!
	var land_pos: Vector3 = main._adventure.landing
	if centre.distance_to(land_pos) < 22.0:
		var push: Vector3 = Vector3(island.pos) - land_pos
		push.y = 0.0
		if push.length() > 0.5:
			centre = land_pos + push.normalized() * 28.0
			centre.y = main._islands.height(island, centre.x - island.pos.x, centre.z - island.pos.z)
	if centre.y < 0.6:
		return

	# Auto-draw Cutlass on hostile wild islands if unarmed so new players see their blade ready!
	if weapon == WEAPON_NONE:
		equip(WEAPON_CUTLASS, true)

	var specs := [
		{"name": "Corsair Captain", "cap": true, "gun": false, "hp": 135.0, "off": Vector2(0.0, 0.0)},
		{"name": "Corsair Bladesman", "cap": false, "gun": false, "hp": 75.0, "off": Vector2(4.2, -2.5)},
		{"name": "Corsair Musketeer", "cap": false, "gun": true, "hp": 65.0, "off": Vector2(-4.5, 2.8)},
	]
	for sp in specs:
		var off: Vector2 = sp.off.rotated(rng.randf() * TAU)
		var wx := centre.x + off.x
		var wz := centre.z + off.y
		var wy: float = main._islands.height(island, wx - island.pos.x, wz - island.pos.z)
		if wy < 0.4:
			wx = centre.x
			wz = centre.z
			wy = centre.y
		_create_raider(Vector3(wx, wy, wz), String(sp.name), bool(sp.cap), bool(sp.gun), float(sp.hp))

func _create_raider(pos: Vector3, rname: String, is_cap: bool, has_gun: bool, max_hp: float) -> Dictionary:
	var holder := Node3D.new()
	holder.position = pos
	if is_cap:
		holder.scale = Vector3.ONE * 1.08
	add_child(holder)

	var rig: Node3D = PirateBody.make("raider_captain" if is_cap else ("gunner" if has_gun else "raider"))
	holder.add_child(rig)
	var lantern := rig.find_child("HandLantern", true, false) as Node3D
	if lantern:
		lantern.visible = false

	var arm_r := rig.find_child("ArmR", true, false) as Node3D
	if arm_r:
		var wprop := _build_rifle_mesh(0.92) if has_gun else _build_cutlass_mesh(0.96)
		wprop.position = Vector3(0.05, -0.50, -0.20)
		wprop.rotation_degrees = Vector3(-70.0, 0.0, 0.0)
		arm_r.add_child(wprop)

	var entry := {
		"name": rname,
		"node": holder,
		"rig": rig,
		"leg_l": rig.find_child("LegL", true, false) as Node3D,
		"leg_r": rig.find_child("LegR", true, false) as Node3D,
		"arm_r": arm_r,
		"is_captain": is_cap,
		"has_gun": has_gun,
		"hp": max_hp,
		"max_hp": max_hp,
		"home": pos,
		"cooldown": 1.4,
		"walk_t": 0.0,
		"stagger": 0.0,
		"alert": false,
		"dead_t": 0.0,
	}
	raiders.append(entry)
	return entry

func clear_garrison() -> void:
	for r in raiders:
		var nd := r.node as Node3D
		if is_instance_valid(nd):
			nd.queue_free()
	raiders.clear()

func update(delta: float) -> void:
	_sway_t += delta
	_slash_timer = maxf(_slash_timer - delta, 0.0)
	_slash_anim = move_toward(_slash_anim, 0.0, delta * 3.4)
	_rifle_reload = maxf(_rifle_reload - delta, 0.0)
	_rifle_kick = move_toward(_rifle_kick, 0.0, delta * 4.5)

	_update_weapon_visuals(delta)
	if delta > 0.0:
		_step_raiders(delta)
		_step_fx(delta)

func _update_weapon_visuals(delta: float) -> void:
	var at_station: bool = (not main._adventure.ashore) and (main._station in ["helm", "cannon"])
	var show_fp: bool = main._camera.first_person and not main._camera.spyglass and not at_station and not main._ui.is_open()
	var show_tp: bool = (not main._camera.first_person) and not at_station

	if _vm_cutlass:
		_vm_cutlass.visible = show_fp and weapon == WEAPON_CUTLASS
	if _vm_rifle:
		_vm_rifle.visible = show_fp and weapon == WEAPON_RIFLE
	if _tp_cutlass:
		_tp_cutlass.visible = show_tp and weapon == WEAPON_CUTLASS
	if _tp_rifle:
		_tp_rifle.visible = show_tp and weapon == WEAPON_RIFLE

	var bob: float = sin(_sway_t * 2.4) * 0.008 + float(main._player.head_bob()) * 0.35
	if _vm_cutlass and _vm_cutlass.visible:
		var base_pos := Vector3(0.28, -0.27 + bob, -0.44)
		var base_rot := Vector3(12.0, -14.0, 8.0)
		if blocking:
			base_pos = Vector3(0.04, -0.15 + bob * 0.4, -0.38)
			base_rot = Vector3(8.0, 34.0, 66.0)
		elif _slash_anim > 0.01:
			var s := sin(_slash_anim * PI)
			base_pos += Vector3(-0.26 * s * _combo_side, -0.05 * s, -0.12 * s)
			base_rot += Vector3(-52.0 * s, 48.0 * s * _combo_side, 54.0 * s * _combo_side)
		var k := 1.0 - exp(-18.0 * maxf(delta, 0.016))
		_vm_cutlass.position = _vm_cutlass.position.lerp(base_pos, k)
		_vm_cutlass.rotation_degrees = _vm_cutlass.rotation_degrees.lerp(base_rot, k)

	if _vm_rifle and _vm_rifle.visible:
		var ads_pos := Vector3(0.0, -0.042 + bob * 0.15, -0.24)
		var hip_pos := Vector3(0.24, -0.22 + bob, -0.38)
		var target_pos := ads_pos if is_ads() else hip_pos
		var target_rot := Vector3(0.0, 0.0, 0.0) if is_ads() else Vector3(4.0, -6.0, 2.0)
		if _rifle_kick > 0.01:
			target_pos += Vector3(0.0, 0.03 * _rifle_kick, 0.11 * _rifle_kick)
			target_rot += Vector3(18.0 * _rifle_kick, 0.0, 0.0)
		elif _rifle_reload > 0.15:
			var rel_wave := sin(clampf(_rifle_reload / RIFLE_RELOAD_TIME, 0.0, 1.0) * PI)
			target_pos += Vector3(-0.04 * rel_wave, -0.14 * rel_wave, 0.04 * rel_wave)
			target_rot += Vector3(-28.0 * rel_wave, 18.0 * rel_wave, -14.0 * rel_wave)
		var k := 1.0 - exp(-16.0 * maxf(delta, 0.016))
		_vm_rifle.position = _vm_rifle.position.lerp(target_pos, k)
		_vm_rifle.rotation_degrees = _vm_rifle.rotation_degrees.lerp(target_rot, k)

	# 3rd-person arm pose when armed (legacy procedural rig only; GLB uses full skeletal AnimationPlayer)
	if show_tp and weapon != WEAPON_NONE and main._player._arm_r and not main._player.has_skeletal_rig():
		var pose := -1.15 if (weapon == WEAPON_RIFLE and aiming) else (-1.35 if blocking else -0.68)
		if _slash_anim > 0.05:
			pose = -1.55 + (1.0 - _slash_anim) * 1.3
		main._player._arm_r.rotation.x = lerpf(main._player._arm_r.rotation.x, pose, 1.0 - exp(-14.0 * maxf(delta, 0.016)))

func _step_raiders(delta: float) -> void:
	if raiders.is_empty():
		return
	if not main._adventure.ashore:
		return
	var p_pos: Vector3 = main._player.global_position
	var i := raiders.size() - 1
	while i >= 0:
		var r: Dictionary = raiders[i]
		if not is_instance_valid(r.node):
			raiders.remove_at(i)
			i -= 1
			continue
		var nd := r.node as Node3D
		if float(r.hp) <= 0.0:
			var dt := float(r.dead_t) + delta
			r["dead_t"] = dt
			nd.rotation.x = lerpf(nd.rotation.x, -PI * 0.48, 1.0 - exp(-10.0 * delta))
			nd.position.y -= delta * 0.12
			if dt > 2.6:
				nd.queue_free()
				raiders.remove_at(i)
			i -= 1
			continue

		r["cooldown"] = maxf(float(r.cooldown) - delta, 0.0)
		r["stagger"] = maxf(float(r.stagger) - delta, 0.0)
		var to_p := p_pos - nd.position
		var dist := Vector2(to_p.x, to_p.z).length()
		if dist < 34.0:
			r["alert"] = true

		var moving := false
		if bool(r.alert) and float(r.stagger) <= 0.01:
			var yaw := atan2(-to_p.x, -to_p.z)
			nd.rotation.y = lerp_angle(nd.rotation.y, yaw, 1.0 - exp(-10.0 * delta))
			var stop_d := 15.0 if bool(r.has_gun) else 1.85
			if dist > stop_d and dist < 68.0:
				var dir := Vector3(to_p.x, 0.0, to_p.z).normalized()
				var spd := 3.8 if bool(r.is_captain) else (2.9 if bool(r.has_gun) else 3.5)
				var cand := nd.position + dir * spd * delta
				# Keep raiders spread out naturally so they never stack inside one another
				for other in raiders:
					if other != r and float(other.hp) > 0.0 and is_instance_valid(other.node):
						var sep: Vector3 = cand - (other.node as Node3D).position
						sep.y = 0.0
						var sd := sep.length()
						if sd < 1.65 and sd > 0.001:
							cand += sep.normalized() * ((1.65 - sd) * 0.6)
				var gh: float = main._adventure.ground(cand.x, cand.z)
				if is_finite(gh) and gh > 0.15 and absf(gh - nd.position.y) < 1.3:
					nd.position = Vector3(cand.x, gh, cand.z)
					moving = true

			if float(r.cooldown) <= 0.0:
				if bool(r.has_gun) and dist < 38.0:
					r["cooldown"] = 3.4
					main._ambience.rifle_fire()
					var fwd := Vector3(to_p.x, 0.0, to_p.z).normalized()
					_spawn_gun_smoke(nd.position + Vector3(0, 1.38, 0) + fwd * 0.75, fwd)
					if _rng.randf() < clampf(0.68 - dist * 0.012, 0.22, 0.65):
						damage_player(16.0, false, r)
				elif not bool(r.has_gun) and dist <= 2.35:
					r["cooldown"] = 1.25
					main._ambience.sword_swing()
					damage_player(20.0 if bool(r.is_captain) else 14.0, true, r)

		var wt := (float(r.walk_t) + delta * 9.5) if moving else 0.0
		r["walk_t"] = wt
		var sw := sin(wt) * 0.55 if moving else 0.0
		if r.leg_l and r.leg_r:
			(r.leg_l as Node3D).rotation.x = sw
			(r.leg_r as Node3D).rotation.x = -sw
		if r.arm_r:
			var aim_pose := -1.15 if (bool(r.has_gun) and bool(r.alert)) else (-0.75 + sw * 0.5)
			(r.arm_r as Node3D).rotation.x = aim_pose
		i -= 1

func _step_fx(delta: float) -> void:
	var i := _fx.size() - 1
	while i >= 0:
		var f: Dictionary = _fx[i]
		var age := float(f.age) + delta
		if not is_instance_valid(f.node) or age >= float(f.max):
			if is_instance_valid(f.node):
				(f.node as Node3D).queue_free()
			_fx.remove_at(i)
		else:
			var nd := f.node as Node3D
			nd.position += Vector3(f.vel) * delta
			nd.scale += Vector3.ONE * (float(f.grow) * delta)
			f["age"] = age
		i -= 1

func _player_world_pos() -> Vector3:
	return main._player.global_position

func _aim_forward_flat() -> Vector3:
	var ray: Array = main._camera.aim_ray()
	var d: Vector3 = ray[1]
	var flat := Vector3(d.x, 0.0, d.z)
	if flat.length_squared() < 0.001:
		return -main._player.global_basis.z.normalized()
	return flat.normalized()
