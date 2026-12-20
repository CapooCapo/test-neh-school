extends Node
# The evening after a school day (Ngày 2 onwards), in the town (the Ngày 2 flow, PART 9-10):
#  - From 17:30 the time is Peter's: part-time work pays and adds khéo léo (the courier, the café,
#    town_world.gd job_done; and two stalls at Chợ Bến Trầu: fixing a radio, sorting books).
#  - 20:30 the group writes on Tili: they meet at Trà Đá Bác Lực. There everyone says what they
#    found; Peter shares all he knows, only what is checked, keeps some back, or asks first. Then
#    the group decides: "10 giờ tối nay" (22:00 at the school gate, Đêm 2) or "Để khi khác" (home
#    to sleep, the next school day). Still not there at 21:30, the group meets by phone.
#  - Before the decision the school gate only gives a hint.
# Every line is a placeholder until the story is written (data/school_day.json "lines").
const Gear := preload("res://scripts/night_gear.gd")
const State := preload("res://scripts/day/day_state.gd")
const Choices := preload("res://scripts/day/town_choices.gd")
const START_MINUTE := 17 * 60 + 30
const MEETING_MINUTE := 20 * 60 + 30
const LATE_MEETING_MINUTE := 21 * 60 + 30
const NIGHT_MINUTE := 22 * 60
const GATE := Vector3(262, 0, 26)
const OUTSIDE_GATE := Vector3(256.0, 0, 26.0)
const MEETING_PLACE := "stall"
const JOB_PLACE := "market"
const REPAIR_PAY := 6
const BOOKS_PAY := 5
# The radio's faults: which part, and how it shows.
const FAULTS := [
	{"part": "Dây nguồn", "sign": "Bật không lên, đèn báo tắt hẳn. Lắc nhẹ dây thì đèn chớp."},
	{"part": "Cầu chì", "sign": "Bật không lên, có mùi khét nhẹ ở hộp nguồn."},
	{"part": "Loa", "sign": "Đèn báo sáng, kim dò đài chạy nhưng không có tiếng."},
	{"part": "Núm dò đài", "sign": "Có tiếng rè, vặn núm mãi không đổi kênh."}]
const CHECKS := ["Dây nguồn", "Cầu chì", "Loa", "Núm dò đài"]
# Books to shelve by section.
const SHELVES := ["Giáo khoa", "Truyện tranh", "Từ điển", "Lịch sử địa phương"]
const BOOKS := [["Toán 11", 0], ["Truyện tranh tập 7", 1], ["Từ điển Anh–Việt", 2], ["Bến Trầu xưa và nay", 3], ["Vật lý 11", 0], ["Từ điển Hán–Việt", 2]]
var world: Node3D
var gear: Dictionary
var story := {}
var choices: Choices
# "": not decided yet; "tonight" or "later".
var plan := ""
var home_door := Vector3.ZERO
var meeting_at := Vector3.ZERO
var repair_at := Vector3.ZERO
var books_at := Vector3.ZERO
var leaving := false
var messaged := false
var met := false
var rng := RandomNumberGenerator.new()

