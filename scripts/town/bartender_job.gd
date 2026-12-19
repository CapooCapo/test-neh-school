extends Node
# Nhân viên pha chế ở Cà Phê Bến Sông: the second part-time job.
#
# Getting it follows the same road as the courier's: Culi24h lists it, applying makes the owner (Bơ Tồ)
# text on Tili (do you know how to make coffee, then a time to come in), and turning up on time is the
# interview. Day 1 is the day the job is posted: once hired the player can come in and work any time that
# day. From day 2 on the player only works when Bơ Tồ calls: some days are busy (two calls, more
# customers), some normal (one call), some quiet (none). A call is a Tili text; saying
# yes means turning up within CALL_WINDOW minutes, and E at his steel table then starts the shift
# (bar_counter.gd): customers come, each drink is made by hand and judged out of 10 (rules in
# scripts/town/bar/). Pay is 15$ per game hour worked; a tip of 3$ a cup is paid only when every cup of the
# shift was a perfect 10.
const BarService := preload("res://scripts/town/bar_service.gd")
const BarCounter := preload("res://scripts/town/bar_counter.gd")
const BarData := preload("res://scripts/town/bar/bar_data.gd")
const Gear := preload("res://scripts/night_gear.gd")
const NAME := "Bơ Tồ"
const LOOK := "Male_Adult_08"
const SHORT := "Cà Phê Bến Sông"
const JOB_ID := "bar"
const THREAD := "bar"
const WAGE := 15
const CUSTOMERS := 6
# The café's regulars, and how far from its front its tables reach.
const REGULARS := ["Female_Adult_11", "Male_Adult_02", "Female_Adult_05", "Male_Adult_06"]
const CAFE_REACH := 5.0
const DAY_END := 22 * 60
const MIN_DAY_LEFT := 150
const REPLY_DELAY := 3.0
const SCREEN_REPLIES := ["Dạ rồi ạ, em pha được", "Chưa ạ, nhưng em học nhanh", "Em xin rút hồ sơ ạ"]
const SLOT_REPLIES := ["Dạ được ạ", "Giờ đó em chưa tiện, anh hẹn giờ khác giúp em"]
const CALL_REPLIES := ["Dạ em tới ngay", "Hôm nay em bận rồi ạ"]
# Minutes the player has to reach the café after the call.
const CALL_WINDOW := 60
# What a day at the café is like: when Bơ Tồ texts for help, and how many customers that shift brings.
const DAYS := {
	"hiring": {"calls": [], "customers": 6, "walk_in": true},
	"busy": {"calls": [10 * 60, 16 * 60], "customers": 8},
	"normal": {"calls": [15 * 60], "customers": 6},
	"quiet": {"calls": [], "customers": 0},
}
var world: Node3D
var service: Control
var counter: Node3D
var menu_card: Control
var _entry := {}
var _table_entry := {}
var _board_entry := {}
var _clip_entry := {}
var _seat_entry := {}         # E at the seated customer: take the order, hand the drink over
var _dining_table := {}
var _spot := Vector3.ZERO
var _chat := ""               # what the owner's last text waits for: "screen", "slot", "call" or ""
var _chatted := false
var _proposed := -1
var _call_deadline := -1       # an unanswered call: answer and arrive by this minute
var _call_size := 0
var _buzz: AudioStreamPlayer

func setup(town: Node3D) -> void:
	world = town
	_spot = world.story.people["khoa"].global_position
	_entry = {"position": _spot, "label": _label(), "action": talk, "priority": true}
	_buzz = AudioStreamPlayer.new()
	_buzz.stream = load("res://assets/audio/phone_buzz.wav")
	_buzz.volume_db = -8.0
	add_child(_buzz)
	_build_counter()
	world.phone.reply_chosen.connect(_on_reply)
	jobs_app().applied.connect(_on_applied)
	var gear: Dictionary = _gear()
	if gear.bar_applied and gear.bar_appt < 0 and not gear.bar_hired:
		_text_later(REPLY_DELAY, _send_screening)
	_sync_app()
	_sync_entry()

