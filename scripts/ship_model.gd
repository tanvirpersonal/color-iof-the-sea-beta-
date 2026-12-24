class_name ShipModel
# Manages interchangeable 3D ship models:
#   - "galleon_16c": Hero 16th-Century Pirate Galleon (pirate_ship_16c.glb) with full PBR textures,
#                    walkable multi-decks + Captain's Great Cabin, blend-shape furling/gusting sails,
#                    waving flags, animated helm/rudder/capstan/anchors/doors/chest, and socket lamps.
#   - "classic":     Original 18th-Century Pirate Brigantine (pirate_ship.glb) with procedural shaders.

const STATIONS := [
	[-9.0, 0.05, 3.1, 1.0], [-7.5, 1.3, 2.75, -0.5], [-5.5, 2.3, 2.35, -1.2], [-2.5, 2.75, 1.95, -1.4],
	[1.0, 2.8, 1.95, -1.4], [4.0, 2.65, 2.5, -1.2], [6.0, 2.4, 3.2, -0.6], [7.0, 2.1, 3.6, 0.2]]
const MASTS := [[-3.6, 15.5, 7.4], [1.8, 18.0, 8.4], [6.3, 12.5, 4.6]]
const TIERS := [[0.55, 1.0, 0.22], [0.77, 0.76, 0.17], [0.96, 0.54, 0.14]]

const CLASSIC_PATH := "res://models/pirate_ship.glb"
const GALLEON_16C_PATH := "res://models/pirate_ship_16c.glb"
const ANCHOR_SCENE := preload("res://models/anchor_prop.glb")
static var _scene_cache := {}  # lazy-loaded PackedScenes so unused ship doesn't pin mobile RAM
const WOOD := preload("res://shaders/wood.gdshader")
const SAIL := preload("res://shaders/sail.gdshader")
const FLAG := preload("res://shaders/flag.gdshader")

const MODELS := {
	"galleon_16c": {
		"name": "16th-Century Galleon",
		"desc": "Hero multi-deck galleon with dragon figurehead, Captain's Cabin & blend-shape sails",
		"base_scale": 1.0,
		"bow_probe": 12.0,
		"stern_probe": 11.5,
		"beam_probe": 4.1,
		"waterline_offset": 0.15,
		"cam_height": 6.4,
		"cam_dist": 42.0,
		"spy_fwd": 29.0,
		"spy_up": 9.2,
		"wake_bow": 13.8,
		"wake_stern": 12.6,
		"wake_half_width": 4.35,
	},
	"classic": {
		"name": "Classic Pirate Brigantine",
		"desc": "Sleek 18th-century brigantine with procedural timber planks & billowed canvas",
		"base_scale": 1.35,
		"bow_probe": 6.0,
		"stern_probe": 6.0,
		"beam_probe": 2.5,
		"waterline_offset": -0.3,
		"cam_height": 4.0,
		"cam_dist": 34.0,
		"spy_fwd": 24.0,
		"spy_up": 7.4,
		"wake_bow": 8.5,
		"wake_stern": 6.8,
		"wake_half_width": 2.75,
	},
}

const CLASSIC_STATIONS_USE := {
	"helm": Vector2(0, 5.2), "sails": Vector2(1.2, 1.8), "anchor": Vector2(0, -5.6),
	"chart": Vector2(-1.3, -0.4), "gangway": Vector2(2.0, -2.6),
	"ammo_crate": Vector2(0.0, -3.4)}

const GALLEON_STATIONS_USE := {
	"helm": Vector2(0.0, 5.95), "sails": Vector2(1.35, -0.8), "anchor": Vector2(0.0, -9.55),
	"chart": Vector2(0.0, 7.55), "gangway": Vector2(3.1, -1.8),
	"bell": Vector2(0.0, -8.45), "cabin_chest": Vector2(1.75, 10.25),
	"ammo_crate": Vector2(0.0, -6.4)}

# Kept for any legacy callers referencing ShipModel.STATIONS_USE
const STATIONS_USE := CLASSIC_STATIONS_USE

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
var holder: Node3D
var model_id := "galleon_16c"
var sails: Array[Node3D] = []
var cloth: Array[ShaderMaterial] = []
var lamps: Array[OmniLight3D] = []
var jib_sail: MeshInstance3D
var _jib_mat: StandardMaterial3D
var yards: Array[Node3D] = []
var wheel: Node3D
var anchor_rig: Node3D
var anchor_chain: MeshInstance3D

# 16C Galleon live interactive nodes & mobile culling groups
var _g16_sails: Array[MeshInstance3D] = []
var _g16_sail_furl_idx: Array[int] = []
var _g16_sail_gust_idx: Array[int] = []
var _g16_flags: Array[MeshInstance3D] = []
var _g16_flag_wave_idx: Array[int] = []
var _g16_sail_mats: Array[StandardMaterial3D] = []
var _g16_interior_props: Array[MeshInstance3D] = []
var _g16_hold_props: Array[MeshInstance3D] = []
var _g16_detail_props: Array[MeshInstance3D] = []
var _detail_dist := 40.0
var _g16_rudder: Node3D
var _g16_capstan: Node3D
var _g16_anchors: Array[Node3D] = []
var _g16_anchor_bases: Array[Vector3] = []
var _g16_chains: Array[MeshInstance3D] = []
var _g16_door_l: Node3D
var _g16_door_r: Node3D
var _g16_chest_lid: Node3D
var _g16_door_open := 0.0
var _g16_chest_open := 0.0

# Phase 2 interactive broadside cannons, Cargo Hold hull breach markers & bilge water plane
var cannons: Array[Dictionary] = []
var breach_nodes: Array[Node3D] = []
var breach_spots: Array[Vector3] = []
var _bilge_water: MeshInstance3D
var _ammo_crate_node: Node3D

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

