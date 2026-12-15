extends Node
# Night 2's guard: the prologue's guard (security_guard.gd: torch sight, hearing, navmesh walking)
# on a long patrol inside the school. Every OUT_EVERY game minutes indoors he walks one round of
# the grounds and the back yard, then goes back in: the time to break the cement.
signal caught
signal went_out
signal came_in

const Guard := preload("res://scripts/security_guard.gd")
const F1 := 0.05
const F2 := 3.95
# Game minutes he stays indoors between two rounds outside.
const OUT_EVERY := Vector2(15.0, 20.0)
const HOME := Vector3(14.0, F1, 7.5)
# Indoors: both halls of the ground floor, a turn upstairs, the sealed doorway's corridor.
const INSIDE := [
	{"at": Vector3(14.0, F1, 7.5), "look": 1.5},
	{"at": Vector3(0.0, F2, 7.5), "look": 2.0},
	{"at": Vector3(1.5, F2, -22.0), "look": 2.0},
	{"at": Vector3(-20.0, F2, -40.5), "look": 2.0},
	{"at": Vector3(-21.0, F1, -40.5), "look": 2.5},
	{"at": Vector3(-35.0, F1, -40.5), "look": 2.5},
	{"at": Vector3(-39.5, F1, -10.0), "look": 1.5},
	{"at": Vector3(-23.5, F1, 30.0), "look": 2.0},
	{"at": Vector3(-30.0, F1, 7.5), "look": 1.5},
	{"at": Vector3(1.5, F1, -20.0), "look": 1.5},
	{"at": Vector3(21.0, F1, -40.5), "look": 1.5},
	{"at": Vector3(39.5, F1, -15.0), "look": 1.5},
	{"at": Vector3(23.5, F1, 30.0), "look": 2.0},
]
# Outdoors: out by the main entrance, the west garden, the service yard, past the shed in the back
# yard, round the east side and the front, and in again.
const OUTSIDE := [
	{"at": Vector3(0.0, F1, 20.0), "look": 2.0},
	{"at": Vector3(-46.0, F1, 30.0), "look": 2.0},
	{"at": Vector3(-46.0, F1, -5.0), "look": 1.5},
	{"at": Vector3(-44.0, F1, -43.0), "look": 2.0},
	{"at": Vector3(-37.5, F1, -56.0), "look": 1.5},
	{"at": Vector3(-18.0, F1, -66.0), "look": 2.5},
	{"at": Vector3(15.0, F1, -70.0), "look": 1.5},
	{"at": Vector3(46.0, F1, -30.0), "look": 1.5},
	{"at": Vector3(46.0, F1, 20.0), "look": 1.5},
	{"at": Vector3(20.0, F1, 60.0), "look": 1.5},
	{"at": Vector3(0.0, F1, 12.0), "look": 1.0},
]
# Ground-floor footprints of the buildings (x, z, width, depth): where "indoors" is.
const BUILDINGS := [
	Rect2(-38, -12, 76, 21), Rect2(-38, 8, 16, 48), Rect2(22, 8, 16, 48), Rect2(-1.5, -39, 6, 35),
	Rect2(-32, -62, 64, 39), Rect2(-41, -42, 3, 50), Rect2(38, -42, 3, 50), Rect2(-41, -42, 9, 3), Rect2(32, -42, 9, 3),
]
# Once he has found the broken cement he is on his guard: he walks faster, goes back past the
# sealed doorway every few stops and looks longer there, and goes out to the grounds less often.
# Heard but not seen is never caught: noises bring him to look, his eyes do the rest.
const HEARING_CAP := 0.85
const ALERT_STOP := {"at": Vector3(-33.0, F1, -40.4), "look": 4.0}
const ALERT_EVERY := 3
const ALERT_PACE := 2.9
const ALERT_OUT_SCALE := 1.5
var alert := false
var world: Node3D
var guard: Guard
var out_round := false
# While a scene drives him (the shed), the schedule leaves him alone.
var scripted := false
var next_out := 0.0
var rng := RandomNumberGenerator.new()