# The steel table by the café: where Bơ Tồ's drinks are made, with its recipe board beside it.
func _build_counter() -> void:
	var lot: Dictionary = world.plan.place_lot("cafe")
	var across := Vector2(-lot.normal.y, lot.normal.x)
	var at: Vector2 = lot.front - lot.normal * 1.2 + across * 3.4
	counter = BarCounter.new()
	counter.name = "BarCounter"
	world.add_child(counter)
	counter.build(world.hud)
	counter.global_position = Vector3(at.x, world.plan.ground(at) + 0.875, at.y)
	# Turned a quarter to the right of facing the street (the player asked for it this way).
	counter.rotation.y = atan2(-lot.normal.x, -lot.normal.y) - PI * 0.5
	# Walkers on the pavement go round the table, the board, the customer's place and the bartender's.
	for block in [[Vector3.ZERO, 0.75], [BarCounter.BOARD_POS, 0.4], [BarCounter.CUSTOMER_POS, 0.35], [Vector3(0.0, 0.0, 0.85), 0.35]]:
		world.life.add_obstacle(counter.to_global(block[0]), block[1])
	var table_spot: Vector3 = counter.to_global(Vector3(0.2, -0.875, 0.85))
	var clip_spot: Vector3 = counter.to_global(Vector3(-0.5, -0.875, 0.85))
	var board_spot: Vector3 = counter.to_global(Vector3(BarCounter.BOARD_POS.x + 0.1, -0.875, -0.75))
	_table_entry = {"position": table_spot, "label": "Quầy pha chế", "action": use_counter, "priority": true}
	_clip_entry = {"position": clip_spot, "label": "Đọc công thức", "action": read_clipboard, "priority": true}
	_board_entry = {"position": board_spot, "label": "Xem thực đơn", "action": read_menu, "priority": true}
	for entry in [_table_entry, _clip_entry, _board_entry]:
		world.interactions.append(entry)
	counter.reading_changed.connect(_on_reading)
	counter.left_counter.connect(_on_left_counter)
	counter.customer_arrived.connect(func(_seated: bool):
		# The shift's own hint line says what to do; a buzz tells a player who is away that someone came.
		if service != null and counter.away:
			_buzz.play())
	_seat_entry = {"position": counter.global_position, "label": "", "action": seat_action, "priority": true}
	_dine_setup(lot)

# The café's own table where seated customers wait: the nearest set of table and chairs, cleared of the
# street's usual diners, with the seat that looks toward the counter.
func _dine_setup(lot: Dictionary) -> void:
	var best := {}
	var best_distance := INF
	var here := Vector2(counter.global_position.x, counter.global_position.z)
	for table in world.builder.tables:
		var at := Vector2(table.frame.origin.x, table.frame.origin.z)
		var distance := at.distance_to(here)
		if distance < best_distance and distance > 2.0 and not _has_game(table):
			best = table
			best_distance = distance
	if best.is_empty() or best_distance > 40.0:
		return
	_dining_table = best
	_clear_diners(best)
	var seat := 0
	var closest := -INF
	for n in range(4):
		var out: Vector2 = best.along.rotated(n * PI * 0.5)
		var toward := (here - Vector2(best.frame.origin.x, best.frame.origin.z)).normalized().dot(out)
		if toward > closest:
			closest = toward
			seat = n
	var facing: Vector2 = best.along.rotated(seat * PI * 0.5)
	var spot: Vector3 = best.frame.origin + Vector3(facing.x, 0.0, facing.y) * world.builder.CHAIR_OFFSET
	counter.dining = {"seat": func(look: String) -> Node3D: return world.diners._seat(best, seat, look), "spot": spot}
	_seat_entry.position = spot
	_seat_regulars(lot, best, seat)

# The café is never empty, shift or not: a pair over iced coffee at its other table, and one regular at the
# dining table on a chair beside the one kept for the player's customers.
func _seat_regulars(lot: Dictionary, dining: Dictionary, kept: int) -> void:
	var looks := 0
	world.diners._add_diner(dining, (kept + 1) % 4, "coffee", REGULARS[looks])
	for table in world.builder.tables:
		if table == dining or _has_game(table):
			continue
		if Vector2(table.frame.origin.x, table.frame.origin.z).distance_to(lot.front) > CAFE_REACH:
			continue
		_clear_diners(table)
		for seat in [0, 2]:
			looks += 1
			world.diners._add_diner(table, seat, "coffee", REGULARS[looks % REGULARS.size()])

func _has_game(table: Dictionary) -> bool:
	for game in world.diners.games:
		if (game.board as Node3D).global_position.distance_to(table.frame.origin) < 1.5:
			return true
	return false

