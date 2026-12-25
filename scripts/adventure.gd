extends Node
# Discoveries, treasure, going ashore, spyglass sightings, flotsam, optional Port Haven voyages,
# ship customization, Captain's Log, interactive Sea Chart waypoints, and saving.

var main: Node
var game := Game.new()
var ashore := false
var landing := Vector3.ZERO
var island := {}  # info of the island we are on
var _boat := Node3D.new()
var _clock := 0.0
var _last_pos := Vector3.ZERO
var _spy_target_id := ""
var _spy_progress := 0.0
var _hull_warned := false

var _walk_finds: Node3D

func setup(owner_node: Node) -> void:
	main = owner_node
	main.add_child(_boat)
	_boat.add_child(preload("res://models/rowboat.glb").instantiate())
	_boat.visible = false
	get_tree().auto_accept_quit = false
	get_tree().quit_on_go_back = false
	var continued := game.load_game()
	var d := game.data
	var ship = main._ship
	ship.position = Vector3(d.pos[0], 0, d.pos[1])
	_last_pos = ship.position
	ship.heading = d.heading
	ship.sail = d.sail
	ship.anchored = d.anchored
	if d.weather >= 0.0:
		main._weather.hold(d.weather)
	Nature.clock = d.clock
	apply_ship()
	main._ui.chart_pin_set.connect(set_waypoint)
	main._ui.chart_pin_clear.connect(clear_waypoint)
	main._ui.say("Welcome back, Captain." if continued else
		"Explore the sea. Port Haven's lighthouse shines north-east.")

func apply_ship() -> void:
	var stats: Dictionary = Game.SHIPS[game.data.ship]
	var ship = main._ship
	var model_id := str(game.data.get("ship_model", "galleon_16c"))
	if not ShipModel.MODELS.has(model_id):
		model_id = "galleon_16c"
	var theme_id := str(game.data.get("theme", "ivory"))
	ship.swap_model(model_id, game.data.ship, theme_id)
	var sp: Dictionary = ship.model.spec()
	ship.max_speed = stats.speed * (1.0 + 0.1 * game.level("sails"))
	ship.turn_rate = stats.turn * (1.0 + 0.15 * game.level("rudder"))
	ship.roll_factor = stats.roll
	ship.body.scale = Vector3.ONE * stats.size * float(sp.base_scale)
	main._camera.set_ship_profile(sp)
	if not ashore:
		main._player.scale = Vector3.ONE / ship.body.scale.x
		if main._station == "helm":
			main._stand_at("helm")
		else:
			var h: float = ship.model.deck_height(main._player.position.x, main._player.position.z, main._player.position.y)
			if h < -1000.0:
				main._stand_at("sails")
			else:
				main._player.position.y = h
	game.data.hp = minf(game.data.hp, game.max_hull())
	main._trim_shadows(ship)

func set_ship_model(model_id: String) -> void:
	if not ShipModel.MODELS.has(model_id):
		return
	game.data.ship_model = model_id
	apply_ship()
	main._ambience.bell()
	main._ui.say("Ship swapped: " + ShipModel.MODELS[model_id].name)
	save()

func quick_swap_model() -> void:
	var cur := str(game.data.get("ship_model", "galleon_16c"))
	var next := "classic" if cur == "galleon_16c" else "galleon_16c"
	set_ship_model(next)

func open_ship_swap(from_port := false) -> void:
	var d := game.data
	var cur_model := str(d.get("ship_model", "galleon_16c"))
	var free_swap := bool(d.get("swap_mode", true))
	var options := [["— 3D Ship Model (swap anytime) —", null, false]]
	for mid in ShipModel.MODELS:
		var m: Dictionary = ShipModel.MODELS[mid]
		var tag := "  [Active]" if cur_model == mid else "  (Switch)"
		options.append([m.name + tag, func():
			set_ship_model(mid)
			open_ship_swap(from_port), cur_model != mid])
	options.append(["— Vessel Handling Class —", null, false])
	options.append(["Free-Swap Fleet Mode: " + ("ON (swap classes anywhere)" if free_swap else "OFF (buy at Port Haven)"), func():
		d.swap_mode = not free_swap
		save()
		open_ship_swap(from_port), true])
	for cid in Game.SHIPS:
		var st: Dictionary = Game.SHIPS[cid]
		var can_use: bool = free_swap or d.owned.has(cid)
		var ctag := "  [Active]" if d.ship == cid else ("  (Swap now)" if can_use else "  (Buy at Port Haven)")
		options.append([st.name + ctag, func():
			var share: float = d.hp / game.max_hull()
			d.ship = cid
			d.hp = game.max_hull() * share
			apply_ship()
			main._ambience.bell()
			main._ui.say("Class swapped: " + st.name)
			save()
			open_ship_swap(from_port), d.ship != cid and can_use])
	options.append(["Back to " + ("Port Haven" if from_port else "Pause Menu"), open_port if from_port else open_pause, true])
	main._ui.menu("Swap Ship Mode", options, "Active Model: %s   ·   Hotkey: B (instant swap) / V (this menu)" % ShipModel.MODELS[cur_model].name)

