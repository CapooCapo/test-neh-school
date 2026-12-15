extends Node
# The safe in the sealed room and the note with its code.
# - The note: folded in four, lying in the principal's desk drawer beside the old photo
#   (cement_night.gd _build_photo); it can be taken whenever the drawer is open.
# - The safe: on the west wall, facing the hole. E brings up the keypad (safe_keypad.gd); the
#   right code swings the door open, a wrong one costs a game minute. Inside lies the photo
#   (deal_photo.gd); E takes it and holds it up (photo_card.gd), the date on its back.
signal opened
signal photo_taken

const Item := preload("res://scripts/cement/cement_item.gd")
const DealPhoto := preload("res://scripts/cement/deal_photo.gd")
const Keypad := preload("res://scripts/cement/safe_keypad.gd")
const PhotoCard := preload("res://scripts/cement/photo_card.gd")
# The code is drawn anew for each night (random_code, kept in the night's state so a restore
# keeps it). The note's place in the drawer, beside the photo, and its box for E.
const PAPER_IN_DRAWER := Vector3(0.175, -0.045, -0.13)
const DATE := "13/12/2010"
# Against the sealed room's west wall (tools/build_map.gd SEALED_ROOM), its door towards +x.
const SAFE_AT := Vector3(-35.6, 0.05, -45.8)
const SAFE_SIZE := Vector3(0.6, 0.75, 0.55)
const WALL := 0.05
const DOOR_OPEN := -1.9

var night: Node
var world: Node3D
var safe: Node3D
var door: Node3D
var door_open := 0.0
var door_goal := 0.0
var use: Node3D
var keypad_screen: Label3D
var inside_photo: MeshInstance3D
var paper: Node3D
var keypad: Control
var card: Control
var photo_image: Image
var photo_texture: Texture2D

# Four digits, not all the same.
static func random_code(rng: RandomNumberGenerator = null) -> String:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	while true:
		var code := ""
		for i in range(4):
			code += str(rng.randi_range(0, 9))
		if code != code[0].repeat(4):
			return code
	return ""

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "CementSafe"
	_build_safe()
	_build_paper()
	var layer: Node = world.get_node("HUD").get_child(0)
	keypad = Keypad.new()
	layer.add_child(keypad)
	keypad.setup()
	keypad.submitted.connect(try_code)
	card = PhotoCard.new()
	layer.add_child(card)
	card.setup()
	_render_photo()

func ui_open() -> bool:
	return keypad.is_open() or card.is_open()

func _render_photo() -> void:
	photo_image = await DealPhoto.render(world)
	if photo_image == null or photo_image.is_empty():
		return
	photo_texture = ImageTexture.create_from_image(DealPhoto.print_image(photo_image, Vector2i(960, 640)))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(DealPhoto.print_image(photo_image))
	mat.roughness = 0.5
	inside_photo.material_override = mat

# --- The safe ---

func _metal(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.55
	mat.roughness = 0.45
	return mat

func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh

func _build_safe() -> void:
	safe = Node3D.new()
	safe.name = "Safe"
	safe.position = SAFE_AT
	# Built facing +z, turned to face the room (+x).
	safe.rotation.y = PI * 0.5
	world.add_child(safe)
	var green := _metal(Color(0.16, 0.22, 0.19))
	var inner := _metal(Color(0.08, 0.08, 0.08))
	var w := SAFE_SIZE.x
	var h := SAFE_SIZE.y
	var d := SAFE_SIZE.z
	for part in [[Vector3(0, WALL * 0.5, 0), Vector3(w, WALL, d)], [Vector3(0, h - WALL * 0.5, 0), Vector3(w, WALL, d)],
			[Vector3(-w * 0.5 + WALL * 0.5, h * 0.5, 0), Vector3(WALL, h, d)], [Vector3(w * 0.5 - WALL * 0.5, h * 0.5, 0), Vector3(WALL, h, d)],
			[Vector3(0, h * 0.5, -d * 0.5 + WALL * 0.5), Vector3(w, h, WALL)]]:
		_box(safe, part[0], part[1], green)
	_box(safe, Vector3(0, h * 0.5, -d * 0.5 + WALL + 0.002), Vector3(w - WALL * 2, h - WALL * 2, 0.004), inner)
	_box(safe, Vector3(0, WALL + 0.002, 0), Vector3(w - WALL * 2, 0.004, d - WALL), inner)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var collider := BoxShape3D.new()
	collider.size = SAFE_SIZE
	shape.shape = collider
	shape.position = Vector3(0, h * 0.5, 0)
	body.add_child(shape)
	safe.add_child(body)
	# The door, hinged on its left edge, with the keypad and the handle wheel.
	door = Node3D.new()
	door.position = Vector3(-w * 0.5, 0, d * 0.5)
	safe.add_child(door)
	var leaf_w := w
	_box(door, Vector3(leaf_w * 0.5, h * 0.5, 0.03), Vector3(leaf_w, h, 0.06), green)
	_box(door, Vector3(leaf_w * 0.5, h * 0.5, 0.062), Vector3(leaf_w - 0.08, h - 0.08, 0.004), _metal(Color(0.19, 0.26, 0.22)))
	var pad := _box(door, Vector3(leaf_w * 0.68, h * 0.6, 0.068), Vector3(0.15, 0.2, 0.012), _metal(Color(0.07, 0.07, 0.07)))
	keypad_screen = Label3D.new()
	keypad_screen.text = "- - - -"
	keypad_screen.font_size = 28
	keypad_screen.pixel_size = 0.0012
	keypad_screen.modulate = Color(0.45, 1.0, 0.55)
	keypad_screen.position = Vector3(0, 0.07, 0.008)
	pad.add_child(keypad_screen)
	var key_mat := _metal(Color(0.6, 0.6, 0.58))
	for row in range(4):
		for col in range(3):
			_box(pad, Vector3(-0.04 + col * 0.04, 0.03 - row * 0.033, 0.008), Vector3(0.028, 0.022, 0.006), key_mat)
	var wheel := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.07
	disc.bottom_radius = 0.07
	disc.height = 0.025
	wheel.mesh = disc
	wheel.material_override = _metal(Color(0.62, 0.6, 0.52))
	wheel.rotation.x = PI * 0.5
	wheel.position = Vector3(leaf_w * 0.32, h * 0.45, 0.075)
	door.add_child(wheel)
	# The photo lying on the floor of the safe, face up.
	inside_photo = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.12)
	inside_photo.mesh = quad
	inside_photo.rotation = Vector3(-PI * 0.5, 0, 0.15)
	inside_photo.position = Vector3(0, WALL + 0.006, 0.02)
	var blank := StandardMaterial3D.new()
	blank.albedo_color = Color(0.7, 0.62, 0.5)
	inside_photo.material_override = blank
	safe.add_child(inside_photo)
	use = Item.new()
	use.name = "SafeUse"
	use.size = Vector3(w + 0.1, h, 0.2)
	use.position = Vector3(0, h * 0.5, d * 0.5 + 0.1)
	use.on_use = _use
	safe.add_child(use)

