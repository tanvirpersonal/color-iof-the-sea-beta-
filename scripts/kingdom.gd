extends Node3D
# Phase 3 — Island Kingdom Base Building, Territory Sovereignty, Modular Snap-Grid Fortifications,
# Live 3D Ghost Blueprint Placement, Coastal Defense Cannon Batteries, Friendly Kingdom Guards,
# Shared Crew Vault / Armory Crafting, and Streamed Island Persistence.

const FLAG_SHADER := preload("res://shaders/summit_flag.gdshader")
const PirateBody := preload("res://scripts/pirate_body.gd")
const SNAP_GRID := 2.0

const MODEL_PATHS := {
	"palisade_wall": "res://models/buildings/palisade_wall.glb",
	"fort_gate": "res://models/buildings/fort_gate.glb",
	"bastion_tower": "res://models/buildings/bastion_tower.glb",
	"shore_cannon": "res://models/buildings/shore_cannon.glb",
	"crew_house": "res://models/buildings/crew_house.glb",
	"captains_keep": "res://models/buildings/captains_keep.glb",
	"harbor_dock": "res://models/buildings/harbor_dock.glb",
	"cargo_vault": "res://models/buildings/cargo_vault.glb",
	"sovereign_banner": "res://models/buildings/sovereign_banner.glb",
}

const CATALOG := {
	"palisade_wall": {
		"name": "Timber Palisade Wall",
		"desc": "6m sharpened oak fortification wall with firing step (snaps end-to-end)",
		"cost": {"wood": 8, "stone": 0, "iron": 0, "gold": 0},
		"radius": 2.4, "shore": false, "hp": 180.0,
	},
	"fort_gate": {
		"name": "Fortified Gatehouse",
		"desc": "Twin timber-and-stone bastion gate with auto-opening iron-banded doors",
		"cost": {"wood": 14, "stone": 8, "iron": 2, "gold": 0},
		"radius": 3.0, "shore": false, "hp": 260.0,
	},
	"bastion_tower": {
		"name": "Stone Watchtower",
		"desc": "Tall crenellated stone tower with lookout crown & night beacon",
		"cost": {"wood": 12, "stone": 18, "iron": 2, "gold": 0},
		"radius": 2.8, "shore": false, "hp": 340.0,
	},
	"shore_cannon": {
		"name": "Coastal Cannon Battery",
		"desc": "24-pounder fort battery — auto-fires at enemy ships within 240m!",
		"cost": {"wood": 10, "stone": 12, "iron": 10, "gold": 0},
		"radius": 2.6, "shore": false, "hp": 240.0,
	},
	"crew_house": {
		"name": "Crew Quarters & Tavern",
		"desc": "Caribbean stone-and-timber crew dwelling with warm lantern porch",
		"cost": {"wood": 16, "stone": 10, "iron": 0, "gold": 0},
		"radius": 3.4, "shore": false, "hp": 250.0,
	},
	"captains_keep": {
		"name": "Captain's Royal Keep",
		"desc": "Two-story stronghold citadel with twin turrets, throne & kingdom tax chest",
		"cost": {"wood": 28, "stone": 32, "iron": 12, "gold": 100},
		"radius": 5.2, "shore": false, "hp": 600.0,
	},
	"harbor_dock": {
		"name": "Kingdom Harbor Dock",
		"desc": "Shoreline ship pier — repairs & refits your vessel right at your kingdom!",
		"cost": {"wood": 22, "stone": 8, "iron": 2, "gold": 0},
		"radius": 3.2, "shore": true, "hp": 300.0,
	},
	"cargo_vault": {
		"name": "Shared Vault & Forge",
		"desc": "Armory vault & anvil to store crew resources and forge planks & shot",
		"cost": {"wood": 12, "stone": 10, "iron": 8, "gold": 0},
		"radius": 2.2, "shore": false, "hp": 280.0,
	},
	"barracks": {"name": "Barracks", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 4.0, "shore": false, "hp": 200.0},
	"storage": {"name": "Storage", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 3.0, "shore": false, "hp": 200.0},
	"farm": {"name": "Farm", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 3.4, "shore": false, "hp": 200.0},
	"market": {"name": "Market", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 2.8, "shore": false, "hp": 200.0},
	"windmill": {"name": "Windmill", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 2.6, "shore": false, "hp": 200.0},
	"stone_wall": {"name": "Stone Wall", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 2.4, "shore": false, "hp": 200.0},
	"decor": {"name": "Campfire", "desc": "", "cost": {"wood": 0, "stone": 0, "iron": 0, "gold": 0}, "radius": 1.4, "shore": false, "hp": 200.0},
}

const ORDER := [
	"palisade_wall", "fort_gate", "bastion_tower", "shore_cannon",
	"crew_house", "captains_keep", "harbor_dock", "cargo_vault",
]

var main: Node
var build_mode := false
var selected_type := "palisade_wall"
var build_rot_steps := 0  # multiples of 45 degrees (PI / 4)
var preview_valid := false
var preview_world := Vector3.ZERO
var preview_reason := ""

var _ghost_holder: Node3D
var _ghost_valid_mat := StandardMaterial3D.new()
var _ghost_bad_mat := StandardMaterial3D.new()

# Runtime registry of spawned 3D kingdom roots per streamed island key_text
var _island_roots := {}       # key_text -> Node3D (child of streamed island)
var _active_gates: Array[Dictionary] = []
var _active_batteries: Array[Dictionary] = []
var _guards: Array[Dictionary] = []
var _tax_timer := 0.0
var _next_gather := 0
# Build mode is seen from a free camera that the player drags over the island
var view_focus := Vector3.ZERO
var view_yaw := 0.0
var view_dist := 34.0
var view_tilt := 52.0  # degrees above the horizon: 25 (side on) to 88 (straight down)

# Shared lightweight PBR materials
var _mat_stone := StandardMaterial3D.new()
var _mat_stone_dark := StandardMaterial3D.new()
var _mat_wood := StandardMaterial3D.new()
var _mat_wood_dark := StandardMaterial3D.new()
var _mat_roof := StandardMaterial3D.new()
var _mat_plaster := StandardMaterial3D.new()
var _mat_iron := StandardMaterial3D.new()
var _mat_gold := StandardMaterial3D.new()
var _mat_glow := StandardMaterial3D.new()
var _flag_mat := ShaderMaterial.new()
var _scene_cache := {}
var _sanitized_mats := {}

func setup(owner_node: Node) -> void:
	main = owner_node
	var rock_tex := load("res://assets/04_islands_environment/cliff_rock_albedo.png") as Texture2D
	_mat_stone.albedo_texture = rock_tex
	_mat_stone.albedo_color = Color(0.80, 0.77, 0.70)
	_mat_stone.uv1_triplanar = true
	_mat_stone.uv1_scale = Vector3(0.32, 0.32, 0.32)
	_mat_stone.roughness = 0.88

	_mat_stone_dark.albedo_texture = rock_tex
	_mat_stone_dark.albedo_color = Color(0.52, 0.50, 0.46)
	_mat_stone_dark.uv1_triplanar = true
	_mat_stone_dark.uv1_scale = Vector3(0.35, 0.35, 0.35)
	_mat_stone_dark.roughness = 0.90

	_mat_wood.albedo_color = Color(0.42, 0.27, 0.14)
	_mat_wood.roughness = 0.86
	_mat_wood_dark.albedo_color = Color(0.26, 0.16, 0.08)
	_mat_wood_dark.roughness = 0.90
	_mat_roof.albedo_color = Color(0.56, 0.22, 0.13)
	_mat_roof.roughness = 0.84
	_mat_plaster.albedo_color = Color(0.91, 0.87, 0.78)
	_mat_plaster.roughness = 0.90

	_mat_iron.albedo_color = Color(0.18, 0.19, 0.21)
	_mat_iron.metallic = 0.85
	_mat_iron.roughness = 0.40

	_mat_gold.albedo_color = Color(0.92, 0.74, 0.26)
	_mat_gold.metallic = 0.88
	_mat_gold.roughness = 0.26

	_mat_glow.albedo_color = Color(1.0, 0.82, 0.42)
	_mat_glow.emission_enabled = true
	_mat_glow.emission = Color(1.0, 0.68, 0.24)
	_mat_glow.emission_energy_multiplier = 2.0

	_flag_mat.shader = FLAG_SHADER

	_ghost_valid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_valid_mat.albedo_color = Color(0.22, 0.95, 0.52, 0.48)
	_ghost_valid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_valid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_ghost_bad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_bad_mat.albedo_color = Color(0.98, 0.24, 0.20, 0.48)
	_ghost_bad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_bad_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

