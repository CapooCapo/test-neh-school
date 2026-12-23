extends Node
## RPC surface for "Chơi mạng": lobby (rooms, invite code, ready, chat) and Night 1 co-op match.
## Server logic lives here. On the client the same methods only emit signals for the lobby panel
## and the match controller. Node path must be /root/NetClient/NetRpc on both ends.

signal hello_ok(profile: Dictionary)
signal hello_failed(message: String)
signal rooms_listed(rooms: Array)
signal room_updated(room: Dictionary, line: String)
signal lobby_error(message: String)
signal profile_saved(new_name: String)
signal lobby_chat(line: Dictionary)
signal match_started(info: Dictionary)
signal match_joined(info: Dictionary)
signal match_state(state: Dictionary)
signal match_event(ev: Dictionary)

const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const DEFAULT_SKIN := "skin-mac-dinh"
const MAX_CHAT := 280
const ServerMatch := preload("res://scripts/net/server_match.gd")

var mode := "client"
var api_base := "https://neh.astrialtech.com"
# server state
var peers := {}           # peer_id -> {id, name, skin, ready, room, owned}
var rooms := {}           # code -> {code, title, host, maxPlayers, status, members, chat, created}
var match_node: Node = null
var _verify_queue: Array = []
var _verifying := false
var _idle_path := ""
var _idle_clock := 0.0
var _server_started_unix := 0

func server_started() -> void:
	mode = "server"
	_idle_path = str(OS.get_environment("NEH_IDLE_FILE")).strip_edges()
	_server_started_unix = int(Time.get_unix_time_from_system())
	set_process(true)

# ---------------------------------------------------------------- client request wrappers

func request_hello(token: String) -> void:
	rpc_id(1, "c_hello", token)

func request_list() -> void:
	rpc_id(1, "c_list")

func request_create(max_players := 4) -> void:
	rpc_id(1, "c_create", max_players)

func request_join(code: String) -> void:
	rpc_id(1, "c_join", code)

func request_leave() -> void:
	rpc_id(1, "c_leave")

func request_set_ready(value: bool) -> void:
	rpc_id(1, "c_ready", value)

func request_start() -> void:
	rpc_id(1, "c_start")

func request_chat(text: String) -> void:
	rpc_id(1, "c_chat", text)

# ---------------------------------------------------------------- client -> server RPCs

@rpc("any_peer", "call_remote", "reliable")
func c_hello(token: String) -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	_verify_queue.append({"peer": peer_id, "token": token})
	_pump_verify()

@rpc("any_peer", "call_remote", "reliable")
func c_list() -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not peers.has(peer_id):
		_err(peer_id, "Chưa đăng nhập xong, thử lại.")
		return
	var out := []
	for code in rooms:
		var room: Dictionary = rooms[code]
		if room.status != "OPEN" or room.members.size() >= int(room.maxPlayers):
			continue
		out.append(_summary(room))
	out.sort_custom(func(a, b): return str(b.createdAt) < str(a.createdAt))
	_send(peer_id, "s_rooms", {"rooms": out})

@rpc("any_peer", "call_remote", "reliable")
func c_create(max_players: int) -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not peers.has(peer_id):
		_err(peer_id, "Chưa đăng nhập xong, thử lại.")
		return
	_leave_room(peer_id, false)
	var code := ""
	for attempt in range(20):
		var trial := ""
		for i in range(4):
			trial += CODE_ALPHABET.substr(randi_range(0, CODE_ALPHABET.length() - 1), 1)
		if not rooms.has(trial):
			code = trial
			break
	if code == "":
		_err(peer_id, "Không sinh được mã phòng, thử lại.")
		return
	var cap := clampi(max_players, 2, 8)
	rooms[code] = {
		"code": code,
		"title": "Phòng của " + str(peers[peer_id].get("name", "Học sinh")),
		"host": peer_id,
		"maxPlayers": cap,
		"status": "OPEN",
		"members": [peer_id],
		"chat": [],
		"createdAt": Time.get_datetime_string_from_system(true),
	}
	peers[peer_id]["room"] = code
	peers[peer_id]["ready"] = false
	_broadcast_room(code, "Đã tạo phòng %s — chia sẻ mã này cho bạn bè." % code)

