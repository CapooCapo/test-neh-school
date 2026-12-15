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
		look(player, Vector3(-26.2, 0.05, 51.0), Vector3(-31.5, 1.0, 34.0))
		await shot("docs/cement-cam-room.png")
	if all or only.has("guard"):
		look(player, Vector3(-28.6, 0.05, 36.3), CameraSystem.SEAT + Vector3(-0.3, 1.0, -0.6))
		await shot("docs/cement-cam-guard.png")
	if all or only.has("snacks"):
		look(player, Vector3(-30.6, 0.05, 41.6), CameraSystem.SNACK_TABLE + Vector3(0, 1.1, 0))
		await shot("docs/cement-cam-snacks.png")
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
		look(player, Vector3(-29.4, 0.05, 36.0), CameraSystem.SCREENS + Vector3(0.6, 0.2, 0))
		await shot("docs/cement-cam-dead.png")
	quit()
