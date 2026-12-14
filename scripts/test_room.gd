extends Node3D
# Test room for the chain: torn paper, phone photo, computer, floppy disk, cipher.
#   1. Left table: the torn pieces of a generated document (scripts/paper_puzzle). E looks down at the
#      table; drag pieces with the left mouse button, turn the dragged piece with the wheel or Q / E.
#      Pieces snap and merge when released near their true neighbours. When the paper is whole it is
#      squared up on the table. The answer is NOT shown anywhere on screen.
#   2. Tab raises the phone camera. Aim so the whole paper is inside the frame, stand close and still,
#      click to take a photo. G opens the gallery; "Gửi lên máy tính" sends a photo by hand.
#   3. Back table: the floppy disk. E picks it up.
#   4. Right table: the computer. With the disk in hand E puts it in the drive; then E uses the
#      computer. In the OS open Ảnh (scan the photo), Ổ đĩa mềm (open the corrupted file), line the
#      file's holes up with the scan, read the letters through the holes, then use them in Giải mã.
# W A S D move, the mouse looks, E uses what you look at, Esc frees the mouse (Esc again quits).
# This is a test room, not story: nothing is saved.
const Computer := preload("res://scripts/computer/computer_os.gd")
const PaperPuzzle := preload("res://scripts/paper_puzzle/paper_puzzle.gd")
const PuzzleView := preload("res://scripts/paper_puzzle/paper_puzzle_view.gd")
const PhotoLogic := preload("res://scripts/computer/photo_logic.gd")
const SPEED := 3.2
# Puzzle view: camera height above the table top when the pieces are being moved, and when the paper is whole.
const PUZZLE_CAM_DIST := 0.55
const PUZZLE_CAM_DIST_DONE := 0.36
const SCATTER_AREA := Rect2(-400, -190, 800, 380)
# What the character says the paper is about. Placeholder: replace with the real story text.
const PAPER_TOPIC := "một bản ghi chép cũ"
const LOOK := 0.0025
const REACH := 2.6
const VIEW_CONE := 0.75
const FOV_NORMAL := 75.0
const FOV_PHONE := 50.0
const FOV_ZOOM_MIN := 12.0
const FOV_ZOOM_MAX := 65.0
const ZOOM_STEP := 0.9
const PHONE_FRAME := Rect2(270, 90, 740, 540)
const PHOTO_WIDTH := 560
const TABLE_A := Vector3(-2.4, 0.0, -2.2)
const TABLE_B := Vector3(2.4, 0.0, -2.2)
const TABLE_C := Vector3(0.0, 0.0, -4.7)
const TABLE_TOP := 0.78
const BEIGE := Color("d8d2bf")
const BEIGE_DARK := Color("a9a591")
const DARK := Color("2a2c31")
# The chain. The answer letters are written on the paper at these grid cells, in reading order (top to
# bottom, left to right, never in neighbouring cells). The corrupted file has holes at the same cells.
const ANSWER := "SEVEN"
const CHAIN_SEED := 5
const DECOY_COUNT := 14
const GRID_COLS := 10
const GRID_ROWS := 14
const SCAN_CELL := 35
const PAPER_W := 210.0
const PAPER_H := 297.0
var player: CharacterBody3D
var head: Node3D
var camera: Camera3D
var table_cam: Camera3D
var dialog: Label
var dialog_id: int = 0
var hud: CanvasLayer
var prompt: Label
var note: Label
var phone_layer: CanvasLayer
var phone_note: Label
var zoom_label: Label
var phone_fov := FOV_PHONE
var overlay: CanvasLayer
var puzzle_hint: Label
var gallery_shade: ColorRect
var gallery_list: VBoxContainer
var debug_layer: CanvasLayer
var debug_status: Label
var debug_open := false
var computer: Control
var targets: Array = []
var puzzle
var puzzle_view: Node3D
var answer_cells: Array = []
var floppy_item: Node3D
var floppy_stub: Node3D
var photos: Array = []
var overlay_open := false
var puzzle_mode := false
var merged := false
var has_floppy := false
var floppy_inserted := false
var phone_up := false
var shooting := false

func _ready() -> void:
	_build_world()
	_build_player()
	_build_hud()
	_build_phone_ui()
	_build_overlays()
	if OS.is_debug_build():
		_build_debug()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# --- World -----------------------------------------------------------------------------------------

