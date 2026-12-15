extends Control
# Quầy pha chế: the screen side of a bartender shift at Cà Phê Bến Sông (bartender_job.gd).
#
# The drink is made on the real table by the café (bar_counter.gd) and the rules live in scripts/town/bar/
# (bar_session.gd, bar_evaluator.gd); this is only what sits over the view: which customer it is, what they
# said, what the last one answered, a hint for the hand, and the board at the end of the shift.
signal finished(summary: Dictionary)
signal quit_requested
const SKIN := Color(0.02, 0.03, 0.035, 0.98)
const EDGE := Color(0.46, 0.76, 0.76)
const OUTCOME_NAMES := {"perfect": "Hoàn hảo", "fine": "Tạm được", "fail": "Khách bỏ đi"}
const OUTCOME_COLOURS := {"perfect": Color(0.55, 1.0, 0.65), "fine": Color(1.0, 0.9, 0.55), "fail": Color(1.0, 0.55, 0.5)}
var counter: Node3D
var wage := 15
var summary := {}
var summary_up := false
var title_label: Label
var head: PanelContainer
var out_button: Button
var ticket: PanelContainer
var ticket_name: Label
var ticket_line: Label
var ticket_note: Label
var feedback: Label
var hint_label: Label
var body: VBoxContainer
var foot: PanelContainer
var summary_box: VBoxContainer

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 45
	head = _skin_panel(0.78)
	# Only the buttons, in the top right corner (the title shows at the end of the shift).
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	head.offset_right = -24
	head.offset_top = 16
	head.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(head)
	var bar := HBoxContainer.new()
	head.add_child(bar)
	title_label = _label("", 22, EDGE)
	title_label.visible = false
	bar.add_child(title_label)
	out_button = Button.new()
	out_button.text = "Rời quầy · Q"
	out_button.focus_mode = Control.FOCUS_NONE
	out_button.visible = false
	out_button.pressed.connect(func(): if counter != null: counter.leave_counter())
	bar.add_child(out_button)
	# No buttons on screen during a shift: Q leaves the counter, and stopping early is asked of Bơ Tồ.
	var quit := Button.new()
	quit.text = "Dừng ca"
	quit.focus_mode = Control.FOCUS_NONE
	quit.visible = false
	quit.pressed.connect(func(): quit_requested.emit())
	bar.add_child(quit)
	body = VBoxContainer.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	body.offset_left = 24
	body.offset_top = 78
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	_build_ticket(body)
	foot = _skin_panel(0.78)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 24
	foot.offset_right = -24
	foot.offset_bottom = -16
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot)
	var notes := VBoxContainer.new()
	foot.add_child(notes)
	feedback = _label("", 20, Color(1.0, 0.9, 0.55))
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.custom_minimum_size = Vector2(900, 0)
	notes.add_child(feedback)
	hint_label = _label("", 15, Color(0.74, 0.82, 0.82))
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size = Vector2(900, 0)
	notes.add_child(hint_label)

func _skin_panel(alpha: float) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(SKIN.r, SKIN.g, SKIN.b, alpha)
	style.border_color = EDGE
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	return panel

func _label(text: String, size_px: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", colour)
	return label

func _build_ticket(parent: Control) -> void:
	ticket = PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.95, 0.92, 0.82)
	paper.set_corner_radius_all(4)
	paper.set_content_margin_all(14)
	ticket.add_theme_stylebox_override("panel", paper)
	ticket.custom_minimum_size = Vector2(270, 0)
	ticket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ticket.visible = false
	parent.add_child(ticket)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	ticket.add_child(lines)
	lines.add_child(_label("PHIẾU GỌI MÓN", 13, Color(0.45, 0.4, 0.3)))
	ticket_name = _label("", 20, Color(0.15, 0.12, 0.08))
	ticket_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_name.custom_minimum_size.x = 240
	lines.add_child(ticket_name)
	ticket_line = _label("", 17, Color(0.25, 0.2, 0.14))
	ticket_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_line.custom_minimum_size.x = 240
	lines.add_child(ticket_line)
	ticket_note = _label("", 14, Color(0.4, 0.34, 0.24))
	ticket_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_note.custom_minimum_size.x = 240
	lines.add_child(ticket_note)

