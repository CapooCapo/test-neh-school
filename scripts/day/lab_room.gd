extends "res://scripts/day/day_props.gd"
# The physics lab, A-204 (north wing, floor 2), refitted for the school day: six black-topped lab
# benches with stools and kit (power supply, breadboard, multimeter, bulbs), the teacher's demo
# bench before the board, glass cabinets of glassware on the east wall, a sink counter and the
# periodic table on the west wall, the lab rules by the door. The bench nearest the door is the
# wiring task's (circuit_puzzle.gd); its two bulbs light when the task is done.
const FLOOR := 3.9
const ROOM := Rect2(22.15, -11.85, 14.7, 17.7)
const DOOR := Vector3(29.5, FLOOR, 6.0)
const BENCH_X := [25.9, 33.1]
const BENCH_Z := [-6.6, -3.1, 0.4]
const BENCH_SIZE := Vector3(2.7, 0.9, 0.95)
const STOOL_TOP := 0.62
const STOOL_BACK := 0.78
const DEMO := Vector3(29.5, FLOOR, -9.2)
const TEACHER_AT := Vector3(29.5, FLOOR, -10.2)
# The wiring task's bench: front right of the door.
const TASK := Vector3(33.1, FLOOR, 0.4)
var task_spot: Node3D
var bulbs: Array[MeshInstance3D] = []
# Every stool, [position (floor height), yaw facing the bench] for a class in session.
var stools: Array = []
var helpers: Array[Node3D] = []

func setup(school: Node3D, crowd: Node3D) -> void:
	world = school
	name = "LabRoom"
	clear_room(world, ROOM, FLOOR - 0.5, FLOOR + 3.5)
	for x in BENCH_X:
		for z in BENCH_Z:
			_bench(Vector3(x, FLOOR, z), Vector3(x, FLOOR, z).distance_to(TASK) < 0.1)
	_demo_bench()
	_cabinets()
	_sinks()
	_walls()
	lamp(Vector3(29.5, FLOOR + 3.1, -6.0), 1.2, 10.0)
	lamp(Vector3(29.5, FLOOR + 3.1, 1.0), 1.2, 10.0)
	_people(crowd)

func _bench(at: Vector3, task: bool) -> void:
	var top := mat("lab_top", Color(0.08, 0.09, 0.1))
	var body := mat("lab_body", Color(0.86, 0.87, 0.85))
	var steel := mat("lab_steel", Color(0.6, 0.62, 0.65), 0.0, 0.7)
	box(Vector3(BENCH_SIZE.x, 0.05, BENCH_SIZE.z), at + Vector3(0, BENCH_SIZE.y, 0), top)
	box(Vector3(BENCH_SIZE.x - 0.1, BENCH_SIZE.y - 0.05, BENCH_SIZE.z - 0.15), at + Vector3(0, (BENCH_SIZE.y - 0.05) * 0.5, -0.05), body)
	block(Vector3(BENCH_SIZE.x, BENCH_SIZE.y, BENCH_SIZE.z), at + Vector3(0, BENCH_SIZE.y * 0.5, 0))
	# Drawer fronts on the students' side.
	for i in range(3):
		box(Vector3(0.7, 0.28, 0.01), at + Vector3(-0.85 + i * 0.85, 0.62, BENCH_SIZE.z * 0.5 - 0.12), mat("lab_drawer", Color(0.72, 0.74, 0.72)))
	# Kit along the bench: supply, breadboard with leads, multimeter, two bulbs.
	var surface := at + Vector3(0, BENCH_SIZE.y + 0.025, 0)
	box(Vector3(0.32, 0.16, 0.24), surface + Vector3(0.95, 0.08, -0.2), mat("supply", Color(0.85, 0.72, 0.18)))
	box(Vector3(0.22, 0.02, 0.01), surface + Vector3(0.95, 0.12, -0.075), mat("supply_face", Color(0.15, 0.15, 0.15)))
	box(Vector3(0.6, 0.015, 0.36), surface + Vector3(0.1, 0.008, -0.05), mat("breadboard", Color(0.15, 0.42, 0.28)))
	box(Vector3(0.12, 0.04, 0.2), surface + Vector3(-0.55, 0.02, 0.05), mat("multimeter", Color(0.9, 0.5, 0.12)))
	for lead in [[Color(0.85, 0.1, 0.1), 0.0], [Color(0.1, 0.1, 0.12), 0.06]]:
		box(Vector3(0.62, 0.01, 0.012), surface + Vector3(0.5, 0.012, -0.12 + lead[1]), mat("lead%s" % lead[0].to_html(), lead[0]))
	for i in range(2):
		var socket := surface + Vector3(-0.05 + i * 0.3, 0.03, -0.1)
		cylinder(0.035, 0.04, socket, mat("socket", Color(0.2, 0.2, 0.2)))
		var bulb := cylinder(0.035, 0.07, socket + Vector3(0, 0.055, 0), mat("bulb_off", Color(0.82, 0.82, 0.78)), 0.022)
		if task:
			bulbs.append(bulb)
	# Three stools on the south side, facing the bench and the board beyond it.
	var seat := mat("lab_stool", Color(0.15, 0.32, 0.5))
	for dx in [-0.85, 0.0, 0.85]:
		var stool := at + Vector3(dx, 0, BENCH_SIZE.z * 0.5 + 0.32)
		cylinder(0.17, 0.05, stool + Vector3(0, STOOL_TOP - 0.025, 0), seat)
		cylinder(0.025, STOOL_TOP - 0.05, stool + Vector3(0, (STOOL_TOP - 0.05) * 0.5, 0), steel)
		cylinder(0.16, 0.02, stool + Vector3(0, 0.01, 0), steel)
		stools.append([stool, PI])
	if task:
		task_spot = spot(at + Vector3(0, BENCH_SIZE.y + 0.15, 0), "E · Bạn lớp bên nhờ đấu nối mạch điện", Callable(), Vector3(BENCH_SIZE.x, 0.5, BENCH_SIZE.z))
		text("BÀN THỰC HÀNH ĐIỆN", at + Vector3(0, BENCH_SIZE.y + 0.55, -0.45), 0.0, 32, Color(0.6, 0.9, 1.0))