# ---------------- RESOURCE & SOVEREIGNTY HELPERS ----------------

func res_dict() -> Dictionary:
	var g: Game = main._adventure.game
	if not (g.data.get("resources") is Dictionary):
		g.data["resources"] = {"wood": 60, "stone": 40, "iron": 20}
	return g.data["resources"]

func kingdoms_dict() -> Dictionary:
	var g: Game = main._adventure.game
	if not (g.data.get("kingdoms") is Dictionary):
		g.data["kingdoms"] = {}
	return g.data["kingdoms"]

func add_resources(wood := 0, stone := 0, iron := 0, announce := "") -> void:
	var r := res_dict()
	r["wood"] = int(r.get("wood", 0)) + wood
	r["stone"] = int(r.get("stone", 0)) + stone
	r["iron"] = int(r.get("iron", 0)) + iron
	if announce != "":
		var parts: Array[String] = []
		if wood > 0:
			parts.append("+%d Wood" % wood)
		if stone > 0:
			parts.append("+%d Stone" % stone)
		if iron > 0:
			parts.append("+%d Iron" % iron)
		if not parts.is_empty():
			main._ui.say("%s (%s)" % [announce, ", ".join(PackedStringArray(parts))])

func can_afford(cost: Dictionary) -> bool:
	if Game.CREATIVE:
		return true
	var r := res_dict()
	var g: Game = main._adventure.game
	return (int(r.get("wood", 0)) >= int(cost.get("wood", 0))
		and int(r.get("stone", 0)) >= int(cost.get("stone", 0))
		and int(r.get("iron", 0)) >= int(cost.get("iron", 0))
		and int(g.data.gold) >= int(cost.get("gold", 0)))

func spend_cost(cost: Dictionary) -> bool:
	if Game.CREATIVE:
		return true
	if not can_afford(cost):
		return false
	var r := res_dict()
	r["wood"] = int(r.get("wood", 0)) - int(cost.get("wood", 0))
	r["stone"] = int(r.get("stone", 0)) - int(cost.get("stone", 0))
	r["iron"] = int(r.get("iron", 0)) - int(cost.get("iron", 0))
	var g_cost := int(cost.get("gold", 0))
	if g_cost > 0:
		main._adventure.game.spend(g_cost)
	return true

func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	if int(cost.get("wood", 0)) > 0:
		parts.append("%d Wood" % int(cost.wood))
	if int(cost.get("stone", 0)) > 0:
		parts.append("%d Stone" % int(cost.stone))
	if int(cost.get("iron", 0)) > 0:
		parts.append("%d Iron" % int(cost.iron))
	if int(cost.get("gold", 0)) > 0:
		parts.append("%d Gold" % int(cost.gold))
	return "Free" if parts.is_empty() else ", ".join(PackedStringArray(parts))

func is_claimed(key: Vector2i) -> bool:
	return kingdoms_dict().has(Game.key_text(key))

func kingdom_for(key: Vector2i) -> Dictionary:
	return kingdoms_dict().get(Game.key_text(key), {})

func has_harbor_dock(key: Vector2i) -> bool:
	var kd := kingdom_for(key)
	for s in kd.get("structures", []):
		if String(s.get("type", "")) == "harbor_dock":
			return true
	return false

# Claims the current wild island as the player's Sovereign Pirate Kingdom!
func claim_current_island() -> bool:
	if not main._adventure.ashore or main._adventure.island.is_empty():
		return false
	var isl: Dictionary = main._adventure.island
	if String(isl.get("kind", "")) == "port":
		main._ui.say("Port Haven is a neutral Free Harbour — sail to any wild island to found your Kingdom!")
		return false
	var ikey: Vector2i = isl.key
	var kstr := Game.key_text(ikey)
	if kingdoms_dict().has(kstr):
		main._ui.say("%s is already part of your Pirate Kingdom!" % String(isl.name))
		return false

	# Must defeat any living Corsair Captain guarding the island before claiming sovereignty!
	for r in main._combat_ground.raiders:
		if not Game.CREATIVE and float(r.hp) > 0.0 and bool(r.is_captain):
			main._ui.say("Defeat the Island's Corsair Captain first to claim %s!" % String(isl.name))
			return false

	var first_free := kingdoms_dict().is_empty()
	var claim_cost := {"wood": 0, "stone": 0, "iron": 0, "gold": 0} if first_free else {"wood": 15, "stone": 10, "iron": 0, "gold": 50}
	if not spend_cost(claim_cost):
		main._ui.say("Need %s to plant a Sovereign Banner!" % cost_text(claim_cost))
		return false

	var p_world: Vector3 = main._player.global_position
	var fwd: Vector3 = -(main._camera._camera as Camera3D).global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	var b_world: Vector3 = p_world + fwd.normalized() * 3.2
	var lx: float = b_world.x - float(isl.pos.x)
	var lz: float = b_world.z - float(isl.pos.z)
	var ly: float = main._islands.height(isl, lx, lz)
	if ly < 0.8:
		lx = p_world.x - float(isl.pos.x)
		lz = p_world.z - float(isl.pos.z)
		ly = main._islands.height(isl, lx, lz)

	var kname := "%s Kingdom" % String(isl.name)
	kingdoms_dict()[kstr] = {
		"name": kname,
		"owner": "player",
		"banner_pos": [lx, ly, lz],
		"structures": [],
		"vault": {"gold": 0, "wood": 0, "stone": 0, "iron": 0},
	}
	var g: Game = main._adventure.game
	g.data.found[kstr] = isl.name
	g.data.stats["islands_claimed"] = int(g.data.stats.get("islands_claimed", 0)) + 1
	main._combat_ground.clear_garrison()
	_rebuild_island_kingdom_3d(ikey)
	spawn_friendly_guards(isl)
	main._ambience.fanfare()
	main._ui.say("Sovereign Banner planted! %s is now yours — press B to build your stronghold!" % kname)
	main._adventure.save()
	return true

# ---------------- STREAMED ISLAND 3D POPULATION (VISIBLE FROM SEA & ASHORE!) ----------------

func on_island_spawned(island_node: Node3D, data: Dictionary) -> void:
	if island_node == null or data.is_empty() or not data.has("key"):
		return
	var ikey: Vector2i = data.key
	var kstr := Game.key_text(ikey)
	if not kingdoms_dict().has(kstr):
		return
	_populate_kingdom_on_node(island_node, data, kingdoms_dict()[kstr])

func _rebuild_island_kingdom_3d(ikey: Vector2i) -> void:
	var cell_node = main._islands._cells.get(ikey, null)
	if cell_node == null or not is_instance_valid(cell_node):
		return
	var data: Dictionary = cell_node.get_meta("info")
	var kstr := Game.key_text(ikey)
	# Remove previous kingdom root & solids from this island before rebuilding cleanly
	if _island_roots.has(kstr) and is_instance_valid(_island_roots[kstr]):
		(_island_roots[kstr] as Node3D).free()
	_island_roots.erase(kstr)
	_purge_dead_refs()
	if kingdoms_dict().has(kstr):
		_populate_kingdom_on_node(cell_node, data, kingdoms_dict()[kstr])

