extends RefCounted
# The torn sheet of paper. Pure static functions, no UI. A puzzle is a Dictionary.
# The sheet is a grid of scribbled cells (letters and symbols). The answer letters sit in some of
# those cells in reading order (left to right, then top to bottom), never in neighbouring cells, so
# the sheet alone does not say which scribbles matter. "mask" lists exactly those cells: it is the
# hole pattern of the corrupted file on the floppy disk, and the letters seen through the holes, read
# in order, are the answer.
# The sheet is torn into pieces along ragged lines. Neighbouring pieces share the same ragged line,
# so they fit exactly, but the writing does not continue across a tear: each piece owns whole cells.
# Snapping and board geometry reuse jigsaw_logic.gd (it only needs cols, rows, cell size, pieces).
const J := preload("res://scripts/computer/jigsaw_logic.gd")
const SYMBOLS := "#%&@$*+=~?<>/|^!;:"
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const TEAR_AMP := 0.07
const BORDER_AMP := 0.035
const TEAR_POINTS := 7
# Size of one cell in the scanned image on the computer, in pixels.
const SCAN_CELL := 42

# Keys: seed, answer, cols, rows, cell_w, cell_h, shown (one String per grid row), mask (cells in
# reading order), pieces (id, col, row), h_edges and v_edges (the ragged lines, see outline_points).
# Letters of the answer beyond the number of cells, or an empty answer, give an empty mask.
static func generate(seed_value: int, answer: String, cols := 4, rows := 3, cell_w := 3, cell_h := 3) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var width: int = cols * cell_w
	var height: int = rows * cell_h
	var word: String = _letters_only(answer)
	var chosen: Array[int] = _pick_cells(rng, word.length(), width, width * height)
	var mask: Array[Vector2i] = []
	var letter_at := {}
	for k in range(chosen.size()):
		var spot := Vector2i(chosen[k] % width, floori(float(chosen[k]) / float(width)))
		mask.append(spot)
		letter_at[spot] = word[k]
	var shown: Array[String] = []
	for y in range(height):
		var line := ""
		for x in range(width):
			var here := Vector2i(x, y)
			if letter_at.has(here):
				line += String(letter_at[here])
			elif rng.randf() < 0.5:
				line += LETTERS[rng.randi_range(0, LETTERS.length() - 1)]
			else:
				line += SYMBOLS[rng.randi_range(0, SYMBOLS.length() - 1)]
		shown.append(line)
	var h_edges: Array = []
	for r in range(rows + 1):
		var across: Array = []
		for c in range(cols):
			across.append(_tear(rng, BORDER_AMP if (r == 0 or r == rows) else TEAR_AMP))
		h_edges.append(across)
	var v_edges: Array = []
	for r in range(rows):
		var down: Array = []
		for c in range(cols + 1):
			down.append(_tear(rng, BORDER_AMP if (c == 0 or c == cols) else TEAR_AMP))
		v_edges.append(down)
	var pieces: Array = []
	for r in range(rows):
		for c in range(cols):
			pieces.append({"id": r * cols + c, "col": c, "row": r})
	return {
		"seed": seed_value, "answer": word, "cols": cols, "rows": rows, "cell_w": cell_w, "cell_h": cell_h,
		"shown": shown, "mask": mask, "pieces": pieces, "h_edges": h_edges, "v_edges": v_edges,
	}

static func _letters_only(text: String) -> String:
	var out := ""
	for i in range(text.length()):
		var c: int = text.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			out += text[i].to_upper()
	return out

