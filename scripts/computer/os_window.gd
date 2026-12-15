extends PanelContainer
# One window on Peter's desktop: a blue frame and title bar around a beige client area. Drag it by
# the title bar, double-click the bar to maximise; the computer raises it when it is clicked.
signal close_requested
signal minimise_requested
signal raised
const Xp := preload("res://scripts/computer/xp_skin.gd")
const OsButton := preload("res://scripts/computer/os_button.gd")
const BAR_HEIGHT := 30
const EDGE := 4
var app_id := ""
var title := ""
# Apps build their content into this.
var body: MarginContainer
var bar: TitleBar
var frame: StyleBoxFlat
var buttons := {}
var active := true
var maximised := false
var restore := Rect2()
var grab := Vector2.ZERO
var dragging := false

func setup(id: String, window_title: String, window_size: Vector2) -> void:
	app_id = id
	title = window_title
	custom_minimum_size = window_size
	size = window_size
	frame = StyleBoxFlat.new()
	frame.bg_color = Xp.FRAME_ACTIVE
	frame.corner_radius_top_left = 8
	frame.corner_radius_top_right = 8
	frame.shadow_color = Color(0, 0, 0, 0.32)
	frame.shadow_size = 10
	frame.shadow_offset = Vector2(2, 4)
	add_theme_stylebox_override("panel", frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	bar = TitleBar.new(self)
	bar.gui_input.connect(_bar_input)
	column.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	row.offset_left = -76
	row.offset_right = -5
	row.alignment = BoxContainer.ALIGNMENT_END
	bar.add_child(row)
	for kind in ["minimise", "maximise", "close"]:
		var button := OsButton.new(kind)
		row.add_child(button)
		buttons[kind] = button
	buttons.minimise.pressed.connect(minimise_requested.emit)
	buttons.maximise.pressed.connect(toggle_maximise)
	buttons.close.pressed.connect(close_requested.emit)
	# The client area sits inside a thin blue border on three sides.
	var edge := MarginContainer.new()
	edge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, EDGE)
	column.add_child(edge)
	var client := PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Xp.CLIENT
	client.add_theme_stylebox_override("panel", paper)
	edge.add_child(client)
	body = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 14)
	client.add_child(body)

func set_active(on: bool) -> void:
	active = on
	frame.bg_color = Xp.FRAME_ACTIVE if on else Xp.FRAME_IDLE
	bar.queue_redraw()

func raise() -> void:
	move_to_front()
	raised.emit()

func toggle_maximise() -> void:
	if maximised:
		custom_minimum_size = restore.size
		size = restore.size
		position = restore.position
	else:
		restore = Rect2(position, size)
		var area := get_parent_area_size()
		position = Vector2.ZERO
		custom_minimum_size = area
		size = area
	maximised = not maximised
	buttons.maximise.set_alt(maximised)
	raise()

# The pointer positions are desktop pixels, so the window follows it exactly even on curved glass.
func _bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.double_click:
			dragging = false
			toggle_maximise()
		elif event.pressed:
			dragging = not maximised
			grab = event.global_position - position
		else:
			dragging = false
	elif event is InputEventMouseMotion and dragging:
		position = event.global_position - grab
		_keep_on_screen()

# The title bar never leaves the screen, so a window can always be dragged back.
func _keep_on_screen() -> void:
	var area := get_parent_area_size()
	position.x = clampf(position.x, 80.0 - size.x, area.x - 80.0)
	position.y = clampf(position.y, 0.0, area.y - BAR_HEIGHT)

class TitleBar extends Control:
	var window

	func _init(owner_window) -> void:
		window = owner_window
		custom_minimum_size.y = BAR_HEIGHT
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		Xp.fill(self, rect, Xp.TITLE_ACTIVE if window.active else Xp.TITLE_IDLE, Vector4(8, 8, 0, 0))
		draw_line(Vector2(8, 1), Vector2(size.x - 8, 1), Color(1, 1, 1, 0.35), 1.0)
		Xp.glyph(self, window.app_id, Vector2(7, 7), 16)
		var ink := Color.WHITE if window.active else Color(1, 1, 1, 0.85)
		Xp.shadowed(self, Vector2(29, 20), window.title, 14, ink, size.x - 110, true)
