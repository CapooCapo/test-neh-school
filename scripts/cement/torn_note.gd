extends Node
# The safe's code, torn up and hidden (the chain of scripts/test_room.gd, put into Night 1):
#   1. the scraps: three handfuls of one torn sheet, in three rooms (SPOTS);
#   2. the table in the save room: E lays them out (time stands still), put together the sheet stays there;
#   3. the phone: a photo of the sheet (player.gd take_photo) is copied to the principal's computer;
#   4. the floppy disk in the library A-105: its broken file has holes where the code's digits are;
#   5. the computer (principal_pc.gd): the file's window laid over the scanned sheet shows the code.
# The sheet is covered in digits, so neither half gives the code away. It all follows from
# `night.state.code`; how far the player got is in `night.state` too.
const Item := preload("res://scripts/cement/cement_item.gd")
const PaperPuzzle := preload("res://scripts/paper_puzzle/paper_puzzle.gd")
const PuzzleView := preload("res://scripts/paper_puzzle/paper_puzzle_view.gd")
const PhotoLogic := preload("res://scripts/computer/photo_logic.gd")
const HeldItem := preload("res://scripts/held_item.gd")
const TABLE := preload("res://assets/kenney_furniture/table.glb")
# "drawer" is in the principal's drawer (cement_night.gd), the others in the world: the desk in the
# computer room A-201 and a reading desk in the library B-101.
const SPOTS := {"drawer": Vector3(0.175, -0.045, -0.13), "a201": Vector3(-29.1, 4.7, -10.3), "b101": Vector3(-18.5, 0.81, -53.0)}
const SPOT_NAMES := {"drawer": "ngăn kéo bàn hiệu trưởng B-104", "a201": "bàn giáo viên phòng máy A-201", "b101": "bàn đọc thư viện B-101"}
const DISK_AT := Vector3(-34.0, 0.81, 17.0)
# Against the save room's west wall; whoever stands at it looks west.
const TABLE_AT := Vector3(-36.2, 0.0, 0.0)
const TABLE_SIZE := Vector3(0.75, 0.78, 1.3)
const SHEET_AT := TABLE_AT + Vector3(0.02, TABLE_SIZE.y + 0.008, 0)
const PAPER := Vector2(210, 297)
const SCATTER := Rect2(-400, -190, 800, 380)
const GRID := Vector2i(10, 14)
const SCAN_CELL := 35
const DECOYS := 14
# Millimetres to a dot of a digit, 5 by 7 dots; large enough to read over the typed lines once scanned.
const DIGIT_DOT := 2.4
const CAM_FAR := 0.55
const CAM_NEAR := 0.36
const TURN := deg_to_rad(8.0)
const PHOTO_WIDTH := 800
# What the phone's app leaves free of bars on each side (camera_viewfinder.gd).
const APP_BAR := 150.0
const PHOTO_REACH := 2.5
# As many as the computer's list has room for.
const PHOTOS_MAX := 5

var night: Node
var world: Node3D
var scraps := {}
var disk: Node3D
var table: Node3D
var sheet: MeshInstance3D
var cells: Array = []
var puzzle: RefCounted
var view: Node3D
var bake := -1
var shooting := false
var panel: Control
var table_port: SubViewport
var table_cam: Camera3D
var title: Label
var help: Label
var phone_port: SubViewport
var phone_cam: Camera3D

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "TornNote"
	for id in SPOTS:
		var scrap := _item("Scrap_" + id, Vector3(0.22, 0.1, 0.2), SPOTS[id], "E / Lấy mảnh giấy bị xé", _take_scrap.bind(id), night.drawer if id == "drawer" else world)
		_build_scrap(scrap.visual, 0.5 if id == "drawer" else 1.0)
		scraps[id] = scrap
	disk = _item("Floppy", Vector3(0.25, 0.14, 0.25), DISK_AT, "E / Lấy đĩa mềm", _take_disk, world)
	_build_disk()
	_build_table()
	_build_panel()
	_build_phone()

# Draws the sheet for this night's code. Baking the paper takes over a second, so not on the main thread.
func prepare() -> void:
	var code: String = night.state.code
	cells = answer_cells(code)
	puzzle = PaperPuzzle.new()
	puzzle.config["texture_width"] = 640
	puzzle.config["density"] = 0.35
	puzzle.config["embed"] = sheet_digits(code, cells)
	bake = WorkerThreadPool.add_task(puzzle.regenerate_all)

