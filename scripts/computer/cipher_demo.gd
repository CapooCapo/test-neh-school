extends Control
# The Cipher app on its own, without the computer desktop or the story: for showing it and for
# testing it. Esc quits.
const AppCipher := preload("res://scripts/computer/app_cipher.gd")
var app: Control

func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(0.09, 0.1, 0.13)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	app = AppCipher.new()
	app.size = Vector2(560, 480)
	app.position = ((get_viewport_rect().size - app.size) * 0.5).floor()
	add_child(app)
	app.exit_requested.connect(get_tree().quit)
	var hint := Label.new()
	hint.text = "← → / A D / lăn chuột · đổi số bước      H · gợi ý      Esc · thoát"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.8, 0.82, 0.86))
	hint.position = app.position + Vector2(0, app.size.y + 14)
	add_child(hint)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	app.take_focus()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().quit()
