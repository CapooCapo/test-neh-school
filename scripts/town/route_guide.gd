extends Node
# Guidance to a place of the town, drawn where the player looks: the fastest route from where they stand
# (RoadGraph, at the town clock) as a blue ribbon on the road, as the line on the paper map, and as a
# short turn-by-turn text. One guide serves whichever quest line is being followed: a parcel of the
# courier job, the office, or a place picked on the phone's map.
const TRAIL_WIDTH := 0.9
const TRAIL_LIFT := 0.07
const TRAIL_COLOUR := Color(0.16, 0.50, 1.0, 0.8)
const ARRIVED_WITHIN := 10.0
var world: Node3D
var text := ""
var arrived := false
var _trail: MeshInstance3D

func setup(town: Node3D) -> void:
	world = town

# Works the route out from the player's position to graph node `target` and shows it.
func follow(target: int) -> void:
	var graph: RefCounted = world.road_graph
	var at: Vector3 = world.player.global_position
	var here: int = graph.set_here(Vector2(at.x, at.z))
	if here == target:
		clear()
		text = "Bạn đã tới nơi."
		arrived = true
		return
	var route: Dictionary = graph.route(here, target, float(world.minutes), true)
	if not route.found:
		clear()
		return
	arrived = route.length < ARRIVED_WITHIN
	world.hud.route_line = route.polyline
	_show_trail(route.polyline)
	text = "Bạn đã tới nơi." if arrived else "%d giây · %d m · %s" % [int(round(route.seconds)), int(route.length), _turn(route.edges)]

func clear() -> void:
	text = ""
	arrived = false
	world.hud.route_line = PackedVector2Array()
	_show_trail(PackedVector2Array())

func trail() -> MeshInstance3D:
	return _trail

func _turn(edges: Array) -> String:
	var plan: RefCounted = world.plan
	var first: String = plan.roads[edges[0].road].name
	var travelled := 0.0
	for edge in edges:
		var road_name: String = plan.roads[edge.road].name
		if road_name != first:
			return "đi theo %s, rẽ vào %s sau %d m" % [first, road_name, int(travelled)]
		travelled += edge.length
	return "đi thẳng theo %s" % first

# The route as a flat ribbon a hand above the ground. An empty line takes it away.
func _show_trail(line: PackedVector2Array) -> void:
	if _trail == null:
		_trail = MeshInstance3D.new()
		_trail.name = "RouteTrail"
		_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = TRAIL_COLOUR
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_trail.material_override = material
		world.add_child(_trail)
	if line.size() < 2:
		_trail.mesh = null
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(line.size()):
		var before: Vector2 = line[maxi(i - 1, 0)]
		var after: Vector2 = line[mini(i + 1, line.size() - 1)]
		var along := (after - before).normalized()
		var side := Vector2(-along.y, along.x) * TRAIL_WIDTH * 0.5
		for sign in [-1.0, 1.0]:
			var at: Vector2 = line[i] + side * sign
			tool.add_vertex(Vector3(at.x, world.plan.ground(line[i]) + TRAIL_LIFT, at.y))
	_trail.mesh = tool.commit()
