extends Control
# The safe's keypad, close up over the paused game: four digits, by mouse or the number keys;
# Enter (✓) tries the code, Backspace takes a digit off, ✕ clears, Esc steps back.
signal submitted(code: String)
signal closed

const DIGITS := 4
var entered := ""
var flash_time := 0.0
var flash_color := Color.WHITE
var backdrop: ColorRect
var panel: PanelContainer
var display: Label
var status: Label
var help: Label

func setup() -> void:
	name = "SafeKeypad"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.7)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	panel = PanelContainer.new()
	var steel := StyleBoxFlat.new()
	steel.bg_color = Color(0.2, 0.23, 0.22)
	steel.border_color = Color(0.36, 0.4, 0.38)
	steel.set_border_width_all(4)
	steel.set_corner_radius_all(10)
	steel.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", steel)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var screen := PanelContainer.new()
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color(0.05, 0.09, 0.07)
	glass.set_corner_radius_all(4)
	glass.set_content_margin_all(10)
	screen.add_theme_stylebox_override("panel", glass)
	box.add_child(screen)
	display = Label.new()
	display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	display.add_theme_font_size_override("font_size", 44)
	display.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	screen.add_child(display)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 15)
	box.add_child(status)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "✕", "0", "✓"]:
		var button := Button.new()
		button.text = key
		button.custom_minimum_size = Vector2(76, 58)
		button.add_theme_font_size_override("font_size", 26)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(press.bind(key))
		grid.add_child(button)
	help = Label.new()
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_color", Color(0.85, 0.83, 0.78))
	help.text = "Phím số / chuột · Enter: thử mã · Esc: thôi"
	box.add_child(help)
	hide()

func is_open() -> bool:
	return visible

func open() -> void:
	entered = ""
	flash_time = 0.0
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()

func close() -> void:
	if not visible: return
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func press(key: String) -> void:
	if flash_time > 0.0 and flash_color == Color(0.55, 1.0, 0.65):
		return
	match key:
		"✕": entered = ""
		"⌫": entered = entered.left(-1)
		"✓":
			if entered.length() == DIGITS:
				submitted.emit(entered)
		_:
			if entered.length() < DIGITS:
				entered += key
	_refresh()

# The answer to a try: green and open, or red and cleared.
func answer(right: bool) -> void:
	flash_color = Color(0.55, 1.0, 0.65) if right else Color(1.0, 0.4, 0.35)
	flash_time = 0.9
	status.text = "ĐÃ MỞ KHÓA" if right else "SAI MÃ"
	status.add_theme_color_override("font_color", flash_color)
	if not right:
		entered = ""
	_refresh()

func _refresh() -> void:
	var shown := ""
	for i in range(DIGITS):
		shown += (entered[i] if i < entered.length() else "_") + (" " if i < DIGITS - 1 else "")
	display.text = shown
	if flash_time <= 0.0:
		status.text = "Nhập 4 chữ số"
		status.add_theme_color_override("font_color", Color(0.8, 0.82, 0.8))
	var view := get_viewport_rect().size
	panel.reset_size()
	panel.position = (view - panel.size) * 0.5

func _process(delta: float) -> void:
	if not visible: return
	if flash_time > 0.0:
		flash_time -= delta
		display.add_theme_color_override("font_color", flash_color)
		if flash_time <= 0.0:
			display.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
			_refresh()

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if key >= KEY_0 and key <= KEY_9:
		press(str(key - KEY_0))
	elif key >= KEY_KP_0 and key <= KEY_KP_9:
		press(str(key - KEY_KP_0))
	elif key == KEY_BACKSPACE:
		press("⌫")
	elif key == KEY_ENTER or key == KEY_KP_ENTER:
		press("✓")
	elif key == KEY_ESCAPE:
		close()
	get_viewport().set_input_as_handled()
