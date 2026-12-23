extends Node
## One Night 1 co-op match on the game server: loads the real school scene headless, turns every
## connected client into a puppet the guard can catch, and broadcasts the guard + team state.
const STATE_HZ := 20.0
const END_LINGER := 25.0
const JOIN_TIMEOUT := 90.0

var net: Node
var code := ""
var players: Array = []          # [{peer, name, skin}]
var joined := {}                 # peer -> true
var world: Node3D
var built := false
var over := false
var end_at := 0.0
var end_info := {}
var _clock := 0.0
var _puppets := {}               # peer -> net_puppet
var _left := {}                  # peers gone before the school was built
var _last_key := {}              # peer -> the A or D of its last struggle press
var _last_press := {}            # peer -> when (ms)
var _taken := 0                  # which of the night's supplies are gone, a bit for each
# Faster than fingers: presses closer together than this do not count.
const PRESS_GAP_MS := 45
const NOISE_MAX := 40.0
const DOOR_REACH := 4.5

func start(net_ref: Node, room_code: String, members: Array) -> void:
	net = net_ref
	code = room_code
	players = members
	_build.call_deferred()

func _build() -> void:
	# Wait until every client has loaded its scene and sent c_match_join; otherwise the guard
	# would already be hunting stationary puppets while the clients are still on the loading
	# screen (and a one-player wipe could end the match before its client ever joins).
	var waited := 0.0
	while joined.size() < players.size() - _left.size() and waited < JOIN_TIMEOUT:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	# Whoever left while the others were loading is not in the match: his empty body would stand at
	# the gate, free for ever, and the team could never lose.
	players = players.filter(func(p): return not _left.has(int(p.get("peer", 0))))
	if players.is_empty():
		_close()
		return
	world = load("res://scenes/school_runtime.tscn").instantiate()
	world.set("online_role", "server")
	world.set("online_players", players)
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	while is_instance_valid(world) and world.get("team") == null:
		await get_tree().process_frame
	if not is_instance_valid(world):
		return
	if world.team.has_signal("net_event"):
		world.team.net_event.connect(_on_team_event)
	for entry in world.team.members:
		if entry.peer > 0:
			_puppets[int(entry.peer)] = entry.body
	built = true
	_flush_joins()
	for peer in _puppets.keys():
		if _left.has(peer) or not joined.has(peer):
			world.team.disconnect_member(_puppets[peer])

func _flush_joins() -> void:
	for peer in joined.keys():
		if _puppets.has(int(peer)):
			_send_joined(int(peer))

func _send_joined(peer_id: int) -> void:
	# Loaded on both ends: from here a dead line is noticed in seconds.
	if net.get_parent().has_method("be_patient"):
		net.get_parent().be_patient(peer_id, false)
	net._send(peer_id, "s_match_joined", {"code": code, "you": peer_id, "members": players})
	_send_state(peer_id)
	# A client that joins after the match already ended still has to see the result screen.
	if over and not end_info.is_empty():
		net._send(peer_id, "s_match_event", end_info)

func peer_join(peer_id: int, room_code: String) -> void:
	if room_code != code:
		net._err(peer_id, "Trận này đã đổi.")
		return
	if not players.any(func(p): return int(p.get("peer", 0)) == peer_id):
		net._err(peer_id, "Bạn không ở trong trận này.")
		return
	joined[peer_id] = true
	if built:
		_send_joined(peer_id)

func peer_left(peer_id: int) -> void:
	if joined.has(peer_id):
		joined.erase(peer_id)
	_left[peer_id] = true
	var puppet = _puppets.get(peer_id)
	if built and puppet != null and is_instance_valid(world) and world.team != null:
		puppet.leave_spot()
		world.team.disconnect_member(puppet)

func on_state(peer_id: int, data: Dictionary) -> void:
	var puppet = _puppets.get(peer_id)
	if puppet == null or not is_instance_valid(puppet):
		return
	if puppet.status() == 3:
		return
	var point = data.get("p", Vector3.ZERO)
	var yaw := float(data.get("y", 0.0))
	if point is Vector3 and point.is_finite():
		puppet.set_target(point, yaw)
	puppet.set_hiding(str(data.get("hs", "")), bool(data.get("hb", false)))
	puppet.torch_on = bool(data.get("tor", false))
	puppet.crouching = bool(data.get("cr", false))
	puppet.rescue_hold = bool(data.get("res", false))
	puppet.anim_mode = int(data.get("m", 0))

