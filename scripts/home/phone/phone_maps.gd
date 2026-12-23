extends Control
# Bản đồ: the phone's navigation app, drawn on the town's road graph (scripts/town/road_graph.gd).
#
# Four views, chosen by the tabs on top:
#   Dẫn đường  the fastest route to the chosen place at the chosen hour, with the time it takes.
#              Roads are tinted by how slow they are at that hour; rush hour changes the route.
#   Thuật toán the search itself, replayed step by step: the nodes Dijkstra (or A*) settles light
#              up from cool to warm as the wave spreads, the edges it tries flash, then the route.
#   So sánh    Dijkstra and A* on the same trip, stacked and played together.
#   Điều phối  during a delivery shift: in what order to drop the parcels left. The best order
#              (Held-Karp, route_planner.gd) against always riding to the nearest one, redone from
#              where the player stands every time the app is shown.
# The phone is only ever in hand while standing still, so the route is worked out when the app is
# shown, not while riding. Docked in the corner (home_phone.gd dock), the app is
# "live" instead: only the map, following the player along the route the town guides, and in big
# letters the time left, the next turn and the place.
const Kit := preload("res://scripts/home/phone/phone_kit.gd")
const Planner := preload("res://scripts/town/route_planner.gd")
const BRAND := Color(0.16, 0.45, 0.95)
const PAGE := Color(0.94, 0.95, 0.93)
const MAP_BACKDROP := Color(0.89, 0.91, 0.87)
const TOP_SPACE := 54
const TABS_Y := 88.0
const MAP_RECT := Rect2(12, 126, 376, 380)
const PANEL_RECT := Rect2(12, 516, 376, 292)
const MODES := [["nav", "Dẫn đường"], ["replay", "Thuật toán"], ["compare", "So sánh"], ["dispatch", "Điều phối"]]
# Departure hours to try: the town clock, a calm hour, and the morning and evening rush.
const TIMES := [["Bây giờ", -1.0], ["10:00", 600.0], ["07:40", 460.0], ["17:30", 1050.0]]
const BEST_COLOUR := Color(0.16, 0.45, 0.95)
const GREEDY_COLOUR := Color(0.95, 0.45, 0.08)
const SHOWS := [["best", "Tốt nhất"], ["greedy", "Gần nhất"], ["both", "Cả hai"]]
const EVENTS_PER_SECOND := 8.0
# How far the live map reaches from the player (metres), standing and at full speed.
const LIVE_NEAR := 30.0
const LIVE_FAR := 55.0
const LIVE_RECT := Rect2(0, 56, 400, 584)
# The live map is seen small: its marks are drawn this much bigger.
const LIVE_MARKS := 2.0
const SPEEDS := [1.0, 2.0, 4.0]
const CAPTIONS := {
	"dijkstra": "Dijkstra lan ra như sóng từ điểm xuất phát: luôn chốt giao lộ có thời gian tới nhỏ nhất, nên mọi hướng đều được xét cho tới khi chạm đích.",
	"astar": "A* cộng thêm một ước lượng (đường thẳng tới đích ÷ tốc độ tối đa), nên đi về phía đích trước và xét ít giao lộ hơn, mà vẫn ra đúng đường nhanh nhất.",
}
var world: Node3D
var graph: RefCounted
var plan: RefCounted
var mode := "nav"
var algo := "dijkstra"
var destination := -1
var destination_label := ""
var time_override := -1.0
var start_node := -1
var nav := {}
var free := {}
var traces := {}
var cursor := 0.0
var playing := true
var speed_index := 0
var bounds_all := Rect2()
var map_a: MapView
var map_b: MapView
var tab_buttons := {}
var nav_box: VBoxContainer
var algo_row: HBoxContainer
var controls: VBoxContainer
var info_box: VBoxContainer
var eta_label: Label
var detail_label: Label
var note_label: Label
var time_buttons: Array[Button] = []
var algo_buttons := {}
var play_button: Button
var speed_buttons: Array[Button] = []
var slider: HSlider
var stats_label: Label
var caption_label: Label
var place_buttons := {}
var place_grid: GridContainer
var order_grid: GridContainer
var dispatch_box: VBoxContainer
var dispatch_best: Label
var dispatch_greedy: Label
var dispatch_note: Label
var dispatch_go: Button
var show_buttons := {}
var show_plan := "both"
# The shift's parcels still to deliver, planned from where the player stands:
# {rem: indices into orders, stops: graph nodes (0 = player), best, greedy: {order, seconds},
#  best_lines, greedy_lines: one polyline per leg}. Empty when there is nothing to plan.
var dispatch := {}
# The parcels of a delivery shift: {label, node, done}. While there are any, they replace the place list.
var orders: Array = []
signal order_chosen(index: int)
# The player tapped a place to be guided to (the town then draws the way in the world), or stopped it.
signal destination_picked(node: int, label: String)
signal guidance_stopped
var guiding := false
var stop_button: Button
var live := false
var map_live: MapView
var live_box: VBoxContainer
var live_eta: Label
var live_turn: Label
var live_place: Label