func setup(town: Node3D) -> void:
	world = town
	name = "SchoolEvening"
	gear = world.story.gear
	story = State.load_story()
	rng.randomize()
	choices = Choices.new()
	add_child(choices)
	choices.setup(world)
	# Decided already (a reload after the meeting): the plan stands.
	plan = str(gear.get("night_plan", ""))
	if not plan in ["tonight", "later"]:
		plan = ""
	met = plan != ""
	messaged = met
	var tree := world.get_tree()
	var from_school := float(tree.get_meta("school_evening_minute", START_MINUTE))
	if tree.has_meta("school_evening_minute"):
		tree.remove_meta("school_evening_minute")
	world.minutes = maxi(START_MINUTE, int(from_school))
	var lot: Dictionary = world.plan.place_lot("home")
	var door: Vector2 = lot.front - lot.normal * 0.5
	home_door = Vector3(door.x, 0, door.y)
	world.player.global_position = OUTSIDE_GATE
	world.player.look_yaw = PI / 2
	world.player.heading = PI / 2
	# The scooter was left by the gate this morning.
	world.player.bike.global_position = OUTSIDE_GATE + Vector3(0, 0, 2.2)
	world.player.bike.rotation.y = PI / 2
	# Home on the school's bus (school_day.gd): off at the Hẻm 31 stop, the scooter brought home.
	if tree.has_meta("school_evening_bus"):
		tree.remove_meta("school_evening_bus")
		if world.get("shuttle") != null:
			var stop: Vector3 = world.shuttle.stops[1]
			world.player.global_position = stop + Vector3(0, 0.1, 0)
			world.player.bike.global_position = stop + Vector3(1.5, 0, 2.0)
			world.shuttle.leg = 0
			world.shuttle.travelled = world.shuttle.lengths[0]
			world.shuttle.waiting = world.shuttle.WAIT
			world.shuttle._place()
	world.add_interaction(home_door, "Về nhà", rest_at_home)
	meeting_at = _front_of(MEETING_PLACE, 1.6)
	world.add_interaction(meeting_at, "Chỗ hẹn của nhóm · Trà Đá Bác Lực", at_meeting, true)
	repair_at = _front_of(JOB_PLACE, -2.6)
	world.add_interaction(repair_at, "Sạp sửa đồ điện · làm thêm", repair_job)
	books_at = _front_of(JOB_PLACE, 2.6)
	world.add_interaction(books_at, "Sạp sách cũ · làm thêm", bookstore_job)

# In front of a place's lot, `side` metres along its street front.
func _front_of(place: String, side: float) -> Vector3:
	var lot: Dictionary = world.plan.place_lot(place)
	if lot.is_empty():
		return OUTSIDE_GATE
	var normal: Vector2 = lot.normal
	var along := Vector2(-normal.y, normal.x)
	var at: Vector2 = lot.front - normal * 0.6 + along * side
	return Vector3(at.x, 0, at.y)

func line(key: String, about: String) -> String:
	return State.line(story, key, about)

func who(part: String) -> String:
	return State.who(story, part)

func objective() -> Dictionary:
	if plan == "":
		if world.minutes < MEETING_MINUTE:
			return {"text": "Tự do tới 20:30 · làm thêm (giao hàng, cà phê, sạp ở chợ)\n20:30 họp nhóm ở Trà Đá Bác Lực", "position": meeting_at}
		return {"text": "%s · cả nhóm đang đợi ở Trà Đá Bác Lực" % world.clock_text(), "position": meeting_at}
	if plan == "tonight":
		if world.minutes < NIGHT_MINUTE:
			return {"text": "Tự do tới 22:00 · 22:00 gặp nhóm ở cổng Trường NEH", "position": GATE}
		return {"text": "22:00 · cả nhóm đang đợi ở cổng trường", "position": GATE}
	return {"text": "Về nhà nghỉ · hẹn nhóm hôm khác", "position": home_door}

func hint() -> String:
	var when := "20:30 họp nhóm" if plan == "" else ("tối nay 22:00 vào trường" if plan == "tonight" else "hẹn hôm khác")
	return "%s · Tan học · %d$ · khéo léo %d · %s" % [world.clock_text(), int(gear.money), int(gear.get("skill", 0)), when]

func gate_label() -> String:  # same wording as town_story.gd _gate_label
	return {"later": "Cổng trường đã khóa", "tonight": "Vào trường cùng nhóm · Đêm 2"}.get(plan, "Cổng Trường NEH")

func _process(_delta: float) -> void:
	if leaving or world.ending:
		return
	if not messaged and world.minutes >= MEETING_MINUTE:
		messaged = true
		_message_group()
	if not met and world.minutes >= LATE_MEETING_MINUTE and not choices.is_open():
		met = true
		_meeting(true)

func _message_group() -> void:
	var tili: Control = world.phone.tili
	if tili != null:
		if not tili.threads.has("nhom"):
			tili.add_thread("nhom", "Nhóm 4 đứa", "4 thành viên", Color(0.36, 0.52, 0.62), "N")
		tili.receive("nhom", "%s: %s" % [who("careful"), line("evening_message", "20:30 cả nhóm gặp nhau ở Trà Đá Bác Lực nhé")])
	world.hud.show_hint("Tili · Nhóm 4 đứa: 20:30 họp ở Trà Đá Bác Lực", 6.0)

