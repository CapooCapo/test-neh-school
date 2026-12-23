extends Node
# Ship Siêu Siêu Tốc: the part-time courier job of the free morning.
#
# Getting the job: the phone's Culi24h app (phone_jobs.gd) lists it, and a hiring board by Peter's door
# points players to the app. Applying makes the owner text on Tili: a screening question, then a time to
# come in (the player can ask for another one). Agreeing books it and puts the office on the map; turning
# up on time is a short interview and the job. From then on the owner texts an offer once per part of
# the day; answering yes puts the office on the compass. (Phoning the number only says to apply on the app.)
#
# A shift is four parcels to deliver round the quarter in any order. The phone's map plans each leg;
# the owner's board at the end compares your order with the best one (route_planner.gd). Pay is
# 20$ per game hour worked, plus a bonus when the ride was close to the best possible. While a shift
# runs the clock moves one game minute per second of riding, so a shift spends part of the day:
# money for the night's kit against time to look around.
const Planner := preload("res://scripts/town/route_planner.gd")
const Gear := preload("res://scripts/night_gear.gd")
const Person := preload("res://scripts/town/town_person.gd")
const NAME := "Chủ Ship Siêu Siêu Tốc"
const SHORT := "Ship Siêu Siêu Tốc"
const LOOK := "Female_Adult_05"
const NUMBER := "0900000027"
const THREAD := "ship"
const OFFER_REPLIES := ["Em nhận ạ", "Hôm nay em bận ạ"]
const SCREEN_REPLIES := ["Dạ có ạ, em quen đường ạ", "Em xin rút hồ sơ ạ"]
const SLOT_REPLIES := ["Dạ được ạ", "Giờ đó em chưa tiện, chị hẹn giờ khác giúp em"]
const REPLY_DELAY := 3.0
const WAGE := 20
const MAX_BONUS := 0.5
const PARCELS := 4
const SHIFT_SECONDS_PER_MINUTE := 1.0
const DAY_END := 22 * 60
const MIN_DAY_LEFT := 150
const POOL := ["post", "pho", "cafe", "stall", "market", "chess", "shop"]
# Who waits for a parcel at the door: anonymous townsfolk, one per drop-off.
const RECIPIENT_ASIDE := 0.9
const RECIPIENT_LOOKS := ["Male_Adult_01", "Female_Adult_02", "Male_Adult_14", "Female_Adult_12", "Male_Adult_06", "Female_Adult_07", "Male_Adult_02"]
const GUIDE_EVERY := 0.4
const SET_TRIES := 12
const FIRST_OFFER_DELAY := 6.0
const BOARD_TEXT := "TUYỂN SHIPPER BÁN THỜI GIAN\nSHIP SIÊU SIÊU TỐC\n\n• Lương 20$ một giờ, giao gọn có thưởng\n• Tự chạy xe máy của mình, nhận ca linh hoạt\n• Giao quanh phường Cổ Đằng\n\nỨng tuyển trên app Culi24h\n(Tab → Culi24h)"
var world: Node3D
var active := false
var orders: Array = []        # {id, label, node, position, done, entry, recipient}
var current := -1
var start_minute := 0
var moving_seconds := 0.0
var plan_best := {}
var plan_greedy := {}
var plan_stops := PackedInt32Array()
var delivered_ids: Array = []
var guide := ""
var offer_pending := false
var offer_accepted := false
var _guide_clock := 0.0
var _clerk_at := Vector3.ZERO
var _boss_entry: Dictionary
var _card: Control
var _card_closed := Callable()
var _delivering := ""        # the parcel whose delivery box is open: E/Enter hands it over, Esc keeps it
var _chat := ""             # what the owner's last text waits for: "screen", "slot" or ""
var _chatted := false
var _proposed := -1
var _last_offer_phase := -1
var _offer_delay := FIRST_OFFER_DELAY
var _buzz: AudioStreamPlayer

