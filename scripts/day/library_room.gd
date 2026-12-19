extends "res://scripts/day/day_props.gd"
# The library, A-105 (west wing, ground floor, x -38..-25, z 8..32; its door on the hall at
# (-25, 25), windows along the west wall). By day the generated room is cleared and furnished:
#  - wall shelves along the north wall and three rows of double-sided stacks, signed by subject;
#  - the reading room: two long tables on a rug, green desk lamps, a dozen chairs;
#  - the lending counter by the door with the librarian, the logbook (a clue), the returns box;
#  - a catalogue terminal, a "new books" table, a reading corner with armchairs by the window.
# The night chapters keep the room as the map builds it.
const F := 0.05
const ROOM := Rect2(-37.85, 8.15, 12.7, 23.7)
const DOOR := Vector3(-25.0, F, 25.0)
const COUNTER := Vector3(-27.6, F, 28.6)
const LOGBOOK := COUNTER + Vector3(-0.55, 1.0, 0.0)
const TABLES := [Vector3(-33.8, F, 22.2), Vector3(-33.8, F, 25.8)]
const TABLE_TOP := 0.76
const STACK_ROWS := [11.4, 14.4, 17.4]
const SUBJECTS := [["VĂN HỌC", "TOÁN HỌC"], ["KHOA HỌC", "TIN HỌC"], ["LỊCH SỬ · ĐỊA LÝ", "NGOẠI NGỮ"]]
var logbook_spot: Node3D
# Chairs at the reading tables: [floor point, yaw a sitter faces], for school_life.gd's readers.
var seats: Array = []

func setup(school: Node3D, crowd: Node3D) -> void:
	world = school
	name = "LibraryRoom"
	clear_room(world, ROOM, -0.5, 3.5)
	var wood := mat("lib_wood", Color(0.45, 0.3, 0.18))
	var light_wood := mat("lib_light_wood", Color(0.68, 0.5, 0.32))
	_build_shelves(wood)
	_build_reading(light_wood, crowd)
	_build_counter(wood, light_wood, crowd)
	_build_catalogue()
	_build_new_books(light_wood)
	_build_corner()
	_build_walls()
	lamp(Vector3(-31.5, 3.0, 14.0), 1.2, 10.0)
	lamp(Vector3(-31.5, 3.0, 25.0), 1.3, 10.0)

func _build_shelves(wood: Material) -> void:
	# Along the north wall, floor to near the ceiling.
	bookcase(Vector3(-31.5, F, 8.4), 0.0, 12.3, 2.45, 0.4, 6, false, 105, wood)
	# Three rows of stacks either side of a middle aisle, each end signed.
	for row in range(STACK_ROWS.size()):
		var z: float = STACK_ROWS[row]
		bookcase(Vector3(-34.3, F, z), 0.0, 4.6, 2.1, 0.6, 5, true, 1050 + row, wood)
		bookcase(Vector3(-28.4, F, z), 0.0, 4.4, 2.1, 0.6, 5, true, 1060 + row, wood)
		plaque(SUBJECTS[row][0], Vector3(-31.98, F + 1.75, z), PI / 2, Vector2(0.55, 0.26), Color(0.16, 0.3, 0.5), Color(1, 1, 1), 34)
		plaque(SUBJECTS[row][1], Vector3(-30.62, F + 1.75, z), -PI / 2, Vector2(0.55, 0.26), Color(0.16, 0.3, 0.5), Color(1, 1, 1), 34)
	# A low shelf under the west windows, plants on it.
	bookcase(Vector3(-37.62, F, 23.6), PI / 2, 6.4, 0.95, 0.36, 2, false, 1070, wood)
	for z in [21.0, 26.2]:
		model("res://assets/polyhaven_town/models/potted_plant_04/potted_plant_04.gltf", Vector3(-37.6, F + 0.95, z), 0.6)

func _build_reading(top_wood: Material, crowd: Node3D) -> void:
	rug(Vector3(-33.8, F, 24.0), Vector2(7.2, 6.6), Color(0.22, 0.38, 0.3), Color(0.7, 0.58, 0.32))
	var legs := mat("lib_legs", Color(0.25, 0.17, 0.1))
	var brass := mat("brass", Color(0.8, 0.62, 0.3), 0.0, 0.8)
	var shade := mat("lamp_green", Color(0.1, 0.45, 0.25), 0.6)
	var page := mat("page", Color(0.96, 0.95, 0.9))
	for t in TABLES:
		box(Vector3(3.3, 0.05, 1.15), t + Vector3(0, TABLE_TOP, 0), top_wood)
		for dx in [-1.55, 1.55]:
			for dz in [-0.48, 0.48]:
				box(Vector3(0.07, TABLE_TOP, 0.07), t + Vector3(dx, TABLE_TOP * 0.5, dz), legs)
		block(Vector3(3.3, TABLE_TOP, 1.15), t + Vector3(0, TABLE_TOP * 0.5, 0))
		# Desk lamps down the middle, a green glass shade each.
		for dx in [-0.85, 0.85]:
			var base: Vector3 = t + Vector3(dx, TABLE_TOP + 0.025, 0)
			cylinder(0.07, 0.025, base + Vector3(0, 0.012, 0), brass)
			cylinder(0.012, 0.3, base + Vector3(0, 0.17, 0), brass)
			box(Vector3(0.32, 0.07, 0.13), base + Vector3(0, 0.33, 0), shade)
		# Open books and a few closed ones.
		for k in range(3):
			var at: Vector3 = t + Vector3(-1.05 + k * 1.05, TABLE_TOP + 0.03, -0.25 if k % 2 == 0 else 0.25)
			var open := box(Vector3(0.34, 0.012, 0.24), at, page)
			open.rotation.y = 0.2 * (k - 1)
		box(Vector3(0.18, 0.08, 0.25), t + Vector3(1.4, TABLE_TOP + 0.065, 0.2), mat("lib_book_a", Color(0.62, 0.16, 0.14)))
		for i in range(3):
			for side in [-1.0, 1.0]:
				var chair: Vector3 = t + Vector3(-1.05 + i * 1.05, 0, side * 0.86)
				model("res://assets/polyhaven_town/models/dining_chair_02/dining_chair_02.gltf", chair, 0.9, 0.0 if side < 0.0 else PI)
				seats.append([chair, 0.0 if side < 0.0 else PI])

