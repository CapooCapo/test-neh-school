extends Control
# The principal's computer, close up over the paused game: a dated office desktop inside the
# monitor's bezel. Icons (Máy tính, Tài liệu, Thùng rác, the Yà Hú browser), windows that open,
# raise on a click, drag by the title bar and close with ×, a taskbar with a start menu, the open
# windows and the chapter's clock. All of its words come from data/principal_pc.json, so the text
# can be written later without touching this file. Esc or "Tắt màn hình" leaves it.
signal closed

const Photos := preload("res://scripts/cement/victim_photos.gd")
const PhotosApp := preload("res://scripts/computer/app_photos.gd")
const FloppyApp := preload("res://scripts/computer/app_floppy.gd")
const CorruptApp := preload("res://scripts/computer/app_corrupt.gd")
const DATA_PATH := "res://data/principal_pc.json"
const UI_FONT := preload("res://assets/fonts/Quicksand-Variable.ttf")
const PAGE_FONT := preload("res://assets/fonts/Grenze-Variable.ttf")
const TASKBAR := 40.0
const TEXT := Color(0.09, 0.11, 0.15)
const DIM := Color(0.36, 0.4, 0.46)
const SELECT := Color(0.55, 0.75, 0.95, 0.35)
const APPS := ["computer", "documents", "trash", "browser", "photos", "floppy"]

var data := {}
var world: Node3D
# What the taskbar clock shows: a String, or a Callable returning one (the chapter's time).
var clock: Variant = ""
var photos: Array[Texture2D] = []
var photo_slots: Array = []
var photos_ready := false
var ui_font: FontVariation
var bold_font: FontVariation
var bezel: Panel
var screen: Control
var icon_layer: Control
var win_layer: Control
var taskbar: Panel
var task_list: HBoxContainer
var start_button: Button
var start_menu: PanelContainer
var clock_label: Label
var power: Button
var help: Label
var icons := {}
var selected_icon := ""
var windows := {}
var focused := ""
var explore := {}
var dragging: Control
var drag_offset := Vector2.ZERO
var viewer_index := 0
var viewer_image: TextureRect
var viewer_caption: Label
var note_text: Label
var opened_once := false
# What the phone and the floppy drive hold (torn_note.gd), as the apps of scripts/computer expect it.
var media := Media.new()
# The broken file was opened with a photo to lay it on.
signal file_read
var clock_tick := 0.0

func setup(school: Node3D) -> void:
	world = school
	name = "PrincipalPc"
	data = load_data()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	ui_font = _font(UI_FONT, 560)
	bold_font = _font(UI_FONT, 700)
	theme = _theme()
	var placeholder := ImageTexture.create_from_image(Photos.placeholder())
	for i in range(data.photos.size()):
		photos.append(placeholder)
	add_child(media)
	_build()
	hide()
	_layout()
	get_viewport().size_changed.connect(_layout)
	_load_photos()

static func load_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	var out: Dictionary = parsed if parsed is Dictionary else {}
	for key in ["drives", "documents", "trash", "photos"]:
		if not out.get(key) is Array: out[key] = []
	for key in ["icons", "browser"]:
		if not out.get(key) is Dictionary: out[key] = {}
	if not out.browser.get("page") is Dictionary: out.browser["page"] = {}
	return out

func is_open() -> bool:
	return visible

func open() -> void:
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layout()
	# The machine was left as it was: the browser on its page.
	if not opened_once:
		opened_once = true
		open_app("browser")
	_tick_clock()

func close() -> void:
	if not visible: return
	dragging = null
	start_menu.hide()
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

# The phone's photos and the disk in the drive. Windows showing anything older are shut.
func set_media(photos_now: Array, disk: Dictionary) -> void:
	if photos_now != media.photos: close_window("photos")
	if disk != media.floppy: close_window("corrupt")
	media.photos = photos_now.duplicate()
	media.floppy = disk
	media.media_changed.emit()

func _load_photos() -> void:
	var looks: Array = []
	for photo in data.photos:
		looks.append(photo.get("look", Photos.DEFAULT_LOOKS[looks.size() % Photos.DEFAULT_LOOKS.size()]))
	# Not on the chapter's first frames, which are busy enough.
	for i in range(30):
		await get_tree().process_frame
	var images: Array = await Photos.render(world if world != null else self, looks)
	for i in range(mini(images.size(), photos.size())):
		photos[i] = ImageTexture.create_from_image(images[i])
	photos_ready = true
	for slot in photo_slots:
		if is_instance_valid(slot[0]):
			slot[0].texture = photos[slot[1]]

