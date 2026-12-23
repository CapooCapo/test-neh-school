extends Node
# The computer on the principal's desk (B-104): a monitor left on, its keyboard and mouse, the
# tower on the floor beside the desk. The screen glows a dim desktop blue, so it shows in the
# dark room. E at the monitor brings up the desktop (principal_pc.gd) over the paused game.
const Item := preload("res://scripts/cement/cement_item.gd")
const PrincipalPc := preload("res://scripts/cement/principal_pc.gd")
# The desk (tools/build_map.gd "principal", turned): its top measured at y 0.79, spanning about
# x -22.2..-20.2 and z -26.5..-25.5; the principal's chair is on the +z side. The drawer with
# the old photo is under the top at x -21.6, so everything here keeps to the chair's right.
const DESK_TOP := 0.79
const MONITOR_AT := Vector3(-20.72, DESK_TOP, -26.2)
const MONITOR_TALL := 0.42
const KEYBOARD_AT := Vector3(-20.72, DESK_TOP, -25.78)
const MOUSE_AT := Vector3(-20.4, DESK_TOP, -25.76)
# On the floor just past the desk's end, out of the chair's way.
const TOWER_AT := Vector3(-19.95, 0.0, -26.05)
const TOWER_SIZE := Vector3(0.2, 0.44, 0.46)

var night: Node
var world: Node3D
var pc_ui: Control
var use: Node3D
var monitor: Node3D
var screen_face: MeshInstance3D
var glow: OmniLight3D
var power_light: MeshInstance3D
var powered := true

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "PrincipalComputer"
	var root := Node3D.new()
	root.name = "PrincipalComputerProps"
	world.add_child(root)
	var screen_box := _place(root, "res://assets/kenney_furniture/computerScreen.glb", MONITOR_AT, MONITOR_TALL)
	monitor = screen_box[0]
	_place(root, "res://assets/kenney_furniture/computerKeyboard.glb", KEYBOARD_AT, 0.04)
	_build_mouse(root)
	_build_tower(root)
	_build_screen(root, screen_box[1])
	pc_ui = PrincipalPc.new()
	world.get_node("HUD").get_child(0).add_child(pc_ui)
	pc_ui.setup(world)
	pc_ui.file_read.connect(func() -> void: night.state.file_read = true)
	# The taskbar shows the night's own time when the chapter keeps one.
	if night != null and night.has_method("minute"):
		pc_ui.clock = func() -> String: return clock_text(night.minute())
	use = Item.new()
	use.name = "PrincipalComputer"
	use.size = Vector3(0.62, 0.46, 0.3)
	use.prompt = "E / Dùng máy tính"
	use.on_use = open_ui
	use.position = MONITOR_AT + Vector3(0, 0.25, 0.02)
	world.add_child(use)

func ui_open() -> bool:
	return pc_ui != null and pc_ui.is_open()

func open_ui() -> void:
	if not powered: return
	var state: Dictionary = night.state
	var first: bool = state.disk and not state.disk_in
	if first:
		state.disk_in = true
		world.soundscape.at("torch", TOWER_AT + Vector3.UP * 0.3, -14)
	pc_ui.set_media(state.note_photos, night.torn.disk_file() if state.disk_in else {})
	pc_ui.open()
	if first: pc_ui.open_app("floppy")

# The main switch (camera_system.gd) takes the computer with it.
func set_power(on: bool) -> void:
	powered = on
	screen_face.visible = on
	glow.visible = on
	power_light.visible = on
	use.prompt = "E / Dùng máy tính" if on else "Máy tính không có điện"

# Game minutes since 22:30 as a wall clock.
static func clock_text(minutes: float) -> String:
	var total := 22 * 60 + 30 + int(minutes)
	return "%02d:%02d" % [(total / 60) % 24, total % 60]

