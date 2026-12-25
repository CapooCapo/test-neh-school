extends Node
# Ngày 2 · Một ngày ở trường (after the walk from home, school_morning.gd), the Ngày 2 flow:
#  - 07:30 Tiết 1: the teacher, the roll call, one question (class_quiz.gd), explained right or
#    wrong, then the seatmate whispers (subtitles, no choice). Wrong answers never lock anything.
#  - 09:00-09:15 giải lao in the corridor: the worried friend at the class door, the vending
#    machine, the notice board, a classmate to talk to.
#  - 09:15 Tiết 2, then the careful friend (data, or homework: SQ01), and at 11:00 the lab
#    teacher's notice about the lab's equipment.
#  - 12:00-13:00 nghỉ trưa: one main activity (canteen and a table to sit at, chess, comics,
#    long jump, the lab's repair, the library) and one short one after it; the group's search for
#    clues does not count against that.
#  - 13:00 Tiết 3 (the teacher calls on Peter), a break in the seat, Tiết 4 (group work).
#  - 16:15: the group talks briefly (go on, check first, or rest); the decision about tonight is
#    taken at the evening meeting in the town (school_evening.gd).
#  - 16:15-17:30 after school: whatever is left, or home.
# Every line is a placeholder until the story is written (data/school_day.json "lines"); the
# flow's parts are played by Ba Rô, Huna, Bơ Tồ and unnamed people ("cast", day_state.gd).
# Choices are kept as flags, kiến thức and relations in the gear (day_state.gd).
const Hud := preload("res://scripts/day/day_hud.gd")
const Item := preload("res://scripts/cement/cement_item.gd")
const Crowd := preload("res://scripts/day/day_crowd.gd")
const Quiz := preload("res://scripts/day/class_quiz.gd")
const DayPhone := preload("res://scripts/day/day_phone.gd")
const Card := preload("res://scripts/day/day_card.gd")
const Circuit := preload("res://scripts/day/circuit_puzzle.gd")
const Props := preload("res://scripts/day/day_props.gd")
const Canteen := preload("res://scripts/day/canteen.gd")
const ClubRoom := preload("res://scripts/day/club_room.gd")
const ClubChess := preload("res://scripts/day/club_chess.gd")
const LongJump := preload("res://scripts/day/long_jump.gd")
const LabRoom := preload("res://scripts/day/lab_room.gd")
const SchoolLife := preload("res://scripts/day/school_life.gd")
const LibraryRoom := preload("res://scripts/day/library_room.gd")
const CameraSystem := preload("res://scripts/cement/camera_system.gd")
const Gear := preload("res://scripts/night_gear.gd")
const State := preload("res://scripts/day/day_state.gd")
const QUESTIONS := "res://data/class_questions.json"
const START := Vector3(1.5, 0.05, 75.0)
# A-103 (tools/build_map.gd, north wing, floor 1): desks in five rows of four, board to the north.
const CLASSROOM := Rect2(7.25, -12.0, 14.5, 18.0)
const CLASS_DOOR := Vector3(14.5, 0.05, 4.6)
const CORRIDOR := Vector3(14.5, 0.05, 7.6)
const COLUMNS := [10.0, 12.3, 16.7, 19.0]
const CHAIR_ROWS := [-7.15, -4.85, -2.55, -0.25, 2.05]
const MY_SEAT := Vector3(16.7, 0.05, -2.55)
# Ba Rô, Huna, Bơ Tồ (day_crowd.gd FRIENDS): Bơ Tồ shares Peter's desk, Huna sits behind.
const FRIEND_SEATS := [Vector3(12.3, 0.05, -2.55), Vector3(16.7, 0.05, -0.25), Vector3(19.0, 0.05, -2.55)]
const CLASSMATES := 11
# Seated, everyone faces the board (north, -Z): a townsperson looks along +Z.
const SEAT_YAW := PI
const SEATED_EYE := 1.18
const TEACHER_AT := Vector3(14.5, 0.05, -9.7)
# Other block A doors the yard's students head for (inside the room, past the door).
const DOORS := [Vector3(-29.5, 0.05, 4.6), Vector3(-14.5, 0.05, 4.6), Vector3(29.5, 0.05, 4.6), Vector3(0.0, 0.05, 6.0)]
const YARD_STUDENTS := 14
# Clue places: the notice board by the main entrance, the library's desk (A-105), the club's
# memory board (A-206, club_room.gd).
const NOTICE := Vector3(5.2, 0.0, 11.6)
# "Chỗ cũ": the group's quiet place on block A's rooftop (tools/build_map.gd build_rooftop), up the
# middle stairs, by the "KHU A / SÂN THƯỢNG" sign.
const OLD_SPOT := Vector3(14.0, 11.85, -7.0)
const LIBRARY_DESK := Vector3(-27.6, 0.0, 28.6)
# The corridor's vending machine, against A-103's front wall west of its door (the lockers are east).
const VENDING := Vector3(11.4, 0.05, 6.48)
# Where a lost library book may lie: at the end of a stack.
const LOST_BOOKS := [Vector3(-36.6, 0.05, 12.7), Vector3(-36.6, 0.05, 15.7), Vector3(-26.6, 0.05, 18.6)]
# Minutes since midnight. Free, a game minute lasts this many real seconds.
const SECONDS_PER_MINUTE := 1.5
const RECESS_SECONDS_PER_MINUTE := 4.0
const BREAK_SECONDS_PER_MINUTE := 2.0
const AFTER_SECONDS_PER_MINUTE := 2.0
const START_MINUTE := 390.0
# The day's timetable (the Ngày 2 flow): four periods round a break, lunch and another break.
const PERIODS := [
	{"start": 450.0, "end": 540.0},
	{"start": 555.0, "end": 660.0},
	{"start": 780.0, "end": 870.0},
	{"start": 885.0, "end": 975.0}]
const MORNING := 450.0
const RECESS := 540.0
const RECESS_ENDS := 555.0
const LATE_MORNING := 660.0
const NOON := 720.0
# A main lunch activity takes most of the hour: done, the clock stands at least here.
const LUNCH_MAIN_ENDS := 760.0
const AFTERNOON := 780.0
const AFTERNOON_LESSON := 780.0
const AFTERNOON_RECESS := 870.0
const AFTERNOON_ENDS := 975.0
const SCHOOL_OUT := 1050.0
const EVENING := 1050.0
# One theory question a session: Tiết 1 in the morning, Tiết 3 in the afternoon. The teacher calls
# on Peter, asks the subject's question (its `big` list) and explains it, right or wrong.
const ASK_PERIODS := [0, 2]
const QUESTIONS_PER_PERIOD := 1
# Knowledge for the question answered right on his own (with a hint: 1); joining Tiết 4's group work: 1.
const BIG_KNOWLEDGE := 3
const GROUP_KNOWLEDGE := 1
# Homework is one big question too, explained whatever the answer.
const HOMEWORK_QUESTIONS := 1
const HOMEWORK_PAY := 5
const LAB_PAY := 5
# Long jump: a competition's best from here earns the contractor's praise, from the lower mark a
# friend's praise.
const JUMP_GOOD := 4.5
const JUMP_FAIR := 3.5
# The lab's wiring, in the order of the drawing: from the supply's + terminal round to its −.
const WIRING := ["Công tắc", "Đèn 1", "Đèn 2", "Điện trở R3", "Ampe kế", "Cực − của nguồn"]
const PARTS := ["Nguồn điện", "Điện trở", "Dây dẫn", "Công tắc", "Thiết bị đo"]
const COMIC_PANELS := 5
enum Step {WALK, SIT, LESSON, RECESS, BREAK, BACK, DISCUSS, AFTER, DONE}
const PLACEHOLDER := State.PLACEHOLDER
var world: Node3D
var hud: Control
var crowd: Crowd
var quiz: Quiz
var card: Card
var circuit: Circuit
var props: Props
var canteen: Canteen
var club: ClubRoom
var chess: ClubChess
var jump: LongJump
var seat_item: Node3D
var friends_spot: Node3D
var door_spot: Node3D
var vending_spot: Node3D
var chatter_spot: Node3D
var notice_spot: Node3D
var library_spot: Node3D
var librarian_spot: Node3D
var lost_book_spot: Node3D
var lab_teacher_spot: Node3D
var lab: LabRoom
var life: SchoolLife
var library: LibraryRoom
var cameras: CameraSystem
var guard: Node3D
var bell: AudioStreamPlayer
# The seatmate's whispering (assets/audio/whisper, CC0): one syllable after another while his
# subtitle types out.
var whisper: AudioStreamPlayer
const WHISPERS := [preload("res://assets/audio/whisper/whisper_1.ogg"), preload("res://assets/audio/whisper/whisper_2.ogg"),
	preload("res://assets/audio/whisper/whisper_3.ogg"), preload("res://assets/audio/whisper/whisper_4.ogg")]
const WHISPER_DB := -15.0
var cover: ColorRect
var cover_text: Label
var rng := RandomNumberGenerator.new()
var step := Step.WALK
var minute := START_MINUTE
# 0-3: the period now or next; session 0: morning, 1: afternoon.
var period := 0
var session := 0
var subjects: Array = []
var right := 0
var asked := 0
var seated := false
var late_rung := false
var recess_rung := false
var busy := false
var sun_ambient := 0.0
var bank: Array = []
var story := {}
var gear := {}
var day_number := 2
# What the breaks have been spent on.
var searching := false
var found: Array = []
var ate := false
var lunch_main := ""
var lunch_extra := false
var homework_done := false
var lab_done := false
var lab_stage := ""
var lab_fault := ""
var lab_checked: Array = []
var comics_read := false
var signed_up := false
var jump_mode := ""
var quiz_mode := "lesson"
var homework_subject := {}
var group_choice := ""
var phone: DayPhone
# After class: "" not asked yet, "asked" (waiting in the chat), "met" (said Ok, up on the rooftop), "no".
var hangout := ""
var plan := ""

