extends RefCounted
# The town's roads as a weighted graph: the phone's navigation app and the delivery job plan on it.
#
# The town scene only stores each road as a poly-line, so the graph is derived from the geometry:
#   1. a junction is where two roads come within reach of each other (crossings and T-junctions),
#   2. a dead end is the first or last sample of a road,
#   3. a stop is any extra point on a road (a shop door, a parcel address) added on demand.
# Between two consecutive nodes of one road runs an edge whose weight is *time*, not metres:
# length / riding speed of that kind of road, slowed by rush hour (see RUSH). Roads are two-way.
#
# Routing is Dijkstra with a binary heap, or A* (straight-line distance at top speed, which never
# overestimates, so it finds the same route while settling fewer nodes). Passing a departure time
# makes the search time-dependent: an edge is crossed at the speed of the clock *while* crossing it,
# which keeps the FIFO property (leaving later never arrives earlier) that Dijkstra needs.
const JOIN_REACH := 3.0       # metres; two roads join where their centre-lines come this close (crossing or T)
const JOIN_RUN := 4           # samples; hits further apart than this on one road are another junction
const MERGE := 2              # a stop within this many samples of an existing node reuses that node
const LONG_RUN := 10          # a junction this many samples long is probably two roads running side by side
# Planned riding speed in m/s: a courier keeps well under the scooter's 15 m/s top speed.
const SPEED := {"main": 12.0, "bridge": 9.0, "country": 13.0, "street": 9.0, "alley": 5.0}
# Rush hours, in minutes of the day. Factor multiplies speed; kinds not listed are unaffected.
const RUSH := [
	{"from": 7 * 60, "to": 8 * 60 + 30, "factor": {"main": 0.55, "bridge": 0.45, "street": 0.75}},
	{"from": 11 * 60 + 30, "to": 13 * 60, "factor": {"main": 0.70, "bridge": 0.60, "street": 0.85}},
	{"from": 16 * 60 + 30, "to": 18 * 60 + 30, "factor": {"main": 0.50, "bridge": 0.40, "street": 0.70}},
]
# The town clock moves one minute per 30 s of riding (town_world.REAL_SECONDS_PER_MINUTE).
const GAME_MINUTES_PER_SECOND := 1.0 / 30.0

var plan: RefCounted
var positions: Array[Vector2] = []
var labels: Array[String] = []
var road_stops: Array = []      # per road: [{"at": sample index, "node": id}], sorted by "at"
var adjacency: Array = []       # per node: [{"to", "length", "road", "kind", "from_at", "to_at"}]
var place_nodes := {}           # place id -> node
var junction_runs: Array = []   # diagnostics: every junction found, with the length of the run of hits
var max_speed := 0.0
# How fast the clock runs while riding; a delivery shift speeds it up, which makes rush hour bite.
var minutes_per_second := GAME_MINUTES_PER_SECOND
var _here_mark := -1
var _dirty := true
var _parent := PackedInt32Array()
var _raw := {}

class MinHeap:
	var keys := PackedFloat64Array()
	var items := PackedInt32Array()

	func size() -> int:
		return keys.size()

	func push(key: float, item: int) -> void:
		keys.append(key)
		items.append(item)
		var i := keys.size() - 1
		while i > 0:
			var up := (i - 1) >> 1
			if keys[up] <= keys[i]:
				break
			_swap(i, up)
			i = up

	func pop() -> int:
		var top := items[0]
		var last := keys.size() - 1
		keys[0] = keys[last]
		items[0] = items[last]
		keys.resize(last)
		items.resize(last)
		var i := 0
		while true:
			var left := 2 * i + 1
			var right := left + 1
			var small := i
			if left < keys.size() and keys[left] < keys[small]:
				small = left
			if right < keys.size() and keys[right] < keys[small]:
				small = right
			if small == i:
				break
			_swap(i, small)
			i = small
		return top

	func _swap(a: int, b: int) -> void:
		var key := keys[a]
		keys[a] = keys[b]
		keys[b] = key
		var item := items[a]
		items[a] = items[b]
		items[b] = item

func _init(town_plan: RefCounted) -> void:
	plan = town_plan
	for value in SPEED.values():
		max_speed = maxf(max_speed, value)
	for road in plan.roads:
		road_stops.append([])
	_find_nodes()
	for place in plan.places:
		place_nodes[place.id] = stop_near(place.on, place.road)
	_rebuild()

