extends Node3D
# Low banks of fog that drift across the sea around the ship when the weather is misty.

const COUNT := 18
const SPAN := 260.0  # the banks wrap round inside a square this wide

var _mat := ShaderMaterial.new()
var _at: Array[Vector2] = []
var _active_count := 12

func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var texture := NoiseTexture2D.new()
	texture.width = 192
	texture.height = 192
	texture.noise = noise
	texture.seamless = true
	_mat.shader = preload("res://shaders/fog_bank.gdshader")
	_mat.set_shader_parameter("noise", texture)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in COUNT:
		var quad := QuadMesh.new()
		quad.size = Vector2(rng.randf_range(55.0, 100.0), rng.randf_range(9.0, 18.0))
		quad.center_offset = Vector3(0, quad.size.y * 0.36, 0)
		quad.material = _mat
		var node := MeshInstance3D.new()
		node.mesh = quad
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 60.0
		add_child(node)
		_at.append(Vector2(rng.randf(), rng.randf()) * SPAN)

func set_bank_count(n: int) -> void:
	_active_count = clampi(n, 4, COUNT)
	var idx := 0
	for node in get_children():
		(node as Node3D).visible = idx < _active_count
		idx += 1

func update(delta: float, around: Vector3, wind: Vector3, fog: float, color: Color) -> void:
	visible = fog > 0.04
	if not visible:
		return
	_mat.set_shader_parameter("amount", fog * 0.6)
	_mat.set_shader_parameter("color", color.lightened(0.08))
	var w_step := Vector2(wind.x, wind.z).normalized() * delta * 2.5
	var i := 0
	for node in get_children():
		var nd := node as Node3D
		if i >= _active_count:
			nd.visible = false
			i += 1
			continue
		nd.visible = true
		_at[i] += w_step
		var x := around.x + wrapf(_at[i].x - around.x, -SPAN / 2.0, SPAN / 2.0)
		var z := around.z + wrapf(_at[i].y - around.z, -SPAN / 2.0, SPAN / 2.0)
		nd.position = Vector3(x, 0.0, z)
		i += 1
