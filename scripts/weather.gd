extends Node3D
# Weather engine: states that follow one another naturally, each part changing at its own pace.
# Keys: 1 clear, 2 rain, 3 storm, 4 fog, 0 automatic.

const RATE := 16000
signal thunder_clapped(intensity: float)

# storm = darkness of the sky and sea, then cloud cover, rainfall, mist, wind strength
const STATES := {
	"Clear": {"storm": 0.0, "cloud": 0.15, "rain": 0.0, "fog": 0.0, "wind": 0.3, "next": ["Clear", "Cloudy", "Cloudy", "Fog"]},
	"Cloudy": {"storm": 0.08, "cloud": 0.55, "rain": 0.0, "fog": 0.0, "wind": 0.45, "next": ["Clear", "Clear", "Overcast"]},
	"Overcast": {"storm": 0.3, "cloud": 0.95, "rain": 0.0, "fog": 0.1, "wind": 0.55, "next": ["Cloudy", "Drizzle", "Rain"]},
	"Drizzle": {"storm": 0.35, "cloud": 0.9, "rain": 0.2, "fog": 0.35, "wind": 0.4, "next": ["Overcast", "Cloudy", "Rain"]},
	"Rain": {"storm": 0.58, "cloud": 1.0, "rain": 0.65, "fog": 0.3, "wind": 0.65, "next": ["Drizzle", "Overcast", "Storm"]},
	"Storm": {"storm": 1.0, "cloud": 1.0, "rain": 1.0, "fog": 0.4, "wind": 1.0, "next": ["Rain", "Rain", "Overcast"]},
	"Fog": {"storm": 0.05, "cloud": 0.4, "rain": 0.0, "fog": 1.0, "wind": 0.12, "next": ["Clear", "Cloudy"]}}
# Seconds for a full change: clouds gather first, rain follows, the sea is slowest
const PACE := {"cloud": 18.0, "storm": 25.0, "rain": 14.0, "fog": 30.0, "wind": 16.0, "sea": 45.0}

var state := "Clear"
var cloud := 0.15
var rain := 0.0
var fog := 0.0
# Night has its own mist: usually none, sometimes thin, now and then a thick eerie one
var night_fog := 0.0
var _night_roll := 0.0
var sea := 0.0
var rainbow := 0.0

var storm := 0.0
var flash := 0.0
var bolt := 0.0
var _gusts := GPUParticles3D.new()
var _gust_mat := ParticleProcessMaterial.new()
var _target := 0.0
var _auto := true
var _next_change := 40.0
var _next_strike := 4.0
var _strike_age := 10.0
var _thunder_in := -1.0
var _rain := GPUParticles3D.new()
var _rain_mat := ParticleProcessMaterial.new()
var _splash := GPUParticles3D.new()
var _splash_mat := ShaderMaterial.new()
var _time := 0.0
var _wind_sound := AudioStreamPlayer.new()
var _rain_sound := AudioStreamPlayer.new()
var _thunder := AudioStreamPlayer.new()

func _ready() -> void:
	_setup_rain()
	_setup_splashes()
	_setup_gusts()
	# Sounds are generated here, no audio files needed (compact loops for fast mobile startup)
	_wind_sound.stream = _make_noise(2.0, 0.04, true, false)
	_rain_sound.stream = _make_noise(1.8, 0.65, true, false)
	_thunder.stream = _make_noise(2.8, 0.016, false, true)
	for player in [_wind_sound, _rain_sound, _thunder]:
		add_child(player)
	_wind_sound.play()
	_rain_sound.play()

func _exit_tree() -> void:
	for player in [_wind_sound, _rain_sound, _thunder]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null

func hold(level: float) -> void:
	_auto = false
	_enter("Clear" if level < 0.3 else ("Rain" if level < 0.8 else "Storm"))
	for key in ["storm", "cloud", "rain", "fog"]:
		set(key, STATES[state][key])
	sea = storm

func release() -> void:
	_auto = true
	_next_change = 30.0

