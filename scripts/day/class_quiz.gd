extends Control
# The teacher's questions (Ngày 2), keys 1-4 or a click on the answer cards.
# In class (one theory question, `big`, with `notes` and `explain`), three steps:
#   call    · the teacher: "Xin mời em trả lời." Peter answers, asks for a hint or says he doesn't know.
#   ask     · the question in the speech box, the four answers on the cards at the right.
#   explain · a dialogue of its own, page by page: what the picked answer means, then the right
#             answer and why. Right, wrong or no answer, the teacher always explains. No timer.
# Homework (small questions with `why`) skips the call: verdict and why, then on by itself.
# Questions come from data/class_questions.json, where the right answer is always listed first;
# the answers are shuffled here.
signal finished(right: int, asked: int)
# An answer was picked, or Peter said he didn't know (the teacher starts explaining).
signal answered(ok: bool)
const UI := preload("res://scripts/day/school_ui.gd")
const INK := UI.CHALK
const GOOD := UI.CHALK_GREEN
const BAD := UI.CHALK_RED
const CALL_ANSWER := "Dạ, em xin trả lời"
const CALL_HINT := "Xin gợi ý"
const CALL_PASS := "Em không biết"
const CALLS := [CALL_ANSWER, CALL_HINT, CALL_PASS]
var rng := RandomNumberGenerator.new()
# What the teacher says when calling on Peter (data/school_day.json, key called_on).
var call_line := "Xin mời em trả lời."
var title := ""
# Who explains ("" for homework: the book's answer key).
var teacher := ""
var questions: Array = []
var index := 0
var right := 0
# "call", "ask", "explain", "small" (a homework answer showing its why) or "" when closed.
var stage := ""
# The class starts with the teacher calling on Peter.
var calls := false
# Peter said he didn't know: no answer, the teacher explains anyway.
var passed := false
# The explanation's pages and the one showing.
var pages: Array[String] = []
var page := 0
# The button picked for the current question, -1 while it is still open.
var picked := -1
# Display slot -> index in the question's answer list (0 is the right one).
var order: Array[int] = []
# The speech box at the bottom left: the teacher's line, the question or the explanation.
var panel: PanelContainer
# The teacher's name on a tag over the speech box ("Bài tập" for homework).
var name_tag: Label
var header: Label
var verdict: Label
var question: Label
# The four answer cards stacked on the right, a little staggered and tilted.
var cards: Control
var buttons: Array[Button] = []
var go: Button
var next_hint: Label
var tally: Label
# After a homework answer the next question comes by itself once this runs out (time to read why).
var auto_left := -1.0
var auto_total := 1.0
var auto_bar: ColorRect
var marks: Array[String] = []
# With a hint: two wrong answers of each question are struck out before Peter picks.
var hinted := false
# Where each answer card sits in `cards` and how much it leans, top to bottom.
const CARD_SIZE := Vector2(470, 60)
const CARD_STEP := 74.0
const CARD_SHIFT := [34.0, 0.0, 50.0, 14.0]
const CARD_TILT := [-1.6, 1.1, -0.9, 1.7]
const SKEW := 0.22

func setup() -> void:
	name = "ClassQuiz"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Bottom left: the name tag, then the speech box; it grows upward with its text, the classroom
	# and the teacher at the board stay in view above it.
	var left := VBoxContainer.new()
	left.anchor_left = 0.0
	left.anchor_right = 0.55
	left.anchor_top = 1.0
	left.anchor_bottom = 1.0
	left.offset_left = 44
	left.offset_right = 0
	left.offset_top = -40
	left.offset_bottom = -40
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	left.add_theme_constant_override("separation", -8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.z_index = 1
	left.add_child(top)
	name_tag = UI.label(19, UI.NAVY, 700, false)
	var tag_box := UI.box(UI.STICKY, Color.TRANSPARENT, 0, 2, Vector4(22, 5, 26, 6))
	tag_box.skew = Vector2(SKEW, 0)
	name_tag.add_theme_stylebox_override("normal", tag_box)
	top.add_child(name_tag)
	header = UI.label(16, UI.CHALK, 600, false)
	header.add_theme_constant_override("outline_size", 6)
	header.add_theme_color_override("font_outline_color", Color(UI.NAVY, 0.9))
	header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(header)
	tally = UI.label(16, UI.CHALK, 700, false)
	tally.add_theme_constant_override("outline_size", 6)
	tally.add_theme_color_override("font_outline_color", Color(UI.NAVY, 0.9))
	tally.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tally.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(tally)
	panel = UI.ChalkBoard.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(UI.PAPER, 0.93), UI.PAPER_EDGE, 1, 4, Vector4(30, 26, 30, 18)))
	panel.custom_minimum_size.y = 150
	left.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	panel.add_child(stack)
	verdict = UI.label(20, INK, 700)
	stack.add_child(verdict)
	question = UI.label(22, INK, 600)
	question.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(question)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 14)
	stack.add_child(bottom)
	next_hint = UI.label(13, Color(UI.CHALK, 0.55), 500)
	next_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	next_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	next_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(next_hint)
	go = Button.new()
	go.custom_minimum_size = Vector2(150, 38)
	go.pressed.connect(advance)
	UI.style_button(go, "chalk", 16)
	go.hide()
	bottom.add_child(go)
	auto_bar = ColorRect.new()
	auto_bar.color = Color(UI.CHALK_YELLOW, 0.7)
	auto_bar.custom_minimum_size = Vector2(0, 3)
	auto_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stack.add_child(auto_bar)
	# Right: the answers, laid out by hand so each card can lean a little.
	cards = Control.new()
	cards.anchor_left = 1.0
	cards.anchor_right = 1.0
	cards.anchor_top = 0.5
	cards.anchor_bottom = 0.5
	cards.offset_left = -CARD_SIZE.x - 120
	cards.offset_right = -40
	cards.offset_top = -CARD_STEP * 2.0 + 60
	cards.offset_bottom = CARD_STEP * 2.0 + 60
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cards)
	for slot in range(4):
		var button := Button.new()
		button.position = Vector2(CARD_SHIFT[slot], slot * CARD_STEP)
		button.size = CARD_SIZE
		button.custom_minimum_size = CARD_SIZE
		button.pivot_offset = CARD_SIZE * 0.5
		button.rotation_degrees = CARD_TILT[slot]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.clip_text = true
		button.pressed.connect(choose.bind(slot))
		var number := UI.badge(str(slot + 1), UI.STICKY, UI.NAVY, 15)
		number.position = Vector2(18, 16)
		button.add_child(number)
		cards.add_child(button)
		buttons.append(button)
		_chalk(button)
	hide()

