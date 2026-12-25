extends Node
# Creative build mode: free, on any island. Tap the ground to move the green
# preview, then press the green button. Drag to look around.

const GRID := 1.0
const ITEMS := [["crew_house", "House"], ["barracks", "Barracks"], ["storage", "Storage"], ["farm", "Farm"],
	["market", "Market"], ["bastion_tower", "Watchtower"], ["stone_wall", "Wall"], ["fort_gate", "Gate"],
	["harbor_dock", "Dock"], ["decor", "Decor"], ["palisade_wall", "Palisade"], ["shore_cannon", "Cannon"],
	["windmill", "Windmill"], ["captains_keep", "Keep"]]

var main: Node
var active := false
var selected := "crew_house"
var _turn := 0
var _spot := Vector3.ZERO  # world position of the preview
var _focus := Vector3.ZERO
var _dist := 48.0
var _valid := false
var _removing := false
var _dragged := 0.0
var _cam := Camera3D.new()
var _layer := CanvasLayer.new()
var _open := Button.new()
var _screen := Control.new()
var _cards: Array[Button] = []
var _remove_button: Button
var _place_button: Button
var _title := Label.new()
var _ghost: Node3D
var _grid := MeshInstance3D.new()
var _good := StandardMaterial3D.new()
var _bad := StandardMaterial3D.new()

func setup(owner_node: Node) -> void:
	main = owner_node
	for pair in [[_good, Color(0.25, 1.0, 0.45, 0.5)], [_bad, Color(1.0, 0.25, 0.2, 0.5)]]:
		pair[0].shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pair[0].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pair[0].albedo_color = pair[1]
	_cam.far = 2500.0
	add_child(_cam)
	var lines := StandardMaterial3D.new()
	lines.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lines.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lines.albedo_color = Color(1, 1, 1, 0.35)
	_grid.material_override = lines
	add_child(_grid)
	_layer.layer = 4
	add_child(_layer)
	_open = _button("🔨 BUILD", Color(0.16, 0.50, 0.20), open)
	_place(_open, Control.PRESET_CENTER_RIGHT, Vector2(-190, 42), Vector2(170, 64))
	_layer.add_child(_open)
	_open.visible = false

func _button(text: String, colour: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = colour.lightened(0.15) if state == "pressed" else colour
		box.border_color = Color(0.95, 0.76, 0.3)
		box.set_border_width_all(3 if state == "pressed" else 1)
		box.set_corner_radius_all(12)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(action)
	return b

func _place(c: Control, preset: int, offset: Vector2, size_: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + size_.x
	c.offset_bottom = offset.y + size_.y

func _build_screen() -> void:
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.gui_input.connect(_on_screen_input)
	_layer.add_child(_screen)
	_title.text = "⚒  Build Mode"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 8)
	_place(_title, Control.PRESET_CENTER_TOP, Vector2(-200, 14), Vector2(400, 40))
	_screen.add_child(_title)
	var navy := Color(0.05, 0.09, 0.15, 0.92)
	var side := [["⟳ Rotate", rotate], ["✖ Remove", _toggle_remove], ["↶ Undo", undo], ["＋", zoom.bind(0.8)], ["－", zoom.bind(1.25)]]
	for i in side.size():
		var b := _button(side[i][0], navy, side[i][1])
		_place(b, Control.PRESET_TOP_LEFT, Vector2(16, 16 + i * 62), Vector2(140, 52))
		_screen.add_child(b)
		if i == 1:
			_remove_button = b
	var done := _button("Done", Color(0.45, 0.14, 0.12), close)
	_place(done, Control.PRESET_TOP_RIGHT, Vector2(-156, 16), Vector2(140, 52))
	_screen.add_child(done)
	_place_button = _button("✔ Build", Color(0.16, 0.50, 0.20), place)
	_place(_place_button, Control.PRESET_BOTTOM_RIGHT, Vector2(-196, -222), Vector2(176, 68))
	_screen.add_child(_place_button)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.anchor_left = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_top = 1.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 16
	scroll.offset_right = -16
	scroll.offset_top = -144
	scroll.offset_bottom = -8
	_screen.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	scroll.add_child(row)
	for item in ITEMS:
		var card := _button("", navy, select.bind(item[0]))
		card.custom_minimum_size = Vector2(112, 122)
		card.toggle_mode = true
		card.mouse_filter = Control.MOUSE_FILTER_PASS  # lets the bar be swiped
		_thumbnail(card, item[0])
		var label := Label.new()
		label.text = item[1]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(label, Control.PRESET_BOTTOM_WIDE, Vector2(0, -28), Vector2(0, 24))
		card.add_child(label)
		row.add_child(card)
		_cards.append(card)

# A small render of the model itself for its card
func _thumbnail(card: Button, type: String) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(104, 88)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var model: Node3D = main._kingdom._build_structure_mesh(type, true, "", Vector3.ZERO, 0.0)
	view.add_child(model)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 35, 0)
	light.light_energy = 1.4
	view.add_child(light)
	var reach: float = main._kingdom.CATALOG[type].radius
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = reach * (3.4 if type in ["bastion_tower", "windmill"] else 2.4)
	view.add_child(cam)
	card.add_child(view)
	cam.look_at_from_position(Vector3(14, 13, 20), Vector3(0, reach * (1.2 if type in ["bastion_tower", "windmill"] else 0.45), 0))
	var picture := TextureRect.new()
	picture.texture = view.get_texture()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(4, 4)
	card.add_child(picture)