func _photo_rect(index: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if index >= 0 and index < photos.size():
		rect.texture = photos[index]
		photo_slots.append([rect, index])
	return rect

func _clock_text() -> String:
	if clock is Callable and clock.is_valid(): return String(clock.call())
	if clock is String and clock != "": return clock
	return String(data.get("clock", "23:47"))

func _tick_clock() -> void:
	var date := String(data.get("date", ""))
	clock_label.text = _clock_text() + ("\n" + date if date != "" else "")

# --- Building ---

func _font(base: Font, weight: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = base
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return font

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = ui_font
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("normal", "Button", _style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 4))
	t.set_stylebox("hover", "Button", _style(Color(0.86, 0.92, 0.98), Color(0.6, 0.75, 0.9), 1, 3, 4))
	t.set_stylebox("pressed", "Button", _style(Color(0.76, 0.86, 0.96), Color(0.45, 0.62, 0.82), 1, 3, 4))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(state, "Button", TEXT)
	return t

static func _style(bg: Color, border := Color(0, 0, 0, 0), width := 0, radius := 0, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style

# A flat panel with a hairline on one side only.
static func _edge(bg: Color, border: Color, margin: int, side: String) -> StyleBoxFlat:
	var style := _style(bg, border, 0, 0, margin)
	style.set("border_width_" + side, 1)
	return style

func _label(text: String, size := 15, color := TEXT, bold := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if bold: label.add_theme_font_override("font", bold_font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _panel(style: StyleBox) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	return panel

func _glyph_button(kind: String, side: float, action: Callable, tip := "") -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(side + 10, side + 8)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tip
	var glyph := Glyph.new(kind, side)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	glyph.offset_left = -side * 0.5
	glyph.offset_top = -side * 0.5
	glyph.offset_right = side * 0.5
	glyph.offset_bottom = side * 0.5
	button.add_child(glyph)
	button.pressed.connect(action)
	return button

func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.01, 0.01, 0.012, 0.96)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	bezel = Panel.new()
	var plastic := _style(Color(0.1, 0.1, 0.11), Color(0.2, 0.2, 0.22), 2, 14)
	bezel.add_theme_stylebox_override("panel", plastic)
	bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bezel)
	help = _label("Esc: rời máy tính · nhấp đúp để mở", 13, Color(0.55, 0.56, 0.58))
	bezel.add_child(help)
	power = Button.new()
	power.text = "  Tắt màn hình"
	power.focus_mode = Control.FOCUS_NONE
	power.add_theme_font_size_override("font_size", 13)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		power.add_theme_color_override(state, Color(0.7, 0.72, 0.74))
	power.add_theme_stylebox_override("normal", _style(Color(0.14, 0.14, 0.15), Color(0.24, 0.24, 0.26), 1, 10, 6))
	power.add_theme_stylebox_override("hover", _style(Color(0.2, 0.2, 0.22), Color(0.35, 0.6, 0.95), 1, 10, 6))
	power.add_theme_stylebox_override("pressed", _style(Color(0.1, 0.1, 0.11), Color(0.35, 0.6, 0.95), 1, 10, 6))
	power.pressed.connect(close)
	var led := Glyph.new("power", 14)
	led.position = Vector2(8, 6)
	power.add_child(led)
	bezel.add_child(power)
	screen = Control.new()
	screen.clip_contents = true
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	_build_wallpaper()
	icon_layer = Control.new()
	icon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(icon_layer)
	for i in range(APPS.size()):
		var id: String = APPS[i]
		var kind := id
		if id == "trash" and not (data.photos.is_empty() and data.trash.is_empty()): kind = "trash_full"
		if id == "documents": kind = "folder"
		if id == "photos": kind = "image"
		var icon := _tile(String(data.icons.get(id, id)), kind, -1, Vector2(92, 90), Color.WHITE)
		icon.position = Vector2(14, 12 + i * 100)
		icon.gui_input.connect(_on_icon_input.bind(id))
		icon_layer.add_child(icon)
		icons[id] = icon
	win_layer = Control.new()
	win_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(win_layer)
	_build_taskbar()

func _build_wallpaper() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0.05, 0.2, 0.36), Color(0.11, 0.42, 0.58), Color(0.04, 0.16, 0.28)])
	var fill := GradientTexture2D.new()
	fill.gradient = gradient
	fill.fill_from = Vector2(0, 0)
	fill.fill_to = Vector2(1, 1)
	var wall := TextureRect.new()
	wall.texture = fill
	wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wall.stretch_mode = TextureRect.STRETCH_SCALE
	wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(wall)
	# Two soft glows and a sweep of light, so it reads as a stock wallpaper, not a flat colour.
	for glow in [[Vector2(0.62, 0.42), Vector2(0.9, 0.95), 0.22], [Vector2(0.2, 0.85), Vector2(0.5, 0.5), 0.12]]:
		var soft := Gradient.new()
		soft.colors = PackedColorArray([Color(0.75, 0.92, 1.0, glow[2]), Color(0.75, 0.92, 1.0, 0.0)])
		var radial := GradientTexture2D.new()
		radial.gradient = soft
		radial.fill = GradientTexture2D.FILL_RADIAL
		radial.fill_from = Vector2(0.5, 0.5)
		radial.fill_to = Vector2(1.0, 0.5)
		var light := TextureRect.new()
		light.texture = radial
		light.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		light.stretch_mode = TextureRect.STRETCH_SCALE
		light.mouse_filter = Control.MOUSE_FILTER_IGNORE
		light.anchor_left = glow[0].x - glow[1].x * 0.5
		light.anchor_right = glow[0].x + glow[1].x * 0.5
		light.anchor_top = glow[0].y - glow[1].y * 0.5
		light.anchor_bottom = glow[0].y + glow[1].y * 0.5
		screen.add_child(light)
	var sweep := Sweep.new()
	sweep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(sweep)

func _build_taskbar() -> void:
	taskbar = Panel.new()
	var bar := _style(Color(0.06, 0.1, 0.15, 0.94))
	bar.border_color = Color(0.45, 0.6, 0.75, 0.6)
	bar.border_width_top = 1
	taskbar.add_theme_stylebox_override("panel", bar)
	taskbar.anchor_top = 1.0
	taskbar.anchor_right = 1.0
	taskbar.anchor_bottom = 1.0
	taskbar.offset_top = -TASKBAR
	screen.add_child(taskbar)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4
	row.offset_right = -10
	row.add_theme_constant_override("separation", 6)
	taskbar.add_child(row)
	start_button = Button.new()
	start_button.custom_minimum_size = Vector2(108, TASKBAR)
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.add_theme_stylebox_override("hover", _style(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 4))
	start_button.add_theme_stylebox_override("pressed", _style(Color(1, 1, 1, 0.2), Color(0, 0, 0, 0), 0, 4))
	start_button.pressed.connect(func() -> void: start_menu.visible = not start_menu.visible)
	var orb := Glyph.new("start", 32)
	orb.position = Vector2(4, 4)
	start_button.add_child(orb)
	var start_text := _label("Bắt đầu", 14, Color(0.92, 0.95, 1.0), true)
	start_text.position = Vector2(42, 10)
	start_button.add_child(start_text)
	row.add_child(start_button)
	task_list = HBoxContainer.new()
	task_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	task_list.add_theme_constant_override("separation", 4)
	row.add_child(task_list)
	for kind in ["network", "speaker"]:
		var tray := Glyph.new(kind, 18)
		tray.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tray)
	clock_label = _label("", 14, Color(0.95, 0.97, 1.0))
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock_label.custom_minimum_size = Vector2(64, 0)
	row.add_child(clock_label)
	start_menu = _panel(_style(Color(0.93, 0.95, 0.98), Color(0.25, 0.35, 0.48), 1, 6, 8))
	start_menu.anchor_top = 1.0
	start_menu.anchor_bottom = 1.0
	start_menu.offset_left = 4
	start_menu.offset_right = 284
	start_menu.offset_bottom = -TASKBAR - 2
	start_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	screen.add_child(start_menu)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	start_menu.add_child(list)
	var user := _label(String(data.get("user", "")), 15, Color(0.15, 0.25, 0.4), true)
	user.custom_minimum_size = Vector2(0, 34)
	user.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	list.add_child(user)
	list.add_child(HSeparator.new())
	for id in APPS:
		var kind: String = {"documents": "folder", "trash": "trash", "photos": "image"}.get(id, id)
		list.add_child(_menu_row(String(data.icons.get(id, id)), kind, open_app.bind(id)))
	list.add_child(HSeparator.new())
	list.add_child(_menu_row("Tắt màn hình", "power", close))
	start_menu.hide()

func _menu_row(text: String, kind: String, action: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 38)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		start_menu.hide()
		action.call())
	var glyph := Glyph.new(kind, 26)
	glyph.position = Vector2(8, 6)
	button.add_child(glyph)
	var label := _label(text, 15)
	label.position = Vector2(44, 9)
	button.add_child(label)
	return button

# An icon with its name under it: on the desktop (white text) or in a folder (dark).
func _tile(text: String, kind: String, photo: int, side: Vector2, color: Color) -> Control:
	var tile := Control.new()
	tile.custom_minimum_size = side
	tile.size = side
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	var mark := Panel.new()
	mark.name = "Mark"
	mark.add_theme_stylebox_override("panel", _style(SELECT, Color(0.55, 0.75, 0.95, 0.8), 1, 3))
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.hide()
	tile.add_child(mark)
	var art_side := 48.0
	var art: Control
	if photo >= 0:
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", _style(Color.WHITE, Color(0.7, 0.72, 0.75), 1))
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.size = Vector2(64, 80)
		frame.position = Vector2((side.x - 64) * 0.5, 2)
		var thumb := _photo_rect(photo)
		thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		thumb.offset_left = 2
		thumb.offset_top = 2
		thumb.offset_right = -2
		thumb.offset_bottom = -2
		frame.add_child(thumb)
		art = frame
		art_side = 82.0
	else:
		art = Glyph.new(kind, art_side)
		art.position = Vector2((side.x - art_side) * 0.5, 4)
		art.size = Vector2(art_side, art_side)
	tile.add_child(art)
	var label := _label(text, 13, color)
	label.name = "Name"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = 2
	label.position = Vector2(2, art_side + 6)
	label.size = Vector2(side.x - 4, side.y - art_side - 6)
	if color == Color.WHITE:
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		label.add_theme_constant_override("outline_size", 4)
	tile.add_child(label)
	return tile