func save() -> void:
	var ship = main._ship
	var d := game.data
	d.pos = [ship.position.x, ship.position.z]
	d.heading = ship.heading
	d.sail = ship.sail
	d.anchored = ship.anchored
	d.clock = Nature.clock
	d.weather = -1.0 if main._weather.is_auto() else main._weather.target()
	game.save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		save()  # Android may close the app without warning
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and main:
		main._press(KEY_ESCAPE)

func update(delta: float, crash: float) -> void:
	var ship = main._ship
	var d := game.data
	# Track nautical distance sailed
	if delta > 0.0 and not ashore:
		var moved := Vector2(ship.position.x - _last_pos.x, ship.position.z - _last_pos.z).length()
		if moved < 60.0:
			d.stats["distance"] = float(d.stats.get("distance", 0.0)) + moved
	_last_pos = ship.position

	# Storms strain the hull when too much sail is up; rocks do too
	var damage := 0.0
	if main._weather.storm > 0.75 and ship.sail > 0.6 and not ship.anchored:
		damage += delta * 1.5
	if crash > 4.0:
		damage += crash * 0.7
		main._camera.add_shake(clampf(crash / 14.0, 0.25, 0.85))
		if not Game.CREATIVE:
			main._ui.say("Crunch! The hull is damaged.")
	if Game.CREATIVE:
		game.refill()
	elif damage > 0.0:
		d.hp = maxf(d.hp - damage, 0.0)
	ship.damaged = d.hp <= 0.0
	if ship.damaged and not _hull_warned:
		_hull_warned = true
		main._ui.say("Hull battered! Return to Port Haven or salvage floating timber.")
	elif not ship.damaged:
		_hull_warned = false

	_discover()
	_check_waypoint()
	_mark_trail()
	_check_mission(delta)
	_clock += delta
	if _clock > 10.0:
		_clock = 0.0
		save()

func on_flotsam_collected(id: String, _kind: String, message: String, gold: int, heal: float, want_map: bool, note: String) -> void:
	game.data.flotsam[id] = true
	game.earn(gold)
	var extra := ""
	if heal > 0.0:
		game.data.hp = minf(game.data.hp + heal, game.max_hull())
		if main._kingdom:
			main._kingdom.add_resources(6, 0, 2)
			extra += " (+6 Wood, +2 Iron)"
	if note != "":
		game.data.stats["bottles"] = int(game.data.stats.get("bottles", 0)) + 1
		if not game.data.notes.has(note):
			game.data.notes.append(note)
	if want_map:
		var mapped := _new_map()
		if mapped != "":
			extra = " Treasure map to %s!" % mapped
	main._ambience.fanfare()
	main._ui.say(message + extra)
	save()

# Spyglass identification: look at distant islands, ghost ships, or whales/dolphins to chart them!
func update_spyglass(delta: float) -> void:
	if not main._camera.spyglass:
		_spy_target_id = ""
		_spy_progress = 0.0
		main._hud.set_spyglass_target({})
		return
	var ray: Array = main._camera.aim_ray()
	var origin: Vector3 = ray[0]
	var dir: Vector3 = ray[1]

	var best := {}
	var best_ang := 0.14  # ~8 deg cone

	# Check islands & ghost ships up to 6 cells (~1.6 km) away!
	for data in nearby(6):
		var target_pos: Vector3 = data.pos + Vector3(0, maxf(float(data.get("peak", 6.0)) * 0.45, 5.0), 0)
		var to := target_pos - origin
		var dist := to.length()
		if dist < 15.0 or dist > 2100.0:
			continue
		var ang := acos(clampf(dir.dot(to / dist), -1.0, 1.0))
		if ang < best_ang:
			best_ang = ang
			var id := Game.key_text(data.key)
			var known: bool = game.data.found.has(id) or data.kind == "port"
			var sub_map := {"port": "Harbour & Lighthouse", "treasure": "Treasure Island", "ruins": "Ancient Ruins",
				"wreck": "Beached Shipwreck", "derelict": "Drifting Ghost Ship", "island": "Tropical Island"}
			best = {"id": id, "name": data.name if known else "Uncharted Horizon", "real_name": data.name,
				"subtitle": sub_map.get(data.kind, "Island") if known else "Hold steady to chart",
				"dist": dist, "discovered": known, "kind": "place", "data": data}

	# Check live whales & dolphin pods!
	for w in main._wildlife.active_targets():
		var to: Vector3 = w.pos - origin
		var dist := to.length()
		if dist < 8.0 or dist > 900.0:
			continue
		var ang := acos(clampf(dir.dot(to / dist), -1.0, 1.0))
		if ang < best_ang + 0.04:
			best_ang = ang
			var known: bool = game.data.wildlife.has(w.id)
			best = {"id": w.id, "name": w.name, "real_name": w.name,
				"subtitle": "Logged Wildlife" if known else "Marine Wildlife",
				"dist": dist, "discovered": known, "kind": "wildlife", "data": w}

	if best.is_empty():
		_spy_target_id = ""
		_spy_progress = 0.0
		main._hud.set_spyglass_target({})
		return

	if not best.discovered:
		if _spy_target_id == best.id:
			_spy_progress = minf(_spy_progress + delta / 0.7, 1.0)
			if _spy_progress >= 1.0:
				if best.kind == "place":
					_record_discovery(best.data, true)
				else:
					game.data.wildlife[best.id] = best.real_name
					game.earn(35)
					main._ambience.fanfare()
					main._ui.say("Wildlife logged: %s! (+35 gold)" % best.real_name)
					save()
				best.discovered = true
				best.name = best.real_name
		else:
			_spy_target_id = best.id
			_spy_progress = 0.0
	else:
		_spy_progress = 1.0
	best["progress"] = _spy_progress
	main._hud.set_spyglass_target(best)