func _box(parent: Node, size: Vector3, at: Vector3, color: Color, solid := true) -> Node3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	var node: Node3D = mesh
	if solid:
		var body := StaticBody3D.new()
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		shape_node.shape = shape
		body.add_child(shape_node)
		body.add_child(mesh)
		node = body
	node.position = at
	parent.add_child(node)
	return node

func _label(parent: Node, text: String, at: Vector3, size := 48) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0035
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at
	parent.add_child(label)
	return label

func _table(at: Vector3, size := Vector2(1.7, 0.9), color := Color("6b4a2f")) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	_box(root, Vector3(size.x, 0.06, size.y), Vector3(0, 0.75, 0), color)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box(root, Vector3(0.07, 0.72, 0.07), Vector3(sx * (size.x * 0.5 - 0.08), 0.36, sz * (size.y * 0.5 - 0.08)), color.darkened(0.25))
	return root

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.04, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.56, 0.62)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	_box(self, Vector3(12, 0.2, 12), Vector3(0, -0.1, 0), Color("4a4743"))
	_box(self, Vector3(12, 0.2, 12), Vector3(0, 3.1, 0), Color("3a3836"), false)
	_box(self, Vector3(12, 3, 0.2), Vector3(0, 1.5, -6), Color("6d6a64"))
	_box(self, Vector3(12, 3, 0.2), Vector3(0, 1.5, 6), Color("6d6a64"))
	_box(self, Vector3(0.2, 3, 12), Vector3(-6, 1.5, 0), Color("6d6a64"))
	_box(self, Vector3(0.2, 3, 12), Vector3(6, 1.5, 0), Color("6d6a64"))
	for light_at in [Vector3(0, 2.6, 0), Vector3(-2.4, 2.4, -2.2), Vector3(2.4, 2.4, -2.2), Vector3(0, 2.4, -4.7)]:
		var light := OmniLight3D.new()
		light.position = light_at
		light.omni_range = 6.0
		light.light_energy = 1.2
		add_child(light)
	_build_paper_table()
	_build_pc_table()
	_build_floppy_table()