func cycle() -> void:
	var names := STATES.keys()
	var next := 0 if _auto else names.find(state) + 1
	if next >= names.size():
		release()
	else:
		_auto = false
		_enter(names[next])

func _enter(name: String) -> void:
	state = name
	_target = STATES[name].storm

func is_auto() -> bool:
	return _auto

func target() -> float:
	return _target

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var pick: String = {KEY_1: "Clear", KEY_2: "Rain", KEY_3: "Storm", KEY_4: "Fog"}.get(event.physical_keycode, "")
	if pick:
		_auto = false
		_enter(pick)
	elif event.physical_keycode == KEY_0:
		_auto = true

func _roll_night_fog(delta: float) -> void:
	if not _auto or Nature.night() < 0.6:
		night_fog = 0.0
		_night_roll = 0.0  # roll again as soon as night falls
		return
	_night_roll -= delta
	if _night_roll <= 0.0:
		_night_roll = randf_range(40.0, 80.0)
		var dice := randf()
		night_fog = 1.0 if dice < 0.2 else (0.5 if dice < 0.5 else 0.0)

func title() -> String:
	if night_fog > 0.8:
		return "Eerie Fog"
	return "Night Mist" if night_fog > 0.0 and state in ["Clear", "Cloudy"] else state

func update(delta: float, center: Vector3) -> void:
	if _auto:
		_next_change -= delta
		if _next_change <= 0.0:
			_enter(STATES[state].next.pick_random())
			_next_change = randf_range(45.0, 90.0)
	_roll_night_fog(delta)
	var goal: Dictionary = STATES[state]
	for key in ["storm", "cloud", "rain"]:
		set(key, move_toward(get(key), goal[key], delta / PACE[key]))
	fog = move_toward(fog, maxf(goal.fog, night_fog), delta / PACE.fog)
	sea = move_toward(sea, goal.storm, delta / PACE.sea)
	Nature.base_wind = move_toward(Nature.base_wind, goal.wind, delta / PACE.wind)
	Waves.storm = sea
	# A rainbow shows for a while when the rain clears
	var clearing: bool = rain > 0.03 and goal.rain < rain and cloud < 0.97
	rainbow = move_toward(rainbow, 1.0 if clearing else 0.0, delta / (6.0 if clearing else 30.0))

	_rain.position = center + Vector3(0, 22, 0)
	_rain.emitting = rain > 0.01
	_rain.amount_ratio = maxf(rain, 0.01)
	_rain_mat.direction = (Nature.wind() * 0.7 * Nature.wind_power + Vector3.DOWN).normalized()

	_time += delta
	_splash.position = Vector3(center.x, 0, center.z)
	_splash.emitting = rain > 0.01
	_splash.amount_ratio = maxf(rain, 0.01)
	_splash.speed_scale = 0.0 if delta == 0.0 else 1.0
	_splash_mat.set_shader_parameter("waves", Waves.params())
	_splash_mat.set_shader_parameter("wave_time", _time)

	_gusts.position = center + Vector3(0, 7, 0)
	_gust_mat.direction = Nature.wind()
	_gusts.amount_ratio = lerpf(0.15, 1.0, Nature.wind_power)
	_gusts.speed_scale = 0.0 if delta == 0.0 else 0.5 + Nature.wind_power
	_rain.speed_scale = 0.0 if delta == 0.0 else 1.0

	_strike_age += delta
	_next_strike -= delta
	if storm > 0.85 and _next_strike <= 0.0:
		_strike_age = 0.0
		bolt = randf_range(0.05, 1.0)
		_next_strike = randf_range(4.0, 14.0)
		var metres := randf_range(150.0, 1700.0)
		_thunder_in = metres / 343.0
		_thunder.volume_db = linear_to_db(clampf(1.2 - metres / 2000.0, 0.2, 1.0))
	# Two quick flickers
	flash = exp(-_strike_age * 14.0) + 0.7 * exp(-absf(_strike_age - 0.25) * 18.0)
	flash = minf(flash, 1.0) if _strike_age < 1.0 else 0.0
	if _thunder_in >= 0.0:
		_thunder_in -= delta
		if _thunder_in < 0.0:
			_thunder.pitch_scale = randf_range(0.7, 1.2)
			_thunder.play()
			thunder_clapped.emit(db_to_linear(_thunder.volume_db))

	_wind_sound.volume_db = linear_to_db(0.15 + Nature.wind_power * 0.85)
	_rain_sound.volume_db = linear_to_db(maxf(rain * 0.5, 0.0001))