func _purge_dead_refs() -> void:
	for i in range(_active_gates.size() - 1, -1, -1):
		if not is_instance_valid(_active_gates[i].door_l):
			_active_gates.remove_at(i)
	for i in range(_active_batteries.size() - 1, -1, -1):
		if not is_instance_valid(_active_batteries[i].barrel):
			_active_batteries.remove_at(i)

func _populate_kingdom_on_node(island_node: Node3D, data: Dictionary, kd: Dictionary) -> void:
	var kstr := Game.key_text(data.key)
	var kroot := Node3D.new()
	kroot.name = "PirateKingdomRoot"
	island_node.add_child(kroot)
	_island_roots[kstr] = kroot

	# 1. Sovereign Kingdom Banner Pedestal & Waving Crimson-Gold Standard
	var bp: Array = kd.get("banner_pos", [0.0, 2.5, 0.0])
	if bp.size() >= 3:
		var bnode := _build_sovereign_banner()
		bnode.position = Vector3(float(bp[0]), main._islands.height(data, float(bp[0]), float(bp[2])), float(bp[2]))
		kroot.add_child(bnode)

	# 2. All constructed modular stronghold structures
	var structs: Array = kd.get("structures", [])
	for s in structs:
		var stype := String(s.get("type", "palisade_wall"))
		if not CATALOG.has(stype):
			continue
		var pos_a: Array = s.get("pos", [0.0, 2.0, 0.0])
		var lpos := Vector3(float(pos_a[0]), float(pos_a[1]), float(pos_a[2]))
		var srot := float(s.get("rot", 0.0))
		if not bool(CATALOG[stype].shore):
			lpos.y = main._islands.height(data, lpos.x, lpos.z)  # sit on the drawn ground
		var snode := _build_structure_mesh(stype, false, kstr, island_node.position + lpos, srot)
		snode.position = lpos
		snode.rotation.y = srot
		snode.scale.x = float(s.get("sx", 1.0))  # drawn walls are stretched to fit
		kroot.add_child(snode)
	if main._builder:
		main._builder.clear_plants(island_node, structs)

# ---------------- LIVE 3D ARCHITECT BUILD MODE & GHOST PREVIEW ----------------

# The creative builder replaces the old cost-based mode
func enter_build_mode(_type_id := "") -> void:
	main._builder.open()

func exit_build_mode() -> void:
	main._builder.close()

func _ground(x: float, z: float) -> float:
	var isl: Dictionary = main._adventure.island
	return maxf(main._islands.height(isl, x - float(isl.pos.x), z - float(isl.pos.z)), 0.0)

func move_view(to: Vector3) -> void:
	var isl: Dictionary = main._adventure.island
	var rel := Vector2(to.x - isl.pos.x, to.z - isl.pos.z).limit_length(float(isl.radius) * 1.15)
	view_focus = Vector3(isl.pos.x + rel.x, 0.0, isl.pos.z + rel.y)
	view_focus.y = _ground(view_focus.x, view_focus.z)

# Drag the land under the finger
func pan(drag: Vector2) -> void:
	var step := view_dist / 620.0
	move_view(view_focus - Vector3(drag.x, 0.0, drag.y).rotated(Vector3.UP, view_yaw) * step)

func zoom_view(factor: float) -> void:
	# Far enough out to take in the whole island
	var most := maxf(125.0, float(main._adventure.island.get("radius", 100.0)) * 2.4)
	view_dist = clampf(view_dist * factor, 18.0, most)

func turn_view(radians: float) -> void:
	view_yaw = fposmod(view_yaw + radians, TAU)

func tilt_view(degrees: float) -> void:
	view_tilt = clampf(view_tilt + degrees, 25.0, 88.0)

# Jump to the spot of ground under a tap
func tap_view(screen: Vector2) -> void:
	var cam: Camera3D = main._camera._camera
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	for i in range(1, 1500):
		var p := from + dir * (i * 0.6)
		if p.y <= _ground(p.x, p.z):
			move_view(p)
			return

func apply_view() -> void:
	var cam: Camera3D = main._camera._camera
	var tilt := deg_to_rad(view_tilt)
	var back := Vector3(0.0, sin(tilt), cos(tilt)).rotated(Vector3.UP, view_yaw)
	var eye := view_focus + back * view_dist
	eye.y = maxf(eye.y, _ground(eye.x, eye.z) + 12.0)  # never inside a hill
	cam.global_position = eye
	cam.look_at(view_focus, Vector3.UP)

var _icons := {}

# A small picture of each structure for the build cards, rendered once from the real model
func icon(type_id: String) -> Texture2D:
	if _icons.has(type_id):
		return _icons[type_id].get_texture()
	var view := SubViewport.new()
	view.size = Vector2i(160, 160)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var model := _build_structure_mesh(type_id, true, "", Vector3.ZERO, 0.0)
	view.add_child(model)
	var box := AABB()
	var has_box := false
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var xf := part.transform
		var p := part.get_parent()
		while p != null and p != model:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var local: AABB = xf * part.get_aabb()
		if not has_box:
			box = local
			has_box = true
		else:
			box = box.merge(local)
	if not has_box or box.size == Vector3.ZERO:
		box = AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.0, 2.0))
	var floor_cut := maxf(box.position.y, -0.4)  # leave the buried foundation out
	box.size.y = maxf(box.size.y - (floor_cut - box.position.y), 0.1)
	box.position.y = floor_cut
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.3
	view.add_child(sun)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.70, 0.78)
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(maxf(maxf(box.size.x, box.size.z), box.size.y) * 1.15, 0.5)
	view.add_child(cam)
	var centre := box.get_center()
	cam.look_at_from_position(centre + Vector3(1.0, 0.85, 1.35).normalized() * 60.0, centre)
	_icons[type_id] = view
	return view.get_texture()

# No captain, guards or raiders in the way while building
func show_people(on: bool) -> void:
	main._player.visible = on
	for g in _guards:
		if is_instance_valid(g.node):
			(g.node as Node3D).visible = on
	for r in main._combat_ground.raiders:
		if is_instance_valid(r.node):
			(r.node as Node3D).visible = on

func select_structure(type_id: String) -> void:
	if CATALOG.has(type_id) and type_id != selected_type:
		selected_type = type_id
		if build_mode:
			_rebuild_ghost()
		main._ambience.spyglass_click(true)

# Chop and quarry where you stand; a short wait between swings
func gather() -> bool:
	if not main._adventure.ashore or main._adventure.island.is_empty():
		return false
	var now := Time.get_ticks_msec()
	if now < _next_gather:
		return false
	_next_gather = now + 1500
	add_resources(5, 3, 1, "Gathered")
	main._ambience.wood_impact()
	main._camera.add_shake(0.1)
	main._adventure.save()
	return true

func cycle_selected_structure(dir := 1) -> void:
	var idx := ORDER.find(selected_type)
	idx = posmod(idx + dir, ORDER.size())
	selected_type = ORDER[idx]
	if build_mode:
		_rebuild_ghost()
		var spec: Dictionary = CATALOG[selected_type]
		main._ui.say("Blueprint: %s (%s)" % [String(spec.name), cost_text(spec.cost)])

func rotate_blueprint() -> void:
	build_rot_steps = (build_rot_steps + 1) % 8
	main._ambience.spyglass_click(true)