func spec() -> Dictionary:
	return MODELS.get(model_id, MODELS["galleon_16c"])

func stations_use() -> Dictionary:
	return GALLEON_STATIONS_USE if model_id == "galleon_16c" else CLASSIC_STATIONS_USE

func station_pos(station: String) -> Vector3:
	var table := stations_use()
	var p: Vector2 = table.get(station, Vector2.ZERO)
	if model_id == "galleon_16c":
		var hint_y := 5.55 if station == "helm" else (4.85 if station in ["anchor", "bell"] else (3.05 if station in ["chart", "cabin_chest"] else (-2.15 if station == "ammo_crate" else 2.95)))
		return Vector3(p.x, deck_height(p.x, p.y, hint_y), p.y)
	return Vector3(p.x, deck_height(p.x, p.y, 2.5), p.y)

func deck_zone_name(pos: Vector3) -> String:
	if model_id != "galleon_16c":
		return "Quarterdeck" if pos.y > 3.5 else "Main Deck"
	if pos.y < -0.6:
		return "Cargo Hold"
	if pos.y < 1.85:
		return "Lower Gun Deck"
	if pos.y >= 6.3:
		return "Poop Deck"
	if pos.y >= 4.95 and pos.z >= 3.8:
		return "Quarterdeck (Helm)"
	if pos.y >= 4.2 and pos.z <= -7.0:
		return "Forecastle"
	if pos.z >= 4.2 and pos.y < 4.45:
		return "Captain's Great Cabin"
	return "Main Weather Deck"

func hull_cutout_uniform(scale_x: float) -> Vector4:
	if model_id == "galleon_16c":
		return Vector4(3.85 * scale_x, 12.6 * scale_x, 12.0 * scale_x, 1.0)
	return Vector4(2.15 * scale_x, 7.6 * scale_x, 6.2 * scale_x, 1.0)

func build(parent: Node3D, which := "galleon_16c") -> void:
	root = parent
	model_id = which if MODELS.has(which) else "galleon_16c"
	_clear_holder()
	holder = Node3D.new()
	holder.name = "ShipVisualHolder"
	root.add_child(holder)
	if model_id == "galleon_16c":
		_build_galleon_16c()
	else:
		_build_classic()

func _clear_holder() -> void:
	if is_instance_valid(holder):
		holder.get_parent().remove_child(holder)
		holder.free()
	holder = null
	sails.clear()
	cloth.clear()
	lamps.clear()
	yards.clear()
	jib_sail = null
	_jib_mat = null
	wheel = null
	anchor_rig = null
	anchor_chain = null
	_g16_sails.clear()
	_g16_sail_furl_idx.clear()
	_g16_sail_gust_idx.clear()
	_g16_flags.clear()
	_g16_flag_wave_idx.clear()
	_g16_sail_mats.clear()
	_g16_interior_props.clear()
	_g16_hold_props.clear()
	_g16_detail_props.clear()
	_g16_rudder = null
	_g16_capstan = null
	_g16_anchors.clear()
	_g16_anchor_bases.clear()
	_g16_chains.clear()
	_g16_door_l = null
	_g16_door_r = null
	_g16_chest_lid = null
	cannons.clear()
	breach_nodes.clear()
	breach_spots.clear()
	_bilge_water = null
	_ammo_crate_node = null

# ---------------- 16TH-CENTURY PIRATE GALLEON ----------------

func _sanitize_g16_materials(root_node: Node) -> void:
	# GL Compatibility produces NaN flat-grey patches on close-up surfaces with degenerate glTF tangent bases.
	# High-res albedo & ORM textures already preserve all plank seams, ironwork, and fabric grain cleanly.
	var cache := {}
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is StandardMaterial3D and mat.normal_enabled:
				if not cache.has(mat):
					var dup := mat.duplicate() as StandardMaterial3D
					dup.normal_enabled = false
					cache[mat] = dup
				mi.set_surface_override_material(s, cache[mat])

static func prewarm_scene(path: String, packed: PackedScene) -> void:
	if packed == null:
		return
	if OS.has_feature("mobile") and _scene_cache.size() >= 1 and not _scene_cache.has(path):
		_scene_cache.clear()
	_scene_cache[path] = packed

static func _load_ship_scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		if OS.has_feature("mobile") and _scene_cache.size() >= 1:
			_scene_cache.clear()
		_scene_cache[path] = load(path) as PackedScene
	return _scene_cache[path]

const G16_HOLD_MESH_NAMES := ["SM_Deck_Hold", "SM_Hold_FabricCargoSacks"]
const G16_INTERIOR_PROP_NAMES := [
	"SM_GunDeck_FabricHammocks", "SM_GunDeck_HammockRopes", "SM_Hull_Interior_Beams_Ribs",
	"SM_Interior_Barrels_Crates_Tables", "SM_Interior_BarrelHoops",
	"SM_Cannons_Shot_Hardware", "SM_Cannons_BreechingRopes",
	"SM_Cabin_RumBottles", "SM_Cabin_Logbooks", "SM_Cabin_Bedding_Scrolls",
	"SM_Cabin_PersianRug", "SM_Cabin_NauticalMap", "SM_Cabin_VelvetUpholstery",
	"SM_Cabin_VelvetCurtains", "SM_Cabin_Furniture", "SM_Cabin_BrassChandelier_Props",
	"SM_Cabin_TreasureChest_Base",
]
const G16_DETAIL_PROP_PREFIXES := [
	"SM_Deck_Fittings_", "SM_Deck_AnchorCables", "SM_Masts_IronBands",
	"INT_GunportLid_", "SM_Sculpt_Ornate_Scrolls", "SM_Interior_Lanterns_",
	"SM_Cabin_Lantern", "SM_Deck_SternLantern_",
]