func _clear_diners(table: Dictionary) -> void:
	for diner in world.diners.diners.duplicate():
		if (diner.body as Node3D).global_position.distance_to(table.frame.origin) < 1.6:
			for prop in diner.props:
				if is_instance_valid(prop):
					prop.queue_free()
			diner.body.queue_free()
			world.diners.diners.erase(diner)

func _gear() -> Dictionary:
	return world.story.gear

func jobs_app() -> Control:
	return world.phone.extras["culi"]

func _clock(minute: int) -> String:
	return "%02d:%02d" % [minute / 60, minute % 60]

func _day_left() -> int:
	return DAY_END - world.minutes

# ---- busy days and calls ----------------------------------------------------------------------

func today() -> int:
	return int(_gear().get("town_day", 1))

# "hiring" (day 1: the job is posted, apply and come in to work), then "busy", "normal" or "quiet", each
# day by its own number.
static func day_kind(day: int) -> String:
	if day <= 1:
		return "hiring"
	var rng := RandomNumberGenerator.new()
	rng.seed = day * 7919 + 17
	var roll := rng.randf()
	return "busy" if roll < 0.35 else ("normal" if roll < 0.75 else "quiet")

# Bơ Tồ has called and the player said yes, and there is still time to turn up.
func on_call() -> bool:
	var until: int = _gear().bar_call_until
	return until >= 0 and world.minutes <= until

# A shift can be started now: on the hiring day by just coming in, later only on a call.
func can_work() -> bool:
	if not _gear().bar_hired:
		return false
	return on_call() or DAYS[day_kind(today())].get("walk_in", false)

# How many customers the shift that can start now brings.
func shift_size() -> int:
	return int(_gear().bar_call_size) if on_call() else int(DAYS[day_kind(today())].customers)

# Every frame: a call goes out when its time comes; a call nobody came for is called off.
func _check_calls() -> void:
	var gear: Dictionary = _gear()
	if not gear.bar_hired or service != null:
		return
	if gear.bar_call_until >= 0 and world.minutes > gear.bar_call_until:
		gear.bar_call_until = -1
		gear.bar_call_size = 0
		Gear.write(gear)
		_text_later(0.5, func(): _say("Quá giờ rồi em, anh tự xoay được. Lần sau nhé.", [], ""))
		_sync_app()
		return
	if _chat == "call" and world.minutes > _call_deadline:
		_chat = ""
		world.phone.clear_replies()
		_text_later(0.5, func(): _say("Thôi anh gọi người khác rồi. Lần sau nhé.", [], ""))
		_sync_app()
		return
	if _chat != "" or gear.bar_call_until >= 0 or world.job.in_conversation():
		return
	var day: Dictionary = DAYS[day_kind(today())]
	for slot in day.calls:
		var key := "%d:%d" % [today(), slot]
		if gear.bar_called.has(key) or world.minutes < slot:
			continue
		gear.bar_called.append(key)
		Gear.write(gear)
		# A call whose time went by while the player could not have come (not hired yet, a shift on) is skipped.
		if world.minutes > slot + CALL_WINDOW or _day_left() < MIN_DAY_LEFT:
			continue
		_send_call(day.customers)
		return

func _send_call(customers: int) -> void:
	_call_size = customers
	_call_deadline = world.minutes + CALL_WINDOW
	var lead := "Hôm nay quán đông khách quá em ơi." if customers >= DAYS.busy.customers else "Quán đang có khách em ơi."
	_say("%s Em ghé phụ anh một ca được không? Tới trước %s nhé." % [lead, _clock(_call_deadline)], CALL_REPLIES, "call")

func _answer_call(index: int) -> void:
	var gear: Dictionary = _gear()
	if index != 0:
		_text_later(REPLY_DELAY, func(): _say("Ừ, để lần sau.", [], ""))
		return
	if world.minutes > _call_deadline:
		_text_later(REPLY_DELAY, func(): _say("Trễ rồi em, anh gọi người khác rồi.", [], ""))
		return
	gear.bar_call_until = _call_deadline
	gear.bar_call_size = _call_size
	Gear.write(gear)
	world.hud.show_hint("Tới %s trước %s để vào ca pha chế." % [SHORT, _clock(_call_deadline)], 7.0)
	_text_later(REPLY_DELAY, func(): _say("Ok, anh đợi em ở quầy.", [], ""))
	_sync_entry()

func busy() -> bool:
	return _chat != ""