func setup(town: Node3D) -> void:
	world = town
	var lot: Dictionary = world.plan.place_lot("ship")
	var spot: Vector2 = lot.front + lot.normal * -0.8
	_clerk_at = Vector3(spot.x, world.plan.ground(spot), spot.y)
	var clerk: Node3D = Person.new()
	clerk.look = LOOK
	clerk.motion = "idle"
	world.add_child(clerk)
	clerk.global_position = _clerk_at
	clerk.rotation.y = atan2(-lot.normal.x, -lot.normal.y)
	world.add_interaction(_clerk_at, _boss_label(), talk)
	_boss_entry = world.interactions.back()
	_build_board()
	_set_company_known(known())
	_buzz = AudioStreamPlayer.new()
	_buzz.stream = load("res://assets/audio/phone_buzz.wav")
	_buzz.volume_db = -8.0
	add_child(_buzz)
	var call: Control = world.phone.extras["phone"]
	call.dialed.connect(_on_dialed)
	world.phone.reply_chosen.connect(_on_reply)
	jobs_app().applied.connect(_on_applied)
	var gear: Dictionary = world.story.gear
	if gear.job_applied and gear.job_appt < 0 and not gear.hired:
		_text_later(REPLY_DELAY, _send_screening)
	_sync_app()

func _gear() -> Dictionary:
	return world.story.gear

func known() -> bool:
	return _gear().job_known or _gear().hired

func _clock(minute: int) -> String:
	return "%02d:%02d" % [minute / 60, minute % 60]

func _boss_label() -> String:
	var gear: Dictionary = _gear()
	if active:
		return "Nói chuyện với chủ Ship Siêu Siêu Tốc"
	if gear.hired:
		return "Nhận ca giao hàng"
	if gear.job_appt >= 0:
		return "Phỏng vấn · Hẹn %s" % _clock(gear.job_appt)
	return "Hỏi về việc làm"

# The company stays off the map until the player has heard of it; the building itself is always there.
func _set_company_known(on: bool) -> void:
	for place in world.plan.places:
		if String(place.id) == "ship":
			place.hidden = not on
	if world.phone != null and world.phone.maps != null:
		world.phone.maps.refresh_places()

# ---- the hiring board -----------------------------------------------------------------------

func _build_board() -> void:
	var lot: Dictionary = world.plan.place_lot("home")
	var side := Vector2(lot.normal.y, -lot.normal.x)
	var at: Vector2 = lot.front + side * 3.2 - lot.normal * 0.5
	var board := Node3D.new()
	board.name = "HiringBoard"
	board.position = Vector3(at.x, world.plan.ground(at), at.y)
	board.rotation.y = atan2(-lot.normal.x, -lot.normal.y)
	world.add_child(board)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.30, 0.16)
	wood.roughness = 0.8
	var face := StandardMaterial3D.new()
	face.albedo_color = Color(0.96, 0.62, 0.20)
	face.roughness = 0.6
	for x in [-0.42, 0.42]:
		var leg := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.06, 1.3, 0.06)
		leg.mesh = box
		leg.material_override = wood
		leg.position = Vector3(x, 0.65, 0)
		board.add_child(leg)
	var panel := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 0.7, 0.04)
	panel.mesh = slab
	panel.material_override = face
	panel.position = Vector3(0, 1.0, 0.03)
	board.add_child(panel)
	var title := Label3D.new()
	title.text = "TUYỂN SHIPPER\nỨng tuyển: Culi24h"
	title.font_size = 48
	title.pixel_size = 0.0035
	title.modulate = Color(0.12, 0.08, 0.04)
	title.position = Vector3(0, 1.0, 0.06)
	board.add_child(title)
	world.add_interaction(board.global_position + Vector3.UP, "Đọc bảng tuyển dụng", read_board)

func read_board() -> void:
	_show_card("Bảng tuyển dụng", BOARD_TEXT, "Đã hiểu", func():
		var gear: Dictionary = _gear()
		gear.job_board = true
		Gear.write(gear)
		world.hud.show_hint("Tab → Culi24h để ứng tuyển.", 6.0))

# ---- the phone call -------------------------------------------------------------------------

func _call() -> Control:
	return world.phone.extras["phone"]

# The next half hour at least an hour after `base`, or -1 when too little of the day would be left.
func _slot_from(base: int) -> int:
	var t: int = int(ceil((base + 60) / 30.0)) * 30
	return t if DAY_END - t >= MIN_DAY_LEFT else -1

func slot() -> int:
	return _slot_from(world.minutes)

