extends Node3D
# Night 2's camera room: the south-east corner of A-106, about 8.4 x 8.9 m, walled off from the
# rest of the old classroom by two partitions built here (A-106 is Rect2(-38, 32, 13, 24); its
# corridor door is at (-25, 49)). The classroom's desks are taken out at runtime, like room 103 in
# school_progression.gd; the map and the other chapters keep A-106 as it was.
#
# Seated, the watcher faces the north partition and the screens; the door is at his right, outside
# his side vision, the rack at his left hand, the snack table behind him. The screens, the rack
# and the snack table are camera_system.gd's; only set dressing lives here.
#
# The baked navmesh does not know the partitions: nothing the guards are sent to lies behind them
# (camera_system.distract keeps its targets inside), and the walk from his chair to the door stays
# in the room.

const F1 := 0.05
const A106 := Rect2(-37.85, 32.15, 12.7, 23.7)
# The office: from the north partition to the south wall, from the west partition to the corridor.
const OFFICE := Rect2(-33.4, 47.1, 8.28, 8.78)
const NORTH_Z := 47.0
const WEST_X := -33.5
const DESK_TOP := 0.78
const DESK := Rect2(-31.85, 47.12, 3.85, 0.96)
const LIGHTS := [Vector3(-29.3, 3.18, 49.9), Vector3(-29.3, 3.18, 53.9)]

var world: Node3D
var mats := {}

func setup(school: Node3D) -> void:
	world = school
	name = "SecurityRoom"
	school.add_child(self)
	_clear_classroom()
	_build_partitions()
	_move_lights()
	_build_console()
	_build_corner()
	_build_kitchenette()
	_build_back()

static func in_a106(at: Vector3) -> bool:
	return A106.has_point(Vector2(at.x, at.z)) and at.y > -0.1 and at.y < 3.75

static func in_office(at: Vector3) -> bool:
	return OFFICE.has_point(Vector2(at.x, at.z)) and at.y > -0.1 and at.y < 3.75

# Behind a partition (in A-106 but not the office): the nearest point inside the office instead.
static func keep_out_of_back(at: Vector3) -> Vector3:
	if not in_a106(at) or in_office(at): return at
	return Vector3(clampf(at.x, OFFICE.position.x + 0.6, OFFICE.end.x - 0.6), at.y, clampf(at.z, OFFICE.position.y + 0.6, OFFICE.end.y - 0.6))

# --- Clearing the classroom ---

func _clear_classroom() -> void:
	if world.has_node("RuntimeGeometry"):
		for batch in world.get_node("RuntimeGeometry").get_children():
			var category: int = batch.get_meta("realm_category", -1)
			if category != 2 and category != 1: continue
			var poses: Array[Transform3D] = batch.multimesh.placements.duplicate()
			var changed := false
			for i in range(poses.size()):
				var at: Vector3 = batch.global_transform * poses[i].origin
				# Furniture, and the blackboard on the north wall (an 8 m wide box in the walls' batch).
				var board := category == 1 and absf(at.z - 32.2) < 0.08 and absf(at.y - 1.95) < 0.2 and poses[i].basis.x.length() > 3.0 and absf(at.x + 31.5) < 1.0
				if not (category == 2 and in_a106(at)) and not board: continue
				poses[i].basis = Basis.from_scale(Vector3.ZERO)
				changed = true
			if changed:
				var clean := preload("res://scripts/static_multimesh.gd").new()
				clean.transform_format = MultiMesh.TRANSFORM_3D
				clean.mesh = batch.multimesh.mesh
				clean.custom_aabb = batch.multimesh.custom_aabb
				clean.placements = poses
				batch.multimesh = clean
	else:
		for item in world.get_node("Furniture").get_children():
			if in_a106(item.global_position): item.hide()
	for shape in world.find_children("*", "CollisionShape3D", true, false):
		if shape.shape is BoxShape3D and in_a106(shape.global_position) and shape.shape.size.y < 2.4 and shape.shape.size.length() < 5:
			shape.disabled = true
	for cover in world.get_node("HidingSpots").get_children():
		if not in_a106(cover.global_position): continue
		cover.hide()
		for area in cover.find_children("*", "Area3D", true, false): area.collision_layer = 0
		for shape in cover.find_children("*", "CollisionShape3D", true, false): shape.disabled = true