# An answer card; `mark` paints it right or wrong once answered, `faded` dims the others.
func _chalk(button: Button, mark := Color.TRANSPARENT, faded := false) -> void:
	UI.style_button(button, "chalk", 19)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state) as StyleBoxFlat
		style.skew = Vector2(SKEW, 0)
		style.content_margin_left = 62
		style.content_margin_right = 24
		style.set_border_width_all(1)
		style.border_width_left = 5
		if state == "normal":
			style.border_color = Color(UI.BLUE, 0.7)
		if mark != Color.TRANSPARENT:
			style.bg_color = Color(mark.darkened(0.7), 0.97)
			style.border_color = mark
			style.set_border_width_all(3)
			style.border_width_left = 7
	button.modulate.a = 0.45 if faded else 1.0
	if mark != Color.TRANSPARENT:
		button.add_theme_color_override("font_disabled_color", INK)

# `call`: the teacher calls on Peter first (class). `hinted` is left as the caller set it (homework
# with a hint); in class Peter can ask for one himself.
func open(period_title: String, items: Array, explained_by := "", call := false) -> void:
	title = period_title
	teacher = explained_by
	questions = items
	calls = call
	index = 0
	right = 0
	passed = false
	marks.clear()
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if calls:
		_show_call()
	else:
		_show_question()

func is_open() -> bool:
	return visible

# The current question is a big one: the teacher explains every answer.
func is_big() -> bool:
	return index < questions.size() and questions[index].has("notes")

# How the teacher speaks of themself: "thầy" or "cô", from "Thầy dạy Lý".
func _self() -> String:
	return teacher.get_slice(" ", 0).to_lower() if teacher != "" else "thầy cô"

func _speaker() -> void:
	name_tag.text = teacher if teacher != "" else "Bài tập"

# Shows `labels` on the first cards (the rest hidden), all open.
func _show_cards(labels: Array) -> void:
	cards.show()
	for slot in range(buttons.size()):
		buttons[slot].visible = slot < labels.size()
		if slot < labels.size():
			buttons[slot].text = str(labels[slot])
			buttons[slot].disabled = false
			_chalk(buttons[slot])

func _show_call() -> void:
	stage = "call"
	picked = -1
	_speaker()
	header.text = "%s  ·  Gọi trả lời" % title
	verdict.hide()
	question.text = call_line
	question.add_theme_color_override("font_color", INK)
	_show_cards(CALLS)
	go.hide()
	auto_bar.custom_minimum_size.x = 0
	next_hint.text = "Phím 1–3 hoặc bấm chuột"
	_update_tally()

func _show_question() -> void:
	stage = "ask"
	picked = -1
	var item: Dictionary = questions[index]
	var big := is_big()
	_speaker()
	header.text = ("%s  ·  Câu hỏi" % title) if big and questions.size() == 1 else "%s  ·  Câu %d/%d" % [title, index + 1, questions.size()]
	question.text = item.q
	question.add_theme_color_override("font_color", INK)
	order.clear()
	for i in range(item.a.size()):
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	_show_cards(order.map(func(i: int) -> String: return str(item.a[i])))
	if hinted:
		var struck := 0
		for slot in range(buttons.size()):
			if slot != right_slot() and struck < 2 and slot < order.size():
				struck += 1
				buttons[slot].disabled = true
				_chalk(buttons[slot], Color.TRANSPARENT, true)
	verdict.text = ""
	verdict.hide()
	go.hide()
	next_hint.text = "Phím 1–4 hoặc bấm chuột để chọn đáp án"
	auto_left = -1.0
	auto_bar.custom_minimum_size.x = 0
	_update_tally()

