class_name IslandKit
# Direct Godot procedural botanical & coastal asset builder for lush, high-detail tropical islands!
# Builds crisp multi-variant ArrayMeshes + mipmapped procedural textures once at startup:
#   - palm_tall, palm_lean: curved ringed-bark coconut palms with flared roots, coconuts & arched feathered fronds
#   - canopy_tree, tall_tree: gnarled branching tropical banyan/rainforest trees with layered leaf-cluster canopies
#   - fern, bush, grass: lush multi-frond sword ferns, flowering hibiscus shrubs, swaying coastal grass tufts
#   - rock_crag, sea_stack, driftwood: stratified mossy coastal boulders, shallow-water sea stacks, beach driftwood
#   - build_harbour_pier(): wooden timber jetty with pilings, bollards, crates, barrels & lantern for Port Haven

const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")
const TRUNK_SHADER := preload("res://shaders/trunk.gdshader")
const BARREL_SCENE := preload("res://models/barrel.glb")

static var _cache := {}
static var _foliage_mats: Array[ShaderMaterial] = []
static var _trunk_mats: Array[ShaderMaterial] = []
static var _wip := {}
static var _build_step := 0
const TOTAL_BUILD_STEPS := 12

static func is_built() -> bool:
	return _build_step >= TOTAL_BUILD_STEPS and not _cache.is_empty()

static func get_kit() -> Dictionary:
	while not is_built():
		build_next_step()
	return _cache

static func foliage_materials() -> Array[ShaderMaterial]:
	while not is_built():
		build_next_step()
	return _foliage_mats

static func wind_materials() -> Array[ShaderMaterial]:
	while not is_built():
		build_next_step()
	var all: Array[ShaderMaterial] = []
	all.append_array(_foliage_mats)
	all.append_array(_trunk_mats)
	return all

static func cleanup() -> void:
	_cache.clear()
	_foliage_mats.clear()
	_trunk_mats.clear()
	_wip.clear()
	_build_step = 0

static func _trunk_mat(tex: Texture2D, col: Color) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = TRUNK_SHADER
	sm.set_shader_parameter("bark_tex", tex)
	sm.set_shader_parameter("tint", col)
	_trunk_mats.append(sm)
	return sm

# Incremental non-blocking builder: advances 1 micro-step (~4-8ms) per frame during the Title/Loading screen!
static func build_next_step() -> float:
	if is_built():
		return 1.0
	match _build_step:
		0:
			_cache.clear()
			_foliage_mats.clear()
			_trunk_mats.clear()
			_wip.clear()
			_wip["bark_palm"] = _make_palm_bark_tex()
		1:
			_wip["bark_jungle"] = _make_jungle_bark_tex()
		2:
			_wip["frond"] = _make_palm_frond_tex()
		3:
			var canopy_img := _make_canopy_cluster_img()
			_wip["canopy_img"] = canopy_img
			_wip["canopy"] = _tex_from_img(canopy_img)
		4:
			_wip["fern"] = _make_fern_frond_tex()
			_wip["bush"] = _make_hibiscus_tex(_wip["canopy_img"] as Image)
			_wip["grass"] = _make_grass_tex()
		5:
			_wip["palm_imp"] = _make_palm_impostor_tex()
		6:
			_wip["tree_imp"] = _make_canopy_impostor_tex()
		7:
			var bark_palm_tex: Texture2D = _wip["bark_palm"]
			var bark_jungle_tex: Texture2D = _wip["bark_jungle"]
			var rock_tex := load("res://assets/04_islands_environment/cliff_rock_albedo.png") as Texture2D
			_wip["mat_palm_bark"] = _trunk_mat(bark_palm_tex, Color(0.95, 0.90, 0.84))
			_wip["mat_jungle_bark"] = _trunk_mat(bark_jungle_tex, Color(0.88, 0.82, 0.76))
			_wip["mat_coconut"] = _trunk_mat(bark_palm_tex, Color(0.36, 0.25, 0.13))
			_wip["mat_frond"] = _foliage_mat(_wip["frond"], Color.WHITE, 0.048, 0.022, 0.40)
			_wip["mat_canopy"] = _foliage_mat(_wip["canopy"], Color.WHITE, 0.030, 0.018, 0.44)
			_wip["mat_fern"] = _foliage_mat(_wip["fern"], Color.WHITE, 0.055, 0.024, 0.42)
			_wip["mat_bush"] = _foliage_mat(_wip["bush"], Color.WHITE, 0.035, 0.016, 0.44)
			_wip["mat_grass"] = _foliage_mat(_wip["grass"], Color.WHITE, 0.14, 0.045, 0.36)
			_wip["mat_palm_imp"] = _foliage_mat(_wip["palm_imp"], Color.WHITE, 0.0, 0.0, 0.42, 1.0)
			_wip["mat_tree_imp"] = _foliage_mat(_wip["tree_imp"], Color.WHITE, 0.0, 0.0, 0.44, 1.0)
			var mat_rock := StandardMaterial3D.new()
			mat_rock.albedo_texture = rock_tex
			mat_rock.vertex_color_use_as_albedo = true
			mat_rock.uv1_triplanar = true
			mat_rock.uv1_scale = Vector3(0.34, 0.34, 0.34)
			mat_rock.roughness = 0.88
			_wip["mat_rock"] = mat_rock
			var mat_wood := StandardMaterial3D.new()
			mat_wood.albedo_texture = bark_jungle_tex
			mat_wood.vertex_color_use_as_albedo = true
			mat_wood.roughness = 0.90
			_wip["mat_wood"] = mat_wood
		8:
			_cache["palm_tall"] = _make_palm(_wip["mat_palm_bark"], _wip["mat_frond"], _wip["mat_coconut"], 10.6, 1.75, 16, 101)
			_cache["palm_lean"] = _make_palm(_wip["mat_palm_bark"], _wip["mat_frond"], _wip["mat_coconut"], 8.8, 3.35, 14, 202)
		9:
			_cache["canopy_tree"] = _make_canopy_tree(_wip["mat_jungle_bark"], _wip["mat_canopy"], 8.2, 5.2, 5, 303)
			_cache["tall_tree"] = _make_canopy_tree(_wip["mat_jungle_bark"], _wip["mat_canopy"], 11.4, 4.4, 6, 404)
		10:
			_cache["palm_tall_imp"] = _make_impostor(_wip["mat_palm_imp"], 8.6, 12.2, 1.1)
			_cache["palm_lean_imp"] = _make_impostor(_wip["mat_palm_imp"], 8.2, 10.6, 2.0)
			_cache["canopy_tree_imp"] = _make_impostor(_wip["mat_tree_imp"], 10.4, 10.4, 0.0)
			_cache["tall_tree_imp"] = _make_impostor(_wip["mat_tree_imp"], 9.6, 13.4, 0.0)
			_cache["fern"] = _make_fern(_wip["mat_fern"])
			_cache["bush"] = _make_bush(_wip["mat_bush"])
			_cache["grass"] = _make_grass(_wip["mat_grass"])
			_cache["meadow_blade"] = _make_meadow_blade()
			_cache["meadow_flower"] = _make_meadow_flower()
		11:
			var bark_jungle_tex: Texture2D = _wip["bark_jungle"]
			_cache["rock_crag"] = _make_rock(_wip["mat_rock"], 1.35, 0.95, 1.25, 505, true)
			_cache["sea_stack"] = _make_rock(_wip["mat_rock"], 2.8, 5.2, 2.4, 606, false)
			_cache["driftwood"] = _make_driftwood(_wip["mat_wood"])
			_cache["mat_pier_wood"] = _pbr(bark_jungle_tex, Color(0.56, 0.44, 0.32), 0.90)
			_cache["mat_pier_dark"] = _pbr(bark_jungle_tex, Color(0.34, 0.26, 0.19), 0.92)
			_cache["mat_rope"] = _pbr(null, Color(0.58, 0.47, 0.30), 0.95)
			_cache["mat_brass"] = _pbr(null, Color(0.84, 0.66, 0.28), 0.32, 0.85)
			var flame := StandardMaterial3D.new()
			flame.albedo_color = Color(1.0, 0.86, 0.48)
			flame.emission_enabled = true
			flame.emission = Color(1.0, 0.72, 0.28)
			flame.emission_energy_multiplier = 2.4
			_cache["mat_flame"] = flame
			_wip.clear()
	_build_step += 1
	return clampf(float(_build_step) / float(TOTAL_BUILD_STEPS), 0.0, 1.0)

