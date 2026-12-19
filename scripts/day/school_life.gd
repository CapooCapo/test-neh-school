extends Node3D
# The school full of people by day (Ngày 2). Seats come from the generated map itself: every
# student chair (SchoolChair_01) and teacher's desk (metal_office_desk) placed by
# tools/build_map.gd, read back from RuntimeGeometry, room by room (the map's room_catalog).
#  - "class": students on most chairs of every classroom, computer room, lab, lecture, art and
#    music room, a teacher at the front; teachers at the staff room's desks; readers in the library.
#  - "break": classes empty; groups chatting round the courtyard, on the benches, in the corridors
#    and on the front lawn, students walking between them; readers stay in the library.
#  - "clubs": after school, the clubs' busiest time: the computer, lab, art and music rooms and the
#    club rooms full of members with an adviser, a queue and onlookers at the long jump, rings of
#    students kicking a shuttlecock in the yard, groups and walkers, more readers in the library.
#  - "empty": the classrooms right after the last period.
# Seated people hold one pose (no animation updates); everyone far away or on another floor is
# hidden. By day the rooms' dark ceiling slabs get a pale ceiling under them.
const Crowd := preload("res://scripts/day/day_crowd.gd")
const CLASS_KINDS := ["classroom", "computer", "lab", "lecture", "art", "music"]
const ADULT_LOOKS := ["Male_Adult_14", "Female_Adult_11", "Female_Adult_05", "Male_Adult_02", "Male_Adult_06", "Female_Adult_07"]
# Rooms the day runs itself (A-103, the canteen, the club room, the guard's camera room A-106)
# or keeps shut (the principal).
const SKIP := [103, 106, 108, 206, 1104]
const FILL := 0.6
const PER_ROOM := 14
const SEE := 42.0
const STOREY := 3.9
const CHAIR_MESH := "SchoolChair_01_Mesh"
const DESK_MESH := "metal_office_desk_Cube_002"
const BENCH_MESH := "bench_Mesh bench"
# Where groups stand at lunch: courtyard round the fountain, front lawn, corridors on two floors.
const GROUPS := [
	Vector3(-6.5, 0.05, 20.0), Vector3(6.0, 0.05, 27.5), Vector3(-5.5, 0.05, 38.0), Vector3(6.5, 0.05, 41.0),
	Vector3(0.0, 0.05, 50.5), Vector3(-9.0, 0.05, 58.0), Vector3(4.0, 0.05, 64.0), Vector3(-4.5, 0.05, 70.0),
	Vector3(-20.0, 0.05, 7.6), Vector3(-6.0, 0.05, 7.6), Vector3(24.0, 0.05, 7.6),
	Vector3(-20.0, 3.95, 7.6), Vector3(6.0, 3.95, 7.6), Vector3(23.5, 3.95, 30.0), Vector3(-23.5, 3.95, 22.0),
	Vector3(-23.5, 0.05, 38.0), Vector3(23.5, 0.05, 26.0),
	Vector3(-12.0, 0.05, 30.0), Vector3(12.5, 0.05, 33.5), Vector3(-11.0, 0.05, 46.0), Vector3(11.5, 0.05, 48.0),
	Vector3(-14.0, 0.05, 66.0), Vector3(16.0, 0.05, 68.0), Vector3(-1.5, 0.05, 32.0), Vector3(9.0, 0.05, 7.6),
	Vector3(-12.0, 3.95, 7.6), Vector3(16.0, 3.95, 7.6), Vector3(23.5, 3.95, 12.0), Vector3(-23.5, 3.95, 32.0),
]
# Ground-floor places students walk between (the yard, the lawn, the corridor, the canteen's door).
const WANDER := [
	Vector3(0.0, 0.05, 14.0), Vector3(-8.0, 0.05, 24.0), Vector3(8.0, 0.05, 24.0), Vector3(0.0, 0.05, 44.0),
	Vector3(-10.0, 0.05, 52.0), Vector3(10.0, 0.05, 52.0), Vector3(0.0, 0.05, 62.0), Vector3(1.5, 0.05, 74.0),
	Vector3(-24.0, 0.05, 7.6), Vector3(0.0, 0.05, 7.6), Vector3(24.0, 0.05, 7.6), Vector3(22.0, 0.05, 49.0),
	Vector3(-22.0, 0.05, 25.0), Vector3(-6.0, 0.05, 70.0)]
