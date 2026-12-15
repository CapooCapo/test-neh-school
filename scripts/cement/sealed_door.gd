extends RefCounted
# The doorway off the west link's stub (tools/build_map.gd SEALED_DOOR) is cemented shut and a
# cabinet stands in front of it, in every chapter. Only the cement chapter moves the cabinet and
# breaks the cement. Bake navigation after changing anything here.
const DOOR := Vector3(-34.0, 0.0, -42.0)
const OPENING := Vector2(1.3, 2.7)
const CEMENT_DEPTH := 0.24
const CABINET_AT := Vector3(-34.0, 0.0, -41.62)
const CABINET_SIZE := Vector3(1.45, 2.7, 0.5)

static func build(world: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "SealedDoor"
	world.add_child(root)
	var cement := _solid(root, "Cement", DOOR + Vector3(0, OPENING.y * 0.5, 0), Vector3(OPENING.x, OPENING.y, CEMENT_DEPTH), _cement_material())
	cement.set_meta("sealed_cement", true)
	var cabinet := Node3D.new()
	cabinet.name = "Cabinet"
	cabinet.position = CABINET_AT
	root.add_child(cabinet)
	# This model's doors face -z: turn it so they look down the corridor and its back hides
	# the cement. Tall enough to cover the whole opening.
	var pivot := Node3D.new()
	pivot.rotation.y = PI
	cabinet.add_child(pivot)
	var model: Node3D = preload("res://assets/kenney_furniture/bookcaseClosedWide.glb").instantiate()
	pivot.add_child(model)
	_fit(model, CABINET_SIZE)
	_solid(cabinet, "Body", Vector3(0, CABINET_SIZE.y * 0.5, 0), CABINET_SIZE, null)
	return root

static func _cement_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.36, 0.34)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	texture.color_ramp = Gradient.new()
	texture.color_ramp.set_color(0, Color(0.62, 0.62, 0.6))
	texture.color_ramp.set_color(1, Color(1.0, 1.0, 0.97))
	mat.albedo_texture = texture
	mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
	mat.uv1_triplanar = true
	mat.roughness = 1.0
	return mat

# A box with a collider; without a material only the collider is made.
static func _solid(parent: Node3D, label: String, at: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if mat != null:
		var mesh := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = size
		mesh.mesh = box_mesh
		mesh.material_override = mat
		body.add_child(mesh)
	return body

# Scale a GLB so its bounds fill the given box, standing on y = 0 and centred on x/z.
static func _fit(model: Node3D, size: Vector3) -> void:
	var bounds := AABB()
	var started := false
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var part: AABB = (model.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb() if model.is_inside_tree() else _local(model, mesh) * mesh.get_aabb()
		bounds = bounds.merge(part) if started else part
		started = true
	if not started:
		return
	var scale := Vector3(size.x / bounds.size.x, size.y / bounds.size.y, size.z / bounds.size.z)
	model.scale = scale
	model.position = -Vector3(bounds.get_center().x * scale.x, bounds.position.y * scale.y, bounds.get_center().z * scale.z)

static func _local(model: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != model:
		if current is Node3D:
			t = (current as Node3D).transform * t
		current = current.get_parent()
	return t