func _exit_tree() -> void:
	if bake >= 0:
		WorkerThreadPool.wait_for_task_completion(bake)

# The pieces, once the sheet is baked.
func _ready_sheet() -> void:
	if view != null:
		return
	WorkerThreadPool.wait_for_task_completion(bake)
	bake = -1
	puzzle.state.origin = -PAPER * 0.5
	puzzle.state.scatter(hash(night.state.code), SCATTER)
	view = PuzzleView.new()
	table_port.add_child(view)
	view.build(puzzle)
	view.completed.connect(_on_joined)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = view.front_material.albedo_texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.92
	sheet.material_override = mat

# --- The sheet ---

# One cell for each digit of the code: each further down than the last, never in touching cells.
static func answer_cells(code: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(code)
	var out: Array = []
	var span := (GRID.y - 2) / float(code.length())
	for i in range(code.length()):
		var row := 1 + int(i * span + rng.randf() * (span - 1.0))
		var col := rng.randi_range(1, GRID.x - 2)
		while i > 0 and row - out[-1].y < 2 and absi(col - out[-1].x) < 2:
			col = rng.randi_range(1, GRID.x - 2)
		out.append(Vector2i(col, row))
	return out

# The code's digits in their cells, and others just like them around.
static func sheet_digits(code: String, at: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(code) + 1
	var out: Array = []
	for i in range(at.size()):
		out.append(_digit(at[i], code[i], rng))
	var taken := at.duplicate()
	while taken.size() < at.size() + DECOYS:
		var cell := Vector2i(rng.randi_range(1, GRID.x - 2), rng.randi_range(1, GRID.y - 2))
		if not taken.has(cell):
			taken.append(cell)
			out.append(_digit(cell, str(rng.randi_range(0, 9)), rng))
	return out

static func _digit(cell: Vector2i, ch: String, rng: RandomNumberGenerator) -> Dictionary:
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * PAPER / Vector2(GRID)
	return {"x": middle.x - DIGIT_DOT * 2.5 + rng.randf_range(-1.5, 1.5), "y": middle.y - DIGIT_DOT * 3.5 + rng.randf_range(-1.5, 1.5), "ch": ch, "cell": DIGIT_DOT}

# The file on the disk: holes exactly where the code's digits are.
func disk_file() -> Dictionary:
	return {"label": "A:", "file": {"name": "ghi_chu.dat", "mask": cells, "cols": GRID.x, "rows": GRID.y, "cell": SCAN_CELL}}

# --- What there is to do next ---

func goal() -> Array:
	var state: Dictionary = night.state
	if state.scraps.size() < SPOTS.size():
		var left: Array = SPOTS.keys().filter(func(id: String) -> bool: return not state.scraps.has(id))
		var feet: Vector3 = world.player.global_position
		left.sort_custom(func(a: String, b: String) -> bool: return feet.distance_to(scraps[a].global_position) < feet.distance_to(scraps[b].global_position))
		return ["Mảnh giấy bị xé (%d/%d) · còn ở %s" % [state.scraps.size(), SPOTS.size(), SPOT_NAMES[left[0]]], scraps[left[0]].global_position]
	if not state.joined:
		return ["Đã đủ mảnh giấy · ghép lại ở bàn trong " + night.SAVE_ROOM_NAME, SHEET_AT]
	if state.note_photos.is_empty():
		return ["Chụp tờ giấy trên bàn bằng điện thoại (chuột phải để ngắm, lăn chuột để phóng to)", SHEET_AT]
	if not state.disk:
		return ["Đĩa mềm ở thư viện A-105 · cần nó để đọc tờ giấy", DISK_AT]
	if not state.file_read:
		return ["Máy tính hiệu trưởng B-104 · quét ảnh, mở tệp trên đĩa mềm", night.computer.use.global_position]
	return ["Đặt tệp hỏng lên bản quét, đọc 4 số qua các lỗ · nhập vào két", night.CementSafe.SAFE_AT + Vector3.UP * 0.9]

func refresh() -> void:
	var state: Dictionary = night.state
	for id in scraps:
		scraps[id].set_available(_scrap_wanted(id))
	disk.set_available(not state.disk)
	sheet.visible = state.joined
	if state.joined:
		_ready_sheet()
		table.prompt = "Chụp tờ giấy bằng điện thoại"
	elif state.scraps.size() < SPOTS.size():
		table.prompt = "Bàn ghép giấy · còn thiếu mảnh (%d/%d)" % [state.scraps.size(), SPOTS.size()]
	else:
		table.prompt = "E / Ghép các mảnh giấy"

func _scrap_wanted(id: String) -> bool:
	return not night.state.scraps.has(id) and (id != "drawer" or night.drawer_goal > 0.0)

func _process(_delta: float) -> void:
	if scraps.drawer.visible != _scrap_wanted("drawer"):
		scraps.drawer.set_available(_scrap_wanted("drawer"))

func _take_scrap(id: String) -> void:
	night.state.scraps.append(id)
	world.soundscape.cue("paper", -16)
	refresh()
	var count: int = night.state.scraps.size()
	night._save("Mảnh giấy bị xé %d/%d" % [count, SPOTS.size()])
	if count == SPOTS.size():
		night.hud.show_tip("Đủ mảnh rồi · ghép lại ở bàn trong " + night.SAVE_ROOM_NAME, 4.0)
	else:
		night.hud.show_tip("Mảnh giấy bị xé (%d/%d) · phần còn lại ở chỗ khác" % [count, SPOTS.size()], 4.0)

func _take_disk() -> void:
	night.state.disk = true
	world.soundscape.cue("paper", -18)
	refresh()
	night._save("Đĩa mềm")
	night.hud.show_tip("Đĩa mềm · máy tính ở phòng hiệu trưởng B-104 có ổ đọc", 4.0)

# --- Putting the scraps together ---

func is_open() -> bool:
	return panel.visible

func _use_table() -> void:
	if night.state.joined:
		night.hud.show_tip("Cầm điện thoại, chuột phải để ngắm, lăn chuột để phóng to, chuột trái để chụp", 4.0)
	elif night.state.scraps.size() == SPOTS.size():
		open_table()

func open_table() -> void:
	_ready_sheet()
	table_cam.position.y = CAM_FAR
	title.text = "Ghép các mảnh giấy"
	help.text = "Kéo chuột trái: di chuyển      Lăn chuột / Q / R: xoay mảnh đang giữ      Esc / E: rời bàn"
	table_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	panel.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_table() -> void:
	if not panel.visible: return
	view.end_drag()
	table_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	panel.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	refresh()

func _on_joined() -> void:
	puzzle.state.reconstruct()
	view.flatten()
	night.state.joined = true
	world.soundscape.cue("paper", -14)
	refresh()
	night._save("Đã ghép xong tờ giấy")
	title.text = "Tờ giấy đã liền lại"
	help.text = "Toàn chữ số, không biết số nào mới đúng · chụp lại bằng điện thoại rồi xem trên máy tính      Esc / E: rời bàn"
	create_tween().tween_property(table_cam, "position:y", CAM_NEAR, 0.8).set_trans(Tween.TRANS_SINE)

func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		view.drag(table_cam.project_ray_origin(event.position), table_cam.project_ray_normal(event.position))
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed: view.end_drag()
			elif not night.state.joined: view.begin_drag(table_cam.project_ray_origin(event.position), table_cam.project_ray_normal(event.position))
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP: view.rotate_dragged(TURN)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN: view.rotate_dragged(-TURN)
	panel.accept_event()

func _input(event: InputEvent) -> void:
	if not panel.visible or not (event is InputEventKey) or not event.pressed:
		return
	match event.keycode:
		KEY_ESCAPE, KEY_E:
			if not event.echo: close_table()
		KEY_Q: view.rotate_dragged(-TURN)
		KEY_R: view.rotate_dragged(TURN)
	get_viewport().set_input_as_handled()

# --- The photo ---

# The sheet's corners on the player's screen; empty when one is behind the camera.
func _corners() -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var at: Vector3 = sheet.to_global(Vector3(corner.x * PAPER.x, 0, corner.y * PAPER.y) * 0.001)
		if world.player.camera.is_position_behind(at):
			return PackedVector2Array()
		out.append(world.player.camera.unproject_position(at))
	return out

func _frame() -> Rect2:
	var side: Vector2 = world.get_viewport().get_visible_rect().size
	return Rect2(APP_BAR, 0, side.x - APP_BAR * 2, side.y)

# Whether a photo taken now would be of the sheet.
func in_frame() -> bool:
	if not night.state.joined or world.player.camera.global_position.distance_to(sheet.global_position) > PHOTO_REACH:
		return false
	var points := _corners()
	return not points.is_empty() and _frame().has_point((points[0] + points[2]) * 0.5)

# 0 to 1: the whole sheet in the frame, upright (or square to it), large enough, held still.
func photo_quality() -> float:
	var points := _corners()
	if points.is_empty(): return 0.0
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points: box = box.expand(point)
	var tilt := fposmod(rad_to_deg((points[1] - points[0]).angle()) + 45.0, 90.0) - 45.0
	var speed: Vector3 = world.player.velocity
	var shake := clampf(Vector2(speed.x, speed.z).length() / 3.2, 0.0, 1.0)
	var large := clampf(maxf(box.size.x, box.size.y) / (_frame().size.y * 0.6), 0.0, 1.0)
	return PhotoLogic.photo_quality(PhotoLogic.coverage(box, _frame()), tilt, shake) * large

# The phone has just gone off (player.gd take_photo).
func phone_photo() -> void:
	if shooting or not in_frame():
		return
	shooting = true
	var quality := photo_quality()
	var frame := _frame()
	phone_port.size = Vector2i(PHOTO_WIDTH, roundi(PHOTO_WIDTH * frame.size.y / frame.size.x))
	phone_cam.global_transform = world.player.camera.global_transform
	phone_cam.fov = world.player.camera.fov
	phone_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var shot := phone_port.get_texture().get_image()
	shooting = false
	if shot == null or shot.is_empty() or night.fail_clock >= 0.0:
		return
	shot.convert(Image.FORMAT_RGB8)
	var data := PhotoLogic.phone_filter(shot.get_data(), shot.get_width(), shot.get_height(), randi())
	add_photo(Image.create_from_data(shot.get_width(), shot.get_height(), false, Image.FORMAT_RGB8, data), quality)

func add_photo(image: Image, quality: float) -> void:
	var verdict: String = PhotoLogic.scan_verdict(quality).status
	if verdict == "retake":
		night.hud.show_tip("Ảnh hỏng (%d%%) · đứng yên, cho cả tờ giấy vào khung, phóng to thêm" % roundi(quality * 100), 4.0)
		return
	var photos: Array = night.state.note_photos
	photos.append({"image": image, "texture": ImageTexture.create_from_image(image), "quality": quality, "verdict": verdict})
	if photos.size() > PHOTOS_MAX: photos.pop_front()
	night._save("Ảnh chụp tờ giấy")
	night.hud.show_tip("Ảnh %s (%d%%) · cắm điện thoại vào máy tính hiệu trưởng để quét" % ["rõ" if verdict == "ok" else "hơi mờ", roundi(quality * 100)], 4.0)

# --- Building ---

func _item(label: String, size: Vector3, at: Vector3, prompt: String, action: Callable, parent: Node3D) -> Node3D:
	var item := Item.new()
	item.name = label
	item.size = size
	item.position = at
	item.prompt = prompt
	item.on_use = action
	parent.add_child(item)
	return item

func _material(color: Color, rough := 0.9) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _material(color, 0.6)
	mesh.position = at
	parent.add_child(mesh)

# A few ragged bits of paper lying over each other.
func _build_scrap(root: Node3D, side: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in range(4):
		var rim: Array = []
		for k in range(9):
			rim.append(Vector3(cos(TAU * k / 9), 0, sin(TAU * k / 9)) * rng.randf_range(0.03, 0.055) * side)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for k in range(9):
			for point in [Vector3.ZERO, rim[k], rim[(k + 1) % 9]]: tool.add_vertex(point)
		var mesh := MeshInstance3D.new()
		mesh.mesh = tool.commit()
		mesh.material_override = _material(Color(0.93, 0.9, 0.8).darkened(0.05 * i))
		mesh.position = Vector3(rng.randf_range(-0.05, 0.05), 0.003 * (i + 1), rng.randf_range(-0.05, 0.05)) * Vector3(side, 1, side)
		root.add_child(mesh)

func _build_disk() -> void:
	disk.visual.rotation.y = 0.4
	_box(disk.visual, Vector3(0, 0.003, 0), Vector3(0.09, 0.004, 0.094), Color(0.1, 0.13, 0.22))
	_box(disk.visual, Vector3(0, 0.004, -0.032), Vector3(0.045, 0.004, 0.028), Color(0.7, 0.71, 0.73))
	_box(disk.visual, Vector3(0, 0.004, 0.02), Vector3(0.07, 0.004, 0.046), Color(0.92, 0.9, 0.84))

func _build_table() -> void:
	var model: Node3D = TABLE.instantiate()
	world.add_child(model)
	var bounds := AABB()
	for part in model.find_children("*", "MeshInstance3D", true, false):
		# Dark wood: on the model's own pale top the scan takes the table for the sheet.
		part.material_override = _material(Color(0.13, 0.08, 0.05), 0.8)
		var piece: AABB = model.global_transform.affine_inverse() * part.global_transform * part.mesh.get_aabb()
		bounds = piece if bounds.size == Vector3.ZERO else bounds.merge(piece)
	# Turned a quarter, so its long side lies along the wall.
	model.scale = Vector3(TABLE_SIZE.z, TABLE_SIZE.y, TABLE_SIZE.x) / bounds.size
	model.rotation.y = PI * 0.5
	model.position = TABLE_AT - model.basis * Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = TABLE_SIZE
	shape.shape = box
	body.add_child(shape)
	body.position = TABLE_AT + Vector3.UP * TABLE_SIZE.y * 0.5
	world.add_child(body)
	# A dark blotter: the scan finds the sheet by its edge against what it lies on.
	_box(world, SHEET_AT - Vector3(0, 0.006, 0), Vector3(0.5, 0.008, 0.62), Color(0.07, 0.11, 0.1))
	table = _item("PaperTable", Vector3(0.7, 0.3, 1.2), SHEET_AT + Vector3(0.05, 0.1, 0), "", _use_table, world)
	sheet = MeshInstance3D.new()
	sheet.name = "JoinedSheet"
	var plane := PlaneMesh.new()
	plane.size = PAPER * 0.001
	sheet.mesh = plane
	sheet.position = SHEET_AT
	sheet.rotation.y = PI * 0.5
	world.add_child(sheet)

func _label(size: int, color: Color, top: float) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.anchor_right = 1.0
	label.anchor_top = top
	label.anchor_bottom = top
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return label

# The table from above, in a little world of its own: the school's dark and its HUD stay out of it.
func _build_panel() -> void:
	panel = Control.new()
	panel.name = "PaperTablePanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_panel_input)
	world.get_node("HUD").get_child(0).add_child(panel)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	table_port = SubViewport.new()
	table_port.own_world_3d = true
	table_port.msaa_3d = Viewport.MSAA_4X
	table_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	box.add_child(table_port)
	table_cam = Camera3D.new()
	table_cam.fov = 60.0
	table_cam.near = 0.02
	table_cam.rotation.x = -PI * 0.5
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.93, 0.82)
	env.ambient_light_energy = 0.55
	table_cam.environment = env
	table_port.add_child(table_cam)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.85, 0.62)
	lamp.light_energy = 0.5
	lamp.omni_range = 2.0
	lamp.position = Vector3(-0.3, 0.7, -0.3)
	table_port.add_child(lamp)
	var top := Node3D.new()
	table_port.add_child(top)
	_box(top, Vector3(0, -0.02, 0), Vector3(1.6, 0.03, 1.0), Color(0.16, 0.1, 0.06))
	title = _label(24, Color(1.0, 0.92, 0.78), 0.03)
	help = _label(15, Color(0.85, 0.83, 0.78), 0.94)
	panel.hide()

# The phone's own eye on the school: what the player sees, flash-lit, without the hand or the HUD.
func _build_phone() -> void:
	phone_port = SubViewport.new()
	phone_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(phone_port)
	phone_port.world_3d = world.get_world_3d()
	phone_cam = Camera3D.new()
	phone_cam.near = 0.05
	phone_cam.cull_mask = 0xFFFFF & ~HeldItem.HELD_LAYER
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.97, 1.0)
	env.ambient_light_energy = 0.8
	phone_cam.environment = env
	phone_port.add_child(phone_cam)