@rpc("any_peer", "call_remote", "reliable")
func c_join(code: String) -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not peers.has(peer_id):
		_err(peer_id, "Chưa đăng nhập xong, thử lại.")
		return
	var key := code.strip_edges().to_upper()
	if not rooms.has(key):
		_err(peer_id, "Phòng không tồn tại hoặc đã đóng.")
		return
	var room: Dictionary = rooms[key]
	if str(peers[peer_id].get("room", "")) == key:
		_broadcast_room(key, "")
		return
	if room.status != "OPEN":
		_err(peer_id, "Phòng đã bắt đầu hoặc đã đóng.")
		return
	if room.members.size() >= int(room.maxPlayers):
		_err(peer_id, "Phòng đã đủ người.")
		return
	_leave_room(peer_id, false)
	room.members.append(peer_id)
	peers[peer_id]["room"] = key
	peers[peer_id]["ready"] = false
	_broadcast_room(key, "%s đã vào phòng." % str(peers[peer_id].get("name", "?")))

@rpc("any_peer", "call_remote", "reliable")
func c_leave() -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	_leave_room(peer_id, true)
	_send(peer_id, "s_rooms", {"rooms": []})

@rpc("any_peer", "call_remote", "reliable")
func c_ready(value: bool) -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not peers.has(peer_id):
		return
	var code := str(peers[peer_id].get("room", ""))
	if code == "" or not rooms.has(code):
		return
	peers[peer_id]["ready"] = value
	_broadcast_room(code, "%s %s." % [str(peers[peer_id].get("name", "?")), "đã sẵn sàng" if value else "bỏ sẵn sàng"])

@rpc("any_peer", "call_remote", "reliable")
func c_start() -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var info: Dictionary = peers.get(peer_id, {})
	var code := str(info.get("room", ""))
	if code == "" or not rooms.has(code):
		_err(peer_id, "Bạn chưa ở trong phòng nào.")
		return
	var room: Dictionary = rooms[code]
	if int(room.host) != peer_id:
		_err(peer_id, "Chỉ chủ phòng mới bắt đầu được.")
		return
	if room.status != "OPEN":
		_err(peer_id, "Phòng đã bắt đầu.")
		return
	for member in room.members:
		if not bool(peers.get(member, {}).get("ready", false)):
			_err(peer_id, "Còn người chưa sẵn sàng.")
			return
	if match_node != null and is_instance_valid(match_node):
		_err(peer_id, "Máy chủ đang có trận khác, thử lại sau ít phút.")
		return
	room.status = "PLAYING"
	_broadcast_room(code, "Chủ phòng đã bắt đầu — cả phòng vào trường!")
	_start_match(code)

@rpc("any_peer", "call_remote", "reliable")
func c_chat(text: String) -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not peers.has(peer_id):
		return
	var code := str(peers[peer_id].get("room", ""))
	if code == "" or not rooms.has(code):
		return
	var cleaned: String = text.strip_edges().substr(0, MAX_CHAT)
	if cleaned == "":
		return
	var line := {"name": str(peers[peer_id].get("name", "?")), "text": cleaned}
	var room: Dictionary = rooms[code]
	room.chat.append(line)
	if room.chat.size() > 30:
		room.chat = room.chat.slice(room.chat.size() - 30)
	for member in room.members:
		_send(int(member), "s_chat", {"room": code, "name": line.name, "text": line.text})

@rpc("any_peer", "call_remote", "reliable")
func c_match_join(code: String) -> void:
	if mode != "server":
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if match_node == null or not is_instance_valid(match_node):
		_err(peer_id, "Trận đã kết thúc.")
		return
	match_node.peer_join(peer_id, code)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func c_state(data: Dictionary) -> void:
	if mode == "server" and match_node != null and is_instance_valid(match_node):
		match_node.on_state(multiplayer.get_remote_sender_id(), data)

@rpc("any_peer", "call_remote", "reliable")
func c_event(data: Dictionary) -> void:
	if mode == "server" and match_node != null and is_instance_valid(match_node):
		match_node.on_event(multiplayer.get_remote_sender_id(), data)

# ---------------------------------------------------------------- server -> client RPCs

@rpc("authority", "call_remote", "reliable")
func s_hello(data: Dictionary) -> void:
	hello_ok.emit(data)

@rpc("authority", "call_remote", "reliable")
func s_error(data: Dictionary) -> void:
	lobby_error.emit(str(data.get("message", "Lỗi máy chủ sảnh.")))

@rpc("authority", "call_remote", "reliable")
func s_rooms(data: Dictionary) -> void:
	rooms_listed.emit(data.get("rooms", []))

@rpc("authority", "call_remote", "reliable")
func s_room(data: Dictionary) -> void:
	room_updated.emit(data.get("room", {}), str(data.get("line", "")))

@rpc("authority", "call_remote", "reliable")
func s_chat(data: Dictionary) -> void:
	lobby_chat.emit(data)

@rpc("authority", "call_remote", "reliable")
func s_match_start(data: Dictionary) -> void:
	match_started.emit(data)

@rpc("authority", "call_remote", "reliable")
func s_match_joined(data: Dictionary) -> void:
	match_joined.emit(data)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func s_match_state(data: Dictionary) -> void:
	match_state.emit(data)

@rpc("authority", "call_remote", "reliable")
func s_match_event(data: Dictionary) -> void:
	match_event.emit(data)

# ---------------------------------------------------------------- server internals

func _process(delta: float) -> void:
	if mode != "server" or _idle_path == "":
		return
	_idle_clock -= delta
	if _idle_clock > 0.0:
		return
	_idle_clock = 5.0
	# Read the previous stamp BEFORE opening for write (WRITE truncates the file, which
	# made every tick look empty and re-stamp now, so the idle timer never elapsed).
	var previous := ""
	if FileAccess.file_exists(_idle_path):
		previous = FileAccess.get_file_as_string(_idle_path).strip_edges()
	var f := FileAccess.open(_idle_path, FileAccess.WRITE)
	if f != null:
		var busy := peers.size() > 0 or not rooms.is_empty() or match_node != null
		var content := "busy"
		if not busy:
			# First moment with nobody on: stamp the start of the idle window and keep it until busy again.
			content = previous
			# A stamp from before this server process started (left on the EBS disk across a
			# stop/start) must not count as idle time on the new boot; start a fresh window.
			if content == "" or content == "busy" or not content.is_valid_int() or content.to_int() < _server_started_unix:
				content = str(int(Time.get_unix_time_from_system()))
		f.store_line(content)
		f.close()

func _send(peer_id: int, method: String, data: Dictionary) -> void:
	if mode != "server" or peer_id <= 0:
		return
	if not multiplayer.get_peers().has(peer_id):
		return
	rpc_id(peer_id, method, data)

func _err(peer_id: int, message: String) -> void:
	_send(peer_id, "s_error", {"message": message})

func _pump_verify() -> void:
	if _verifying or _verify_queue.is_empty():
		return
	_verifying = true
	var job: Dictionary = _verify_queue.pop_front()
	var peer_id := int(job.peer)
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	var headers := ["Authorization: Bearer " + str(job.token), "Content-Type: application/json"]
	var err := req.request(api_base.rstrip("/") + "/api/me", headers, HTTPClient.METHOD_GET)
	if err != OK:
		req.queue_free()
		_verifying = false
		_err(peer_id, "Máy chủ sảnh không gọi được dịch vụ tài khoản.")
		call_deferred("_pump_verify")
		return
	var res: Array = await req.request_completed
	req.queue_free()
	_verifying = false
	var body: String = (res[3] as PackedByteArray).get_string_from_utf8()
	var data = JSON.parse_string(body)
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200 or not (data is Dictionary) or not (data.get("player") is Dictionary):
		_err(peer_id, "Đăng nhập online thất bại — mở lại mục Chơi mạng.")
		call_deferred("_pump_verify")
		return
	var player: Dictionary = data.player
	var owned := {}
	for entry in data.get("inventory", []):
		if entry is Dictionary:
			owned[str(entry.get("itemId", ""))] = int(entry.get("qty", 0))
	var old_room := str(peers.get(peer_id, {}).get("room", ""))
	peers[peer_id] = {
		"id": str(player.get("playerId", "")),
		"name": str(player.get("name", "Học sinh")),
		"skin": str(player.get("equippedSkin", DEFAULT_SKIN)),
		"ready": bool(peers.get(peer_id, {}).get("ready", false)),
		"room": old_room,
		"owned": owned,
	}
	_send(peer_id, "s_hello", {
		"ok": true,
		"playerId": peers[peer_id].id,
		"name": peers[peer_id].name,
		"skin": peers[peer_id].skin,
		"money": int(player.get("money", 0)),
		"owned": owned,
	})
	if old_room != "" and rooms.has(old_room) and rooms[old_room].members.has(peer_id):
		_broadcast_room(old_room, "%s đã đổi tên." % peers[peer_id].name)
	call_deferred("_pump_verify")

