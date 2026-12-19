extends Control
# First screen of the game: carry on, start over, pick a chapter, change settings.
const Progress := preload("res://scripts/game_progress.gd")
const SettingsCard := preload("res://scripts/settings_panel.gd")
const Gear := preload("res://scripts/night_gear.gd")
const Brush := preload("res://scripts/brush_ui.gd")
const Cloud := preload("res://scripts/online/neh_cloud.gd")
const OnlinePanel := preload("res://scripts/online/online_panel.gd")
const INK := Color(0.24, 0.18, 0.12)
# Detective look: a deep ink-blue title, the colour of a case file, over the sunlit classroom.
const TITLE_INK := Color(0.1, 0.2, 0.42)
var column: VBoxContainer
var settings_card: PanelContainer
var online_cloud: Node
var online_panel: Control
var music: AudioStreamPlayer

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--server"):
		get_tree().change_scene_to_file.call_deferred("res://scenes/server_boot.tscn")
		set_process(false)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Bí Ẩn Trường Học")
	add_child(preload("res://scripts/menu_scene.gd").new())
	# A pale paper wash only on the side the buttons sit on, so the bright room stays in view.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.98, 0.95, 0.88, 0.82))
	ramp.set_color(1, Color(0.98, 0.95, 0.88, 0))
	var fill := GradientTexture2D.new()
	fill.gradient = ramp
	var shade := TextureRect.new()
	shade.texture = fill
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 860
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	column = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 80
	column.offset_right = 620
	column.offset_top = 90
	column.offset_bottom = -40
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	music = AudioStreamPlayer.new()
	var loop: AudioStreamOggVorbis = load("res://assets/music/dark_ambience_gabovitch.ogg").duplicate()
	loop.loop = true
	music.stream = loop
	music.volume_db = -14
	add_child(music)
	if not OS.get_cmdline_args().has("--script"):
		music.play()
	show_main()
	# Testing a build: NEH-School -- --chapter home
	var asked := OS.get_cmdline_user_args()
	# Test only, never in the chapter list: Night 0 straight at the chained gate (-- --chapter gate).
	if asked.size() == 2 and asked[0] == "--chapter" and asked[1] == "gate":
		get_tree().set_meta("chapter_gate", true)
		Progress.enter.call_deferred(get_tree(), Progress.index_of("night0"))
	elif asked.size() == 2 and asked[0] == "--chapter" and Progress.index_of(asked[1]) >= 0:
		Progress.enter.call_deferred(get_tree(), Progress.index_of(asked[1]))

func _clear() -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	if settings_card != null:
		settings_card.queue_free()
		settings_card = null

func _title(content: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(1, 0.98, 0.92))
	label.add_theme_constant_override("outline_size", 6)
	if size_px >= 40:
		# The title face without horror_type's shiver shader: a mystery, not a haunting.
		const HorrorType := preload("res://scripts/horror_type.gd")
		label.add_theme_font_override("font", HorrorType.TITLE)
		label.add_theme_constant_override("line_spacing", HorrorType.LINE_GAP)
	column.add_child(label)
	return label

# The pause menu's paint-stroke buttons (brush_ui.gd), lit ink blue instead of red. Compact ones
# keep the long chapter list on screen.
func _button(content: String, press: Callable, enabled := true, compact := false) -> Button:
	var size := Vector2(452, 42) if compact else Vector2(452, 54)
	var button := Brush.button(column, content.to_upper(), press, size, 18 if compact else 26, TITLE_INK)
	# A long chapter name ends in "…" rather than stretching the stroke over the blackboard.
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.tooltip_text = content
	if not enabled:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		# No hover either: the stroke stays grey and no ▶ shows on a locked entry.
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.get_parent().modulate.a = 0.45
	return button

func show_main() -> void:
	_clear()
	_title("BÍ ẨN TRƯỜNG HỌC", 64, TITLE_INK)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 64
	column.add_child(spacer)
	var latest: int = Progress.latest()
	if latest >= 0:
		_button("Tiếp tục · " + Progress.CHAPTERS[latest].title, Progress.enter.bind(get_tree(), latest))
	_button("Chơi đơn", show_singleplayer)
	_button("Chơi mạng", show_multiplayer)
	_button("Cửa hàng", show_shop)
	_button("Cài đặt", show_settings)
	_button("Thoát", get_tree().quit)

func show_singleplayer() -> void:
	_clear()
	_title("Chơi đơn", 44, TITLE_INK)
	_button("Chơi mới", _ask_new_game)
	_button("Chọn chương", show_chapters)
	_button("Quay lại", show_main)

# "Chơi mạng": rooms lobby on the online backend (scripts/online/neh_cloud.gd, AWS serverless).
func show_multiplayer() -> void:
	_open_online("lobby")

# "Cửa hàng": cloud shop wired to the same account + wallet.
func show_shop() -> void:
	_open_online("shop")

func _open_online(mode: String) -> void:
	_clear()
	_title("Chơi mạng" if mode == "lobby" else "Cửa hàng", 44, TITLE_INK)
	_button("Quay lại", show_main)
	if online_cloud == null:
		online_cloud = Cloud.new()
		add_child(online_cloud)
	if online_panel != null and is_instance_valid(online_panel):
		online_panel.queue_free()
	online_panel = OnlinePanel.new()
	add_child(online_panel)
	online_panel.setup(mode, online_cloud)
	online_panel.closed.connect(func() -> void:
		if online_panel != null and is_instance_valid(online_panel):
			online_panel.queue_free()
		online_panel = null
		show_main()
	)

func _ask_new_game() -> void:
	if Progress.furthest() < 0:
		start_new_game()
		return
	_clear()
	_title("Chơi lại từ đầu?", 40, TITLE_INK)
	_title("Tiến trình, tiền và đồ đã mua sẽ bị xóa.", 18, INK)
	_button("Xóa và chơi mới", start_new_game)
	_button("Thôi", show_singleplayer)

func start_new_game() -> void:
	Progress.wipe()
	Gear.write(Gear.fresh())
	Progress.enter(get_tree(), 0)

func show_chapters() -> void:
	_clear()
	_title("Chọn chương", 44, TITLE_INK)
	for i in range(Progress.CHAPTERS.size()):
		var chapter: Dictionary = Progress.CHAPTERS[i]
		var open: bool = Progress.unlocked(i)
		_button("%s · %s" % [chapter.title, chapter.text] if open else "Chưa mở khóa", Progress.enter.bind(get_tree(), i), open, true)
	# Night 1 is the co-op night: the same chapter has a lobby to invite friends on the game server.
	_button("Chơi mạng · Đêm 1 (sảnh chờ)", show_multiplayer, true, true)
	_button("Quay lại", show_singleplayer)

func show_settings() -> void:
	_clear()
	# Centred on screen, as in the pause menu, so it can shrink to fit (settings_panel.gd).
	settings_card = SettingsCard.new()
	add_child(settings_card)
	settings_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	settings_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	settings_card.setup()
	settings_card.closed.connect(show_main)
