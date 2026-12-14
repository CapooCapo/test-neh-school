extends Control
# Peter's computer. The desktop lives in its own SubViewport and reaches the screen through a
# monitor shader, so the same picture can later be shown on a 3D monitor in a room.
# Every file and app is virtual: nothing here reads or writes the player's real disk.
# F3 (debug) switches the monitor effects off, leaving the flat desktop picture.
signal closed
signal media_changed
const Kit := preload("res://scripts/home/phone/phone_kit.gd")
const Xp := preload("res://scripts/computer/xp_skin.gd")
const OsWindow := preload("res://scripts/computer/os_window.gd")
const OsButton := preload("res://scripts/computer/os_button.gd")
const Terminal := preload("res://scripts/computer/app_terminal.gd")
const CipherApp := preload("res://scripts/computer/app_cipher.gd")
const PhotosApp := preload("res://scripts/computer/app_photos.gd")
const FloppyApp := preload("res://scripts/computer/app_floppy.gd")
const CorruptApp := preload("res://scripts/computer/app_corrupt.gd")
const FolderApp := preload("res://scripts/computer/app_folder.gd")
const CRT := preload("res://assets/materials/crt_screen.gdshader")
const TASKBAR := 38
const SCREEN_SIZE := Vector2i(1280, 720)
const MENU_SIZE := Vector2(400, 440)
# How far the glass bulges; the shader and the mouse mapping both use it.
const CURVE := 0.045
const APPS := [
	{"id": "terminal", "title": "Terminal", "size": Vector2(640, 400)},
	{"id": "mail", "title": "Thư", "size": Vector2(720, 460)},
	{"id": "recover", "title": "Phục hồi ảnh", "size": Vector2(760, 520), "hidden": true},
	{"id": "cipher", "title": "Giải mã", "size": Vector2(560, 480), "hidden": true},
	{"id": "photos", "title": "Ảnh", "size": Vector2(720, 612)},
	{"id": "floppy", "title": "Ổ đĩa mềm (A:)", "size": Vector2(430, 300), "hidden": true, "needs_disk": true},
	{"id": "file", "title": "ghi_chu.dat", "size": Vector2(392, 580), "hidden": true},
	{"id": "folder", "title": "Hồ sơ", "size": Vector2(560, 380)},
	{"id": "trash", "title": "Thùng rác", "size": Vector2(480, 320)},
]
var screen: SubViewportContainer
var viewport: SubViewport
var desktop: Control
var icons: VBoxContainer
var layer: Control
var crt: ShaderMaterial
var taskbar: PanelContainer
var start_button: Control
var start_menu: PanelContainer
var task_row: HBoxContainer
var clock: Label
var debug_note: Label
var windows := {}
var task_buttons := {}
var open_now := false
var busy := false
var crt_amount := 1.0
# Photos sent from the phone: {image, texture, quality, verdict}. The disk in the drive, if any:
# {label, file: {name, mask, cols, rows, cell}}; empty when the drive is empty.
var photos: Array = []
var floppy: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_build()

func is_open() -> bool:
	return open_now

func open() -> void:
	if open_now or busy:
		return
	open_now = true
	busy = true
	show()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_tick_clock()
	_set_power(0.0)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_power, 0.0, 1.0, 0.75)
	await tween.finished
	busy = false

func close() -> void:
	if not open_now or busy:
		return
	busy = true
	start_menu.hide()
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_power, 1.0, 0.0, 0.45)
	await tween.finished
	hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	open_now = false
	busy = false
	OsButton.pointer = Vector2(-9999, -9999)
	closed.emit()

func set_crt(amount: float) -> void:
	crt_amount = amount
	crt.set_shader_parameter("crt", amount)

func toggle_crt() -> void:
	set_crt(0.0 if crt_amount > 0.5 else 1.0)
	debug_note.text = "[debug] Hiệu ứng màn hình: %s   (F3)" % ("bật" if crt_amount > 0.5 else "tắt")
	debug_note.show()
	get_tree().create_timer(1.6).timeout.connect(func():
		if is_instance_valid(debug_note):
			debug_note.hide())

func _set_power(value: float) -> void:
	crt.set_shader_parameter("power", value)

func _input(event: InputEvent) -> void:
	if not open_now or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if start_menu.visible:
				start_menu.hide()
			else:
				close()
		KEY_F3:
			get_viewport().set_input_as_handled()
			toggle_crt()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		OsButton.pointer = Vector2(-9999, -9999)

