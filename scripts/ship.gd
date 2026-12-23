extends Node3D
# Pirate ship: sails forward along -Z, supports live swapping between 3D ship models,
# rides Gerstner waves, and drives sails, yards, flags, helm, rudder, anchors, and cabin doors.

var max_speed := 24.0
var turn_rate := 0.6
var roll_factor := 1.0
var damaged := false

# Phase 2 naval combat, flooding & sinking state
var breaches := 0  # active hull breaches below waterline (0..4)
var flood := 0.0  # 0.0 = dry bilge, 1.0 = flooded to gunwales
var sinking := false
var sink_progress := 0.0  # 0.0 -> 1.0 as ship slips beneath waves
var sink_roll_dir := 1.0
var port_reload := 0.0
var stbd_reload := 0.0

var sail := 0.0  # 0 = furled, 1 = full
var speed := 0.0
var heading := 0.0
var _rudder := 0.0
var _anchor_drop := 0.0
var anchored := false
var helm := Vector2.ZERO  # x = rudder, y = sail change, set by whoever holds the wheel
var body := Node3D.new()  # model and captain live here
var model := ShipModel.new()

func _ready() -> void:
	add_child(body)
	model.build(body, "galleon_16c")

func swap_model(model_id: String, ship_class: String, theme_id: String) -> void:
	if model.model_id != model_id:
		model.build(body, model_id)
	model.apply_style(ship_class, theme_id)

func sail_step(delta: float, time: float, player_local := Vector3.INF, roaming := false) -> void:
	port_reload = maxf(port_reload - delta, 0.0)
	stbd_reload = maxf(stbd_reload - delta, 0.0)
	if sinking:
		sink_progress = clampf(sink_progress + delta * 0.12, 0.0, 1.0)
		speed = move_toward(speed, 0.0, delta * 6.0)
		model.animate_sailing(delta, time, sail * (1.0 - sink_progress * 0.7), _rudder, 0.0, _anchor_drop, player_local, roaming)
		model.update_cannons_and_breaches(delta, time, breaches, flood)
		_float_on_waves(delta, time)
		return
	if breaches > 0 and delta > 0.0:
		flood = clampf(flood + float(breaches) * 0.013 * delta, 0.0, 1.0)
	elif breaches == 0 and flood > 0.0 and delta > 0.0:
		# Crew bilge pumps slowly drain water once all hull breaches are patched
		flood = maxf(flood - 0.045 * delta, 0.0)
	sail = clampf(sail + helm.y * delta * 0.5, 0.0, 1.0)
	_rudder = move_toward(_rudder, helm.x, delta * 2.0)
	var flood_drag := 1.0 - flood * 0.48
	speed = move_toward(speed, 0.0 if anchored else sail * max_speed * wind_push() * (0.35 if damaged else 1.0) * flood_drag, delta * (10.0 if anchored else 5.0))
	# A stopped ship can still turn slowly, unless it is at anchor
	if not anchored:
		heading += _rudder * turn_rate * lerpf(0.3, 1.0, clampf(speed / max_speed, 0.0, 1.0)) * flood_drag * delta
	position += Vector3(-sin(heading), 0, -cos(heading)) * speed * delta
	if not anchored:
		position += Nature.current(position) * delta  # the stream carries the ship
	_anchor_drop = move_toward(_anchor_drop, 1.0 if anchored else 0.0, delta * 1.4)
	var blow := Nature.wind()
	var off := angle_difference(heading, atan2(-blow.x, -blow.z))
	model.animate_sailing(delta, time, sail, _rudder, off, _anchor_drop, player_local, roaming)
	model.update_cannons_and_breaches(delta, time, breaches, flood)
	_float_on_waves(delta, time)

func add_breach() -> void:
	breaches = mini(breaches + 1, 4)

func patch_breach() -> bool:
	if breaches <= 0:
		return false
	breaches -= 1
	flood = maxf(flood - 0.28, 0.0)
	return true

func start_sinking(side_hint := 1.0) -> void:
	if sinking:
		return
	sinking = true
	sink_progress = 0.0
	sink_roll_dir = 1.0 if side_hint >= 0.0 else -1.0

func reset_damage_state() -> void:
	breaches = 0
	flood = 0.0
	sinking = false
	sink_progress = 0.0
	damaged = false

# Best with the wind behind, slowest against it, but never stuck
func wind_push() -> float:
	var along := Vector3(-sin(heading), 0, -cos(heading)).dot(Nature.wind())
	return lerpf(0.55, 1.15, along * 0.5 + 0.5) * lerpf(0.9, 1.15, Nature.wind_power)

func _float_on_waves(delta: float, time: float) -> void:
	var sp := model.spec()
	var sc := body.scale.x
	var forward := Vector3(-sin(heading), 0, -cos(heading))
	var right := Vector3(cos(heading), 0, -sin(heading))
	var bow_d := float(sp.bow_probe) * sc
	var stern_d := float(sp.stern_probe) * sc
	var beam_d := float(sp.beam_probe) * sc
	var bow := _wave_at(position + forward * bow_d, time)
	var stern := _wave_at(position - forward * stern_d, time)
	var port := _wave_at(position - right * beam_d, time)
	var starboard := _wave_at(position + right * beam_d, time)
	var k := 1.0 - exp(-4.0 * delta)
	var sink_drop := flood * 1.25 + pow(sink_progress, 1.35) * 11.5
	position.y = lerpf(position.y, (bow + stern + port + starboard) / 4.0 + float(sp.waterline_offset) * sc - sink_drop, k)
	var pitch := atan2(bow - stern, maxf(bow_d + stern_d, 6.0)) * roll_factor
	var roll := (atan2(starboard - port, maxf(beam_d * 2.0, 4.0)) - _rudder * speed * 0.006) * roll_factor
	# A slow sway, so the ship never sits dead still on calm water
	pitch += sin(time * 0.9) * 0.012 + sink_progress * 0.30
	roll += sin(time * 0.7 + 1.3) * 0.032 + (flood * 0.10 + sink_progress * 0.68) * sink_roll_dir
	rotation = Vector3(lerp_angle(rotation.x, pitch, k), heading, lerp_angle(rotation.z, roll, k))

func _wave_at(p: Vector3, time: float) -> float:
	return Waves.height(p.x, p.z, time)