func _demo_bench() -> void:
	var top := mat("lab_top", Color(0.08, 0.09, 0.1))
	box(Vector3(3.6, 0.05, 0.9), DEMO + Vector3(0, 0.92, 0), top)
	box(Vector3(3.5, 0.9, 0.8), DEMO + Vector3(0, 0.45, 0), mat("demo_body", Color(0.42, 0.3, 0.2)), true)
	# A tall retort stand, a flask and a big demonstration supply.
	box(Vector3(0.25, 0.02, 0.18), DEMO + Vector3(-1.1, 0.955, 0), mat("lab_steel", Color(0.6, 0.62, 0.65), 0.0, 0.7))
	cylinder(0.012, 0.6, DEMO + Vector3(-1.15, 1.25, 0), mat("lab_steel", Color(0.6, 0.62, 0.65), 0.0, 0.7))
	_glass(DEMO + Vector3(-1.0, 0.945, 0.05), 0.07, 0.18, Color(0.4, 0.75, 0.9, 0.55))
	box(Vector3(0.5, 0.3, 0.3), DEMO + Vector3(0.9, 1.095, -0.1), mat("supply", Color(0.85, 0.72, 0.18)))
	box(Vector3(0.6, 0.04, 0.4), DEMO + Vector3(0.1, 0.965, 0.1), mat("breadboard", Color(0.15, 0.42, 0.28)))

func _glass(at: Vector3, radius: float, height: float, tint: Color) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = tint
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	cylinder(radius, height, at + Vector3(0, height * 0.5, 0), glass, radius * 0.6)

func _cabinets() -> void:
	var frame := mat("cabinet", Color(0.78, 0.8, 0.8))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.9, 0.95, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var colors := [Color(0.4, 0.75, 0.9, 0.55), Color(0.9, 0.55, 0.3, 0.55), Color(0.5, 0.9, 0.5, 0.55)]
	for i in range(3):
		var at := Vector3(36.55, FLOOR, -8.0 + i * 3.2)
		box(Vector3(0.5, 2.0, 1.2), at + Vector3(0, 1.0, 0), frame, true)
		box(Vector3(0.02, 1.7, 1.1), at + Vector3(-0.26, 1.1, 0), glass)
		for shelf in [0.75, 1.3, 1.8]:
			box(Vector3(0.44, 0.02, 1.1), at + Vector3(0, shelf, 0), frame)
			for j in range(3):
				_glass(at + Vector3(-0.08, shelf + 0.01, -0.35 + j * 0.35), 0.05 + (j % 2) * 0.02, 0.16 + (j % 3) * 0.04, colors[(i + j) % 3])

