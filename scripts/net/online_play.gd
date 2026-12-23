extends Node
## Client side of a Night 1 co-op match: streams this player's position/flags to the game server
## and applies the server's guard + team snapshots to the local scene. The server owns the rules
## (captures, jail, rescue, night clock); the local player still walks with the normal controls.
const SEND_HZ := 20.0
const Skins := preload("res://scripts/online/skins.gd")

var world: Node3D
var ctx: Dictionary = {}
var net: Node
var net_rpc: Node
var _send_clock := 0.0
# When the last noise went out, and how loud it was.
var _noise_at := -1000
var _noise_radius := 0.0
const NOISE_GAP_MS := 80
# A door this player has just moved keeps its state until the server has heard of it.
const DOOR_HOLD_MS := 700
var _door_moved := {}
var _applying_doors := false
var _sent_items := 0
# Where a teammate is hiding: peer -> the spot marked as taken.
var _teammate_spots := {}
var _guard_from := Vector3.INF
var _joined := false
var _ended := false
var _carried := false
var _jailed := false
var _jail_door: Node3D
var _saved_layer := 0
var _layer_saved := false
var _out := false
var _have_guard := false
var _guard_target := Vector3.ZERO
var _guard_yaw_target := 0.0
var _guard_snap := true
var _avatars := {}       # peer -> net_avatar

func _ready() -> void:
	net = get_tree().root.get_node_or_null("NetClient")
	if net == null:
		world.notify("Mất kết nối máy chủ sảnh.")
		return
	net_rpc = net.net_rpc
	net_rpc.match_joined.connect(_on_joined)
	net_rpc.match_state.connect(_on_state)
	net_rpc.match_event.connect(_on_event)
	net.disconnected.connect(_on_disconnected)
	world.team.net_hook = self
	for entry in world.team.members:
		if entry.peer != int(_my_peer()):
			_avatars[entry.peer] = entry.body
	var doors: Array = world.team.doors()
	for i in range(doors.size()):
		doors[i].toggled.connect(_on_door_moved.bind(i))
	if world.hunt.hunter != null:
		# Only the tremble of his steps: his thinking stays off (world.gd).
		world.hunt.hunter.set_process(true)
	_to_server("c_match_join", str(ctx.get("code", "")))

# One way out for everything sent, so a test can listen in (tools/validate_online_client.gd).
var outbox := Callable()
func _to_server(method: String, data: Variant) -> void:
	if outbox.is_valid():
		outbox.call(method, data)
	else:
		net_rpc.rpc_id(1, method, data)

func _my_peer() -> int:
	return int(ctx.get("you", multiplayer.get_unique_id()))

func _on_disconnected(reason: String) -> void:
	if not _ended:
		_ended = true
		world.notify(reason)
		# Nothing in this school moves any more: say so instead of leaving him in an empty night.
		world.survival.team_lost("MẤT KẾT NỐI\n" + reason)

func _on_joined(_info: Dictionary) -> void:
	_joined = true
	net.be_patient(1, false)
	_send_state()

# ---------------------------------------------------------------- outgoing

func _physics_process(delta: float) -> void:
	if world != null and _have_guard and world.hunt != null and world.hunt.hunter != null:
		# Snapshots arrive at 20 Hz over a jittery link; move the guard picture smoothly between
		# them instead of teleporting him every packet.
		var hunter = world.hunt.hunter
		var k := clampf(delta * 16.0, 0.0, 1.0)
		hunter.global_position = hunter.global_position.lerp(_guard_target, k)
		hunter.rotation.y = lerp_angle(hunter.rotation.y, _guard_yaw_target, k)
		_guard_steps(hunter, delta)
	if _out:
		world.team._tick_spectate()
	if world == null or net_rpc == null or not _joined or _ended:
		return
	_send_clock += delta
	if _send_clock >= 1.0 / SEND_HZ:
		_send_clock = 0.0
		_send_state()
	if _carried and _have_guard and world.hunt.hunter != null:
		var hunter = world.hunt.hunter
		var behind: Vector3 = hunter.global_position - hunter.global_basis.z * 0.9
		world.player.global_position = world.player.global_position.lerp(behind, clampf(delta * 6.0, 0.0, 1.0))
		world.player.velocity = Vector3.ZERO
		world.player.rotation.y = lerp_angle(world.player.rotation.y, hunter.rotation.y + PI, clampf(delta * 4.0, 0.0, 1.0))
	if _jailed:
		world.team._keep_in_room()
	# Rescue bar: the server counts the real seconds, this only keeps the bar moving under E.
	if world.team != null and world.team.is_free(world.player) and not world.player.is_hidden():
		var door: Node3D = world.team.rescue_door_near(world.player.global_position)
		if door != null:
			var step := delta if Input.is_physical_key_pressed(KEY_E) else -delta
			world.team.rescue[door] = clampf(float(world.team.rescue.get(door, 0.0)) + step, 0.0, world.team.RESCUE_SECONDS)

# His footsteps are how a student knows he is near: played here from how far the picture moved.
func _guard_steps(hunter: Node3D, delta: float) -> void:
	if _guard_from != Vector3.INF:
		var moved: Vector3 = hunter.global_position - _guard_from
		moved.y = 0.0
		if moved.length() < 2.0 and moved.length() > 0.002:
			hunter.velocity = moved / maxf(delta, 0.001)
			hunter._step(moved.length())
	_guard_from = hunter.global_position

func _send_state() -> void:
	if world == null or net_rpc == null or not _joined:
		return
	var player = world.player
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var mode := 0
	if player.is_hidden():
		mode = 0
	elif player.crouching:
		mode = 3
	elif speed > 4.2:
		mode = 2
	elif speed > 0.3:
		mode = 1
	var rescue := false
	if world.team.is_free(player):
		rescue = Input.is_physical_key_pressed(KEY_E) and world.team.rescue_door_near(player.global_position) != null
	_to_server("c_state", {
		"p": player.global_position,
		"y": player.rotation.y,
		"m": mode,
		"h": player.is_hidden(),
		"hs": String(player.hidden_spot.name) if player.is_hidden() else "",
		"hb": player.holding_breath,
		"tor": player.flashlight.visible,
		"cr": player.crouching,
		"res": rescue,
	})

func net_noise(point: Vector3, radius: float, source: String) -> void:
	if world == null or net_rpc == null or not _joined or _ended:
		return
	# Not every footfall at once, but never drop a louder noise for a quieter one before it.
	var now := Time.get_ticks_msec()
	if now - _noise_at < NOISE_GAP_MS and radius <= _noise_radius:
		return
	_noise_at = now
	_noise_radius = radius
	_to_server("c_event", {"k": "noise", "p": point, "r": radius, "s": source})

func struggle_pressed(key: int) -> void:
	if net_rpc != null and _joined and not _ended:
		_to_server("c_event", {"k": "struggle", "key": key})

func _on_door_moved(open: bool, index: int) -> void:
	if _applying_doors or not _joined or _ended:
		return
	_door_moved[index] = Time.get_ticks_msec()
	_to_server("c_event", {"k": "door", "n": index, "o": open})

# ---------------------------------------------------------------- incoming

func _on_state(st: Dictionary) -> void:
	if world == null:
		return
	var times = st.get("t", [])
	if times is Array and times.size() >= 3 and not world.survival.finished:
		world.survival.preparation_time = float(times[0])
		world.survival.run_time = float(times[1])
	if world.survival.finished:
		return
	var guard = st.get("g")
	if guard is Dictionary:
		_apply_guard(guard)
	if st.has("d"):
		_apply_doors(int(st["d"]))
	if st.has("it"):
		_apply_items(int(st["it"]))
	# The alarm bell rings for everyone at once.
	if float(st.get("b", 0.0)) > world.survival.hunt_remaining + 2.0:
		world.survival.trigger_hunt()
	var locks = st.get("rs")
	if locks is Dictionary:
		for door in world.team.jails:
			world.team.rescue[door] = float(locks.get(int(door.get_meta("room_number", 0)), 0.0))
	var players = st.get("p", [])
	if not (players is Array):
		return
	var present := {}
	for data in players:
		if data is Dictionary:
			present[int(data.get("i", 0))] = true
			_apply_player(data)
	# Left before the school was ready: the server never had them in it.
	for entry in world.team.members:
		if not present.has(entry.peer) and entry.status != world.team.Status.OUT:
			entry.status = world.team.Status.OUT
			if entry.body != world.player:
				entry.body.hide()
				entry.body.out_now = true

func _apply_doors(bits: int) -> void:
	var doors: Array = world.team.doors()
	var now := Time.get_ticks_msec()
	_applying_doors = true
	for i in range(doors.size()):
		var open := bits & (1 << i) != 0
		if doors[i].is_open == open or now - int(_door_moved.get(i, -DOOR_HOLD_MS)) < DOOR_HOLD_MS:
			continue
		doors[i].is_open = open
		world.soundscape.at("door", doors[i].global_position, -18)
	_applying_doors = false

# The supplies lying about are shared: what one student took is gone for the others.
func _apply_items(bits: int) -> void:
	var items: Array = world.survival.items
	for i in range(items.size()):
		var bit := 1 << i
		if items[i].collected and bits & bit == 0 and _sent_items & bit == 0:
			_sent_items |= bit
			_to_server("c_event", {"k": "take", "i": i})
		elif not items[i].collected and bits & bit != 0:
			items[i].collected = true
			items[i].hide()
			items[i].get_node("Interaction").collision_layer = 0

func _apply_guard(g: Dictionary) -> void:
	if world.hunt == null or world.hunt.hunter == null:
		return
	var hunter = world.hunt.hunter
	var point = g.get("p", Vector3.ZERO)
	if point is Vector3:
		if _guard_snap or point.distance_to(hunter.global_position) > 12.0:
			hunter.global_position = point
			hunter.rotation.y = float(g.get("y", 0.0))
			_guard_snap = false
		_guard_target = point
	_guard_yaw_target = float(g.get("y", 0.0))
	_have_guard = true
	_apply_guard_mind(hunter, int(g.get("st", hunter.state)), int(g.get("tg", 0)))
	if hunter.model != null and hunter.model.body != null and hunter.model.body.animation != null:
		var anim: AnimationPlayer = hunter.model.body.animation
		var names := ["idle", "walk", "sprint", "documents"]
		var want: String = names[clampi(int(g.get("c", 0)), 0, names.size() - 1)]
		if anim.current_animation != want:
			anim.play(want, 0.2)
		anim.speed_scale = maxf(0.3, float(g.get("s", 1.0)))

# What he is doing and after whom: the heartbeat, his whistle and the rattle of a locker follow it.
func _apply_guard_mind(hunter: Node3D, state: int, peer: int) -> void:
	var prey = world.player if peer == _my_peer() else _avatars.get(peer)
	if prey != null:
		hunter.target = prey
	if state == hunter.state:
		return
	var was: int = hunter.state
	hunter.state = state
	if state == hunter.State.CHASE and not was in [hunter.State.CHASE, hunter.State.STRIKE]:
		hunter.roar_sound.play()
		if hunter.target == world.player and peer == _my_peer():
			world.notify("ĐỨNG LẠI! · Bác bảo vệ thấy bạn rồi")
	elif state == hunter.State.LISTEN:
		hunter.rattle_sound.play()

# The place a teammate hides in is taken: nobody else climbs in, and it is free again after.
func _apply_teammate_spot(peer: int, body: Node3D, spot_name: String) -> void:
	var old: Node3D = _teammate_spots.get(peer)
	if old != null and String(old.name) != spot_name:
		if old.occupant == body:
			old.release()
		_teammate_spots.erase(peer)
	if spot_name.is_empty() or _teammate_spots.has(peer):
		return
	var spot: Node3D = world.get_node_or_null("HidingSpots/" + spot_name)
	if spot != null and spot.occupant == null:
		spot.occupant = body
		_teammate_spots[peer] = spot

func _apply_player(data: Dictionary) -> void:
	var peer := int(data.get("i", 0))
	var team = world.team
	if team == null:
		return
	var status := int(data.get("s", 0))
	var life := float(data.get("l", 0.0))
	var room := int(data.get("j", 0))
	var point = data.get("p", Vector3.ZERO)
	var yaw := float(data.get("y", 0.0))
	var is_me := peer == _my_peer()
	var body = null
	if is_me:
		body = world.player
	else:
		body = _avatars.get(peer)
		if body == null and not _out:
			body = _spawn_remote(peer, team)
		if body != null:
			body.apply(point, yaw, int(data.get("m", 0)), bool(data.get("h", false)), bool(data.get("tor", false)), status == 3)
			_apply_teammate_spot(peer, body, str(data.get("hs", "")))
	var entry = team.member(body) if body != null else null
	if entry == null:
		return
	entry.status = status
	entry.life = life
	entry.struggle = float(data.get("st", 0.0))
	entry.jail = team.jail_with_room(room) if room > 0 else null
	if is_me:
		_apply_local(status, entry, point if point is Vector3 else world.player.global_position)

