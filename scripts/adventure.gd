extends Node
# Discoveries, treasure, going ashore, missions, the port and saving.

const MISSIONS := false  # the game is about exploring for now

var main: Node
var game := Game.new()
var ashore := false
var landing := Vector3.ZERO
var island := {}  # info of the island we are on
var _boat := Node3D.new()
var _clock := 0.0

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
	ship.heading = d.heading
	ship.sail = d.sail
	ship.anchored = d.anchored
	if d.weather >= 0.0:
		main._weather.hold(d.weather)
	Nature.clock = d.clock
	apply_ship()
	if not MISSIONS and not d.mission.is_empty():
		end_mission()  # left over from an older save
	main._ui.say("Welcome back, Captain." if continued else
		"Explore the sea. Port Haven lies to the north-east.")

func apply_ship() -> void:
	var stats: Dictionary = Game.SHIPS[game.data.ship]
	var ship = main._ship
	ship.max_speed = stats.speed * (1.0 + 0.1 * game.level("sails"))
	ship.turn_rate = stats.turn * (1.0 + 0.15 * game.level("rudder"))
	ship.roll_factor = stats.roll
	ship.body.scale = Vector3.ONE * stats.size * 1.35
	main._player.scale = Vector3.ONE / stats.size
	game.data.hp = minf(game.data.hp, game.max_hull())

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
	# Storms strain the hull when too much sail is up; rocks do too
	var damage := 0.0
	if main._weather.storm > 0.75 and ship.sail > 0.6 and not ship.anchored:
		damage += delta * 1.5
	if crash > 4.0:
		damage += crash * 0.7  # ships are faster now, so each knot hurts less
		main._ui.say("Crunch! The hull is damaged.")
	if damage > 0.0:
		d.hp = maxf(d.hp - damage, 0.0)
	ship.damaged = d.hp <= 0.0
	_discover()
	_mark_trail()
	_check_mission(delta)
	_clock += delta
	if _clock > 10.0:
		_clock = 0.0
		save()

# Remembers the route, one point every 30 metres
func _mark_trail() -> void:
	var here := Vector2(main._ship.position.x, main._ship.position.z)
	var t: Array = game.data.trail
	if t.is_empty() or here.distance_to(Vector2(t[-1][0], t[-1][1])) > 30.0:
		t.append([here.x, here.y])
		if t.size() > 300:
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

func _discover() -> void:
	for data in nearby(1):
		var id := Game.key_text(data.key)
		if not game.data.found.has(id) and _distance(data.pos) < data.radius + 90.0:
			game.data.found[id] = data.name
			var reward := 0 if data.kind == "port" else 20
			game.earn(reward)
			main._ui.say("Discovered: %s%s" % [data.name, "  (+%d gold)" % reward if reward else ""])
			save()

# ---- going ashore ----

func can_land() -> Dictionary:
	for data in nearby(1):
		if data.kind != "derelict" and _distance(data.pos) < data.radius * 1.2 + 45.0:
			return data
	return {}

func go_ashore() -> void:
	island = can_land()
	if island.is_empty() or not main._ship.anchored:
		return
	var away: Vector3 = main._ship.position - island.pos
	var dir := Vector2(away.x, away.z).normalized()
	landing = main._islands.beach(island, dir)
	if island.kind != "island":
		# Row around to a beach a short walk from the sight, with a clear path to it
		var sight: Vector3 = main._islands.spot(island, 1.0, maxf(3.0, island.radius * 0.15))
		var toward := Vector2(sight.x - island.pos.x, sight.z - island.pos.z).normalized()
		for turn in [0.7, -0.7, 0.4, -0.4, 0.2, 0.0]:
			dir = toward.rotated(turn)
			landing = main._islands.beach(island, dir)
			if main._islands.walkable(island, landing, sight):
				break
	ashore = true
	var player = main._player
	player.get_parent().remove_child(player)
	main.add_child(player)
	player.position = landing
	player.scale = Vector3.ONE
	_boat.position = landing + Vector3(dir.x, 0, dir.y) * 2.5
	_boat.position.y = 0.0
	_boat.rotation.y = atan2(dir.x, dir.y)
	_boat.visible = true
	_explore().start(island, game.data, landing, ground)

func _explore() -> Node3D:
	if not _walk_finds:
		_walk_finds = preload("res://scripts/explore.gd").new()
		main.add_child(_walk_finds)
	return _walk_finds

# Called every frame ashore
func explore(delta: float) -> String:
	var found: String = _explore().update(delta, main._player.position, game)
	if found != "":
		main._ui.say(found)
		main._ambience.coin()
		save()
	return _explore().status()

