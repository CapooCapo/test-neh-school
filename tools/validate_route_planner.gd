extends SceneTree
# The order planner against brute force over every permutation, on random cost matrices and on the
# town's real roads.
const Plan := preload("res://scripts/town/town_plan.gd")
const Graph := preload("res://scripts/town/road_graph.gd")
const Planner := preload("res://scripts/town/route_planner.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	_random()
	_town()
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

func _permutations(items: Array) -> Array:
	if items.size() <= 1:
		return [items.duplicate()]
	var result: Array = []
	for i in range(items.size()):
		var rest := items.duplicate()
		var head = rest.pop_at(i)
		for tail in _permutations(rest):
			result.append([head] + tail)
	return result

func _brute(matrix: PackedFloat32Array, n: int) -> float:
	var best := INF
	for order in _permutations(range(1, n)):
		best = minf(best, Planner.order_seconds(matrix, n, PackedInt32Array(order)))
	return best

func _random() -> void:
	print("-- random matrices")
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var wrong := 0
	var greedy_worse := 0
	var bad_orders := 0
	for _trial in range(120):
		var n := rng.randi_range(2, 8)
		var matrix := PackedFloat32Array()
		matrix.resize(n * n)
		for a in range(n):
			for b in range(n):
				matrix[a * n + b] = 0.0 if a == b else rng.randf_range(5.0, 60.0)
		var best: Dictionary = Planner.best_path(matrix, n)
		if absf(best.seconds - _brute(matrix, n)) > 0.01:
			wrong += 1
		var sorted_order := Array(best.order)
		sorted_order.sort()
		if sorted_order != range(1, n) or absf(Planner.order_seconds(matrix, n, best.order) - best.seconds) > 0.01:
			bad_orders += 1
		if Planner.greedy_path(matrix, n).seconds > best.seconds + 0.01:
			greedy_worse += 1
	check(wrong == 0, "Held-Karp equals brute force on 120 random matrices (%d wrong)" % wrong)
	check(bad_orders == 0, "the returned order visits every parcel once and adds up to the cost (%d bad)" % bad_orders)
	check(greedy_worse > 0, "nearest-first is beaten by the optimum on %d of 120 (otherwise there is nothing to teach)" % greedy_worse)
	check(Planner.best_path(PackedFloat32Array([0.0]), 1).order.is_empty(), "no parcels is an empty round")

func _town() -> void:
	print("\n-- the town's roads")
	var town: Node = load("res://scenes/town.tscn").instantiate()
	var plan: RefCounted = Plan.new(town.get_node("Layout").definitions())
	var graph: RefCounted = Graph.new(plan)
	check(not plan.place_lot("ship").is_empty(), "the Ship Siêu Siêu Tốc shop has a lot")
	var stops := PackedInt32Array([graph.place_node("ship")])
	for id in ["post", "pho", "cafe", "market", "chess"]:
		stops.append(graph.place_node(id))
	graph.minutes_per_second = 1.0
	var matrix: PackedFloat32Array = graph.cost_matrix(stops, 7 * 60.0 + 30.0)
	var n := stops.size()
	var best: Dictionary = Planner.best_path(matrix, n)
	var greedy: Dictionary = Planner.greedy_path(matrix, n)
	check(absf(best.seconds - _brute(matrix, n)) < 0.01, "on real roads Held-Karp equals brute force (%.1f s)" % best.seconds)
	print("  best %s = %.1f s, nearest-first %s = %.1f s" % [best.order, best.seconds, greedy.order, greedy.seconds])
	check(greedy.seconds >= best.seconds - 0.01, "nearest-first is never better than the optimum")
	town.free()
