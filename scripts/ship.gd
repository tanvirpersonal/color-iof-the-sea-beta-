extends Node3D
# Pirate ship: sails forward along -Z, rides Gerstner waves, animates sails, yards, lamps, and anchor.

var max_speed := 24.0
var turn_rate := 0.6
var roll_factor := 1.0
var damaged := false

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
	model.build(body)

func sail_step(delta: float, time: float) -> void:
	sail = clampf(sail + helm.y * delta * 0.5, 0.0, 1.0)
	_rudder = move_toward(_rudder, helm.x, delta * 2.0)
	speed = move_toward(speed, 0.0 if anchored else sail * max_speed * wind_push() * (0.35 if damaged else 1.0), delta * (10.0 if anchored else 5.0))
	# A stopped ship can still turn slowly, unless it is at anchor
	if not anchored:
		heading += _rudder * turn_rate * lerpf(0.3, 1.0, clampf(speed / max_speed, 0.0, 1.0)) * delta
	if model.wheel:
		model.wheel.rotation.z = _rudder * 2.5
	position += Vector3(-sin(heading), 0, -cos(heading)) * speed * delta
	if not anchored:
		position += Nature.current(position) * delta  # the stream carries the ship
	for s in model.sails:
		s.scale.y = lerpf(0.1, 1.0, sail)
	model.jib_sail.visible = sail > 0.3
	# Animate dropping/raising the bow anchor & chain
	_anchor_drop = move_toward(_anchor_drop, 1.0 if anchored else 0.0, delta * 1.4)
	model.set_anchor_drop(_anchor_drop)
	# Yards swing round to catch the wind
	var blow := Nature.wind()
	var off := angle_difference(heading, atan2(-blow.x, -blow.z))
	for yard in model.yards:
		yard.rotation.y = lerp_angle(yard.rotation.y, clampf(off * 0.5, -0.6, 0.6), 1.0 - exp(-1.5 * delta))
	for mat in model.cloth:
		mat.set_shader_parameter("wind", Nature.wind_power * 1.4)
	# Warm stern & bow lanterns glow richly at dusk, night, and storms!
	var dark_glow := maxf(Nature.night(), maxf(Nature.dusk() * 0.75, Waves.storm))
	var flicker := 1.0 + sin(time * 7.4) * 0.05
	var lamp_energy := lerpf(0.25, 2.3, dark_glow) * flicker
	for lamp in model.lamps:
		lamp.light_energy = lamp_energy
	_float_on_waves(delta, time)

# Best with the wind behind, slowest against it, but never stuck
func wind_push() -> float:
	var along := Vector3(-sin(heading), 0, -cos(heading)).dot(Nature.wind())
	return lerpf(0.55, 1.15, along * 0.5 + 0.5) * lerpf(0.9, 1.15, Nature.wind_power)

func _float_on_waves(delta: float, time: float) -> void:
	var forward := Vector3(-sin(heading), 0, -cos(heading))
	var right := Vector3(cos(heading), 0, -sin(heading))
	var bow := _wave_at(position + forward * 6.0 * body.scale.x, time)
	var stern := _wave_at(position - forward * 6.0 * body.scale.x, time)
	var port := _wave_at(position - right * 2.5 * body.scale.x, time)
	var starboard := _wave_at(position + right * 2.5 * body.scale.x, time)
	var k := 1.0 - exp(-4.0 * delta)
	position.y = lerpf(position.y, (bow + stern + port + starboard) / 4.0 - 0.3 * body.scale.x, k)
	var pitch := atan2(bow - stern, 12.0) * roll_factor
	var roll := (atan2(starboard - port, 5.0) - _rudder * speed * 0.006) * roll_factor
	# A slow sway, so the ship never sits dead still on calm water
	pitch += sin(time * 0.9) * 0.012
	roll += sin(time * 0.7 + 1.3) * 0.035
	rotation = Vector3(lerp_angle(rotation.x, pitch, k), heading, lerp_angle(rotation.z, roll, k))

func _wave_at(p: Vector3, time: float) -> float:
	return Waves.height(p.x, p.z, time)