# count distinct cell indexes in reading order, no two cells touching (not even diagonally).
static func _pick_cells(rng: RandomNumberGenerator, count: int, width: int, total: int) -> Array[int]:
	var best: Array[int] = []
	if count <= 0 or count > total:
		return best
	for _attempt in range(500):
		var pool: Array[int] = []
		for i in range(total):
			pool.append(i)
		for i in range(total - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var swap: int = pool[i]
			pool[i] = pool[j]
			pool[j] = swap
		var picked: Array[int] = []
		for i in range(count):
			picked.append(pool[i])
		picked.sort()
		best = picked
		if _spread(picked, width):
			break
	return best

static func _spread(cells: Array[int], width: int) -> bool:
	for a in range(cells.size()):
		for b in range(a + 1, cells.size()):
			var dx: int = absi(cells[a] % width - cells[b] % width)
			var dy: int = absi(floori(float(cells[a]) / float(width)) - floori(float(cells[b]) / float(width)))
			if maxi(dx, dy) < 2:
				return false
	return true

# The ragged line along one tear: TEAR_POINTS points, each (t, d) where t is how far along the edge
# (0 to 1) and d the sideways push as a share of the piece size, alternating sides so it looks torn.
static func _tear(rng: RandomNumberGenerator, amp: float) -> Array:
	var points: Array = []
	for k in range(1, TEAR_POINTS + 1):
		var t: float = (float(k) + rng.randf_range(-0.25, 0.25)) / float(TEAR_POINTS + 1)
		var d: float = amp * rng.randf_range(0.35, 1.0) * (1.0 if k % 2 == 0 else -1.0)
		points.append(Vector2(t, d))
	return points

# One piece's outline as a closed polygon in its own coordinates (top-left corner at 0,0 for a piece
# of the given size), clockwise. The shared tears are used from both sides, so two neighbours
# together have no gap and no overlap.
static func outline_points(puzzle: Dictionary, id: int, size: Vector2) -> PackedVector2Array:
	var cols: int = int(puzzle["cols"])
	var col: int = id % cols
	var row: int = floori(float(id) / float(cols))
	var push: float = minf(size.x, size.y)
	var out := PackedVector2Array()
	out.append(Vector2(0, 0))
	for p in puzzle["h_edges"][row][col]:
		out.append(Vector2(p.x * size.x, p.y * push))
	out.append(Vector2(size.x, 0))
	for p in puzzle["v_edges"][row][col + 1]:
		out.append(Vector2(size.x + p.y * push, p.x * size.y))
	out.append(Vector2(size.x, size.y))
	var bottom: Array = puzzle["h_edges"][row + 1][col]
	for i in range(bottom.size() - 1, -1, -1):
		out.append(Vector2(bottom[i].x * size.x, size.y + bottom[i].y * push))
	out.append(Vector2(0, size.y))
	var left: Array = puzzle["v_edges"][row][col]
	for i in range(left.size() - 1, -1, -1):
		out.append(Vector2(left[i].y * push, left[i].x * size.y))
	return out

static func glyph_at(puzzle: Dictionary, cell: Vector2i) -> String:
	return String(puzzle["shown"][cell.y])[cell.x]

static func _reading_before(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)

# What a person sees through holes at these cells, read left to right and top to bottom.
static func read_through(puzzle: Dictionary, holes: Array) -> String:
	var cells: Array[Vector2i] = []
	for cell in holes:
		cells.append(cell)
	cells.sort_custom(_reading_before)
	var out := ""
	for cell in cells:
		out += glyph_at(puzzle, cell)
	return out

# The rectangle of a hole in a window whose grid starts at the origin. inset keeps a thin rim.
static func hole_rect(cell: Vector2i, cell_px: float, inset := 2.0) -> Rect2:
	return Rect2(Vector2(cell) * cell_px + Vector2(inset, inset), Vector2(cell_px, cell_px) - Vector2(inset, inset) * 2.0)

# Size in pixels of the scanned sheet image.
static func scan_size(puzzle: Dictionary) -> Vector2i:
	return Vector2i(int(puzzle["cols"]) * int(puzzle["cell_w"]) * SCAN_CELL, int(puzzle["rows"]) * int(puzzle["cell_h"]) * SCAN_CELL)
