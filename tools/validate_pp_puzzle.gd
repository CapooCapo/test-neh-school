extends SceneTree
# godot --headless --path . --script tools/validate_pp_puzzle.gd
# Acceptance tests E (snap and merge), F (reproducible), G (seed independence), plus save and load.
const PaperPuzzle := preload("res://scripts/paper_puzzle/paper_puzzle.gd")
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

func make(doc_seed: int, app_seed: int, tear_seed: int) -> Variant:
	var p = PaperPuzzle.new()
	p.config["texture_width"] = 128
	p.config["tear"]["count"] = 12
	p.seeds = {"document": doc_seed, "appearance": app_seed, "tear": tear_seed}
	p.regenerate_all()
	return p

func polys_text(p) -> String:
	var s := ""
	for piece in p.tear["pieces"]:
		s += str(piece["polygon"])
	return s

# Put piece id where it belongs relative to piece ref, with a given position and rotation error.
func place(state, id: int, ref: int, dpos: Vector2, drot: float) -> void:
	var r: Dictionary = state.pieces[ref]
	state.pieces[id]["pos"] = Vector2(r["pos"]) + (Vector2(state.centers[id]) - Vector2(state.centers[ref])).rotated(float(r["rot"])) + dpos
	state.pieces[id]["rot"] = wrapf(float(r["rot"]) + drot, -PI, PI)

