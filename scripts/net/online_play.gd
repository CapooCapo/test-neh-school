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
var _noise_clock := 0.0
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
var _out_label: Label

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
	net_rpc.rpc_id(1, "c_match_join", str(ctx.get("code", "")))

func _my_peer() -> int:
	return int(ctx.get("you", multiplayer.get_unique_id()))

func _on_disconnected(reason: String) -> void:
	if not _ended:
		_ended = true
		world.notify(reason)

func _on_joined(_info: Dictionary) -> void:
	_joined = true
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
			if Input.is_physical_key_pressed(KEY_E):
				world.team.rescue[door] = minf(1.0, float(world.team.rescue.get(door, 0.0)) + delta)
			else:
				world.team.rescue[door] = maxf(0.0, float(world.team.rescue.get(door, 0.0)) - delta)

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
	net_rpc.rpc_id(1, "c_state", {
		"p": player.global_position,
		"y": player.rotation.y,
		"m": mode,
		"h": player.is_hidden(),
		"tor": player.flashlight.visible,
		"cr": player.crouching,
		"res": rescue,
	})

func net_noise(point: Vector3, radius: float, source: String) -> void:
	if world == null or net_rpc == null or not _joined or _ended:
		return
	_noise_clock -= 1.0 / maxf(Engine.physics_ticks_per_second, 1.0)
	if _noise_clock > 0.0:
		return
	_noise_clock = 0.08
	net_rpc.rpc_id(1, "c_event", {"k": "noise", "p": point, "r": radius, "s": source})

func struggle_pressed() -> void:
	if net_rpc != null and _joined and not _ended:
		net_rpc.rpc_id(1, "c_event", {"k": "struggle"})

# ---------------------------------------------------------------- incoming

func _on_state(st: Dictionary) -> void:
	if world == null:
		return
	var times = st.get("t", [])
	if times is Array and times.size() >= 3 and not world.survival.finished:
		world.survival.preparation_time = float(times[0])
		world.survival.run_time = float(times[1])
	var guard = st.get("g")
	if guard is Dictionary:
		_apply_guard(guard)
	var players = st.get("p", [])
	if not (players is Array):
		return
	for data in players:
		if data is Dictionary:
			_apply_player(data)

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
	if hunter.model != null and hunter.model.body != null and hunter.model.body.animation != null:
		var anim: AnimationPlayer = hunter.model.body.animation
		var names := ["idle", "walk", "sprint", "documents"]
		var want: String = names[clampi(int(g.get("c", 0)), 0, names.size() - 1)]
		if anim.current_animation != want:
			anim.play(want, 0.2)
		anim.speed_scale = maxf(0.3, float(g.get("s", 1.0)))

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
	var entry = team.member(body) if body != null else null
	if entry == null:
		return
	entry.status = status
	entry.life = life
	entry.struggle = float(data.get("st", 0.0))
	entry.jail = team.jail_with_room(room) if room > 0 else null
	if is_me:
		_apply_local(status, entry, room)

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

func _apply_local(status: int, entry, room: int) -> void:
	var player = world.player
	# CARRIED
	if status == 1:
		if not _carried:
			_carried = true
			player.seized = true
			world.notify("Bác bảo vệ tóm được bạn · A/D luân phiên để vùng thoát")
	elif _carried:
		_carried = false
		player.seized = false
		player.invulnerable_time = 3.0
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
		world.notify("Bạn đã bị loại · Chờ đồng đội trụ tới sáng")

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
	player.enabled = false
	player.seized = true
	player.velocity = Vector3.ZERO
	player.flashlight.hide()
	if _out_label == null:
		var ui: Control = world.get_node("HUD").get_child(0)
		_out_label = world._label(ui, Vector2(340, 300), 26, Color(0.85, 0.82, 0.76))
		_out_label.size.x = 600
		_out_label.text = "BẠN ĐÃ BỊ LOẠI\nChờ đồng đội trụ tới sáng"
		_out_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _on_event(ev: Dictionary) -> void:
	if world == null:
		return
	var kind := str(ev.get("k", ""))
	var who := str(ev.get("name", "?"))
	var you := bool(ev.get("you", false))
	match kind:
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
			var won := bool(ev.get("won", false))
			if world.survival.finished:
				return
			if won:
				world.survival._finish_dawn()
			else:
				world.survival.team_lost()
