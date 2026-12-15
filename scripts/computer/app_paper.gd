extends Control
# The torn-paper window: the pieces of a torn sheet lie loose, and each belongs in its own place on
# the board. Drag with the left mouse button; a piece only snaps when it is RELEASED close enough to
# its own place. Nothing about the answer is shown here, not even when the sheet is complete: the
# window only reports "merged", and the sheet becomes an item the player must photograph.
signal exit_requested
signal merged
const J := preload("res://scripts/computer/jigsaw_logic.gd")
const P := preload("res://scripts/computer/paper_logic.gd")
const View := preload("res://scripts/computer/paper_view.gd")
const PIECE := Vector2(84, 84)
const SNAP := 22.0
const DEFAULT_SEED := 23
const DEFAULT_ANSWER := "SEVEN"
const BOARD := Vector2(40, 100)
const LOOSE_AREA := Rect2(430, 90, 540, 470)
const BACK := Color("2a2622")
const HOLE := Color("1a1714")
const EDGE := Color("6d6458")
const GREY := Color("b8b0a0")
const GOOD := Color("9ad9a0")
var puzzle: Dictionary
var placed := {}
var pos := {}
var order: Array[int] = []
var held := -1
var grab := Vector2.ZERO
var message := ""
var is_merged := false
var font: Font = ThemeDB.fallback_font

func _init(answer := DEFAULT_ANSWER, seed_value := DEFAULT_SEED) -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(1000, 600)
	size = Vector2(1000, 600)
	puzzle = P.generate(seed_value, answer)
	var spots: PackedVector2Array = J.scatter(seed_value, puzzle["pieces"].size(), LOOSE_AREA, PIECE, 10.0)
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		pos[id] = spots[id]
		order.append(id)

func take_focus() -> void:
	grab_focus()

func hole_of(id: int) -> Vector2:
	return J.hole_origin(puzzle, id, BOARD, PIECE)

# Called when the player lets go of a piece. True when it snapped into its place.
func try_drop(id: int, top_left: Vector2) -> bool:
	if placed.get(id, false):
		return false
	if J.try_snap(puzzle, id, top_left, BOARD, PIECE, SNAP):
		placed[id] = true
		pos[id] = hole_of(id)
		message = "Khớp."
		if not is_merged and J.is_complete(puzzle, placed):
			is_merged = true
			message = "Đã ghép xong tờ giấy."
			merged.emit()
		queue_redraw()
		return true
	pos[id] = top_left
	var near: int = J.nearest_hole(puzzle, top_left, BOARD, PIECE)
	message = "Chưa đúng chỗ." if top_left.distance_to(hole_of(near)) <= SNAP * 1.6 else ""
	queue_redraw()
	return false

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

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_string(font, Vector2(40, 52), "Những mảnh giấy rách", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("e8dfc4"))
	draw_rect(Rect2(BOARD - Vector2(10, 10), Vector2(PIECE.x * 4 + 20, PIECE.y * 3 + 20)), Color(0.1, 0.09, 0.08))
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		if not placed.get(id, false):
			View.draw_hole(self, puzzle, id, hole_of(id), PIECE, HOLE, EDGE)
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		if placed.get(id, false):
			View.draw_piece(self, puzzle, id, pos[id], PIECE, font, View.PAPER)
	for id in order:
		if not placed.get(id, false):
			View.draw_piece(self, puzzle, id, pos[id], PIECE, font, View.PAPER_LOOSE, held == id)
	var count := 0
	for id in placed:
		count += 1
	draw_string(font, Vector2(40, 432), "Mảnh đã ghép: %d / %d" % [count, puzzle["pieces"].size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GREY)
	draw_string(font, Vector2(40, 466), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, GOOD if is_merged else GREY)
	draw_string(font, Vector2(40, 585), "Kéo mảnh giấy về chỗ rồi thả tay · Esc đóng", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GREY)
