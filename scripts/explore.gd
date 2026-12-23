extends Node3D
# Things to find while walking an island: gleaming gold coins and a fluttering crimson summit flag.

const CELL := 2.5
const FLAG_SHADER := preload("res://shaders/summit_flag.gdshader")

var _coins: Array[Node3D] = []
var _coin_base_y: Array[float] = []
var _flag: Node3D
var _flag_mat: ShaderMaterial
var _id := ""
var _total := 0
var _spin := 0.0

# Flood fill from the beach, so everything placed can really be walked to
func _reachable(ground: Callable, start: Vector3, centre: Vector3, radius: float) -> Array[Vector3]:
	var cell_sz := clampf(radius / 26.0, 2.5, 6.5)
	var seen := {Vector2i.ZERO: true}
	var open: Array = [[Vector2i.ZERO, start]]
	var out: Array[Vector3] = []
	var i := 0
	while i < open.size() and out.size() < 1800:
		var cell: Vector2i = open[i][0]
		var from: Vector3 = open[i][1]
		i += 1
		out.append(from)
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if seen.has(next):
				continue
			var x := start.x + next.x * cell_sz
			var z := start.z + next.y * cell_sz
			if Vector2(x - centre.x, z - centre.z).length() > radius * 1.45:
				continue
			var h: float = ground.call(x, z)
			if h > -0.2 and h - from.y < cell_sz * 1.6 and from.y - h < 2.8:
				seen[next] = true
				open.append([next, Vector3(x, h, z)])
	return out

func start(island: Dictionary, save: Dictionary, landing: Vector3, ground: Callable) -> void:
	stop()
	_id = Game.key_text(island.key)
	var places := _reachable(ground, landing, island.pos, island.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(island.key) + 21
	_total = clampi(int(island.radius / 14.0), 7, 14)

	var coin_mat := StandardMaterial3D.new()
	coin_mat.albedo_color = Color(1.0, 0.78, 0.16)
	coin_mat.metallic = 0.88
	coin_mat.roughness = 0.22
	coin_mat.emission_enabled = true
	coin_mat.emission = Color(1.0, 0.72, 0.14)
	coin_mat.emission_energy_multiplier = 0.75

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.85, 0.56, 0.08)
	rim_mat.metallic = 0.9
	rim_mat.roughness = 0.3

	for n in _total - int(save.coins.get(_id, 0)):
		var p: Vector3 = places[rng.randi() % places.size()]
		var coin := Node3D.new()
		coin.position = p + Vector3(0, 0.95, 0)
		add_child(coin)
		var disc := MeshKit.add(coin, MeshKit.cylinder(0.42, 0.42, 0.09, 16), Color(1.0, 0.75, 0.1), Vector3.ZERO, Vector3(90, 0, 0))
		disc.material_override = coin_mat
		var core := MeshKit.add(coin, MeshKit.cylinder(0.24, 0.24, 0.11, 12), Color(0.85, 0.56, 0.08), Vector3.ZERO, Vector3(90, 0, 0))
		core.material_override = rim_mat
		_coins.append(coin)
		_coin_base_y.append(coin.position.y)

	if not save.summits.has(_id):
		var top := landing
		for p in places:
			if p.y > top.y:
				top = p
		_flag = Node3D.new()
		_flag.position = top
		add_child(_flag)
		MeshKit.add(_flag, MeshKit.cylinder(0.07, 0.11, 6.4, 10), Color(0.25, 0.14, 0.06), Vector3(0, 3.2, 0))
		var finial := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.16
		ball.height = 0.32
		finial.mesh = ball
		finial.material_override = coin_mat
		finial.position = Vector3(0, 6.45, 0)
		_flag.add_child(finial)

		var cloth := PlaneMesh.new()
		cloth.size = Vector2(2.3, 1.35)
		cloth.subdivide_width = 14
		cloth.orientation = PlaneMesh.FACE_Z
		_flag_mat = ShaderMaterial.new()
		_flag_mat.shader = FLAG_SHADER
		var banner := MeshInstance3D.new()
		banner.mesh = cloth
		banner.material_override = _flag_mat
		banner.position = Vector3(1.18, 5.55, 0)
		_flag.add_child(banner)

		var light := OmniLight3D.new()
		light.position = Vector3(0, 5.8, 0)
		light.light_color = Color(1.0, 0.55, 0.25)
		light.light_energy = 1.6
		light.omni_range = 14.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = 32.0
		light.distance_fade_length = 12.0
		light.visible = Nature.night() > 0.1 or Nature.dusk() > 0.15
		_flag.add_child(light)

func stop() -> void:
	for c in get_children():
		c.queue_free()
	_coins.clear()
	_coin_base_y.clear()
	_flag = null
	_flag_mat = null

# Returns a message when something is picked up, else ""
func update(delta: float, player: Vector3, game: Game) -> String:
	_spin += delta * 2.8
	if _flag_mat:
		_flag_mat.set_shader_parameter("wind", Nature.wind_power * 1.4)
	var message := ""
	var i := _coins.size() - 1
	while i >= 0:
		var coin: Node3D = _coins[i]
		coin.rotation.y = _spin + i * 0.7
		coin.position.y = _coin_base_y[i] + sin(_spin * 1.3 + i * 1.1) * 0.16
		if Vector2(coin.position.x - player.x, coin.position.z - player.z).length() < 1.7:
			_coins.remove_at(i)
			_coin_base_y.remove_at(i)
			coin.queue_free()
			game.data.coins[_id] = int(game.data.coins.get(_id, 0)) + 1
			game.earn(5)
			message = "Coin! +5 gold"
			if _coins.is_empty():
				game.earn(40)
				message = "All coins found! +45 gold"
		i -= 1
	if _flag and _flag.position.distance_to(player) < 2.6:
		game.data.summits[_id] = true
		game.earn(50)
		_flag.queue_free()
		_flag = null
		_flag_mat = null
		message = "Summit conquered! +50 gold"
	return message

func status() -> String:
	return "Coins %d/%d  ·  %s" % [_total - _coins.size(), _total, "Climb to the red flag" if _flag else "Summit reached"]

func remaining_coins() -> int:
	return _coins.size()

func total_coins() -> int:
	return _total

func has_summit() -> bool:
	return _flag == null
