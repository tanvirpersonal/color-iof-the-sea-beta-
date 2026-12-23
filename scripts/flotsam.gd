extends Node3D
# Drifting message bottles, rum casks, and salvage timber crates bobbing on the open sea.

const CELL := 220.0
const RANGE := 2
const FLOTSAM_SCENE := preload("res://models/flotsam.glb")

const BOTTLE_NOTES := [
	"\"Follow the trade winds north of Port Haven when the stars clear — gold sleeps under red flags.\"",
	"\"Three nights of fog, then a rainbow split the clouds. We buried the chest beneath twin palms.\"",
	"\"Keep half-sail in a squall, friend. A steady helm outlives a greedy canvas.\"",
	"\"The ancient sea-temples hum loudest under a bright moon. Their golden idols never tarnish.\"",
	"\"Saw a great whale breach off Coral Reef — brought us fair winds for seven leagues!\"",
	"\"A sloop dances through shallows, but a galleon laughs at the heaviest gale.\"",
	"\"Left repair timber lashed to this cask for whoever sails these waters next. Fair seas!\"",
	"\"Cartographer's note: chart your pins carefully, for the currents bend even the truest keel.\"",
]

signal collected(id: String, kind: String, message: String, gold: int, heal: float, want_map: bool, note: String)

var _items := {}  # Vector2i -> Dictionary {node, pos, id, kind, seed}
var _center := Vector2i(999999, 999999)

func update(delta: float, time: float, ship: Node3D, islands: Node, collected_ids: Dictionary) -> void:
	var c := Vector2i(floori(ship.position.x / CELL), floori(ship.position.z / CELL))
	if c != _center:
		_center = c
		for key in _items.keys():
			if absi(key.x - c.x) > RANGE or absi(key.y - c.y) > RANGE:
				if _items[key].node:
					_items[key].node.queue_free()
				_items.erase(key)
		for x in range(c.x - RANGE, c.x + RANGE + 1):
			for y in range(c.y - RANGE, c.y + RANGE + 1):
				var key := Vector2i(x, y)
				if not _items.has(key):
					_maybe_spawn(key, islands, collected_ids)

	for key in _items.keys():
		var item: Dictionary = _items[key]
		if item.node == null:
			continue
		var node: Node3D = item.node
		var p: Vector3 = item.pos
		var h := Waves.height(p.x, p.z, time)
		var hx := Waves.height(p.x + 1.2, p.z, time)
		var hz := Waves.height(p.x, p.z + 1.2, time)
		node.position = Vector3(p.x, h - 0.08, p.z)
		node.rotation = Vector3(atan2(hz - h, 1.2) * 0.55, item.yaw + sin(time * 0.4 + item.phase) * 0.25, atan2(h - hx, 1.2) * 0.55)
		# Auto-scoop when the ship sails right beside the salvage crate!
		if delta > 0.0 and Vector2(p.x - ship.position.x, p.z - ship.position.z).length() < 13.5:
			_pickup(key)

func nearby_prompt(ship: Node3D) -> Dictionary:
	for key in _items:
		var item: Dictionary = _items[key]
		if item.node == null:
			continue
		if Vector2(item.pos.x - ship.position.x, item.pos.z - ship.position.z).length() < 24.0:
			return {"key": key, "item": item}
	return {}

func scoop(key: Vector2i) -> void:
	if _items.has(key) and _items[key].node != null:
		_pickup(key)

func _pickup(key: Vector2i) -> void:
	var item: Dictionary = _items[key]
	if item.node:
		item.node.queue_free()
		item.node = null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 91
	var roll := rng.randf()
	var id: String = item.id
	if roll < 0.36:
		var note: String = BOTTLE_NOTES[absi(hash(key)) % BOTTLE_NOTES.size()]
		var gold := rng.randi_range(35, 65)
		collected.emit(id, "bottle", "Message bottle hauled aboard! +%d gold" % gold, gold, 0.0, true, note)
	elif roll < 0.70:
		var gold := rng.randi_range(20, 40)
		collected.emit(id, "timber", "Salvage timber & supplies! +25 hull, +%d gold" % gold, gold, 25.0, false, "")
	else:
		var gold := rng.randi_range(50, 90)
		collected.emit(id, "cargo", "Floating treasure cask recovered! +%d gold" % gold, gold, 0.0, false, "")

func _maybe_spawn(key: Vector2i, islands: Node, collected_ids: Dictionary) -> void:
	var id := "flotsam_%d_%d" % [key.x, key.y]
	if collected_ids.has(id):
		_items[key] = {"node": null}
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ 0x5f3759df
	if rng.randf() > 0.42:
		_items[key] = {"node": null}
		return
	var pos := Vector3((key.x + rng.randf_range(0.18, 0.82)) * CELL, 0.0, (key.y + rng.randf_range(0.18, 0.82)) * CELL)
	# Keep clear of any island landmass
	var ic := Vector2i(floori(pos.x / islands.CELL), floori(pos.z / islands.CELL))
	for ox in range(-1, 2):
		for oz in range(-1, 2):
			var info: Dictionary = islands.info(ic + Vector2i(ox, oz))
			if not info.is_empty() and info.kind != "derelict":
				if Vector2(pos.x - info.pos.x, pos.z - info.pos.z).length() < info.radius + 32.0:
					_items[key] = {"node": null}
					return
	var node := FLOTSAM_SCENE.instantiate() as Node3D
	node.scale = Vector3.ONE * 1.25
	add_child(node)
	_items[key] = {
		"node": node,
		"pos": pos,
		"id": id,
		"yaw": rng.randf() * TAU,
		"phase": rng.randf() * TAU,
	}

func reset_all() -> void:
	for item in _items.values():
		if item.get("node"):
			item.node.queue_free()
	_items.clear()
	_center = Vector2i(999999, 999999)