const BREAK_WALKERS := 16
const CLUB_WALKERS := 18
const CLUB_KINDS := ["computer", "lab", "art", "music", "club"]
const CLUB_FILL := 0.6
# Rings kicking a shuttlecock (đá cầu) in the yard after school.
const SHUTTLE_RINGS := [Vector3(-7.0, 0.05, 56.0), Vector3(6.5, 0.05, 30.0), Vector3(-8.0, 0.05, 33.0)]
# The long jump (long_jump.gd): a queue beside the runway, onlookers by the pit.
const JUMP_LANE_X := 11.0
const JUMP_QUEUE := [Vector3(12.9, 0.05, 72.5), Vector3(12.9, 0.05, 71.4), Vector3(12.9, 0.05, 70.3), Vector3(13.6, 0.05, 69.2), Vector3(12.9, 0.05, 68.1)]
const JUMP_WATCH := [Vector3(8.6, 0.05, 61.5), Vector3(8.4, 0.05, 60.2), Vector3(8.7, 0.05, 58.9), Vector3(13.6, 0.05, 59.6), Vector3(13.4, 0.05, 61.0)]
# Club room A-206 (club_room.gd) gets more members after school, by its mat and the door.
const CLUB_ROOM_GROUPS := [Vector3(-28.5, 3.95, 46.5), Vector3(-28.0, 3.95, 40.5), Vector3(-31.0, 3.95, 52.5)]
var world: Node3D
var crowd: Crowd
var rng := RandomNumberGenerator.new()
var extra_seats := {}
var mode := ""
var people: Array[Node3D] = []
var library_readers: Array[Node3D] = []
var cull_clock := 0.0
var chairs := {}
var desks := {}

func setup(school: Node3D, day_crowd: Crowd, seats := {}) -> void:
	world = school
	crowd = day_crowd
	extra_seats = seats
	name = "SchoolLife"
	rng.seed = crowd.rng.randi()
	_index_furniture()
	_ceilings()

func rooms() -> Array:
	return world.get_meta("room_catalog", [])

static func in_room(room: Dictionary, at: Vector3) -> bool:
	var center: Vector3 = room.center
	var size: Vector2 = room.size
	return absf(at.x - center.x) < size.x * 0.5 - 0.1 and absf(at.z - center.z) < size.y * 0.5 - 0.1 and at.y >= center.y - 0.3 and at.y < center.y + 2.0

# Chairs (with the yaw a sitter faces: towards the desk) and teachers' desks, by room number.
func _index_furniture() -> void:
	var all_chairs: Array = []
	var all_desks: Array = []
	if not world.has_node("RuntimeGeometry"):
		return
	for batch in world.get_node("RuntimeGeometry").get_children():
		var mesh_name: String = batch.multimesh.mesh.resource_name
		if mesh_name != CHAIR_MESH and mesh_name != DESK_MESH: continue
		for pose: Transform3D in batch.multimesh.placements:
			if pose.basis.get_scale().length() < 0.01: continue
			var at: Vector3 = batch.global_transform * pose.origin
			var z_axis: Vector3 = (batch.global_transform.basis * pose.basis).z
			var yaw := atan2(z_axis.x, z_axis.z)
			if mesh_name == CHAIR_MESH:
				all_chairs.append([at, yaw])
			else:
				all_desks.append([at, yaw])
	for room in rooms():
		chairs[room.number] = all_chairs.filter(func(c: Array) -> bool: return in_room(room, c[0]))
		desks[room.number] = all_desks.filter(func(d: Array) -> bool: return in_room(room, d[0]))

func seats_of(number: int) -> Array:
	return extra_seats.get(number, chairs.get(number, []))

