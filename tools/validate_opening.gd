extends "res://tools/validate_progression.gd"
func validate() -> void:
	school = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(15)
	var director: Node3D = school.survival
	director.start_run()
	var opening: Node3D = director.opening
	opening.set_process(false)
	school.player.set_physics_process(false)
	director.set_physics_process(false)
	check(opening.playing and opening.DURATION == 28 and not school.player.enabled, "The dream opening locks player controls for a 28-second cinematic")
	check(director.clock_text() == "22:30", "Arrival begins at 22:30")
	check(opening.actors.size() == 2 and opening.camera.current, "Tuấn and Hồng are in the yard, seen through Peter's eyes")
	var moon: DirectionalLight3D = school.get_node("Atmosphere/Moonlight")
	var lure: OmniLight3D = school.progression.lure_light
	opening.sample(5.0)
	check(opening.is_day and moon.light_energy > 1 and not lure.visible, "Hide-and-seek begins in daylight with Phòng 103 dark")
	opening.sample(15.0)
	check(absf(opening.camera.rotation.y - PI) < 0.01 and opening.camera.global_position.distance_to(opening.WALL_EYE) < 0.01, "Peter counts facing the wall")
	opening.sample(20.0)
	check(not opening.is_day and not opening.cast.visible and moon.light_energy < 1, "Night falls while his eyes are shut and the friends are gone")
	opening.sample(25.0)
	check(not lure.visible and opening.camera.global_position.distance_to(opening.EYE) < 0.01 and is_equal_approx(fposmod(opening.camera.rotation.y, TAU), 0.0), "He turns back to the handover view into a dark, empty yard")
	opening.sample(27.0)
	check(lure.visible and school.progression.window_lure.visible and is_equal_approx(fposmod(opening.camera.rotation.y, TAU), 0.0), "Then Phòng 103 lights up, the view held on the yard")
	opening.sample(5.0)
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	opening._input(event)
	var before: float = opening.elapsed
	opening._process(2)
	check(opening.paused and opening.elapsed == before, "Escape pauses the cinematic")
	opening._input(event)
	event.keycode = KEY_ENTER
	opening._input(event)
	await frames(5)
	check(not opening.playing and school.player.enabled and school.player.camera.current and opening.actors.is_empty(), "Skip hands controls to the real player and leaves no double behind")
	check(not opening.is_day and moon.light_energy < 1 and lure.visible, "Skipping from daylight still leaves the night and the lit classroom")
	check(director.clock_text() == "22:30" and director.phase == director.Phase.PREPARATION and school.player.can_fit(school.player.position), "Gameplay handoff has a clear capsule and starts the new clock")
	var player: CharacterBody3D = school.player
	var escape: Node3D = school.progression.escape
	check(not player.inventory.has("torch") and player.selected_item() == "" and escape.desk_torch.visible, "Night 0 starts empty-handed, the torch waiting on the guard's desk")
	check(player.inventory == ["camera", "", "", "", "", ""] and player.camera_is_phone and player.item_name("camera") == "Điện thoại", "Only Peter's phone is in his pocket; everything else is looted")
	# Outside the duty window, looking in at the torch through its open half.
	var torch_at: Vector3 = escape.desk_torch.global_position
	player.global_position = torch_at + Vector3(-1.15, 0, 0) - Vector3(0, torch_at.y - 0.05, 0)
	player.rotation = Vector3.ZERO
	player.camera.look_at(torch_at)
	await frames(3)
	check(player.get_interaction_target() == escape.torch_prop and escape.torch_prop.interaction_text() == "E · Nhặt đèn pin", "Through the window the torch offers E to pick it up")
	check(escape.torch_prop.interact(player) and player.selected_item() == "torch" and not escape.desk_torch.visible, "E puts the torch in hand and takes it off the desk")
	await frames(2)
	check(player.get_interaction_target() != escape.torch_prop, "The empty desk offers nothing more")
	player.global_position = Vector3(12, 0.05, 75.2)
	director.advance_clock(240)
	check(director.clock_text() == "00:30", "Waiting past midnight does not replace environmental story triggers")
	print("RESULT / opening ", checks, " checks, ", failures, " failures")
	school.queue_free()
	await frames(5)
	# Allow the audio mixing thread to release playbacks before process exit.
	await create_timer(0.2).timeout
	quit(1 if failures else 0)