func _build_counter(wood: Material, top_wood: Material, crowd: Node3D) -> void:
	var c := COUNTER
	# An L: the long front facing the room, a short return towards the door.
	box(Vector3(2.8, 1.02, 0.12), c + Vector3(0, 0.51, -0.3), wood)
	box(Vector3(2.9, 0.05, 0.42), c + Vector3(0, 1.04, -0.2), top_wood)
	box(Vector3(2.8, 0.04, 0.7), c + Vector3(0, 0.76, 0.05), top_wood)
	box(Vector3(0.12, 1.02, 1.3), c + Vector3(1.4, 0.51, 0.35), wood)
	block(Vector3(2.9, 1.05, 0.8), c + Vector3(0, 0.52, 0.0))
	box(Vector3(2.7, 0.18, 0.02), c + Vector3(0, 0.78, -0.37), mat("counter_band", Color(0.16, 0.3, 0.5)))
	text("MƯỢN · TRẢ SÁCH", c + Vector3(0, 0.78, -0.39), PI, 64, Color(1, 1, 1))
	# The returns box at the door end.
	box(Vector3(0.5, 0.75, 0.45), c + Vector3(1.85, 0.375, -0.2), mat("returns", Color(0.16, 0.3, 0.5)), true)
	box(Vector3(0.36, 0.05, 0.02), c + Vector3(1.85, 0.62, -0.43), mat("slot", Color(0.05, 0.05, 0.06)))
	text("TRẢ SÁCH\nTẠI ĐÂY", c + Vector3(1.85, 0.42, -0.43), PI, 40, Color(1, 1, 1))
	# On the counter: the logbook, a computer, a stamp and returned books.
	model("res://assets/kenney_furniture/computerScreen.glb", c + Vector3(0.6, 0.78, 0.15), 0.42, PI)
	model("res://assets/kenney_furniture/computerKeyboard.glb", c + Vector3(0.6, 0.78, -0.08), 0.03, PI)
	box(Vector3(0.42, 0.04, 0.3), LOGBOOK + Vector3(0, 0.06, 0), mat("logbook", Color(0.2, 0.3, 0.5)))
	box(Vector3(0.4, 0.008, 0.28), LOGBOOK + Vector3(0, 0.084, 0), mat("logbook_page", Color(0.95, 0.94, 0.88)))
	cylinder(0.03, 0.08, c + Vector3(-1.1, 1.1, -0.2), mat("stamp", Color(0.6, 0.1, 0.1)))
	for i in range(4):
		box(Vector3(0.22, 0.045, 0.3), c + Vector3(-0.1, 1.09 + i * 0.047, -0.2), mat("lib_book_%d" % (i % 3), [Color(0.2, 0.45, 0.28), Color(0.85, 0.7, 0.3), Color(0.55, 0.3, 0.55)][i % 3]), false, 0.08 * i)
	var librarian: Node3D = crowd.spawn("Female_Adult_07", c + Vector3(-0.4, 0, 0.75), PI)
	crowd.seat(librarian, c + Vector3(-0.4, 0, 0.75), PI)
	librarian.animation.active = false
	model("res://assets/kenney_furniture/chairDesk.glb", c + Vector3(-0.4, 0, 0.85), 0.95, PI)
	plaque("THƯ VIỆN · MƯỢN TRẢ SÁCH", c + Vector3(0, 2.45, -0.1), PI, Vector2(2.2, 0.36), Color(0.16, 0.3, 0.5), Color(1, 1, 1), 40)
	# Behind her, shelves of books waiting to go back.
	bookcase(Vector3(-27.6, F, 31.6), PI, 4.2, 1.9, 0.38, 4, false, 1080, wood, 0.7)
	logbook_spot = spot(LOGBOOK + Vector3(0, 0.05, 0), "E · Xem sổ mượn sách", Callable(), Vector3(0.9, 0.5, 0.8))

