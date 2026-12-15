extends Control
# Drawing of the torn sheet. As a node it draws the whole assembled sheet (used to make the picture
# that is put on the table item); the static functions draw single pieces and are shared with the
# jigsaw-style window app_paper.gd.
const P := preload("res://scripts/computer/paper_logic.gd")
const PIECE_PX := 84.0
const PAPER := Color("e8dfc4")
const PAPER_LOOSE := Color("f1e8cb")
const FIBRE := Color("b9ad8a")
const INK := Color("2b2a33")
const PENCIL := Color("3a3f5c")
var puzzle: Dictionary
var piece_size := Vector2(PIECE_PX, PIECE_PX)
var font: Font = ThemeDB.fallback_font

func _init(p: Dictionary = {}, size_px := Vector2(PIECE_PX, PIECE_PX)) -> void:
	puzzle = p
	piece_size = size_px
	if not p.is_empty():
		size = Vector2(size_px.x * int(p["cols"]), size_px.y * int(p["rows"]))

func _draw() -> void:
	if puzzle.is_empty():
		return
	for piece in puzzle["pieces"]:
		var at := Vector2(int(piece["col"]) * piece_size.x, int(piece["row"]) * piece_size.y)
		draw_piece(self, puzzle, int(piece["id"]), at, piece_size, font, PAPER)

# A torn piece with its top-left at `at`; piece_size is in destination pixels.
static func draw_piece(canvas: CanvasItem, puzzle: Dictionary, id: int, at: Vector2, piece_size: Vector2, font: Font, paper := PAPER, lifted := false) -> void:
	var points: PackedVector2Array = P.outline_points(puzzle, id, piece_size)
	var shifted := PackedVector2Array()
	for p in points:
		shifted.append(p + at)
	if lifted:
		var shadow := PackedVector2Array()
		for p in shifted:
			shadow.append(p + Vector2(5, 6))
		canvas.draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	canvas.draw_colored_polygon(shifted, paper)
	var closed: PackedVector2Array = shifted.duplicate()
	closed.append(shifted[0])
	canvas.draw_polyline(closed, FIBRE, maxf(1.0, piece_size.x / 56.0))
	var cols: int = int(puzzle["cols"])
	var col: int = id % cols
	var row: int = floori(float(id) / float(cols))
	var cell_w: int = int(puzzle["cell_w"])
	var cell_h: int = int(puzzle["cell_h"])
	var cw: float = piece_size.x / float(cell_w)
	var ch: float = piece_size.y / float(cell_h)
	var font_size: int = int(minf(cw, ch) * 0.6)
	for y in range(cell_h):
		for x in range(cell_w):
			var cell := Vector2i(col * cell_w + x, row * cell_h + y)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector3i(int(puzzle["seed"]), cell.x, cell.y))
			var centre: Vector2 = at + Vector2((x + 0.5) * cw, (y + 0.5) * ch) + Vector2(rng.randf_range(-0.08, 0.08) * cw, rng.randf_range(-0.08, 0.08) * ch)
			var glyph: String = P.glyph_at(puzzle, cell)
			var width: float = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			canvas.draw_set_transform(centre, rng.randf_range(-0.28, 0.28), Vector2.ONE)
			canvas.draw_string(font, Vector2(-width * 0.5, font.get_ascent(font_size) - font.get_height(font_size) * 0.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK.lerp(PENCIL, rng.randf()))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# The empty place a piece leaves on the board.
static func draw_hole(canvas: CanvasItem, puzzle: Dictionary, id: int, at: Vector2, piece_size: Vector2, fill: Color, line: Color) -> void:
	var points: PackedVector2Array = P.outline_points(puzzle, id, piece_size)
	var shifted := PackedVector2Array()
	for p in points:
		shifted.append(p + at)
	canvas.draw_colored_polygon(shifted, fill)
	var closed: PackedVector2Array = shifted.duplicate()
	closed.append(shifted[0])
	canvas.draw_polyline(closed, line, 1.5)

# Draws the whole sheet into a transparent picture (the torn outer edge keeps its alpha). host is any
# node in the tree; this waits for the frame to be drawn, so call it with await.
static func render_sheet_image(host: Node, puzzle: Dictionary, scale := 3.0) -> Image:
	var piece: Vector2 = Vector2(PIECE_PX, PIECE_PX) * scale
	var viewport := SubViewport.new()
	viewport.size = Vector2i(int(piece.x * int(puzzle["cols"])), int(piece.y * int(puzzle["rows"])))
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas: Control = load("res://scripts/computer/paper_view.gd").new(puzzle, piece)
	viewport.add_child(canvas)
	host.add_child(viewport)
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	return image
