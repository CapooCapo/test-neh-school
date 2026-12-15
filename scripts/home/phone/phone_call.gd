extends Control
# Điện thoại: the dock's green handset. A keypad with the numbers jotted down so far ("Gần đây"),
# and the call screen itself: it rings, connects, then the other side speaks line by line and the
# player picks what to answer. The app only runs the screen; whoever listens to `dialed` writes the
# conversation (say / offer / end_call), so the story stays out of the UI.
const Kit := preload("res://scripts/home/phone/phone_kit.gd")
const BACKDROP := Color(0.08, 0.10, 0.14)
const GREEN := Color(0.20, 0.78, 0.35)
const RED := Color(0.92, 0.26, 0.22)
const KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
const MAX_DIGITS := 11
const RING_SECONDS := 1.6
# Asks the phone for light status-bar icons on this dark screen.
var status_light := true
signal dialed(number: String)
signal chosen(index: int)
signal hung_up
var digits := ""
var recents: Array = []       # {"name", "number"}
var in_call := false
var connected := false
var call_clock := 0.0
var keypad_page: Control
var call_page: Control
var number_label: Label
var recents_box: VBoxContainer
var message_label: Label
var name_label: Label
var status_label: Label
var line_label: Label
var reply_box: VBoxContainer
var _ring_left := 0.0
var _ending := false
var _after: Callable

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", Kit.box(BACKDROP))
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_build_keypad()
	_build_call()
	show_keypad()

# ---- keypad ---------------------------------------------------------------------------------

func _build_keypad() -> void:
	keypad_page = Control.new()
	keypad_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(keypad_page)
	var title := Kit.text("Điện thoại", 26, Color.WHITE, keypad_page, true)
	title.position = Vector2(22, 56)
	recents_box = VBoxContainer.new()
	recents_box.position = Vector2(22, 100)
	recents_box.size = Vector2(356, 150)
	recents_box.add_theme_constant_override("separation", 6)
	keypad_page.add_child(recents_box)
	message_label = Kit.wrapped("", 13, Color(1.0, 0.72, 0.40), keypad_page, 356)
	message_label.position = Vector2(22, 258)
	number_label = Kit.text("", 34, Color.WHITE, keypad_page)
	number_label.position = Vector2(0, 300)
	number_label.size = Vector2(400, 50)
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var grid := GridContainer.new()
	grid.columns = 3
	grid.position = Vector2(54, 366)
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 14)
	keypad_page.add_child(grid)
	for key in KEYS:
		var button := _round(key, 64, Color(1, 1, 1, 0.12), Color.WHITE)
		button.pressed.connect(press.bind(key))
		grid.add_child(button)
	var row := HBoxContainer.new()
	row.position = Vector2(54, 366 + 4 * 78 + 6)
	row.add_theme_constant_override("separation", 22)
	keypad_page.add_child(row)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(64, 64)
	row.add_child(gap)
	var call := _round("📞", 64, GREEN, Color.WHITE)
	call.pressed.connect(dial)
	row.add_child(call)
	var erase := _round("⌫", 64, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.8))
	erase.pressed.connect(erase_digit)
	row.add_child(erase)

func _round(label: String, diameter: int, fill: Color, ink: Color) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2.ONE * diameter
	button.add_theme_font_size_override("font_size", 24)
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, Kit.box(fill.lightened(0.12) if state == "pressed" else fill, diameter / 2))
	for colour in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(colour, ink)
	return button

func press(key: String) -> void:
	if in_call or digits.length() >= MAX_DIGITS:
		return
	digits += key
	message_label.text = ""
	_refresh_number()

func erase_digit() -> void:
	if in_call or digits.is_empty():
		return
	digits = digits.substr(0, digits.length() - 1)
	_refresh_number()

# 0900 000 027: four digits, then groups of three.
static func pretty(raw: String) -> String:
	var out := raw.substr(0, 4)
	var rest := raw.substr(4)
	while rest.length() > 0:
		out += " " + rest.substr(0, 3)
		rest = rest.substr(3)
	return out

func _refresh_number() -> void:
	number_label.text = pretty(digits)

func add_recent(contact: String, number: String) -> void:
	for entry in recents:
		if entry.number == number:
			return
	recents.push_front({"name": contact, "number": number})
	_refresh_recents()

