extends RefCounted
# The "corrupted file" jigsaw. Pure static functions, no UI. A puzzle is a Dictionary.
# The idea: a grid of random symbols is cut into jigsaw pieces. The window shows one hole per piece
# and the pieces lie loose around it. A piece snaps only when it is dropped (released, not while it is
# being dragged) close enough to its own hole. Some cells of the grid hold the letters of keywords,
# but they are drawn as symbols like every other cell. A keyword is revealed (highlighted) once every
# piece that holds one of its letters has been placed.
# generate() is deterministic for a seed, so the same case file always gives the same puzzle and the
# tests can check exact properties.
const DECOYS := "#%&@$*+=~?<>/|^!;:"
const FLAT := 0
const TAB := 1
const BLANK := -1
# Order of the four values in a piece's "edges" array.
const TOP := 0
const RIGHT := 1
const BOTTOM := 2
const LEFT := 3

# keywords: strings. Non-letters are dropped and the word is upper-cased. A word that is empty after
# that, longer than the grid is wide, a duplicate, or that cannot find free cells goes into "unplaced".
# Returned keys: seed, cols, rows, cell_w, cell_h, shown (one String per grid row), letters (cell ->
# letter, only keyword cells), keywords (word -> cells), unplaced, pieces (id, col, row, edges).
# Edges: FLAT on the outside of the picture; every inner edge is TAB on one piece and BLANK on its
# neighbour, so neighbours fit into each other.
static func generate(seed_value: int, keywords: Array, cols := 4, rows := 3, cell_w := 3, cell_h := 3) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var width: int = cols * cell_w
	var height: int = rows * cell_h
	var letters := {}
	var placed_words := {}
	var unplaced: Array[String] = []
	for entry in keywords:
		var word: String = _letters_only(str(entry))
		if word.is_empty() or word.length() > width or placed_words.has(word):
			unplaced.append(str(entry))
			continue
		var cells: Array[Vector2i] = []
		for _attempt in range(300):
			var row: int = rng.randi_range(0, height - 1)
			var col: int = rng.randi_range(0, width - word.length())
			var free := true
			for k in range(word.length()):
				if letters.has(Vector2i(col + k, row)):
					free = false
					break
			if free:
				for k in range(word.length()):
					var cell := Vector2i(col + k, row)
					letters[cell] = word[k]
					cells.append(cell)
				break
		if cells.is_empty():
			unplaced.append(str(entry))
		else:
			placed_words[word] = cells
	var shown: Array[String] = []
	for _row in range(height):
		var line := ""
		for _col in range(width):
			line += DECOYS[rng.randi_range(0, DECOYS.length() - 1)]
		shown.append(line)
	var right_edges: Array = []
	var bottom_edges: Array = []
	for _r in range(rows):
		var right_row: Array = []
		var bottom_row: Array = []
		for _c in range(cols):
			right_row.append(TAB if rng.randf() < 0.5 else BLANK)
			bottom_row.append(TAB if rng.randf() < 0.5 else BLANK)
		right_edges.append(right_row)
		bottom_edges.append(bottom_row)
	var pieces: Array = []
	for r in range(rows):
		for c in range(cols):
			var top: int = FLAT if r == 0 else -int(bottom_edges[r - 1][c])
			var right: int = FLAT if c == cols - 1 else int(right_edges[r][c])
			var bottom: int = FLAT if r == rows - 1 else int(bottom_edges[r][c])
			var left: int = FLAT if c == 0 else -int(right_edges[r][c - 1])
			pieces.append({"id": r * cols + c, "col": c, "row": r, "edges": [top, right, bottom, left]})
	return {
		"seed": seed_value, "cols": cols, "rows": rows, "cell_w": cell_w, "cell_h": cell_h,
		"shown": shown, "letters": letters, "keywords": placed_words, "unplaced": unplaced, "pieces": pieces,
	}

static func _letters_only(text: String) -> String:
	var out := ""
	for i in range(text.length()):
		var c: int = text.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			out += text[i].to_upper()
	return out

# Which piece a grid cell belongs to, or -1 outside the grid.
static func piece_of_cell(puzzle: Dictionary, cell: Vector2i) -> int:
	var col: int = floori(float(cell.x) / float(puzzle["cell_w"]))
	var row: int = floori(float(cell.y) / float(puzzle["cell_h"]))
	if cell.x < 0 or cell.y < 0 or col >= int(puzzle["cols"]) or row >= int(puzzle["rows"]):
		return -1
	return row * int(puzzle["cols"]) + col

static func piece_cells(puzzle: Dictionary, piece_id: int) -> Array[Vector2i]:
	var cols: int = int(puzzle["cols"])
	var col: int = piece_id % cols
	var row: int = floori(float(piece_id) / float(cols))
	var out: Array[Vector2i] = []
	for y in range(int(puzzle["cell_h"])):
		for x in range(int(puzzle["cell_w"])):
			out.append(Vector2i(col * int(puzzle["cell_w"]) + x, row * int(puzzle["cell_h"]) + y))
	return out

