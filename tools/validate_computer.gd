extends SceneTree
# Peter's computer on its own (scenes/computer_demo.tscn): it powers on, apps open as windows with
# taskbar buttons, clicks land where the curved glass draws things, the title bar drags, and Esc
# shuts it down.
#   godot --headless --path . --script tools/validate_computer.gd
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in range(count):
		await process_frame

func until(test: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= 1.0 / 60.0
		if test.call():
			return true
	return test.call()

func click(at: Vector2, pressed := true, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.double_click = twice
	event.position = root.get_final_transform() * at
	event.global_position = event.position
	root.push_input(event)

func move(to: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * to
	event.global_position = event.position
	event.relative = relative * root.get_final_transform().get_scale()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event)

# Press and release a control where the curved glass draws it, after moving the pointer there.
func tap(os: Control, target: Control) -> void:
	var spot: Vector2 = os.desktop_to_screen(target.get_global_rect().get_center())
	move(spot, Vector2.ZERO)
	click(spot)
	click(spot, false)
	await frames(2)

func type_text(text: String) -> void:
	for letter in text:
		var event := InputEventKey.new()
		event.keycode = OS.find_keycode_from_string(letter.to_upper()) if letter != " " else KEY_SPACE
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		root.push_input(event)
	await frames(1)

func type_line(text: String) -> void:
	await type_text(text)
	key(KEY_ENTER)
	await frames(1)

# Nothing to save headless; kept so the test reads in order.
func capture_terminal() -> void:
	await frames(1)

func key(code: Key, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.pressed = true
	root.push_input(event)
	var up: InputEventKey = event.duplicate()
	up.pressed = false
	root.push_input(up)

func run() -> void:
	var scene: Control = load("res://scenes/computer_demo.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var os: Control = scene.computer
	check(await until(func(): return os.is_open() and not os.busy, 3.0), "powers on by itself")
	check(is_equal_approx(float(os.crt.get_shader_parameter("power")), 1.0), "screen reaches full power")
	check(os.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "desktop renders while on")
	var terminal: Control = os.open_app("terminal")
	var mail: Control = os.open_app("mail")
	await frames(2)
	check(terminal != null and mail != null, "apps open as windows")
	check(os.task_buttons.size() == 2, "each window gets a taskbar button")
	check(os.open_app("terminal") == terminal and os.windows.size() == 2, "opening again reuses the window")
	await frames(2)
	check(os.top_window() == terminal, "reopened window comes to the front")
	os.open_app("mail")
	await frames(2)
	check(os.top_window() == mail, "mail in front")

	# Clicks land on the glass where the shader draws the point, not where it sits undistorted.
	terminal.position = Vector2(40, 40)
	mail.position = Vector2(500, 200)
	await frames(1)
	var corner: Vector2 = terminal.position + Vector2(12, terminal.size.y - 12)
	check(not mail.get_global_rect().has_point(corner), "test corner is not under the mail window")
	var glass: Vector2 = os.desktop_to_screen(corner)
	check(glass.distance_to(corner) > 4.0, "the curved glass moves points near the edge")
	check(os.screen_to_desktop(glass).distance_to(corner) < 0.5, "glass and desktop map back and forth")
	check(os.screen_to_desktop(Vector2(640, 360)).distance_to(Vector2(640, 360)) < 0.01, "the centre of the glass is not bent")
	click(glass)
	click(glass, false)
	await frames(2)
	check(os.top_window() == terminal, "click on the drawn window raises it")

	var start: Vector2 = terminal.position
	var grab: Vector2 = os.desktop_to_screen(terminal.position + Vector2(60, 14))
	var moved: Vector2 = os.screen_to_desktop(grab + Vector2(40, 30)) - os.screen_to_desktop(grab)
	click(grab)
	move(grab + Vector2(40, 30), Vector2(40, 30))
	click(grab + Vector2(40, 30), false)
	await frames(2)
	check(terminal.position.distance_to(start + moved) < 1.0, "title bar drags the window")

	# The title bar buttons, the taskbar and the menu are pressed the way a player presses them.
	await tap(os, terminal.buttons.minimise)
	check(not terminal.visible and os.top_window() == mail, "minimise button hides the window")
	await tap(os, os.task_buttons["terminal"])
	check(terminal.visible and os.top_window() == terminal, "taskbar button brings it back")
	check(os.task_buttons["terminal"].active and not os.task_buttons["mail"].active, "taskbar shows the window in front")
	await tap(os, terminal.buttons.maximise)
	check(terminal.maximised and terminal.size == os.layer.size, "maximise fills the desktop")
	await tap(os, terminal.buttons.maximise)
	check(not terminal.maximised and terminal.size.x < os.layer.size.x, "maximise again restores it")
	await tap(os, terminal.buttons.close)
	check(not os.windows.has("terminal") and os.task_buttons.size() == 1, "close button removes window and taskbar button")

	# A desktop icon near the left edge opens with a double click where it is drawn.
	var spot: Vector2 = os.desktop_to_screen(os.icon_for("recover").get_global_rect().get_center())
	click(spot)
	click(spot, false)
	click(spot, true, true)
	click(spot, false)
	await frames(2)
	check(os.windows.has("recover"), "double click on an icon opens its app")
	check(os.icon_for("recover").chosen, "the clicked icon is selected")

	# The terminal: typed keys reach it through the monitor, and it runs commands on the virtual disk.
	var shell: Control = os.app_in(os.open_app("terminal"))
	await frames(2)
	check(shell != null and shell.has_focus(), "the terminal takes the typing when it opens")
	await type_line("pwd")
	check(shell.lines.back().t == "/home/peter", "typed keys arrive once each and pwd answers")
	await type_line("cd documents")
	await type_line("ls")
	check(shell.lines.back().t == "notes.txt", "cd and ls walk the virtual disk")
	await type_line("cat notes.txt")
	check(shell.lines.back().t.begins_with("[PLACEHOLDER]"), "cat reads a file")
	await type_line("cd ..")
	await type_line("ls")
	check(not shell.lines.back().t.contains(".hidden"), "ls hides dot files")
	await type_line("ls -a")
	check(shell.lines.back().t.contains(".hidden.txt"), "ls -a shows them")
	await type_line("dance")
	check(shell.lines.back().t.begins_with("dance: không tìm thấy lệnh"), "an unknown command says so")
	await type_text("cat rea")
	key(KEY_TAB)
	await frames(1)
	check(shell.input == "cat readme.txt ", "Tab completes a file name")
	key(KEY_ENTER)
	key(KEY_UP)
	await frames(1)
	check(shell.input == "cat readme.txt ", "Up brings back the last command")
	key(KEY_BACKSPACE)
	key(KEY_LEFT)
	await type_text("X")
	check(shell.input == "cat readme.txXt", "editing keys move the caret and delete")
	key(KEY_C, true)
	await frames(1)
	check(shell.input == "" and shell.lines.back().t.ends_with("^C"), "Ctrl+C drops the line")
	await type_line("clear")
	check(shell.lines.is_empty(), "clear empties the screen")
	os.open_app("mail")
	await frames(2)
	check(not shell.has_focus(), "the terminal lets go of typing behind another window")
	os.open_app("terminal")
	await type_line("exit")
	check(not os.windows.has("terminal"), "exit closes the terminal")
	await capture_terminal()

	key(KEY_F3)
	await frames(1)
	check(os.crt_amount == 0.0 and os.debug_note.visible, "F3 turns the monitor effects off")
	check(os.screen_to_desktop(Vector2(10, 10)).distance_to(Vector2(10, 10)) < 0.01, "flat glass does not bend the mouse")
	key(KEY_F3)
	await frames(1)
	check(os.crt_amount == 1.0, "F3 turns them back on")

	await tap(os, os.start_button)
	check(os.start_menu.visible, "the menu button opens the menu")
	await tap(os, os.icon_for("trash"))
	check(not os.start_menu.visible, "a press elsewhere shuts the menu")
	await tap(os, os.start_button)
	await tap(os, os.power_button())
	check(await until(func(): return not os.is_open(), 2.0), "Tắt máy in the menu shuts the computer down")
	check(not os.visible and os.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "nothing renders while off")
	check(scene.hint.visible, "demo offers to power on again")
	key(KEY_E)
	check(await until(func(): return os.is_open() and not os.busy, 3.0), "E powers it back on")
	key(KEY_ESCAPE)
	check(await until(func(): return not os.is_open(), 2.0), "Esc shuts the computer down")
	print("computer: %d failure(s)" % failures)
	quit(failures)