func server_peer_left(peer_id: int) -> void:
	_leave_room(peer_id, true)
	if match_node != null and is_instance_valid(match_node):
		match_node.peer_left(peer_id)
	peers.erase(peer_id)
	_verify_queue = _verify_queue.filter(func(job): return int(job.get("peer", 0)) != peer_id)

func _summary(room: Dictionary) -> Dictionary:
	return {
		"code": room.code,
		"title": room.title,
		"hostName": str(peers.get(int(room.host), {}).get("name", "?")),
		"players": room.members.size(),
		"maxPlayers": room.maxPlayers,
		"status": room.status,
	}

func _view(room: Dictionary, viewer: int) -> Dictionary:
	var members := []
	for member in room.members:
		var info: Dictionary = peers.get(int(member), {})
		members.append({
			"peer": int(member),
			"name": str(info.get("name", "?")),
			"skin": str(info.get("skin", DEFAULT_SKIN)),
			"ready": bool(info.get("ready", false)),
			"host": int(member) == int(room.host),
		})
	return {
		"code": room.code,
		"title": room.title,
		"status": room.status,
		"maxPlayers": room.maxPlayers,
		"host": int(room.host),
		"isHost": int(room.host) == viewer,
		"members": members,
		"chat": room.chat.slice(maxi(0, room.chat.size() - 20)),
	}

func _broadcast_room(code: String, line: String) -> void:
	if not rooms.has(code):
		return
	var room: Dictionary = rooms[code]
	for member in room.members:
		_send(int(member), "s_room", {"room": _view(room, int(member)), "line": line})

func _leave_room(peer_id: int, notify_others: bool) -> void:
	if not peers.has(peer_id):
		return
	var code := str(peers[peer_id].get("room", ""))
	if code == "":
		return
	peers[peer_id]["room"] = ""
	peers[peer_id]["ready"] = false
	if not rooms.has(code):
		return
	var room: Dictionary = rooms[code]
	room.members.erase(peer_id)
	if room.members.is_empty() or int(room.host) == peer_id:
		for member in room.members:
			_send(int(member), "s_room", {"room": {}, "line": "Phòng đã đóng."})
			if peers.has(int(member)):
				peers[int(member)]["room"] = ""
				peers[int(member)]["ready"] = false
		rooms.erase(code)
		return
	if notify_others:
		_broadcast_room(code, "%s đã rời phòng." % str(peers.get(peer_id, {}).get("name", "?")))

func _start_match(code: String) -> void:
	var room: Dictionary = rooms[code]
	match_node = ServerMatch.new()
	match_node.name = "ServerMatch"
	add_child(match_node)
	var members := []
	for member in room.members:
		var info: Dictionary = peers.get(int(member), {})
		members.append({"peer": int(member), "name": str(info.get("name", "Học sinh")), "skin": str(info.get("skin", DEFAULT_SKIN))})
	match_node.start(self, code, members)
	for member in room.members:
		_send(int(member), "s_match_start", {"code": code, "you": int(member), "members": members})

func match_finished(_code: String) -> void:
	# The room is done: nobody can reuse the code, clients go back to the lobby after the end screen.
	# Keep the roster until the end panel has been read, then match_ended frees it.
	pass

func match_ended() -> void:
	# Back in the lobby, the next match means loading the school again.
	for peer_id in peers:
		get_parent().be_patient(int(peer_id), true)
	if match_node != null and is_instance_valid(match_node):
		match_node = null
	for code in rooms.keys():
		var room: Dictionary = rooms[code]
		if room.status == "PLAYING":
			for member in room.members:
				if peers.has(int(member)):
					peers[int(member)]["room"] = ""
					peers[int(member)]["ready"] = false
			rooms.erase(code)

func build_room_for_peer(peer_id: int) -> Dictionary:
	for code in rooms:
		if rooms[code].members.has(peer_id):
			return _view(rooms[code], peer_id)
	return {}