func setup(school: Node3D, seed_value := 0) -> void:
	world = school
	name = "SchoolDay"
	process_priority = 2
	rng.seed = seed_value if seed_value != 0 else randi()
	world.progression.bypass_for_test()
	world.progression.free_roam = true
	world.player.chalk = 0
	world.player.inventory.assign(["", "", "", "", "", ""])
	world.player.selected_slot = 0
	world.player.global_position = START
	world.player.rotation.y = 0.0
	world.player.camera.rotation = Vector3.ZERO
	_daylight()
	_put_away_night_pickups()
	gear = Gear.read()
	day_number = int(gear.get("school_day", 2))
	story = load_story()
	hud = Hud.new()
	world.get_node("HUD").get_child(0).add_child(hud)
	hud.setup(world)
	hud.day = self
	hud.guard_line.hide()
	quiz = Quiz.new()
	world.get_node("HUD").get_child(0).add_child(quiz)
	quiz.setup()
	quiz.rng.seed = rng.randi()
	quiz.answered.connect(_on_quiz_answered)
	card = Card.new()
	world.get_node("HUD").get_child(0).add_child(card)
	card.setup()
	circuit = Circuit.new()
	world.get_node("HUD").get_child(0).add_child(circuit)
	circuit.setup()
	circuit.rng.seed = rng.randi()
	circuit.missed.connect(func() -> void: add_minutes(2.0))
	_build_cover()
	bell = AudioStreamPlayer.new()
	bell.stream = preload("res://assets/audio/school_bell.wav")
	bell.volume_db = -6.0
	add_child(bell)
	whisper = AudioStreamPlayer.new()
	whisper.volume_db = WHISPER_DB
	add_child(whisper)
	# From the town (school_morning.gd): the time Peter came through the gate.
	minute = float(world.get_tree().get_meta("school_day_minute", START_MINUTE))
	world.get_tree().remove_meta("school_day_minute")
	bank = load_bank()
	subjects = todays_subjects()
	phone = DayPhone.new()
	add_child(phone)
	phone.setup(self, preload("res://scripts/day/school_morning.gd").messages(story))
	phone.answered.connect(_on_answered)
	homework_done = State.has(gear, "homework_completed")
	lab_done = State.has(gear, "circuit_repair_completed")
	crowd = Crowd.new()
	world.add_child(crowd)
	crowd.setup(world, rng.randi())
	_build_seat()
	_build_break_places()
	# The navigation map answers path queries only after its first sync.
	await world.get_tree().physics_frame
	await world.get_tree().physics_frame
	crowd.fill_yard(YARD_STUDENTS, DOORS)
	crowd.add_friends(START, world.player)
	crowd.walk_friends_to(FRIEND_SEATS, SEAT_YAW)
	crowd.fill_class(class_seats(), SEAT_YAW)
	life.set_mode("class")
	hud.show_tip("%s · Ngày %d · Tới lớp A-103 trước khi trống vào lớp (%s)" % [clock_text(), day_number, clock_of(MORNING)], 5.0)
	world.progression.subtitle(who("worried"), line("arrive_school", "chào buổi sáng ở cổng, rủ vào lớp"), 3.5)

# The day as the phone's calendar shows it (phone_schedule.gd), from the clock above.
static func schedule_items(day_subjects: Array) -> Array:
	var title := func(i: int) -> String: return "Tiết %d · %s" % [i + 1, day_subjects[i].title if i < day_subjects.size() else "?"]
	return [
		{"start": PERIODS[0].start, "end": PERIODS[0].end, "title": title.call(0), "place": "Lớp A-103", "kind": "lesson"},
		{"start": RECESS, "end": RECESS_ENDS, "title": "Giải lao", "place": "Hành lang · sân trường", "kind": "break"},
		{"start": PERIODS[1].start, "end": PERIODS[1].end, "title": title.call(1), "place": "Lớp A-103", "kind": "lesson"},
		{"start": LATE_MORNING, "end": NOON, "title": "Hoạt động", "place": "Phòng thí nghiệm A-204", "kind": "activity"},
		{"start": NOON, "end": AFTERNOON, "title": "Nghỉ trưa", "place": "Căn-tin A-108 · thư viện · câu lạc bộ", "kind": "lunch"},
		{"start": PERIODS[2].start, "end": PERIODS[2].end, "title": title.call(2), "place": "Lớp A-103", "kind": "lesson"},
		{"start": AFTERNOON_RECESS, "end": PERIODS[3].start, "title": "Nghỉ giữa giờ", "place": "", "kind": "break"},
		{"start": PERIODS[3].start, "end": PERIODS[3].end, "title": title.call(3), "place": "Lớp A-103", "kind": "lesson"},
		{"start": AFTERNOON_ENDS, "end": SCHOOL_OUT, "title": "Câu lạc bộ · tan học", "place": "Sân trường · xe buýt đưa đón ở cổng", "kind": "club"}]

static func load_bank() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(QUESTIONS))
	return parsed.subjects if parsed is Dictionary else []

static func load_story() -> Dictionary:
	return State.load_story()

static func pick_subjects(from: Array, count: int, random: RandomNumberGenerator) -> Array:
	var pool := from.duplicate()
	var chosen := []
	while chosen.size() < count and not pool.is_empty():
		chosen.append(pool.pop_at(random.randi_range(0, pool.size() - 1)))
	return chosen

# The four subjects picked at home this morning (school_morning.gd), or four new ones.
func todays_subjects() -> Array:
	var chosen := []
	for id in gear.get("today_subjects", []):
		for subject in bank:
			if subject.id == id:
				chosen.append(subject)
	if chosen.size() < PERIODS.size():
		chosen = pick_subjects(bank, PERIODS.size(), rng)
	return chosen

# The big question(s) for a period or homework, none asked twice in a day; a subject without any
# falls back to its small questions.
var big_asked: Array = []
func pick_big(subject: Dictionary, count: int) -> Array:
	var all: Array = subject.get("big", [])
	if all.is_empty():
		return pick_questions(subject, count)
	var pool: Array = all.filter(func(item: Dictionary) -> bool: return not big_asked.has(item.q))
	if pool.size() < count:
		pool = all.duplicate()
	var chosen := []
	while chosen.size() < count and not pool.is_empty():
		var item: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		big_asked.append(item.q)
		chosen.append(item)
	return chosen

# The teacher talks while explaining a period's answer.
func _on_quiz_answered(_ok: bool) -> void:
	if quiz_mode == "lesson" and is_instance_valid(crowd.teacher):
		crowd.teacher.play("talk")

func pick_questions(subject: Dictionary, count: int) -> Array:
	var pool: Array = subject.questions.duplicate()
	var chosen := []
	while chosen.size() < count and not pool.is_empty():
		chosen.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return chosen

func line(key: String, about: String) -> String:
	return State.line(story, key, about)

func who(part: String) -> String:
	return State.who(story, part)

# Every chair of A-103 but Peter's and his friends', in random order, as many as CLASSMATES.
func class_seats() -> Array:
	var free := []
	for z in CHAIR_ROWS:
		for x in COLUMNS:
			var chair := Vector3(x, 0.05, z)
			if chair.distance_to(MY_SEAT) > 0.1 and FRIEND_SEATS.all(func(f: Vector3) -> bool: return f.distance_to(chair) > 0.1):
				free.append(chair)
	var chosen := []
	while chosen.size() < CLASSMATES and not free.is_empty():
		chosen.append(free.pop_at(rng.randi_range(0, free.size() - 1)))
	return chosen

# The school is built for the night: the moon turns into the sun (opening_cinematic.gd).
# The nights' pickups (torch batteries, medicine, chalk) and the escape gate have no place by day.
func _put_away_night_pickups() -> void:
	var survival: Node = world.get("survival")
	if survival == null:
		return
	var things: Array = survival.items.duplicate()
	if survival.gate != null:
		things.append(survival.gate)
	for thing in things:
		if not is_instance_valid(thing):
			continue
		thing.hide()
		thing.process_mode = Node.PROCESS_MODE_DISABLED
		for area: Area3D in thing.find_children("*", "Area3D", true, false):
			area.collision_layer = 0
			area.collision_mask = 0
		if thing is CollisionObject3D:
			thing.collision_layer = 0

func _daylight() -> void:
	var environment: Environment = world.normal_environment
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.32, 0.55, 0.82)
	sky.sky_horizon_color = Color(0.72, 0.8, 0.86)
	environment.sky.sky_material = sky
	environment.ambient_light_color = Color(0.78, 0.83, 0.88)
	environment.fog_light_color = Color(0.5, 0.58, 0.66)
	var sun: DirectionalLight3D = world.get_node("Atmosphere/Moonlight")
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.global_basis = Basis.from_euler(Vector3(-0.75, 2.4, 0))
	# Brighter than the opening's yard: by day the rooms are lit by the windows too.
	sun_ambient = world.progression.window_lure.normal_ambient * 2.6

func _build_seat() -> void:
	seat_item = Item.new()
	seat_item.size = Vector3(0.8, 1.1, 0.8)
	seat_item.prompt = "E · Ngồi vào chỗ của bạn"
	seat_item.on_use = sit
	world.add_child(seat_item)
	seat_item.global_position = MY_SEAT + Vector3(0, 0.6, 0)

# Everything the day offers, built up front so the school is the same all day.
func _build_break_places() -> void:
	props = Props.new()
	props.name = "DayPlaces"
	props.world = world
	world.add_child(props)
	canteen = Canteen.new()
	world.add_child(canteen)
	canteen.setup(world, crowd)
	canteen.counter_spot.on_use = open_menu
	canteen.helper_spot.on_use = ask_homework.bind("classmate")
	club = ClubRoom.new()
	world.add_child(club)
	club.setup(world, crowd)
	chess = ClubChess.new()
	world.add_child(chess)
	chess.setup(self, club.chess_table, ClubRoom.FLOOR)
	club.chess_spot.on_use = play_chess
	club.comics_spot.prompt = "E · Nói chuyện với %s" % who("artist").to_lower()
	club.comics_spot.on_use = meet_artist
	club.signup_spot.prompt = "E · Câu lạc bộ nhảy xa"
	club.signup_spot.on_use = sign_up
	club.memory_spot.on_use = take_clue.bind("club")
	jump = LongJump.new()
	world.add_child(jump)
	jump.setup(world)
	jump.best = float(gear.get("long_jump_best", 0.0))
	jump.start_spot.on_use = start_jump
	jump.jumped.connect(_on_jumped)
	_build_notice()
	_build_library_desk()
	_build_lab()
	_build_corridor()
	life = SchoolLife.new()
	world.add_child(life)
	life.setup(world, crowd, {204: lab.stools, 105: library.seats})
	preload("res://scripts/day/classroom_decor.gd").new().setup(world, life)
	friends_spot = props.spot(CORRIDOR + Vector3(0, 1.0, 0), "E · Nói chuyện với nhóm bạn", talk_friends, Vector3(4.2, 2.0, 1.6))
	for place in [friends_spot, door_spot, chatter_spot, library_spot]:
		place.set_available(false)

func _build_notice() -> void:
	var cork := props.mat("notice_cork", Color(0.62, 0.45, 0.28))
	var post := props.mat("notice_post", Color(0.25, 0.25, 0.27), 0.0, 0.5)
	for side in [-0.75, 0.75]:
		props.box(Vector3(0.07, 1.9, 0.07), NOTICE + Vector3(side, 0.95, 0), post)
	props.box(Vector3(1.6, 1.0, 0.05), NOTICE + Vector3(0, 1.45, 0), cork, true)
	for i in range(6):
		props.box(Vector3(0.3, 0.38, 0.01), NOTICE + Vector3(-0.55 + (i % 3) * 0.55, 1.68 - (i / 3) * 0.45, 0.03), props.mat("notice_paper%d" % (i % 3), [Color(0.96, 0.95, 0.9), Color(0.95, 0.9, 0.7), Color(0.85, 0.92, 0.95)][i % 3]))
	props.text("BẢNG TIN", NOTICE + Vector3(0, 2.05, 0.03), 0.0, 48, Color(0.95, 0.9, 0.7))
	notice_spot = props.spot(NOTICE + Vector3(0, 1.45, 0.3), "E · Xem bảng tin", read_notice, Vector3(1.6, 1.0, 0.5))