func _on_dialed(number: String) -> void:
	var call := _call()
	if number != NUMBER:
		call.ring("Số máy lạ", func():
			call.say("Thuê bao quý khách vừa gọi hiện không liên lạc được.")
			call.end_call("Không ai nghe máy."))
		return
	call.ring(NAME, _call_opens)

func _call_opens() -> void:
	var call := _call()
	var gear: Dictionary = _gear()
	if gear.hired:
		call.say("Em làm bên chị rồi mà. Cứ chờ tin nhắn chị gửi ca, em nhận thì ghé văn phòng nhé.")
		call.end_call("Cuộc gọi đã kết thúc.")
	elif gear.job_appt >= 0:
		call.say("Chị hẹn em lúc %s rồi nhé. Em ghé văn phòng ở Đường Cổ Đằng, nhà có biển cam." % _clock(gear.job_appt))
		call.end_call("Hẹn %s tại Ship Siêu Siêu Tốc." % _clock(gear.job_appt))
	else:
		call.say("Bên chị nhận hồ sơ qua app Culi24h thôi em. Em ứng tuyển trên đó, chị sẽ nhắn lại.")
		call.end_call("Ứng tuyển trên app Culi24h.")

# ---- Culi24h: the application and the owner's texts -----------------------------------------

func jobs_app() -> Control:
	return world.phone.extras["culi"]

# What the application page shows, from where the player really is in the hiring.
func _sync_app() -> void:
	var gear: Dictionary = _gear()
	var step := 0
	var note := ""
	if gear.hired:
		step = 4
		note = "Chủ công ty sẽ nhắn tin khi có ca."
	elif gear.job_appt >= 0:
		step = 3
		note = "Hẹn %s tại văn phòng, Đường Cổ Đằng." % _clock(gear.job_appt)
	elif _chat != "" or _chatted:
		step = 2
		note = "Trả lời tin nhắn trong Tili." if _chat != "" else ""
	elif gear.job_applied:
		step = 1
		note = "Đang chờ nhà tuyển dụng phản hồi."
	jobs_app().set_step("ship", step, note)

# A text waits until the other job's conversation is over: Tili offers one set of replies at a time.
func _text_later(delay: float, then: Callable) -> void:
	await get_tree().create_timer(delay).timeout
	while is_inside_tree() and world.bar.busy():
		await get_tree().create_timer(1.5).timeout
	if is_inside_tree():
		then.call()

# The player is in the middle of the application chat (a pending shift offer does not count: it can wait).
func in_conversation() -> bool:
	return _chat != ""

# A shift offer nobody answered makes way for another conversation; the owner offers again next part of the day.
func yield_offer() -> void:
	if offer_pending:
		offer_pending = false
		world.phone.clear_replies()

func _on_applied(id: String) -> void:
	if id != "ship":
		return
	var gear: Dictionary = _gear()
	gear.job_applied = true
	Gear.write(gear)
	world.hud.show_hint("Đã gửi hồ sơ trên Culi24h.", 4.0)
	_text_later(REPLY_DELAY, _send_screening)

# One text from the owner; `replies` are the player's choices (none = nothing to answer).
func _say(text: String, replies: Array, chat: String) -> void:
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
	if _gear().hired or _gear().job_appt >= 0 or not _gear().job_applied:
		return
	_say("Chào em, chị là chủ Ship Siêu Siêu Tốc. Chị nhận được hồ sơ của em trên Culi24h. Em có xe máy và chạy được quanh phường Cổ Đằng không?", SCREEN_REPLIES, "screen")

func _propose_slot(minute: int, moved := false) -> void:
	if minute < 0:
		_withdraw("Hôm nay chị hết giờ nhận người rồi em. Mai em ứng tuyển lại nhé.")
		return
	_proposed = minute
	var lead := "Giờ đó gần quá rồi, chị dời sang " if moved else "Vậy chị hẹn em phỏng vấn lúc "
	_say("%s%s tại văn phòng ở Đường Cổ Đằng, nhà có biển cam. Em đi được không?" % [lead, _clock(minute)], SLOT_REPLIES, "slot")

# The application ends without a job; the player can apply again.
func _withdraw(text: String) -> void:
	var gear: Dictionary = _gear()
	gear.job_applied = false
	Gear.write(gear)
	_say(text, [], "")
	_chatted = false
	_sync_app()

