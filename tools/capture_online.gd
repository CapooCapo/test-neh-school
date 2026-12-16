extends SceneTree
# Look check for the online panels (needs a display):
#   godot --path . --script tools/capture_online.gd --resolution 1600x900
# Saves docs/online-shop.png, docs/online-lobby.png and docs/online-room.png against the live cloud.
const Progress := preload("res://scripts/game_progress.gd")
var menu: Control

func _initialize() -> void:
	Progress.recording = false
	call_deferred("run")

func wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/online-%s.png" % title)
	print("saved docs/online-", title, ".png")

func run() -> void:
	menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await wait(1.5)

	menu.show_shop()
	await wait(8.0)
	await shot("shop")

	menu.show_multiplayer()
	await wait(3.0)
	await shot("lobby")

	var cloud: Node = menu.online_cloud
	if cloud != null and cloud.is_signed_in():
		var room: Dictionary = await cloud.create_room("Phòng demo", 4)
		if room.has("code") and menu.online_panel != null:
			menu.online_panel.room = room
			menu.online_panel._render_room()
			await wait(1.5)
			await shot("room")
			await cloud.leave_room(str(room.code))
	quit(0)
