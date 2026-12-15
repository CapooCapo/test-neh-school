extends Control
# The 3.5 inch drive (A:). With no disk it says so. With a disk it lists the file on it; a double
# click opens the file in its own window.
signal open_file
const Xp := preload("res://scripts/computer/xp_skin.gd")
var desk: Control
var entry_rect := Rect2(24, 96, 372, 64)
var font: Font = ThemeDB.fallback_font

func _init(owner_desk: Control) -> void:
	desk = owner_desk
	custom_minimum_size = Vector2(412, 266)
	mouse_filter = Control.MOUSE_FILTER_STOP
	desk.media_changed.connect(queue_redraw)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		if not desk.floppy.is_empty() and entry_rect.has_point(event.position):
			open_file.emit()
		accept_event()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Xp.CLIENT)
	Xp.glyph(self, "floppy", Vector2(24, 20), 56.0)
	draw_string(font, Vector2(92, 46), "Ổ đĩa mềm 3½ (A:)", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("1f2430"))
	if desk.floppy.is_empty():
		draw_string(font, Vector2(24, 120), "Không có đĩa trong ổ.", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("3a3d45"))
		draw_string(font, Vector2(24, 148), "Hãy cho đĩa mềm vào ổ ở thân máy.", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("6b7280"))
		return
	var file: Dictionary = desk.floppy.get("file", {})
	draw_rect(entry_rect, Color("f6f3e6"))
	draw_rect(entry_rect, Color("8f8a70"), false, 1.0)
	Xp.glyph(self, "file", entry_rect.position + Vector2(10, 10), 44.0)
	draw_string(font, entry_rect.position + Vector2(68, 28), String(file.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("1f2430"))
	draw_string(font, entry_rect.position + Vector2(68, 50), "Tệp bị hỏng · bấm đúp để mở", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("b03a3a"))
