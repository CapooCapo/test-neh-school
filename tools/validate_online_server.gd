extends SceneTree
# The game server's side of a co-op match (scripts/net/server_match.gd), with the network faked:
# what the clients report is put in by hand and what the server sends is read back. Nothing here
# goes over a wire or to the cloud.
# godot --headless --path . --fixed-fps 60 --script tools/validate_online_server.gd
const ServerMatch := preload("res://scripts/net/server_match.gd")
const A := 11
const B := 22
const GONE := 33

class FakeNet extends Node:
	var sent := []
	var last := {}
	func _send(peer: int, method: String, data: Dictionary) -> void:
		if method == "s_match_state": last[peer] = data
		else: sent.append([peer, method, data])
	func _err(_peer: int, _message: String) -> void: pass
	func match_finished(_code: String) -> void: pass
	func match_ended() -> void: pass
	func events(kind: String) -> Array:
		return sent.filter(func(e): return e[1] == "s_match_event" and e[2].get("k") == kind)

var failures := 0
var net: FakeNet
var game: Node
var world: Node3D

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

func state(peer: int, at: Vector3, more := {}) -> void:
	var data := {"p": at, "y": 0.0, "m": 0, "h": false, "hs": "", "hb": false, "tor": false, "cr": false, "res": false}
	data.merge(more, true)
	game.on_state(peer, data)

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func run() -> void:
	net = FakeNet.new()
	root.add_child(net)
	game = ServerMatch.new()
	net.add_child(game)
	game.start(net, "TEST", [{"peer": A, "name": "An"}, {"peer": B, "name": "Binh"}, {"peer": GONE, "name": "Di"}])
	game.peer_join(A, "TEST")
	game.peer_join(B, "TEST")
	game.peer_left(GONE)
	check(await until(func(): return game.built, 60.0), "the match is built")
	world = game.world
	var team: Node = world.team
	check(team.members.size() == 2, "a player who left while loading is not in it (%d members)" % team.members.size())
	check(world.kiting == null and get_nodes_in_group("kiting_vault").is_empty() and get_nodes_in_group("kiting_pallet").is_empty() and get_nodes_in_group("kiting_low").is_empty(), "the yards are bare: no walls, shelves or gaps to run round")
	check(await until(func(): return world.hunt.hunter != null, 20.0), "the guard is out")
	var hunter: CharacterBody3D = world.hunt.hunter
	hunter.set_physics_process(false)
	hunter.global_position = Vector3(-50, 0.05, 60)
	var a: CharacterBody3D = game._puppets[A]
	var b: CharacterBody3D = game._puppets[B]
	var map: RID = world.get_world_3d().navigation_map
	for loop in [Vector3(-11, 0, 34), Vector3(0, 0, 54), Vector3(-45, 0, -67)]:
		var near := NavigationServer3D.map_get_closest_point(map, loop)
		check(Vector2(near.x - loop.x, near.z - loop.z).length() < 0.4, "the guard can walk where a loop stood %s" % loop)

	print("-- hiding")
	var spot: Node3D = null
	var other: Node3D = null
	for s in world.get_node("HidingSpots").get_children():
		if s.kind == 0 and spot == null: spot = s
		elif s.kind == 0 and other == null: other = s
	state(A, spot.approach_position())
	state(B, Vector3(12, 0.05, 75))
	await frames(5)
	state(A, spot.hide_position(), {"h": true, "hs": String(spot.name), "hb": true})
	await frames(5)
	check(a.is_hidden() and spot.occupant == a, "a client's locker knows who is inside")
	check(net.last.get(B, {}).get("p", [])[0].get("hs", "") == String(spot.name), "and the others are told which one")
	state(B, spot.approach_position(), {"h": true, "hs": String(spot.name)})
	check(not b.is_hidden() and spot.occupant == a, "nobody else fits in")
	state(B, Vector3(12, 0.05, 75))
	state(B, Vector3(12, 0.05, 75), {"h": true, "hs": String(other.name)})
	check(not b.is_hidden(), "nor can anyone hide in a locker he is nowhere near")
	hunter.goal = spot
	hunter.goal_is_spot = true
	hunter.certain = false
	hunter.wait = 0.0
	hunter.state = hunter.State.LISTEN
	hunter._listen(0.1)
	check(a.is_hidden(), "a held breath fools the guard")
	state(A, spot.hide_position(), {"h": true, "hs": String(spot.name), "hb": false})
	hunter.goal = spot
	hunter.goal_is_spot = true
	hunter.certain = false
	hunter.wait = 0.0
	hunter.state = hunter.State.LISTEN
	hunter._listen(0.1)
	check(not a.is_hidden() and spot.occupant == null and hunter.state == hunter.State.CHASE and hunter.target == a, "breathing, he is hauled out and chased")
	check(net.events("pulled").size() == 2, "and every client hears of it")
	state(A, spot.hide_position(), {"h": true, "hs": String(spot.name)})
	check(not a.is_hidden(), "his client's stale 'hidden' does not put him back in")
	state(A, spot.approach_position())
	hunter.state = hunter.State.ROAM

	print("-- doors")
	var doors: Array = team.doors()
	check(doors.size() == 40, "forty doors in one order")
	var index := -1
	for i in range(doors.size()):
		if int(doors[i].get_meta("room_number", 0)) == 102: index = i
	var door: Node3D = doors[index]
	state(B, door.global_position + Vector3(0, 0, 1.5))
	game.on_event(B, {"k": "door", "n": index, "o": true})
	await frames(5)
	check(door.is_open and net.last[A]["d"] & (1 << index) != 0, "a door one client opens is open for all")
	state(B, Vector3(12, 0.05, 75))
	game.on_event(B, {"k": "door", "n": index, "o": false})
	check(door.is_open, "from across the yard he cannot move it")

	print("-- noise and supplies")
	hunter.global_position = Vector3(-30, 0.05, 66)
	hunter.has_area = false
	game.on_event(B, {"k": "noise", "p": Vector3(-20, 0.05, 66), "r": 18.0, "s": "steps"})
	check(hunter.has_area and hunter.area.distance_to(Vector3(-20, 0.05, 66)) < 0.1, "a client's footsteps reach the guard")
	hunter.has_area = false
	hunter.area = Vector3.ZERO
	game.on_event(B, {"k": "noise", "p": Vector3(40, 0.05, -60), "r": 9999.0, "s": "steps"})
	check(not hunter.has_area, "no client can shout across the whole school")
	game.on_event(A, {"k": "take", "i": 2})
	await frames(5)
	check(net.last[B]["it"] == 4, "what one takes is gone for the others")

	print("-- caught, struggling, locked up")
	var entry = team.member(a)
	a.invulnerable_time = 0.0
	hunter.set_physics_process(true)
	hunter.global_position = Vector3(-30, 0.05, 66)
	a.global_position = Vector3(-29, 0.05, 66)
	a.target_pos = a.global_position
	hunter.target = a
	hunter._seize()
	check(entry.status == team.Status.CARRIED, "caught")
	for i in range(30): game.on_event(A, {"k": "struggle", "key": KEY_A})
	var hammered: float = entry.struggle
	check(hammered <= team.STRUGGLE_PRESS + 0.0001, "hammering one key counts once: %.3f" % hammered)
	# Presses are timed by the clock on the wall.
	for i in range(4):
		OS.delay_msec(50)
		game.on_event(A, {"k": "struggle", "key": KEY_D if i % 2 == 0 else KEY_A})
	check(entry.struggle > hammered + team.STRUGGLE_PRESS * 3.5, "A and D in turn count each time: %.3f" % entry.struggle)
	entry.struggle = 0.0
	for i in range(30):
		state(A, Vector3(12, 0.05, 75))
		await physics_frame
	check(a.global_position.distance_to(hunter.global_position) < 1.5, "his client cannot walk him out of the guard's hands")
	check(net.last[B]["g"]["st"] == hunter.State.GRAB and net.last[B]["g"]["tg"] == A, "the others see who the guard has")
	check(await until(func(): return entry.status == team.Status.JAILED, 70.0), "locked in a room")
	var jail: Node3D = entry.jail
	var inside := func() -> float: return jail.to_local(a.global_position).z * float(jail.get_meta("swing_side", 1.0))
	for i in range(20):
		state(A, team.outside(jail))
		await physics_frame
	check(inside.call() > 0.4, "old positions from his client do not put him outside (%.1f m in)" % inside.call())
	hunter.fall_back(Vector3(-40, 0.05, -70), 60.0)
	for i in range(200):
		state(B, team.outside(jail), {"res": true})
		await physics_frame
		if i == 90: check(net.last[A]["rs"].get(int(jail.get_meta("room_number", 0)), 0.0) > 1.0, "the lock's progress is sent as it goes")
		if entry.status == team.Status.FREE: break
	check(entry.status == team.Status.FREE, "a teammate holding E lets him out")
	check(net.last[A]["d"] & (1 << doors.find(jail)) != 0 or jail.is_open, "and the door stands open")

	print("-- the end")
	game.peer_left(B)
	check(team.member(b).status == team.Status.OUT, "a player who drops out is out")
	team.seize(a)
	team.imprison(a, jail)
	await frames(3)
	check(world.survival.finished and not net.events("end").is_empty() and not net.events("end")[0][2]["won"], "the last one locked up loses the night for all")
	print("failures ", failures)
	quit(1 if failures > 0 else 0)