# Remembers the route, one point every 30 metres
func _mark_trail() -> void:
	var here := Vector2(main._ship.position.x, main._ship.position.z)
	var t: Array = game.data.trail
	if t.is_empty() or here.distance_to(Vector2(t[-1][0], t[-1][1])) > 30.0:
		t.append([here.x, here.y])
		if t.size() > 350:
			t.pop_front()

func _distance(point: Vector3) -> float:
	var ship = main._ship
	return Vector2(point.x - ship.position.x, point.z - ship.position.z).length()

# Cells near the ship that hold something
func nearby(reach: int) -> Array:
	var out := []
	var c := Vector2i(floori(main._ship.position.x / main._islands.CELL), floori(main._ship.position.z / main._islands.CELL))
	for x in range(c.x - reach, c.x + reach + 1):
		for y in range(c.y - reach, c.y + reach + 1):
			var data: Dictionary = main._islands.info(Vector2i(x, y))
			if not data.is_empty():
				out.append(data)
	return out

func _record_discovery(data: Dictionary, via_spyglass := false) -> void:
	var id := Game.key_text(data.key)
	if game.data.found.has(id):
		return
	game.data.found[id] = data.name
	var reward := 0 if data.kind == "port" else (25 if via_spyglass else 20)
	game.earn(reward)
	main._ambience.fanfare()
	var prefix := "Charted via spyglass: " if via_spyglass else "Discovered: "
	main._ui.say("%s%s%s" % [prefix, data.name, "  (+%d gold)" % reward if reward else ""])
	save()

func _discover() -> void:
	for data in nearby(1):
		var id := Game.key_text(data.key)
		if not game.data.found.has(id) and _distance(data.pos) < data.radius + 135.0:
			_record_discovery(data, false)

# ---- custom chart waypoints ----

func set_waypoint(world_pos: Vector2) -> void:
	var label := "Pinned Course"
	var snap_pos := world_pos
	var best_d := 1e9
	# Snap neatly onto the closest known island if clicked near one
	for data in nearby(5):
		var id := Game.key_text(data.key)
		var known: bool = game.data.found.has(id) or game.data.maps.has(id) or data.kind == "port"
		if known:
			var d := Vector2(data.pos.x, data.pos.z).distance_to(world_pos)
			if d < maxf(float(data.radius) + 35.0, 80.0) and d < best_d:
				best_d = d
				snap_pos = Vector2(data.pos.x, data.pos.z)
				label = data.name
	game.data.waypoint = [snap_pos.x, snap_pos.y, label]
	main._ambience.spyglass_click(true)
	save()
	open_chart(false)

func clear_waypoint() -> void:
	if not game.data.waypoint.is_empty():
		game.data.waypoint = []
		main._ambience.spyglass_click(false)
		save()
		open_chart(false)

func _check_waypoint() -> void:
	var wp: Array = game.data.waypoint
	if wp.size() < 2:
		return
	var dist := Vector2(float(wp[0]) - main._ship.position.x, float(wp[1]) - main._ship.position.z).length()
	if dist < 65.0:
		var wp_name: String = str(wp[2]) if wp.size() >= 3 else "your waypoint"
		game.data.waypoint = []
		main._ambience.bell()
		main._ui.say("Arrived at %s!" % wp_name)
		save()

# ---- going ashore ----

