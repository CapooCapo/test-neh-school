extends SceneTree
# Night 2's cameras, photographed: a hall camera's red cone, the camera room with its guard at the
# screens, his snack table, the server rack, the main switch, the alarm clock, the principal's office
# camera, and the HUD once the first camera has been seen.
# godot --path . --fixed-fps 60 --resolution 1280x720 --script tools/capture_cameras.gd
const CameraSystem := preload("res://scripts/cement/camera_system.gd")

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func shot(path: String) -> void:
	await create_timer(0.4).timeout
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func look(player: CharacterBody3D, from: Vector3, at: Vector3, eye := 1.62) -> void:
	player.global_position = from
	var flat := at - from
	player.rotation.y = atan2(-flat.x, -flat.z)
	player.camera.rotation = Vector3(atan2(at.y - from.y - eye, Vector2(flat.x, flat.z).length()), 0, 0)

func run() -> void:
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	for i in range(60): await physics_frame
	var player: CharacterBody3D = school.player
	player.set_physics_process(false)
	player.set_process_input(false)
	player.set_process_unhandled_input(false)
	var night: Node = school.cement_night
	night.guard.stop()
	night.tip_index = 99
	var cams: Node = night.cameras
	# Photos from a step behind him: he must not catch the camera.
	cams.watcher.sensing = false
	# The old photo is rendered first with the cameras hidden (cement_night._print_photo).
	for i in range(600):
		if night.then_image != null: break
		await process_frame
	for i in range(10): await process_frame
	var only := OS.get_cmdline_user_args()
	var all := only.is_empty()
	if all or only.has("hall"):
		look(player, Vector3(1.0, 0.05, 7.6), Vector3(-14.0, 0.6, 7.5))
		await shot("docs/cement-cam-hall.png")
	if all or only.has("room"):
		look(player, Vector3(-26.6, 0.05, 54.9), Vector3(-31.5, 1.0, 47.6))
		await shot("docs/cement-cam-room.png")
	if all or only.has("door"):
		look(player, Vector3(-23.9, 0.05, 49.0), Vector3(-31.0, 1.0, 50.6))
		await shot("docs/cement-cam-door.png")
	if all or only.has("corner"):
		look(player, Vector3(-28.2, 0.05, 52.8), Vector3(-33.3, 0.8, 50.3))
		await shot("docs/cement-cam-corner.png")
	if all or only.has("kitchen"):
		look(player, Vector3(-31.4, 0.05, 50.2), Vector3(-26.3, 0.9, 54.6))
		await shot("docs/cement-cam-kitchen.png")
	if all or only.has("lockers"):
		look(player, Vector3(-27.6, 0.05, 51.6), Vector3(-27.6, 1.0, 55.4))
		await shot("docs/cement-cam-lockers.png")
	if all or only.has("rack"):
		look(player, Vector3(-30.9, 0.05, 50.3), CameraSystem.RACK + Vector3(0.2, 1.0, 0))
		await shot("docs/cement-cam-rack.png")
	if all or only.has("guard"):
		look(player, Vector3(-28.3, 0.05, 50.7), CameraSystem.SEAT + Vector3(-0.3, 1.0, -0.6))
		await shot("docs/cement-cam-guard.png")
	if all or only.has("snacks"):
		look(player, Vector3(-31.3, 0.05, 50.3), CameraSystem.TEA_TABLE + Vector3(0, 0.3, 0.6))
		await shot("docs/cement-cam-snacks.png")
	if all or only.has("new"):
		for spec in [["a103", Vector3(14.0, 0.05, -6.0), Vector3(7.85, 2.6, 5.55)], ["east", Vector3(23.5, 0.05, 22.0), Vector3(23.5, 2.6, 10.5)], ["bwest", Vector3(-22.0, 0.05, -40.5), Vector3(-30.5, 2.6, -40.5)]]:
			look(player, spec[1], spec[2])
			await shot("docs/cement-cam-%s.png" % spec[0])
	if all or only.has("radio"):
		night.state.cams_seen = true
		night.guard.start(night.minute(), Vector3(14.0, 0.05, -20.0))
		cams.watcher.sensing = true
		cams.alert_clock = 0.0
		look(player, Vector3(-20.0, 0.05, 7.5), Vector3(-9.0, 1.2, 7.5))
		school.emit_noise(Vector3(-12.0, 0.05, 7.5), 22.0, "can")
		await shot("docs/cement-cam-radio.png")
		cams.watcher.sensing = false
		night.guard.stop()
	if all or only.has("breaker"):
		look(player, Vector3(-42.6, 0.05, -56.4), CameraSystem.BREAKER)
		await shot("docs/cement-cam-breaker.png")
	if all or only.has("clock"):
		var clock: Node3D = cams.clock_item
		look(player, clock.global_position + Vector3(1.6, -0.8, 0.9), clock.global_position)
		await shot("docs/cement-cam-clock.png")
	if all or only.has("floor"):
		look(player, Vector3(-11.0, 0.05, 7.4), Vector3(-19.0, 0.0, 7.5))
		await shot("docs/cement-cam-floor.png")
	if all or only.has("office"):
		look(player, Vector3(-21.0, 0.05, -38.0), Vector3(-21.0, 0.6, -26.0))
		await shot("docs/cement-cam-office.png")
	if all or only.has("hud"):
		look(player, Vector3(-19.0, 0.05, 7.6), Vector3(-9.0, 2.6, 8.7))
		for i in range(30): await process_frame
		await shot("docs/cement-cam-hud.png")
	if all or only.has("dead"):
		night.state.server = true
		cams._apply_power()
		look(player, Vector3(-29.0, 0.05, 50.4), CameraSystem.SCREENS + Vector3(0.6, 0.2, 0))
		await shot("docs/cement-cam-dead.png")
	quit()