# A pale ceiling under each room's dark slab, by day.
func _ceilings() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.74, 0.74, 0.7)
	paint.roughness = 0.95
	paint.emission_enabled = true
	paint.emission = Color(0.74, 0.74, 0.7)
	paint.emission_energy_multiplier = 0.04
	for room in rooms():
		var mesh := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(room.size.x - 0.3, 0.02, room.size.y - 0.3)
		mesh.mesh = plate
		mesh.material_override = paint
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.position = room.center + Vector3(0, 3.57, 0)
		mesh.name = "Ceiling%d" % room.number
		add_child(mesh)

func set_mode(next: String) -> void:
	if next == mode:
		return
	mode = next
	for body in people:
		if is_instance_valid(body):
			crowd.stop(body)
			body.queue_free()
	people.clear()
	match next:
		"class": _fill_classes()
		"break": _fill_break()
		"clubs": _fill_clubs()
	if library_readers.is_empty() and next != "empty":
		_fill_library()
	if next == "clubs":
		_fill_library(4)
	cull_clock = 0.0

func _hold(body: Node3D) -> void:
	# Seated: the pose is set once and kept, so the clip need not run.
	body.animation.active = false
	body.set_meta("held", true)

func _sit(look: String, seat: Array, list: Array[Node3D], top := 0.47) -> Node3D:
	var body: Node3D = crowd.spawn(look, seat[0])
	crowd.seat(body, seat[0], seat[1])
	if not is_equal_approx(top, Crowd.SEAT_TOP):
		body.sit_on(top)
	_hold(body)
	list.append(body)
	return body

func _fill_classes() -> void:
	for room in rooms():
		if room.number in SKIP: continue
		var seats: Array = seats_of(room.number).duplicate()
		if room.kind in CLASS_KINDS:
			var count := mini(PER_ROOM, ceili(seats.size() * FILL))
			for i in range(count):
				var seat: Array = seats.pop_at(rng.randi_range(0, seats.size() - 1))
				_sit(Crowd.STUDENT_LOOKS[rng.randi() % Crowd.STUDENT_LOOKS.size()], seat, people, 0.62 if extra_seats.has(room.number) else Crowd.SEAT_TOP)
			_teacher(room)
		elif room.kind == "staff":
			for i in range(mini(4, seats.size())):
				_sit(ADULT_LOOKS[rng.randi() % ADULT_LOOKS.size()], seats.pop_at(rng.randi_range(0, seats.size() - 1)), people)
		elif room.kind == "infirmary":
			var nurse: Node3D = crowd.spawn("Female_Adult_05", room.center + Vector3(1.5, 0.05, 0), rng.randf() * TAU)
			people.append(nurse)

# The teacher stands between the teacher's desk and the board, facing the class.
func _teacher(room: Dictionary) -> void:
	var list: Array = desks.get(room.number, [])
	var at: Vector3 = room.center
	var toward_board := -1.0
	if not list.is_empty():
		at = list[0][0]
		toward_board = signf(at.z - room.center.z)
	var spot := at + Vector3(0.9, 0.05, toward_board * 0.6)
	var teacher: Node3D = crowd.spawn(ADULT_LOOKS[rng.randi() % ADULT_LOOKS.size()], spot, 0.0 if toward_board < 0.0 else PI)
	teacher.play("talk")
	people.append(teacher)

func _fill_library(more := 0) -> void:
	for room in rooms():
		if room.kind != "library": continue
		var seats: Array = seats_of(room.number).duplicate()
		var taken: Array = library_readers.map(func(b: Node3D) -> Vector3: return b.global_position)
		seats = seats.filter(func(seat: Array) -> bool: return taken.all(func(at: Vector3) -> bool: return Vector2(at.x - seat[0].x, at.z - seat[0].z).length() > 0.3))
		var count := more if more > 0 else 5
		for i in range(mini(count, seats.size())):
			_sit(_student(), seats.pop_at(rng.randi_range(0, seats.size() - 1)), library_readers if more == 0 else people)

func _student() -> String:
	return Crowd.STUDENT_LOOKS[rng.randi() % Crowd.STUDENT_LOOKS.size()]