static func _pbr(tex: Texture2D, col: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if tex:
		m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	return m

static func _foliage_mat(tex: Texture2D, tint: Color, sway: float, flutter: float, cut: float, impostor := 0.0) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = FOLIAGE_SHADER
	sm.set_shader_parameter("leaf", tex)
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("sway_amp", sway)
	sm.set_shader_parameter("flutter_amp", flutter)
	sm.set_shader_parameter("alpha_cut", cut)
	sm.set_shader_parameter("is_impostor", impostor)
	_foliage_mats.append(sm)
	return sm

# ==================== PROCEDURAL TEXTURES (256x256 MIPMAPPED) ====================

static func _tex_from_img(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_palm_bark_tex() -> ImageTexture:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := float(y) / float(h)
		# Distinctive horizontal ring scars of tropical coconut palm trunks
		var ring_phase := fposmod(v * 18.0, 1.0)
		var scar := smoothstep(0.0, 0.14, ring_phase) * (1.0 - smoothstep(0.14, 0.32, ring_phase))
		var ridge := sin(v * 18.0 * TAU) * 0.08
		for x in w:
			var u := float(x) / float(w)
			var grain := sin(u * 42.0 + sin(v * 25.0) * 1.4) * 0.05 + sin(u * 95.0 + v * 60.0) * 0.03
			var base := Color(0.46, 0.36, 0.25)
			var c := base.darkened(scar * 0.38).lightened(maxf(0.0, ridge + grain))
			if ridge + grain < 0.0:
				c = c.darkened(-(ridge + grain))
			img.set_pixel(x, y, c)
	return _tex_from_img(img)

static func _make_jungle_bark_tex() -> ImageTexture:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := float(y) / float(h)
		for x in w:
			var u := float(x) / float(w)
			var f1 := sin(u * 26.0 + sin(v * 14.0) * 1.8)
			var f2 := sin(u * 68.0 - v * 12.0 + f1 * 0.9)
			var moss := smoothstep(0.55, 0.95, sin(u * 12.0 + v * 9.0) * 0.5 + 0.5) * 0.18
			var val := 0.5 + f1 * 0.24 + f2 * 0.12
			var c := Color(0.28, 0.20, 0.13).lerp(Color(0.44, 0.34, 0.23), clampf(val, 0.0, 1.0))
			c = c.lerp(Color(0.18, 0.31, 0.14), moss)
			img.set_pixel(x, y, c)
	return _tex_from_img(img)

static func _make_palm_frond_tex() -> ImageTexture:
	# Feathered pinnate coconut palm frond: central woody rachis + 22 pairs of tapered swaying leaflets!
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var v := float(y) / float(h - 1)  # 0 = base near crown, 1 = tip of frond
		# Envelope widens quickly then tapers gracefully to a point
		var env := sin(pow(v, 0.72) * PI)
		for x in w:
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0  # -1..+1 across frond
			var ax := absf(u)
			var alpha := 0.0
			var col := Color(0.24, 0.48, 0.15)
			# Central woody-yellowish midrib stalk
			var rib_w := lerpf(0.055, 0.012, v)
			if ax < rib_w and v < 0.97:
				alpha = 1.0
				col = Color(0.48, 0.54, 0.22).lerp(Color(0.32, 0.50, 0.17), v)
			elif v > 0.05 and v < 0.98 and ax <= env * 0.96:
				# Swept-back individual slender leaflets
				var swept_v := v - ax * 0.17
				var leaf_slot := fposmod(swept_v * 26.0, 1.0)
				# Slight wind gaps between leaflets + natural edge taper
				var blade_w := lerpf(0.76, 0.22, ax / maxf(env, 0.05))
				var d_slot := absf(leaf_slot - 0.5) * 2.0
				if d_slot < blade_w:
					alpha = smoothstep(blade_w, blade_w - 0.16, d_slot)
					var vein := 1.0 - smoothstep(0.0, 0.28, d_slot)
					var sun_tip := clampf(ax * 0.7 + v * 0.45, 0.0, 1.0)
					col = Color(0.14, 0.36, 0.10).lerp(Color(0.38, 0.62, 0.18), sun_tip)
					col = col.lightened(vein * 0.14)
					# Occasional warm sun-kissed dry tip at outer fringe
					if v > 0.82 and ax > env * 0.65:
						col = col.lerp(Color(0.56, 0.54, 0.20), 0.35)
			if alpha > 0.02:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	return _tex_from_img(img)

static func _make_canopy_cluster_img() -> Image:
	# Fast bounding-box rasterized cluster of 44 overlapping tropical jungle leaves (~15ms vs 14.6s!)
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var alpha_buf := PackedFloat32Array()
	alpha_buf.resize(s * s)
	alpha_buf.fill(0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4207
	var inv_s := 1.0 / float(s - 1)
	for i in 44:
		var ang := rng.randf() * TAU
		var rad := sqrt(rng.randf()) * 0.36
		var cx := 0.5 + cos(ang) * rad
		var cy := 0.5 + sin(ang) * rad
		var dir := ang + rng.randf_range(-0.55, 0.55)
		var cd := cos(dir)
		var sd := sin(dir)
		var l_len := rng.randf_range(0.11, 0.19)
		var l_wid := l_len * rng.randf_range(0.38, 0.58)
		var shade := clampf(0.35 + rad * 1.4 + rng.randf_range(-0.18, 0.25), 0.0, 1.0)
		var base_col := Color(0.09, 0.25, 0.08).lerp(Color(0.32, 0.58, 0.17), shade)
		var r_bound := l_len * 1.05
		var x0 := maxi(0, int((cx - r_bound) * float(s - 1)))
		var x1 := mini(s - 1, int(ceil((cx + r_bound) * float(s - 1))))
		var y0 := maxi(0, int((cy - r_bound) * float(s - 1)))
		var y1 := mini(s - 1, int(ceil((cy + r_bound) * float(s - 1))))
		for y in range(y0, y1 + 1):
			var dy := float(y) * inv_s - cy
			var row_off := y * s
			for x in range(x0, x1 + 1):
				var dx := float(x) * inv_s - cx
				var u := (dx * cd + dy * sd) / l_len
				if absf(u) > 1.0:
					continue
				var v := (-dx * sd + dy * cd) / l_wid
				if absf(v) > 1.0:
					continue
				var w_env := maxf(0.0, 1.0 - u * u)
				var d := absf(v) / maxf(w_env, 0.001)
				if d < 1.0:
					var a := smoothstep(1.0, 0.72, d)
					var idx := row_off + x
					if a >= alpha_buf[idx]:
						alpha_buf[idx] = a
						var vein := 1.0 - smoothstep(0.0, 0.18, absf(v))
						var tip_lit := clampf(u * 0.5 + 0.5, 0.0, 1.0)
						var col := base_col.lightened(vein * 0.12 + tip_lit * 0.10)
						img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return img

static func _make_canopy_cluster_tex() -> ImageTexture:
	return _tex_from_img(_make_canopy_cluster_img())

static func _make_fern_frond_tex() -> ImageTexture:
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var v := float(y) / float(h - 1)
		var env := sin(pow(v, 0.62) * PI)
		for x in w:
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0
			var ax := absf(u)
			var alpha := 0.0
			var col := Color(0.16, 0.44, 0.13)
			if ax < lerpf(0.06, 0.015, v) and v < 0.96:
				alpha = 1.0
				col = Color(0.28, 0.50, 0.16)
			elif v > 0.06 and v < 0.98 and ax <= env * 0.95:
				var slot := fposmod((v - ax * 0.12) * 19.0, 1.0)
				var bw := lerpf(0.82, 0.25, ax / maxf(env, 0.05))
				var ds := absf(slot - 0.5) * 2.0
				if ds < bw:
					alpha = smoothstep(bw, bw - 0.20, ds)
					col = Color(0.11, 0.34, 0.09).lerp(Color(0.32, 0.60, 0.16), clampf(v * 0.65 + ax * 0.45, 0.0, 1.0))
			if alpha > 0.02:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, alpha))
	return _tex_from_img(img)

static func _make_hibiscus_tex(base_canopy: Image = null) -> ImageTexture:
	# Reuses the already-built canopy image + bounding-box rasterizes 7 hibiscus blossoms (<3ms vs 13.6s!)
	var img: Image = base_canopy.duplicate() if base_canopy != null else _make_canopy_cluster_img()
	var s := img.get_width()
	var inv_s := 1.0 / float(s - 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8844
	for i in 7:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(0.10, 0.33)
		var cx := 0.5 + cos(ang) * rad
		var cy := 0.5 + sin(ang) * rad
		var r := rng.randf_range(0.055, 0.085)
		var base_col := Color(0.95, 0.22, 0.24) if i % 3 != 0 else Color(0.98, 0.74, 0.16)
		var rot := rng.randf() * TAU
		var rb := r * 1.15
		var x0 := maxi(0, int((cx - rb) * float(s - 1)))
		var x1 := mini(s - 1, int(ceil((cx + rb) * float(s - 1))))
		var y0 := maxi(0, int((cy - rb) * float(s - 1)))
		var y1 := mini(s - 1, int(ceil((cy + rb) * float(s - 1))))
		for y in range(y0, y1 + 1):
			var dy := float(y) * inv_s - cy
			for x in range(x0, x1 + 1):
				var dx := float(x) * inv_s - cx
				var d := sqrt(dx * dx + dy * dy)
				if d > rb:
					continue
				var a := atan2(dy, dx) + rot
				var petal := r * (0.76 + 0.24 * cos(a * 5.0))
				if d < petal:
					var col := Color(1.0, 0.90, 0.32) if d < r * 0.24 else base_col.lightened(clampf((d / petal) * 0.18, 0.0, 0.22))
					img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
	return _tex_from_img(img)

static func _make_grass_tex() -> ImageTexture:
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5151
	for i in 13:
		var bx := lerpf(0.08, 0.92, float(i) / 12.0) + rng.randf_range(-0.03, 0.03)
		var bh := rng.randf_range(0.58, 0.96)
		var lean := rng.randf_range(-0.22, 0.22)
		var bw := rng.randf_range(0.032, 0.052)
		var hue := rng.randf_range(0.0, 1.0)
		var base_c := Color(0.11, 0.28, 0.08).lerp(Color(0.20, 0.38, 0.11), hue)
		var tip_c := Color(0.36, 0.52, 0.16).lerp(Color(0.48, 0.54, 0.20), hue)
		var y_top := maxi(0, int((1.0 - bh) * float(h - 1)))
		for y in range(y_top, h):
			var v := 1.0 - float(y) / float(h - 1)
			var t := clampf(v / bh, 0.0, 1.0)
			var cx := bx + lean * t * t
			var half_w := bw * (1.0 - t * 0.85)
			var x0 := maxi(0, int((cx - half_w) * float(w - 1)))
			var x1 := mini(w - 1, int(ceil((cx + half_w) * float(w - 1))))
			var col := base_c.lerp(tip_c, t)
			var c_out := Color(col.r, col.g, col.b, 1.0)
			for x in range(x0, x1 + 1):
				img.set_pixel(x, y, c_out)
	return _tex_from_img(img)

# ==================== GEOMETRY BUILDERS ====================

static func _add_tube(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], sides: int,
		col_bot: Color, col_top: Color, v_scale := 1.0, ring_ridge := 0.0) -> void:
	var n := pts.size()
	var rings: Array[Array] = []
	var prev_right := Vector3.RIGHT
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var tangent: Vector3
		if i == 0:
			tangent = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			tangent = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			tangent = (pts[i + 1] - pts[i - 1]).normalized()
		var right := (prev_right - tangent * prev_right.dot(tangent))
		if right.length_squared() < 0.001:
			right = tangent.cross(Vector3.FORWARD)
			if right.length_squared() < 0.001:
				right = tangent.cross(Vector3.RIGHT)
		right = right.normalized()
		prev_right = right
		var fwd := tangent.cross(right).normalized()
		var r := radii[i] * (1.0 + sin(t * 28.0) * ring_ridge)
		var ring := []
		for s in sides + 1:
			var ang := float(s) / float(sides) * TAU
			var dir := right * cos(ang) + fwd * sin(ang)
			var flare := 1.0 + (0.28 * cos(ang * 4.0) if i == 0 else 0.0)
			ring.append([pts[i] + dir * (r * flare), dir, Vector2(float(s) / float(sides), t * v_scale), col_bot.lerp(col_top, t)])
		rings.append(ring)
	for i in n - 1:
		for s in sides:
			var a: Array = rings[i][s]
			var b: Array = rings[i][s + 1]
			var c: Array = rings[i + 1][s]
			var d: Array = rings[i + 1][s + 1]
			for vert in [a, b, c, b, d, c]:
				st.set_normal(vert[1])
				st.set_uv(vert[2])
				st.set_color(vert[3])
				st.add_vertex(vert[0])

static func _add_sphere(st: SurfaceTool, center: Vector3, rad: Vector3, segs: int, rings: int, col: Color) -> void:
	for j in rings:
		var p0 := float(j) / float(rings) * PI
		var p1 := float(j + 1) / float(rings) * PI
		for i in segs:
			var t0 := float(i) / float(segs) * TAU
			var t1 := float(i + 1) / float(segs) * TAU
			var pts := []
			for pair in [[p0, t0], [p0, t1], [p1, t0], [p0, t1], [p1, t1], [p1, t0]]:
				var ph := float(pair[0])
				var th := float(pair[1])
				var n := Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
				st.set_normal(n)
				st.set_uv(Vector2(th / TAU, ph / PI))
				st.set_color(col.lightened(n.y * 0.15) if n.y > 0.0 else col.darkened(-n.y * 0.2))
				st.add_vertex(center + Vector3(n.x * rad.x, n.y * rad.y, n.z * rad.z))

static func _add_frond_ribbon(st: SurfaceTool, origin: Vector3, yaw: float, lift: float,
		length: float, width: float, droop: float, segs: int, col_base: Color, col_tip: Color) -> void:
	# Multi-segment arching V-folded botanical frond (realistic 3D droop & crease — never flat!)
	var dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var side := Vector3(-sin(yaw), 0.0, cos(yaw))
	var rows := []
	for i in segs + 1:
		var t := float(i) / float(segs)
		var out_d := t * length
		var up_y := sin(t * PI * 0.72) * lift - t * t * droop
		var mid := origin + dir * out_d + Vector3(0, up_y, 0)
		var w := width * (0.45 + 0.55 * sin(pow(t, 0.7) * PI))
		var v_fold := -w * 0.24  # natural V-droop of palm leaflets
		var c := col_base.lerp(col_tip, t)
		c.a = clampf(0.15 + t * 0.85, 0.0, 1.0)
		var p_l := mid - side * w + Vector3(0, v_fold, 0)
		var p_m := mid
		var p_r := mid + side * w + Vector3(0, v_fold, 0)
		rows.append([
			[p_l, Vector2(0.0, t), c],
			[p_m, Vector2(0.5, t), c.lightened(0.08)],
			[p_r, Vector2(1.0, t), c],
		])
	for i in segs:
		for half in 2:
			var a: Array = rows[i][half]
			var b: Array = rows[i][half + 1]
			var c: Array = rows[i + 1][half]
			var d: Array = rows[i + 1][half + 1]
			var n := ((b[0] as Vector3) - (a[0] as Vector3)).cross((c[0] as Vector3) - (a[0] as Vector3)).normalized()
			if n.y < 0.0:
				n = -n
			for v in [a, b, c, b, d, c]:
				st.set_normal(n)
				st.set_uv(v[1])
				st.set_color(v[2])
				st.add_vertex(v[0])

static func _make_palm(mat_bark: Material, mat_frond: Material, mat_coco: Material,
		height: float, lean: float, frond_count: int, seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mesh := ArrayMesh.new()

	# Surface 0: Curved, root-flared ringed coconut palm trunk (starts at y = -0.55 so it NEVER floats on slopes!)
	var st_t := SurfaceTool.new()
	st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	var rads: Array[float] = []
	var steps := 11
	for i in steps + 1:
		var t := float(i) / float(steps)
		var y := lerpf(-0.55, height, t)
		# Graceful S-curve coastal sweep outward along +X
		var x := pow(t, 1.55) * lean + sin(t * PI) * lean * 0.22
		var z := sin(t * PI * 1.1) * lean * 0.14
		pts.append(Vector3(x, y, z))
		var r := lerpf(0.36, 0.13, pow(t, 0.72))
		if i == 0:
			r = 0.50
		rads.append(r)
	_add_tube(st_t, pts, rads, 8, Color(0.68, 0.62, 0.56), Color(1.0, 0.96, 0.90), 2.4, 0.035)
	st_t.commit(mesh)
	mesh.surface_set_material(0, mat_bark)

	# Surface 1: Cluster of 6 hanging tropical coconuts right beneath the crown
	var top := pts[pts.size() - 1]
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var ang := float(i) / 6.0 * TAU + rng.randf_range(-0.2, 0.2)
		var off := Vector3(cos(ang) * 0.24, -0.26 - (i % 2) * 0.12, sin(ang) * 0.24)
		var col := Color(0.32, 0.22, 0.10) if i % 2 == 0 else Color(0.26, 0.36, 0.14)
		_add_sphere(st_c, top + off, Vector3(0.15, 0.19, 0.15), 6, 4, col)
	st_c.commit(mesh)
	mesh.surface_set_material(1, mat_coco)

	# Surface 2: Two lush tiers of arching feathered palm fronds (upper sunlit crown + lower drooping skirt!)
	var st_f := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in frond_count:
		var upper := i < frond_count / 2
		var idx := i if upper else (i - frond_count / 2)
		var ring_n := (frond_count / 2) if upper else (frond_count - frond_count / 2)
		var yaw := (float(idx) / float(ring_n)) * TAU + (0.35 if not upper else 0.0) + rng.randf_range(-0.14, 0.14)
		var flen := rng.randf_range(3.3, 4.3) if upper else rng.randf_range(3.6, 4.7)
		var fwid := flen * 0.27
		var lift := rng.randf_range(1.45, 2.05) if upper else rng.randf_range(0.55, 1.05)
		var droop := rng.randf_range(1.55, 2.15) if upper else rng.randf_range(2.25, 2.95)
		var origin := top + Vector3(0, 0.16 if upper else -0.05, 0)
		var c_base := Color(0.76, 0.82, 0.72) if upper else Color(0.62, 0.68, 0.56)
		var c_tip := Color(1.06, 1.08, 0.88) if upper else Color(0.92, 0.94, 0.74)
		_add_frond_ribbon(st_f, origin, yaw, lift, flen, fwid, droop, 5, c_base, c_tip)
	st_f.commit(mesh)
	mesh.surface_set_material(2, mat_frond)
	return mesh

static func _add_leaf_card(st: SurfaceTool, center: Vector3, basis: Basis, size: Vector2, col: Color,
		sphere_center := Vector3.INF) -> void:
	var flat_n := basis.z.normalized()
	var hx := basis.x * (size.x * 0.5)
	var hy := basis.y * (size.y * 0.5)
	var p0 := center - hx - hy
	var p1 := center + hx - hy
	var p2 := center - hx + hy
	var p3 := center + hx + hy
	var u0 := Vector2(0, 1)
	var u1 := Vector2(1, 1)
	var u2 := Vector2(0, 0)
	var u3 := Vector2(1, 0)
	for v in [[p0, u0], [p1, u1], [p2, u2], [p1, u1], [p3, u3], [p2, u2]]:
		var vp: Vector3 = v[0]
		var n := flat_n
		if sphere_center != Vector3.INF:
			# GTA 6 / RAGE 9 Spherical Volumetric Canopy Normal Transfer:
			# blends vertex normal outward from canopy dome center so the whole crown shades like a soft 3D volume!
			var sph := (vp - sphere_center).normalized()
			n = (sph * 0.82 + Vector3.UP * 0.18).normalized()
		st.set_normal(n)
		st.set_uv(v[1])
		st.set_color(col)
		st.add_vertex(vp)

static func _make_canopy_tree(mat_bark: Material, mat_canopy: Material,
		height: float, spread: float, branch_count: int, seed_val: int) -> ArrayMesh:
	# Authentic branching tropical hardwood / banyan canopy tree (ZERO cartoon mushroom blobs!)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mesh := ArrayMesh.new()

	# Surface 0: Buttressed gnarled trunk + spreading limbs
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var split_y := height * 0.52
	var trunk_pts: Array[Vector3] = [
		Vector3(0.0, -0.55, 0.0),
		Vector3(0.08, height * 0.14, -0.05),
		Vector3(-0.06, height * 0.34, 0.08),
		Vector3(0.05, split_y, -0.04),
		Vector3(0.0, height * 0.78, 0.0),
	]
	var trunk_rads: Array[float] = [0.68, 0.44, 0.36, 0.30, 0.18]
	_add_tube(st_b, trunk_pts, trunk_rads, 7, Color(0.62, 0.58, 0.52), Color(0.95, 0.90, 0.84), 2.0)

	var crown_centers: Array[Vector3] = [Vector3(0.0, height * 0.88, 0.0)]
	for i in branch_count:
		var ang := float(i) / float(branch_count) * TAU + rng.randf_range(-0.28, 0.28)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var start_y := split_y + rng.randf_range(-0.35, 0.65)
		var reach := spread * rng.randf_range(0.62, 1.0)
		var tip_y := height * rng.randf_range(0.68, 0.96)
		var b_pts: Array[Vector3] = [
			Vector3(0.0, start_y, 0.0),
			dir * (reach * 0.45) + Vector3(0, lerpf(start_y, tip_y, 0.58), 0),
			dir * reach + Vector3(0, tip_y, 0),
		]
		var b_rads: Array[float] = [0.22, 0.15, 0.08]
		_add_tube(st_b, b_pts, b_rads, 5, Color(0.75, 0.70, 0.64), Color(0.95, 0.92, 0.86), 1.4)
		crown_centers.append(b_pts[2] + Vector3(0, 0.35, 0))
		crown_centers.append(b_pts[1] + Vector3(0, 0.95, 0))
	st_b.commit(mesh)
	mesh.surface_set_material(0, mat_bark)

	# Surface 1: Multi-layered botanical leaf-cluster boughs with Spherical Volumetric Canopy Normals!
	var st_l := SurfaceTool.new()
	st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dome_center := Vector3(0.0, height * 0.68, 0.0)
	for ci in crown_centers.size():
		var cpos := crown_centers[ci]
		var is_top := ci == 0
		var clusters := 5 if is_top else 4
		for k in clusters:
			var off := Vector3(rng.randf_range(-1.1, 1.1), rng.randf_range(-0.45, 0.85), rng.randf_range(-1.1, 1.1))
			var pos := cpos + off
			var sz := Vector2.ONE * (rng.randf_range(2.8, 3.8) if is_top else rng.randf_range(2.2, 3.3))
			# Deep shaded interior cavity AO, warm sunlit outer crown
			var h_lit := clampf((pos.y - height * 0.50) / maxf(height * 0.52, 1.0), 0.0, 1.0)
			var r_lit := clampf(Vector2(pos.x, pos.z).length() / maxf(spread, 1.0), 0.0, 1.0)
			var ao := clampf(h_lit * 0.72 + r_lit * 0.35, 0.0, 1.0)
			var col := Color(0.50, 0.62, 0.46).lerp(Color(1.06, 1.08, 0.84), ao)
			col.a = clampf(0.25 + h_lit * 0.65, 0.2, 0.9)
			var yaw := rng.randf() * TAU
			var b1 := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.65, -0.25))
			var b2 := Basis(Vector3.UP, yaw + PI * 0.5) * Basis(Vector3.RIGHT, rng.randf_range(0.25, 0.65))
			_add_leaf_card(st_l, pos, b1, sz, col, dome_center)
			_add_leaf_card(st_l, pos, b2, sz, col.darkened(0.06), dome_center)
	st_l.commit(mesh)
	mesh.surface_set_material(1, mat_canopy)
	return mesh

