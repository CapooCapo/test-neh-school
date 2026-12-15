extends SceneTree
# Breaking the cement, photographed: the wall at step 5 with the axe in hand, cracks after a few
# blows, the hole half made, broken through, and looking into the sealed room.
# godot --path . --fixed-fps 60 --resolution 1280x720 --script tools/capture_cement_wall.gd
const CementWall := preload("res://scripts/cement/cement_wall.gd")
const CementGuard := preload("res://scripts/cement/cement_guard.gd")

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func shot(path: String) -> void:
	for i in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func run() -> void:
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	for i in range(40): await physics_frame
	var player: CharacterBody3D = school.player
	var night: Node = school.cement_night
	var wall: Node = night.wall
	night.state.photo = true
	night.state.retaken = true
	night.state.found = ["door", "clock", "board", "plant"]
	night.state.visited = ["door", "clock", "board", "plant"]
	night.state.axe = true
	night._apply_state()
	night.tip_index = 99
	# Him out on his round, far away.
	var patrol: Node = night.guard
	patrol.start(night.minute(), CementGuard.OUTSIDE[7].at)
	patrol.out_round = true
	patrol.guard.patrol = CementGuard.OUTSIDE.duplicate()
	patrol.guard.patrol_index = 8
	patrol.guard.sensing = false
	player.set_physics_process(false)
	player.set_process_input(false)
	player.set_process_unhandled_input(false)
	player.global_position = Vector3(-34.0, 0.05, -40.3)
	player.rotation.y = 0.0
	player.camera.rotation = Vector3(-0.5, 0, 0)
	player.flashlight.show()
	for i in range(3): await process_frame
	# Key 2: the axe from its slot; the lit torch goes down on the floor by the wall.
	player.press_slot(night.AXE_SLOT)
	for i in range(30): await process_frame
	await shot("docs/cement-wall-start.png")
	var aims := [[2, 1], [5, 2], [4, 0], [3, 3], [6, 1]]
	for a in aims:
		wall.strike(CementWall.index(a[0], a[1]))
	night.hud.show_tip("Bác bảo vệ ra sân rồi · phá tường ngay!", 5.0)
	for i in range(10): await process_frame
	await shot("docs/cement-wall-cracks.png")
	wall.swing_clock = CementWall.SWING_SECONDS * 0.75
	wall.set_process(false)
	wall._process(0.0)
	await shot("docs/cement-wall-swing.png")
	wall.set_process(true)
	var n := 0
	while wall.hole_rows() < 5 and n < 100:
		var best := -1
		for row in range(CementWall.ROWS):
			for col in range(2, 8):
				var i := CementWall.index(col, row)
				if not wall.broken(i) and (best < 0 or wall.hp[i] < wall.hp[best]): best = i
			if best >= 0: break
		wall.strike(best)
		n += 1
	for i in range(10): await process_frame
	await shot("docs/cement-wall-half.png")
	while not wall.is_open() and n < 200:
		var best := -1
		for row in range(CementWall.ROWS):
			for col in range(2, 8):
				var i := CementWall.index(col, row)
				if not wall.broken(i) and (best < 0 or wall.hp[i] < wall.hp[best]): best = i
			if best >= 0: break
		wall.strike(best)
		n += 1
	wall.opened.emit()
	for i in range(10): await process_frame
	await shot("docs/cement-wall-open.png")
	player.set_crouching(true, true)
	player.global_position = Vector3(-34.0, 0.05, -41.2)
	player.camera.position.y = 1.0
	player.camera.rotation = Vector3(-0.1, 0, 0)
	for i in range(10): await process_frame
	await shot("docs/cement-wall-through.png")
	quit()