func _refresh_recents() -> void:
	for child in recents_box.get_children():
		child.queue_free()
	if recents.is_empty():
		return
	Kit.text("Gần đây", 13, Color(1, 1, 1, 0.55), recents_box)
	for entry in recents:
		var row := Button.new()
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text = "📞  %s   %s" % [entry.name, pretty(entry.number)]
		row.add_theme_font_size_override("font_size", 15)
		for state in ["normal", "hover", "pressed"]:
			row.add_theme_stylebox_override(state, Kit.box(Color(1, 1, 1, 0.10 if state == "normal" else 0.2), 12))
		for colour in ["font_color", "font_hover_color", "font_pressed_color"]:
			row.add_theme_color_override(colour, Color.WHITE)
		row.custom_minimum_size.y = 40
		row.pressed.connect(func():
			digits = entry.number
			_refresh_number()
			dial())
		recents_box.add_child(row)

func show_keypad(note := "") -> void:
	in_call = false
	connected = false
	_ending = false
	call_page.hide()
	keypad_page.show()
	message_label.text = note
	_refresh_recents()
	_refresh_number()

func dial() -> void:
	if in_call or digits.is_empty():
		return
	dialed.emit(digits)

# ---- the call -------------------------------------------------------------------------------

func _build_call() -> void:
	call_page = Control.new()
	call_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(call_page)
	name_label = Kit.text("", 28, Color.WHITE, call_page, true)
	name_label.position = Vector2(0, 150)
	name_label.size = Vector2(400, 40)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label = Kit.text("", 16, Color(1, 1, 1, 0.65), call_page)
	status_label.position = Vector2(0, 192)
	status_label.size = Vector2(400, 24)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line_label = Kit.wrapped("", 17, Color.WHITE, call_page, 340)
	line_label.position = Vector2(30, 270)
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reply_box = VBoxContainer.new()
	reply_box.position = Vector2(22, 470)
	reply_box.size = Vector2(356, 200)
	reply_box.add_theme_constant_override("separation", 8)
	call_page.add_child(reply_box)
	var hang := _round("✕", 68, RED, Color.WHITE)
	hang.position = Vector2(166, 690)
	hang.pressed.connect(hang_up)
	call_page.add_child(hang)
	call_page.hide()

# Rings, then `then` runs when the other side picks up.
func ring(contact: String, then: Callable) -> void:
	in_call = true
	connected = false
	_ending = false
	call_clock = 0.0
	keypad_page.hide()
	call_page.show()
	name_label.text = contact
	status_label.text = "Đang gọi…"
	line_label.text = ""
	_clear_replies()
	_ring_left = RING_SECONDS
	_after = then

func _process(delta: float) -> void:
	if not in_call or _ending or not is_visible_in_tree():
		return
	if not connected:
		_ring_left -= delta
		status_label.text = "Đang gọi" + ".".repeat(1 + int(Time.get_ticks_msec() / 400.0) % 3)
		if _ring_left <= 0.0:
			connected = true
			_after.call()
		return
	call_clock += delta
	status_label.text = "%02d:%02d" % [int(call_clock) / 60, int(call_clock) % 60]

func say(text: String) -> void:
	line_label.text = text
	_clear_replies()

func offer(options: Array) -> void:
	_clear_replies()
	for i in range(options.size()):
		var button := Button.new()
		button.text = options[i]
		button.focus_mode = Control.FOCUS_NONE
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 15)
		for state in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, _chip(state))
		for colour in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(colour, Color.WHITE)
		button.pressed.connect(func(): chosen.emit(i))
		reply_box.add_child(button)

func _chip(state: String) -> StyleBoxFlat:
	var style := Kit.box(Color(1, 1, 1, 0.10 if state == "normal" else 0.22), 12, 1, Color(1, 1, 1, 0.25))
	style.set_content_margin_all(10)
	return style

func _clear_replies() -> void:
	for child in reply_box.get_children():
		child.queue_free()

# The other side puts the phone down: a last word on screen, then back to the keypad.
func end_call(note: String) -> void:
	_clear_replies()
	connected = false
	_ending = true
	status_label.text = "Cuộc gọi kết thúc"
	await get_tree().create_timer(1.2).timeout
	if not _ending:
		return
	digits = ""
	show_keypad(note)

func hang_up() -> void:
	if not in_call:
		return
	digits = ""
	show_keypad()
	hung_up.emit()