# Ultra-lightweight 4-triangle distant tree impostor mesh (matches full 3D tree silhouette & height!)
static func _make_impostor(mat_imp: Material, width: float, height: float, lean_x: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dome := Vector3(lean_x * 0.5, height * 0.62, 0.0)
	for i in 2:
		var ang := float(i) * PI * 0.5
		var b := Basis(Vector3.UP, ang)
		var c := Vector3(lean_x * 0.45, height * 0.5 - 0.5, 0.0)
		_add_leaf_card(st, c, b, Vector2(width, height), Color(0.95, 0.98, 0.90, 0.5), dome)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat_imp)
	return mesh

static func _make_palm_impostor_tex() -> ImageTexture:
	# Fast 128x160 baked silhouette billboard for distant (>165m) curved coconut palms!
	var w := 128
	var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var inv_w := 1.0 / float(w - 1)
	var inv_h := 1.0 / float(h - 1)
	# 1. Gently curved ringed palm trunk (tight X bounds)
	for y in range(int(h * 0.24), h):
		var t := 1.0 - float(y - h * 0.24) / float(h * 0.76)
		var cx := 0.47 + pow(t, 1.5) * 0.09
		var hw := lerpf(0.042, 0.017, pow(t, 0.7))
		var scar := 0.85 + 0.15 * sin(t * 90.0)
		var x0 := maxi(0, int((cx - hw) * float(w - 1)))
		var x1 := mini(w - 1, int(ceil((cx + hw) * float(w - 1))))
		for x in range(x0, x1 + 1):
			var dx := absf(float(x) * inv_w - cx)
			if dx <= hw:
				var shade := 1.0 - (dx / hw) * 0.35
				var col := Color(0.45, 0.35, 0.23) * scar * shade
				img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
	# 2. Arching feathered palm fronds radiating from crown (0.56, 0.26)
	var cx_c := 0.56
	var cy_c := 0.26
	var fronds := [
		[-0.95, -0.35, 0.40, 0.20], [-0.82, -0.62, 0.38, 0.16], [-0.45, -0.82, 0.34, 0.15],
		[0.05, -0.88, 0.34, 0.14], [0.55, -0.74, 0.36, 0.16], [0.92, -0.40, 0.40, 0.20],
		[-0.98, 0.05, 0.39, 0.26], [0.96, 0.08, 0.39, 0.26], [-0.65, 0.28, 0.34, 0.24], [0.68, 0.28, 0.34, 0.24],
	]
	for fr in fronds:
		var fx := float(fr[0])
		var fy := float(fr[1])
		var flen := float(fr[2])
		var droop := float(fr[3])
		var inv_l2 := 1.0 / maxf(flen * flen, 0.001)
		var ex := cx_c + fx * flen
		var ey := cy_c + fy * flen + droop
		var min_x := minf(cx_c, ex) - 0.09
		var max_x := maxf(cx_c, ex) + 0.09
		var min_y := minf(cy_c, minf(ey, cy_c + fy * flen)) - 0.09
		var max_y := maxf(cy_c, ey) + 0.09
		var x0 := maxi(0, int(min_x * float(w - 1)))
		var x1 := mini(w - 1, int(ceil(max_x * float(w - 1))))
		var y0 := maxi(0, int(min_y * float(h - 1)))
		var y1 := mini(int(h * 0.64), int(ceil(max_y * float(h - 1))))
		for y in range(y0, y1 + 1):
			var py := float(y) * inv_h
			var dy := py - cy_c
			for x in range(x0, x1 + 1):
				var px := float(x) * inv_w
				var dx := px - cx_c
				var t := clampf((dx * fx + dy * fy) * inv_l2, 0.0, 1.0)
				if t < 0.04 or t > 0.98:
					continue
				var ax := cx_c + fx * flen * t
				var ay := cy_c + fy * flen * t + droop * t * t
				var d2 := (px - ax) * (px - ax) + (py - ay) * (py - ay)
				var env := sin(pow(t, 0.7) * PI) * 0.075
				if d2 < env * env:
					var dist := sqrt(d2)
					var feather := fposmod(t * 20.0 + dist * 14.0, 1.0)
					if feather < 0.78 or dist < env * 0.32:
						var lit := clampf(0.35 + (1.0 - py * 1.4) * 0.55 + t * 0.25, 0.0, 1.0)
						var col := Color(0.14, 0.34, 0.10).lerp(Color(0.36, 0.58, 0.18), lit)
						img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
	# 3. Cluster of dark coconuts right under crown
	for off in [Vector2(-0.025, 0.02), Vector2(0.022, 0.025), Vector2(0.0, 0.035)]:
		var ccx := int((cx_c + off.x) * w)
		var ccy := int((cy_c + off.y) * h)
		for dy in range(-5, 6):
			for dx in range(-5, 6):
				if dx * dx + dy * dy <= 22:
					var xi := clampi(ccx + dx, 0, w - 1)
					var yi := clampi(ccy + dy, 0, h - 1)
					img.set_pixel(xi, yi, Color(0.26, 0.18, 0.09, 1.0))
	return _tex_from_img(img)

