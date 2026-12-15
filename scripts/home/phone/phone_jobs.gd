extends Control
# Culi24h: the phone's job-hunting app. Listings of part-time work with their pay; applying sends the
# application and the employer answers on Tili, then books a time to come in (the conversation is the
# employer's own script, e.g. ship_job.gd; this page only lists, applies and shows how far each
# application got). Each listing is data in JOBS, so another job is one more entry.
const Kit := preload("res://scripts/home/phone/phone_kit.gd")
const BRAND := Color(0.96, 0.50, 0.10)
const PAGE := Color(0.97, 0.96, 0.94)
const TOP_SPACE := 54
const TABS := [["listings", "Việc làm"], ["applied", "Đã ứng tuyển"]]
# How far an application got; 0 is "not applied".
const STEPS := ["Đã gửi hồ sơ", "Nhà tuyển dụng nhắn tin", "Hẹn phỏng vấn", "Đã nhận việc"]
const JOBS := [{
	"id": "ship",
	"title": "Shipper bán thời gian",
	"company": "Ship Siêu Siêu Tốc",
	"pay": "20$ một giờ + thưởng giao gọn",
	"where": "Đường Cổ Đằng, phường Cổ Đằng",
	"tags": ["Bán thời gian", "Ca linh hoạt", "Tự chạy xe"],
	"text": "Giao hàng quanh phường, mỗi ca vài kiện. Giao thứ tự nào tùy bạn, giao càng gọn thưởng càng nhiều. Nhà tuyển dụng sẽ nhắn tin để hẹn phỏng vấn.",
}, {
	"id": "bar",
	"title": "Nhân viên pha chế",
	"company": "Cà Phê Bến Sông",
	"pay": "15$ một giờ + tiền boa theo điểm đánh giá",
	"where": "Đường Bến Trầu, phường Cổ Đằng",
	"tags": ["Bán thời gian", "Pha cà phê", "Nước chanh"],
	"text": "Pha cà phê và nước chanh cho khách tại quán. Mỗi ly được khách chấm điểm, điểm càng cao tiền boa càng nhiều. Chủ quán sẽ nhắn tin để hẹn gặp.",
}]
signal applied(job_id: String)
var tab := "listings"
var steps := {}               # job id -> 0..4
var notes := {}               # job id -> a line under the status
var tab_buttons := {}
var list_box: VBoxContainer
var scroll: ScrollContainer
var apply_buttons := {}

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := Panel.new()
	paper.add_theme_stylebox_override("panel", Kit.box(PAGE))
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	var logo := Kit.text("Culi24h", 28, BRAND, self, true)
	logo.position = Vector2(20, TOP_SPACE - 4)
	var tagline := Kit.text("Việc làm theo giờ quanh bạn", 13, Kit.GREY, self)
	tagline.position = Vector2(22, TOP_SPACE + 32)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(14, TOP_SPACE + 60)
	tabs.size = Vector2(372, 34)
	tabs.add_theme_constant_override("separation", 8)
	add_child(tabs)
	for entry in TABS:
		var button := _chip(entry[1], tabs, set_tab.bind(entry[0]))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_buttons[entry[0]] = button
	scroll = ScrollContainer.new()
	scroll.position = Vector2(14, TOP_SPACE + 104)
	scroll.size = Vector2(372, 640)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.custom_minimum_size.x = 366
	list_box.add_theme_constant_override("separation", 12)
	scroll.add_child(list_box)
	for job in JOBS:
		steps[job.id] = 0
		notes[job.id] = ""
	set_tab("listings")

# ---- state ----------------------------------------------------------------------------------

func job_data(id: String) -> Dictionary:
	for job in JOBS:
		if job.id == id:
			return job
	return {}

func step_of(id: String) -> int:
	return steps.get(id, 0)

func applied_count() -> int:
	var count := 0
	for id in steps:
		if steps[id] > 0:
			count += 1
	return count

func set_tab(name: String) -> void:
	tab = name
	_refresh()

