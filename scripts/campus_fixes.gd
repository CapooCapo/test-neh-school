extends RefCounted
# Corrections laid over the baked school, which is not rebuilt for them. Regenerate the navigation
# with tools/bake_night_navigation.gd.
const Spot := preload("res://scripts/hiding_spot.gd")
const NAVIGATION := "res://scenes/night_navigation.tres"
const FOUNTAIN := Vector3(0, 1.42, 32)
const FOUNTAIN_ROUNDING := 0.96
# Position, yaw, kind: the cots in the two sick bays.
const SPOTS := [
	[Vector3(23.0, 0.0, -10.5), 1.5708, 2],
	[Vector3(32.0, 0.0, -11.0), 0.0000, 2],
	[Vector3(36.0, 0.0, -4.0), -1.5708, 2],
	[Vector3(11.0, 0.0, -35.0), 1.5708, 2],
	[Vector3(11.5, 0.0, -25.0), 3.1416, 2],
	[Vector3(20.5, 0.0, -24.0), 3.1416, 2],
]

static func apply(world: Node3D) -> void:
	_round_fountain(world)
	_board_signs(world)
	preload("res://scripts/cement/sealed_door.gd").build(world)
	var container: Node3D = world.get_node("HidingSpots")
	for entry in SPOTS:
		var spot := Spot.new()
		spot.kind = entry[2]
		spot.position = entry[0]
		spot.rotation.y = entry[1]
		container.add_child(spot)
	if ResourceLoader.exists(NAVIGATION):
		world.get_node("Navigation").navigation_mesh = load(NAVIGATION)

# The baked signs were bare letters floating on the walls. Room names and directions get the
# blue enamel board with an aluminium frame most schools use; the slogan, the room titles
# lettered over the blackboards and the floating stair-opening signs go.
static func _board_signs(world: Node3D) -> void:
	var blackboard_title := RegEx.create_from_string("^[^0-9]+ / \\d+$")
	var stair_sign := RegEx.create_from_string("^TẦNG \\d ↑$")
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.07, 0.22, 0.48)
	board_mat.roughness = 0.4
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.74, 0.76, 0.77)
	frame_mat.metallic = 0.85
	frame_mat.roughness = 0.3
	for node in world.get_node("Architecture").get_children():
		if not node is Label3D:
			continue
		var sign: Label3D = node
		# "TẦNG n / 1–2–3" hung in mid-air across the central stair opening.
		if sign.text == "GIỮ GÌN VỆ SINH CHUNG" or sign.text.ends_with(" / 1–2–3") or blackboard_title.search(sign.text) != null:
			sign.queue_free()
			continue
		# First aid keeps its own red-cross sign; stall numbers are handled by the restroom.
		if sign.text.begins_with("＋") or sign.text.is_valid_int():
			continue
		# The stairwell signs were baked 0.35 m above the half landing; lift them to eye level there.
		if stair_sign.search(sign.text) != null:
			sign.position.y += 1.3
		var font: Font = sign.font if sign.font != null else ThemeDB.fallback_font
		var text_size := font.get_string_size(sign.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size) * sign.pixel_size
		var board := BoxMesh.new()
		board.size = Vector3(text_size.x + 0.14, text_size.y + 0.08, 0.02)
		var frame := BoxMesh.new()
		frame.size = board.size + Vector3(0.04, 0.04, -0.005)
		for part in [[board, board_mat, -0.015], [frame, frame_mat, -0.022]]:
			var mesh := MeshInstance3D.new()
			mesh.mesh = part[0]
			mesh.material_override = part[1]
			mesh.position.z = part[2]
			sign.add_child(mesh)
		sign.modulate = Color(0.95, 0.96, 0.94)
		# One-sided, so the back of the board stays blank instead of showing mirrored letters.
		sign.double_sided = false

# The fountain is round but its collider was a square: four invisible corners nothing could pass.
static func _round_fountain(world: Node3D) -> void:
	for body in world.get_node("Architecture").get_children():
		if not body is StaticBody3D:
			continue
		for shape in body.get_children():
			if shape is CollisionShape3D and shape.shape is BoxShape3D and shape.global_position.distance_to(FOUNTAIN) < 0.1:
				var size: Vector3 = shape.shape.size
				var round_shape := CylinderShape3D.new()
				round_shape.radius = size.x * 0.5 * FOUNTAIN_ROUNDING
				round_shape.height = size.y
				shape.shape = round_shape
				return
