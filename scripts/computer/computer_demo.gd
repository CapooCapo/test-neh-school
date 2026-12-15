extends Control
# Peter's computer on its own, without the house or the story: for showing it and for testing.
# E turns the computer back on after it is shut down; Esc while it is off quits.
const Computer := preload("res://scripts/computer/computer_os.gd")
var computer: Control
var hint: Label

func _ready() -> void:
	var black := ColorRect.new()
	black.color = Color(0.02, 0.02, 0.025)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	hint = Label.new()
	hint.text = "E · Bật máy      Esc · Thoát"
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color(0.8, 0.82, 0.86))
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(hint)
	computer = Computer.new()
	add_child(computer)
	computer.closed.connect(func(): hint.show())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_power_on.call_deferred()

func _power_on() -> void:
	hint.hide()
	computer.open()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or computer.is_open():
		return
	match event.keycode:
		KEY_E:
			_power_on()
		KEY_ESCAPE:
			get_tree().quit()