# One map on the screen: a world-space window that glides to where the app wants it.
class MapView extends Control:
	var app: Control
	var kind := "route"
	var view := Rect2(0, 0, 100, 100)

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var wanted: Rect2 = app.view_for(self)
		var k := 1.0 - exp(-6.0 * delta)
		view = Rect2(view.position.lerp(wanted.position, k), view.size.lerp(wanted.size, k))
		queue_redraw()

	func scale_factor() -> float:
		return minf(size.x / view.size.x, size.y / view.size.y)

	func to_screen(p: Vector2) -> Vector2:
		return size * 0.5 + (p - view.get_center()) * scale_factor()

	func _draw() -> void:
		app.paint(self)

func build(town: Node3D) -> void:
	world = town
	graph = town.road_graph
	plan = town.plan
	bounds_all = _bounds_of_roads()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := Panel.new()
	paper.add_theme_stylebox_override("panel", Kit.box(PAGE))
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paper)
	var title := Kit.text("Bản đồ", 26, Kit.INK, self, true)
	title.position = Vector2(20, TOP_SPACE - 2)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(12, TABS_Y)
	tabs.size = Vector2(376, 30)
	tabs.add_theme_constant_override("separation", 6)
	add_child(tabs)
	for entry in MODES:
		var tab := _button(entry[1], tabs, set_mode.bind(entry[0]))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_buttons[entry[0]] = tab
	map_a = _map("route")
	map_b = _map("astar")
	_build_panel()
	_build_live()
	set_mode("nav")
	visibility_changed.connect(_on_visibility)

func _map(kind: String) -> MapView:
	var view := MapView.new()
	view.app = self
	view.kind = kind
	view.position = MAP_RECT.position
	view.size = MAP_RECT.size
	view.view = bounds_all
	add_child(view)
	return view

func _bounds_of_roads() -> Rect2:
	var box := Rect2(plan.roads[0].path[0], Vector2.ZERO)
	for road in plan.roads:
		for p in road.path:
			box = box.expand(p)
	# The school's gate and the front of its grounds.
	box = box.expand(SCHOOL_GROUNDS.position + Vector2(30, 70))
	return box.grow(30.0)

# ---- docked in the corner -------------------------------------------------------------------

func _build_live() -> void:
	map_live = _map("live")
	map_live.position = LIVE_RECT.position
	map_live.size = LIVE_RECT.size
	map_live.hide()
	live_box = VBoxContainer.new()
	live_box.position = Vector2(20, LIVE_RECT.end.y + 6)
	live_box.size = Vector2(360, 0)
	live_box.add_theme_constant_override("separation", 0)
	add_child(live_box)
	live_eta = Kit.text("", 42, Kit.INK, live_box, true)
	live_turn = Kit.wrapped("", 30, BRAND, live_box, 360, true)
	live_place = Kit.wrapped("", 22, Kit.GREY, live_box, 360)
	live_box.hide()

func set_live(on: bool) -> void:
	live = on
	map_live.visible = on
	live_box.visible = on
	for child in get_children():
		if child is Control and not child in [map_live, live_box] and child != get_child(0):
			child.visible = not on
	if on:
		# Opens on the player, not gliding in from where it was last seen.
		map_live.view = view_for(map_live)
		_refresh_live()
	else:
		_refresh()

func _refresh_live() -> void:
	var guide: Node = world.guide
	if not guide.active():
		return
	if guide.arrived:
		live_eta.text = "Đã tới nơi"
		live_turn.text = "Tìm người nhận trước cửa" if world.job.active and world.tracked == "job" else ""
	else:
		live_eta.text = "%s · %d m" % [_duration(guide.route.seconds), int(guide.route.length)]
		live_turn.text = guide.say_next()
	live_turn.visible = live_turn.text != ""
	live_place.text = "Tới " + guide.label + ("" if guide.detail == "" else " · " + guide.detail)

# ---- panel ----------------------------------------------------------------------------------

