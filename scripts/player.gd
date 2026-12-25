extends Node3D
# Fully rigged 3D Pirate Captain driven by models/pirate_captain_rigged.glb (28 animations:
# linear-stance grounded Walk/Run, modular JumpStart/FallLoop/Land, steep-hill ClimbUp,
# combat stances, spyglass, helm, cannon, & facial morph expressions),
# with velocity-synced animation playback, true 3D jumping, gravity, ledge vaulting,
# uphill slope climbing, turn banking, and automatic fallback to PirateBody.

const WALK_DECK := 3.4
const RUN_DECK := 5.2
const WALK_ASHORE := 4.6
const RUN_ASHORE := 7.4
const AIM_SPEED := 2.4
const GRAVITY := 21.0
const JUMP_VEL := 7.6
const STEP_UP_MAX := 0.52
const VAULT_MAX_RISE := 1.85

const CAPTAIN_GLB := "res://models/pirate_captain_rigged.glb"
const PirateBody := preload("res://scripts/pirate_body.gd")

const LOOP_CLIPS := {
	"Idle": true,
	"Walk": true,
	"Run": true,
	"FallLoop": true,
	"ClimbUp": true,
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

var _rig_pivot: Node3D  # Unrotated tilt/bank/squash wrapper (faces -Z like Player)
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

# 3D Locomotion, Jump, Gravity & Environment Slope Physics
var _vel := Vector3.ZERO
var _grounded := true
var _air_time := 0.0
var _coyote_time := 0.0
var _jump_buffer := 0.0
var _vault_timer := 0.0
var _land_timer := 0.0
var _land_dip := 0.0
var _actual_speed := 0.0
var _slope_grade := 0.0
var _climbing_slope := false
var _in_water := false
var _prev_yaw := 0.0
var _rig_pitch := 0.0
var _rig_roll := 0.0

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

func is_grounded() -> bool:
	return _grounded

func request_jump() -> void:
	_jump_buffer = 0.16

func reset_motion() -> void:
	_vel = Vector3.ZERO
	_grounded = true
	_air_time = 0.0
	_coyote_time = 0.0
	_jump_buffer = 0.0
	_vault_timer = 0.0
	_land_timer = 0.0
	_land_dip = 0.0
	_actual_speed = 0.0
	_slope_grade = 0.0
	_climbing_slope = false
	_in_water = false
	_moving = false
	_rig_pitch = 0.0
	_rig_roll = 0.0
	_prev_yaw = rotation.y
	if _rig_pivot:
		_rig_pivot.rotation = Vector3.ZERO
		_rig_pivot.position = Vector3.ZERO

func _ready() -> void:
	_rig_pivot = Node3D.new()
	_rig_pivot.name = "RigPivot"
	add_child(_rig_pivot)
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
				_rig_pivot.add_child(_rig)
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
	_rig_pivot.add_child(_rig)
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
				var arr := mi.mesh.surface_get_arrays(s)
				var has_tan := arr.size() > Mesh.ARRAY_TANGENT and arr[Mesh.ARRAY_TANGENT] != null and (arr[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() > 0
				if not has_tan:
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

func _play_clip(clip_name: String, blend := 0.15, speed := 1.0, force_restart := false) -> void:
	if not has_skeletal_rig():
		return
	var chosen := clip_name
	if not _anim.has_animation(chosen):
		# Graceful fallback if older GLB lacks modular clips
		if chosen in ["JumpStart", "FallLoop", "Land"]:
			chosen = "Jump"
		elif chosen == "ClimbUp":
			chosen = "Run" if _actual_speed > 3.0 else "Walk"
		if not _anim.has_animation(chosen):
			return
	if _cur_clip == chosen and not force_restart and (_anim.is_playing() or not LOOP_CLIPS.has(chosen)):
		_anim.speed_scale = speed
		return
	_cur_clip = chosen
	_anim.play(chosen, blend, speed)

func head_bob() -> float:
	if not _grounded:
		return _land_dip
	return (sin(_walk * 2.0) * 0.042 if _moving else sin(_idle * 1.8) * 0.008) + _land_dip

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

	# Smooth procedural environment posture: slope lean, turn banking & landing squash
	if _rig_pivot:
		var target_pitch := 0.0
		var target_roll := 0.0
		if not at_helm and not _cannon and not _spyglass:
			if _grounded:
				if _actual_speed > 0.35:
					# Lean naturally into uphill slopes & brace subtly on downhill slopes
					target_pitch = clampf(-_slope_grade * 0.20, -0.22, 0.12)
					if _climbing_slope:
						target_pitch = clampf(target_pitch - 0.06, -0.26, 0.0)
				target_roll = _rig_roll
			else:
				# Slight athletic forward pitch while leaping/falling
				target_pitch = -0.08 if _vel.y > 0.5 else -0.04
		var kp := 1.0 - exp(-10.0 * delta)
		_rig_pitch = lerpf(_rig_pitch, target_pitch, kp)
		_rig_roll = lerpf(_rig_roll, target_roll, 1.0 - exp(-10.0 * delta))
		_rig_pivot.rotation = Vector3(_rig_pitch, 0.0, _rig_roll)
		_rig_pivot.position.y = _land_dip * 0.65

	if has_skeletal_rig():
		if _oneshot_left > 0.0:
			_oneshot_left = maxf(_oneshot_left - delta, 0.0)
			if _oneshot_left > 0.0:
				return
			_oneshot_clip = ""

		var target := "Idle"
		var blend := 0.14
		var spd := 1.0
		if at_helm:
			target = "HelmSteer"
		elif _cannon:
			target = "CannonAim"
		elif _spyglass:
			target = "SpyglassScan"
		elif _vault_timer > 0.0:
			target = "ClimbUp"
			blend = 0.07
			spd = 1.45
		elif not _grounded:
			if _vel.y > 1.2 or _air_time < 0.17:
				target = "JumpStart"
				blend = 0.06
				spd = 1.15
			else:
				target = "FallLoop"
				blend = 0.14
				spd = 1.0
		elif _land_timer > 0.0 and _actual_speed < 3.6 and _weapon == 0:
			target = "Land"
			blend = 0.06
			spd = 1.30
		elif _climbing_slope and not _blocking and not _aiming and not _reloading:
			target = "ClimbUp"
			blend = 0.12
			spd = clampf(_actual_speed / 2.6, 0.85, 1.55)
		elif _weapon == 1:  # Cutlass
			if _blocking:
				target = "CutlassParry"
			elif _actual_speed >= 5.1 and sprinting and ashore:
				target = "Run"
				spd = clampf(_actual_speed / 4.4, 0.95, 1.70)
			elif _moving:
				target = "CutlassWalk"
				spd = clampf(_actual_speed / 2.35, 0.72, 1.80)
			else:
				target = "CutlassDrawIdle"
		elif _weapon == 2:  # Flintlock Rifle
			if _reloading:
				target = "RifleReload"
			elif _aiming:
				target = "RifleAim"
			elif _actual_speed >= 5.1 and sprinting and ashore:
				target = "Run"
				spd = clampf(_actual_speed / 4.4, 0.95, 1.70)
			elif _moving:
				target = "RifleWalk"
				spd = clampf(_actual_speed / 2.35, 0.72, 1.80)
			else:
				target = "RifleIdle"
		else:
			if _actual_speed >= 5.0 and sprinting:
				target = "Run"
				spd = clampf(_actual_speed / 4.4, 0.95, 1.72)
			elif _moving:
				target = "LanternWalk" if lit else "Walk"
				spd = clampf(_actual_speed / 2.35, 0.72, 1.85)
			else:
				target = "LanternIdle" if lit else "Idle"
		_play_clip(target, blend, spd)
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

# Grounded & airborne 3D locomotion: velocity-smoothed walking/sprinting, jumping, gravity,
# ledge vaulting, steep slope climbing, multi-deck ship drop-offs, and speed-synced footsteps.
func walk(delta: float, direction: Vector3, height_at: Callable, max_rise: float, ashore := false, lock_facing := false, face_yaw := 0.0) -> void:
	if delta <= 0.0:
		return
	var dt := minf(delta, 0.05)
	var parent_sc := 1.0
	if not ashore and get_parent() is Node3D:
		parent_sc = maxf((get_parent() as Node3D).global_basis.get_scale().x, 0.1)

	_jump_buffer = maxf(_jump_buffer - dt, 0.0)
	_vault_timer = maxf(_vault_timer - dt, 0.0)
	_land_timer = maxf(_land_timer - dt, 0.0)
	_land_dip = lerpf(_land_dip, 0.0, 1.0 - exp(-14.0 * dt))
	if _grounded:
		_coyote_time = 0.12
		_air_time = 0.0
	else:
		_coyote_time = maxf(_coyote_time - dt, 0.0)
		_air_time += dt

	var has_input := direction.length_squared() > 0.01
	var dir_n := direction.normalized() if has_input else Vector3.ZERO

	# Target movement speed matched to real human stride & environment terrain
	var target_spd := 0.0
	if has_input:
		if lock_facing:
			target_spd = AIM_SPEED
		elif ashore:
			target_spd = RUN_ASHORE if sprinting else WALK_ASHORE
		else:
			target_spd = RUN_DECK if sprinting else WALK_DECK
		if _grounded and _slope_grade > 0.25:
			target_spd *= lerpf(1.0, 0.66, clampf((_slope_grade - 0.25) / 0.85, 0.0, 1.0))
		if _in_water:
			target_spd *= 0.78

	var accel := (20.0 if has_input else 18.0) if _grounded else (7.5 if has_input else 1.8)
	var kv := 1.0 - exp(-accel * dt)
	_vel.x = lerpf(_vel.x, dir_n.x * target_spd, kv)
	_vel.z = lerpf(_vel.z, dir_n.z * target_spd, kv)
	if not has_input and _grounded and (_vel.x * _vel.x + _vel.z * _vel.z) < 0.01:
		_vel.x = 0.0
		_vel.z = 0.0

	# Smooth facing rotation + subtle GTA turn banking
	if lock_facing:
		rotation.y = lerp_angle(rotation.y, face_yaw, 1.0 - exp(-16.0 * dt))
	elif has_input:
		var turn_k := 1.0 - exp((-12.5 if _grounded else -6.0) * dt)
		rotation.y = lerp_angle(rotation.y, atan2(-dir_n.x, -dir_n.z), turn_k)
	var yaw_rate := angle_difference(_prev_yaw, rotation.y) / maxf(dt, 0.001)
	_prev_yaw = rotation.y
	var bank_target := clampf(yaw_rate * 0.022 * clampf(_actual_speed / 5.5, 0.0, 1.0), -0.13, 0.13)
	_rig_roll = lerpf(_rig_roll, bank_target, 1.0 - exp(-10.0 * dt))

	# Jump & Ledge-Vault trigger (handles both flat jumping & scrambling up steep hills/ledges!)
	if _jump_buffer > 0.0 and (_grounded or _coyote_time > 0.0):
		_jump_buffer = 0.0
		_coyote_time = 0.0
		_land_timer = 0.0
		var fwd := dir_n if has_input else Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		var best_rise := -999.0
		for probe_d: float in [0.65, 1.15]:
			var px: float = position.x + fwd.x * (probe_d / parent_sc)
			var pz: float = position.z + fwd.z * (probe_d / parent_sc)
			var ph: float = height_at.call(px, pz)
			if ph > -1000.0 and ph < 1000.0:
				var rise := (ph - position.y) * parent_sc
				if rise > best_rise:
					best_rise = rise
		if best_rise >= 0.48 and best_rise <= VAULT_MAX_RISE:
			# Athletic Ledge Vault / Climb-Up launch onto elevated ground/rock/stairs
			var needed_vy := sqrt(2.0 * GRAVITY * (best_rise + 0.34))
			_vel.y = clampf(needed_vy, JUMP_VEL, 10.4)
			_vel.x = lerpf(_vel.x, fwd.x * 4.4, 0.65)
			_vel.z = lerpf(_vel.z, fwd.z * 4.4, 0.65)
			_vault_timer = 0.44
			_grounded = false
			stepped.emit(ashore)
		else:
			# Crisp pirate leap
			_vel.y = JUMP_VEL
			_grounded = false
			stepped.emit(ashore)
		if has_skeletal_rig() and _vault_timer <= 0.0:
			_play_clip("JumpStart", 0.05, 1.15, true)

	# Sub-stepped horizontal collision + step-up / ledge drop-off
	var start_xz := Vector2(position.x, position.z)
	var horiz := Vector3(_vel.x, 0.0, _vel.z) * (dt / parent_sc)
	var left := horiz.length()
	var move_dir := horiz / left if left > 0.0001 else Vector3.ZERO
	var blocked_x := false
	var blocked_z := false
	while left > 0.0:
		var step := minf(left, 0.09)
		left -= step
		var moved_step := false
		for cand: Vector3 in [move_dir, Vector3(move_dir.x, 0.0, 0.0), Vector3(0.0, 0.0, move_dir.z)]:
			if cand.length_squared() < 0.00001:
				continue
			var next: Vector3 = position + cand * step
			var h: float = height_at.call(next.x, next.z)
			if h <= -1000.0 or h >= 1000.0:
				continue
			var dy_m := (h - position.y) * parent_sc
			if _grounded:
				var max_step_m := maxf(max_rise * step * parent_sc + 0.03, STEP_UP_MAX if dy_m <= STEP_UP_MAX else 0.0)
				if dy_m <= max_step_m:
					position.x = next.x
					position.z = next.z
					if -dy_m > 0.46:
						# Walked off a drop-off (Quarterdeck, cliff edge, rock): enter real fall!
						_grounded = false
						_vel.y = minf(_vel.y, -0.5)
					else:
						position.y = h
					moved_step = true
					break
			else:
				# Airborne: allow clearing ledges up to knee height (+0.52m) above feet!
				if dy_m <= 0.52:
					position.x = next.x
					position.z = next.z
					moved_step = true
					break
		if not moved_step:
			if absf(move_dir.x) > 0.2:
				blocked_x = true
			if absf(move_dir.z) > 0.2:
				blocked_z = true
			break
	if blocked_x:
		_vel.x *= 0.2
	if blocked_z:
		_vel.z *= 0.2

	# Vertical gravity, airborne arc & anti-tunneling multi-deck landing
	if not _grounded:
		var prev_y := position.y
		var floor_h: float = height_at.call(position.x, position.z)
		_vel.y -= GRAVITY * dt
		var next_y := prev_y + _vel.y * (dt / parent_sc)
		if floor_h > -1000.0 and floor_h < 1000.0 and _vel.y <= 0.0 and next_y <= floor_h and prev_y >= floor_h - 0.55:
			var impact := absf(_vel.y)
			position.y = floor_h
			_vel.y = 0.0
			_grounded = true
			if impact > 4.2 or _air_time > 0.22:
				stepped.emit(ashore)
				_land_dip = -clampf(impact * 0.016, 0.05, 0.16)
				_land_timer = 0.16 if Vector2(_vel.x, _vel.z).length() > 3.5 else 0.34
			_air_time = 0.0
		else:
			position.y = next_y
			var floor_after: float = height_at.call(position.x, position.z)
			if floor_after > -1000.0 and floor_after < 1000.0 and _vel.y <= 0.0 and position.y <= floor_after:
				var impact2 := absf(_vel.y)
				position.y = floor_after
				_vel.y = 0.0
				_grounded = true
				if impact2 > 4.2 or _air_time > 0.22:
					stepped.emit(ashore)
					_land_dip = -clampf(impact2 * 0.016, 0.05, 0.16)
					_land_timer = 0.16 if Vector2(_vel.x, _vel.z).length() > 3.5 else 0.34
				_air_time = 0.0
			elif position.y < -8.0:
				position.y = 0.0
				_vel.y = 0.0
				_grounded = true

	# Real measured speed (prevents foot-sliding or running-in-place against walls)
	var moved_m := Vector2(position.x, position.z).distance_to(start_xz) * parent_sc
	_actual_speed = lerpf(_actual_speed, moved_m / maxf(dt, 0.001), 1.0 - exp(-18.0 * dt))
	_moving = _grounded and _actual_speed > 0.22
	_in_water = ashore and position.y < 0.05

	# Sample live terrain/stair incline ahead & behind along facing direction
	var probe_off := 0.45 / parent_sc
	var fx := -sin(rotation.y) * probe_off
	var fz := -cos(rotation.y) * probe_off
	var hf: float = height_at.call(position.x + fx, position.z + fz)
	var hb: float = height_at.call(position.x - fx, position.z - fz)
	var raw_slope := 0.0
	if hf > -1000.0 and hf < 1000.0 and hb > -1000.0 and hb < 1000.0:
		raw_slope = clampf((hf - hb) / (0.90 / parent_sc), -1.4, 1.4)
	_slope_grade = lerpf(_slope_grade, raw_slope, 1.0 - exp(-10.0 * dt))
	_climbing_slope = _grounded and _actual_speed > 0.45 and _slope_grade > 0.46

	# Footstep cadence locked directly to real grounded travel speed
	if _grounded and _actual_speed > 0.28:
		var stride_rate := clampf(_actual_speed * 2.45, 4.5, 16.5)
		_walk += dt * stride_rate
		_step_accum += dt * stride_rate
		if _step_accum >= PI:
			_step_accum -= PI
			stepped.emit(ashore)
	else:
		_step_accum = 0.0

	if has_skeletal_rig():
		return

	var swing := sin(_walk) * (0.72 if _actual_speed > 5.0 else 0.56) if _moving else 0.0
	var bob := absf(sin(_walk)) * 0.045 if _moving else sin(_idle * 2.2) * 0.012
	if _rig:
		_rig.position.y = lerpf(_rig.position.y, bob, 1.0 - exp(-14.0 * dt))
	if _leg_l and _leg_r:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, swing, 1.0 - exp(-14.0 * dt))
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -swing, 1.0 - exp(-14.0 * dt))
	var lit := is_lantern_on()
	if _arm_r:
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, swing * 0.7, 1.0 - exp(-14.0 * dt))
	if _arm_l and not lit:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -swing * 0.7, 1.0 - exp(-14.0 * dt))