func _sinks() -> void:
	var top := mat("lab_top", Color(0.08, 0.09, 0.1))
	box(Vector3(0.7, 0.05, 5.0), Vector3(22.55, FLOOR + 0.92, -5.0), top)
	box(Vector3(0.6, 0.9, 4.9), Vector3(22.55, FLOOR + 0.45, -5.0), mat("lab_body", Color(0.86, 0.87, 0.85)), true)
	for z in [-6.5, -3.5]:
		box(Vector3(0.45, 0.02, 0.5), Vector3(22.6, FLOOR + 0.95, z), mat("sink", Color(0.55, 0.58, 0.6), 0.0, 0.6))
		cylinder(0.015, 0.3, Vector3(22.3, FLOOR + 1.1, z), mat("lab_steel", Color(0.6, 0.62, 0.65), 0.0, 0.7))
		box(Vector3(0.2, 0.02, 0.02), Vector3(22.38, FLOOR + 1.25, z), mat("lab_steel", Color(0.6, 0.62, 0.65), 0.0, 0.7))

func _walls() -> void:
	# The periodic table over the sinks, a grid of coloured element boxes.
	var board_at := Vector3(22.3, FLOOR + 2.15, -5.0)
	box(Vector3(0.03, 1.1, 2.6), board_at, mat("poster", Color(0.95, 0.95, 0.92)))
	text("BẢNG TUẦN HOÀN", board_at + Vector3(0.03, 0.43, 0), PI / 2, 40, Color(0.15, 0.2, 0.35))
	var families := [Color(0.95, 0.55, 0.45), Color(0.95, 0.8, 0.45), Color(0.55, 0.8, 0.95), Color(0.6, 0.9, 0.6), Color(0.8, 0.65, 0.95)]
	for row in range(6):
		for col in range(18):
			if row == 0 and col > 0 and col < 17: continue
			if row < 3 and col > 1 and col < 12: continue
			var family: int = 0 if col < 2 else (1 if col < 12 else (2 if col < 16 else (3 if col == 16 else 4)))
			box(Vector3(0.01, 0.11, 0.12), board_at + Vector3(0.025, 0.3 - row * 0.13, -1.12 + col * 0.132), mat("element%d" % family, families[family]))
	# The lab rules by the door, on the inside of the south wall.
	var rules := Vector3(34.5, FLOOR + 1.7, 5.85)
	box(Vector3(1.2, 0.9, 0.02), rules, mat("rules", Color(0.95, 0.93, 0.85)))
	text("NỘI QUY PHÒNG THÍ NGHIỆM\n1. Không ăn uống trong phòng\n2. Tắt nguồn trước khi nối dây\n3. Báo giáo viên khi có sự cố", rules + Vector3(0, 0, -0.02), PI, 28, Color(0.2, 0.2, 0.25))
	text("PHÒNG THÍ NGHIỆM VẬT LÝ", Vector3(29.5, FLOOR + 3.0, -11.7), 0.0, 56, Color(0.95, 0.85, 0.55))

# At lunch: the student who asks for help at the task bench, and three working at another.
func _people(crowd: Node3D) -> void:
	var asker: Node3D = crowd.spawn("Male_Child_01", TASK + Vector3(-1.75, 0.05, 0.3), PI / 2)
	asker.name = "LabStudent"
	asker.play("talk")
	helpers.append(asker)
	var pair := [["Female_Adult_12", Vector3(BENCH_X[0], FLOOR, BENCH_Z[1])], ["Male_Adult_02", Vector3(BENCH_X[0], FLOOR, BENCH_Z[1])], ["Female_Child_01", Vector3(BENCH_X[1], FLOOR, BENCH_Z[0])]]
	for i in range(pair.size()):
		var at: Vector3 = pair[i][1] + Vector3(-0.5 + i * 0.6, 0.05, BENCH_SIZE.z * 0.5 + 0.45)
		var body: Node3D = crowd.spawn(pair[i][0], at, PI)
		body.play("idle" if i % 2 else "talk")
		helpers.append(body)

func light_bulbs() -> void:
	for bulb in bulbs:
		bulb.material_override = mat("bulb_on", Color(1.0, 0.9, 0.55), 3.0)

func in_room(at: Vector3) -> bool:
	return ROOM.has_point(Vector2(at.x, at.z)) and at.y > FLOOR - 0.5 and at.y < FLOOR + 3.0