func can_land() -> Dictionary:
	var best := {}
	var best_d := 1e9
	for data in nearby(1):
		if data.kind != "derelict":
			var d := _distance(data.pos)
			if d < data.radius * 1.25 + 50.0 and d < best_d:
				best_d = d
				best = data
	return best

func go_ashore() -> void:
	island = can_land()
	if island.is_empty() or not main._ship.anchored:
		return
	var away: Vector3 = main._ship.position - island.pos
	var dir := Vector2(away.x, away.z).normalized()
	landing = main._islands.beach(island, dir)
	if island.kind != "island":
		# Row around to a beach a short walk from the sight, with a clear path and safe clearance
		var sight: Vector3 = main._islands.spot(island, 1.0, maxf(3.0, island.radius * 0.15))
		var toward := Vector2(sight.x - island.pos.x, sight.z - island.pos.z).normalized()
		var min_clear := 13.5 if island.kind == "port" else 6.5
		for turn in [0.22, -0.22, 0.38, -0.38, 0.55, -0.55, 0.72, -0.72, 0.0]:
			dir = toward.rotated(turn)
			var cand: Vector3 = main._islands.beach(island, dir)
			if cand.distance_to(sight) >= min_clear and main._islands.walkable(island, cand, sight):
				landing = cand
				break
	ashore = true
	var player = main._player
	player.get_parent().remove_child(player)
	main.add_child(player)
	player.position = landing
	var inland_yaw := atan2(dir.x, dir.y)  # faces (-dir.x, -dir.y), straight inland
	player.rotation.y = inland_yaw
	player.scale = Vector3.ONE
	player.reset_motion()
	main._camera.snap_behind(landing + Vector3(0, 1.54, 0), inland_yaw, 0.0)
	_boat.position = landing + Vector3(dir.x, 0, dir.y) * 2.5
	_boat.position.y = 0.0
	_boat.rotation.y = atan2(dir.x, dir.y)
	_boat.visible = true
	_explore().start(island, game.data, landing, ground)
	if main._combat_ground:
		main._combat_ground.spawn_island_garrison(island)
	if main._kingdom:
		main._kingdom.spawn_friendly_guards(island)
	if island.kind == "port":
		main._ambience.bell()

func _explore() -> Node3D:
	if not _walk_finds:
		_walk_finds = preload("res://scripts/explore.gd").new()
		main.add_child(_walk_finds)
	return _walk_finds

func explore_status() -> String:
	return _explore().status() if _walk_finds else ""

# Called every frame ashore
func explore(delta: float) -> String:
	var found: String = _explore().update(delta, main._player.position, game)
	if found != "":
		main._ui.say(found)
		if found.begins_with("Summit") or found.begins_with("All coins"):
			main._ambience.fanfare()
		else:
			main._ambience.coin()
		save()
	return _explore().status()

func board() -> void:
	ashore = false
	_boat.visible = false
	_explore().stop()
	if main._combat_ground:
		main._combat_ground.clear_garrison()
	if main._kingdom:
		main._kingdom.exit_build_mode()
		main._kingdom.clear_guards()
	main._station = ""
	var player = main._player
	player.get_parent().remove_child(player)
	main._ship.body.add_child(player)
	player.scale = Vector3.ONE / main._ship.body.scale.x
	main._stand_at("gangway")
	player.rotation.y = 0.0
	player.reset_motion()
	main._camera.snap_behind(player.global_position + Vector3(0, 1.54, 0), 0.0, main._ship.heading)

func ground(x: float, z: float) -> float:
	var h: float = main._islands.height(island, x - island.pos.x, z - island.pos.z)
	if main._islands.blocked(island, x, z) and Vector2(x - landing.x, z - landing.z).length() > 3.0:
		return INF  # a tree or a boulder stands here
	return h if h > -0.52 else -INF

func terrain(x: float, z: float) -> float:
	return main._islands.height(island, x - island.pos.x, z - island.pos.z)

# Returns [prompt, callable] for whatever is in reach on land
func land_action() -> Array:
	if main._kingdom:
		var k_act: Array = main._kingdom.nearby_kingdom_action()
		if not k_act.is_empty():
			return k_act
	var p: Vector3 = main._player.position
	var back := ["E: row back to the ship", board] if p.distance_to(landing) < 4.5 else []
	if island.kind == "island":
		return back
	var sight: Vector3 = main._islands.spot(island, 1.0, maxf(3.0, island.radius * 0.15))
	# An unopened sight wins over the boat
	if p.distance_to(sight) > 5.5:
		return back
	if island.kind == "port":
		return ["E: talk to the harbour master", open_port]
	if game.data.looted.has(Game.key_text(island.key)):
		return back
	var verb: String = {"treasure": "open the chest", "ruins": "claim the golden idol", "wreck": "search the shipwreck"}[island.kind]
	return ["E: " + verb, loot.bind(island)]

