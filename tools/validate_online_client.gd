extends SceneTree
# The client's side of a co-op match (scripts/net/online_play.gd), with the server faked: states and
# events are handed to it and what it sends is caught on the way out. Nothing goes over a wire.
# godot --headless --path . --fixed-fps 60 --script tools/validate_online_client.gd
const NetClientScript := preload("res://scripts/net/net_client.gd")
const ME := 11
const MATE := 22
var failures := 0
var sent := []
var school: Node3D
var play: Node
var rpc_node: Node
var snap := {}

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in range(count): await physics_frame

func until(test: Callable, seconds: float) -> bool:
	for i in range(int(seconds * 60)):
		if test.call(): return true
		await physics_frame
	return false

func who(peer: int, at: Vector3, more := {}) -> Dictionary:
	var data := {"i": peer, "p": at, "y": 0.0, "m": 0, "s": 0, "l": 600.0, "j": 0, "iv": false, "st": 0.0, "h": false, "hs": "", "tor": false, "res": false}
	data.merge(more, true)
	return data

func push(mine := {}, mate := {}, more := {}) -> void:
	snap = {"t": [0.0, 5.0, 3], "d": school.team.open_doors() if not more.has("d") else 0, "it": 0, "b": 0.0, "rs": {},
		"g": {"p": Vector3(-40, 0.05, 60), "y": 0.0, "c": 0, "s": 1.0, "st": 0, "tg": 0},
		"p": [who(ME, school.player.global_position, mine), who(MATE, Vector3(14, 0.05, 72), mate)]}
	snap.merge(more, true)
	rpc_node.match_state.emit(snap)

