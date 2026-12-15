extends SceneTree
# Road graph and routing: the graph is connected, Dijkstra and A* agree with a brute-force oracle,
# routes follow real road geometry, and rush hour changes both the time and (sometimes) the route.
# Reads the Layout of town.tscn without running the town, so it is fast and needs no display.
const Plan := preload("res://scripts/town/town_plan.gd")
const Graph := preload("res://scripts/town/road_graph.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	var town: Node = load("res://scenes/town.tscn").instantiate()
	var plan: RefCounted = Plan.new(town.get_node("Layout").definitions())
	var graph: RefCounted = Graph.new(plan)
	print("graph: %d nodes, %d edges, %d roads" % [graph.node_count(), graph.edge_count(), plan.roads.size()])
	_junctions(plan, graph)
	_connectivity(plan, graph)
	_oracle(graph)
	_geometry(plan, graph)
	_time(graph)
	_search_effort(graph)
	_trace(graph)
	_temporary_stops(plan, graph)
	town.free()
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

func _junctions(plan: RefCounted, graph: RefCounted) -> void:
	print("\n-- junctions")
	var long_runs := 0
	for junction in graph.junction_runs:
		var flag := ""
		if junction.samples >= graph.LONG_RUN and junction.gap > 2.0:
			flag = "  <-- long run, roads may run side by side"
			long_runs += 1
		print("  %-16s x %-16s run %2d  gap %.1f m%s" % [junction.a, junction.b, junction.samples, junction.gap, flag])
	check(graph.junction_runs.size() >= plan.roads.size() - 1, "at least as many junctions as a connected network needs (%d)" % graph.junction_runs.size())
	check(long_runs == 0, "no junction is a long run of two parallel roads (%d)" % long_runs)
	# A road end that touches nothing but lies close to another road is a gap in the map, not a dead end.
	var near_miss := 0
	for r in range(plan.roads.size()):
		var road: Dictionary = plan.roads[r]
		for at in [0, road.path.size() - 1]:
			var node: int = graph.stop_at(r, at)
			var roads_here := {}
			for stop_list in range(plan.roads.size()):
				for stop in graph.road_stops[stop_list]:
					if stop.node == node:
						roads_here[stop_list] = true
			if roads_here.size() > 1:
				continue
			var closest := INF
			var other := ""
			for q in range(plan.roads.size()):
				if q == r:
					continue
				for point in plan.roads[q].path:
					var d: float = road.path[at].distance_to(point)
					if d < closest:
						closest = d
						other = plan.roads[q].name
			var edge_of_map := "(map edge)" if closest > 12.0 else "<-- NEAR MISS"
			print("  dead end: %-16s %s  nearest road %s %.1f m %s" % [road.name, "start" if at == 0 else "end  ", other, closest, edge_of_map])
			if closest <= 12.0:
				near_miss += 1
	check(near_miss == 0, "no road ends within 12 m of another road without joining it (%d)" % near_miss)
	for r in range(plan.roads.size()):
		check(graph.road_stops[r].size() >= 2, "road has at least two nodes: " + plan.roads[r].name)

func _connectivity(plan: RefCounted, graph: RefCounted) -> void:
	print("\n-- connectivity")
	var home: int = graph.place_node("home")
	var reached: PackedInt32Array = graph.reachable(home)
	check(reached.size() == graph.node_count(), "every node is reachable from home (%d of %d)" % [reached.size(), graph.node_count()])
	for place in plan.places:
		check(graph.place_node(place.id) in reached, "place reachable: " + place.id)
	var gate: int = graph.stop_at(plan.road_named("Đường Đồng Muối").index, plan.road_named("Đường Đồng Muối").path.size() - 1)
	var ride: Dictionary = graph.route(home, gate)
	check(ride.found, "home to the school gate has a route")
	print("  home -> school gate: %.1f s, %.0f m, %d nodes" % [ride.seconds, ride.length, ride.nodes.size()])
	check(ride.seconds > 25.0 and ride.seconds < 120.0, "planned ride home to school is plausible next to the 32 s test ride")

# Floyd-Warshall on the same graph is the oracle for every pair.
func _oracle(graph: RefCounted) -> void:
	print("\n-- oracle")
	var count: int = graph.node_count()
	var matrix := PackedFloat64Array()
	matrix.resize(count * count)
	matrix.fill(INF)
	for a in range(count):
		matrix[a * count + a] = 0.0
		for edge in graph.adjacency[a]:
			matrix[a * count + edge.to] = minf(matrix[a * count + edge.to], graph.edge_seconds(edge))
	for k in range(count):
		for a in range(count):
			var via: float = matrix[a * count + k]
			if is_inf(via):
				continue
			for b in range(count):
				var total: float = via + matrix[k * count + b]
				if total < matrix[a * count + b]:
					matrix[a * count + b] = total
	var wrong_dijkstra := 0
	var wrong_astar := 0
	var asymmetric := 0
	var pairs := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for _n in range(400):
		var a := rng.randi_range(0, count - 1)
		var b := rng.randi_range(0, count - 1)
		var d: Dictionary = graph.route(a, b)
		var s: Dictionary = graph.route(a, b, -1.0, true)
		var back: Dictionary = graph.route(b, a)
		pairs += 1
		if absf(d.seconds - matrix[a * count + b]) > 0.01:
			wrong_dijkstra += 1
		if absf(s.seconds - matrix[a * count + b]) > 0.01:
			wrong_astar += 1
		if absf(d.seconds - back.seconds) > 0.01:
			asymmetric += 1
	check(wrong_dijkstra == 0, "Dijkstra equals Floyd-Warshall on %d random pairs (%d wrong)" % [pairs, wrong_dijkstra])
	check(wrong_astar == 0, "A* equals Floyd-Warshall on the same pairs (%d wrong)" % wrong_astar)
	check(asymmetric == 0, "roads are two-way: a to b costs the same as b to a (%d differ)" % asymmetric)

func _geometry(plan: RefCounted, graph: RefCounted) -> void:
	print("\n-- geometry")
	var home: int = graph.place_node("home")
	var broken := 0
	var gaps := 0
	for place in plan.places:
		var ride: Dictionary = graph.route(home, graph.place_node(place.id))
		if not ride.found:
			broken += 1
			continue
		var line: PackedVector2Array = ride.polyline
		for i in range(1, line.size()):
			if line[i].distance_to(line[i - 1]) > plan.STEP * 2.5:
				gaps += 1
		var drawn := 0.0
		for i in range(1, line.size()):
			drawn += line[i].distance_to(line[i - 1])
		if absf(drawn - ride.length) > ride.length * 0.2 + 4.0:
			broken += 1
	check(broken == 0, "every route's drawn line is as long as its edges say (%d off)" % broken)
	check(gaps == 0, "route lines have no jumps between samples (%d jumps)" % gaps)

func _time(graph: RefCounted) -> void:
	print("\n-- time of day")
	var home: int = graph.place_node("home")
	var pho: int = graph.place_node("pho")
	var market: int = graph.place_node("market")
	var calm: Dictionary = graph.route(home, market, 10 * 60.0)
	var rush: Dictionary = graph.route(home, market, 7 * 60.0 + 40.0)
	print("  home -> market  calm 10:00 %.1f s   rush 07:40 %.1f s" % [calm.seconds, rush.seconds])
	check(rush.seconds >= calm.seconds, "rush hour never makes a trip faster")
	var free: Dictionary = graph.route(home, market)
	check(absf(free.seconds - calm.seconds) < 0.01, "outside rush hour the clock changes nothing")
	# Crossing the boundary mid-edge: a long edge entered just before rush must cost more than free flow.
	var main_edge := {}
	for list in graph.adjacency:
		for edge in list:
			if edge.kind == "main" and edge.length > main_edge.get("length", 0.0):
				main_edge = edge
	var before: float = graph.edge_seconds(main_edge, 7 * 60.0 - 0.2)
	var free_edge: float = graph.edge_seconds(main_edge)
	var inside: float = graph.edge_seconds(main_edge, 7 * 60.0 + 10.0)
	check(before > free_edge and before < inside, "an edge entered just before rush is slowed only for the part inside it")
	# FIFO: leaving later never arrives earlier, for every minute of the day on a handful of trips.
	var fifo_broken := 0
	var changed := 0
	var checked := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for _n in range(40):
		var a := rng.randi_range(0, graph.node_count() - 1)
		var b := rng.randi_range(0, graph.node_count() - 1)
		var last_arrival := -INF
		var first_route := PackedInt32Array()
		var differs := false
		for minute in range(7 * 60, 22 * 60, 7):
			var ride: Dictionary = graph.route(a, b, float(minute))
			var arrival: float = minute + ride.seconds * graph.GAME_MINUTES_PER_SECOND
			if arrival < last_arrival - 0.0001:
				fifo_broken += 1
			last_arrival = arrival
			if first_route.is_empty():
				first_route = ride.nodes
			elif ride.nodes != first_route:
				differs = true
		checked += 1
		if differs:
			changed += 1
	check(fifo_broken == 0, "FIFO holds: leaving later never arrives earlier (%d violations)" % fifo_broken)
	print("  the best route changes with the hour on %d of %d random trips" % [changed, checked])
	check(changed > 0, "rush hour changes the best route on at least one trip")
	var matrix: PackedFloat32Array = graph.cost_matrix(PackedInt32Array([home, pho, market]))
	check(matrix[0] == 0.0 and absf(matrix[1] - matrix[3]) < 0.01, "cost matrix has a zero diagonal and is symmetric")

func _search_effort(graph: RefCounted) -> void:
	print("\n-- search effort")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var dijkstra_total := 0
	var astar_total := 0
	var worse := 0
	for _n in range(200):
		var a := rng.randi_range(0, graph.node_count() - 1)
		var b := rng.randi_range(0, graph.node_count() - 1)
		var d: Dictionary = graph.route(a, b)
		var s: Dictionary = graph.route(a, b, -1.0, true)
		dijkstra_total += d.settled
		astar_total += s.settled
		if s.settled > d.settled:
			worse += 1
	print("  nodes settled over 200 trips: Dijkstra %d, A* %d (%.0f%%)" % [dijkstra_total, astar_total, 100.0 * astar_total / maxf(dijkstra_total, 1)])
	check(astar_total <= dijkstra_total, "A* settles no more nodes than Dijkstra overall")

# The recorded steps must replay into exactly the answer the search gave.
func _trace(graph: RefCounted) -> void:
	print("\n-- trace for the phone's algorithm view")
	var home: int = graph.place_node("home")
	var market: int = graph.place_node("market")
	for astar in [false, true]:
		var name := "A*" if astar else "Dijkstra"
		var ride: Dictionary = graph.route(home, market, 9 * 60.0, astar, true)
		var best := {}
		var settled := PackedInt32Array()
		var last_cost := -1.0
		var ordered := true
		for event in ride.events:
			if event.kind == "relax":
				best[event.to] = event.cost
			else:
				if not astar and event.cost < last_cost - 0.0001:
					ordered = false
				last_cost = event.cost
				settled.append(event.node)
		check(settled == ride.expanded, name + ": the settle events are exactly the nodes it expanded, in order")
		check(absf(best[market] - ride.seconds) < 0.01, name + ": replaying the relax events ends at the route's time")
		if not astar:
			check(ordered, "Dijkstra settles nodes in non-decreasing time, the visible 'wave' the view will show")
		print("  %s: %d events (%d settled, %d relaxed)" % [name, ride.events.size(), ride.settled, ride.relaxed])
	# A fixed path ridden at rush hour takes at least as long as the route chosen for rush hour.
	var free: Dictionary = graph.route(home, market)
	var rush: Dictionary = graph.route(home, market, 7 * 60.0 + 40.0)
	check(absf(graph.path_seconds(rush.edges, 7 * 60.0 + 40.0) - rush.seconds) < 0.01, "path_seconds re-times a route exactly")
	check(graph.path_seconds(free.edges, 7 * 60.0 + 40.0) >= rush.seconds - 0.01, "the free-flow path is never faster than the route picked for rush hour")
	check(graph.edge_polyline(rush.edges[0]).size() >= 2, "an edge has a drawable line")
	check(graph.route(home, market).events.is_empty(), "no events are recorded unless asked (no cost when not animating)")

# "You are here" is a temporary node: after release the graph is exactly as before.
func _temporary_stops(plan: RefCounted, graph: RefCounted) -> void:
	print("\n-- temporary stops")
	var home: int = graph.place_node("home")
	var market: int = graph.place_node("market")
	var before: Dictionary = graph.route(home, market)
	var nodes: int = graph.node_count()
	var edges: int = graph.edge_count()
	var mark: int = graph.checkpoint()
	var here: int = graph.stop_near(Vector2(-100.0, 5.0))
	check(graph.node_count() > nodes, "a stop away from any node adds one (%d -> %d)" % [nodes, graph.node_count()])
	var from_here: Dictionary = graph.route(here, market)
	check(from_here.found, "a route starts from the temporary stop")
	graph.release(mark)
	check(graph.node_count() == nodes and graph.edge_count() == edges, "release restores the node and edge counts")
	var after: Dictionary = graph.route(home, market)
	check(absf(after.seconds - before.seconds) < 0.001 and after.nodes == before.nodes, "routes are unchanged after release")
