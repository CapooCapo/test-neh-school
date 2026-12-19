extends Node
## Client for NEH School Online (AWS: Cognito + HTTP API + WebSocket API).
## Plain HTTPS/WebSocket on purpose: the game still plays offline, every call fails soft.
## Server address: env NEH_CLOUD_API, else user://neh_cloud.cfg, else DEFAULT_API.

signal cloud_ready(profile: Dictionary)
signal cloud_error(message: String)
signal shop_loaded(items: Array)
signal order_updated(order: Dictionary)
signal save_updated(info: Dictionary)
signal save_loaded(info: Dictionary)
signal score_submitted(info: Dictionary)
signal leaderboard_loaded(info: Dictionary)
signal chat_message(message: Dictionary)
signal room_event(event: Dictionary)
signal presence_changed(online: int)
signal ws_state_changed(open: bool)
signal shop_rotated(info: Dictionary)
signal news_published(info: Dictionary)

const DEFAULT_API := "https://neh.astrialtech.com"
const CFG_PATH := "user://neh_cloud.cfg"
const API_ALPHABET := "abcdefghjkmnpqrstuvwxyz23456789"

var api_base := ""
var region := ""
var client_id := ""
var ws_url := ""
var username := ""
var password := ""
var access_token := ""
var refresh_token := ""
var token_deadline := 0.0
var profile: Dictionary = {}
var ws: WebSocketPeer
var ws_open := false
var _ws_wanted := false
var _ws_retry := 0.0
var _ping_clock := 0.0
var _save_version := -1

func _ready() -> void:
	api_base = OS.get_environment("NEH_CLOUD_API").strip_edges()
	var saved := _load_cfg()
	if api_base == "":
		# The stable domain from DEFAULT_API always wins over a cached value: an old
		# CloudFront hostname saved by a previous session must not pin the client to
		# a dead deployment. NEH_CLOUD_API is still the explicit override.
		api_base = DEFAULT_API
	api_base = api_base.rstrip("/")
	# Always discover region/client_id/ws_url from the live config.js: after a
	# redeploy the Cognito pool/client and WebSocket URL change while the cached
	# user://neh_cloud.cfg still holds the previous stack's identifiers. Only the
	# guest username/password are cached.
	region = ""
	client_id = ""
	ws_url = ""
	set_process(true)

# ---------------------------------------------------------------- config

func _load_cfg() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) != OK:
		return {}
	return {
		"api_base": cfg.get_value("cloud", "api_base", ""),
		"region": cfg.get_value("cloud", "region", ""),
		"client_id": cfg.get_value("cloud", "client_id", ""),
		"ws_url": cfg.get_value("cloud", "ws_url", ""),
		"username": cfg.get_value("cloud", "username", ""),
		"password": cfg.get_value("cloud", "password", ""),
	}