# Reading-order cells for the answer letters: one per band of rows, so rows only increase, and a letter
# is never in a cell next to the previous one.
func _answer_cells(answer: String, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n: int = answer.length()
	var span: float = float(GRID_ROWS - 2) / float(n)
	var cells: Array = []
	var prev_row := 0
	for i in range(n):
		var row: int = 1 + int(float(i) * span + rng.randf() * maxf(span - 1.0, 0.0))
		row = clampi(maxi(row, prev_row + 1), 1, GRID_ROWS - 2)
		var col: int = rng.randi_range(1, GRID_COLS - 2)
		if not cells.is_empty():
			var last: Vector2i = cells[cells.size() - 1]
			var guard := 0
			while row - last.y < 2 and absi(col - last.x) < 2 and guard < 30:
				col = rng.randi_range(1, GRID_COLS - 2)
				guard += 1
		cells.append(Vector2i(col, row))
		prev_row = row
	return cells

# The answer letters plus decoy letters in the same style, so the answer cannot be picked out by eye. The
# answer is only the letters that show through the holes of the corrupted file.
func _paper_letters() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = CHAIN_SEED + 1
	var out: Array = []
	for i in range(answer_cells.size()):
		out.append(_letter_op(answer_cells[i], ANSWER[i], rng))
	var free: Array = []
	for r in range(1, GRID_ROWS - 1):
		for c in range(1, GRID_COLS - 1):
			if not answer_cells.has(Vector2i(c, r)):
				free.append(Vector2i(c, r))
	for i in range(free.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = free[i]
		free[i] = free[j]
		free[j] = tmp
	var alphabet := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	for i in range(mini(DECOY_COUNT, free.size())):
		out.append(_letter_op(free[i], alphabet[rng.randi_range(0, alphabet.length() - 1)], rng))
	return out

func _letter_op(cell: Vector2i, ch: String, rng: RandomNumberGenerator) -> Dictionary:
	return {
		"x": (float(cell.x) + 0.5) * PAPER_W / float(GRID_COLS) - 5.0 + rng.randf_range(-1.5, 1.5),
		"y": (float(cell.y) + 0.5) * PAPER_H / float(GRID_ROWS) - 7.0 + rng.randf_range(-1.5, 1.5),
		"ch": ch,
		"cell": 2.0,
	}

# The paper is generated here from three seeds. The page is the same one the dev scene shows; the only
# addition is the answer letters, drawn large at the chain cells.
func _build_paper_table() -> void:
	var table: Node3D = _table(TABLE_A)
	answer_cells = _answer_cells(ANSWER, CHAIN_SEED)
	var embed: Array = _paper_letters()
	puzzle = PaperPuzzle.new()
	puzzle.seeds = {"document": 11, "appearance": 22, "tear": 33}
	puzzle.config["texture_width"] = 640
	puzzle.config["embed"] = embed
	puzzle.regenerate_all()
	puzzle.state.origin = Vector2(-PAPER_W * 0.5, -PAPER_H * 0.5)
	puzzle.state.scatter(77, SCATTER_AREA)
	puzzle_view = PuzzleView.new()
	puzzle_view.position = TABLE_A + Vector3(0, TABLE_TOP, 0)
	add_child(puzzle_view)
	puzzle_view.build(puzzle)
	puzzle_view.completed.connect(_on_completed)
	table_cam = Camera3D.new()
	table_cam.fov = 60.0
	add_child(table_cam)
	table_cam.look_at_from_position(TABLE_A + Vector3(0, TABLE_TOP + PUZZLE_CAM_DIST, 0), TABLE_A + Vector3(0, TABLE_TOP, 0), Vector3(0, 0, -1))
	targets.append({"kind": "paper", "pos": TABLE_A + Vector3(0, 0.85, 0)})

# A beige 2000s box PC: a desktop case with a CRT monitor on top, a keyboard and a mouse. Plain
# colours and rough shapes on purpose; textures come later.
func _build_pc_table() -> void:
	var table: Node3D = _table(TABLE_B)
	_box(table, Vector3(0.46, 0.14, 0.40), Vector3(0, 0.85, 0), BEIGE, false)
	_box(table, Vector3(0.10, 0.014, 0.012), Vector3(-0.12, 0.88, 0.202), DARK, false)
	_box(table, Vector3(0.20, 0.034, 0.012), Vector3(0.07, 0.885, 0.202), BEIGE_DARK, false)
	_box(table, Vector3(0.026, 0.026, 0.012), Vector3(0.19, 0.81, 0.202), BEIGE_DARK, false)
	for i in range(5):
		_box(table, Vector3(0.12, 0.005, 0.012), Vector3(-0.12, 0.805 + i * 0.012, 0.202), BEIGE_DARK, false)
	floppy_stub = _box(table, Vector3(0.088, 0.004, 0.035), Vector3(-0.12, 0.88, 0.215), Color("2f4f8f"), false)
	floppy_stub.visible = false
	_box(table, Vector3(0.22, 0.02, 0.22), Vector3(0, 0.93, 0.0), BEIGE_DARK, false)
	_box(table, Vector3(0.40, 0.34, 0.06), Vector3(0, 1.12, 0.12), BEIGE, false)
	_box(table, Vector3(0.30, 0.26, 0.26), Vector3(0, 1.11, -0.04), BEIGE, false)
	var rim := MeshInstance3D.new()
	var rim_quad := QuadMesh.new()
	rim_quad.size = Vector2(0.34, 0.26)
	rim.mesh = rim_quad
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = BEIGE_DARK
	rim.material_override = rim_material
	rim.position = Vector3(0, 1.12, 0.1507)
	table.add_child(rim)
	var glass := MeshInstance3D.new()
	var glass_quad := QuadMesh.new()
	glass_quad.size = Vector2(0.31, 0.23)
	glass.mesh = glass_quad
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.05, 0.09, 0.14)
	glass_material.emission_enabled = true
	glass_material.emission = Color(0.12, 0.25, 0.4)
	glass_material.emission_energy_multiplier = 0.9
	glass.material_override = glass_material
	glass.position = Vector3(0, 1.12, 0.1512)
	table.add_child(glass)
	_box(table, Vector3(0.012, 0.012, 0.012), Vector3(0.16, 0.97, 0.1515), Color("5fd06a"), false)
	_box(table, Vector3(0.44, 0.02, 0.14), Vector3(0, 0.79, 0.33), BEIGE_DARK, false)
	_box(table, Vector3(0.40, 0.006, 0.10), Vector3(0, 0.803, 0.33), Color("6d6a60"), false)
	_box(table, Vector3(0.22, 0.004, 0.2), Vector3(0.34, 0.782, 0.34), Color("2d3a5a"), false)
	_box(table, Vector3(0.06, 0.028, 0.10), Vector3(0.34, 0.796, 0.34), BEIGE, false)
	targets.append({"kind": "pc", "pos": TABLE_B + Vector3(0, 1.0, 0.1)})

func _build_floppy_table() -> void:
	var table: Node3D = _table(TABLE_C, Vector2(1.0, 0.6))
	floppy_item = Node3D.new()
	floppy_item.position = Vector3(0, 0.785, 0)
	floppy_item.rotation.y = 0.4
	table.add_child(floppy_item)
	_box(floppy_item, Vector3(0.09, 0.005, 0.09), Vector3.ZERO, Color("2f4f8f"), false)
	_box(floppy_item, Vector3(0.04, 0.007, 0.03), Vector3(0, 0, -0.03), Color("c9ccd2"), false)
	_box(floppy_item, Vector3(0.06, 0.007, 0.04), Vector3(0, 0, 0.02), Color("f2efe4"), false)
	targets.append({"kind": "floppy", "pos": TABLE_C + Vector3(0, 0.85, 0)})

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0, 0.05, 3.5)
	var shape_node := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	shape_node.shape = shape
	shape_node.position = Vector3(0, 0.85, 0)
	player.add_child(shape_node)
	head = Node3D.new()
	head.position = Vector3(0, 1.6, 0)
	player.add_child(head)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = FOV_NORMAL
	head.add_child(camera)
	add_child(player)

