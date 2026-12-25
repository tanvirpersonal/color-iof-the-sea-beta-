extends Node3D
# GTA-style 3rd-Person Over-the-Shoulder Follow Camera + 1st-Person Captain View + Gunner View.
# Features: full vertical pitch (look all the way up at sails, palms, towers & sky),
# smooth critically-damped follow, gentle GTA auto-align behind the walking captain,
# over-the-shoulder ADS framing, dynamic sprint FOV, brass spyglass zoom, and obstacle-clear spring arm.

const WALK_MIN_DIST := 2.4
const WALK_MAX_DIST := 12.5
const WALK_DEFAULT_DIST := 4.4
const WALK_DEFAULT_PITCH := -0.15
const WALK_MIN_PITCH := -1.12   # ~ -64 deg (look down from above)
const WALK_MAX_PITCH := 1.05    # ~ +60 deg (look high up at masts, palms, towers, sky)

const SHIP_DEFAULT_PITCH := -0.36
const SHIP_MIN_PITCH := -1.18
const SHIP_MAX_PITCH := 0.56    # ~ +32 deg (look up at ship masts, yards, flags & sky)

const WALK_SHOULDER_X := 0.44   # Subtle GTA right-shoulder framing
const ADS_SHOULDER_X := 0.56    # Tight over-the-shoulder rifle / combat aim (clear of tricorne hat)
const ADS_DIST := 2.05
const AUTO_FOLLOW_DELAY := 1.35 # Seconds after manual mouse/touch orbit before GTA auto-align resumes

var walking := false
var first_person := false
var spyglass := false
var ads := false
var sprinting := false
var gunner_look := Callable()

# Target orbit angles (walking uses its own pitch & yaw so helm <-> deck transitions feel natural)
var _ship_yaw := 0.58
var _ship_pitch := SHIP_DEFAULT_PITCH
var _walk_yaw := 0.0
var _walk_pitch := WALK_DEFAULT_PITCH
var _fp_yaw := 0.0
var _fp_pitch := -0.05

# Boom distances & ship spyglass clearance profile
var _distance := 42.0
var _walk_distance := WALK_DEFAULT_DIST
var _spy_fwd := 29.0
var _spy_up := 9.2

# Smoothed live spring-arm state (world-space pivot & yaw for silky GTA follow)
var _cur_pivot := Vector3.ZERO
var _cur_yaw := 0.58
var _cur_pitch := SHIP_DEFAULT_PITCH
var _cur_dist := 42.0
var _cur_shoulder_x := 0.0
var _cur_heading_ref := 0.0
var _has_pivot := false
var _was_walking := false
var _just_exited_fp := false

# Blends, timers & effects
var _fov := 70.0
var _spy_blend := 0.0
var _ads_blend := 0.0
var _sprint_blend := 0.0
var _shake := 0.0
var _sway_t := 0.0
var _manual_look_timer := 0.0
var _last_delta := 0.016
var _desired_dist := 42.0
var _desired_shoulder := 0.0

var _camera := Camera3D.new()

func _ready() -> void:
	rotation_order = EULER_ORDER_YXZ
	_camera.far = 2200.0
	_camera.near = 0.08
	_camera.fov = _fov
	add_child(_camera)

func toggle_first_person(reset_forward := true) -> bool:
	first_person = not first_person
	if first_person:
		if walking:
			_fp_yaw = _walk_yaw
			_fp_pitch = clampf(_walk_pitch, -1.25, 1.25)
		elif reset_forward:
			_fp_yaw = 0.0
			_fp_pitch = -0.06
	else:
		if walking:
			_walk_yaw = _fp_yaw
			_walk_pitch = clampf(_fp_pitch, WALK_MIN_PITCH, WALK_MAX_PITCH)
			_just_exited_fp = true
		else:
			_cur_dist = maxf(_cur_dist, 12.0)
	return first_person

func set_ship_profile(sp: Dictionary) -> void:
	_spy_fwd = float(sp.get("spy_fwd", 24.0))
	_spy_up = float(sp.get("spy_up", 7.4))
	_distance = clampf(float(sp.get("cam_dist", 34.0)), 18.0, 90.0)
	if not walking and not _has_pivot:
		_cur_dist = _distance

# Instant teleport snap behind the captain (used on landing ashore or boarding ship)
func snap_behind(pivot_world: Vector3, local_yaw: float, heading_ref := 0.0) -> void:
	_walk_yaw = local_yaw
	_walk_pitch = WALK_DEFAULT_PITCH
	_fp_yaw = local_yaw
	_fp_pitch = -0.05
	_cur_heading_ref = heading_ref
	_cur_pivot = pivot_world
	_cur_yaw = heading_ref + local_yaw
	_cur_pitch = WALK_DEFAULT_PITCH
	_cur_dist = _walk_distance
	_cur_shoulder_x = WALK_SHOULDER_X
	_has_pivot = true
	_was_walking = true
	_manual_look_timer = 0.0