# --- The partitions, in the school's own wall, wainscot and skirting ---

func _build_partitions() -> void:
	var paint := _borrow(Vector3(-31.5, 1.8, 56.0), _mat("wall", Color(0.55, 0.54, 0.46)))
	var trim := _borrow(Vector3(-31.5, 0.65, 56.0), _mat("wainscot", Color(0.12, 0.2, 0.18)))
	var dark := _borrow(Vector3(-31.5, 0.09, 56.0), _mat("skirting", Color(0.06, 0.06, 0.06)))
	for spec in [[Vector3(-31.5, 0, NORTH_Z), Vector3(13.0, 0, 0.2)], [Vector3(WEST_X, 0, 51.5), Vector3(0.2, 0, 8.8)]]:
		var at: Vector3 = spec[0]
		var size: Vector3 = spec[1]
		var wall := _box(Vector3(size.x, 3.6, size.z), Vector3(at.x, F1 + 1.8, at.z), paint, true)
		wall.name = "Partition"
		_box(Vector3(size.x + 0.015, 1.3, size.z + 0.015), Vector3(at.x, F1 + 0.65, at.z), trim)
		_box(Vector3(size.x + 0.035, 0.18, size.z + 0.035), Vector3(at.x, F1 + 0.09, at.z), dark)

# A material off the batch (or, in the editable scene, the node) at a known place in A-106.
func _borrow(at: Vector3, fallback: Material) -> Material:
	if world.has_node("RuntimeGeometry"):
		for batch in world.get_node("RuntimeGeometry").get_children():
			if batch.material_override == null: continue
			for pose: Transform3D in batch.multimesh.placements:
				if (batch.global_transform * pose.origin).distance_to(at) < 0.05:
					return batch.material_override
	for node in world.get_node("Architecture").get_children():
		if node is MeshInstance3D and node.global_position.distance_to(at) < 0.05 and node.material_override != null:
			return node.material_override
	return fallback

# A-106's two ceiling lights hung in the office instead (they stay in world.gd's light budget).
# Their old housings stay where they were, behind the partition.
func _move_lights() -> void:
	var lights: Array = []
	for light in world.get_node("Atmosphere").get_children():
		if light is OmniLight3D and in_a106(light.global_position):
			lights.append(light)
	for i in range(LIGHTS.size()):
		var at: Vector3 = LIGHTS[i]
		_box(Vector3(0.3, 0.1, 1.6), at + Vector3(0, 0.3, 0), _mat("housing", Color(0.08, 0.08, 0.08)))
		_box(Vector3(0.2, 0.035, 1.4), at + Vector3(0, 0.24, 0), _mat("tube", Color(0.6, 0.82, 0.78), 0.8))
		if i < lights.size():
			lights[i].global_position = at

# --- The office ---