func board() -> void:
	ashore = false
	_boat.visible = false
	_explore().stop()
	main._station = ""
	var player = main._player
	player.get_parent().remove_child(player)
	main._ship.body.add_child(player)
	player.scale = Vector3.ONE / Game.SHIPS[game.data.ship].size
	main._stand_at("gangway")

func ground(x: float, z: float) -> float:
	var h: float = main._islands.height(island, x - island.pos.x, z - island.pos.z)
	if main._islands.blocked(island, x, z) and Vector2(x - landing.x, z - landing.z).length() > 3.0:
		return INF  # a tree or a boulder stands here
	return h if h > -0.2 else -INF

func terrain(x: float, z: float) -> float:
	return main._islands.height(island, x - island.pos.x, z - island.pos.z)

# Returns [prompt, callable] for whatever is in reach on land
func land_action() -> Array:
	var p: Vector3 = main._player.position
	var back := ["E: row back to the ship", board] if p.distance_to(landing) < 4.0 else []
	if island.kind == "island":
		return back
	var sight: Vector3 = main._islands.spot(island, 1.0, maxf(3.0, island.radius * 0.15))
	# An unopened sight wins over the boat
	if p.distance_to(sight) > 4.5:
		return back
	if island.kind == "port":
		return ["E: talk to the harbour master", open_port]
	if game.data.looted.has(Game.key_text(island.key)):
		return back
	var verb: String = {"treasure": "open the chest", "ruins": "search the ruins", "wreck": "search the wreck"}[island.kind]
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
		var relic: String = "%s idol" % data.name
		game.data.relics.append(relic)
		text += "you found the %s. " % relic
	if data.kind == "wreck" or data.kind == "derelict":
		var target := _new_map()
		if target != "":
			text += "An old map marks treasure on %s. " % target
	game.earn(gold)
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

# ---- missions ----

func open_missions() -> void:
	if not game.data.mission.is_empty():
		main._ui.menu("Current voyage: " + mission_text(), [["Give up this voyage", func():
			end_mission()
			main._ui.close(), true]])
		return
	var targets := nearby(5).filter(func(c): return c.kind != "derelict" and _distance(c.pos) > 400.0)
	targets.shuffle()
	var options := []
	for i in mini(3, targets.size()):
		var type: String = ["delivery", "race", "storm"][i]
		var data: Dictionary = targets[i]
		var reward := int(_distance(data.pos) / 8.0 * [1.0, 1.5, 3.0][i])
		var label: String = ["Delivery: anchor at %s", "Timed run: race to %s", "Storm run: reach %s in a storm"][i] % data.name
		options.append(["%s  (%d gold)" % [label, reward], start_mission.bind(type, data, reward), true])
	main._ui.menu("Chart table: voyages (optional)", options)

func start_mission(type: String, data: Dictionary, reward: int) -> void:
	game.data.mission = {"type": type, "key": Game.key_text(data.key), "name": data.name,
		"reward": reward, "time": _distance(data.pos) / 7.0 + 30.0}
	if type == "storm":
		main._weather.hold(1.0)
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

# Points the way to the closest place not yet discovered
func lookout_text() -> String:
	var best := {}
	for data in nearby(3):
		if not game.data.found.has(Game.key_text(data.key)) and (best.is_empty() or _distance(data.pos) < _distance(best.pos)):
			best = data
	var text := "Discovered: %d" % game.data.found.size()
	if best.is_empty():
		return text
	return "%s   Lookout: something %d m, %s" % [text, int(_distance(best.pos)), _bearing(best.pos)]

# Direction relative to the bow
func _bearing(point: Vector3) -> String:
	var to: Vector3 = point - main._ship.position
	var angle := rad_to_deg(angle_difference(main._ship.heading, atan2(-to.x, -to.z)))
	if absf(angle) < 12.0:
		return "ahead"
	return "%d° left" % int(angle) if angle > 0 else "%d° right" % int(-angle)

func mission_text() -> String:
	var m: Dictionary = game.data.mission
	if m.is_empty():
		return ""
	var data := target()
	var to: Vector3 = data.pos - main._ship.position
	# Angle relative to the bow: positive means turn left
	var angle := rad_to_deg(angle_difference(main._ship.heading, atan2(-to.x, -to.z)))
	var side := "ahead" if absf(angle) < 12.0 else ("%d° left" % int(angle) if angle > 0 else "%d° right" % int(-angle))
	var extra := "  %ds left" % int(m.time) if m.type == "race" else ""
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
	var near: bool = _distance(data.pos) < data.radius * 1.2 + 60.0
	if near and (m.type != "delivery" or main._ship.anchored):
		game.earn(int(m.reward))
		main._ui.say("Voyage complete! +%d gold" % int(m.reward))
		end_mission()