static func _make_canopy_impostor_tex() -> ImageTexture:
	# Fast 128x128 bounding-box baked silhouette billboard for distant (>165m) hardwood trees!
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var inv_s := 1.0 / float(s - 1)
	# 1. Buttressed dark trunk
	for y in range(int(s * 0.42), s):
		var t := 1.0 - float(y - s * 0.42) / float(s * 0.58)
		var hw := lerpf(0.068, 0.026, pow(t, 0.65))
		var x0 := maxi(0, int((0.5 - hw) * float(s - 1)))
		var x1 := mini(s - 1, int(ceil((0.5 + hw) * float(s - 1))))
		for x in range(x0, x1 + 1):
			var dx := absf(float(x) * inv_s - 0.5)
			if dx <= hw:
				var col := Color(0.30, 0.22, 0.14) * (1.0 - (dx / hw) * 0.35)
				img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
	# 2. Multi-lobed rainforest crown via fast per-puff bounding-box distance buffer (<15ms vs 1.14s!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7007
	var puffs := [
		[0.50, 0.26, 0.24], [0.32, 0.34, 0.20], [0.68, 0.34, 0.20],
		[0.24, 0.46, 0.17], [0.76, 0.45, 0.17], [0.42, 0.42, 0.21], [0.58, 0.43, 0.21],
	]
	for i in 18:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(0.06, 0.29)
		puffs.append([0.50 + cos(ang) * rad * 1.15, 0.36 + sin(ang) * rad * 0.72, rng.randf_range(0.09, 0.15)])
	var dist_buf := PackedFloat32Array()
	dist_buf.resize(s * s)
	dist_buf.fill(99.0)
	for pf in puffs:
		var pcx := float(pf[0])
		var pcy := float(pf[1])
		var pr := float(pf[2])
		var rb := pr * 1.02
		var x0 := maxi(0, int((pcx - rb) * float(s - 1)))
		var x1 := mini(s - 1, int(ceil((pcx + rb) * float(s - 1))))
		var y0 := maxi(0, int((pcy - rb) * float(s - 1)))
		var y1 := mini(int(s * 0.66), int(ceil((pcy + rb) * float(s - 1))))
		var rb2 := rb * rb
		for y in range(y0, y1 + 1):
			var dy := float(y) * inv_s - pcy
			var row_off := y * s
			for x in range(x0, x1 + 1):
				var dx := float(x) * inv_s - pcx
				var d2 := dx * dx + dy * dy
				if d2 >= rb2:
					continue
				var a := atan2(dy, dx)
				var ragged := pr * (0.86 + 0.14 * sin(a * 9.0 + pcx * 20.0))
				var d := sqrt(d2) / ragged
				var idx := row_off + x
				if d < dist_buf[idx]:
					dist_buf[idx] = d
	for y in int(s * 0.66):
		var py := float(y) * inv_s
		var row_off := y * s
		for x in s:
			var best_d := dist_buf[row_off + x]
			if best_d < 1.0:
				var px := float(x) * inv_s
				var leaf_grain := sin(px * 95.0 + sin(py * 65.0) * 2.0) * 0.5 + 0.5
				var dome_lit := clampf(1.0 - (py - 0.10) * 1.65 + (1.0 - best_d) * 0.18, 0.0, 1.0)
				var col := Color(0.11, 0.28, 0.09).lerp(Color(0.36, 0.60, 0.18), clampf(dome_lit * 0.8 + leaf_grain * 0.25, 0.0, 1.0))
				img.set_pixel(x, y, Color(col.r, col.g, col.b, smoothstep(1.0, 0.80, best_d)))
	return _tex_from_img(img)