# Smooth cinematic transition from helm view to walking on deck
func enter_walk_smooth(local_yaw: float, heading_ref: float) -> void:
	_walk_yaw = local_yaw
	_walk_pitch = WALK_DEFAULT_PITCH
	_cur_heading_ref = heading_ref
	_was_walking = true
	_manual_look_timer = 0.0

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
	if drag.length_squared() > 0.0001:
		_manual_look_timer = AUTO_FOLLOW_DELAY
	var sens := 0.40 if spyglass else (0.48 if ads else (0.72 if first_person else 0.92))
	if first_person:
		_fp_yaw -= drag.x * 0.0045 * sens
		_fp_pitch = clampf(_fp_pitch - drag.y * 0.004 * sens, -1.28, 1.32)
	elif walking:
		_walk_yaw = wrapf(_walk_yaw - drag.x * 0.0048 * sens, -PI, PI)
		var max_p := 0.45 if spyglass else WALK_MAX_PITCH
		var min_p := -0.45 if spyglass else WALK_MIN_PITCH
		_walk_pitch = clampf(_walk_pitch - drag.y * 0.0040 * sens, min_p, max_p)
	else:
		_ship_yaw = wrapf(_ship_yaw - drag.x * 0.0050 * sens, -PI, PI)
		var max_p := 0.45 if spyglass else SHIP_MAX_PITCH
		_ship_pitch = clampf(_ship_pitch - drag.y * 0.0040 * sens, SHIP_MIN_PITCH, max_p)

func zoom(steps: float) -> void:
	if spyglass or first_person:
		return
	if walking:
		_walk_distance = clampf(_walk_distance + steps * 0.75, WALK_MIN_DIST, WALK_MAX_DIST)
	else:
		_distance = clampf(_distance + steps * 3.0, 18.0, 95.0)

func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)

func step(delta: float, speed_ratio: float) -> void:
	_last_delta = clampf(delta, 0.001, 0.1)
	_sway_t += delta
	_shake = maxf(_shake - delta * 2.4, 0.0)
	_manual_look_timer = maxf(_manual_look_timer - delta, 0.0)
	_spy_blend = move_toward(_spy_blend, 1.0 if spyglass else 0.0, delta * 5.0)
	_ads_blend = move_toward(_ads_blend, 1.0 if (ads and not spyglass) else 0.0, delta * 8.5)
	_sprint_blend = move_toward(_sprint_blend, 1.0 if (walking and sprinting and not ads and not spyglass) else 0.0, delta * 5.5)

	var base_fov: float
	if first_person:
		base_fov = 76.0
	elif walking:
		base_fov = lerpf(65.0, 72.0, _sprint_blend)
	else:
		base_fov = lerpf(70.0, 77.0, clampf(speed_ratio, 0.0, 1.0))
	var target_fov := lerpf(lerpf(base_fov, 46.0, _ads_blend), 21.0, _spy_blend)
	_fov = lerpf(_fov, target_fov, 1.0 - exp(-10.0 * delta))
	_camera.fov = _fov

# 1st-Person Cannon Gunner View: peers straight over the iron barrel out the open gunport!
func follow_gunner(eye_world: Vector3, view_basis: Basis) -> void:
	_has_pivot = false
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
	_cur_pivot = eye_world
	_has_pivot = true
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

