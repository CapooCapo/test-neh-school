extends SceneTree
# The garden shed and the guard's visit, played for real and photographed: outside, inside with
# the axe on the bench, the torch through the door's pane seen from under the bench, and him
# standing inside while the breath is held.
# godot --path . --fixed-fps 60 --resolution 1280x720 --script tools/capture_garden_shed.gd
func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func shot(path: String) -> void:
	for i in range(3): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func look(player: CharacterBody3D, from: Vector3, at: Vector3) -> void:
	player.global_position = from
	var flat := at - from
	player.rotation.y = atan2(-flat.x, -flat.z)
	player.camera.rotation = Vector3(atan2(at.y - from.y - 1.6, Vector2(flat.x, flat.z).length()), 0, 0)

func run() -> void:
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	for i in range(40): await physics_frame
	var player: CharacterBody3D = school.player
	var night: Node = school.cement_night
	var shed: Node = night.shed
	night.guard.stop()
	# Straight to the shed step: photo found, compared and the four places seen.
	night.state.photo = true
	night.state.retaken = true
	night.state.found = ["door", "clock", "board", "plant"]
	night.state.visited = ["door", "clock", "board", "plant"]
	night._apply_state()
	night.tip_index = 99
	player.set_physics_process(false)
	look(player, Vector3(-13.5, 0.05, -63.5), Vector3(-18, 1.2, -70))
	for i in range(30): await process_frame
	await shot("docs/cement-shed-out.png")
	shed.toggle_door()
	for i in range(80): await process_frame
	player.flashlight.show()
	look(player, Vector3(-17.7, 0.05, -69.4), Vector3(-17.0, 1.15, -71.6))
	await shot("docs/cement-shed-in.png")
	shed.set_door(false)
	for i in range(80): await process_frame
	shed.take_axe()
	player.flashlight.hide()
	var guard: Node3D = night.guard.guard
	guard.sensing = false
	player.set_physics_process(true)
	player.begin_hide(shed.bench)
	shed.bench.occupant = player
	shed.test_hold = true
	var shine := false
	var inside := false
	for i in range(60 * 30):
		await process_frame
		if not shine and guard.busy_with("wait") and shed.phase == "coming":
			shine = true
			for j in range(50): await process_frame
			await shot("docs/cement-shed-shine.png")
		if not inside and guard.busy_with("wait") and shed.phase == "inside":
			inside = true
			for j in range(40): await process_frame
			await shot("docs/cement-shed-hide.png")
		if not shed.busy():
			break
	for i in range(10): await process_frame
	await shot("docs/cement-shed-after.png")
	quit()
