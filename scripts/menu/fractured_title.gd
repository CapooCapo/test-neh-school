extends Control
# The menu's title in glass (fractured_title.gdshader): the words are drawn once into a small
# viewport, and the shader cuts that picture into shards. The shards come together when the menu
# opens, part a little under the mouse, and fly apart and settle back when the title is clicked.
const SHADER := preload("res://assets/materials/fractured_title.gdshader")
const FONT := preload("res://assets/fonts/Quicksand-Variable.ttf")
const PAD := Vector2(36, 18)
const CHIME := "res://assets/audio/coaster/memory_glass.ogg"
var view: SubViewport
var face: TextureRect
var skin: ShaderMaterial
var hover := 0.0
var hover_goal := 0.0
var chime: AudioStreamPlayer
var breaking: Tween

func build(words: String, size_px: int) -> void:
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	font.spacing_glyph = 2
	var ink := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
	var size_of := Vector2i((ink + PAD * 2.0).ceil())
	view = SubViewport.new()
	view.transparent_bg = true
	view.size = size_of
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", Color.WHITE)
	# A soft indigo edge so pale letters still read against a bright sky.
	label.add_theme_color_override("font_outline_color", Color(0.17, 0.12, 0.4, 0.55))
	label.add_theme_constant_override("outline_size", 14)
	label.position = PAD
	view.add_child(label)
	skin = ShaderMaterial.new()
	skin.shader = SHADER
	skin.set_shader_parameter("reveal", 0.0)
	skin.set_shader_parameter("cells", Vector2(words.length() * 1.4, 3.0))
	face = TextureRect.new()
	face.texture = view.get_texture()
	face.material = skin
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(face)
	custom_minimum_size = Vector2(size_of)
	size = Vector2(size_of)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: hover_goal = 1.0)
	mouse_exited.connect(func() -> void: hover_goal = 0.0)
	chime = AudioStreamPlayer.new()
	chime.stream = load(CHIME)
	chime.volume_db = -12
	add_child(chime)

# The shards gather from the left.
func appear(seconds := 2.4) -> void:
	skin.set_shader_parameter("reveal", 0.0)
	create_tween().tween_method(func(v: float) -> void: skin.set_shader_parameter("reveal", v), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE)

func shatter() -> void:
	if breaking != null and breaking.is_running():
		return
	chime.pitch_scale = 0.75
	chime.play()
	breaking = create_tween()
	var set_it := func(v: float) -> void: skin.set_shader_parameter("shatter", v)
	breaking.tween_method(set_it, 0.0, 0.55, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	breaking.tween_interval(0.12)
	breaking.tween_method(set_it, 0.55, 0.0, 1.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	breaking.tween_callback(func() -> void:
		chime.pitch_scale = 1.5
		chime.play())

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		shatter()
		accept_event()

func _process(delta: float) -> void:
	hover = move_toward(hover, hover_goal, delta * 2.5)
	skin.set_shader_parameter("hover", smoothstep(0.0, 1.0, hover))
