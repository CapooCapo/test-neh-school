extends Control
# The "corrupted file" window. A glitched panel with one hole per torn piece and the pieces lying
# loose beside it. Drag a piece with the left mouse button; it only snaps when it is RELEASED close
# enough to its own hole (jigsaw_logic.gd try_snap). Cells that hold keyword letters are drawn as
# symbols like every other cell; when every piece a keyword touches is in place, its letters light
# up. When all keywords are lit the window emits solved(words).
# Everything is drawn here and the mouse is read in _gui_input, like the cipher app.
signal exit_requested
signal solved(words: Array)
const J := preload("res://scripts/computer/jigsaw_logic.gd")
const PIECE := Vector2(84, 84)
const SNAP := 22.0
const DEFAULT_SEED := 17
const DEFAULT_WORDS := ["SHIFT", "SEVEN"]
const BOARD := Vector2(40, 100)
const LOOSE_AREA := Rect2(430, 90, 540, 470)
const GLYPH_SIZE := 22
const BACK := Color("14161c")
const PAPER := Color("e8dfc4")
const PAPER_LOOSE := Color("f1e8cb")
const INK := Color("2b2a33")
const HOLE := Color("0b0c10")
const EDGE := Color("8a8570")
const GLITCH_RED := Color(1.0, 0.2, 0.3, 0.75)
const GLITCH_CYAN := Color(0.2, 0.9, 1.0, 0.75)
const HILITE := Color("ffd166")
const GREY := Color("9aa0ab")
const GOOD := Color("7bd88f")
var puzzle: Dictionary
var placed := {}
var pos := {}
var order: Array[int] = []
var held := -1
var grab := Vector2.ZERO
var message := ""
var is_solved := false
var solved_words: Array[String] = []
var bars: Array = []
var font: Font = ThemeDB.fallback_font

func _init(words: Array = DEFAULT_WORDS, seed_value := DEFAULT_SEED) -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(1000, 600)
	size = Vector2(1000, 600)
	puzzle = J.generate(seed_value, words, 4, 3, 3, 3)
	var spots: PackedVector2Array = J.scatter(seed_value, puzzle["pieces"].size(), LOOSE_AREA, PIECE, 10.0)
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		pos[id] = spots[id]
		order.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 1
	for _i in range(14):
		bars.append({"rect": Rect2(rng.randf() * 900.0, rng.randf() * 580.0, 40.0 + rng.randf() * 180.0, 2.0 + rng.randf() * 3.0), "red": rng.randf() < 0.5})

func take_focus() -> void:
	grab_focus()

func hole_of(id: int) -> Vector2:
	return J.hole_origin(puzzle, id, BOARD, PIECE)

# Called when the player lets go of a piece. True when it snapped into its hole.
func try_drop(id: int, top_left: Vector2) -> bool:
	if placed.get(id, false):
		return false
	if J.try_snap(puzzle, id, top_left, BOARD, PIECE, SNAP):
		placed[id] = true
		pos[id] = hole_of(id)
		message = "Khớp."
		_after_place()
		queue_redraw()
		return true
	pos[id] = top_left
	var near: int = J.nearest_hole(puzzle, top_left, BOARD, PIECE)
	message = "Chưa đúng chỗ." if top_left.distance_to(hole_of(near)) <= SNAP * 1.6 else ""
	queue_redraw()
	return false

func _after_place() -> void:
	var revealed: Array[String] = J.revealed_keywords(puzzle, placed)
	if not is_solved and puzzle["keywords"].size() > 0 and revealed.size() == puzzle["keywords"].size():
		is_solved = true
		solved_words = revealed
		message = "Đã đọc được tệp."
		solved.emit(revealed)

# --- Input -----------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			for i in range(order.size() - 1, -1, -1):
				var id: int = order[i]
				if placed.get(id, false):
					continue
				if Rect2(pos[id], PIECE).has_point(event.position):
					held = id
					grab = event.position - pos[id]
					order.remove_at(i)
					order.append(id)
					message = ""
					queue_redraw()
					break
		elif held >= 0:
			var id: int = held
			held = -1
			try_drop(id, pos[id])
		accept_event()
	elif event is InputEventMouseMotion and held >= 0:
		pos[held] = (event.position - grab).clamp(Vector2.ZERO, size - PIECE)
		queue_redraw()
		accept_event()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		accept_event()
		exit_requested.emit()

