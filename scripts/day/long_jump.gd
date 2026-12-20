extends "res://scripts/day/day_props.gd"
# The long jump on the east lawn by the gate (clear of the pink tree at x 17): a runway, a white take-off board and a sand pit.
# Signed up in the club room, the player gets three jumps: E at the start of the runway, run
# (Shift) and jump (Space) before the board. Over the board without jumping is a foul. The mark
# comes from the speed at take-off and how close to the board it was; the best is kept.
signal jumped(metres: float, foul: bool)
const RUN_START := Vector3(11.0, 0.0, 74.6)
const BOARD_Z := 63.3
const PIT_NEAR := 63.0
const PIT_FAR := 56.8
const LANE_X := 11.0
const LANE_HALF := 1.1
const TRIES := 3
# A take-off this far behind the board still counts.
const TAKEOFF_ZONE := 1.6
var start_spot: Node3D
var armed := false
var tries_left := 0
var best := 0.0
var last := -1.0
var last_foul := false
var was_floor := true
var mark: MeshInstance3D
var flag: Label3D
var airborne := false
var pending := -1.0
var skill := 0

func setup(school: Node3D) -> void:
	world = school
	name = "LongJump"
	var track := mat("tartan", Color(0.62, 0.22, 0.17))
	var white := mat("board_white", Color(0.95, 0.95, 0.92))
	var sand := mat("sand", Color(0.86, 0.76, 0.55))
	var edge := mat("pit_edge", Color(0.55, 0.42, 0.28))
	var length := RUN_START.z - BOARD_Z
	box(Vector3(LANE_HALF * 2.0, 0.02, length), Vector3(LANE_X, 0.01, BOARD_Z + length * 0.5), track)
	for side in [-1.0, 1.0]:
		box(Vector3(0.05, 0.021, length), Vector3(LANE_X + side * LANE_HALF, 0.012, BOARD_Z + length * 0.5), white)
	box(Vector3(LANE_HALF * 2.0, 0.025, 0.2), Vector3(LANE_X, 0.013, BOARD_Z), white)
	var pit_length := PIT_NEAR - PIT_FAR
	box(Vector3(2.8, 0.03, pit_length), Vector3(LANE_X, 0.015, PIT_FAR + pit_length * 0.5), sand)
	for side in [-1.0, 1.0]:
		box(Vector3(0.12, 0.08, pit_length + 0.24), Vector3(LANE_X + side * 1.46, 0.04, PIT_FAR + pit_length * 0.5), edge)
	box(Vector3(3.04, 0.08, 0.12), Vector3(LANE_X, 0.04, PIT_FAR - 0.06), edge)
	# Distance boards along the pit, a metre apart from 3 m.
	for metres in range(3, 7):
		text("%d m" % metres, Vector3(LANE_X + 1.62, 0.25, BOARD_Z - metres), -PI / 2, 40, Color(0.95, 0.95, 0.9))
	text("NHẢY XA", RUN_START + Vector3(0, 2.1, 0.3), 0.0, 90, Color(1.0, 0.86, 0.5))
	box(Vector3(0.08, 2.0, 0.08), RUN_START + Vector3(-1.4, 1.0, 0.3), edge)
	box(Vector3(0.08, 2.0, 0.08), RUN_START + Vector3(1.4, 1.0, 0.3), edge)
	box(Vector3(2.9, 0.35, 0.05), RUN_START + Vector3(0, 2.1, 0.33), mat("jump_sign", Color(0.12, 0.2, 0.3)))
	mark = box(Vector3(0.5, 0.012, 0.08), Vector3(LANE_X, 0.04, PIT_NEAR), mat("jump_mark", Color(0.95, 0.2, 0.15), 1.5))
	mark.hide()
	flag = text("", Vector3(LANE_X, 0.6, PIT_NEAR), 0.0, 48, Color(1, 1, 1))
	flag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	start_spot = spot(RUN_START + Vector3(0, 0.9, -0.4), "E · Bắt đầu lượt nhảy", Callable(), Vector3(2.0, 1.6, 0.8))

func on_lane(at: Vector3) -> bool:
	return absf(at.x - LANE_X) <= LANE_HALF + 0.4 and at.z <= RUN_START.z + 0.5 and at.z >= PIT_FAR - 0.5 and absf(at.y) < 1.5

# Ready for a jump from the start of the runway.
func arm() -> bool:
	if tries_left <= 0:
		return false
	armed = true
	airborne = false
	pending = -1.0
	was_floor = true
	return true

# The mark of a take-off: speed along the runway (m/s), and how far behind the board (m).
func score(speed: float, behind: float) -> float:
	var run := clampf(speed / 5.2, 0.0, 1.15)
	var metres := 1.6 + 4.4 * run - behind * 0.9 + skill * 0.04
	return snappedf(clampf(metres, 0.5, PIT_NEAR - PIT_FAR - 0.2), 0.01)

func _finish(metres: float, foul: bool) -> void:
	armed = false
	airborne = false
	tries_left -= 1
	last = metres
	last_foul = foul
	if not foul:
		best = maxf(best, metres)
		mark.position = Vector3(LANE_X, 0.04, BOARD_Z - metres)
		mark.show()
		flag.position = mark.position + Vector3(0, 0.6, 0)
		flag.text = "%.2f m" % metres
	else:
		flag.position = Vector3(LANE_X, 0.6, BOARD_Z)
		flag.text = "PHẠM QUY"
	jumped.emit(metres, foul)

func _physics_process(_delta: float) -> void:
	if not armed or world == null or not world.simulation_active():
		return
	var player: CharacterBody3D = world.player
	var feet := player.global_position
	if not on_lane(feet):
		if feet.z > RUN_START.z + 3.0 or absf(feet.x - LANE_X) > LANE_HALF + 3.0:
			armed = false
		return
	var floor_now := player.is_on_floor()
	if airborne:
		if floor_now:
			_finish(pending, false)
		return
	if floor_now and feet.z < BOARD_Z - 0.12:
		_finish(0.0, true)
		return
	# Leaving the ground going up, in the zone before the board: a take-off.
	if was_floor and not floor_now and player.velocity.y > 0.5 and feet.z >= BOARD_Z - 0.12 and feet.z <= BOARD_Z + TAKEOFF_ZONE:
		airborne = true
		pending = score(maxf(0.0, -player.velocity.z), maxf(0.0, feet.z - BOARD_Z))
	was_floor = floor_now