# The owner's own spot only offers the job once there is something to do with it: an interview or a shift.
func relevant() -> bool:
	return _gear().bar_hired or _gear().bar_appt >= 0

func _label() -> String:
	var gear: Dictionary = _gear()
	if service != null:
		return "Xin nghỉ ca · %s" % NAME
	if gear.bar_hired:
		return "Vào ca pha chế · %s" % NAME if can_work() else "Nói chuyện với %s" % NAME
	return "Phỏng vấn · Hẹn %s" % _clock(gear.bar_appt) if gear.bar_appt >= 0 else "Nói chuyện với %s" % NAME

func _sync_entry() -> void:
	_entry.label = _label()
	var listed: bool = world.interactions.has(_entry)
	# During a shift the owner is only there to stop early with.
	var wanted: bool = relevant() and not (service != null and service.summary_up)
	if wanted and not listed:
		world.interactions.append(_entry)
	elif not wanted and listed:
		world.interactions.erase(_entry)

func _process(_delta: float) -> void:
	_check_calls()
	_sync_entry()
	# The seated customer is barely a couple of metres from the counter: while they need the player (an order
	# to take, a drink to hand over) the counter gives way to them, so E there never sets the glass down.
	_table_entry.priority = not (service != null and counter.away and counter.seat_action() != "")
	if service != null and counter.away:
		_table_entry.label = "Quay lại quầy (đặt ly xuống)" if counter.carrying else "Vào quầy pha chế"
	elif not _gear().bar_hired:
		_table_entry.label = "Quầy pha chế của quán"
	else:
		_table_entry.label = "Pha chế · vào ca" if can_work() else "Quầy pha chế · chưa có ca"
	_sync_seat_entry()
	# During a shift the clipboard and the board are read from the counter, not from the street.
	for entry in [_clip_entry, _board_entry]:
		var listed: bool = world.interactions.has(entry)
		if service != null and listed:
			world.interactions.erase(entry)
		elif service == null and not listed:
			world.interactions.append(entry)

# The seated customer is only worth an E while there is something to do there.
func _sync_seat_entry() -> void:
	var action: String = counter.seat_action() if service != null else ""
	var listed: bool = world.interactions.has(_seat_entry)
	if action != "":
		_seat_entry.label = "Lấy order · %s" % counter.session.current_customer() if action == "order" else "Giao đồ uống · %s" % counter.session.current_customer()
		if not listed:
			world.interactions.append(_seat_entry)
	elif listed:
		world.interactions.erase(_seat_entry)

func seat_action() -> void:
	if service != null and counter.away:
		counter.do_seat_action()

# ---- Culi24h: the application and the owner's texts -----------------------------------------

func _sync_app() -> void:
	var gear: Dictionary = _gear()
	var step := 0
	var note := ""
	if gear.bar_hired:
		step = 4
		if on_call():
			note = "Chủ quán gọi đi làm: tới quán trước %s." % _clock(gear.bar_call_until)
		elif _chat == "call":
			note = "Chủ quán nhắn gọi đi làm: trả lời trong Tili."
		elif can_work():
			note = "Hôm nay tới quán là vào ca được. Từ mai chủ quán nhắn Tili khi quán đông."
		else:
			note = "Khi quán đông, chủ quán sẽ nhắn Tili gọi đi làm."
	elif gear.bar_appt >= 0:
		step = 3
		note = "Hẹn %s tại %s." % [_clock(gear.bar_appt), SHORT]
	elif _chat != "" or _chatted:
		step = 2
		note = "Trả lời tin nhắn trong Tili." if _chat != "" else ""
	elif gear.bar_applied:
		step = 1
		note = "Đang chờ nhà tuyển dụng phản hồi."
	jobs_app().set_step(JOB_ID, step, note)

# A text waits until the other job's conversation is over: Tili offers one set of replies at a time.
func _text_later(delay: float, then: Callable) -> void:
	await get_tree().create_timer(delay).timeout
	while is_inside_tree() and world.job.in_conversation():
		await get_tree().create_timer(1.5).timeout
	if is_inside_tree():
		then.call()

func _on_applied(id: String) -> void:
	if id != JOB_ID:
		return
	var gear: Dictionary = _gear()
	gear.bar_applied = true
	Gear.write(gear)
	world.hud.show_hint("Đã gửi hồ sơ trên Culi24h.", 4.0)
	_text_later(REPLY_DELAY, _send_screening)