# His desk under the screens; the phone, radios and log at its east end; the lamp.
func _build_console() -> void:
	_box(Vector3(4.2, 2.5, 0.04), Vector3(-30.6, F1 + 1.9, NORTH_Z + 0.12), _mat("panel", Color(0.11, 0.13, 0.15)))
	var clock := _model("res://assets/polyhaven_dream/wall_clock/wall_clock_1k.gltf", Vector3(-30.6, 2.62, NORTH_Z + 0.15), 0.34)
	clock.name = "WallClock"
	var top := _mat("desk_top", Color(0.2, 0.21, 0.23), 0.0, 0.15)
	var body := _mat("desk_body", Color(0.33, 0.35, 0.37), 0.0, 0.35)
	var edge := _mat("edge", Color(0.06, 0.06, 0.07))
	var c := DESK.get_center()
	_box(Vector3(DESK.size.x, 0.05, DESK.size.y), Vector3(c.x, F1 + DESK_TOP - 0.025, c.y), top)
	_box(Vector3(DESK.size.x, 0.03, 0.03), Vector3(c.x, F1 + DESK_TOP - 0.035, DESK.end.y), edge)
	_box(Vector3(DESK.size.x, 0.7, 0.04), Vector3(c.x, F1 + 0.4, DESK.position.y + 0.08), body)
	for x in [DESK.position.x + 0.3, DESK.end.x - 0.3]:
		_box(Vector3(0.5, 0.72, DESK.size.y - 0.08), Vector3(x, F1 + 0.39, c.y), body)
		for i in range(3):
			_box(Vector3(0.42, 0.005, 0.02), Vector3(x, F1 + 0.2 + i * 0.22, DESK.end.y - 0.03), edge)
			_box(Vector3(0.12, 0.02, 0.02), Vector3(x, F1 + 0.22 + i * 0.22, DESK.end.y - 0.02), _mat("steel", Color(0.6, 0.62, 0.64), 0.0, 0.85))
	_solid(Vector3(DESK.size.x, DESK_TOP, DESK.size.y), Vector3(c.x, F1 + DESK_TOP * 0.5, c.y))
	_box(Vector3(1.6, 0.012, 1.3), Vector3(-30.6, F1 + 0.006, 48.95), _mat("mat", Color(0.07, 0.07, 0.07)))
	var y := F1 + DESK_TOP
	# The desk phone.
	var phone := Vector3(-28.6, y, 47.6)
	_box(Vector3(0.22, 0.06, 0.2), phone + Vector3(0, 0.03, 0), _mat("plastic", Color(0.12, 0.12, 0.13)))
	_box(Vector3(0.2, 0.04, 0.06), phone + Vector3(0, 0.08, -0.06), _mat("plastic", Color(0.12, 0.12, 0.13)))
	_box(Vector3(0.12, 0.004, 0.08), phone + Vector3(0, 0.062, 0.04), _mat("phone_screen", Color(0.4, 0.75, 0.55), 1.2))
	# The radios on their charger, one light red, one green.
	var dock := Vector3(-28.25, y, 47.35)
	_box(Vector3(0.3, 0.05, 0.12), dock + Vector3(0, 0.025, 0), _mat("plastic", Color(0.12, 0.12, 0.13)))
	for i in range(2):
		var at := dock + Vector3(-0.07 + i * 0.14, 0.05, 0)
		_box(Vector3(0.06, 0.16, 0.035), at + Vector3(0, 0.08, 0), _mat("radio", Color(0.08, 0.08, 0.08)))
		_cylinder(0.007, 0.1, at + Vector3(0.018, 0.21, 0), _mat("radio", Color(0.08, 0.08, 0.08)))
		_box(Vector3(0.01, 0.01, 0.01), at + Vector3(0, 0.02, 0.065), _mat("led_red" if i == 0 else "led_green", Color(1.0, 0.15, 0.1) if i == 0 else Color(0.2, 1.0, 0.3), 4.0))
	# The night log, open, a pen across it; a mug; a torch on its side.
	var book := Vector3(-29.45, y, 47.7)
	for side in [-1, 1]:
		var page := _box(Vector3(0.2, 0.012, 0.28), book + Vector3(side * 0.102, 0.008, 0), _mat("paper", Color(0.86, 0.84, 0.78)))
		page.rotation.z = side * 0.03
	_box(Vector3(0.42, 0.006, 0.3), book + Vector3(0, 0.003, 0), _mat("cover", Color(0.1, 0.18, 0.32)))
	for i in range(6):
		_box(Vector3(0.14, 0.001, 0.004), book + Vector3(-0.1, 0.0151, -0.1 + i * 0.04), _mat("ink", Color(0.18, 0.2, 0.3)))
	var pen := _cylinder(0.005, 0.14, book + Vector3(0.1, 0.02, 0.02), _mat("ink", Color(0.18, 0.2, 0.3)))
	pen.rotation = Vector3(0, 0.6, PI / 2)
	_cylinder(0.04, 0.1, Vector3(-31.45, y + 0.05, 47.75), _mat("mug", Color(0.85, 0.84, 0.8)))
	_box(Vector3(0.012, 0.05, 0.04), Vector3(-31.4, y + 0.05, 47.75), _mat("mug", Color(0.85, 0.84, 0.8)))
	_cylinder(0.036, 0.004, Vector3(-31.45, y + 0.096, 47.75), _mat("coffee", Color(0.16, 0.09, 0.05)))
	var torch := _cylinder(0.022, 0.22, Vector3(-29.05, y + 0.022, 47.95), _mat("torch", Color(0.14, 0.14, 0.15), 0.0, 0.6))
	torch.rotation = Vector3(0, 0.3, PI / 2)
	# The desk lamp, bent over the log: the only warm light in the room.
	var lamp := Vector3(-29.85, y, 47.3)
	var black := _mat("lamp", Color(0.06, 0.06, 0.06), 0.0, 0.4)
	_cylinder(0.07, 0.02, lamp + Vector3(0, 0.01, 0), black)
	var arm := _box(Vector3(0.02, 0.36, 0.02), lamp + Vector3(0.06, 0.18, 0.05), black)
	arm.rotation.z = -0.35
	var shade := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.08
	cone.height = 0.1
	shade.mesh = cone
	shade.material_override = black
	shade.position = lamp + Vector3(0.15, 0.36, 0.1)
	shade.rotation.z = -0.5
	add_child(shade)
	_cylinder(0.05, 0.005, lamp + Vector3(0.17, 0.31, 0.1), _mat("bulb", Color(1.0, 0.85, 0.6), 3.0))
	var light := OmniLight3D.new()
	light.name = "DeskLamp"
	light.light_color = Color(1.0, 0.78, 0.5)
	light.light_energy = 0.9
	light.omni_range = 2.6
	light.position = lamp + Vector3(0.2, 0.22, 0.12)
	add_child(light)
	var bin := _model("res://assets/kenney_furniture/trashcan.glb", Vector3(-28.9, F1, 48.6), 0.5)
	bin.name = "Bin"
	for i in range(3):
		_box(Vector3(0.07, 0.07, 0.07), Vector3(-28.92 + i * 0.05, F1 + 0.47, 48.58 + (i % 2) * 0.05), _mat("paper", Color(0.86, 0.84, 0.78)))
	# Beside the server, in the corner: the switch cabinet with the router on it, the UPS.
	var steel := _mat("cabinet_grey", Color(0.16, 0.17, 0.18), 0.0, 0.45)
	_box(Vector3(0.5, 1.1, 0.6), Vector3(-33.05, F1 + 0.55, 47.45), steel, true)
	_box(Vector3(0.42, 0.02, 0.01), Vector3(-33.05, F1 + 0.95, 47.76), _mat("vent", Color(0.3, 0.31, 0.32)))
	for i in range(7):
		_box(Vector3(0.012, 0.012, 0.01), Vector3(-33.2 + i * 0.05, F1 + 0.85, 47.76), _mat("led_green", Color(0.2, 1.0, 0.3), 4.0))
	_box(Vector3(0.3, 0.05, 0.2), Vector3(-33.05, F1 + 1.125, 47.4), _mat("plastic", Color(0.12, 0.12, 0.13)))
	for i in range(4):
		_box(Vector3(0.01, 0.01, 0.01), Vector3(-33.14 + i * 0.06, F1 + 1.13, 47.505), _mat("led_amber", Color(1.0, 0.65, 0.15), 4.0))
	_box(Vector3(0.48, 0.42, 0.22), Vector3(-33.05, F1 + 0.21, 48.0), steel, true)
	_box(Vector3(0.12, 0.03, 0.005), Vector3(-33.05, F1 + 0.34, 48.112), _mat("ups_screen", Color(0.3, 0.7, 1.0), 2.0))
	# Cables: down the wall from the tray, along the floor into the desk.
	var cable := _mat("cable", Color(0.04, 0.04, 0.045))
	_box(Vector3(0.1, 1.5, 0.1), Vector3(-32.3, F1 + 2.65, NORTH_Z + 0.2), cable)
	_box(Vector3(4.6, 0.06, 0.26), Vector3(-30.3, F1 + 3.42, NORTH_Z + 0.24), _mat("tray", Color(0.42, 0.44, 0.46), 0.0, 0.7))
	_box(Vector3(4.6, 0.07, 0.12), Vector3(-30.3, F1 + 3.37, NORTH_Z + 0.24), cable)
	_box(Vector3(0.6, 0.025, 0.1), Vector3(-31.7, F1 + 0.012, 47.95), cable)
	# The key box and the extinguisher by the door, on the north partition.
	var keys := Vector3(-26.0, 1.55, NORTH_Z + 0.14)
	_box(Vector3(0.5, 0.6, 0.08), keys, _mat("key_box", Color(0.55, 0.57, 0.58), 0.0, 0.6))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.8, 0.85, 0.25)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	_box(Vector3(0.44, 0.54, 0.005), keys + Vector3(0, 0, 0.045), glass)
	for row in range(3):
		for col in range(4):
			var at := keys + Vector3(-0.15 + col * 0.1, 0.15 - row * 0.15, 0.03)
			_box(Vector3(0.02, 0.06, 0.01), at, _mat("brass", Color(0.75, 0.6, 0.3), 0.0, 0.8))
			_box(Vector3(0.04, 0.03, 0.008), at + Vector3(0, -0.05, 0), _mat("tag_%d" % ((row + col) % 3), [Color(0.8, 0.2, 0.15), Color(0.2, 0.5, 0.8), Color(0.9, 0.8, 0.3)][(row + col) % 3]))
	var ext := Vector3(-26.8, F1, NORTH_Z + 0.25)
	_cylinder(0.08, 0.5, ext + Vector3(0, 0.25, 0), _mat("extinguisher", Color(0.75, 0.08, 0.06), 0.0, 0.3))
	_cylinder(0.03, 0.06, ext + Vector3(0, 0.53, 0), _mat("plastic", Color(0.12, 0.12, 0.13)))
	# Outside, beside the door.
	_box(Vector3(0.03, 0.32, 0.8), Vector3(-24.86, 1.6, 47.4), _mat("plaque", Color(0.62, 0.1, 0.08)))
	_text("KHÔNG PHẬN SỰ\nMIỄN VÀO", Vector3(-24.84, 1.6, 47.4), PI / 2, 22, Color(0.96, 0.92, 0.85))

