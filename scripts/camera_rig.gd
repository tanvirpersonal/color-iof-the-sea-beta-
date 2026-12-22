extends Node3D
# Follow camera. Drag with mouse to look around, wheel to zoom.

var walking := false
var _yaw := 0.65
var _pitch := -0.48
var _distance := 34.0
var _walk_distance := 11.0
var _camera := Camera3D.new()

func _ready() -> void:
	_camera.far = 1500.0
	add_child(_camera)

func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # touch screens are handled by touch.gd
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		look(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0)

func look(drag: Vector2) -> void:
	_yaw -= drag.x * 0.005
	_pitch = clampf(_pitch - drag.y * 0.004, -1.2, -0.08)

func zoom(steps: float) -> void:
	if walking:
		_walk_distance = clampf(_walk_distance + steps * 1.5, 5.0, 30.0)
	else:
		_distance = clampf(_distance + steps * 3.0, 16.0, 80.0)

# Look at a point, turned relative to the ship
func follow(point: Vector3, heading: float) -> void:
	position = point
	rotation = Vector3(_pitch, heading + _yaw, 0)
	_camera.position = Vector3(0, 0, _walk_distance if walking else _distance)

func yaw() -> float:
	return _yaw

# On land: look from higher up and move closer when a hill is in the way
func keep_clear(height_at: Callable) -> void:
	rotation.x = minf(rotation.x, -0.45)
	var full := _camera.position.z
	for i in range(1, 13):
		var p := to_global(Vector3(0, 0, full * i / 12.0))
		if height_at.call(p.x, p.z) + 1.0 > p.y:
			_camera.position.z = maxf(full * (i - 1) / 12.0, 2.5)
			return
