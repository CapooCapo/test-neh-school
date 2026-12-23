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
var mic_device: OptionButton
var mic_meter: ProgressBar
var mic_status: Label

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
	quality = _option()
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
	mic_device = _option()
	# Device names can be far longer than the card is wide.
	mic_device.fit_to_longest_item = false
	mic_device.clip_text = true
	mic_device.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for device in AudioServer.get_input_device_list():
		mic_device.add_item("Mic mặc định của máy" if device == "Default" else device)
		mic_device.set_item_metadata(-1, device)
		if device == Settings.read("mic_device"):
			mic_device.selected = mic_device.item_count - 1
	mic_device.item_selected.connect(func(index: int) -> void: _mic_changed(mic_device.get_item_metadata(index), "mic_device"))
	column.add_child(mic_device)
	# Try the mic here: the same bar the hiding places show.
	mic_meter = ProgressBar.new()
	mic_meter.custom_minimum_size.y = 10
	mic_meter.max_value = 1.0
	mic_meter.step = 0.0
	mic_meter.show_percentage = false
	for part in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Brush.ASH
		style.set_corner_radius_all(3)
		mic_meter.add_theme_stylebox_override(part, style)
	column.add_child(mic_meter)
	mic_status = _text("", 14, FADED)
	column.add_child(mic_status)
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

# While the card is open the mic listens, so the player sees what the guard would hear.
func _process(_delta: float) -> void:
	if mic_meter == null or not is_visible_in_tree():
		return
	var mic: Node = get_tree().root.get_node("GameShell").mic
	mic.want()
	mic_device.disabled = not mic.enabled
	var heard: bool = mic.active() and not mic.starting()
	mic_meter.value = minf(mic.loudness(), 1.0) if heard else 0.0
	(mic_meter.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = mic.noise_color()
	if not mic.enabled:
		mic_status.text = "Mic đang tắt · khi trốn thì giữ Space để nín thở"
	elif mic.starting():
		mic_status.text = "Đang nghe thử căn phòng, giữ im lặng một chút..."
	elif not heard:
		mic_status.text = "Mic không có tiếng · khi trốn thì giữ Space để nín thở"
	else:
		mic_status.text = "Bảo vệ nghe thấy bạn!" if not mic.quiet() else "Nói thử: vạch đầy và đỏ là bảo vệ nghe thấy"

func _option() -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size.y = 44
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		option.add_theme_color_override(state, Brush.PAPER)
	Brush.paint_behind(option)
	return option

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