func set_detail_distance(dist: float) -> void:
	_detail_dist = dist
	var end_d := dist * 1.9
	for mi in _g16_detail_props:
		if is_instance_valid(mi):
			mi.visibility_range_end = end_d
			mi.visibility_range_end_margin = 6.0

func _build_galleon_16c() -> void:
	var scene := _load_ship_scene(GALLEON_16C_PATH).instantiate() as Node3D
	# Rotate 180° around Y so Blender -Y Bow faces Godot -Z Forward!
	scene.rotation.y = PI
	holder.add_child(scene)
	_sanitize_g16_materials(scene)

	# Classify interior & fine-detail meshes so 3rd-person sailing skips 38k unseen interior triangles!
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm: String = mi.name
		if nm in G16_HOLD_MESH_NAMES:
			_g16_hold_props.append(mi)
		elif nm in G16_INTERIOR_PROP_NAMES:
			_g16_interior_props.append(mi)
		for pref in G16_DETAIL_PROP_PREFIXES:
			if nm.begins_with(pref):
				_g16_detail_props.append(mi)
				break
	set_detail_distance(_detail_dist)

	# Stop any embedded demo AnimationPlayer so live gameplay drives all parts
	for ap in scene.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()

	# Hide any stray collision proxy if present
	for n in scene.find_children("UCX_*", "Node3D", true, false):
		(n as Node3D).visible = false

	# Interactive helm wheel (Godot glTF maps INT_Helm_Wheel -> INT_Helm VehicleWheel3D)
	wheel = scene.find_child("INT_Helm", true, false) as Node3D
	if wheel == null:
		wheel = scene.find_child("INT_Helm_Wheel", true, false) as Node3D
	_g16_rudder = scene.find_child("INT_Rudder", true, false) as Node3D
	_g16_capstan = scene.find_child("INT_Capstan", true, false) as Node3D
	_g16_door_l = scene.find_child("INT_Door_Cabin_L", true, false) as Node3D
	_g16_door_r = scene.find_child("INT_Door_Cabin_R", true, false) as Node3D
	_g16_chest_lid = scene.find_child("INT_Chest_Captain_Lid", true, false) as Node3D

	# Collect yards (parent of sails), blend-shape sails, and blend-shape flags
	for node in scene.find_children("INT_Yard_*", "Node3D", true, false):
		yards.append(node as Node3D)
	for node in scene.find_children("INT_Sail_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		_g16_sails.append(mi)
		_g16_sail_furl_idx.append(mi.find_blend_shape_by_name("Furled"))
		_g16_sail_gust_idx.append(mi.find_blend_shape_by_name("Wind_Gust"))
		if mi.mesh:
			for s in mi.mesh.get_surface_count():
				var base_mat := mi.get_active_material(s)
				if base_mat is StandardMaterial3D:
					var dup := base_mat.duplicate() as StandardMaterial3D
					dup.cull_mode = BaseMaterial3D.CULL_DISABLED
					dup.backlight_enabled = true
					dup.backlight = Color(0.32, 0.28, 0.22)
					mi.set_surface_override_material(s, dup)
					_g16_sail_mats.append(dup)
	for node in scene.find_children("INT_Flag_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		_g16_flags.append(mi)
		_g16_flag_wave_idx.append(mi.find_blend_shape_by_name("Wind_Wave"))
		if mi.mesh:
			for s in mi.mesh.get_surface_count():
				var base_mat := mi.get_active_material(s)
				if base_mat is StandardMaterial3D:
					var dup := base_mat.duplicate() as StandardMaterial3D
					dup.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, dup)

	# Port & Starboard bow anchors + hanging iron chains
	for aname in ["INT_Anchor_Port", "INT_Anchor_Stbd"]:
		var anc := scene.find_child(aname, true, false) as Node3D
		if anc:
			_g16_anchors.append(anc)
			_g16_anchor_bases.append(anc.position)
			var chain := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.055
			cyl.bottom_radius = 0.055
			cyl.height = 1.0
			cyl.radial_segments = 6
			chain.mesh = cyl
			chain.material_override = _iron
			chain.visible = false
			anc.get_parent().add_child(chain)
			_g16_chains.append(chain)

	# Attach warm glowing lights at exterior & interior lantern sockets, tagged by zone so
	# GL Compatibility only activates lights visible to the player's current deck/view (cuts ~600 multi-light draws)!
	# [socket_name, range, weight, always_lit_interior, zone]
	var light_specs := [
		["SOCKET_Light_Stern_Center", 22.0, 1.25, false, "ext"],
		["SOCKET_Light_Cabin_Chandelier", 13.5, 1.15, true, "cabin"],
		["SOCKET_Light_Cabin_Table", 8.5, 0.75, true, "cabin"],
		["SOCKET_Light_GunDeck_Fore", 13.5, 1.10, true, "gundeck"],
		["SOCKET_Light_GunDeck_Mid", 14.0, 1.15, true, "gundeck_mid"],
		["SOCKET_Light_GunDeck_Aft", 13.5, 1.05, true, "gundeck"],
		["SOCKET_Light_Hold_Fore", 12.5, 1.05, true, "hold"],
		["SOCKET_Light_Hold_Aft", 12.5, 1.05, true, "hold"],
	]
	for spec_l in light_specs:
		var sock := scene.find_child(spec_l[0], true, false) as Node3D
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.70, 0.34)
		lamp.omni_range = float(spec_l[1])
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 34.0
		lamp.distance_fade_length = 14.0
		lamp.set_meta("weight", float(spec_l[2]))
		lamp.set_meta("interior", bool(spec_l[3]))
		lamp.set_meta("zone", String(spec_l[4]))
		if sock:
			sock.add_child(lamp)
		else:
			lamp.position = Vector3(0, 8.8, 13.8)
			holder.add_child(lamp)
		lamps.append(lamp)
	# Warm forecastle bow lantern for balanced night illumination
	var bow_lamp := OmniLight3D.new()
	bow_lamp.position = Vector3(0.0, 6.2, -10.8)
	bow_lamp.light_color = Color(1.0, 0.68, 0.30)
	bow_lamp.omni_range = 16.0
	bow_lamp.distance_fade_enabled = true
	bow_lamp.distance_fade_begin = 34.0
	bow_lamp.distance_fade_length = 14.0
	bow_lamp.set_meta("weight", 0.75)
	bow_lamp.set_meta("zone", "ext")
	holder.add_child(bow_lamp)
	lamps.append(bow_lamp)
	_register_g16_cannons_and_hold(scene)

