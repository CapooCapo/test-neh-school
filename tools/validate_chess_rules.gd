extends SceneTree
# Perft against published counts and the end-of-game rules (the board is decoration now): godot --headless --path . --script tools/validate_chess_rules.gd
const Rules := preload("res://scripts/chess/chess_rules.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func perft(fen: String, depth: int, want: int) -> void:
	var got: int = Rules.new(fen).perft(depth)
	check(got == want, "perft %d = %d (want %d) %s" % [depth, got, want, fen.left(24)])

func square(text: String) -> int:
	return text.unicode_at(0) - 97 + (int(text[1]) - 1) * 8

func _initialize() -> void:
	perft(Rules.START, 3, 8902)
	perft("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0", 2, 2039)
	perft("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0", 3, 2812)
	perft("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0", 2, 264)
	perft("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1", 2, 1486)
	var mate: RefCounted = Rules.new("7k/5Q2/6K1/8/8/8/8/8 b - - 0")
	check(mate.outcome() == "stalemate", "stalemate is seen")
	mate = Rules.new("7k/6Q1/6K1/8/8/8/8/8 b - - 0")
	check(mate.outcome() == "mate", "mate is seen")
	var repeat: RefCounted = Rules.new()
	for i in range(2):
		for pair in [["g1", "f3"], ["g8", "f6"], ["f3", "g1"], ["f6", "g8"]]:
			repeat.play(Rules.make_move(square(pair[0]), square(pair[1])))
	check(repeat.outcome() == "draw", "threefold repetition is a draw")
	check(Rules.new("8/8/8/8/8/8/8/K1k5 w - - 0").outcome() == "draw", "bare kings draw")
	print("failures ", failures)
	quit(failures)
