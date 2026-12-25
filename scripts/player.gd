extends Node3D
# Fully rigged 3D Pirate Captain driven by models/pirate_captain_rigged.glb (24 animations,
# IK-baked locomotion, combat stances, spyglass, helm, cannon, & facial morph expressions),
# with automatic fallback to procedural PirateBody if the GLB is unavailable.

const SPEED := 4.5
const CAPTAIN_GLB := "res://models/pirate_captain_rigged.glb"
const PirateBody := preload("res://scripts/pirate_body.gd")

const LOOP_CLIPS := {
	"Idle": true,
	"Walk": true,
	"Run": true,
	"HelmSteer": true,
	"CannonAim": true,
	"SpyglassScan": true,
	"LanternIdle": true,
	"LanternWalk": true,
	"CutlassDrawIdle": true,
	"CutlassWalk": true,
	"CutlassParry": true,
	"RifleIdle": true,
	"RifleWalk": true,
	"RifleAim": true,
}

signal stepped(ashore: bool)

var lantern_override := -1  # -1 = auto at dusk/night, 0 = force off, 1 = force on
var sprinting := false
var first_person := false

# Live skeletal sockets exposed for combat_ground.gd (3rd-person rifle, etc.)
var right_hand_socket: Node3D
var left_hand_socket: Node3D

var _rig: Node3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _using_glb := false

# Legacy fallback joint refs (used only if GLB fails to load)
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _head: Node3D

var _lantern_node: Node3D
var _spyglass_node: Node3D
var _lantern_light: OmniLight3D

var _walk := 0.0
var _idle := 0.0
var _step_accum := 0.0
var _moving := false

# Skeletal animation state machine
var _weapon := 0
var _blocking := false
var _aiming := false
var _reloading := false
var _spyglass := false
var _cannon := false
var _cur_clip := ""
var _oneshot_clip := ""
var _oneshot_left := 0.0
var _sanitized_mats := {}

func has_skeletal_rig() -> bool:
	return _using_glb and _anim != null

func _ready() -> void:
	_init_captain_rig()
	_init_lantern_light()

func _init_captain_rig() -> void:
	if ResourceLoader.exists(CAPTAIN_GLB):
		var packed := load(CAPTAIN_GLB) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				_rig = inst
				_rig.name = "CaptainGLB"
				# Blender -Y front exports as +Z in glTF; rotate 180 deg so Captain faces -Z (Godot forward)
				_rig.rotation.y = PI
				add_child(_rig)
				_sanitize_gl_compat_materials(_rig)
				_skeleton = _rig.find_child("*", true, false) as Skeleton3D
				if _skeleton == null:
					var skels := _rig.find_children("*", "Skeleton3D", true, false)
					if not skels.is_empty():
						_skeleton = skels[0] as Skeleton3D
				var anims := _rig.find_children("*", "AnimationPlayer", true, false)
				if not anims.is_empty():
					_anim = anims[0] as AnimationPlayer
				if _skeleton != null and _anim != null:
					_using_glb = true
					_configure_animations()
					_attach_hand_sockets()
					_play_clip("Idle", 0.0, 1.0)
					return

	# Safe fallback to procedural PirateBody if GLB is missing
	_rig = PirateBody.make("captain")
	add_child(_rig)
	_leg_l = _rig.find_child("LegL", true, false) as Node3D
	_leg_r = _rig.find_child("LegR", true, false) as Node3D
	_arm_l = _rig.find_child("ArmL", true, false) as Node3D
	_arm_r = _rig.find_child("ArmR", true, false) as Node3D
	_head = _rig.find_child("Head", true, false) as Node3D
	_lantern_node = _rig.find_child("HandLantern", true, false) as Node3D
	right_hand_socket = _arm_r
	left_hand_socket = _arm_l

func _configure_animations() -> void:
	for anim_name in _anim.get_animation_list():
		var a := _anim.get_animation(anim_name)
		if a == null:
			continue
		if LOOP_CLIPS.has(String(anim_name)):
			a.loop_mode = Animation.LOOP_LINEAR
		else:
			a.loop_mode = Animation.LOOP_NONE