func setup(school: Node3D) -> void:
	world = school
	name = "CementGuard"
	guard = Guard.new()
	world.add_child(guard)
	guard.setup(world, world.progression)
	guard.caught.connect(func() -> void: caught.emit())

# Back on his indoor patrol from `at`, the next round outside some minutes after `minute`.
func start(minute: float, at := HOME) -> void:
	guard.stop()
	guard.place(at, at + Vector3(0, 0, -1))
	guard.hunting = true
	guard.catch_on_sight = true
	guard.sensing = true
	guard.hearing_cap = HEARING_CAP
	guard.patrol = inside_patrol()
	guard.patrol_index = _nearest(guard.patrol, at)
	guard.patrol_pace = ALERT_PACE if alert else Guard.HUNT_WALK
	out_round = false
	next_out = minute + _out_gap()
	guard.run([])

# His indoor stops; on his guard, the broken doorway after every ALERT_EVERY of them.
func inside_patrol() -> Array:
	if not alert:
		return INSIDE.duplicate()
	var stops: Array = []
	for i in range(INSIDE.size()):
		stops.append(INSIDE[i])
		if i % ALERT_EVERY == ALERT_EVERY - 1:
			stops.append(ALERT_STOP)
	return stops

func set_alert(on: bool) -> void:
	if alert == on:
		return
	alert = on
	guard.patrol_pace = ALERT_PACE if on else Guard.HUNT_WALK
	if not out_round and guard.patrol != OUTSIDE:
		var at := guard.global_position
		guard.patrol = inside_patrol()
		guard.patrol_index = _nearest(guard.patrol, at)

func _out_gap() -> float:
	return rng.randf_range(OUT_EVERY.x, OUT_EVERY.y) * (ALERT_OUT_SCALE if alert else 1.0)

func stop() -> void:
	guard.stop()

func tick(minute: float) -> void:
	if not guard.visible or scripted:
		return
	if not out_round and minute >= next_out and not guard.busy_with("face"):
		out_round = true
		guard.patrol = OUTSIDE.duplicate()
		guard.patrol_index = 0
		went_out.emit()
	elif out_round and guard.patrol == OUTSIDE and guard.patrol_index >= OUTSIDE.size():
		# The last stop (the entrance) is queued: after it the indoor patrol takes over.
		guard.patrol = inside_patrol()
		guard.patrol_index = _nearest(guard.patrol, OUTSIDE[-1].at)
	elif out_round and guard.patrol != OUTSIDE and indoors(guard.global_position):
		out_round = false
		next_out = minute + _out_gap()
		came_in.emit()

# Out on his round: about how many seconds of walking and looking before he is back indoors (the
# rest of the round stop by stop, as the crow flies, a little longer for the turns); -1 indoors.
func seconds_until_back() -> float:
	if not outside_now(): return -1.0
	var length := 0.0
	var waits := 0.0
	var at := guard.global_position
	if guard.patrol == OUTSIDE:
		for i in range(maxi(0, guard.patrol_index - 1), OUTSIDE.size()):
			length += at.distance_to(OUTSIDE[i].at)
			waits += OUTSIDE[i].look
			at = OUTSIDE[i].at
	length += at.distance_to(HOME)
	return length * 1.15 / Guard.HUNT_WALK + waits

func outside_now() -> bool:
	return guard.visible and not indoors(guard.global_position)

static func indoors(at: Vector3) -> bool:
	for rect: Rect2 in BUILDINGS:
		if rect.has_point(Vector2(at.x, at.z)):
			return true
	return false

static func _nearest(stops: Array, at: Vector3) -> int:
	var best := 0
	for i in range(stops.size()):
		if at.distance_to(stops[i].at) < at.distance_to(stops[best].at):
			best = i
	return best