func _rebuild_ghost() -> void:
	if is_instance_valid(_ghost_holder):
		_ghost_holder.free()
	_ghost_holder = _build_structure_mesh(selected_type, true, "", Vector3.ZERO, 0.0)
	add_child(_ghost_holder)
	_apply_ghost_mat(_ghost_holder, _ghost_valid_mat)

func _apply_ghost_mat(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_apply_ghost_mat(c, mat)

func place_current_blueprint() -> bool:
	if not build_mode or not main._adventure.ashore or main._adventure.island.is_empty():
		return false
	_update_ghost_pose()
	if not preview_valid:
		main._ambience.spyglass_click(false)
		main._ui.say("Cannot build here: " + preview_reason)
		return false
	var spec: Dictionary = CATALOG[selected_type]
	if not spend_cost(spec.cost):
		main._ambience.spyglass_click(false)
		main._ui.say("Need %s to build %s!" % [cost_text(spec.cost), String(spec.name)])
		return false

	var isl: Dictionary = main._adventure.island
	var kstr := Game.key_text(isl.key)
	var kd: Dictionary = kingdoms_dict()[kstr]
	var lpos: Vector3 = preview_world - Vector3(isl.pos)
	var yaw := _current_blueprint_yaw(isl, lpos)
	var structs: Array = kd.get("structures", [])
	structs.append({
		"type": selected_type,
		"pos": [snappedf(lpos.x, 0.05), snappedf(lpos.y, 0.05), snappedf(lpos.z, 0.05)],
		"rot": snappedf(yaw, 0.01),
		"hp": float(spec.hp),
	})
	kd["structures"] = structs
	var g: Game = main._adventure.game
	g.data.stats["structures_built"] = int(g.data.stats.get("structures_built", 0)) + 1
	_rebuild_island_kingdom_3d(isl.key)
	main._ambience.repair_hammer()
	main._camera.add_shake(0.16)
	main._ui.say("Built %s! (%d structures in %s)" % [String(spec.name), structs.size(), String(kd.name)])
	main._adventure.save()
	return true

func demolish_nearest_structure() -> bool:
	if not main._adventure.ashore or main._adventure.island.is_empty():
		return false
	var isl: Dictionary = main._adventure.island
	var kstr := Game.key_text(isl.key)
	if not kingdoms_dict().has(kstr):
		return false
	var kd: Dictionary = kingdoms_dict()[kstr]
	var structs: Array = kd.get("structures", [])
	if structs.is_empty():
		main._ui.say("No structures built on this island yet.")
		return false
	var p_local: Vector3 = (view_focus if build_mode else main._player.global_position) - Vector3(isl.pos)
	var best_i := -1
	var best_d := 14.0
	for i in structs.size():
		var pa: Array = structs[i].get("pos", [0, 0, 0])
		var sp := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		var d := sp.distance_to(p_local)
		if d < best_d:
			best_d = d
			best_i = i
	if best_i < 0:
		main._ui.say("Move the marker closer to a structure to dismantle it.")
		return false
	var removed: Dictionary = structs[best_i]
	var rtype := String(removed.get("type", "palisade_wall"))
	structs.remove_at(best_i)
	var spec: Dictionary = CATALOG.get(rtype, {})
	var cost: Dictionary = spec.get("cost", {})
	add_resources(int(int(cost.get("wood", 0)) * 0.75), int(int(cost.get("stone", 0)) * 0.75), int(int(cost.get("iron", 0)) * 0.75))
	_rebuild_island_kingdom_3d(isl.key)
	main._ambience.wood_impact()
	main._ui.say("Dismantled %s (75%% materials refunded)." % String(spec.get("name", rtype)))
	main._adventure.save()
	return true

func _current_blueprint_yaw(isl: Dictionary, lpos: Vector3) -> float:
	if bool(CATALOG[selected_type].shore):
		# Harbor dock automatically points outward from the island center into deep water!
		var sea_dir := Vector2(lpos.x, lpos.z)
		if sea_dir.length_squared() > 0.25:
			return atan2(sea_dir.x, sea_dir.y)
	return float(build_rot_steps) * (PI * 0.25)

func _update_ghost_pose() -> void:
	if not build_mode or not is_instance_valid(_ghost_holder) or main._adventure.island.is_empty():
		return
	var isl: Dictionary = main._adventure.island
	var spec: Dictionary = CATALOG[selected_type]
	var target := view_focus
	# Snap cleanly to 2.0m modular fortress grid!
	target.x = snappedf(target.x, SNAP_GRID)
	target.z = snappedf(target.z, SNAP_GRID)
	var lx := target.x - float(isl.pos.x)
	var lz := target.z - float(isl.pos.z)
	var ly: float = main._islands.height(isl, lx, lz)
	var sl: float = main._islands._slope(isl, lx, lz)

	preview_valid = true
	preview_reason = ""
	if bool(spec.shore):
		# Harbor Dock belongs along the shoreline (-0.6m .. 2.4m)
		if ly < -0.7 or ly > 2.6:
			preview_valid = false
			preview_reason = "Harbor Dock must be placed on the shoreline!"
		ly = 0.0
	else:
		if ly < 1.05:
			preview_valid = false
			preview_reason = "Too close to water — build on dry ground!"
		elif sl > 0.92:
			preview_valid = false
			preview_reason = "Slope too steep!"

	# Prevent overlapping existing structures too tightly
	var kd := kingdom_for(isl.key)
	if preview_valid:
		for s in kd.get("structures", []):
			var pa: Array = s.get("pos", [0, 0, 0])
			var other_t := String(s.get("type", "palisade_wall"))
			var min_sep := 1.6 if (selected_type == "palisade_wall" and other_t == "palisade_wall") else (float(spec.radius) + float(CATALOG.get(other_t, {"radius": 2.0}).radius)) * 0.58
			if Vector2(lx - float(pa[0]), lz - float(pa[2])).length() < min_sep:
				preview_valid = false
				preview_reason = "Overlaps existing structure!"
				break

	preview_world = Vector3(float(isl.pos.x) + lx, ly, float(isl.pos.z) + lz)
	_ghost_holder.global_position = preview_world
	_ghost_holder.rotation.y = _current_blueprint_yaw(isl, Vector3(lx, ly, lz))
	_apply_ghost_mat(_ghost_holder, _ghost_valid_mat if (preview_valid and can_afford(spec.cost)) else _ghost_bad_mat)
	if preview_valid and not can_afford(spec.cost):
		preview_reason = "Insufficient materials (%s)" % cost_text(spec.cost)

# ---------------- MENUS, SHARED CREW VAULT, FORGE & TAX TREASURY ----------------

func open_kingdom_menu() -> void:
	var r := res_dict()
	var g: Game = main._adventure.game
	var sub := "Resources: %d Wood  ·  %d Stone  ·  %d Iron  ·  %d Gold" % [
		int(r.get("wood", 0)), int(r.get("stone", 0)), int(r.get("iron", 0)), int(g.data.gold)]

	if not main._adventure.ashore or main._adventure.island.is_empty():
		var k_opts := [["Sail ashore onto any wild island to claim & build a Pirate Kingdom!", null, false]]
		for kstr in kingdoms_dict().keys():
			var kd: Dictionary = kingdoms_dict()[kstr]
			var ikey := Game.text_key(kstr)
			var info: Dictionary = main._islands.info(ikey)
			var scnt := (kd.get("structures", []) as Array).size()
			if not info.is_empty():
				k_opts.append(["★ %s (%d structures) — Set Sail Pin" % [String(kd.name), scnt], func():
					main._adventure.set_waypoint(Vector2(info.pos.x, info.pos.z))
					main._ui.close(), true])
		k_opts.append(["Back to Pause Menu", main._adventure.open_pause, true])
		main._ui.menu("Pirate Kingdoms (%d Claimed)" % kingdoms_dict().size(), k_opts, sub)
		return

	var isl: Dictionary = main._adventure.island
	if String(isl.get("kind", "")) == "port":
		main._ui.menu("Port Haven — Free Pirate Capital", [
			["Buy Kingdom Supply Shipment (+30 Wood, +20 Stone, +10 Iron) — 75 gold", func():
				if g.spend(75):
					add_resources(30, 20, 10)
					main._ambience.coin()
					main._adventure.save()
				open_kingdom_menu(), int(g.data.gold) >= 75],
			["Back to Harbour Master", main._adventure.open_port, true],
		], sub)
		return

	if not is_claimed(isl.key):
		var first_free := kingdoms_dict().is_empty()
		var c_cost := {"wood": 0, "stone": 0, "iron": 0, "gold": 0} if first_free else {"wood": 15, "stone": 10, "iron": 0, "gold": 50}
		main._ui.menu("Unclaimed Territory — " + String(isl.name), [
			["Establish your crew's Kingdom here to build walls, towers, coastal cannons, houses & docks!", null, false],
			["⚑  Claim %s & Plant Sovereign Banner (%s)" % [String(isl.name), cost_text(c_cost)], func():
				if claim_current_island():
					main._ui.close()
					enter_build_mode(), can_afford(c_cost)],
		], sub)
		return

	var kd := kingdom_for(isl.key)
	var structs: Array = kd.get("structures", [])
	var options := [["— Choose Structure Blueprint to Place in 3D —", null, false]]
	for tid in ORDER:
		var sp: Dictionary = CATALOG[tid]
		var affordable := can_afford(sp.cost)
		options.append(["Build %s  (%s)" % [String(sp.name), cost_text(sp.cost)], func():
			main._ui.close()
			enter_build_mode(tid), affordable])
	options.append(["— Kingdom Management —", null, false])
	options.append(["Shared Crew Vault & Armory Forge", open_vault_menu, true])
	if not structs.is_empty():
		options.append(["Dismantle Nearest Structure (75% Refund)", func():
			main._ui.close()
			demolish_nearest_structure(), true])
	main._ui.menu("★ %s  (%d Structures)" % [String(kd.name), structs.size()], options, sub)

func open_vault_menu() -> void:
	if not main._adventure.ashore or main._adventure.island.is_empty() or not is_claimed(main._adventure.island.key):
		return
	var kd: Dictionary = kingdoms_dict()[Game.key_text(main._adventure.island.key)]
	if not (kd.get("vault") is Dictionary):
		kd["vault"] = {"gold": 0, "wood": 0, "stone": 0, "iron": 0}
	var v: Dictionary = kd["vault"]
	var r := res_dict()
	var g: Game = main._adventure.game
	var tax := int(v.get("gold", 0))
	var options := [
		["Kingdom Treasury Vault: %d Gold  ·  %d Wood  ·  %d Stone  ·  %d Iron" % [
			tax, int(v.get("wood", 0)), int(v.get("stone", 0)), int(v.get("iron", 0))], null, false],
		["Collect Kingdom Treasury Gold (+%d gold)" % tax, func():
			g.earn(tax)
			v["gold"] = 0
			main._ambience.coin()
			main._adventure.save()
			open_vault_menu(), tax > 0],
		["Deposit 100 Gold into Shared Kingdom Treasury", func():
			if g.spend(100):
				v["gold"] = int(v.get("gold", 0)) + 100
				main._ambience.coin()
				main._adventure.save()
			open_vault_menu(), int(g.data.gold) >= 100],
		["Deposit 20 Wood & 10 Stone into Shared Vault", func():
			if int(r.get("wood", 0)) >= 20 and int(r.get("stone", 0)) >= 10:
				r["wood"] = int(r["wood"]) - 20
				r["stone"] = int(r["stone"]) - 10
				v["wood"] = int(v.get("wood", 0)) + 20
				v["stone"] = int(v.get("stone", 0)) + 10
				main._ambience.spyglass_click(true)
				main._adventure.save()
			open_vault_menu(), int(r.get("wood", 0)) >= 20 and int(r.get("stone", 0)) >= 10],
		["Withdraw All Stored Materials (%d Wood, %d Stone, %d Iron)" % [
			int(v.get("wood", 0)), int(v.get("stone", 0)), int(v.get("iron", 0))], func():
			add_resources(int(v.get("wood", 0)), int(v.get("stone", 0)), int(v.get("iron", 0)))
			v["wood"] = 0
			v["stone"] = 0
			v["iron"] = 0
			main._ambience.coin()
			main._adventure.save()
			open_vault_menu(), (int(v.get("wood", 0)) + int(v.get("stone", 0)) + int(v.get("iron", 0))) > 0],
		["— Armory Forge & Shipwright Crafting —", null, false],
		["Forge +4 Hull Repair Oak Planks (Cost: 6 Wood)", func():
			if spend_cost({"wood": 6}):
				g.data["planks"] = mini(int(g.data.get("planks", 0)) + 4, 24)
				main._ambience.repair_hammer()
				main._adventure.save()
			open_vault_menu(), int(r.get("wood", 0)) >= 6],
		["Cast +12 Flintlock Rifle Lead Shot (Cost: 4 Iron)", func():
			if spend_cost({"iron": 4}):
				g.data["ammo_rifle"] = mini(int(g.data.get("ammo_rifle", 0)) + 12, 48)
				main._ambience.repair_hammer()
				main._adventure.save()
			open_vault_menu(), int(r.get("iron", 0)) >= 4],
		["Prepare +3 Bandages & Rum Rations (Cost: 4 Wood, 15 Gold)", func():
			if spend_cost({"wood": 4, "gold": 15}):
				g.data["bandages"] = mini(int(g.data.get("bandages", 0)) + 3, 10)
				g.data["player_hp"] = 100.0
				main._ambience.coin()
				main._adventure.save()
			open_vault_menu(), can_afford({"wood": 4, "gold": 15})],
		["Repair Anchored Ship at Kingdom Harbor (%d/%d HP — Free with Harbor Dock!)" % [
			roundi(float(g.data.hp)), roundi(g.max_hull())], func():
			g.data.hp = g.max_hull()
			main._ship.reset_damage_state()
			main._ambience.bell()
			main._ui.say("Kingdom shipwrights repaired your vessel to 100%!")
			main._adventure.save()
			open_vault_menu(), has_harbor_dock(main._adventure.island.key) and (float(g.data.hp) < g.max_hull() or main._ship.breaches > 0)],
		["Back to Kingdom Architect Menu", open_kingdom_menu, true],
	]
	main._ui.menu("Shared Crew Vault & Armory Forge", options,
		"Inventory: %d Wood · %d Stone · %d Iron · %d Planks · %d Shot" % [
			int(r.get("wood", 0)), int(r.get("stone", 0)), int(r.get("iron", 0)),
			int(g.data.get("planks", 0)), int(g.data.get("ammo_rifle", 0))])

# Context interaction prompt when standing near your Kingdom's Keep, Vault, Dock, or Banner ashore
func nearby_kingdom_action() -> Array:
	if build_mode or not main._adventure.ashore or main._adventure.island.is_empty():
		return []
	var isl: Dictionary = main._adventure.island
	if String(isl.get("kind", "")) == "port":
		return []
	if not is_claimed(isl.key):
		return []
	var kd := kingdom_for(isl.key)
	var p_local: Vector3 = main._player.global_position - Vector3(isl.pos)
	var bp: Array = kd.get("banner_pos", [])
	if bp.size() >= 3 and Vector3(float(bp[0]), float(bp[1]), float(bp[2])).distance_to(p_local) < 3.6:
		return ["E: manage %s (Build & Treasury)" % String(kd.name), open_kingdom_menu]
	for s in kd.get("structures", []):
		var st := String(s.get("type", ""))
		var pa: Array = s.get("pos", [0, 0, 0])
		var sp := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		if sp.distance_to(p_local) < 4.5:
			if st in ["captains_keep", "cargo_vault", "harbor_dock"]:
				return ["E: open Kingdom Vault, Forge & Ship Dock", open_vault_menu]
	return []

# Harvesting Wood/Stone ashore when swinging Cutlass at trees or rocks!
func try_harvest_resources(world_pos: Vector3, island: Dictionary) -> void:
	if island.is_empty():
		return
	for s in island.get("solids", []):
		var sv: Vector3 = s
		var d := Vector2(world_pos.x - sv.x, world_pos.z - sv.y).length()
		if d < float(sv.z) + 2.2:
			if float(sv.z) >= 0.80:
				add_resources(0, 3, 1, "Quarried boulder")
			else:
				add_resources(4, 0, 0, "Chopped tropical timber")
			return

# ---------------- FRIENDLY KINGDOM CREW GUARDS & LIVE SIMULATION ----------------

func spawn_friendly_guards(island: Dictionary) -> void:
	clear_guards()
	if island.is_empty() or not is_claimed(island.key):
		return
	var kd := kingdom_for(island.key)
	var bp: Array = kd.get("banner_pos", [0.0, 2.0, 0.0])
	if bp.size() < 3:
		bp = [0.0, 2.0, 0.0]
	var centre := Vector3(island.pos) + Vector3(float(bp[0]), float(bp[1]), float(bp[2]))
	for i in 2:
		var off := Vector3(2.6 if i == 0 else -2.6, 0.0, 1.8)
		var wx := centre.x + off.x
		var wz := centre.z + off.z
		var wy: float = main._islands.height(island, wx - float(island.pos.x), wz - float(island.pos.z))
		if wy < 0.4:
			continue
		var holder := Node3D.new()
		holder.position = Vector3(wx, wy, wz)
		add_child(holder)
		var rig: Node3D = PirateBody.make("guard")
		holder.add_child(rig)
		var lantern := rig.find_child("HandLantern", true, false) as Node3D
		if lantern:
			lantern.visible = false
		var arm_r := rig.find_child("ArmR", true, false) as Node3D
		if arm_r and main._combat_ground:
			var wprop: Node3D = main._combat_ground._build_rifle_mesh(0.9) if i == 1 else main._combat_ground._build_cutlass_mesh(0.95)
			wprop.position = Vector3(0.05, -0.50, -0.20)
			wprop.rotation_degrees = Vector3(-70, 0, 0)
			arm_r.add_child(wprop)
		_guards.append({"node": holder, "home": holder.position, "phase": float(i) * PI,
			"leg_l": rig.find_child("LegL", true, false) as Node3D, "leg_r": rig.find_child("LegR", true, false) as Node3D})

func clear_guards() -> void:
	for g in _guards:
		if is_instance_valid(g.node):
			(g.node as Node3D).queue_free()
	_guards.clear()

func update(delta: float, time: float) -> void:
	if not main._adventure.ashore and build_mode:
		exit_build_mode()
	if build_mode:
		_update_ghost_pose()

	if delta <= 0.0:
		return

	# Passive Kingdom Prosperity Tax (Crew Houses & Captain's Keeps generate gold into Kingdom Vaults!)
	_tax_timer += delta
	if _tax_timer >= 20.0:
		_tax_timer = 0.0
		for kstr in kingdoms_dict().keys():
			var kd: Dictionary = kingdoms_dict()[kstr]
			var income := 4
			for s in kd.get("structures", []):
				var st := String(s.get("type", ""))
				if st == "crew_house":
					income += 6
				elif st == "captains_keep":
					income += 18
				elif st == "harbor_dock":
					income += 8
			if not (kd.get("vault") is Dictionary):
				kd["vault"] = {"gold": 0, "wood": 0, "stone": 0, "iron": 0}
			kd["vault"]["gold"] = mini(int(kd["vault"].get("gold", 0)) + income, 5000)

	# Auto-swing Fortified Gatehouse double doors when the Captain walks through!
	var p_world: Vector3 = main._player.global_position
	for i in range(_active_gates.size() - 1, -1, -1):
		var gt: Dictionary = _active_gates[i]
		if not is_instance_valid(gt.door_l) or not is_instance_valid(gt.door_r):
			_active_gates.remove_at(i)
			continue
		var dl := gt.door_l as Node3D
		var dr := gt.door_r as Node3D
		var near := dl.global_position.distance_to(p_world) < 4.5
		var cur := move_toward(float(gt.open), 1.0 if near else 0.0, delta * 2.8)
		gt["open"] = cur
		dl.rotation.y = deg_to_rad(85.0 * cur)
		dr.rotation.y = deg_to_rad(-85.0 * cur)

	# Automated Coastal Defense Cannon Batteries blast hostile Corsair Raider Ships within 240m!
	if main._combat_naval and not main._combat_naval.enemies.is_empty():
		for i in range(_active_batteries.size() - 1, -1, -1):
			var bat: Dictionary = _active_batteries[i]
			if not is_instance_valid(bat.barrel):
				_active_batteries.remove_at(i)
				continue
			bat["reload"] = maxf(float(bat.reload) - delta, 0.0)
			var bnode := bat.barrel as Node3D
			var bpos := bnode.global_position
			var best_e := {}
			var best_d := 240.0
			for e in main._combat_naval.enemies:
				var es = e.ship
				if is_instance_valid(es) and not es.sinking:
					var d := bpos.distance_to((es as Node3D).position)
					if d < best_d:
						best_d = d
						best_e = e
			if not best_e.is_empty():
				var eship: Node3D = best_e.ship
				var to_e := eship.position - bpos
				var target_yaw := atan2(to_e.x, to_e.z)
				bnode.global_rotation.y = lerp_angle(bnode.global_rotation.y, target_yaw, 1.0 - exp(-5.0 * delta))
				if float(bat.reload) <= 0.0:
					bat["reload"] = 4.4
					var horiz := Vector2(to_e.x, to_e.z).length()
					var elev := clampf(horiz / (92.0 * 92.0) * 17.5 * 0.54, 0.03, 0.28)
					var dir_shot := Vector3(to_e.x, 0.0, to_e.z).normalized() * cos(elev) + Vector3(0.0, sin(elev), 0.0)
					main._combat_naval._spawn_shot(bpos + dir_shot * 1.6 + Vector3(0, 0.25, 0), dir_shot.normalized(), null, true)
					var cam_d: float = bpos.distance_to((main._camera._camera as Camera3D).global_position)
					main._ambience.cannon_fire(clampf(1.0 - cam_d / 320.0, 0.15, 0.95))

	# Friendly Kingdom Patrol Guards ashore
	if main._adventure.ashore and not main._adventure.island.is_empty():
		var isl: Dictionary = main._adventure.island
		for g in _guards:
			if not is_instance_valid(g.node):
				continue
			var nd := g.node as Node3D
			var home: Vector3 = g.home
			var ph := float(g.phase) + time * 0.55
			var target := home + Vector3(cos(ph) * 2.8, 0.0, sin(ph) * 2.8)
			var to_t := target - nd.position
			var flat := Vector2(to_t.x, to_t.z)
			if flat.length() > 0.2:
				nd.rotation.y = lerp_angle(nd.rotation.y, atan2(-to_t.x, -to_t.z), 1.0 - exp(-6.0 * delta))
				var cand := nd.position + Vector3(to_t.x, 0.0, to_t.z).normalized() * 1.6 * delta
				var gh: float = main._islands.height(isl, cand.x - float(isl.pos.x), cand.z - float(isl.pos.z))
				if gh > 0.3:
					nd.position = Vector3(cand.x, gh, cand.z)
				var sw := sin(time * 6.5 + float(g.phase)) * 0.42
				if g.leg_l and g.leg_r:
					(g.leg_l as Node3D).rotation.x = sw
					(g.leg_r as Node3D).rotation.x = -sw

# ---------------- BLENDER .GLB MODEL LOADING & COMPATIBILITY ----------------

func _load_building_scene(type_id: String) -> PackedScene:
	var path := String(MODEL_PATHS.get(type_id, ""))
	if path == "":
		return null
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

# ---------------- DIRECT-GODOT 3D MODULAR ARCHITECTURE MESH BUILDERS ----------------

func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _build_sovereign_banner() -> Node3D:
	var scene := _load_building_scene("sovereign_banner")
	if scene != null:
		var root_glb := scene.instantiate() as Node3D
		if root_glb != null:
			_sanitize_gl_compat_materials(root_glb)
			var flag_mi := root_glb.find_child("FlagCloth", true, false) as MeshInstance3D
			if flag_mi != null:
				flag_mi.material_override = _flag_mat
			return root_glb

	var root_n := Node3D.new()
	# Stepped coral-stone plinth + tall gilded flagpole + waving Kingdom standard
	_add_part(root_n, MeshKit.cylinder(1.15, 1.45, 0.75, 10), _mat_stone, Vector3(0, 0.25, 0))
	_add_part(root_n, MeshKit.cylinder(0.82, 1.05, 0.45, 10), _mat_stone_dark, Vector3(0, 0.78, 0))
	_add_part(root_n, MeshKit.cylinder(0.08, 0.13, 8.2, 10), _mat_wood_dark, Vector3(0, 4.8, 0))
	_add_part(root_n, MeshKit.cylinder(0.22, 0.22, 0.24, 10), _mat_gold, Vector3(0, 8.95, 0))
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(2.8, 1.65)
	cloth.subdivide_width = 12
	cloth.orientation = PlaneMesh.FACE_Z
	_add_part(root_n, cloth, _flag_mat, Vector3(1.45, 7.95, 0))
	_add_part(root_n, MeshKit.box(Vector3(0.24, 0.36, 0.24)), _mat_glow, Vector3(0, 1.35, 0.72))
	return root_n

func _build_structure_mesh(stype: String, is_ghost: bool, _kstr: String, _world_p: Vector3, _rot: float) -> Node3D:
	var scene := _load_building_scene(stype)
	if scene != null:
		var root_glb := scene.instantiate() as Node3D
		if root_glb != null:
			_sanitize_gl_compat_materials(root_glb)
			match stype:
				"captains_keep":
					var flag_mi := root_glb.find_child("FlagCloth", true, false) as MeshInstance3D
					if flag_mi != null:
						flag_mi.material_override = _flag_mat
				"fort_gate":
					if not is_ghost:
						var door_l := root_glb.find_child("DoorL", true, false) as Node3D
						var door_r := root_glb.find_child("DoorR", true, false) as Node3D
						if door_l != null and door_r != null:
							_active_gates.append({"door_l": door_l, "door_r": door_r, "open": 0.0})
				"shore_cannon":
					if not is_ghost:
						var turret := root_glb.find_child("Turret", true, false) as Node3D
						if turret != null:
							_active_batteries.append({"barrel": turret, "reload": 1.2})
			return root_glb

	var root_n := Node3D.new()
	match stype:
		"palisade_wall":
			# Foundation skirt + 11 sharpened vertical oak logs + cross-beams + defender firing step
			_add_part(root_n, MeshKit.box(Vector3(6.0, 1.8, 0.65)), _mat_stone_dark, Vector3(0, -0.85, 0))
			for i in 11:
				var x := -2.75 + float(i) * 0.55
				var h := 3.35 + float(i % 2) * 0.28
				_add_part(root_n, MeshKit.cylinder(0.18, 0.24, h, 7), _mat_wood, Vector3(x, h * 0.5 - 0.15, 0))
				_add_part(root_n, MeshKit.cylinder(0.02, 0.18, 0.42, 7), _mat_wood_dark, Vector3(x, h + 0.04, 0))
			_add_part(root_n, MeshKit.box(Vector3(5.9, 0.22, 0.58)), _mat_wood_dark, Vector3(0, 1.95, 0))
			_add_part(root_n, MeshKit.box(Vector3(5.6, 0.55, 0.95)), _mat_wood_dark, Vector3(0, 0.28, -0.55))

		"fort_gate":
			# Twin stone-and-timber gate pillars + overhead battlement bridge + swinging double doors
			for sx in [-2.4, 2.4]:
				_add_part(root_n, MeshKit.box(Vector3(1.5, 5.4, 1.6)), _mat_stone, Vector3(sx, 1.5, 0))
				_add_part(root_n, MeshKit.box(Vector3(1.75, 0.45, 1.85)), _mat_wood_dark, Vector3(sx, 4.3, 0))
			_add_part(root_n, MeshKit.box(Vector3(6.4, 0.55, 1.7)), _mat_wood, Vector3(0, 3.85, 0))
			_add_part(root_n, MeshKit.box(Vector3(6.4, 0.85, 0.25)), _mat_wood_dark, Vector3(0, 4.45, 0.75))
			_add_part(root_n, MeshKit.box(Vector3(0.24, 0.34, 0.24)), _mat_glow, Vector3(0, 3.55, 0.95))
			var pivot_l := Node3D.new()
			pivot_l.position = Vector3(-1.62, 0.0, 0.0)
			root_n.add_child(pivot_l)
			_add_part(pivot_l, MeshKit.box(Vector3(1.60, 3.45, 0.18)), _mat_wood_dark, Vector3(0.80, 1.72, 0))
			_add_part(pivot_l, MeshKit.box(Vector3(1.56, 0.14, 0.22)), _mat_iron, Vector3(0.80, 2.4, 0))
			var pivot_r := Node3D.new()
			pivot_r.position = Vector3(1.62, 0.0, 0.0)
			root_n.add_child(pivot_r)
			_add_part(pivot_r, MeshKit.box(Vector3(1.60, 3.45, 0.18)), _mat_wood_dark, Vector3(-0.80, 1.72, 0))
			_add_part(pivot_r, MeshKit.box(Vector3(1.56, 0.14, 0.22)), _mat_iron, Vector3(-0.80, 2.4, 0))
			if not is_ghost:
				_active_gates.append({"door_l": pivot_l, "door_r": pivot_r, "open": 0.0})

		"bastion_tower":
			# Tapered stone watchtower + crenellated parapet + timber lookout roof + beacon lantern
			_add_part(root_n, MeshKit.cylinder(2.15, 2.65, 9.2, 10), _mat_stone, Vector3(0, 3.1, 0))
			_add_part(root_n, MeshKit.cylinder(2.55, 2.35, 1.1, 10), _mat_stone_dark, Vector3(0, 7.9, 0))
			for i in 8:
				var a := float(i) * TAU / 8.0
				_add_part(root_n, MeshKit.box(Vector3(0.68, 0.65, 0.42)), _mat_stone,
					Vector3(cos(a) * 2.25, 8.75, sin(a) * 2.25), Vector3(0, -rad_to_deg(a), 0))
			for i in 4:
				var a := float(i) * TAU / 4.0 + PI * 0.25
				_add_part(root_n, MeshKit.cylinder(0.10, 0.12, 2.4, 6), _mat_wood_dark, Vector3(cos(a) * 1.65, 9.6, sin(a) * 1.65))
			_add_part(root_n, MeshKit.cylinder(0.08, 2.45, 1.65, 8), _mat_roof, Vector3(0, 11.4, 0))
			_add_part(root_n, MeshKit.cylinder(0.32, 0.32, 0.52, 8), _mat_glow, Vector3(0, 9.35, 0))

		"shore_cannon":
			# Stone semi-circular battery platform + parapet + turreted 24-pounder coastal cannon!
			_add_part(root_n, MeshKit.cylinder(2.65, 2.95, 2.4, 10), _mat_stone_dark, Vector3(0, -0.55, 0))
			for ang_deg in [-50.0, 50.0]:
				var rad := deg_to_rad(ang_deg)
				_add_part(root_n, MeshKit.box(Vector3(1.65, 1.05, 0.55)), _mat_stone,
					Vector3(sin(rad) * 2.05, 1.15, cos(rad) * 2.05), Vector3(0, ang_deg, 0))
			var turret := Node3D.new()
			turret.position = Vector3(0, 0.65, 0)
			root_n.add_child(turret)
			_add_part(turret, MeshKit.box(Vector3(0.95, 0.55, 1.35)), _mat_wood_dark, Vector3(0, 0.28, 0))
			_add_part(turret, MeshKit.cylinder(0.16, 0.24, 2.35, 10), _mat_iron, Vector3(0, 0.68, 0.62), Vector3(86, 0, 0))
			# Stacked iron cannonballs
			for off in [Vector3(-1.35, 0.82, -0.8), Vector3(-1.05, 0.82, -0.8), Vector3(-1.20, 1.06, -0.8)]:
				_add_part(root_n, MeshKit.cylinder(0.14, 0.14, 0.24, 8), _mat_iron, off)
			if not is_ghost:
				_active_batteries.append({"barrel": turret, "reload": 1.2})

		"crew_house":
			# Stone foundation + whitewashed Caribbean timber cabin + pitched terracotta shingle roof + glowing windows
			_add_part(root_n, MeshKit.box(Vector3(6.2, 2.6, 5.0)), _mat_stone_dark, Vector3(0, -0.95, 0))
			_add_part(root_n, MeshKit.box(Vector3(5.6, 3.0, 4.4)), _mat_plaster, Vector3(0, 1.85, 0))
			for sx in [-2.75, 2.75]:
				_add_part(root_n, MeshKit.box(Vector3(0.22, 3.05, 4.48)), _mat_wood_dark, Vector3(sx, 1.85, 0))
			# Pitched gable roof
			_add_part(root_n, MeshKit.box(Vector3(6.2, 0.22, 2.85)), _mat_roof, Vector3(0, 3.92, 1.12), Vector3(26, 0, 0))
			_add_part(root_n, MeshKit.box(Vector3(6.2, 0.22, 2.85)), _mat_roof, Vector3(0, 3.92, -1.12), Vector3(-26, 0, 0))
			# Front oak door & warm glowing tavern windows
			_add_part(root_n, MeshKit.box(Vector3(1.05, 2.05, 0.16)), _mat_wood_dark, Vector3(0, 1.38, 2.22))
			for wx in [-1.65, 1.65]:
				_add_part(root_n, MeshKit.box(Vector3(0.82, 0.86, 0.16)), _mat_glow, Vector3(wx, 1.95, 2.22))

		"captains_keep":
			# Monumental 2-story Pirate Citadel with twin corner stone turrets, battlements & Royal Standard!
			_add_part(root_n, MeshKit.box(Vector3(9.8, 3.2, 8.6)), _mat_stone_dark, Vector3(0, -1.1, 0))
			_add_part(root_n, MeshKit.box(Vector3(8.8, 4.8, 7.4)), _mat_stone, Vector3(0, 2.8, 0))
			_add_part(root_n, MeshKit.box(Vector3(5.8, 3.4, 5.2)), _mat_plaster, Vector3(0, 6.7, -0.3))
			_add_part(root_n, MeshKit.box(Vector3(6.4, 0.55, 5.8)), _mat_stone_dark, Vector3(0, 8.5, -0.3))
			for sx in [-4.1, 4.1]:
				for sz in [-3.4, 3.4]:
					_add_part(root_n, MeshKit.cylinder(1.35, 1.55, 7.6, 10), _mat_stone_dark, Vector3(sx, 3.2, sz))
					_add_part(root_n, MeshKit.cylinder(0.08, 1.65, 1.5, 10), _mat_roof, Vector3(sx, 7.7, sz))
			# Grand arched keep doorway + golden crest + glowing windows + flying royal flag
			_add_part(root_n, MeshKit.box(Vector3(1.85, 2.95, 0.28)), _mat_wood_dark, Vector3(0, 1.85, 3.72))
			_add_part(root_n, MeshKit.box(Vector3(2.2, 0.28, 0.36)), _mat_gold, Vector3(0, 3.42, 3.75))
			for wx in [-2.4, 2.4]:
				_add_part(root_n, MeshKit.box(Vector3(0.92, 1.15, 0.24)), _mat_glow, Vector3(wx, 2.85, 3.72))
			_add_part(root_n, MeshKit.cylinder(0.07, 0.10, 4.4, 8), _mat_wood_dark, Vector3(0, 10.8, -0.3))
			var kflag := PlaneMesh.new()
			kflag.size = Vector2(2.6, 1.5)
			kflag.subdivide_width = 10
			kflag.orientation = PlaneMesh.FACE_Z
			_add_part(root_n, kflag, _flag_mat, Vector3(1.35, 12.1, -0.3))

		"harbor_dock":
			# Heavy 18m timber jetty extending straight out into the bay (+Z faces seaward)
			_add_part(root_n, MeshKit.box(Vector3(3.8, 0.26, 18.0)), _mat_wood, Vector3(0, 1.45, 8.5))
			for i in 6:
				var pz := float(i) * 3.4
				for sx in [-1.68, 1.68]:
					_add_part(root_n, MeshKit.cylinder(0.18, 0.22, 5.2, 7), _mat_wood_dark, Vector3(sx, -0.15, pz))
			_add_part(root_n, MeshKit.cylinder(0.16, 0.18, 2.4, 7), _mat_wood_dark, Vector3(1.68, 2.6, 17.0))
			_add_part(root_n, MeshKit.box(Vector3(0.32, 0.42, 0.32)), _mat_glow, Vector3(1.42, 3.45, 17.0))
			_add_part(root_n, MeshKit.box(Vector3(1.1, 0.8, 0.9)), _mat_wood_dark, Vector3(-1.0, 1.95, 14.5))

		"cargo_vault":
			# Iron-strapped stone & mahogany Treasury Vault + Blacksmith Forge Anvil
			_add_part(root_n, MeshKit.box(Vector3(4.2, 2.0, 3.4)), _mat_stone_dark, Vector3(0, -0.75, 0))
			_add_part(root_n, MeshKit.box(Vector3(2.4, 1.55, 1.65)), _mat_wood_dark, Vector3(-0.65, 0.95, 0))
			for bx in [-1.5, -0.65, 0.2]:
				_add_part(root_n, MeshKit.box(Vector3(0.14, 1.62, 1.72)), _mat_iron, Vector3(bx, 0.96, 0))
			_add_part(root_n, MeshKit.box(Vector3(0.36, 0.38, 0.18)), _mat_gold, Vector3(-0.65, 1.05, 0.86))
			# Shipwright anvil & glowing forge brazier
			_add_part(root_n, MeshKit.cylinder(0.45, 0.52, 0.72, 8), _mat_stone, Vector3(1.15, 0.55, 0.2))
			_add_part(root_n, MeshKit.box(Vector3(0.75, 0.32, 0.34)), _mat_iron, Vector3(1.15, 1.06, 0.2))
			_add_part(root_n, MeshKit.cylinder(0.34, 0.28, 0.35, 8), _mat_glow, Vector3(1.15, 0.88, -0.85))

		_:
			PropKit.build(stype, root_n)

	return root_n
