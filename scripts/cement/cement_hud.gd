extends Control
# The cement chapter's guidance: the current goal and a hint in the top-left corner, where the
# guard is (inside or out in the grounds), a marker over the next place to go, a tip line at the
# bottom, and the dark card shown when the guard has caught you.
const MARKER_NEAR := 3.0
const EDGE := 48.0
var world: Node3D
var target := Vector3.INF
var goal: Label
var hint: Label
var guard_line: Label
var camera_line: Label
var tip: Label
var tip_time := 0.0
var fail: ColorRect
var fail_text: Label
var fail_amount := 0.0
var breath_box: VBoxContainer
var breath_text: Label
var breath_bar: ProgressBar

func setup(school: Node3D) -> void:
	world = school
	name = "CementHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.position = Vector2(26, 46)
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var heading := _label(12, Color(0.85, 0.78, 0.57, 0.85))
	heading.text = "MỤC TIÊU"
	box.add_child(heading)
	goal = _label(19, Color(1.0, 0.96, 0.88))
	box.add_child(goal)
	hint = _label(14, Color(0.86, 0.84, 0.78, 0.85))
	box.add_child(hint)
	guard_line = _label(14, Color(1, 1, 1))
	box.add_child(guard_line)
	camera_line = _label(14, Color(1, 1, 1))
	camera_line.hide()
	box.add_child(camera_line)
	tip = _label(17, Color(1.0, 0.93, 0.78))
	tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.offset_left = -460
	tip.offset_right = 460
	tip.offset_top = -150
	tip.offset_bottom = -116
	add_child(tip)
	# The camera hack's progress.
	breath_box = VBoxContainer.new()
	breath_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	breath_box.offset_left = -220
	breath_box.offset_right = 220
	breath_box.offset_top = -230
	breath_box.offset_bottom = -176
	breath_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(breath_box)
	breath_text = _label(17, Color(0.95, 0.9, 0.78))
	breath_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	breath_box.add_child(breath_text)
	breath_bar = ProgressBar.new()
	breath_bar.custom_minimum_size = Vector2(440, 9)
	breath_bar.max_value = 1.0
	breath_bar.show_percentage = false
	breath_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.55, 0.78, 0.95)
	breath_bar.add_theme_stylebox_override("background", back)
	breath_bar.add_theme_stylebox_override("fill", fill)
	breath_box.add_child(breath_bar)
	breath_box.hide()
	fail = ColorRect.new()
	fail.color = Color(0, 0, 0, 0)
	fail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fail)
	fail_text = _label(28, Color(1.0, 0.86, 0.66))
	fail_text.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fail_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fail_text.offset_left = -500
	fail_text.offset_right = 500
	fail_text.offset_top = -40
	fail_text.offset_bottom = 40
	fail_text.modulate.a = 0
	add_child(fail_text)

func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func show_goal(text: String, help: String, at: Vector3) -> void:
	goal.text = text
	hint.text = help
	hint.visible = help != ""
	target = at

func show_guard(outside: bool, extra := "") -> void:
	guard_line.text = ("○ Bác bảo vệ đang tuần ngoài sân" if outside else "● Bác bảo vệ đang tuần trong trường") + extra
	guard_line.add_theme_color_override("font_color", Color(0.62, 0.9, 0.62) if outside else Color(1.0, 0.62, 0.5))

# The cameras' state under the guard's line; empty hides it (before the first camera is seen).
func show_cameras(text: String, color: Color) -> void:
	camera_line.visible = text != ""
	camera_line.text = text
	camera_line.add_theme_color_override("font_color", color)

func show_tip(text: String, seconds := 4.5) -> void:
	tip.text = text
	tip_time = seconds

# The camera hack's progress (0-1) and what to do; below 0 hides it. A held breath has the small
# bar in compact_hud.gd.
func show_breath(amount: float, text: String) -> void:
	breath_box.visible = amount >= 0.0
	breath_bar.value = maxf(amount, 0.0)
	breath_text.text = text

func show_fail(text: String) -> void:
	fail_text.text = text
	fail_amount = 0.001

func clear_fail() -> void:
	fail_amount = 0.0
	fail.color.a = 0
	fail_text.modulate.a = 0

func _process(delta: float) -> void:
	tip_time = maxf(0.0, tip_time - delta)
	tip.modulate.a = clampf(tip_time / 0.6, 0.0, 1.0)
	if fail_amount > 0.0:
		fail_amount = minf(1.0, fail_amount + delta * 1.4)
		fail.color.a = fail_amount * 0.85
		fail_text.modulate.a = clampf(fail_amount * 2.0, 0, 1)
	queue_redraw()

# A diamond over the next place to go with its distance, held at the screen's edge when it is
# off screen or behind.
func _draw() -> void:
	if target == Vector3.INF or fail_amount > 0.0 or world.player.is_hidden():
		return
	var camera: Camera3D = world.player.camera
	var distance := camera.global_position.distance_to(target)
	if distance < MARKER_NEAR:
		return
	var view := get_viewport_rect().size
	var center := view * 0.5
	var point := camera.unproject_position(target)
	var behind := camera.is_position_behind(target)
	if behind:
		point = center - (point - center) * 1000.0
	var inner := Rect2(Vector2(EDGE, EDGE), view - Vector2(EDGE, EDGE) * 2.0)
	if behind or not inner.has_point(point):
		var dir := (point - center).normalized()
		var scale_x := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
		var scale_y := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
		point = center + dir * minf(scale_x, scale_y)
	var alpha := clampf((distance - MARKER_NEAR) / 4.0, 0.25, 0.9)
	var gold := Color(1.0, 0.85, 0.5, alpha)
	var r := 9.0
	var diamond := PackedVector2Array([point + Vector2(0, -r), point + Vector2(r, 0), point + Vector2(0, r), point + Vector2(-r, 0)])
	draw_colored_polygon(diamond, Color(0, 0, 0, alpha * 0.45))
	draw_polyline(diamond + PackedVector2Array([diamond[0]]), gold, 2.0, true)
	var font := get_theme_default_font()
	var text := "%d m" % roundi(distance)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string_outline(font, point + Vector2(-width * 0.5, r + 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0, 0, 0, alpha))
	draw_string(font, point + Vector2(-width * 0.5, r + 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, gold)