func open() -> void:
	if active or not main._adventure.ashore or main._adventure.island.is_empty():
		return
	if _cards.is_empty():
		_build_screen()
	active = true
	_removing = false
	main._camera.spyglass = false
	_focus = main._player.global_position
	_spot = _focus + Vector3(0, 0, -6)
	_snap(_spot)
	_screen.visible = true
	_open.visible = false
	_show_world(false)
	_cam.make_current()
	select(selected)

func close() -> void:
	if not active:
		return
	active = false
	_screen.visible = false
	if is_instance_valid(_ghost):
		_ghost.free()
	_grid.mesh = null
	_show_world(true)
	main._camera._camera.make_current()
	main._adventure.save()

# Hide the sailing controls and the captain while building
func _show_world(shown: bool) -> void:
	main._hud.visible = shown
	main._ship.visible = shown  # never blocks the view of the island
	main._kingdom.show_people(shown)
	if main._touch:
		main._touch.visible = shown
		main._touch.set_process_input(shown)
		for action in ["turn_left", "turn_right", "sail_up", "sail_down"]:
			Input.action_release(action)

func select(type: String) -> void:
	selected = type
	_removing = false
	for i in _cards.size():
		_cards[i].set_pressed_no_signal(ITEMS[i][0] == type)
	if is_instance_valid(_ghost):
		_ghost.free()
	_ghost = main._kingdom._build_structure_mesh(type, true, "", Vector3.ZERO, 0.0)
	add_child(_ghost)
	_pose()

func cycle(step := 1) -> void:
	for i in ITEMS.size():
		if ITEMS[i][0] == selected:
			select(ITEMS[posmod(i + step, ITEMS.size())][0])
			return

func rotate() -> void:
	_turn = (_turn + 1) % 8
	_pose()

func zoom(factor: float) -> void:
	_dist = clampf(_dist * factor, 18.0, 130.0)

func _toggle_remove() -> void:
	_removing = not _removing
	_pose()

func _height(p: Vector3) -> float:
	var isl: Dictionary = main._adventure.island
	return main._islands.height(isl, p.x - isl.pos.x, p.z - isl.pos.z)

func _snap(p: Vector3) -> void:
	_spot = Vector3(snappedf(p.x, GRID), 0.0, snappedf(p.z, GRID))
	_spot.y = maxf(_height(_spot), 0.4 if selected == "harbor_dock" else -0.5)

func _structures() -> Array:
	var kd: Dictionary = main._kingdom.kingdoms_dict().get(Game.key_text(main._adventure.island.key), {})
	return kd.get("structures", [])

# Index of the building under the preview, or -1
func _under(extra: float) -> int:
	var isl: Dictionary = main._adventure.island
	var list := _structures()
	var found := -1
	var best := INF
	for i in list.size():
		var p: Array = list[i].pos
		var d := Vector2(p[0] + isl.pos.x - _spot.x, p[2] + isl.pos.z - _spot.z).length()
		var reach: float = main._kingdom.CATALOG.get(list[i].type, {"radius": 2.0}).radius
		if d < reach + extra and d < best:
			best = d
			found = i
	return found