func _use() -> void:
	if not night.state.opened:
		keypad.open()
	elif not night.state.safe:
		take_photo()
	else:
		show_photo()

func try_code(code: String) -> void:
	var right: bool = code == night.state.code
	keypad.answer(right)
	if not right:
		world.soundscape.cue("lock", -22)
		night.add_minutes(1.0)
		return
	world.soundscape.at("lock", SAFE_AT + Vector3(0.3, 0.5, 0), -12)
	get_tree().create_timer(0.7).timeout.connect(func() -> void:
		keypad.close()
		open_door())

func open_door() -> void:
	if night.state.opened: return
	night.state.opened = true
	door_goal = 1.0
	keypad_screen.text = "MỞ"
	world.soundscape.at("door", SAFE_AT + Vector3(0.3, 0.5, 0), -14)
	_refresh()
	opened.emit()

func take_photo() -> void:
	night.state.safe = true
	inside_photo.visible = false
	world.soundscape.cue("paper", -16)
	_refresh()
	photo_taken.emit()
	show_photo()

func show_photo() -> void:
	card.open_photo(photo_texture, DATE)

# --- The note with the code ---

func _build_paper() -> void:
	paper = Item.new()
	paper.name = "CodeNote"
	paper.size = Vector3(0.11, 0.06, 0.14)
	paper.position = PAPER_IN_DRAWER
	paper.prompt = "E / Lấy mẩu giấy gấp tư"
	paper.on_use = take_paper
	night.drawer.add_child(paper)
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.11)
	sheet.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.9, 0.8)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sheet.material_override = mat
	# Lying flat in the drawer, a little askew.
	sheet.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	sheet.rotation.y = -0.25
	paper.visual.add_child(sheet)
	# The fold across its middle.
	var fold := MeshInstance3D.new()
	var line := QuadMesh.new()
	line.size = Vector2(0.08, 0.003)
	fold.mesh = line
	var crease := StandardMaterial3D.new()
	crease.albedo_color = Color(0.7, 0.68, 0.6)
	fold.material_override = crease
	fold.position = Vector3(0, 0, 0.0005)
	sheet.add_child(fold)

func take_paper() -> void:
	night.state.paper = true
	world.soundscape.cue("paper", -16)
	_refresh()
	card.open_paper(night.state.code)

func paper_wanted() -> bool:
	return not night.state.paper and night.drawer_goal > 0.0

# --- State ---

func _refresh() -> void:
	paper.set_available(paper_wanted())
	use.prompt = "E / Nhập mã két sắt" if not night.state.opened else ("E / Lấy tấm ảnh trong két" if not night.state.safe else "E / Xem lại tấm ảnh")
	inside_photo.visible = not night.state.safe
	use.set_available(night.state.wall)

# Back in line with the state (start, restore).
func reset() -> void:
	door_goal = 1.0 if night.state.opened else 0.0
	door_open = door_goal
	keypad_screen.text = "MỞ" if night.state.opened else "- - - -"
	if keypad.is_open(): keypad.close()
	if card.is_open(): card.close()
	_refresh()

func _process(delta: float) -> void:
	door_open = move_toward(door_open, door_goal, delta * 1.2)
	door.rotation.y = ease(door_open, -1.8) * DOOR_OPEN
	# The note can be taken while the drawer is open.
	if paper.visible != paper_wanted():
		paper.set_available(paper_wanted())
	if night.state.wall and not use.visible:
		_refresh()
