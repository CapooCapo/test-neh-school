extends Control
# The caro table with Bảy Rô: a 2D board over the darkened street, his words on the right.
# Only drawing and input live here; the game itself is CaroMatch (caro_match.gd), which asks
# the AI gateway (caro_ai.gd) for his choice and words and falls back to written lines.
const Rules := preload("res://scripts/caro/caro_rules.gd")
const People := preload("res://scripts/caro/caro_people.gd")
const CaroMatch := preload("res://scripts/caro/caro_match.gd")
const DebugPanel := preload("res://scripts/caro/caro_debug_panel.gd")
const PANEL_WIDTH := 340.0
const BOARD_PIXELS := 600.0
const CELL_PIXELS := BOARD_PIXELS / Rules.SIZE
const PAPER := Color(0.93, 0.89, 0.78)
const GRID := Color(0.45, 0.40, 0.32)
const CROSS := Color(0.78, 0.16, 0.12)
const RING := Color(0.13, 0.27, 0.62)
const LAST := Color(0.95, 0.80, 0.25, 0.45)
const WIN_LINE := Color(0.30, 0.85, 0.45, 0.45)
var world: Node3D
var story: Node
var caro: Node
var debug_panel: Control
var reveal_line := 0
var board: Control
var title: Label
var says: Label
var status: Label
var source: Label
var buttons: HBoxContainer

func setup(town: Node3D, owner_story: Node) -> void:
	world = town
	story = owner_story
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	caro = CaroMatch.new()
	add_child(caro)
	caro.changed.connect(board.queue_redraw)
	caro.placed.connect(func(_cell: int): world.street_click())
	caro.said.connect(func(line: String): says.text = line)
	caro.status_changed.connect(func(text: String): status.text = text)
	caro.over.connect(_over)
	caro.setup(story.gear)
	caro.ai.traced.connect(func(trace: Dictionary): source.text = "Bảy Rô · AI" if trace.status == "ai" else "Bảy Rô · offline")
	if OS.is_debug_build():
		debug_panel = DebugPanel.new()
		debug_panel.visible = false
		add_child(debug_panel)
		debug_panel.setup(caro)
	new_game()

func _input(event: InputEvent) -> void:
	if debug_panel != null and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		debug_panel.visible = not debug_panel.visible
		get_viewport().set_input_as_handled()

func _label(size_px: int, color: Color, parent: Control) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 5)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(text: String, press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 16)
	button.custom_minimum_size.y = 40
	button.pressed.connect(press)
	buttons.add_child(button)
	return button

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.03, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	board = Control.new()
	board.size = Vector2.ONE * BOARD_PIXELS
	board.position = Vector2((1280.0 - PANEL_WIDTH - BOARD_PIXELS) * 0.5, (720.0 - BOARD_PIXELS) * 0.5)
	board.draw.connect(_draw_board)
	board.gui_input.connect(_board_input)
	add_child(board)
	var side := VBoxContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -330
	side.offset_right = -24
	side.offset_top = 24
	side.offset_bottom = -24
	side.add_theme_constant_override("separation", 10)
	add_child(side)
	title = _label(26, Color(1.0, 0.86, 0.5), side)
	source = _label(13, Color(0.7, 0.7, 0.7), side)
	says = _label(19, Color(0.96, 0.94, 0.88), side)
	says.size_flags_vertical = Control.SIZE_EXPAND_FILL
	status = _label(17, Color(0.82, 0.9, 0.82), side)
	buttons = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	side.add_child(buttons)

func _set_buttons(list: Array) -> void:
	for child in buttons.get_children():
		child.queue_free()
	for entry in list:
		_button(entry[0], entry[1])

func new_game() -> void:
	title.text = People.BARO.name
	_set_buttons([["Đầu hàng", resign]])
	caro.new_game()

func resign() -> void:
	caro.resign()

# --- Board ------------------------------------------------------------------------------------

func _draw_board() -> void:
	board.draw_rect(Rect2(Vector2.ZERO, board.size), PAPER)
	for i in range(Rules.SIZE + 1):
		var at := i * CELL_PIXELS
		board.draw_line(Vector2(at, 0), Vector2(at, BOARD_PIXELS), GRID, 1.0)
		board.draw_line(Vector2(0, at), Vector2(BOARD_PIXELS, at), GRID, 1.0)
	for cell in caro.win_cells:
		board.draw_rect(_cell_rect(cell), WIN_LINE)
	if caro.last_cell >= 0:
		board.draw_rect(_cell_rect(caro.last_cell), LAST)
	for cell in caro.game.history:
		var rect := _cell_rect(cell).grow(-CELL_PIXELS * 0.2)
		if caro.game.board[cell] > 0:
			board.draw_line(rect.position, rect.end, CROSS, 3.0, true)
			board.draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), CROSS, 3.0, true)
		else:
			board.draw_arc(rect.get_center(), rect.size.x * 0.5, 0.0, TAU, 32, RING, 3.0, true)

func _cell_rect(cell: int) -> Rect2:
	return Rect2(Vector2(cell % Rules.SIZE, cell / Rules.SIZE) * CELL_PIXELS, Vector2.ONE * CELL_PIXELS)

func cell_at(point: Vector2) -> int:
	var col := int(point.x / CELL_PIXELS)
	var row := int(point.y / CELL_PIXELS)
	return Rules.cell_of(row, col) if point.x >= 0 and point.y >= 0 and Rules.inside(row, col) else -1

func cell_centre(cell: int) -> Vector2:
	return board.global_position + _cell_rect(cell).get_center()

func _board_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		caro.player_plays(cell_at(event.position))


func _over(result: String) -> void:
	match result:
		"win":
			status.text = "Cậu thắng!"
			_set_buttons([["Nghe Bảy Rô kể", reveal_next]])
		"lose":
			status.text = "Thua rồi."
			_set_buttons([["Chơi lại", new_game], ["Rời bàn", story.close]])
		_:
			status.text = "Hòa, bàn kín rồi."
			_set_buttons([["Chơi lại", new_game], ["Rời bàn", story.close]])
	story.pay(0)
	story.caro_finished()

# Story text after a win; written, never generated.
func reveal_next() -> void:
	if reveal_line < People.REVEAL.size():
		title.text = People.REVEAL[reveal_line][0]
		says.text = People.REVEAL[reveal_line][1]
		reveal_line += 1
	if reveal_line >= People.REVEAL.size():
		_set_buttons([["Rời bàn", story.close]])
	else:
		_set_buttons([["Tiếp", reveal_next]])