func _pose() -> void:
	if not active or not is_instance_valid(_ghost):
		return
	_snap(_spot)
	_ghost.position = _spot
	_ghost.rotation.y = _turn * PI / 4.0
	var wall := selected in ["stone_wall", "palisade_wall", "fort_gate"]
	var h := _height(_spot)
	_valid = h < 1.6 if selected == "harbor_dock" else h > 0.6
	if _valid and not wall:  # walls may join each other, other buildings may not overlap
		_valid = _under(main._kingdom.CATALOG[selected].radius * 0.6) < 0
	_ghost.visible = not _removing
	main._kingdom._apply_ghost_mat(_ghost, _good if _valid else _bad)
	_remove_button.text = "✖ Removing" if _removing else "✖ Remove"
	_place_button.text = "✖ Delete" if _removing else "✔ Build"
	_draw_grid()

# Grid lines that follow the ground around the preview
func _draw_grid() -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-6, 7):
		for j in range(-6, 6):
			for flip in [false, true]:
				for end in [j, j + 1]:
					var p := _spot + (Vector3(end, 0, i) if flip else Vector3(i, 0, end)) * 2.0
					p.y = maxf(_height(p), 0.0) + 0.15
					mesh.surface_add_vertex(p)
	mesh.surface_end()
	_grid.mesh = mesh

func place() -> void:
	if not active:
		return
	if _removing:
		var i := _under(1.0)
		if i >= 0:
			_structures().remove_at(i)
			_changed()
		return
	if not _valid:
		return
	var isl: Dictionary = main._adventure.island
	var all: Dictionary = main._kingdom.kingdoms_dict()
	var key := Game.key_text(isl.key)
	if not all.has(key):
		all[key] = {"name": "%s Base" % String(isl.name), "owner": "player", "banner_pos": [],
			"structures": [], "vault": {"gold": 0, "wood": 0, "stone": 0, "iron": 0}}
	all[key].structures.append({"type": selected, "pos": [_spot.x - isl.pos.x, _spot.y, _spot.z - isl.pos.z], "rot": _turn * PI / 4.0})
	main._ambience.wood_impact()
	_changed()

func undo() -> void:
	var list := _structures()
	if not list.is_empty():
		list.pop_back()
		_changed()

func _changed() -> void:
	main._kingdom._rebuild_island_kingdom_3d(main._adventure.island.key)
	main._adventure.save()
	_pose()

# Trees and bushes would poke through floors, so shrink those under buildings
func clear_plants(island: Node3D, structures: Array) -> void:
	for node in island.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = node.multimesh
		if not node.has_meta("plants"):
			var original: Array[Transform3D] = []
			for i in mm.instance_count:
				original.append(mm.get_instance_transform(i))
			node.set_meta("plants", original)
		var offset := Transform3D.IDENTITY
		var up: Node = node
		while up != island:
			offset = up.transform * offset
			up = up.get_parent()
		var plants: Array = node.get_meta("plants")
		for i in plants.size():
			var t: Transform3D = plants[i]
			var p: Vector3 = offset * t.origin
			for s in structures:
				var reach: float = main._kingdom.CATALOG.get(s.type, {"radius": 2.0}).radius
				if Vector2(p.x - s.pos[0], p.z - s.pos[2]).length() < reach + 1.5:
					t = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), t.origin - Vector3(0, 50, 0))
					break
			mm.set_instance_transform(i, t)

func _on_screen_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragged = 0.0
			elif _dragged < 12.0:
				_tap(event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_dragged += event.relative.length()
		if _dragged >= 12.0:
			_focus -= Vector3(event.relative.x, 0, event.relative.y) * _dist / 650.0

func _tap(at: Vector2) -> void:
	var from := _cam.project_ray_origin(at)
	var dir := _cam.project_ray_normal(at)
	for i in range(1, 600):
		var p := from + dir * (i * 0.5)
		if p.y <= maxf(_height(p), 0.0):
			_snap(p)
			_pose()
			return

func _process(delta: float) -> void:
	_open.visible = not active and main._adventure.ashore and not main._ui.is_open()
	if not active:
		return
	if not main._adventure.ashore:
		close()
		return
	_screen.visible = not main._ui.is_open()
	var move := Vector2(Input.get_axis("turn_left", "turn_right"), Input.get_axis("sail_up", "sail_down"))
	_focus += Vector3(move.x, 0, move.y) * _dist * 0.6 * delta
	_focus.y = maxf(_height(_focus), 0.0)
	_cam.position = _focus + Vector3(0, 0.82, 0.57) * _dist
	_cam.look_at(_focus)