# ---- building -------------------------------------------------------------------------------

func _raw_stop(road: int, at: int) -> int:
	var key := road * 1000000 + at
	if not _raw.has(key):
		_raw[key] = _parent.size()
		_parent.append(_parent.size())
	return _raw[key]

func _find(x: int) -> int:
	while _parent[x] != x:
		_parent[x] = _parent[_parent[x]]
		x = _parent[x]
	return x

func _union(a: int, b: int) -> void:
	_parent[_find(a)] = _find(b)

func _find_nodes() -> void:
	var count: int = plan.roads.size()
	var raw_road := {}
	var raw_at := {}
	for i in range(count):
		var road: Dictionary = plan.roads[i]
		for at in [0, road.path.size() - 1]:
			var id := _raw_stop(i, at)
			raw_road[id] = i
			raw_at[id] = at
	for i in range(count):
		for j in range(i + 1, count):
			var hit := _closest_hits(i, j)
			for entry in hit:
				var a := _raw_stop(i, entry.k)
				var b := _raw_stop(j, entry.l)
				raw_road[a] = i
				raw_at[a] = entry.k
				raw_road[b] = j
				raw_at[b] = entry.l
				_union(a, b)
				junction_runs.append({"a": plan.roads[i].name, "b": plan.roads[j].name, "samples": entry.run, "gap": entry.gap, "at": plan.roads[i].path[entry.k]})
	# Stops of one road that lie almost on top of each other are one node.
	for i in range(count):
		var ids: Array = []
		for id in raw_road:
			if raw_road[id] == i:
				ids.append(id)
		ids.sort_custom(func(a, b): return raw_at[a] < raw_at[b])
		for n in range(ids.size() - 1):
			if raw_at[ids[n + 1]] - raw_at[ids[n]] <= MERGE:
				_union(ids[n], ids[n + 1])
	var node_of := {}
	var sum := {}
	var members := {}
	for id in raw_road:
		var root := _find(id)
		var p: Vector2 = plan.roads[raw_road[id]].path[raw_at[id]]
		sum[root] = sum.get(root, Vector2.ZERO) + p
		members[root] = members.get(root, 0) + 1
	for root in sum:
		node_of[root] = positions.size()
		positions.append(sum[root] / members[root])
		labels.append("")
	for id in raw_road:
		road_stops[raw_road[id]].append({"at": raw_at[id], "node": node_of[_find(id)]})
	for stops in road_stops:
		stops.sort_custom(func(a, b): return a.at < b.at)

# Where road i and road j touch: one hit (sample on each) per junction.
func _closest_hits(i: int, j: int) -> Array:
	var ri: Dictionary = plan.roads[i]
	var rj: Dictionary = plan.roads[j]
	var reach_sq := JOIN_REACH * JOIN_REACH
	var best := {}
	for k in range(ri.path.size()):
		var p: Vector2 = ri.path[k]
		for l in range(rj.path.size()):
			var d := p.distance_squared_to(rj.path[l])
			if d <= reach_sq and (not best.has(k) or d < best[k].d):
				best[k] = {"l": l, "d": d}
	var keys := best.keys()
	keys.sort()
	var result: Array = []
	var group: Array = []
	for k in keys:
		if not group.is_empty() and k - group[-1] > JOIN_RUN:
			result.append(_best_of(group, best))
			group = []
		group.append(k)
	if not group.is_empty():
		result.append(_best_of(group, best))
	return result

func _best_of(group: Array, best: Dictionary) -> Dictionary:
	var pick: int = group[0]
	for k in group:
		if best[k].d < best[pick].d:
			pick = k
	return {"k": pick, "l": best[pick].l, "run": group[-1] - group[0] + 1, "gap": sqrt(best[pick].d)}

