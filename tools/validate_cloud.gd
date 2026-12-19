extends SceneTree
# Live check of the online backend through the game's own client (scripts/online/neh_cloud.gd):
# config.js + Cognito sign-in + /api/me, shop catalogue, Step Functions purchase (and a failed
# purchase), cloud save with version lock, leaderboard, WebSocket chat, rooms flow.
# Needs network; set NEH_CLOUD_API to point at another deployment.
const Cloud := preload("res://scripts/online/neh_cloud.gd")
var failures := 0
var passed := 0
var inbox: Array = []
var room_inbox: Array = []

func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
	print(("PASS  " if ok else "FAIL  ") + label)

func until(test: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if test.call():
			return true
		await process_frame
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var cloud: Node = Cloud.new()
	root.add_child(cloud)
	cloud.chat_message.connect(func(msg: Dictionary) -> void: inbox.append(msg))
	cloud.room_event.connect(func(ev: Dictionary) -> void: room_inbox.append(ev))
	await process_frame

	var connected: bool = await cloud.connect_cloud()
	check(connected, "connect_cloud: config.js + Cognito + /api/me")
	if not connected:
		print("cloud unreachable at %s (set NEH_CLOUD_API)" % cloud.api_base)
		quit(1)
		return

	var profile: Dictionary = cloud.profile
	check(profile.get("player", {}).has("playerId"), "profile has playerId")
	check(cloud.player_money() >= 0, "wallet readable: %d$" % cloud.player_money())

	var shop: Array = await cloud.load_shop()
	check(shop.size() >= 10, "shop catalogue from DynamoDB: %d items" % shop.size())

	var ws_ready: bool = await until(func() -> bool: return cloud.is_ws_open(), 8.0)
	check(ws_ready, "WebSocket open (Cognito token accepted by authorizer)")
	var text := "xin chào từ Godot %d" % (Time.get_ticks_msec() % 100000)
	check(cloud.send_chat(text), "send chat over WebSocket")
	check(await until(func() -> bool: return inbox.any(func(m: Dictionary) -> bool: return str(m.get("text", "")) == text), 8.0), "chat broadcast came back")

	# Buy the cheapest item through Step Functions; wallet loses exactly the order total.
	var before_money: int = cloud.player_money()
	var order: Dictionary = await cloud.buy("phan", 1)
	check(str(order.get("status", "")) == "COMPLETED", "buy 'phan' → COMPLETED (%s)" % str(order.get("status", "?")))
	var me: Dictionary = await cloud.get_me()
	check(cloud.player_money() == before_money - int(order.get("total", 10)), "wallet debited: %d → %d" % [before_money, cloud.player_money()])
	var inv: Array = me.get("inventory", [])
	check(inv.any(func(i: Dictionary) -> bool: return str(i.get("itemId", "")) == "phan" and int(i.get("qty", 0)) >= 1), "inventory has Phấn")

	# Skins: the default skin is always owned; equipping the default + rename are cheap checks.
	var eq_default: Dictionary = await cloud.equip_skin("skin-mac-dinh")
	check(bool(eq_default.get("ok", false)) and cloud.player_equipped_skin() == "skin-mac-dinh", "equip default skin → /api/me/equip ok")
	var renamed: Dictionary = await cloud.set_player_name("Học sinh %d" % (Time.get_ticks_msec() % 10000))
	check(bool(renamed.get("ok", false)) and str(cloud.profile.get("player", {}).get("name", "")) == str(renamed.get("name", "?")), "rename player → '%s'" % str(renamed.get("name", "?")))
	var unowned: Dictionary = await cloud.equip_skin("skin-tham-tu")
	check(str(unowned.get("error", "")) == "NOT_OWNED", "equipping an unowned skin refused (NOT_OWNED)")
	var srv: Dictionary = await cloud.server_status()
	check(srv.has("state") and str(srv.get("host", "")) != "", "GET /api/server → state %s, host %s:%s" % [str(srv.get("state", "?")), str(srv.get("host", "?")), str(srv.get("port", "?"))])

	# Over-budget purchase must fail cleanly (Step Functions Catch → MarkFailed) and keep the wallet.
	var money_after_buy: int = cloud.player_money()
	var failed: Dictionary = await cloud.buy("may-anh", 99)
	check(str(failed.get("status", "")) == "FAILED" and str(failed.get("failReason", "")) == "INSUFFICIENT_FUNDS", "over-budget order → FAILED INSUFFICIENT_FUNDS (%s/%s)" % [str(failed.get("status", "?")), str(failed.get("failReason", "?"))])
	await cloud.get_me()
	check(cloud.player_money() == money_after_buy, "wallet unchanged after failed order")

	# Cloud save: version goes up, data round-trips, a stale version is refused by the API.
	var first: Dictionary = await cloud.load_progress()
	var next_version := int(first.get("version", 0)) + 1
	var saved: Dictionary = await cloud.save_progress({"chapter": "night1", "money": money_after_buy, "gear": {"torch": true}}, "night1")
	check(int(saved.get("version", 0)) == next_version, "save version incremented to %d" % int(saved.get("version", 0)))
	var loaded: Dictionary = await cloud.load_progress()
	check(loaded.get("save", {}).get("gear", {}).get("torch", false) == true, "cloud save round-trip")
	var stale: Dictionary = await cloud._api(HTTPClient.METHOD_POST, "/api/me/save", {"save": {"chapter": "stale"}, "version": 0})
	check(str(stale.get("error", "")) == "VERSION_CONFLICT", "stale save version refused (VERSION_CONFLICT)")

	# Leaderboard. This account keeps its best, so beat it by one second instead of guessing a random.
	var previous_best := 1000000
	for entry in cloud.profile.get("scores", []):
		if entry is Dictionary and str(entry.get("board", "")) == "night1:speed":
			previous_best = mini(previous_best, int(entry.get("score", 1000000)))
	var score: int = maxi(1, previous_best - 1 - randi() % 3) if previous_best < 1000000 else 120 + randi() % 200
	var submitted: Dictionary = await cloud.submit_score("night1:speed", score, {"source": "godot-validate"})
	check(submitted.get("improved", false) == true and int(submitted.get("rank", 0)) >= 1, "score submitted, rank %s" % str(submitted.get("rank", "?")))
	var board: Dictionary = await cloud.fetch_leaderboard("night1:speed")
	check(board.get("entries", []).any(func(e: Dictionary) -> bool: return int(e.get("score", -1)) == score), "leaderboard lists the score")

	# Rooms: create → ready → start → chat → leave.
	var room: Dictionary = await cloud.create_room("Phòng kiểm thử Godot", 4)
	check(room.has("code") and str(room.get("code", "")).length() == 4, "create room → code %s" % str(room.get("code", "?")))
	if room.has("code"):
		var code := str(room.code)
		check(bool(room.get("isHost", false)), "creator is host")
		inbox.clear()
		room_inbox.clear()
		var ready_room: Dictionary = await cloud.set_ready(code, true)
		check(ready_room.get("members", []).any(func(m: Dictionary) -> bool: return bool(m.get("ready", false))), "ready flag stored")
		var started: Dictionary = await cloud.start_room(code)
		check(str(started.get("status", "")) == "PLAYING", "host starts room → PLAYING")
		var room_text := "hẹn gặp ở sân trường %d" % (Time.get_ticks_msec() % 10000)
		check(cloud.send_room_chat(code, room_text), "send room chat over WebSocket")
		check(await until(func() -> bool: return inbox.any(func(m: Dictionary) -> bool: return str(m.get("text", "")) == room_text), 8.0), "room chat echoed to member")
		check(await until(func() -> bool: return room_inbox.any(func(e: Dictionary) -> bool: return str(e.get("code", "")) == code), 8.0), "room event delivered over WebSocket")
		var history: Array = await cloud.load_chat(code)
		check(history.any(func(m: Dictionary) -> bool: return str(m.get("text", "")) == room_text), "room chat history stored")
		var left: Dictionary = await cloud.leave_room(code)
		check(left.get("ok", false) == true, "leave room closes the host's room")

	cloud.disconnect_cloud()
	print("%d passed, %d failed" % [passed, failures])
	quit(1 if failures > 0 else 0)