# The gate: through it with the group tonight (waiting until 22:00 if early); before the meeting,
# a hint only.
func at_gate() -> void:
	if plan == "":
		world.hud.show_hint("Cả nhóm chưa quyết định gì · 20:30 họp ở Trà Đá Bác Lực", 4.0)
		return
	if plan != "tonight":
		world.hud.show_hint("Cả nhóm đã hẹn hôm khác · về nhà nghỉ đi", 4.0)
		return
	_leave("ĐÊM 2\n22:00 · Cổng Trường NEH" if world.minutes <= NIGHT_MINUTE else "ĐÊM 2\n%s · Cổng Trường NEH" % world.clock_text(), _to_night)

func rest_at_home() -> void:
	if plan == "later":
		_leave("Ngày %d\n06:30" % (int(gear.get("school_day", 2)) + 1), _to_next_day)
		return
	if plan == "":
		var picked: int = await choices.card("Về nhà · %s" % world.clock_text(), "Chưa họp nhóm (20:30 ở Trà Đá Bác Lực).", ["Nghỉ tới 20:15", "Ra ngoài tiếp"])
		if picked == 0 and world.minutes < MEETING_MINUTE - 15:
			world.spend(MEETING_MINUTE - 15 - world.minutes)
			world.hud.show_hint("20:15 · ra Trà Đá Bác Lực gặp nhóm", 5.0)
		return
	if world.minutes < NIGHT_MINUTE - 15:
		world.spend(NIGHT_MINUTE - 15 - world.minutes)
		world.hud.show_hint("21:45 · tới cổng trường gặp nhóm", 5.0)

# 22:00 came round in the town (town_world.gd spend).
func day_over() -> void:
	if plan == "":
		# Never at the meeting: the group put it off.
		_decide(1)
	if plan == "later":
		rest_at_home()
	else:
		world.hud.show_hint("22:00 rồi · cả nhóm đang đợi ở cổng trường", 6.0)

# --- The meeting ---

func at_meeting() -> void:
	if met:
		world.hud.show_hint("Đã họp xong · " + ("22:00 gặp ở cổng trường" if plan == "tonight" else "hẹn hôm khác"), 4.0)
		return
	if world.minutes < MEETING_MINUTE:
		var picked: int = await choices.card("Trà Đá Bác Lực · %s" % world.clock_text(), "Chưa ai tới. Nhóm hẹn 20:30.", ["Ngồi đợi tới 20:30", "Đi làm việc khác"])
		if picked != 0 or met:
			return
		world.spend(MEETING_MINUTE - world.minutes)
		if not messaged:
			messaged = true
			_message_group()
	met = true
	await _meeting(false)

func _meeting(by_phone: bool) -> void:
	var where := "Tili · họp qua điện thoại" if by_phone else "Trà Đá Bác Lực · %s" % world.clock_text()
	if by_phone:
		await choices.card(where, line("meeting_by_phone", "Peter chưa tới, cả nhóm gọi điện họp nhanh"), ["Nghe máy"])
	var said := []
	for part in ["worried", "careful", "contractor"]:
		said.append([who(part), line("meeting_" + part, "%s kể điều mình tìm được hôm nay" % who(part)), State.look(part)])
	if by_phone:
		await choices.card(where, "\n\n".join(said.map(func(entry: Array) -> String: return "%s: %s" % [entry[0], entry[1]])), ["Tiếp"])
	else:
		await choices.say(who("worried"), State.look("worried"), said)
	await _share()
	var picked: int = await choices.card(where, "%s\n\n%s" % [line("meeting_ask", "%s hỏi: tối nay có vào trường không?" % who("worried")), _tally()], [
		"10 giờ tối nay · gặp ở cổng trường", "Để khi khác"], "Tối nay là Đêm 2, để khi khác là thêm một ngày đi học")
	_decide(picked)
	world.hud.show_hint(objective().text, 6.0)