# ---------------- CLASSIC 18TH-CENTURY BRIGANTINE ----------------

func _build_classic() -> void:
	_glow.emission_enabled = true
	_glow.emission = Color(1.0, 0.58, 0.18)
	_glow.emission_energy_multiplier = 1.8

	var palette := {
		"hull": _hull, "timber": _timber, "deck": _deck, "spar": _spar,
		"gold": _gold, "iron": _iron, "rope": _rope, "bone": _bone,
		"paper": _paper, "red": _red, "dark": _dark, "glow": _glow,
	}

	var scene: Node3D = _load_ship_scene(CLASSIC_PATH).instantiate()
	holder.add_child(scene)
	_apply_materials(scene, palette)

	var found_wheel := scene.find_child("Wheel", true, false) as Node3D
	if found_wheel:
		wheel = found_wheel
	else:
		wheel = Node3D.new()
		holder.add_child(wheel)

	_build_sails(scene)
	_build_fore_and_aft_sails()
	_build_flag()
	_build_lamps()
	_build_anchor()
	_build_classic_cannons_and_hold()

# ---------------- SHARED ANIMATION & THEME API ----------------

func apply_style(ship_id: String, theme_id: String) -> void:
	var theme: Dictionary = THEMES.get(theme_id, THEMES["ivory"])
	var sail_col: Color = theme.sail
	var hull_col: Color = theme.hull
	var trim_col: Color = theme.trim
	var lamp_col: Color = theme.lamp
	if ship_id == "sloop":
		sail_col = sail_col.lightened(0.06)

	for lamp in lamps:
		lamp.light_color = lamp_col

	if model_id == "galleon_16c":
		# Preserve crisp woven canvas PBR texture while tinting cleanly for Crimson/Royal/Emerald/Phantom themes!
		var tint := Color.WHITE if theme_id == "ivory" else sail_col.lightened(0.18)
		for smat in _g16_sail_mats:
			smat.albedo_color = tint
			smat.backlight = tint * 0.34
		# Sloop hides upper topgallant for a sleeker profile
		for s_mi in _g16_sails:
			if s_mi.name.contains("Topgallant"):
				s_mi.visible = ship_id != "sloop"
		return

	if ship_id == "galleon":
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
	for i in sails.size():
		sails[i].visible = not (ship_id == "sloop" and i % 3 == 2)

