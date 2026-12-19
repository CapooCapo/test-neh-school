extends Node3D
# The classrooms finished by day (Ngày 2): what a Vietnamese classroom has round the generated
# desks and board (tools/build_map.gd), added at run time so the map and its navigation stay as
# baked. For every classroom, lecture and computer room with a teacher's desk:
#  - over the board a red banner with the school's motto, a wall clock and the class rules beside it;
#  - on the back wall (the door's) the class notice board with papers pinned on it;
#  - four ceiling fans.
# The board's wall is found from the teacher's desk (school_life.gd desks), as the teacher is.
const KINDS := ["classroom", "lecture", "computer"]
const MOTTO := "TIÊN HỌC LỄ · HẬU HỌC VĂN"
const WALL_IN := 0.13
const CEILING := 3.5
const PAPERS := [Color(0.96, 0.95, 0.9), Color(0.95, 0.9, 0.7), Color(0.85, 0.92, 0.95), Color(0.95, 0.82, 0.85)]
var materials := {}
var rooms_done: Array[int] = []

func setup(school: Node3D, life: Node) -> void:
	name = "ClassroomDecor"
	school.add_child(self)
	for room in life.rooms():
		if not room.kind in KINDS:
			continue
		var desks: Array = life.desks.get(room.number, [])
		if desks.is_empty():
			continue
		var center: Vector3 = room.center
		var size: Vector2 = room.size
		# +1: the board is on the room's +Z wall; -1: on its -Z wall.
		var board_side := signf(desks[0][0].z - center.z)
		if board_side == 0.0:
			board_side = -1.0
		_decorate(center, size, board_side, school.find_child("ClassroomDoor%d" % room.number, true, false))
		rooms_done.append(room.number)

func _mat(key: String, colour: Color, emission := 0.0) -> StandardMaterial3D:
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = 0.8
		if emission > 0.0:
			m.emission_enabled = true
			m.emission = colour
			m.emission_energy_multiplier = emission
		materials[key] = m
	return materials[key]