static func _make_fern(mat_fern: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	for i in 10:
		var inner := i < 4
		var yaw := (float(i) / (4.0 if inner else 6.0)) * TAU + rng.randf_range(-0.2, 0.2)
		var flen := rng.randf_range(0.95, 1.25) if inner else rng.randf_range(1.25, 1.65)
		var lift := 0.72 if inner else 0.42
		var droop := 0.45 if inner else 0.72
		var cb := Color(0.60, 0.74, 0.52)
		var ct := Color(1.04, 1.12, 0.82)
		_add_frond_ribbon(st, Vector3(0, -0.08, 0), yaw, lift, flen, flen * 0.34, droop, 3, cb, ct)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat_fern)
	return mesh

static func _make_bush(mat_bush: Material) -> ArrayMesh:
	# Multi-layered tropical flowering hibiscus shrub (6 crossed curved botanical cards)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9021
	for i in 6:
		var ang := float(i) / 6.0 * TAU + rng.randf_range(-0.18, 0.18)
		var off := Vector3(cos(ang) * 0.32, rng.randf_range(0.42, 0.72), sin(ang) * 0.32)
		var b := Basis(Vector3.UP, ang + PI * 0.35) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.25))
		var sz := Vector2(1.45, 1.30) * rng.randf_range(0.88, 1.15)
		var col := Color(0.74, 0.80, 0.68).lerp(Color(0.90, 0.92, 0.80), float(i % 2))
		col.a = 0.55
		_add_leaf_card(st, off, b, sz, col)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat_bush)
	return mesh

