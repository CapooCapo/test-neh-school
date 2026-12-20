extends "res://scripts/cement/cement_hud.gd"
# The school day's HUD, in the same look as the nights' (compact_hud.gd, cement_hud.gd) and the
# town's: the goal top left (from cement_hud.gd), the clock top right with the period under it and
# the day's timetable in a dark box (T folds it away), the wallet, khéo léo, clues and stamina
# bottom left, and the key panel (key_hints.gd) with the day's keys. compact_hud.gd draws nothing
# by day.
const KEYS := [["WASD", "Di chuyển"], ["Shift", "Chạy"], ["Space", "Nhảy"], ["E", "Tương tác"], ["T", "Thời khóa biểu"], ["Esc", "Tạm dừng"], ["K", "Hiện/Ẩn khung phím"]]
const INK := Color(0.77, 0.84, 0.81)
const KEY_YELLOW := Color(1.0, 0.86, 0.48)
const STAMINA_GREY := Color(0.80, 0.81, 0.85)
var day: Node
var panels: Control
var timetable_open := true
var pill_style := StyleBoxFlat.new()
var bolt := PackedVector2Array([Vector2(47, -44), Vector2(36, -29), Vector2(43, -29), Vector2(40, -18), Vector2(52, -34), Vector2(45, -34), Vector2(49, -44)])

func setup(school: Node3D) -> void:
	super.setup(school)
	name = "DayHud"
	guard_line.hide()
	pill_style.set_corner_radius_all(8)
	pill_style.anti_aliasing = true
	panels = Control.new()
	panels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.draw.connect(_draw_panels)
	add_child(panels)
	if world.get("key_hints") != null:
		world.key_hints.keys = KEYS
		world.key_hints.queue_redraw()

func _process(delta: float) -> void:
	super._process(delta)
	panels.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		timetable_open = not timetable_open

# The school day's script, for its steps and times.
func _day() -> Script:
	return day.get_script()

# Rows of the day's timetable: [time, what, note].
func timetable() -> Array:
	if day == null or day.subjects.size() < 4:
		return []
	var S := _day()
	return [
		[S.PERIODS[0].start, "Tiết 1", day.subjects[0].title],
		[S.RECESS, "Giải lao", "hành lang"],
		[S.PERIODS[1].start, "Tiết 2", day.subjects[1].title],
		[S.NOON, "Nghỉ trưa", "1 việc chính + 1 phụ"],
		[S.PERIODS[2].start, "Tiết 3", day.subjects[2].title],
		[S.PERIODS[3].start, "Tiết 4", day.subjects[3].title],
		[S.AFTERNOON_ENDS, "Tan học", "tự do · về nhà"]]

# The timetable row that is now (or next).
func current_row() -> int:
	if day == null:
		return 0
	var steps: Dictionary = _day().Step
	var step: int = day.step
	if step == steps.WALK or step == steps.SIT:
		return 0
	if step == steps.LESSON:
		return [0, 2, 4, 5][day.period]
	if step == steps.RECESS:
		return 1
	if step == steps.BREAK:
		return 3
	if step == steps.BACK:
		return 4
	return 6

func period_text() -> String:
	if day == null:
		return ""
	var steps: Dictionary = _day().Step
	var step: int = day.step
	if step == steps.WALK or step == steps.SIT:
		return "Sắp vào học" if day.minute < _day().MORNING else "Trễ giờ!"
	if step == steps.LESSON:
		return "Tiết %d · %s" % [day.period + 1, day.subjects[day.period].title]
	if step == steps.RECESS:
		return "Giải lao"
	if step == steps.BREAK:
		return "Nghỉ trưa"
	if step == steps.BACK:
		return "Vào học chiều"
	if step == steps.DISCUSS:
		return "Tan học"
	if step == steps.AFTER:
		return "Sau giờ học"
	return "Ra về"

func _text(value: String, at: Vector2, colour := INK, size_px := 16, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	panels.draw_string(panels.get_theme_default_font(), at, value, align, width, size_px, colour)

func _draw_panels() -> void:
	if day == null or fail_amount > 0.0:
		return
	var view := panels.size
	# The clock where the nights have it, the day and the period under it.
	_text(day.clock_text(), Vector2(view.x - 110, 40), INK, 22)
	var period := "Ngày %d · %s" % [day.day_number, period_text()]
	_text(period, Vector2(view.x - 330, 62), Color(1.0, 0.62, 0.5) if period_text() == "Trễ giờ!" else INK, 14, HORIZONTAL_ALIGNMENT_RIGHT, 300)
	_draw_timetable(Vector2(view.x - 270, 78))
	_draw_status(Vector2(0, view.y))

# A dark box like the key panel's: the time in key yellow, what it is, a mark on the current row.
func _draw_timetable(at: Vector2) -> void:
	var rows := timetable() if timetable_open else []
	var line := 18.0
	var box := Rect2(at, Vector2(240, 26 + rows.size() * line))
	panels.draw_rect(box, Color(0.025, 0.045, 0.05, 0.62))
	panels.draw_rect(box, Color(INK, 0.20), false, 1.0)
	_text("Thời khóa biểu" if timetable_open else "Thời khóa biểu · T để mở", at + Vector2(10, 17), Color(INK, 0.75), 12)
	if timetable_open:
		_text("T", at + Vector2(222, 17), KEY_YELLOW, 12)
	var now := current_row()
	for i in range(rows.size()):
		var y := at.y + 36 + i * line
		var row: Array = rows[i]
		var past := i < now
		var colour := Color(INK, 0.4) if past else INK
		if i == now:
			panels.draw_rect(Rect2(at.x + 1, y - 13, 238, 17), Color(KEY_YELLOW, 0.12))
		_text(_day().clock_of(row[0]), Vector2(at.x + 10, y), Color(KEY_YELLOW, 0.45) if past else KEY_YELLOW, 13)
		_text(row[1], Vector2(at.x + 56, y), colour, 13)
		_text(row[2], Vector2(at.x + 130, y), Color(colour, 0.7), 12, HORIZONTAL_ALIGNMENT_LEFT, 104)

# Bottom left, as on the nights: stamina's bolt and pill, and the wallet, khéo léo and clues above.
func _draw_status(corner: Vector2) -> void:
	var gear: Dictionary = day.gear
	var parts := ["Ví %d$" % int(gear.get("money", 0)), "Kiến thức %d" % int(gear.get("knowledge", 0)), "Khéo léo %d" % int(gear.get("skill", 0))]
	if day.searching:
		parts.append("Manh mối %d/%d" % [day.found.size(), day.clue_count()])
	_text(" · ".join(parts), corner + Vector2(30, -56), INK, 15)
	var player: CharacterBody3D = world.player
	panels.draw_colored_polygon(Transform2D(0, corner) * bolt, STAMINA_GREY)
	_pill(Rect2(corner.x + 70, corner.y - 38, 190, 12), player.stamina / player.max_stamina, STAMINA_GREY)

func _pill(rect: Rect2, amount: float, colour: Color) -> void:
	pill_style.bg_color = Color(0.10, 0.11, 0.13, 0.75)
	panels.draw_style_box(pill_style, rect)
	var fill := rect.size.x * clampf(amount, 0, 1)
	if fill > 0:
		pill_style.bg_color = colour
		panels.draw_style_box(pill_style, Rect2(rect.position, Vector2(maxf(fill, rect.size.y), rect.size.y)))
