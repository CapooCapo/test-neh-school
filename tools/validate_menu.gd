extends SceneTree
# Main menu, chapters, progress and settings on the real scenes.
const Progress := preload("res://scripts/game_progress.gd")
const Settings := preload("res://scripts/game_settings.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func labels(menu: Control) -> Array:
	return menu.column.get_children().filter(func(c): return c is Button).map(func(c): return c.text)

func run() -> void:
	Progress.path = "user://test_progress.cfg"
	Progress.wipe()
	var old: float = Settings.read("brightness_value")
	check(load(ProjectSettings.get_setting("application/run/main_scene")).instantiate() is Control, "the game opens on the menu")
	var Menu: GDScript = load("res://scripts/main_menu.gd")
	Menu.save_path = "user://test_menu.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Menu.save_path))
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	check(not labels(menu).any(func(t): return t.begins_with("Tiếp tục")), "a first launch offers no Continue")
	check(labels(menu) == ["Chơi mới", "Chọn chương", "Cửa hàng", "Cài đặt", "Thoát"], "Dream School's buttons: " + str(labels(menu)))
	check(menu.title.view.get_child(0).text == "DREAM SCHOOL", "the title reads DREAM SCHOOL")
	var backdrop: Node3D = menu.backdrop
	check(backdrop.meadow.preview and backdrop.camera.current, "the dream meadow is behind the menu, seen from the menu's own camera")
	menu.open_shop()
	check(menu.toast.text.contains("Cửa hàng") and menu.column.get_child_count() == 5, "the shop button only says it opens later")
	# Sky: the choice fades the mood towards it and is remembered.
	menu._pick_sky("stars")
	backdrop.intro_left = 0.0
	backdrop._aim_mood()
	check(backdrop.target.night == 1.0 and backdrop.target.fireflies == 1.0, "the starry sky turns night on, with fireflies")
	await create_timer(0.3).timeout
	check(backdrop.mood.night > 0.0, "and the night comes in gradually")
	check(menu._saved_sky() == "stars", "the sky picked is saved")
	menu._pick_sky("day")
	# Postcards: the arrows move the camera to the next view.
	var before: Vector3 = backdrop.camera.global_position
	backdrop.next_shot(1)
	await create_timer(1.5).timeout
	check(backdrop.shot == 1 and menu.shot_label.text.begins_with(backdrop.SHOTS[1].name), "the arrows change the view: " + menu.shot_label.text)
	check(backdrop.camera.global_position.distance_to(before) > 1.0, "and the camera glides there")
	# Bubbles: one clicked pops; a click on empty sky does nothing.
	backdrop._spawn_bubble()
	var bubble: Dictionary = backdrop.bubbles.back()
	var popped := []
	backdrop.popped.connect(func(kind, _at): popped.append(kind))
	var at: Vector2 = backdrop.camera.unproject_position((bubble.node as Node3D).global_position)
	check(backdrop.poke(at) and popped.size() == 1 and bubble.popping >= 0.0, "clicking a bubble pops it")
	check(not backdrop.poke(Vector2(-500, -500)), "clicking nothing pops nothing")
	await create_timer(0.5).timeout
	check(not backdrop.bubbles.has(bubble), "the popped bubble is gone")
	backdrop.next_shot(-1)
	await create_timer(0.8).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/menu-main.png")
	menu.show_chapters()
	var open: Array = menu.column.get_children().filter(func(c): return c is Button and not c.disabled)
	# Chapters marked "open" (in development) are always unlocked on top of the rest.
	var always: int = Progress.CHAPTERS.filter(func(c): return c.get("open", false)).size()
	check(open.size() == 2 + always, "only the first chapter, the always-open ones and Back are open")
	Progress.mark("corridor")
	Progress.mark("prologue")
	check(Progress.furthest() == 2 and Progress.latest() == 0, "going back keeps what was unlocked")
	Progress.mark("corridor")
	menu.show_main()
	await process_frame
	check(labels(menu)[0].contains("Hành lang đỏ"), "Continue names where the player stopped: " + labels(menu)[0])
	menu.show_chapters()
	open = menu.column.get_children().filter(func(c): return c is Button and not c.disabled)
	check(open.size() == 4 + always, "reached chapters are open")
	menu.show_settings()
	await process_frame
	var environment := Environment.new()
	Settings.track(environment)
	var card: PanelContainer = menu.column.get_child(0)
	card.brightness.value = 2.0
	check(is_equal_approx(environment.adjustment_brightness, 2.0) and is_equal_approx(Settings.read("brightness_value"), 2.0), "the slider changes the picture and is saved")
	card.brightness.value = old
	menu.queue_free()
	await process_frame
	Progress.recording = false
	Progress.enter(self, 2)
	await create_timer(4.0).timeout
	var school: Node = current_scene
	check(school.name != "MainMenu" and school.progression.runner.active, "the corridor chapter starts in the corridor")
	check(school.progression.stage == school.progression.Stage.CORRIDOR_RUN, "with the story in the right state")
	var shell: Node = root.get_node("GameShell")
	shell.open()
	check(paused and shell.opened(), "the settings overlay pauses any scene")
	shell.close()
	check(not paused, "and closing resumes")
	Progress.enter(self, Progress.index_of("town"))
	await create_timer(1.0).timeout
	check(current_scene.has_method("spend"), "the day chapter opens the town")
	Progress.wipe()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Menu.save_path))
	print("failures ", failures)
	quit(failures)