# --- Desktop ---

func _on_icon_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		select_icon(id)
		if event.double_click:
			open_app(id)
		icons[id].accept_event()

func select_icon(id: String) -> void:
	selected_icon = id
	for key in icons:
		icons[key].get_node("Mark").visible = key == id

func open_app(id: String) -> void:
	if windows.has(id):
		focus_window(id)
		return
	var view := screen.size
	match id:
		"computer": _explorer(id, String(data.icons.get("computer", "Máy tính")), "computer", {"name": data.icons.get("computer", "Máy tính"), "type": "computer", "items": _drives()})
		"documents": _explorer(id, String(data.icons.get("documents", "Tài liệu")), "folder", {"name": data.icons.get("documents", "Tài liệu"), "type": "folder", "items": data.documents})
		"trash": _explorer(id, String(data.icons.get("trash", "Thùng rác")), "trash_full", {"name": data.icons.get("trash", "Thùng rác"), "type": "trash", "items": _trash_items()})
		"browser": _browser(Vector2(minf(1180.0, view.x - 150.0), minf(720.0, view.y - TASKBAR - 50.0)))
		"photos": _app(id, String(data.icons.get("photos", "Ảnh")), "image", PhotosApp.new(media))
		"floppy":
			var drive := FloppyApp.new(media)
			drive.open_file.connect(open_corrupt)
			_app(id, String(data.icons.get("floppy", "Đĩa mềm")), "floppy", drive)

# A window just large enough for one of the apps of scripts/computer.
func _app(id: String, title: String, kind: String, app: Control) -> void:
	_window(id, title, kind, app.custom_minimum_size + Vector2(14, 40)).add_child(app)

# The broken file: what lies behind shows through its holes, so its window has only a rim.
func open_corrupt() -> void:
	if windows.has("corrupt"):
		focus_window("corrupt")
		return
	_app("corrupt", String(media.floppy.file.name), "file", CorruptApp.new(media.floppy.file))
	var win: Control = windows["corrupt"]
	var frame: StyleBoxFlat = win.get_meta("frame")
	frame.draw_center = false
	frame.shadow_size = 0
	frame.set_border_width_all(6)
	frame.border_width_top = 33
	frame.border_color = Color(0.6, 0.73, 0.86)
	win.get_meta("body").add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if not media.photos.is_empty(): file_read.emit()

func _drives() -> Array:
	var out: Array = []
	for drive in data.drives:
		var copy: Dictionary = drive.duplicate()
		copy["type"] = "drive"
		out.append(copy)
	return out

func _trash_items() -> Array:
	var out: Array = []
	for i in range(data.photos.size()):
		var photo: Dictionary = data.photos[i]
		out.append({"name": photo.get("name", "IMG_%04d.jpg" % i), "type": "photo", "index": i, "size": photo.get("size", "")})
	out.append_array(data.trash)
	return out

# --- Windows ---

func _window(id: String, title: String, kind: String, want: Vector2) -> Control:
	var view := screen.size
	var size_now := Vector2(minf(want.x, view.x - 40.0), minf(want.y, view.y - TASKBAR))
	var win := Panel.new()
	win.name = "Window_" + id.validate_node_name()
	var frame := _style(Color(0.6, 0.73, 0.86), Color(0.2, 0.3, 0.42), 1, 7)
	frame.shadow_color = Color(0, 0, 0, 0.38)
	frame.shadow_size = 12
	frame.shadow_offset = Vector2(2, 4)
	win.add_theme_stylebox_override("panel", frame)
	win.set_meta("frame", frame)
	win.size = size_now
	var count := windows.size()
	win.position = Vector2(view.x - size_now.x, view.y - TASKBAR - size_now.y) * 0.5 + Vector2(26, 22) * (count % 5) - Vector2(40, 20)
	win.position = win.position.clamp(Vector2(110, 6), Vector2(maxf(110.0, view.x - size_now.x - 6), maxf(6.0, view.y - TASKBAR - size_now.y - 6)))
	win.mouse_filter = Control.MOUSE_FILTER_STOP
	win_layer.add_child(win)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 6
	column.offset_right = -6
	column.offset_bottom = -6
	column.add_theme_constant_override("separation", 0)
	win.add_child(column)
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 32)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_constant_override("separation", 6)
	bar.gui_input.connect(_on_bar_input.bind(id))
	column.add_child(bar)
	var icon := Glyph.new(kind, 18)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(icon)
	var label := _label(title, 14, TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	bar.add_child(label)
	win.set_meta("title", label)
	var minimise := Button.new()
	minimise.text = "—"
	minimise.custom_minimum_size = Vector2(30, 20)
	minimise.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	minimise.focus_mode = Control.FOCUS_NONE
	minimise.add_theme_font_size_override("font_size", 12)
	minimise.add_theme_stylebox_override("normal", _style(Color(0.82, 0.88, 0.95, 0.6), Color(0.35, 0.45, 0.58), 1, 3))
	minimise.pressed.connect(minimise_window.bind(id))
	bar.add_child(minimise)
	var shut := Button.new()
	shut.name = "Close"
	shut.text = "×"
	shut.custom_minimum_size = Vector2(44, 20)
	shut.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shut.focus_mode = Control.FOCUS_NONE
	shut.add_theme_font_size_override("font_size", 18)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		shut.add_theme_color_override(state, Color.WHITE)
	shut.add_theme_stylebox_override("normal", _style(Color(0.76, 0.27, 0.22), Color(0.45, 0.12, 0.1), 1, 3))
	shut.add_theme_stylebox_override("hover", _style(Color(0.9, 0.33, 0.26), Color(0.45, 0.12, 0.1), 1, 3))
	shut.add_theme_stylebox_override("pressed", _style(Color(0.6, 0.18, 0.14), Color(0.45, 0.12, 0.1), 1, 3))
	shut.pressed.connect(close_window.bind(id))
	bar.add_child(shut)
	win.set_meta("close", shut)
	var body := _panel(_style(Color(0.98, 0.98, 0.99), Color(0.45, 0.55, 0.66), 1))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.clip_contents = true
	column.add_child(body)
	win.set_meta("body", body)
	win.set_meta("kind", kind)
	windows[id] = win
	focus_window(id)
	return body

func set_window_title(id: String, title: String) -> void:
	if windows.has(id):
		windows[id].get_meta("title").text = title
		_refresh_taskbar()

func focus_window(id: String) -> void:
	if not windows.has(id): return
	var win: Control = windows[id]
	win.show()
	win.move_to_front()
	focused = id
	for key in windows:
		var frame: StyleBoxFlat = windows[key].get_meta("frame")
		frame.bg_color = Color(0.6, 0.73, 0.86) if key == id else Color(0.78, 0.82, 0.87)
		windows[key].get_meta("title").add_theme_color_override("font_color", TEXT if key == id else DIM)
	_refresh_taskbar()

func minimise_window(id: String) -> void:
	if not windows.has(id): return
	windows[id].hide()
	if focused == id:
		focused = ""
		_focus_top()
	_refresh_taskbar()

func close_window(id: String) -> void:
	if not windows.has(id): return
	var win: Control = windows[id]
	windows.erase(id)
	explore.erase(id)
	win_layer.remove_child(win)
	win.queue_free()
	if dragging == win: dragging = null
	if focused == id:
		focused = ""
		_focus_top()
	_refresh_taskbar()

func _focus_top() -> void:
	for i in range(win_layer.get_child_count() - 1, -1, -1):
		var win: Control = win_layer.get_child(i)
		if win.visible and not win.is_queued_for_deletion():
			for key in windows:
				if windows[key] == win:
					focus_window(key)
					return

func _refresh_taskbar() -> void:
	for child in task_list.get_children():
		task_list.remove_child(child)
		child.queue_free()
	for id in windows:
		var win: Control = windows[id]
		var button := Button.new()
		button.custom_minimum_size = Vector2(190, TASKBAR - 6)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.focus_mode = Control.FOCUS_NONE
		var active: bool = id == focused and win.visible
		# The glyph sits in the left margin; the button clips its own text.
		for state in ["normal", "hover", "pressed"]:
			var fill := 0.2 if active else 0.07
			if state != "normal": fill = 0.28
			var style := _style(Color(1, 1, 1, fill), Color(1, 1, 1, 0.35 if active else 0.15), 1, 4)
			style.content_margin_left = 34
			style.content_margin_right = 8
			button.add_theme_stylebox_override(state, style)
		for state in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, Color(0.94, 0.96, 1.0))
		button.add_theme_font_size_override("font_size", 13)
		button.text = win.get_meta("title").text
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_on_task.bind(id))
		var glyph := Glyph.new(String(win.get_meta("kind")), 20)
		glyph.position = Vector2(8, 7)
		button.add_child(glyph)
		task_list.add_child(button)

