extends "res://scripts/day/day_props.gd"
# The club room, A-206 (west wing, floor 2, x -38..-25, z 32..56, the door on the hall at
# (-25, 49), windows along the west wall): three clubs in three zones, each under its own banner.
#  - north, CỜ VUA: three tables (the player's at CHESS), a demonstration board on the wall and
#    the school tournament's bracket;
#  - middle, TRUYỆN TRANH: comics shelves under the windows, a reading table, a sofa and beanbags,
#    drawing desks with sketches, the members' pages pinned on the east wall;
#  - south, NHẢY XA: a practice mat marked in metres, the trophy cabinet, a shoe rack, the
#    sign-up sheet and the club's memory board (a clue) on the south wall.
# Built at run time over the generated room.
const ChessTable := preload("res://scripts/chess/chess_table.gd")
const Rules := preload("res://scripts/chess/chess_rules.gd")
const FLOOR := 3.9
const ROOM := Rect2(-37.85, 32.15, 12.7, 23.7)
const DOOR := Vector3(-25.0, FLOOR, 49.0)
const CHESS := Vector3(-34.6, FLOOR, 38.0)
const CHESS_TOP := 0.74
const COMICS := Vector3(-35.8, FLOOR, 44.6)
const SIGNUP := Vector3(-28.4, FLOOR + 1.5, 55.82)
const MEMORY := Vector3(-31.5, FLOOR + 1.55, 55.8)
const MAT := Vector3(-34.0, FLOOR, 51.3)
const COMIC_COLOURS := [Color(0.95, 0.3, 0.25), Color(0.2, 0.55, 0.9), Color(1.0, 0.82, 0.2), Color(0.3, 0.75, 0.4), Color(0.95, 0.5, 0.75), Color(0.98, 0.98, 0.95), Color(0.15, 0.15, 0.2), Color(0.6, 0.35, 0.85)]
var chess_table: Node3D
var chess_spot: Node3D
var comics_spot: Node3D
var signup_spot: Node3D
var memory_spot: Node3D
var player_two: Node3D

func setup(school: Node3D, crowd: Node3D) -> void:
	world = school
	name = "ClubRoom"
	clear_room(world, ROOM, FLOOR - 0.5, FLOOR + 3.5)
	_build_zones()
	_build_chess(crowd)
	_build_comics(crowd)
	_build_jump(crowd)
	_build_boards()
	for z in [36.0, 44.5, 52.5]:
		lamp(Vector3(-31.5, FLOOR + 3.0, z), 1.2, 9.0)

# The three zones: a rug or mat each, a banner hung from the ceiling facing the door, and the
# room's own sign by the door.
func _build_zones() -> void:
	# Chess: a big chequered rug.
	var light := mat("rug_light", Color(0.9, 0.86, 0.76))
	var dark := mat("rug_dark", Color(0.28, 0.22, 0.18))
	var corner := Vector3(-37.1, FLOOR + 0.008, 33.6)
	for row in range(6):
		for col in range(8):
			box(Vector3(0.84, 0.012, 0.84), corner + Vector3(0.42 + col * 0.84, 0, 0.42 + row * 0.84), light if (row + col) % 2 == 0 else dark)
	rug(Vector3(-31.0, FLOOR, 44.6), Vector2(5.0, 5.0), Color(0.86, 0.72, 0.5), Color(0.75, 0.35, 0.3))
	var banners := [["CLB CỜ VUA", 36.4, Color(0.18, 0.2, 0.25)], ["CLB TRUYỆN TRANH", 44.6, Color(0.85, 0.32, 0.3)], ["CLB NHẢY XA", 52.4, Color(0.16, 0.4, 0.72)]]
	for entry in banners:
		var at := Vector3(-31.5, FLOOR + 2.95, entry[1])
		for yaw in [PI / 2, -PI / 2]:
			plaque(entry[0], at + Vector3(0.02 if yaw > 0.0 else -0.02, 0, 0), yaw, Vector2(3.2, 0.5), entry[2], Color(1, 1, 1), 64)
		for dz in [-1.4, 1.4]:
			box(Vector3(0.01, 0.4, 0.01), at + Vector3(0, 0.45, dz), mat("wire", Color(0.2, 0.2, 0.2)))
	plaque("CÂU LẠC BỘ HỌC SINH · A-206", Vector3(-25.18, FLOOR + 2.8, 46.6), -PI / 2, Vector2(2.6, 0.34), Color(0.16, 0.3, 0.5), Color(1, 1, 1), 40)