# GTA-style 3rd-Person Walking Follow Camera (used ashore & while walking ship decks)
func follow_walk(point: Vector3, heading_ref: float, move_input: Vector2, captain_yaw: float, combat_lock := false) -> void:
	var dt := _last_delta
	_cur_heading_ref = heading_ref
	if not _was_walking:
		_was_walking = true
		_walk_yaw = captain_yaw
		_walk_pitch = clampf(_walk_pitch, WALK_MIN_PITCH, WALK_MAX_PITCH)
	if _just_exited_fp:
		_just_exited_fp = false
		_cur_yaw = heading_ref + _walk_yaw
		_cur_pitch = _walk_pitch
		_cur_dist = 1.45

	# GTA Auto-Follow: when steering sideways/diagonally without touching mouse/touch,
	# gently orbit behind the moving captain; never fight manual mouse look or backward walking (S).
	var moving := move_input.length() > 0.12
	if moving and not combat_lock and not spyglass and _manual_look_timer <= 0.0:
		var walking_backward := move_input.y > 0.35 and absf(move_input.x) < 0.25
		if not walking_backward and absf(move_input.x) > 0.10:
			var diff := angle_difference(_walk_yaw, captain_yaw)
			var follow_rate := (1.65 if sprinting else 1.25) * clampf(absf(move_input.x), 0.35, 1.0)
			_walk_yaw = wrapf(_walk_yaw + diff * (1.0 - exp(-follow_rate * dt)), -PI, PI)

	# Upward look subtle pivot lift so tilting high up frames the captain heroically above ground
	var up_t := clampf(_walk_pitch / WALK_MAX_PITCH, 0.0, 1.0)
	var up_lift := 0.34 * up_t * (1.0 - _spy_blend)
	var ads_lift := 0.07 * _ads_blend
	var spy_offset := Vector3(0, 0.22, 0) * _spy_blend
	var target_pivot := point + Vector3(0, up_lift + ads_lift, 0) + spy_offset

	if not _has_pivot or _cur_pivot.distance_squared_to(target_pivot) > 196.0:
		_cur_pivot = target_pivot
		_cur_yaw = heading_ref + _walk_yaw
		_cur_pitch = _walk_pitch
		_cur_dist = _walk_distance
		_cur_shoulder_x = WALK_SHOULDER_X
		_has_pivot = true
	else:
		# Critically-damped GTA follow lag: responsive XZ tracking, silky cushioned Y for hills/deck steps
		var kx := 1.0 - exp(-15.0 * dt)
		var ky := 1.0 - exp(-11.0 * dt)
		_cur_pivot.x = lerpf(_cur_pivot.x, target_pivot.x, kx)
		_cur_pivot.z = lerpf(_cur_pivot.z, target_pivot.z, kx)
		_cur_pivot.y = lerpf(_cur_pivot.y, target_pivot.y, ky)

	var target_world_yaw := heading_ref + _walk_yaw
	var target_pitch := lerpf(_walk_pitch, clampf(_walk_pitch, -0.45, 0.45), _spy_blend)
	var k_rot := 1.0 - exp(-24.0 * dt)
	_cur_yaw = lerp_angle(_cur_yaw, target_world_yaw, k_rot)
	_cur_pitch = lerpf(_cur_pitch, target_pitch, k_rot)

	var target_shoulder := lerpf(WALK_SHOULDER_X, ADS_SHOULDER_X, _ads_blend) * (1.0 - _spy_blend)
	_cur_shoulder_x = lerpf(_cur_shoulder_x, target_shoulder, 1.0 - exp(-12.0 * dt))

	# Base walk distance + sprint breathing + ADS pull-in + Spyglass zoom-in
	var base_dist := _walk_distance + 0.55 * _sprint_blend
	var desired := lerpf(lerpf(base_dist, ADS_DIST, _ads_blend), 0.16, _spy_blend)

	# GTA upward-pitch ground clearance curve: smoothly tucks the boom inward as you tilt upward
	# so the camera stays >= 0.52m above the captain's boots without ever blocking upward pitch!
	if _cur_pitch > 0.01 and _spy_blend < 0.95:
		var clearance := 1.02 + up_lift
		var max_up_dist := clearance / maxf(sin(_cur_pitch), 0.001)
		desired = minf(desired, maxf(max_up_dist, 1.38))

	_desired_dist = desired
	_desired_shoulder = _cur_shoulder_x
	_apply_rig_transform(_cur_pivot, _cur_pitch, _cur_yaw, desired, _cur_shoulder_x, dt)

# 3rd-Person Sailing / Ship Follow View (used when steering at the Helm)
func follow(point: Vector3, heading: float) -> void:
	var dt := _last_delta
	_cur_heading_ref = heading
	if _was_walking:
		_was_walking = false
		_ship_yaw = wrapf(_walk_yaw, -PI, PI)

	var target_world_yaw := heading + _ship_yaw
	var look_fwd := Vector3(-sin(target_world_yaw), 0.0, -cos(target_world_yaw))
	# When peering through the spyglass aboard ship, step cleanly clear of bowsprit, masts, and sails!
	var spy_offset := (Vector3(0, _spy_up, 0) + look_fwd * _spy_fwd) * _spy_blend
	var target_pivot := point + spy_offset

	if not _has_pivot or _cur_pivot.distance_squared_to(target_pivot) > 400.0:
		_cur_pivot = target_pivot
		_cur_yaw = target_world_yaw
		_cur_pitch = _ship_pitch
		_cur_dist = _distance
		_cur_shoulder_x = 0.0
		_has_pivot = true
	else:
		var k_pos := 1.0 - exp(-10.0 * dt)
		_cur_pivot = _cur_pivot.lerp(target_pivot, k_pos)

	var target_pitch := lerpf(_ship_pitch, clampf(_ship_pitch, -0.45, 0.45), _spy_blend)
	var k_rot := 1.0 - exp(-20.0 * dt)
	_cur_yaw = lerp_angle(_cur_yaw, target_world_yaw, k_rot)
	_cur_pitch = lerpf(_cur_pitch, target_pitch, k_rot)
	_cur_shoulder_x = lerpf(_cur_shoulder_x, 0.0, 1.0 - exp(-10.0 * dt))

	var desired := lerpf(_distance, 0.2, _spy_blend)
	# Keep ship camera gracefully skimming above the ocean when looking UP at the masts & sails!
	if _cur_pitch > 0.01 and _spy_blend < 0.95:
		var sea_clearance := maxf(_cur_pivot.y - 2.1, 2.5)
		var max_sea_dist := sea_clearance / maxf(sin(_cur_pitch), 0.001)
		desired = minf(desired, maxf(max_sea_dist, 12.0))

	_desired_dist = desired
	_desired_shoulder = 0.0
	_apply_rig_transform(_cur_pivot, _cur_pitch, _cur_yaw, desired, 0.0, dt)