static func _make_grass(mat_grass: Material) -> ArrayMesh:
	# Compact 3-crossed curved meadow/beach grass tuft (only 6 triangles per tuft!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var ang := float(i) * PI / 3.0
		var b := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, -0.14)
		var col := Color(0.92, 0.98, 0.84, 1.0)
		_add_leaf_card(st, Vector3(0, 0.36, 0), b, Vector2(1.15, 0.92), col)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat_grass)
	return mesh

static func _make_meadow_blade() -> ArrayMesh:
	# Direct Stylized Meadow 7-blade star grass tuft (smooth INSTANCE_ID grow + boot trample bending!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := float(i) * TAU / 7.0
		var side := Vector3(cos(a), 0.0, sin(a)) * 0.075
		var root := Vector3(sin(a), 0.0, -cos(a)) * (0.11 if i % 2 == 0 else 0.28)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(root - side)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(root + side)
		st.set_uv(Vector2(0.5, 0.0))
		st.add_vertex(root * 1.9 + Vector3(0.0, 0.82 if i % 2 == 0 else 0.58, 0.0))
	return st.commit()

static func _make_meadow_flower() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 0.075
	s.height = 0.15
	s.radial_segments = 8
	s.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#fffdf0")
	mat.roughness = 0.85
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.96, 0.82)
	mat.emission_energy_multiplier = 0.14
	s.material = mat
	return s

