extends SceneTree
# godot --headless --path . --script tools/validate_paper.gd
const P := preload("res://scripts/computer/paper_logic.gd")
const AppPaper := preload("res://scripts/computer/app_paper.gd")
const AppCorrupt := preload("res://scripts/computer/app_corrupt.gd")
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

func area(points: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(points.size()):
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		sum += a.x * b.y - b.x * a.y
	return absf(sum) * 0.5

# Signed area between a ragged edge and the straight line, for an edge of length len_px. The edge
# runs from (0,0) to (1,0) in (t, d) with the points in between.
func edge_area(points: Array, len_px: float) -> float:
	var sum := 0.0
	var prev := Vector2(0, 0)
	for p in points:
		sum += (p.x - prev.x) * (p.y + prev.y) * 0.5 * len_px * len_px
		prev = p
	sum += (1.0 - prev.x) * (0.0 + prev.y) * 0.5 * len_px * len_px
	return sum

func run() -> void:
	var puzzle: Dictionary = P.generate(23, "SEVEN")
	var mask: Array = puzzle["mask"]
	check("12 pieces and a 12 by 9 grid of cells", puzzle["pieces"].size() == 12 and puzzle["shown"].size() == 9 and String(puzzle["shown"][0]).length() == 12)
	check("one mask cell per answer letter", mask.size() == 5 and puzzle["answer"] == "SEVEN")
	check("reading the mask cells gives the answer", P.read_through(puzzle, mask) == "SEVEN")
	var in_order := true
	for i in range(1, mask.size()):
		in_order = in_order and (mask[i].y > mask[i - 1].y or (mask[i].y == mask[i - 1].y and mask[i].x > mask[i - 1].x))
	check("mask cells are in reading order", in_order)
	var apart := true
	for a in range(mask.size()):
		for b in range(a + 1, mask.size()):
			apart = apart and maxi(absi(mask[a].x - mask[b].x), absi(mask[a].y - mask[b].y)) >= 2
	check("no two answer letters are next to each other", apart)
	check("reading order does not depend on the order holes are given", P.read_through(puzzle, [mask[4], mask[0], mask[2], mask[1], mask[3]]) == "SEVEN")
	var letters := 0
	var symbols := 0
	for y in range(9):
		for x in range(12):
			if mask.has(Vector2i(x, y)):
				continue
			var g: String = P.glyph_at(puzzle, Vector2i(x, y))
			if P.LETTERS.contains(g):
				letters += 1
			elif P.SYMBOLS.contains(g):
				symbols += 1
	check("the other cells are a mix of letters and symbols only", letters > 10 and symbols > 10 and letters + symbols == 103)
	check("same seed gives the same sheet", str(P.generate(23, "SEVEN")) == str(puzzle))
	check("another seed gives another sheet", str(P.generate(24, "SEVEN")) != str(puzzle))
	check("non-letters are dropped from the answer", P.generate(23, "se-ven 1")["answer"] == "SEVEN")
	check("an empty answer gives an empty mask", P.generate(23, "")["mask"].is_empty())
	check("an answer longer than the sheet gives an empty mask", P.generate(23, "A".repeat(120))["mask"].is_empty())

	var size := Vector2(84, 84)
	var total := 0.0
	var bounds_ok := true
	for piece in puzzle["pieces"]:
		var outline: PackedVector2Array = P.outline_points(puzzle, int(piece["id"]), size)
		total += area(outline)
		bounds_ok = bounds_ok and outline.size() >= 20
		for p in outline:
			bounds_ok = bounds_ok and p.x >= -0.07 * 84.0 - 0.01 and p.x <= 84.0 + 0.07 * 84.0 + 0.01 and p.y >= -0.07 * 84.0 - 0.01 and p.y <= 84.0 + 0.07 * 84.0 + 0.01
	# The outer edges of the sheet are ragged too, so the expected total is the rectangle plus what
	# those outer edges bulge outward (signed). Inner tears are shared and must cancel exactly.
	var expected := 12.0 * 84.0 * 84.0
	for c in range(4):
		expected += -edge_area(puzzle["h_edges"][0][c], 84.0) + edge_area(puzzle["h_edges"][3][c], 84.0)
	for r in range(3):
		expected += -edge_area(puzzle["v_edges"][r][0], 84.0) + edge_area(puzzle["v_edges"][r][4], 84.0)
	check("the 12 torn pieces tile the sheet exactly (no gap, no overlap)", absf(total - expected) < 0.5)
	check("every piece outline is ragged and stays near its cell", bounds_ok)
	var border_ok := true
	for r in [0, 3]:
		for edge in puzzle["h_edges"][r]:
			for p in edge:
				border_ok = border_ok and absf(p.y) <= P.BORDER_AMP + 0.0001
	var inner_max := 0.0
	for edge in puzzle["h_edges"][1]:
		for p in edge:
			inner_max = maxf(inner_max, absf(p.y))
	check("outer edges are tamer than the inner tears", border_ok and inner_max > P.BORDER_AMP)
	check("hole rect of a cell", P.hole_rect(Vector2i(2, 1), 42.0, 2.0) == Rect2(86, 44, 38, 38))
	check("scan size is 504 by 378", P.scan_size(puzzle) == Vector2i(504, 378))

	var app = AppPaper.new()
	check("the window starts with nothing placed and not merged", app.placed.is_empty() and not app.is_merged)
	check("dropping far away does not snap", not app.try_drop(0, Vector2(500, 400)) and not app.placed.has(0))
	check("dropping a piece over another hole does not snap", not app.try_drop(1, app.hole_of(0)))
	check("a piece released near its own place snaps", app.try_drop(0, app.hole_of(0) + Vector2(6, 5)) and app.placed.get(0, false))
	var count := []
	app.merged.connect(func(): count.append(1))
	for id in range(12):
		app.try_drop(id, app.hole_of(id))
	check("all pieces placed emits merged once", app.is_merged and count.size() == 1)
	app.try_drop(5, app.hole_of(5))
	check("merged is not emitted again", count.size() == 1)

	var file := {"name": "ghi_chu.dat", "mask": mask, "cols": 12, "rows": 9, "cell": 42}
	var corrupt = AppCorrupt.new(file)
	check("the corrupted file has one hole per mask cell", corrupt.hole_rects().size() == 5)
	check("the corrupted file window fits the 12 by 9 grid", corrupt.custom_minimum_size == Vector2(12 * 42 + 24, 9 * 42 + 24 + 26))
	var through := true
	for rect in corrupt.hole_rects():
		var cell := Vector2i(floori((rect.position.x) / 42.0), floori((rect.position.y) / 42.0))
		through = through and mask.has(cell)
	check("each hole sits on a mask cell", through)
	var empty = AppCorrupt.new({})
	check("an empty file makes a window with no holes", empty.hole_rects().is_empty())
	empty.free()
	corrupt.free()
	app.free()
