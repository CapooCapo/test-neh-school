extends SceneTree
# The principal's computer, photographed: the desk from the chair and from the door (one image,
# side by side), the desktop, the browser on its page, the recycle bin and one photo open.
# godot --path . --fixed-fps 60 --resolution 1600x900 --script tools/capture_principal_pc.gd
const PrincipalComputer := preload("res://scripts/cement/principal_computer.gd")
const Photos := preload("res://scripts/cement/victim_photos.gd")

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func grab() -> Image:
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func shot(path: String) -> void:
	var image: Image = await grab()
	image.save_png(path)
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
	var computer: Node = night.get_node_or_null("PrincipalComputer")
	if computer == null:
		computer = PrincipalComputer.new()
		night.add_child(computer)
		computer.setup(night, school)
	var pc: Control = computer.pc_ui
	# The room dark, the torch off: the screen is what shows.
	player.flashlight.hide()
	var monitor_at: Vector3 = PrincipalComputer.MONITOR_AT + Vector3(0, 0.2, 0)
	look(player, Vector3(-20.9, 0.05, -24.55), monitor_at + Vector3(0, -0.12, 0))
	player.camera.fov = 60
	await create_timer(1.5).timeout
	var chair: Image = await grab()
	look(player, Vector3(-19.6, 0.05, -28.6), monitor_at + Vector3(-0.3, -0.1, 0))
	await create_timer(1.0).timeout
	var door: Image = await grab()
	player.camera.fov = 73
	var half := Vector2i(chair.get_width() / 2, chair.get_height() / 2)
	var both := Image.create(half.x * 2, half.y, false, chair.get_format())
	chair.resize(half.x, half.y, Image.INTERPOLATE_BILINEAR)
	door.resize(half.x, half.y, Image.INTERPOLATE_BILINEAR)
	both.blit_rect(chair, Rect2i(Vector2i.ZERO, half), Vector2i.ZERO)
	both.blit_rect(door, Rect2i(Vector2i.ZERO, half), Vector2i(half.x, 0))
	both.save_png("docs/cement-pc-desk.png")
	print("saved docs/cement-pc-desk.png")
	# Wait for the photos in the bin to be rendered.
	var waited := 0.0
	while not pc.photos_ready and waited < 30.0:
		await create_timer(0.25).timeout
		waited += 0.25
	print("photos ready: ", pc.photos_ready, " after ", waited, " s")
	computer.open_ui()
	await create_timer(0.5).timeout
	await shot("docs/cement-pc-browser.png")
	pc.minimise_window("browser")
	pc.select_icon("trash")
	await create_timer(0.3).timeout
	await shot("docs/cement-pc-desktop.png")
	pc.open_app("trash")
	await create_timer(0.3).timeout
	await shot("docs/cement-pc-trash.png")
	pc.activate("trash", String(pc.data.photos[0].name))
	await create_timer(0.3).timeout
	await shot("docs/cement-pc-photo.png")
	pc.close()
	quit()
