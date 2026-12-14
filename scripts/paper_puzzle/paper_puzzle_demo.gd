extends Node3D
# Developer scene for the procedural torn paper puzzle. Left panel: every setting and the generate / reset /
# preview / reconstruct / save / load controls. Table: drag with the left mouse button, rotate the dragged
# group with the mouse wheel or Q / E. Fragments snap and merge when released near their true neighbours.
# Generation runs in the main thread, so a large texture freezes the window for a few seconds.
const PaperPuzzle := preload("res://scripts/paper_puzzle/paper_puzzle.gd")
const View := preload("res://scripts/paper_puzzle/paper_puzzle_view.gd")
const Doc := preload("res://scripts/paper_puzzle/doc_gen.gd")
const SAVE_PATH := "user://paper_puzzle_save.json"
var puzzle
var view: Node3D
var camera: Camera3D
var status: Label
var spins: Dictionary = {}
var style_box: OptionButton

func _ready() -> void:
	_build_world()
	_build_panel()
	puzzle = PaperPuzzle.new()
	view = View.new()
	add_child(view)
	view.merged.connect(func(n: int) -> void: _say("Merged %d. Groups left: %d" % [n, puzzle.state.group_count()]))
	view.completed.connect(func() -> void: _say("Paper reconstructed."))
	_regenerate_all()

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.07, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-70, 20, 0)
	add_child(sun)
	var table := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.6, 1.0)
	table.mesh = plane
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.25, 0.18, 0.12)
	table.material_override = tm
	table.position = Vector3(0, -0.001, 0)
	add_child(table)
	camera = Camera3D.new()
	camera.fov = 50.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0.12, 0.68, 0.0), Vector3(0.12, 0.0, 0.0), Vector3(0, 0, -1))

func _spin(parent: Control, label: String, key: String, lo: float, hi: float, step: float, value: float) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(110, 0)
	row.add_child(s)
	parent.add_child(row)
	spins[key] = s

func _button(parent: Control, text: String, handler: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(handler)
	parent.add_child(b)

func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(8, 8)
	panel.custom_minimum_size = Vector2(330, 700)
	layer.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 690)
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	scroll.add_child(col)
	_spin(col, "Document seed", "doc_seed", 0, 99999, 1, 11)
	_spin(col, "Appearance seed", "app_seed", 0, 99999, 1, 22)
	_spin(col, "Tear seed", "tear_seed", 0, 99999, 1, 33)
	style_box = OptionButton.new()
	for s in Doc.STYLES:
		style_box.add_item(s)
	style_box.add_item("random")
	col.add_child(style_box)
	_spin(col, "Content density", "density", 0, 1, 0.05, 0.6)
	_spin(col, "Texture width (px)", "tex", 128, 1024, 64, 512)
	_spin(col, "Appearance intensity", "intensity", 0, 2, 0.1, 1.0)
	_spin(col, "Fragment count", "count", 4, 40, 1, 14)
	_spin(col, "Size variation", "size_var", 0, 1, 0.05, 0.8)
	_spin(col, "Tear irregularity", "irr", 0, 1, 0.05, 0.6)
	_spin(col, "Edge roughness", "rough", 0, 1, 0.05, 0.6)
	_spin(col, "Thickness (mm)", "thick", 0.1, 3.0, 0.1, 0.4)
	_spin(col, "Snap tolerance (mm)", "snap", 1, 30, 1, 6)
	_spin(col, "Rotation tolerance (deg)", "rot", 1, 60, 1, 12)
	_button(col, "Generate document", _gen_document)
	_button(col, "Generate appearance", _gen_appearance)
	_button(col, "Generate fragments", _gen_fragments)
	_button(col, "Regenerate entire puzzle", _regenerate_all)
	_button(col, "Reset puzzle", func() -> void: puzzle.reset(); view.sync_all())
	_button(col, "Preview original paper", func() -> void: view.show_original(true))
	_button(col, "Preview fragmented paper", func() -> void: view.show_original(false))
	_button(col, "Reconstruct original paper", func() -> void: puzzle.reconstruct(); view.sync_all())
	_button(col, "Save", func() -> void: _say("Saved." if puzzle.save_to(SAVE_PATH) else "Save failed."))
	_button(col, "Load", _load)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(300, 60)
	col.add_child(status)

func _say(text: String) -> void:
	status.text = text

func _read_config() -> void:
	puzzle.seeds["document"] = int(spins["doc_seed"].value)
	puzzle.seeds["appearance"] = int(spins["app_seed"].value)
	puzzle.seeds["tear"] = int(spins["tear_seed"].value)
	puzzle.config["style"] = style_box.get_item_text(style_box.selected)
	puzzle.config["density"] = spins["density"].value
	puzzle.config["texture_width"] = int(spins["tex"].value)
	puzzle.config["appearance"]["intensity"] = spins["intensity"].value
	puzzle.config["tear"]["count"] = int(spins["count"].value)
	puzzle.config["tear"]["size_variation"] = spins["size_var"].value
	puzzle.config["tear"]["irregularity"] = spins["irr"].value
	puzzle.config["tear"]["edge_roughness"] = spins["rough"].value
	puzzle.config["thickness"] = spins["thick"].value
	puzzle.config["snap_tolerance"] = spins["snap"].value
	puzzle.config["rotation_tolerance_deg"] = spins["rot"].value

func _timed(label: String, work: Callable) -> void:
	_say("%s ..." % label)
	await get_tree().process_frame
	var t0: int = Time.get_ticks_msec()
	work.call()
	_say("%s: %d ms" % [label, Time.get_ticks_msec() - t0])

func _gen_document() -> void:
	_read_config()
	await _timed("Document + texture", func() -> void:
		puzzle.generate_document()
		puzzle.generate_appearance()
		view.set_texture_image(puzzle.texture_image))

func _gen_appearance() -> void:
	_read_config()
	await _timed("Appearance", func() -> void:
		puzzle.generate_appearance()
		view.set_texture_image(puzzle.texture_image))

func _gen_fragments() -> void:
	_read_config()
	await _timed("Fragments", func() -> void:
		if not puzzle.generate_fragments():
			_say("No valid tear pattern for these settings. Lower the irregularity or the count.")
			return
		view.build(puzzle))

func _regenerate_all() -> void:
	_read_config()
	await _timed("Entire puzzle", func() -> void:
		if not puzzle.regenerate_all():
			_say("No valid tear pattern for these settings.")
			return
		view.build(puzzle))

func _load() -> void:
	var loaded = PaperPuzzle.load_from(SAVE_PATH)
	if loaded == null:
		_say("Nothing saved yet.")
		return
	puzzle = loaded
	view.build(puzzle)
	_say("Loaded.")

# --- Input -----------------------------------------------------------------------------------------------------

func _ray(pos: Vector2) -> Array:
	return [camera.project_ray_origin(pos), camera.project_ray_normal(pos)]

func _unhandled_input(event: InputEvent) -> void:
	if puzzle == null or puzzle.state == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var r: Array = _ray(mb.position)
				view.begin_drag(r[0], r[1])
			else:
				view.end_drag()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			view.rotate_dragged(deg_to_rad(8.0))
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view.rotate_dragged(deg_to_rad(-8.0))
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if view.drag_piece >= 0:
			var r: Array = _ray(mm.position)
			view.drag(r[0], r[1])
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			view.rotate_dragged(deg_to_rad(-8.0))
		elif event.keycode == KEY_E:
			view.rotate_dragged(deg_to_rad(8.0))