func set_density(share: float) -> void:
	_rain.amount = maxi(120, roundi(8000 * share))
	_splash.amount = maxi(24, roundi(900 * share))
	_gusts.amount = maxi(10, roundi(140 * share))

func _setup_rain() -> void:
	_rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_mat.emission_box_extents = Vector3(45, 4, 45)
	_rain_mat.spread = 4.0
	_rain_mat.initial_velocity_min = 26.0
	_rain_mat.initial_velocity_max = 40.0
	_rain_mat.gravity = Vector3.ZERO
	_rain_mat.particle_flag_align_y = true
	var drop := QuadMesh.new()
	drop.size = Vector2(0.022, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/rain.gdshader")
	drop.material = mat
	_rain.process_material = _rain_mat
	_rain.draw_pass_1 = drop
	_rain.amount = 8000
	_rain.lifetime = 0.85
	_rain.local_coords = false
	_rain.visibility_aabb = AABB(Vector3(-80, -50, -80), Vector3(160, 70, 160))
	_rain.emitting = false
	add_child(_rain)

# Rings on the sea where drops land
func _setup_splashes() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(25, 0, 25)
	process.gravity = Vector3.ZERO
	var ring := PlaneMesh.new()
	ring.size = Vector2(0.6, 0.6)
	_splash_mat.shader = preload("res://shaders/ripple.gdshader")
	ring.material = _splash_mat
	_splash.process_material = process
	_splash.draw_pass_1 = ring
	_splash.amount = 900
	_splash.lifetime = 0.5
	_splash.randomness = 1.0
	_splash.local_coords = false
	_splash.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 20, 80))
	_splash.emitting = false
	add_child(_splash)

# Thin streaks in the air that show where the wind goes
func _setup_gusts() -> void:
	_gust_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_gust_mat.emission_box_extents = Vector3(50, 7, 50)
	_gust_mat.spread = 3.0
	_gust_mat.initial_velocity_min = 10.0
	_gust_mat.initial_velocity_max = 18.0
	_gust_mat.gravity = Vector3.ZERO
	_gust_mat.particle_flag_align_y = true
	var fade := Curve.new()
	for point in [Vector2(0, 0), Vector2(0.5, 1), Vector2(1, 0)]:
		fade.add_point(point)
	var curve := CurveTexture.new()
	curve.curve = fade
	_gust_mat.scale_curve = curve
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 2.2, 0.012)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.85, 0.9, 1.0, 0.09)
	streak.material = mat
	_gusts.process_material = _gust_mat
	_gusts.draw_pass_1 = streak
	_gusts.amount = 140
	_gusts.lifetime = 2.2
	_gusts.local_coords = false
	_gusts.visibility_aabb = AABB(Vector3(-90, -20, -90), Vector3(180, 40, 180))
	add_child(_gusts)

# Filtered noise: low "smooth" gives a rumble, high gives a hiss
func _make_noise(seconds: float, smooth: float, loop: bool, fade: bool) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var v := 0.0
	var gain := 0.35 / sqrt(smooth)
	for i in count:
		v += (randf_range(-1.0, 1.0) - v) * smooth
		var s := v * gain
		if fade:
			var t := float(i) / count
			s *= minf(t * 40.0, 1.0) * pow(1.0 - t, 2.0) * (1.0 + 0.6 * sin(t * 37.0))
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	return wav
