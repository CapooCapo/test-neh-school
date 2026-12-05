extends Control
# First screen of the game, Dream School: the meadow dream behind (menu/dream_backdrop.gd), the
# title in glass, and the menu in soft glass buttons: carry on, start over, pick a chapter, the
# shop (not open yet), settings. Bottom right, the view and the sky can be changed; bubbles and
# fish in the scene can be clicked.
const Progress := preload("res://scripts/game_progress.gd")
const SettingsCard := preload("res://scripts/settings_panel.gd")
const Gear := preload("res://scripts/night_gear.gd")
const Backdrop := preload("res://scripts/menu/dream_backdrop.gd")
const Title := preload("res://scripts/menu/fractured_title.gd")
const FONT := preload("res://assets/fonts/Quicksand-Variable.ttf")
const CHIME := "res://assets/audio/coaster/memory_glass.ogg"
# Which sky the player last picked.
static var save_path := "user://menu.cfg"
const INK := Color(1, 1, 1)
const SOFT := Color(0.9, 0.88, 1.0, 0.82)
const EDGE := Color(0.14, 0.1, 0.34, 0.5)
const TOP := 268.0
# The notes the buttons ring when the mouse passes over them (a pentatonic scale).
const NOTES := [1.0, 1.125, 1.25, 1.5, 1.68, 2.0, 2.25]
const SKY_COLOURS := {"day": [Color("#7fb8ff"), Color("#eef6ff")], "glow": [Color("#1d2350"), Color("#f6e7b8")],
	"dusk": [Color("#ff9a8b"), Color("#a18cd1")], "stars": [Color("#0b1033"), Color("#7d8ef0")]}
var column: VBoxContainer
var backdrop: Node3D
var title: Control
var subtitle: Label
var dock: VBoxContainer
var shot_label: Label
var sky_buttons := {}
var hint: Label
var toast: Label
var toast_tween: Tween
var chime: AudioStreamPlayer
var page := "main"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = dream_theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("Dream School")
	backdrop = Backdrop.new()
	add_child(backdrop)
	backdrop.set_sky(_saved_sky())
	backdrop.popped.connect(_on_popped)
	backdrop.shot_changed.connect(func(_i: int) -> void: _show_shot())
	_shade()
	title = Title.new()
	add_child(title)
	title.build("DREAM SCHOOL", 92)
	title.position = Vector2(46, 58)
	title.appear()
	subtitle = Label.new()
	subtitle.text = "Ngôi trường trong giấc mơ"
	subtitle.position = Vector2(84, 186)
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", SOFT)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(subtitle)
	column = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = 80
	column.offset_right = 470
	column.offset_top = TOP
	column.offset_bottom = -40
	column.add_theme_constant_override("separation", 12)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_dock()
	hint = _corner_label("Bấm vào bong bóng hoặc cá đang bơi", Control.PRESET_BOTTOM_LEFT, Vector2(84, -44))
	toast = _corner_label("", Control.PRESET_CENTER_BOTTOM, Vector2(0, -96))
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size", 20)
	toast.modulate.a = 0.0
	chime = AudioStreamPlayer.new()
	chime.stream = load(CHIME)
	chime.volume_db = -26
	chime.max_polyphony = 3
	add_child(chime)
	show_main()
	# Testing a build: NEH-School -- --chapter home
	var asked := OS.get_cmdline_user_args()
	if asked.size() == 2 and asked[0] == "--chapter" and Progress.index_of(asked[1]) >= 0:
		Progress.enter.call_deferred(get_tree(), Progress.index_of(asked[1]))

# --- look ---------------------------------------------------------------------------------------

static func weight(wght: int) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): wght}
	return font

static func glass(fill: Color, border: Color, radius := 22, glow := 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	box.anti_aliasing = true
	if glow > 0.0:
		box.shadow_color = Color(0.75, 0.6, 1.0, glow)
		box.shadow_size = 14
	return box

static func dream_theme() -> Theme:
	var look := Theme.new()
	look.default_font = weight(600)
	look.default_font_size = 20
	look.set_stylebox("normal", "Button", glass(Color(0.16, 0.13, 0.36, 0.34), Color(1, 1, 1, 0.3)))
	look.set_stylebox("hover", "Button", glass(Color(0.42, 0.36, 0.72, 0.5), Color(1, 0.92, 1, 0.75), 22, 0.35))
	look.set_stylebox("pressed", "Button", glass(Color(0.62, 0.55, 0.92, 0.6), Color(1, 1, 1, 0.9), 22, 0.45))
	look.set_stylebox("focus", "Button", glass(Color(0, 0, 0, 0), Color(1, 0.92, 1, 0.75)))
	look.set_stylebox("disabled", "Button", glass(Color(0.1, 0.08, 0.2, 0.22), Color(1, 1, 1, 0.12)))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		look.set_color(state, "Button", INK)
	look.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.42))
	look.set_color("font_outline_color", "Button", EDGE)
	look.set_constant("outline_size", "Button", 4)
	look.set_color("font_color", "Label", INK)
	look.set_color("font_outline_color", "Label", EDGE)
	look.set_constant("outline_size", "Label", 4)
	look.set_stylebox("panel", "PanelContainer", glass(Color(0.1, 0.08, 0.26, 0.72), Color(1, 1, 1, 0.28), 26))
	look.set_stylebox("panel", "TooltipPanel", glass(Color(0.1, 0.08, 0.26, 0.9), Color(1, 1, 1, 0.3), 12))
	return look

