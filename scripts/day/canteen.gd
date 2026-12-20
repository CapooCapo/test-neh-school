extends "res://scripts/day/day_props.gd"
# The canteen in A-108 (east wing, floor 1), built at run time over the store room: a serving
# counter with the cook behind it, trays under a sneeze guard, the menu on the wall, long tables
# with benches and students eating. E at the counter buys lunch (data/school_day.json "menu");
# a classmate at a table asks for help with homework.
const Crowd := preload("res://scripts/day/day_crowd.gd")
const ROOM := Rect2(25.15, 32.15, 12.7, 23.7)
const DOOR := Vector3(25.0, 0.0, 49.0)
const COUNTER_Z := 34.3
const COUNTER := Vector3(31.5, 0.0, COUNTER_Z)
const TABLE_X := [29.2, 34.6]
const TABLE_Z := [39.5, 44.5, 50.5]
const TABLE_TOP := 0.76
const BENCH_GAP := 0.62
const TRAY := "res://assets/day/food_tray.glb"
# A table and side where the homework classmate sits.
const HELPER_TABLE := Vector3(29.2, 0.0, 44.5)
var counter_spot: Node3D
var helper_spot: Node3D
var cook: Node3D
var eaters: Array[Node3D] = []
var helper: Node3D

func setup(school: Node3D, crowd: Node3D) -> void:
	world = school
	name = "Canteen"
	clear_room(world, ROOM, -0.5, 3.5)
	_build_counter()
	_build_tables()
	_build_signs()
	lamp(Vector3(31.5, 3.1, 38.0), 1.4, 10.0)
	lamp(Vector3(31.5, 3.1, 49.0), 1.4, 10.0)
	_seat_people(crowd)

func _build_counter() -> void:
	var steel := mat("steel", Color(0.72, 0.74, 0.76), 0.0, 0.8)
	var tile := mat("counter_tile", Color(0.86, 0.84, 0.78))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.9, 0.95, 0.25)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	# The counter runs across the room; the kitchen is behind it, against the north wall.
	box(Vector3(9.0, 0.95, 0.75), Vector3(31.5, 0.475, COUNTER_Z), tile, true)
	box(Vector3(9.1, 0.05, 0.85), Vector3(31.5, 0.975, COUNTER_Z), steel)
	box(Vector3(9.0, 0.03, 0.32), Vector3(31.5, 1.02, COUNTER_Z + 0.45), steel)
	# Sneeze guard over the food trays.
	for x in [27.5, 31.5, 35.5]:
		box(Vector3(0.04, 0.45, 0.04), Vector3(x, 1.22, COUNTER_Z - 0.1), steel)
	box(Vector3(8.2, 0.02, 0.5), Vector3(31.5, 1.45, COUNTER_Z - 0.05), glass)
	for i in range(5):
		var at := Vector3(28.0 + i * 1.75, 1.0, COUNTER_Z - 0.1)
		model(TRAY, at, 0.05, 0.0)
	# Kitchen: a gas stove with pots, a rice cooker, a sink.
	box(Vector3(9.0, 0.9, 0.7), Vector3(31.5, 0.45, 32.6), steel, true)
	model("res://assets/kitchen/gas_stove.glb", Vector3(29.0, 0.9, 32.6), 0.12)
	model("res://assets/kitchen/pot.glb", Vector3(28.7, 1.02, 32.6), 0.28)
	model("res://assets/kitchen/pot.glb", Vector3(29.4, 1.02, 32.6), 0.22)
	cylinder(0.22, 0.32, Vector3(33.0, 1.06, 32.6), mat("cooker", Color(0.9, 0.88, 0.84)), 0.2)
	box(Vector3(0.8, 0.12, 0.5), Vector3(35.0, 0.92, 32.6), steel)
	for i in range(6):
		model("res://assets/kitchen/bowl.glb", Vector3(36.0 + (i % 3) * 0.22, 0.9 + (i / 3) * 0.08, 32.5), 0.07)
	counter_spot = spot(COUNTER + Vector3(0, 1.1, 0.75), "E · Mua cơm trưa", Callable(), Vector3(2.2, 1.0, 0.6))

