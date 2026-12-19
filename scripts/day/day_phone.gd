extends Node
# The phone in Peter's pocket at school (Tab), the same phone as in the town: Tili with the group's
# chat and the school's notices, the calendar with today's timetable (phone_schedule.gd). Breaks
# have no menus: the group texts, and when they ask something the answers are reply chips in the
# chat (ask()), picked whenever the player opens it.
const Phone := preload("res://scripts/home/home_phone.gd")
const Schedule := preload("res://scripts/home/phone/phone_schedule.gd")
const GROUP := "nhom"
const SCHOOL := "truong"
var day: Node
var phone: Control
var schedule: Control
# The question waiting in the chat, and its answers: answered() reads the pick, -1 while waiting.
var asking := ""
var answers: Array = []
var picked := -1
signal answered(key: String, index: int)

func setup(school_day: Node, morning: Array) -> void:
	day = school_day
	name = "DayPhone"
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	phone = Phone.new()
	layer.add_child(phone)
	phone.date_text = "Ngày %d · Trường THPT NEH" % day.day_number
	phone.dismiss_requested.connect(toggle)
	schedule = Schedule.new()
	phone.install_app("calendar", schedule)
	schedule.build()
	schedule.set_day("Hôm nay · Trường THPT NEH", "Lịch học · Ngày %d" % day.day_number, day.schedule_items(day.subjects))
	schedule.opened.connect(func() -> void: schedule.set_now(day.minute))
	phone.add_thread(GROUP, "Nhóm 4 đứa", "4 thành viên", Color(0.36, 0.52, 0.62), "N")
	phone.add_thread(SCHOOL, "Trường NEH", "Thông báo", Color(0.2, 0.42, 0.36), "T")
	# This morning's messages, already read on the way.
	phone.clock_label.text = "06:30"
	for entry in morning:
		phone.tili.receive(GROUP, "%s: %s" % [entry[0], entry[1]])
	phone.tili.threads[GROUP].unread = 0
	phone.reply_chosen.connect(_on_reply)

# The phone's clock is the school day's.
func _process(_delta: float) -> void:
	if phone != null:
		phone.clock_label.text = day.clock_text()

func is_open() -> bool:
	return phone != null and phone.is_open()

func toggle() -> void:
	if not is_open() and day.ui_open():
		return
	phone.toggle()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_open() else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_TAB:
		toggle()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and is_open():
		toggle()
		get_viewport().set_input_as_handled()

# A message from someone in the group (or the school), buzzing in the pocket.
func text(sender: String, words: String, thread := GROUP) -> void:
	phone.receive(thread, ("%s: %s" % [sender, words]) if thread == GROUP else words)

# A question in the group's chat; the answer comes through `answered` when the player picks a chip.
func ask(key: String, sender: String, words: String, options: Array) -> void:
	asking = key
	answers = options
	picked = -1
	text(sender, words)
	phone.offer_replies(options)

func _on_reply(index: int) -> void:
	if asking == "" or index < 0 or index >= answers.size():
		return
	var key := asking
	asking = ""
	picked = index
	phone.clear_replies()
	phone.send_mine(GROUP, answers[index])
	answered.emit(key, index)