# The table this HUD belongs to: its hints, the customer's order and answers show here.
func bind(table: Node3D, hourly := 15) -> void:
	counter = table
	wage = hourly
	table.hint_changed.connect(func(text): hint_label.text = text)
	table.customer_spoke.connect(_on_order)
	table.answered.connect(_on_answer)
	table.shift_over.connect(show_summary)
	table.reading_changed.connect(func(on): visible = not on)
	hint_label.text = table._last_hint

func _process(_delta: float) -> void:
	if counter == null or counter.session == null or summary_up:
		return
	var session: RefCounted = counter.session
	# Away from the counter the player sees the customers for themselves: no bar, no hint, only the order
	# they took and what a customer answers.
	head.visible = false
	hint_label.visible = not counter.away and hint_label.text != ""
	foot.visible = hint_label.visible or feedback.text != ""
	if session.state == session.State.WAITING:
		ticket.visible = false
		if feedback.text != "" and counter._answer_clock > counter.ANSWER_DELAY:
			feedback.text = ""

func _on_order(customer: String, line: String) -> void:
	feedback.text = ""
	ticket.visible = true
	ticket_name.text = customer
	ticket_line.text = "“%s”" % line
	var order: RefCounted = counter.session.current_order()
	ticket_note.text = "Món: %s · %s" % [order.drink.display_name, "tại bàn" if counter.dine_in() else "mang đi"]

func _on_answer(result: Dictionary) -> void:
	var colour: Color = OUTCOME_COLOURS[result.outcome]
	feedback.add_theme_color_override("font_color", colour)
	var tail := "%d/10 · %s" % [result.score, OUTCOME_NAMES[result.outcome]]
	if result.wrong:
		tail = "Sai món · không tính điểm"
	feedback.text = "%s: “%s”   %s" % [result.customer, result.remark, tail]

# The shift is over (all served, or stopped early): a board of the drinks, the pay and the tip.
func show_summary(data: Dictionary) -> void:
	if summary_up:
		return
	summary = data
	summary_up = true
	body.hide()
	foot.hide()
	title_label.text = "Hết ca · %d ly" % data.served
	title_label.visible = true
	head.visible = true
	var card := _skin_panel(0.94)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size = Vector2(620, 0)
	add_child(card)
	summary_box = VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 6)
	card.add_child(summary_box)
	for result in data.results:
		var row := _label("%s · %s    %d/10 · %s" % [result.customer, result.drink, result.score, OUTCOME_NAMES[result.outcome]], 17, OUTCOME_COLOURS[result.outcome])
		summary_box.add_child(row)
	if data.results.is_empty():
		summary_box.add_child(_label("Chưa làm ly nào.", 17, Color(0.93, 0.95, 0.92)))
	summary_box.add_child(_label("Điểm trung bình: %.1f/10" % data.average, 20, Color(1.0, 0.9, 0.55)))
	var hours := "%d phút làm × %d$/giờ = %d$" % [data.minutes, wage, int(round(wage * data.minutes / 60.0))]
	summary_box.add_child(_label("Lương giờ: %s" % hours, 17, Color(0.93, 0.95, 0.92)))
	var tip_text := "Tiền boa: %d$" % data.tip if data.tip > 0 else ("Tiền boa: không có (cần mọi ly đều 10 điểm)" if data.served > 0 else "Tiền boa: không có")
	summary_box.add_child(_label(tip_text, 17, Color(0.55, 1.0, 0.65) if data.tip > 0 else Color(0.74, 0.78, 0.78)))
	var done := Button.new()
	done.text = "Nhận lương · Enter"
	done.custom_minimum_size.y = 42
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(func(): finished.emit(summary))
	summary_box.add_child(done)

func stop_early() -> void:
	if not summary_up and counter != null:
		counter.stop_shift()

func _unhandled_input(event: InputEvent) -> void:
	if summary_up and event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		finished.emit(summary)
		get_viewport().set_input_as_handled()