func _build_catalogue() -> void:
	var at := Vector3(-25.65, F, 21.4)
	var grey := mat("terminal", Color(0.85, 0.86, 0.88))
	box(Vector3(0.6, 1.0, 2.2), at + Vector3(0, 0.5, 0), grey, true)
	box(Vector3(0.7, 0.04, 2.3), at + Vector3(0, 1.02, 0), mat("terminal_top", Color(0.3, 0.32, 0.36)))
	for dz in [-0.55, 0.55]:
		model("res://assets/kenney_furniture/computerScreen.glb", at + Vector3(0.05, 1.04, dz), 0.42, -PI / 2)
		model("res://assets/kenney_furniture/computerKeyboard.glb", at + Vector3(-0.2, 1.04, dz), 0.03, -PI / 2)
	plaque("TRA CỨU SÁCH", at + Vector3(0.38, 2.0, 0), -PI / 2, Vector2(1.6, 0.32), Color(0.16, 0.3, 0.5), Color(1, 1, 1), 40)

func _build_new_books(top_wood: Material) -> void:
	var at := Vector3(-29.3, F, 21.6)
	box(Vector3(1.6, 0.05, 0.8), at + Vector3(0, 0.8, 0), top_wood)
	box(Vector3(1.4, 0.78, 0.6), at + Vector3(0, 0.39, 0), mat("display_base", Color(0.3, 0.22, 0.15)), true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in range(8):
		var cover := box(Vector3(0.2, 0.025, 0.28), at + Vector3(-0.6 + (i % 4) * 0.4, 0.84 + (i / 4) * 0.0, -0.18 + (i / 4) * 0.36), mat("new_book_%d" % (i % 5), BOOK_COLOURS[(i * 3) % BOOK_COLOURS.size()]))
		cover.rotation = Vector3(0.25, rng.randf_range(-0.2, 0.2), 0)
	plaque("SÁCH MỚI VỀ", at + Vector3(0, 1.3, -0.35), 0.0, Vector2(1.0, 0.28), Color(0.85, 0.3, 0.25), Color(1, 1, 1), 38)
	box(Vector3(0.04, 0.5, 0.04), at + Vector3(0, 1.05, -0.37), mat("plaque_post", Color(0.2, 0.2, 0.22)))

# A quiet corner by the window: two armchairs, a round table, a lamp and a tall clock.
func _build_corner() -> void:
	var at := Vector3(-35.6, F, 29.6)
	rug(at, Vector2(3.6, 3.3), Color(0.55, 0.25, 0.2), Color(0.85, 0.7, 0.45))
	model("res://assets/polyhaven_house/coffee_table_round_01/coffee_table_round_01_1k.gltf", at, 0.45)
	model("res://assets/polyhaven_house/ArmChair_01/ArmChair_01_1k.gltf", at + Vector3(-1.0, 0, -0.5), 0.95, PI * 0.75)
	model("res://assets/polyhaven_house/ArmChair_01/ArmChair_01_1k.gltf", at + Vector3(1.0, 0, 0.6), 0.95, -PI * 0.25)
	block(Vector3(0.9, 0.9, 0.9), at + Vector3(-1.0, 0.45, -0.5))
	block(Vector3(0.9, 0.9, 0.9), at + Vector3(1.0, 0.45, 0.6))
	model("res://assets/polyhaven_house/vintage_grandfather_clock_01/vintage_grandfather_clock_01_1k.gltf", Vector3(-33.4, F, 31.55), 2.0, PI)
	model("res://assets/polyhaven_town/models/potted_plant_02/potted_plant_02.gltf", Vector3(-37.3, F, 31.3), 1.2)
	model("res://assets/polyhaven_house/book_encyclopedia_set_01/book_encyclopedia_set_01_1k.gltf", at + Vector3(0, 0.45, 0), 0.2, 0.6)

func _build_walls() -> void:
	plaque("THƯ VIỆN TRƯỜNG NEH", Vector3(-31.5, F + 2.95, 8.65), 0.0, Vector2(4.0, 0.42), Color(0.16, 0.3, 0.5), Color(1, 0.95, 0.75), 56)
	# On the east wall: the rules and a reminder to be quiet.
	plaque("NỘI QUY THƯ VIỆN\n\n1. Giữ trật tự\n2. Không ăn uống\n3. Trả sách đúng hạn\n4. Giữ gìn sách", Vector3(-25.18, F + 1.6, 17.8), -PI / 2, Vector2(1.0, 1.3), Color(0.97, 0.95, 0.88), Color(0.15, 0.18, 0.28), 30)
	plaque("XIN GIỮ YÊN LẶNG", Vector3(-25.18, F + 2.2, 27.4), -PI / 2, Vector2(1.4, 0.3), Color(0.85, 0.3, 0.25), Color(1, 1, 1), 36)
	model("res://assets/polyhaven_town/models/potted_plant_02/potted_plant_02.gltf", Vector3(-25.7, F, 23.6), 1.1)

func in_room(at: Vector3) -> bool:
	return ROOM.has_point(Vector2(at.x, at.z)) and at.y > -0.5 and at.y < 3.0