# A group of `size` standing round `center`, facing in, chatting.
func _group(center: Vector3, size: int, radius := 0.85) -> void:
	for i in range(size):
		var angle := TAU * i / size + rng.randf_range(-0.3, 0.3)
		var at: Vector3 = center + Vector3(cos(angle), 0, sin(angle)) * radius * rng.randf_range(0.85, 1.1)
		var face: Vector3 = center - at
		var body: Node3D = crowd.spawn(_student(), at, atan2(face.x, face.z))
		body.play("talk" if (i + size) % 2 == 0 else "idle")
		people.append(body)

# Students walking from one place to the next, on and on.
func _walkers(count: int) -> void:
	for i in range(count):
		var from: Vector3 = WANDER[rng.randi_range(0, WANDER.size() - 1)] + Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5))
		var body: Node3D = crowd.spawn(_student(), from, rng.randf() * TAU)
		people.append(body)
		_wander(body)

func _wander(body: Node3D) -> void:
	if not is_instance_valid(body) or not people.has(body):
		return
	var to: Vector3 = WANDER[rng.randi_range(0, WANDER.size() - 1)] + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2))
	crowd.walk(body, to, rng.randf_range(1.0, 1.4), _wander.bind(body))

# After school: the clubs at their busiest.
func _fill_clubs() -> void:
	for room in rooms():
		if room.number in SKIP or not room.kind in CLUB_KINDS: continue
		var seats: Array = seats_of(room.number).duplicate()
		if seats.is_empty(): continue
		var count := mini(PER_ROOM, ceili(seats.size() * CLUB_FILL))
		for i in range(count):
			_sit(_student(), seats.pop_at(rng.randi_range(0, seats.size() - 1)), people, 0.62 if extra_seats.has(room.number) else Crowd.SEAT_TOP)
		_teacher(room)
	for center in CLUB_ROOM_GROUPS:
		_group(center, rng.randi_range(3, 4), 0.75)
	for at in JUMP_QUEUE:
		var body: Node3D = crowd.spawn(_student(), at, PI)
		body.play("idle")
		people.append(body)
	for at in JUMP_WATCH:
		var face: Vector3 = Vector3(JUMP_LANE_X, 0, at.z) - at
		var body: Node3D = crowd.spawn(_student(), at, atan2(face.x, face.z))
		body.play("talk" if rng.randf() < 0.5 else "idle")
		people.append(body)
	for center in SHUTTLE_RINGS:
		_group(center, 6, 1.6)
	for i in range(GROUPS.size()):
		if rng.randf() < 0.7:
			_group(GROUPS[i], rng.randi_range(2, 4))
	_walkers(CLUB_WALKERS)

func _fill_break() -> void:
	for center in GROUPS:
		_group(center, rng.randi_range(3, 5))
	_walkers(BREAK_WALKERS)
	# Two to a bench in the courtyard.
	for batch in world.get_node("RuntimeGeometry").get_children() if world.has_node("RuntimeGeometry") else []:
		if batch.multimesh.mesh.resource_name != BENCH_MESH: continue
		for pose: Transform3D in batch.multimesh.placements:
			var at: Vector3 = batch.global_transform * pose.origin
			if at.y > 1.0 or absf(at.x) < 15.0 or rng.randf() < 0.35: continue
			var along: Vector3 = (batch.global_transform.basis * pose.basis).x.normalized()
			var z_axis: Vector3 = (batch.global_transform.basis * pose.basis).z
			for side in [-0.45, 0.45]:
				_sit(Crowd.STUDENT_LOOKS[rng.randi() % Crowd.STUDENT_LOOKS.size()], [at + along * side + Vector3(0, 0.03, 0), atan2(z_axis.x, z_axis.z)], people, 0.42)

func population() -> int:
	return people.size() + library_readers.size()

func _process(delta: float) -> void:
	cull_clock -= delta
	if cull_clock > 0.0 or world == null:
		return
	cull_clock = 0.4
	var eye: Vector3 = world.player.global_position
	for list in [people, library_readers]:
		for body in list:
			if not is_instance_valid(body): continue
			var flat := Vector2(body.global_position.x - eye.x, body.global_position.z - eye.z).length()
			var same_floor := absf(body.global_position.y - eye.y) < STOREY * 0.7
			body.visible = flat < SEE and (same_floor or flat < 16.0)
			# Out of sight, a standing clip need not run either.
			if not body.has_meta("held"):
				body.animation.active = body.visible
