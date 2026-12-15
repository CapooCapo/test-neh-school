extends SceneTree
# The phone in the town: Tab takes it out and locks the controls, Esc or Tab puts it away, it is
# refused at speed, and it shows the town's clock and the day's date.
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	await process_frame
	var phone: Control = town.phone
	var player: CharacterBody3D = town.player
	check(phone != null and not phone.is_open(), "town has a phone, put away at first")
	check(phone.date_text == "Thứ Bảy, 15 tháng 11", "the lock screen shows the morning's date")
	await process_frame
	check(phone.clock_label.text == town.clock_text(), "the phone shows the town clock (%s)" % phone.clock_label.text)
	town.toggle_phone()
	check(phone.is_open() and not player.enabled, "Tab lifts the phone and locks the controls")
	await create_timer(1.2).timeout
	check(not phone.locked, "the phone unlocks by itself after a moment")
	town.toggle_phone()
	check(not phone.is_open() and player.enabled, "Tab puts it away and gives the controls back")
	await create_timer(0.6).timeout
	check(not phone.shell.visible, "the phone is hidden once it has dropped away")
	await _maps(town)
	await _guidance(town)
	player.toggle_bike()
	player.speed = 6.0
	town.toggle_phone()
	check(not phone.is_open() and player.enabled, "it stays in the pocket while riding fast")
	player.speed = 0.0
	town.toggle_phone()
	check(phone.is_open(), "it comes out once the scooter has stopped")
	town.toggle_phone()
	town.enter_night()
	check(not phone.is_open(), "the night closes the phone")
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

# Picking a place on the phone's map starts guidance in the world; Mười Gió is on the map once heard of.
func _guidance(town: Node3D) -> void:
	print("\n-- guidance")
	var phone: Control = town.phone
	var maps: Control = phone.maps
	var graph: RefCounted = town.road_graph
	var gear: Dictionary = town.story.gear
	var saved: Dictionary = gear.duplicate(true)
	var origin: Vector3 = town.player.global_position
	var muoi: Node = town.story.muoi_gio
	gear.muoi_gio_known = false
	muoi._refresh_maps()
	check(not maps.place_buttons.has("muoigio") and graph.place_node("muoigio") >= 0, "Mười Gió has a stop on the roads but is not listed before the player has heard of him")
	muoi.learn("baro")
	check(maps.place_buttons.has("muoigio"), "once told of him, his stall is on the list")
	town.toggle_phone()
	await create_timer(1.2).timeout
	phone.open_app("maps")
	await create_timer(0.5).timeout
	maps.set_mode("nav")
	maps._pick_place("muoigio")
	check(maps.nav.found and maps.destination == graph.place_node("muoigio"), "tapping Tạp Hóa Mười Gió plans the trip (%s)" % maps.eta_label.text)
	check(town.tracked == "nav" and not town.nav.is_empty(), "and the town starts guiding there")
	check(maps.stop_button.visible, "the map offers to stop guiding")
	town.toggle_phone()
	await create_timer(0.8).timeout
	check(town.hud.goal.text.contains("Dẫn đường") and town.hud.goal.text.contains("Mười Gió"), "the goal line names the place")
	check(town.hud.route_line.size() > 1 and town.guide.trail().mesh != null, "the way is drawn on the paper map and on the road")
	check(town.hud.targets[0].position.distance_to(town.nav.position) < 0.1, "the compass points at it")
	town.cycle_quest()
	check(town.tracked == "story", "T hands back to the story")
	town.cycle_quest()
	check(town.tracked == "nav", "and T again returns to the guide")
	maps.stop_button.pressed.emit()
	await create_timer(0.6).timeout
	check(town.nav.is_empty() and town.tracked == "story" and town.guide.trail().mesh == null and not maps.stop_button.visible, "stopping guidance clears it")
	maps._pick_place("shop")
	check(town.tracked == "nav" and town.nav.label == "Tạp Hóa Bà Sáu", "Tạp Hóa Bà Sáu can be guided to too")
	var there: Vector2 = graph.positions[town.nav.node]
	town.player.global_position = Vector3(there.x, 0.2, there.y)
	await create_timer(0.7).timeout
	check(town.nav.is_empty() and town.tracked == "story", "arriving ends the guidance by itself")
	gear.merge(saved, true)
	town.player.global_position = origin