func animate_sailing(delta: float, time: float, sail_amt: float, rudder: float, wind_off: float, anchor_drop: float, player_local := Vector3.INF, roaming := false) -> void:
	var dark_glow := maxf(Nature.night(), maxf(Nature.dusk() * 0.75, Waves.storm))
	var flicker := 1.0 + sin(time * 7.4) * 0.05
	var ext_energy := lerpf(0.30, 2.5, dark_glow) * flicker
	var int_energy := lerpf(1.05, 2.05, dark_glow) * flicker
	var ext_lit := dark_glow > 0.08
	var py := player_local.y if player_local != Vector3.INF else 99.0
	var pz := player_local.z if player_local != Vector3.INF else 0.0
	for lamp in lamps:
		var w := float(lamp.get_meta("weight")) if lamp.has_meta("weight") else 1.0
		var is_int := bool(lamp.get_meta("interior")) if lamp.has_meta("interior") else false
		lamp.light_energy = (int_energy if is_int else ext_energy) * w
		if not is_int:
			lamp.visible = ext_lit
		elif not roaming or player_local == Vector3.INF:
			lamp.visible = false
		else:
			var zone := String(lamp.get_meta("zone")) if lamp.has_meta("zone") else ""
			match zone:
				"cabin":
					lamp.visible = py >= 1.8 and py < 4.8 and pz >= 1.2
				"gundeck_mid":
					lamp.visible = py >= -0.8 and py < 6.2
				"gundeck":
					lamp.visible = py >= -1.0 and py < 2.3
				"hold":
					lamp.visible = py < 1.6
				_:
					lamp.visible = true

	if model_id == "galleon_16c":
		# Hide enclosed Hold & deep interior furniture during 3rd-person exterior sailing (saves ~38k tris & ~22 draws!)
		var show_int := roaming and player_local != Vector3.INF
		var show_hold := show_int and py < 1.9
		for mi in _g16_interior_props:
			if mi.visible != show_int:
				mi.visible = show_int
		for mi in _g16_hold_props:
			if mi.visible != show_hold:
				mi.visible = show_hold

		if wheel:
			wheel.rotation.z = -rudder * 3.2
		if _g16_rudder:
			_g16_rudder.rotation.y = rudder * 0.52
		if _g16_capstan and anchor_drop > 0.01 and anchor_drop < 0.99:
			_g16_capstan.rotation.y += delta * 2.4
		# Swing yardarms with the wind
		var target_brace := clampf(wind_off * 0.45, -0.52, 0.52)
		for yard in yards:
			if yard.name.contains("Mizzen"):
				yard.rotation.y = lerp_angle(yard.rotation.y, target_brace * 0.35, 1.0 - exp(-1.5 * delta))
			else:
				yard.rotation.y = lerp_angle(yard.rotation.y, target_brace, 1.0 - exp(-1.5 * delta))
		# Drive cached blend-shape indices on all 7 sails ("Furled" and "Wind_Gust")
		for i in _g16_sails.size():
			var s_mi: MeshInstance3D = _g16_sails[i]
			var idx_furl := _g16_sail_furl_idx[i]
			var idx_gust := _g16_sail_gust_idx[i]
			if idx_furl >= 0:
				s_mi.set_blend_shape_value(idx_furl, clampf(1.0 - sail_amt, 0.0, 1.0))
			if idx_gust >= 0:
				var gust := sail_amt * Nature.wind_power * (0.55 + 0.45 * sin(time * 2.4 + i * 0.9))
				s_mi.set_blend_shape_value(idx_gust, clampf(gust, 0.0, 1.0))
		# Drive cached blend-shape indices on all 4 flags ("Wind_Wave")
		for i in _g16_flags.size():
			var f_mi: MeshInstance3D = _g16_flags[i]
			var idx_wave := _g16_flag_wave_idx[i]
			if idx_wave >= 0:
				var wv := 0.35 + 0.65 * (0.5 + 0.5 * sin(time * (4.0 + Nature.wind_power * 6.0) + i * 1.3))
				f_mi.set_blend_shape_value(idx_wave, clampf(wv, 0.0, 1.0))
		# Drop/weigh port & starboard bow anchors with chains
		var depth := lerpf(0.0, 10.5, clampf(anchor_drop, 0.0, 1.0))
		for i in _g16_anchors.size():
			var anc := _g16_anchors[i]
			var base := _g16_anchor_bases[i]
			anc.position = Vector3(base.x, base.y - depth, base.z)
			var ch := _g16_chains[i]
			ch.visible = depth > 0.15
			ch.scale.y = maxf(depth, 0.05)
			ch.position = Vector3(base.x, base.y - depth * 0.5, base.z)
		# Auto-swing Captain's Great Cabin doors when the captain walks near the doorway!
		var near_door := player_local != Vector3.INF and Vector2(player_local.x, player_local.z - 4.2).length() < 3.0 and player_local.y > 2.2 and player_local.y < 4.5
		_g16_door_open = move_toward(_g16_door_open, 1.0 if near_door else 0.0, delta * 2.6)
		if _g16_door_l:
			_g16_door_l.rotation.y = deg_to_rad(88.0 * _g16_door_open)
		if _g16_door_r:
			_g16_door_r.rotation.y = deg_to_rad(-88.0 * _g16_door_open)
		# Auto-open Captain's Treasure Chest lid when standing near it in the cabin!
		var near_chest := player_local != Vector3.INF and Vector2(player_local.x - 1.8, player_local.z - 10.2).length() < 2.4 and player_local.y < 4.5
		_g16_chest_open = move_toward(_g16_chest_open, 1.0 if near_chest else 0.0, delta * 2.4)
		if _g16_chest_lid:
			_g16_chest_lid.rotation.x = deg_to_rad(-62.0 * _g16_chest_open)
		return

	# Classic brigantine animation
	if wheel:
		wheel.rotation.z = rudder * 2.5
	for s in sails:
		s.scale.y = lerpf(0.1, 1.0, sail_amt)
	if jib_sail:
		jib_sail.visible = sail_amt > 0.3
	set_anchor_drop(anchor_drop)
	for yard in yards:
		yard.rotation.y = lerp_angle(yard.rotation.y, clampf(wind_off * 0.5, -0.6, 0.6), 1.0 - exp(-1.5 * delta))
	for mat in cloth:
		mat.set_shader_parameter("wind", Nature.wind_power * 1.4)

func set_anchor_drop(drop: float) -> void:
	if not anchor_rig:
		return
	var depth := lerpf(0.0, 9.0, clampf(drop, 0.0, 1.0))
	anchor_rig.position = Vector3(2.25, 2.35 - depth, -6.35)
	anchor_rig.rotation = Vector3(0.0, 0.35, lerpf(-0.42, 0.0, clampf(drop * 2.5, 0.0, 1.0)))
	if anchor_chain:
		anchor_chain.visible = depth > 0.15
		anchor_chain.scale.y = maxf(depth, 0.05)
		anchor_chain.position = Vector3(2.25, 2.35 - depth * 0.5, -6.35)

# ---------------- CLASSIC BUILD HELPERS ----------------

func _build_anchor() -> void:
	anchor_rig = ANCHOR_SCENE.instantiate() as Node3D
	anchor_rig.scale = Vector3.ONE * 0.72
	holder.add_child(anchor_rig)
	anchor_chain = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 1.0
	cyl.radial_segments = 6
	anchor_chain.mesh = cyl
	anchor_chain.material_override = _iron
	holder.add_child(anchor_chain)
	set_anchor_drop(0.0)

# ---------------- PHASE 2: BROADSIDE CANNONS, RECOIL & HULL BREACHES ----------------

