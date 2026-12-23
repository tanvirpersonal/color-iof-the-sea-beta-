extends Node3D
# Articulated 3D pirate captain. Walks/sprints on deck (ship coords) or islands (world coords),
# carrying a warm brass hand-lantern at dusk/night or when toggled with L.

const SPEED := 4.5
const CAPTAIN_SCENE := preload("res://models/captain.glb")

signal stepped(ashore: bool)

var lantern_override := -1  # -1 = auto at dusk/night, 0 = force off, 1 = force on
var sprinting := false
var first_person := false

var _rig: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _head: Node3D
var _lantern_node: Node3D
var _lantern_light: OmniLight3D
var _walk := 0.0
var _idle := 0.0
var _step_accum := 0.0
var _moving := false

func _ready() -> void:
	_rig = CAPTAIN_SCENE.instantiate() as Node3D
	add_child(_rig)
	_leg_l = _rig.find_child("LegL", true, false) as Node3D
	_leg_r = _rig.find_child("LegR", true, false) as Node3D
	_arm_l = _rig.find_child("ArmL", true, false) as Node3D
	_arm_r = _rig.find_child("ArmR", true, false) as Node3D
	_head = _rig.find_child("Head", true, false) as Node3D
	_lantern_node = _rig.find_child("HandLantern", true, false) as Node3D

	_lantern_light = OmniLight3D.new()
	_lantern_light.light_color = Color(1.0, 0.72, 0.34)
	_lantern_light.omni_range = 18.0
	_lantern_light.light_energy = 0.0
	_lantern_light.visible = false
	_lantern_light.distance_fade_enabled = true
	_lantern_light.distance_fade_begin = 28.0
	_lantern_light.distance_fade_length = 12.0
	_lantern_light.position = Vector3(-0.35, 1.25, -0.35)
	# Keep light directly under player so hiding _rig in 1st-person Captain View still casts warm lantern light!
	add_child(_lantern_light)

func set_first_person(enabled: bool) -> void:
	first_person = enabled
	if _rig:
		_rig.visible = not enabled

func head_bob() -> float:
	return sin(_walk * 2.0) * 0.042 if _moving else sin(_idle * 1.8) * 0.008

func toggle_lantern() -> bool:
	var currently_on := is_lantern_on()
	lantern_override = 0 if currently_on else 1
	return lantern_override == 1

func is_lantern_on() -> bool:
	if lantern_override >= 0:
		return lantern_override == 1
	return Nature.night() > 0.25 or Nature.dusk() > 0.35

func update_visuals(delta: float, at_helm: bool, ashore: bool) -> void:
	_idle += delta
	var lit := is_lantern_on() and (ashore or not at_helm)
	if _lantern_node:
		_lantern_node.visible = lit
	if _lantern_light:
		var flicker := 1.0 + sin(_idle * 9.3) * 0.06 + sin(_idle * 17.1) * 0.04
		var target_energy := (2.2 if ashore else 1.1) * flicker if lit else 0.0
		_lantern_light.light_energy = move_toward(_lantern_light.light_energy, target_energy, delta * 8.0)
		_lantern_light.visible = _lantern_light.light_energy > 0.02

	if at_helm and _arm_l and _arm_r:
		# Hands resting confidently on the ship's helm wheel
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.85, 1.0 - exp(-10.0 * delta))
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.85, 1.0 - exp(-10.0 * delta))
		if _leg_l and _leg_r:
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
			_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
	elif _arm_l and lit:
		# Raise left arm gently forward to hold the lantern ahead
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.78 + sin(_idle * 2.1) * 0.05, 1.0 - exp(-8.0 * delta))

	if _head:
		_head.rotation.y = sin(_idle * 0.7) * 0.07

# height_at(x, z) returns the ground height, or -INF where one cannot stand.
# max_rise is the steepest slope that can be climbed.
func walk(delta: float, direction: Vector3, height_at: Callable, max_rise: float, ashore := false) -> void:
	var moving := direction.length() > 0.1
	_moving = moving
	var run_mult := 1.55 if (moving and sprinting and ashore) else 1.0
	if moving:
		var scale_factor := maxf(global_basis.get_scale().x, 0.1)
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-12.0 * delta))
		# Faster on land, where there is more ground to cover
		var left := SPEED * (1.6 if ashore else 1.0) * run_mult * delta / scale_factor
		while left > 0.0:  # small steps, so walls hold even at low frame rates
			var step := minf(left, 0.08)
			left -= step
			# Try the full step first, then slide along one axis
			for move in [direction, Vector3(direction.x, 0, 0), Vector3(0, 0, direction.z)]:
				var next: Vector3 = position + move * step
				var h: float = height_at.call(next.x, next.z)
				if h > -1000.0 and h - position.y < max_rise * step + 0.02 and position.y - h < 1.0:
					position = Vector3(next.x, h, next.z)
					break
		var stride_speed := 10.0 * (1.35 if run_mult > 1.1 else 1.0)
		_walk += delta * stride_speed
		_step_accum += delta * stride_speed
		if _step_accum >= PI:
			_step_accum -= PI
			stepped.emit(ashore)
	else:
		_walk = 0.0
		_step_accum = 0.0

	var swing := sin(_walk) * (0.72 if run_mult > 1.1 else 0.56) if moving else 0.0
	var bob := absf(sin(_walk)) * 0.045 if moving else sin(_idle * 2.2) * 0.012
	if _rig:
		_rig.position.y = lerpf(_rig.position.y, bob, 1.0 - exp(-14.0 * delta))
	if _leg_l and _leg_r:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, 1.0 - exp(-14.0 * delta))
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, 1.0 - exp(-14.0 * delta))
	var lit := is_lantern_on()
	if _arm_r:
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, swing * 0.7, 1.0 - exp(-14.0 * delta))
	if _arm_l and not lit:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -swing * 0.7, 1.0 - exp(-14.0 * delta))