# ---- treasure ----

func loot(data: Dictionary) -> void:
	var id := Game.key_text(data.key)
	if game.data.looted.has(id):
		return
	game.data.looted[id] = true
	var gold: int = {"treasure": 100, "ruins": 60, "wreck": 40, "derelict": 50}[data.kind]
	var text: String = data.name + ": "
	if game.data.maps.has(id):
		game.data.maps.erase(id)
		gold += 250
		text += "the treasure from your map! "
	if data.kind == "ruins":
		var relic: String = "%s Sun Idol" % data.name
		game.data.relics.append(relic)
		text += "claimed the %s. " % relic
	if data.kind == "wreck" or data.kind == "derelict":
		var target_name := _new_map()
		if target_name != "":
			text += "An old map marks treasure on %s. " % target_name
	game.earn(gold)
	main._ambience.fanfare()
	main._ui.say(text + "+%d gold" % gold)
	save()

# Marks an unopened treasure island on the chart and returns its name
func _new_map() -> String:
	var choices := nearby(6).filter(func(c):
		var id := Game.key_text(c.key)
		return c.kind == "treasure" and not game.data.looted.has(id) and not game.data.maps.has(id))
	if choices.is_empty():
		return ""
	var pick: Dictionary = choices.pick_random()
	game.data.maps.append(Game.key_text(pick.key))
	return pick.name

func derelict_in_reach() -> Dictionary:
	for data in nearby(1):
		if data.kind == "derelict" and _distance(data.pos) < 30.0 and not game.data.looted.has(Game.key_text(data.key)):
			return data
	return {}

# ---- optional harbour voyages ----

func open_missions() -> void:
	if not game.data.mission.is_empty():
		main._ui.menu("Active Voyage", [
			["Destination: " + mission_text(), null, false],
			["Abandon this voyage", func():
				end_mission()
				open_port(), true],
			["Back to Port Haven", open_port, true],
		])
		return
	var targets := nearby(5).filter(func(c): return c.kind != "derelict" and c.kind != "port" and _distance(c.pos) > 360.0)
	targets.shuffle()
	var options := []
	for i in mini(3, targets.size()):
		var type: String = ["delivery", "race", "storm"][i]
		var data: Dictionary = targets[i]
		var reward := int(_distance(data.pos) / 7.0 * [1.0, 1.5, 2.8][i])
		var label: String = ["Delivery: anchor at %s", "Timed run: race to %s", "Storm run: brave a gale to %s"][i] % data.name
		options.append(["%s  (%d gold)" % [label, reward], start_mission.bind(type, data, reward), true])
	options.append(["Back to Port Haven", open_port, true])
	main._ui.menu("Harbour Voyages (Optional)", options, "Relaxed sailing contracts for extra coin.")

func start_mission(type: String, data: Dictionary, reward: int) -> void:
	game.data.mission = {"type": type, "key": Game.key_text(data.key), "name": data.name,
		"reward": reward, "time": _distance(data.pos) / 6.5 + 35.0}
	if type == "storm":
		main._weather.hold(1.0)
	main._ambience.bell()
	main._ui.say("Voyage set: %s (+%d gold)" % [data.name, reward])
	main._ui.close()
	save()

func end_mission() -> void:
	if game.data.mission.get("type") == "storm":
		main._weather.release()
	game.data.mission = {}
	save()

func target() -> Dictionary:
	if game.data.mission.is_empty():
		return {}
	return main._islands.info(Game.text_key(game.data.mission.key))

func mission_text() -> String:
	var m: Dictionary = game.data.mission
	if m.is_empty():
		return ""
	var data := target()
	var to: Vector3 = data.pos - main._ship.position
	var angle := rad_to_deg(angle_difference(main._ship.heading, atan2(-to.x, -to.z)))
	var side := "ahead" if absf(angle) < 12.0 else ("%d° left" % int(angle) if angle > 0 else "%d° right" % int(-angle))
	var extra := "  (%ds left)" % int(m.time) if m.type == "race" else ""
	return "%s, %d m, %s%s" % [m.name, int(_distance(data.pos)), side, extra]

func _check_mission(delta: float) -> void:
	var m: Dictionary = game.data.mission
	if m.is_empty():
		return
	var data := target()
	if m.type == "race":
		m.time -= delta
		if m.time <= 0.0:
			main._ui.say("Too slow! The race to %s is lost." % m.name)
			end_mission()
			return
	var near: bool = _distance(data.pos) < data.radius * 1.2 + 65.0
	if near and (m.type != "delivery" or main._ship.anchored):
		game.earn(int(m.reward))
		game.data.stats["voyages"] = int(game.data.stats.get("voyages", 0)) + 1
		main._ambience.fanfare()
		main._ui.say("Voyage complete! +%d gold" % int(m.reward))
		end_mission()