func _register_g16_cannons_and_hold(scene: Node3D) -> void:
	cannons.clear()
	for side_info in [["Port", -1, "port"], ["Stbd", 1, "stbd"]]:
		var side_tag: String = side_info[0]
		var side_sign: int = int(side_info[1])  # -1 = Port (-X in ship.body), +1 = Starboard (+X in ship.body)
		var prefix: String = side_info[2]
		for idx in range(1, 7):
			var bname := "INT_Cannon_Barrel_%s_%02d" % [side_tag, idx]
			var barrel := scene.find_child(bname, true, false) as Node3D
			if barrel == null:
				continue
			# Note: scene is rotated PI around Y inside holder (ship.body), so ship_local = (-barrel.x, barrel.y, -barrel.z)
			var abs_bx := absf(barrel.position.x)
			var bz := -barrel.position.z
			var recoil_dir_scene := Vector3(-signf(barrel.position.x), 0.0, 0.0)
			cannons.append({
				"id": "%s_%d" % [prefix, idx],
				"label": "%s Cannon #%d" % ["Port" if side_sign < 0 else "Starboard", idx],
				"side": side_sign,
				"index": idx,
				"barrel": barrel,
				"barrel_base": barrel.position,
				"recoil_axis": recoil_dir_scene,
				"stand_pos": Vector3(float(side_sign) * maxf(abs_bx - 1.55, 0.65), 0.45, bz),
				"muzzle_local": Vector3(float(side_sign) * (abs_bx + 1.42), 1.46, bz),
				"eye_local": Vector3(float(side_sign) * (abs_bx - 0.62), 1.72, bz),
				"recoil": 0.0,
				"reload": 0.0,
			})
	# Cargo Hold hull breach stations + rising bilge water plane + ammunition & plank supply crate
	var hold_breaches := [
		Vector3(-2.15, -1.85, -5.8),
		Vector3(2.15, -1.85, -1.6),
		Vector3(-2.05, -1.85, 2.6),
		Vector3(1.95, -1.85, 6.4),
	]
	_build_breach_markers(hold_breaches, -2.15, Vector2(4.6, 17.5))
	_build_supply_crate(Vector3(0.0, -2.15, -6.4))

func _build_classic_cannons_and_hold() -> void:
	cannons.clear()
	var z_slots := [-2.2, 0.0, 2.1]
	for side_info in [[-1, "port", "Port"], [1, "stbd", "Starboard"]]:
		var side_sign: int = int(side_info[0])
		var prefix: String = side_info[1]
		var s_name: String = side_info[2]
		for i in z_slots.size():
			var cz: float = z_slots[i]
			var sample_y := deck_height(0.55 * float(side_sign), cz, 2.5)
			var deck_y := sample_y if is_finite(sample_y) else 1.55
			var cx := float(side_sign) * 1.48
			var carriage := Node3D.new()
			carriage.position = Vector3(cx, deck_y, cz)
			holder.add_child(carriage)
			# Oak naval carriage cheeks
			MeshKit.add(carriage, MeshKit.box(Vector3(0.68, 0.36, 0.48)), Color(0.28, 0.16, 0.08), Vector3(0, 0.20, 0))
			# Tapered cast-iron 12-pounder barrel
			var barrel := Node3D.new()
			barrel.position = Vector3(cx, deck_y + 0.44, cz)
			holder.add_child(barrel)
			var b_mesh := MeshKit.add(barrel, MeshKit.cylinder(0.11, 0.15, 1.35, 10), Color(0.15, 0.15, 0.17),
				Vector3(float(side_sign) * 0.22, 0.0, 0.0), Vector3(0, 0, -90.0 * float(side_sign)))
			b_mesh.material_override = _iron
			cannons.append({
				"id": "%s_%d" % [prefix, i + 1],
				"label": "%s Deck Gun #%d" % [s_name, i + 1],
				"side": side_sign,
				"index": i + 1,
				"barrel": barrel,
				"barrel_base": barrel.position,
				"recoil_axis": Vector3(-float(side_sign), 0.0, 0.0),
				"stand_pos": Vector3(float(side_sign) * 0.72, deck_y, cz),
				"muzzle_local": Vector3(float(side_sign) * 2.38, deck_y + 0.46, cz),
				"eye_local": Vector3(float(side_sign) * 1.02, deck_y + 0.88, cz),
				"recoil": 0.0,
				"reload": 0.0,
			})
	var deck_breaches: Array[Vector3] = []
	for pair in [Vector2(-1.15, -1.5), Vector2(1.15, 1.1), Vector2(-1.05, 2.6), Vector2(0.95, -2.8)]:
		var sy := deck_height(pair.x * 0.5, pair.y, 2.5)
		deck_breaches.append(Vector3(pair.x, (sy if is_finite(sy) else 1.55) + 0.05, pair.y))
	var crate_y := deck_height(0.0, -3.1, 2.5)
	_build_breach_markers(deck_breaches, 0.45, Vector2(2.6, 9.5))
	_build_supply_crate(Vector3(0.0, crate_y if is_finite(crate_y) else 1.55, -3.1))

func _build_breach_markers(positions: Array, bilge_floor_y: float, bilge_size: Vector2) -> void:
	breach_nodes.clear()
	breach_spots.clear()
	for pos_v in positions:
		var p: Vector3 = pos_v
		breach_spots.append(p)
		var bnode := Node3D.new()
		bnode.position = p
		bnode.visible = false
		holder.add_child(bnode)
		# Splintered hull gap + foaming seawater spray jet indicator
		MeshKit.add(bnode, MeshKit.box(Vector3(0.24, 0.58, 0.72)), Color(0.06, 0.05, 0.04), Vector3(0, 0.25, 0))
		MeshKit.add(bnode, MeshKit.box(Vector3(0.32, 0.14, 0.85)), Color(0.42, 0.25, 0.11), Vector3(0, 0.52, 0), Vector3(12, 0, 8))
		var spray := MeshKit.add(bnode, MeshKit.cylinder(0.08, 0.26, 0.75, 8), Color(0.48, 0.84, 0.96),
			Vector3(-signf(p.x) * 0.35, 0.28, 0.0), Vector3(0, 0, 72.0 * signf(p.x)))
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.55, 0.88, 0.98, 0.78)
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.emission_enabled = true
		smat.emission = Color(0.30, 0.68, 0.88)
		smat.emission_energy_multiplier = 0.85
		spray.material_override = smat
		breach_nodes.append(bnode)
	# Rising bilge floodwater plane inside the Cargo Hold
	var plane := PlaneMesh.new()
	plane.size = bilge_size
	_bilge_water = MeshInstance3D.new()
	_bilge_water.mesh = plane
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.08, 0.32, 0.38, 0.74)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.18
	wmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bilge_water.material_override = wmat
	_bilge_water.position = Vector3(0.0, bilge_floor_y - 0.1, 0.4)
	_bilge_water.visible = false
	holder.add_child(_bilge_water)

