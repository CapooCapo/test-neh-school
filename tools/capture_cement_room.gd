extends SceneTree
# The cement-room side quest's places: the principal's office, the sealed doorway off the west
# link, the room behind it and the garden shed.
# godot --resolution 1280x720 --path . --script tools/capture_cement_room.gd
func _initialize() -> void:
	call_deferred("run")

func shot(path: String) -> void:
	for i in range(6): await process_frame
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
	for i in range(30): await physics_frame
	var player: CharacterBody3D = school.player
	var night: Node = school.cement_night
	var guard: Node3D = night.guard.guard
	guard.sensing = false
	for i in range(150): await physics_frame
	await shot("docs/cement-start.png")
	# Guidance in play: the marker over the photo from the principal's doorway, the save room's
	# door, and the guard coming down the annex hall with his torch.
	player.set_physics_process(false)
	night.hud.show_tip("C: ngồi xuống để đi êm · Chạy (Shift) gây tiếng động", 5.0)
	look(player, Vector3(-21, 0.05, -38.0), Vector3(-29, 1.4, -30))
	await shot("docs/cement-guide.png")
	look(player, Vector3(-26.0, 0.05, 7.6), Vector3(-29.5, 2.0, 6.0))
	await shot("docs/cement-saveroom.png")
	guard.stop()
	guard.place(Vector3(-8, 0.05, -40.5), Vector3(-21, 0.05, -40.5))
	guard.model.animation.play("walk")
	look(player, Vector3(-24, 0.05, -40.2), Vector3(-8, 1.2, -40.5))
	player.flashlight.hide()
	await shot("docs/cement-guard.png")
	player.flashlight.show()
	guard.stop()
	player.set_physics_process(false)
	player.flashlight.show()
	player.flashlight.light_energy = 2.4
	player.flashlight.spot_angle = 60
	var shots := [
		["docs/cement-principal.png", Vector3(-21, 0.05, -37.5), Vector3(-21, 1.0, -24)],
		["docs/cement-doorway.png", Vector3(-26, 0.05, -40.5), Vector3(-36, 1.2, -42)],
		["docs/cement-cabinet.png", Vector3(-32.6, 0.05, -39.4), Vector3(-34, 1.2, -42)],
		["docs/cement-room.png", Vector3(-34, 0.05, -42.6), Vector3(-34, 0.8, -50)],
		["docs/cement-shed-out.png", Vector3(-12, 0.05, -64), Vector3(-18, 1.2, -70.5)],
		["docs/cement-shed-in.png", Vector3(-18, 0.05, -68.9), Vector3(-18, 0.9, -72.5)],
		["docs/cement-passage.png", Vector3(-40.5, 0.05, -43.5), Vector3(-37.5, 1.2, -62)],
	]
	for entry in shots:
		look(player, entry[1], entry[2])
		await shot(entry[0])
	quit()
