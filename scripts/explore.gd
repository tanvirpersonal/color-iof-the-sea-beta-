extends Node3D
# Things to find while walking an island: gold coins and a flag on the highest reachable ground.

const CELL := 2.5

var _coins: Array[Node3D] = []
var _flag: Node3D
var _id := ""
var _total := 0
var _spin := 0.0

# Flood fill from the beach, so everything placed can really be walked to
func _reachable(ground: Callable, start: Vector3, centre: Vector3, radius: float) -> Array[Vector3]:
	var seen := {Vector2i.ZERO: true}
	var open: Array = [[Vector2i.ZERO, start]]
	var out: Array[Vector3] = []
	var i := 0
	while i < open.size():
		var cell: Vector2i = open[i][0]
		var from: Vector3 = open[i][1]
		i += 1
		out.append(from)
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if seen.has(next):
				continue
			var x := start.x + next.x * CELL
			var z := start.z + next.y * CELL
			if Vector2(x - centre.x, z - centre.z).length() > radius * 1.5:
				continue
			var h: float = ground.call(x, z)
			if h > -0.2 and h - from.y < CELL * 1.6 and from.y - h < 2.0:
				seen[next] = true
				open.append([next, Vector3(x, h, z)])
	return out

func start(island: Dictionary, save: Dictionary, landing: Vector3, ground: Callable) -> void:
	stop()
	_id = Game.key_text(island.key)
	var places := _reachable(ground, landing, island.pos, island.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(island.key) + 21
	_total = clampi(int(island.radius / 7.0), 5, 12)
	for n in _total - int(save.coins.get(_id, 0)):
		var p: Vector3 = places[rng.randi() % places.size()]
		var coin := Node3D.new()
		coin.position = p + Vector3(0, 0.8, 0)
		add_child(coin)
		var disc := MeshKit.add(coin, MeshKit.cylinder(0.45, 0.45, 0.1, 14), Color(1.0, 0.75, 0.1), Vector3.ZERO, Vector3(90, 0, 0))
		var shine := StandardMaterial3D.new()
		shine.albedo_color = Color(1.0, 0.75, 0.1)
		shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc.material_override = shine
		_coins.append(coin)
	if not save.summits.has(_id):
		var top := landing
		for p in places:
			if p.y > top.y:
				top = p
		_flag = Node3D.new()
		_flag.position = top
		add_child(_flag)
		MeshKit.add(_flag, MeshKit.cylinder(0.08, 0.1, 6.0), Color(0.25, 0.14, 0.06), Vector3(0, 3, 0))
		MeshKit.add(_flag, MeshKit.box(Vector3(2.0, 1.2, 0.08)), Color(0.8, 0.08, 0.05), Vector3(1.05, 5.3, 0))

func stop() -> void:
	for c in get_children():
		c.queue_free()
	_coins.clear()
	_flag = null

# Returns a message when something is picked up, else ""
func update(delta: float, player: Vector3, game: Game) -> String:
	_spin += delta * 3.0
	var message := ""
	for coin in _coins.duplicate():
		coin.rotation.y = _spin
		if Vector2(coin.position.x - player.x, coin.position.z - player.z).length() < 1.6:
			_coins.erase(coin)
			coin.queue_free()
			game.data.coins[_id] = int(game.data.coins.get(_id, 0)) + 1
			game.earn(5)
			message = "Coin! +5 gold"
			if _coins.is_empty():
				game.earn(40)
				message = "All coins found! +45 gold"
	if _flag and _flag.position.distance_to(player) < 2.5:
		game.data.summits[_id] = true
		game.earn(50)
		_flag.queue_free()
		_flag = null
		message = "You reached the summit! +50 gold"
	return message

func status() -> String:
	return "Coins %d/%d%s" % [_total - _coins.size(), _total, "  ·  Climb to the red flag" if _flag else "  ·  Summit reached"]