func _update_tally() -> void:
	var dots := []
	for i in range(questions.size()):
		dots.append(marks[i] if i < marks.size() else ("●" if i == index else "○"))
	# One question: no dots to count.
	tally.text = "  ".join(dots) if questions.size() > 1 else ""

# The display slot holding the right answer.
func right_slot() -> int:
	return order.find(0)

func choose(slot: int) -> void:
	if not visible or slot < 0 or slot >= buttons.size() or not buttons[slot].visible or buttons[slot].disabled:
		return
	if stage == "call":
		_respond(slot)
		return
	if stage != "ask" or picked >= 0:
		return
	picked = slot
	var ok := slot == right_slot()
	if ok:
		right += 1
	for i in range(buttons.size()):
		buttons[i].disabled = true
		_chalk(buttons[i], GOOD if i == right_slot() else (BAD if i == slot else Color.TRANSPARENT), i != right_slot() and i != slot)
	marks.append("✓" if ok else "✗")
	_update_tally()
	answered.emit(ok)
	if is_big():
		_explain(ok, order[slot])
		return
	stage = "small"
	verdict.add_theme_color_override("font_color", GOOD if ok else BAD)
	verdict.text = ("✓ Đúng! " if ok else "✗ Chưa đúng. ") + str(questions[index].get("why", ""))
	verdict.show()
	auto_total = 2.2 + minf(2.3, str(questions[index].get("why", "")).length() / 55.0)
	auto_left = auto_total
	next_hint.text = ("Tự chuyển câu tiếp" if index < questions.size() - 1 else "Tự kết thúc") + " · Enter để qua ngay"

# Peter's reply to being called on.
func _respond(slot: int) -> void:
	match CALLS[slot]:
		CALL_HINT:
			hinted = true
			_show_question()
		CALL_PASS:
			passed = true
			marks.append("–")
			answered.emit(false)
			_explain(false, -1)
		_:
			_show_question()

# The explanation, a dialogue of its own: the cards go away, the teacher talks page by page.
# `chosen` is the picked answer's index in the question's list (0 is right), -1 for no answer.
func _explain(ok: bool, chosen: int) -> void:
	var item: Dictionary = questions[index]
	var notes: Array = item.get("notes", [])
	var correct := str(item.a[0])
	pages.clear()
	if chosen < 0:
		verdict.add_theme_color_override("font_color", UI.CHALK_YELLOW)
		verdict.text = "Chưa trả lời"
		pages.append("Không sao, %s giải thích cho em nhé. Câu hỏi là: %s\nĐáp án đúng là «%s»." % [_self(), item.q, correct])
	elif ok:
		verdict.add_theme_color_override("font_color", GOOD)
		verdict.text = "✓ Đúng rồi!"
		pages.append("Em chọn «%s». Chính xác, giỏi lắm." % correct)
	else:
		verdict.add_theme_color_override("font_color", BAD)
		verdict.text = "✗ Chưa đúng"
		var about := str(notes[chosen]) if chosen < notes.size() else ""
		pages.append("Em chọn «%s».\n%s" % [str(item.a[chosen]), about])
		pages.append("Đáp án đúng là «%s»." % correct)
	if str(item.get("explain", "")) != "":
		if ok or chosen < 0:
			pages.append(str(item.explain))
		else:
			pages[pages.size() - 1] += "\n" + str(item.explain)
	stage = "explain"
	page = 0
	cards.hide()
	auto_left = -1.0
	auto_bar.custom_minimum_size.x = 0
	_show_page()

func _show_page() -> void:
	_speaker()
	header.text = "%s  ·  Giải thích %d/%d" % [title, page + 1, pages.size()]
	verdict.visible = page == 0
	question.text = pages[page]
	question.add_theme_color_override("font_color", INK)
	var last := page == pages.size() - 1
	go.text = ("Hiểu rồi" if index == questions.size() - 1 else "Câu tiếp") if last else "Tiếp ▸"
	go.show()
	next_hint.text = "Enter hoặc bấm nút để tiếp tục"

func _process(delta: float) -> void:
	if not visible or stage != "small" or auto_left < 0.0:
		return
	auto_left -= delta
	auto_bar.custom_minimum_size.x = (panel.size.x - 60.0) * clampf(auto_left / auto_total, 0.0, 1.0)
	if auto_left <= 0.0:
		auto_left = -1.0
		advance()

# Enter / the button: answer when called on, turn the explanation's page, or go on.
func advance() -> void:
	if not visible:
		return
	match stage:
		"call":
			_respond(0)
		"explain":
			page += 1
			if page < pages.size():
				_show_page()
			else:
				_next()
		"small":
			_next()

func _next() -> void:
	auto_left = -1.0
	index += 1
	if index < questions.size():
		_show_question()
		return
	stage = ""
	cards.show()
	hide()
	finished.emit(right, questions.size())

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key >= KEY_1 and key <= KEY_4:
		choose(key - KEY_1)
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]:
		advance()
	else:
		return
	get_viewport().set_input_as_handled()