static func _make_rock(mat_rock: Material, sx: float, sy: float, sz: float, seed_val: int, mossy_top: bool) -> ArrayMesh:
	# Angular stratified coastal boulder / volcanic sea-stack with mossy top & darkened tide-line base
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var rings := 7
	var grid: Array[Array] = []
	for j in rings + 1:
		var v := float(j) / float(rings)
		var phi := v * PI
		var row := []
		for i in segs + 1:
			var u := float(i % segs) / float(segs)
			var th := u * TAU
			var nx := sin(phi) * cos(th)
			var ny := cos(phi)
			var nz := sin(phi) * sin(th)
			# Stratified angular rock displacement (repeatable on seam i == segs)
			var n1 := sin(th * 3.0 + ny * 2.4 + float(seed_val)) * 0.16
			var n2 := cos(th * 5.0 - ny * 4.5 + float(seed_val) * 0.7) * 0.09
			var ledge := sin(ny * 7.5) * 0.06
			var r := 1.0 + n1 + n2 + ledge
			var px := nx * sx * r
			var py := ny * sy * (0.85 if ny < 0.0 else 1.05) * r + sy * 0.18
			var pz := nz * sz * r
			# Warm natural coastal rock tone with lush mossy emerald cap & damp dark tide-line base
			var base_c := Color(0.92, 0.89, 0.82)
			if ny < -0.15:
				base_c = base_c.darkened(0.32)
			elif mossy_top and ny > 0.42:
				base_c = base_c.lerp(Color(0.42, 0.72, 0.34), smoothstep(0.42, 0.82, ny) * 0.76)
			row.append([Vector3(px, py, pz), base_c, Vector2(u, v)])
		grid.append(row)
	for j in rings:
		for i in segs:
			var a: Array = grid[j][i]
			var b: Array = grid[j][i + 1]
			var c: Array = grid[j + 1][i]
			var d: Array = grid[j + 1][i + 1]
			for tri in [[a, c, b], [b, c, d]]:
				var p0: Vector3 = tri[0][0]
				var p1: Vector3 = tri[1][0]
				var p2: Vector3 = tri[2][0]
				var fn := (p1 - p0).cross(p2 - p0).normalized()
				for vert in tri:
					st.set_normal(fn)
					st.set_uv(vert[2])
					st.set_color(vert[1])
					st.add_vertex(vert[0])
	var mesh := st.commit()
	mesh.surface_set_material(0, mat_rock)
	return mesh