func _on_chat_reply(index: int) -> void:
	var chat := _chat
	_chat = ""
	var replies: Array = SCREEN_REPLIES if chat == "screen" else SLOT_REPLIES
	world.phone.clear_replies()
	world.phone.send_mine(THREAD, replies[index])
	if chat == "screen":
		if index == 0:
			_text_later(REPLY_DELAY, func(): _propose_slot(slot()))
		else:
			_text_later(REPLY_DELAY, func(): _withdraw("Ừ không sao em. Khi nào cần việc thì ứng tuyển lại nhé."))
	elif index == 0:
		if _proposed < world.minutes + 15:
			_text_later(REPLY_DELAY, func(): _propose_slot(slot(), true))
		else:
			_book(_proposed)
			_text_later(REPLY_DELAY, func(): _say("Ok, chị đợi em ở văn phòng nhé.", [], ""))
	else:
		_text_later(REPLY_DELAY, func(): _propose_slot(_slot_from(maxi(_proposed, world.minutes))))
	_sync_app()

func _book(minute: int) -> void:
	var gear: Dictionary = _gear()
	gear.job_appt = minute
	gear.job_known = true
	Gear.write(gear)
	_set_company_known(true)
	_point_map_at_company()
	world.hud.show_hint("Hẹn %s ở Ship Siêu Siêu Tốc, Đường Cổ Đằng." % _clock(minute), 7.0)
	_sync_app()

func _point_map_at_company() -> void:
	var maps: Control = world.phone.maps
	if maps != null:
		maps.set_destination(world.road_graph.place_node("ship"), SHORT)

# ---- the owner at the office ----------------------------------------------------------------

func talk() -> void:
	var story: Node = world.story
	var view: Control = story.open_custom(NAME, LOOK)
	var gear: Dictionary = story.gear
	if active:
		view.show_line(NAME, "Em còn %d kiện chưa giao. Bản đồ trong điện thoại (Tab) chỉ đường nhanh nhất cho từng kiện." % _left(), [
			{"text": "Tiếp tục giao", "action": story.close},
			{"text": "Bỏ ca (chỉ tính lương theo giờ đã làm, không thưởng)", "action": _quit_shift}])
	elif gear.hired:
		_offer_shift(view)
	elif gear.job_appt < 0:
		view.show_line(NAME, "Em tìm việc à? Bên chị tuyển shipper bán thời gian, nhận hồ sơ qua app Culi24h trên điện thoại. Em ứng tuyển đi, chị nhắn lại rồi hẹn giờ phỏng vấn.", [
			{"text": "Dạ, em biết rồi ạ", "action": story.close}])
	elif world.minutes < gear.job_appt:
		view.show_line(NAME, "Em tới sớm rồi, chị hẹn %s cơ. Ngồi chờ chút nhé?" % _clock(gear.job_appt), [
			{"text": "Chờ tới giờ hẹn", "action": _wait_for_appointment},
			{"text": "Lát em quay lại", "action": story.close}])
	else:
		_interview(view)

func _wait_for_appointment() -> void:
	world.spend(maxi(_gear().job_appt - world.minutes, 0))
	_interview(world.story.view)

func _interview(view: Control) -> void:
	view.show_line(NAME, "Em đúng giờ đấy. Chị hỏi nhanh: em chạy xe máy quen đường phường Cổ Đằng không?", [
		{"text": "Dạ quen ạ", "action": _interview_terms}])

func _interview_terms() -> void:
	world.story.view.show_line(NAME, "Tốt. Mỗi ca bốn kiện, thứ tự giao em tự quyết. Bản đồ trong điện thoại sẽ chỉ đường nhanh nhất, kể cả lúc đông xe. Giao càng gọn thì thưởng càng nhiều.", [
		{"text": "Em hiểu rồi ạ", "action": _hire}])