# The west partition: the camp cot he naps on, the duty board above it.
func _build_corner() -> void:
	var cot := Vector3(-32.95, F1, 50.55)
	var frame := _mat("steel", Color(0.6, 0.62, 0.64), 0.0, 0.85)
	for side in [-1, 1]:
		_box(Vector3(0.03, 0.03, 1.9), cot + Vector3(side * 0.36, 0.4, 0), frame)
		for z in [-0.85, 0.85]:
			var leg := _box(Vector3(0.025, 0.42, 0.025), cot + Vector3(side * 0.33, 0.2, z), frame)
			leg.rotation.x = side * 0.25
	_box(Vector3(0.72, 0.02, 1.86), cot + Vector3(0, 0.39, 0), _mat("canvas", Color(0.24, 0.3, 0.2)))
	_box(Vector3(0.5, 0.1, 0.32), cot + Vector3(0, 0.45, -0.72), _mat("pillow", Color(0.78, 0.78, 0.74)))
	var blanket := _box(Vector3(0.7, 0.05, 0.9), cot + Vector3(0, 0.42, 0.35), _mat("blanket", Color(0.24, 0.3, 0.42)))
	blanket.rotation.y = 0.05
	_solid(Vector3(0.75, 0.45, 1.9), cot + Vector3(0, 0.22, 0))
	var board := Vector3(WEST_X + 0.12, 1.65, 50.55)
	_box(Vector3(0.03, 0.9, 1.5), board, _mat("cork", Color(0.55, 0.4, 0.25)))
	_box(Vector3(0.025, 0.94, 1.54), board + Vector3(-0.006, 0, 0), _mat("edge", Color(0.06, 0.06, 0.07)))
	_text("LỊCH TRỰC", board + Vector3(0.03, 0.34, 0), PI / 2, 22, Color(0.95, 0.93, 0.85))
	for i in range(5):
		var paper := _box(Vector3(0.005, 0.28, 0.21), board + Vector3(0.02, -0.08 - (i % 2) * 0.12, -0.52 + i * 0.26), _mat("paper", Color(0.86, 0.84, 0.78)))
		paper.rotation.x = (i - 2) * 0.04
		_box(Vector3(0.01, 0.02, 0.02), board + Vector3(0.026, 0.05 - (i % 2) * 0.12, -0.52 + i * 0.26), _mat("pin", Color(0.8, 0.15, 0.1)))