func _build_supply_crate(pos: Vector3) -> void:
	_ammo_crate_node = Node3D.new()
	_ammo_crate_node.position = pos
	holder.add_child(_ammo_crate_node)
	MeshKit.add(_ammo_crate_node, MeshKit.box(Vector3(0.95, 0.56, 0.68)), Color(0.34, 0.21, 0.10), Vector3(0, 0.28, 0))
	MeshKit.add(_ammo_crate_node, MeshKit.box(Vector3(0.99, 0.08, 0.72)), Color(0.16, 0.16, 0.18), Vector3(0, 0.46, 0))
	# Stacked iron cannonballs beside crate
	for offset in [Vector3(-0.22, 0.62, 0.0), Vector3(0.0, 0.62, 0.0), Vector3(0.22, 0.62, 0.0), Vector3(-0.11, 0.78, 0.0)]:
		var ball := SphereMesh.new()
		ball.radius = 0.10
		ball.height = 0.20
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.material_override = _iron
		mi.position = offset
		_ammo_crate_node.add_child(mi)

func nearest_cannon(local_pos: Vector3, max_dist := 1.85) -> int:
	var best := -1
	var best_d := max_dist
	for i in cannons.size():
		var c: Dictionary = cannons[i]
		var sp: Vector3 = c.stand_pos
		if absf(local_pos.y - sp.y) > 1.15:
			continue
		var d := Vector2(local_pos.x - sp.x, local_pos.z - sp.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best

func nearest_active_breach(local_pos: Vector3, active_count: int, max_dist := 2.6) -> int:
	var count := mini(active_count, breach_spots.size())
	var best := -1
	var best_d := max_dist
	for i in count:
		var bp: Vector3 = breach_spots[i]
		if absf(local_pos.y - bp.y) > 1.4:
			continue
		var d := Vector2(local_pos.x - bp.x, local_pos.z - bp.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best

func trigger_cannon_recoil(idx: int, reload_sec := 3.2) -> void:
	if idx < 0 or idx >= cannons.size():
		return
	cannons[idx]["recoil"] = 1.0
	cannons[idx]["reload"] = reload_sec

func update_cannons_and_breaches(delta: float, time: float, active_breaches: int, flood: float) -> void:
	for i in cannons.size():
		var c: Dictionary = cannons[i]
		var rel: float = maxf(float(c.reload) - delta, 0.0)
		var rec: float = move_toward(float(c.recoil), 0.0, delta * 1.65)
		c["reload"] = rel
		c["recoil"] = rec
		var barrel := c.barrel as Node3D
		if is_instance_valid(barrel):
			var base: Vector3 = c.barrel_base
			var axis: Vector3 = c.recoil_axis
			barrel.position = base + axis * (rec * 0.58)
	for i in breach_nodes.size():
		var bnode := breach_nodes[i]
		if is_instance_valid(bnode):
			var show := i < active_breaches
			bnode.visible = show
			if show and bnode.get_child_count() >= 3:
				var spray := bnode.get_child(2) as Node3D
				if spray:
					spray.scale.y = 0.82 + 0.28 * sin(time * 9.5 + float(i) * 1.7)
	if is_instance_valid(_bilge_water):
		var floor_y := -2.15 if model_id == "galleon_16c" else 0.45
		_bilge_water.visible = flood > 0.02 and model_id == "galleon_16c"
		_bilge_water.position.y = floor_y + flood * 0.95 + sin(time * 2.4) * 0.03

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
				holder.add_child(yard)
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
	holder.add_child(node)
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
	holder.add_child(node)

func _build_lamps() -> void:
	# Two consolidated warm exterior OmniLights (stern + bow) with distance fade for fast mobile rendering
	for pair in [[Vector3(0.0, 5.45, 7.05), 16.0], [Vector3(0.0, 4.6, -5.8), 14.0]]:
		var lamp := OmniLight3D.new()
		lamp.position = pair[0]
		lamp.light_color = Color(1.0, 0.64, 0.26)
		lamp.omni_range = float(pair[1])
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 34.0
		lamp.distance_fade_length = 14.0
		lamp.set_meta("zone", "ext")
		holder.add_child(lamp)
		lamps.append(lamp)

# ---------------- HULL ENVELOPE & MULTI-DECK WALKABILITY ----------------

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

# Half-beam of the 16C Galleon hull at longitudinal z and height y (matches config.py!)
func galleon_half_beam(z: float, y: float) -> float:
	var z_f := -11.5 - 2.9 * pow(clampf((y + 2.75) / 8.6, 0.0, 1.25), 0.62)
	var z_a := 13.0 + 0.14 * maxf(0.0, y - 0.45)
	if z <= z_f or z >= z_a:
		return 0.0
	var u := clampf((z - z_f) / maxf(0.01, z_a - z_f), 0.0, 1.0)
	var f_long: float
	if u < 0.40:
		var s := u / 0.40
		f_long = pow(s, 0.56) * (1.0 + 0.12 * s * (1.0 - s))
	else:
		var s := (u - 0.40) / 0.60
		var stern_ratio := 0.20 + 0.50 * smoothstep(-2.75, 1.25, y)
		f_long = 1.0 - (1.0 - stern_ratio) * pow(s, 1.55)
	var f_vert := 1.0
	if y > 0.95:
		var h_above := y - 0.95
		var tumble := 0.036 + 0.014 * smoothstep(2.0, 13.0, z)
		f_vert = maxf(0.60, 1.0 - tumble * pow(h_above, 1.15))
	return 4.45 * f_long * f_vert

# Height of the walkable deck under (x, z), aware of current vertical level cur_y for multi-tier decks
func deck_height(x: float, z: float, cur_y := 2.95) -> float:
	if model_id == "galleon_16c":
		return _galleon_deck_height(x, z, cur_y)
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

func _galleon_deck_height(x: float, z: float, cur_y: float) -> float:
	if z < -13.1 or z > 13.1:
		return -INF
	# Masts keep-out
	for mast in [-8.8, -1.2, 6.7]:
		if Vector2(x, z - mast).length() < 0.56:
			return -INF

	# --- LEVEL 1: CARGO HOLD (y = -2.15) & HOLD <-> GUN DECK LADDER/STAIR (z = -4.35..-2.85) ---
	if cur_y < -0.55:
		if absf(x) <= 0.62 and z >= -4.45 and z <= -2.75:
			return lerpf(-2.15, 0.45, clampf((z + 4.35) / 1.50, 0.0, 1.0))
		if z >= -9.2 and z <= 10.0:
			var w_h := galleon_half_beam(z, -1.55) - 0.62
			if absf(x) <= w_h:
				return -2.15
		return -INF

	# --- LEVEL 2: LOWER GUN DECK (y = 0.45) ---
	if cur_y < 1.85:
		# Descend Hold ladder through GUN_HATCH cutout
		if absf(x) <= 0.62 and z >= -4.45 and z <= -2.75:
			return lerpf(-2.15, 0.45, clampf((z + 4.35) / 1.50, 0.0, 1.0))
		# Ascend Companionway stairs to Main Deck (z = 0.95..3.05)
		if absf(x) <= 0.72 and z >= 0.85 and z <= 3.15:
			return lerpf(0.45, 2.95, clampf((z - 0.95) / 2.10, 0.0, 1.0))
		if z >= -11.2 and z <= 11.4:
			var w_g := galleon_half_beam(z, 0.75) - 1.05
			if absf(x) <= w_g:
				return 0.45
		return -INF

	# --- LEVEL 5: POOP DECK (y = 7.05) & QUARTER -> POOP STAIRCASE (z = 7.95..9.62) ---
	if cur_y >= 5.25:
		if z >= 9.6 and z <= 13.0:
			var w_p := galleon_half_beam(z, 7.05) - 0.40
			if absf(x) <= w_p:
				return 7.05
			return -INF
		if absf(x) < 0.75 and z >= 7.95 and z < 9.6:
			return lerpf(5.55, 7.05, (z - 7.95) / 1.65)

	# --- LEVEL 4: QUARTERDECK (HELM, y = 5.55) ---
	if cur_y >= 4.45 and z >= 4.2 and z < 9.6:
		# Keep-out around the helm wheel pedestal & binnacle (at z = 5.05)
		if absf(x) < 0.68 and z >= 4.55 and z <= 5.45:
			return -INF
		var w_q := galleon_half_beam(z, 5.55) - 0.35
		if absf(x) <= w_q:
			return 5.55
		return -INF

	# Twin Port & Starboard staircases connecting Main Deck (2.95) <-> Quarterdeck (5.55)
	if absf(x) >= 1.95 and absf(x) <= 2.85 and z >= 1.55 and z <= 4.25:
		return lerpf(2.95, 5.55, clampf((z - 1.55) / 2.65, 0.0, 1.0))

	# --- LEVEL 3B: CAPTAIN'S GREAT CABIN INTERIOR (y = 3.05, below Quarterdeck) ---
	if cur_y < 4.45 and z >= 4.2 and z <= 12.2:
		# Doorway bulkhead at z = 4.2..4.55 allows passing cleanly through center double doors (|x| < 1.15)
		if z < 4.55 and absf(x) > 1.15:
			return -INF
		# Keep-out around the central Nautical Map Table (z = 7.85..9.85)
		if absf(x) < 0.62 and z >= 7.85 and z <= 9.85:
			return -INF
		var w_c := galleon_half_beam(z, 3.05) - 0.65
		if absf(x) <= w_c:
			return 3.05
		return -INF

	# Main Deck -> Forecastle centerline staircase (z = -7.85..-5.65, |x| < 0.85)
	if absf(x) < 0.85 and z >= -7.85 and z <= -5.65:
		return lerpf(4.85, 2.95, (z + 7.85) / 2.20)

	# --- LEVEL 4B: RAISED FORECASTLE DECK (bow, y = 4.85) ---
	if z < -7.8:
		# Keep-out around the Forecastle Capstan (at z = -10.85)
		if Vector2(x, z + 10.85).length() < 0.88:
			return -INF
		var w_f := galleon_half_beam(z, 4.85) - 0.45
		if absf(x) <= w_f:
			return 4.85
		return -INF

	# --- LEVEL 3A: MAIN WEATHER DECK (waist, y = 2.95) & COMPANIONWAY DOWN TO GUN DECK ---
	# Side guardrails of the companionway stairwell keep you from stepping off the sides
	if cur_y > 2.2 and z >= 0.85 and z <= 2.85 and absf(x) > 0.72 and absf(x) < 0.98:
		return -INF
	if absf(x) <= 0.72 and z >= 0.85 and z <= 3.15:
		return lerpf(0.45, 2.95, clampf((z - 0.95) / 2.10, 0.0, 1.0))
	var w_m := galleon_half_beam(z, 2.95) - 0.58
	if absf(x) <= w_m:
		return 2.95
	return -INF