func _button(label: String, parent: Node, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	button.custom_minimum_size = Vector2(0, 30)
	button.pressed.connect(action)
	parent.add_child(button)
	_paint_button(button, false)
	return button

func _paint_button(button: Button, on: bool) -> void:
	var fill := BRAND if on else Color.WHITE
	var ink := Color.WHITE if on else Kit.INK
	for state in ["normal", "hover", "pressed"]:
		var style := Kit.box(fill.darkened(0.08) if state == "pressed" else fill, 9, 1, Color(0.80, 0.81, 0.84) if not on else BRAND)
		style.content_margin_left = 8
		style.content_margin_right = 8
		button.add_theme_stylebox_override(state, style)
	for colour in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(colour, ink)

func _build_panel() -> void:
	var panel := VBoxContainer.new()
	panel.position = PANEL_RECT.position
	panel.size = PANEL_RECT.size
	panel.add_theme_constant_override("separation", 6)
	add_child(panel)
	nav_box = VBoxContainer.new()
	nav_box.add_theme_constant_override("separation", 4)
	panel.add_child(nav_box)
	eta_label = Kit.text("", 24, Kit.INK, nav_box, true)
	detail_label = Kit.wrapped("", 12, Kit.GREY, nav_box, 376)
	note_label = Kit.wrapped("", 12, Color(0.80, 0.38, 0.10), nav_box, 376, true)
	var when := HBoxContainer.new()
	when.add_theme_constant_override("separation", 5)
	nav_box.add_child(when)
	var when_label := Kit.text("Xuất phát", 12, Kit.GREY, when)
	when_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for entry in TIMES:
		var button := _button(entry[0], when, set_time.bind(entry[1]))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		time_buttons.append(button)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	nav_box.add_child(grid)
	place_grid = grid
	order_grid = GridContainer.new()
	order_grid.columns = 2
	order_grid.add_theme_constant_override("h_separation", 5)
	order_grid.add_theme_constant_override("v_separation", 5)
	nav_box.add_child(order_grid)
	refresh_places()
	# Over the corner of the map, so the list below keeps its room.
	stop_button = _button("✕ Dừng dẫn đường", self, func(): guidance_stopped.emit())
	stop_button.position = Vector2(MAP_RECT.end.x - 150, MAP_RECT.position.y + 8)
	stop_button.size = Vector2(142, 28)
	stop_button.visible = false
	_build_dispatch(panel)
	algo_row = HBoxContainer.new()
	algo_row.add_theme_constant_override("separation", 6)
	panel.add_child(algo_row)
	for entry in [["dijkstra", "Dijkstra"], ["astar", "A*"]]:
		var button := _button(entry[1], algo_row, set_algo.bind(entry[0]))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		algo_buttons[entry[0]] = button
	controls = VBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	panel.add_child(controls)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	controls.add_child(row)
	play_button = _button("⏸ Dừng", row, toggle_play)
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var again := _button("↺ Chạy lại", row, restart)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(SPEEDS.size()):
		var button := _button("×%d" % int(SPEEDS[i]), row, set_speed.bind(i))
		speed_buttons.append(button)
	slider = HSlider.new()
	slider.step = 1.0
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(_scrubbed)
	controls.add_child(slider)
	info_box = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 4)
	panel.add_child(info_box)
	stats_label = Kit.wrapped("", 13, Kit.INK, info_box, 376, true)
	caption_label = Kit.wrapped("", 12, Kit.GREY, info_box, 376)