# ---- Port Haven Harbour Master ----

func open_port() -> void:
	var d := game.data
	var gold := int(d.gold)
	var repair := int(ceil((game.max_hull() - d.hp) * 0.5))
	var options := [
		["Repair hull (%d/%d HP) — %d gold" % [roundi(d.hp), roundi(game.max_hull()), repair], func():
			if game.spend(repair):
				d.hp = game.max_hull()
				main._ship.reset_damage_state()
				main._ambience.bell()
				main._ui.say("Hull repaired and breaches sealed!")
			_refresh_port(), (repair > 0 or main._ship.breaches > 0) and gold >= repair],
		["Restock War Supplies (Planks, Rifle Shot & Bandages) — 30 gold", func():
			if game.spend(30):
				d["planks"] = maxi(int(d.get("planks", 0)), 12)
				d["ammo_rifle"] = maxi(int(d.get("ammo_rifle", 0)), 24)
				d["bandages"] = maxi(int(d.get("bandages", 0)), 5)
				d["player_hp"] = 100.0
				main._ambience.coin()
				main._ui.say("Magazine & medicine chest fully stocked!")
			_refresh_port(), gold >= 30],
		["Kingdom Building Supplies (+30 Wood, +20 Stone, +10 Iron) — 75 gold", func():
			if game.spend(75):
				if main._kingdom:
					main._kingdom.add_resources(30, 20, 10)
				main._ambience.coin()
				main._ui.say("Loaded timber, cut stone & iron ingots aboard!")
			_refresh_port(), gold >= 75],
		["Shipyard & Hull Upgrades", open_shipyard, true],
		["Swap Ship Model / Fleet (V)", open_ship_swap.bind(true), true],
		["Sail & Hull Painter (Themes)", open_painter, true],
		["Harbour Voyages" + (" (Active)" if not d.mission.is_empty() else " (Optional)"), open_missions, true],
		["Buy Treasure Map (120 gold)", func():
			if game.spend(120):
				var picked := _new_map()
				if picked != "":
					main._ambience.fanfare()
					main._ui.say("Chart updated: treasure marked on %s!" % picked)
					save()
				else:
					game.earn(120)
					main._ui.say("All nearby treasure islands are already charted!")
			open_port(), gold >= 120],
		["Captain's Log & Relics (%d relics)" % d.relics.size(), open_log.bind(true), true],
	]
	main._ui.menu("Port Haven Harbour Master", options, "Gold: %d   ·   Vessel: %s" % [gold, Game.SHIPS[d.ship].name])

func open_shipyard() -> void:
	var d := game.data
	var gold := int(d.gold)
	var options := []
	for name in Game.UPGRADES:
		var lvl := game.level(name)
		var price := game.upgrade_price(name)
		var label: String = "%s  [%d/3]" % [Game.UPGRADES[name], lvl]
		options.append([label + ("  (Max)" if lvl >= 3 else "  —  %d gold" % price), buy_upgrade.bind(name), lvl < 3 and gold >= price])
	for id in Game.SHIPS:
		var stats: Dictionary = Game.SHIPS[id]
		var owned: bool = d.owned.has(id)
		var label: String = stats.name + ("  (Sailing)" if d.ship == id else "  (Owned — Switch)" if owned else "  —  %d gold" % stats.price)
		options.append([label, buy_ship.bind(id), d.ship != id and (owned or gold >= stats.price)])
	options.append(["Back to Port Haven", open_port, true])
	main._ui.menu("Port Haven Shipyard", options, "Gold: %d" % gold)

func open_painter() -> void:
	var d := game.data
	var gold := int(d.gold)
	var owned: Array = d.get("themes_owned", ["ivory"])
	var active: String = str(d.get("theme", "ivory"))
	var options := []
	for tid in ShipModel.THEMES:
		var t: Dictionary = ShipModel.THEMES[tid]
		var has_it: bool = owned.has(tid)
		var tag := "  (Equipped)" if active == tid else ("  (Owned — Apply)" if has_it else "  —  %d gold" % t.price)
		options.append([t.name + tag, buy_theme.bind(tid), active != tid and (has_it or gold >= t.price)])
	options.append(["Back to Port Haven", open_port, true])
	main._ui.menu("Sail & Hull Painter", options, "Gold: %d   ·   Customize your ship's sails, hull, and lanterns" % gold)

func buy_theme(tid: String) -> void:
	var owned: Array = game.data.get("themes_owned", ["ivory"])
	if not owned.has(tid):
		var price: int = ShipModel.THEMES[tid].price
		if not game.spend(price):
			return
		owned.append(tid)
		game.data.themes_owned = owned
	game.data.theme = tid
	apply_ship()
	main._ambience.fanfare()
	save()
	open_painter()