# --- Interface -------------------------------------------------------------------------------------

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 1
	add_child(hud)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.7)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(638, 358)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(dot)
	prompt = Label.new()
	prompt.add_theme_font_size_override("font_size", 24)
	prompt.add_theme_color_override("font_color", Color.WHITE)
	prompt.position = Vector2(440, 600)
	prompt.size = Vector2(400, 40)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(prompt)
	note = Label.new()
	note.text = "Phòng thử · WASD đi · chuột nhìn · E dùng · Tab điện thoại · Esc nhả chuột (Esc lần nữa để thoát)"
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", Color(0.85, 0.87, 0.9))
	note.position = Vector2(20, 16)
	hud.add_child(note)
	dialog = Label.new()
	dialog.add_theme_font_size_override("font_size", 26)
	dialog.add_theme_color_override("font_color", Color.WHITE)
	dialog.add_theme_color_override("font_shadow_color", Color.BLACK)
	dialog.position = Vector2(190, 540)
	dialog.size = Vector2(900, 90)
	dialog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog.hide()
	hud.add_child(dialog)

func _build_phone_ui() -> void:
	phone_layer = CanvasLayer.new()
	phone_layer.layer = 2
	phone_layer.visible = false
	add_child(phone_layer)
	var f := PHONE_FRAME
	var line := Color(1, 1, 1, 0.9)
	for bar in [Rect2(f.position, Vector2(f.size.x, 3)), Rect2(f.position + Vector2(0, f.size.y - 3), Vector2(f.size.x, 3)), Rect2(f.position, Vector2(3, f.size.y)), Rect2(f.position + Vector2(f.size.x - 3, 0), Vector2(3, f.size.y))]:
		var edge := ColorRect.new()
		edge.color = line
		edge.position = bar.position
		edge.size = bar.size
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		phone_layer.add_child(edge)
	phone_note = Label.new()
	phone_note.text = "Click · chụp     Lăn chuột · phóng to / thu nhỏ     G · thư viện ảnh     Tab · cất điện thoại"
	phone_note.add_theme_font_size_override("font_size", 20)
	phone_note.add_theme_color_override("font_color", Color.WHITE)
	phone_note.position = Vector2(f.position.x, f.position.y + f.size.y + 8)
	phone_layer.add_child(phone_note)
	zoom_label = Label.new()
	zoom_label.add_theme_font_size_override("font_size", 22)
	zoom_label.add_theme_color_override("font_color", Color.WHITE)
	zoom_label.position = Vector2(f.position.x + 10, f.position.y + 8)
	phone_layer.add_child(zoom_label)
	_update_zoom_label()

