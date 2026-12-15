extends Control
# A button on Peter's desktop. Godot's own Button checks the real mouse position, which inside the
# bent monitor picture is not where the pointer appears, so these buttons only trust the events
# they are given. The computer tells them where the pointer is for the hover look.
signal pressed
const Xp := preload("res://scripts/computer/xp_skin.gd")
# Where the pointer is on the desktop, kept up to date by the computer.
static var pointer := Vector2(-9999, -9999)
# close, minimise, maximise, task, start, menu, power
var kind := ""
var label := ""
# The app picture shown on task and menu buttons.
var icon := ""
var active := false
# For maximise: shows the restore picture instead.
var alt := false
var hovered := false
var held := false

func _init(button_kind: String, text := "", picture := "") -> void:
	kind = button_kind
	label = text
	icon = picture
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	match kind:
		"close", "minimise", "maximise":
			custom_minimum_size = Vector2(21, 21)
		"task":
			custom_minimum_size = Vector2(168, 28)
		"start":
			custom_minimum_size = Vector2(118, 38)
		"menu":
			custom_minimum_size = Vector2(0, 42)
		"power":
			custom_minimum_size = Vector2(110, 32)

func set_active(on: bool) -> void:
	active = on
	queue_redraw()

func set_alt(on: bool) -> void:
	alt = on
	queue_redraw()

func _process(_delta: float) -> void:
	var over := is_visible_in_tree() and get_global_rect().has_point(pointer)
	if over != hovered:
		hovered = over
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if event.pressed:
		held = true
		queue_redraw()
	elif held:
		held = false
		queue_redraw()
		if Rect2(Vector2.ZERO, size).has_point(event.position):
			pressed.emit()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var shade := -0.12 if held else (0.12 if hovered else 0.0)
	match kind:
		"close", "minimise", "maximise":
			Xp.fill(self, rect, Xp.lighter(Xp.CLOSE if kind == "close" else Xp.CORNER, shade), Vector4.ONE * 3.0)
			Xp.outline(self, rect, Color(1, 1, 1, 0.92), Vector4.ONE * 3.0)
			var c := size * 0.5
			var ink := Color.WHITE
			match kind:
				"close":
					draw_line(c + Vector2(-4.5, -4.5), c + Vector2(4.5, 4.5), ink, 2.4, true)
					draw_line(c + Vector2(4.5, -4.5), c + Vector2(-4.5, 4.5), ink, 2.4, true)
				"minimise":
					draw_rect(Rect2(c + Vector2(-5, 3), Vector2(7, 3)), ink)
				"maximise":
					if alt:
						draw_rect(Rect2(c + Vector2(-2, -6), Vector2(8, 7)), ink, false, 1.2)
						draw_rect(Rect2(c + Vector2(-2, -6), Vector2(8, 2)), ink)
						draw_rect(Rect2(c + Vector2(-6, -2), Vector2(8, 8)), Xp.CORNER[1][1].lightened(shade))
						draw_rect(Rect2(c + Vector2(-6, -2), Vector2(8, 8)), ink, false, 1.2)
						draw_rect(Rect2(c + Vector2(-6, -2), Vector2(8, 2)), ink)
					else:
						draw_rect(Rect2(c + Vector2(-5.5, -5.5), Vector2(11, 11)), ink, false, 1.4)
						draw_rect(Rect2(c + Vector2(-5.5, -5.5), Vector2(11, 3)), ink)
		"task":
			var stops := Xp.TASK_ON if active else Xp.lighter(Xp.TASK, shade)
			Xp.fill(self, rect, stops, Vector4.ONE * 3.0)
			Xp.outline(self, rect, Color(0, 0, 0.2, 0.35) if active else Color(1, 1, 1, 0.22), Vector4.ONE * 3.0)
			Xp.glyph(self, icon, Vector2(7, (size.y - 16) * 0.5), 16)
			Xp.shadowed(self, Vector2(29, size.y * 0.5 + 5), label, 13, Color.WHITE, size.x - 36, active)
		"start":
			Xp.fill(self, rect, Xp.lighter(Xp.START, shade), Vector4(0, 12, 12, 0))
			Xp.glyph(self, "start", Vector2(10, (size.y - 22) * 0.5), 22)
			Xp.shadowed(self, Vector2(38, size.y * 0.5 + 7), label, 19, Color.WHITE, -1, true, true)
		"menu":
			if hovered:
				draw_rect(rect, Xp.SELECT)
			Xp.glyph(self, icon, Vector2(8, (size.y - 30) * 0.5), 30)
			var ink := Color.WHITE if hovered else Color("1a1a1a")
			draw_string(Xp.font(true), Vector2(48, size.y * 0.5 + 5), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 52, 14, ink)
		"power":
			if hovered:
				draw_rect(rect, Color(1, 1, 1, 0.16))
			Xp.glyph(self, "power", Vector2(4, (size.y - 22) * 0.5), 22)
			Xp.shadowed(self, Vector2(32, size.y * 0.5 + 5), label, 14, Color.WHITE)