# The glass is curved, so the mouse goes through the same bend as the picture: what is drawn
# under the pointer is what gets clicked, even near the corners.
func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse or busy:
		return
	var bent: InputEventMouse = event.duplicate()
	bent.position = screen_to_desktop(event.position)
	bent.global_position = bent.position
	OsButton.pointer = bent.position
	if bent is InputEventMouseButton and bent.pressed:
		_press_at(bent.position)
	viewport.push_input(bent)
	accept_event()

# Before a press reaches the desktop: shut the menu when the press lands elsewhere, and bring the
# window under the pointer to the front.
func _press_at(point: Vector2) -> void:
	var on_menu := start_menu.visible and start_menu.get_global_rect().has_point(point)
	if start_menu.visible and not on_menu and not start_button.get_global_rect().has_point(point):
		start_menu.hide()
	if on_menu or taskbar.get_global_rect().has_point(point):
		return
	var window := window_at(point)
	if window != null and window != top_window():
		window.raise()

func window_at(point: Vector2) -> Control:
	for i in range(layer.get_child_count() - 1, -1, -1):
		var child: Control = layer.get_child(i)
		if child.visible and not child.is_queued_for_deletion() and child.get_global_rect().has_point(point):
			return child
	return null

func _bend_factor(c: Vector2) -> float:
	return 1.0 + CURVE * crt_amount * c.dot(c)

# A point on the monitor glass to the desktop pixel the shader shows there.
func screen_to_desktop(point: Vector2) -> Vector2:
	var area := size if size != Vector2.ZERO else Vector2(SCREEN_SIZE)
	var c := point / area * 2.0 - Vector2.ONE
	c *= _bend_factor(c)
	return (c * 0.5 + Vector2(0.5, 0.5)) * Vector2(SCREEN_SIZE)

# The inverse, found by a few rounds of refinement: where on the glass a desktop pixel appears.
func desktop_to_screen(point: Vector2) -> Vector2:
	var area := size if size != Vector2.ZERO else Vector2(SCREEN_SIZE)
	var target := point / Vector2(SCREEN_SIZE) * 2.0 - Vector2.ONE
	var c := target
	for i in range(8):
		c = target / _bend_factor(c)
	return (c * 0.5 + Vector2(0.5, 0.5)) * area

func _process(_delta: float) -> void:
	if open_now:
		_tick_clock()

func _tick_clock() -> void:
	var now := Time.get_time_dict_from_system()
	clock.text = "%02d:%02d" % [now.hour, now.minute]

# --- Building the desktop --------------------------------------------------------------------------

func _build() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	screen = SubViewportContainer.new()
	screen.stretch = true
	# Mouse events reach the desktop through _gui_input, bent to match the glass.
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	crt = ShaderMaterial.new()
	crt.shader = CRT
	crt.set_shader_parameter("curve", CURVE)
	crt.set_shader_parameter("crt", crt_amount)
	screen.material = crt
	add_child(screen)
	viewport = SubViewport.new()
	viewport.transparent_bg = false
	viewport.handle_input_locally = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	screen.add_child(viewport)
	desktop = Control.new()
	desktop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The OS uses a plain system-like font rather than the game's title faces.
	desktop.theme = Theme.new()
	desktop.theme.default_font = ThemeDB.fallback_font
	desktop.theme.default_font_size = 15
	viewport.add_child(desktop)
	_build_wallpaper()
	_build_icons()
	layer = Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.offset_bottom = -TASKBAR
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desktop.add_child(layer)
	_build_taskbar()
	_build_start_menu()
	# Outside the monitor picture, so it stays readable whatever the effects do.
	debug_note = Kit.text("", 14, Color(1.0, 0.85, 0.4), self, true)
	debug_note.position = Vector2(16, 12)
	debug_note.hide()

func _build_wallpaper() -> void:
	var sky := TextureRect.new()
	sky.texture = Xp.ramp([[0.0, Color("2f6fd0")], [0.45, Color("6aa8ec")], [0.75, Color("b9daf6")], [1.0, Color("dcecf8")]])
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desktop.add_child(sky)
	var hills := Hills.new()
	hills.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desktop.add_child(hills)
	# A click on empty desktop clears the icon selection.
	hills.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			_select_icon(null))

func _build_icons() -> void:
	icons = VBoxContainer.new()
	icons.position = Vector2(14, 14)
	icons.add_theme_constant_override("separation", 6)
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desktop.add_child(icons)
	for app in APPS:
		if app.get("hidden", false):
			continue
		var icon := DesktopIcon.new(app.id, app.title)
		icon.activated.connect(open_app.bind(app.id))
		icon.selected.connect(_select_icon.bind(icon))
		icons.add_child(icon)