# The employer moves an application along (0 takes it back), with an optional line to show under it.
func set_step(id: String, step: int, note := "") -> void:
	steps[id] = clampi(step, 0, STEPS.size())
	notes[id] = note
	_refresh()

func apply(id: String) -> void:
	if step_of(id) > 0:
		return
	set_step(id, 1, "Đang chờ nhà tuyển dụng phản hồi.")
	applied.emit(id)

# ---- drawing --------------------------------------------------------------------------------

func _chip(label: String, parent: Node, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 13)
	button.custom_minimum_size = Vector2(0, 34)
	button.pressed.connect(action)
	parent.add_child(button)
	_paint(button, false)
	return button

func _paint(button: Button, on: bool, accent := BRAND) -> void:
	var fill := accent if on else Color.WHITE
	var ink := Color.WHITE if on else Kit.INK
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := Kit.box(fill.darkened(0.08) if state == "pressed" else fill, 10, 1, Color(0.84, 0.82, 0.78) if not on else accent)
		style.content_margin_left = 10
		style.content_margin_right = 10
		button.add_theme_stylebox_override(state, style)
	for colour in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		button.add_theme_color_override(colour, ink)

func _refresh() -> void:
	if list_box == null:
		return
	for key in tab_buttons:
		_paint(tab_buttons[key], key == tab)
	tab_buttons.applied.text = "Đã ứng tuyển (%d)" % applied_count()
	for child in list_box.get_children():
		child.queue_free()
	apply_buttons = {}
	if tab == "listings":
		for job in JOBS:
			list_box.add_child(_listing(job))
	else:
		var any := false
		for job in JOBS:
			if step_of(job.id) > 0:
				list_box.add_child(_application(job))
				any = true
		if not any:
			var empty := Kit.wrapped("Bạn chưa ứng tuyển việc nào. Chọn một tin ở tab Việc làm.", 14, Kit.GREY, list_box, 360)
			empty.custom_minimum_size.y = 60

func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := Kit.box(Color.WHITE, 16, 1, Color(0.88, 0.86, 0.82))
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	panel.set_meta("column", column)
	return column

func _listing(job: Dictionary) -> Control:
	var column := _card()
	Kit.text(job.title, 18, Kit.INK, column, true)
	Kit.text("%s · %s" % [job.company, job.where], 12, Kit.GREY, column)
	Kit.text(job.pay, 15, BRAND.darkened(0.12), column, true)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 6)
	column.add_child(tags)
	for tag in job.tags:
		var pill := PanelContainer.new()
		var look := Kit.box(Color(0.99, 0.93, 0.85), 8)
		look.content_margin_left = 8
		look.content_margin_right = 8
		look.content_margin_top = 2
		look.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", look)
		Kit.text(tag, 11, BRAND.darkened(0.25), pill)
		tags.add_child(pill)
	Kit.wrapped(job.text, 12, Kit.INK, column, 330)
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 38)
	button.add_theme_font_size_override("font_size", 14)
	var done := step_of(job.id) > 0
	button.text = "Đã ứng tuyển ✓" if done else "Ứng tuyển ngay"
	button.disabled = done
	_paint(button, not done)
	button.pressed.connect(apply.bind(job.id))
	column.add_child(button)
	apply_buttons[job.id] = button
	return column.get_parent()

func _application(job: Dictionary) -> Control:
	var column := _card()
	Kit.text(job.title, 17, Kit.INK, column, true)
	Kit.text(job.company, 12, Kit.GREY, column)
	var step := step_of(job.id)
	var track := VBoxContainer.new()
	track.add_theme_constant_override("separation", 4)
	column.add_child(track)
	for i in range(STEPS.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		track.add_child(row)
		var reached := i < step
		var dot := Kit.text("●" if reached else "○", 14, BRAND if reached else Color(0.72, 0.70, 0.66), row)
		dot.custom_minimum_size.x = 18
		var label := Kit.text(STEPS[i], 13, Kit.INK if reached else Kit.GREY, row, i == step - 1)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if notes.get(job.id, "") != "":
		Kit.wrapped(notes[job.id], 12, BRAND.darkened(0.2), column, 330, true)
	return column.get_parent()
