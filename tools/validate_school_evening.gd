extends SceneTree
# Ngày 2's evening in the town (the Ngày 2 flow, PART 9-10): 17:30 outside the school gate, the gate
# only hints before the meeting, part-time work (a radio at the market's stall, books at the
# secondhand stall, the courier's and the café's flags), the group's Tili message at 20:30, the
# meeting at Trà Đá Bác Lực (what the friends found, what Peter shares) and the decision:
#  - "10 giờ tối nay": 22:00 does not end the day, the gate leads into Đêm 2 with the skill carried;
#  - "Để khi khác": the gate is locked, home is bed, and the next morning is another school day.
# Missed until 21:30, the meeting happens by phone.
# The player's own save (user://night_gear.cfg) is put back afterwards.
# godot --headless --path . --fixed-fps 60 --script tools/validate_school_evening.gd
const Progress := preload("res://scripts/game_progress.gd")
const Gear := preload("res://scripts/night_gear.gd")
const State := preload("res://scripts/day/day_state.gd")
const Evening := preload("res://scripts/day/school_evening.gd")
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

func gate_label(town: Node) -> String:
	for entry in town.interactions:
		if entry.position == Evening.GATE:
			return entry.label
	return ""

func card(evening: Node, index: int) -> void:
	for i in range(600):
		if evening.choices.view.is_open():
			break
		await physics_frame
	await frames(2)
	evening.choices.view.pick(index)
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

func open_town(plan: String, skill: int) -> Node3D:
	var gear := Gear.fresh()
	gear.night_plan = plan
	gear.skill = skill
	gear.money = 10
	if plan != "":
		gear.flags = {"night2_confirmed" if plan == "tonight" else "night2_postponed": true}
	Gear.write(gear)
	for meta in ["school_day", "cement_night", "school_day_minute"]:
		if has_meta(meta):
			remove_meta(meta)
	set_meta("school_evening", true)
	if current_scene != null:
		current_scene.queue_free()
		await frames(3)
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await frames(10)
	return town

func wait_for_scene(old: Node) -> Node:
	for i in range(2000):
		# Through the loading card (loading_screen.gd): up to 40 s.
		await create_timer(0.02).timeout
		if current_scene != null and current_scene != old:
			return current_scene
	return null

