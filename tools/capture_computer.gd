extends SceneTree
# Look check of Peter's computer, needs a display:
#   godot --path . --script tools/capture_computer.gd --resolution 1600x900 -- <folder>
# Frames of the power-on, the desktop, open windows, and the flat-panel look go to <folder>
# (user:// when no folder is given) as computer-*.png.
var folder := "user://"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		folder = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	call_deferred("run")

func shot(title: String, frames := 2) -> void:
	for i in range(frames):
		await process_frame
	await RenderingServer.frame_post_draw
	var path := folder + "computer-%s.png" % title
	root.get_texture().get_image().save_png(path)
	print("saved ", ProjectSettings.globalize_path(path))

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func run() -> void:
	var scene: Control = load("res://scenes/computer_demo.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var os: Control = scene.computer
	await wait(0.12)
	await shot("power-line", 1)
	await wait(0.3)
	await shot("power-open", 1)
	await wait(0.6)
	await shot("desktop")
	var terminal: Control = os.open_app("terminal")
	var mail: Control = os.open_app("mail")
	terminal.position = Vector2(140, 50)
	mail.position = Vector2(470, 170)
	os._select_icon(os.icon_for("recover"))
	await shot("windows", 4)
	os.toggle_start_menu()
	await shot("menu", 3)
	os.toggle_start_menu()
	var shell: Control = os.app_in(terminal)
	for line in ["help", "ls", "cd documents", "cat notes.txt", "dance"]:
		shell.type_text(line)
		shell.submit()
	shell.type_text("cd ..")
	terminal.raise()
	await shot("terminal", 4)
	os.set_crt(0.0)
	await shot("flat", 3)
	quit()