# The navigation app: a route, the rush-hour note, the replay and the side-by-side view.
func _maps(town: Node3D) -> void:
	print("\n-- maps app")
	var phone: Control = town.phone
	var maps: Control = phone.maps
	var graph: RefCounted = town.road_graph
	check(maps != null and not maps.visible, "the maps app is installed and closed")
	var nodes: int = graph.node_count()
	town.toggle_phone()
	await create_timer(1.2).timeout
	phone.open_app("maps")
	await create_timer(0.6).timeout
	check(maps.visible and phone.app == "maps", "tapping the Bản đồ icon opens the app")
	check(maps.nav.is_empty() and maps.eta_label.text.begins_with("Chọn"), "with no destination it asks where to go")
	check(graph.node_count() <= nodes + 1, "'you are here' adds at most one temporary node")
	var with_here: int = graph.node_count()
	maps.set_destination_place("market")
	check(maps.nav.found and maps.nav.seconds > 0.0, "choosing a place gives a route (%s)" % maps.eta_label.text)
	check(maps.detail_label.text.contains("Phố Chợ") or maps.detail_label.text.contains("Đường"), "the route is described by street names")
	check(graph.node_count() == with_here, "recomputing reuses it instead of piling up nodes")
	maps.set_time(7 * 60.0 + 40.0)
	var rush: float = maps.nav.seconds
	maps.set_time(10 * 60.0)
	check(rush >= maps.nav.seconds, "07:40 never beats 10:00 (%.1f s vs %.1f s)" % [rush, maps.nav.seconds])
	check(maps.note_label.text != "", "the app says what the hour does to the trip")
	for _frame in range(3):
		await process_frame
	maps.set_mode("replay")
	check(maps.cursor == 0.0 and maps.playing, "the replay starts from the beginning")
	var total: int = maps._total_events()
	check(total > 5, "the replay has steps to show (%d)" % total)
	await create_timer(1.0).timeout
	check(maps.cursor > 0.0, "it plays by itself (cursor %.1f)" % maps.cursor)
	maps.set_algo("astar")
	check(maps._total_events() <= total, "A* has no more steps than Dijkstra (%d vs %d)" % [maps._total_events(), total])
	maps._scrubbed(3.0)
	check(maps.cursor == 3.0 and not maps.playing, "dragging the slider scrubs and pauses")
	check(maps.stats_label.text.contains("chốt"), "the counters read: " + maps.stats_label.text)
	maps.set_mode("compare")
	await create_timer(0.5).timeout
	check(maps.map_b.visible, "compare shows two maps")
	maps.cursor = float(maps._total_events())
	maps._refresh()
	check(maps.caption_label.text.contains("%"), "compare ends with the settled-node comparison")
	print("\n-- culi24h app")
	var culi: Control = phone.extras["culi"]
	check(culi != null and not culi.visible, "the Culi24h app is installed and closed")
	phone.go_home()
	phone.open_app("culi")
	await create_timer(0.6).timeout
	check(culi.visible and phone.app == "culi", "tapping the Culi24h icon opens the app")
	check(culi.list_box.get_child_count() == culi.JOBS.size(), "each listing is a card")
	culi.set_tab("applied")
	await process_frame
	check(culi.list_box.get_child_count() == 1, "with no application the other tab explains itself")
	culi.set_step("ship", 3, "x")
	await process_frame
	check(culi.list_box.get_child_count() == 1 and culi.tab_buttons.applied.text == "Đã ứng tuyển (1)", "an application shows its progress")
	culi.set_step("ship", 0)
	culi.set_tab("listings")
	phone.go_home()
	await create_timer(0.6).timeout

	print("\n-- dispatch tab")
	maps.set_mode("dispatch")
	check(maps.dispatch.is_empty() and maps.dispatch_note.text.contains("Nhận ca"), "with no shift the tab explains how to get parcels")
	check(not maps.dispatch_go.visible and not maps.map_b.visible, "and offers nothing to follow")
	var list: Array = []
	for id in ["post", "pho", "cafe", "market"]:
		var label: String = id
		for place in town.plan.places:
			if String(place.id) == id:
				label = place.label
		list.append({"id": id, "label": label, "node": town.road_graph.place_node(id), "done": false})
	maps.set_orders(list, 0)
	maps.recompute()
	check(not maps.dispatch.is_empty() and maps.dispatch.rem.size() == 4 and maps.dispatch.stops.size() == 5, "four parcels are planned from where the player stands")
	check(maps.dispatch.best.seconds <= maps.dispatch.greedy.seconds + 0.01, "the best order never loses to nearest-first (%.1f vs %.1f s)" % [maps.dispatch.best.seconds, maps.dispatch.greedy.seconds])
	check(maps.dispatch.best_lines.size() == 4 and maps.dispatch.greedy_lines.size() == 4, "each order has one drawn leg per parcel")
	var seen := Array(maps.dispatch.best.order)
	seen.sort()
	check(seen == [1, 2, 3, 4], "the best order visits every parcel once")
	check(maps.dispatch_go.visible and maps.dispatch_best.text.contains("Tốt nhất") and maps.dispatch_greedy.text.contains("gần nhất"), "both orders are written out")
	check(maps.dispatch_note.text.contains("64 trạng thái") and maps.dispatch_note.text.contains("24 thứ tự"), "the note counts the work: " + maps.dispatch_note.text.left(70))
	maps.set_show_plan("best")
	check(maps.dispatch_best.visible and not maps.dispatch_greedy.visible, "choosing Tốt nhất hides the other order")
	maps.set_show_plan("both")
	await create_timer(0.5).timeout
	list[maps.dispatch.rem[maps.dispatch.best.order[0] - 1]].done = true
	maps.set_orders(list, -1)
	maps.recompute()
	check(maps.dispatch.rem.size() == 3 and maps.dispatch.best.order.size() == 3, "after one delivery it plans the three left")
	maps._follow_best()
	check(maps.mode == "nav" and maps.destination == list[maps.dispatch.rem[maps.dispatch.best.order[0] - 1]].node, "the button heads for the first parcel of the best order")
	maps.set_orders([], -1)
	check(maps.dispatch.is_empty(), "ending the shift clears the plan")
	for _frame in range(3):
		await process_frame
	phone.go_home()
	await create_timer(0.6).timeout
	check(phone.app == "home" and not maps.visible, "swiping home closes the app")
	town.toggle_phone()
	await create_timer(0.6).timeout
	phone.maps._on_visibility()
	check(not phone.is_open(), "the phone is put away again")
