extends Node3D
# The school shuttle (xe buýt đưa đón): the prologue's bus (town_arrival.gd) on its road between
# the NEH gate and the mouth of Hẻm 31, back and forth all day, waiting a while at each stop.
# At either stop E rides it to the other one: a short black, a few minutes, out at the far stop
# with the scooter brought along. Keeps right like the town's traffic.
const BUS := "res://assets/vehicles/town_bus/town_bus.glb"
# The salt road from the gate, the bridge, then Đường Bến Trầu to Hẻm 31 (town_arrival.gd ROUTE).
const ROUTE := [["Đường Đồng Muối", Vector2(254, 26), Vector2(130, -2)], ["Cầu Mây", Vector2(130, -2), Vector2(70, -2)], ["Đường Cổ Đằng", Vector2(70, -2), Vector2(65, -2)], ["Đường Bến Trầu", Vector2(60, 4), Vector2(60, 38)]]
const STOP_NAMES := ["Cổng Trường NEH", "Bến Trầu · Hẻm 31"]
const SMOOTHING := 4
const KEEP_RIGHT := 1.6
# The stop's sign and the place to wait, beside the road at each end.
const STOP_OUT := 4.6
const CRUISE := 10.0
const ACCEL := 1.2
const WAIT := 25.0
const RIDE_MINUTES := 7
var world: Node3D
var bus: Node3D
var body: AnimatableBody3D
var routes: Array = []
var lengths: Array[float] = []
var leg := 0
var travelled := 0.0
var waiting := 0.0
var stops: Array[Vector3] = []
var riding := false

func setup(town: Node3D) -> void:
	world = town
	name = "Shuttle"
	var centre := _centre()
	routes = [_offset(centre), _offset(_reversed(centre))]
	for route in routes:
		var total := 0.0
		for i in range(1, route.size()):
			total += route[i - 1].distance_to(route[i])
		lengths.append(total)
	bus = load(BUS).instantiate()
	add_child(bus)
	_add_body()
	for end in range(2):
		var at: Vector2 = centre[0] if end == 0 else centre[-1]
		var next: Vector2 = centre[mini(12, centre.size() - 1)] if end == 0 else centre[maxi(centre.size() - 13, 0)]
		var tangent := (next - at).normalized()
		var side := Vector2(-tangent.y, tangent.x)
		var spot := at + side * STOP_OUT
		stops.append(Vector3(spot.x, world.plan.ground(spot), spot.y))
		_build_stop(stops[end], atan2(side.x, side.y))
		world.add_interaction(stops[end], "Xe buýt đưa đón · đi %s" % STOP_NAMES[1 - end], ride.bind(end))
	# Starts waiting at the gate.
	leg = 1
	travelled = lengths[1]
	waiting = WAIT * 0.5
	_place()

func _centre() -> PackedVector2Array:
	var centre := PackedVector2Array()
	for part in ROUTE:
		var road: Dictionary = world.plan.road_named(part[0])
		if road.is_empty():
			continue
		var first: int = world.plan._closest_index(road, part[1])
		var last: int = world.plan._closest_index(road, part[2])
		var step := 1 if last >= first else -1
		var i := first
		while i != last:
			centre.append(road.path[i])
			i += step
	for round in range(SMOOTHING):
		var rounded := PackedVector2Array([centre[0]])
		for i in range(centre.size() - 1):
			rounded.append(centre[i].lerp(centre[i + 1], 0.25))
			rounded.append(centre[i].lerp(centre[i + 1], 0.75))
		rounded.append(centre[-1])
		centre = rounded
	return centre

static func _reversed(points: PackedVector2Array) -> PackedVector2Array:
	var back := PackedVector2Array()
	for i in range(points.size() - 1, -1, -1):
		back.append(points[i])
	return back