# What Peter knows and how much of it is checked.
func _tally() -> String:
	var notes: Array = gear.get("notes", [])
	var checked := notes.filter(func(entry: Dictionary) -> bool: return entry.verified).size()
	return "Sổ ghi chép: %d mục · %d đã xác minh · %d chưa xác minh" % [notes.size(), checked, notes.size() - checked]

func _share() -> void:
	while true:
		var picked: int = await choices.card("Chia sẻ với nhóm", "%s\n\n%s" % [line("meeting_share", "tới lượt Peter kể những gì mình biết"), _tally()], [
			"Chia sẻ toàn bộ thông tin", "Chỉ chia sẻ thông tin đã xác minh", "Giữ lại một số thông tin", "Hỏi ý kiến từng người trước"])
		if picked == 3:
			for part in ["worried", "careful", "contractor"]:
				await choices.card(who(part), line("share_ask_" + part, "%s nói nên chia sẻ thế nào" % who(part)), ["Tiếp"])
			continue
		for flag in ["group_shared_all_info", "group_shared_verified_only", "group_kept_info"]:
			State.clear(gear, flag)
		match picked:
			0:
				State.mark(gear, "group_shared_all_info")
				for part in ["worried", "careful", "contractor"]:
					State.relate(gear, part)
				await choices.card("Chia sẻ toàn bộ", line("share_all", "cả nhóm biết hết, vài tin chưa xác minh làm mọi người lo"), ["Tiếp"])
			1:
				State.mark(gear, "group_shared_verified_only")
				State.relate(gear, "careful")
				await choices.card("Chỉ thông tin đã xác minh", line("share_verified", "%s đồng tình, cả nhóm bình tĩnh hơn" % who("careful")), ["Tiếp"])
			_:
				State.mark(gear, "group_kept_info")
				await choices.card("Giữ lại", line("share_kept", "Peter giữ vài điều cho riêng mình"), ["Tiếp"])
		State.save(gear)
		return

func _decide(picked: int) -> void:
	met = true
	State.clear(gear, "night2_confirmed")
	State.clear(gear, "night2_postponed")
	plan = "tonight" if picked == 0 else "later"
	State.mark(gear, "night2_confirmed" if plan == "tonight" else "night2_postponed")
	gear.night_plan = plan
	State.save(gear)
	# The gate's and home's labels follow the plan.
	for entry in world.interactions:
		if entry.label in ["Cổng Trường NEH", "Cổng trường đã khóa", "Vào trường cùng nhóm · Đêm 2"]:
			entry.label = gate_label()
		elif entry.position == home_door:
			entry.label = "Về nhà ngủ · sang ngày mới" if plan == "later" else "Về nhà nghỉ tới 21:45"

# --- Work at the market's stalls ---

func _today() -> int:
	return int(gear.get("school_day", 2))

# The electronics stall: tell from how a radio fails which part to check.
func repair_job() -> void:
	if State.has(gear, "repair_done_%d" % _today()):
		world.hud.show_hint("Hôm nay sạp không còn đồ cần sửa", 3.0)
		return
	var picked: int = await choices.card("Sạp sửa đồ điện", line("repair_offer", "chủ sạp nhờ sửa một chiếc radio cũ") + "\n\nCông: %d$ · khoảng 30 phút." % REPAIR_PAY, ["Nhận việc", "Thôi"])
	if picked != 0:
		return
	var fault: Dictionary = FAULTS[rng.randi_range(0, FAULTS.size() - 1)]
	var tries := 0
	while true:
		var guess: int = await choices.card("Sửa radio · lần kiểm tra %d" % (tries + 1), "Triệu chứng: %s\n\nKiểm tra bộ phận nào?" % fault.sign, CHECKS + ["Bỏ dở"])
		if guess >= CHECKS.size():
			return
		tries += 1
		world.spend(5)
		if CHECKS[guess] == fault.part:
			break
		await choices.card("Sửa radio", "%s vẫn tốt. Đọc lại triệu chứng." % CHECKS[guess], ["Kiểm tra tiếp"])
	world.spend(15)
	State.mark(gear, "repair_done_%d" % _today())
	var first := State.mark(gear, "repair_job_completed")
	gear.money = int(gear.money) + REPAIR_PAY
	var reward := "+%d$" % REPAIR_PAY
	if first or tries == 1:
		State.train(gear)
		reward += " · +1 khéo léo (%d)" % int(gear.skill)
	State.save(gear)
	await choices.card("Radio chạy rồi", "Hỏng ở: %s.\n%s\n\n%s" % [fault.part, line("repair_done", "chủ sạp trả công, khen tay nghề"), reward], ["Đóng"])