# The corridor wall south of the door: a counter with the microwave and kettle, the fridge with a
# small TV on it, the water cooler in the corner.
func _build_kitchenette() -> void:
	var x := -25.45
	_box(Vector3(0.6, 0.86, 1.6), Vector3(x - 0.05, F1 + 0.43, 52.9), _mat("cabinet", Color(0.28, 0.21, 0.15)), true)
	_box(Vector3(0.64, 0.04, 1.64), Vector3(x - 0.05, F1 + 0.88, 52.9), _mat("counter", Color(0.62, 0.6, 0.55)))
	var top := F1 + 0.9
	var micro := _model("res://assets/polyhaven_town/models/vintage_microwave/vintage_microwave.gltf", Vector3(x - 0.05, top, 52.4), 0.3, -PI / 2)
	micro.name = "Microwave"
	_cylinder(0.075, 0.2, Vector3(x - 0.1, top + 0.1, 53.05), _mat("kettle", Color(0.75, 0.77, 0.78), 0.0, 0.85))
	_box(Vector3(0.04, 0.12, 0.03), Vector3(x - 0.18, top + 0.12, 53.05), _mat("plastic", Color(0.12, 0.12, 0.13)))
	for i in range(3):
		_cylinder(0.055, 0.1, Vector3(x - 0.08, top + 0.05 + i * 0.1, 53.4), _mat("noodle", Color(0.92, 0.9, 0.84)))
		_cylinder(0.057, 0.025, Vector3(x - 0.08, top + 0.07 + i * 0.1, 53.4), _mat("noodle_band", Color(0.75, 0.16, 0.12)))
	# A small fridge: white, freezer door above, handles on the side away from the wall.
	var fridge := Vector3(x - 0.05, F1, 54.25)
	var white := _mat("fridge", Color(0.84, 0.85, 0.83), 0.0, 0.1)
	_box(Vector3(0.56, 0.9, 0.56), fridge + Vector3(0, 0.45, 0), white, true).name = "MiniFridge"
	_box(Vector3(0.012, 0.006, 0.5), fridge + Vector3(-0.285, 0.64, 0), _mat("edge", Color(0.06, 0.06, 0.07)))
	for y in [0.76, 0.4]:
		_box(Vector3(0.03, 0.16, 0.025), fridge + Vector3(-0.295, y, 0.2), _mat("steel", Color(0.6, 0.62, 0.64), 0.0, 0.85))
	# A small TV on the fridge, turned to his table, switched off.
	var tv := Vector3(x - 0.08, F1 + 0.9, 54.25)
	var shell := _mat("plastic", Color(0.12, 0.12, 0.13))
	_box(Vector3(0.06, 0.03, 0.18), tv + Vector3(0.02, 0.015, 0), shell)
	_box(Vector3(0.04, 0.06, 0.04), tv + Vector3(0.02, 0.06, 0), shell)
	_box(Vector3(0.05, 0.3, 0.48), tv + Vector3(0, 0.24, 0), shell).name = "TV"
	_box(Vector3(0.005, 0.26, 0.44), tv + Vector3(-0.026, 0.24, 0), _mat("tv_glass", Color(0.03, 0.035, 0.04), 0.0, 0.3))
	var cooler := Vector3(x, F1, 55.4)
	_box(Vector3(0.34, 1.0, 0.34), cooler + Vector3(0, 0.5, 0), _mat("cooler", Color(0.86, 0.87, 0.86)), true)
	_box(Vector3(0.06, 0.03, 0.06), cooler + Vector3(-0.17, 0.82, -0.06), _mat("tap_hot", Color(0.75, 0.15, 0.12)))
	_box(Vector3(0.06, 0.03, 0.06), cooler + Vector3(-0.17, 0.82, 0.06), _mat("tap_cold", Color(0.15, 0.35, 0.75)))
	var jug := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.08
	tube.bottom_radius = 0.14
	tube.height = 0.42
	jug.mesh = tube
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.45, 0.7, 0.95, 0.55)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.1
	jug.material_override = water
	jug.position = cooler + Vector3(0, 1.21, 0)
	add_child(jug)

