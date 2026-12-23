extends Node
# Sounds of the ship herself, generated in code: water along the hull, creaking timber, snapping canvas.

const RATE := 22050

var _water := AudioStreamPlayer.new()
var _creak := AudioStreamPlayer.new()
var _canvas := AudioStreamPlayer.new()
var _next_creak := 3.0
var _last_sail := -1.0
var _flap_wait := 0.0

func _ready() -> void:
	_water.stream = _wav(_rush(3.0), true)
	_water.volume_db = -80.0
	_creak.stream = _wav(_groan(0.9), false)
	_canvas.stream = _wav(_flap(0.8), false)
	for player in [_water, _creak, _canvas]:
		add_child(player)
	_water.play()

func _exit_tree() -> void:
	for player in [_water, _creak, _canvas]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null

func update(delta: float, ship: Node3D, storm: float) -> void:
	var pace := clampf(ship.speed / 14.0, 0.0, 1.0)
	_water.volume_db = linear_to_db(maxf(pace * 0.6, 0.0001))
	_water.pitch_scale = 0.8 + pace * 0.5
	_next_creak -= delta
	if delta > 0.0 and _next_creak <= 0.0:
		_next_creak = randf_range(3.0, 9.0) * (1.0 - storm * 0.6)
		_creak.pitch_scale = randf_range(0.7, 1.25)
		_creak.volume_db = linear_to_db(0.25 + storm * 0.5)
		_creak.play()
	# Canvas snaps once each time the sails start to move
	_flap_wait -= delta
	var sail: float = ship.sail
	if _last_sail >= 0.0 and absf(sail - _last_sail) > 0.001 and _flap_wait <= 0.0:
		_flap_wait = 0.9
		_canvas.play()
	_last_sail = sail

# Soft hiss that swells and falls, joined smoothly end to start
func _rush(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var v := 0.0
	for i in out.size():
		v += (randf_range(-1.0, 1.0) - v) * 0.22
		out[i] = v * (0.75 + 0.25 * sin(TAU * i / out.size() * 4.0))
	var join := RATE / 10
	for i in join:
		var t := float(i) / join
		out[i] = lerpf(out[out.size() - join + i], out[i], t)
	return out.slice(0, out.size() - join)

# Stuttering low tone, like wood under strain
func _groan(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var phase := 0.0
	for i in out.size():
		var t := float(i) / out.size()
		phase += (38.0 + 30.0 * t + randf_range(-9.0, 9.0)) / RATE
		out[i] = pow(fposmod(phase, 1.0), 6.0) * sin(t * PI) * 0.6
	return out

# A few quick slaps of cloth
func _flap(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var v := 0.0
	for i in out.size():
		var t := float(i) / out.size()
		v += (randf_range(-1.0, 1.0) - v) * 0.35
		out[i] = v * exp(-fposmod(t * 5.0, 1.0) * 7.0) * (1.0 - t)
	return out

func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav
