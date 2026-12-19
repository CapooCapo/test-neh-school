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
	while joined.size() < players.size() and waited < JOIN_TIMEOUT:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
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

func _flush_joins() -> void:
	for peer in joined.keys():
		if _puppets.has(int(peer)):
			_send_joined(int(peer))

func _send_joined(peer_id: int) -> void:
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
	var puppet = _puppets.get(peer_id)
	if built and puppet != null and is_instance_valid(world) and world.team != null:
		world.team.disconnect_member(puppet)

func on_state(peer_id: int, data: Dictionary) -> void:
	var puppet = _puppets.get(peer_id)
	if puppet == null or not is_instance_valid(puppet):
		return
	var point = data.get("p", Vector3.ZERO)
	var yaw := float(data.get("y", 0.0))
	if point is Vector3:
		puppet.set_target(point, yaw)
	puppet.hidden_now = bool(data.get("h", false))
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
			world.emit_noise(point, float(ev.get("r", 5.0)), str(ev.get("s", "steps")))
	elif kind == "struggle":
		var puppet = _puppets.get(peer_id)
		if puppet == null or world.team == null:
			return
		var entry = world.team.member(puppet)
		if entry != null and entry.status == world.team.Status.CARRIED:
			entry.struggle = minf(1.0, entry.struggle + world.team.STRUGGLE_PRESS / world.team.grip(entry))
			world.team._broke_free(entry)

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
	}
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
		st["g"] = {"p": hunter.global_position, "y": hunter.rotation.y, "c": clip, "s": pace}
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