func run() -> void:
	had_save = FileAccess.file_exists(Gear.PATH)
	if had_save:
		saved_bytes = FileAccess.get_file_as_bytes(Gear.PATH)
	# Undecided: work, the meeting, tonight.
	var town: Node3D = await open_town("", 0)
	var evening: Node = town.school_evening
	check(evening != null and evening.plan == "", "The school evening is running, nothing decided yet")
	check(town.clock_text() == "17:30", "17:30 after class (%s)" % town.clock_text())
	check(town.player.global_position.distance_to(Evening.OUTSIDE_GATE) < 2.0, "Peter walks out of the school gate")
	var goal: Dictionary = town.story.objective()
	check(goal.position == evening.meeting_at and "20:30" in goal.text, "Goal: the 20:30 meeting (%s)" % goal.text.replace("\n", " / "))
	check(gate_label(town) == "Cổng Trường NEH", "Before the meeting the gate is just the gate ('%s')" % gate_label(town))
	town.story._gate()
	await frames(5)
	check(current_scene == town and not town.ending, "The gate only gives a hint before the decision")
	var gear: Dictionary = town.story.gear
	# The market's stalls.
	var minutes: int = town.minutes
	evening.repair_job()
	await card(evening, 0)
	await frames(2)
	var fault := ""
	for entry in Evening.FAULTS:
		if evening.choices.view.body.text.contains(entry.sign):
			fault = entry.part
	check(fault != "", "The radio's symptom is shown (%s)" % fault)
	var wrong := (Evening.CHECKS.find(fault) + 1) % Evening.CHECKS.size()
	await card(evening, wrong)
	check(evening.choices.view.body.text.contains("vẫn tốt"), "A part that is fine says so")
	await card(evening, 0)
	await card(evening, Evening.CHECKS.find(fault))
	check(evening.choices.view.heading.text == "Radio chạy rồi" and State.has(gear, "repair_job_completed") and int(gear.money) == 10 + Evening.REPAIR_PAY and int(gear.skill) == 1, "Radio fixed: +%d$, +1 khéo léo" % Evening.REPAIR_PAY)
	await card(evening, 0)
	check(town.minutes > minutes + 20, "The work takes time (%s)" % town.clock_text())
	evening.bookstore_job()
	await card(evening, 0)
	for i in range(Evening.BOOKS.size()):
		await frames(2)
		var title: String = evening.choices.view.body.text.get_slice("\"", 1)
		var shelf := -1
		for book in Evening.BOOKS:
			if book[0] == title:
				shelf = book[1]
		await card(evening, shelf)
	check(State.has(gear, "bookstore_job_completed") and State.has_note(gear, "bookstall_customer") and int(gear.money) == 10 + Evening.REPAIR_PAY + Evening.BOOKS_PAY, "Books shelved: +%d$, a customer's question noted" % Evening.BOOKS_PAY)
	await card(evening, 0)
	evening.repair_job()
	await frames(2)
	check(not evening.choices.view.is_open(), "One radio a day")
	town.job_done("ship")
	check(State.has(gear, "delivery_completed") and int(gear.skill) == 2, "A courier shift: its flag and khéo léo")
	await frames(2)
	check("khéo léo" in town.hud.clock.text, "The clock line shows khéo léo (%s)" % town.hud.clock.text)
	# 20:30: the group writes, then the meeting.
	town.spend(Evening.MEETING_MINUTE - town.minutes)
	await frames(3)
	check(evening.messaged, "20:30: the group's message on Tili")
	evening.at_meeting()
	await talk(town)
	await talk(town)
	await talk(town)
	await frames(3)
	check(evening.choices.view.is_open() and evening.choices.view.buttons.size() == 4 and evening.choices.view.body.text.contains("Sổ ghi chép"), "Share: all, only checked, keep some, ask first")
	await card(evening, 3)
	for i in range(3):
		await card(evening, 0)
	await frames(2)
	check(evening.choices.view.heading.text == "Chia sẻ với nhóm", "Asking each friend comes back to the choice")
	await card(evening, 1)
	await card(evening, 0)
	check(State.has(gear, "group_shared_verified_only") and not State.has(gear, "group_shared_all_info"), "Only what is checked is shared")
	await frames(2)
	check(evening.choices.view.buttons.size() == 2 and evening.choices.view.buttons[0].text.contains("10 giờ tối nay"), "Then: 10 tonight, or another time")
	await card(evening, 0)
	check(evening.plan == "tonight" and State.has(gear, "night2_confirmed") and str(Gear.read().night_plan) == "tonight", "Tonight at 10 is kept")
	check(gate_label(town) == "Vào trường cùng nhóm · Đêm 2", "The gate now reads '%s'" % gate_label(town))
	var money_before: int = gear.money
	town.spend(22 * 60 - town.minutes + 5)
	await frames(5)
	check(not town.ending and current_scene == town, "22:00 does not end the day: the group waits at the gate")
	check(gear.money == money_before, "Waiting costs nothing")
	town.story._gate()
	var school: Node = await wait_for_scene(town)
	check(school != null and has_meta("cement_night") and not has_meta("school_evening"), "Through the gate with the group: Đêm 2")
	if school != null:
		for i in range(120):
			await physics_frame
		check(school.get("cement_night") != null, "Đêm 2 is running")
		check(int(school.player.quiet_skill) == 2, "Đêm 2 knows the khéo léo (%d)" % int(school.player.quiet_skill))
	# Missed meeting: by phone at 21:30, then another time.
	town = await open_town("", 2)
	evening = town.school_evening
	town.spend(Evening.LATE_MEETING_MINUTE - town.minutes)
	await frames(5)
	check(evening.met and evening.choices.view.is_open() and evening.choices.view.heading.text.begins_with("Tili"), "21:30 without Peter: the meeting by phone")
	await card(evening, 0)
	await card(evening, 0)
	await card(evening, 2)
	await card(evening, 0)
	await card(evening, 1)
	gear = town.story.gear
	check(evening.plan == "later" and State.has(gear, "night2_postponed") and State.has(gear, "group_kept_info"), "Kept some back, then another time")
	check(gate_label(town) == "Cổng trường đã khóa", "Another time: the gate is locked ('%s')" % gate_label(town))
	goal = town.story.objective()
	check(goal.position == evening.home_door, "Goal: home (%s)" % goal.text.replace("\n", " / "))
	town.story._gate()
	await frames(5)
	check(current_scene == town, "The locked gate leads nowhere")
	evening.rest_at_home()
	var next_day: Node = await wait_for_scene(town)
	check(next_day != null and has_meta("school_day") and not has_meta("school_evening"), "Bed: the next morning is a school day")
	var after := Gear.read()
	check(int(after.school_day) == 3 and str(after.night_plan) == "" and not State.has(after, "night2_postponed"), "Day 3, the plan cleared (day %d)" % int(after.school_day))
	if next_day != null:
		await frames(10)
		check(next_day.get("school_morning") != null and next_day.clock_text() == "06:30", "06:30, ready for school")
	# Put the player's save back.
	if had_save:
		var file := FileAccess.open(Gear.PATH, FileAccess.WRITE)
		file.store_buffer(saved_bytes)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
