extends Control
# Small top-right box listing the keys of the current scene. K hides or shows it.

# Static so the K choice carries over when the scene changes.
static var shown := true

var keys: Array = []

func setup(key_list: Array) -> void:
	keys = key_list
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_K:
		shown = not shown
		queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var line := 18.0
	var width := 220.0
	if not shown:
		return
	var rows := keys
	var height := rows.size() * line + 14
	# Vertically centred on the right edge, clear of the clock and goal text at the top.
	var box := Rect2(size.x - width - 20, (size.y - height) * 0.5, width, height)
	draw_rect(box, Color(0.025, 0.045, 0.05, 0.62))
	draw_rect(box, Color(0.77, 0.84, 0.81, 0.20), false, 1.0)
	for i in rows.size():
		var y := box.position.y + 20 + i * line
		draw_string(font, Vector2(box.position.x + 10, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.86, 0.48))
		draw_string(font, Vector2(box.position.x + 72, y), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.77, 0.84, 0.81))
