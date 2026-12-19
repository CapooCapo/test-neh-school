extends Node
# Ngày 2 in the town, 06:30 to the school gate:
#  - Black, 06:30, Peter at his door with the phone: messages from the group (kept in the phone's
#    Tili app whether read now or not), the day's timetable, side quests, the wallet; then out.
#  - On the way, a student looking for something by a stone bench: help look (a lost student
#    card, found near the bench), point the way, or walk on. Nothing is lost by walking on.
#  - By the gate, the notice board: timetable, club times, lost property (kept in his notes).
#  - Through the gate the school day begins (school_day.gd) at the town's time.
# Everything said is a placeholder (data/school_day.json "lines"); who says it is "cast".
const Person := preload("res://scripts/town/town_person.gd")
const State := preload("res://scripts/day/day_state.gd")
const Choices := preload("res://scripts/day/town_choices.gd")
const SchoolDay := preload("res://scripts/day/school_day.gd")
const START_MINUTE := 6 * 60 + 30
const BELL_MINUTE := SchoolDay.MORNING
# The town's school gate (town_builder.gd _school, town_story.gd).
const GATE := Vector3(262, 0, 26)
const STUDENT_LOOKS := ["Male_Child_01", "Female_Child_01", "Male_Adult_01", "Female_Adult_02", "Male_Adult_02", "Female_Adult_12"]
const STUDENTS := 10
const WALK_SPEED := 1.3
# Road samples behind the gate's that students start from.
const SPREAD := 90
# Where the student who lost a card stands: this many road samples before the gate.
const LOST_AT := 34
const NOTICE_AT := 5
const SEARCH_MINUTES := 6
# Metres along the street from the road sample to the bench.
const BENCH_SHIFT := 2.6
var world: Node3D
var rng := RandomNumberGenerator.new()
# {body, road, at, goal, side}
var students: Array = []
var entering := false
var choices: Choices
var gear := {}
var story := {}
var subjects: Array = []
var gate_road := {}
var gate_sample := 0
var gate_way := 1
var lost_student: Node3D
var lost_card: Node3D
var bench_at := Vector3.ZERO
# "": not met, "looking": helping, "found": card in hand, "done": over (whatever was chosen).
var card_state := ""
var schedule: Control

func setup(town: Node3D) -> void:
	world = town
	name = "SchoolMorning"
	rng.seed = randi()
	world.minutes = START_MINUTE
	gear = world.story.gear
	story = State.load_story()
	choices = Choices.new()
	add_child(choices)
	choices.setup(world)
	_pick_subjects()
	_find_gate_road()
	_spawn_students()
	_build_lost_card()
	_build_notice()
	_fill_phone()

func objective() -> Dictionary:
	if card_state == "looking":
		return {"text": "Tìm thẻ học sinh quanh ghế đá", "position": bench_at}
	if card_state == "found":
		return {"text": "Trả thẻ cho bạn học sinh", "position": lost_student.global_position}
	var late := " · trễ rồi!" if world.minutes >= BELL_MINUTE else " · trống vào lớp %s" % SchoolDay.clock_of(BELL_MINUTE)
	return {"text": "Đi học · Tới cổng Trường NEH" + late, "position": GATE}

func hint() -> String:
	return "Ngày %d · %s · Tab mở điện thoại: Tili có tin nhắn nhóm, Lịch có lịch học · Tự đi tới trường, F lên xe" % [int(gear.get("school_day", 2)), world.clock_text()]

# The day's four subjects, picked now so the phone and the notice board can show them; the school
# day reads them from the gear.
func _pick_subjects() -> void:
	var bank := SchoolDay.load_bank()
	subjects = SchoolDay.pick_subjects(bank, SchoolDay.PERIODS.size(), rng)
	gear.today_subjects = subjects.map(func(subject: Dictionary) -> String: return subject.id)
	State.save(gear)

func timetable_text() -> String:
	var rows := []
	for i in range(SchoolDay.PERIODS.size()):
		var period: Dictionary = SchoolDay.PERIODS[i]
		rows.append("%s · Tiết %d · %s" % [SchoolDay.clock_of(period.start), i + 1, subjects[i].title if i < subjects.size() else "?"])
		if i == 1:
			rows.append("%s · Nghỉ trưa · căn-tin, câu lạc bộ, thư viện, phòng thí nghiệm" % SchoolDay.clock_of(SchoolDay.NOON))
	rows.append("%s · Tan học" % SchoolDay.clock_of(SchoolDay.AFTERNOON_ENDS))
	return "\n".join(rows)