func _rebuild() -> void:
	adjacency = []
	for n in range(positions.size()):
		adjacency.append([])
	for r in range(road_stops.size()):
		var road: Dictionary = plan.roads[r]
		var stops: Array = road_stops[r]
		for n in range(stops.size() - 1):
			var a: Dictionary = stops[n]
			var b: Dictionary = stops[n + 1]
			if a.node == b.node:
				continue
			var length: float = road.along[b.at] - road.along[a.at]
			adjacency[a.node].append({"to": b.node, "length": length, "road": r, "kind": road.kind, "from_at": a.at, "to_at": b.at})
			adjacency[b.node].append({"to": a.node, "length": length, "road": r, "kind": road.kind, "from_at": b.at, "to_at": a.at})
	_dirty = false

# ---- stops ----------------------------------------------------------------------------------

# A node on `road` at sample `at`: an existing one when close enough, else a new stop splitting the edge.
func stop_at(road: int, at: int, label := "") -> int:
	var stops: Array = road_stops[road]
	for stop in stops:
		if absi(stop.at - at) <= MERGE:
			if label != "" and labels[stop.node] == "":
				labels[stop.node] = label
			return stop.node
	var node := positions.size()
	positions.append(plan.roads[road].path[at])
	labels.append(label)
	stops.append({"at": at, "node": node})
	stops.sort_custom(func(a, b): return a.at < b.at)
	_dirty = true
	return node

# The node at the kerb nearest `p`; `road_name` restricts the search to one road (empty: any road).
func stop_near(p: Vector2, road_name := "") -> int:
	var road := -1
	var at := -1
	var best := INF
	for r in range(plan.roads.size()):
		if road_name != "" and plan.roads[r].name != road_name:
			continue
		var path: PackedVector2Array = plan.roads[r].path
		for k in range(path.size()):
			var d := p.distance_squared_to(path[k])
			if d < best:
				best = d
				road = r
				at = k
	var node := stop_at(road, at)
	if _dirty:
		_rebuild()
	return node

# Temporary stops (the phone's "you are here") are the newest nodes: note the count, add them,
# and release back to it. Anything made after the checkpoint is forgotten, so keep results that
# mention such nodes only until the next release.
func checkpoint() -> int:
	return positions.size()

func release(mark: int) -> void:
	if positions.size() <= mark:
		return
	positions.resize(mark)
	labels.resize(mark)
	for r in range(road_stops.size()):
		road_stops[r] = road_stops[r].filter(func(stop): return stop.node < mark)
	_dirty = true

# The one "you are here" node shared by everything that plans from the player's position (the phone,
# the HUD guide). Each call moves it; stops that must outlive it have to exist before the first call.
func set_here(p: Vector2) -> int:
	if _here_mark >= 0:
		release(_here_mark)
	_here_mark = checkpoint()
	return stop_near(p)

func place_node(id: String) -> int:
	return place_nodes.get(id, -1)

# ---- time -----------------------------------------------------------------------------------

func congestion(kind: String, minute: float) -> float:
	for rush in RUSH:
		if minute >= rush.from and minute < rush.to:
			return rush.factor.get(kind, 1.0)
	return 1.0

# The next minute of the day after `minute` at which some road's speed changes.
func next_change(minute: float) -> float:
	var best := INF
	for rush in RUSH:
		for edge in [rush.from, rush.to]:
			if edge > minute and edge < best:
				best = edge
	return best

# Seconds to ride an edge when entering it at `minute` of the day (negative: free flow, no rush).
# The speed is re-read whenever the clock crosses a rush-hour boundary half way along the edge.
func edge_seconds(edge: Dictionary, minute := -1.0) -> float:
	var base: float = SPEED[edge.kind]
	if minute < 0.0:
		return edge.length / base
	var left: float = edge.length
	var at := minute
	var seconds := 0.0
	for _step in range(RUSH.size() * 2 + 2):
		var speed: float = base * congestion(edge.kind, at)
		var until := next_change(at)
		if is_inf(until):
			break
		var window := (until - at) / minutes_per_second
		if speed * window >= left:
			break
		left -= speed * window
		seconds += window
		at = until
	return seconds + left / (base * congestion(edge.kind, at))

# ---- routing --------------------------------------------------------------------------------