func _attach_hand_sockets() -> void:
	var att_l := BoneAttachment3D.new()
	att_l.name = "LeftHandSocket"
	att_l.bone_name = "L_hand"
	_skeleton.add_child(att_l)
	left_hand_socket = att_l
	_arm_l = att_l

	var att_r := BoneAttachment3D.new()
	att_r.name = "RightHandSocket"
	att_r.bone_name = "R_hand"
	_skeleton.add_child(att_r)
	right_hand_socket = att_r
	_arm_r = att_r

	# Warm maritime brass hand-lantern attached cleanly to Captain's Left Hand bone!
	_lantern_node = Node3D.new()
	_lantern_node.name = "HandLantern"
	_lantern_node.position = Vector3(0.0, 0.07, 0.02)
	_lantern_node.visible = false
	att_l.add_child(_lantern_node)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.68, 0.52, 0.24)
	brass.metallic = 0.85
	brass.roughness = 0.32
	var cap := MeshKit.add(_lantern_node, MeshKit.cylinder(0.055, 0.072, 0.045, 6), Color.WHITE, Vector3(0, -0.02, 0))
	cap.material_override = brass
	var base := MeshKit.add(_lantern_node, MeshKit.cylinder(0.068, 0.055, 0.035, 6), Color.WHITE, Vector3(0, -0.20, 0))
	base.material_override = brass
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.82, 0.44)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.65, 0.22)
	glow.emission_energy_multiplier = 2.4
	var flame := MeshKit.add(_lantern_node, MeshKit.cylinder(0.048, 0.044, 0.145, 6), Color.WHITE, Vector3(0, -0.11, 0))
	flame.material_override = glow

	# Brass 3rd-person Spyglass tube attached to Right Hand bone (shown during SpyglassScan!)
	_spyglass_node = Node3D.new()
	_spyglass_node.name = "BrassSpyglass"
	_spyglass_node.position = Vector3(0.0, 0.05, 0.01)
	_spyglass_node.rotation_degrees = Vector3(82.0, 0.0, 0.0)
	_spyglass_node.visible = false
	att_r.add_child(_spyglass_node)
	var tube := MeshKit.add(_spyglass_node, MeshKit.cylinder(0.018, 0.028, 0.28, 10), Color.WHITE, Vector3(0, 0.06, 0))
	tube.material_override = brass

func _sanitize_gl_compat_materials(root_node: Node) -> void:
	for node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).normal_enabled:
				if not _sanitized_mats.has(mat):
					var dup := mat.duplicate() as StandardMaterial3D
					dup.normal_enabled = false
					_sanitized_mats[mat] = dup
				mi.set_surface_override_material(s, _sanitized_mats[mat])

func _init_lantern_light() -> void:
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

func set_combat_state(weapon_id: int, is_blocking: bool, is_aiming: bool, is_reloading: bool, is_spyglass: bool, is_cannon: bool) -> void:
	_weapon = weapon_id
	_blocking = is_blocking
	_aiming = is_aiming
	_reloading = is_reloading
	_spyglass = is_spyglass
	_cannon = is_cannon

func play_oneshot(clip_name: String, speed := 1.0, lock_time := -1.0) -> void:
	if not has_skeletal_rig() or not _anim.has_animation(clip_name):
		return
	var a := _anim.get_animation(clip_name)
	var dur := (a.length / maxf(speed, 0.1)) if a != null else 0.5
	_oneshot_clip = clip_name
	_oneshot_left = lock_time if lock_time > 0.0 else maxf(dur - 0.06, 0.12)
	_cur_clip = clip_name
	_anim.play(clip_name, 0.08, speed)

