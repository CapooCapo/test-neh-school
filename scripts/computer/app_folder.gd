extends Control
# The password folder window. Shows a password prompt until the right word is typed, then the files
# inside. Draws itself and reads keys itself because Godot Buttons do not work inside the OS viewport.
const Logic := preload("res://scripts/computer/folder_logic.gd")
const Xp := preload("res://scripts/computer/xp_skin.gd")
const DATA := "res://data/locked_folder.json"
const FONT_SIZE := 18
const LIST_W := 190.0
var logic: Logic
var typed := ""
var message := ""
var selected := 0
var field_rect := Rect2(60, 150, 340, 38)
var open_rect := Rect2(410, 150, 90, 38)
var rows: Array[Rect2] = []
var font: Font = ThemeDB.fallback_font

func _init(path := DATA) -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(queue_redraw)
	logic = Logic.new()
	logic.load_file(path)

func take_focus() -> void:
	grab_focus()

func submit() -> void:
	var result: Dictionary = logic.try_password(typed, Time.get_ticks_msec())
	match String(result["status"]):
		"open":
			message = ""
			typed = ""
		"wrong":
			message = "Sai mật khẩu. Còn %d lần thử." % int(result["tries_left"])
		"locked":
			message = "Đã khóa. Thử lại sau %d giây." % ceili(float(result["wait"]))
		"empty":
			message = "Hãy nhập mật khẩu."
	if String(result["status"]) != "open":
		typed = ""
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		if logic.unlocked:
			for i in range(rows.size()):
				if rows[i].has_point(event.position):
					selected = i
					queue_redraw()
		elif open_rect.has_point(event.position):
			submit()
		accept_event()
		return
	if not event is InputEventKey or not event.pressed or logic.unlocked:
		return
	var key: Key = event.keycode
	if key == KEY_ENTER or key == KEY_KP_ENTER:
		submit()
	elif key == KEY_BACKSPACE:
		typed = typed.substr(0, typed.length() - 1)
		queue_redraw()
	elif event.unicode >= 32 and event.unicode != 127 and typed.length() < 24:
		typed += String.chr(event.unicode)
		queue_redraw()
	else:
		return
	accept_event()

func _button(rect: Rect2, label: String) -> void:
	draw_rect(rect, Color("e6e2cf"))
	draw_rect(rect, Color("8f8a70"), false, 1.0)
	draw_string(font, Vector2(rect.position.x, rect.position.y + 25), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, FONT_SIZE, Color("1f2430"))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Xp.CLIENT)
	if logic.unlocked:
		_draw_open()
		return
	draw_string(font, Vector2(60, 60), "Thư mục được bảo vệ: %s" % logic.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("1f2430"))
	draw_string(font, Vector2(60, 96), "Nhập mật khẩu để mở.", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color("3a3d45"))
	if logic.hint != "":
		draw_string(font, Vector2(60, 122), logic.hint, HORIZONTAL_ALIGNMENT_LEFT, size.x - 120.0, 15, Color("6b7280"))
	draw_rect(field_rect, Color.WHITE)
	draw_rect(field_rect, Color("0a48d0") if has_focus() else Color("8f8a70"), false, 2.0)
	draw_string(font, field_rect.position + Vector2(10, 27), "*".repeat(typed.length()), HORIZONTAL_ALIGNMENT_LEFT, field_rect.size.x - 20.0, 22, Color("1f2430"))
	_button(open_rect, "Mở")
	draw_string(font, Vector2(60, 220), message, HORIZONTAL_ALIGNMENT_LEFT, size.x - 120.0, FONT_SIZE, Color("b3261e"))

func _draw_open() -> void:
	draw_rect(Rect2(0, 0, LIST_W, size.y), Color("dedbc8"))
	draw_line(Vector2(LIST_W, 0), Vector2(LIST_W, size.y), Color("8f8a70"), 1.0)
	rows.clear()
	for i in range(logic.files.size()):
		var rect := Rect2(8, 8 + i * 34, LIST_W - 16, 30)
		rows.append(rect)
		if i == selected:
			draw_rect(rect, Color("0a48d0"))
		draw_string(font, rect.position + Vector2(8, 21), str(logic.files[i].get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12.0, 16, Color.WHITE if i == selected else Color("1f2430"))
	if selected >= 0 and selected < logic.files.size():
		draw_multiline_string(font, Vector2(LIST_W + 18, 36), str(logic.files[selected].get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - LIST_W - 36.0, FONT_SIZE, -1, Color("1f2430"))
