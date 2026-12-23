extends SceneTree
# The cement chapter: patrol routes on the navmesh, the guard's indoor/outdoor schedule, the save
# room, the photo saving on pickup, being caught (back to the latest save, later finds lost), and
# the guard really seeing the player.
# godot --headless --path . --fixed-fps 60 --script tools/validate_cement_night.gd
const CementGuard := preload("res://scripts/cement/cement_guard.gd")
const Gear := preload("res://scripts/night_gear.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func run() -> void:
	# The bag comes from the save and the night's pay goes into it: put the real one back after.
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh().merged({"bag": ["medicine", "battery", "chalk", "medicine"]}, true))
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(20)
	var night: Node = school.cement_night
	check(night != null and school.progression.free_roam, "The chapter starts in free roam")
	var bag: CharacterBody3D = school.player
	check(bag.inventory == (["torch", "", "camera", "medicine", "battery", "chalk"] as Array[String]), "The bag: torch, the axe's empty slot, phone, three things bought %s" % [bag.inventory])
	check(bag.camera_is_phone and bag.item_name("camera") == "Điện thoại", "The camera is Peter's phone")
	check(night.left_home == ["medicine"], "A fourth thing from an older save waits at home")
	check(not bag.add_item("can") and bag.inventory[night.AXE_SLOT] == "", "Nothing else goes into the axe's slot")
	bag.select_item("camera")
	check(not bag.drop_selected_item() and bag.inventory.has("camera"), "The phone cannot be dropped")
	bag.select_item("torch")
	check(school.progression.journal_context().begins_with("TRƯỜNG NEH\n"), "The journal names the school, not a night's number")
	check(night.step() == 0 and school.progression.current_goal() == night.goal(), "Goal is step 0: " + night.goal())
	check(night.hud != null and night.hud.target == night.PHOTO_AT, "The marker points at the old photo")
	check(school.progression.room_available(1104) and school.progression.room_available(101), "Principal's office and save room open")
	var cement := school.get_node_or_null("SealedDoor/Cement")
	check(cement != null, "Cement fills the sealed doorway")
	var guard: Node3D = night.guard.guard
	check(guard.visible and guard.sensing and guard.hunting, "The guard is on patrol and sensing")
	# Every leg of both patrols must be walkable on the navmesh.
	for route in [["inside", CementGuard.INSIDE], ["outside", CementGuard.OUTSIDE]]:
		var stops: Array = route[1]
		var bad: Array = []
		for i in range(stops.size()):
			var a: Vector3 = stops[i].at
			var b: Vector3 = stops[(i + 1) % stops.size()].at
			guard.global_position = a
			var path: Array = guard.route_to(b)
			var reached := path.size() >= 2 and Vector2(path[-2].x - b.x, path[-2].z - b.z).length() < 2.0 if path.size() >= 2 else false
			if not reached:
				bad.append("%s -> %s" % [a, b])
		check(bad.is_empty(), "All %s patrol legs reach their stop %s" % [route[0], bad])
	for stop in CementGuard.INSIDE:
		check(CementGuard.indoors(stop.at), "Indoor stop %s is indoors" % stop.at)
	var outdoor := 0
	for stop in CementGuard.OUTSIDE:
		if not CementGuard.indoors(stop.at): outdoor += 1
	check(outdoor >= CementGuard.OUTSIDE.size() - 1, "Outdoor stops are outdoors (%d/%d)" % [outdoor, CementGuard.OUTSIDE.size()])
	# Schedule: out after 15-20 game minutes indoors, back in, next round 15-20 minutes on.
	var patrol: Node = night.guard
	patrol.start(10.0)
	check(patrol.next_out >= 25.0 and patrol.next_out <= 30.0, "First round outside 15-20 minutes on (%.1f)" % patrol.next_out)
	var went := [false]
	patrol.went_out.connect(func() -> void: went[0] = true)
	patrol.tick(patrol.next_out + 0.1)
	check(went[0] and patrol.out_round and guard.patrol == CementGuard.OUTSIDE, "He goes out when the time comes")
	guard.patrol_index = CementGuard.OUTSIDE.size()
	patrol.tick(40.0)
	check(guard.patrol != CementGuard.OUTSIDE, "After the last outdoor stop the indoor patrol is next")
	guard.global_position = Vector3(0, 0.05, 7.5)
	var came := [false]
	patrol.came_in.connect(func() -> void: came[0] = true)
	patrol.tick(41.0)
	check(came[0] and not patrol.out_round and patrol.next_out >= 56.0 and patrol.next_out <= 61.0, "Back indoors, next round 15-20 minutes later")
	guard.global_position = Vector3(46, 0.05, -30)
	check(patrol.outside_now(), "The HUD can tell he is outside")
	# Keep him away while the player moves about.
	patrol.start(night.minute(), Vector3(39.5, 0.05, -15.0))
	guard.sensing = false
	var player: CharacterBody3D = school.player
	# The save room saves on the way in.
	player.global_position = Vector3(-29.5, 0.05, 9.0)
	await frames(3)
	player.global_position = Vector3(-29.5, 0.05, -2.0)
	await frames(3)
	check(night.checkpoint.at.distance_to(Vector3(-29.5, 0.05, -2.0)) < 0.5, "Walking into the save room saves there")
	# The photo saves when it is looked at.
	player.global_position = Vector3(-30.6, 0.05, -31.5)
	await frames(2)
	night._toggle_drawer()
	night.photo.interact(player)
	night.compare.close()
	check(night.state.photo and night.checkpoint.state.photo and night.step() == 1, "Looking at the photo saves and moves to step 1")
	var saved_at: Vector3 = night.checkpoint.at
	var saved_minute: float = night.minute()
	# Something found after the save is lost when caught.
	night.state.axe = true
	player.inventory[player.inventory.find("battery")] = ""
	player.health = 40.0
	var supply: Node3D = school.survival.items[0]
	supply.collected = true
	supply.hide()
	player.global_position = Vector3(-18, 0.05, -66)
	school.survival.preparation_time += 60.0
	guard.caught.emit()
	await frames(2)
	check(night.locks_player() and school.progression.controls_player(), "Caught: the player is held while the card shows")
	await frames(int(night.FAIL_SECONDS * 60) + 10)
	check(not night.locks_player(), "The night carries on after the card")
	check(player.global_position.distance_to(saved_at) < 0.5, "Back at the latest save")
	check(absf(night.minute() - saved_minute) < 0.2, "The clock is back at the save's time")
	check(player.inventory.has("battery") and player.health == 100.0, "What was used since the save is back in the bag, the health too")
	check(not supply.collected and supply.visible, "Supplies picked up since the save lie there again")
	check(night.state.photo and not night.state.axe, "Finds before the save are kept, later ones lost")
	check(guard.global_position.distance_to(player.global_position) > 20.0, "The guard starts again far away")
	# The shed: taking the axe brings him in. Standing in the open, or breathing under the bench
	# while he is inside, gets you caught and the axe is lost; holding your breath gets you through.
	var shed: Node = night.shed
	player.flashlight.visible = false
	check(shed.axe.visible and not night.state.axe, "The axe lies on the shed's bench")
	shed.toggle_door()
	await frames(90)
	check(absf(shed.door.rotation.y - PI * 0.5) < 0.05, "E opens the shed door inwards")
	shed.toggle_door()
	await frames(90)
	guard.global_position = shed.GUARD_FROM
	var to_door: Array = guard.route_to(shed.AT_DOOR)
	check(to_door.size() >= 1 and to_door[-1].distance_to(shed.AT_DOOR) < 0.6, "He can walk from the yard to the shed door")
	for scenario in ["open", "breathe", "hold"]:
		player.global_position = Vector3(-17.5, 0.1, -70.0)
		await frames(3)
		shed.test_hold = scenario == "hold"
		shed.take_axe()
		check(night.state.axe and not shed.axe.visible and night.guard.scripted and shed.busy(), "[%s] Taking the axe: he is coming" % scenario)
		check(school.player.inventory[night.AXE_SLOT] == "axe", "[%s] The axe goes into slot 2" % scenario)
		check(night.goal().begins_with("Trốn"), "[%s] The goal says hide" % scenario)
		if scenario != "open":
			player.begin_hide(shed.bench)
			shed.bench.occupant = player
		var saw_inside := false
		var result := ""
		for i in range(60 * 30):
			await physics_frame
			if shed.phase == "inside": saw_inside = true
			if night.locks_player():
				result = "caught"
				break
			if not shed.busy():
				result = "through"
				break
		if scenario == "open":
			check(result == "caught", "[open] Standing in the shed he catches you (%s)" % result)
		elif scenario == "breathe":
			check(result == "caught" and saw_inside, "[breathe] A breath under the bench while he is inside: caught (%s)" % result)
		else:
			check(result == "through" and saw_inside, "[hold] Holding the breath he leaves without seeing you (%s)" % result)
		if result == "caught":
			await frames(int(night.FAIL_SECONDS * 60) + 10)
			check(not night.state.axe and shed.axe.visible and not shed.busy() and not night.guard.scripted, "[%s] Back at the save: the axe is on the bench again" % scenario)
			check(not school.player.inventory.has("axe"), "[%s] ... and out of the bag" % scenario)
			check(shed.door_goal == 0.0 and not player.is_hidden(), "[%s] Door shut, player out of hiding" % scenario)
		else:
			check(night.checkpoint.state.axe and night.state.axe, "[hold] The axe is saved once he has gone")
			check(not night.guard.scripted and guard.patrol.size() > 0, "[hold] He is back on his patrol")
			check(shed.door_goal == 0.0, "[hold] He shut the door behind him")
	shed.test_hold = false
	player.end_hide()
	await frames(3)
	# He really sees someone standing in his torch beam.
	player.global_position = Vector3(-21, 0.05, -40.5)
	player.flashlight.visible = true
	guard.stop()
	guard.place(Vector3(-27, 0.05, -40.5), player.global_position)
	guard.sensing = true
	guard.catch_on_sight = true
	night.fail_clock = -1.0
	var caught_at := -1
	for i in range(240):
		await physics_frame
		if night.locks_player():
			caught_at = i
			break
	check(caught_at >= 0, "Standing in his beam gets you caught (%d frames)" % caught_at)
	night._settle_gear()
	var home := Gear.read()
	check(home.money == Gear.START_MONEY + Gear.NIGHT_PAY, "Finishing the night pays")
	check(home.bag == ["medicine", "battery", "medicine"], "Unused goods and what waited at home are kept, chalk and the axe are not %s" % [home.bag])
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else:
		FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
