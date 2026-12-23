extends Node
# Guidance to a place of the town: the fastest route from where the player stands (RoadGraph, at the
# town clock), the next turn on it, the line on the paper map and a short text. The phone,
# docked in the corner of the screen (home_phone.gd, phone_maps.gd set_live), shows it. One guide serves whichever quest line is being
# followed: a parcel of the courier job, the office, or a place picked on the phone's map.
const ARRIVED_WITHIN := 10.0
# A junction bends the way at least this much before it is called a turn, measured this far from it.
const TURN_ANGLE := 0.5
const TURN_REACH := 6.0
# "Ting" once, this many seconds of riding (and at least this many metres) before a turn.
const CHIME_SECONDS := 2.2
const CHIME_METRES := 14.0
const ARRIVED := "Bạn đã tới nơi."
var world: Node3D
var text := ""
var arrived := false
# Where to, and a second line about it ("Kiện 1/4"), as the caller names them.
var label := ""
var detail := ""
# The route shown now (RoadGraph.route); empty for none.
var route := {}
# The next thing to do on it: {"kind": "left", "right" or "arrive", "angle", "distance", "road", "node"}.
var next := {}
var _chimed := -1
var _chime: AudioStreamPlayer

func setup(town: Node3D) -> void:
	world = town
	_chime = AudioStreamPlayer.new()
	_chime.stream = load("res://assets/audio/phone_ding.wav")
	_chime.volume_db = -16.0
	add_child(_chime)

func active() -> bool:
	return not route.is_empty() or arrived

# Works the route out from the player's position to graph node `target` and shows it.
func follow(target: int, to := "", about := "") -> void:
	var graph: RefCounted = world.road_graph
	var at: Vector3 = world.player.global_position
	var here: int = graph.set_here(Vector2(at.x, at.z))
	var found: Dictionary = {} if here == target else graph.route(here, target, float(world.minutes), true)
	if here != target and not found.found:
		clear()
		return
	label = to
	detail = about
	arrived = here == target or found.length < ARRIVED_WITHIN
	route = found
	next = {} if found.is_empty() else _next_turn(found)
	world.hud.route_line = PackedVector2Array() if found.is_empty() else found.polyline
	text = ARRIVED if arrived else "%d giây · %d m · %s" % [int(round(found.seconds)), int(found.length), say_next()]
	_tick_chime()

func clear() -> void:
	text = ""
	arrived = false
	label = ""
	detail = ""
	route = {}
	next = {}
	world.hud.route_line = PackedVector2Array()

# "Rẽ phải vào Hẻm 27", "Đi thẳng theo Hẻm 27".
static func words(step: Dictionary) -> String:
	if step.is_empty():
		return ""
	if step.kind == "arrive":
		return "Đi thẳng theo %s" % step.road
	return "Rẽ %s vào %s" % ["trái" if step.kind == "left" else "phải", step.road]

# The next turn with its distance, for the phone and the text.
func say_next() -> String:
	var said := words(next)
	return said if next.is_empty() or next.kind == "arrive" else "%s sau %d m" % [said, int(next.distance)]

# The route from where the player is now (it is worked out only a few times a second).
func ahead() -> PackedVector2Array:
	if route.is_empty():
		return PackedVector2Array()
	var line: PackedVector2Array = route.polyline
	var me := Vector2(world.player.global_position.x, world.player.global_position.z)
	var best := INF
	var from := 0
	var start := me
	for i in range(line.size() - 1):
		var close := Geometry2D.get_closest_point_to_segment(me, line[i], line[i + 1])
		if me.distance_squared_to(close) < best:
			best = me.distance_squared_to(close)
			from = i
			start = close
	# Points crowded at a junction would bend the thick line into spikes.
	var rest := PackedVector2Array([start])
	for i in range(from + 1, line.size()):
		if i == line.size() - 1 or line[i].distance_to(rest[-1]) > 2.0:
			rest.append(line[i])
	return rest

func _next_turn(found: Dictionary) -> Dictionary:
	var graph: RefCounted = world.road_graph
	var plan: RefCounted = world.plan
	var travelled := 0.0
	for i in range(found.edges.size() - 1):
		travelled += found.edges[i].length
		var into: PackedVector2Array = graph.edge_polyline(found.edges[i])
		into.reverse()
		var out: PackedVector2Array = graph.edge_polyline(found.edges[i + 1])
		# x to the east, z to the south: a positive angle is a right turn.
		var angle := (-_heading(into)).angle_to(_heading(out))
		if absf(angle) >= TURN_ANGLE:
			return {"kind": "right" if angle > 0.0 else "left", "angle": angle, "distance": travelled,
				"road": plan.roads[found.edges[i + 1].road].name, "node": found.nodes[i + 1]}
	return {"kind": "arrive", "angle": 0.0, "distance": found.length, "road": plan.roads[found.edges[-1].road].name, "node": -1}

# Which way a line sets off, looking TURN_REACH along it.
func _heading(line: PackedVector2Array) -> Vector2:
	var gone := 0.0
	for i in range(1, line.size()):
		gone += line[i].distance_to(line[i - 1])
		if gone >= TURN_REACH:
			return (line[i] - line[0]).normalized()
	return (line[-1] - line[0]).normalized()

func _tick_chime() -> void:
	if next.is_empty() or next.kind == "arrive" or next.node == _chimed or not world.player.riding():
		return
	if next.distance <= maxf(CHIME_METRES, absf(world.player.speed) * CHIME_SECONDS):
		_chimed = next.node
		_chime.play()
