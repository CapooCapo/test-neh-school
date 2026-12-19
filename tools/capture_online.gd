extends SceneTree
# Look check for the online panels (needs a display):
#   godot --path . --script tools/capture_online.gd --resolution 1600x900
# Saves docs/online-shop.png, docs/online-shop-skins.png, docs/online-lobby.png and docs/online-room.png.
# The lobby shots use the real game server (it is woken through GET/POST /api/server if needed).
const Progress := preload("res://scripts/game_progress.gd")
var menu: Control

func _initialize() -> void:
	Progress.recording = false
	call_deferred("run")

func wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func wait_until(test: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if test.call():
			return true
		await process_frame
	return false

func shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/online-%s.png" % title)
	print("saved docs/online-", title, ".png")

func find_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node
	for child in node.get_children():
		var found := find_scroll(child)
		if found != null:
			return found
	return null

func run() -> void:
	menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await wait(1.5)

	menu.show_shop()
	await wait_until(func() -> bool: return menu.online_panel != null and menu.online_panel.cloud.is_signed_in() and menu.online_panel.shop_items.size() > 0, 40.0)
	await wait(1.0)
	await shot("shop")
	var scroll := find_scroll(menu.online_panel)
	if scroll != null:
		scroll.scroll_vertical = 100000
		await wait(0.6)
		await shot("shop-skins")

	menu.show_multiplayer()
	await wait_until(func() -> bool: return menu.online_panel != null and not menu.online_panel.hello.is_empty(), 150.0)
	await wait(1.0)
	await shot("lobby")
	if menu.online_panel != null and not menu.online_panel.hello.is_empty():
		menu.online_panel._on_create_room()
		await wait_until(func() -> bool: return not menu.online_panel.room.is_empty(), 12.0)
		await wait(0.8)
		await shot("room")
		if menu.online_panel.net_rpc != null:
			menu.online_panel.net_rpc.request_leave()
		await wait(0.5)
	quit(0)