# The phone in Peter's pocket (Tab), no menu: the group's messages wait in Tili, the timetable in
# the calendar app (phone_schedule.gd); read now, on the way or never. Opening them is what counts.
func _fill_phone() -> void:
	var phone: Control = world.phone
	if phone == null or phone.tili == null:
		return
	schedule = preload("res://scripts/home/phone/phone_schedule.gd").new()
	phone.install_app("calendar", schedule)
	schedule.build()
	schedule.set_day("Hôm nay · Trường THPT NEH", "Lịch học · Ngày %d" % int(gear.get("school_day", 2)), schedule_items())
	schedule.opened.connect(_read_schedule)
	phone.add_thread("nhom", "Nhóm 4 đứa", "4 thành viên", Color(0.36, 0.52, 0.62), "N")
	var said := _messages()
	for i in range(said.size() - 1):
		phone.tili.receive("nhom", "%s: %s" % said[i])
	phone.thread_opened.connect(_read_thread)

func _messages() -> Array:
	return messages(story)

# The group's texts this morning, also in the phone at school (day_phone.gd).
static func messages(story: Dictionary) -> Array:
	return [
		[State.who(story, "worried"), State.line(story, "morning_msg_worried", "nhắn sớm, lo vì vẫn chưa có tin của %s" % State.who(story, "missing"))],
		[State.who(story, "careful"), State.line(story, "morning_msg_careful", "bảo cả nhóm bình tĩnh, lên lớp rồi tính")],
		[State.who(story, "contractor"), State.line(story, "morning_msg_contractor", "hẹn gặp ở cổng trường")]]

func _read_thread(id: String) -> void:
	if id == "nhom" and State.mark(gear, "day2_phone_checked"):
		State.save(gear)

func _read_schedule() -> void:
	schedule.set_now(world.minutes)
	if State.mark(gear, "day2_schedule_checked"):
		State.note(gear, "schedule", "Lịch học hôm nay", timetable_text(), true)
		State.save(gear)

func schedule_items() -> Array:
	return SchoolDay.schedule_items(subjects)

# 06:30, after the opening's black (town_world.gd _opening): Peter is free to go; the last message
# buzzes in his pocket.
func woke() -> void:
	var said: Array = _messages()[-1]
	world.phone.receive("nhom", "%s: %s" % said)
	world.hud.show_hint(hint(), 7.0)

# The road whose end is the gate, its sample nearest the gate, and which way leads to it.
func _find_gate_road() -> void:
	var plan: RefCounted = world.plan
	gate_road = plan.roads[plan.nearest_road(Vector2(GATE.x, GATE.z))]
	for i in range(gate_road.path.size()):
		if gate_road.path[i].distance_squared_to(Vector2(GATE.x, GATE.z)) < gate_road.path[gate_sample].distance_squared_to(Vector2(GATE.x, GATE.z)):
			gate_sample = i
	gate_way = 1 if gate_sample > gate_road.path.size() - 1 - gate_sample else -1

# A point on the gate road `back` samples before the gate, `out` metres off its edge on `side`.
func _roadside(back: int, side: float, out: float) -> Dictionary:
	var i := clampi(gate_sample - gate_way * back, 0, gate_road.path.size() - 2)
	var tangent: Vector2 = gate_road.tangents[i]
	var normal: Vector2 = Vector2(-tangent.y, tangent.x) * side
	var spot: Vector2 = gate_road.path[i] + normal * (gate_road.width * 0.5 + out)
	return {"at": Vector3(spot.x, world.plan.ground(spot), spot.y), "tangent": Vector3(tangent.x, 0, tangent.y) * gate_way, "normal": Vector3(normal.x, 0, normal.y)}

# Students on the road that ends at the gate, each walking towards it on the pavement.
func _spawn_students() -> void:
	for n in range(STUDENTS):
		var body: Node3D = Person.new()
		body.look = STUDENT_LOOKS[n % STUDENT_LOOKS.size()]
		body.height = 1.5 if body.look.contains("Child") else 1.62
		body.motion = "walk"
		world.add_child(body)
		var at: float = clampf(gate_sample - gate_way * rng.randf_range(8.0, SPREAD), 1.0, gate_road.path.size() - 2.0)
		students.append({"body": body, "road": gate_road, "at": at, "goal": float(gate_sample), "way": float(gate_way), "side": 1.0 if n % 2 == 0 else -1.0})
		_place(students[-1], 0.0)

func _place(student: Dictionary, delta: float) -> void:
	var road: Dictionary = student.road
	student.at += student.way * WALK_SPEED * delta / world.plan.STEP
	var i := clampi(int(student.at), 0, road.path.size() - 2)
	var tangent: Vector2 = road.tangents[i]
	var normal: Vector2 = Vector2(-tangent.y, tangent.x) * float(student.side)
	var spot: Vector2 = road.path[i].lerp(road.path[i + 1], student.at - i) + normal * (road.width * 0.5 + road.walk * 0.55)
	var body: Node3D = student.body
	body.global_position = Vector3(spot.x, world.plan.ground(spot), spot.y)
	var along: Vector2 = tangent * student.way
	body.global_rotation.y = atan2(along.x, along.y)