func _build_overlays() -> void:
	overlay = CanvasLayer.new()
	overlay.layer = 5
	add_child(overlay)
	puzzle_hint = Label.new()
	puzzle_hint.text = "Kéo chuột trái: di chuyển mảnh · lăn chuột hoặc Q / E: xoay · Esc: thôi"
	puzzle_hint.add_theme_font_size_override("font_size", 22)
	puzzle_hint.add_theme_color_override("font_color", Color.WHITE)
	puzzle_hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	puzzle_hint.position = Vector2(300, 660)
	puzzle_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	puzzle_hint.hide()
	overlay.add_child(puzzle_hint)
	gallery_shade = ColorRect.new()
	gallery_shade.color = Color(0, 0, 0, 0.75)
	gallery_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gallery_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(gallery_shade)
	var panel := PanelContainer.new()
	panel.position = Vector2(220, 60)
	panel.custom_minimum_size = Vector2(840, 600)
	gallery_shade.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = "Thư viện ảnh"
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(820, 470)
	column.add_child(scroll)
	gallery_list = VBoxContainer.new()
	gallery_list.add_theme_constant_override("separation", 10)
	scroll.add_child(gallery_list)
	var close := Button.new()
	close.text = "Đóng"
	close.pressed.connect(_close_gallery)
	column.add_child(close)
	gallery_shade.hide()
	var computer_layer := CanvasLayer.new()
	computer_layer.layer = 6
	add_child(computer_layer)
	computer = Computer.new()
	computer_layer.add_child(computer)
	computer.closed.connect(_on_computer_closed)

