extends Node
# The photo in the safe: the guard and the principal handing something over across a table, an
# open briefcase full of banknotes between them. Rendered once, in a little world of its own
# (a SubViewport with its own World3D, so nothing of the school shows or is disturbed), lit like
# a flash snapshot, then printed: faded colours, warm cast, dark corners, grain.
const SealedDoor := preload("res://scripts/cement/sealed_door.gd")
const Humanoid := preload("res://scripts/humanoid_model.gd")
const SIZE := Vector2i(960, 640)
const PRINT_SIZE := Vector2i(480, 320)

static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, rough := 0.85) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh

# A stack of notes with a paper band round the middle.
static func _stack(parent: Node3D, at: Vector3, color: Color, yaw := 0.0) -> void:
	var stack := Node3D.new()
	stack.position = at
	stack.rotation.y = yaw
	parent.add_child(stack)
	_box(stack, Vector3(0, 0.02, 0), Vector3(0.16, 0.04, 0.075), color, 0.95)
	_box(stack, Vector3(0, 0.02, 0), Vector3(0.03, 0.042, 0.077), Color(0.92, 0.9, 0.82), 0.95)

static func build_set(root: Node3D) -> Camera3D:
	var cream := Color(0.82, 0.78, 0.66)
	var dado := Color(0.16, 0.3, 0.27)
	_box(root, Vector3(0, -0.05, 0), Vector3(7, 0.1, 7), Color(0.5, 0.5, 0.47))
	_box(root, Vector3(0, 1.8, -1.6), Vector3(7, 3.6, 0.1), cream)
	_box(root, Vector3(0, 0.6, -1.54), Vector3(7, 1.2, 0.02), dado)
	_box(root, Vector3(-2.2, 1.8, 0), Vector3(0.1, 3.6, 7), cream)
	# The table, the briefcase open on it, money in it and beside it.
	var wood := Color(0.42, 0.28, 0.17)
	_box(root, Vector3(0, 0.74, 0), Vector3(1.3, 0.05, 0.75), wood, 0.6)
	for x in [-0.6, 0.6]:
		for z in [-0.32, 0.32]:
			_box(root, Vector3(x, 0.36, z), Vector3(0.05, 0.72, 0.05), wood)
	var leather := Color(0.12, 0.08, 0.06)
	var case_root := Node3D.new()
	case_root.position = Vector3(0.05, 0.765, -0.05)
	root.add_child(case_root)
	_box(case_root, Vector3(0, 0.005, 0), Vector3(0.48, 0.01, 0.34), leather, 0.5)
	for side in [[Vector3(0, 0.05, 0.165), Vector3(0.48, 0.1, 0.01)], [Vector3(0, 0.05, -0.165), Vector3(0.48, 0.1, 0.01)],
			[Vector3(0.235, 0.05, 0), Vector3(0.01, 0.1, 0.34)], [Vector3(-0.235, 0.05, 0), Vector3(0.01, 0.1, 0.34)]]:
		_box(case_root, side[0], side[1], leather, 0.5)
	var lid := _box(case_root, Vector3(0, 0.2, -0.2), Vector3(0.48, 0.34, 0.02), leather, 0.5)
	lid.rotation.x = 0.25
	var notes := [Color(0.25, 0.55, 0.68), Color(0.78, 0.42, 0.3), Color(0.38, 0.6, 0.36)]
	for row in range(4):
		for col in range(2):
			for layer in range(2):
				_stack(case_root, Vector3(-0.11 + col * 0.22, 0.012 + layer * 0.042, -0.12 + row * 0.08), notes[(row + col) % 3])
	for k in range(15):
		_stack(root, Vector3(-0.44 + (k % 3) * 0.17, 0.765 + (k / 3) * 0.042, 0.2 + (k % 2) * 0.03), notes[k % 3], (k % 3 - 1) * 0.12)
	for k in range(6):
		_stack(root, Vector3(0.4 + (k % 2) * 0.06, 0.765 + (k / 2) * 0.042, 0.12 - (k % 3) * 0.1), notes[(k + 1) % 3], 0.4 + k * 0.2)
	# The guard on the left handing over a parcel; the principal on the right reaching for it.
	var guard := Humanoid.new()
	guard.variant = Humanoid.GUARD
	guard.target_height = 1.7
	guard.position = Vector3(-0.82, 0, 0.1)
	guard.rotation.y = PI * 0.5
	root.add_child(guard)
	guard.bone_frame("Head", "GuardHead").add_child(preload("res://scripts/security_guard.gd").guard_cap())
	var parcel := _box(guard.bone_frame("Fist.R", "Parcel"), Vector3(0, -0.02, 0.06), Vector3(0.22, 0.07, 0.15), Color(0.62, 0.46, 0.28), 0.9)
	_box(parcel, Vector3.ZERO, Vector3(0.225, 0.072, 0.02), Color(0.85, 0.82, 0.7))
	guard.hand_target = Vector3(-0.08, 1.08, 0.18)
	var principal := Humanoid.new()
	principal.look = "Male_Adult_08"
	principal.target_height = 1.74
	principal.position = Vector3(0.82, 0, 0.05)
	principal.rotation.y = -PI * 0.5
	root.add_child(principal)
	principal.hand_target = Vector3(0.1, 1.06, 0.16)
	# A flash on the camera, and the room's own dim lamp.
	var flash := OmniLight3D.new()
	flash.light_energy = 2.4
	flash.omni_range = 9.0
	flash.light_color = Color(1.0, 0.97, 0.92)
	flash.shadow_enabled = true
	flash.position = Vector3(0.35, 1.7, 2.4)
	root.add_child(flash)
	var lamp := OmniLight3D.new()
	lamp.light_energy = 0.6
	lamp.omni_range = 6.0
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.position = Vector3(-1.2, 2.6, -0.8)
	root.add_child(lamp)
	var camera := Camera3D.new()
	camera.fov = 52
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0.35, 2.05, 2.55), Vector3(0, 0.95, 0), Vector3.UP)
	return camera

# Renders the scene; null where nothing can be drawn (headless).
static func render(host: Node) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.world_3d = World3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.33, 0.3)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	viewport.world_3d.environment = env
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	var root := Node3D.new()
	viewport.add_child(root)
	var camera := build_set(root)
	camera.current = true
	# Let the people settle into their poses and reach.
	for i in range(12):
		await host.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image

# A cheap flash print from a film camera, some years in a drawer.
static func print_image(image: Image, size := PRINT_SIZE) -> Image:
	var copy := image.duplicate() as Image
	copy.convert(Image.FORMAT_RGB8)
	copy.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13122010
	for y in range(size.y):
		for x in range(size.x):
			var c := copy.get_pixel(x, y)
			var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			c = c.lerp(Color(l, l, l), 0.25)
			c = Color(c.r * 0.9 + 0.08, c.g * 0.86 + 0.06, c.b * 0.74 + 0.05)
			var v := clampf(1.3 - Vector2(x / float(size.x) - 0.5, y / float(size.y) - 0.5).length() * 1.2, 0.6, 1.0)
			var grain := rng.randf_range(-0.03, 0.03)
			copy.set_pixel(x, y, Color(c.r * v + grain, c.g * v + grain, c.b * v + grain))
	return copy