# ---- port ----

func open_port() -> void:
	var d := game.data
	var gold := int(d.gold)
	var repair := int(ceil((game.max_hull() - d.hp) * 0.5))
	var options := [["Repair hull (%d gold)" % repair, func():
		if game.spend(repair):
			d.hp = game.max_hull()
		_refresh_port(), repair > 0 and gold >= repair]]
	for name in Game.UPGRADES:
		var level := game.level(name)
		var price := game.upgrade_price(name)
		var label: String = "%s  [%d/3]" % [Game.UPGRADES[name], level]
		options.append([label + ("" if level >= 3 else "  %d gold" % price), buy_upgrade.bind(name), level < 3 and gold >= price])
	for id in Game.SHIPS:
		var stats: Dictionary = Game.SHIPS[id]
		var owned: bool = d.owned.has(id)
		var label: String = stats.name + ("  (sailing)" if d.ship == id else "  (owned)" if owned else "  %d gold" % stats.price)
		options.append([label, buy_ship.bind(id), d.ship != id and (owned or gold >= stats.price)])
	main._ui.menu("Port Haven shipyard   |   Gold: %d" % gold, options)

func _refresh_port() -> void:
	save()
	open_port()

func buy_upgrade(name: String) -> void:
	if game.level(name) < 3 and game.spend(game.upgrade_price(name)):
		game.data.upgrades[name] = game.level(name) + 1
		if name == "hull":
			game.data.hp += 30.0
		apply_ship()
	_refresh_port()

func buy_ship(id: String) -> void:
	if not game.data.owned.has(id):
		if not game.spend(Game.SHIPS[id].price):
			return
		game.data.owned.append(id)
	# Damage carries over in proportion
	var share: float = game.data.hp / game.max_hull()
	game.data.ship = id
	game.data.hp = game.max_hull() * share
	apply_ship()
	_refresh_port()

# ---- chart and pause ----

func open_chart() -> void:
	var places := {}
	for data in nearby(3):
		places[Game.key_text(data.key)] = data
	# Far places stay on the chart once found, mapped or part of a voyage
	for id in game.data.found.keys() + game.data.maps + ([game.data.mission.key] if not game.data.mission.is_empty() else []):
		places[id] = main._islands.info(Game.text_key(id))
	var points := []
	for id in places:
		var data: Dictionary = places[id]
		var mapped: bool = game.data.maps.has(id)
		var known: bool = mapped or game.data.found.has(id) or data.kind == "port"
		var note := ""
		if game.data.looted.has(id):
			note += " (searched)"
		if game.data.summits.has(id):
			note += " (summit)"
		if game.data.coins.has(id):
			note += " %d coins" % int(game.data.coins[id])
		var to: Vector3 = data.pos - main._ship.position
		var coast: PackedVector2Array = PackedVector2Array() if data.kind == "derelict" else main._islands.outline(data)
		points.append({"at": Vector2(to.x, to.z), "name": data.name, "kind": data.kind, "known": known,
			"mapped": mapped, "note": note, "coast": coast})
	main._ui.trail = game.data.trail
	main._ui.ship_at = Vector2(main._ship.position.x, main._ship.position.z)
	main._ui.show_chart(points, main._ship.heading)

func open_pause() -> void:
	var d := game.data
	main._ui.menu("Gold %d  |  Discoveries %d  |  Relics %d  |  Treasure maps %d" % [int(d.gold), d.found.size(), d.relics.size(), d.maps.size()], [
		["Save now", func():
			save()
			main._ui.close(), true],
		["Graphics: " + Quality.NAMES[main.quality], open_graphics, true],
		["New voyage (erases all progress)", confirm_new_voyage, true]])

func open_graphics() -> void:
	var options := []
	for level in Quality.NAMES.size():
		options.append([Quality.NAMES[level], func():
			main.set_quality(level)
			Quality.save_level(level)
			open_graphics(), level != main.quality])
	main._ui.menu("Graphics: " + Quality.NAMES[main.quality], options)

func confirm_new_voyage() -> void:
	main._ui.menu("Erase all progress and start again?", [["Yes, erase everything", func():
		game.erase()
		get_tree().reload_current_scene(), true]])