# A Kenney model stood on `at`, `tall` high, centred there (as home_world.gd _prop does).
# Returns [model, its bounds in the root's frame].
func _place(root: Node3D, path: String, at: Vector3, tall: float) -> Array:
	var model: Node3D = load(path).instantiate()
	root.add_child(model)
	var bounds := AABB()
	var first := true
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var local: Transform3D = model.global_transform.affine_inverse() * part.global_transform
		var piece: AABB = local * part.mesh.get_aabb()
		bounds = piece if first else bounds.merge(piece)
		first = false
	var size := tall / bounds.size.y
	model.scale = Vector3.ONE * size
	model.position = at - Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * size
	var placed := AABB(model.position + bounds.position * size, bounds.size * size)
	return [model, placed]

func _material(color: Color, rough := 0.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	return mat

func _mesh(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh

func _build_mouse(root: Node3D) -> void:
	_mesh(root, MOUSE_AT + Vector3(0, 0.002, 0), Vector3(0.2, 0.004, 0.17), _material(Color(0.08, 0.09, 0.12), 0.9))
	_mesh(root, MOUSE_AT + Vector3(0, 0.017, 0), Vector3(0.06, 0.026, 0.1), _material(Color(0.55, 0.56, 0.56), 0.5))

# The tower on the floor: a beige-grey case, its power light on.
func _build_tower(root: Node3D) -> void:
	var case := _mesh(root, TOWER_AT + Vector3(0, TOWER_SIZE.y * 0.5, 0), TOWER_SIZE, _material(Color(0.62, 0.62, 0.6), 0.55))
	case.name = "PcTower"
	var front_z := TOWER_SIZE.z * 0.5
	_mesh(case, Vector3(0, 0.12, front_z + 0.002), Vector3(0.16, 0.05, 0.004), _material(Color(0.25, 0.25, 0.26)))
	_mesh(case, Vector3(0, 0.04, front_z + 0.002), Vector3(0.16, 0.05, 0.004), _material(Color(0.25, 0.25, 0.26)))
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(0.3, 1.0, 0.45)
	led_mat.emission_enabled = true
	led_mat.emission = Color(0.3, 1.0, 0.45)
	led_mat.emission_energy_multiplier = 3.0
	power_light = _mesh(case, Vector3(0.05, -0.08, front_z + 0.003), Vector3(0.014, 0.014, 0.004), led_mat)
	var body := StaticBody3D.new()
	body.name = "PcTowerBody"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = TOWER_SIZE
	shape.shape = box
	body.add_child(shape)
	body.position = TOWER_AT + Vector3(0, TOWER_SIZE.y * 0.5, 0)
	root.add_child(body)

# The lit screen: the desktop's picture on a quad over the monitor's panel, and a faint blue
# light thrown on the desk and whoever sits at it.
func _build_screen(root: Node3D, box: AABB) -> void:
	var face := QuadMesh.new()
	face.size = Vector2(box.size.x * 0.88, box.size.y * 0.64)
	screen_face = MeshInstance3D.new()
	screen_face.name = "ScreenFace"
	screen_face.mesh = face
	screen_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var picture := ImageTexture.create_from_image(PrincipalPc.screen_image(Vector2i(192, 120)))
	mat.albedo_texture = picture
	mat.albedo_color = Color(0.75, 0.8, 0.9)
	mat.emission_enabled = true
	mat.emission_texture = picture
	mat.emission_energy_multiplier = 0.6
	screen_face.material_override = mat
	screen_face.position = Vector3(box.get_center().x, box.position.y + box.size.y * 0.6, box.end.z + 0.004)
	root.add_child(screen_face)
	glow = OmniLight3D.new()
	glow.name = "ScreenGlow"
	glow.light_color = Color(0.55, 0.72, 1.0)
	glow.light_energy = 0.22
	glow.omni_range = 2.2
	# No glint on the glossy desk top, only the soft spill.
	glow.light_specular = 0.0
	glow.shadow_enabled = false
	glow.position = screen_face.position + Vector3(0, 0.15, 0.45)
	root.add_child(glow)
