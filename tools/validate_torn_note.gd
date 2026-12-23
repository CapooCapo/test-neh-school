extends SceneTree
# The safe's code in Night 1 (scripts/cement/torn_note.gd): the scraps, putting the sheet together,
# the phone's photo, the floppy disk, and the principal's computer, where the broken file laid over
# the scan shows exactly the code; what is saved on the way and what being caught takes back.
# godot --headless --path . --fixed-fps 60 --script tools/validate_torn_note.gd
const TornNote := preload("res://scripts/cement/torn_note.gd")
const CementSafe := preload("res://scripts/cement/cement_safe.gd")
const PhotoLogic := preload("res://scripts/computer/photo_logic.gd")
const Gear := preload("res://scripts/night_gear.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)

func frames(count: int) -> void:
	for i in range(count): await physics_frame

# Stands the player at `from` looking at `at`.
func look(player: CharacterBody3D, from: Vector3, at: Vector3) -> void:
	player.global_position = from
	player.velocity = Vector3.ZERO
	player.rotation.y = atan2(-(at.x - from.x), -(at.z - from.z))
	player.camera.position = Vector3(0, 1.62, 0)
	player.camera.rotation = Vector3(atan2(at.y - from.y - 1.62, Vector2(at.x - from.x, at.z - from.z).length()), 0, 0)
	await frames(3)

# The sheet's own picture on a dark background, as a photo.
func sample_photo(note: Node) -> Image:
	var paper: Image = note.puzzle.texture_image.duplicate()
	paper.convert(Image.FORMAT_RGB8)
	paper.resize(255, 360, Image.INTERPOLATE_BILINEAR)
	var photo := Image.create(560, 400, false, Image.FORMAT_RGB8)
	photo.fill(Color(0.1, 0.12, 0.11))
	photo.blit_rect(paper, Rect2i(Vector2i.ZERO, paper.get_size()), Vector2i(150, 20))
	return photo

func run() -> void:
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh())
	# The sheet, over many codes: one hole per digit, read top to bottom, never touching.
	var read_right := true
	var apart := true
	var hidden := true
	for i in range(200):
		var code := CementSafe.random_code()
		var cells := TornNote.answer_cells(code)
		var digits := TornNote.sheet_digits(code, cells)
		var at := {}
		for digit in digits:
			at[Vector2i(int((digit.x + TornNote.DIGIT_DOT * 2.5) / 21.0), int((digit.y + TornNote.DIGIT_DOT * 3.5) / 21.2))] = digit.ch
		var seen := ""
		for k in range(cells.size()):
			seen += at.get(cells[k], "?")
			if k > 0: apart = apart and cells[k].y > cells[k - 1].y and (cells[k].y - cells[k - 1].y > 1 or absi(cells[k].x - cells[k - 1].x) > 1)
		read_right = read_right and seen == code and cells == TornNote.answer_cells(code)
		hidden = hidden and at.size() == code.length() + TornNote.DECOYS
	check(read_right, "Through the holes, top to bottom, the sheet reads the code (200 codes)")
	check(apart, "The holes never touch and each is further down")
	check(hidden, "The code's digits lie among as many others as meant, none on top of another")

	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(20)
	var night: Node = school.cement_night
	var note: Node = night.torn
	var player: CharacterBody3D = school.player
	var pc: Control = night.computer.pc_ui
	night.guard.stop()
	night.tip_index = 99
	night.cameras.watcher.sensing = false
	night._save("start")
	# The scraps.
	check(not note.scraps.drawer.visible and note.scraps.a201.visible and note.scraps.b101.visible, "Two scraps lie about, the third is in the shut drawer")
	night._toggle_drawer()
	await frames(40)
	check(note.scraps.drawer.visible and night.photo.visible, "Drawer open: a scrap beside the old photo")
	for spot in [["drawer", Vector3(-21.6, 0.05, -24.6)], ["a201", Vector3(-29.1, 3.95, -9.2)], ["b101", Vector3(-17.4, 0.05, -53.0)]]:
		await look(player, spot[1], note.scraps[spot[0]].global_position)
		check(player.get_interaction_target() == note.scraps[spot[0]], "E reaches the scrap: %s (%s)" % [spot[0], player.get_interaction_target()])
	await look(player, TornNote.TABLE_AT + Vector3(0.9, 0.05, 0), TornNote.SHEET_AT)
	check(player.get_interaction_target() == note.table and note.table.prompt.contains("0/3"), "The table in the save room: " + note.table.prompt)
	note.table.interact(player)
	check(not note.is_open(), "Nothing to put together yet")
	note.scraps.drawer.interact(player)
	note.scraps.a201.interact(player)
	check(night.checkpoint.state.scraps.size() == 2 and not note.scraps.a201.visible, "Each scrap is saved and gone")
	check(note.goal()[0].contains("2/3") and note.goal()[0].contains("B-101"), "The hint names where the last one is")
	note.scraps.b101.interact(player)
	# Put together.
	note.table.interact(player)
	check(note.is_open() and night.ui_open() and school.progression.narrative_paused(), "E at the table: the pieces, time stands still")
	check(note.puzzle.state.group_count() > 8 and note.view.build_errors.is_empty(), "%d loose pieces" % note.puzzle.state.group_count())
	note.close_table()
	check(not note.is_open() and not night.state.joined and not note.sheet.visible, "Left half done: no sheet yet")
	note.open_table()
	# Every piece but one in place; the last is dragged there with the mouse.
	var state: RefCounted = note.puzzle.state
	state.reconstruct()
	var last: int = state.pieces.keys()[0]
	state.pieces[last].group = last
	for id in state.pieces: if id != last: state.pieces[id].group = 99
	var home: Vector2 = state.pieces[last].pos
	state.pieces[last].pos = home + Vector2(-260, 0)
	note.view.sync_all()
	var press := func(at: Vector2, down: bool) -> void:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		note._on_panel_input(click)
	await frames(2)
	var from: Vector2 = note.table_cam.unproject_position(Vector3(home.x - 260, 0, home.y) * 0.001)
	press.call(from, true)
	var move := InputEventMouseMotion.new()
	move.position = note.table_cam.unproject_position(Vector3(home.x + 2, 0, home.y + 1) * 0.001)
	note._on_panel_input(move)
	press.call(move.position, false)
	check(night.state.joined and note.sheet.visible and night.checkpoint.state.joined, "The last piece snaps: the sheet is whole, on the table, saved")
	note.close_table()
	# The photo.
	player.select_item("camera")
	player.phone_zoom = 1.0
	await look(player, TornNote.TABLE_AT + Vector3(0.62, 0.05, 0), TornNote.SHEET_AT)
	check(note.in_frame(), "Looking down at it, the sheet is in the phone's frame")
	player.camera.fov = 73.0
	var wide: float = note.photo_quality()
	player.camera.fov = 73.0 / 3.0
	var near: float = note.photo_quality()
	check(near >= 0.75 and wide < near, "Zoomed in it is a good photo (%.2f, from afar %.2f)" % [near, wide])
	player.velocity = Vector3(3, 0, 0)
	check(note.photo_quality() < 0.2, "Walking spoils it")
	player.velocity = Vector3.ZERO
	player.battery = 5.0
	var before: float = player.battery
	check(player.take_photo() and player.battery == before, "A flat torch does not stop the phone, nor does the sheet cost charge")
	await frames(4)
	player.rotation.y += PI
	await frames(2)
	check(not note.in_frame() and not player.take_photo(), "Anything else still needs the charge")
	player.battery = 100.0
	note.add_photo(sample_photo(note), 0.2)
	check(night.state.note_photos.is_empty(), "A spoilt photo is not kept")
	night.computer.open_ui()
	pc.open_app("photos")
	pc.open_app("floppy")
	check(pc.windows.has("photos") and pc.windows.has("floppy") and pc.media.photos.is_empty() and pc.media.floppy.is_empty(), "The computer before anything is found: no photo, no disk")
	pc.close()
	note.add_photo(sample_photo(note), 0.95)
	check(night.state.note_photos.size() == 1 and night.checkpoint.state.note_photos.size() == 1, "A good one is kept and saved")
	# The disk.
	await look(player, Vector3(-32.9, 0.05, 17.0), TornNote.DISK_AT)
	check(player.get_interaction_target() == note.disk, "E reaches the disk in A-105 (%s)" % player.get_interaction_target())
	note.disk.interact(player)
	check(night.state.disk and not note.disk.visible and note.goal()[0].contains("B-104"), "Disk taken; next the computer")
	# The computer.
	night.computer.set_power(false)
	night.computer.open_ui()
	check(not pc.is_open() and not night.state.disk_in, "No current: neither computer nor drive")
	night.computer.set_power(true)
	night.computer.open_ui()
	check(pc.is_open() and night.state.disk_in and pc.windows.has("floppy"), "The disk goes in and its window opens")
	pc.open_app("photos")
	await frames(2)
	var photos: Control = pc.windows.photos.get_meta("body").get_child(0)
	check(photos.desk.photos.size() == 1 and photos.scan(), "The photo is on the computer and scans")
	var twice := InputEventMouseButton.new()
	twice.button_index = MOUSE_BUTTON_LEFT
	twice.pressed = true
	twice.double_click = true
	twice.position = Vector2(60, 120)
	pc.windows.floppy.get_meta("body").get_child(0)._gui_input(twice)
	await frames(2)
	check(pc.windows.has("corrupt") and night.state.file_read, "Double click on the file: it opens")
	var file: Control = pc.windows.corrupt.get_meta("body").get_child(0)
	check(file.holes.size() == 4 and file.hole_rects().size() == 4, "Four holes for four digits")
	check(pc.windows.photos.size.y <= pc.screen.size.y - pc.TASKBAR and photos.size.y >= photos.custom_minimum_size.y, "The photo window fits the screen whole (%s)" % pc.windows.photos.size)
	# The file's window can be dragged to lie exactly on the scan, staying inside the screen.
	var gap: Vector2 = photos.global_position + photos.SCAN_AT - (file.global_position + file.grid_origin())
	var goal: Vector2 = pc.windows.corrupt.position + gap
	check(goal.y >= 0.0 and goal.y <= pc.screen.size.y - pc.TASKBAR - 32, "It can be laid exactly over the scan (%s)" % goal)
	check(Vector2(photos.SCAN_SIZE) == Vector2(TornNote.GRID * TornNote.SCAN_CELL), "Scan and file have the same grid")
	# The scan itself: dark ink where the code's digits should be, as on the sheet.
	var scan: Image = photos.scan_images[0]
	var truth: Image = note.puzzle.texture_image.duplicate()
	truth.resize(scan.get_width(), scan.get_height(), Image.INTERPOLATE_BILINEAR)
	var off := 0.0
	for cell in note.cells:
		for y in range(0, 35, 5):
			for x in range(0, 35, 5):
				var p: Vector2i = cell * 35 + Vector2i(x, y)
				off += absf(scan.get_pixelv(p).get_luminance() - truth.get_pixelv(p).get_luminance())
	check(off / (4 * 49) < 0.2, "The scan shows the sheet under the holes (off by %.2f)" % (off / (4 * 49)))
	pc.close()
	check(note.goal()[1].distance_to(CementSafe.SAFE_AT) < 1.5, "Then the safe")
	# Caught: back to the last save (the disk), everything found before it kept.
	night._fail("test")
	await frames(roundi(night.FAIL_SECONDS * 60) + 10)
	check(night.state.joined and night.state.disk and not night.state.disk_in and night.state.note_photos.size() == 1 and note.sheet.visible, "Caught: what was saved is kept, the disk is back in the pocket")
	night.computer.open_ui()
	check(night.state.disk_in and pc.media.floppy.file.mask == note.cells, "It goes in again, for the same code")
	pc.close()
	if backup.is_empty(): DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else: FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
