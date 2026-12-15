extends CanvasLayer
# Always loaded. Applies saved settings at launch and opens the pause menu (Escape) over any scene.
const Settings := preload("res://scripts/game_settings.gd")
const Progress := preload("res://scripts/game_progress.gd")
const SettingsCard := preload("res://scripts/settings_panel.gd")
const Brush := preload("res://scripts/brush_ui.gd")
const MENU := "res://scenes/main_menu.tscn"
const LOADING_HOLD_SECONDS := 0.8
# Where the percentage stands when the file is loaded and when the scene is built.
const FILE_SHARE := 0.15
const BUILD_SHARE := 0.9
var veil: ColorRect
var card: Control
var mouse_before := Input.MOUSE_MODE_VISIBLE
var loading: ColorRect
var percent: Label
# The hiding mic, shared by every scene: GameShell.mic.
var mic: Node

func _ready() -> void:
	layer = 90
	preload("res://scripts/horror_type.gd").prepare()
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.apply_volume(Settings.read("volume"))
	mic = preload("res://scripts/mic_input.gd").new()
	mic.name = "Mic"
	add_child(mic)
	if not OS.get_cmdline_args().has("--script"):
		Settings.apply_fullscreen(Settings.read("fullscreen"))

func opened() -> bool:
	return veil != null

# Scenes close their own panels on Escape and mark it handled, so it only gets here when nothing else wanted it.
# _unhandled_input, not _unhandled_key_input: the latter runs before scenes' _unhandled_input and would beat them.
func _unhandled_input(event: InputEvent) -> void:
	if loading != null or not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_ESCAPE:
		return
	if not opened():
		if get_tree().current_scene == null or get_tree().current_scene.scene_file_path == MENU:
			return
		open()
	elif card.name == "PauseCard":
		close()
	else:
		show_pause()
	get_viewport().set_input_as_handled()

func open() -> void:
	mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	veil = ColorRect.new()
	veil.color = Color(0, 0, 0, 0.45)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	show_pause()

func show_pause() -> void:
	var page := Control.new()
	page.name = "PauseCard"
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	var title := Brush.title("TẠM DỪNG", 96)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var underline := Brush.underline(480)
	underline.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(underline)
	var gap := Control.new()
	gap.custom_minimum_size.y = 28
	column.add_child(gap)
	var buttons: Array[Button] = []
	for entry: Array in [["TIẾP TỤC", close], ["CÀI ĐẶT", show_settings], ["THOÁT GAME", get_tree().quit], ["VỀ MÀN HÌNH CHÍNH", _leave]]:
		buttons.append(Brush.button(column, entry[0], entry[1], Vector2(540, 64), 32))
	page.add_child(_escape_hint())
	_place(page, Control.PRESET_FULL_RECT)
	buttons[0].grab_focus()

func show_settings() -> void:
	var settings: PanelContainer = SettingsCard.new()
	_place(settings, Control.PRESET_CENTER)
	settings.setup()
	settings.closed.connect(show_pause)

# [ESC] Quay lại, bottom left.
func _escape_hint() -> Control:
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override("separation", 14)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 48
	hint.offset_top = -80
	hint.offset_bottom = -40
	var key := PanelContainer.new()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0, 0, 0, 0.35)
	frame.border_color = Brush.PAPER
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(6)
	frame.content_margin_left = 10
	frame.content_margin_right = 10
	frame.content_margin_top = 2
	frame.content_margin_bottom = 2
	key.add_theme_stylebox_override("panel", frame)
	var esc := Label.new()
	esc.text = "ESC"
	esc.add_theme_font_size_override("font_size", 18)
	esc.add_theme_color_override("font_color", Brush.PAPER)
	key.add_child(esc)
	hint.add_child(key)
	hint.add_child(Brush.label("Quay lại", 24))
	return hint

func _place(page: Control, preset: Control.LayoutPreset) -> void:
	if card != null:
		# Detach first so the new card keeps its name (Escape reads it) instead of being renamed.
		veil.remove_child(card)
		card.queue_free()
	card = page
	veil.add_child(page)
	page.set_anchors_and_offsets_preset(preset)
	page.grow_horizontal = Control.GROW_DIRECTION_BOTH
	page.grow_vertical = Control.GROW_DIRECTION_BOTH

func close() -> void:
	veil.queue_free()
	veil = null
	card = null
	get_tree().paused = false
	Input.mouse_mode = mouse_before

func _leave() -> void:
	mouse_before = Input.MOUSE_MODE_VISIBLE
	close()
	for meta in Progress.METAS:
		if get_tree().has_meta(meta):
			get_tree().remove_meta(meta)
	get_tree().change_scene_to_file(MENU)

# The file loads on a thread (0-15%). A scene that builds in steps reports through report_build
# (15-90%) and emits `built`; any other scene's _ready holds the screen still until it returns.
func change_scene(path: String) -> void:
	if loading != null:
		return
	_show_loading()
	var error := ResourceLoader.load_threaded_request(path)
	if error != OK:
		push_error("Không load được %s (lỗi %d)" % [path, error])
		_hide_loading()
		return
	var progress := []
	while ResourceLoader.load_threaded_get_status(path, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_show_percent(progress[0] * FILE_SHARE)
		await get_tree().process_frame
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null:
		push_error("Không load được %s" % path)
		_hide_loading()
		return
	_show_percent(FILE_SHARE)
	# Two frames so the number is drawn before the new scene's _ready blocks the main thread.
	await get_tree().process_frame
	await get_tree().process_frame
	# Paused while it builds and during the hold, so its story, audio and _process wait behind the screen.
	get_tree().paused = true
	get_tree().change_scene_to_packed(scene)
	await get_tree().scene_changed
	var current := get_tree().current_scene
	if current.get("building"):
		await current.built
	_show_percent(BUILD_SHARE)
	# The first frames compile shaders and can take seconds, so finish them behind the screen.
	await get_tree().process_frame
	await get_tree().process_frame
	_show_percent(1.0)
	await get_tree().create_timer(LOADING_HOLD_SECONDS).timeout
	get_tree().paused = false
	_hide_loading()

# Scenes that build in steps call this between steps with how far they are (0-1). True while the
# loading screen is up: the caller should then await a frame so the screen can draw.
func report_build(fraction: float) -> bool:
	if loading == null:
		return false
	_show_percent(lerpf(FILE_SHARE, BUILD_SHARE, fraction))
	return true

func _show_percent(fraction: float) -> void:
	percent.text = "%d%%" % int(fraction * 100.0)

func _show_loading() -> void:
	loading = ColorRect.new()
	loading.color = Color.BLACK
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(loading)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)
	column.add_child(_title("Đang tải màn chơi...", 56))
	percent = _title("0%", 36)
	column.add_child(percent)

# Same cream lettering as the pause and settings titles (brush_ui.gd).
func _title(content: String, size_px: int) -> Label:
	var label := Label.new()
	label.text = content
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", Brush.CREAM)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	preload("res://scripts/horror_type.gd").title(label)
	return label

func _hide_loading() -> void:
	loading.queue_free()
	loading = null
	percent = null
