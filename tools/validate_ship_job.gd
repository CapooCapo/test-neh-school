extends SceneTree
# The Ship Siêu Siêu Tốc job in the real town, from the hiring board to the pay slip: read the board,
# phone the owner, be booked for a time, wait for it, interview, then get offers by text, accept,
# take shifts, and be paid by the hour and by how close the ride was to the best order.
# The real save holds the player's money and job record, so this puts it back as it found it.
const Gear := preload("res://scripts/night_gear.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _deliver_all(job: Node, world: Node3D, order: Array) -> void:
	for index in order:
		world.player.global_position = job.orders[index].position
		job.deliver(job.orders[index].id)

func _ship_place(town: Node3D) -> Dictionary:
	for place in town.plan.places:
		if String(place.id) == "ship":
			return place
	return {}

func run() -> void:
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	await process_frame
	var story: Node = town.story
	var job: Node = town.job
	var graph: RefCounted = town.road_graph
	var phone: Control = town.phone
	var call: Control = phone.extras["phone"]
	var saved: Dictionary = story.gear.duplicate(true)
	story.gear.hired = false
	story.gear.money = 100
	story.gear.shifts = 0
	story.gear.earned = 0
	story.gear.best_efficiency = 0.0
	story.gear.job_board = false
	story.gear.job_known = false
	story.gear.job_applied = false
	story.gear.job_appt = -1
	town.minutes = 7 * 60 + 20
	job._set_company_known(false)
	job._chat = ""
	job._chatted = false
	call.recents.clear()
	phone.extras["culi"].set_step("ship", 0)

	print("-- before anyone has heard of the job")
	check(not town.plan.place_lot("ship").is_empty(), "the office building exists")
	check(_ship_place(town).hidden, "the company is not on the map yet")
	check(not job.wants_goal(), "no goal is set for it")
	check(town.interactions.any(func(entry): return entry.label == "Đọc bảng tuyển dụng"), "a hiring board stands in the street")
	job.talk()
	check(story.talking_now() and story.view.speech.text.contains("Culi24h"), "asking at the office sends you to the app")
	story.close()

	print("\n-- the board")
	job.read_board()
	check(job.card_open() and not town.player.enabled, "reading the board opens it")
	check(job.BOARD_TEXT.contains("Culi24h") and not job.BOARD_TEXT.contains("0900"), "it sends you to the Culi24h app")
	job.close_card()
	check(story.gear.job_board and town.player.enabled, "closing it gives back the controls")
	check(call.recents.is_empty(), "no number is noted: applications go through the app")

	print("\n-- Culi24h")
	var culi: Control = phone.extras["culi"]
	town.toggle_phone()
	await create_timer(1.2).timeout
	phone.open_app("culi")
	await create_timer(0.6).timeout
	check(phone.app == "culi" and culi.visible, "the Culi24h icon opens the app")
	check(culi.apply_buttons.has("ship") and not culi.apply_buttons.ship.disabled, "the courier job is listed and can be applied for")
	check(culi.step_of("ship") == 0 and culi.tab_buttons.applied.text == "Đã ứng tuyển (0)", "nothing has been applied for yet")
	culi.apply_buttons.ship.pressed.emit()
	check(story.gear.job_applied and culi.step_of("ship") == 1, "applying sends the application")
	check(culi.apply_buttons.ship.disabled and culi.tab_buttons.applied.text == "Đã ứng tuyển (1)", "the listing shows it was applied for")
	check(not phone.threads.has(job.THREAD) or phone.threads[job.THREAD].log.is_empty(), "the owner has not answered yet")
	await create_timer(job.REPLY_DELAY + 0.4).timeout
	check(job._chat == "screen" and phone.threads[job.THREAD].log.size() == 1, "the owner texts a screening question")
	check(phone.threads[job.THREAD].unread >= 1 and culi.step_of("ship") == 2, "it waits unread, and the application moves on")
	check(not _ship_place(town).hidden == false, "the office is still not on the map")
	phone.reply_chosen.emit(1)
	check(phone.threads[job.THREAD].log.size() == 2 and phone.threads[job.THREAD].log[1].mine, "the player's answer is in the chat")
	await create_timer(job.REPLY_DELAY + 0.4).timeout
	check(not story.gear.job_applied and culi.step_of("ship") == 0 and job._chat == "", "withdrawing ends the application")
	culi.set_tab("listings")
	check(not culi.apply_buttons.ship.disabled, "and the job can be applied for again")
	culi.apply_buttons.ship.pressed.emit()
	await create_timer(job.REPLY_DELAY + 0.4).timeout
	check(job._chat == "screen", "the second application is answered too")
	phone.reply_chosen.emit(0)
	await create_timer(job.REPLY_DELAY + 0.4).timeout
	var first: int = job._proposed
	check(job._chat == "slot" and first > town.minutes and first % 30 == 0, "the owner proposes a half hour at least an hour away (%s)" % job._clock(first))
	check(story.gear.job_appt == -1 and _ship_place(town).hidden, "nothing is booked until the player agrees")
	phone.reply_chosen.emit(1)
	await create_timer(job.REPLY_DELAY + 0.4).timeout
	var second: int = job._proposed
	check(job._chat == "slot" and second == first + 60, "asking for another time moves it an hour later (%s)" % job._clock(second))
	phone.reply_chosen.emit(0)
	var booked: int = second
	check(story.gear.job_appt == booked and story.gear.job_known, "agreeing books the interview")
	check(not _ship_place(town).hidden, "the office is on the map")
	check(phone.maps.destination == graph.place_node("ship"), "and the phone's map points at it")
	check(job.wants_goal() and job.objective().text.contains("Phỏng vấn"), "the goal line says when to be there")
	check(culi.step_of("ship") == 3 and culi.notes.ship.contains(job._clock(booked)), "the application shows the appointment")
	await create_timer(job.REPLY_DELAY + 0.4).timeout
	check(phone.threads[job.THREAD].log[-1].text.contains("chị đợi em") and job._chat == "", "the owner confirms")

	print("\n-- phoning")
	phone.open_app("phone")
	await create_timer(0.6).timeout
	check(phone.app == "phone" and call.visible, "the handset icon opens the phone app")
	check(call.pretty("0900000027") == "0900 000 027", "numbers are written in groups")
	call.digits = "0123"
	call.dial()
	check(call.in_call, "a wrong number rings")
	await create_timer(2.0).timeout
	check(call.line_label.text.contains("không liên lạc được"), "and nobody picks up")
	await create_timer(1.6).timeout
	check(not call.in_call and call.digits == "", "the keypad comes back")
	call.digits = job.NUMBER
	call.dial()
	await create_timer(2.2).timeout
	check(call.line_label.text.contains("hẹn em lúc"), "the owner's number repeats the appointment")
	call.hang_up()
	town.toggle_phone()
	await create_timer(0.8).timeout

	print("\n-- the appointment")
	job.talk()
	check(story.view.speech.text.contains("tới sớm"), "arriving early, she asks you to wait")
	job._wait_for_appointment()
	check(town.minutes == booked, "waiting moves the clock to the agreed time (%d)" % town.minutes)
	check(story.view.speech.text.contains("đúng giờ"), "then the interview starts")
	job._interview_terms()
	job._hire()
	check(story.gear.hired and story.gear.job_appt == -1 and culi.step_of("ship") == 4, "the interview gets the job")
	check(story.view.speech.text.contains("Ca đầu tiên"), "and the first shift is offered")
	story.close()
	check(not job.wants_goal(), "the interview goal is gone")

	print("\n-- offers by text")
	job._offer_delay = 0.0
	job._last_offer_phase = -1
	await process_frame
	await process_frame
	check(job.offer_pending and phone.threads.has(job.THREAD), "the owner texts an offer")
	check(phone.threads[job.THREAD].unread >= 1, "it waits unread on the phone")
	job._on_reply(1)
	check(not job.offer_pending and not job.offer_accepted, "declining leaves nothing pending")
	job._last_offer_phase = -1
	await process_frame
	await process_frame
	check(job.offer_pending, "the next part of the day brings another offer")
	job._on_reply(0)
	check(job.offer_accepted and job.wants_goal(), "accepting sets a goal")
	check(job.objective().text.contains("Nhận ca"), "which is to collect the shift")
	check(phone.maps.destination == graph.place_node("ship"), "the map points at the office")
	job._update_guide()
	check(town.hud.route_line.size() > 1 and job.guide.contains(" m"), "the HUD shows the way (%s)" % job.guide)
	check(town.guide.active() and town.guide.label == job.SHORT and town.find_child("RouteTrail", true, false) == null, "the route is there, with nothing painted on the road")
	_check_turns(town)
	await _check_docked_phone(town)
	job._last_offer_phase = -1
	await process_frame
	await process_frame
	check(not job.offer_pending, "no new offer arrives while one is accepted")
	job.talk()
	check(story.view.speech.text.contains("tới rồi"), "at the office she knows you came for the shift")
	story.close()

	print("\n-- two quest lines")
	await process_frame
	await process_frame
	check(town.quest_lines().size() == 2 and town.tracked == "job", "the job joins the story's goal and is followed at once")
	check(town.hud.goal.text.contains("Giao hàng · T: đổi sang Cốt truyện") and town.hud.goal.text.contains("Nhận ca"), "the goal line names the line and the other choice")
	town.cycle_quest()
	await process_frame
	await process_frame
	check(town.tracked == "story" and town.hud.goal.text.contains("Cốt truyện · T: đổi sang Giao hàng"), "T switches to the story line")
	await create_timer(0.6).timeout
	check(job.guide == "" and town.hud.route_line.is_empty() and not town.guide.active() and not town.phone.docked, "and the job's route disappears from the maps, the phone from the corner")
	town.cycle_quest()
	job._update_guide()
	check(town.tracked == "job" and town.hud.route_line.size() > 1 and town.guide.active(), "T again brings the job's route back")

	print("\n-- drop-offs win over whoever stands beside them")
	for id in job.POOL:
		var lot: Dictionary = town.plan.place_lot(id)
		var front: Vector2 = lot.front
		var order := {"id": id, "label": id, "node": 0, "position": Vector3(front.x, town.plan.ground(front), front.y), "done": false}
		order.entry = job._add_delivery_point(order)
		var wins := true
		for off in [0.0, 1.0, 2.0, -1.0]:
			var at: Vector2 = front - lot.normal * off
			town.player.global_position = Vector3(at.x, 0.2, at.y)
			town._pick_interaction()
			wins = wins and town.current.get("label", "") == "Giao kiện · Người nhận ở " + id
		check(wins, "at %s the parcel can be handed over from every side" % id)
		town.interactions.erase(order.entry)

	print("\n-- the pay rules")
	check(job.bonus_for(20, 1.0) == 10, "a perfect ride earns half the wage again")
	check(job.bonus_for(20, 0.75) == 5, "three quarters of the way earns half the bonus")
	check(job.bonus_for(20, 0.5) == 0 and job.bonus_for(20, 0.2) == 0, "a ride twice as long as the best earns no bonus")

	print("\n-- a perfect shift")
	town.minutes = 8 * 60
	job.start_shift()
	check(job.active and job.orders.size() == job.PARCELS and not job.offer_accepted, "a shift hands out %d parcels" % job.PARCELS)
	var ids := {}
	for order in job.orders:
		ids[order.id] = true
	check(ids.size() == job.PARCELS, "the parcels go to different places")
	check(job.seconds_per_minute() == 1.0 and graph.minutes_per_second == 1.0, "during a shift the clock runs a minute per second")
	var gap: float = job.plan_greedy.seconds - job.plan_best.seconds
	print("  nearest-first loses by %.1f s on this set" % gap)
	check(job.plan_best.seconds <= job.plan_greedy.seconds + 0.01, "the best order is never longer than nearest-first (%.1f vs %.1f s)" % [job.plan_best.seconds, job.plan_greedy.seconds])
	var drops: Array = town.interactions.filter(func(entry): return entry.label.begins_with("Giao kiện"))
	check(drops.size() == job.PARCELS, "each parcel has a drop-off point")
	var maps: Control = phone.maps
	check(maps.orders.size() == job.PARCELS and maps.order_grid.get_child_count() == job.PARCELS, "the phone lists the parcels")
	maps._choose_order(2)
	check(job.current == 2 and maps.destination == job.orders[2].node, "choosing a parcel on the phone sets the target")
	job._update_guide()
	check(job.objective().text.contains("Giao kiện"), "the goal line names the parcel")
	check(town.guide.label == job.orders[2].label and town.guide.detail == "Kiện 1/4", "and so does the route: %s, %s" % [town.guide.label, town.guide.detail])

	print("\n-- the recipient and the delivery box")
	check(job.orders.all(func(order): return is_instance_valid(order.recipient) and order.recipient.global_position.distance_to(order.position) < 1.2 and order.entry.position == order.recipient.global_position), "a recipient waits at every drop-off")
	var drop: Dictionary = job.orders[0]
	town.player.global_position = drop.position + Vector3(0.6, 0.2, 0.0)
	town._pick_interaction()
	check(town.current.get("label", "") == "Giao kiện · Người nhận ở " + drop.label, "E at the recipient is the delivery: %s" % town.current.get("label", ""))
	town.interact()
	check(job.delivery_open() and not drop.done and not town.player.enabled, "E opens the delivery box and nothing is handed over yet")
	job.cancel_delivery()
	check(not job.card_open() and not drop.done and town.player.enabled and is_instance_valid(drop.recipient), "Esc keeps the parcel for later")
	town._pick_interaction()
	town.interact()
	var e_key := InputEventKey.new()
	e_key.keycode = KEY_E
	e_key.pressed = true
	job._unhandled_input(e_key)
	check(drop.done and not job.card_open() and town.player.enabled and drop.recipient == null, "E in the box hands the parcel over")
	check(not town.interactions.has(drop.entry), "and the recipient has nothing more to do")
	var best_order: Array = []
	for stop in job.plan_best.order:
		best_order.append(int(stop) - 1)
	town.spend(60)
	job.moving_seconds = job.plan_best.seconds
	var before: int = story.gear.money
	_deliver_all(job, town, best_order)
	check(not job.active, "delivering the last parcel ends the shift")
	check(story.gear.money == before + 20 + 10, "an hour at the best speed pays 20$ + 10$ bonus (%d -> %d)" % [before, story.gear.money])
	check(story.gear.shifts == 1 and story.gear.earned == 30, "the job record counts the shift")
	check(is_equal_approx(story.gear.best_efficiency, 1.0), "the record keeps the best efficiency")
	check(job.card_open(), "the owner's board is shown")
	check(town.interactions.filter(func(entry): return entry.label.begins_with("Giao kiện")).is_empty(), "no drop-off points are left behind")
	check(graph.minutes_per_second == graph.GAME_MINUTES_PER_SECOND and job.seconds_per_minute() == town.REAL_SECONDS_PER_MINUTE, "the clock goes back to its slow pace")
	job.close_card()
	check(not job.card_open() and town.player.enabled, "closing the board returns the controls")
	check(maps.orders.is_empty() and maps.place_grid.visible, "the phone shows the places again")

	print("\n-- a slow shift")
	town.minutes = 10 * 60
	job.start_shift()
	town.spend(60)
	job.moving_seconds = job.plan_best.seconds * 3.0
	before = story.gear.money
	_deliver_all(job, town, [0, 1, 2, 3])
	check(story.gear.money == before + 20, "taking three times as long earns the wage and no bonus (%d -> %d)" % [before, story.gear.money])
	check(is_equal_approx(story.gear.best_efficiency, 1.0), "a worse shift does not lower the best efficiency")
	job.close_card()

	print("\n-- leaving early and night falling")
	town.minutes = 11 * 60
	job.start_shift()
	town.spend(30)
	before = story.gear.money
	job.abort()
	check(not town.guide.active(), "the route is gone with the shift")
	check(not job.active and story.gear.money == before + 10, "an interrupted shift still pays the hours worked (%d -> %d)" % [before, story.gear.money])
	town.minutes = town.DAY_END - 60
	job.talk()
	check(job._day_left() < job.MIN_DAY_LEFT and story.view.speech.text.contains("không còn ca nào"), "late in the day no shift is offered")
	story.close()
	check(job.slot() == -1, "and no interview is booked either")

	story.gear = saved
	Gear.write(saved)
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

# Turns called left or right as they are ridden, on two streets laid out by hand and on the real map.
func _check_turns(town: Node3D) -> void:
	var graph: RefCounted = town.road_graph
	var wrong := 0
	var turns := 0
	var ids: Array = town.job.POOL
	for a in ids:
		for b in ids:
			if a == b: continue
			var found: Dictionary = graph.route(graph.place_node(a), graph.place_node(b), 600.0, true)
			if not found.found or found.edges.is_empty(): continue
			var step: Dictionary = town.guide._next_turn(found)
			if step.kind == "arrive": continue
			turns += 1
			# Seen from the junction: is the way out on the left or on the right of the way in?
			var at: Vector2 = graph.positions[step.node]
			var k := 0
			for i in range(found.polyline.size()):
				if found.polyline[i].distance_to(at) < found.polyline[k].distance_to(at): k = i
			var before: Vector2 = at - found.polyline[maxi(k - 3, 0)]
			var after: Vector2 = found.polyline[mini(k + 3, found.polyline.size() - 1)] - at
			# Facing `before` with y to the south, the right hand points along (-y, x).
			var right := Vector2(-before.y, before.x).dot(after) > 0.0
			if right != (step.kind == "right"): wrong += 1
	check(turns > 10 and wrong == 0, "left and right are called right on %d routes (%d wrong)" % [turns, wrong])

func _check_docked_phone(town: Node3D) -> void:
	var player: CharacterBody3D = town.player
	var phone: Control = town.phone
	var maps: Control = phone.maps
	var back := player.global_position
	await create_timer(0.6).timeout
	var shown := Rect2(phone.shell.get_global_transform() * Vector2.ZERO, phone.shell.size * phone.shell.scale)
	check(phone.docked and phone.shell.visible and not phone.is_open() and not phone.veil.visible and player.enabled, "the phone itself lies in the corner and he can still walk")
	check(shown.position.x < 40.0 and town.hud.get_viewport_rect().encloses(shown) and absf(shown.size.y - phone.DOCK_HEIGHT) < 1.0, "small, on the left and whole: %s" % shown)
	check(maps.visible and maps.live and maps.map_live.visible and not maps.nav_box.is_visible_in_tree(), "with its map app guiding")
	check(maps.live_eta.text.contains(" m") and maps.live_turn.text != "" and maps.live_place.text.contains(town.guide.label), "the time, the turn and the place: %s / %s / %s" % [maps.live_eta.text, maps.live_turn.text, maps.live_place.text])
	var me := Vector2(player.global_position.x, player.global_position.z)
	check(Rect2(Vector2.ZERO, maps.map_live.size).has_point(maps.map_live.to_screen(me)), "the map follows him")
	player.global_position = player.bike.global_position
	player.toggle_bike()
	await create_timer(0.3).timeout
	check(phone.docked and player.bike.find_children("*Phone*", "", true, false).is_empty(), "riding too, and there is no phone on the scooter")
	player.toggle_bike()
	player.global_position = back
	town.toggle_phone()
	await create_timer(1.8).timeout
	check(phone.is_open() and not phone.docked and not maps.live and phone.home_page.visible and not maps.visible, "Tab lifts it to the middle, on the screen it was left on")
	phone.open_app("maps")
	check(maps.nav_box.is_visible_in_tree() and not maps.map_live.visible, "where the map app is whole again")
	phone.go_home()
	await create_timer(0.5).timeout
	town.toggle_phone()
	await create_timer(1.0).timeout
	check(phone.docked and not phone.is_open() and maps.live, "put away, it goes back to the corner")
