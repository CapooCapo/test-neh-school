extends RefCounted
# The brush-stroke look shared by the pause menu (game_shell.gd) and the settings card
# (settings_panel.gd): NEH SCHOOL's lettering, paint strokes for buttons, ▶ beside the chosen one.
const Type := preload("res://scripts/horror_type.gd")
const BRUSH := preload("res://assets/materials/brush_stroke.gdshader")
# The warm cream of the town's place-and-time banner (town_hud.gd): titles, underlines, the chosen stroke.
const CREAM := Color(0.98, 0.95, 0.86)
# Lettering on a cream stroke, where the paper-coloured text would vanish.
const ON_CREAM := Color(0.12, 0.1, 0.09)
const ASH := Color(0.2, 0.19, 0.19, 0.95)
const PAPER := Color(0.92, 0.89, 0.82)
const ARROW_WIDTH := 44.0

# Cream shivering title.
static func title(content: String, size_px: int) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", CREAM)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	Type.title(label)
	# At title sizes the font's horn on Ư/Ơ touches the next letter (Ừ reads as Ù); a little air fixes it.
	var spaced := FontVariation.new()
	spaced.base_font = Type.TITLE
	spaced.spacing_glyph = int(size_px / 12.0)
	label.add_theme_font_override("font", spaced)
	return label

# Plain (still) lettering in the same face, for names of things.
static func label(content: String, size_px: int) -> Label:
	var text := Label.new()
	text.text = content
	text.add_theme_font_override("font", Type.TITLE)
	text.add_theme_font_size_override("font_size", size_px)
	text.add_theme_color_override("font_color", PAPER)
	return text

# A ragged paint stroke in `color` (brush_stroke.gdshader), its own shape each time.
static func stroke(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = BRUSH
	paint.set_shader_parameter("seed", randf() * 100.0)
	rect.material = paint
	return rect

static func underline(width: float) -> ColorRect:
	var line := stroke(CREAM)
	line.custom_minimum_size = Vector2(width, 14)
	# Its own width, not the container's.
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return line

# Puts a grey stroke behind `control` that turns `accent` (cream unless given) while it has focus or the mouse.
static func paint_behind(control: Control, accent := CREAM) -> ColorRect:
	var rect := stroke(ASH)
	rect.show_behind_parent = true
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.add_child(rect)
	# Empty boxes keep the stroke the only thing drawn; the margins keep text off its ragged ends.
	var bare := StyleBoxEmpty.new()
	bare.content_margin_left = 16
	bare.content_margin_right = 16
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		control.add_theme_stylebox_override(state, bare)
	control.mouse_entered.connect(control.grab_focus)
	# A light stroke needs dark lettering while it shows.
	if accent.get_luminance() > 0.5:
		for state in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			control.add_theme_color_override(state, ON_CREAM)
	control.focus_entered.connect(func() -> void: rect.color = accent)
	control.focus_exited.connect(func() -> void: rect.color = ASH)
	return rect

# A stroke button in a row of its own, ▶ showing beside it while it is the chosen one.
static func button(parent: Container, content: String, press: Callable, size: Vector2, font_px: int, accent := CREAM) -> Button:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	var arrow := Label.new()
	arrow.text = "▶"
	arrow.custom_minimum_size.x = ARROW_WIDTH
	arrow.add_theme_font_size_override("font_size", int(font_px * 0.9))
	arrow.add_theme_color_override("font_color", PAPER)
	arrow.modulate.a = 0.0
	row.add_child(arrow)
	var push := Button.new()
	push.text = content
	push.custom_minimum_size = size
	push.add_theme_font_override("font", Type.TITLE)
	push.add_theme_font_size_override("font_size", font_px)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		push.add_theme_color_override(state, PAPER)
	paint_behind(push, accent)
	push.focus_entered.connect(func() -> void: arrow.modulate.a = 1.0)
	push.focus_exited.connect(func() -> void: arrow.modulate.a = 0.0)
	push.pressed.connect(press)
	row.add_child(push)
	# Same width as the arrow on the right, so the button sits in the middle.
	var balance := Control.new()
	balance.custom_minimum_size.x = ARROW_WIDTH
	row.add_child(balance)
	return push