func run() -> void:
	var p = make(11, 22, 33)
	check("a puzzle is generated", p.state != null and p.tear.size() > 0 and p.texture_image != null)
	var state = p.state
	var n: int = state.pieces.size()
	check("scattered: every fragment is its own group", state.group_count() == n and not state.is_complete())
	var rotated := 0
	for id in state.pieces:
		if absf(float(state.pieces[id]["rot"])) > 0.1:
			rotated += 1
	check("scattered fragments are rotated", rotated >= n - 2)

	# Test E: matching uses geometry only.
	var a: int = 0
	var b: int = int(state.neighbors[a][0])
	place(state, b, a, Vector2(2.0, -2.0), 0.05)
	check("a neighbour dropped within the tolerances snaps", state.try_snap(b) == 1)
	check("and merges into one group", state.group_of(a) == state.group_of(b) and state.group_count() == n - 1)
	check("and sits exactly in its original relative place", Vector2(state.pieces[b]["pos"]).distance_to(Vector2(state.pieces[a]["pos"]) + (Vector2(state.centers[b]) - Vector2(state.centers[a])).rotated(float(state.pieces[a]["rot"]))) < 0.0001 and absf(angle_difference(float(state.pieces[a]["rot"]), float(state.pieces[b]["rot"]))) < 0.0001)
	var before: Vector2 = Vector2(state.pieces[b]["pos"]) - Vector2(state.pieces[a]["pos"])
	state.move_group(state.group_of(a), Vector2(30, -20))
	check("moving a group keeps the internal relative positions", (Vector2(state.pieces[b]["pos"]) - Vector2(state.pieces[a]["pos"])).distance_to(before) < 0.0001)
	state.rotate_group(state.group_of(a), 0.7, Vector2(5, 5))
	check("rotating a group keeps the pieces correctly related to each other", state.aligned(a, b) and state.aligned(b, a))

	var c := -1
	for cand in state.neighbors[a]:
		if state.group_of(cand) != state.group_of(a):
			c = int(cand)
			break
	if c < 0:
		for cand in state.neighbors[b]:
			if state.group_of(cand) != state.group_of(a):
				c = int(cand)
				break
	var ref: int = a if state.neighbors[a].has(c) else b
	place(state, c, ref, Vector2(state.snap_tolerance * 3.0, 0), 0.0)
	check("a neighbour dropped too far away does not snap", state.try_snap(c) == 0 and state.group_of(c) != state.group_of(a))
	place(state, c, ref, Vector2.ZERO, deg_to_rad(40.0))
	check("a neighbour at the right place but turned 40 degrees does not snap", state.try_snap(c) == 0)
	place(state, c, ref, Vector2(1.0, 1.0), deg_to_rad(5.0))
	check("the same neighbour turned only 5 degrees snaps, in the rotated frame of the group", state.try_snap(c) == 1 and state.group_of(c) == state.group_of(a))

	# A fragment that is not an original neighbour never snaps, however well it lines up.
	state.scatter(1)
	var x := 0
	var y := -1
	for cand in state.pieces:
		if int(cand) != x and not state.neighbors[x].has(int(cand)):
			y = int(cand)
			break
	place(state, y, x, Vector2.ZERO, 0.0)
	check("a fragment that is not an original neighbour does not snap", y >= 0 and state.try_snap(y) == 0)

	# Full reconstruction by dropping each fragment next to one already placed.
	state.scatter(2)
	var order: Array = [0]
	var placed: Dictionary = {0: true}
	var i := 0
	var total_merges := 0
	var ok := true
	while i < order.size():
		var m: int = order[i]
		i += 1
		for nb in state.neighbors[m]:
			if placed.has(nb):
				continue
			placed[nb] = true
			order.append(nb)
			place(state, nb, m, Vector2(1.0, -1.0), 0.04)
			var merges: int = state.try_snap(nb)
			total_merges += merges
			ok = ok and merges >= 1
	check("dropping each fragment near its neighbour in turn reconstructs the paper", ok and state.is_complete() and order.size() == n)
	check("it took n - 1 merges", total_merges == n - 1)

	state.reconstruct()
	check("reconstruct places every fragment at its original position", state.is_complete() and Vector2(state.pieces[3]["pos"]).distance_to(state.origin + Vector2(state.centers[3])) < 0.0001)

	# Test F: reproducible.
	state.scatter(5)
	var first: String = str(state.to_dict())
	state.scatter(9)
	state.reset()
	state.scatter(5)
	check("the same scatter seed gives the same layout", str(state.to_dict()) == first)
	var q = make(11, 22, 33)
	check("the same three seeds give the same document, texture and tear", q.texture_image.get_data() == p.texture_image.get_data() and polys_text(q) == polys_text(p) and str(q.composition["ops"]) == str(p.composition["ops"]))

	# Test G: independence of the seeds.
	var tear_changed = make(11, 22, 34)
	check("Test G: changing only the tear seed leaves the document and texture unchanged", tear_changed.texture_image.get_data() == p.texture_image.get_data() and str(tear_changed.composition["ops"]) == str(p.composition["ops"]) and polys_text(tear_changed) != polys_text(p))
	var doc_changed = make(12, 22, 33)
	check("Test G: changing only the document seed leaves the tear pattern unchanged", polys_text(doc_changed) == polys_text(p) and doc_changed.texture_image.get_data() != p.texture_image.get_data())
	var app_changed = make(11, 23, 33)
	check("changing only the appearance seed keeps the ink and the tear", app_changed.ink_image.get_data() == p.ink_image.get_data() and polys_text(app_changed) == polys_text(p) and app_changed.texture_image.get_data() != p.texture_image.get_data())
	var tear_only = make(11, 22, 33)
	var texture_before: PackedByteArray = tear_only.texture_image.get_data()
	tear_only.seeds["tear"] = 40
	tear_only.generate_fragments()
	check("regenerating only the fragments does not rebuild the texture", tear_only.texture_image.get_data() == texture_before and tear_only.state != null)

	# Save and load.
	state = p.state
	state.scatter(3)
	place(state, b, a, Vector2.ZERO, 0.0)
	state.try_snap(b)
	var json: String = JSON.stringify(p.to_dict())
	var parsed: Variant = JSON.parse_string(json)
	var loaded = PaperPuzzle.from_dict(parsed, false)
	var same: bool = polys_text(loaded) == polys_text(p) and loaded.state.group_count() == state.group_count()
	for id in state.pieces:
		same = same and Vector2(loaded.state.pieces[id]["pos"]).distance_to(Vector2(state.pieces[id]["pos"])) < 0.001 and absf(float(loaded.state.pieces[id]["rot"]) - float(state.pieces[id]["rot"])) < 0.0001 and int(loaded.state.pieces[id]["group"]) == int(state.pieces[id]["group"])
	check("a saved puzzle loads back with the same tear, positions, rotations and groups", same)
	check("colours survive the save (base colour)", Color(loaded.config["appearance"]["base_color"]).is_equal_approx(Color(0.93, 0.9, 0.8)))
