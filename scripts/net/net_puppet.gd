extends CharacterBody3D
## Server-side stand-in for one remote player during a Night 1 co-op match. The guard only knows
## the interface it uses on a real student (sight point, hidden, torch, invulnerable): the client
## streams its own position and flags over ENet, and the server's hunt_team decides every capture.
var world: Node3D
var peer_id := 0
var title := ""
var look := "Male_Child_01"
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var have_target := false
# The hiding place he is in (HidingSpots), and whether he is keeping quiet in it. The guard finds
# hiders by asking the place who is inside, so the place has to know him here too.
var hidden_spot: Node3D
var holding_breath := false
# Hauled out by the guard: his client still says "hidden" until the news reaches it.
const PULL_GRACE := 1.5
var pulled_left := 0.0
# Just let go or locked up where the server put him: positions sent from before that are old news.
const SETTLE_SECONDS := 1.5
const SETTLE_REACH := 2.5
var settle_left := 0.0
var was_carried := false
# Further than this in one step is a jump (a jail, a spawn), not a walk to be smoothed.
const JUMP := 6.0
const HIDE_REACH := 4.0
var torch_on := false
var crouching := false
var rescue_hold := false
var anim_mode := 0
var captive := false
var seized := false
var invulnerable_time := 0.0
var fatigue := 0.0
var stamina := 100.0
var health := 100.0

func _ready() -> void:
	# A body only for the doorways: a door does not shut on a student standing in it.
	collision_layer = 2
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

func status() -> int:
	var entry = world.team.member(self) if world != null and world.get("team") != null else null
	return entry.status if entry != null else 0

func set_target(point: Vector3, yaw: float) -> void:
	if not have_target:
		global_position = point
		rotation.y = yaw
		have_target = true
		target_pos = point
		target_yaw = yaw
		return
	# Dragged off, he goes where the guard goes, whatever his client says.
	if status() == 1:
		return
	if settle_left > 0.0:
		if point.distance_to(global_position) > SETTLE_REACH:
			return
		settle_left = 0.0
	target_pos = point
	target_yaw = yaw

# Which hiding place the client is in: the name of one of HidingSpots, "" for none.
func set_hiding(spot_name: String, quiet: bool) -> void:
	holding_breath = quiet
	if spot_name.is_empty():
		pulled_left = 0.0
		leave_spot()
		return
	if pulled_left > 0.0 or status() != 0 or hidden_spot != null and hidden_spot.name == spot_name:
		return
	leave_spot()
	if not spot_name.is_valid_filename():
		return
	var spot: Node3D = world.get_node_or_null("HidingSpots/" + spot_name)
	if spot == null or spot.occupant != null or spot.global_position.distance_to(target_pos) > HIDE_REACH:
		return
	# Whether he was seen climbing in, asked before he is out of sight.
	if world.hunt != null and world.hunt.hunter != null:
		world.hunt.hunter.witness(spot, self)
	hidden_spot = spot
	spot.occupant = self

func leave_spot() -> void:
	if hidden_spot != null and is_instance_valid(hidden_spot) and hidden_spot.occupant == self:
		hidden_spot.release()
	hidden_spot = null

func _physics_process(delta: float) -> void:
	# The guard's grace window after a break-free/rescue has to tick down here too: a puppet is
	# not a Player node, so nothing else decrements it. Stuck at 2 s it stays "exposed" == false
	# forever and the guard can hear the puppet but never see or seize it again.
	if invulnerable_time > 0.0:
		invulnerable_time = maxf(0.0, invulnerable_time - delta)
	pulled_left = maxf(0.0, pulled_left - delta)
	settle_left = maxf(0.0, settle_left - delta)
	var now := status()
	# A prisoner never wedges his own door or the guard.
	if now != 1:
		collision_layer = 2 if now == 0 else 0
	if was_carried and now != 1:
		target_pos = global_position
		settle_left = SETTLE_SECONDS
	was_carried = now == 1
	if not have_target or now == 1 or now == 3:
		return
	var before := global_position
	if before.distance_to(target_pos) > JUMP:
		global_position = target_pos
		velocity = Vector3.ZERO
		return
	global_position = global_position.lerp(target_pos, clampf(delta * 20.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 20.0, 0.0, 1.0))
	velocity = (global_position - before) / maxf(delta, 0.001)

func sight_point() -> Vector3:
	return global_position + Vector3.UP * (0.6 if crouching else 1.2)

func is_hidden() -> bool:
	return hidden_spot != null

func torch_lit() -> bool:
	return torch_on

func test_invincible() -> bool:
	return false

func past_grab() -> bool:
	return false

func can_fit(_feet: Vector3, _height := 1.75) -> bool:
	return true

# The guard opened the door on him: out in front of it, and his client is told.
func end_hide() -> bool:
	if hidden_spot == null:
		return false
	global_position = hidden_spot.approach_position()
	target_pos = global_position
	leave_spot()
	pulled_left = PULL_GRACE
	settle_left = SETTLE_SECONDS
	if world.team != null:
		world.team._emit_net({"k": "pulled", "peer": peer_id, "name": title})
	return true