func _build_tables() -> void:
	var wood := mat("canteen_wood", Color(0.78, 0.6, 0.38))
	var metal := mat("canteen_leg", Color(0.25, 0.27, 0.3), 0.0, 0.6)
	var seat := mat("canteen_bench", Color(0.22, 0.42, 0.62))
	for x in TABLE_X:
		for z in TABLE_Z:
			box(Vector3(3.0, 0.05, 0.8), Vector3(x, TABLE_TOP, z), wood)
			block(Vector3(3.0, TABLE_TOP, 0.8), Vector3(x, TABLE_TOP * 0.5, z))
			for dx in [-1.35, 1.35]:
				box(Vector3(0.06, TABLE_TOP, 0.6), Vector3(x + dx, TABLE_TOP * 0.5, z), metal)
			for side in [-1.0, 1.0]:
				box(Vector3(3.0, 0.05, 0.3), Vector3(x, 0.45, z + side * BENCH_GAP), seat)
				box(Vector3(2.8, 0.42, 0.05), Vector3(x, 0.21, z + side * BENCH_GAP), metal)
				block(Vector3(3.0, 0.45, 0.3), Vector3(x, 0.225, z + side * BENCH_GAP))

func _build_signs() -> void:
	var board := mat("menu_board", Color(0.1, 0.16, 0.13))
	box(Vector3(4.2, 1.3, 0.05), Vector3(31.5, 2.35, 32.2), board)
	text("CĂN-TIN · THỰC ĐƠN", Vector3(31.5, 2.82, 32.24), 0.0, 64, Color(1.0, 0.86, 0.5))
	var lines := []
	for item in load_menu():
		lines.append("%s ........ %d$" % [item.name, item.price])
	text("\n".join(lines), Vector3(31.5, 2.2, 32.24), 0.0, 48, Color(0.95, 0.95, 0.9))
	# Over the door, on the corridor side.
	text("CĂN-TIN", Vector3(24.86, 2.55, DOOR.z), -PI / 2, 72, Color(1.0, 0.86, 0.5))

static func load_menu() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_day.json"))
	return parsed.menu if parsed is Dictionary else []

# Students eating, one of them waiting for help with homework.
func _seat_people(crowd: Node3D) -> void:
	cook = crowd.spawn("Female_Adult_02", Vector3(31.5, 0.05, 33.3), 0.0)
	var picks := [[0, 0, -1.0], [0, 2, 1.0], [1, 0, 1.0], [1, 1, -1.0], [1, 2, -1.0], [0, 2, -1.0]]
	for p in picks:
		var x: float = TABLE_X[p[0]] + crowd.rng.randf_range(-1.0, 1.0)
		var z: float = TABLE_Z[p[1]] + p[2] * BENCH_GAP
		var body: Node3D = crowd.spawn(Crowd.STUDENT_LOOKS[crowd.rng.randi() % Crowd.STUDENT_LOOKS.size()], Vector3(x, 0.05, z))
		crowd.seat(body, Vector3(x, 0.05, z), 0.0 if p[2] < 0.0 else PI)
		model(TRAY, Vector3(x, TABLE_TOP + 0.025, TABLE_Z[p[1]] + p[2] * 0.22), 0.05, 0.0 if p[2] < 0.0 else PI)
		eaters.append(body)
	var at := HELPER_TABLE + Vector3(0.6, 0.05, BENCH_GAP)
	helper = crowd.spawn("Female_Child_01", at)
	crowd.seat(helper, at, PI)
	box(Vector3(0.21, 0.01, 0.29), Vector3(at.x, TABLE_TOP + 0.03, HELPER_TABLE.z + 0.2), mat("notebook", Color(0.95, 0.95, 0.92)))
	helper_spot = spot(at + Vector3(0, 0.9, 0), "E · Bạn cùng lớp đang loay hoay với bài tập", Callable(), Vector3(0.7, 1.2, 0.7))

func in_room(at: Vector3) -> bool:
	return ROOM.has_point(Vector2(at.x, at.z)) and absf(at.y) < 2.0