func _on_task(id: String) -> void:
	if focused == id and windows[id].visible:
		minimise_window(id)
	else:
		focus_window(id)

func _on_bar_input(event: InputEvent, id: String) -> void:
	if not windows.has(id): return
	var win: Control = windows[id]
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			focus_window(id)
			dragging = win
			drag_offset = win.position - win_layer.get_local_mouse_position()
		else:
			dragging = null
	elif event is InputEventMouseMotion and dragging == win:
		var view := screen.size
		var goal := win_layer.get_local_mouse_position() + drag_offset
		win.position = goal.clamp(Vector2(-win.size.x + 120, 0), Vector2(view.x - 120, view.y - TASKBAR - 32))

# --- Explorer ---

func _explorer(id: String, title: String, kind: String, root: Dictionary) -> void:
	var body := _window(id, title, kind, Vector2(820, 520))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	body.add_child(column)
	var tools := _panel(_style(Color(0.86, 0.91, 0.96), Color(0, 0, 0, 0), 0, 0, 5))
	column.add_child(tools)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	tools.add_child(row)
	row.add_child(_glyph_button("back", 20, go_back.bind(id), "Quay lại"))
	row.add_child(_glyph_button("up", 20, go_up.bind(id), "Lên một cấp"))
	var address := _panel(_style(Color.WHITE, Color(0.55, 0.65, 0.76), 1, 2, 5))
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(address)
	var path := _label("", 14)
	path.clip_text = true
	address.add_child(path)
	var search := _panel(_style(Color(0.97, 0.98, 0.99), Color(0.55, 0.65, 0.76), 1, 2, 5))
	search.custom_minimum_size = Vector2(190, 0)
	row.add_child(search)
	var hint := _label("Tìm kiếm", 14, Color(0.6, 0.63, 0.68))
	search.add_child(hint)
	var commands := _panel(_edge(Color(0.94, 0.96, 0.98), Color(0.82, 0.86, 0.9), 5, "bottom"))
	column.add_child(commands)
	var command_row := HBoxContainer.new()
	command_row.add_theme_constant_override("separation", 22)
	commands.add_child(command_row)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 0)
	column.add_child(split)
	var nav_panel := _panel(_edge(Color(0.95, 0.97, 0.99), Color(0.84, 0.87, 0.91), 6, "right"))
	nav_panel.custom_minimum_size = Vector2(170, 0)
	split.add_child(nav_panel)
	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", 2)
	nav_panel.add_child(nav)
	var places := [["computer", "computer", String(data.icons.get("computer", "Máy tính"))]]
	for drive in data.drives:
		places.append(["drive:" + String(drive.get("name", "")), "drive", String(drive.get("name", ""))])
	places.append(["documents", "folder", String(data.icons.get("documents", "Tài liệu"))])
	places.append(["trash", "trash", String(data.icons.get("trash", "Thùng rác"))])
	for place in places:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, 28)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_go_place.bind(id, String(place[0])))
		var glyph := Glyph.new(String(place[1]), 18)
		glyph.position = Vector2(6 + (12 if place[1] == "drive" else 0), 5)
		button.add_child(glyph)
		var label := _label(String(place[2]), 14)
		label.position = Vector2(32 + (12 if place[1] == "drive" else 0), 4)
		button.add_child(label)
		nav.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	margin.add_child(flow)
	var status := _panel(_edge(Color(0.92, 0.94, 0.97), Color(0.82, 0.86, 0.9), 4, "top"))
	column.add_child(status)
	var status_label := _label("", 13, DIM)
	status.add_child(status_label)
	explore[id] = {"stack": [root], "history": [], "path": path, "flow": flow, "status": status_label, "commands": command_row, "shown": [], "tiles": []}
	_show_location(id)

func _show_location(id: String) -> void:
	var view: Dictionary = explore[id]
	var stack: Array = view.stack
	var here: Dictionary = stack.back()
	var names: Array = []
	for node in stack: names.append(String(node.get("name", "")))
	view.path.text = "  ›  ".join(names)
	set_window_title(id, String(names.back()))
	for child in view.commands.get_children():
		child.queue_free()
	var commands: Array = ["Sắp xếp", "Xem"]
	match String(here.get("type", "")):
		"trash": commands = ["Làm trống thùng rác", "Khôi phục tất cả"]
		"folder", "drive": commands = ["Sắp xếp", "Thư mục mới", "Xem"]
	for text in commands:
		view.commands.add_child(_label(text, 13, Color(0.2, 0.3, 0.44)))
	for child in view.flow.get_children():
		view.flow.remove_child(child)
		child.queue_free()
	var items: Array = here.get("items", [])
	view.shown = items
	view.tiles = []
	for item in items:
		var tile: Control
		if item.get("type") == "drive":
			tile = _drive_tile(item)
		else:
			var kind: String = String(item.get("type", "file"))
			if kind == "folder" and (item.get("items", []) as Array).is_empty(): kind = "folder_empty"
			var tall := 126.0 if kind == "photo" else 106.0
			tile = _tile(String(item.get("name", "")), kind, int(item.get("index", -1)) if kind == "photo" else -1, Vector2(104, tall), TEXT)
			tile.tooltip_text = String(item.get("name", "")) + ("\n" + String(item.get("size", "")) if item.get("size", "") != "" else "")
		tile.gui_input.connect(_on_tile_input.bind(id, item, tile))
		view.flow.add_child(tile)
		view.tiles.append(tile)
	view.status.text = "%d mục" % items.size() if not items.is_empty() else "Thư mục này trống."