func _play_clip(clip_name: String, blend := 0.16, speed := 1.0) -> void:
	if not has_skeletal_rig() or not _anim.has_animation(clip_name):
		return
	if _cur_clip == clip_name and _anim.is_playing():
		_anim.speed_scale = speed
		return
	_cur_clip = clip_name
	_anim.play(clip_name, blend, speed)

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
	var lit := is_lantern_on() and (ashore or not at_helm) and _weapon == 0 and not _spyglass and not _cannon
	if _lantern_node:
		_lantern_node.visible = lit
	if _spyglass_node:
		_spyglass_node.visible = _spyglass and not first_person
	if _lantern_light:
		var light_on := is_lantern_on() and (ashore or not at_helm)
		var flicker := 1.0 + sin(_idle * 9.3) * 0.06 + sin(_idle * 17.1) * 0.04
		var target_energy := (2.2 if ashore else 1.1) * flicker if light_on else 0.0
		_lantern_light.light_energy = move_toward(_lantern_light.light_energy, target_energy, delta * 8.0)
		_lantern_light.visible = _lantern_light.light_energy > 0.02

	if has_skeletal_rig():
		if _oneshot_left > 0.0:
			_oneshot_left = maxf(_oneshot_left - delta, 0.0)
			if _oneshot_left > 0.0:
				return
			_oneshot_clip = ""

		var target := "Idle"
		var spd := 1.0
		if at_helm:
			target = "HelmSteer"
		elif _cannon:
			target = "CannonAim"
		elif _spyglass:
			target = "SpyglassScan"
		elif _weapon == 1:  # Cutlass
			if _blocking:
				target = "CutlassParry"
			elif _moving and sprinting and ashore:
				target = "Run"
				spd = 1.15
			elif _moving:
				target = "CutlassWalk"
				spd = 1.15
			else:
				target = "CutlassDrawIdle"
		elif _weapon == 2:  # Flintlock Rifle
			if _reloading:
				target = "RifleReload"
			elif _aiming:
				target = "RifleAim"
			elif _moving and sprinting and ashore:
				target = "Run"
				spd = 1.15
			elif _moving:
				target = "RifleWalk"
				spd = 1.10
			else:
				target = "RifleIdle"
		else:
			if _moving and sprinting and ashore:
				target = "Run"
				spd = 1.18
			elif _moving:
				target = "LanternWalk" if lit else "Walk"
				spd = 1.15 if ashore else 1.0
			else:
				target = "LanternIdle" if lit else "Idle"
		_play_clip(target, 0.16, spd)
		return

	# Legacy procedural PirateBody joint animation fallback
	if at_helm and _arm_l and _arm_r:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.85, 1.0 - exp(-10.0 * delta))
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.85, 1.0 - exp(-10.0 * delta))
		if _leg_l and _leg_r:
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
			_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
	elif _arm_l and lit:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.78 + sin(_idle * 2.1) * 0.05, 1.0 - exp(-8.0 * delta))
	if _head:
		_head.rotation.y = sin(_idle * 0.7) * 0.07

# height_at(x, z) returns the ground height, or -INF where one cannot stand.
# max_rise is the steepest slope that can be climbed.
# When lock_facing is true (e.g. 3rd-person over-the-shoulder ADS / cutlass parry),
# the captain smoothly faces face_yaw even while strafing.
func walk(delta: float, direction: Vector3, height_at: Callable, max_rise: float, ashore := false, lock_facing := false, face_yaw := 0.0) -> void:
	var moving := direction.length() > 0.1
	_moving = moving
	var run_mult := 1.55 if (moving and sprinting and ashore and not lock_facing) else 1.0
	if lock_facing:
		rotation.y = lerp_angle(rotation.y, face_yaw, 1.0 - exp(-16.0 * delta))
	if moving:
		var scale_factor := maxf(global_basis.get_scale().x, 0.1)
		if not lock_facing:
			rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-12.0 * delta))
		var left := SPEED * (1.6 if ashore else 1.0) * run_mult * delta / scale_factor
		while left > 0.0:
			var step := minf(left, 0.08)
			left -= step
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

	if has_skeletal_rig():
		return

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
