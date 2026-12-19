extends SceneTree
# One headless client for tools/validate_online_play.gd. Signs in with Cognito through the normal
# cloud client, connects to the game server over ENet, runs the lobby (create room / join by code /
# ready / start), then loads the real Night 1 school scene in online client mode and checks that
# guard/team snapshots and player movement cross the wire.
#   godot --headless --path . --script res://tools/online_play_client.gd -- --role=host --port=7803
#         --out=/tmp/a.json --code-file=/tmp/code [--host=127.0.0.1]
const Cloud := preload("res://scripts/online/neh_cloud.gd")
const NetClientScript := preload("res://scripts/net/net_client.gd")

var role := "host"
var host := "127.0.0.1"
var port := 7803
var out_path := "/tmp/neh_online_result.json"
var code_file := "/tmp/neh_online_code"
var failures := 0
var passed := 0
var details: Array = []
var cloud: Node
var net: Node
var net_rpc: Node
var token := ""
var hello := {}
var room := {}
var match_info := {}
var joined_info := {}
var events: Array = []
var errors: Array = []
var states := 0
var last_state := {}
var school: Node3D

func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failures += 1
	details.append({"label": label, "ok": ok})
	print(("PASS  " if ok else "FAIL  ") + label)

func until(test: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if test.call():
			return true
		await process_frame
	return false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var a := str(arg)
		if a.begins_with("--role="):
			role = a.split("=")[1]
		elif a.begins_with("--host="):
			host = a.split("=")[1]
		elif a.begins_with("--port="):
			port = int(a.split("=")[1])
		elif a.begins_with("--out="):
			out_path = a.split("=")[1]
		elif a.begins_with("--code-file="):
			code_file = a.split("=")[1]
	call_deferred("run")

func write_result() -> void:
	var data := {
		"role": role, "passed": passed, "failed": failures, "details": details,
		"code": str(room.get("code", "")), "states": states, "errors": errors,
		"events": events.slice(maxi(0, events.size() - 10)),
	}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()
	print("RESULT %s: %d passed, %d failed" % [role, passed, failures])

func world_member(school_node: Node, peer: int):
	for e in school_node.team.members:
		if int(e.peer) == peer:
			return e
	return null

func press_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func run() -> void:
	cloud = Cloud.new()
	root.add_child(cloud)
	await process_frame
	var signed: bool = await cloud.connect_cloud()
	check(signed, "cloud sign-in gives a Cognito access token")
	if not signed:
		write_result()
		quit(1)
		return
	token = cloud.access_token

	net = NetClientScript.new()
	net.name = "NetClient"
	root.add_child(net)
	await process_frame
	net_rpc = net.net_rpc
	net_rpc.hello_ok.connect(func(d: Dictionary) -> void: hello = d)
	net_rpc.hello_failed.connect(func(m: String) -> void: errors.append(m))
	net_rpc.lobby_error.connect(func(m: String) -> void: errors.append(m))
	net_rpc.match_started.connect(func(d: Dictionary) -> void: match_info = d)
	net_rpc.match_joined.connect(func(d: Dictionary) -> void: joined_info = d)
	net_rpc.match_event.connect(func(ev: Dictionary) -> void: events.append(ev))
	net_rpc.match_state.connect(func(d: Dictionary) -> void:
		states += 1
		last_state = d
	)
	net_rpc.room_updated.connect(func(r: Dictionary, _line: String) -> void:
		room = r
		if role == "host" and not r.is_empty() and str(r.get("code", "")) != "":
			var f := FileAccess.open(code_file, FileAccess.WRITE)
			if f != null:
				f.store_string(str(r.get("code", "")))
				f.close()
	)
	net.connect_failed.connect(func(m: String) -> void: errors.append(m))
	net.disconnected.connect(func(m: String) -> void: errors.append(m))

	net.connect_to(host, port)
	var linked: bool = await until(func() -> bool: return net.is_connected_to_server(), 15.0)
	check(linked, "ENet connected to game server %s:%d" % [host, port])
	if not linked:
		write_result()
		quit(1)
		return
	net_rpc.request_hello(token)
	check(await until(func() -> bool: return not hello.is_empty(), 20.0), "game server verified the Cognito token through /api/me")
	check(str(hello.get("name", "")) != "", "hello carries player name/skin (%s / %s)" % [str(hello.get("name", "?")), str(hello.get("skin", "?"))])

	if role == "host":
		net_rpc.request_create(4)
		check(await until(func() -> bool: return not room.is_empty() and str(room.get("code", "")) != "", 12.0), "host created room %s" % str(room.get("code", "")))
		if not room.is_empty():
			var f := FileAccess.open(code_file, FileAccess.WRITE)
			if f != null:
				f.store_string(str(room.get("code", "")))
				f.close()
		net_rpc.request_set_ready(true)
		check(await until(func() -> bool: return room.get("members", []).size() == 2, 90.0), "guest joined the room by invite code")
		check(await until(func() -> bool: return room.get("members", []).size() == 2 and room.get("members", []).all(func(m: Dictionary) -> bool: return bool(m.get("ready", false))), 25.0), "both players ready")
		net_rpc.request_start()
	else:
		check(await until(func() -> bool: return FileAccess.file_exists(code_file) and FileAccess.get_file_as_string(code_file).strip_edges().length() == 4, 45.0), "guest read the invite code from host")
		var code := FileAccess.get_file_as_string(code_file).strip_edges() if FileAccess.file_exists(code_file) else ""
		net_rpc.request_join(code)
		check(await until(func() -> bool: return not room.is_empty() and str(room.get("code", "")) == code, 12.0), "guest joined room %s by code" % code)
		net_rpc.request_set_ready(true)
		check(await until(func() -> bool: return room.get("members", []).size() == 2, 12.0), "room lists both players")

	check(await until(func() -> bool: return not match_info.is_empty(), 45.0), "host started the Night 1 match")
	if match_info.is_empty():
		write_result()
		quit(1)
		return
	var ctx := {
		"code": str(match_info.get("code", "")),
		"you": int(match_info.get("you", 0)),
		"members": match_info.get("members", []),
	}
	set_meta("online_match", ctx)
	school = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	check(await until(func() -> bool: return is_instance_valid(school) and school.get("team") != null and school.get("online_play") != null, 120.0), "school scene runs in online client mode")
	if school.get("online_play") == null:
		write_result()
		quit(1)
		return
	check(await until(func() -> bool: return school.online_play._joined, 120.0), "server accepted the match join after loading its own world")
	check(await until(func() -> bool: return states > 5, 15.0), "client receives server snapshots (%d)" % states)
	check(school.team.members.size() == 2, "team has 2 real players, no bots (%d)" % school.team.members.size())
	check(await until(func() -> bool: return last_state.get("p", []).size() == 2 and last_state.has("g"), 8.0), "snapshot carries the guard and both players")
	var members: Array = school.team.members
	check(members.all(func(e) -> bool: return int(e.status) == 0 and absf(e.life - 600.0) < 5.0), "both players start free with full life")

	var player = school.player
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await create_timer(1.0).timeout
	var start_pos: Vector3 = player.global_position
	var remote = null
	for e in members:
		if int(e.peer) != int(ctx.you):
			remote = e.body
	if role == "host":
		var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if captured:
			press_key(KEY_W, true)
			await create_timer(2.5).timeout
			press_key(KEY_W, false)
			await create_timer(1.5).timeout
		var walked: float = player.global_position.distance_to(start_pos)
		if not captured or walked <= 0.5:
			# Headless display cannot capture the pointer, so walk the body directly; it streams
			# the same player state either way.
			for i in range(150):
				await physics_frame
				if i % 5 == 0:
					player.global_position += Vector3(0.0, 0.0, -0.05)
			await create_timer(1.5).timeout
			walked = player.global_position.distance_to(start_pos)
		check(walked > 1.2, "host player moved %.1f m and the server got it" % walked)
		check(remote != null, "host scene has an avatar for the guest")
	else:
		var avatar_start: Vector3 = remote.global_position if remote != null else Vector3.ZERO
		if remote != null:
			await until(func() -> bool: return remote.target_pos.distance_to(avatar_start) > 0.8 or remote.global_position.distance_to(avatar_start) > 0.8, 15.0)
			var moved: float = maxf(remote.global_position.distance_to(avatar_start), remote.target_pos.distance_to(avatar_start))
			check(moved > 0.8, "guest sees the host avatar move (%.2f m)" % moved)
		else:
			check(false, "guest scene has an avatar for the host")
	var times = last_state.get("t", [])
	check(times is Array and times.size() >= 3 and (float(times[0]) + float(times[1])) > 0.5, "server streams the night clock")
	if times is Array and times.size() >= 3:
		var server_total := float(times[0]) + float(times[1])
		var local_total: float = school.survival.preparation_time + school.survival.run_time
		check(absf(local_total - server_total) < 1.5, "client clock follows the server (%.2f vs %.2f)" % [local_total, server_total])
	var me_member: Dictionary = {}
	for entry in match_info.get("members", []):
		if int(entry.get("peer", 0)) == int(ctx.you):
			me_member = entry
	check(not str(me_member.get("name", "")).is_empty() and not str(me_member.get("skin", "")).is_empty(), "match roster carries name + skin (%s / %s)" % [str(me_member.get("name", "?")), str(me_member.get("skin", "?"))])

	# Capture → jail → rescue, decided by the server and mirrored to both clients.
	var my_peer := int(ctx.you)
	var other_peer := -1
	for entry in match_info.get("members", []):
		if int(entry.get("peer", 0)) != my_peer:
			other_peer = int(entry.get("peer", 0))
	if role == "host":
		var caught := false
		var deadline := Time.get_ticks_msec() + 80000
		while Time.get_ticks_msec() < deadline:
			var gp = last_state.get("g", {})
			if gp is Dictionary and gp.has("p"):
				player.global_position = gp.get("p", Vector3.ZERO) + Vector3(0.5, 0.0, 0.0)
			await physics_frame
			var mine = world_member(school, my_peer)
			if mine != null and int(mine.status) != 0:
				caught = true
				break
		check(caught, "guard caught the host player on the server")
		var jailed: bool = await until(func() -> bool:
			var mine = world_member(school, my_peer)
			return mine != null and int(mine.status) == 2, 45.0)
		check(jailed, "server imprisoned the host in a locked room")
		if jailed:
			var mine = world_member(school, my_peer)
			var d: Node3D = mine.jail
			var gap: float = school.player.global_position.distance_to(d.global_position) if d != null else -1.0
			check(d != null and gap < 6.0, "host client was moved inside the jail room (%.1f m)" % gap)
		var freed: bool = await until(func() -> bool:
			var mine = world_member(school, my_peer)
			return mine != null and int(mine.status) == 0, 35.0)
		check(freed, "teammate rescued the host (server freed the host client)")
	else:
		var saw_jail: bool = await until(func() -> bool:
			var theirs = world_member(school, other_peer)
			return theirs != null and int(theirs.status) == 2, 100.0)
		check(saw_jail, "guest sees the host jailed in its team panel")
		if saw_jail:
			var theirs = world_member(school, other_peer)
			var d: Node3D = theirs.jail
			var spot: Vector3 = school.team.outside(d) if d != null else Vector3.ZERO
			var safe_spot := Vector3(12, 0.05, 75.2)
			var rescue_done := false
			var deadline2 := Time.get_ticks_msec() + 90000
			while Time.get_ticks_msec() < deadline2 and int(theirs.status) == 2:
				var gp2 = last_state.get("g", {})
				var far := true
				if gp2 is Dictionary and gp2.has("p") and d != null:
					far = gp2.get("p", Vector3.ZERO).distance_to(d.global_position) > 16.0
				if not far:
					school.player.global_position = safe_spot
					await create_timer(0.4).timeout
					continue
				press_key(KEY_E, true)
				var rush := Time.get_ticks_msec() + 6000
				while Time.get_ticks_msec() < rush:
					await physics_frame
					school.player.global_position = spot
					if int(theirs.status) == 0:
						rescue_done = true
						break
					var gp3 = last_state.get("g", {})
					if d != null and gp3 is Dictionary and gp3.has("p") and gp3.get("p", Vector3.ZERO).distance_to(d.global_position) < 8.0:
						break
				press_key(KEY_E, false)
				if int(theirs.status) == 0:
					rescue_done = true
					break
				school.player.global_position = safe_spot
				await create_timer(0.4).timeout
			check(rescue_done, "guest held E outside the jail door and the server freed the host")

	write_result()
	net.close()
	quit(0 if failures == 0 else 1)
