extends PanelContainer
# The settings card, used by the main menu and by the in-game overlay.
const Settings := preload("res://scripts/game_settings.gd")
const Brush := preload("res://scripts/brush_ui.gd")
const QUALITY := ["Nhẹ", "Cân bằng", "Cao"]
const SWATCHES := [0.02, 0.05, 0.1]
const FADED := Color(0.62, 0.59, 0.54)
# Room left round the card when it has to shrink to fit the screen.
const SCREEN_MARGIN := 24.0
signal closed
var swatches: Array[ColorRect] = []
var brightness: HSlider
var volume: HSlider
var fullscreen: CheckBox
var quality: OptionButton

static func frame(panel: PanelContainer) -> VBoxContainer:
	panel.custom_minimum_size = Vector2(560, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.05, 0.97)
	style.border_color = Color(Brush.CREAM, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	return column

func setup() -> void:
	var column := frame(self)
	column.add_child(Brush.title("CÀI ĐẶT", 48))
	column.add_child(Brush.underline(240))
	column.add_child(Brush.label("Độ sáng", 22))
	brightness = _slider(Settings.BRIGHTNESS_MIN, Settings.BRIGHTNESS_MAX, Settings.read("brightness_value"), column)
	brightness.value_changed.connect(_brightness_changed)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for i in range(SWATCHES.size()):
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(60, 40)
		row.add_child(swatch)
		swatches.append(swatch)
	row.add_child(_text("Chỉnh tới khi thấy rõ cả ba ô", 14, FADED))
	column.add_child(Brush.label("Âm lượng", 22))
	volume = _slider(0.0, 1.0, Settings.read("volume"), column)
	volume.value_changed.connect(Settings.set_volume)
	column.add_child(Brush.label("Chất lượng đồ họa", 22))
	quality = OptionButton.new()
	quality.custom_minimum_size.y = 44
	quality.add_theme_color_override("font_color", Brush.PAPER)
	quality.add_theme_color_override("font_hover_color", Brush.PAPER)
	quality.add_theme_color_override("font_focus_color", Brush.PAPER)
	Brush.paint_behind(quality)
	for title in QUALITY:
		quality.add_item(title)
	quality.selected = Settings.read("quality")
	quality.item_selected.connect(_quality_changed)
	column.add_child(quality)
	fullscreen = _checkbox("Toàn màn hình", Settings.read("fullscreen"))
	fullscreen.toggled.connect(Settings.set_fullscreen)
	column.add_child(fullscreen)
	# Speakers leak the game's own sounds into the mic, hence the headphone note.
	var mic := _checkbox("Dùng mic khi trốn (nên đeo tai nghe)", Settings.read("mic_enabled"))
	mic.toggled.connect(_mic_changed.bind("mic_enabled"))
	column.add_child(mic)
	var mic_row := HBoxContainer.new()
	mic_row.add_theme_constant_override("separation", 16)
	column.add_child(mic_row)
	mic_row.add_child(Brush.label("Độ nhạy mic", 22))
	var sensitivity := _slider(0.0, 1.0, Settings.read("mic_sensitivity"), mic_row)
	sensitivity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sensitivity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sensitivity.value_changed.connect(_mic_changed.bind("mic_sensitivity"))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	column.add_child(gap)
	Brush.button(column, "XONG", func(): closed.emit(), Vector2(380, 54), 28)
	_paint(brightness.value)

func _ready() -> void:
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)

# The card is taller than the 720-high canvas: shrink it about its centre (never grow it) so it
# stays whole on any window. Callers centre it on screen.
func _fit() -> void:
	if size.y <= 0.0:
		return
	var room := get_viewport_rect().size - Vector2.ONE * SCREEN_MARGIN * 2.0
	pivot_offset = size * 0.5
	scale = Vector2.ONE * minf(1.0, minf(room.x / size.x, room.y / size.y))

func _checkbox(title: String, on: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = title
	box.add_theme_font_override("font", Brush.Type.TITLE)
	box.add_theme_font_size_override("font_size", 22)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		box.add_theme_color_override(state, Brush.PAPER)
	box.button_pressed = on
	return box

func _mic_changed(value: Variant, key: String) -> void:
	Settings.write(key, value)
	get_tree().root.get_node("GameShell").mic.refresh_settings()

func _text(content: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label

func _slider(low: float, high: float, value: float, parent: Control) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size.y = 26
	# Dark track, cream where it is filled, like the strokes elsewhere.
	var track := StyleBoxFlat.new()
	track.bg_color = Brush.ASH
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var filled := track.duplicate()
	filled.bg_color = Brush.CREAM
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	parent.add_child(slider)
	return slider

func _brightness_changed(value: float) -> void:
	Settings.set_brightness(value)
	_paint(value)

func _paint(value: float) -> void:
	for i in range(swatches.size()):
		var level: float = SWATCHES[i] * value
		swatches[i].color = Color(level, level, level)

func _quality_changed(level: int) -> void:
	Settings.write("quality", level)
	var scene: Node = get_tree().current_scene
	if scene != null and scene.has_method("set_quality"):
		scene.set_quality(level)