func _apply_rig_transform(pivot_pos: Vector3, pitch_val: float, yaw_val: float, desired_d: float, shoulder_x: float, dt: float) -> void:
	var sway_x := sin(_sway_t * 1.4) * 0.008 * _spy_blend
	var sway_y := cos(_sway_t * 1.1) * 0.011 * _spy_blend
	var jolt := Vector3(
		sin(_sway_t * 47.0) * _shake * 0.028,
		cos(_sway_t * 39.0) * _shake * 0.024,
		sin(_sway_t * 53.0) * _shake * 0.032,
	)
	position = pivot_pos
	rotation = Vector3(pitch_val + sway_x + jolt.x, yaw_val + sway_y + jolt.y, jolt.z)
	var k_dist := 1.0 - exp((-16.0 if desired_d < _cur_dist else -8.0) * dt)
	_cur_dist = lerpf(_cur_dist, desired_d, k_dist)
	var sh_scale := lerpf(clampf(_cur_dist / 3.0, 0.62, 1.0), 1.0, _ads_blend) if walking else 1.0
	_camera.position = Vector3(shoulder_x * sh_scale, 0.0, _cur_dist)

# Smooth spring-arm ground/deck collision clearance: pulls boom inward when terrain or water is behind
# the camera, WITHOUT EVER clamping upward pitch (rotation.x stays 100% free!).
func keep_clear(height_at: Callable, min_world_y := -INF) -> void:
	if spyglass or first_person:
		return
	var desired := _desired_dist
	if desired <= 0.35:
		return
	var sh := _desired_shoulder
	var clear_t := 1.0
	const STEPS := 24
	for i in range(1, STEPS + 1):
		var t := float(i) / float(STEPS)
		var local_p := Vector3(sh * lerpf(0.25, 1.0, t), 0.0, desired * t)
		var p := to_global(local_p)
		var floor_y := min_world_y
		if height_at.is_valid():
			var th := float(height_at.call(p.x, p.z))
			if th > -1000.0:
				floor_y = maxf(floor_y, th + 0.44)
		if floor_y > p.y:
			# Binary refine to sub-centimeter precision so slopes never stair-step
			var lo := float(i - 1) / float(STEPS)
			var hi := t
			for _k in 4:
				var mid := (lo + hi) * 0.5
				var mp := to_global(Vector3(sh * lerpf(0.25, 1.0, mid), 0.0, desired * mid))
				var mf := min_world_y
				if height_at.is_valid():
					var mth := float(height_at.call(mp.x, mp.z))
					if mth > -1000.0:
						mf = maxf(mf, mth + 0.44)
				if mf > mp.y:
					hi = mid
				else:
					lo = mid
			clear_t = lo
			break

	var target_d := maxf(desired * clear_t, 1.15)
	if clear_t < 1.0 and target_d < _cur_dist:
		# Snap inward cleanly on obstacle hit (zero terrain clipping, zero spring oscillation);
		# outward extension eases smoothly inside _apply_rig_transform().
		_cur_dist = target_d
		var sh_scale := lerpf(clampf(_cur_dist / 3.0, 0.55, 1.0), 1.0, _ads_blend) if walking else 1.0
		_camera.position = Vector3(sh * sh_scale, 0.0, _cur_dist)

	# Final micro-safety lift above ground/water without altering upward pitch angle
	var cam_w := _camera.global_position
	var safe_y := min_world_y
	if height_at.is_valid():
		var cam_th := float(height_at.call(cam_w.x, cam_w.z))
		if cam_th > -1000.0:
			safe_y = maxf(safe_y, cam_th + 0.38)
	if safe_y > cam_w.y:
		_camera.global_position = Vector3(cam_w.x, safe_y, cam_w.z)

# Horizontal movement yaw in the player's local reference frame (world ashore, ship-local aboard)
func yaw() -> float:
	if first_person:
		return _fp_yaw
	if walking:
		return _walk_yaw
	return _ship_yaw

func spy_blend() -> float:
	return _spy_blend

func aim_ray() -> Array:
	return [_camera.global_position, -_camera.global_basis.z.normalized()]
