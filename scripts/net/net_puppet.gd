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
var hidden_now := false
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
	collision_layer = 0
	collision_mask = 0

func set_target(point: Vector3, yaw: float) -> void:
	if not have_target:
		global_position = point
		rotation.y = yaw
		have_target = true
		target_pos = point
		target_yaw = yaw
		return
	target_pos = point
	target_yaw = yaw

func _physics_process(delta: float) -> void:
	# The guard's grace window after a break-free/rescue has to tick down here too: a puppet is
	# not a Player node, so nothing else decrements it. Stuck at 2 s it stays "exposed" == false
	# forever and the guard can hear the puppet but never see or seize it again.
	if invulnerable_time > 0.0:
		invulnerable_time = maxf(0.0, invulnerable_time - delta)
	if not have_target:
		return
	var before := global_position
	global_position = global_position.lerp(target_pos, clampf(delta * 20.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 20.0, 0.0, 1.0))
	velocity = (global_position - before) / maxf(delta, 0.001)

func sight_point() -> Vector3:
	return global_position + Vector3.UP * (0.6 if crouching else 1.2)

func is_hidden() -> bool:
	return hidden_now

func torch_lit() -> bool:
	return torch_on

func test_invincible() -> bool:
	return false

func past_grab() -> bool:
	return false

func can_fit(_feet: Vector3, _height := 1.75) -> bool:
	return true

func end_hide() -> bool:
	return true