func _save_cfg(values: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	for key in values:
		cfg.set_value("cloud", key, values[key])
	cfg.save(CFG_PATH)

func _credentials() -> Array:
	var saved := _load_cfg()
	if str(saved.get("username", "")) != "" and str(saved.get("password", "")) != "":
		return [saved.username, saved.password]
	var suffix := ""
	for i in 5:
		suffix += API_ALPHABET.substr(randi_range(0, API_ALPHABET.length() - 1), 1)
	var user_name := "hocsinh_" + suffix
	var pass_word := "Neh" + suffix + "9x"
	_save_cfg({"username": user_name, "password": pass_word})
	return [user_name, pass_word]

func _discover() -> bool:
	var res: Dictionary = await _http(HTTPClient.METHOD_GET, api_base + "/config.js", ["Accept: text/javascript"], "", false)
	if not res.ok:
		cloud_error.emit("Không đọc được config.js của máy chủ.")
		return false
	var text: String = res.text
	var fields := {"region": "", "clientId": "", "wsUrl": ""}
	for key in fields:
		var r := RegEx.new()
		r.compile(key + ":\\s*\"([^\"]+)\"")
		var m := r.search(text)
		if m != null:
			fields[key] = m.get_string(1)
	region = str(fields.region)
	client_id = str(fields.clientId)
	ws_url = str(fields.wsUrl)
	if region == "" or client_id == "" or ws_url == "":
		cloud_error.emit("config.js thiếu region/clientId/wsUrl.")
		return false
	_save_cfg({"api_base": api_base, "region": region, "client_id": client_id, "ws_url": ws_url})
	return true

# ---------------------------------------------------------------- transport

func _http(method: int, url: String, headers: Array, body: String = "", parse_json := true) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	var err := req.request(url, PackedStringArray(headers), method, body)
	if err != OK:
		req.queue_free()
		return {"ok": false, "status": 0, "data": null, "text": "", "error": "request_%d" % err}
	var done: Array = await req.request_completed
	req.queue_free()
	var result: int = done[0]
	var status: int = done[1]
	var raw: PackedByteArray = done[3]
	var text := raw.get_string_from_utf8()
	var parsed = null
	if text != "" and parse_json:
		parsed = JSON.parse_string(text)
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": 0, "data": parsed, "text": text, "error": "network_%d" % result}
	return {"ok": status >= 200 and status < 300, "status": status, "data": parsed, "text": text, "error": ""}

func _cognito(target: String, payload: Dictionary) -> Dictionary:
	var headers := [
		"Content-Type: application/x-amz-json-1.1",
		"X-Amz-Target: AWSCognitoIdentityProviderService." + target,
	]
	var res: Dictionary = await _http(HTTPClient.METHOD_POST, "https://cognito-idp.%s.amazonaws.com/" % region, headers, JSON.stringify(payload))
	var data = res.data
	var code := "HTTP_%d" % int(res.status)
	if data is Dictionary:
		code = str(data.get("__type", code)).split("#")[-1]
	return {"ok": res.ok, "code": code, "data": data if data is Dictionary else {}}

func _cognito_message(res: Dictionary) -> String:
	match str(res.get("code", "")):
		"NotAuthorizedException":
			return "Sai tên hoặc mật khẩu."
		"UserNotFoundException":
			return "Tài khoản không tồn tại."
		"InvalidPasswordException":
			return "Mật khẩu chưa đủ mạnh."
		"InvalidParameterException":
			return "Tên tài khoản không hợp lệ."
		"TooManyRequestsException":
			return "Thử lại sau ít phút."
	return "Lỗi Cognito: " + str(res.get("code", "unknown"))

func _sign_in() -> String:
	# Fresh guest account: SignUp is allowed to fail with UsernameExistsException, sign-in decides.
	await _cognito("SignUp", {"ClientId": client_id, "Username": username, "Password": password})
	var auth := await _cognito("InitiateAuth", {
		"AuthFlow": "USER_PASSWORD_AUTH",
		"ClientId": client_id,
		"AuthParameters": {"USERNAME": username, "PASSWORD": password},
	})
	if not auth.ok:
		cloud_error.emit("Không đăng nhập được: " + _cognito_message(auth))
		return ""
	var result: Dictionary = auth.data.get("AuthenticationResult", {})
	access_token = str(result.get("AccessToken", ""))
	refresh_token = str(result.get("RefreshToken", ""))
	token_deadline = Time.get_unix_time_from_system() + float(int(result.get("ExpiresIn", 3600))) - 60.0
	return access_token

func _refresh() -> bool:
	if refresh_token == "":
		return await _sign_in() != ""
	var auth := await _cognito("InitiateAuth", {
		"AuthFlow": "REFRESH_TOKEN_AUTH",
		"ClientId": client_id,
		"AuthParameters": {"REFRESH_TOKEN": refresh_token},
	})
	if not auth.ok:
		return await _sign_in() != ""
	var result: Dictionary = auth.data.get("AuthenticationResult", {})
	access_token = str(result.get("AccessToken", access_token))
	token_deadline = Time.get_unix_time_from_system() + float(int(result.get("ExpiresIn", 3600))) - 60.0
	return true

func _api_once(method: int, path: String, body, auth: bool) -> Dictionary:
	var headers := ["Content-Type: application/json"]
	if auth and access_token != "":
		headers.append("Authorization: Bearer " + access_token)
	var payload := ""
	if body != null:
		payload = JSON.stringify(body)
	var res: Dictionary = await _http(method, api_base + path, headers, payload)
	var data = res.data
	if data is Dictionary:
		var out: Dictionary = data.duplicate()
		out["_status"] = int(res.status)
		out["_ok"] = bool(res.ok)
		return out
	return {"_status": int(res.status), "_ok": bool(res.ok), "message": str(res.error)}

func _api(method: int, path: String, body = null, auth := true) -> Dictionary:
	if auth and Time.get_unix_time_from_system() > token_deadline and access_token != "":
		await _refresh()
	var out := await _api_once(method, path, body, auth)
	if auth and int(out.get("_status", 0)) == 401:
		if await _refresh():
			out = await _api_once(method, path, body, auth)
	return out

# ---------------------------------------------------------------- session

func connect_cloud() -> bool:
	if api_base == "":
		cloud_error.emit("Chưa có địa chỉ máy chủ (NEH_CLOUD_API).")
		return false
	if region == "" or client_id == "" or ws_url == "":
		if not await _discover():
			return false
	var creds := _credentials()
	username = str(creds[0])
	password = str(creds[1])
	if await _sign_in() == "":
		return false
	var me := await get_me()
	if me.is_empty() or not me.has("player"):
		cloud_error.emit("Không lấy được hồ sơ người chơi.")
		return false
	_ws_wanted = true
	_open_ws()
	cloud_ready.emit(me)
	return true

func is_signed_in() -> bool:
	return access_token != "" and profile.has("player")

func is_ws_open() -> bool:
	return ws_open

func player_name() -> String:
	return str(profile.get("player", {}).get("name", ""))

func player_money() -> int:
	return int(profile.get("player", {}).get("money", 0))

func get_me() -> Dictionary:
	var d := await _api(HTTPClient.METHOD_GET, "/api/me")
	if d.has("player"):
		profile = d
	return d

# ---------------------------------------------------------------- identity + skins

func player_equipped_skin() -> String:
	return str(profile.get("player", {}).get("equippedSkin", "skin-mac-dinh"))

func owns(item_id: String) -> bool:
	for entry in profile.get("inventory", []):
		if entry is Dictionary and str(entry.get("itemId", "")) == item_id and int(entry.get("qty", 0)) >= 1:
			return true
	return false

func equip_skin(item_id: String) -> Dictionary:
	var d := await _api(HTTPClient.METHOD_POST, "/api/me/equip", {"itemId": item_id})
	if bool(d.get("ok", false)):
		if profile.get("player") is Dictionary:
			profile.player["equippedSkin"] = item_id
	return d

func set_player_name(new_name: String) -> Dictionary:
	var d := await _api(HTTPClient.METHOD_POST, "/api/me/profile", {"name": new_name})
	if bool(d.get("ok", false)):
		await get_me()
	return d

func server_status() -> Dictionary:
	return await _api(HTTPClient.METHOD_GET, "/api/server", null, false)

func wake_server() -> Dictionary:
	return await _api(HTTPClient.METHOD_POST, "/api/server/wake", {}, true)

func health() -> Dictionary:
	return await _api(HTTPClient.METHOD_GET, "/api/health", null, false)

# ---------------------------------------------------------------- shop

func load_shop() -> Array:
	var d := await _api(HTTPClient.METHOD_GET, "/api/shop", null, false)
	var items: Array = d.get("items", []) if d.get("items") is Array else []
	shop_loaded.emit(items)
	return items

func buy(item_id: String, qty: int = 1) -> Dictionary:
	var created := await _api(HTTPClient.METHOD_POST, "/api/shop/buy", {"itemId": item_id, "qty": qty})
	if not created.has("orderId"):
		var err := {"orderId": "", "status": "ERROR", "message": str(created.get("message", "Không mua được."))}
		order_updated.emit(err)
		return err
	var order_id := str(created.orderId)
	for i in 25:
		await get_tree().create_timer(0.8).timeout
		var order := await _api(HTTPClient.METHOD_GET, "/api/orders/" + order_id.uri_encode())
		if not order.has("orderId"):
			break
		if str(order.get("status", "PENDING")) != "PENDING":
			order_updated.emit(order)
			return order
	var pending := {"orderId": order_id, "status": "PENDING"}
	order_updated.emit(pending)
	return pending

func list_orders() -> Array:
	var d := await _api(HTTPClient.METHOD_GET, "/api/orders")
	return d.get("orders", []) if d.get("orders") is Array else []

# ---------------------------------------------------------------- cloud save

func save_progress(save: Dictionary, chapter := "") -> Dictionary:
	var body := {"save": save}
	if chapter != "":
		body["chapter"] = chapter
	if _save_version >= 0:
		body["version"] = _save_version
	var d := await _api(HTTPClient.METHOD_POST, "/api/me/save", body)
	if d.has("version"):
		_save_version = int(d.version)
		save_updated.emit(d)
	return d

func load_progress() -> Dictionary:
	var d := await _api(HTTPClient.METHOD_GET, "/api/me/save")
	if d.has("version"):
		_save_version = int(d.version)
		save_loaded.emit(d)
	return d

# ---------------------------------------------------------------- scores

func submit_score(board: String, score: int, meta := {}) -> Dictionary:
	var body := {"board": board, "score": score}
	if not meta.is_empty():
		body["meta"] = meta
	var d := await _api(HTTPClient.METHOD_POST, "/api/me/score", body)
	score_submitted.emit(d)
	return d

func fetch_leaderboard(board := "night1:speed") -> Dictionary:
	var d := await _api(HTTPClient.METHOD_GET, "/api/leaderboard?board=" + board.uri_encode(), null, false)
	leaderboard_loaded.emit(d)
	return d

# ---------------------------------------------------------------- rooms

func list_rooms() -> Array:
	var d := await _api(HTTPClient.METHOD_GET, "/api/rooms")
	return d.get("rooms", []) if d.get("rooms") is Array else []

func create_room(title := "", max_players := 4) -> Dictionary:
	var body := {"maxPlayers": max_players}
	if title != "":
		body["title"] = title
	var d := await _api(HTTPClient.METHOD_POST, "/api/rooms", body)
	return d.get("room", d) if d.get("room") is Dictionary else d

func get_room(code: String) -> Dictionary:
	var d := await _api(HTTPClient.METHOD_GET, "/api/rooms/" + code.uri_encode())
	return d.get("room", d) if d.get("room") is Dictionary else d

func join_room(code: String) -> Dictionary:
	var d := await _api(HTTPClient.METHOD_POST, "/api/rooms/" + code.uri_encode() + "/join", {})
	return d.get("room", d) if d.get("room") is Dictionary else d

func leave_room(code: String) -> Dictionary:
	return await _api(HTTPClient.METHOD_POST, "/api/rooms/" + code.uri_encode() + "/leave", {})

func set_ready(code: String, ready: bool) -> Dictionary:
	var d := await _api(HTTPClient.METHOD_POST, "/api/rooms/" + code.uri_encode() + "/ready", {"ready": ready})
	return d.get("room", d) if d.get("room") is Dictionary else d

func start_room(code: String) -> Dictionary:
	var d := await _api(HTTPClient.METHOD_POST, "/api/rooms/" + code.uri_encode() + "/start", {})
	return d.get("room", d) if d.get("room") is Dictionary else d

# ---------------------------------------------------------------- chat + websocket

func load_chat(room := "") -> Array:
	var path := "/api/chat"
	if room != "":
		path += "?room=" + room.uri_encode()
	var d := await _api(HTTPClient.METHOD_GET, path, null, false)
	return d.get("messages", []) if d.get("messages") is Array else []

func send_chat(text: String) -> bool:
	return _ws_send({"action": "chat", "text": text})

func send_room_chat(room_code: String, text: String) -> bool:
	return _ws_send({"action": "room_chat", "room": room_code, "text": text})

func _ws_send(payload: Dictionary) -> bool:
	if ws == null or not ws_open:
		return false
	ws.send_text(JSON.stringify(payload))
	return true

func _open_ws() -> void:
	if access_token == "" or ws_url == "":
		return
	ws = WebSocketPeer.new()
	var err := ws.connect_to_url(ws_url + "?token=" + access_token.uri_encode())
	if err != OK:
		ws = null
		_ws_retry = 3.0

func _process(delta: float) -> void:
	if _ws_wanted and ws == null:
		_ws_retry -= delta
		if _ws_retry <= 0.0:
			_ws_retry = 4.0
			_open_ws()
		return
	if ws == null:
		return
	ws.poll()
	var state := ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not ws_open:
			ws_open = true
			ws_state_changed.emit(true)
		_ping_clock += delta
		if _ping_clock > 25.0:
			_ping_clock = 0.0
			ws.send_text(JSON.stringify({"action": "ping"}))
		while ws.get_available_packet_count() > 0:
			var msg = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if msg is Dictionary:
				_dispatch(msg)
	elif state == WebSocketPeer.STATE_CLOSED:
		var was_open := ws_open
		ws_open = false
		ws = null
		_ws_retry = 3.0
		if was_open:
			ws_state_changed.emit(false)

func _dispatch(msg: Dictionary) -> void:
	match str(msg.get("type", "")):
		"chat":
			chat_message.emit(msg)
		"room":
			room_event.emit(msg)
		"presence":
			presence_changed.emit(int(msg.get("online", 0)))
		"order":
			order_updated.emit(msg)
		"shop_rotated":
			shop_rotated.emit(msg)
		"news":
			news_published.emit(msg)
		"error":
			cloud_error.emit(str(msg.get("message", msg.get("error", "lỗi máy chủ"))))

func disconnect_cloud() -> void:
	_ws_wanted = false
	if ws != null:
		ws.close()
	ws = null
	ws_open = false
