extends SceneTree
# The principal's computer (scripts/cement/principal_computer.gd + principal_pc.gd): the text
# file loads, the monitor on the desk asks for E without hiding the drawer, the desktop opens
# with its six icons and the browser already on its page, every icon opens its window, the
# recycle bin lists the photos and one opens in the viewer, windows raise and close, and Esc
# or close() puts the computer away. Nothing is written to user://.
# godot --headless --path . --fixed-fps 60 --script tools/validate_principal_pc.gd
const PrincipalPc := preload("res://scripts/cement/principal_pc.gd")
const PrincipalComputer := preload("res://scripts/cement/principal_computer.gd")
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

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func escape() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)
		await process_frame

func aim(player: CharacterBody3D, from: Vector3, at: Vector3) -> void:
	player.global_position = from
	var flat := at - from
	player.rotation.y = atan2(-flat.x, -flat.z)
	var eye: Vector3 = player.camera.global_position
	player.camera.rotation = Vector3(atan2(at.y - eye.y, Vector2(flat.x, flat.z).length()), 0, 0)

func run() -> void:
	var data := PrincipalPc.load_data()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PrincipalPc.DATA_PATH))
	check(raw is Dictionary, "data/principal_pc.json parses")
	check(data.photos.size() >= 5 and data.drives.size() >= 2 and not data.documents.is_empty(), "JSON: %d photos, %d drives, %d documents" % [data.photos.size(), data.drives.size(), data.documents.size()])
	check(String(data.browser.get("address", "")).contains(".onion") and not (data.browser.page.get("listings", []) as Array).is_empty(), "JSON: browser address and listing cards")
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(20)
	var night: Node = school.cement_night
	night.guard.stop()
	var player: CharacterBody3D = school.player
	# The chapter may already build it; otherwise build it here as the chapter will.
	var computer: Node = night.get_node_or_null("PrincipalComputer")
	if computer == null:
		computer = PrincipalComputer.new()
		night.add_child(computer)
		computer.setup(night, school)
	var pc: Control = computer.pc_ui
	await frames(3)
	check(computer.use != null and computer.use.prompt == "E / Dùng máy tính", "The desk item asks: " + String(computer.use.prompt))
	check(computer.monitor != null and computer.screen_face != null and computer.glow != null, "Monitor, lit screen and its glow on the desk")
	check(not pc.is_open() and not computer.ui_open(), "The computer starts put away")
	# From the principal's chair the monitor is what E reaches; the drawer is still reachable.
	aim(player, Vector3(-20.75, 0.05, -24.75), computer.use.global_position)
	await frames(3)
	check(player.get_interaction_target() == computer.use, "From the chair, E reaches the computer (%s)" % [player.get_interaction_target()])
	aim(player, Vector3(-21.6, 0.05, -24.6), night.drawer.global_position + Vector3(0, 0, 0.3))
	await frames(3)
	check(player.get_interaction_target() == night.drawer, "The drawer is still reachable beside it (%s)" % [player.get_interaction_target()])
	var closed_count := [0]
	pc.closed.connect(func() -> void: closed_count[0] += 1)
	computer.use.interact(player)
	await process_frame
	check(pc.is_open() and computer.ui_open(), "E opens the desktop")
	check(pc.icons.size() == 6 and pc.icons.has("photos") and pc.icons.has("floppy") and pc.icons.has("computer") and pc.icons.has("documents") and pc.icons.has("trash") and pc.icons.has("browser"), "Six desktop icons")
	var names: Array = []
	for id in pc.icons: names.append(pc.icons[id].get_node("Name").text)
	check(names.has("Máy tính") and names.has("Thùng rác") and names.has("Yà Hú"), "Icon names: " + ", ".join(names))
	check(pc.windows.has("browser") and pc.focused == "browser", "The browser is already open on its page")
	check(pc.browser_address().contains(".onion") and pc.windows.browser.find_child("Address", true, false).text == pc.browser_address(), "Address bar: " + pc.browser_address())
	for id in ["computer", "documents", "trash"]:
		pc.open_app(id)
		await process_frame
		check(pc.windows.has(id) and pc.focused == id and pc.win_layer.get_child(-1) == pc.windows[id], "Icon %s opens its window on top" % id)
	check(pc.listing("computer").has("Ổ C:") and pc.listing("computer").has("Ổ D:"), "Máy tính shows the drives: " + ", ".join(pc.listing("computer")))
	check(pc.activate("computer", "Ổ D:") and pc.listing("computer").size() == data.drives[1].items.size(), "A drive opens: " + ", ".join(pc.listing("computer")))
	pc.go_back("computer")
	check(pc.listing("computer").has("Ổ C:"), "Back returns to the drives")
	var folder: String = data.documents[0].name
	check(pc.activate("documents", folder) and pc.windows.documents.get_meta("title").text == folder, "A folder in Tài liệu opens: " + folder)
	var trash: Array = pc.listing("trash")
	var photo_names: Array = []
	for photo in data.photos: photo_names.append(photo.name)
	check(photo_names.all(func(n: String) -> bool: return trash.has(n)), "Thùng rác lists the %d photos: %s" % [photo_names.size(), ", ".join(trash)])
	check(pc.activate("trash", photo_names[0]) and pc.windows.has("viewer") and pc.focused == "viewer", "A photo opens in the viewer")
	check(pc.viewer_image.texture != null and pc.viewer_image.texture.get_size().x > 0 and pc.windows.viewer.get_meta("title").text.contains(photo_names[0]), "The viewer shows " + photo_names[0])
	pc.open_photo(1)
	check(pc.viewer_caption.text == "2 / %d" % photo_names.size(), "The next photo in the same viewer: " + pc.viewer_caption.text)
	pc.activate("documents", String(data.documents[0].items[0].name))
	check(pc.windows.has("note") and pc.note_text.text == String(data.documents[0].items[0].text), "A file opens with its text")
	pc.focus_window("computer")
	check(pc.win_layer.get_child(-1) == pc.windows.computer and pc.focused == "computer", "Focusing raises a window")
	pc.minimise_window("computer")
	check(not pc.windows.computer.visible and pc.focused != "computer", "Minimised, it leaves the screen")
	pc.windows.trash.get_meta("close").pressed.emit()
	check(not pc.windows.has("trash") and pc.task_list.get_child_count() == pc.windows.size(), "× closes a window and its taskbar button")
	check(pc.clock_label.text.length() >= 5 and pc.clock_label.text[2] == ":", "Taskbar clock: " + pc.clock_label.text)
	await escape()
	check(not pc.is_open() and closed_count[0] == 1, "A real Esc puts the computer away and says so")
	computer.open_ui()
	check(pc.is_open() and pc.windows.has("browser"), "Opened again, as it was left")
	pc.power.pressed.emit()
	check(not pc.is_open() and closed_count[0] == 2, "Tắt màn hình puts it away too")
	computer.open_ui()
	pc.close()
	check(not pc.is_open() and closed_count[0] == 3, "close() puts it away")
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
