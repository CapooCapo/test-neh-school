extends Control
# The end of the cement chapter, once the photo from the safe has been looked at and put away:
# the screen goes black, the photo and the chapter's name come up, Enter goes back to the menu.
signal left

const MENU := "res://scenes/main_menu.tscn"
const Progress := preload("res://scripts/game_progress.gd")
var time := -1.0
var backdrop: ColorRect
var photo: TextureRect
var photo_frame: ColorRect
var heading: Label
var title: Label
var line: Label
var help: Label

func setup() -> void:
	name = "ChapterEnd"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	photo_frame = ColorRect.new()
	photo_frame.color = Color(0.93, 0.91, 0.86)
	photo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(photo_frame)
	photo = TextureRect.new()
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_SCALE
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	photo.offset_left = 10
	photo.offset_top = 10
	photo.offset_right = -10
	photo.offset_bottom = -10
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_frame.add_child(photo)
	heading = _label(18, Color(0.75, 0.72, 0.66))
	title = _label(40, Color(1.0, 0.95, 0.86))
	line = _label(18, Color(0.82, 0.8, 0.75))
	help = _label(15, Color(0.7, 0.68, 0.64))
	hide()

func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.modulate.a = 0
	add_child(label)
	return label

func is_open() -> bool:
	return visible

func open(texture: Texture2D, what: String) -> void:
	var chapter: Dictionary = Progress.CHAPTERS[Progress.index_of("cement")]
	heading.text = "H Ế T   C H Ư Ơ N G"
	title.text = chapter.title
	line.text = what
	help.text = "Enter: về màn hình chính"
	photo.texture = texture
	photo_frame.visible = texture != null
	time = 0.0
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layout()

func ready_to_leave() -> bool:
	return time >= 3.0

func _layout() -> void:
	var view := get_viewport_rect().size
	var photo_h := minf(300.0, view.y * 0.34)
	photo_frame.size = Vector2(photo_h * 1.5, photo_h) + Vector2(20, 20)
	photo_frame.pivot_offset = photo_frame.size * 0.5
	photo_frame.rotation = -0.035
	photo_frame.position = Vector2((view.x - photo_frame.size.x) * 0.5, view.y * 0.5 - photo_frame.size.y - 30)
	var y := view.y * 0.5 + 10
	for part in [[heading, 30.0], [title, 64.0], [line, 40.0]]:
		part[0].position = Vector2(0, y)
		part[0].size = Vector2(view.x, part[1])
		y += part[1] + 6
	help.position = Vector2(0, view.y - 70)
	help.size = Vector2(view.x, 30)

func _process(delta: float) -> void:
	if not visible: return
	time += delta
	backdrop.color.a = clampf(time / 1.5, 0, 1)
	photo_frame.modulate.a = clampf((time - 1.2) / 1.0, 0, 1)
	heading.modulate.a = clampf((time - 1.8) / 0.8, 0, 1)
	title.modulate.a = clampf((time - 2.1) / 0.8, 0, 1)
	line.modulate.a = clampf((time - 2.4) / 0.8, 0, 1)
	help.modulate.a = clampf((time - 3.0) / 0.8, 0, 1) * (0.75 + 0.25 * sin(time * 3.0))
	_layout()

func leave() -> void:
	if has_meta("left"): return
	set_meta("left", true)
	left.emit()
	var tree := get_tree()
	for meta in Progress.METAS:
		if tree.has_meta(meta):
			tree.remove_meta(meta)
	tree.paused = false
	tree.change_scene_to_file.call_deferred(MENU)

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if ready_to_leave() and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		leave()
	get_viewport().set_input_as_handled()