func _ensure_thread() -> void:
	if not world.phone.threads.has(THREAD):
		world.phone.add_thread(THREAD, SHORT, "Chủ quán", Color(0.12, 0.40, 0.34), "B")

func _say(text: String, replies: Array, chat: String) -> void:
	world.job.yield_offer()
	_ensure_thread()
	_chat = chat
	_chatted = true
	world.phone.receive(THREAD, text)
	if replies.is_empty():
		world.phone.clear_replies()
	else:
		world.phone.offer_replies(replies)
	_buzz.play()
	world.hud.show_hint("Tin nhắn mới từ %s · Tab" % SHORT, 6.0)
	_sync_app()

func _send_screening() -> void:
	var gear: Dictionary = _gear()
	if gear.bar_hired or gear.bar_appt >= 0 or not gear.bar_applied:
		return
	_say("Ê, anh là Bơ Tồ, chủ Cà Phê Bến Sông. Thấy em ứng tuyển pha chế trên Culi24h. Em pha cà phê bao giờ chưa?", SCREEN_REPLIES, "screen")

# The next half hour at least an hour after `base`, or -1 when too little of the day is left.
func _slot_from(base: int) -> int:
	var t: int = int(ceil((base + 60) / 30.0)) * 30
	return t if DAY_END - t >= MIN_DAY_LEFT else -1

func slot() -> int:
	return _slot_from(world.minutes)

func _propose_slot(minute: int, lead := "Vậy em ghé quán lúc ") -> void:
	if minute < 0:
		_withdraw("Hôm nay anh hết giờ nhận người rồi em. Mai ứng tuyển lại nhé.")
		return
	_proposed = minute
	_say("%s%s, anh thử tay nghề luôn. Em đi được không?" % [lead, _clock(minute)], SLOT_REPLIES, "slot")

func _withdraw(text: String) -> void:
	var gear: Dictionary = _gear()
	gear.bar_applied = false
	Gear.write(gear)
	_say(text, [], "")
	_chatted = false
	_sync_app()

func _on_reply(index: int) -> void:
	if _chat == "":
		return
	var chat := _chat
	_chat = ""
	var replies: Array = {"screen": SCREEN_REPLIES, "slot": SLOT_REPLIES, "call": CALL_REPLIES}[chat]
	world.phone.clear_replies()
	world.phone.send_mine(THREAD, replies[index])
	if chat == "call":
		_answer_call(index)
	elif chat == "screen":
		if index == 2:
			_text_later(REPLY_DELAY, func(): _withdraw("Ừ không sao em. Khi nào muốn thì ứng tuyển lại nhé."))
		else:
			var lead := "Biết rồi thì tốt. Em ghé quán lúc " if index == 0 else "Chưa cũng không sao, anh chỉ. Em ghé quán lúc "
			_text_later(REPLY_DELAY, func(): _propose_slot(slot(), lead))
	elif index == 0:
		if _proposed < world.minutes + 15:
			_text_later(REPLY_DELAY, func(): _propose_slot(slot(), "Giờ đó gần quá rồi, anh dời sang "))
		else:
			_book(_proposed)
			_text_later(REPLY_DELAY, func(): _say("Ok, anh đợi em ở quán.", [], ""))
	else:
		_text_later(REPLY_DELAY, func(): _propose_slot(_slot_from(maxi(_proposed, world.minutes)), "Vậy anh dời sang "))
	_sync_app()

func _book(minute: int) -> void:
	var gear: Dictionary = _gear()
	gear.bar_appt = minute
	Gear.write(gear)
	world.hud.show_hint("Hẹn %s ở %s, Đường Bến Trầu." % [_clock(minute), SHORT], 7.0)
	_sync_app()
	_sync_entry()

# ---- the owner at the café ------------------------------------------------------------------

func talk() -> void:
	if service != null:
		_ask_to_stop()
		return
	var story: Node = world.story
	var view: Control = story.open_custom(NAME, LOOK)
	var gear: Dictionary = story.gear
	if gear.bar_hired:
		_offer_shift(view)
	elif world.minutes < gear.bar_appt:
		view.show_line(NAME, "Em tới sớm rồi, anh hẹn %s cơ. Ngồi chờ chút nhé?" % _clock(gear.bar_appt), [
			{"text": "Chờ tới giờ hẹn", "action": _wait_for_appointment},
			{"text": "Lát em quay lại", "action": story.close}])
	else:
		_interview(view)