# The corridor at the breaks: the vending machine, the worried friend by the class door, a
# classmate to talk to.
func _build_corridor() -> void:
	var body := props.mat("vending_body", Color(0.72, 0.12, 0.14), 0.0, 0.3)
	var glass := props.mat("vending_glass", Color(0.12, 0.2, 0.26), 0.0, 0.6)
	var panel := props.mat("vending_panel", Color(0.16, 0.16, 0.18))
	props.box(Vector3(0.9, 1.85, 0.7), VENDING + Vector3(0, 0.925, 0), body, true)
	# The window (front, +Z) with rows of cans in it, the coin panel beside it, the tray below.
	props.box(Vector3(0.56, 1.1, 0.02), VENDING + Vector3(-0.1, 1.15, 0.355), glass)
	for row in range(4):
		for col in range(3):
			props.box(Vector3(0.11, 0.19, 0.02), VENDING + Vector3(-0.27 + col * 0.17, 0.75 + row * 0.26, 0.37), props.mat("can%d" % ((row + col) % 3), [Color(0.2, 0.5, 0.85), Color(0.95, 0.75, 0.2), Color(0.25, 0.7, 0.35)][(row + col) % 3], 0.3))
	props.box(Vector3(0.16, 0.5, 0.02), VENDING + Vector3(0.3, 1.2, 0.355), panel)
	props.box(Vector3(0.06, 0.03, 0.02), VENDING + Vector3(0.3, 1.32, 0.37), props.mat("vending_slot", Color(0.85, 0.75, 0.3), 0.4))
	props.box(Vector3(0.6, 0.18, 0.02), VENDING + Vector3(-0.05, 0.3, 0.355), panel)
	props.text("NƯỚC GIẢI KHÁT", VENDING + Vector3(0, 1.78, 0.37), 0.0, 40, Color(1, 1, 1))
	vending_spot = props.spot(VENDING + Vector3(0, 1.0, 0.6), "E · Mua nước ở máy bán nước", use_vending, Vector3(1.0, 1.4, 0.6))
	door_spot = props.spot(CLASS_DOOR + Vector3(1.3, 1.0, 1.6), "E · Nói chuyện với %s" % who("worried"), talk_worried, Vector3(0.9, 1.6, 0.9))
	chatter_spot = props.spot(CORRIDOR + Vector3(-5.5, 1.0, 0.4), "E · Nói chuyện với bạn cùng lớp", talk_classmate, Vector3(0.9, 1.6, 0.9))

func _build_library_desk() -> void:
	library = LibraryRoom.new()
	world.add_child(library)
	library.setup(world, crowd)
	library_spot = library.logbook_spot
	library_spot.on_use = take_clue.bind("library")
	librarian_spot = props.spot(LibraryRoom.COUNTER + Vector3(0.7, 1.1, 0.0), "E · Hỏi %s" % who("librarian").to_lower(), use_library, Vector3(0.8, 1.0, 1.4))
	_build_guard_room()
	_build_school_bus()

# The school's shuttle bus (the town's, town_shuttle.gd) waits in the street outside the main gate,
# its door towards the gate. After school students queue inside the gate; E there rides it home to
# Hẻm 31.
const SCHOOL_BUS := Vector3(-5.5, -0.03, 80.6)
const BUS_GATE := Vector3(0.0, 0.05, 76.6)
var bus_queue: Array[Node3D] = []

func _build_school_bus() -> void:
	var bus: Node3D = load("res://assets/vehicles/town_bus/town_bus.glb").instantiate()
	world.add_child(bus)
	bus.global_position = SCHOOL_BUS
	bus.rotation.y = -PI * 0.5
	var solid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 3.2, 11.0)
	shape.shape = box
	shape.position = Vector3(0, 1.6, 0)
	solid.add_child(shape)
	bus.add_child(solid)
	props.spot(BUS_GATE + Vector3(0, 1.0, 0), "E · Ra cổng lên xe buýt về Bến Trầu", ride_bus, Vector3(3.0, 1.8, 1.2))

func ride_bus() -> void:
	if step != Step.AFTER:
		hud.show_tip("Xe buýt đưa đón chạy sau giờ tan học (%s)" % clock_of(AFTERNOON_ENDS), 3.0)
		return
	world.get_tree().set_meta("school_evening_bus", true)
	go_home("%s · Xe buýt đưa đón\nVề Bến Trầu")

# After school: students waiting at the bus door.
func _queue_at_bus() -> void:
	for i in range(6):
		var body: Node3D = crowd.spawn(Crowd.STUDENT_LOOKS[(i * 3) % Crowd.STUDENT_LOOKS.size()], BUS_GATE + Vector3(-1.2 + 0.15 * (i % 2), 0, -0.8 - i * 0.75), 0.0)
		body.play("idle" if i % 2 else "talk")
		bus_queue.append(body)

# The camera room in A-106, the same as on Night 2 (camera_system.gd, by day only the room, the
# cameras and their screens), with the guard on duty at the screens.
func _build_guard_room() -> void:
	cameras = CameraSystem.new()
	world.add_child(cameras)
	cameras.setup_day(world)
	var chair: Vector3 = CameraSystem.SEAT + Vector3(0, 0, 0.12)
	guard = crowd.spawn("Male_Adult_14", chair, PI)
	crowd.seat(guard, chair, PI)
	guard.animation.active = false
	props.spot(CameraSystem.SEAT + Vector3(0, 1.0, 0.2), "E · Chào bác bảo vệ", func() -> void:
		world.progression.subtitle("Bác bảo vệ", line("guard_hello", "bác bảo vệ trực camera chào lại, nhắc đừng chạy ngoài hành lang"), 3.5), Vector3(0.9, 1.2, 0.9))

func _build_lab() -> void:
	lab = LabRoom.new()
	world.add_child(lab)
	lab.setup(world, crowd)
	lab.task_spot.prompt = "E · Bài thực hành sửa mạch điện"
	lab.task_spot.on_use = ask_lab
	var teacher_at := LabRoom.TASK + Vector3(2.0, 0, 0)
	crowd.spawn("Female_Adult_05", teacher_at, -PI * 0.5)
	lab_teacher_spot = props.spot(teacher_at + Vector3(0, 1.0, 0), "E · Nói chuyện với %s" % who("lab_teacher").to_lower(), ask_lab, Vector3(0.9, 1.6, 0.9))

func _build_cover() -> void:
	cover = ColorRect.new()
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.color = Color(0.015, 0.016, 0.02, 0)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.get_node("HUD").get_child(0).add_child(cover)
	# The bell's card, lettered as the town's place-and-time banner (town_hud.gd).
	cover_text = Label.new()
	cover_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cover_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover_text.add_theme_font_size_override("font_size", 40)
	cover_text.add_theme_color_override("font_color", Color(0.98, 0.95, 0.86))
	cover_text.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	cover_text.add_theme_constant_override("outline_size", 5)
	cover_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preload("res://scripts/horror_type.gd").title(cover_text)
	cover_text.modulate.a = 0
	cover.add_child(cover_text)

# Black, `text` on it, `under` run while it is dark, then back.
func _cut(text: String, under: Callable, hold := 1.4) -> void:
	busy = true
	cover_text.text = text
	var tween := create_tween()
	tween.tween_property(cover, "color:a", 1.0, 0.5)
	tween.parallel().tween_property(cover_text, "modulate:a", 1.0, 0.5)
	tween.tween_callback(under)
	tween.tween_interval(hold)
	tween.tween_property(cover, "color:a", 0.0, 0.6)
	tween.parallel().tween_property(cover_text, "modulate:a", 0.0, 0.6)
	tween.tween_callback(func() -> void: busy = false)

func _wait(seconds: float) -> void:
	await world.get_tree().create_timer(seconds).timeout

# A card and the index chosen.
func ask(title: String, text: String, options: Array, note := "") -> int:
	card.open(title, text, options, note)
	return await card.chosen

static func clock_of(at: float) -> String:
	var whole := posmod(int(floor(at)), 1440)
	return "%02d:%02d" % [whole / 60, whole % 60]

func clock_text() -> String:
	return clock_of(minute)

func add_minutes(amount: float) -> void:
	minute += amount

func in_classroom(at: Vector3) -> bool:
	return CLASSROOM.has_point(Vector2(at.x, at.z)) and absf(at.y) < 2.0

func _process(delta: float) -> void:
	# After classroom_lure.gd, which puts the night's levels back every frame.
	var sun: DirectionalLight3D = world.get_node("Atmosphere/Moonlight")
	sun.light_energy = 1.5
	world.normal_environment.ambient_light_energy = sun_ambient
	if not world.simulation_active() or busy:
		return
	match step:
		Step.WALK, Step.SIT:
			if minute < MORNING:
				minute = minf(MORNING, minute + delta / SECONDS_PER_MINUTE)
				if minute >= MORNING and not late_rung:
					late_rung = true
					bell.play()
					hud.show_tip("Trống vào lớp rồi · nhanh lên!", 4.0)
			if step == Step.WALK and in_classroom(world.player.global_position):
				step = Step.SIT
		Step.RECESS:
			minute = minf(RECESS_ENDS, minute + delta / RECESS_SECONDS_PER_MINUTE)
			if minute >= RECESS_ENDS and not recess_rung:
				recess_rung = true
				bell.play()
				hud.show_tip("%s · trống vào tiết 2 · về chỗ ngồi" % clock_of(RECESS_ENDS), 4.0)
		Step.BREAK:
			minute = minf(AFTERNOON, minute + delta / BREAK_SECONDS_PER_MINUTE)
			if minute >= AFTERNOON:
				_call_back()
		Step.AFTER:
			minute = minf(SCHOOL_OUT, minute + delta / AFTER_SECONDS_PER_MINUTE)
			if minute >= SCHOOL_OUT and not ui_open():
				go_home()
	hud.show_goal(goal(), hint(), target())