func _spawn_remote(peer: int, team: Node) -> Node3D:
	var info := {}
	for entry in ctx.get("members", []):
		if int(entry.get("peer", 0)) == peer:
			info = entry
			break
	var body: Node3D = team.add_remote_member(peer, str(info.get("name", "Học sinh")), str(info.get("skin", Skins.DEFAULT_SKIN)))
	if body != null:
		_avatars[peer] = body
	return body

func _apply_local(status: int, entry, at: Vector3) -> void:
	var player = world.player
	# CARRIED
	if status == 1:
		if not _carried:
			_carried = true
			entry.last_key = 0
			player.end_hide()
			player.cancel_chalk_charge()
			player.flashlight.hide()
			player.seized = true
			player.captive = true
			world.notify("Bác bảo vệ tóm được bạn · A/D luân phiên để vùng thoát")
	elif _carried:
		_carried = false
		player.seized = false
		player.captive = false
		player.invulnerable_time = 3.0
		# Where the server set him down: in the room, or beside the guard he broke from.
		player.global_position = at
		player.velocity = Vector3.ZERO
		if status == 0:
			world.notify("Bạn vùng thoát khỏi tay bác bảo vệ · Chạy!")
	# JAILED
	if status == 2:
		if not _jailed or _jail_door != entry.jail:
			_enter_jail(entry.jail)
	elif _jailed:
		_leave_jail()
	# OUT
	if status == 3 and not _out:
		_went_out()
		world.notify("Bạn đã bị loại · Xem đồng đội · TAB đổi người")

func _enter_jail(door: Node3D) -> void:
	if door == null:
		return
	var player = world.player
	_jailed = true
	_jail_door = door
	_carried = false
	player.seized = false
	player.captive = false
	player.velocity = Vector3.ZERO
	if not _layer_saved:
		_saved_layer = player.collision_layer
		_layer_saved = true
	player.collision_layer = 0
	var room := int(door.get_meta("room_number", 0))
	world.notify("Bị nhốt trong phòng %d · Chờ đồng đội mở khóa" % room)

func _leave_jail() -> void:
	var player = world.player
	_jailed = false
	if _jail_door != null and is_instance_valid(_jail_door):
		player.global_position = world.team.outside(_jail_door)
	_jail_door = null
	if _layer_saved:
		player.collision_layer = _saved_layer
		_layer_saved = false
	player.invulnerable_time = 3.0
	player.velocity = Vector3.ZERO

func _went_out() -> void:
	_out = true
	var player = world.player
	player.end_hide()
	player.seized = true
	player.velocity = Vector3.ZERO
	player.flashlight.hide()
	player.collision_layer = 0
	# Through the teammates' eyes from here on (hunt_team.gd).
	world.team._spectate_next()

func _on_event(ev: Dictionary) -> void:
	if world == null:
		return
	var kind := str(ev.get("k", ""))
	var who := str(ev.get("name", "?"))
	var you := bool(ev.get("you", false))
	match kind:
		"pulled":
			if you:
				world.player.end_hide()
				world.notify("Bác bảo vệ lôi bạn ra khỏi chỗ nấp!")
			else:
				world.notify("%s bị phát hiện ở chỗ nấp!" % who)
		"seized":
			if not you:
				world.notify("%s bị bác bảo vệ tóm!" % who)
		"imprisoned":
			if not you:
				world.notify("%s bị nhốt trong phòng %d · Đi cứu!" % [who, int(ev.get("room", 0))])
		"freed":
			if you:
				world.notify("Đã được cứu · Chạy!")
			else:
				world.notify("%s đã được cứu!" % who)
		"broke_free":
			if not you:
				world.notify("%s vùng thoát được!" % who)
		"eliminated":
			if not you:
				world.notify("%s đã bị loại." % who)
		"end":
			_ended = true
			net.be_patient(1, true)
			var won := bool(ev.get("won", false))
			if world.survival.finished:
				return
			if won:
				world.survival._finish_dawn()
			else:
				world.survival.team_lost()