func _refresh_port() -> void:
	save()
	open_port()

func buy_upgrade(name: String) -> void:
	if game.level(name) < 3 and game.spend(game.upgrade_price(name)):
		game.data.upgrades[name] = game.level(name) + 1
		if name == "hull":
			game.data.hp += 30.0
		apply_ship()
		main._ambience.fanfare()
		save()
	open_shipyard()

func buy_ship(id: String) -> void:
	if not game.data.owned.has(id):
		if not game.spend(Game.SHIPS[id].price):
			return
		game.data.owned.append(id)
	var share: float = game.data.hp / game.max_hull()
	game.data.ship = id
	game.data.hp = game.max_hull() * share
	apply_ship()
	main._ambience.bell()
	save()
	open_shipyard()

# ---- Captain's Log, Sea Chart, Pause, Graphics & Audio ----

func open_log(from_port := false) -> void:
	var d := game.data
	var nm := float(d.stats.get("distance", 0.0)) / 1852.0
	var options := [
		["Distance sailed: %.2f nautical miles   ·   Voyages completed: %d" % [nm, int(d.stats.get("voyages", 0))], null, false],
		["Islands charted: %d   ·   Summits conquered: %d   ·   Treasure maps: %d" % [d.found.size(), d.summits.size(), d.maps.size()], null, false],
		["Enemy ships sunk: %d   ·   Island raiders defeated: %d" % [int(d.stats.get("ships_sunk", 0)), int(d.stats.get("raiders_defeated", 0))], null, false],
		["Kingdoms founded: %d   ·   Stronghold structures built: %d" % [(d.get("kingdoms", {}) as Dictionary).size(), int(d.stats.get("structures_built", 0))], null, false],
		["Wildlife logged: %d   ·   Message bottles read: %d" % [d.wildlife.size(), int(d.stats.get("bottles", 0))], null, false],
	]
	if not d.relics.is_empty():
		var relic_names := ", ".join(PackedStringArray(d.relics.slice(0, 6)))
		options.append(["Ancient Relics (%d): %s" % [d.relics.size(), relic_names], null, false])
	else:
		options.append(["Ancient Relics: None yet — seek overgrown temple ruins on distant islands.", null, false])
	if not d.notes.is_empty():
		options.append(["Latest Message in a Bottle:", null, false])
		options.append([str(d.notes[-1]), null, false])
	if from_port:
		options.append(["Back to Port Haven", open_port, true])
	else:
		options.append(["Back to Pause Menu", open_pause, true])
	main._ui.menu("Captain's Log", options, "Gold: %d   ·   Ship: %s" % [int(d.gold), Game.SHIPS[d.ship].name])

func open_chart(reset_view := true) -> void:
	var places := {}
	for data in nearby(4):
		places[Game.key_text(data.key)] = data
	var k_dict: Dictionary = game.data.get("kingdoms", {}) if game.data.get("kingdoms") is Dictionary else {}
	var extra_ids: Array = game.data.found.keys() + game.data.maps + k_dict.keys() + ([game.data.mission.key] if not game.data.mission.is_empty() else [])
	for id in extra_ids:
		places[id] = main._islands.info(Game.text_key(id))
	var mission_key: String = str(game.data.mission.get("key", ""))
	var points := []
	for id in places:
		var data: Dictionary = places[id]
		if data.is_empty():
			continue
		var mapped: bool = game.data.maps.has(id)
		var is_kingdom: bool = k_dict.has(id)
		var is_mission: bool = (id == mission_key and mission_key != "")
		var known: bool = mapped or is_mission or is_kingdom or game.data.found.has(id) or data.kind == "port"
		var note := ""
		if is_kingdom:
			var scnt := ((k_dict[id] as Dictionary).get("structures", []) as Array).size()
			note += " ★ Kingdom (%d)" % scnt
		if game.data.looted.has(id):
			note += " (searched)"
		if game.data.summits.has(id):
			note += " (summit)"
		if game.data.coins.has(id):
			note += " · %d coins" % int(game.data.coins[id])
		var to: Vector3 = data.pos - main._ship.position
		var coast: PackedVector2Array = PackedVector2Array() if data.kind == "derelict" else main._islands.outline(data)
		points.append({"at": Vector2(to.x, to.z), "name": data.name, "kind": data.kind, "known": known,
			"mapped": mapped, "mission": is_mission, "kingdom": is_kingdom, "note": note, "coast": coast})
	main._ui.trail = game.data.trail
	main._ui.ship_at = Vector2(main._ship.position.x, main._ship.position.z)
	main._ui.show_chart(points, main._ship.heading, game.data.waypoint, reset_view)

