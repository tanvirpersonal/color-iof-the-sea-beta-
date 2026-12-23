extends Node3D
# Low banks of fog that drift across the sea around the ship when the weather is misty.

const COUNT := 18
const SPAN := 260.0  # the banks wrap round inside a square this wide

var _mat := ShaderMaterial.new()
var _at: Array[Vector2] = []

func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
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

func update(delta: float, around: Vector3, wind: Vector3, fog: float, color: Color) -> void:
	visible = fog > 0.04
	if not visible:
		return
	_mat.set_shader_parameter("amount", fog * 0.6)
	_mat.set_shader_parameter("color", color.lightened(0.08))
	var i := 0
	for node in get_children():
		_at[i] += Vector2(wind.x, wind.z).normalized() * delta * 2.5
		var x := around.x + wrapf(_at[i].x - around.x, -SPAN / 2.0, SPAN / 2.0)
		var z := around.z + wrapf(_at[i].y - around.z, -SPAN / 2.0, SPAN / 2.0)
		node.position = Vector3(x, 0.0, z)
		i += 1