# A lilac haze down the left, where the buttons are, so they read on a bright sky.
func _shade() -> void:
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.1, 0.07, 0.26, 0.62))
	ramp.set_color(1, Color(0.1, 0.07, 0.26, 0.0))
	ramp.add_point(0.55, Color(0.1, 0.07, 0.26, 0.3))
	var fill := GradientTexture2D.new()
	fill.gradient = ramp
	var shade := TextureRect.new()
	shade.texture = fill
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 760
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

func _corner_label(words: String, preset: int, offset: Vector2) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", SOFT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_KEEP_SIZE)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER_BOTTOM else Control.GROW_DIRECTION_END
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.position += offset
	return label

# Bottom right: which postcard of the dream, and which sky.
func _dock() -> void:
	dock = VBoxContainer.new()
	dock.add_theme_constant_override("separation", 10)
	dock.alignment = BoxContainer.ALIGNMENT_END
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)
	dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	dock.offset_left = -330
	dock.offset_top = -150
	dock.offset_right = -36
	dock.offset_bottom = -32
	var skies := HBoxContainer.new()
	skies.alignment = BoxContainer.ALIGNMENT_END
	skies.add_theme_constant_override("separation", 10)
	skies.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(skies)
	for id: String in Backdrop.SKY_ORDER:
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(44, 44)
		swatch.tooltip_text = backdrop.sky_name(id)
		swatch.focus_mode = Control.FOCUS_NONE
		var colours: Array = SKY_COLOURS[id]
		for state in ["normal", "hover", "pressed"]:
			var box := glass(colours[0], Color(1, 1, 1, 0.4 if state == "normal" else 0.95), 22, 0.0 if state == "normal" else 0.5)
			box.set_border_width_all(2 if state == "normal" else 3)
			box.bg_color = colours[0].lerp(colours[1], 0.35 if state == "normal" else 0.5)
			swatch.add_theme_stylebox_override(state, box)
		swatch.pressed.connect(_pick_sky.bind(id))
		swatch.mouse_entered.connect(_ring.bind(Backdrop.SKY_ORDER.find(id) + 2))
		skies.add_child(swatch)
		sky_buttons[id] = swatch
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(row)
	row.add_child(_arrow("‹", -1))
	shot_label = Label.new()
	shot_label.custom_minimum_size = Vector2(170, 0)
	shot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shot_label.add_theme_font_size_override("font_size", 18)
	row.add_child(shot_label)
	row.add_child(_arrow("›", 1))
	_show_shot()
	_show_sky()

func _arrow(glyph: String, step: int) -> Button:
	var arrow := Button.new()
	arrow.text = glyph
	arrow.custom_minimum_size = Vector2(44, 44)
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.add_theme_font_size_override("font_size", 26)
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = theme.get_stylebox(state, "Button").duplicate()
		box.content_margin_left = 0
		box.content_margin_right = 0
		box.content_margin_top = 0
		box.content_margin_bottom = 4
		arrow.add_theme_stylebox_override(state, box)
	arrow.pressed.connect(func() -> void: backdrop.next_shot(step))
	arrow.mouse_entered.connect(_ring.bind(3 + step))
	return arrow

func _show_shot() -> void:
	shot_label.text = "%s  ·  %d/%d" % [backdrop.shot_name(), backdrop.shot + 1, Backdrop.SHOTS.size()]

func _show_sky() -> void:
	for id: String in sky_buttons:
		var on: bool = id == backdrop.sky
		var swatch: Button = sky_buttons[id]
		swatch.scale = Vector2.ONE * (1.15 if on else 1.0)
		swatch.pivot_offset = swatch.custom_minimum_size * 0.5
		swatch.modulate = Color(1, 1, 1, 1.0 if on else 0.8)

func _pick_sky(id: String) -> void:
	backdrop.set_sky(id)
	_show_sky()
	_say(backdrop.sky_name(id))
	var file := ConfigFile.new()
	file.load(save_path)
	file.set_value("menu", "sky", id)
	file.save(save_path)

func _saved_sky() -> String:
	var file := ConfigFile.new()
	file.load(save_path)
	return str(file.get_value("menu", "sky", "day"))

