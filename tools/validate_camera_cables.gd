extends SceneTree
# The cable box by each of Night 1's cameras: on its wall, in reach and out of its own camera's
# sight; pulled out by holding E, that camera alone goes blind; the watcher notices only from his
# chair; the patrolling guard walks over and plugs it in, comes back to it after a noise, and
# locks the box the second time; saved and restored.
# godot --headless --path . --fixed-fps 60 --script tools/validate_camera_cables.gd
const CameraSystem := preload("res://scripts/cement/camera_system.gd")
const Cables := preload("res://scripts/cement/camera_cables.gd")
const Gear := preload("res://scripts/night_gear.gd")
# Upstairs, out of everybody's way.
const AWAY := Vector3(-23.5, 3.95, 30.0)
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
	for i in range(count): await physics_frame

func until(done: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 60)):
		if done.call(): return i / 60.0
		await physics_frame
	return -1.0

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

func run() -> void:
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh())
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(30)
	var night: Node = school.cement_night
	var cams: Node = night.cameras
	var cables: Node3D = cams.cables
	var player: CharacterBody3D = school.player
	var patrol: Node3D = night.guard.guard
	var skip: Array[RID] = [player.get_rid()]
	night.guard.stop()
	night.tip_index = 99
	# Every box: on the wall, within reach, out of its own camera's sight.
	cams.watcher.sensing = false
	player.set_physics_process(false)
	for cam in cams.cameras:
		var info: Dictionary = Cables.BOXES[cam.label]
		var hit := school.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(info.at + info.out * 0.6, info.at - info.out * 0.3, 1))
		var on_wall: bool = not hit.is_empty() and hit.position.distance_to(info.at) < 0.04
		player.global_position = cables.stand(cam.label)
		face(player, info.at)
		await frames(2)
		var reached: bool = player.get_interaction_target() == cables.boxes[cam.label].item
		var seen := 0
		for i in range(40):
			cam.clock = cam.period * i / 40.0
			cam._aim()
			if cam.sees(player.sight_point(), skip): seen += 1
		patrol.place(CameraSystem.CementGuardScript.HOME, Vector3.ZERO)
		var route: Array = patrol.route_to(cables.stand(cam.label))
		var walked: bool = route.size() > 1 and route[-2].distance_to(cables.stand(cam.label)) < 1.0 or route.size() == 1
		check(on_wall and reached and player.can_fit(cables.stand(cam.label), 1.75), "%s: box on the wall and in reach (%s, %s)" % [cam.label, on_wall, reached])
		check(seen == 0, "%s: its own camera does not see who stands there (%d/40)" % [cam.label, seen])
		check(walked, "%s: the guard can walk to it" % cam.label)
	patrol.stop()
	# Holding E: let go early and nothing happens.
	var label := "CAM 05"
	var cam5: Node3D = cams.cameras[4]
	player.global_position = cables.stand(label)
	face(player, Cables.BOXES[label].at)
	hold_e(true)
	await frames(2)
	cables.boxes[label].item.interact(player)
	await frames(60)
	check(cables.pulling == label and night.hud.breath_box.visible, "Holding E pulls at the cable, with a bar")
	hold_e(false)
	await frames(3)
	check(not cables.is_out(label) and cables.pulling == "" and cam5.live, "Let go early: still plugged in")
	hold_e(true)
	await frames(2)
	cables.boxes[label].item.interact(player)
	await frames(roundi(Cables.PULL_SECONDS * 60) + 10)
	hold_e(false)
	await frames(2)
	check(cables.is_out(label) and not cam5.live, "Held for %d s: the camera is blind" % roundi(Cables.PULL_SECONDS))
	check(cams.live() and cams.cameras.filter(func(c: Node3D) -> bool: return c.live).size() == 8, "The other eight still watch")
	check(cams.screen_text[4].text == "MẤT TÍN HIỆU" and cams.screen_text[0].text != "MẤT TÍN HIỆU", "Its screen alone has no picture")
	player.global_position = cam5.global_position + Vector3(-6, -2.7, 0)
	check(not cam5.sees(player.sight_point(), skip), "Nobody is seen in front of it")
	player.global_position = AWAY
	# An empty chair notices nothing.
	night.guard.start(night.minute(), Vector3(8.0, 0.05, -40.5))
	cams.watcher_state = CameraSystem.Watcher.AWAY
	await frames(60 * 10)
	check(cables.errand() == "", "Nobody at the screens: nobody is sent")
	cams.watcher_state = CameraSystem.Watcher.SEATED
	var sent := await until(func() -> bool: return cables.errand() == label, 20.0)
	check(sent >= Cables.NOTICE_SECONDS - 0.5 and sent < Cables.NOTICE_SECONDS + 3.0, "Back in it, he notices and calls it in after %.1f s" % sent)
	check(cams.status_text().contains("CAM 05") and cams.status_text().contains("cắm lại"), "HUD: " + cams.status_text())
	# A noise calls him off; he comes back to it.
	await frames(30)
	patrol.investigate(patrol.global_position + Vector3(3, 0, 0))
	await frames(2)
	check(cables.errand() == "", "A noise on the way calls him off")
	sent = await until(func() -> bool: return cables.errand() == label, 40.0)
	check(sent > Cables.RETRY_SECONDS - 1.0, "...and he is sent again after %.0f s" % sent)
	var at_box := await until(func() -> bool: return patrol.task.get("anim", "") == "documents", 60.0)
	check(at_box >= 0.0 and patrol.global_position.distance_to(cables.stand(label)) < 0.3, "He stands at the box, mending it")
	var mended := await until(func() -> bool: return not cables.is_out(label), 20.0)
	check(absf(mended - Cables.MEND_SECONDS) < 1.0 and cam5.live and cams.screen_text[4].text == "CAM 05", "Plugged in after %.0f s: the camera watches again" % mended)
	var resumed := await until(func() -> bool: return cables.errand() == "" and patrol.task.get("do", "") == "walk", 20.0)
	check(resumed >= 0.0, "Then back to his patrol")
	# The second time he locks the box; two at once are mended one after the other, a shut room too.
	night._save("one pulled")
	cables.unplug(label)
	cables.unplug("CAM 06")
	var office: Node3D = school.get_node("Architecture/ClassroomDoor1104")
	office.set_open(false, true)
	var both := await until(func() -> bool: return night.state.cables_out.is_empty(), 150.0)
	check(both > 0.0, "Two at once: both mended in %.0f s" % both)
	check(office.is_open, "He opened the office door on his way in")
	cables._start_pull(label)
	check(cables.boxes[label].item.prompt.contains("khóa") and cables.pulling == "", "Pulled twice: the box is locked")
	check(night.fail_clock < 0.0, "Nobody was caught")
	# Caught: as the save had it.
	night._fail("test")
	await frames(roundi(night.FAIL_SECONDS * 60) + 10)
	check(night.state.cable_cuts == {"CAM 05": 1} and cables.boxes[label].item.prompt.begins_with("Giữ E"), "Restored: the count is the save's")
	cables.unplug(label)
	night._save("pulled")
	cables.plug_in(label)
	night._fail("test")
	await frames(roundi(night.FAIL_SECONDS * 60) + 10)
	check(cables.is_out(label) and not cam5.live and cables.boxes[label].loose.visible, "Saved with the cable out: out again after a restore")
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else:
		FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