func _drive_tile(drive: Dictionary) -> Control:
	var tile := _tile("", "drive", -1, Vector2(300, 74), TEXT)
	tile.get_node("Name").hide()
	var art: Control = tile.get_child(1)
	art.position = Vector2(6, 12)
	var name_label := _label("%s (%s)" % [drive.get("name", ""), drive.get("label", "")], 15, TEXT, true)
	name_label.position = Vector2(64, 6)
	tile.add_child(name_label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = float(drive.get("used", 0.5))
	bar.position = Vector2(64, 32)
	bar.size = Vector2(220, 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _style(Color(0.88, 0.9, 0.92), Color(0.6, 0.64, 0.7), 1, 1))
	bar.add_theme_stylebox_override("fill", _style(Color(0.2, 0.55, 0.85), Color(0, 0, 0, 0), 0, 1))
	tile.add_child(bar)
	var free_label := _label(String(drive.get("free", "")), 12, DIM)
	free_label.position = Vector2(64, 48)
	tile.add_child(free_label)
	return tile

func _on_tile_input(event: InputEvent, id: String, item: Dictionary, tile: Control) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not explore.has(id): return
	for other in explore[id].tiles:
		if is_instance_valid(other): other.get_node("Mark").visible = other == tile
	tile.accept_event()
	if event.double_click:
		activate_item(id, item)

# Names of what the window shows now, for the validator and the capture.
func listing(id: String) -> Array:
	var out: Array = []
	if explore.has(id):
		for item in explore[id].shown: out.append(String(item.get("name", "")))
	return out

# Opens a thing by its name in a window, as a double click on it would.
func activate(id: String, item_name: String) -> bool:
	if not explore.has(id): return false
	for item in explore[id].shown:
		if String(item.get("name", "")) == item_name:
			activate_item(id, item)
			return true
	return false

func activate_item(id: String, item: Dictionary) -> void:
	match String(item.get("type", "file")):
		"folder", "drive", "computer", "trash":
			var view: Dictionary = explore[id]
			view.history.append(view.stack.duplicate())
			view.stack.append(item)
			_show_location(id)
		"photo": open_photo(int(item.get("index", 0)))
		_: open_note(item)

func go_back(id: String) -> void:
	if not explore.has(id) or explore[id].history.is_empty(): return
	explore[id].stack = explore[id].history.pop_back()
	_show_location(id)

func go_up(id: String) -> void:
	if not explore.has(id) or explore[id].stack.size() < 2: return
	explore[id].history.append(explore[id].stack.duplicate())
	explore[id].stack.pop_back()
	_show_location(id)

func _go_place(id: String, place: String) -> void:
	var computer := {"name": data.icons.get("computer", "Máy tính"), "type": "computer", "items": _drives()}
	var stack: Array = [computer]
	if place == "documents":
		stack = [{"name": data.icons.get("documents", "Tài liệu"), "type": "folder", "items": data.documents}]
	elif place == "trash":
		stack = [{"name": data.icons.get("trash", "Thùng rác"), "type": "trash", "items": _trash_items()}]
	elif place.begins_with("drive:"):
		for drive in computer.items:
			if "drive:" + String(drive.get("name", "")) == place: stack.append(drive)
	explore[id].history.append(explore[id].stack.duplicate())
	explore[id].stack = stack
	_show_location(id)

# --- Viewers ---

func open_photo(index: int) -> void:
	if data.photos.is_empty(): return
	viewer_index = clampi(index, 0, data.photos.size() - 1)
	if not windows.has("viewer"):
		var tall := minf(720.0, screen.size.y - TASKBAR - 30.0)
		var body := _window("viewer", "", "image", Vector2(tall * 0.74, tall))
		body.add_theme_stylebox_override("panel", _style(Color(0.13, 0.14, 0.16), Color(0.3, 0.32, 0.36), 1))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		body.add_child(column)
		viewer_image = _photo_rect(-1)
		viewer_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(viewer_image)
		var strip := _panel(_style(Color(0.86, 0.9, 0.95), Color(0, 0, 0, 0), 0, 0, 4))
		column.add_child(strip)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		strip.add_child(row)
		row.add_child(_glyph_button("back", 20, func() -> void: open_photo(posmod(viewer_index - 1, data.photos.size())), "Ảnh trước"))
		viewer_caption = _label("", 14)
		viewer_caption.custom_minimum_size = Vector2(170, 0)
		viewer_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(viewer_caption)
		row.add_child(_glyph_button("forward", 20, func() -> void: open_photo(posmod(viewer_index + 1, data.photos.size())), "Ảnh sau"))
	var photo: Dictionary = data.photos[viewer_index]
	viewer_image.texture = photos[viewer_index]
	for slot in photo_slots:
		if slot[0] == viewer_image: slot[1] = viewer_index
	if not photo_slots.any(func(slot: Array) -> bool: return slot[0] == viewer_image):
		photo_slots.append([viewer_image, viewer_index])
	viewer_caption.text = "%d / %d" % [viewer_index + 1, data.photos.size()]
	set_window_title("viewer", "%s · Xem ảnh" % photo.get("name", ""))
	focus_window("viewer")

func open_note(item: Dictionary) -> void:
	if not windows.has("note"):
		var body := _window("note", "", "text", Vector2(600, 420))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		body.add_child(column)
		var menu := _panel(_edge(Color(0.95, 0.96, 0.98), Color(0.84, 0.87, 0.9), 4, "bottom"))
		column.add_child(menu)
		var menu_row := HBoxContainer.new()
		menu_row.add_theme_constant_override("separation", 18)
		menu.add_child(menu_row)
		for text in ["Tệp", "Sửa", "Định dạng", "Xem", "Trợ giúp"]:
			menu_row.add_child(_label(text, 13))
		var page := MarginContainer.new()
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		for side in ["left", "top", "right", "bottom"]:
			page.add_theme_constant_override("margin_" + side, 12)
		column.add_child(page)
		note_text = _label("", 15)
		note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		note_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		page.add_child(note_text)
	note_text.text = String(item.get("text", ""))
	set_window_title("note", String(item.get("name", "")))
	windows["note"].set_meta("kind", String(item.get("type", "text")))
	_refresh_taskbar()
	focus_window("note")

# --- Browser ---

func browser_address() -> String:
	return String(data.browser.get("address", ""))

func _browser(want: Vector2) -> void:
	var browser: Dictionary = data.browser
	var tab_titles: Array = browser.get("tabs", [])
	var body := _window("browser", "%s · %s" % [tab_titles[0] if not tab_titles.is_empty() else "", data.icons.get("browser", "Yà Hú")], "browser", want)
	body.add_theme_stylebox_override("panel", _style(Color(0.8, 0.85, 0.9), Color(0.45, 0.55, 0.66), 1))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	body.add_child(column)
	var strip := MarginContainer.new()
	strip.add_theme_constant_override("margin_left", 8)
	strip.add_theme_constant_override("margin_top", 6)
	column.add_child(strip)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	strip.add_child(tabs)
	for i in range(tab_titles.size()):
		var active := i == 0
		var tab_style := _style(Color(0.98, 0.98, 0.99) if active else Color(0.7, 0.76, 0.83), Color(0.5, 0.58, 0.68), 1, 0, 6)
		tab_style.corner_radius_top_left = 8
		tab_style.corner_radius_top_right = 8
		tab_style.border_width_bottom = 0
		var tab := _panel(tab_style)
		tab.custom_minimum_size = Vector2(230, 30)
		tabs.add_child(tab)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		tab.add_child(row)
		var favicon := Glyph.new("globe" if active else "browser", 16)
		favicon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(favicon)
		var title := _label(String(tab_titles[i]), 13, TEXT if active else DIM)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(title)
		row.add_child(_label("×", 15, DIM))
	var plus := Glyph.new("plus", 16)
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(plus)
	var tools := _panel(_edge(Color(0.98, 0.98, 0.99), Color(0.82, 0.85, 0.89), 6, "bottom"))
	column.add_child(tools)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	tools.add_child(row)
	row.add_child(_glyph_button("back", 20, func() -> void: pass, "Quay lại"))
	row.add_child(_glyph_button("forward", 20, func() -> void: pass, "Tiến"))
	row.add_child(_glyph_button("reload", 20, func() -> void: pass, "Tải lại"))
	var address := _panel(_style(Color(0.93, 0.94, 0.95), Color(0.8, 0.82, 0.85), 1, 15, 6))
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(address)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	address.add_child(line)
	var warn := Glyph.new("warn", 16)
	warn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(warn)
	line.add_child(_label(String(browser.get("warning", "")), 13, Color(0.5, 0.52, 0.56)))
	line.add_child(_label("|", 13, Color(0.75, 0.77, 0.8)))
	var url := _label(browser_address(), 14)
	url.name = "Address"
	url.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	url.clip_text = true
	line.add_child(url)
	var star := Glyph.new("star", 16)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(star)
	row.add_child(_glyph_button("menu", 20, func() -> void: pass, "Tùy chọn"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var page := _panel(_style(Color(0.055, 0.055, 0.06)))
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	page.add_child(_web_page(browser.get("page", {}), want.x - 60.0))
	set_window_title("browser", "%s · %s" % [tab_titles[0] if not tab_titles.is_empty() else "", data.icons.get("browser", "Yà Hú")])

# The page itself: a plain, dark hidden-service page. Every word is from the JSON.
func _web_page(page: Dictionary, wide: float) -> Control:
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 30)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var red := Color(0.72, 0.16, 0.14)
	var grey := Color(0.62, 0.62, 0.64)
	var title := _label(String(page.get("title", "")), 38, Color(0.86, 0.84, 0.8))
	title.add_theme_font_override("font", PAGE_FONT)
	column.add_child(title)
	column.add_child(_label(String(page.get("subtitle", "")), 15, grey))
	var rule := ColorRect.new()
	rule.color = red
	rule.custom_minimum_size = Vector2(0, 2)
	column.add_child(rule)
	var menu := HBoxContainer.new()
	menu.add_theme_constant_override("separation", 26)
	column.add_child(menu)
	for entry in page.get("menu", []):
		menu.add_child(_label(String(entry), 14, Color(0.78, 0.76, 0.72)))
	var notice := _panel(_style(Color(0.13, 0.06, 0.06), red, 1, 2, 10))
	column.add_child(notice)
	var notice_text := _label(String(page.get("notice", "")), 14, Color(0.9, 0.78, 0.74))
	notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_child(notice_text)
	var section := _label(String(page.get("section", "")), 22, Color(0.86, 0.84, 0.8))
	section.add_theme_font_override("font", PAGE_FONT)
	column.add_child(section)
	var listings: Array = page.get("listings", [])
	var grid := GridContainer.new()
	grid.columns = 3 if wide < 1250.0 else 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	column.add_child(grid)
	var card_width := (wide - 68.0 - 16.0 * (grid.columns - 1)) / grid.columns
	for listing_entry in listings:
		var card := _panel(_style(Color(0.1, 0.1, 0.11), Color(0.24, 0.24, 0.26), 1, 2, 8))
		card.custom_minimum_size = Vector2(card_width, 0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 6)
		card.add_child(inner)
		var shot_back := _panel(_style(Color(0.03, 0.03, 0.035)))
		shot_back.custom_minimum_size = Vector2(0, 230)
		inner.add_child(shot_back)
		var shot := _photo_rect(int(listing_entry.get("photo", -1)))
		shot_back.add_child(shot)
		var head := _label(String(listing_entry.get("title", "")), 15, Color(0.9, 0.88, 0.84), true)
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(head)
		var caption := _label(String(listing_entry.get("caption", "")), 13, grey)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(caption)
		var button := _panel(_style(Color(0.2, 0.07, 0.07), red, 1, 2, 5))
		inner.add_child(button)
		var button_text := _label(String(page.get("button", "")), 13, Color(0.92, 0.8, 0.78))
		button_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(button_text)
	var footer := _label(String(page.get("footer", "")), 12, Color(0.45, 0.45, 0.47))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(footer)
	return margin

# --- Frame ---

func _layout() -> void:
	var view := get_viewport_rect().size
	var top := 14.0
	var side := 18.0
	var bottom := 46.0
	bezel.position = Vector2(side - 14, top - 10)
	bezel.size = view - Vector2((side - 14) * 2, top - 10 + 4)
	screen.position = Vector2(side, top)
	screen.size = view - Vector2(side * 2, top + bottom)
	help.position = Vector2(24, bezel.size.y - 36)
	power.size = Vector2(140, 28)
	power.position = Vector2(bezel.size.x - 164, bezel.size.y - 38)
	for id in windows:
		var win: Control = windows[id]
		win.size = Vector2(minf(win.size.x, screen.size.x - 20), minf(win.size.y, screen.size.y - TASKBAR))
		win.position = win.position.clamp(Vector2(-win.size.x + 120, 0), Vector2(maxf(0.0, screen.size.x - 120), maxf(0.0, screen.size.y - TASKBAR - 32)))

func _process(delta: float) -> void:
	if not visible: return
	clock_tick -= delta
	if clock_tick <= 0.0:
		clock_tick = 0.5
		_tick_clock()

func _gui_input(event: InputEvent) -> void:
	# A click on the bare desktop drops the selection and the start menu.
	if event is InputEventMouseButton and event.pressed:
		select_icon("")
		start_menu.hide()
		accept_event()

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventMouseButton and event.pressed:
		# A click anywhere in a window raises it before the click reaches what is under it.
		for i in range(win_layer.get_child_count() - 1, -1, -1):
			var win: Control = win_layer.get_child(i)
			if win.visible and win.get_global_rect().has_point(event.position):
				for key in windows:
					if windows[key] == win and focused != key: focus_window(key)
				break
		if start_menu.visible and not start_menu.get_global_rect().has_point(event.position) and not start_button.get_global_rect().has_point(event.position):
			start_menu.hide()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		close()
	# Every key stays with the computer while it is up: no walking or torch behind it.
	get_viewport().set_input_as_handled()

# A small screen image of the desktop for the monitor in the room (principal_computer.gd).
static func screen_image(size: Vector2i) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	for y in range(size.y):
		for x in range(size.x):
			var t := (x / float(size.x) + y / float(size.y)) * 0.5
			var c := Color(0.05, 0.2, 0.36).lerp(Color(0.11, 0.42, 0.58), clampf(t / 0.55, 0.0, 1.0))
			if t > 0.55: c = Color(0.11, 0.42, 0.58).lerp(Color(0.04, 0.16, 0.28), (t - 0.55) / 0.45)
			image.set_pixel(x, y, c)
	var unit := size.y / 24
	for i in range(4):
		image.fill_rect(Rect2i(unit, unit + i * unit * 4, unit * 2, unit * 2), Color(0.85, 0.88, 0.92))
	# The browser left open, its dark page.
	var win := Rect2i(int(size.x * 0.16), int(size.y * 0.08), int(size.x * 0.76), int(size.y * 0.78))
	image.fill_rect(win, Color(0.62, 0.74, 0.86))
	image.fill_rect(Rect2i(win.position + Vector2i(2, unit + 1), win.size - Vector2i(4, unit + 3)), Color(0.08, 0.08, 0.09))
	for col in range(3):
		image.fill_rect(Rect2i(win.position.x + 4 + col * (win.size.x - 8) / 3, win.position.y + unit * 6, (win.size.x - 8) / 3 - 3, unit * 6), Color(0.2, 0.2, 0.22))
	image.fill_rect(Rect2i(0, size.y - unit, size.x, unit), Color(0.06, 0.1, 0.15))
	return image

# --- Drawn icons ---

# The light sweep across the wallpaper.
class Sweep extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		for band in [[0.55, 0.05], [0.62, 0.035], [0.7, 0.025]]:
			var points := PackedVector2Array()
			for i in range(33):
				var x := w * i / 32.0
				points.append(Vector2(x, h * (band[0] + 0.18 * sin(i / 32.0 * PI * 1.3 + 0.4)) - h * 0.25 * i / 32.0))
			# The lower edge follows the upper one, so the band never crosses itself.
			for i in range(32, -1, -1):
				var x := w * i / 32.0
				points.append(Vector2(x, h * (band[0] + band[1] * (0.6 + 0.4 * sin(i / 32.0 * PI)) + 0.18 * sin(i / 32.0 * PI * 1.3 + 0.4)) - h * 0.25 * i / 32.0))
			draw_colored_polygon(points, Color(0.8, 0.95, 1.0, 0.07))

class Media extends Control:
	signal media_changed
	var photos: Array = []
	var floppy: Dictionary = {}

class Glyph extends Control:
	var kind := ""
	var s := 1.0
	var o := Vector2.ZERO

	func _init(which: String, side: float) -> void:
		kind = which
		custom_minimum_size = Vector2(side, side)
		size = Vector2(side, side)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func p(x: float, y: float) -> Vector2:
		return o + Vector2(x, y) * s

	func r(x: float, y: float, w: float, h: float) -> Rect2:
		return Rect2(p(x, y), Vector2(w, h) * s)

	func poly(points: Array, color: Color) -> void:
		var out := PackedVector2Array()
		for point in points: out.append(p(point.x, point.y))
		draw_colored_polygon(out, color)

	func page(fold: Color) -> void:
		poly([Vector2(0.2, 0.06), Vector2(0.64, 0.06), Vector2(0.82, 0.24), Vector2(0.82, 0.94), Vector2(0.2, 0.94)], Color(0.98, 0.98, 0.98))
		draw_polyline(PackedVector2Array([p(0.2, 0.06), p(0.64, 0.06), p(0.82, 0.24), p(0.82, 0.94), p(0.2, 0.94), p(0.2, 0.06)]), Color(0.55, 0.58, 0.62), maxf(1.0, s * 0.02))
		poly([Vector2(0.64, 0.06), Vector2(0.82, 0.24), Vector2(0.64, 0.24)], fold)

	func _draw() -> void:
		s = minf(size.x, size.y)
		o = (size - Vector2(s, s)) * 0.5
		var line := maxf(1.0, s * 0.06)
		match kind:
			"computer":
				draw_rect(r(0.06, 0.1, 0.88, 0.62), Color(0.32, 0.35, 0.4))
				draw_rect(r(0.11, 0.15, 0.78, 0.52), Color(0.2, 0.55, 0.85))
				poly([Vector2(0.11, 0.15), Vector2(0.6, 0.15), Vector2(0.11, 0.5)], Color(1, 1, 1, 0.22))
				draw_rect(r(0.42, 0.72, 0.16, 0.1), Color(0.5, 0.53, 0.58))
				draw_rect(r(0.26, 0.82, 0.48, 0.07), Color(0.62, 0.65, 0.7))
			"folder", "folder_empty":
				draw_rect(r(0.08, 0.16, 0.34, 0.12), Color(0.82, 0.6, 0.18))
				draw_rect(r(0.08, 0.22, 0.84, 0.62), Color(0.86, 0.64, 0.2))
				if kind == "folder":
					draw_rect(r(0.15, 0.27, 0.68, 0.3), Color(0.98, 0.98, 0.96))
				poly([Vector2(0.05, 0.4), Vector2(0.95, 0.4), Vector2(0.92, 0.86), Vector2(0.08, 0.86)], Color(0.98, 0.8, 0.38))
			"trash", "trash_full":
				if kind == "trash_full":
					poly([Vector2(0.28, 0.24), Vector2(0.44, 0.08), Vector2(0.56, 0.22)], Color(0.96, 0.96, 0.94))
					poly([Vector2(0.5, 0.22), Vector2(0.66, 0.1), Vector2(0.74, 0.24)], Color(0.86, 0.9, 0.96))
				poly([Vector2(0.2, 0.24), Vector2(0.8, 0.24), Vector2(0.72, 0.92), Vector2(0.28, 0.92)], Color(0.64, 0.72, 0.8, 0.95))
				for x in [0.38, 0.5, 0.62]:
					draw_line(p(x, 0.32), p(x + (x - 0.5) * 0.25, 0.86), Color(0.42, 0.5, 0.6), maxf(1.0, s * 0.035))
				draw_rect(r(0.16, 0.2, 0.68, 0.07), Color(0.5, 0.58, 0.68))
			"browser", "globe":
				var c := p(0.5, 0.5)
				draw_circle(c, s * 0.4, Color(0.1, 0.52, 0.56))
				draw_arc(c, s * 0.4, 0, TAU, 32, Color(0.05, 0.3, 0.34), maxf(1.0, s * 0.03))
				for k in [-0.18, 0.0, 0.18]:
					var half := sqrt(0.16 - k * k) * s
					draw_line(c + Vector2(-half, k * s), c + Vector2(half, k * s), Color(0.75, 0.95, 0.95, 0.8), maxf(1.0, s * 0.03))
				var meridian := PackedVector2Array()
				for i in range(25):
					var a := TAU * i / 24.0
					meridian.append(c + Vector2(cos(a) * 0.17, sin(a) * 0.4) * s)
				draw_polyline(meridian, Color(0.75, 0.95, 0.95, 0.8), maxf(1.0, s * 0.03))
				if kind == "browser":
					var ring := PackedVector2Array()
					for i in range(33):
						var a := TAU * i / 32.0
						ring.append(c + Vector2(cos(a) * 0.5, sin(a) * 0.16).rotated(-0.45) * s)
					draw_polyline(ring, Color(1.0, 0.58, 0.16), maxf(1.5, s * 0.07))
			"drive":
				draw_rect(r(0.04, 0.32, 0.92, 0.38), Color(0.66, 0.7, 0.75))
				draw_rect(r(0.04, 0.32, 0.92, 0.38), Color(0.38, 0.42, 0.48), false, maxf(1.0, s * 0.03))
				draw_rect(r(0.1, 0.56, 0.5, 0.05), Color(0.45, 0.5, 0.56))
				draw_circle(p(0.82, 0.5), s * 0.05, Color(0.3, 0.85, 0.4))
			"floppy":
				draw_rect(r(0.12, 0.12, 0.76, 0.76), Color(0.16, 0.22, 0.38))
				draw_rect(r(0.3, 0.12, 0.4, 0.24), Color(0.74, 0.76, 0.8))
				draw_rect(r(0.54, 0.16, 0.08, 0.16), Color(0.16, 0.22, 0.38))
				draw_rect(r(0.22, 0.5, 0.56, 0.38), Color(0.95, 0.94, 0.9))
			"text", "file":
				page(Color(0.8, 0.82, 0.85))
				for k in range(6):
					draw_line(p(0.3, 0.32 + k * 0.1), p(0.72 - (k % 3) * 0.08, 0.32 + k * 0.1), Color(0.6, 0.62, 0.66), maxf(1.0, s * 0.03))
			"doc":
				page(Color(0.7, 0.8, 0.92))
				draw_rect(r(0.2, 0.06, 0.1, 0.88), Color(0.2, 0.42, 0.75))
				for k in range(6):
					draw_line(p(0.38, 0.32 + k * 0.1), p(0.72, 0.32 + k * 0.1), Color(0.45, 0.55, 0.7), maxf(1.0, s * 0.03))
			"sheet":
				page(Color(0.72, 0.86, 0.74))
				for k in range(6):
					draw_line(p(0.28, 0.32 + k * 0.1), p(0.74, 0.32 + k * 0.1), Color(0.3, 0.6, 0.38), maxf(1.0, s * 0.025))
				for x in [0.28, 0.44, 0.6, 0.74]:
					draw_line(p(x, 0.32), p(x, 0.82), Color(0.3, 0.6, 0.38), maxf(1.0, s * 0.025))
			"image", "photo":
				draw_rect(r(0.08, 0.16, 0.84, 0.68), Color(0.98, 0.98, 0.98))
				draw_rect(r(0.14, 0.22, 0.72, 0.56), Color(0.55, 0.75, 0.92))
				poly([Vector2(0.14, 0.78), Vector2(0.42, 0.44), Vector2(0.62, 0.66), Vector2(0.72, 0.56), Vector2(0.86, 0.78)], Color(0.3, 0.6, 0.35))
				draw_circle(p(0.72, 0.34), s * 0.06, Color(1.0, 0.88, 0.4))
			"back", "forward":
				var flip := 1.0 if kind == "back" else -1.0
				draw_circle(p(0.5, 0.5), s * 0.46, Color(0.24, 0.46, 0.76))
				poly([Vector2(0.5 - 0.26 * flip, 0.5), Vector2(0.5 + 0.02 * flip, 0.24), Vector2(0.5 + 0.02 * flip, 0.4), Vector2(0.5 + 0.26 * flip, 0.4), Vector2(0.5 + 0.26 * flip, 0.6), Vector2(0.5 + 0.02 * flip, 0.6), Vector2(0.5 + 0.02 * flip, 0.76)], Color.WHITE)
			"up":
				draw_circle(p(0.5, 0.5), s * 0.46, Color(0.5, 0.58, 0.68))
				poly([Vector2(0.5, 0.22), Vector2(0.76, 0.5), Vector2(0.6, 0.5), Vector2(0.6, 0.76), Vector2(0.4, 0.76), Vector2(0.4, 0.5), Vector2(0.24, 0.5)], Color.WHITE)
			"reload":
				draw_arc(p(0.5, 0.5), s * 0.32, -PI * 0.35, PI * 1.45, 24, Color(0.3, 0.34, 0.4), line * 1.2)
				var tip := p(0.5, 0.5) + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * s * 0.32
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.16, -0.12) * s, tip + Vector2(0.14, -0.06) * s, tip + Vector2(0.0, 0.2) * s]), Color(0.3, 0.34, 0.4))
			"warn":
				draw_circle(p(0.5, 0.5), s * 0.42, Color(0.55, 0.57, 0.6))
				draw_rect(r(0.44, 0.24, 0.12, 0.34), Color.WHITE)
				draw_rect(r(0.44, 0.64, 0.12, 0.12), Color.WHITE)
			"star":
				var star := PackedVector2Array()
				for i in range(11):
					var a := -PI * 0.5 + PI * i / 5.0
					var radius := 0.44 if i % 2 == 0 else 0.18
					star.append(p(0.5, 0.54) + Vector2(cos(a), sin(a)) * radius * s)
				draw_polyline(star, Color(0.45, 0.48, 0.52), maxf(1.0, s * 0.07))
			"menu":
				for y in [0.22, 0.5, 0.78]:
					draw_circle(p(0.5, y), s * 0.08, Color(0.3, 0.34, 0.4))
			"plus":
				draw_line(p(0.5, 0.18), p(0.5, 0.82), Color(0.3, 0.36, 0.44), maxf(2.0, s * 0.12))
				draw_line(p(0.18, 0.5), p(0.82, 0.5), Color(0.3, 0.36, 0.44), maxf(2.0, s * 0.12))
			"start":
				draw_circle(p(0.5, 0.5), s * 0.48, Color(0.04, 0.22, 0.36))
				draw_circle(p(0.5, 0.5), s * 0.42, Color(0.16, 0.5, 0.7))
				draw_circle(p(0.5, 0.36), s * 0.26, Color(1, 1, 1, 0.16))
				poly([Vector2(0.5, 0.2), Vector2(0.76, 0.5), Vector2(0.5, 0.8), Vector2(0.24, 0.5)], Color(0.96, 0.97, 1.0))
				poly([Vector2(0.5, 0.36), Vector2(0.62, 0.5), Vector2(0.5, 0.64), Vector2(0.38, 0.5)], Color(0.16, 0.5, 0.7))
			"power":
				draw_arc(p(0.5, 0.54), s * 0.34, -PI * 0.3, PI * 1.3, 20, Color(0.35, 0.6, 0.95), line * 1.3)
				draw_line(p(0.5, 0.1), p(0.5, 0.5), Color(0.35, 0.6, 0.95), line * 1.3)
			"network":
				for i in range(4):
					draw_rect(r(0.1 + i * 0.22, 0.8 - i * 0.2, 0.14, 0.12 + i * 0.2), Color(0.9, 0.94, 1.0))
			"speaker":
				poly([Vector2(0.1, 0.38), Vector2(0.3, 0.38), Vector2(0.52, 0.16), Vector2(0.52, 0.84), Vector2(0.3, 0.62), Vector2(0.1, 0.62)], Color(0.9, 0.94, 1.0))
				draw_arc(p(0.52, 0.5), s * 0.2, -0.8, 0.8, 8, Color(0.9, 0.94, 1.0), maxf(1.0, s * 0.07))
				draw_arc(p(0.52, 0.5), s * 0.36, -0.8, 0.8, 10, Color(0.9, 0.94, 1.0), maxf(1.0, s * 0.07))