func icon_for(id: String) -> Control:
	for icon in icons.get_children():
		if icon.kind == id:
			return icon
	return null

func _select_icon(chosen: Control) -> void:
	for icon in icons.get_children():
		icon.set_selected(icon == chosen)

func _build_taskbar() -> void:
	taskbar = PanelContainer.new()
	taskbar.add_theme_stylebox_override("panel", Xp.panel(Xp.TASKBAR))
	taskbar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	taskbar.offset_top = -TASKBAR
	desktop.add_child(taskbar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	taskbar.add_child(row)
	start_button = OsButton.new("start", "Bắt đầu")
	start_button.size_flags_vertical = Control.SIZE_FILL
	start_button.pressed.connect(toggle_start_menu)
	row.add_child(start_button)
	task_row = HBoxContainer.new()
	task_row.add_theme_constant_override("separation", 4)
	task_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(task_row)
	var tray := PanelContainer.new()
	var tray_style := Xp.panel(Xp.TRAY, Vector4(18, 0, 18, 0))
	tray.add_theme_stylebox_override("panel", tray_style)
	row.add_child(tray)
	clock = Kit.text("00:00", 14, Color.WHITE, tray)
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _build_start_menu() -> void:
	start_menu = PanelContainer.new()
	var edge := StyleBoxFlat.new()
	edge.bg_color = Xp.FRAME_ACTIVE
	edge.corner_radius_top_left = 8
	edge.corner_radius_top_right = 8
	edge.set_content_margin_all(2)
	edge.shadow_color = Color(0, 0, 0, 0.35)
	edge.shadow_size = 8
	edge.shadow_offset = Vector2(3, 0)
	start_menu.add_theme_stylebox_override("panel", edge)
	start_menu.size = MENU_SIZE
	start_menu.custom_minimum_size = MENU_SIZE
	start_menu.position = Vector2(0, SCREEN_SIZE.y - TASKBAR - MENU_SIZE.y)
	start_menu.hide()
	desktop.add_child(start_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	start_menu.add_child(column)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", Xp.panel(Xp.MENU_HEAD, Vector4(12, 10, 12, 10)))
	column.add_child(head)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 12)
	head.add_child(who)
	var face := PanelContainer.new()
	var face_style := Kit.box(Color("e8a04a"), 5, 2, Color.WHITE)
	face.add_theme_stylebox_override("panel", face_style)
	face.custom_minimum_size = Vector2(46, 46)
	who.add_child(face)
	var initial := Kit.text("P", 24, Color.WHITE, face, true)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var name_label := Kit.text("Peter", 19, Color.WHITE, who, true)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 0)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", Kit.box(Color.WHITE, 0))
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.3
	middle.add_child(left)
	var entries := VBoxContainer.new()
	entries.add_theme_constant_override("separation", 2)
	left.add_child(entries)
	for app in APPS:
		if app.get("hidden", false):
			continue
		var entry := OsButton.new("menu", app.title, app.id)
		entry.size_flags_vertical = Control.SIZE_FILL
		entry.pressed.connect(func():
			start_menu.hide()
			open_app(app.id))
		entries.add_child(entry)
	var right := PanelContainer.new()
	var side_style := Kit.box(Color("d3e5fa"), 0)
	side_style.border_width_left = 1
	side_style.border_color = Color("95bdee")
	side_style.set_content_margin_all(12)
	right.add_theme_stylebox_override("panel", side_style)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(right)
	var recent := VBoxContainer.new()
	right.add_child(recent)
	Kit.text("Tệp gần đây", 14, Color("0c2a6e"), recent, true)
	Kit.text("(trống)", 13, Color("5a6a85"), recent)
	var foot := PanelContainer.new()
	foot.add_theme_stylebox_override("panel", Xp.panel(Xp.MENU_FOOT, Vector4(10, 6, 10, 6)))
	column.add_child(foot)
	var foot_row := HBoxContainer.new()
	foot_row.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(foot_row)
	var power := OsButton.new("power", "Tắt máy")
	power.pressed.connect(close)
	foot_row.add_child(power)

func toggle_start_menu() -> void:
	start_menu.visible = not start_menu.visible
	if start_menu.visible:
		start_menu.move_to_front()

func power_button() -> Control:
	return start_menu.find_children("*", "Control", true, false).filter(func(node): return node.get("kind") == "power")[0]

# --- Windows ---------------------------------------------------------------------------------------