func _box(size: Vector3, at: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	mesh.global_position = at
	mesh.rotation.y = yaw
	return mesh

# A disc facing along `normal` (the wall's inward direction).
func _disc(radius: float, depth: float, at: Vector3, normal: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = depth
	shape.radial_segments = 24
	mesh.mesh = shape
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	mesh.global_position = at
	mesh.rotation.x = PI * 0.5 * signf(normal.z)

func _text(words: String, at: Vector3, inward: float, size: int, colour: Color, pixel := 0.0024) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = colour
	label.outline_size = 0
	label.double_sided = false
	label.font = preload("res://scripts/day/school_ui.gd").sign_font(700)
	add_child(label)
	label.global_position = at
	# A label faces +Z; facing -Z it turns round.
	label.rotation.y = 0.0 if inward > 0.0 else PI

func _decorate(center: Vector3, size: Vector2, board_side: float, door: Node3D) -> void:
	var floor_y := center.y
	var half_depth := size.y * 0.5
	var inward := -board_side
	var normal := Vector3(0, 0, inward)
	var board_wall := center.z + board_side * (half_depth - WALL_IN)
	var back_wall := center.z - board_side * (half_depth - WALL_IN)
	var yaw := 0.0
	# The motto over the board.
	_box(Vector3(6.4, 0.42, 0.03), Vector3(center.x, floor_y + 3.05, board_wall + inward * 0.02), _mat("banner", Color(0.72, 0.1, 0.1)), yaw)
	_text(MOTTO, Vector3(center.x, floor_y + 3.05, board_wall + inward * 0.04), inward, 64, Color(1.0, 0.86, 0.3))
	# The clock right of the board, the rules left of it.
	var clock_at := Vector3(center.x + 5.3, floor_y + 2.75, board_wall + inward * 0.03)
	_disc(0.25, 0.05, clock_at, normal, _mat("clock_rim", Color(0.12, 0.12, 0.14)))
	_disc(0.22, 0.05, clock_at + normal * 0.01, normal, _mat("clock_face", Color(0.96, 0.96, 0.93), 0.05))
	_box(Vector3(0.025, 0.15, 0.01), clock_at + normal * 0.04 + Vector3(0, 0.06, 0), _mat("clock_hand", Color(0.1, 0.1, 0.1)))
	_box(Vector3(0.12, 0.02, 0.01), clock_at + normal * 0.04 + Vector3(0.05, 0, 0), _mat("clock_hand", Color(0.1, 0.1, 0.1)))
	# The class rules on the side wall by the board (the board's wall has windows beside it).
	var side_wall := center.x - (size.x * 0.5 - WALL_IN)
	var rules_at := Vector3(side_wall + 0.02, floor_y + 1.75, center.z + board_side * (half_depth - 2.2))
	var wall_out := Vector3(1, 0, 0)
	_box(Vector3(0.02, 1.35, 1.0), rules_at, _mat("rules", Color(0.93, 0.92, 0.85)))
	_box(Vector3(0.022, 0.22, 1.0), rules_at + Vector3(0, 0.56, 0), _mat("rules_head", Color(0.16, 0.36, 0.6)))
	var title := Label3D.new()
	title.text = "NỘI QUY LỚP HỌC"
	title.font_size = 28
	title.pixel_size = 0.0022
	title.outline_size = 0
	title.double_sided = false
	title.font = preload("res://scripts/day/school_ui.gd").sign_font(700)
	add_child(title)
	title.global_position = rules_at + Vector3(0, 0.56, 0) + wall_out * 0.02
	title.rotation.y = PI * 0.5
	for line in range(6):
		_box(Vector3(0.01, 0.025, 0.78), rules_at + Vector3(0, 0.3 - line * 0.16, 0) + wall_out * 0.015, _mat("rules_line", Color(0.35, 0.35, 0.38)))
	# The class notice board on the back wall, on the side away from the door.
	var door_x: float = door.global_position.x if door != null else center.x
	var notice_x := center.x - 3.6 if door_x >= center.x else center.x + 3.6
	var notice_at := Vector3(notice_x, floor_y + 1.65, back_wall - inward * 0.03)
	_box(Vector3(2.6, 1.2, 0.04), notice_at, _mat("cork_frame", Color(0.36, 0.24, 0.14)))
	_box(Vector3(2.45, 1.05, 0.045), notice_at - normal * 0.005, _mat("cork", Color(0.66, 0.48, 0.3)))
	for i in range(8):
		var across := -0.95 + (i % 4) * 0.63
		var up := 0.22 - (i / 4) * 0.46
		_box(Vector3(0.42, 0.34, 0.01), notice_at + Vector3(across + (0.04 if i % 2 else -0.03), up, 0) - normal * 0.03, _mat("paper%d" % (i % PAPERS.size()), PAPERS[i % PAPERS.size()]))
	_text("BẢNG TIN LỚP", notice_at + Vector3(0, 0.75, 0) - normal * 0.03, -inward, 40, Color(0.16, 0.36, 0.6))
	# Four ceiling fans, between the lamps.
	for fan in range(4):
		var side := -1.0 if fan % 2 == 0 else 1.0
		var hub := Vector3(center.x + side * 3.4, floor_y + CEILING - 0.35, center.z + (-1.0 if fan < 2 else 1.0) * size.y * 0.22)
		_box(Vector3(0.04, 0.35, 0.04), hub + Vector3(0, 0.18, 0), _mat("fan_rod", Color(0.3, 0.32, 0.35)))
		_box(Vector3(0.24, 0.1, 0.24), hub, _mat("fan_hub", Color(0.3, 0.33, 0.37)))
		for blade in range(3):
			var angle: float = TAU * blade / 3.0 + side
			var out := Vector3(cos(angle), 0, sin(angle)) * 0.45
			_box(Vector3(0.75, 0.015, 0.13), hub + out + Vector3(0, -0.02, 0), _mat("fan_blade", Color(0.42, 0.5, 0.56)), -angle)