func _hire() -> void:
	var story: Node = world.story
	story.gear.hired = true
	story.gear.job_appt = -1
	story.gear.job_known = true
	Gear.write(story.gear)
	_sync_app()
	story.view.show_line(NAME, "Vào làm luôn nhé. Từ giờ chị sẽ nhắn tin khi có ca, em muốn nhận thì trả lời chị. Ca đầu tiên đây, em đi luôn chứ?", [
		{"text": "Nhận ca đầu tiên", "action": start_shift, "disabled": _day_left() < MIN_DAY_LEFT},
		{"text": "Để sau", "action": story.close}])

func _offer_shift(view: Control) -> void:
	var story: Node = world.story
	var gear: Dictionary = story.gear
	var text := "Có ca đây: %d kiện trong phường, giao thứ tự nào tùy em. Càng gọn càng được thưởng. Em đã làm %d ca, tổng cộng %d$." % [PARCELS, gear.shifts, gear.earned]
	if offer_accepted:
		text = "Em tới rồi à? " + text
	if _day_left() < MIN_DAY_LEFT:
		text = "Giờ này không còn ca nào nữa, tối em còn việc ở trường mà. Mai quay lại nhé."
	view.show_line(NAME, text, [
		{"text": "Nhận ca", "action": start_shift, "disabled": _day_left() < MIN_DAY_LEFT},
		{"text": "Không phải bây giờ", "action": story.close}])

func _day_left() -> int:
	return DAY_END - world.minutes

func _left() -> int:
	return orders.filter(func(order): return not order.done).size()

# ---- the owner's texts ----------------------------------------------------------------------

func _ensure_thread() -> void:
	if not world.phone.threads.has(THREAD):
		world.phone.add_thread(THREAD, SHORT, "Chủ công ty", Color(0.92, 0.38, 0.08), "S")

func send_offer() -> void:
	_ensure_thread()
	offer_pending = true
	world.phone.receive(THREAD, "Em ơi, chị có ca giao hàng, %d kiện trong phường. Em nhận không?" % PARCELS)
	world.phone.offer_replies(OFFER_REPLIES)
	_buzz.play()
	world.hud.show_hint("Tin nhắn mới từ %s · Tab" % SHORT, 6.0)

func _on_reply(index: int) -> void:
	if _chat != "":
		_on_chat_reply(index)
		return
	if not offer_pending:
		return
	offer_pending = false
	world.phone.clear_replies()
	world.phone.send_mine(THREAD, OFFER_REPLIES[index])
	if index == 0:
		offer_accepted = true
		_set_company_known(true)
		world.phone.receive(THREAD, "Ok em. Ghé văn phòng chị ở Đường Cổ Đằng nhận kiện nhé.")
		_point_map_at_company()
		world.hud.show_hint("Văn phòng Ship Siêu Siêu Tốc đã hiện trên bản đồ.", 6.0)
	else:
		world.phone.receive(THREAD, "Ừ, buổi sau chị nhắn lại nhé.")

# ---- a shift --------------------------------------------------------------------------------

func start_shift() -> void:
	world.story.close()
	var story: Node = world.story
	var graph: RefCounted = world.road_graph
	graph.minutes_per_second = 1.0 / SHIFT_SECONDS_PER_MINUTE
	var chosen := _pick_parcels(graph)
	orders = []
	for id in chosen:
		var lot: Dictionary = world.plan.place_lot(id)
		var label := ""
		for place in world.plan.places:
			if String(place.id) == id:
				label = place.label
		var front: Vector2 = lot.front
		var order := {"id": id, "label": label, "node": graph.place_node(id), "position": Vector3(front.x, world.plan.ground(front), front.y), "done": false}
		order.recipient = _add_recipient(order, lot, orders.size())
		order.entry = _add_delivery_point(order)
		orders.append(order)
	active = true
	offer_pending = false
	offer_accepted = false
	if world.phone.threads.has(THREAD):
		world.phone.clear_replies()
	moving_seconds = 0.0
	start_minute = world.minutes
	delivered_ids = []
	plan_stops = PackedInt32Array([graph.place_node("ship")])
	for order in orders:
		plan_stops.append(order.node)
	var matrix: PackedFloat32Array = graph.cost_matrix(plan_stops, float(world.minutes))
	plan_best = Planner.best_path(matrix, plan_stops.size())
	plan_greedy = Planner.greedy_path(matrix, plan_stops.size())
	plan_best.matrix = matrix
	current = 0
	_sync_phone()
	world.hud.show_hint("Ca làm bắt đầu: %d kiện. Tab → Bản đồ để chọn kiện và xem đường nhanh nhất." % PARCELS, 8.0)