func _build_dispatch(panel: VBoxContainer) -> void:
	dispatch_box = VBoxContainer.new()
	dispatch_box.add_theme_constant_override("separation", 6)
	panel.add_child(dispatch_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	dispatch_box.add_child(row)
	for entry in SHOWS:
		var button := _button(entry[1], row, set_show_plan.bind(entry[0]))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		show_buttons[entry[0]] = button
	dispatch_best = Kit.wrapped("", 13, BEST_COLOUR.darkened(0.15), dispatch_box, 376, true)
	dispatch_greedy = Kit.wrapped("", 13, GREEDY_COLOUR.darkened(0.2), dispatch_box, 376, true)
	dispatch_note = Kit.wrapped("", 12, Kit.GREY, dispatch_box, 376)
	dispatch_go = _button("Đi theo thứ tự tốt nhất", dispatch_box, _follow_best)
	dispatch_go.custom_minimum_size = Vector2(0, 34)

# The list of places to pick from: every place the player has heard of (the town reveals more as the day goes).
func refresh_places() -> void:
	if place_grid == null:
		return
	for child in place_grid.get_children():
		child.queue_free()
	place_buttons = {}
	for place in plan.places:
		if place.get("hidden", false):
			continue
		var label: String = place.label if place.label != "" else String(place.id)
		var button := _button(label, place_grid, _pick_place.bind(String(place.id)))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.custom_minimum_size = Vector2(118, 30)
		place_buttons[String(place.id)] = button
	# The school is not one of the town's lots, but it is where everyone goes: its gate.
	var school := _button(SCHOOL_LABEL, place_grid, _pick_school)
	school.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	school.clip_text = true
	school.custom_minimum_size = Vector2(118, 30)
	place_buttons["school"] = school
	if destination >= 0:
		_refresh()

# Choosing a place both plans the trip on this map and asks the town to guide the player there.
func _pick_place(id: String) -> void:
	set_destination_place(id)
	if destination >= 0:
		destination_picked.emit(destination, destination_label)

func _pick_school() -> void:
	set_destination(graph.stop_near(SCHOOL_GATE, "Đường Đồng Muối"), SCHOOL_LABEL)
	if destination >= 0:
		destination_picked.emit(destination, destination_label)

func set_guiding(on: bool) -> void:
	guiding = on
	_refresh()

# ---- state changes --------------------------------------------------------------------------

func _on_visibility() -> void:
	if visible and graph != null:
		recompute()
		restart()

func set_mode(new_mode: String) -> void:
	mode = new_mode
	for key in tab_buttons:
		_paint_button(tab_buttons[key], key == mode)
	restart()
	_refresh()

func set_show_plan(kind: String) -> void:
	show_plan = kind
	_refresh()

# Heads for the first parcel of the best order.
func _follow_best() -> void:
	if dispatch.is_empty():
		return
	_choose_order(dispatch.rem[dispatch.best.order[0] - 1])
	set_mode("nav")

func set_algo(kind: String) -> void:
	algo = kind
	restart()
	_refresh()

func set_time(minute: float) -> void:
	time_override = minute
	recompute()
	restart()

func set_destination_place(id: String) -> void:
	var place: Dictionary = {}
	for candidate in plan.places:
		if String(candidate.id) == id:
			place = candidate
	set_destination(graph.place_node(id), place.label if place.label != "" else id)

func set_destination(node: int, label: String) -> void:
	destination = node
	destination_label = label
	recompute()
	restart()

# Parcels to deliver, with the one being headed for; an empty list ends the shift's view.
func set_orders(list: Array, chosen: int) -> void:
	orders = list
	for child in order_grid.get_children():
		child.queue_free()
	for i in range(list.size()):
		var order: Dictionary = list[i]
		var button := _button("%d · %s%s" % [i + 1, "✓ " if order.done else "", order.label], order_grid, _choose_order.bind(i))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.disabled = order.done
		_paint_button(button, i == chosen)
	if chosen >= 0 and chosen < list.size():
		set_destination(list[chosen].node, list[chosen].label)
	elif list.is_empty():
		set_destination(-1, "")
	else:
		_refresh()

func _choose_order(index: int) -> void:
	order_chosen.emit(index)
	set_destination(orders[index].node, orders[index].label)
	for i in range(order_grid.get_child_count()):
		_paint_button(order_grid.get_child(i), i == index)

func set_speed(index: int) -> void:
	speed_index = index
	_refresh()

func toggle_play() -> void:
	if cursor >= _total_events():
		restart()
		return
	playing = not playing
	_refresh()

func restart() -> void:
	cursor = 0.0
	playing = true
	_refresh()

func _scrubbed(value: float) -> void:
	cursor = value
	playing = false
	_refresh()

# The departure minute the plan is made for.
func minute() -> float:
	return time_override if time_override >= 0.0 else float(world.minutes)

func _player_xz() -> Vector2:
	var at: Vector3 = world.player.global_position
	return Vector2(at.x, at.z)

# Works out every route the views need from where the player stands now.
func recompute() -> void:
	if graph == null:
		return
	start_node = graph.set_here(_player_xz())
	nav = {}
	free = {}
	traces = {}
	if destination >= 0 and destination != start_node:
		var at := minute()
		nav = graph.route(start_node, destination, at, true)
		free = graph.route(start_node, destination)
		traces = {"dijkstra": graph.route(start_node, destination, at, false, true), "astar": graph.route(start_node, destination, at, true, true)}
	_plan_dispatch()
	_refresh()

# Best and nearest-first order over the parcels left, riding from where the player is now.
func _plan_dispatch() -> void:
	dispatch = {}
	var rem: Array = []
	for i in range(orders.size()):
		if not orders[i].done:
			rem.append(i)
	if rem.is_empty() or start_node < 0:
		return
	var stops := PackedInt32Array([start_node])
	for i in rem:
		stops.append(orders[i].node)
	var at := minute()
	var matrix: PackedFloat32Array = graph.cost_matrix(stops, at)
	var best: Dictionary = Planner.best_path(matrix, stops.size())
	var greedy: Dictionary = Planner.greedy_path(matrix, stops.size())
	dispatch = {"rem": rem, "stops": stops, "best": best, "greedy": greedy,
		"best_lines": _legs(stops, best.order, at), "greedy_lines": _legs(stops, greedy.order, at)}

func _legs(stops: PackedInt32Array, order: PackedInt32Array, at: float) -> Array:
	var lines: Array = []
	var from := 0
	for stop in order:
		var line := PackedVector2Array()
		if stops[from] != stops[stop]:
			var leg: Dictionary = graph.route(stops[from], stops[stop], at, true)
			if leg.found:
				line = leg.polyline
		lines.append(line)
		from = stop
	return lines

func _total_events() -> int:
	if traces.is_empty():
		return 0
	if mode == "compare":
		return maxi(traces.dijkstra.events.size(), traces.astar.events.size())
	return traces[algo].events.size()

func _process(delta: float) -> void:
	if live:
		_refresh_live()
		return
	if not is_visible_in_tree() or traces.is_empty() or mode == "nav" or mode == "dispatch":
		return
	if playing:
		cursor = minf(cursor + delta * EVENTS_PER_SECOND * SPEEDS[speed_index], float(_total_events()))
		if cursor >= _total_events():
			playing = false
		_refresh_controls()

# ---- text and layout ------------------------------------------------------------------------

func _refresh() -> void:
	if live:
		return
	nav_box.visible = mode == "nav"
	if stop_button != null:
		stop_button.visible = guiding and mode == "nav"
	dispatch_box.visible = mode == "dispatch"
	place_grid.visible = orders.is_empty()
	order_grid.visible = not orders.is_empty()
	algo_row.visible = mode == "replay"
	controls.visible = mode == "replay" or mode == "compare"
	info_box.visible = mode == "replay" or mode == "compare"
	map_b.visible = mode == "compare"
	map_a.kind = "route" if mode == "nav" else ("dispatch" if mode == "dispatch" else ("dijkstra" if mode == "compare" else algo))
	map_a.position = MAP_RECT.position
	map_a.size = MAP_RECT.size if mode != "compare" else Vector2(MAP_RECT.size.x, 186)
	map_b.position = MAP_RECT.position + Vector2(0, 194)
	map_b.size = Vector2(MAP_RECT.size.x, 186)
	for key in algo_buttons:
		_paint_button(algo_buttons[key], key == algo)
	for i in range(TIMES.size()):
		_paint_button(time_buttons[i], is_equal_approx(TIMES[i][1], time_override))
	for key in place_buttons:
		_paint_button(place_buttons[key], destination >= 0 and graph.place_node(key) == destination)
	for i in range(speed_buttons.size()):
		_paint_button(speed_buttons[i], i == speed_index)
	for key in show_buttons:
		_paint_button(show_buttons[key], key == show_plan)
	_refresh_nav_text()
	_refresh_dispatch_text()
	_refresh_controls()

func _refresh_nav_text() -> void:
	var clock := "%02d:%02d" % [int(minute()) / 60, int(minute()) % 60]
	if destination < 0:
		eta_label.text = "Chọn nơi cần đến"
		detail_label.text = "Chạm một địa điểm bên dưới. Giờ xuất phát: %s." % clock
		note_label.text = ""
		return
	if nav.is_empty():
		eta_label.text = "Bạn đang ở đây"
		detail_label.text = destination_label
		note_label.text = ""
		return
	if not nav.found:
		eta_label.text = "Không có đường"
		detail_label.text = destination_label
		note_label.text = ""
		return
	eta_label.text = "%s · %d m" % [_duration(nav.seconds), int(nav.length)]
	detail_label.text = "Tới %s lúc %s qua %s" % [destination_label, clock, _road_names(nav.edges)]
	var free_here: float = graph.path_seconds(free.edges, minute())
	if nav.nodes == free.nodes:
		if nav.seconds > free.seconds * 1.03:
			note_label.text = "Giờ cao điểm: chậm thêm %d giây (+%d%%), nhưng đây vẫn là đường nhanh nhất." % [int(nav.seconds - free.seconds), int(100.0 * (nav.seconds / free.seconds - 1.0))]
		else:
			note_label.text = "Đường thông thoáng."
	else:
		note_label.text = "Giờ cao điểm: đổi sang đường khác, nhanh hơn %d giây so với đi đường thường (%s)." % [int(free_here - nav.seconds), _road_names(free.edges)]

func _stop_names(order: PackedInt32Array) -> String:
	var names := PackedStringArray()
	for stop in order:
		names.append(orders[dispatch.rem[stop - 1]].label)
	return " → ".join(names)

func _refresh_dispatch_text() -> void:
	if dispatch_box == null:
		return
	dispatch_best.visible = false
	dispatch_greedy.visible = false
	dispatch_go.visible = false
	if dispatch.is_empty():
		dispatch_note.text = "Nhận ca giao hàng của Ship Siêu Siêu Tốc để có nhiều kiện cần xếp thứ tự giao. Tab này tính thứ tự giao nhanh nhất từ chỗ bạn đứng."
		return
	var best: Dictionary = dispatch.best
	var greedy: Dictionary = dispatch.greedy
	var count: int = dispatch.rem.size()
	dispatch_best.visible = show_plan != "greedy"
	dispatch_greedy.visible = show_plan != "best"
	dispatch_go.visible = true
	dispatch_best.text = "Tốt nhất · %s\n%s" % [_duration(best.seconds), _stop_names(best.order)]
	var gap: float = greedy.seconds - best.seconds
	var verdict := "bằng thứ tự tốt nhất" if gap < 0.5 else "chậm hơn %s" % _duration(gap)
	dispatch_greedy.text = "Luôn đi nơi gần nhất · %s (%s)\n%s" % [_duration(greedy.seconds), verdict, _stop_names(greedy.order)]
	var factorial := 1
	for i in range(2, count + 1):
		factorial *= i
	dispatch_note.text = "Held-Karp ghi nhớ đường đi ngắn nhất tới từng tập kiện: %d trạng thái (2^%d × %d) thay vì thử %d thứ tự, và không bỏ sót như cách chỉ nhìn một bước. Tính lại mỗi khi bạn mở app, từ chỗ đang đứng." % [(1 << count) * count, count, count, factorial]

func _refresh_controls() -> void:
	if play_button == null:
		return
	var total := _total_events()
	play_button.text = "▶ Chạy" if not playing else "⏸ Dừng"
	if cursor >= total and total > 0:
		play_button.text = "↺ Xem lại"
	slider.max_value = maxf(total, 1)
	slider.set_value_no_signal(cursor)
	if traces.is_empty():
		stats_label.text = "Chọn một địa điểm ở tab Dẫn đường trước."
		caption_label.text = ""
		return
	if mode == "compare":
		var d := _counts(traces.dijkstra, cursor)
		var a := _counts(traces.astar, cursor)
		var done_d: Dictionary = traces.dijkstra
		var done_a: Dictionary = traces.astar
		stats_label.text = "Dijkstra: chốt %d, thử %d   |   A*: chốt %d, thử %d" % [d.settled, d.relaxed, a.settled, a.relaxed]
		caption_label.text = "Cùng một lộ trình %s. Cuối cùng Dijkstra chốt %d giao lộ, A* chỉ %d (%d%%), và cả hai ra đúng đường nhanh nhất." % [_duration(done_d.seconds), done_d.settled, done_a.settled, int(100.0 * done_a.settled / maxf(done_d.settled, 1))]
	else:
		var c := _counts(traces[algo], cursor)
		stats_label.text = "Đã chốt %d giao lộ · đã thử %d đoạn đường" % [c.settled, c.relaxed]
		caption_label.text = CAPTIONS[algo]

func _counts(result: Dictionary, at: float) -> Dictionary:
	var settled := 0
	var relaxed := 0
	for i in range(mini(int(at), result.events.size())):
		if result.events[i].kind == "settle":
			settled += 1
		else:
			relaxed += 1
	return {"settled": settled, "relaxed": relaxed}

func _duration(seconds: float) -> String:
	if seconds < 90.0:
		return "%d giây" % int(round(seconds))
	return "%d:%02d phút" % [int(seconds) / 60, int(seconds) % 60]

func _road_names(edges: Array) -> String:
	var names := PackedStringArray()
	for edge in edges:
		var road_name: String = plan.roads[edge.road].name
		if names.is_empty() or names[names.size() - 1] != road_name:
			names.append(road_name)
	return " → ".join(names)

# ---- drawing --------------------------------------------------------------------------------

# The part of the world a map should show right now.
func view_for(map: MapView) -> Rect2:
	var box := bounds_all
	if map.kind == "live":
		# Further off when he rides fast, and leaning the way he goes.
		var pace: float = clampf(absf(world.player.speed) / world.player.TOP_SPEED, 0.0, 1.0) if world.player.riding() else 0.0
		var reach := lerpf(LIVE_NEAR, LIVE_FAR, pace)
		box = Rect2(_player_xz() + _facing() * reach * 0.35, Vector2.ZERO).grow(reach)
	elif map.kind == "route" and not nav.is_empty() and nav.found:
		box = Rect2(_player_xz(), Vector2.ZERO)
		for p in nav.polyline:
			box = box.expand(p)
		box = box.grow(40.0)
	elif map.kind == "dispatch" and not dispatch.is_empty():
		box = Rect2(_player_xz(), Vector2.ZERO)
		for node in dispatch.stops:
			box = box.expand(graph.positions[node])
		box = box.grow(45.0)
	elif map.kind != "route" and map.kind != "dispatch" and not traces.is_empty():
		var result: Dictionary = traces[map.kind]
		box = Rect2(graph.positions[result.from], Vector2.ZERO)
		for step in traces.dijkstra.events:
			box = box.expand(graph.positions[step.node if step.kind == "settle" else step.to])
		box = box.grow(36.0)
	var wide := map.size.x / map.size.y
	if box.size.x / box.size.y < wide:
		var width := box.size.y * wide
		box = Rect2(box.get_center() - Vector2(width, box.size.y) * 0.5, Vector2(width, box.size.y))
	else:
		var height := box.size.x / wide
		box = Rect2(box.get_center() - Vector2(box.size.x, height) * 0.5, Vector2(box.size.x, height))
	return box

func _slowness(kind: String) -> Color:
	var factor: float = graph.congestion(kind, minute())
	if factor >= 0.99:
		return Color(0.99, 0.99, 0.97)
	var heat := clampf((1.0 - factor) / 0.6, 0.0, 1.0)
	return Color(1.0, 0.80, 0.34).lerp(Color(0.90, 0.22, 0.18), heat)

# Trường THPT NEH east of the salt road's end (town_builder.gd _school): its grounds and name.
const SCHOOL_GATE := Vector2(254, 26)
const SCHOOL_GROUNDS := Rect2(262, -45, 78, 140)
const SCHOOL_LABEL := "Trường THPT NEH"

func _paint_school(map: MapView) -> void:
	var corner: Vector2 = map.to_screen(SCHOOL_GROUNDS.position)
	var far: Vector2 = map.to_screen(SCHOOL_GROUNDS.end)
	var box := Rect2(corner, far - corner).abs()
	map.draw_rect(box, Color(0.80, 0.88, 0.76))
	map.draw_rect(box, Color(0.52, 0.62, 0.50), false, 1.5)
	var gate: Vector2 = map.to_screen(Vector2(262, 26))
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(SCHOOL_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var at := gate + Vector2(6, -6)
	if at.x + width > map.size.x - 4:
		at.x = gate.x - width - 6
	map.draw_circle(gate, 4.5, Color.WHITE)
	map.draw_circle(gate, 3.2, Color(0.16, 0.36, 0.6))
	map.draw_string_outline(font, at, SCHOOL_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(1, 1, 1, 0.92))
	map.draw_string(font, at, SCHOOL_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.16, 0.36, 0.6))

# Which way the player faces, on the map.
func _facing() -> Vector2:
	return Vector2.UP.rotated(-(world.player.heading if world.player.riding() else world.player.look_yaw))

func paint(map: MapView) -> void:
	var s := map.scale_factor()
	map.draw_rect(Rect2(Vector2.ZERO, map.size), MAP_BACKDROP)
	_paint_school(map)
	for road in plan.roads:
		var line := PackedVector2Array()
		for p in road.path:
			line.append(map.to_screen(p))
		var width := maxf(2.4, road.width * 0.5 * s)
		map.draw_polyline(line, Color(0.66, 0.68, 0.64), width + 2.2, true)
	for road in plan.roads:
		var line := PackedVector2Array()
		for p in road.path:
			line.append(map.to_screen(p))
		var width := maxf(2.4, road.width * 0.5 * s)
		map.draw_polyline(line, _slowness(road.kind), width, true)
	if s > 0.8:
		_street_names(map, s, 22 if map.kind == "live" else 10)
	if map.kind == "live":
		_paint_live(map)
		return
	if map.kind == "route":
		_paint_route(map, s)
	elif map.kind == "dispatch":
		_paint_dispatch(map)
	elif traces.has(map.kind):
		_paint_search(map, s, traces[map.kind])
	if destination >= 0 and destination != start_node and map.kind != "dispatch":
		_pin(map, graph.positions[destination], Color(0.90, 0.22, 0.18))
	if start_node >= 0:
		_you(map, _player_xz())
	if map.kind != "route" and map.kind != "dispatch" and traces.has(map.kind):
		var c := _counts(traces[map.kind], cursor)
		var label := "%s · chốt %d · thử %d" % ["A*" if map.kind == "astar" else "Dijkstra", c.settled, c.relaxed]
		var font := ThemeDB.fallback_font
		map.draw_rect(Rect2(6, 6, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12, 22), Color(1, 1, 1, 0.85))
		map.draw_string(font, Vector2(12, 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Kit.INK)
	map.draw_rect(Rect2(Vector2.ZERO, map.size), Color(0.72, 0.74, 0.72), false, 2.0)

func _street_names(map: MapView, s: float, size_px := 10) -> void:
	var font := ThemeDB.fallback_font
	for road in plan.roads:
		if road.kind == "alley" or road.kind == "country":
			continue
		var mid: Vector2 = map.to_screen(road.path[road.path.size() / 2])
		if mid.x < 10 or mid.y < 10 or mid.x > map.size.x - 90 or mid.y > map.size.y - 10:
			continue
		if road.length * s < 90.0:
			continue
		map.draw_string_outline(font, mid + Vector2(-3.0 * size_px, -0.6 * size_px), road.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, maxi(3, size_px / 4), Color(1, 1, 1, 0.9))
		map.draw_string(font, mid + Vector2(-3.0 * size_px, -0.6 * size_px), road.name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(0.30, 0.32, 0.30))

func _screen_line(map: MapView, points: PackedVector2Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p in points:
		line.append(map.to_screen(p))
	return line

func _paint_live(map: MapView) -> void:
	var line := _screen_line(map, world.guide.ahead())
	if line.size() > 1:
		map.draw_polyline(line, Color.WHITE, 9.0 * LIVE_MARKS, true)
		map.draw_polyline(line, BRAND, 5.5 * LIVE_MARKS, true)
	for order in orders:
		if not order.done:
			var at := map.to_screen(graph.positions[order.node])
			map.draw_circle(at, 6.0 * LIVE_MARKS, Color.WHITE)
			map.draw_circle(at, 4.5 * LIVE_MARKS, GREEDY_COLOUR)
	if not world.hud.targets.is_empty():
		var goal: Vector3 = world.hud.targets[0].position
		# Held at the edge of the map while the place is further off.
		var spot := map.to_screen(Vector2(goal.x, goal.z)).clamp(Vector2(20, 46), map.size - Vector2(20, 10))
		_bigger(map, spot)
		_pin(map, map.view.get_center() + (spot - map.size * 0.5) / map.scale_factor(), Color(0.90, 0.22, 0.18))
	# The dot is the app's own; the wedge says which way he faces, as the map keeps north up.
	var me := map.to_screen(_player_xz())
	var way := _facing()
	var side := Vector2(-way.y, way.x)
	_bigger(map, me)
	map.draw_colored_polygon(PackedVector2Array([me + way * 19.0, me + way * 7.0 + side * 8.0, me + way * 7.0 - side * 8.0]), BRAND)
	_you(map, _player_xz())
	map.draw_set_transform(Vector2.ZERO)

# What is drawn next at `at` comes out LIVE_MARKS times as big.
func _bigger(map: MapView, at: Vector2) -> void:
	map.draw_set_transform(at * (1.0 - LIVE_MARKS), 0.0, Vector2.ONE * LIVE_MARKS)

func _paint_route(map: MapView, s: float) -> void:
	if nav.is_empty() or not nav.found:
		return
	if nav.nodes != free.nodes:
		_dashed(map, _screen_line(map, free.polyline), Color(0.45, 0.47, 0.50))
	map.draw_polyline(_screen_line(map, nav.polyline), Color.WHITE, 9.0, true)
	map.draw_polyline(_screen_line(map, nav.polyline), BRAND, 5.5, true)

# Both orders over the parcels left: nearest-first dashed in orange, the best one solid in blue on top,
# every parcel numbered by the position it is visited in.
func _paint_dispatch(map: MapView) -> void:
	if dispatch.is_empty():
		return
	if show_plan != "greedy":
		for line in dispatch.best_lines:
			map.draw_polyline(_screen_line(map, line), Color.WHITE, 9.0, true)
			map.draw_polyline(_screen_line(map, line), BEST_COLOUR, 5.5, true)
	if show_plan != "best":
		for line in dispatch.greedy_lines:
			_dashed(map, _screen_line(map, line), GREEDY_COLOUR)
	var font := ThemeDB.fallback_font
	for k in range(1, dispatch.stops.size()):
		var at: Vector2 = map.to_screen(graph.positions[dispatch.stops[k]])
		var label: String = orders[dispatch.rem[k - 1]].label
		var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var text_at := at + Vector2(-text_width - 12 if at.x + text_width + 16 > map.size.x else 12, -10)
		map.draw_string_outline(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(1, 1, 1, 0.92))
		map.draw_string(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.20, 0.22, 0.20))
		if show_plan != "best":
			_badge(map, at + Vector2(9, 9), dispatch.greedy.order.find(k) + 1, GREEDY_COLOUR, 8.5)
		if show_plan != "greedy":
			_badge(map, at, dispatch.best.order.find(k) + 1, BEST_COLOUR, 10.5)

func _badge(map: MapView, at: Vector2, number: int, colour: Color, radius: float) -> void:
	map.draw_circle(at, radius + 1.8, Color.WHITE)
	map.draw_circle(at, radius, colour)
	var font := ThemeDB.fallback_font
	var text := str(number)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	map.draw_string(font, at + Vector2(-width * 0.5, 4.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

func _dashed(map: MapView, line: PackedVector2Array, colour: Color) -> void:
	for i in range(0, line.size() - 1, 2):
		map.draw_line(line[i], line[i + 1], colour, 3.0, true)

# The search so far: events up to the cursor, nodes warming from teal to amber as they are settled.
func _paint_search(map: MapView, s: float, result: Dictionary) -> void:
	var shown := mini(int(cursor), result.events.size())
	var latest: float = 1.0
	for event in result.events:
		if event.kind == "settle":
			latest = maxf(latest, event.cost)
	var settled := {}
	var frontier := {}
	for i in range(shown):
		var event: Dictionary = result.events[i]
		if event.kind == "relax":
			var recent := i >= shown - 3
			map.draw_polyline(_screen_line(map, graph.edge_polyline(event.edge)), Color(1.0, 0.55, 0.12, 0.95 if recent else 0.55), 4.0 if recent else 2.5, true)
			frontier[event.to] = true
		else:
			settled[event.node] = event.cost
	if shown >= result.events.size() and result.found:
		map.draw_polyline(_screen_line(map, result.polyline), Color.WHITE, 9.0, true)
		map.draw_polyline(_screen_line(map, result.polyline), BRAND, 5.5, true)
	for node in frontier:
		if not settled.has(node):
			map.draw_circle(map.to_screen(graph.positions[node]), 5.5, Color(1.0, 0.55, 0.12))
			map.draw_circle(map.to_screen(graph.positions[node]), 3.2, Color.WHITE)
	for node in settled:
		var warmth := clampf(settled[node] / latest, 0.0, 1.0)
		var colour := Color(0.10, 0.62, 0.62).lerp(Color(0.98, 0.76, 0.16), warmth)
		map.draw_circle(map.to_screen(graph.positions[node]), 6.5, Color.WHITE)
		map.draw_circle(map.to_screen(graph.positions[node]), 4.8, colour)

func _pin(map: MapView, at: Vector2, colour: Color) -> void:
	var p := map.to_screen(at)
	map.draw_circle(p + Vector2(0, -12), 8.0, colour)
	map.draw_colored_polygon(PackedVector2Array([p + Vector2(-5.5, -8), p + Vector2(5.5, -8), p]), colour)
	map.draw_circle(p + Vector2(0, -12), 3.0, Color.WHITE)

func _you(map: MapView, at: Vector2) -> void:
	var p := map.to_screen(at)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
	map.draw_circle(p, 12.0 + 4.0 * pulse, Color(BRAND, 0.22))
	map.draw_circle(p, 7.0, Color.WHITE)
	map.draw_circle(p, 5.0, BRAND)