func _build_chess(crowd: Node3D) -> void:
	var wood := mat("club_wood", Color(0.55, 0.38, 0.24))
	box(Vector3(0.9, 0.05, 0.9), CHESS + Vector3(0, CHESS_TOP, 0), wood)
	box(Vector3(0.12, CHESS_TOP, 0.12), CHESS + Vector3(0, CHESS_TOP * 0.5, 0), wood)
	box(Vector3(0.6, 0.04, 0.6), CHESS + Vector3(0, 0.02, 0), wood)
	block(Vector3(0.9, CHESS_TOP, 0.9), CHESS + Vector3(0, CHESS_TOP * 0.5, 0))
	chess_table = ChessTable.new()
	add_child(chess_table)
	# The player sits on the -Z side and plays White towards +Z (chess_view.gd's camera).
	chess_table.position = CHESS + Vector3(0, CHESS_TOP + 0.025, 0)
	chess_table.lay(Rules.new().board)
	var seat := mat("club_stool", Color(0.2, 0.3, 0.45))
	for side in [-1.0, 1.0]:
		cylinder(0.2, 0.45, CHESS + Vector3(0, 0.225, side * 0.75), seat)
	_chess_clock(CHESS + Vector3(0.36, CHESS_TOP + 0.025, 0))
	player_two = crowd.spawn("Male_Adult_01", CHESS + Vector3(0.9, 0.0, 0.9), -PI * 0.75)
	chess_spot = spot(CHESS + Vector3(0, 0.95, 0), "E · Chơi một ván cờ với bạn câu lạc bộ", Callable(), Vector3(1.0, 0.6, 1.0))
	# Two games under way, a few watching.
	var light := mat("board_light", Color(0.92, 0.88, 0.76))
	var dark := mat("board_dark", Color(0.3, 0.2, 0.12))
	var looks := ["Male_Child_01", "Female_Adult_02", "Male_Adult_06", "Female_Child_01"]
	for t in range(2):
		var at := Vector3(-31.0 + t * 3.2, FLOOR, 37.0 + t * 0.4)
		box(Vector3(0.9, 0.05, 0.9), at + Vector3(0, CHESS_TOP, 0), wood)
		box(Vector3(0.12, CHESS_TOP, 0.12), at + Vector3(0, CHESS_TOP * 0.5, 0), wood)
		block(Vector3(0.9, CHESS_TOP, 0.9), at + Vector3(0, CHESS_TOP * 0.5, 0))
		for row in range(8):
			for col in range(8):
				box(Vector3(0.05, 0.004, 0.05), at + Vector3(-0.175 + col * 0.05, CHESS_TOP + 0.027, -0.175 + row * 0.05), light if (row + col) % 2 == 0 else dark)
		for k in range(12):
			var piece := cylinder(0.012, 0.035 + (k % 3) * 0.01, at + Vector3(-0.17 + (k * 37 % 8) * 0.05, CHESS_TOP + 0.045, -0.17 + (k * 13 % 8) * 0.05), mat("piece_white" if k % 2 else "piece_black", Color(0.95, 0.93, 0.88) if k % 2 else Color(0.1, 0.1, 0.1)))
			piece.name = "Piece%d" % k
		_chess_clock(at + Vector3(0.36, CHESS_TOP + 0.025, 0))
		for side in [-1.0, 1.0]:
			var stool := at + Vector3(0, 0, side * 0.75)
			cylinder(0.2, 0.45, stool + Vector3(0, 0.225, 0), seat)
			var body: Node3D = crowd.spawn(looks[(t * 2 + int(side > 0)) % looks.size()], stool)
			crowd.seat(body, stool, 0.0 if side < 0.0 else PI)
			body.animation.active = false
		var watcher: Node3D = crowd.spawn(looks[(t + 2) % looks.size()], at + Vector3(0.95, 0.0, 0.1), -PI / 2)
		watcher.play("idle")
	# On the north wall: the demonstration board and the tournament bracket.
	var demo := Vector3(-34.2, FLOOR + 1.75, 32.28)
	box(Vector3(1.7, 1.7, 0.04), demo, mat("demo_frame", Color(0.85, 0.85, 0.82)))
	for row in range(8):
		for col in range(8):
			box(Vector3(0.19, 0.19, 0.01), demo + Vector3(-0.665 + col * 0.19, -0.665 + row * 0.19, 0.025), mat("demo_light" if (row + col) % 2 == 0 else "demo_dark", Color(0.95, 0.9, 0.78) if (row + col) % 2 == 0 else Color(0.35, 0.55, 0.4)))
	for k in range(9):
		var disc := cylinder(0.07, 0.015, demo + Vector3(-0.665 + (k * 5 % 8) * 0.19, -0.665 + (k * 3 % 8) * 0.19, 0.04), mat("demo_white" if k % 2 else "demo_black", Color(0.98, 0.98, 0.98) if k % 2 else Color(0.08, 0.08, 0.1)))
		disc.rotation.x = PI / 2
	text("BÀI TẬP CỜ TUẦN NÀY · TRẮNG ĐI TRƯỚC", demo + Vector3(0, 1.0, 0.03), 0.0, 38, Color(0.2, 0.22, 0.28))
	var bracket := Vector3(-29.6, FLOOR + 1.65, 32.28)
	box(Vector3(2.4, 1.5, 0.04), bracket, mat("whiteboard", Color(0.96, 0.97, 0.98)))
	box(Vector3(2.5, 1.6, 0.03), bracket + Vector3(0, 0, -0.01), mat("whiteboard_rim", Color(0.6, 0.62, 0.66)))
	text("GIẢI CỜ VUA TRƯỜNG NEH", bracket + Vector3(0, 0.6, 0.03), 0.0, 34, Color(0.75, 0.15, 0.15))
	var ink := mat("marker", Color(0.12, 0.2, 0.45))
	for i in range(8):
		var y := 0.38 - i * 0.12
		box(Vector3(0.42, 0.012, 0.005), bracket + Vector3(-0.92, y, 0.025), ink)
		box(Vector3(0.38, 0.06, 0.004), bracket + Vector3(-0.92, y + 0.035, 0.024), mat("name_slip", Color(0.98, 0.94, 0.7)))
	for i in range(4):
		box(Vector3(0.3, 0.012, 0.005), bracket + Vector3(-0.55, 0.32 - i * 0.24, 0.025), ink)
		box(Vector3(0.012, 0.13, 0.005), bracket + Vector3(-0.71, 0.32 - i * 0.24, 0.025), ink)
	for i in range(2):
		box(Vector3(0.3, 0.012, 0.005), bracket + Vector3(-0.22, 0.2 - i * 0.48, 0.025), ink)
		box(Vector3(0.012, 0.25, 0.005), bracket + Vector3(-0.38, 0.2 - i * 0.48, 0.025), ink)
	box(Vector3(0.3, 0.012, 0.005), bracket + Vector3(0.1, -0.04, 0.025), ink)
	box(Vector3(0.012, 0.49, 0.005), bracket + Vector3(-0.06, -0.04, 0.025), ink)
	text("CHUNG KẾT\n?", bracket + Vector3(0.62, -0.04, 0.03), 0.0, 30, Color(0.12, 0.2, 0.45))