# Of a few random sets of parcels, the one where riding to the nearest drop-off each time loses the most
# against the best order, so the clerk's board has something to show. A tie everywhere is fine too.
func _pick_parcels(graph: RefCounted) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (int(world.story.gear.shifts) + 1) + world.minutes
	var best_set: Array = []
	var best_gap := -1.0
	for _attempt in range(SET_TRIES):
		var pool := POOL.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			pool.insert(rng.randi_range(0, i), pool.pop_at(i))
		var set: Array = pool.slice(0, PARCELS)
		var stops := PackedInt32Array([graph.place_node("ship")])
		for id in set:
			stops.append(graph.place_node(id))
		var matrix: PackedFloat32Array = graph.cost_matrix(stops, float(world.minutes))
		var gap: float = Planner.greedy_path(matrix, stops.size()).seconds - Planner.best_path(matrix, stops.size()).seconds
		if gap > best_gap:
			best_gap = gap
			best_set = set
	return best_set

# The person the parcel is for, standing at the door of the place (a step to the side, clear of whoever
# keeps it) and facing the street.
func _add_recipient(order: Dictionary, lot: Dictionary, n: int) -> Node3D:
	var person: Node3D = Person.new()
	person.look = RECIPIENT_LOOKS[(n + int(_gear().shifts) * 3) % RECIPIENT_LOOKS.size()]
	person.motion = "idle"
	world.add_child(person)
	var aside := Vector2(-lot.normal.y, lot.normal.x) * RECIPIENT_ASIDE
	person.global_position = order.position + Vector3(aside.x, 0.0, aside.y)
	person.rotation.y = atan2(-lot.normal.x, -lot.normal.y)
	return person

# E at the recipient opens the delivery box; it is the one thing to do there, whoever stands beside them.
func _add_delivery_point(order: Dictionary) -> Dictionary:
	var at: Vector3 = order.recipient.global_position if is_instance_valid(order.get("recipient")) else order.position
	world.add_interaction(at, "Giao kiện · Người nhận ở %s" % order.label, open_delivery.bind(order.id), true)
	var entry: Dictionary = world.interactions.back()
	entry.urgent = true
	return entry

func _order(id: String) -> Dictionary:
	for order in orders:
		if order.id == id:
			return order
	return {}

# The delivery box: which parcel, where to and for whom; E hands it over, Esc keeps it for later.
func open_delivery(id: String) -> void:
	var order := _order(id)
	if order.is_empty() or order.done or card_open():
		return
	var number := orders.find(order) + 1
	var text := "Kiện số %d/%d\nGiao tới: %s\nNgười nhận đang đứng chờ trước cửa.\nĐã chạy %d phút từ lúc nhận ca." % [number, orders.size(), order.label, world.minutes - start_minute]
	_delivering = id
	_show_card("Giao hàng · Ship Siêu Siêu Tốc", text, "Giao hàng · E", func(): deliver(id))
	var later := Button.new()
	later.text = "Để sau · Esc"
	later.custom_minimum_size.y = 36
	later.pressed.connect(cancel_delivery)
	_card.find_children("*", "VBoxContainer", true, false)[0].add_child(later)
	if order.recipient != null and is_instance_valid(order.recipient):
		order.recipient.play("talk")

func delivery_open() -> bool:
	return card_open() and _delivering != ""

func cancel_delivery() -> void:
	if not delivery_open():
		return
	var order := _order(_delivering)
	_card_closed = Callable()
	close_card()
	if not order.is_empty() and is_instance_valid(order.get("recipient")):
		order.recipient.play("idle")

func select(index: int) -> void:
	if index >= 0 and index < orders.size() and not orders[index].done:
		current = index

func deliver(id: String) -> void:
	for i in range(orders.size()):
		var order: Dictionary = orders[i]
		if order.id != id or order.done:
			continue
		order.done = true
		delivered_ids.append(order.id)
		world.interactions.erase(order.entry)
		_send_off(order)
		world.hud.show_hint("Đã giao · %s (%d/%d)" % [order.label, delivered_ids.size(), orders.size()], 4.0)
		world.click_sound.play()
		if current == i:
			current = _first_left()
		if _left() == 0:
			finish()
		else:
			_sync_phone()
		return

