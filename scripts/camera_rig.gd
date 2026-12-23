extends Node3D
# Follow & 1st-Person Captain View camera with smooth brass spyglass zoom, dynamic FOV, and impact shake.

var walking := false
var first_person := false
var spyglass := false
var ads := false
var gunner_look := Callable()
var _yaw := 0.65
var _pitch := -0.48
var _fp_yaw := 0.0
var _fp_pitch := -0.05
var _distance := 42.0
var _walk_distance := 11.0
var _spy_fwd := 29.0
var _spy_up := 9.2
var _fov := 70.0
var _spy_blend := 0.0
var _ads_blend := 0.0
var _shake := 0.0
var _sway_t := 0.0
var _camera := Camera3D.new()

func _ready() -> void:
	_camera.far = 2200.0
	_camera.near = 0.08
	_camera.fov = _fov
	add_child(_camera)

func toggle_first_person(reset_forward := true) -> bool:
	first_person = not first_person
	if first_person and reset_forward:
		_fp_yaw = 0.0
		_fp_pitch = -0.06
	return first_person

func set_ship_profile(sp: Dictionary) -> void:
	_spy_fwd = float(sp.get("spy_fwd", 24.0))
	_spy_up = float(sp.get("spy_up", 7.4))
	_distance = clampf(float(sp.get("cam_dist", 34.0)), 18.0, 90.0)

func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # touch screens are handled by touch.gd
	if event is InputEventMouseMotion:
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if captured or (event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)):
			look(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0)

func look(drag: Vector2) -> void:
	if gunner_look.is_valid():
		gunner_look.call(drag)
		return
	var sens := 0.40 if spyglass else (0.50 if ads else (0.72 if first_person else 1.0))
	if first_person:
		_fp_yaw -= drag.x * 0.0045 * sens
		_fp_pitch = clampf(_fp_pitch - drag.y * 0.004 * sens, -1.28, 1.32)
	else:
		_yaw -= drag.x * 0.005 * sens
		var max_p := 0.35 if spyglass else -0.08
		_pitch = clampf(_pitch - drag.y * 0.004 * sens, -1.2, max_p)

func zoom(steps: float) -> void:
	if spyglass or first_person:
		return
	if walking:
		_walk_distance = clampf(_walk_distance + steps * 1.5, 5.0, 30.0)
	else:
		_distance = clampf(_distance + steps * 3.0, 18.0, 95.0)

func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)

func step(delta: float, speed_ratio: float) -> void:
	_sway_t += delta
	_shake = maxf(_shake - delta * 2.4, 0.0)
	_spy_blend = move_toward(_spy_blend, 1.0 if spyglass else 0.0, delta * 5.0)
	_ads_blend = move_toward(_ads_blend, 1.0 if (ads and not spyglass) else 0.0, delta * 7.5)
	var base_fov := 76.0 if first_person else (lerpf(70.0, 77.0, clampf(speed_ratio, 0.0, 1.0)) if not walking else 68.0)
	var target_fov := lerpf(lerpf(base_fov, 45.0, _ads_blend), 21.0, _spy_blend)
	_fov = lerpf(_fov, target_fov, 1.0 - exp(-10.0 * delta))
	_camera.fov = _fov

# 1st-Person Cannon Gunner View: peers straight over the iron barrel out the open gunport!
func follow_gunner(eye_world: Vector3, view_basis: Basis) -> void:
	var jolt := Basis.from_euler(Vector3(
		sin(_sway_t * 47.0) * _shake * 0.025,
		cos(_sway_t * 39.0) * _shake * 0.020,
		sin(_sway_t * 53.0) * _shake * 0.026
	), EULER_ORDER_YXZ)
	global_position = eye_world
	global_basis = view_basis * jolt
	_camera.position = Vector3.ZERO

# 1st-Person Captain View: rides ship pitch/roll cleanly when aboard (basis_ref), or level world ashore!
func follow_first_person(eye_world: Vector3, basis_ref: Basis, walk_bob := 0.0) -> void:
	var sway_x := sin(_sway_t * 1.4) * 0.006 * _spy_blend
	var sway_y := cos(_sway_t * 1.1) * 0.008 * _spy_blend
	var jolt := Vector3(
		sin(_sway_t * 47.0) * _shake * 0.022,
		cos(_sway_t * 39.0) * _shake * 0.018,
		sin(_sway_t * 53.0) * _shake * 0.024,
	)
	var local_rot := Basis.from_euler(Vector3(_fp_pitch + sway_x + jolt.x, _fp_yaw + sway_y + jolt.y, jolt.z), EULER_ORDER_YXZ)
	var view_basis := basis_ref.orthonormalized() * local_rot
	global_position = eye_world + basis_ref.y.normalized() * walk_bob
	global_basis = view_basis
	_camera.position = Vector3.ZERO

# 3rd-Person Follow View: look at a point, turned relative to the ship
func follow(point: Vector3, heading: float) -> void:
	var view_yaw := heading + _yaw
	var look_fwd := Vector3(-sin(view_yaw), 0.0, -cos(view_yaw))
	# When peering through the spyglass aboard ship, step cleanly clear of bowsprit, masts, and sails!
	var spy_offset := (Vector3(0, _spy_up, 0) + look_fwd * _spy_fwd) * _spy_blend if not walking else Vector3(0, 0.45, 0) * _spy_blend
	position = point + spy_offset
	var sway_x := sin(_sway_t * 1.4) * 0.008 * _spy_blend
	var sway_y := cos(_sway_t * 1.1) * 0.011 * _spy_blend
	var jolt := Vector3(
		sin(_sway_t * 47.0) * _shake * 0.028,
		cos(_sway_t * 39.0) * _shake * 0.024,
		sin(_sway_t * 53.0) * _shake * 0.032,
	)
	var pitch_now := lerpf(_pitch, clampf(_pitch, -0.45, 0.35), _spy_blend)
	rotation = Vector3(pitch_now + sway_x + jolt.x, view_yaw + sway_y + jolt.y, jolt.z)
	var normal_dist := _walk_distance if walking else _distance
	var dist := lerpf(normal_dist, 0.2, _spy_blend)
	_camera.position = Vector3(0, 0, dist)

func yaw() -> float:
	return _fp_yaw if first_person else _yaw

func spy_blend() -> float:
	return _spy_blend

func aim_ray() -> Array:
	return [_camera.global_position, -_camera.global_basis.z.normalized()]

# On land: look from higher up and move closer when a hill is in the way (3rd-person only)
func keep_clear(height_at: Callable) -> void:
	if spyglass or first_person:
		return
	rotation.x = minf(rotation.x, -0.45)
	var full := _camera.position.z
	for i in range(1, 13):
		var p := to_global(Vector3(0, 0, full * i / 12.0))
		if height_at.call(p.x, p.z) + 1.0 > p.y:
			_camera.position.z = maxf(full * (i - 1) / 12.0, 2.5)
			return
