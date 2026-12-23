extends SceneTree
# Night 2's cameras: what a camera sees, the radio call that sends the patrolling guard, the camera
# room's guard drawn out by a can and back to his chair, the main switch (15
# game minutes), the server hacked or smashed (for good, saved), the cans in the bag through a
# save and a restore.
# godot --headless --path . --fixed-fps 60 --script tools/validate_cameras.gd
const CameraSystem := preload("res://scripts/cement/camera_system.gd")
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

func face(player: CharacterBody3D, at: Vector3) -> void:
	var flat := at - player.global_position
	player.rotation.y = atan2(-flat.x, -flat.z)
	player.camera.rotation = Vector3(atan2(at.y - player.camera.global_position.y, Vector2(flat.x, flat.z).length()), 0, 0)

func hold_e(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.physical_keycode = KEY_E
	key.pressed = down
	Input.parse_input_event(key)

# Plays an outage through: how long it was dark, how long his chair was empty.
func outage(cams: Node) -> Dictionary:
	var seen := {"mended": false, "seated": false, "dark": 0.0, "away": 0.0, "patrol_near": INF, "caught": false}
	for i in range(60 * 240):
		await physics_frame
		if cams.mending: seen.mended = true
		if cams.power_off(): seen.dark += 1.0 / 60.0
		seen.away += 1.0 / 60.0
		seen.patrol_near = minf(seen.patrol_near, cams.night.guard.guard.global_position.distance_to(CameraSystem.STORE_LOOKS[1]))
		if cams.night.fail_clock >= 0.0: seen.caught = true
		if not cams.power_off() and cams.watcher_state == CameraSystem.Watcher.SEATED:
			seen.seated = true
			break
	return seen

func run() -> void:
	# An empty bag whatever the save holds; the real save is put back after.
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh())
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(30)
	var night: Node = school.cement_night
	var cams: Node = night.cameras
	var player: CharacterBody3D = school.player
	var patrol: Node3D = night.guard.guard
	night.guard.stop()
	night.tip_index = 99
	check(cams != null and cams.cameras.size() == CameraSystem.CAMERAS.size(), "%d cameras are up" % CameraSystem.CAMERAS.size())
	check(cams.cameras.size() == cams.screens.size(), "One camera for each of the %d screens" % cams.screens.size())
	check(cams.live() and cams.cameras.all(func(c: Node3D) -> bool: return c.live), "All cameras live at the start")
	check(cams.watcher.visible and cams.watcher_state == CameraSystem.Watcher.SEATED and cams.watcher.task.get("anim", "") == "sit", "The camera room's guard sits at the screens")
	check(cams.watcher.global_position.distance_to(CameraSystem.SEAT) < 0.05, "He is in his chair in A-106")
	check(not player.inventory.has("chalk"), "No free chalk: only what was bought")
	var label: Label3D = null
	for node in school.get_node("Architecture").get_children():
		if node is Label3D and node.text.begins_with("A-106"): label = node
	check(label != null and label.text.contains("PHÒNG BẢO VỆ"), "A-106's sign reads PHÒNG BẢO VỆ")
	# Seeing a camera for the first time.
	check(not night.state.cams_seen and cams.status_text() == "", "No camera line before one has been seen")
	var cam: Node3D = cams.cameras[0]
	player.global_position = cam.global_position + Vector3(-4, -2.7, 0)
	face(player, cam.global_position)
	await frames(3)
	check(night.state.cams_seen, "Looking at a camera sets cams_seen (\"Phải đi tắt camera...\")")
	check(cams.status_text().begins_with("●"), "HUD: cameras on")
	# A camera seeing the player sends the patrolling guard.
	night.guard.start(night.minute(), Vector3(14.0, 0.05, 7.5))
	await frames(2)
	cam.clock = cam.period * 0.5
	cam.pan = 0.0
	var spot: Vector3 = cam.lens() + cam.forward() * 8.0
	spot.y = 0.05
	var skip: Array[RID] = [player.get_rid()]
	player.global_position = spot
	await frames(2)
	check(cam.sees(player.sight_point(), skip), "A camera sees someone standing in its red light")
	await frames(40)
	check(cams.alert_clock > 0.0, "Half a second in view: the watcher calls it in")
	check(patrol.task.get("do", "") in ["walk", "face"] and patrol.tasks.size() >= 1, "The patrolling guard sets off for the spot")
	var behind: Vector3 = cam.lens() - cam.forward() * 1.5
	behind.y = 0.05
	check(not cam.sees(behind + Vector3.UP, skip), "Not seen behind the camera")
	night.guard.stop()
	# The watcher drawn out by a can landing in the hall.
	cams.alert_clock = 0.0
	# Upstairs, out of his way: he would catch anyone he walks past.
	player.global_position = Vector3(-23.5, 3.95, 30.0)
	await frames(2)
	school.emit_noise(Vector3(-23.5, 0.05, 40.0), 22.0, "can")
	await frames(2)
	check(cams.watcher_state == CameraSystem.Watcher.AWAY, "A can landing in the hall draws him out of his chair")
	check(cams.status_text().begins_with("◐"), "HUD: nobody watching")
	check(not cams.watched(), "Nobody at the screens: cameras call nothing in")
	var left_seat := false
	var back := false
	for i in range(60 * 60):
		await physics_frame
		if cams.watcher.global_position.distance_to(CameraSystem.SEAT) > 3.0: left_seat = true
		if left_seat and cams.watcher_state == CameraSystem.Watcher.SEATED:
			back = true
			break
	check(left_seat, "He walked off to look")
	check(back and cams.watcher.global_position.distance_to(CameraSystem.SEAT) < 0.05, "He comes back and sits down again")
	# A noise far away does not move him.
	school.emit_noise(Vector3(30.0, 0.05, -40.0), 22.0, "can")
	await frames(2)
	check(cams.watcher_state == CameraSystem.Watcher.SEATED, "A can far off is not heard")
	# A can by CAM 01, far from his room: he stays put and radios the patrol guard over.
	cams.alert_clock = 0.0
	var by_cam := Vector3(-12.0, 0.05, 7.5)
	check(not CameraSystem.near_room(by_cam) and CameraSystem.near_room(Vector3(-23.5, 0.05, 40.0)) and CameraSystem.near_room(Vector3(-29.0, 0.05, 17.0)), "His side of the school: the west wing and the library, not the main hall")
	night.guard.start(night.minute(), Vector3(14.0, 0.05, -20.0))
	await frames(2)
	school.emit_noise(by_cam, 22.0, "can")
	await frames(2)
	var walker: Node3D = night.guard.guard
	var start_distance := walker.global_position.distance_to(by_cam)
	await frames(240)
	var sent := walker.global_position.distance_to(by_cam) < start_distance - 4.0
	check(cams.watcher_state == CameraSystem.Watcher.SEATED, "A can far from his room: he stays in his chair")
	check(sent, "...and radios the patrol guard to go and look")
	check(cams.alert_clock > 0.0, "One call, then a pause before the next")
	night.guard.stop()
	# With the power off no camera hears anything: nobody is called.
	cams.alert_clock = 0.0
	night.state.power_out = true
	cams._apply_power()
	check(cams._camera_hearing(by_cam, 22.0) == null, "Cameras off: nothing far away reaches him")
	night.state.power_out = false
	cams._apply_power()
	# Running past the camera room: he hears it and comes out to look, but hearing alone never
	# catches anyone.
	var seat_awareness := 0.0
	var caught := false
	for i in range(200):
		player.global_position = Vector3(-23.5, 0.05, 52.0 - i * 0.05)
		if i % 17 == 0: school.emit_noise(player.global_position, player.movement_noise(true, false), "steps")
		await physics_frame
		if night.fail_clock >= 0.0: caught = true
		seat_awareness = maxf(seat_awareness, cams.watcher.awareness)
	check(not caught and seat_awareness < 1.0, "Running past the camera room is heard, not caught (awareness %.2f)" % seat_awareness)
	check(cams.watcher_state == CameraSystem.Watcher.AWAY, "He gets up to see who ran past")
	player.global_position = Vector3(-23.5, 3.95, 30.0)
	for i in range(60 * 60):
		await physics_frame
		if cams.watcher_state == CameraSystem.Watcher.SEATED: break
	check(cams.watcher_state == CameraSystem.Watcher.SEATED and night.fail_clock < 0.0, "Finds nobody and sits down again")
	# Cans: from the snack table into the bag, kept by a save, given back by a restore.
	var can: Node3D = cams.can_items["table_1"]
	can.interact(player)
	check(player.inventory.count("can") == 1 and night.state.cans_taken.has("table_1") and not can.visible, "A can from his table goes into the bag")
	night._save("test")
	check(night.checkpoint.state.cans == 1, "The save counts the can in the bag")
	cams.can_items["table_2"].interact(player)
	check(player.inventory.count("can") == 2, "A second can")
	night._fail("test")
	await frames(roundi(night.FAIL_SECONDS * 60) + 10)
	check(player.inventory.count("can") == 1 and cams.can_items["table_2"].visible, "Restored: one can, the second back on the table")
	check(cams.watcher_state == CameraSystem.Watcher.SEATED and cams.watcher.sensing, "Restored: he is back at the screens")
	# The steel lockers by his wall: somewhere to stand in while he walks past.
	check(cams.lockers.size() == 3, "Three steel lockers to hide in")
	player.global_position = cams.lockers[1].approach_position()
	face(player, cams.lockers[1].global_position + Vector3.UP)
	await frames(3)
	cams.lockers[1].interact(player)
	await frames(30)
	check(player.is_hidden(), "E at a locker: inside it")
	check(not cams.watcher.can_see_player(), "...where he cannot see in")
	player.end_hide()
	await frames(30)
	check(not player.is_hidden(), "and out again")
	# Throwing it: it lands, is heard and can be picked up again.
	night.guard.stop()
	player.global_position = Vector3(-23.5, 0.05, 30.0)
	player.rotation = Vector3.ZERO
	player.camera.rotation = Vector3.ZERO
	player.select_item("can")
	check(player.throw_chalk(0.4), "A can is thrown (held left click, let go)")
	check(player.inventory.count("can") == 0, "It has left the bag")
	await frames(90)
	check(cams.thrown.size() == 1 and cams.thrown[0].landed, "It lies where it landed")
	var pick: Node3D = cams.thrown[0].get_node_or_null("PickCan")
	check(pick != null and pick.interact(player) and player.inventory.count("can") == 1, "E picks it up again")
	# The main switch.
	cams.sit()
	player.flashlight.hide()
	player.global_position = Vector3(-23.5, 3.95, 30.0)
	night.guard.start(night.minute())
	await frames(30)
	var lit: float = school.normal_environment.ambient_light_energy
	cams.breaker.interact(player)
	await frames(30)
	check(cams.power_off() and not cams.live() and not cams.cameras[0].live, "The main switch puts the cameras out")
	check(cams.status_text().contains("mất điện"), "HUD: no power")
	check(school.local_lights.all(func(l: Node3D) -> bool: return not l.visible) and not school.get_node("SaveRoomLamp").visible, "The school's lamps are out, the save room's too")
	check(cams.lamp_glass.size() > 100 and cams.lamp_glass.keys().all(func(n: Node) -> bool: return n.material_override == cams.dead_glass), "%d lamps have stopped glowing" % cams.lamp_glass.size())
	check(school.normal_environment.ambient_light_energy < lit * 0.5, "It is darker everywhere")
	night.computer.open_ui()
	check(not night.computer.screen_face.visible and not night.computer.ui_open(), "The principal's computer is dead")
	check(cams.watcher_state == CameraSystem.Watcher.AWAY, "The watcher leaves his chair for the switch")
	check(patrol.task.get("do", "") in ["face", "walk"] and patrol.tasks.any(func(t: Dictionary) -> bool: return t.get("to", Vector3.ZERO) == CameraSystem.STORE_LOOKS[1]), "The patrolling guard goes to look round the store")
	var out := await outage(cams)
	check(out.mended and out.dark > 45.0 and out.dark < 90.0, "He mends it himself: dark for %.0f s" % out.dark)
	check(cams.live() and cams.cameras[0].live and school.get_node("SaveRoomLamp").visible and night.computer.powered, "Cameras, lamps and computer are back")
	check(cams.lamp_glass.keys().all(func(n: Node) -> bool: return n.material_override != cams.dead_glass) and is_equal_approx(school.normal_environment.ambient_light_energy, lit), "The glow and the light are back as they were")
	check(out.seated and out.away > 95.0 and out.away < 160.0, "Nobody at the screens for %.0f s" % out.away)
	check(out.patrol_near < 1.5, "The patrolling guard did look round the store (%.1f m)" % out.patrol_near)
	check(not out.caught, "Nobody was caught meanwhile")
	# The second time with the fuse gone; caught in the dark, the night goes back to how the save had it.
	night._save("power on")
	cams.breaker.interact(player)
	cams.breaker.interact(player)
	check(night.state.fuse_taken and night.state.fuse_missing and cams.breaker.prompt == "Cầu dao đang ngắt", "E again takes the fuse, once")
	night._fail("test")
	await frames(roundi(night.FAIL_SECONDS * 60) + 10)
	check(not cams.power_off() and not night.state.fuse_taken and night.state.power_cuts == 1 and not school.progression.blackout, "Caught: power, fuse and count as they were at the save")
	cams.breaker.interact(player)
	cams.breaker.interact(player)
	night._save("dark")
	night._fail("test")
	await frames(roundi(night.FAIL_SECONDS * 60) + 10)
	check(cams.power_off() and cams.watcher_state == CameraSystem.Watcher.AWAY, "Saved in the dark: dark again after a restore, and he sets off again")
	night.guard.stop()
	var longer := await outage(cams)
	check(longer.mended and longer.dark > out.dark + 20.0, "Without the fuse he needs longer: %.0f s" % longer.dark)
	check(cams.breaker.prompt.contains("khóa"), "After the second time the box is locked")
	cams.breaker.interact(player)
	check(not cams.power_off(), "and cannot be cut again")
	# He never gets there: the power comes back by itself.
	night.state.power_cuts = 1
	cams.breaker.interact(player)
	cams.watcher.run([])
	cams.outage = CameraSystem.OUTAGE_LIMIT - 0.1
	await frames(20)
	check(not cams.power_off(), "The power never stays off for good")
	cams.sit()
	night.guard.stop()
	await frames(2)
	# The server: he sees anyone at the rack while he sits there.
	night._save("before rack")
	player.global_position = CameraSystem.RACK + Vector3(0, 0, 0.9)
	face(player, CameraSystem.RACK + Vector3.UP)
	await frames(3)
	check(cams.watcher.can_see_player(), "Seated, he sees anyone at the rack beside him")
	cams.watcher.sensing = false
	cams.watcher_state = CameraSystem.Watcher.AWAY
	hold_e(true)
	await frames(2)
	cams.rack_item.interact(player)
	await frames(roundi(CameraSystem.HACK_SECONDS * 60) + 20)
	hold_e(false)
	await frames(2)
	check(night.state.server, "Held E for %d s at the rack: the server is wiped" % roundi(CameraSystem.HACK_SECONDS))
	check(not cams.live() and not cams.cameras.any(func(c: Node3D) -> bool: return c.live), "Every camera is off for good")
	check(night.checkpoint.state.server, "That is saved")
	check(cams.curse_pending, "He swears when he is back at his desk")
	cams.sit()
	check(not cams.curse_pending, "...and did")
	night.add_minutes(60.0)
	await frames(3)
	check(not cams.live(), "Still off an hour later")
	# Smashing it with the axe instead (from the save before the rack).
	night.state.server = false
	cams._apply_power()
	night.state.axe = true
	night.sync_axe()
	cams.watcher.sensing = false
	player.select_item("axe")
	player.global_position = CameraSystem.RACK + Vector3(0, 0, 1.3)
	face(player, CameraSystem.RACK + Vector3.UP)
	for i in range(CameraSystem.SMASH_HITS):
		player.use_selected_item()
		await frames(70)
	check(night.state.server and cams.hits == CameraSystem.SMASH_HITS and night.fail_clock < 0.0, "%d blows of the axe wreck the server" % CameraSystem.SMASH_HITS)
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else:
		FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
