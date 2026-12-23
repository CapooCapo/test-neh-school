extends SceneTree
# The town's extras on a school evening: side jobs after a shift (job_events.gd: the old man across
# the road, the bullies, the purse at the market), hidden leads noted unverified, the school shuttle
# (town_shuttle.gd) between the NEH gate and Hẻm 31, and the school on the phone's map.
# The player's own save (user://night_gear.cfg) is put back afterwards.
# godot --headless --path . --fixed-fps 60 --script tools/validate_job_events.gd
const Progress := preload("res://scripts/game_progress.gd")
const Gear := preload("res://scripts/night_gear.gd")
const State := preload("res://scripts/day/day_state.gd")
const Events := preload("res://scripts/town/job_events.gd")
var failures := 0
var checks := 0
var saved_bytes := PackedByteArray()
var had_save := false

func _initialize() -> void:
	Progress.recording = false
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func card(events: Node, index: int) -> void:
	for i in range(600):
		if events.choices.view.is_open():
			break
		await physics_frame
	await frames(2)
	events.choices.view.pick(index)
	await frames(2)

func talk(town: Node, index := 0) -> void:
	for i in range(600):
		if town.story.view != null:
			break
		await physics_frame
	await frames(2)
	town.story.view.reveal()
	town.story.view.select_choice(index)
	await frames(3)

func run() -> void:
	had_save = FileAccess.file_exists(Gear.PATH)
	if had_save:
		saved_bytes = FileAccess.get_file_as_bytes(Gear.PATH)
	var fresh := Gear.fresh()
	fresh.money = 10
	fresh.knowledge = 4
	Gear.write(fresh)
	set_meta("school_evening", true)
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await frames(20)
	var events: Node = town.job_events
	var gear: Dictionary = town.story.gear
	check(events != null and events.active == "", "Side jobs are ready, none yet")
	# The first shift: a hidden lead and a side job, always.
	town.job_done("ship")
	await frames(2)
	check(State.has_note(gear, "job_info_1") and not gear.notes.filter(func(n: Dictionary) -> bool: return n.id == "job_info_1")[0].verified, "The first shift turns up a hidden lead, unverified")
	check(events.active in Events.KINDS and events.wants_goal(), "...and a side job: %s" % events.active)
	var lines: Array = town.quest_lines()
	check(lines.any(func(l: Dictionary) -> bool: return l.id == "side"), "It shows as its own quest line")
	var first: String = events.active
	events._finish()
	# The old man.
	events.start("elder")
	var before: Vector3 = events.people[0].global_position
	var minutes: int = town.minutes
	events.act()
	await talk(town, 0)
	await frames(60)
	await card(events, 0)
	check(State.has(gear, "helped_elder") and State.relation(gear, "townsfolk") == 1 and town.minutes >= minutes + 4, "Helped the old man across (+1 with the town)")
	check(events.active == "" and State.has(gear, "side_elder_2"), "Done for today")
	# The bullies: speaking up works with kiến thức 4.
	events.start("bullies")
	events.act()
	await card(events, 0)
	await card(events, 0)
	await card(events, 0)
	check(State.has(gear, "stopped_bullies") and events.active == "", "Spoke up: the toughs walked off")
	# The purse.
	events.start("case")
	var culprit: int = events.culprit
	var others: Array = [0, 1, 2].filter(func(i: int) -> bool: return i != culprit)
	check(events.traits[culprit].size() == 3 and others.all(func(i: int) -> bool: return events.traits[i].size() < 3) and events.traits[others[0]] != events.traits[others[1]], "One person matches all three marks (%s)" % Events.SUSPECTS[culprit])
	events.act()
	await frames(3)
	check(events.choices.view.buttons[4].disabled, "Accusing waits for the scene and all three asked")
	await card(events, 0)
	await card(events, 0)
	for i in range(3):
		await card(events, 1 + i)
		await card(events, 0)
	await frames(3)
	check(not events.choices.view.buttons[4].disabled, "Now someone can be named")
	await card(events, 4)
	await card(events, others[0])
	await card(events, 0)
	check(events.active == "case" and events.tries == 1, "A wrong name: one more try")
	var money: int = int(gear.money)
	await card(events, 4)
	await card(events, culprit)
	await card(events, 0)
	check(State.has(gear, "case_solved") and int(gear.money) == money + Events.CASE_PAY and events.active == "", "The right one: the purse back, +%d$" % Events.CASE_PAY)
	var kinds_done: Array = Events.KINDS.filter(func(k: String) -> bool: return State.has(gear, "side_%s_2" % k))
	check(kinds_done.size() == 3, "Each side job once a day (%s)" % str(kinds_done))
	events.offer("bar")
	check(events.active == "", "Nothing left today after all three")
	check(Gear.read().notes.size() == gear.notes.size(), "Notes are saved (%d)" % gear.notes.size())
	# The shuttle.
	var shuttle: Node = town.shuttle
	check(shuttle != null and shuttle.stops.size() == 2 and shuttle.lengths[0] > 150.0, "The shuttle's road: %.0f m between two stops" % shuttle.lengths[0])
	var labels: Array = town.interactions.map(func(e: Dictionary) -> String: return e.label)
	check(labels.has("Xe buýt đưa đón · đi Bến Trầu · Hẻm 31") and labels.has("Xe buýt đưa đón · đi Cổng Trường NEH"), "Both stops answer E")
	shuttle.leg = 0
	shuttle.travelled = 60.0
	shuttle.waiting = 0.0
	await frames(2)
	var start: Vector3 = shuttle.bus.global_position
	await frames(240)
	check(shuttle.bus.global_position.distance_to(start) > 5.0, "The bus drives its road (%.0f m)" % shuttle.bus.global_position.distance_to(start))
	minutes = town.minutes
	shuttle.ride(0)
	for i in range(300):
		await physics_frame
		if not shuttle.riding: break
	check(town.player.global_position.distance_to(shuttle.stops[1]) < 1.0 and town.minutes == minutes + shuttle.RIDE_MINUTES and town.player.enabled, "Rode it from the gate to Hẻm 31: %d minutes" % shuttle.RIDE_MINUTES)
	# The map.
	var maps: Control = town.phone.maps
	maps._pick_school()
	check(maps.destination >= 0 and maps.destination_label == "Trường THPT NEH" and maps.place_buttons.has("school"), "The phone's map knows the school")
	if had_save:
		var file := FileAccess.open(Gear.PATH, FileAccess.WRITE)
		file.store_buffer(saved_bytes)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
