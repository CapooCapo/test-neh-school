extends SceneTree
# godot --headless --path . --script tools/validate_pp_tear.gd
# Acceptance tests B (different tear patterns, boundary preserved), D (no gaps or overlaps), F (reproducible).
const Tear := preload("res://scripts/paper_puzzle/tear_gen.gd")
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

func polys_text(r: Dictionary) -> String:
	var s := ""
	for piece in r["pieces"]:
		s += str(piece["polygon"])
	return s

func run() -> void:
	var cfg: Dictionary = Tear.default_config()
	var W: float = cfg["width"]
	var H: float = cfg["height"]
	var r: Dictionary = Tear.generate(cfg, 5)
	check("a tear pattern is generated", not r.is_empty())
	if r.is_empty():
		return
	var v: Dictionary = Tear.validate(r)
	check("validate: simple polygons, symmetric neighbours, shared boundaries, exact area", v["ok"])
	if not v["ok"]:
		print(v["errors"])
	check("14 fragments as configured", r["pieces"].size() == 14)

	# Test D: every point of the paper belongs to exactly one fragment.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	for _i in range(3000):
		var pt := Vector2(rng.randf() * W, rng.randf() * H)
		var hits := 0
		for piece in r["pieces"]:
			if Geometry2D.is_point_in_polygon(pt, piece["polygon"]):
				hits += 1
		if hits != 1:
			bad += 1
	check("3000 random points each lie in exactly one fragment (no gap, no overlap)", bad == 0)
	var total := 0.0
	for piece in r["pieces"]:
		total += float(piece["area"])
	check("fragment areas add up to the paper area", absf(total - W * H) < 0.01)

	# The outer rectangle is not a tear: its four corners are vertices and no border vertex is displaced.
	var corners := [Vector2(0, 0), Vector2(W, 0), Vector2(W, H), Vector2(0, H)]
	var corners_ok := true
	for corner in corners:
		var found := false
		for piece in r["pieces"]:
			if piece["polygon"].has(corner):
				found = true
		corners_ok = corners_ok and found
	check("all four paper corners are fragment vertices", corners_ok)
	var border_ok := true
	for piece in r["pieces"]:
		var poly: PackedVector2Array = piece["polygon"]
		for i in range(poly.size()):
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var on_a: bool = absf(a.x) < 0.001 or absf(a.x - W) < 0.001 or absf(a.y) < 0.001 or absf(a.y - H) < 0.001
			var on_b: bool = absf(b.x) < 0.001 or absf(b.x - W) < 0.001 or absf(b.y) < 0.001 or absf(b.y - H) < 0.001
			if on_a and on_b and not ((absf(a.x) < 0.001 and absf(b.x) < 0.001) or (absf(a.x - W) < 0.001 and absf(b.x - W) < 0.001) or (absf(a.y) < 0.001 and absf(b.y) < 0.001) or (absf(a.y - H) < 0.001 and absf(b.y - H) < 0.001)):
				border_ok = false
	check("edges lying on the paper border are straight (the exterior is never torn)", border_ok)

	# Shared boundaries: both neighbours contain exactly the same points.
	var shared_ok := true
	for key in r["boundaries"]:
		var bd: Dictionary = r["boundaries"][key]
		var pa: PackedVector2Array = r["pieces"][bd["a"]]["polygon"]
		var pb: PackedVector2Array = r["pieces"][bd["b"]]["polygon"]
		for q in bd["points"]:
			shared_ok = shared_ok and pa.has(q) and pb.has(q)
	check("each tear is the same set of points in both neighbours", shared_ok)

	var min_ratio := 99.0
	for piece in r["pieces"]:
		min_ratio = minf(min_ratio, float(piece["area"]) / (W * H / 14.0))
	check("no fragment is a sliver (smallest is at least 20 percent of the mean)", min_ratio >= 0.2)

	# Test B: other tear seeds give other patterns, each still valid and covering the same paper.
	var r2: Dictionary = Tear.generate(cfg, 6)
	var r3: Dictionary = Tear.generate(cfg, 7)
	check("tear seeds 5, 6 and 7 all give different patterns", polys_text(r) != polys_text(r2) and polys_text(r2) != polys_text(r3) and polys_text(r) != polys_text(r3))
	check("the other patterns are valid too", Tear.validate(r2)["ok"] and Tear.validate(r3)["ok"])

	# Test F: reproducibility.
	check("same seed and settings give an identical pattern", polys_text(Tear.generate(cfg, 5)) == polys_text(r))
	var other := cfg.duplicate()
	other["irregularity"] = 0.9
	check("a changed setting changes the pattern", polys_text(Tear.generate(other, 5)) != polys_text(r))

	# Different counts, sizes and irregularity must all work.
	var fails := 0
	var runs := 0
	for count in [6, 10, 14, 20, 28]:
		for irr in [0.3, 0.6, 1.0]:
			for s in range(10):
				var c := cfg.duplicate()
				c["count"] = count
				c["irregularity"] = irr
				var res: Dictionary = Tear.generate(c, s)
				runs += 1
				if res.is_empty() or not Tear.validate(res)["ok"] or res["pieces"].size() != count:
					fails += 1
	check("150 combinations of count, irregularity and seed all produce valid patterns (%d failed)" % fails, fails == 0)
	var small := cfg.duplicate()
	small["width"] = 100.0
	small["height"] = 100.0
	check("a different paper size works", Tear.validate(Tear.generate(small, 3))["ok"])
