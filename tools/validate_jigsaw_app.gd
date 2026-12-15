extends SceneTree
# godot --headless --path . --script tools/validate_jigsaw_app.gd
const J := preload("res://scripts/computer/jigsaw_logic.gd")
const AppJigsaw := preload("res://scripts/computer/app_jigsaw.gd")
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
	var size := Vector2(84, 84)
	var flat: PackedVector2Array = J.outline_points([0, 0, 0, 0], size)
	check("outline of a flat piece is its 4 corners", flat.size() == 4 and flat[0] == Vector2(0, 0) and flat[2] == Vector2(84, 84))
	var tab: PackedVector2Array = J.outline_points([1, 0, 0, 0], size)
	var tab_top := 0.0
	for p in tab:
		tab_top = minf(tab_top, p.y)
	check("a tab on the top edge bulges above the piece", tab.size() == 13 and tab_top < -10.0)
	var blank: PackedVector2Array = J.outline_points([-1, 0, 0, 0], size)
	var blank_top := 0.0
	var blank_depth := 0.0
	for p in blank:
		blank_top = minf(blank_top, p.y)
		blank_depth = maxf(blank_depth, p.y)
	check("a blank on the top edge is cut into the piece", blank_top > -0.001 and blank_depth > 10.0)
	var right_tab: PackedVector2Array = J.outline_points([0, 1, 0, 0], size)
	var right_max := 0.0
	for p in right_tab:
		right_max = maxf(right_max, p.x)
	check("a tab on the right edge bulges to the right", right_max > 84.0 + 10.0)
	var puzzle: Dictionary = J.generate(17, ["SHIFT", "SEVEN"], 4, 3, 3, 3)
	var piece_ok := true
	for piece in puzzle["pieces"]:
		piece_ok = piece_ok and J.outline_points(piece["edges"], size).size() >= 4
	check("every piece of the default puzzle has an outline", piece_ok)

	var app = AppJigsaw.new()
	check("the window has 12 pieces and both keywords placed", app.puzzle["pieces"].size() == 12 and app.puzzle["keywords"].size() == 2 and app.puzzle["unplaced"].is_empty())
	check("starts unsolved with nothing placed", not app.is_solved and app.placed.is_empty())
	var spots_ok := true
	for id in range(12):
		spots_ok = spots_ok and app.pos[id].x >= 430.0 and app.pos[id].x <= 430.0 + 540.0 - 84.0
	check("loose pieces start in the loose area", spots_ok)
	check("dropping far from the hole does not snap", not app.try_drop(0, Vector2(500, 400)) and not app.placed.has(0))
	check("the wrong piece over a hole does not snap", not app.try_drop(1, app.hole_of(0)) and not app.placed.has(1))
	check("a piece released near its own hole snaps", app.try_drop(0, app.hole_of(0) + Vector2(6, 5)) and app.placed.get(0, false))
	check("a snapped piece sits exactly in the hole", app.pos[0] == app.hole_of(0))
	check("a placed piece cannot be dropped again", not app.try_drop(0, Vector2(600, 300)))
	var got := []
	app.solved.connect(func(words): got.append(words))
	for id in range(12):
		app.try_drop(id, app.hole_of(id))
	check("all pieces placed solves it once", app.is_solved and got.size() == 1)
	check("both keywords were read", got.size() == 1 and got[0].has("SHIFT") and got[0].has("SEVEN") and app.solved_words.size() == 2)
	app.try_drop(3, app.hole_of(3))
	check("solved is not emitted again", got.size() == 1)
	var partial = AppJigsaw.new()
	var shift_pieces: Array[int] = J.keyword_pieces(partial.puzzle, "SHIFT")
	for id in shift_pieces:
		partial.try_drop(id, partial.hole_of(id))
	check("one keyword's pieces reveal that keyword only", J.revealed_keywords(partial.puzzle, partial.placed).has("SHIFT") and (not partial.is_solved or J.keyword_pieces(partial.puzzle, "SEVEN").all(func(i): return partial.placed.get(i, false))))