func goal() -> String:
	match step:
		Step.WALK: return "Tới lớp A-103 cùng các bạn"
		Step.SIT: return "Ngồi vào chỗ của bạn"
		Step.LESSON: return "Tiết %d · %s" % [period + 1, subjects[period].title]
		Step.RECESS:
			if minute >= RECESS_ENDS: return "Vào tiết 2 · về chỗ ngồi ở A-103"
			return "Giải lao · %s đứng ở cửa lớp" % who("worried")
		Step.BREAK:
			if searching and found.size() < clue_count(): return "Cùng các bạn tìm manh mối về %s (%d/%d)" % [who("missing"), found.size(), clue_count()]
			return "Giờ nghỉ trưa · tự do tới 13:00"
		Step.BACK: return "Vào học buổi chiều · về chỗ ngồi ở A-103"
		Step.DISCUSS: return "Nhóm bàn nhanh ở chỗ cũ"
		Step.AFTER:
			if hangout == "asked": return "Sau giờ học · nhóm nhắn tin (Tab mở điện thoại)"
			return "Sau giờ học · tự do tới %s" % clock_of(SCHOOL_OUT)
	return "Tan học"

func hint() -> String:
	match step:
		Step.WALK: return "Dãy A, tầng 1 · lớp thứ ba từ trái sang" + (" · trễ giờ rồi!" if minute >= MORNING else " · trống vào lớp lúc %s" % clock_of(MORNING))
		Step.SIT: return "Ghế giữa, hàng thứ ba · E để ngồi"
		Step.LESSON: return ("Trả lời câu hỏi của %s · 1–4 chọn đáp án" if period in ASK_PERIODS else "Nghe %s giảng bài") % subjects[period].teacher.to_lower()
		Step.RECESS: return "Tới %s · tự do · máy bán nước, bảng tin, bạn bè ở hành lang · Tab điện thoại" % clock_of(RECESS_ENDS)
		Step.BREAK:
			var extra := []
			if lunch_main == "":
				extra.append("một việc chính: căn-tin A-108, CLB A-206, nhảy xa, lab A-204, thư viện A-105")
			elif not lunch_extra:
				extra.append("đã xong %s · còn kịp một việc ngắn" % lunch_main)
			else:
				extra.append("sắp vào học")
			return "Tự do tới 13:00 · " + " · ".join(extra) + " · %d$" % int(gear.money)
		Step.BACK: return "Trống đã đánh · E ở ghế của bạn để vào tiết"
		Step.AFTER:
			return "Tới %s · câu lạc bộ, thư viện, lab · xe buýt ở cổng trường · Tab điện thoại" % clock_of(SCHOOL_OUT)
	return ""

func clue_count() -> int:
	return story.get("clues", []).size()

func clue_place(id: String) -> Vector3:
	match id:
		"notice": return NOTICE + Vector3(0, 1.4, 0)
		"library": return LibraryRoom.LOGBOOK
		"club": return ClubRoom.MEMORY
	return Vector3.INF

# Where each activity is, for the marker.
func place_of(activity: String) -> Vector3:
	match activity:
		"Căn-tin": return canteen.counter_spot.global_position
		"Câu lạc bộ cờ vua": return club.chess_spot.global_position
		"Câu lạc bộ truyện tranh": return club.comics_spot.global_position
		"Câu lạc bộ nhảy xa": return club.signup_spot.global_position if not signed_up else jump.start_spot.global_position
		"Phòng thí nghiệm": return lab.task_spot.global_position
		"Thư viện", "Tìm tài liệu": return librarian_spot.global_position
		"Làm bài tập": return librarian_spot.global_position
		"Thăm câu lạc bộ": return club.chess_spot.global_position
		"Gặp bạn bè", "Về nhà": return CORRIDOR + Vector3.UP * 1.6
	return Vector3.INF

func target() -> Vector3:
	match step:
		Step.WALK: return CLASS_DOOR + Vector3.UP * 1.6
		Step.SIT, Step.BACK: return MY_SEAT + Vector3.UP * 0.9
		Step.RECESS:
			if minute >= RECESS_ENDS or State.has(gear, "recess_talked_%d" % day_number): return MY_SEAT + Vector3.UP * 0.9
			return door_spot.global_position
		Step.BREAK:
			if not searching:
				return Vector3.INF
			var feet: Vector3 = world.player.global_position
			var best := Vector3.INF
			for clue in story.get("clues", []):
				if found.has(clue.id): continue
				var at := clue_place(clue.id)
				if best == Vector3.INF or feet.distance_to(at) < feet.distance_to(best):
					best = at
			return best
		Step.AFTER:
			return Vector3.INF
	return Vector3.INF

func ui_open() -> bool:
	return quiz.is_open() or card.is_open() or circuit.is_open() or chess.is_open()

func locks_player() -> bool:
	return seated or busy or (phone != null and phone.is_open())

func hear(_at: Vector3, _radius: float, _source: String) -> void:
	pass

func _save_gear() -> void:
	Gear.write(gear)

# --- Class ---

func sit() -> void:
	if seated or not step in [Step.WALK, Step.SIT, Step.RECESS, Step.BREAK, Step.BACK]:
		return
	var first := 0
	if step == Step.RECESS:
		first = 1
	elif step == Step.BREAK:
		# Back early: the rest of the break is skipped.
		_call_back()
		first = 2
	elif step == Step.BACK:
		first = 2
	seated = true
	step = Step.LESSON
	for place in [seat_item, friends_spot, door_spot, chatter_spot]:
		place.set_available(false)
	_hold_in_seat()
	_run_period(first)

func _hold_in_seat() -> void:
	var player: CharacterBody3D = world.player
	player.velocity = Vector3.ZERO
	player.global_position = MY_SEAT
	player.rotation.y = 0.0
	player.camera.position.y = SEATED_EYE
	player.camera.rotation = Vector3(-0.05, 0, 0)

# One period: the bell, the teacher, the questions, then what comes after it.
func _run_period(index: int) -> void:
	period = index
	session = 0 if index < 2 else 1
	var subject: Dictionary = subjects[index]
	var start: float = maxf(minute, PERIODS[index].start)
	_cut("%s · Tiết %d\n%s" % [clock_of(start), index + 1, subject.title], _start_period.bind(subject, start))
	await _wait(3.6)
	if not is_instance_valid(quiz):
		return
	if index in ASK_PERIODS:
		await _ask_question(subject)
	elif index == 3:
		await _group_work(subject)
	else:
		world.progression.subtitle(subject.teacher, line("lecture", "%s giảng bài, cả lớp chép bài" % subject.teacher.to_lower()), 4.0)
		await _wait(4.2)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(crowd.teacher):
		crowd.teacher.play("idle")
	await _wait(2.2)
	match index:
		0:
			await _seatmate_whisper()
			_cut("%s · Giải lao" % clock_of(RECESS), _start_recess, 1.2)
		1:
			await _careful_talk()
			_cut("%s · Hoạt động cuối buổi sáng" % clock_of(LATE_MORNING), func() -> void: minute = LATE_MORNING, 1.0)
			await _wait(2.4)
			await _late_morning()
			_cut("%s · Tan học buổi sáng\n%s · Nghỉ trưa" % [clock_of(NOON - 5), clock_of(NOON)], _start_break, 1.6)
		2:
			_cut("%s · Giải lao" % clock_of(AFTERNOON_RECESS), func() -> void: minute = AFTERNOON_RECESS, 1.0)
			await _wait(2.4)
			await _afternoon_break()
			_run_period(3)
		3:
			_cut("%s · Tan học" % clock_of(AFTERNOON_ENDS), _start_discussion, 1.6)

func _start_period(subject: Dictionary, start: float) -> void:
	minute = start
	if crowd.classmates.is_empty():
		crowd.fill_class(class_seats(), SEAT_YAW)
		for i in range(crowd.friends.size()):
			crowd.stop(crowd.friends[i])
			crowd.seat(crowd.friends[i], FRIEND_SEATS[i], SEAT_YAW)
	life.set_mode("class")
	var teacher: Node3D = crowd.set_teacher(subject.look, TEACHER_AT, 0.0)
	teacher.play("talk")
	bell.play()
	world.progression.subtitle(subject.teacher, "Cả lớp đứng · điểm danh. " + str(subject.intro), 3.0)

# Tiết 1's end: the seatmate whispers across the desk, nothing to pick. What he saw of the missing
# student comes only once the group's messages were read; otherwise the lesson.
const WHISPER_SECONDS := 3.2
func _seatmate_whisper() -> void:
	var mate := "%s (thì thầm)" % who("seatmate")
	var lines: Array = [line("seatmate_open", "bạn cùng bàn quay sang nói chuyện sau tiết học")]
	if State.has(gear, "day2_phone_checked"):
		lines.append(line("seatmate_missing", "bạn cùng bàn kể điều mình biết về %s" % who("missing")))
		State.mark(gear, "asked_seatmate_about_missing")
		_save_gear()
	else:
		lines.append(line("seatmate_lesson", "bạn cùng bàn bàn về bài vừa học"))
	for text: String in lines:
		world.progression.subtitle(mate, text, WHISPER_SECONDS)
		var typing: float = text.length() / world.progression.TYPE_SPEED
		_whisper_while(typing + 0.4)
		await _wait(WHISPER_SECONDS + typing)

# Whispered syllables, a little apart and never quite the same, for `seconds`.
var whispering := false
func _whisper_while(seconds: float) -> void:
	whispering = true
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until and is_instance_valid(whisper) and whisper.is_inside_tree():
		whisper.stream = WHISPERS[rng.randi() % WHISPERS.size()]
		whisper.pitch_scale = rng.randf_range(0.88, 1.12)
		whisper.play()
		await _wait(rng.randf_range(0.13, 0.24))
	whispering = false

# Tiết 2's end: the careful friend about the equipment's data, or a homework of hers (SQ01).
func _careful_talk() -> void:
	var friend := who("careful")
	var homework_open := State.has(gear, "homework_open")
	var picked := await ask(friend, line("careful_open", "%s quay xuống bàn Peter sau tiết 2" % friend), [
		"Hỏi %s về dữ liệu thiết bị" % friend,
		"Hỏi về bài tập" + (" (đã nhận)" if homework_open else ""),
		"Kết thúc"])
	match picked:
		0:
			State.mark(gear, "asked_careful_about_data")
			State.relate(gear, "careful")
			State.note(gear, "equipment_numbers", "Số liệu thiết bị không khớp", line("careful_data", "%s từng thấy vài số liệu thiết bị không khớp, chưa nói hết" % friend), false)
			await ask(friend, line("careful_data", "%s từng thấy vài số liệu thiết bị không khớp, chưa nói hết" % friend), ["Để trưa hỏi tiếp"], "Ghi vào sổ · chưa xác minh")
		1:
			if not homework_open:
				State.mark(gear, "homework_open")
				_pick_homework()
				await ask("Nhiệm vụ phụ · Bài tập của %s" % friend, "%s\n\nBài tập môn %s, một câu lý thuyết. Làm ở thư viện vào giờ trưa hoặc sau giờ học." % [line("careful_homework", "%s nhờ làm giúp một bài tập" % friend), homework_subject.title], ["Nhận"])
	_save_gear()

