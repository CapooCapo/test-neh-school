extends SceneTree
# godot --headless --path . --script tools/validate_pp_doc.gd
# Acceptance tests A (different documents), F (reproducible) and the document / appearance parts of G.
const Doc := preload("res://scripts/paper_puzzle/doc_gen.gd")
const Appearance := preload("res://scripts/paper_puzzle/appearance.gd")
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

func text_rect(op: Dictionary) -> Rect2:
	return Rect2(float(op["x"]), float(op["y"]), Doc.text_width(String(op["text"]), float(op["cell"])), 7.0 * float(op["cell"]))

func run() -> void:
	var base: Dictionary = {"width": 210.0, "height": 297.0, "style": "random", "density": 0.7}
	var comps: Array = []
	var inks: Array = []
	for s in range(1, 5):
		var c: Dictionary = Doc.compose(base, s)
		comps.append(c)
		inks.append(Doc.render_ink(c, 160))
	var all_differ := true
	for i in range(4):
		for j in range(i + 1, 4):
			all_differ = all_differ and str(comps[i]["ops"]) != str(comps[j]["ops"]) and inks[i].get_data() != inks[j].get_data()
	check("Test A: four document seeds give four different documents (content and ink)", all_differ)
	check("documents are not blank", inks[0].get_data().size() == 160 * roundi(160.0 * 297.0 / 210.0) * 4)
	var ink_pixels := 0
	var data: PackedByteArray = inks[0].get_data()
	for i in range(3, data.size(), 4):
		if data[i] > 8:
			ink_pixels += 1
	check("the ink layer contains ink", ink_pixels > 200)

	check("same seed and settings give an identical document", str(Doc.compose(base, 2)["ops"]) == str(comps[1]["ops"]))
	check("same seed gives identical ink pixels", Doc.render_ink(Doc.compose(base, 2), 160).get_data() == inks[1].get_data())

	var in_bounds := true
	var empty_style := ""
	for style in Doc.STYLES:
		for s in range(6):
			var cfg := base.duplicate()
			cfg["style"] = style
			var c: Dictionary = Doc.compose(cfg, s)
			if c["ops"].is_empty():
				empty_style = style
			for op in c["ops"]:
				if op["t"] == "text":
					var r: Rect2 = text_rect(op)
					if r.position.x < 0.0 or r.position.y < 0.0 or r.end.x > 210.0 or r.end.y > 297.0:
						in_bounds = false
				elif op["t"] == "line":
					for p in op["pts"]:
						if p.x < -1.0 or p.y < -1.0 or p.x > 211.0 or p.y > 298.0:
							in_bounds = false
	check("all 8 templates compose a non-empty document (empty: '%s')" % empty_style, empty_style == "")
	check("all content stays inside the paper boundary", in_bounds)

	var overlap := false
	for style in ["letter", "diary", "personal"]:
		for s in range(8):
			var cfg := base.duplicate()
			cfg["style"] = style
			var texts: Array = []
			for op in Doc.compose(cfg, s)["ops"]:
				if op["t"] == "text":
					texts.append(text_rect(op))
			for i in range(texts.size()):
				for j in range(i + 1, texts.size()):
					if texts[i].intersects(texts[j]):
						overlap = true
	check("text does not overlap text in the templates that do not ask for it", not overlap)

	var with_embed := base.duplicate()
	with_embed["embed"] = [{"x": 50.0, "y": 60.0, "ch": "S", "cell": 1.6}]
	var ce: Dictionary = Doc.compose(with_embed, 1)
	var last: Dictionary = ce["ops"][ce["ops"].size() - 1]
	check("an embedded letter is added as the last operation at the given place", last["text"] == "S" and last["x"] == 50.0 and last["y"] == 60.0)

	# Appearance.
	var ink: Image = inks[0]
	var params: Dictionary = Appearance.default_params()
	var t1: Image = Appearance.bake(ink, params, 5)
	var t1b: Image = Appearance.bake(ink, params, 5)
	var t2: Image = Appearance.bake(ink, params, 6)
	check("the baked texture has the ink size and is opaque RGB8", t1.get_width() == ink.get_width() and t1.get_height() == ink.get_height() and t1.get_format() == Image.FORMAT_RGB8)
	check("same appearance seed gives the same texture", t1.get_data() == t1b.get_data())
	check("another appearance seed gives another texture", t1.get_data() != t2.get_data())
	var other_ink: Image = inks[1]
	check("another document under the same appearance seed gives another texture", Appearance.bake(other_ink, params, 5).get_data() != t1.get_data())
	var sum := 0.0
	var bytes: PackedByteArray = t1.get_data()
	for i in range(0, bytes.size(), 3):
		sum += float(bytes[i])
	var mean_r: float = sum / float(bytes.size() / 3) / 255.0
	check("the paper is light (mean red %.2f)" % mean_r, mean_r > 0.55 and mean_r < 0.99)
	var plain: Dictionary = {"grain": 0.0, "fiber": 0.0, "discoloration": 0.0, "stains": 0, "ink_fade": 0.0, "wrinkles": 0.0, "folds": 0, "water_damage": 0.0, "edge_aging": 0.0}
	var clean: Image = Appearance.bake(ink, plain, 5)
	var blank: Image = Appearance.bake(Image.create_empty(ink.get_width(), ink.get_height(), false, Image.FORMAT_RGBA8), plain, 5)
	var diff := 0
	var cd: PackedByteArray = clean.get_data()
	var bd: PackedByteArray = blank.get_data()
	for i in range(0, cd.size(), 3):
		if absi(int(cd[i]) - int(bd[i])) > 20:
			diff += 1
	check("ink shows on the paper (dark pixels where the ink layer has ink)", diff > 200)
	var fresh_a: Image = Appearance.bake(ink, plain, 1)
	var fresh_b: Image = Appearance.bake(ink, plain, 2)
	check("with every effect off the appearance seed changes nothing visible but the grain-free paper", fresh_a.get_data() == fresh_b.get_data())
