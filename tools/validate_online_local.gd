extends SceneTree
# One whole match over the real wire, on this machine only: a headless game server in its own
# process, this script as its one client, and a stand-in for the account service (the server asks
# it who a token belongs to), so neither AWS nor an account is touched.
# godot --headless --path . --script tools/validate_online_local.gd
const NetClientScript := preload("res://scripts/net/net_client.gd")
const PORT := 7813
const API_PORT := 7814
var failures := 0
var http := TCPServer.new()
var clients: Array = []

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok: failures += 1

func until(test: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if test.call(): return true
		await process_frame
	return false

# GET /api/me, for any token.
func _process(_delta: float) -> bool:
	while http.is_connection_available():
		clients.append(http.take_connection())
	for peer: StreamPeerTCP in clients.duplicate():
		peer.poll()
		if peer.get_available_bytes() > 0:
			peer.get_data(peer.get_available_bytes())
			var body := JSON.stringify({"player": {"playerId": "local", "name": "Thu", "equippedSkin": "skin-mac-dinh", "money": 0}, "inventory": []}).to_utf8_buffer()
			peer.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer() + body)
			clients.erase(peer)
	return false

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func run() -> void:
	check(http.listen(API_PORT, "127.0.0.1") == OK, "the stand-in account service listens")
	OS.set_environment("NEH_CLOUD_API", "http://127.0.0.1:%d" % API_PORT)
	OS.set_environment("NEH_IDLE_FILE", "")
	var server := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", OS.get_user_data_dir() + "/server.log", "--", "--server", "--port=%d" % PORT])
	check(server > 0, "the game server starts")
	await _play()
	OS.kill(server)
	print("failures ", failures)
	quit(1 if failures > 0 else 0)

func _play() -> void:
	var net: Node = NetClientScript.new()
	net.name = "NetClient"
	root.add_child(net)
	await process_frame
	var line: Node = net.net_rpc
	var got := {"hello": false, "room": {}, "match": {}, "state": {}, "states": 0}
	line.hello_ok.connect(func(_d): got.hello = true)
	line.lobby_error.connect(func(m): print("  server says: ", m))
	line.room_updated.connect(func(r, _l): got.room = r)
	line.match_started.connect(func(d): got.match = d)
	line.match_state.connect(func(d): got.state = d; got.states += 1)
	var linked := false
	for i in range(12):
		net.connect_to("127.0.0.1", PORT)
		linked = await until(func(): return net.is_connected_to_server(), 2.5)
		if linked: break
	check(linked, "connected over ENet")
	if not linked: return
	line.request_hello("any")
	check(await until(func(): return got.hello, 15.0), "signed in")
	line.request_create(4)
	check(await until(func(): return not got.room.is_empty(), 5.0), "a room")
	line.request_set_ready(true)
	line.request_start()
	check(await until(func(): return not got.match.is_empty(), 10.0), "the match starts")
	if got.match.is_empty(): return
	set_meta("online_match", got.match)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	check(await until(func(): return school.online_play != null and school.online_play._joined and got.states > 5, 90.0), "in the school, with states coming in")
	if got.state.is_empty():
		print("  joined ", school.online_play != null and school.online_play._joined, ", states ", got.states)
		return
	var player: CharacterBody3D = school.player
	var team: Node = school.team
	var me := func() -> Dictionary: return got.state.get("p", [{}])[0]
	# Quick, before the guard has crossed the yard.
	var doors: Array = team.doors()
	var index := 0
	for i in range(doors.size()):
		if int(doors[i].get_meta("room_number", 0)) == 102: index = i
	player.global_position = doors[index].global_position + Vector3(0, 0.05, 1.5)
	await create_timer(0.5).timeout
	doors[index].set_open(true)
	check(await until(func(): return int(got.state["d"]) & (1 << index) != 0, 5.0), "a door opened here opens on the server")
	await create_timer(1.0).timeout
	check(doors[index].is_open, "and stays open here")
	var spot: Node3D = school.get_node("HidingSpots").get_child(0)
	player.global_position = spot.approach_position()
	await create_timer(0.4).timeout
	player.begin_hide(spot)
	spot.occupant = player
	check(await until(func(): return me.call().get("hs", "") == String(spot.name), 5.0), "the server knows the locker he is in")
	player.end_hide()
	check(await until(func(): return me.call().get("hs", "x") == "", 5.0), "and that he left it")
	school.survival.items[1].collected = true
	check(await until(func(): return int(got.state["it"]) & 2 != 0, 5.0), "a battery he takes is gone on the server")
	# Straight into his arms.
	check(await until(func():
		if got.state.has("g") and int(me.call().get("s", 0)) == 0: player.global_position = got.state["g"]["p"] + Vector3(0.6, 0, 0)
		return int(me.call().get("s", 0)) != 0, 40.0), "the guard on the server catches him")
	check(player.seized, "and he is held here")
	check(await until(func(): return school.survival.finished, 70.0), "alone and locked up, the night is lost")
	check(school.survival.end_panel.visible and not school.survival.won, "with the end screen")
	net.close()
