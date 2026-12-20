extends Node3D
# The people of a school day (Ngày 2): students walking in from the gate, classmates in A-103,
# the three friends who walk to class with Peter, and the teacher at the board.
# Townsfolk (town_person.gd) look along +Z and play idle / walk / talk / sit; walkers follow the
# school's navigation mesh and are moved here, all in one loop.
const Person := preload("res://scripts/town/town_person.gd")
const WALK := 1.35
const FRIEND_WALK := 1.25
# A friend waits for Peter while he is further behind than this.
const FRIEND_WAIT := 6.0
const SEAT_TOP := 0.47
const STUDENT_LOOKS := ["Male_Child_01", "Female_Child_01", "Male_Adult_01", "Female_Adult_02", "Male_Adult_02", "Female_Adult_12", "Male_Adult_06", "Female_Adult_05"]
# Hunt team's friends (hunt_team.gd FRIENDS) and their seats round Peter's.
const FRIENDS := [["Ba Rô", "Male_Child_01"], ["Huna", "Female_Child_01"], ["Bơ Tồ", "Male_Adult_08"]]
var world: Node3D
var rng := RandomNumberGenerator.new()
# {body, path, at, speed, wait_for, arrive}
var walkers: Array[Dictionary] = []
var friends: Array[Node3D] = []
var classmates: Array[Node3D] = []
var teacher: Node3D

func setup(school: Node3D, seed_value := 0) -> void:
	world = school
	name = "DayCrowd"
	rng.seed = seed_value if seed_value != 0 else randi()

static func person(look: String) -> Node3D:
	var body: Node3D = Person.new()
	body.look = look
	body.height = 1.5 if look.contains("Child") else 1.62
	return body

func spawn(look: String, at: Vector3, yaw := 0.0) -> Node3D:
	var body := person(look)
	add_child(body)
	body.global_position = at
	body.rotation.y = yaw
	return body

# Sits someone on the chair whose seat is over `chair` (floor height), facing along `yaw`.
func seat(body: Node3D, chair: Vector3, yaw: float) -> void:
	body.global_position = chair
	body.rotation.y = yaw
	body.play("sit")
	body.sit_on(SEAT_TOP)

# Up from a chair: the seated clip's offsets undone.
func stand(body: Node3D) -> void:
	body.visual.position = Vector3(0, body.standing_y, 0)
	body.play("idle")

func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var map: RID = world.get_world_3d().navigation_map
	var route := NavigationServer3D.map_get_path(map, from, to, true)
	if route.is_empty():
		route = PackedVector3Array([from, to])
	return route

# Walks `body` to `to` along the navigation mesh; `arrive` runs on arrival.
func walk(body: Node3D, to: Vector3, speed := WALK, arrive := Callable(), wait_for: Node3D = null) -> void:
	stop(body)
	if body.motion == "sit":
		stand(body)
	body.play("walk")
	walkers.append({"body": body, "path": path(body.global_position, to), "at": 1, "speed": speed, "arrive": arrive, "wait_for": wait_for})

func stop(body: Node3D) -> void:
	for i in range(walkers.size() - 1, -1, -1):
		if walkers[i].body == body:
			walkers.remove_at(i)

func walking(body: Node3D) -> bool:
	for walker in walkers:
		if walker.body == body:
			return true
	return false

func _physics_process(delta: float) -> void:
	if world == null or not world.simulation_active():
		return
	for i in range(walkers.size() - 1, -1, -1):
		var walker: Dictionary = walkers[i]
		if not is_instance_valid(walker.body):
			walkers.remove_at(i)
			continue
		var body: Node3D = walker.body
		var waiting: bool = walker.wait_for != null and walker.wait_for.global_position.distance_to(body.global_position) > FRIEND_WAIT
		if waiting:
			if body.motion != "idle":
				body.play("idle")
			var back: Vector3 = walker.wait_for.global_position - body.global_position
			body.rotation.y = lerp_angle(body.rotation.y, atan2(back.x, back.z), minf(1.0, delta * 4.0))
			continue
		if body.motion != "walk":
			body.play("walk")
		var route: PackedVector3Array = walker.path
		var step: float = walker.speed * delta
		while step > 0.0 and walker.at < route.size():
			var goal: Vector3 = route[walker.at]
			var flat := Vector3(goal.x - body.global_position.x, 0, goal.z - body.global_position.z)
			var length := flat.length()
			if length <= step:
				body.global_position = Vector3(goal.x, goal.y, goal.z)
				step -= length
				walker.at += 1
			else:
				body.global_position += flat / length * step
				body.global_position.y = goal.y
				body.rotation.y = lerp_angle(body.rotation.y, atan2(flat.x, flat.z), minf(1.0, delta * 8.0))
				step = 0.0
		if walker.at >= route.size():
			walkers.remove_at(i)
			body.play("idle")
			if walker.arrive.is_valid():
				walker.arrive.call()

# Students already crossing the yard at 06:30, each to a block A door; gone once inside.
func fill_yard(count: int, doors: Array) -> void:
	for i in range(count):
		var at := Vector3(rng.randf_range(-9.0, 9.0), 0.05, rng.randf_range(40.0, 74.0))
		var body := spawn(STUDENT_LOOKS[rng.randi() % STUDENT_LOOKS.size()], at)
		var door: Vector3 = doors[rng.randi() % doors.size()]
		walk(body, door + Vector3(rng.randf_range(-0.6, 0.6), 0, 0), WALK * rng.randf_range(0.85, 1.15), body.queue_free)

func add_friends(start: Vector3, peter: Node3D) -> void:
	for i in range(FRIENDS.size()):
		var body := spawn(FRIENDS[i][1], start + Vector3(-1.6 + i * 1.6, 0, -1.8 - (i % 2) * 0.8), PI)
		body.name = FRIENDS[i][0]
		body.set_meta("peter", peter)
		friends.append(body)

# To their chairs; with `follow`, each waits whenever Peter falls behind.
func walk_friends_to(seats: Array, yaw: float, follow := true) -> void:
	for i in range(friends.size()):
		var body: Node3D = friends[i]
		var chair: Vector3 = seats[i]
		walk(body, chair, FRIEND_WALK, seat.bind(body, chair, yaw), body.get_meta("peter") if follow else null)

func fill_class(seats: Array, yaw: float) -> void:
	for chair in seats:
		var body := spawn(STUDENT_LOOKS[rng.randi() % STUDENT_LOOKS.size()], chair)
		seat(body, chair, yaw)
		classmates.append(body)

func set_teacher(look: String, at: Vector3, yaw: float) -> Node3D:
	if is_instance_valid(teacher):
		teacher.queue_free()
	teacher = person(look)
	teacher.height = 1.7
	add_child(teacher)
	teacher.global_position = at
	teacher.rotation.y = yaw
	return teacher

func clear_teacher() -> void:
	if is_instance_valid(teacher):
		teacher.queue_free()
	teacher = null

func clear_class() -> void:
	for body in classmates:
		if is_instance_valid(body):
			body.queue_free()
	classmates.clear()
	if is_instance_valid(teacher):
		teacher.queue_free()
	teacher = null
