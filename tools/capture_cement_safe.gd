extends SceneTree
# The safe and the photo, photographed: the scrap of paper in the drawer, the safe seen from the hole, the keypad, the safe open with the photo in it, the photo and its back.
# godot --path . --fixed-fps 60 --resolution 1280x720 --script tools/capture_cement_safe.gd
const OldPhoto := preload("res://scripts/cement/old_photo.gd")
const CementSafe := preload("res://scripts/cement/cement_safe.gd")

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func shot(path: String) -> void:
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
	# The last screen pays into the save: the real one is put back after.
	var gear_path: String = preload("res://scripts/night_gear.gd").PATH
	var backup := FileAccess.get_file_as_bytes(gear_path)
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
	var safe: Node = night.safe_part
	night.guard.stop()
	night.tip_index = 99
	night.state.photo = true
	night.state.retaken = true
	night.state.found = ["door", "clock", "board", "plant"]
	night.state.visited = ["door", "clock", "board", "plant"]
	night.state.axe = true
	night._apply_state()
	player.flashlight.show()
	# The drawer as it is first opened: the old photo and the scrap of paper side by side.
	night.state.photo = false
	night._toggle_drawer()
	look(player, Vector3(-21.6, 0.05, -24.6), night.drawer.global_position + Vector3(0.05, -0.3, 0))
	player.camera.fov = 50
	for i in range(60): await process_frame
	await shot("docs/cement-note.png")
	player.camera.fov = 73
	night.state.photo = true
	night._apply_state()
	night.state.wall = true
	night._apply_state()
	look(player, Vector3(-33.8, 0.05, -43.2), CementSafe.SAFE_AT + Vector3(0, 0.4, 0))
	for i in range(20): await process_frame
	await shot("docs/cement-safe.png")
	safe._use()
	for key in night.state.code.left(2).split(""): safe.keypad.press(key)
	await shot("docs/cement-safe-keypad.png")
	safe.keypad.close()
	safe.open_door()
	for i in range(120): await process_frame
	look(player, Vector3(-34.6, 0.05, -45.6), CementSafe.SAFE_AT + Vector3(0, 0.1, 0))
	await shot("docs/cement-safe-open.png")
	safe.take_photo()
	for i in range(10): await process_frame
	await shot("docs/cement-deal-front.png")
	safe.card.turn_over()
	for i in range(30): await process_frame
	await shot("docs/cement-deal-back.png")
	safe.card.close()
	await create_timer(5.0).timeout
	await shot("docs/cement-end.png")
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gear_path))
	else:
		FileAccess.open(gear_path, FileAccess.WRITE).store_buffer(backup)
	quit()