# A photo arrives from the phone. info needs quality (0 to 1) and verdict ("ok", "partial", "retake").
func receive_photo(image: Image, info: Dictionary) -> void:
	photos.append({"image": image, "texture": ImageTexture.create_from_image(image), "quality": float(info.get("quality", 0.0)), "verdict": String(info.get("verdict", "retake"))})
	media_changed.emit()

# A floppy disk goes into the drive. disk is {label, file: {name, mask, cols, rows, cell}}.
func insert_floppy(disk: Dictionary) -> void:
	floppy = disk
	media_changed.emit()
	# The drive's icon only exists once a disk is in. The OS announces it and opens it.
	if icons != null and icon_for("floppy") == null:
		var app := app_info("floppy")
		var icon := DesktopIcon.new("floppy", app.title)
		icon.activated.connect(open_app.bind("floppy"))
		icon.selected.connect(_select_icon.bind(icon))
		icons.add_child(icon)
	_announce("Đã phát hiện thư mục mới trên A:")
	open_app("floppy")

# A short notice at the bottom right of the desktop, above the taskbar.
func _announce(text: String) -> void:
	if layer == null:
		return
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("ffffe1")
	style.border_color = Color.BLACK
	style.set_border_width_all(1)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color.BLACK)
	panel.add_child(label)
	layer.add_child(panel)
	var area := layer.size if layer.size != Vector2.ZERO else Vector2(SCREEN_SIZE.x, SCREEN_SIZE.y - TASKBAR)
	panel.position = Vector2(area.x - 300.0, area.y - 56.0)
	panel.size = Vector2(290, 40)
	get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(panel): panel.queue_free())

func app_info(id: String) -> Dictionary:
	for app in APPS:
		if app.id == id:
			return app
	return {}

func open_app(id: String) -> Control:
	if windows.has(id):
		var existing = windows[id]
		existing.show()
		existing.raise()
		return existing
	var app := app_info(id)
	if app.is_empty():
		return null
	var window := OsWindow.new()
	window.setup(id, app.title, app.size)
	layer.add_child(window)
	var area := layer.size if layer.size != Vector2.ZERO else Vector2(SCREEN_SIZE.x, SCREEN_SIZE.y - TASKBAR)
	var step := 28.0 * windows.size()
	window.position = ((area - app.size) * 0.5 + Vector2(step, step)).floor()
	window.close_requested.connect(close_app.bind(id))
	window.minimise_requested.connect(func(): window.hide(); _refresh_focus())
	window.raised.connect(_refresh_focus)
	windows[id] = window
	_fill_app(id, window.body)
	var button := OsButton.new("task", app.title, id)
	button.pressed.connect(_task_pressed.bind(id))
	task_row.add_child(button)
	task_buttons[id] = button
	window.raise()
	return window

func close_app(id: String) -> void:
	if not windows.has(id):
		return
	windows[id].queue_free()
	windows.erase(id)
	task_buttons[id].queue_free()
	task_buttons.erase(id)
	_refresh_focus.call_deferred()

func top_window() -> Control:
	for i in range(layer.get_child_count() - 1, -1, -1):
		var child: Control = layer.get_child(i)
		if child.visible and not child.is_queued_for_deletion():
			return child
	return null

func _task_pressed(id: String) -> void:
	var window = windows[id]
	if window.visible and window == top_window():
		window.hide()
		_refresh_focus()
	else:
		window.show()
		window.raise()

func _refresh_focus() -> void:
	var top := top_window()
	for id in windows:
		windows[id].set_active(windows[id] == top)
		task_buttons[id].set_active(windows[id] == top)
	# Typing goes to the app in the front window, if it takes typing.
	var app: Node = app_in(top)
	if app != null and app.has_method("take_focus"):
		app.take_focus()
	else:
		viewport.gui_release_focus()

func app_in(window: Control) -> Node:
	if window == null or window.body.get_child_count() == 0:
		return null
	return window.body.get_child(0)