# --- Moving and using ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var move := Vector3.ZERO
	if not overlay_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var forward: Vector3 = -player.global_transform.basis.z
		var right: Vector3 = player.global_transform.basis.x
		if Input.is_physical_key_pressed(KEY_W):
			move += forward
		if Input.is_physical_key_pressed(KEY_S):
			move -= forward
		if Input.is_physical_key_pressed(KEY_D):
			move += right
		if Input.is_physical_key_pressed(KEY_A):
			move -= right
	move = move.normalized() * SPEED
	player.velocity.x = move.x
	player.velocity.z = move.z
	player.velocity.y = player.velocity.y - 20.0 * delta if not player.is_on_floor() else 0.0
	player.move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		_toggle_debug()
		return
	if debug_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_toggle_debug()
		return
	if puzzle_mode:
		_puzzle_input(event)
		return
	if overlay_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			if gallery_shade.visible:
				_close_gallery()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: float = LOOK * (camera.fov / FOV_NORMAL)
		player.rotate_y(-event.relative.x * turn)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * turn, -1.4, 1.4)
	elif event is InputEventMouseButton and event.pressed and phone_up and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_zoom_phone(ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif phone_up:
			_take_photo()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E:
				var target: Dictionary = _best_target()
				if not target.is_empty():
					_use(String(target["kind"]))
			KEY_TAB:
				_set_phone(not phone_up)
			KEY_G:
				if phone_up:
					_open_gallery()
			KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					get_tree().quit()

func _set_phone(on: bool) -> void:
	phone_up = on
	phone_layer.visible = on
	camera.fov = phone_fov if on else FOV_NORMAL

# Zoom in and out with the phone up: a narrower field of view is a bigger picture. Looking around slows
# down as you zoom (the turn speed follows the field of view).
func _zoom_phone(factor: float) -> void:
	phone_fov = clampf(phone_fov * factor, FOV_ZOOM_MIN, FOV_ZOOM_MAX)
	camera.fov = phone_fov
	_update_zoom_label()

func _update_zoom_label() -> void:
	zoom_label.text = "x%.1f" % (FOV_PHONE / phone_fov)

func _target_text(kind: String) -> String:
	match kind:
		"paper":
			return "E · Ghép mảnh giấy" if not merged else "E · Nhìn tờ giấy"
		"pc":
			return "E · Cho đĩa mềm vào ổ" if has_floppy and not floppy_inserted else "E · Dùng máy tính"
		"floppy":
			return "E · Nhặt đĩa mềm" if floppy_item.visible else ""
	return ""

func _best_target() -> Dictionary:
	var best := {}
	var best_distance := INF
	var from: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	for target in targets:
		if _target_text(String(target["kind"])).is_empty():
			continue
		var to: Vector3 = target["pos"] - from
		var distance: float = to.length()
		if distance > REACH or distance < 0.01:
			continue
		if forward.dot(to / distance) < VIEW_CONE:
			continue
		if distance < best_distance:
			best_distance = distance
			best = target
	return best

func _process(_delta: float) -> void:
	if overlay_open:
		prompt.text = ""
		return
	var target: Dictionary = _best_target()
	prompt.text = "" if target.is_empty() else _target_text(String(target["kind"]))

func _use(kind: String) -> void:
	match kind:
		"paper":
			_enter_puzzle()
		"floppy":
			floppy_item.visible = false
			has_floppy = true
			note.text = "Đang cầm: đĩa mềm"
		"pc":
			if has_floppy and not floppy_inserted:
				has_floppy = false
				floppy_inserted = true
				floppy_stub.visible = true
				note.text = "Đã cho đĩa mềm vào ổ."
				computer.insert_floppy(_disk())
			else:
				_open_overlay()
				computer.open()

# The disk: a corrupted file whose holes are exactly the cells of the answer letters on the paper.
func _disk() -> Dictionary:
	return {"label": "A:", "file": {"name": "ghi_chu.dat", "mask": answer_cells, "cols": GRID_COLS, "rows": GRID_ROWS, "cell": SCAN_CELL}}

func _open_overlay() -> void:
	overlay_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close_overlay() -> void:
	overlay_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_computer_closed() -> void:
	_close_overlay()

# --- The torn paper on the table ----------------------------------------------------------------------

func _enter_puzzle() -> void:
	_set_phone(false)
	puzzle_mode = true
	_open_overlay()
	table_cam.position.y = TABLE_TOP + (PUZZLE_CAM_DIST_DONE if merged else PUZZLE_CAM_DIST)
	table_cam.current = true
	puzzle_hint.show()

func _exit_puzzle() -> void:
	puzzle_view.end_drag()
	puzzle_mode = false
	puzzle_hint.hide()
	camera.current = true
	_close_overlay()

func _ray(pos: Vector2) -> Array:
	return [table_cam.project_ray_origin(pos), table_cam.project_ray_normal(pos)]

func _puzzle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var r: Array = _ray(mb.position)
				puzzle_view.begin_drag(r[0], r[1])
			else:
				puzzle_view.end_drag()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			puzzle_view.rotate_dragged(deg_to_rad(8.0))
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			puzzle_view.rotate_dragged(deg_to_rad(-8.0))
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if puzzle_view.drag_piece >= 0:
			var r: Array = _ray(mm.position)
			puzzle_view.drag(r[0], r[1])
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_exit_puzzle()
		elif event.keycode == KEY_Q:
			puzzle_view.rotate_dragged(deg_to_rad(-8.0))
		elif event.keycode == KEY_E:
			puzzle_view.rotate_dragged(deg_to_rad(8.0))

# The paper is whole. It is squared up where it belongs on the table, flat, and the answer is not shown.
func _on_completed() -> void:
	merged = true
	puzzle.state.reconstruct()
	puzzle_view.flatten()
	note.text = "Tờ giấy đã ghép xong. Esc để rời bàn, rồi chụp nó bằng điện thoại (Tab)."
	var tween: Tween = create_tween()
	tween.tween_property(table_cam, "position:y", TABLE_TOP + PUZZLE_CAM_DIST_DONE, 0.8).set_trans(Tween.TRANS_SINE)
	_say([
		"Tờ giấy này viết về %s." % PAPER_TOPIC,
		"Nhưng có những chữ lạ nằm đè lên trên, mình không hiểu chúng có nghĩa gì.",
		"Mình nên gửi nó lên máy tính để phân tích.",
	])

# A character line shown at the bottom of the screen, one line after another.
func _say(lines: Array) -> void:
	dialog_id += 1
	var mine: int = dialog_id
	for line in lines:
		if mine != dialog_id:
			return
		dialog.text = String(line)
		dialog.show()
		await get_tree().create_timer(4.5).timeout
	if mine == dialog_id:
		dialog.hide()

# --- Phone camera ----------------------------------------------------------------------------------

# The four corners of the paper on the table, in screen pixels. Empty if any corner is behind the camera.
func _sheet_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	var o: Vector2 = puzzle.state.origin
	var lift: float = float(puzzle.config["thickness"]) * 0.001
	for corner in [Vector2(0, 0), Vector2(PAPER_W, 0), Vector2(PAPER_W, PAPER_H), Vector2(0, PAPER_H)]:
		var at: Vector2 = o + corner
		var world: Vector3 = puzzle_view.to_global(Vector3(at.x * 0.001, lift, at.y * 0.001))
		if camera.is_position_behind(world):
			return PackedVector2Array()
		out.append(camera.unproject_position(world))
	return out

func _take_photo() -> void:
	if shooting:
		return
	if not merged:
		phone_note.text = "Chưa có tờ giấy nguyên vẹn để chụp.     Tab · cất điện thoại"
		return
	shooting = true
	var points: PackedVector2Array = _sheet_points()
	var cover := 0.0
	var tilt := 0.0
	var size_factor := 0.0
	if points.size() == 4:
		var box := Rect2(points[0], Vector2.ZERO)
		for p in points:
			box = box.expand(p)
		cover = PhotoLogic.coverage(box, PHONE_FRAME)
		tilt = rad_to_deg((points[1] - points[0]).angle())
		size_factor = clampf(box.size.y / (PHONE_FRAME.size.y * 0.7), 0.0, 1.0)
	var shake: float = clampf(Vector2(player.velocity.x, player.velocity.z).length() / SPEED, 0.0, 1.0)
	var quality: float = PhotoLogic.photo_quality(cover, tilt, shake) * size_factor
	hud.visible = false
	phone_layer.visible = false
	await RenderingServer.frame_post_draw
	var shot: Image = get_viewport().get_texture().get_image()
	hud.visible = true
	phone_layer.visible = phone_up
	phone_note.text = "Đang xử lý ảnh..."
	await get_tree().process_frame
	var view: Vector2 = get_viewport().get_visible_rect().size
	var k: float = float(shot.get_width()) / view.x
	var region := Rect2i(Vector2i((PHONE_FRAME.position * k).round()), Vector2i((PHONE_FRAME.size * k).round()))
	var cropped: Image = shot.get_region(region)
	cropped.convert(Image.FORMAT_RGB8)
	cropped.resize(PHOTO_WIDTH, roundi(float(PHOTO_WIDTH) * cropped.get_height() / cropped.get_width()), Image.INTERPOLATE_BILINEAR)
	var data: PackedByteArray = PhotoLogic.phone_filter(cropped.get_data(), cropped.get_width(), cropped.get_height(), randi())
	var photo: Image = Image.create_from_data(cropped.get_width(), cropped.get_height(), false, Image.FORMAT_RGB8, data)
	var verdict: Dictionary = PhotoLogic.scan_verdict(quality)
	photos.append({"image": photo, "quality": quality, "verdict": String(verdict["status"]), "sent": false})
	phone_note.text = "Đã chụp (%d%%): %s     Click · chụp     G · thư viện     Tab · cất" % [roundi(quality * 100.0), String(verdict["message"])]
	shooting = false

# --- Gallery: sending a photo to the computer is done by hand --------------------------------------

func _open_gallery() -> void:
	_open_overlay()
	_refresh_gallery()
	gallery_shade.show()

func _close_gallery() -> void:
	if not gallery_shade.visible:
		return
	gallery_shade.hide()
	_close_overlay()

func _refresh_gallery() -> void:
	for child in gallery_list.get_children():
		child.queue_free()
	if photos.is_empty():
		var empty := Label.new()
		empty.text = "Chưa có ảnh nào."
		gallery_list.add_child(empty)
		return
	for i in range(photos.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var thumb := TextureRect.new()
		thumb.texture = ImageTexture.create_from_image(photos[i]["image"])
		thumb.custom_minimum_size = Vector2(240, 160)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(thumb)
		var info := Label.new()
		info.text = "Chất lượng %d%%" % roundi(float(photos[i]["quality"]) * 100.0)
		row.add_child(info)
		var send := Button.new()
		send.text = "Đã gửi" if photos[i]["sent"] else "Gửi lên máy tính"
		send.disabled = photos[i]["sent"]
		send.pressed.connect(_send_photo.bind(i))
		row.add_child(send)
		gallery_list.add_child(row)

func _send_photo(index: int) -> void:
	var photo: Dictionary = photos[index]
	photo["sent"] = true
	computer.receive_photo(photo["image"], {"quality": photo["quality"], "verdict": photo["verdict"]})
	_refresh_gallery()

# --- Debug panel (F1, debug builds only) ---------------------------------------------------------------

func _build_debug() -> void:
	debug_layer = CanvasLayer.new()
	debug_layer.layer = 9
	debug_layer.visible = false
	add_child(debug_layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 60)
	debug_layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var title := Label.new()
	title.text = "Debug (F1 / Esc đóng)"
	column.add_child(title)
	for entry in [
		["Tự ghép tờ giấy", _debug_solve],
		["Xáo lại các mảnh", _debug_scatter],
		["Gửi ảnh chụp mẫu lên máy tính", _debug_photo],
		["Lấy đĩa mềm", _debug_give_floppy],
		["Cho đĩa vào ổ", _debug_insert_floppy],
		["Tới bàn giấy (điện thoại, zoom)", _debug_goto.bind(TABLE_A + Vector3(0, 0.05, 1.35), true)],
		["Tới bàn đĩa mềm", _debug_goto.bind(TABLE_C + Vector3(0, 0.05, 1.2), false)],
		["Tới máy tính", _debug_goto.bind(TABLE_B + Vector3(0, 0.05, 1.3), false)],
		["Hiện đáp án", _debug_show_answer],
	]:
		var button := Button.new()
		button.text = entry[0]
		button.pressed.connect(entry[1])
		column.add_child(button)
	debug_status = Label.new()
	debug_status.custom_minimum_size = Vector2(300, 40)
	debug_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(debug_status)

func _toggle_debug() -> void:
	if debug_layer == null:
		return
	if debug_open:
		debug_open = false
		debug_layer.visible = false
		if not puzzle_mode:
			_close_overlay()
	else:
		if overlay_open and not puzzle_mode:
			return
		debug_open = true
		debug_layer.visible = true
		_open_overlay()

# Puts every fragment at its original place, exactly as if the player had finished the paper.
func _debug_solve() -> void:
	puzzle.state.reconstruct()
	_on_completed()
	debug_status.text = "Đã ghép xong tờ giấy."

func _debug_scatter() -> void:
	merged = false
	puzzle.state.scatter(randi())
	puzzle_view.sync_all()
	debug_status.text = "Đã xáo lại."

# A photo made from the paper's texture on a table-coloured background, to test the computer side
# (scan, file, holes) without using the phone camera.
func _debug_photo() -> void:
	var paper: Image = puzzle.texture_image.duplicate()
	paper.convert(Image.FORMAT_RGB8)
	var h := 400
	paper.resize(roundi(float(paper.get_width()) * float(h) / float(paper.get_height())), h, Image.INTERPOLATE_BILINEAR)
	var photo := Image.create(PHOTO_WIDTH, 420, false, Image.FORMAT_RGB8)
	photo.fill(Color(0.42, 0.29, 0.18))
	photo.blit_rect(paper, Rect2i(Vector2i.ZERO, paper.get_size()), (photo.get_size() - paper.get_size()) / 2)
	computer.receive_photo(photo, {"quality": 0.95, "verdict": "ok"})
	debug_status.text = "Đã gửi ảnh mẫu lên máy tính."

func _debug_give_floppy() -> void:
	floppy_item.visible = false
	has_floppy = true
	debug_status.text = "Đang cầm đĩa mềm."

func _debug_insert_floppy() -> void:
	if floppy_inserted:
		debug_status.text = "Đĩa đã ở trong ổ."
		return
	has_floppy = false
	floppy_inserted = true
	floppy_stub.visible = true
	computer.insert_floppy(_disk())
	debug_status.text = "Đã cho đĩa vào ổ."

func _debug_goto(at: Vector3, phone: bool) -> void:
	player.position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	head.rotation.x = -0.45 if phone else -0.2
	_set_phone(phone)
	if phone:
		phone_fov = 20.0
		camera.fov = phone_fov
		_update_zoom_label()
	debug_status.text = "Đã chuyển chỗ."

func _debug_show_answer() -> void:
	debug_status.text = "Đáp án: %s, ô %s" % [ANSWER, str(answer_cells)]