# The recipient takes the parcel, says a word of thanks and goes back in.
func _send_off(order: Dictionary) -> void:
	var person: Node3D = order.get("recipient")
	order.recipient = null
	if not is_instance_valid(person):
		return
	person.play("talk")
	get_tree().create_timer(2.5).timeout.connect(func(): if is_instance_valid(person): person.queue_free())

func _first_left() -> int:
	for i in range(orders.size()):
		if not orders[i].done:
			return i
	return -1

# Everything the phone's order list and the HUD need to be told again.
func _sync_phone() -> void:
	var maps: Control = world.phone.maps
	if maps != null:
		maps.set_orders(orders, current)

# ---- pay ------------------------------------------------------------------------------------

func _wage(minutes: int) -> int:
	return int(round(WAGE * minutes / 60.0))

# How close the ride was to the best one, 0..1: best ride seconds over seconds actually spent moving.
func efficiency() -> float:
	if plan_best.is_empty() or plan_best.seconds <= 0.0:
		return 1.0
	return clampf(plan_best.seconds / maxf(moving_seconds, 0.001), 0.0, 1.0)

func bonus_for(wage: int, eff: float) -> int:
	return int(round(wage * MAX_BONUS * clampf((eff - 0.5) / 0.5, 0.0, 1.0)))

func finish() -> void:
	var worked: int = world.minutes - start_minute
	var wage := _wage(worked)
	var eff := efficiency()
	var bonus := bonus_for(wage, eff)
	var story: Node = world.story
	story.gear.shifts += 1
	story.gear.earned += wage + bonus
	story.gear.best_efficiency = maxf(story.gear.best_efficiency, eff)
	story.pay(wage + bonus)
	world.job_done("ship")
	var report := _report_text(worked, wage, bonus, eff)
	_clear()
	_show_report(report)

func _quit_shift() -> void:
	var worked: int = world.minutes - start_minute
	world.story.pay(_wage(worked))
	world.story.close()
	_clear()

# Night fell in the middle of a shift: the hours worked are still paid.
func abort() -> void:
	if not active:
		return
	var worked: int = world.minutes - start_minute
	world.story.pay(_wage(worked))
	_clear()

func _clear() -> void:
	for order in orders:
		world.interactions.erase(order.entry)
		if is_instance_valid(order.get("recipient")):
			order.recipient.queue_free()
	active = false
	orders = []
	current = -1
	guide = ""
	world.road_graph.minutes_per_second = world.road_graph.GAME_MINUTES_PER_SECOND
	if world.tracked == "job":
		world.guide.clear()
	_sync_phone()

# ---- clock and guidance ---------------------------------------------------------------------

# Real seconds of riding per game minute: a shift runs the clock fast.
func seconds_per_minute() -> float:
	return SHIFT_SECONDS_PER_MINUTE if active else world.REAL_SECONDS_PER_MINUTE

# Whether the job has something to say about where to go: a shift, an appointment, or an accepted offer.
func wants_goal() -> bool:
	return active or offer_accepted or (not _gear().hired and _gear().job_appt >= 0)

func objective() -> Dictionary:
	if active:
		var order: Dictionary = orders[current] if current >= 0 else orders[0]
		return {"text": "Giao kiện %d/%d · %s" % [delivered_ids.size() + 1, orders.size(), order.label], "position": order.position}
	var text := "Tới %s · Nhận ca giao hàng" % SHORT if offer_accepted else "Tới %s lúc %s · Phỏng vấn" % [SHORT, _clock(_gear().job_appt)]
	return {"text": text, "position": _clerk_at}

func _process(delta: float) -> void:
	_boss_entry.label = _boss_label()
	_offers(delta)
	if not wants_goal():
		return
	var player: CharacterBody3D = world.player
	if active and player.enabled and player.velocity.length() > 0.1:
		moving_seconds += delta
	_guide_clock -= delta
	if _guide_clock <= 0.0:
		_guide_clock = GUIDE_EVERY
		_update_guide()