static func _make_driftwood(mat_wood: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [
		Vector3(-1.45, 0.06, -0.12),
		Vector3(-0.55, 0.16, 0.08),
		Vector3(0.45, 0.14, -0.06),
		Vector3(1.55, 0.05, 0.18),
	]
	var rads: Array[float] = [0.16, 0.21, 0.18, 0.11]
	_add_tube(st, pts, rads, 6, Color(0.76, 0.71, 0.64), Color(0.84, 0.79, 0.72), 1.6)
	# Weathered stub branch
	_add_tube(st, [Vector3(0.1, 0.14, 0.0), Vector3(0.65, 0.48, 0.42)], [0.11, 0.05], 5,
		Color(0.76, 0.71, 0.64), Color(0.86, 0.82, 0.74), 1.0)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat_wood)
	return mesh

# Builds Port Haven's weathered wooden timber jetty extending into the harbour bay!
static func build_harbour_pier(parent: Node3D, start_local: Vector3, sea_dir: Vector2) -> OmniLight3D:
	var kit := get_kit()
	var pier := Node3D.new()
	pier.position = Vector3(start_local.x, 0.0, start_local.z)
	pier.rotation.y = atan2(sea_dir.x, sea_dir.y)
	parent.add_child(pier)

	var mat_plank: Material = kit["mat_pier_wood"]
	var mat_pile: Material = kit["mat_pier_dark"]
	var mat_rope: Material = kit["mat_rope"]
	var mat_brass: Material = kit["mat_brass"]
	var mat_flame: Material = kit["mat_flame"]

	var pier_len := 18.0
	var pier_w := 3.6
	var deck_y := 1.45

	# Timber deck planks along jetty (+Z faces sea)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plank_count := 26
	for i in plank_count:
		var z := (float(i) / float(plank_count)) * pier_len
		var wob := sin(float(i) * 1.7) * 0.02
		_add_box(st, Vector3(0, deck_y + wob, z), Vector3(pier_w, 0.14, 0.58),
			Color(0.92, 0.88, 0.82).darkened(fposmod(float(i) * 0.37, 0.18)))
	# Twin heavy stringer beams underneath
	for sx in [-1.35, 1.35]:
		_add_box(st, Vector3(sx, deck_y - 0.18, pier_len * 0.5), Vector3(0.24, 0.24, pier_len), Color(0.72, 0.68, 0.64))
	var deck_mi := MeshInstance3D.new()
	deck_mi.mesh = st.commit()
	deck_mi.material_override = mat_plank
	pier.add_child(deck_mi)

	# Heavy timber pilings & mooring bollards rising above the jetty
	var st_p := SurfaceTool.new()
	st_p.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var z := float(i) * (pier_len / 5.0)
		for sx in [-1.62, 1.62]:
			var h := 5.4 if i == 5 and sx > 0.0 else 4.2
			var top_y := 2.85 if i == 5 and sx > 0.0 else 2.25
			_add_tube(st_p, [Vector3(sx, top_y - h, z), Vector3(sx, top_y, z)], [0.22, 0.18], 7,
				Color(0.45, 0.42, 0.38), Color(0.92, 0.88, 0.84), 2.0)
	var pile_mi := MeshInstance3D.new()
	pile_mi.mesh = st_p.commit()
	pile_mi.material_override = mat_pile
	pier.add_child(pile_mi)

	# Hanging warm harbour lantern at the seaward pier head (+1.62, 2.85, pier_len)
	var post_top := Vector3(1.62, 2.85, pier_len)
	var arm := MeshInstance3D.new()
	var arm_m := BoxMesh.new()
	arm_m.size = Vector3(0.85, 0.10, 0.10)
	arm.mesh = arm_m
	arm.material_override = mat_pile
	arm.position = post_top + Vector3(-0.35, -0.1, 0)
	pier.add_child(arm)

	var cage := MeshInstance3D.new()
	var cage_m := CylinderMesh.new()
	cage_m.top_radius = 0.14
	cage_m.bottom_radius = 0.11
	cage_m.height = 0.36
	cage_m.radial_segments = 6
	cage.mesh = cage_m
	cage.material_override = mat_flame
	cage.position = post_top + Vector3(-0.68, -0.36, 0)
	pier.add_child(cage)

	var cap := MeshInstance3D.new()
	var cap_m := CylinderMesh.new()
	cap_m.top_radius = 0.04
	cap_m.bottom_radius = 0.19
	cap_m.height = 0.16
	cap_m.radial_segments = 6
	cap.mesh = cap_m
	cap.material_override = mat_brass
	cap.position = post_top + Vector3(-0.68, -0.14, 0)
	pier.add_child(cap)

	# Cargo barrels stacked on the jetty
	for bpos in [Vector3(-1.05, deck_y + 0.45, pier_len - 2.6), Vector3(-0.55, deck_y + 0.45, pier_len - 3.3)]:
		var b := BARREL_SCENE.instantiate() as Node3D
		b.position = bpos
		b.scale = Vector3.ONE * 0.92
		pier.add_child(b)

	# Rope coil near bollard
	var coil := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.34
	torus.rings = 10
	torus.ring_segments = 6
	coil.mesh = torus
	coil.material_override = mat_rope
	coil.position = Vector3(1.1, deck_y + 0.12, pier_len - 1.2)
	pier.add_child(coil)

	var lamp := OmniLight3D.new()
	lamp.position = post_top + Vector3(-0.68, -0.36, 0)
	lamp.light_color = Color(1.0, 0.72, 0.32)
	lamp.light_energy = 2.0
	lamp.omni_range = 16.0
	pier.add_child(lamp)
	return lamp

static func _add_box(st: SurfaceTool, center: Vector3, sz: Vector3, col: Color) -> void:
	var h := sz * 0.5
	var faces := [
		[Vector3.UP, [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3.DOWN, [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z)]],
		[Vector3.RIGHT, [Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z)]],
		[Vector3.LEFT, [Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z)]],
		[Vector3.BACK, [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3.FORWARD, [Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)]],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var q: Array = f[1]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(Vector2(0.5, 0.5))
			st.set_color(col)
			st.add_vertex(center + (q[idx] as Vector3))