func open_pause() -> void:
	var d := game.data
	var cur_model := str(d.get("ship_model", "galleon_16c"))
	main._ui.menu("Color of the Sea", [
		["Camera: " + ("Captain View (1st-Person) -> 3rd-Person" if main._camera.first_person else "3rd-Person -> Captain View (1st-Person)") + " (C)", func():
			main.toggle_captain_view()
			main._ui.close(), true],
		["Naval Skirmish: Summon Enemy Corsair Raider", func():
			main._ui.close()
			var e: Dictionary = main._combat_naval.spawn_raider_near(155.0, 0.52)
			if not e.is_empty():
				main._ambience.bell()
				main._ui.say("Battle stations! %s sighted off the starboard bow!" % String(e.name)), not ashore],
		["Pirate Kingdoms & Base Builder (B / N)", func():
			main._kingdom.open_kingdom_menu(), true],
		["Swap Ship Mode (V) — " + ShipModel.MODELS.get(cur_model, ShipModel.MODELS["galleon_16c"]).name, open_ship_swap.bind(false), true],
		["Captain's Log & Relics (J)", open_log.bind(false), true],
		["Sea Chart (M)", func(): open_chart(true), true],
		["Save voyage now", func():
			save()
			main._ui.say("Voyage saved.")
			main._ui.close(), true],
		["Graphics: " + Quality.NAMES[main.quality], open_graphics, true],
		["Audio & Music", open_audio, true],
		["Return to Title Screen", func():
			save()
			get_tree().change_scene_to_file("res://title.tscn"), true],
		["New voyage (erases all progress)", confirm_new_voyage, true],
	], "Gold %d  ·  Charted %d  ·  Relics %d  ·  Maps %d" % [int(d.gold), d.found.size(), d.relics.size(), d.maps.size()])

func open_graphics() -> void:
	var options := []
	var rec := Quality.detect_level()
	for level in Quality.NAMES.size():
		var tag := "  (Current)" if level == main.quality else ("  (Recommended)" if level == rec else "")
		options.append(["Preset: " + Quality.NAMES[level] + tag, func():
			main.set_quality(level)
			Quality.save_level(level, true)
			open_graphics(), level != main.quality])
	var auto_on := bool(main.gfx_opts.get("auto_scale", true))
	options.append(["Dynamic 3D Resolution: " + ("On (Smooth FPS)" if auto_on else "Off (Fixed)"), func():
		main.gfx_opts["auto_scale"] = not auto_on
		main.apply_gfx_options()
		Quality.save_options(main.gfx_opts)
		open_graphics(), true])
	var cap := int(main.gfx_opts.get("fps_cap", 0))
	var cap_label := "30 FPS (Battery Saver)" if cap == 30 else ("60 FPS" if cap == 60 else "Uncapped")
	options.append(["Frame Rate Limit: " + cap_label, func():
		var next_cap := 60 if cap == 30 else (0 if cap == 60 else 30)
		main.gfx_opts["fps_cap"] = next_cap
		main.apply_gfx_options()
		Quality.save_options(main.gfx_opts)
		open_graphics(), true])
	options.append(["FPS & Draw Stats Overlay: " + ("On" if main._hud._stats else "Off"), func():
		main._hud._stats = not main._hud._stats
		open_graphics(), true])
	options.append(["Back", open_pause, true])
	var sc_pct := roundi(main.get_viewport().scaling_3d_scale * 100.0)
	main._ui.menu("Graphics & Android Performance", options,
		"%s  ·  %d%% 3D Scale  ·  GPU: %s" % [Quality.NAMES[main.quality], sc_pct, RenderingServer.get_video_adapter_name().left(28)])

func open_audio() -> void:
	var cfg: Dictionary = main._ambience.audio_cfg
	var step_vol := func(key: String):
		var v := float(cfg[key]) + 0.25
		if v > 1.05:
			v = 0.0
		cfg[key] = v
		main._ambience.apply_audio(cfg)
		Quality.save_audio(cfg)
		open_audio()
	var toggle_mute := func():
		cfg["muted"] = not bool(cfg["muted"])
		main._ambience.apply_audio(cfg)
		Quality.save_audio(cfg)
		open_audio()
	main._ui.menu("Audio & Music", [
		["Sound: " + ("Muted" if cfg.muted else "On"), toggle_mute, true],
		["Master Volume: %d%%" % roundi(float(cfg.master) * 100.0), step_vol.bind("master"), true],
		["Sea Shanty Music: %d%%" % roundi(float(cfg.music) * 100.0), step_vol.bind("music"), true],
		["Back", open_pause, true],
	])

func confirm_new_voyage() -> void:
	main._ui.menu("Erase all progress and start again?", [
		["Yes, erase everything and start fresh", func():
			game.erase()
			get_tree().change_scene_to_file("res://main.tscn"), true],
		["Cancel", open_pause, true],
	])
