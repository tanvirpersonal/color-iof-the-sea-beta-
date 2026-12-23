extends Node
# Shore sound: rolling waves, gulls near land and a chime for each coin.

var _waves := _player("ocean_waves_loop", -14.0)
var _gull := _player("seagull", -16.0)
var _coin := _player("coin_pickup", -8.0)
var _theme := _player("sea_shanty_theme", -18.0)
var _next_gull := 4.0

func _player(file: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/09_audio_music/%s.wav" % file)
	p.volume_db = db
	add_child(p)
	return p

func _ready() -> void:
	_waves.finished.connect(_waves.play)
	_waves.play()
	_theme.play()

func coin() -> void:
	_coin.play()

# near is 0 on open sea and 1 beside an island
func update(delta: float, near: float, storm: float) -> void:
	_waves.volume_db = lerpf(-18.0, -9.0, maxf(near, storm))
	_next_gull -= delta
	if _next_gull <= 0.0:
		_next_gull = randf_range(5.0, 14.0)
		if near > 0.2 and storm < 0.5:
			_gull.pitch_scale = randf_range(0.85, 1.15)
			_gull.play()
