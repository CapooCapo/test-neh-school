extends Control
# A card for the school day and its evening: a title, some text and numbered choices (keys 1-9 or
# a click; Enter takes the first). Clues, the canteen's menu, comics, the group's talk, the choice
# of tonight or later. chosen(index) once a choice is made; the card closes itself first.
# Used in the town too (Ngày 2's morning and evening, town_choices.gd).
signal chosen(index: int)
var panel: PanelContainer
var heading: Label
var body: Label
var footer: Label
var row: VBoxContainer
var buttons: Array[Button] = []
var keep_mouse := false

const UI := preload("res://scripts/day/school_ui.gd")

func setup() -> void:
	name = "DayCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A page torn from a ruled notebook: blue lines, the red margin, punched holes.
	panel = UI.Notebook.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(660, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", UI.paper_box(Vector4(26, 20, 26, 18)))
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	heading = UI.label(24, UI.INK, 700)
	stack.add_child(heading)
	var underline := ColorRect.new()
	underline.color = UI.BLUE
	underline.custom_minimum_size = Vector2(0, 2)
	stack.add_child(underline)
	body = UI.label(17, UI.INK, 500)
	body.custom_minimum_size = Vector2(560, 0)
	body.add_theme_constant_override("line_spacing", 6)
	stack.add_child(body)
	row = VBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	stack.add_child(row)
	footer = UI.label(12, UI.INK_SOFT, 500)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stack.add_child(footer)
	hide()

func open(title: String, text: String, options: Array, note := "") -> void:
	heading.text = title
	body.text = text
	body.visible = text != ""
	for button in buttons:
		button.queue_free()
	buttons.clear()
	for i in range(options.size()):
		var button := Button.new()
		# An option is its words, or {text, disabled} for one that is shown but cannot be taken yet.
		var option: Variant = options[i]
		button.text = str(option.text) if option is Dictionary else str(option)
		button.disabled = option is Dictionary and bool(option.get("disabled", false))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 42
		UI.style_button(button, "paper", 16)
		for state in ["normal", "hover", "pressed", "disabled"]:
			(button.get_theme_stylebox(state) as StyleBoxFlat).content_margin_left = 52
		var number := UI.badge(str(i + 1), UI.BLUE, UI.NAVY, 14)
		number.position = Vector2(12, 7)
		button.add_child(number)
		button.pressed.connect(pick.bind(i))
		row.add_child(button)
		buttons.append(button)
	footer.text = note if note != "" else ("Phím 1–%d hoặc bấm chuột · Enter chọn mục 1" % options.size() if options.size() > 1 else "Enter · tiếp")
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func is_open() -> bool:
	return visible

func pick(index: int) -> void:
	if not visible or index < 0 or index >= buttons.size() or buttons[index].disabled:
		return
	hide()
	if not keep_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	chosen.emit(index)

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key >= KEY_1 and key <= KEY_9:
		pick(key - KEY_1)
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		pick(0)
	else:
		return
	get_viewport().set_input_as_handled()