# Dijkstra from `from`; with `astar` and a goal, the straight-line estimate steers it. A goal of -1
# explores everything. Returns {"found", "seconds", "nodes", "polyline", "length", "settled", ...}.
# With `trace`, "events" lists every step in order so a screen can replay the search like a film:
#   {"kind": "relax", "from", "to", "road", "edge", "cost"}  an edge was tried and gave a better arrival time
#   {"kind": "settle", "node", "cost"}               a node's best time became final
func route(from: int, to: int, depart := -1.0, astar := false, trace := false) -> Dictionary:
	if _dirty:
		_rebuild()
	var count := positions.size()
	var dist := PackedFloat64Array()
	dist.resize(count)
	dist.fill(INF)
	var came: Array = []
	came.resize(count)
	var done := PackedByteArray()
	done.resize(count)
	var expanded := PackedInt32Array()
	var heap := MinHeap.new()
	var goal: Vector2 = positions[to] if to >= 0 else Vector2.ZERO
	var steer := astar and to >= 0
	dist[from] = 0.0
	heap.push(0.0, from)
	var relaxed := 0
	var events: Array = []
	while heap.size() > 0:
		var node := heap.pop()
		if done[node] == 1:
			continue
		done[node] = 1
		expanded.append(node)
		if trace:
			events.append({"kind": "settle", "node": node, "cost": dist[node]})
		if node == to:
			break
		var minute := depart + dist[node] * minutes_per_second if depart >= 0.0 else -1.0
		for edge in adjacency[node]:
			var next: int = edge.to
			if done[next] == 1:
				continue
			var arrive: float = dist[node] + edge_seconds(edge, minute)
			if arrive < dist[next]:
				dist[next] = arrive
				came[next] = {"from": node, "edge": edge}
				relaxed += 1
				if trace:
					events.append({"kind": "relax", "from": node, "to": next, "road": edge.road, "edge": edge, "cost": arrive})
				var estimate: float = positions[next].distance_to(goal) / max_speed if steer else 0.0
				heap.push(arrive + estimate, next)
	var result := {"algorithm": "astar" if steer else "dijkstra", "depart": depart, "from": from, "to": to,
		"settled": expanded.size(), "relaxed": relaxed, "expanded": expanded, "dist": dist, "events": events, "found": false}
	if to < 0:
		return result
	if is_inf(dist[to]):
		return result
	var nodes := PackedInt32Array([to])
	var edges: Array = []
	var at := to
	while at != from:
		var step: Dictionary = came[at]
		edges.push_front(step.edge)
		at = step.from
		nodes.insert(0, at)
	var polyline := PackedVector2Array()
	var length := 0.0
	for edge in edges:
		length += edge.length
		for point in edge_polyline(edge):
			if polyline.is_empty() or polyline[-1] != point:
				polyline.append(point)
	result.found = true
	result.seconds = dist[to]
	result.nodes = nodes
	result.edges = edges
	result.polyline = polyline
	result.length = length
	return result

# The drawn line of one edge: the road's samples between its two ends, in riding direction.
func edge_polyline(edge: Dictionary) -> PackedVector2Array:
	var path: PackedVector2Array = plan.roads[edge.road].path
	var line := PackedVector2Array()
	var step_by := 1 if edge.to_at >= edge.from_at else -1
	var k: int = edge.from_at
	while true:
		line.append(path[k])
		if k == edge.to_at:
			break
		k += step_by
	return line

# Ride seconds for a fixed list of edges (a route chosen earlier) when set off at `depart`.
func path_seconds(edges: Array, depart := -1.0) -> float:
	var seconds := 0.0
	for edge in edges:
		seconds += edge_seconds(edge, depart + seconds * minutes_per_second if depart >= 0.0 else -1.0)
	return seconds

# Ride seconds between every pair of `stops` (row-major), for planning the order of a round.
func cost_matrix(stops: PackedInt32Array, depart := -1.0) -> PackedFloat32Array:
	var matrix := PackedFloat32Array()
	matrix.resize(stops.size() * stops.size())
	for a in range(stops.size()):
		var all := route(stops[a], -1, depart)
		for b in range(stops.size()):
			matrix[a * stops.size() + b] = all.dist[stops[b]]
	return matrix

# Node ids reachable from `from` ignoring time: used to check the map has no islands.
func reachable(from: int) -> PackedInt32Array:
	return route(from, -1).expanded

func node_count() -> int:
	return positions.size()

func edge_count() -> int:
	if _dirty:
		_rebuild()
	var total := 0
	for list in adjacency:
		total += list.size()
	return total / 2
