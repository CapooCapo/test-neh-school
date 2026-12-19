extends SceneTree
# Breaking the cement (scripts/cement/cement_wall.gd): cracks spread by Dijkstra, cells fall out,
# a crouching-sized hole from the floor opens the way. A blow he can hear brings the guard, and a
# half-broken wall he sees ends the try (back to the save, wall whole again). With him far out in
# the grounds the wall can be broken through in a sensible number of blows, and the player really
# crawls through.
# godot --headless --path . --fixed-fps 60 --script tools/validate_cement_wall.gd
const CementGuard := preload("res://scripts/cement/cement_guard.gd")
const CementWall := preload("res://scripts/cement/cement_wall.gd")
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

# Greedy but honest: hit the weakest standing cell inside the hole's columns, lowest rows first.
func best_target(wall: Node) -> int:
	var best := -1
	for row in range(CementWall.HOLE.y):
		for col in range(2, 2 + CementWall.HOLE.x):
			var i := CementWall.index(col, row)
			if wall.broken(i): continue
			if best < 0 or wall.hp[i] < wall.hp[best]: best = i
		if best >= 0: return best
	return best

func run() -> void:
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(20)
	var night: Node = school.cement_night
	var wall: Node = night.wall
	var patrol: Node = night.guard
	var guard: Node3D = patrol.guard
	var player: CharacterBody3D = school.player
	# Straight to step 5: everything before it done and saved.
	night.state.photo = true
	night.state.retaken = true
	night.state.found = ["door", "clock", "board", "plant"]
	night.state.visited = ["door", "clock", "board", "plant"]
	night.state.axe = true
	night._apply_state()
	player.global_position = Vector3(-34.0, 0.05, -40.6)
	player.rotation.y = 0.0
	night._save("test")
	await frames(3)
	check(night.step() == 5 and wall.item.visible, "Step 5: the cement can be struck")
	check(not wall.built and school.get_node("SealedDoor/Cement").get_child(0) is CollisionShape3D, "Whole slab until the first blow")
	# The axe is in the bag's second slot; taking it up (key 2) puts the torch away. At the wall
	# the lit torch is laid on the floor lighting the cement, picked up on stepping away, and lit
	# again in hand when its slot is chosen there.
	check(player.inventory[night.AXE_SLOT] == "axe" and player.inventory.has("camera"), "The axe is in slot 2, the camera moved along: %s" % [player.inventory])
	var torch_slot: int = player.inventory.find("torch")
	player.select_slot(torch_slot)
	player.flashlight.visible = true
	await frames(2)
	player.press_slot(night.AXE_SLOT)
	await frames(3)
	check(wall.holding() and wall.held_axe.visible and not player.flashlight.visible and wall.floor_torch != null, "Key 2 at the wall: axe in hand, the torch on the floor")
	check(player.ITEM_NAMES.has("axe") and not player.drop_selected_item(), "It has a name in the bar and cannot be dropped")
	player.global_position = Vector3(-34.0, 0.05, -35.0)
	await frames(3)
	check(wall.holding() and wall.floor_torch == null, "Stepping away: the torch picked up, the axe still in hand")
	player.global_position = Vector3(-34.0, 0.05, -40.6)
	await frames(3)
	check(wall.floor_torch != null, "Back at the wall: the torch down again")
	player.press_slot(torch_slot)
	await frames(3)
	check(not wall.held_axe.visible and player.flashlight.visible and wall.floor_torch == null, "Key %d: torch back in hand, lit; axe away" % (torch_slot + 1))
	wall.use_at_wall()
	await frames(3)
	check(wall.holding() and wall.floor_torch != null, "E at the wall takes the axe up")
	player.global_position = Vector3(-34.0, 0.05, -40.6)
	await frames(3)
	# He is indoors: a blow is heard, he comes, sees the dent: no catch, but he patrols harder from then on.
	patrol.start(night.minute(), Vector3(-21.0, 0.05, -40.5))
	guard.sensing = false
	check(night.wall_heard(), "Indoors he would hear it")
	player.camera.rotation = Vector3(-0.3, 0, 0)
	player.use_selected_item()
	check(wall.built and wall.blows == 1 and wall.damaged(), "A blow: the slab turns into cells and takes damage")
	check(night.wall_alarm and guard.busy_with("face") or guard.busy_with("walk"), "He heard it and is coming")
	var found := -1
	for i in range(60 * 20):
		await physics_frame
		if night.state.wall_found:
			found = i
			break
	check(found >= 0, "He finds the dent in the wall (%d frames)" % found)
	check(not night.locks_player() and night.fail_clock < 0.0, "Finding it does not catch the player")
	check(patrol.alert and guard.patrol_pace > CementGuard.Guard.HUNT_WALK and guard.patrol.has(CementGuard.ALERT_STOP), "He is on his guard: faster, and back past the doorway every few stops")
	check(wall.damaged(), "The dent stays")
	check(night._guard_extra().contains("gắt hơn"), "HUD: he is patrolling harder")
	# Caught later, back to a save from before he found it: the wall whole and him calm again.
	night._fail("test")
	await frames(int(night.FAIL_SECONDS * 60) + 10)
	check(not wall.built and not wall.damaged() and night.step() == 5 and not patrol.alert, "Back at the save: the cement is whole again, he is calm")
	# He is far out in the grounds: blows are not heard; count them to a hole.
	patrol.start(night.minute(), CementGuard.OUTSIDE[7].at)
	patrol.out_round = true
	guard.patrol = CementGuard.OUTSIDE.duplicate()
	guard.patrol_index = 8
	guard.sensing = false
	await frames(2)
	check(not night.wall_heard(), "Far out in the grounds he would not hear it")
	var back: float = patrol.seconds_until_back()
	check(back > 20.0, "The HUD knows when he will be back (%.0f s)" % back)
	guard.stop()
	guard.place(CementGuard.OUTSIDE[7].at, CementGuard.OUTSIDE[8].at)
	var blows := 0
	var spread_max := 0
	while not wall.is_open() and blows < 200:
		var target := best_target(wall)
		if target < 0: break
		var before := 0
		for i in range(CementWall.COLS * CementWall.ROWS):
			if wall.hp[i] < wall.hard[i]: before += 1
		wall.strike(target)
		blows += 1
		var after := 0
		for i in range(CementWall.COLS * CementWall.ROWS):
			if wall.hp[i] < wall.hard[i]: after += 1
		spread_max = maxi(spread_max, after - before)
	check(spread_max >= 2, "A crack reaches past the cell hit (up to %d new cells)" % spread_max)
	check(wall.cracks.size() > 10, "Crack segments are drawn (%d)" % wall.cracks.size())
	check(wall.is_open() and blows >= 15 and blows <= 45, "Broken through in %d blows (15-45 wanted, about %.0f s of chopping)" % [blows, blows * CementWall.SWING_SECONDS])
	wall.opened.emit()
	await frames(2)
	check(night.state.wall and night.checkpoint.state.wall and night.step() == 6, "Through: saved, next the safe")
	check(not wall.item.visible, "Nothing left to strike")
	# The player crawls through the hole.
	player.global_position = Vector3(-34.0, 0.05, -41.0)
	player.rotation.y = 0.0
	player.set_crouching(true, true)
	await frames(5)
	var hole_x := -34.0 - 0.65 + (2 + CementWall.HOLE.x * 0.5) * CementWall.CELL.x
	player.global_position.x = hole_x
	for i in range(150):
		player.velocity = Vector3(0, player.velocity.y, -1.2)
		player.move_and_slide()
		await physics_frame
	check(player.global_position.z < -42.5, "Crouching, the player gets through the hole (z %.2f)" % player.global_position.z)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