func _ring(note: int) -> void:
	chime.pitch_scale = NOTES[clampi(note, 0, NOTES.size() - 1)]
	chime.play()

func _say(words: String) -> void:
	toast.text = words
	if toast_tween != null:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_property(toast, "modulate:a", 1.0, 0.25)
	toast_tween.tween_interval(1.8)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.8)

func _on_popped(_kind: String, _at: Vector2) -> void:
	if hint.modulate.a > 0.0:
		create_tween().tween_property(hint, "modulate:a", 0.0, 1.2)

# --- pages ----------------------------------------------------------------------------------------

func _clear() -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()

# The big title shows only on the first page; elsewhere the list has the room.
func _page(name_of: String) -> void:
	page = name_of
	var home := name_of == "main"
	var fade := create_tween().set_parallel()
	fade.tween_property(title, "modulate:a", 1.0 if home else 0.0, 0.35)
	fade.tween_property(subtitle, "modulate:a", 1.0 if home else 0.0, 0.35)
	fade.tween_property(column, "offset_top", TOP if home else 64.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	title.mouse_filter = Control.MOUSE_FILTER_STOP if home else Control.MOUSE_FILTER_IGNORE

func _heading(words: String, size_px := 34) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", weight(700))
	label.add_theme_font_size_override("font_size", size_px)
	column.add_child(label)
	return label

func _note(words: String) -> Label:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", SOFT)
	column.add_child(label)
	return label

func _button(content: String, press: Callable, enabled := true) -> Button:
	var button := Button.new()
	button.text = content
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 50)
	button.disabled = not enabled
	button.pressed.connect(press)
	var note: int = column.get_child_count() % NOTES.size()
	button.mouse_entered.connect(_lean.bind(button, true, note))
	button.mouse_exited.connect(_lean.bind(button, false, note))
	button.focus_entered.connect(_lean.bind(button, true, -1))
	button.focus_exited.connect(_lean.bind(button, false, -1))
	column.add_child(button)
	# Each one floats in a moment after the one above.
	button.modulate.a = 0.0
	var order := column.get_child_count()
	create_tween().tween_property(button, "modulate:a", 1.0, 0.35).set_delay(0.04 * order)
	return button

# The button under the mouse leans out a little and rings its note.
func _lean(button: Button, on: bool, note: int) -> void:
	if button.disabled:
		return
	button.pivot_offset = Vector2(0, button.size.y * 0.5)
	create_tween().tween_property(button, "scale", Vector2.ONE * (1.035 if on else 1.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if on and note >= 0:
		_ring(note)

func show_main() -> void:
	_clear()
	_page("main")
	var latest: int = Progress.latest()
	if latest >= 0:
		_button("Tiếp tục · " + Progress.CHAPTERS[latest].title, Progress.enter.bind(get_tree(), latest))
	_button("Chơi mới", _ask_new_game)
	_button("Chọn chương", show_chapters)
	_button("Cửa hàng", open_shop)
	_button("Cài đặt", show_settings)
	_button("Thoát", get_tree().quit)

# The shop is not built yet: the button is there, and says so.
func open_shop() -> void:
	_say("Cửa hàng sắp mở, hẹn bạn lần sau!")

func _ask_new_game() -> void:
	if Progress.furthest() < 0:
		start_new_game()
		return
	_clear()
	_page("ask")
	_heading("Chơi lại từ đầu?")
	_note("Tiến trình, tiền và đồ đã mua sẽ bị xóa.")
	_button("Xóa và chơi mới", start_new_game)
	_button("Thôi", show_main)

func start_new_game() -> void:
	Progress.wipe()
	Gear.write(Gear.fresh())
	Progress.enter(get_tree(), 0)

func show_chapters() -> void:
	_clear()
	_page("chapters")
	_heading("Chọn chương")
	for i in range(Progress.CHAPTERS.size()):
		var chapter: Dictionary = Progress.CHAPTERS[i]
		var open: bool = Progress.unlocked(i)
		var button := _button("%s · %s" % [chapter.title, chapter.text] if open else "Chưa mở khóa", Progress.enter.bind(get_tree(), i), open)
		button.custom_minimum_size.y = 44
		button.add_theme_font_size_override("font_size", 18)
	_button("Quay lại", show_main)

func show_settings() -> void:
	_clear()
	_page("settings")
	var card: PanelContainer = SettingsCard.new()
	column.add_child(card)
	card.setup(false)
	# The card's own look is the dark in-game one; here it wears the menu's glass.
	card.add_theme_stylebox_override("panel", glass(Color(0.1, 0.08, 0.26, 0.78), Color(1, 1, 1, 0.3), 26))
	var heading: Label = card.get_child(0).get_child(0)
	heading.add_theme_color_override("font_color", INK)
	heading.add_theme_font_override("font", weight(700))
	card.closed.connect(show_main)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE and page != "main":
		show_main()
		get_viewport().set_input_as_handled()