# One text per part of the day (the first a few seconds after the town loads), while none waits.
func _offers(delta: float) -> void:
	if not _gear().hired or active or offer_pending or offer_accepted or card_open() or world.ending or world.bar.busy() or world.bar.active():
		return
	_offer_delay -= delta
	var phase: int = world.sky.phase
	if _offer_delay <= 0.0 and phase != _last_offer_phase and _day_left() >= MIN_DAY_LEFT:
		_last_offer_phase = phase
		send_offer()

# The route to what the job is about now (the chosen parcel, or the office), drawn by the town's guide
# while this quest line is the one being followed.
func _update_guide() -> void:
	if not world.tracks_job():
		guide = ""
		return
	if active and current >= 0:
		world.guide.follow(orders[current].node, orders[current].label, "Kiện %d/%d" % [delivered_ids.size() + 1, orders.size()])
	else:
		world.guide.follow(world.road_graph.place_node("ship"), SHORT)
	guide = world.guide.text

# ---- the clerk's board ----------------------------------------------------------------------

func _names(order: PackedInt32Array) -> String:
	var names := PackedStringArray()
	for stop in order:
		names.append(_label_of(plan_stops[stop]))
	return " → ".join(names)

func _label_of(node: int) -> String:
	for order in orders:
		if order.node == node:
			return order.label
	return "?"

func _report_text(worked: int, wage: int, bonus: int, eff: float) -> String:
	var yours := PackedInt32Array()
	for id in delivered_ids:
		for i in range(orders.size()):
			if orders[i].id == id:
				yours.append(i + 1)
	var lines := PackedStringArray()
	lines.append("Giao xong %d/%d kiện sau %d phút làm việc." % [delivered_ids.size(), orders.size(), worked])
	lines.append("Lương giờ: %d phút × %d$/giờ = %d$" % [worked, WAGE, wage])
	lines.append("Thưởng giao gọn: +%d$ (hiệu quả %d%%)" % [bonus, int(round(eff * 100.0))])
	lines.append("Tổng nhận: %d$" % (wage + bonus))
	lines.append("")
	lines.append("So với lộ trình tốt nhất (quy hoạch động Held-Karp):")
	lines.append("Cậu đi:  %s" % _names(yours))
	lines.append("         %d giây chạy xe" % int(round(moving_seconds)))
	lines.append("Tốt nhất: %s" % _names(plan_best.order))
	lines.append("         %d giây" % int(round(plan_best.seconds)))
	lines.append("Luôn đi nơi gần nhất: %s" % _names(plan_greedy.order))
	lines.append("         %d giây" % int(round(plan_greedy.seconds)))
	return "\n".join(lines)

func _show_report(text: String) -> void:
	_show_card("Bảng kết ca · Ship Siêu Siêu Tốc", text, "Nhận lương · Enter", Callable())

# A centred card over the town: the hiring board and the end-of-shift report.
func _show_card(title_text: String, text: String, button_text: String, on_close: Callable) -> void:
	_card_closed = on_close
	world.player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_card = Control.new()
	_card.z_index = 40
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.hud.add_child(_card)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.01, 0.015, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.add_child(centre)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.035, 0.98)
	style.border_color = Color(0.46, 0.76, 0.76)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(760, 0)
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.46, 0.76, 0.76))
	column.add_child(title)
	var body := Label.new()
	body.text = text
	body.add_theme_font_size_override("font_size", 18)
	body.add_theme_color_override("font_color", Color(0.93, 0.95, 0.92))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 716
	column.add_child(body)
	var done := Button.new()
	done.text = button_text
	done.custom_minimum_size.y = 42
	done.pressed.connect(close_card)
	column.add_child(done)

func card_open() -> bool:
	return is_instance_valid(_card)

func close_card() -> void:
	if not card_open():
		return
	_card.queue_free()
	_card = null
	_delivering = ""
	world.player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _card_closed.is_valid():
		_card_closed.call()
	_card_closed = Callable()

func _unhandled_input(event: InputEvent) -> void:
	if delivery_open() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			cancel_delivery()
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
			close_card()
			get_viewport().set_input_as_handled()
		return
	if card_open() and event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ENTER or event.keycode == KEY_ESCAPE or event.keycode == KEY_KP_ENTER):
		close_card()
		get_viewport().set_input_as_handled()