# Apps arrive in later steps; until then each window says what it will hold.
func _fill_app(id: String, body: Control) -> void:
	if id == "terminal":
		for side in ["left", "right", "top", "bottom"]:
			body.add_theme_constant_override("margin_" + side, 0)
		var terminal := Terminal.new()
		terminal.exit_requested.connect(close_app.bind(id))
		body.add_child(terminal)
		return
	if id == "cipher":
		for side in ["left", "right", "top", "bottom"]:
			body.add_theme_constant_override("margin_" + side, 0)
		var cipher := CipherApp.new()
		cipher.exit_requested.connect(close_app.bind(id))
		body.add_child(cipher)
		return
	if id == "photos":
		for side in ["left", "right", "top", "bottom"]:
			body.add_theme_constant_override("margin_" + side, 0)
		body.add_child(PhotosApp.new(self))
		return
	if id == "floppy":
		for side in ["left", "right", "top", "bottom"]:
			body.add_theme_constant_override("margin_" + side, 0)
		var drive := FloppyApp.new(self)
		drive.open_file.connect(open_app.bind("file"))
		body.add_child(drive)
		return
	if id == "file":
		for side in ["left", "right", "top", "bottom"]:
			body.add_theme_constant_override("margin_" + side, 0)
		# The corrupted file has holes you can see through, so this window paints no background.
		var client: Control = body.get_parent()
		client.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var frame_window: Control = client.get_parent().get_parent().get_parent()
		frame_window.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		body.add_child(CorruptApp.new(floppy.get("file", {})))
		return
	if id == "folder":
		for side in ["left", "right", "top", "bottom"]:
			body.add_theme_constant_override("margin_" + side, 0)
		body.add_child(FolderApp.new())
		return
	var notes := {
		"terminal": "Dòng lệnh: đọc tệp, tìm khóa, mở ổ USB.",
		"mail": "Hộp thư: thư mới đến khi giải được manh mối.",
		"recover": "Phục hồi ảnh hỏng bằng các núm chỉnh tín hiệu.",
		"cipher": "Giải mã văn bản bằng khóa tìm được.",
		"trash": "Thùng rác trống.",
	}
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	body.add_child(column)
	Kit.text(app_info(id).title, 22, Kit.INK, column, true)
	Kit.wrapped(notes.get(id, ""), 16, Color(0.3, 0.32, 0.36), column, 400)

# --- Wallpaper -------------------------------------------------------------------------------------

# Rolling green hills under a soft sky, drawn rather than loaded.
class Hills extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		_hill(0.62, 0.07, 1.3, 0.4, [[0.0, Color("8fd05a")], [1.0, Color("3f8f2a")]])
		_hill(0.72, 0.05, 2.1, 2.2, [[0.0, Color("79c246")], [1.0, Color("2f7a20")]])
		for cloud in [[0.18, 0.16, 1.0], [0.62, 0.1, 0.8], [0.84, 0.24, 0.6]]:
			var at := Vector2(cloud[0], cloud[1]) * size
			for puff in [[-46, 6, 30], [-14, -8, 38], [24, 0, 32], [52, 10, 22]]:
				draw_circle(at + Vector2(puff[0], puff[1]) * cloud[2], puff[2] * cloud[2], Color(1, 1, 1, 0.22))

	func _hill(level: float, rise: float, waves: float, phase: float, stops: Array) -> void:
		var points := PackedVector2Array()
		var top := size.y
		for step in range(49):
			var x := size.x * step / 48.0
			var y := size.y * (level - rise * sin(phase + waves * PI * step / 48.0))
			points.append(Vector2(x, y))
			top = minf(top, y)
		points.append(Vector2(size.x, size.y))
		points.append(Vector2(0, size.y))
		var uvs := PackedVector2Array()
		for point in points:
			uvs.append(Vector2(point.x / size.x, (point.y - top) / (size.y - top)))
		draw_polygon(points, PackedColorArray([Color.WHITE]), uvs, Xp.ramp(stops))

# --- Desktop icon ----------------------------------------------------------------------------------

class DesktopIcon extends Control:
	signal activated
	signal selected
	var kind := ""
	var label := ""
	var chosen := false

	func _init(icon_kind: String, title: String) -> void:
		kind = icon_kind
		label = title
		custom_minimum_size = Vector2(92, 84)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_selected(on: bool) -> void:
		chosen = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			selected.emit()
			if event.double_click:
				activated.emit()
			accept_event()

	func _draw() -> void:
		var s := 44.0
		var o := Vector2((size.x - s) * 0.5, 4)
		Xp.glyph(self, kind, o, s)
		if chosen:
			draw_rect(Rect2(o, Vector2(s, s)), Color(Xp.SELECT, 0.4))
		var face := Xp.font()
		var width := face.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		if chosen:
			draw_rect(Rect2((size.x - width) * 0.5 - 3, 56, width + 6, 18), Xp.SELECT)
			draw_string(face, Vector2(0, 70), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color.WHITE)
		else:
			Xp.shadowed(self, Vector2(0, 70), label, 13, Color.WHITE, size.x, false, false, HORIZONTAL_ALIGNMENT_CENTER)