# During a shift the owner is who the player asks to stop early; what was served is paid.
func _ask_to_stop() -> void:
	var story: Node = world.story
	var view: Control = story.open_custom(NAME, LOOK)
	view.show_line(NAME, "Nghỉ giữa ca à? Ly nào em pha rồi anh vẫn tính tiền.", [
		{"text": "Dạ, em xin nghỉ", "action": func(): story.close(); service.stop_early()},
		{"text": "Thôi em làm tiếp", "action": story.close}])

func _wait_for_appointment() -> void:
	world.spend(maxi(_gear().bar_appt - world.minutes, 0))
	_interview(world.story.view)

func _interview(view: Control) -> void:
	view.show_line(NAME, "Em đúng giờ đấy. Anh nói luôn: khách gọi gì thì pha đúng thứ đó, đúng thứ tự, đúng lượng, công thức có ở tờ giấy trên bàn. Pha xong khách chấm trên 10, ly nào cũng đạt 10 thì có tiền boa.", [
		{"text": "Em hiểu rồi ạ", "action": _hire}])

func _hire() -> void:
	var story: Node = world.story
	story.gear.bar_hired = true
	story.gear.bar_appt = -1
	Gear.write(story.gear)
	_sync_app()
	_sync_entry()
	story.view.show_line(NAME, "Vào làm luôn nhé. Hôm nay em cứ tới quầy là vào ca. Từ mai hôm nào quán đông anh nhắn Tili gọi em, vắng thì thôi. Giờ vào ca luôn chứ?", [
		{"text": "Vào ca đầu tiên", "action": func(): start_shift(shift_size()), "disabled": _day_left() < MIN_DAY_LEFT},
		{"text": "Để sau", "action": story.close}])

func _offer_shift(view: Control) -> void:
	var story: Node = world.story
	var gear: Dictionary = story.gear
	var options := [{"text": "Trò chuyện", "action": func(): story.close(); story.talk("khoa")}, {"text": "Để sau", "action": story.close}]
	var text := ""
	if _day_left() < MIN_DAY_LEFT:
		text = "Giờ này quán sắp đóng, không còn ca nào nữa. Mai quay lại nhé."
	elif can_work():
		text = "Tới rồi à, vào ca luôn. Ca này %d khách, mỗi ly khách chấm trên 10, đủ 10 điểm cả ca thì có tiền boa. Em đã làm %d ca, điểm trung bình cao nhất %d/10." % [shift_size(), gear.bar_shifts, mini(gear.bar_best, 10)]
		options.push_front({"text": "Vào ca", "action": use_counter})
	else:
		text = _no_call_line()
	view.show_line(NAME, text, options)

# What Bơ Tồ says when there is no work for the player right now.
func _no_call_line() -> String:
	if day_kind(today()) == "quiet":
		return "Hôm nay quán vắng lắm, anh tự lo được. Em nghỉ đi."
	return "Giờ quán chưa đông, chưa cần thêm người. Khi nào đông anh nhắn Tili gọi em."

# E at the table: a staff member starts a shift right there; anyone else is told whose it is.
func use_counter() -> void:
	if service != null:
		if counter.away:
			world.player.enabled = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			counter.resume(world.player.camera.global_transform)
		return
	if not _gear().bar_hired:
		world.hud.show_hint("Quầy này của %s. Muốn pha chế thì ứng tuyển trên Culi24h trước." % NAME, 5.0)
	elif _day_left() < MIN_DAY_LEFT:
		world.hud.show_hint("Giờ này quán sắp đóng, không còn ca nào nữa. Mai quay lại nhé.", 5.0)
	elif not can_work():
		world.hud.show_hint("%s: %s" % [NAME, _no_call_line()], 5.0)
	else:
		start_shift(shift_size())

# E at the board: what is on the menu (the recipes themselves are on the clipboard).
func read_menu() -> void:
	if menu_card != null or service != null or counter.reading:
		return
	world.player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_card = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.17, 0.15, 0.96)
	style.border_color = Color(0.5, 0.36, 0.24)
	style.set_border_width_all(6)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(26)
	menu_card.add_theme_stylebox_override("panel", style)
	menu_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	menu_card.z_index = 60
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	menu_card.add_child(column)
	var title := Label.new()
	title.text = "THỰC ĐƠN · %s" % SHORT.to_upper()
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	column.add_child(title)
	for drink in BarData.drinks():
		var row := Label.new()
		row.text = "• " + drink.display_name
		row.add_theme_font_size_override("font_size", 20)
		row.add_theme_color_override("font_color", Color(0.96, 0.95, 0.88))
		column.add_child(row)
	var note := Label.new()
	note.text = "Khách có thể dặn thêm: thêm đá, ít sữa, nhiều sữa, không đường. Công thức chi tiết nằm trên tờ giấy ở quầy."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 560
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color(0.7, 0.85, 0.8))
	column.add_child(note)
	var close := Button.new()
	close.text = "Đóng · E"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_menu)
	column.add_child(close)
	world.hud.add_child(menu_card)