# Right of travel is (-tangent.y, tangent.x) with Z south.
static func _offset(centre: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(centre.size()):
		var tangent := (centre[mini(i + 8, centre.size() - 1)] - centre[maxi(i - 8, 0)]).normalized()
		points.append(centre[i] + Vector2(-tangent.y, tangent.x) * KEEP_RIGHT)
	return points

# A solid box round the bus, so nobody walks or rides through it.
func _add_body() -> void:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in bus.find_children("*", "MeshInstance3D", true, false):
		var local: AABB = bus.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = local if first else box.merge(local)
		first = false
	body = AnimatableBody3D.new()
	var shape := CollisionShape3D.new()
	var cube := BoxShape3D.new()
	cube.size = box.size if not first else Vector3(2.5, 3.0, 10.0)
	shape.shape = cube
	shape.position = box.get_center() if not first else Vector3(0, 1.5, 0)
	body.add_child(shape)
	bus.add_child(body)

func _build_stop(at: Vector3, yaw: float) -> void:
	var pole := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.05
	rod.bottom_radius = 0.05
	rod.height = 2.6
	pole.mesh = rod
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.45, 0.47, 0.5)
	pole.material_override = grey
	add_child(pole)
	pole.global_position = at + Vector3(0, 1.3, 0)
	var plate := MeshInstance3D.new()
	var board := BoxMesh.new()
	board.size = Vector3(0.7, 0.5, 0.04)
	plate.mesh = board
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.12, 0.35, 0.7)
	plate.material_override = blue
	add_child(plate)
	plate.global_position = at + Vector3(0, 2.45, 0)
	plate.rotation.y = yaw
	for face in [0.0, PI]:
		var label := Label3D.new()
		label.text = "XE BUÝT\nĐƯA ĐÓN"
		label.font_size = 40
		label.pixel_size = 0.004
		label.outline_size = 0
		label.double_sided = false
		add_child(label)
		label.global_position = at + Vector3(0, 2.45, 0) + Vector3(sin(yaw + face), 0, cos(yaw + face)) * 0.025
		label.rotation.y = yaw + face

func _at(route: PackedVector2Array, distance: float) -> Vector2:
	var left := distance
	for i in range(1, route.size()):
		var piece := route[i - 1].distance_to(route[i])
		if left <= piece:
			return route[i - 1].lerp(route[i], left / maxf(piece, 0.001))
		left -= piece
	return route[-1]

func _place() -> void:
	var route: PackedVector2Array = routes[leg]
	var here := _at(route, travelled)
	var ahead := _at(route, minf(travelled + 4.0, lengths[leg])) - here
	if ahead.length() < 0.05:
		ahead = here - _at(route, travelled - 2.0)
	bus.position = Vector3(here.x, world.plan.ground(here), here.y)
	bus.rotation.y = atan2(ahead.x, ahead.y)

func _physics_process(delta: float) -> void:
	if world == null or riding:
		return
	if waiting > 0.0:
		waiting -= delta
		return
	var left: float = lengths[leg] - travelled
	var speed := minf(CRUISE, minf(sqrt(2.0 * ACCEL * maxf(left, 0.0)) + 0.4, sqrt(2.0 * ACCEL * travelled) + 1.0))
	travelled = minf(lengths[leg], travelled + speed * delta)
	_place()
	if travelled >= lengths[leg]:
		leg = 1 - leg
		travelled = 0.0
		waiting = WAIT

# From stop `from` to the other one.
func ride(from: int) -> void:
	if riding or world.ending or world.story.talking_now():
		return
	riding = true
	var to := 1 - from
	world.phone.lower()
	world.player.enabled = false
	world.hud.banner.modulate.a = 0.0
	world.hud.banner.text = "Xe buýt đưa đón\n%s" % STOP_NAMES[to]
	var tween := create_tween()
	tween.tween_property(world.hud.fade, "modulate:a", 1.0, 0.6)
	tween.parallel().tween_property(world.hud.banner, "modulate:a", 1.0, 0.6)
	await tween.finished
	# The bus pulls in at the far stop, Peter steps off beside it.
	leg = 0 if to == 1 else 1
	travelled = lengths[leg]
	waiting = WAIT
	_place()
	var off: Vector3 = stops[to]
	world.player.global_position = off + Vector3(0, 0.1, 0)
	world.player.velocity = Vector3.ZERO
	if world.player.riding():
		world.player.speed = 0.0
		world.player._park()
	world.player.bike.global_position = off + (bus.global_position - off).normalized().cross(Vector3.UP) * 1.8
	world.spend(RIDE_MINUTES)
	await get_tree().create_timer(0.8).timeout
	var back := create_tween()
	back.tween_property(world.hud.fade, "modulate:a", 0.0, 0.7)
	back.parallel().tween_property(world.hud.banner, "modulate:a", 0.0, 0.6)
	await back.finished
	world.hud.banner.text = ""
	world.hud.banner.modulate.a = 1.0
	world.player.enabled = not world.ending
	riding = false
	world.hud.show_hint("Xuống xe ở %s · %s" % [STOP_NAMES[to], world.clock_text()], 4.0)