# The secondhand bookstall: shelve books by section; the first time, a customer asks after something.
func bookstore_job() -> void:
	if State.has(gear, "books_done_%d" % _today()):
		world.hud.show_hint("Hôm nay sạp sách đã gọn gàng", 3.0)
		return
	var picked: int = await choices.card("Sạp sách cũ", line("books_offer", "cô chủ sạp nhờ xếp sách mới nhập lên kệ") + "\n\nCông: %d$ · khoảng 25 phút." % BOOKS_PAY, ["Nhận việc", "Thôi"])
	if picked != 0:
		return
	var pile: Array = BOOKS.duplicate()
	for i in range(pile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Array = pile[i]
		pile[i] = pile[j]
		pile[j] = swap
	var wrong := 0
	for i in range(pile.size()):
		var book: Array = pile[i]
		var shelf: int = await choices.card("Xếp sách · %d/%d" % [i + 1, pile.size()], "\"%s\" để kệ nào?" % book[0], SHELVES + ["Bỏ dở"])
		if shelf >= SHELVES.size():
			return
		world.spend(4)
		if shelf != book[1]:
			wrong += 1
			await choices.card("Xếp sách", "Không phải kệ này: \"%s\" thuộc kệ %s." % [book[0], SHELVES[book[1]]], ["Tiếp"])
	State.mark(gear, "books_done_%d" % _today())
	var first := State.mark(gear, "bookstore_job_completed")
	var pay := BOOKS_PAY if wrong <= 1 else BOOKS_PAY - 2
	gear.money = int(gear.money) + pay
	var text := "Xếp sai %d cuốn.\n%s\n\n+%d$" % [wrong, line("books_done", "cô chủ sạp trả công"), pay]
	if first:
		State.note(gear, "bookstall_customer", "Khách ở sạp sách cũ", line("books_customer", "một vị khách hỏi mua tài liệu cũ về Trường NEH"), false)
		text += "\n\n" + line("books_customer", "một vị khách hỏi mua tài liệu cũ về Trường NEH") + "\n(Ghi vào sổ · chưa xác minh)"
	State.save(gear)
	await choices.card("Xong việc", text, ["Đóng"])

func _leave(banner: String, then: Callable) -> void:
	if leaving:
		return
	leaving = true
	world.ending = true
	world.job.abort()
	world.bar.abort()
	world.clear_nav()
	world.phone.lower()
	world.player.enabled = false
	world.hud.banner.modulate.a = 0.0
	world.hud.banner.text = banner
	var tween := create_tween()
	tween.tween_property(world.hud.fade, "modulate:a", 1.0, 1.0)
	tween.parallel().tween_property(world.hud.banner, "modulate:a", 1.0, 1.0)
	await tween.finished
	await get_tree().create_timer(1.0).timeout
	then.call()

func _to_night() -> void:
	var tree := get_tree()
	tree.remove_meta("school_evening")
	tree.set_meta("cement_night", true)
	preload("res://scripts/day/loading_screen.gd").go(tree, "res://scenes/school_runtime.tscn", "22:00 · Cổng trường")

func _to_next_day() -> void:
	gear.school_day = _today() + 1
	gear.night_plan = ""
	for flag in ["night2_confirmed", "night2_postponed"]:
		State.clear(gear, flag)
	Gear.write(gear)
	var tree := get_tree()
	tree.remove_meta("school_evening")
	tree.set_meta("school_day", true)
	preload("res://scripts/day/loading_screen.gd").go(tree, "res://scenes/town.tscn", "Sáng hôm sau")
