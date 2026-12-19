extends Control
# The teacher's questions in class (Ngày 2): one question at a time with four answers (keys 1-4 or
# a click), then whether it was right and why, until the period's questions are done.
# Questions come from data/class_questions.json, where the right answer is always listed first;
# the answers are shuffled here.
signal finished(right: int, asked: int)
const UI := preload("res://scripts/day/school_ui.gd")
const INK := UI.CHALK
const GOOD := UI.CHALK_GREEN
const BAD := UI.CHALK_RED
var rng := RandomNumberGenerator.new()
var title := ""
var questions: Array = []
var index := 0
var right := 0
# The button picked for the current question, -1 while it is still open.
var picked := -1
# Display slot -> index in the question's answer list (0 is the right one).
var order: Array[int] = []
var panel: PanelContainer
var header: Label
var question: Label
var buttons: Array[Button] = []
var verdict: Label
var next_hint: Label
var tally: Label
# After an answer the next question comes by itself once this runs out (time to read why).
var auto_left := -1.0
var auto_total := 1.0
var auto_bar: ColorRect
var marks: Array[String] = []
# With a hint: two wrong answers of each question are struck out before Peter picks.
var hinted := false

func setup() -> void:
	name = "ClassQuiz"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The classroom's board: green slate in a wooden frame, chalk writing, a tray at the bottom.
	panel = UI.ChalkBoard.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -450
	panel.offset_right = 450
	panel.offset_top = -350
	panel.offset_bottom = -26
	panel.add_theme_stylebox_override("panel", UI.board_box(Vector4(30, 18, 30, 22)))
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	panel.add_child(stack)
	var top := HBoxContainer.new()
	stack.add_child(top)
	header = UI.label(15, UI.CHALK_YELLOW, 700)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(header)
	tally = UI.label(16, UI.CHALK, 700, false)
	tally.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(tally)
	var rule := ColorRect.new()
	rule.color = Color(UI.CHALK, 0.3)
	rule.custom_minimum_size = Vector2(0, 2)
	stack.add_child(rule)
	question = UI.label(23, INK, 700)
	question.custom_minimum_size.y = 62
	stack.add_child(question)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	stack.add_child(grid)
	for slot in range(4):
		var button := Button.new()
		button.custom_minimum_size = Vector2(408, 46)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(choose.bind(slot))
		var number := UI.badge(str(slot + 1), Color(UI.CHALK, 0.9), UI.BOARD, 14)
		number.position = Vector2(10, 9)
		button.add_child(number)
		grid.add_child(button)
		buttons.append(button)
		_chalk(button)
	verdict = UI.label(16, INK, 600)
	verdict.custom_minimum_size.y = 46
	stack.add_child(verdict)
	next_hint = UI.label(12, Color(UI.CHALK, 0.6), 500)
	next_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stack.add_child(next_hint)
	auto_bar = ColorRect.new()
	auto_bar.color = Color(UI.CHALK_YELLOW, 0.7)
	auto_bar.custom_minimum_size = Vector2(0, 3)
	auto_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stack.add_child(auto_bar)
	hide()

# An answer box chalked on the board; `mark` paints it right or wrong once answered.
func _chalk(button: Button, mark := Color.TRANSPARENT, faded := false) -> void:
	UI.style_button(button, "chalk", 17)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state) as StyleBoxFlat
		style.content_margin_left = 50
		if mark != Color.TRANSPARENT:
			style.bg_color = Color(mark, 0.16)
			style.border_color = mark
			style.set_border_width_all(3)
	if faded:
		button.add_theme_color_override("font_disabled_color", Color(UI.CHALK, 0.35))

func open(period_title: String, items: Array) -> void:
	title = period_title
	questions = items
	index = 0
	right = 0
	marks.clear()
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_question()

func is_open() -> bool:
	return visible

func _show_question() -> void:
	picked = -1
	var item: Dictionary = questions[index]
	header.text = "%s  ·  Câu %d/%d" % [title, index + 1, questions.size()]
	question.text = item.q
	order.clear()
	for i in range(item.a.size()):
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	for slot in range(buttons.size()):
		buttons[slot].text = str(item.a[order[slot]])
		buttons[slot].disabled = false
		_chalk(buttons[slot])
	if hinted:
		var struck := 0
		for slot in range(buttons.size()):
			if slot != right_slot() and struck < 2 and slot < order.size():
				struck += 1
				buttons[slot].disabled = true
				_chalk(buttons[slot], Color.TRANSPARENT, true)
	verdict.text = ""
	next_hint.text = "Phím 1–4 hoặc bấm chuột để chọn đáp án"
	auto_left = -1.0
	auto_bar.custom_minimum_size.x = 0
	_update_tally()

func _update_tally() -> void:
	var dots := []
	for i in range(questions.size()):
		dots.append(marks[i] if i < marks.size() else ("●" if i == index else "○"))
	tally.text = "  ".join(dots)

# The display slot holding the right answer.
func right_slot() -> int:
	return order.find(0)

func choose(slot: int) -> void:
	if not visible or picked >= 0 or slot < 0 or slot >= buttons.size() or buttons[slot].disabled:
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
	verdict.add_theme_color_override("font_color", GOOD if ok else BAD)
	verdict.text = ("✓ Đúng! " if ok else "✗ Chưa đúng. ") + str(questions[index].get("why", ""))
	auto_total = 2.2 + minf(2.3, str(questions[index].get("why", "")).length() / 55.0)
	auto_left = auto_total
	next_hint.text = ("Tự chuyển câu tiếp" if index < questions.size() - 1 else "Tự kết thúc tiết") + " · Enter để qua ngay"

func _process(delta: float) -> void:
	if not visible or picked < 0 or auto_left < 0.0:
		return
	auto_left -= delta
	auto_bar.custom_minimum_size.x = (panel.size.x - 60.0) * clampf(auto_left / auto_total, 0.0, 1.0)
	if auto_left <= 0.0:
		auto_left = -1.0
		advance()

func advance() -> void:
	if not visible or picked < 0:
		return
	auto_left = -1.0
	index += 1
	if index < questions.size():
		_show_question()
		return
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