func outgoing(kind: String) -> Array:
	return sent.filter(func(e): return e[0] == "c_event" and e[1].get("k") == kind)

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func run() -> void:
	var net: Node = NetClientScript.new()
	net.name = "NetClient"
	root.add_child(net)
	await process_frame
	rpc_node = net.net_rpc
	set_meta("online_match", {"code": "TEST", "you": ME, "members": [{"peer": ME, "name": "An"}, {"peer": MATE, "name": "Binh"}, {"peer": 33, "name": "Di"}]})
	school = load("res://scenes/school_runtime.tscn").instantiate()
	# Before OnlinePlay's first word goes out, catch everything it sends.
	school.child_entered_tree.connect(func(node: Node):
		if node.name == "OnlinePlay": node.outbox = func(method: String, data: Variant): sent.append([method, data]))
	root.add_child(school)
	current_scene = school
	check(await until(func(): return school.online_play != null, 60.0), "the school runs as a client")
	play = school.online_play
	var player: CharacterBody3D = school.player
	var team: Node = school.team
	var hunter: CharacterBody3D = school.hunt.hunter
	check(sent.any(func(e): return e[0] == "c_match_join"), "it asks to join")
	check(school.kiting == null and get_nodes_in_group("kiting_vault").is_empty(), "the yards are bare here too")
	check(player.max_stamina == school.HUNT_STAMINA and school.HUNT_STAMINA > 260.0, "more breath than before: %d" % player.max_stamina)
	rpc_node.match_joined.emit({})
	push()
	var gone = team.members.filter(func(e): return e.peer == 33)[0]
	check(gone.status == team.Status.OUT, "someone the server does not have is out, not free for ever")
	var mate: Node3D = play._avatars[MATE]

	print("-- the guard's picture")
	var steps := [0]
	var before: float = hunter.stride_left
	push({}, {}, {"g": {"p": Vector3(-40, 0.05, 55), "y": 0.0, "c": 1, "s": 1.0, "st": hunter.State.ROAM, "tg": 0}})
	await frames(30)
	check(hunter.stride_left != before, "his steps are heard as his picture walks")
	push({}, {}, {"g": {"p": player.global_position + Vector3(0, 0, -6), "y": 0.0, "c": 2, "s": 1.0, "st": hunter.State.CHASE, "tg": ME}})
	await frames(20)
	check(hunter.is_hunting() and hunter.target == player and school.threat > 0.1, "chased, the heartbeat rises (%.2f)" % school.threat)
	player.fatigue = 0.0
	player._tick_fatigue(10.0, 50.0)
	check(player.fatigue == 0.0, "and no fatigue eats the breath")
	hunter.has_area = false
	school.emit_noise(hunter.global_position, 10.0, "steps")
	check(hunter.state == hunter.State.CHASE and not hunter.has_area, "the picture never makes up its own mind")
	push()

	print("-- noise")
	sent.clear()
	play._noise_at = -1000
	for i in range(4):
		play.net_noise(player.global_position, 18.0, "steps")
		OS.delay_msec(90)
	check(outgoing("noise").size() == 4, "steps 90 ms apart all go out (%d of 4)" % outgoing("noise").size())
	sent.clear()
	play._noise_at = -1000
	play.net_noise(player.global_position, 6.0, "steps")
	play.net_noise(player.global_position, 6.0, "steps")
	play.net_noise(player.global_position, 17.0, "decoy")
	check(outgoing("noise").size() == 2 and outgoing("noise")[1][1]["r"] == 17.0, "a repeat is held back, a louder noise never")

	print("-- doors and supplies")
	var doors: Array = team.doors()
	var door: Node3D = doors[1]
	sent.clear()
	door.set_open(true)
	check(outgoing("door").size() == 1 and outgoing("door")[0][1] == {"k": "door", "n": 1, "o": true}, "a door opened here is reported")
	push({}, {}, {"d": 0})
	check(door.is_open, "an older state does not shut it again at once")
	play._door_moved.clear()
	push({}, {}, {"d": 1 << 5})
	check(not door.is_open and doors[5].is_open and outgoing("door").size() == 1, "then the server's word holds, without an echo")
	var item: Node3D = school.survival.items[0]
	push({}, {}, {"it": 1})
	check(item.collected and not item.visible, "a battery a teammate took is gone")
	school.survival.items[3].collected = true
	push({}, {}, {"it": 1})
	push({}, {}, {"it": 1})
	check(outgoing("take").size() == 1 and outgoing("take")[0][1]["i"] == 3, "one taken here is reported once")

	print("-- teammates")
	push({}, {"tor": true})
	await frames(3)
	check(mate.torch.visible and mate.visible, "a teammate's torch shines")
	var spot: Node3D = school.get_node("HidingSpots").get_child(0)
	push({}, {"h": true, "hs": String(spot.name)})
	await frames(3)
	check(spot.occupant == mate and not mate.visible, "the locker he is in is taken")
	push()
	check(spot.occupant == null, "and free again after him")
	var jail: Node3D = team.jails[0]
	var room := int(jail.get_meta("room_number", 0))
	push({}, {"s": 2, "j": room}, {"rs": {room: 1.5}})
	check(is_equal_approx(team.rescue_fraction(jail), 0.5), "the rescue bar is the server's: half way")
	check(jail.is_locked(), "his room is locked")
	push()

	print("-- hidden, hauled out, caught, locked up")
	player.global_position = spot.approach_position()
	player.begin_hide(spot)
	spot.occupant = player
	player.holding_breath = true
	sent.clear()
	play._send_state()
	var told: Dictionary = sent[0][1]
	check(told["hs"] == String(spot.name) and told["hb"], "the server is told which locker, and of the held breath")
	rpc_node.match_event.emit({"k": "pulled", "peer": ME, "name": "An", "you": true})
	check(not player.is_hidden() and spot.occupant == null, "hauled out, he is out")
	push({"s": 1})
	check(player.seized and player.captive and not player.flashlight.visible, "caught: nothing works any more")
	sent.clear()
	for code in [KEY_A, KEY_A, KEY_D, KEY_D, KEY_A]:
		var press := InputEventKey.new()
		press.physical_keycode = code
		press.pressed = true
		team._unhandled_key_input(press)
	check(outgoing("struggle").size() == 3, "only A then D then A is sent")
	var cell: Vector3 = team.inside(jail, 0)
	push({"s": 2, "j": room, "p": cell})
	await frames(3)
	check(player.global_position.distance_to(cell) < 0.6 and not player.seized, "locked up, he stands where the server put him")
	push({"p": team.outside(jail)})
	await frames(2)
	check(player.global_position.distance_to(team.outside(jail)) < 0.6 and player.collision_layer != 0, "let out, he is outside the door")

	print("-- the bell, out, and the line going dead")
	school.survival.bell_clock = 0.01
	await frames(5)
	check(school.survival.hunt_remaining == 0.0, "the bell does not ring by itself")
	push({}, {}, {"b": 11.0})
	check(school.survival.hunt_remaining > 5.0, "it rings when the server's does")
	push({"s": 3})
	await frames(5)
	check(team.spectate_camera != null and team.spectate_camera.current and team.spectating.body == mate, "out of the night, he watches a teammate")
	net.disconnected.emit("Mất kết nối tới máy chủ sảnh.")
	check(school.survival.finished and school.survival.end_panel.visible and school.survival.end_text.text.contains("MẤT KẾT NỐI"), "a lost connection says so")
	print("failures ", failures)
	quit(1 if failures > 0 else 0)