func _process(delta: float) -> void:
	for i in range(students.size() - 1, -1, -1):
		var student: Dictionary = students[i]
		_place(student, delta)
		# At the gate's road sample they turn in and are gone.
		if (student.at - student.goal) * student.way >= 0.0:
			student.body.queue_free()
			students.remove_at(i)

# --- The lost student card ---

func _box(size: Vector3, at: Vector3, colour: Color, yaw := 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = 0.85
	mesh.material_override = paint
	world.add_child(mesh)
	mesh.global_position = at
	mesh.rotation.y = yaw
	return mesh

func _build_lost_card() -> void:
	var walk: float = gate_road.walk
	var side := _roadside(LOST_AT, 1.0, walk * 0.55)
	var yaw := atan2(side.tangent.x, side.tangent.z)
	# A stone bench at the back of the pavement, the student by it, the card under the far end.
	var back := _roadside(LOST_AT, 1.0, walk - 0.35)
	# Along the pavement, clear of the lamp post at the sample itself.
	bench_at = back.at + side.tangent * BENCH_SHIFT
	var stone := Color(0.62, 0.6, 0.56)
	# The boxes' long side (local X) along the street.
	var along := yaw + PI * 0.5
	_box(Vector3(1.8, 0.08, 0.45), bench_at + Vector3(0, 0.45, 0), stone, along)
	_box(Vector3(1.8, 0.4, 0.06), bench_at + side.normal * 0.2 + Vector3(0, 0.68, 0), stone, along)
	for end in [-0.7, 0.7]:
		_box(Vector3(0.12, 0.42, 0.4), bench_at + side.tangent * end + Vector3(0, 0.21, 0), stone.darkened(0.1), along)
	lost_student = Person.new()
	lost_student.look = "Female_Child_01"
	lost_student.height = 1.5
	lost_student.motion = "idle"
	world.add_child(lost_student)
	lost_student.global_position = side.at + side.tangent * (BENCH_SHIFT - 1.6)
	lost_student.rotation.y = yaw + PI * 0.5
	lost_card = _box(Vector3(0.09, 0.01, 0.06), bench_at + side.tangent * 1.3 + side.normal * 0.15 + Vector3(0, 0.02, 0), Color(0.92, 0.94, 0.98), yaw + 0.4)
	lost_card.hide()
	world.add_interaction(lost_student.global_position, "Hỏi chuyện bạn học sinh", meet_student)

func _interaction(action: Callable) -> Dictionary:
	for entry in world.interactions:
		if entry.action == action:
			return entry
	return {}

func meet_student() -> void:
	var name_text := State.who(story, "student")
	if card_state == "found":
		State.mark(gear, "helped_student_card")
		State.relate(gear, "student_card")
		State.save(gear)
		card_state = "done"
		_interaction(meet_student).label = "Chào bạn học sinh"
		await choices.say(name_text, "Female_Child_01", [[name_text, State.line(story, "card_thanks", "cảm ơn Peter vì tìm được thẻ")]])
		world.hud.show_hint("Bạn học sinh cảm ơn bạn · quan hệ +1", 4.0)
		return
	if card_state == "looking":
		world.hud.show_hint("Thẻ rơi đâu đó quanh ghế đá", 3.0)
		return
	if card_state == "done":
		await choices.say(name_text, "Female_Child_01", [[name_text, State.line(story, "card_after", "chào lại, rủ đi nhanh kẻo muộn")]])
		return
	var picked: int = await choices.talk(name_text, "Female_Child_01", [[name_text, State.line(story, "card_ask", "loay hoay tìm đồ, hỏi Peter có thấy gì rơi không")]],
		["Dừng lại giúp", "Chỉ đường rồi đi tiếp", "Bỏ qua"])
	match picked:
		0:
			await choices.say(name_text, "Female_Child_01", [["Bạn", "Bạn đang tìm gì vậy?"], [name_text, State.line(story, "card_lost", "bị rơi thẻ học sinh lúc ngồi ở ghế đá")]])
			card_state = "looking"
			lost_card.show()
			world.add_interaction(lost_card.global_position, "Nhặt thẻ học sinh", pick_card, true)
			_interaction(meet_student).label = "Bạn học sinh đang tìm thẻ"
			world.hud.show_hint("Tìm thẻ học sinh quanh ghế đá", 4.0)
		1:
			card_state = "done"
			State.mark(gear, "pointed_student")
			State.save(gear)
			_interaction(meet_student).label = "Chào bạn học sinh"
			await choices.say(name_text, "Female_Child_01", [["Bạn", "Thử hỏi ở phòng giám thị xem, đồ rơi hay được gửi ở đó."], [name_text, State.line(story, "card_pointed", "cảm ơn, sẽ ghé phòng giám thị")]])
		2:
			card_state = "done"
			_interaction(meet_student).label = "Chào bạn học sinh"

func pick_card() -> void:
	if card_state != "looking":
		return
	card_state = "found"
	lost_card.hide()
	world.interactions.erase(_interaction(pick_card))
	world.spend(SEARCH_MINUTES)
	_interaction(meet_student).label = "Trả thẻ học sinh"
	world.hud.show_hint("Tìm thấy thẻ học sinh dưới ghế đá · đem trả cho bạn ấy", 4.0)

# --- The notice board by the gate ---

func _build_notice() -> void:
	var side := _roadside(NOTICE_AT, -1.0, gate_road.walk - 0.25)
	var yaw := atan2(side.normal.x, side.normal.z) + PI
	var post := Color(0.25, 0.25, 0.27)
	for end in [-0.7, 0.7]:
		_box(Vector3(0.07, 1.9, 0.07), side.at + side.tangent * end + Vector3(0, 0.95, 0), post, yaw)
	_box(Vector3(1.6, 1.0, 0.05), side.at + Vector3(0, 1.45, 0), Color(0.62, 0.45, 0.28), yaw)
	for i in range(6):
		var across: float = -0.5 + (i % 3) * 0.5
		var up: float = 1.68 - (i / 3) * 0.45
		_box(Vector3(0.3, 0.38, 0.01), side.at + side.tangent * across - side.normal * 0.04 + Vector3(0, up, 0), [Color(0.96, 0.95, 0.9), Color(0.95, 0.9, 0.7), Color(0.85, 0.92, 0.95)][i % 3], yaw)
	world.add_interaction(side.at - side.normal * 0.6, "Xem bảng thông báo", read_notice)

func read_notice() -> void:
	while true:
		var picked: int = await choices.card("Bảng thông báo · Trường NEH", State.line(story, "notice_board", "bảng thông báo trước cổng trường"), [
			"Xem lịch học", "Xem lịch hoạt động câu lạc bộ", "Xem thông báo mất đồ", "Thôi"])
		match picked:
			0:
				State.mark(gear, "day2_schedule_checked")
				State.note(gear, "schedule", "Lịch học hôm nay", timetable_text(), true)
				State.save(gear)
				await choices.card("Lịch học", timetable_text(), ["Quay lại"], "Đã ghi vào sổ")
			1:
				var clubs := State.line(story, "notice_clubs", "giờ sinh hoạt các câu lạc bộ cờ vua, truyện tranh, nhảy xa vào giờ nghỉ trưa và sau giờ học")
				State.note(gear, "clubs", "Lịch câu lạc bộ", clubs, true)
				State.save(gear)
				await choices.card("Lịch câu lạc bộ", clubs, ["Quay lại"], "Đã ghi vào sổ")
			2:
				var lost := State.line(story, "notice_lost", "thông báo mất đồ của trường")
				if not State.has(gear, "helped_student_card"):
					lost += "\n· Một bạn báo mất thẻ học sinh trên đường tới trường."
				State.note(gear, "lost_property", "Thông báo mất đồ", lost, true)
				State.save(gear)
				await choices.card("Thông báo mất đồ", lost, ["Quay lại"], "Đã ghi vào sổ")
			_:
				return

# Through the gate: the school by day, at the town's time.
func enter_school() -> void:
	if entering:
		return
	entering = true
	world.ending = true
	world.job.abort()
	world.bar.abort()
	world.clear_nav()
	world.phone.lower()
	world.player.enabled = false
	world.hud.banner.modulate.a = 0.0
	world.hud.banner.text = "NGÀY %d\n%s · Trường NEH" % [int(gear.get("school_day", 2)), world.clock_text()]
	var tween := create_tween()
	tween.tween_property(world.hud.fade, "modulate:a", 1.0, 1.0)
	tween.parallel().tween_property(world.hud.banner, "modulate:a", 1.0, 1.0)
	await tween.finished
	await get_tree().create_timer(1.0).timeout
	get_tree().set_meta("school_day", true)
	get_tree().set_meta("school_day_minute", world.minutes)
	preload("res://scripts/day/loading_screen.gd").go(get_tree(), "res://scenes/school_runtime.tscn", "Đang vào trường")