func close_menu() -> void:
	if menu_card == null:
		return
	menu_card.queue_free()
	menu_card = null
	world.player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# E at the clipboard: the camera goes over the paper and the recipes show; E or Esc puts it down.
func read_clipboard() -> void:
	if counter.reading or menu_card != null or service != null:
		return
	world.player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	counter.open_clipboard(world.player.camera.global_transform, world.player.camera)

# Reading on the shift keeps the table's own pointer; reading off shift hands the player back.
func _on_reading(on: bool) -> void:
	if service != null:
		return
	world.player.enabled = not on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

# Out from behind the counter: the player walks, the shift's clock runs on.
func _on_left_counter() -> void:
	world.player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if menu_card != null and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_E, KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		close_menu()

# ---- a shift --------------------------------------------------------------------------------

# The shift starts with the player free: customers come, and the player steps behind the counter (E) when
# there is someone to serve.
func start_shift(customers := CUSTOMERS) -> void:
	world.story.close()
	var gear: Dictionary = _gear()
	if gear.bar_call_until >= 0:
		gear.bar_call_until = -1
		gear.bar_call_size = 0
		Gear.write(gear)
		_sync_app()
	world.player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	service = BarService.new()
	world.hud.add_child(service)
	service.build()
	service.bind(counter, WAGE)
	service.finished.connect(_finish)
	service.quit_requested.connect(service.stop_early)
	counter.begin_shift(customers, 5171 * (int(_gear().bar_shifts) + 1) + world.minutes, world.player.camera.global_transform, 0.9, world.player.camera, true)
	world.hud.show_hint("Vào ca pha chế. Khách tới thì vào quầy bấm E.", 5.0)

func active() -> bool:
	return service != null

# At the table, the board or the clipboard, where the pointer is the player's tool and must stay free.
func at_table() -> bool:
	return (service != null and not counter.away) or menu_card != null or counter.reading

# The shift ends: hours worked and the tip are paid, and the clock moves on by the time spent.
func _finish(summary: Dictionary) -> void:
	var worked: int = mini(summary.minutes, maxi(_day_left() - 5, 0))
	var wage := int(round(WAGE * worked / 60.0))
	var tips: int = summary.tip
	var gear: Dictionary = _gear()
	if summary.served > 0:
		gear.bar_shifts += 1
		gear.bar_best = maxi(mini(gear.bar_best, 10), int(round(summary.average)))
	gear.bar_earned += wage + tips
	service.queue_free()
	service = null
	counter.end(world.player.camera)
	world.player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	world.story.pay(wage + tips)
	if summary.served > 0:
		world.job_done("bar")
	world.spend(worked)
	var tip_text := "tiền boa %d$" % tips if tips > 0 else "không có tiền boa (cần mọi ly đều 10 điểm)"
	world.hud.show_hint("Hết ca pha chế: lương giờ %d$ + %s" % [wage, tip_text], 7.0)

# Night fell in the middle of a shift: what was served is still paid.
func abort() -> void:
	if service != null and counter.session != null:
		_finish(counter.session.summary())

# ---- quest line -----------------------------------------------------------------------------

func wants_goal() -> bool:
	return (not _gear().bar_hired and _gear().bar_appt >= 0) or (service == null and on_call())

func objective() -> Dictionary:
	if _gear().bar_hired:
		var called := "Tới quầy %s trước %s · Anh %s gọi đi làm" % [SHORT, _clock(_gear().bar_call_until), NAME]
		return {"text": "%s\n%s" % [called, world.guide.text], "position": counter.to_global(Vector3(0.2, -0.875, 0.85))}
	var text := "Tới %s lúc %s · Phỏng vấn" % [SHORT, _clock(_gear().bar_appt)]
	return {"text": "%s\n%s" % [text, world.guide.text], "position": _spot}
