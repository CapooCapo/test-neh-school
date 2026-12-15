extends RefCounted
# The photos in the principal's recycle bin: plain ID-style portraits, one person standing
# against a bare wall, the face covered by a solid black box. Rendered once from the Rocketbox
# people in a world of their own (a SubViewport with its own World3D, as deal_photo.gd does),
# then kept for the rest of the run. Headless cannot render: grey placeholders instead.
const Humanoid := preload("res://scripts/humanoid_model.gd")
const SIZE := Vector2i(480, 600)
const DEFAULT_LOOKS := ["Female_Adult_05", "Male_Adult_01", "Female_Adult_11", "Male_Adult_06", "Female_Adult_02", "Male_Adult_14"]
# Pale office walls, one per photo, so the set does not look shot in one sitting.
const WALLS := [Color(0.78, 0.8, 0.8), Color(0.74, 0.78, 0.84), Color(0.8, 0.78, 0.72), Color(0.72, 0.77, 0.74), Color(0.82, 0.81, 0.79), Color(0.7, 0.73, 0.78)]
# Half the head's size round the face, in metres, in the model's frame.
const FACE_HALF := Vector3(0.12, 0.15, 0.13)

static var cache: Array[Image] = []
static var busy := false

static func ready_count() -> int:
	return cache.size()

# One image per look, in order. Rendered on the first call; later calls get the cache.
static func render(host: Node, looks: Array = DEFAULT_LOOKS) -> Array:
	while busy:
		await host.get_tree().process_frame
	if cache.size() >= looks.size():
		return cache.slice(0, looks.size())
	busy = true
	if DisplayServer.get_name() == "headless":
		for i in range(cache.size(), looks.size()):
			cache.append(placeholder())
		busy = false
		return cache.slice(0, looks.size())
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.world_3d = World3D.new()
	viewport.msaa_3d = Viewport.MSAA_2X
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.1, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.42, 0.42)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	viewport.world_3d.environment = env
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	for i in range(cache.size(), looks.size()):
		var root := Node3D.new()
		viewport.add_child(root)
		var shot := _build_set(root, String(looks[i]), i)
		var person: Node3D = shot[0]
		var camera: Camera3D = shot[1]
		camera.current = true
		# Let the idle pose settle before the shutter.
		for f in range(10):
			await host.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		_cover_face(image, camera, person)
		# A cheap office camera: a little flat and washed out.
		image.adjust_bcs(1.03, 0.94, 0.82)
		cache.append(image)
		root.queue_free()
		await host.get_tree().process_frame
	viewport.queue_free()
	busy = false
	return cache.slice(0, looks.size())

static func placeholder() -> Image:
	var image := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(Color(0.55, 0.56, 0.57))
	image.fill_rect(Rect2i(SIZE.x / 2 - 70, 110, 140, 150), Color.BLACK)
	return image

# Returns [person, camera].
static func _build_set(root: Node3D, look: String, index: int) -> Array:
	var wall_color: Color = WALLS[index % WALLS.size()]
	_box(root, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.45, 0.44, 0.42))
	_box(root, Vector3(0, 1.6, -0.55), Vector3(6, 3.2, 0.1), wall_color)
	var person := Humanoid.new()
	person.look = look
	person.target_height = (1.6 if look.begins_with("Female") else 1.72) + (index % 3) * 0.03
	person.rotation.y = [0.0, 0.08, -0.06, 0.04, -0.1, 0.05][index % 6]
	root.add_child(person)
	# A flash beside the lens, the shadow thrown on the wall behind; a dim room light above.
	var flash := OmniLight3D.new()
	flash.light_energy = 1.6
	flash.omni_range = 8.0
	flash.light_color = Color(1.0, 0.98, 0.95)
	flash.shadow_enabled = true
	flash.position = Vector3(0.35, 1.55, 2.3)
	root.add_child(flash)
	var room := OmniLight3D.new()
	room.light_energy = 0.5
	room.omni_range = 6.0
	room.light_color = Color(1.0, 0.92, 0.8)
	room.position = Vector3(-0.8, 2.8, 0.8)
	root.add_child(room)
	var camera := Camera3D.new()
	camera.fov = 38
	root.add_child(camera)
	# Head and shoulders with room above, down to the hips: an ID-style framing.
	var eye := 1.42 + (index % 2) * 0.04
	camera.look_at_from_position(Vector3(0, eye, 2.3), Vector3(0, 1.22, 0), Vector3.UP)
	return [person, camera]

static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)

# The head's box projected onto the photo and painted out.
static func _cover_face(image: Image, camera: Camera3D, person: Node3D) -> void:
	var skeleton: Skeleton3D = person.skeleton
	var bone := skeleton.find_bone(person.bone("Head"))
	if bone < 0:
		return
	var head := (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
	# The bone sits at the top of the neck; the face is above it and a little forward.
	var facing := person.global_basis
	var centre := head + facing * Vector3(0, 0.09, 0.03)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				var corner: Vector3 = centre + facing * Vector3(sx * FACE_HALF.x, sy * FACE_HALF.y, sz * FACE_HALF.z)
				var at := camera.unproject_position(corner)
				low = Vector2(minf(low.x, at.x), minf(low.y, at.y))
				high = Vector2(maxf(high.x, at.x), maxf(high.y, at.y))
	var rect := Rect2i(Vector2i(low.floor()), Vector2i((high - low).ceil()))
	rect = rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	image.fill_rect(rect, Color(0.02, 0.02, 0.02))