# --- Drawing ---------------------------------------------------------------------------------------

func _outline(id: int, at: Vector2) -> PackedVector2Array:
	var points: PackedVector2Array = J.outline_points(puzzle["pieces"][id]["edges"], PIECE)
	var out := PackedVector2Array()
	for p in points:
		out.append(p + at)
	return out

func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	out.append(points[0])
	return out

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	for bar in bars:
		draw_rect(bar["rect"], GLITCH_RED if bar["red"] else GLITCH_CYAN)
	var title := "ghi_chu.dat  [TỆP HỎNG]" if not is_solved else "ghi_chu.dat  [ĐÃ KHÔI PHỤC]"
	draw_string(font, Vector2(42, 52), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, GLITCH_RED)
	draw_string(font, Vector2(38, 50), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, GLITCH_CYAN)
	draw_string(font, Vector2(40, 51), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	draw_rect(Rect2(BOARD - Vector2(8, 8), Vector2(PIECE.x * 4 + 16, PIECE.y * 3 + 16)), Color(0.07, 0.07, 0.1))
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		if not placed.get(id, false):
			var hole: PackedVector2Array = _outline(id, hole_of(id))
			draw_colored_polygon(hole, HOLE)
			draw_polyline(_closed(hole), EDGE, 1.5)
	var revealed: Dictionary = J.revealed_cells(puzzle, placed)
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		if placed.get(id, false):
			_draw_piece(id, revealed)
	for id in order:
		if not placed.get(id, false):
			_draw_piece(id, revealed)
	var count := 0
	for id in placed:
		count += 1
	draw_string(font, Vector2(40, 392 + 40), "Mảnh đã khớp: %d / %d" % [count, puzzle["pieces"].size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GREY)
	var read := "Đọc được: "
	if solved_words.is_empty():
		for word in J.revealed_keywords(puzzle, placed):
			read += word + "  "
	else:
		for word in solved_words:
			read += word + "  "
	draw_string(font, Vector2(40, 392 + 72), read, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HILITE if not is_solved else GOOD)
	draw_string(font, Vector2(40, 392 + 104), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GREY)
	draw_string(font, Vector2(40, 585), "Kéo mảnh giấy vào lỗ rồi thả tay · Esc đóng", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GREY)

func _draw_piece(id: int, revealed: Dictionary) -> void:
	var at: Vector2 = pos[id]
	var outline: PackedVector2Array = _outline(id, at)
	var lifted: bool = held == id
	if lifted:
		var shadow := PackedVector2Array()
		for p in outline:
			shadow.append(p + Vector2(5, 6))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	draw_colored_polygon(outline, PAPER if placed.get(id, false) else PAPER_LOOSE)
	draw_polyline(_closed(outline), EDGE, 1.5)
	var cw: float = PIECE.x / float(puzzle["cell_w"])
	var ch: float = PIECE.y / float(puzzle["cell_h"])
	var col: int = id % int(puzzle["cols"])
	var row: int = floori(float(id) / float(puzzle["cols"]))
	for cell in J.piece_cells(puzzle, id):
		var lx: int = cell.x - col * int(puzzle["cell_w"])
		var ly: int = cell.y - row * int(puzzle["cell_h"])
		var left: float = at.x + lx * cw
		var top: float = at.y + ly * ch
		var colour: Color = INK
		var glyph: String = String(puzzle["shown"][cell.y])[cell.x]
		if revealed.has(cell):
			draw_rect(Rect2(left + 1, top + 1, cw - 2, ch - 2), HILITE)
			glyph = String(revealed[cell])
		var baseline: float = top + (ch - font.get_height(GLYPH_SIZE)) * 0.5 + font.get_ascent(GLYPH_SIZE)
		draw_string(font, Vector2(left, baseline), glyph, HORIZONTAL_ALIGNMENT_CENTER, cw, GLYPH_SIZE, colour)
