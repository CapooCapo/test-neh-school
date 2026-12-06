extends Control
# A thing held up to the eye over the paused game:
# - "photo": the print from the safe; Space or a click turns it over to the date on the back.
# - "paper": the folded note with the safe's code.
signal closed

const HAND := preload("res://assets/fonts/SedgwickAveDisplay-Regular.ttf")
var mode := ""
var showing_back := false
var flip := 1.0
var flip_goal := 1.0
var backdrop: ColorRect
var card: Control
var front: TextureRect
var back: ColorRect
var back_text: Label
var paper: ColorRect
var paper_text: Label
var title: Label
var help: Label

func setup() -> void:
	name = "PhotoCard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = ColorRect.new()
	backdrop.color = Color(0.02, 0.025, 0.03, 0.93)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	card = Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	# White border round the print, as photo labs did.
	var border := ColorRect.new()
	border.name = "Border"
	border.color = Color(0.93, 0.91, 0.86)
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(border)
	front = TextureRect.new()
	front.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	front.stretch_mode = TextureRect.STRETCH_SCALE
	front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	front.offset_left = 18
	front.offset_top = 18
	front.offset_right = -18
	front.offset_bottom = -18
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(front)
	back = ColorRect.new()
	back.color = Color(0.9, 0.88, 0.82)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(back)
	back_text = _hand_label(64, Color(0.12, 0.14, 0.32))
	back.add_child(back_text)
	paper = ColorRect.new()
	paper.color = Color(0.94, 0.92, 0.84)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	# The folds the note was kept in.
	for vertical in [true, false]:
		var fold := ColorRect.new()
		fold.color = Color(0.75, 0.72, 0.64, 0.6)
		fold.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fold.set_anchors_preset(Control.PRESET_CENTER)
		if vertical:
			fold.anchor_top = 0
			fold.anchor_bottom = 1
			fold.offset_left = -1
			fold.offset_right = 1
		else:
			fold.anchor_left = 0
			fold.anchor_right = 1
			fold.offset_top = -1
			fold.offset_bottom = 1
		paper.add_child(fold)
	paper_text = _hand_label(96, Color(0.1, 0.1, 0.12))
	paper.add_child(paper_text)
	title = _label(24, Color(1.0, 0.92, 0.78))
	help = _label(15, Color(0.85, 0.83, 0.78))
	add_child(title)
	add_child(help)
	hide()

func _hand_label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", HAND)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.rotation = -0.06
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func is_open() -> bool:
	return visible

func open_photo(texture: Texture2D, date: String) -> void:
	mode = "photo"
	front.texture = texture
	back_text.text = date
	showing_back = false
	flip = 1.0
	flip_goal = 1.0
	title.text = "Tấm ảnh trong két sắt"
	help.text = "Space / chuột trái: lật ảnh      Esc / E: cất ảnh"
	_open()

func open_paper(code: String) -> void:
	mode = "paper"
	paper_text.text = code
	title.text = "Mẩu giấy gấp tư"
	help.text = "Esc / E: cất đi"
	_open()

func _open() -> void:
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layout()

func close() -> void:
	if not visible: return
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func turn_over() -> void:
	if mode != "photo": return
	showing_back = not showing_back
	flip_goal = -1.0 if showing_back else 1.0

func _layout() -> void:
	var view := get_viewport_rect().size
	card.visible = mode == "photo"
	paper.visible = mode == "paper"
	if mode == "photo":
		var h := minf(view.y - 220.0, (view.x * 0.7) * 2.0 / 3.0)
		var w := h * 1.5
		card.size = Vector2(w, h)
		card.pivot_offset = card.size * 0.5
		card.position = (view - card.size) * 0.5 + Vector2(0, 10)
		var shown_back := flip < 0.0
		front.visible = not shown_back
		back.visible = shown_back
		card.scale = Vector2(maxf(absf(flip), 0.02), 1.0)
		card.get_node("Border").visible = true
	else:
		paper.size = Vector2(420, 300)
		paper.position = (view - paper.size) * 0.5
		paper.rotation = 0.03
	title.position = Vector2(0, 40)
	title.size = Vector2(view.x, 40)
	help.position = Vector2(60, view.y - 90)
	help.size = Vector2(view.x - 120, 40)

func _process(delta: float) -> void:
	if not visible: return
	flip = move_toward(flip, flip_goal, delta * 5.0)
	_layout()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		turn_over()
		accept_event()

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE, KEY_E: close()
		KEY_SPACE: turn_over()
	get_viewport().set_input_as_handled()
