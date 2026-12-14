extends SceneTree
# godot --headless --path . --script tools/validate_jigsaw.gd
const J := preload("res://scripts/computer/jigsaw_logic.gd")
var failures := 0

func check(label: String, ok: bool) -> void:
	if ok:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _init() -> void:
	run()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func run() -> void:
	var puzzle: Dictionary = J.generate(42, ["MEET", "GATE"], 4, 3, 3, 3)
	var pieces: Array = puzzle["pieces"]
	check("12 pieces for a 4 by 3 puzzle", pieces.size() == 12)
	var ids := {}
	for piece in pieces:
		ids[int(piece["id"])] = true
	check("piece ids are unique and 0 to 11", ids.size() == 12 and ids.has(0) and ids.has(11))
	var by_pos := {}
	for piece in pieces:
		by_pos[Vector2i(int(piece["col"]), int(piece["row"]))] = piece
	var edges_ok := true
	var border_ok := true
	for piece in pieces:
		var c: int = int(piece["col"])
		var r: int = int(piece["row"])
		var e: Array = piece["edges"]
		if c < 3:
			edges_ok = edges_ok and int(e[J.RIGHT]) == -int(by_pos[Vector2i(c + 1, r)]["edges"][J.LEFT]) and int(e[J.RIGHT]) != 0
		if r < 2:
			edges_ok = edges_ok and int(e[J.BOTTOM]) == -int(by_pos[Vector2i(c, r + 1)]["edges"][J.TOP]) and int(e[J.BOTTOM]) != 0
		if c == 0:
			border_ok = border_ok and int(e[J.LEFT]) == J.FLAT
		if c == 3:
			border_ok = border_ok and int(e[J.RIGHT]) == J.FLAT
		if r == 0:
			border_ok = border_ok and int(e[J.TOP]) == J.FLAT
		if r == 2:
			border_ok = border_ok and int(e[J.BOTTOM]) == J.FLAT
	check("inner edges fit: one side tab, the other blank", edges_ok)
	check("outer edges are flat", border_ok)
	var shown: Array = puzzle["shown"]
	check("symbol grid is 12 wide and 9 tall", shown.size() == 9 and String(shown[0]).length() == 12)
	var symbols_ok := true
	for line in shown:
		for i in range(String(line).length()):
			symbols_ok = symbols_ok and J.DECOYS.contains(String(line)[i])
	check("every shown cell is a symbol, keyword cells included", symbols_ok)
	check("both keywords were placed", puzzle["keywords"].has("MEET") and puzzle["keywords"].has("GATE") and puzzle["unplaced"].is_empty())
	var all_cells := {}
	var read_ok := true
	for word in puzzle["keywords"]:
		var spelled := ""
		for cell in puzzle["keywords"][word]:
			all_cells[cell] = true
			spelled += String(puzzle["letters"][cell])
		read_ok = read_ok and spelled == word
	check("each keyword's cells spell the word", read_ok)
	check("keywords do not overlap", all_cells.size() == 8 and puzzle["letters"].size() == 8)
	check("same seed gives the same puzzle", str(J.generate(42, ["MEET", "GATE"], 4, 3, 3, 3)) == str(puzzle))
	check("another seed gives another puzzle", str(J.generate(43, ["MEET", "GATE"], 4, 3, 3, 3)) != str(puzzle))
	check("a word wider than the grid is reported unplaced", J.generate(1, ["ABCDEFGHIJKLMNOP"])["unplaced"].size() == 1)
	check("digits and spaces are dropped from keywords", J.generate(1, ["a b-c1"])["keywords"].has("ABC"))
	check("a duplicate word is reported unplaced", J.generate(1, ["gate", "GATE"])["unplaced"].size() == 1)
	check("cell to piece mapping", J.piece_of_cell(puzzle, Vector2i(0, 0)) == 0 and J.piece_of_cell(puzzle, Vector2i(3, 0)) == 1 and J.piece_of_cell(puzzle, Vector2i(0, 3)) == 4 and J.piece_of_cell(puzzle, Vector2i(11, 8)) == 11)
	check("cells outside the grid belong to no piece", J.piece_of_cell(puzzle, Vector2i(12, 0)) == -1 and J.piece_of_cell(puzzle, Vector2i(-1, 0)) == -1)
	var covered := {}
	var cells_ok := true
	for id in range(12):
		var cells: Array[Vector2i] = J.piece_cells(puzzle, id)
		cells_ok = cells_ok and cells.size() == 9
		for cell in cells:
			covered[cell] = true
			cells_ok = cells_ok and J.piece_of_cell(puzzle, cell) == id
	check("each piece holds 9 cells and together they cover the grid", cells_ok and covered.size() == 108)
	var meet: Array[int] = J.keyword_pieces(puzzle, "MEET")
	check("a keyword lies in 1 or 2 pieces (it is 4 wide, pieces are 3 wide)", meet.size() >= 1 and meet.size() <= 2)
	check("unknown word has no pieces", J.keyword_pieces(puzzle, "NOPE").is_empty())
	check("nothing is revealed before any piece is placed", J.revealed_keywords(puzzle, {}).is_empty())
	var placed := {}
	for id in meet:
		placed[id] = true
	check("a keyword is revealed when all its pieces are placed", J.revealed_keywords(puzzle, placed).has("MEET"))
	var cells_shown: Dictionary = J.revealed_cells(puzzle, placed)
	var letters_ok := true
	for cell in puzzle["keywords"]["MEET"]:
		letters_ok = letters_ok and cells_shown.get(cell, "") == puzzle["letters"][cell]
	check("revealed cells carry the letters", letters_ok)
	placed.erase(meet[0])
	check("one missing piece keeps the keyword hidden", not J.revealed_keywords(puzzle, placed).has("MEET"))
	var every := {}
	for id in range(12):
		every[id] = true
	check("complete when every piece is placed", J.is_complete(puzzle, every))
	every.erase(7)
	check("not complete with a piece missing", not J.is_complete(puzzle, every))
	var origin := Vector2(100, 50)
	var size := Vector2(60, 60)
	check("hole origin of piece 5 (column 1, row 1)", J.hole_origin(puzzle, 5, origin, size) == Vector2(160, 110))
	check("snaps when dropped on its own hole", J.try_snap(puzzle, 5, Vector2(160, 110), origin, size, 20.0))
	check("snaps inside the tolerance", J.try_snap(puzzle, 5, Vector2(170, 115), origin, size, 20.0))
	check("does not snap outside the tolerance", not J.try_snap(puzzle, 5, Vector2(200, 110), origin, size, 20.0))
	check("does not snap over another piece's hole", not J.try_snap(puzzle, 5, Vector2(100, 50), origin, size, 20.0))
	check("nearest hole is found", J.nearest_hole(puzzle, Vector2(105, 52), origin, size) == 0 and J.nearest_hole(puzzle, Vector2(161, 111), origin, size) == 5)
	var area := Rect2(0, 0, 800, 500)
	var spots: PackedVector2Array = J.scatter(9, 12, area, size)
	var inside := true
	for p in spots:
		inside = inside and p.x >= 0.0 and p.x <= 740.0 and p.y >= 0.0 and p.y <= 440.0
	check("scatter gives one spot per piece, inside the area", spots.size() == 12 and inside)
	check("scatter is deterministic", J.scatter(9, 12, area, size) == spots)
	check("scatter differs with another seed", J.scatter(10, 12, area, size) != spots)
