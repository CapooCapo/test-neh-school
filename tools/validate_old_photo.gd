extends SceneTree
# The old photo, rendered for real: the comparison must find exactly the four designed changes,
# each where its anchor is. With "-- --shots" the screens are saved to docs/ for a look.
# godot --path . --script tools/validate_old_photo.gd --resolution 1280x720 [-- --shots]
const OldPhoto := preload("res://scripts/cement/old_photo.gd")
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

var shots := OS.get_cmdline_user_args().has("--shots")

func shot(path: String) -> void:
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	if shots:
		root.get_texture().get_image().save_png(path)
		print("saved ", path)

func run() -> void:
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	for i in range(40): await physics_frame
	var night: Node = school.cement_night
	night.guard.guard.sensing = false
	night.guard.stop()
	check(night.then_texture != null, "The framed print was rendered at the start")
	var photo: Node3D = night.old_photo
	var then_image: Image = await photo.render(true)
	var now_image: Image = await photo.render(false)
	if shots:
		then_image.save_png("res://docs/cement-photo-then.png")
		now_image.save_png("res://docs/cement-photo-now.png")
	check(OldPhoto.analyse(night.then_image, then_image).regions.is_empty(), "The print made at the start shows the corridor, as a later shot does")
	var again: Image = await photo.render(false)
	var same := OldPhoto.analyse(now_image, again)
	check(same.regions.is_empty(), "Two shots of the same scene differ nowhere (%d marked)" % same.marked)
	var result := OldPhoto.analyse(then_image, now_image)
	var sizes := []
	for region in result.regions: sizes.append(region.count)
	check(result.regions.size() == OldPhoto.DIFFS.size(), "Exactly %d regions found %s" % [OldPhoto.DIFFS.size(), sizes])
	var matched := OldPhoto.match_regions(result.regions)
	check(matched.size() == OldPhoto.DIFFS.size(), "Every change has its own region %s" % [matched.keys()])
	for diff in OldPhoto.DIFFS:
		var a: Vector2 = photo.project(diff.anchor)
		var b := OldPhoto.project_from_view(diff.anchor)
		check(a.distance_to(b) < 1.5, "Headless projection agrees for %s (%s vs %s)" % [diff.id, a, b])
	# The screens: the old photo alone, the comparison, the machine's view.
	var player: CharacterBody3D = school.player
	player.global_position = Vector3(-21.6, 0.05, -24.3)
	player.rotation.y = 0.0
	player.camera.rotation = Vector3(-0.75, 0, 0)
	night._toggle_drawer()
	for i in range(40): await process_frame
	await shot("docs/cement-photo-drawer.png")
	night._view_photo()
	await shot("docs/cement-photo-view.png")
	night.compare.close()
	night.state.retaken = false
	night._retake()
	for i in range(10): await process_frame
	check(night.compare.is_open() and night.compare.mode == "compare", "E at the cross opens the comparison")
	check(school.progression.narrative_paused(), "The game is paused while comparing")
	var first: String = night.regions.keys()[0]
	night.compare.click(night.regions[first].center)
	night.compare.click(Vector2(5, 5))
	check(night.compare.marks.get_index() > night.compare.right.get_index(), "The circles and crosses are drawn over the pictures")
	await shot("docs/cement-photo-compare.png")
	night.compare.analysing = true
	night.compare._layout()
	await shot("docs/cement-photo-analysis.png")
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)
		await process_frame
	check(not night.compare.is_open() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "A real Esc closes the comparison, back to play")
	for id in night.regions:
		night.compare.click(night.regions[id].center)
	check(night.state.found.size() == 4 and night.checkpoint.state.found.size() == 4, "All four found: saved")
	night.compare.close()
	for i in range(3): await process_frame
	check(night.step() == 3 and night.spots.door.visible, "Next: go and look at the changes")
	player.global_position = Vector3(-33.6, 0.05, -39.4)
	player.rotation.y = 0.25
	player.camera.rotation = Vector3(-0.05, 0, 0)
	night._look_at_spot(OldPhoto.DIFFS[0])
	for i in range(30): await process_frame
	await shot("docs/cement-door-found.png")
	var cabinet: Node3D = school.get_node("SealedDoor/Cabinet")
	check(cabinet.position.distance_to(night.CABINET_ASIDE) < 0.01, "The cabinet is pushed aside")
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