func _build_back() -> void:
	# The steel lockers along this wall are camera_system.gd's (hiding spots); his jacket and cap
	# on a stand in the corner, a crate of empties, the fan.
	var rack := _model("res://assets/kenney_furniture/coatRackStanding.glb", Vector3(-33.0, F1, 55.45), 1.8)
	rack.name = "CoatRack"
	var navy := _mat("uniform", Color(0.1, 0.12, 0.2))
	_box(Vector3(0.42, 0.62, 0.16), Vector3(-33.0, F1 + 1.32, 55.33), navy)
	_box(Vector3(0.42, 0.05, 0.165), Vector3(-33.0, F1 + 1.2, 55.33), _mat("reflect", Color(0.9, 0.85, 0.3), 0.6))
	_cylinder(0.12, 0.08, Vector3(-33.0, F1 + 1.84, 55.45), navy)
	_box(Vector3(0.2, 0.015, 0.12), Vector3(-33.0, F1 + 1.81, 55.32), _mat("plastic", Color(0.12, 0.12, 0.13)))
	_model("res://assets/polyhaven_town/models/plastic_crate_01/plastic_crate_01.gltf", Vector3(-32.1, F1, 55.45), 0.3, 0.1)
	for i in range(5):
		_cylinder(0.033, 0.12, Vector3(-32.22 + (i % 3) * 0.1, F1 + 0.26, 55.39 + (i / 3) * 0.12), _mat("beer", Color(0.12, 0.38, 0.2), 0.0, 0.7))
	var fan := Vector3(-30.7, F1, 55.5)
	var white := _mat("fan", Color(0.82, 0.83, 0.82))
	_cylinder(0.16, 0.04, fan + Vector3(0, 0.02, 0), white)
	_cylinder(0.02, 1.0, fan + Vector3(0, 0.52, 0), white)
	var cage := _cylinder(0.2, 0.08, fan + Vector3(0, 1.08, -0.05), _mat("fan_cage", Color(0.7, 0.72, 0.72), 0.0, 0.6))
	cage.rotation.x = PI / 2
	_box(Vector3(0.12, 0.12, 0.12), fan + Vector3(0, 1.08, 0.04), white)