func _pick_homework() -> void:
	var taught: Array = subjects.map(func(s: Dictionary) -> String: return s.id)
	var pool: Array = bank.filter(func(s: Dictionary) -> bool: return not taught.has(s.id))
	homework_subject = pool[rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else subjects[0]

# 11:00: the lab teacher's notice about the lab's equipment.
func _late_morning() -> void:
	var teacher := who("lab_teacher")
	var picked := await ask(teacher, line("lab_notice", "%s thông báo vài thiết bị trong phòng thực hành cần kiểm tra" % teacher), [
		"Hỏi về thiết bị", "Hỏi về %s" % who("missing"), "Không hỏi"])
	match picked:
		0:
			State.mark(gear, "asked_teacher_about_equipment")
			State.mark(gear, "lab_offered")
			State.note(gear, "equipment_list", "Thiết bị trong kho", line("lab_equipment", "một số thiết bị trong kho không khớp với danh sách"), false)
			await ask(teacher, line("lab_equipment", "một số thiết bị trong kho không khớp với danh sách") + "\n\nNếu rảnh, giờ trưa qua phòng thí nghiệm A-204 giúp cô sửa một mạch điện.", ["Vâng ạ"], "Ghi vào sổ · chưa phải bằng chứng")
		1:
			State.mark(gear, "asked_teacher_about_missing")
			var deeper := await ask(teacher, line("lab_missing", "%s thận trọng, nói %s từng giúp kiểm kê thiết bị" % [teacher, who("missing")]), ["Hỏi sâu thêm", "Thôi"])
			State.note(gear, "missing_inventory", "%s từng kiểm kê" % who("missing"), line("lab_missing", "%s từng giúp kiểm kê thiết bị" % who("missing")), false)
			if deeper == 0:
				await ask(teacher, line("lab_missing_stop", "%s kết thúc câu chuyện, bảo cả lớp chuẩn bị nghỉ trưa" % teacher), ["Dạ"])
	_save_gear()

# Tiết 1 and Tiết 3: the teacher calls on Peter ("Xin mời em trả lời"), asks one theory question and
# explains it. Peter can ask for a hint (two wrong answers struck out) or say he doesn't know.
func _ask_question(subject: Dictionary) -> void:
	quiz_mode = "lesson"
	quiz.hinted = false
	# The teacher's line moves into the quiz's speech box: no subtitle under it.
	world.progression.subtitle_label.hide()
	quiz.call_line = line("called_on", "%s mời Peter trả lời" % subject.teacher.to_lower())
	quiz.open(subject.title, pick_big(subject, QUESTIONS_PER_PERIOD), subject.teacher, true)
	var result: Array = await quiz.finished
	var got: int = result[0]
	right += got
	asked += result[1]
	var learned := (1 if quiz.hinted else BIG_KNOWLEDGE) if got > 0 else 0
	quiz.hinted = false
	State.learn(gear, learned)
	_save_gear()
	if learned > 0:
		hud.show_tip("+%d kiến thức" % learned, 3.0)

# Tiết 4: group work, no question.
func _group_work(subject: Dictionary) -> void:
	var picked := await ask("Bài tập nhóm · %s" % subject.title, line("group_work", "cả lớp chia nhóm làm bài"), ["Tham gia làm bài", "Quan sát"])
	if picked == 0:
		State.mark(gear, "group_work_joined")
		State.learn(gear, GROUP_KNOWLEDGE)
		_save_gear()
		hud.show_tip("+%d kiến thức" % GROUP_KNOWLEDGE, 3.0)
		return
	State.note(gear, "group_work_seen", "Bài tập nhóm", line("group_work_watch", "ghi lại cách nhóm khác làm bài"), true)
	_save_gear()

# The afternoon break, in the seat: a classmate asks for help, a notice on the phone.
# The afternoon break, in the seat: no menus; a classmate chats and the school's notice arrives on
# the phone (noted on its own).
func _afternoon_break() -> void:
	world.progression.subtitle(who("classmate"), line("classmate_ask", "bạn cùng lớp hỏi bài vừa học"), 3.0)
	var notice := line("afternoon_notice", "thông báo của trường gửi vào điện thoại")
	phone.text("Trường NEH", notice, DayPhone.SCHOOL)
	State.note(gear, "school_notice", "Thông báo của trường", notice, true)
	_save_gear()
	await _wait(3.0)

func _stand_up(at: Vector3, yaw: float) -> void:
	seated = false
	var player: CharacterBody3D = world.player
	player.camera.position.y = player.STAND_EYE
	player.camera.rotation = Vector3.ZERO
	player.global_position = at
	player.rotation.y = yaw

# --- 09:00 break ---

func _start_recess() -> void:
	minute = RECESS
	step = Step.RECESS
	recess_rung = false
	crowd.clear_teacher()
	crowd.clear_class()
	life.set_mode("break")
	_stand_up(Vector3(14.5, 0.05, MY_SEAT.z), PI)
	_friends_to_corridor()
	for place in [door_spot, chatter_spot]:
		place.set_available(true)
	seat_item.prompt = "E · Về chỗ · vào tiết 2"
	seat_item.set_available(true)
	bell.play()

func _friends_to_corridor() -> void:
	for i in range(crowd.friends.size()):
		var friend: Node3D = crowd.friends[i]
		crowd.stop(friend)
		crowd.stand(friend)
		friend.global_position = CORRIDOR + Vector3(-1.2 + i * 1.2, 0, 0.3 * (i % 2))
		friend.rotation.y = PI
	# The worried friend waits by the class door.
	if not crowd.friends.is_empty():
		crowd.friends[0].global_position = CLASS_DOOR + Vector3(1.3, 0, 1.6)
		crowd.friends[0].rotation.y = PI * 0.5

# Breaks have no menus: talking is a few lines said while Peter stays free to walk.
func chat(lines: Array) -> void:
	for entry in lines:
		world.progression.subtitle(entry[0], entry[1], 2.2)
		await _wait(2.2 + String(entry[1]).length() / 40.0)

# The worried friend by the class door: the last time they heard from the missing student.
func talk_worried() -> void:
	var friend := who("worried")
	var first := State.mark(gear, "asked_friend_about_missing")
	if first:
		State.relate(gear, "worried")
		State.note(gear, "last_contact", "Lần liên lạc gần nhất", line("worried_last_contact", "lần cuối %s liên lạc với %s" % [friend, who("missing")]), false)
		hud.show_tip("Ghi vào sổ · lần liên lạc gần nhất · chưa xác minh", 3.0)
	State.mark(gear, "recess_talked_%d" % day_number)
	_save_gear()
	await chat([[friend, line("worried_open", "%s đứng ở cửa lớp, trông lo lắng" % friend)],
		[friend, line("worried_last_contact", "lần cuối %s liên lạc với %s" % [friend, who("missing")]) if first else line("worried_missing", "%s nói vẫn chưa có tin tức mới" % friend)]])

func talk_classmate() -> void:
	if State.mark(gear, "talked_classmate_%d" % day_number):
		State.relate(gear, "classmates")
		_save_gear()
	await chat([[who("classmate"), line("corridor_chat", "chuyện phiếm ngoài hành lang giờ giải lao")]])

# One press, one can of tea (1$).
func use_vending() -> void:
	if not _short_activity():
		return
	if int(gear.money) < 1:
		hud.show_tip("Không đủ tiền", 3.0)
		return
	gear.money = int(gear.money) - 1
	_save_gear()
	var player: CharacterBody3D = world.player
	player.stamina = minf(player.max_stamina, player.stamina + player.max_stamina * 0.25)
	add_minutes(2.0)
	_done_activity("", false)
	hud.show_tip("Lon trà xanh · -1$ · thể lực hồi một ít", 3.0)

# The notice board by the main entrance: read in passing (noted), and the clue while searching.
func read_notice() -> void:
	if searching and not found.has("notice") and step in [Step.BREAK, Step.BACK, Step.AFTER]:
		take_clue("notice")
		return
	State.note(gear, "activities", "Thông báo hoạt động", line("school_activities", "các hoạt động của trường trong tuần"), true)
	_save_gear()
	await chat([["Bảng tin", line("school_activities", "các hoạt động của trường trong tuần")], ["Bảng tin", line("notice_clubs", "giờ sinh hoạt các câu lạc bộ")]])
	hud.show_tip("Đã ghi vào sổ · thông báo hoạt động", 3.0)

# --- Lunch break ---

func _start_break() -> void:
	minute = NOON
	step = Step.BREAK
	lunch_main = ""
	lunch_extra = false
	crowd.clear_class()
	life.set_mode("break")
	_stand_up(Vector3(14.5, 0.05, MY_SEAT.z), PI)
	_friends_to_corridor()
	friends_spot.set_available(true)
	door_spot.set_available(false)
	seat_item.prompt = "E · Vào lớp sớm (bỏ qua giờ nghỉ còn lại)"
	seat_item.set_available(true)
	bell.play()
	# No list of what to do: the group texts, the clue search is on, the rest is up to the player.
	searching = true
	library_spot.set_available(true)
	await _wait(1.6)
	phone.text(who("contractor"), line("lunch_text", "trưa đi ăn không, tiện đi điều tra phòng câu lạc bộ"))

# Lunch's rule: a main activity, then a short one. Outside lunch anything goes.
func _main_activity() -> bool:
	if step != Step.BREAK or lunch_main == "":
		return true
	hud.show_tip("Giờ trưa đã dành cho %s · việc này để sau giờ học (16:15–17:30)" % lunch_main.to_lower(), 4.0)
	return false

func _short_activity() -> bool:
	if step != Step.BREAK or lunch_main == "" or not lunch_extra:
		return true
	hud.show_tip("Sắp vào học rồi, không kịp nữa", 3.0)
	return false

func _done_activity(activity: String, main: bool) -> void:
	if step != Step.BREAK:
		return
	if main:
		lunch_main = activity
		minute = maxf(minute, LUNCH_MAIN_ENDS)
		hud.show_tip("Xong %s · %s · còn kịp một việc ngắn" % [activity.to_lower(), clock_text()], 4.0)
	elif lunch_main != "":
		lunch_extra = true

func talk_friends() -> void:
	if step != Step.BREAK:
		return
	var said := "Đã tìm được %d/%d manh mối." % [found.size(), clue_count()]
	if found.size() >= clue_count():
		said += " " + str(story.get("friend_lines", {}).get("found_all", ""))
	else:
		said += " " + str(story.get("friend_lines", {}).get("search", line("search", "cả nhóm chia nhau đi tìm manh mối")))
	await chat([["Nhóm bạn", said]])

func take_clue(id: String) -> void:
	if not step in [Step.BREAK, Step.BACK, Step.AFTER]:
		return
	var clue := {}
	for entry in story.get("clues", []):
		if entry.id == id:
			clue = entry
	if clue.is_empty():
		return
	if not searching:
		card.open(clue.title, "Có gì đó ở đây... nhưng nên rủ nhóm bạn cùng xem đã.", ["Đóng"])
		return
	var fresh := not found.has(id)
	if fresh:
		found.append(id)
		add_minutes(5.0)
		var kept: Array = gear.get("school_clues", [])
		if not kept.has(id):
			kept.append(id)
		gear.school_clues = kept
		State.note(gear, "clue_" + id, clue.title, clue.text, true)
		_save_gear()
	card.open("Manh mối · " + clue.title, clue.text, ["Ghi lại vào sổ"], "Manh mối %d/%d" % [found.size(), clue_count()])
	if fresh and found.size() >= clue_count():
		await card.chosen
		hud.show_tip("Đã đủ %d manh mối · tan học sẽ cùng nhóm bàn" % clue_count(), 5.0)

# The canteen: the menu, then a table and who sits there.
func open_menu() -> void:
	if step != Step.BREAK:
		hud.show_tip("Căn-tin chỉ bán vào giờ nghỉ trưa", 3.0)
		return
	if not _main_activity():
		return
	var menu: Array = story.get("menu", [])
	var options := []
	for item in menu:
		options.append("%s · %d$ · %d phút" % [item.name, item.price, item.minutes])
	options.append("Không mua")
	var index := await ask("Căn-tin", "Cô căn-tin: Ăn gì con?\nTrong ví: %d$" % int(gear.money), options)
	var text := ""
	if index < menu.size():
		var item: Dictionary = menu[index]
		if int(gear.money) < int(item.price):
			hud.show_tip("Không đủ tiền · đi làm thêm ở thị trấn để có tiền", 4.0)
			return
		gear.money = int(gear.money) - int(item.price)
		add_minutes(float(item.minutes))
		var player: CharacterBody3D = world.player
		player.stamina = minf(player.max_stamina, player.stamina + player.max_stamina * float(item.stamina))
		ate = true
		text = "Bạn mua %s." % item.name.to_lower()
		# Now and then something is said at the next table.
		var rumor := _rumor("canteen")
		if not rumor.is_empty():
			text += "\n\nBàn bên cạnh: " + rumor.text
	_save_gear()
	await sit_at_table(text)
	_done_activity("Căn-tin", true)

const TABLE_MATES := ["worried", "careful", "contractor", "artist"]

func sit_at_table(before: String) -> void:
	var options := []
	for part in TABLE_MATES:
		options.append("Ngồi với %s" % who(part))
	options.append("Ngồi một mình")
	var picked := await ask("Chọn bàn", (before + "\n\n" if before != "" else "") + "Ngồi đâu đây?", options)
	if picked >= TABLE_MATES.size():
		await ask("Ngồi một mình", "Bạn xem lại sổ ghi chép trong lúc ăn.\n\n" + notes_text(), ["Xong"])
		return
	var part: String = TABLE_MATES[picked]
	var mate := who(part)
	State.mark(gear, "lunch_with_" + part)
	State.relate(gear, part)
	match part:
		"worried":
			var more := await ask(mate, line("lunch_worried", "%s kể lần tranh cãi cuối với %s" % [mate, who("missing")]), ["Hỏi thêm", "Đổi chủ đề"])
			if more == 0:
				State.note(gear, "last_message", "Tin nhắn cuối cùng", line("lunch_worried_more", "tin nhắn cuối cùng %s nhận được" % mate), false)
				await ask(mate, line("lunch_worried_more", "tin nhắn cuối cùng %s nhận được" % mate), ["Tiếp"], "Ghi vào sổ · chưa xác minh")
		"careful":
			var options_careful := ["Nhờ giải thích", "Đổi chủ đề"]
			if State.has(gear, "homework_open") and not State.has(gear, "homework_completed"):
				options_careful.insert(1, "Hỏi về bài tập")
			var more := await ask(mate, line("lunch_careful", "%s nói về các con số trong hồ sơ thiết bị" % mate), options_careful)
			if options_careful[more] == "Nhờ giải thích":
				State.note(gear, "equipment_numbers_more", "Hồ sơ thiết bị", line("lunch_careful_more", "%s giải thích chỗ số liệu lệch" % mate), false)
				await ask(mate, line("lunch_careful_more", "%s giải thích chỗ số liệu lệch" % mate), ["Tiếp"], "Ghi vào sổ · chưa xác minh")
			elif options_careful[more] == "Hỏi về bài tập":
				await ask(mate, line("lunch_careful_homework", "%s hứa giúp nếu bài khó quá" % mate), ["Tiếp"])
		"contractor":
			var more := await ask(mate, line("lunch_contractor", "%s kể người thân từng làm cho nhà thầu" % mate), ["Hỏi về công ty", "Bỏ qua"])
			if more == 0:
				State.note(gear, "contractor_company", "Công ty nhà thầu", line("lunch_contractor_more", "tên và việc của công ty nhà thầu, cần xác minh"), false)
				await ask(mate, line("lunch_contractor_more", "tên và việc của công ty nhà thầu, cần xác minh"), ["Tiếp"], "Ghi vào sổ · cần xác minh")
		"artist":
			var more := await ask(mate, line("lunch_artist", "%s ít nói, hay nhìn ra cửa" % mate), ["Hỏi về bản vẽ đang giữ", "Thôi"])
			if more == 0:
				await ask(mate, line("lunch_artist_more", "%s cho xem vài trang vẽ, chưa kể gì quan trọng" % mate), ["Tiếp"])
	_save_gear()

func notes_text() -> String:
	var lines := []
	for entry in gear.get("notes", []):
		lines.append("%s %s" % ["●" if entry.verified else "○", entry.title])
	return "\n".join(lines) if not lines.is_empty() else "Sổ còn trống."

# A rumour from `where` not heard yet, kept in the gear; {} if none is left.
func _rumor(where: String) -> Dictionary:
	var heard: Array = gear.get("rumors", [])
	for entry in story.get("rumors", []):
		if entry.where == where and not heard.has(entry.id):
			heard.append(entry.id)
			gear.rumors = heard
			State.note(gear, "rumor_" + entry.id, "Tin đồn", entry.text, false)
			_save_gear()
			return entry
	return {}

# Homework: Huna's (SQ01, at the library) or a classmate's (the canteen, after school). Solve it,
# solve it with a hint, ask Huna (once she is close enough), or leave it for later.
func ask_homework(source := "careful") -> void:
	if not step in [Step.BREAK, Step.AFTER]:
		return
	var done_flag := "homework_completed" if source == "careful" else "classmate_homework_completed"
	if State.has(gear, done_flag):
		await ask(who("classmate") if source == "classmate" else who("careful"), line("homework_thanks", "cảm ơn vì đã giúp làm bài"), ["Đóng"])
		return
	if not _main_activity():
		return
	if homework_subject.is_empty():
		_pick_homework()
	var helper := who("careful")
	var can_ask := source == "classmate" and (State.has(gear, "lunch_with_careful") or State.relation(gear, "careful") >= 2)
	var title := "Bài tập của %s" % helper if source == "careful" else "%s nhờ giải bài tập" % who("classmate")
	var picked := await ask(title, "%s\n\nBài tập môn %s, một câu lý thuyết. Trả lời đúng là xong, sai thì xem lời giải rồi thử lại sau." % [line("homework_" + source, "nhờ giúp bài tập"), homework_subject.title], [
		"Tự giải", "Dùng gợi ý (thưởng ít hơn)",
		{"text": "Nhờ %s hỗ trợ" % helper + ("" if can_ask else " (cần thân với %s hơn)" % helper), "disabled": not can_ask},
		"Để sau"])
	if picked == 3:
		return
	if picked == 2:
		_finish_homework(source, 0, "%s giảng giúp, bài xong." % helper)
		return
	quiz_mode = "homework"
	quiz.hinted = picked == 1
	world.progression.subtitle_label.hide()
	quiz.open("Bài tập · %s" % homework_subject.title, pick_big(homework_subject, HOMEWORK_QUESTIONS))
	var result: Array = await quiz.finished
	quiz.hinted = false
	quiz_mode = "lesson"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	add_minutes(10.0)
	if result[0] >= HOMEWORK_QUESTIONS:
		_finish_homework(source, 2 if picked == 0 else 1, "Trả lời đúng.")
	else:
		await ask(title, "Chưa đúng. Xem lại lời giải rồi thử lại sau nhé.", ["Đóng"])

func _finish_homework(source: String, knowledge: int, words: String) -> void:
	var first := State.mark(gear, "homework_completed" if source == "careful" else "classmate_homework_completed")
	var reward := ""
	if first:
		State.learn(gear, knowledge)
		State.relate(gear, "careful" if source == "careful" else "classmates")
		if source == "classmate":
			gear.money = int(gear.money) + HOMEWORK_PAY
			reward = " · +%d$" % HOMEWORK_PAY
		if knowledge > 0:
			reward += " · +%d kiến thức" % knowledge
	if source == "careful":
		homework_done = true
	_save_gear()
	_done_activity("Bài tập", true)
	card.open("Bài tập xong", "%s\n%s%s" % [words, line("homework_done_" + source, "lời cảm ơn"), reward], ["Đóng"])

# The library's counter: read, homework, look something up, or find a lost book.
func use_library() -> void:
	var homework_open := State.has(gear, "homework_open") and not State.has(gear, "homework_completed")
	var picked := await ask(who("librarian"), line("library_hello", "cô thủ thư hỏi Peter cần gì"), [
		"Đọc sách" + (" ✓" if State.has(gear, "read_book_%d" % day_number) else ""),
		{"text": "Làm bài tập của %s" % who("careful") + ("" if homework_open else " (chưa có)"), "disabled": not homework_open},
		"Tra cứu thông tin", "Tìm sách thất lạc" + (" ✓" if State.has(gear, "lost_book_found") else ""), "Rời đi"])
	match picked:
		0:
			if State.has(gear, "read_book_%d" % day_number) or not _main_activity():
				return
			State.mark(gear, "read_book_%d" % day_number)
			State.learn(gear)
			_save_gear()
			add_minutes(15.0)
			_done_activity("Đọc sách", true)
			card.open("Đọc sách", line("library_read", "một cuốn sách trong thư viện") + "\n\n+1 kiến thức", ["Đóng"])
		1:
			ask_homework("careful")
		2:
			if not _short_activity():
				return
			State.note(gear, "library_research", "Tra cứu ở thư viện", line("library_research", "thông tin tra được ở thư viện"), true)
			_save_gear()
			add_minutes(5.0)
			_done_activity("", false)
			card.open("Tra cứu", line("library_research", "thông tin tra được ở thư viện"), ["Đóng"], "Đã ghi vào sổ")
		3:
			if State.has(gear, "lost_book_found") or lost_book_spot != null or not _main_activity():
				return
			_place_lost_book()

func _place_lost_book() -> void:
	var at: Vector3 = LOST_BOOKS[rng.randi_range(0, LOST_BOOKS.size() - 1)]
	var book := props.mat("lost_book", Color(0.55, 0.15, 0.12))
	props.box(Vector3(0.24, 0.05, 0.17), at + Vector3(0, 0.03, 0), book)
	lost_book_spot = props.spot(at + Vector3(0, 0.3, 0), "E · Nhặt cuốn sách thất lạc", _found_book, Vector3(0.8, 0.6, 0.8))
	card.open("Tìm sách thất lạc", line("library_lost", "cô thủ thư nhờ tìm cuốn sách bị để sai chỗ, chắc ở cuối dãy kệ nào đó"), ["Đi tìm"])

func _found_book() -> void:
	if State.has(gear, "lost_book_found"):
		return
	State.mark(gear, "lost_book_found")
	State.relate(gear, "librarian")
	_save_gear()
	lost_book_spot.set_available(false)
	add_minutes(10.0)
	_done_activity("Tìm sách", true)
	card.open("Tìm thấy sách", line("library_found", "cô thủ thư cảm ơn") + "\n\nQuan hệ với %s +1" % who("librarian").to_lower(), ["Đóng"])

# --- The lab: the flow's repair, step by step ---

func ask_lab() -> void:
	if lab_done:
		card.open("Phòng thí nghiệm", "Hai bóng đèn sáng đều. %s đang chép số liệu." % who("lab_teacher"), ["Đóng"])
		return
	var teacher := who("lab_teacher")
	if lab_stage == "":
		var picked := await ask(teacher, line("lab_ask", "%s nhờ kiểm tra một mạch điện bị lỗi" % teacher), ["Nhận nhiệm vụ", "Hỏi về tình trạng mạch", "Từ chối"])
		if picked == 1:
			picked = await ask(teacher, line("lab_state", "mạch hai bóng đèn mắc nối tiếp, bật lên không sáng, nguồn hơi nóng") + "\n\nNhận sửa chứ?", ["Nhận nhiệm vụ", "Để lần khác"])
			picked = 0 if picked == 0 else 2
		if picked == 2:
			hud.show_tip("Có thể quay lại nhận việc lúc khác", 3.0)
			return
		if not _main_activity():
			return
		lab_stage = "inspect"
		lab_fault = ["Dây dẫn", "Công tắc"][rng.randi_range(0, 1)]
		lab_checked.clear()
	if lab_stage == "inspect":
		if not await _inspect_parts():
			return
		lab_stage = "formula"
	if lab_stage == "formula":
		circuit.open()
		var solved: bool = await _circuit_result()
		if not solved:
			hud.show_tip("Phiếu thực hành còn dở · quay lại làm tiếp", 3.0)
			return
		lab_stage = "wiring"
	if lab_stage == "wiring":
		if not await _wire():
			return
		_on_lab_solved()

# Step 2: look at each part; the faulty one shows itself.
func _inspect_parts() -> bool:
	while true:
		var options := []
		for part in PARTS:
			options.append(part + (" ✓" if lab_checked.has(part) else ""))
		var found_fault := lab_checked.has(lab_fault) or (lab_fault == "Dây dẫn" and lab_checked.has("Dây dẫn"))
		options.append({"text": "Đã thấy lỗi · bắt đầu sửa", "disabled": not found_fault})
		options.append("Để sau")
		var picked := await ask("Kiểm tra linh kiện", "Kiểm tra từng phần của mạch để tìm chỗ hỏng.", options)
		if picked == PARTS.size():
			add_minutes(3.0)
			return true
		if picked > PARTS.size():
			return false
		var part: String = PARTS[picked]
		if not lab_checked.has(part):
			lab_checked.append(part)
			add_minutes(1.0)
		var faulty := part == lab_fault
		await ask(part, ("Hỏng: " + ("một đoạn dây bị đứt ngầm bên trong lớp vỏ." if part == "Dây dẫn" else "công tắc bị kẹt, không đóng mạch.")) if faulty else "Bình thường.", ["Tiếp"])
	return false

func _circuit_result() -> bool:
	# Solved hides the sheet without `closed`; closed is the sheet put away unfinished.
	var outcome := {"done": false, "ok": false}
	var on_solved := func() -> void:
		outcome.ok = true
		outcome.done = true
	var on_closed := func() -> void: outcome.done = true
	circuit.solved.connect(on_solved)
	circuit.closed.connect(on_closed)
	while not outcome.done and is_inside_tree():
		await get_tree().process_frame
	circuit.solved.disconnect(on_solved)
	circuit.closed.disconnect(on_closed)
	return outcome.ok

# Step 4: the wires in the drawing's order, from the supply's + round to its −.
func _wire() -> bool:
	var placed := []
	var hints := 0
	while placed.size() < WIRING.size():
		var left: Array = WIRING.filter(func(part: String) -> bool: return not placed.has(part))
		left.sort()
		var options: Array = left.duplicate()
		options.append("Gợi ý")
		options.append("Để sau")
		var path := "Cực + của nguồn → " + " → ".join(placed) + (" → ?" if not placed.is_empty() else "?")
		var picked := await ask("Nối mạch · dây %d/%d" % [placed.size() + 1, WIRING.size()], "Nối theo sơ đồ trên phiếu thực hành.\n%s" % path, options)
		if picked == left.size() + 1:
			return false
		if picked == left.size():
			hints += 1
			hud.show_tip("Gợi ý: tiếp theo là %s" % WIRING[placed.size()], 4.0)
			continue
		var part: String = left[picked]
		if part != WIRING[placed.size()]:
			add_minutes(2.0)
			var again := await ask("Sai cấu hình", "Nối %s ở đây thì mạch không giống sơ đồ: dòng điện không đi đúng đường. Kiểm tra lại." % part, ["Nối lại từ đầu", "Để sau"])
			placed.clear()
			if again == 1:
				return false
			continue
		placed.append(part)
	add_minutes(5.0)
	if hints == 0:
		State.mark(gear, "circuit_no_hint")
	return true

func _on_lab_solved() -> void:
	lab_done = true
	lab_stage = "done"
	lab.light_bulbs()
	var reward := ""
	if State.mark(gear, "circuit_repair_completed"):
		State.learn(gear)
		State.relate(gear, "lab_teacher")
		gear.money = int(gear.money) + LAB_PAY
		reward = "\n\n+1 kiến thức · +%d$ · %s quý bạn hơn" % [LAB_PAY, who("lab_teacher")]
	_save_gear()
	add_minutes(5.0)
	_done_activity("Sửa mạch điện", true)
	card.open("Mạch đã chạy", "Hai bóng đèn sáng lên, nguồn không còn nóng." + reward, ["Đóng"])

# --- Clubs ---

func play_chess() -> void:
	if not step in [Step.BREAK, Step.AFTER]:
		return
	var picked := await ask("Câu lạc bộ cờ vua", line("chess_intro", "bạn câu lạc bộ giới thiệu thử thách hôm nay"), ["Thử thách dễ", "Thử thách trung bình", "Không chơi"])
	if picked == 2 or not _main_activity():
		return
	chess.open("club" if picked == 0 else "captain")
	var result: String = await chess.finished
	_done_activity("Cờ vua", true)
	var reward := ""
	if result == "win" and State.mark(gear, "chess_completed"):
		State.learn(gear)
		State.relate(gear, "chess_club")
		reward = "\n\n+1 kiến thức · điểm câu lạc bộ +1"
	_save_gear()
	var words: String = {"win": "Bạn thắng.", "lose": "Bạn thua, không mất gì cả.", "draw": "Hòa.", "quit": "Bạn rời ván cờ."}.get(result, "")
	var after := await ask("Sau ván cờ", words + reward, ["Hỏi đối thủ về chiến thuật", "Hỏi về thành viên câu lạc bộ", "Kết thúc"])
	if after < 2:
		await ask("Bạn câu lạc bộ", line("chess_after_%d" % after, "nói về chiến thuật" if after == 0 else "kể về các thành viên câu lạc bộ"), ["Tiếp"])

# The comics club: help order the panels, ask about the drawings, read, or refuse.
func meet_artist() -> void:
	var artist := who("artist")
	var picked := await ask(artist, line("artist_open", "%s đang sắp xếp các trang truyện, nhờ giúp" % artist.to_lower()), [
		"Giúp sắp xếp khung tranh" + (" ✓" if State.has(gear, "comics_completed") else ""), "Hỏi về bức vẽ", "Đọc truyện của câu lạc bộ", "Từ chối"])
	match picked:
		0:
			if not _main_activity():
				return
			await _order_panels()
		1:
			var knows := State.has(gear, "comics_completed") or State.has(gear, "lunch_with_artist")
			if knows:
				State.note(gear, "vehicle_seen", "Chiếc xe %s từng thấy" % artist.to_lower(), line("artist_vehicle", "quan sát của %s về một chiếc xe, chưa đủ xác định ai" % artist.to_lower()), false)
				_save_gear()
			await ask(artist, line("artist_vehicle" if knows else "artist_drawing", "%s nhắc tới một chiếc xe từng thấy" % artist.to_lower() if knows else "%s giải thích vài hình trong cuốn sổ" % artist.to_lower()), ["Tiếp"], "Ghi vào sổ · quan sát cá nhân" if knows else "")
		2:
			read_comics(0)
		3:
			hud.show_tip("%s tiếp tục làm một mình" % artist, 3.0)

# The panel order minigame: put the pages' panels back in their order, a hint at a time if needed.
func _order_panels() -> void:
	var artist := who("artist")
	var panels := []
	for i in range(COMIC_PANELS):
		panels.append(line("comic_panel_%d" % (i + 1), "khung tranh %d" % (i + 1)))
	var hints := 0
	while true:
		var placed := []
		var shuffled: Array = range(COMIC_PANELS)
		for i in range(shuffled.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = shuffled[i]
			shuffled[i] = shuffled[j]
			shuffled[j] = swap
		while placed.size() < COMIC_PANELS:
			var left: Array = shuffled.filter(func(i: int) -> bool: return not placed.has(i))
			var options := []
			for i in left:
				options.append(panels[i])
			options.append("Gợi ý")
			options.append("Thôi")
			var picked := await ask("Sắp xếp khung tranh · vị trí %d/%d" % [placed.size() + 1, COMIC_PANELS], "Chọn khung đặt vào vị trí %d." % (placed.size() + 1), options)
			if picked == left.size() + 1:
				return
			if picked == left.size():
				hints += 1
				hud.show_tip("Gợi ý: vị trí %d là \"%s\"" % [placed.size() + 1, panels[placed.size()]], 4.0)
				continue
			placed.append(left[picked])
		add_minutes(10.0)
		var right_order := true
		for i in range(COMIC_PANELS):
			if placed[i] != i:
				right_order = false
		if right_order:
			break
		var again := await ask(artist, line("comics_wrong", "%s chỉ ra chỗ sai thứ tự và giải thích" % artist.to_lower()), ["Thử lại", "Thôi"])
		if again == 1:
			return
	var reward := ""
	if State.mark(gear, "comics_completed"):
		State.relate(gear, "artist")
		reward = "\nQuan hệ với %s +1" % artist.to_lower()
		if hints == 0 and State.mark(gear, "comics_no_hint"):
			State.relate(gear, "artist")
			reward += " · thành tích: không cần gợi ý"
	_done_activity("Truyện tranh", true)
	var text := line("comics_done", "%s vui vì truyện đã đúng thứ tự" % artist.to_lower()) + reward
	if State.relation(gear, "artist") >= 2 and State.note(gear, "vehicle_sketch", "Bản phác thảo chiếc xe", line("artist_sketch", "bản phác thảo chiếc xe %s từng thấy, chưa xác định được ai" % artist.to_lower()), false):
		text += "\n\n" + line("artist_sketch", "bản phác thảo chiếc xe %s từng thấy, chưa xác định được ai" % artist.to_lower()) + "\n(Ghi vào sổ · quan sát, chưa phải bằng chứng)"
	_save_gear()
	card.open("Truyện tranh", text, ["Đóng"])

func read_comics(page: int) -> void:
	var pages: Array = story.get("comics", [])
	if page >= pages.size():
		comics_read = true
		return
	add_minutes(4.0)
	card.open("Truyện tranh · trang %d/%d" % [page + 1, pages.size()], pages[page], ["Trang sau" if page < pages.size() - 1 else "Gấp truyện", "Đóng"])
	var index: int = await card.chosen
	if index == 0:
		read_comics(page + 1)

# The long jump club: practice, compete, watch, or ask the contractor's relative's friend.
func sign_up() -> void:
	var mate := who("contractor")
	if signed_up and jump.tries_left > 0:
		card.open("Nhảy xa", "Còn %d lượt ở hố nhảy trên bãi cỏ cạnh cổng.\nKỷ lục của bạn: %.2f m" % [jump.tries_left, jump.best], ["Đóng"])
		return
	var picked := await ask("Câu lạc bộ nhảy xa · %s" % mate, line("jump_intro", "%s giới thiệu bài tập nhảy xa" % mate) + "\n\nCách nhảy: chạy đà (Shift), nhảy (Space) trước vạch trắng. Giẫm qua vạch là phạm quy.", [
		"Luyện tập · có hướng dẫn, không tính thành tích", "Thi đấu · 3 lượt, có điểm và phần thưởng", "Quan sát", "Hỏi %s về người thân làm cho nhà thầu" % mate, "Rời đi"])
	match picked:
		0, 1:
			if not _main_activity():
				return
			jump_mode = "practice" if picked == 0 else "contest"
			signed_up = true
			jump.tries_left = LongJump.TRIES
			hud.show_tip("Ra hố nhảy xa trên bãi cỏ phía đông cạnh cổng", 4.0)
		2:
			await ask(mate, line("jump_watch", "%s chạy đà, bật nhảy làm mẫu" % mate), ["Tiếp"])
			hud.show_tip("Mẹo: chạy hết đà, bật nhảy sát vạch trắng", 4.0)
		3:
			State.note(gear, "contractor_relative", "Người thân của %s" % mate, line("jump_relative", "người thân %s từng làm cho nhà thầu" % mate), false)
			_save_gear()
			await ask(mate, line("jump_relative", "người thân %s từng làm cho nhà thầu" % mate), ["Tiếp"], "Ghi vào sổ · chưa xác minh")

func start_jump() -> void:
	if not signed_up or jump.tries_left <= 0:
		hud.show_tip("Đăng ký ở câu lạc bộ nhảy xa (A-206, tầng 2) trước", 4.0)
		return
	jump.arm()
	hud.show_tip("%s · lượt %d/%d · chạy đà rồi nhảy trước vạch trắng" % ["Luyện tập" if jump_mode == "practice" else "Thi đấu", LongJump.TRIES - jump.tries_left + 1, LongJump.TRIES], 4.0)

func _on_jumped(metres: float, foul: bool) -> void:
	add_minutes(3.0)
	var practice := jump_mode == "practice"
	if foul:
		hud.show_tip("Phạm quy · giẫm qua vạch%s · còn %d lượt" % [" · bật sớm hơn một chút" if practice else "", jump.tries_left], 4.0)
	else:
		var record := not practice and metres >= float(gear.get("long_jump_best", 0.0)) - 0.001
		if record:
			gear.long_jump_best = metres
			_save_gear()
		var advice := ""
		if practice:
			advice = " · chạy nhanh hơn nữa" if metres < JUMP_FAIR else " · tốt, giữ nhịp này"
		hud.show_tip("%.2f m%s%s · còn %d lượt" % [metres, " · kỷ lục mới!" if record else "", advice, jump.tries_left], 5.0)
	if jump.tries_left <= 0:
		_end_jumping()

func _end_jumping() -> void:
	signed_up = false
	_done_activity("Nhảy xa", true)
	if jump_mode != "contest":
		return
	var best: float = jump.best
	var reward := ""
	if State.mark(gear, "longjump_completed"):
		if best >= JUMP_GOOD:
			State.relate(gear, "contractor")
			reward = "Thành tích tốt · %s khen" % who("contractor")
		elif best >= JUMP_FAIR:
			State.relate(gear, "contractor")
			reward = "Thành tích khá · %s khen" % who("contractor")
		else:
			reward = "Chưa tốt lắm · lần sau sẽ hơn"
	_save_gear()
	if reward != "":
		hud.show_tip("Hết lượt thi · %.2f m · %s" % [best, reward], 6.0)

# 13:00 (or early, from the seat): the afternoon class.
func _call_back() -> void:
	if step != Step.BREAK:
		return
	minute = maxf(minute, AFTERNOON)
	step = Step.BACK
	friends_spot.set_available(false)
	seat_item.prompt = "E · Ngồi vào chỗ · vào tiết chiều"
	seat_item.set_available(true)
	crowd.fill_class(class_seats(), SEAT_YAW)
	crowd.walk_friends_to(FRIEND_SEATS, SEAT_YAW, false)
	life.set_mode("class")
	bell.play()
	hud.show_tip("13:00 · trống vào học buổi chiều", 4.0)

# --- After class ---

# 16:15: out of class, free. The group asks in the chat whether to meet at the old place (the
# rooftop): "Ok" takes Peter straight up there and the talk begins; "Không đi" leaves him free.
func _start_discussion() -> void:
	minute = AFTERNOON_ENDS
	crowd.clear_class()
	_stand_up(Vector3(14.5, 0.05, -1.4), PI * 0.5)
	_start_after()
	for friend in crowd.friends:
		crowd.stop(friend)
		friend.hide()
	await _wait(1.6)
	if step != Step.AFTER:
		return
	hangout = "asked"
	phone.ask("hangout", who("worried"), line("hangout_ask", "ra chỗ cũ không"), ["Ok", "Không đi"])

func _on_answered(key: String, index: int) -> void:
	if key != "hangout" or step != Step.AFTER or hangout != "asked":
		return
	if index == 1:
		hangout = "no"
		phone.text(who("careful"), line("hangout_no", "ừ, mai gặp, tối nay họp ở thị trấn"))
		return
	hangout = "met"
	if phone.is_open():
		phone.toggle()
	_cut("%s · Chỗ cũ\nSân thượng khu A" % clock_text(), _on_rooftop, 1.4)

# Up on the rooftop with the group, by the parapet: the quick talk, then the group's mood.
func _on_rooftop() -> void:
	step = Step.DISCUSS
	for i in range(crowd.friends.size()):
		var friend: Node3D = crowd.friends[i]
		crowd.stop(friend)
		crowd.stand(friend)
		friend.show()
		friend.global_position = OLD_SPOT + Vector3(-1.4 + i * 1.4, 0, -1.6 - 0.4 * (i % 2))
		friend.rotation.y = 0.0
	_stand_up(OLD_SPOT + Vector3(0, 0, 1.2), 0.0)
	await _wait(1.6)
	friend_talk(0)

func friend_talk(index: int) -> void:
	var lines: Array = story.get("discussion", [])
	if index < lines.size():
		await ask(lines[index][0], lines[index][1], ["Tiếp"], "Bàn nhanh %d/%d" % [index + 1, lines.size()])
		friend_talk(index + 1)
		return
	var listed := []
	for clue in story.get("clues", []):
		listed.append(("✓ " if found.has(clue.id) else "✗ ") + clue.title)
	var heard: Array = gear.get("rumors", [])
	if not heard.is_empty():
		listed.append("Tin nghe lỏm: %d" % heard.size())
	var picked := await ask("Những gì cả nhóm có", "\n".join(listed) + "\n\n" + line("group_after_class", "%s muốn tìm tiếp, %s muốn xác minh trước, %s muốn tìm hiểu khu vực trường" % [who("worried"), who("careful"), who("contractor")]), [
		"Đồng ý tiếp tục tìm %s" % who("missing"), "Đồng ý, nhưng xác minh thông tin trước", "Khuyên cả nhóm tạm nghỉ"],
		"Tối nay nhóm sẽ họp ở thị trấn để quyết định")
	choose_group(["continue", "verify", "rest"][picked])

# The group's mood after class; tonight is decided at the evening meeting (school_evening.gd).
func choose_group(choice: String) -> void:
	group_choice = choice
	for other in ["continue", "verify", "rest"]:
		State.clear(gear, "group_" + other)
	State.mark(gear, "group_" + choice)
	if choice == "verify":
		State.relate(gear, "careful")
	elif choice == "continue":
		State.relate(gear, "worried")
	gear.night_plan = ""
	_save_gear()
	world.progression.subtitle(who("careful"), line("group_" + choice, "nhóm thống nhất: " + {"continue": "giữ liên lạc, tìm tiếp", "verify": "kiểm tra lại các thông tin đang có", "rest": "nghỉ ngơi, không bỏ manh mối nào"}[choice]), 4.0)
	step = Step.AFTER

# Free until 17:30: the clubs at their busiest, the bus at the gate.
func _start_after() -> void:
	step = Step.AFTER
	minute = maxf(minute, AFTERNOON_ENDS)
	life.set_mode("clubs")
	_queue_at_bus()
	friends_spot.set_available(false)
	library_spot.set_available(searching)

func go_home(card_text := "%s · Ra về\nTối nay nhóm họp ở thị trấn") -> void:
	if step == Step.DONE:
		return
	step = Step.DONE
	_save_gear()
	_cut(card_text % clock_of(maxf(minute, AFTERNOON_ENDS)), _leave, 1.6)

func _leave() -> void:
	minute = maxf(minute, AFTERNOON_ENDS)
	var tree := world.get_tree()
	# The school day is the start of the dream: after school comes Night 0's hide-and-seek
	# (opening_cinematic.gd), not the evening in the town (school_evening.gd, out of the flow).
	for meta in ["school_day", "school_evening_bus"]:
		if tree.has_meta(meta):
			tree.remove_meta(meta)
	preload("res://scripts/day/loading_screen.gd").go(tree, "res://scenes/school_runtime.tscn", "Tan học")
