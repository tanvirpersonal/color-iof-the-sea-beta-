extends Node
# Ocean ambience, periodic sea shanty refrains, gulls, and procedural nautical SFX
# (ship brass bell, discovery fanfare, whale song, footsteps, spyglass brass click).

const RATE := 16000

var audio_cfg := {"master": 1.0, "music": 0.75, "muted": false}

var _waves: AudioStreamPlayer
var _gull: AudioStreamPlayer
var _coin: AudioStreamPlayer
var _theme: AudioStreamPlayer
var _bell: AudioStreamPlayer
var _fanfare: AudioStreamPlayer
var _whale: AudioStreamPlayer
var _step_sand: AudioStreamPlayer
var _step_wood: AudioStreamPlayer
var _spy_click: AudioStreamPlayer

var _next_gull := 4.0
var _next_theme := 28.0

func _player(file: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/09_audio_music/%s.wav" % file)
	p.volume_db = db
	add_child(p)
	return p

func _synth_player(samples: PackedFloat32Array, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _wav(samples)
	p.volume_db = db
	add_child(p)
	return p

func _ready() -> void:
	_waves = _player("ocean_waves_loop", -14.0)
	_gull = _player("seagull", -16.0)
	_coin = _player("coin_pickup", -8.0)
	_theme = _player("sea_shanty_theme", -18.0)

	_bell = _synth_player(_make_bell(), -10.0)
	_fanfare = _synth_player(_make_fanfare(), -11.0)
	_whale = _synth_player(_make_whale_song(), -12.0)
	_step_sand = _synth_player(_make_step(true), -16.0)
	_step_wood = _synth_player(_make_step(false), -15.0)
	_spy_click = _synth_player(_make_click(), -14.0)

	_waves.finished.connect(_waves.play)
	_waves.play()
	apply_audio(Quality.load_audio())
	if not audio_cfg.muted and audio_cfg.music > 0.05:
		_theme.play()

func _exit_tree() -> void:
	for p in [_waves, _gull, _coin, _theme, _bell, _fanfare, _whale, _step_sand, _step_wood, _spy_click]:
		if is_instance_valid(p):
			p.stop()
			p.stream = null

func apply_audio(cfg: Dictionary) -> void:
	audio_cfg = cfg.duplicate()
	var idx := AudioServer.get_bus_index("Master")
	if idx >= 0:
		AudioServer.set_bus_mute(idx, bool(audio_cfg.muted))
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(float(audio_cfg.master), 0.0001)))
	var mv := float(audio_cfg.music)
	if _theme:
		_theme.volume_db = linear_to_db(maxf(mv * 0.16, 0.0001))

func coin() -> void:
	_coin.pitch_scale = randf_range(0.96, 1.08)
	_coin.play()

func bell() -> void:
	_bell.pitch_scale = randf_range(0.97, 1.03)
	_bell.play()

func fanfare() -> void:
	_fanfare.play()

func whale_call() -> void:
	_whale.pitch_scale = randf_range(0.88, 1.12)
	_whale.play()

func footstep(ashore: bool) -> void:
	var p := _step_sand if ashore else _step_wood
	p.pitch_scale = randf_range(0.85, 1.18)
	p.play()

func spyglass_click(opening: bool) -> void:
	_spy_click.pitch_scale = 1.15 if opening else 0.85
	_spy_click.play()

# near is 0 on open sea and 1 beside an island
func update(delta: float, near: float, storm: float) -> void:
	_waves.volume_db = lerpf(-18.0, -9.0, maxf(near, storm))
	_next_gull -= delta
	if _next_gull <= 0.0:
		_next_gull = randf_range(5.0, 14.0)
		if near > 0.2 and storm < 0.5:
			_gull.pitch_scale = randf_range(0.85, 1.15)
			_gull.play()

	# Periodically replay the gentle sea shanty when sailing in calm/fair weather
	var mv := float(audio_cfg.music)
	var target_music := mv * 0.16 * (1.0 - storm * 0.65)
	_theme.volume_db = linear_to_db(maxf(target_music, 0.0001))
	if not _theme.playing and mv > 0.05 and delta > 0.0:
		_next_theme -= delta
		if _next_theme <= 0.0:
			_next_theme = randf_range(28.0, 48.0)
			if storm < 0.6:
				_theme.play()

func _make_bell() -> PackedFloat32Array:
	# Authentic double maritime brass ship bell strike
	var out := PackedFloat32Array()
	out.resize(int(1.6 * RATE))
	var partials := [[587.0, 1.0, 2.4], [1174.0, 0.45, 4.2], [1760.0, 0.25, 6.0], [2480.0, 0.15, 8.5]]
	for i in out.size():
		var t := float(i) / RATE
		var s := 0.0
		for strike: float in [0.0, 0.34]:
			if t >= strike:
				var dt: float = t - strike
				for p in partials:
					s += sin(TAU * p[0] * dt) * p[1] * exp(-dt * p[2])
		out[i] = clampf(s * 0.42, -1.0, 1.0)
	return out

func _make_fanfare() -> PackedFloat32Array:
	# Warm maritime discovery triad (D4 -> F#4 -> A4 -> D5)
	var freqs := [293.66, 369.99, 440.0, 587.33]
	var starts := [0.0, 0.12, 0.24, 0.38]
	var out := PackedFloat32Array()
	out.resize(int(1.4 * RATE))
	for i in out.size():
		var t := float(i) / RATE
		var s := 0.0
		for n in freqs.size():
			if t >= starts[n]:
				var dt: float = t - float(starts[n])
				var env := minf(dt * 45.0, 1.0) * exp(-dt * 3.2)
				s += (sin(TAU * freqs[n] * dt) + 0.35 * sin(TAU * freqs[n] * 2.0 * dt)) * env * 0.28
		out[i] = clampf(s, -1.0, 1.0)
	return out

func _make_whale_song() -> PackedFloat32Array:
	# Deep resonant distant humpback whale glide
	var out := PackedFloat32Array()
	out.resize(int(2.8 * RATE))
	var phase := 0.0
	for i in out.size():
		var t := float(i) / out.size()
		var freq := lerpf(165.0, 88.0, t) + sin(t * TAU * 2.0) * 14.0
		phase += TAU * freq / RATE
		var env := sin(t * PI) * sin(t * PI)
		out[i] = (sin(phase) * 0.65 + sin(phase * 2.0) * 0.25 + sin(phase * 0.5) * 0.2) * env * 0.55
	return out

func _make_step(is_sand: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(0.11 * RATE))
	var v := 0.0
	for i in out.size():
		var t := float(i) / out.size()
		if is_sand:
			v += (randf_range(-1.0, 1.0) - v) * 0.38
			out[i] = v * sin(t * PI) * 0.45
		else:
			var thud := sin(TAU * lerpf(145.0, 68.0, t) * (float(i) / RATE)) * exp(-t * 9.0)
			v += (randf_range(-1.0, 1.0) - v) * 0.25
			out[i] = (thud * 0.7 + v * exp(-t * 14.0) * 0.25) * 0.65
	return out

func _make_click() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(0.08 * RATE))
	for i in out.size():
		var t := float(i) / RATE
		out[i] = (sin(TAU * 1450.0 * t) * 0.5 + sin(TAU * 2890.0 * t) * 0.3) * exp(-t * 55.0)
	return out

func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
