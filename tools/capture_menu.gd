extends SceneTree
# Look check: godot --path . --script tools/capture_menu.gd --resolution 1600x900
# The Dream School menu, saved as docs/menu-<view>.png: the opening, the main page under each
# sky, every postcard, the chapter list, settings, and a bubble popping.
# MENU_VIEW=<name>[,<name>…] saves only those views.
const Progress := preload("res://scripts/game_progress.gd")
var menu: Control
var only: PackedStringArray = []

func _initialize() -> void:
	Progress.recording = false
	call_deferred("run")

func wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func shot(title: String) -> void:
	if not only.is_empty() and not only.has(title):
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/menu-%s.png" % title)
	print("saved menu-", title)

func run() -> void:
	if OS.get_environment("MENU_VIEW") != "":
		only = OS.get_environment("MENU_VIEW").split(",")
	menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	var backdrop: Node3D = menu.backdrop
	backdrop.set_sky("day")
	await wait(1.0)
	await shot("opening")
	await wait(9.0)
	await shot("main")
	for i in range(1, backdrop.SHOTS.size()):
		backdrop.set_shot(i)
		await wait(5.0)
		await shot("view-%d" % i)
	backdrop.set_shot(0)
	await wait(4.5)
	for sky in ["glow", "dusk", "stars"]:
		menu._pick_sky(sky)
		await wait(6.5)
		await shot("sky-" + sky)
	menu._pick_sky("day")
	await wait(6.5)
	# Pop the nearest bubble and catch the sparks.
	var bubble: Dictionary = {}
	for b: Dictionary in backdrop.bubbles:
		if b.popping < 0.0 and b.leaving < 0.0:
			bubble = b
			break
	if not bubble.is_empty():
		var at: Vector2 = backdrop.camera.unproject_position((bubble.node as Node3D).global_position)
		print("pop ok: ", backdrop.poke(at))
		await wait(0.15)
		await shot("pop")
	menu.show_chapters()
	await wait(0.8)
	await shot("chapters")
	menu.show_settings()
	await wait(0.8)
	await shot("settings")
	menu.show_main()
	menu.open_shop()
	await wait(0.6)
	await shot("shop")
	quit()