# Sorted, unique ids of the pieces that hold at least one letter of the word.
static func keyword_pieces(puzzle: Dictionary, word: String) -> Array[int]:
	var out: Array[int] = []
	if not puzzle["keywords"].has(word):
		return out
	for cell in puzzle["keywords"][word]:
		var id: int = piece_of_cell(puzzle, cell)
		if not out.has(id):
			out.append(id)
	out.sort()
	return out

# placed: Dictionary piece id -> true. A keyword is revealed when all its pieces are placed.
static func revealed_keywords(puzzle: Dictionary, placed: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for word in puzzle["keywords"]:
		var all_in := true
		for id in keyword_pieces(puzzle, word):
			if not placed.get(id, false):
				all_in = false
				break
		if all_in:
			out.append(word)
	return out

# cell -> letter for every cell of every revealed keyword (the cells to highlight).
static func revealed_cells(puzzle: Dictionary, placed: Dictionary) -> Dictionary:
	var out := {}
	for word in revealed_keywords(puzzle, placed):
		for cell in puzzle["keywords"][word]:
			out[cell] = puzzle["letters"][cell]
	return out

static func is_complete(puzzle: Dictionary, placed: Dictionary) -> bool:
	for piece in puzzle["pieces"]:
		if not placed.get(int(piece["id"]), false):
			return false
	return true

# Top-left of a piece's hole on the board.
static func hole_origin(puzzle: Dictionary, piece_id: int, board_origin: Vector2, piece_size: Vector2) -> Vector2:
	var cols: int = int(puzzle["cols"])
	var col: int = piece_id % cols
	var row: int = floori(float(piece_id) / float(cols))
	return board_origin + Vector2(col * piece_size.x, row * piece_size.y)

# Called when the player lets go of a piece. drop_pos is the piece's top-left. True only when it is
# within tolerance pixels of its own hole; a piece over the wrong hole does not snap.
static func try_snap(puzzle: Dictionary, piece_id: int, drop_pos: Vector2, board_origin: Vector2, piece_size: Vector2, tolerance: float) -> bool:
	return drop_pos.distance_to(hole_origin(puzzle, piece_id, board_origin, piece_size)) <= tolerance

# The hole whose top-left is nearest to drop_pos (for feedback such as "wrong place").
static func nearest_hole(puzzle: Dictionary, drop_pos: Vector2, board_origin: Vector2, piece_size: Vector2) -> int:
	var best := -1
	var best_distance := INF
	for piece in puzzle["pieces"]:
		var id: int = int(piece["id"])
		var d: float = drop_pos.distance_to(hole_origin(puzzle, id, board_origin, piece_size))
		if d < best_distance:
			best_distance = d
			best = id
	return best

# Top-left positions for the loose pieces, inside area, spread apart where there is room.
static func scatter(seed_value: int, count: int, area: Rect2, piece_size: Vector2, min_gap := 8.0) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedVector2Array()
	var span := Vector2(maxf(area.size.x - piece_size.x, 0.0), maxf(area.size.y - piece_size.y, 0.0))
	var need: float = minf(piece_size.x, piece_size.y) * 0.5 + min_gap
	for _i in range(count):
		var best := area.position
		var best_gap := -1.0
		for _try in range(30):
			var p: Vector2 = area.position + Vector2(rng.randf() * span.x, rng.randf() * span.y)
			var gap := INF
			for q in out:
				gap = minf(gap, p.distance_to(q))
			if gap >= need:
				best = p
				break
			if gap > best_gap:
				best_gap = gap
				best = p
		out.append(best)
	return out

# The outline of one piece as a closed polygon (corners and knobs), for drawing. size is the piece
# rectangle. Going clockwise from the top-left: top edge, right edge, bottom edge, left edge, in
# the same order as a piece's "edges" array. A TAB edge bulges out of the rectangle, a BLANK edge
# is a notch cut into it, a FLAT edge is straight. depth of a knob is knob times the shorter side.
static func outline_points(edges: Array, size: Vector2, knob := 0.22, steps := 8) -> PackedVector2Array:
	var corners := [Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y)]
	var normals := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	var out := PackedVector2Array()
	var depth: float = knob * minf(size.x, size.y)
	for i in range(4):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		out.append(a)
		var kind: int = int(edges[i])
		if kind == FLAT:
			continue
		var length: float = a.distance_to(b)
		var dir: Vector2 = (b - a) / length
		var mid: Vector2 = a.lerp(b, 0.5)
		var radius: float = length * 0.17
		for s in range(steps + 1):
			var theta: float = PI - PI * float(s) / float(steps)
			out.append(mid + dir * (radius * cos(theta)) + normals[i] * (float(kind) * depth * sin(theta)))
	return out
