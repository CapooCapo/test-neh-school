extends RefCounted
# The school day's panels (Ngày 2) in the game's own look, the one the nights, the town and the
# dialogue boxes use: near-black panels with a thin teal-grey edge (visual_novel_dialogue.gd,
# school_progression.gd), cream lettering in Grenze (the project theme), teal for what is
# chosen, the key panel's yellow for keys and marks. Shared by day_hud.gd, day_card.gd,
# class_quiz.gd, circuit_puzzle.gd and loading_screen.gd; names are kept from an earlier
# notebook look (PAPER is the panel, INK its lettering, BLUE the accent).
const PAPER := Color(0.025, 0.04, 0.05, 0.97)
const PAPER_EDGE := Color(0.26, 0.35, 0.36)
const INK := Color(0.93, 0.91, 0.85)
const INK_SOFT := Color(0.59, 0.64, 0.64)
const RULE := Color(0.77, 0.84, 0.81, 0.14)
const MARGIN := Color(0.77, 0.84, 0.81, 0.2)
const NAVY := Color(0.018, 0.028, 0.033)
const BLUE := Color(0.46, 0.76, 0.76)
const SKY := Color(0.77, 0.84, 0.81)
const MARKER := Color(1.0, 0.86, 0.48, 0.14)
const STICKY := Color(1.0, 0.86, 0.48)
const BOARD := Color(0.025, 0.04, 0.05, 0.97)
const BOARD_LIGHT := Color(0.06, 0.09, 0.1)
const WOOD := Color(0.26, 0.35, 0.36)
const CHALK := Color(0.93, 0.91, 0.85)
const CHALK_YELLOW := Color(1.0, 0.86, 0.48)
const CHALK_GREEN := Color(0.52, 0.79, 0.64)
const CHALK_RED := Color(0.95, 0.45, 0.35)
const GOOD := Color(0.52, 0.79, 0.64)
const BAD := Color(0.95, 0.45, 0.35)
const FONT_PATH := "res://assets/fonts/Grenze-Variable.ttf"
# Signs in the world (day_props.gd plaques) keep a plain rounded face.
const SIGN_FONT_PATH := "res://assets/fonts/Quicksand-Variable.ttf"

static var _fonts := {}

# Grenze, the game's reading face, at a weight (300-700).
static func font(weight := 600) -> Font:
	return _variation(FONT_PATH, weight)

static func sign_font(weight := 700) -> Font:
	return _variation(SIGN_FONT_PATH, weight)

static func _variation(path: String, weight: int) -> Font:
	var key := "%s:%d" % [path, weight]
	if not _fonts.has(key):
		var variation := FontVariation.new()
		variation.base_font = load(path)
		variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = variation
	return _fonts[key]

static func box(colour: Color, border := Color.TRANSPARENT, width := 0, radius := 8, margin := Vector4(18, 14, 18, 14)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin.x
	style.content_margin_top = margin.y
	style.content_margin_right = margin.z
	style.content_margin_bottom = margin.w
	style.anti_aliasing = true
	return style

# A panel as the story's choice panel and the dialogue box draw it.
static func paper_box(margin := Vector4(26, 22, 26, 20)) -> StyleBoxFlat:
	return box(PAPER, PAPER_EDGE, 1, 4, margin)

static func board_box(margin := Vector4(26, 20, 26, 18)) -> StyleBoxFlat:
	return box(BOARD, PAPER_EDGE, 1, 4, margin)

static func label(size_px: int, colour: Color, weight := 600, wrap := true) -> Label:
	var text := Label.new()
	if wrap:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_override("font", font(weight))
	text.add_theme_font_size_override("font_size", size_px)
	text.add_theme_color_override("font_color", colour)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return text

# A button as the dialogue box's choices (visual_novel_dialogue.gd): dark, a thin edge that
# turns teal under the mouse. `look` is kept from the notebook days; "tile" is the small one.
static func style_button(button: Button, look: String, size_px := 17) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", font(500))
	button.add_theme_font_size_override("font_size", size_px)
	var pad := Vector4(6, 4, 6, 4) if look == "tile" else Vector4(12, 8, 12, 8)
	var states := {
		"normal": box(Color(0.022, 0.035, 0.041, 0.96), PAPER_EDGE, 1, 4, pad),
		"hover": box(Color(0.09, 0.14, 0.15, 0.99), BLUE, 1, 4, pad),
		"pressed": box(Color(0.07, 0.12, 0.13, 0.99), STICKY, 1, 4, pad),
		"disabled": box(Color(0.022, 0.035, 0.041, 0.6), Color(PAPER_EDGE, 0.4), 1, 4, pad)}
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(key, INK)
	button.add_theme_color_override("font_disabled_color", Color(INK, 0.4))
	for state in states:
		button.add_theme_stylebox_override(state, states[state])
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

# A small round badge with a number or letter, for options and answers.
static func badge(text: String, fill: Color, colour: Color, size_px := 15) -> Label:
	var tag := label(size_px, colour, 700, false)
	tag.text = text
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.custom_minimum_size = Vector2(28, 28)
	tag.add_theme_stylebox_override("normal", box(fill, Color.TRANSPARENT, 0, 4, Vector4.ZERO))
	return tag

# Plain panels under their old names (they used to draw ruled paper, graph paper and a chalk tray).
class Notebook extends PanelContainer:
	var line_gap := 30.0
	var top := 62.0

# The lab's worksheet keeps a faint grid to draw the circuit on.
class GraphPaper extends PanelContainer:
	func _ready() -> void:
		resized.connect(queue_redraw)
	func _draw() -> void:
		var step := 16.0
		var x := 8.0
		while x < size.x - 6:
			draw_line(Vector2(x, 6), Vector2(x, size.y - 6), Color(SKY, 0.035 if int(x / step) % 5 else 0.07), 1.0)
			x += step
		var y := 8.0
		while y < size.y - 6:
			draw_line(Vector2(6, y), Vector2(size.x - 6, y), Color(SKY, 0.035 if int(y / step) % 5 else 0.07), 1.0)
			y += step

class ChalkBoard extends PanelContainer:
	pass
