extends Control
# Lịch: the phone's calendar on a school day, a day view of the timetable as a calendar app shows
# it (a time column, a coloured block per period, a red line at the time now). The day is handed in
# by set_day(); `opened` tells the scene the player looked (school_morning.gd notes the timetable).
const Kit := preload("res://scripts/home/phone/phone_kit.gd")
const PAGE := Color(0.98, 0.98, 0.99)
const RED := Color(0.92, 0.23, 0.2)
const TOP_SPACE := 54
const KINDS := {
	"lesson": Color(0.2, 0.47, 0.86),
	"break": Color(0.55, 0.6, 0.66),
	"activity": Color(0.18, 0.6, 0.45),
	"lunch": Color(0.93, 0.56, 0.16),
	"club": Color(0.6, 0.36, 0.78)}
signal opened
var date_label: Label
var title_label: Label
var list_box: VBoxContainer
var rows: Array = []
var now_minute := -1.0

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := Panel.new()
	paper.add_theme_stylebox_override("panel", Kit.box(PAGE))
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	date_label = Kit.text("", 14, RED, self, true)
	date_label.position = Vector2(22, TOP_SPACE)
	title_label = Kit.text("Lịch học", 30, Kit.INK, self, true)
	title_label.position = Vector2(20, TOP_SPACE + 18)
	var rule := ColorRect.new()
	rule.color = Kit.LINE
	rule.position = Vector2(0, TOP_SPACE + 64)
	rule.size = Vector2(400, 1)
	add_child(rule)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(12, TOP_SPACE + 72)
	scroll.size = Vector2(376, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.custom_minimum_size.x = 370
	list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(list_box)
	visibility_changed.connect(func():
		if visible:
			opened.emit())

# `items`: {start, end (minutes), title, place, kind (a key of KINDS)}.
func set_day(date: String, heading: String, items: Array) -> void:
	date_label.text = date.to_upper()
	title_label.text = heading
	rows = items
	_refresh()

func set_now(minute: float) -> void:
	now_minute = minute
	_refresh()

static func clock(minute: float) -> String:
	var whole := posmod(int(floor(minute)), 1440)
	return "%02d:%02d" % [whole / 60, whole % 60]

func _refresh() -> void:
	if list_box == null:
		return
	for child in list_box.get_children():
		child.queue_free()
	for item in rows:
		list_box.add_child(_row(item))

func _row(item: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var times := VBoxContainer.new()
	times.custom_minimum_size.x = 50
	times.add_theme_constant_override("separation", -2)
	row.add_child(times)
	var start := Kit.text(clock(item.start), 13, Kit.INK, times, true)
	start.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var stop := Kit.text(clock(item.end), 12, Kit.GREY, times)
	stop.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var colour: Color = KINDS.get(item.get("kind", "lesson"), KINDS.lesson)
	var now: bool = now_minute >= item.start and now_minute < item.end
	var done: bool = now_minute >= item.end
	var block := PanelContainer.new()
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Taller for longer periods, as a day view scales them by time.
	block.custom_minimum_size.y = clampf((item.end - item.start) * 0.62, 34.0, 70.0)
	var style := Kit.box(colour.lerp(Color.WHITE, 0.82 if not now else 0.7), 8)
	style.border_width_left = 4
	style.border_color = colour
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	if now:
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
	block.add_theme_stylebox_override("panel", style)
	row.add_child(block)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	block.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var name: Label = Kit.text(item.title, 15, colour.darkened(0.45), heading, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if now:
		Kit.text("Bây giờ", 12, RED, heading, true)
	if str(item.get("place", "")) != "":
		Kit.text(item.place, 12, colour.darkened(0.2), column)
	if done:
		row.modulate.a = 0.5
	return row