# --- Helpers ---

func _mat(key: String, color: Color, emission := 0.0, metal := 0.0) -> StandardMaterial3D:
	if mats.has(key): return mats[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.45 if metal > 0.0 else 0.85
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	mats[key] = mat
	return mat

func _box(size: Vector3, at: Vector3, mat: Material, solid := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	add_child(mesh)
	if solid: _solid(size, at)
	return mesh

func _cylinder(radius: float, height: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = height
	tube.radial_segments = 16
	mesh.mesh = tube
	mesh.material_override = mat
	mesh.position = at
	add_child(mesh)
	return mesh

func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	shape.shape = bounds
	body.position = at
	body.add_child(shape)
	add_child(body)

func _text(text: String, at: Vector3, yaw: float, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0022
	label.modulate = color
	label.outline_size = 0
	label.position = at
	label.rotation.y = yaw
	add_child(label)
	return label

# A model scaled to a height, standing on `at` and centred on it.
func _model(path: String, at: Vector3, height: float, yaw := 0.0) -> Node3D:
	var model: Node3D = load(path).instantiate()
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	holder.add_child(model)
	var bounds := AABB()
	var started := false
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var node: Node = mesh
		while node != model:
			xf = (node as Node3D).transform * xf
			node = node.get_parent()
		var part: AABB = xf * mesh.get_aabb()
		bounds = bounds.merge(part) if started else part
		started = true
	if started and bounds.size.y > 0.0:
		var k := height / bounds.size.y
		model.scale = Vector3.ONE * k
		model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * k
	add_child(holder)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if height < 0.4 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return holder
