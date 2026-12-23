extends SceneTree
# Night 1 on the real scene: the ordinary school, four students, the guard dragging whoever he
# catches to a locked room, friends unlocking it, and the life bar.
var failures := 0
var school: Node3D

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func until(test: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		await physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second * Engine.time_scale
		if test.call():
			return true
	return false

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func run() -> void:
	set_meta("night_one", true)
	school = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	for i in range(40): await physics_frame
	var player: CharacterBody3D = school.player
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var team: Node = school.team
	var story: Node3D = school.progression
	check(school.survival.active and school.survival.phase == school.survival.Phase.NIGHT, "the night is running")
	check(school.guard_night, "Night 1 is a guard night")
	check(story.journal_context().begins_with("TRƯỜNG NEH\n"), "the journal names the school, not a night's number")
	check(player.inventory[0] == "torch" and not player.inventory.has("crank"), "the Night 0 torch, no crank light")
	check(player.max_stamina == school.HUNT_STAMINA and player.stamina == school.HUNT_STAMINA, "a longer breath for running")
	check(team != null and team.members.size() == 4 and team.standing() == 4, "four students, all free")
	var walled := []
	for entry in team.members.slice(1):
		var spot := NavigationServer3D.map_get_closest_point(school.get_world_3d().navigation_map, entry.body.global_position)
		if Vector2(spot.x - entry.body.global_position.x, spot.z - entry.body.global_position.z).length() > 0.3:
			walled.append(entry.title)
	check(walled.is_empty(), "the friends start out on open ground " + str(walled))
	check(school.kiting == null and get_nodes_in_group("kiting_vault").is_empty() and get_nodes_in_group("kiting_pallet").is_empty() and get_nodes_in_group("kiting_low").is_empty(), "the yards are bare: nothing to run rings round")
	check(school.get_node("Navigation").navigation_mesh.resource_path.ends_with("hunt_navigation.tres"), "the guard walks by the finer map")
	await until(func(): return school.hunt.started, 6.0)
	var hunter: CharacterBody3D = school.hunt.hunter
	check(hunter != null and hunter.model.get_script() == preload("res://scripts/guard_hunter_model.gd"), "the hunter wears the guard's body")
	check(hunter.CHASE_SPEED > player.RUN_SPEED, "the guard runs faster than a student")
	var map: RID = school.get_world_3d().navigation_map
	await until(func(): return NavigationServer3D.map_get_iteration_id(map) > 2, 5.0)

	hunter.set_physics_process(false)
	check(absf(hunter.CHASE_SPEED / player.RUN_SPEED - 1.05) < 0.01, "his base speed is 5%% over a sprint")
	player.global_position = Vector3(-30, 0.05, 66)

	# Right mouse held: the head turns back smoothly, not in one jump, and comes back the same way.
	player.look_back = 0.0
	player._pose_look_back()
	var turns := []
	for i in range(30):
		player.look_back = move_toward(player.look_back, 1.0, (1.0 / 60.0) / player.LOOK_BACK_SECONDS)
		player._pose_look_back()
		turns.append(player.camera.rotation.y)
	var steps_ok := true
	for i in range(1, turns.size()):
		steps_ok = steps_ok and turns[i] - turns[i - 1] < 0.4 and turns[i] >= turns[i - 1]
	check(steps_ok and absf(turns[-1] - player.LOOK_BACK_YAW) < 0.01, "the head sweeps round in about a third of a second")
	check(turns[1] - turns[0] < turns[10] - turns[9], "it eases out of the turn like a neck, not at full speed")
	for i in range(30):
		player.look_back = move_toward(player.look_back, 0.0, (1.0 / 60.0) / player.LOOK_BACK_SECONDS)
		player._pose_look_back()
	check(absf(player.camera.rotation.y) < 0.001 and player.look_back_eased == 0.0, "and turns back the same way")

	# Sprint, then C: a slide faster than running, paid for in breath.
	hunter.state = hunter.State.ROAM
	hunter.global_position = Vector3(-50, 0.05, 60)
	player.global_position = Vector3(-30, 0.05, 66)
	player.rotation.y = PI * 0.5
	player.velocity = -player.global_basis.z * player.RUN_SPEED
	var breath: float = player.stamina
	player._start_slide()
	check(player.slide_time > 0.0 and player.stamina < breath and player.crouching, "a slide costs stamina and drops you low")
	player._tick_slide(1.0 / 60.0)
	check(Vector2(player.velocity.x, player.velocity.z).length() > player.RUN_SPEED, "sliding starts faster than a sprint")
	player.slide_time = 0.0
	player.set_crouching(false, true)

	# Fatigue: chased, each second and each breath won back slows the next one.
	hunter.target = player
	hunter.state = hunter.State.CHASE
	player.fatigue = 0.0
	for i in range(30):
		player._tick_fatigue(1.0, 15.0)
	check(player.fatigue > 0.6 and player.recovery() < 0.5, "thirty seconds of chase: fatigue %.2f, breath back at %d%%" % [player.fatigue, player.recovery() * 100])
	hunter.state = hunter.State.SWEEP
	for i in range(8):
		player._tick_fatigue(1.0, 0.0)
	check(player.fatigue < 0.05, "shaking him off clears it")
	hunter.state = hunter.State.ROAM

	# He catches a friend: dragged off, locked in, a quarter of a life gone.
	var friend: CharacterBody3D = team.members[1].body
	friend.global_position = Vector3(30, 0.05, 66)
	hunter.global_position = friend.global_position + Vector3(1.0, 0, 0)
	player.global_position = Vector3(-30, 0.05, 66)
	await physics_frame
	hunter.target = friend
	hunter._seize()
	check(friend.seized and team.member(friend).status == team.Status.CARRIED, "a catch is a grab, not a death")
	# Lambdas copy locals, so the farthest point is kept in an array.
	var carried_far := [0.0]
	var start: Vector3 = friend.global_position
	var jailed := await until(func():
		# A friend fights the grip too, and on a long way may win: not in this test.
		team.member(friend).struggle = 0.0
		carried_far[0] = maxf(carried_far[0], friend.global_position.distance_to(start))
		return team.member(friend).status == team.Status.JAILED, 60.0)
	var held_at: Node3D = team.member(friend).jail
	check(jailed and carried_far[0] > 5.0, "he drags them %.0f m to a room and locks them in" % carried_far[0])
	check(absf(team.member(friend).life - (team.LIFE - team.CAPTURE_COST)) < 2.0, "the catch costs 200 of 600 seconds")
	check(held_at != null and held_at.is_locked() and team.beacons.has(held_at), "the room is locked and marked for the team")
	var left: float = team.member(friend).life
	await until(func(): return false, 2.0)
	check(team.member(friend).life < left - 1.5, "the bar keeps draining while locked up")

	# The other friends go and unlock it once he has walked off.
	hunter.fall_back(Vector3(-40, 0.05, -70), 40.0)
	var freed := await until(func(): return team.member(friend).status == team.Status.FREE, 90.0)
	check(freed, "a friend comes and lets them out")
	check(not friend.seized and not held_at.is_locked(), "free to run again, the door unlocked")

	# The player is caught: dragged, unable to act, but still looking around.
	hunter.state = hunter.State.ROAM
	hunter.global_position = player.global_position + Vector3(1.0, 0, 0)
	hunter.target = player
	hunter._seize()
	check(player.seized and player.captive and not player.can_use_item(), "caught, the player cannot do anything")
	# A then D then A fights the grip; one key hammered does nothing.
	var me = team.member(player)
	var press := func(code: Key) -> void:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = true
		team._unhandled_key_input(event)
	press.call(KEY_A)
	var one_press: float = me.struggle
	press.call(KEY_A)
	check(is_equal_approx(me.struggle, one_press) and one_press > 0.0, "the same key twice counts once")
	me.struggle = 0.995
	press.call(KEY_D)
	await physics_frame
	await physics_frame
	check(me.status == team.Status.FREE and not player.seized and hunter.state == hunter.State.STAGGER, "a full bar breaks his grip")
	check(me.escapes == 1, "and the next struggle is harder")
	hunter.stunned = false
	hunter.state = hunter.State.ROAM
	player.invulnerable_time = 0.0
	hunter.global_position = player.global_position + Vector3(1.0, 0, 0)
	hunter.target = player
	hunter._seize()
	press.call(KEY_A)
	check(absf(me.struggle - one_press / 1.5) < 0.002, "50%% harder after one escape: %.4f a press" % me.struggle)
	jailed = await until(func(): return me.status == team.Status.JAILED, 60.0)
	check(jailed and me.escapes == 0, "locked up in a room, the struggle count starts over")
	var my_room: Node3D = me.jail
	check(not player.seized and not player.captive and player.collision_layer == 0, "free to walk about the room, and never in the guard's way")
	player.global_position = team.outside(my_room)
	await physics_frame
	await physics_frame
	var inside_now: float = my_room.to_local(player.global_position).z * float(my_room.get_meta("swing_side", 1.0))
	check(inside_now > 0.3, "but not out through the doorway")
	check(not team.is_free(player) and not hunter._exposed(player), "the guard leaves a locked-up student alone")

	# Hold E at a locked door to let a friend out (the real key, three seconds).
	team._free_jail(my_room, team.members[2].body)
	var other: CharacterBody3D = team.members[3].body
	other.global_position = Vector3(30, 0.05, 66)
	team.seize(other)
	team.imprison(other, held_at)
	hunter.fall_back(Vector3(-40, 0.05, -70), 40.0)
	for entry in team.members.slice(1):
		if entry.body != other:
			entry.body.global_position = Vector3(-55, 0.05, -75)
	player.global_position = team.outside(held_at)
	await physics_frame
	check(team.prompt().begins_with("Giữ E"), "standing at the door says hold E: " + team.prompt())
	key(KEY_E, true)
	var unlocked := await until(func(): return team.member(other).status == team.Status.FREE, 5.0)
	key(KEY_E, false)
	check(unlocked, "holding E unlocks the room")

	# Third time is the end of a student.
	team.member(other).life = 100.0
	team.seize(other)
	team.imprison(other, held_at)
	check(team.member(other).status == team.Status.OUT and not other.visible, "a catch with under 250 left knocks them out")

	# Everyone locked up at once: the night is lost.
	# Dragged off, the last one may still break loose: it is over when the door shuts on them.
	var last: CharacterBody3D
	for entry in team.members:
		if entry.status == team.Status.FREE:
			last = entry.body
			team.seize(last)
			if team.standing() > 0:
				team.imprison(last, held_at)
	check(not team.lost, "while the last one is dragged along there is still hope")
	team.imprison(last, held_at)
	check(school.survival.finished and not school.survival.won and team.lost, "the whole team caught together loses the night")
	print("failures ", failures)
	quit(failures)