func _chess_clock(at: Vector3) -> void:
	box(Vector3(0.1, 0.06, 0.2), at + Vector3(0, 0.03, 0), mat("clock_body", Color(0.12, 0.12, 0.14)))
	for dz in [-0.05, 0.05]:
		box(Vector3(0.005, 0.035, 0.07), at + Vector3(-0.052, 0.035, dz), mat("clock_face", Color(0.95, 0.95, 0.9)))
		box(Vector3(0.03, 0.015, 0.03), at + Vector3(0, 0.068, dz), mat("clock_button", Color(0.85, 0.25, 0.2)))

func _build_comics(crowd: Node3D) -> void:
	var wood := mat("comic_wood", Color(0.95, 0.95, 0.93))
	# Low shelves of comics under the west windows, bright spines.
	bookcase(Vector3(-37.6, FLOOR, 44.6), PI / 2, 6.2, 1.15, 0.36, 3, false, 206, wood, 0.95, COMIC_COLOURS)
	for z in [42.2, 47.0]:
		model("res://assets/day/comic_stack.glb", Vector3(-37.55, FLOOR + 1.15, z), 0.12, PI / 2)
	# The reading table, comics on it, a sofa and beanbags round it.
	var low := mat("comic_table", Color(0.85, 0.82, 0.74))
	box(Vector3(0.7, 0.04, 1.3), COMICS + Vector3(2.0, 0.42, 0), low)
	box(Vector3(0.6, 0.4, 1.2), COMICS + Vector3(2.0, 0.2, 0), mat("comic_table_base", Color(0.45, 0.35, 0.28)), true)
	for i in range(3):
		model("res://assets/day/comic_stack.glb", COMICS + Vector3(2.0, 0.44, -0.4 + i * 0.4), 0.04 + (i % 2) * 0.03, 0.4 * i)
	var cloth := mat("sofa", Color(0.25, 0.45, 0.65))
	var sofa := COMICS + Vector3(3.5, 0, 0)
	box(Vector3(0.85, 0.42, 1.9), sofa + Vector3(0, 0.21, 0), cloth, true)
	box(Vector3(0.25, 0.85, 1.9), sofa + Vector3(0.35, 0.42, 0), cloth)
	for dz in [-0.95, 0.95]:
		box(Vector3(0.85, 0.6, 0.18), sofa + Vector3(0, 0.3, dz), cloth)
	for i in range(3):
		var bag := cylinder(0.38, 0.36, COMICS + Vector3(0.9, 0.18, -1.3 + i * 1.3), mat("beanbag%d" % i, [Color(0.85, 0.3, 0.25), Color(0.25, 0.55, 0.8), Color(0.95, 0.75, 0.2)][i]), 0.26)
		bag.name = "Beanbag%d" % i
	var reader: Node3D = crowd.spawn("Female_Adult_12", COMICS + Vector3(0.9, 0.05, 1.3), PI / 2)
	crowd.seat(reader, COMICS + Vector3(0.9, 0.05, 1.3), PI / 2)
	reader.sit_on(0.3)
	reader.animation.active = false
	var reader_two: Node3D = crowd.spawn("Male_Child_01", sofa + Vector3(-0.05, 0.05, 0.4), -PI / 2)
	crowd.seat(reader_two, sofa + Vector3(-0.05, 0.05, 0.4), -PI / 2)
	reader_two.animation.active = false
	comics_spot = spot(COMICS + Vector3(2.0, 0.7, 0), "E · Đọc truyện tranh", Callable(), Vector3(0.9, 0.7, 1.4))
	# Drawing desks along the east wall: sketches, pencils, a lamp each.
	var desk_wood := mat("draw_desk", Color(0.78, 0.66, 0.5))
	var paper := mat("sketch", Color(0.97, 0.96, 0.92))
	for i in range(2):
		var at := Vector3(-25.9, FLOOR, 41.6 + i * 1.6)
		box(Vector3(0.7, 0.04, 1.2), at + Vector3(0, 0.75, 0), desk_wood)
		block(Vector3(0.7, 0.75, 1.2), at + Vector3(0, 0.375, 0))
		for dz in [-0.5, 0.5]:
			box(Vector3(0.6, 0.73, 0.04), at + Vector3(0, 0.365, dz), desk_wood)
		var board := box(Vector3(0.5, 0.012, 0.65), at + Vector3(-0.02, 0.82, 0), paper)
		board.rotation.z = -0.25
		for k in range(4):
			box(Vector3(0.012, 0.012, 0.12), at + Vector3(0.24, 0.79, -0.4 + k * 0.03), mat("pencil%d" % k, COMIC_COLOURS[k]))
		cylinder(0.035, 0.12, at + Vector3(0.2, 0.83, 0.42), mat("pencil_cup", Color(0.3, 0.3, 0.35)))
		model("res://assets/polyhaven_town/models/plastic_monobloc_chair_01/plastic_monobloc_chair_01.gltf", at + Vector3(-0.75, 0, 0), 0.85, -PI / 2)
	# The members' pages pinned up: framed panels in comic colours.
	var wall := Vector3(-25.18, FLOOR + 1.85, 44.5)
	box(Vector3(0.02, 1.1, 2.6), wall, mat("cork", Color(0.62, 0.45, 0.28)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 62
	for i in range(6):
		var at := wall + Vector3(-0.015, 0.25 - (i / 3) * 0.5, -0.85 + (i % 3) * 0.85)
		box(Vector3(0.01, 0.42, 0.6), at, paper)
		for p in range(3):
			box(Vector3(0.008, 0.16, 0.17), at + Vector3(-0.006, 0.09 - (p / 2) * 0.19, -0.17 + (p % 2) * 0.32 + (0.06 if p == 2 else 0.0)), mat("panel%d" % ((i + p) % 8), COMIC_COLOURS[(i + p) % COMIC_COLOURS.size()].lightened(0.35)))
	text("TRANG VẼ CỦA THÀNH VIÊN", wall + Vector3(-0.02, 0.68, 0), -PI / 2, 44, Color(0.95, 0.95, 0.9))

func _build_jump(crowd: Node3D) -> void:
	# The practice mat, marked from the board in metres.
	box(Vector3(6.0, 0.03, 1.3), MAT + Vector3(0, 0.015, 0), mat("jump_mat", Color(0.2, 0.42, 0.72)), true)
	box(Vector3(0.12, 0.032, 1.3), MAT + Vector3(2.6, 0.017, 0), mat("jump_board", Color(0.98, 0.98, 0.98)))
	for m in range(1, 6):
		var x := MAT.x + 2.6 - m * 1.0
		box(Vector3(0.03, 0.032, 1.3), Vector3(x, FLOOR + 0.017, MAT.z), mat("jump_line", Color(0.95, 0.95, 0.95)))
		var tag := text("%d m" % m, Vector3(x, FLOOR + 0.04, MAT.z + 0.5), 0.0, 40, Color(1, 1, 1))
		tag.rotation.x = -PI / 2
	for i in range(4):
		cylinder(0.12, 0.3, Vector3(-36.6 + i * 1.6, FLOOR + 0.15, 53.0), mat("cone", Color(0.98, 0.5, 0.15)), 0.02)
	# Two low hurdles.
	var white := mat("hurdle", Color(0.95, 0.95, 0.95))
	for i in range(2):
		var at := Vector3(-30.2, FLOOR, 50.6 + i * 1.3)
		box(Vector3(0.03, 0.4, 0.03), at + Vector3(0, 0.2, -0.4), white)
		box(Vector3(0.03, 0.4, 0.03), at + Vector3(0, 0.2, 0.4), white)
		box(Vector3(0.04, 0.06, 0.84), at + Vector3(0, 0.4, 0), mat("hurdle_bar", Color(0.9, 0.2, 0.2)))
	# The trophy cabinet against the south wall.
	var wood := mat("club_wood", Color(0.55, 0.38, 0.24))
	var cabinet := Vector3(-35.6, FLOOR, 55.55)
	box(Vector3(1.8, 1.9, 0.45), cabinet + Vector3(0, 0.95, 0), wood, true)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.9, 0.95, 0.2)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	box(Vector3(1.7, 1.5, 0.02), cabinet + Vector3(0, 1.15, -0.235), glass)
	var gold := mat("gold", Color(0.95, 0.75, 0.25), 0.0, 0.8)
	var silver := mat("silver", Color(0.8, 0.82, 0.85), 0.0, 0.8)
	for shelf in [0.7, 1.25]:
		box(Vector3(1.7, 0.03, 0.4), cabinet + Vector3(0, shelf, -0.02), mat("shelf", Color(0.7, 0.6, 0.45)))
		for i in range(4):
			var cup := cabinet + Vector3(-0.6 + i * 0.4, shelf + 0.015, -0.05)
			var metal := gold if (i + int(shelf * 10)) % 3 else silver
			cylinder(0.05, 0.05, cup + Vector3(0, 0.025, 0), wood)
			cylinder(0.025, 0.08, cup + Vector3(0, 0.09, 0), metal)
			cylinder(0.04, 0.09, cup + Vector3(0, 0.175, 0), metal, 0.07)
	plaque("THÀNH TÍCH CÂU LẠC BỘ", cabinet + Vector3(0, 2.1, -0.24), PI, Vector2(1.8, 0.28), Color(0.16, 0.3, 0.5), Color(1, 0.92, 0.6), 34)
	# A shoe rack by the door with spikes and trainers.
	var rack := Vector3(-25.65, FLOOR, 51.2)
	box(Vector3(0.4, 0.6, 1.4), rack + Vector3(0, 0.3, 0), mat("rack", Color(0.35, 0.36, 0.4)), true)
	for i in range(5):
		for level in [0.35, 0.62]:
			box(Vector3(0.28, 0.09, 0.11), rack + Vector3(-0.02, level, -0.55 + i * 0.27), mat("shoe%d" % (i % 4), [Color(0.95, 0.95, 0.95), Color(0.2, 0.5, 0.9), Color(0.95, 0.35, 0.25), Color(0.15, 0.15, 0.17)][(i + int(level * 10)) % 4]))
	# Two of the jump team talking by the mat.
	var talker_a: Node3D = crowd.spawn("Male_Adult_02", MAT + Vector3(0.9, 0.0, -1.55), PI * 0.75)
	talker_a.play("talk")
	var talker_b: Node3D = crowd.spawn("Female_Adult_05", MAT + Vector3(0.1, 0.0, -1.95), -PI * 0.25)
	talker_b.play("idle")
	plaque("ĐỘI TUYỂN NHẢY XA · Giải trường cuối tháng", Vector3(-25.18, FLOOR + 2.0, 53.6), -PI / 2, Vector2(2.6, 0.5), Color(0.16, 0.4, 0.72), Color(1, 0.95, 0.7), 40)

func _build_boards() -> void:
	var cork := mat("cork", Color(0.62, 0.45, 0.28))
	var frame := mat("board_frame", Color(0.3, 0.22, 0.15))
	# Long jump sign-up sheet, on the south wall by the door.
	box(Vector3(1.3, 0.95, 0.04), SIGNUP, cork, false, PI)
	box(Vector3(1.4, 1.05, 0.02), SIGNUP + Vector3(0, 0, 0.02), frame, false, PI)
	box(Vector3(0.6, 0.8, 0.01), SIGNUP + Vector3(0, 0, -0.025), mat("paper", Color(0.96, 0.95, 0.9)), false, PI)
	text("ĐĂNG KÝ\nNHẢY XA", SIGNUP + Vector3(0, 0.22, -0.035), PI, 40, Color(0.15, 0.15, 0.2))
	for i in range(5):
		box(Vector3(0.45, 0.012, 0.004), SIGNUP + Vector3(0, -0.02 - i * 0.07, -0.032), mat("signup_line", Color(0.5, 0.55, 0.7)))
	signup_spot = spot(SIGNUP + Vector3(0, -0.2, -0.3), "E · Đăng ký thi nhảy xa", Callable(), Vector3(1.4, 1.2, 0.5))
	# The memory board: photos pinned over the years (the third clue).
	box(Vector3(2.2, 1.2, 0.04), MEMORY, cork, false, PI)
	box(Vector3(2.3, 1.3, 0.02), MEMORY + Vector3(0, 0, 0.02), frame, false, PI)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2010
	for i in range(9):
		var at := MEMORY + Vector3(-0.8 + (i % 3) * 0.8 + rng.randf_range(-0.08, 0.08), -0.38 + (i / 3) * 0.38, -0.03)
		box(Vector3(0.36, 0.26, 0.01), at, mat("photo%d" % (i % 4), [Color(0.92, 0.9, 0.84), Color(0.8, 0.75, 0.62), Color(0.7, 0.78, 0.82), Color(0.88, 0.82, 0.7)][i % 4]), false, PI + rng.randf_range(-0.08, 0.08))
	text("KỶ NIỆM CÂU LẠC BỘ", MEMORY + Vector3(0, 0.78, -0.03), PI, 40, Color(0.95, 0.85, 0.55))
	memory_spot = spot(MEMORY + Vector3(0, -0.1, -0.35), "E · Xem bảng kỷ niệm câu lạc bộ", Callable(), Vector3(2.2, 1.3, 0.5))
	# The week's club times, on a whiteboard by the door.
	var times := Vector3(-25.18, FLOOR + 1.6, 47.3)
	box(Vector3(0.02, 0.9, 1.1), times, mat("whiteboard", Color(0.96, 0.97, 0.98)))
	text("LỊCH SINH HOẠT\n\nCờ vua · trưa T2, T4\nTruyện tranh · trưa T3, T5\nNhảy xa · chiều T6", times + Vector3(-0.02, 0, 0), -PI / 2, 34, Color(0.12, 0.2, 0.45))

func in_room(at: Vector3) -> bool:
	return ROOM.has_point(Vector2(at.x, at.z)) and at.y > FLOOR - 0.5 and at.y < FLOOR + 3.0