func on_event(peer_id: int, ev: Dictionary) -> void:
	if not built or not is_instance_valid(world):
		return
	var kind := str(ev.get("k", ""))
	if kind == "noise":
		var point = ev.get("p", Vector3.ZERO)
		if point is Vector3:
			world.emit_noise(point, clampf(float(ev.get("r", 5.0)), 0.0, NOISE_MAX), str(ev.get("s", "steps")))
	elif kind == "door":
		_on_door(peer_id, int(ev.get("n", -1)), bool(ev.get("o", false)))
	elif kind == "take":
		var item := int(ev.get("i", -1))
		if item >= 0 and item < world.survival.items.size():
			_taken |= 1 << item
	elif kind == "struggle":
		var puppet = _puppets.get(peer_id)
		if puppet == null or world.team == null:
			return
		var entry = world.team.member(puppet)
		# A then D then A, no faster than fingers: the client is not taken at its word.
		var key := int(ev.get("key", 0))
		var now := Time.get_ticks_msec()
		if key == int(_last_key.get(peer_id, -1)) or now - int(_last_press.get(peer_id, -1000)) < PRESS_GAP_MS:
			return
		_last_key[peer_id] = key
		_last_press[peer_id] = now
		if entry != null and entry.status == world.team.Status.CARRIED:
			entry.struggle = minf(1.0, entry.struggle + world.team.STRUGGLE_PRESS / world.team.grip(entry))
			world.team._broke_free(entry)

# A client opened or shut a door by it. Locked ones stay locked: the answer is in the next state.
func _on_door(peer_id: int, index: int, open: bool) -> void:
	var puppet = _puppets.get(peer_id)
	var list: Array = world.team.doors()
	if puppet == null or puppet.status() != 0 or index < 0 or index >= list.size():
		return
	var door: Node3D = list[index]
	if door.global_position.distance_to(puppet.target_pos) <= DOOR_REACH and door.is_open != open:
		door.set_open(open)

func _on_team_event(ev: Dictionary) -> void:
	var peer_of := int(ev.get("peer", 0))
	for peer in joined.keys():
		var copy: Dictionary = ev.duplicate()
		copy["you"] = int(peer) == peer_of
		net._send(int(peer), "s_match_event", copy)

func _physics_process(delta: float) -> void:
	if not built:
		return
	if over:
		if Time.get_ticks_msec() / 1000.0 >= end_at:
			_close()
		return
	_clock += delta
	if _clock >= 1.0 / STATE_HZ:
		_clock = 0.0
		_send_state(0)
	if is_instance_valid(world) and world.survival.finished:
		over = true
		end_at = Time.get_ticks_msec() / 1000.0 + END_LINGER
		end_info = {
			"k": "end",
			"won": world.survival.won,
			"standing": world.team.standing(),
			"total": world.team.members.size(),
		}
		for peer in joined.keys():
			net._send(int(peer), "s_match_event", end_info)
		net.match_finished(code)

func _send_state(to_peer: int) -> void:
	if not built or not is_instance_valid(world) or world.team == null:
		return
	var st := {
		"t": [world.survival.preparation_time, world.survival.run_time, int(world.survival.phase)],
		"d": world.team.open_doors(),
		"it": _taken,
		"b": world.survival.hunt_remaining,
	}
	# How far each locked room's lock has been worked, by room number.
	var locks := {}
	for door in world.team.jails:
		var worked: float = world.team.rescue.get(door, 0.0)
		if worked > 0.0:
			locks[int(door.get_meta("room_number", 0))] = worked
	st["rs"] = locks
	var hunter = world.hunt.hunter if world.hunt != null else null
	if hunter != null and is_instance_valid(hunter):
		var clip := 0
		var pace := 1.0
		if hunter.model != null and hunter.model.body != null and hunter.model.body.animation != null:
			var cname: String = str(hunter.model.body.animation.current_animation)
			if cname == "walk":
				clip = 1
			elif cname == "sprint":
				clip = 2
			elif cname == "documents":
				clip = 3
			pace = float(hunter.model.body.animation.speed_scale)
		st["g"] = {"p": hunter.global_position, "y": hunter.rotation.y, "c": clip, "s": pace,
			"st": int(hunter.state), "tg": int(hunter.target.get("peer_id")) if hunter.target != null and hunter.target.get("peer_id") != null else 0}
	var list := []
	for entry in world.team.members:
		var body = entry.body
		var room := 0
		if entry.jail != null:
			room = int(entry.jail.get_meta("room_number", 0))
		list.append({
			"i": int(entry.peer),
			"p": body.global_position,
			"y": body.rotation.y,
			"m": int(body.get("anim_mode")) if body.get("anim_mode") != null else 0,
			"s": int(entry.status),
			"l": entry.life,
			"j": room,
			"iv": float(body.get("invulnerable_time")) > 0.0,
			"st": entry.struggle,
			"h": bool(body.is_hidden()),
			"hs": String(body.hidden_spot.name) if body.get("hidden_spot") != null else "",
			"tor": bool(body.torch_lit()),
			"res": bool(body.get("rescue_hold")) if body.get("rescue_hold") != null else false,
		})
	st["p"] = list
	if to_peer > 0:
		net._send(to_peer, "s_match_state", st)
	else:
		for peer in joined.keys():
			net._send(int(peer), "s_match_state", st)

func _close() -> void:
	if is_instance_valid(world):
		world.queue_free()
	world = null
	if net != null:
		net.match_ended()
	queue_free()
