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

# Chapters take seconds to build and more on a slow machine, so wait for the loading screen itself.
func loaded(shell: Node) -> bool:
	var give_up := Time.get_ticks_msec() + 60000
	while shell.loading != null and Time.get_ticks_msec() < give_up:
		await process_frame
	return shell.loading == null

func labels(menu: Control) -> Array:
	return buttons(menu).map(func(c): return c.text)

# Brush buttons sit in a row of their own, beside their ▶.
func buttons(menu: Control) -> Array:
	return menu.column.find_children("*", "Button", true, false)

func run() -> void:
	Progress.path = "user://test_progress.cfg"
	Progress.wipe()
	var old: float = Settings.read("brightness_value")
	check(load(ProjectSettings.get_setting("application/run/main_scene")).instantiate() is Control, "the game opens on the menu")
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	check(not labels(menu).any(func(t): return t.begins_with("TIẾP TỤC")), "a first launch offers no Continue")
	await create_timer(0.8).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/menu-main.png")
	menu.show_chapters()
	var open: Array = buttons(menu).filter(func(c): return not c.disabled)
	# Chapters marked "open" (in development) are always unlocked on top of the rest.
	var always: int = Progress.CHAPTERS.filter(func(c): return c.get("open", false)).size()
	check(open.size() == 3 + always, "only the first chapter, the always-open ones, the online lobby and Back are open: %d" % open.size())
	Progress.mark("corridor")
	Progress.mark("prologue")
	check(Progress.furthest() == 1 and Progress.latest() == 0, "going back keeps what was unlocked")
	var saved := ConfigFile.new()
	saved.set_value("progress", "furthest", 8)
	saved.set_value("progress", "latest", 8)
	saved.save(Progress.path)
	check(Progress.CHAPTERS.size() == 5 and Progress.CHAPTERS[Progress.latest()].id == "action" and not Progress.unlocked(4), "five chapters; an old save comes back to Hành động, Sự thật stays locked")
	Progress.mark("meadow")
	check(Progress.CHAPTERS[Progress.latest()].id == "action", "the meadow run on its own leaves the progress alone")
	Progress.wipe()
	Progress.mark("corridor")
	menu.show_main()
	await process_frame
	check(labels(menu)[0].contains("GIẤC MƠ"), "Continue names the chapter the player stopped in: " + labels(menu)[0])
	menu.show_chapters()
	open = buttons(menu).filter(func(c): return not c.disabled)
	check(open.size() == 4 + always, "reached chapters are open: %d" % open.size())
	menu.show_settings()
	await process_frame
	var environment := Environment.new()
	Settings.track(environment)
	var card: PanelContainer = menu.settings_card
	await process_frame
	var shown := card.get_global_rect()
	check(Rect2(Vector2.ZERO, menu.get_viewport_rect().size).encloses(shown), "the settings card fits on screen: %s" % shown)
	card.brightness.value = 2.0
	# At 2.0 a quarter-grey comes up to 0.4, and white stays white instead of clipping.
	var curve: Gradient = environment.adjustment_color_correction.gradient
	check(absf(curve.sample(0.25).r - 0.4) < 0.01 and is_equal_approx(curve.sample(1.0).r, 1.0) and is_equal_approx(Settings.read("brightness_value"), 2.0), "the slider changes the picture and is saved")
	card.brightness.value = old
	menu.queue_free()
	await process_frame
	Progress.recording = false
	var shell: Node = root.get_node("GameShell")
	Progress.enter_part(self, "corridor")
	check(shell.loading != null and shell.percent.text.ends_with("%"), "entering a chapter shows the loading screen")
	check(await loaded(shell), "and it goes away once the chapter is up")
	var school: Node = current_scene
	check(school.name != "MainMenu" and school.progression.runner.active, "the corridor chapter starts in the corridor")
	check(school.progression.stage == school.progression.Stage.CORRIDOR_RUN, "with the story in the right state")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	shell._unhandled_input(escape)
	check(paused and shell.opened() and shell.card.name == "PauseCard", "Escape opens the pause menu over any scene")
	var pause_labels: Array = shell.card.find_children("*", "Button", true, false).map(func(b): return b.text)
	check(pause_labels == ["TIẾP TỤC", "CÀI ĐẶT", "THOÁT GAME", "VỀ MÀN HÌNH CHÍNH"], "with resume, settings, quit and main menu: %s" % [pause_labels])
	await process_frame
	var resume: Button = shell.card.find_children("*", "Button", true, false)[0]
	check(resume.has_focus(), "resume is picked first, for the arrow keys")
	shell.show_settings()
	await process_frame
	var paused_card: Rect2 = shell.card.get_global_rect()
	check(Rect2(Vector2.ZERO, shell.card.get_viewport_rect().size).encloses(paused_card), "and over the game too: %s" % paused_card)
	shell._unhandled_input(escape)
	check(shell.card.name == "PauseCard", "Escape in settings goes back to the pause menu")
	shell._unhandled_input(escape)
	check(not paused and not shell.opened(), "Escape on the pause menu resumes")
	shell.change_scene("res://scenes/dream_meadow.tscn")
	var meadow_loaded: bool = await loaded(shell)
	check(meadow_loaded and current_scene.player != null and not current_scene.building and not paused, "the meadow builds in steps behind the loading screen")
	Progress.enter_part(self, "town")
	await loaded(shell)
	check(current_scene.has_method("spend"), "the day chapter opens the town")
	shell.open()
	shell._leave()
	await create_timer(1.0).timeout
	check(current_scene.scene_file_path == shell.MENU and not paused, "the pause menu goes back to the main menu")
	Progress.wipe()
	print("failures ", failures)
	quit(failures)
