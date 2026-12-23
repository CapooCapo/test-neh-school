extends SceneTree
# Ngày 2's morning in the town: 06:30 at Peter's door, the phone first (the group's messages, the
# timetable), the goal is the school gate, students walk the last road to it, the student who lost
# a card, the notice board by the gate, Day 1's saved clock is left alone, and the gate opens the
# school day at the town's time.
# The player's own save (user://night_gear.cfg) is put back afterwards.
# godot --headless --path . --fixed-fps 60 --script tools/validate_school_morning.gd
const Progress := preload("res://scripts/game_progress.gd")
const Morning := preload("res://scripts/day/school_morning.gd")
const Gear := preload("res://scripts/night_gear.gd")
const State := preload("res://scripts/day/day_state.gd")
var failures := 0
var saved_bytes := PackedByteArray()
var had_save := false
var checks := 0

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

func card(morning: Node, index: int) -> void:
	for i in range(600):
		if morning.choices.view.is_open():
			break
		await physics_frame
	await frames(2)
	morning.choices.view.pick(index)
	await frames(2)

func talk(town: Node, index: int) -> void:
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
	Gear.write(fresh)
	var index := Progress.index_of("day2")
	# The walk is out of the game's flow for now (the dream opens at the school), but still runs.
	check(index >= 0 and Progress.PARTS.day2[1] == "res://scenes/school_runtime.tscn", "The dream's school day starts at the school")
	set_meta("school_day", true)
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await frames(10)
	var morning: Node = town.school_morning
	check(morning != null, "The school morning is running in the town")
	check(town.clock_text() == "06:30", "06:30 at home (%s)" % town.clock_text())
	var lot: Dictionary = town.plan.place_lot("home")
	var door := Vector3(lot.front.x, 0, lot.front.y)
	check(Vector2(town.player.global_position.x, town.player.global_position.z).distance_to(Vector2(door.x, door.z)) < 3.0, "Peter starts at his own door")
	# No menu after the opening's black: Peter walks, the phone waits in his pocket.
	await frames(240)
	check(town.player.enabled and not morning.choices.is_open(), "06:30: free to walk, no menu")
	var phone: Control = town.phone
	check(phone.threads.has("nhom") and morning.schedule != null and morning.schedule.list_box.get_child_count() == 9, "The group is in Tili, the day in the calendar (9 blocks)")
	check(not State.has(morning.gear, "day2_phone_checked"), "Messages not read yet")
	phone.lift()
	await create_timer(0.6).timeout
	phone.open_thread("nhom")
	await frames(3)
	check(State.has(morning.gear, "day2_phone_checked"), "Opening the group's thread reads the messages")
	phone.go_home()
	await create_timer(0.5).timeout
	phone.open_app("calendar")
	await frames(3)
	check(State.has(morning.gear, "day2_schedule_checked") and State.has_note(morning.gear, "schedule") and morning.timetable_text().contains("07:30") and morning.timetable_text().contains("16:15"), "The calendar: today's timetable 07:30 to 16:15, noted")
	phone.lower()
	await create_timer(0.6).timeout
	check(morning.gear.today_subjects.size() == 4, "Four subjects picked for today (%s)" % str(morning.gear.today_subjects))
	var goal: Dictionary = town.story.objective()
	check(goal.position == Morning.GATE and goal.text.begins_with("Đi học"), "Goal: walk to school (%s)" % goal.text.replace("\n", " / "))
	var gate_label := ""
	for entry in town.interactions:
		if entry.position == Morning.GATE:
			gate_label = entry.label
	check(gate_label == "Vào trường · Đi học", "The gate reads 'Vào trường · Đi học'")
	check(morning.students.size() == Morning.STUDENTS, "%d students on the road to school" % morning.students.size())
	var before := []
	for student in morning.students:
		before.append([student.body, student.body.global_position.distance_to(Morning.GATE)])
	await frames(180)
	var closer := 0
	for entry in before:
		if not is_instance_valid(entry[0]) or entry[0].global_position.distance_to(Morning.GATE) < entry[1]:
			closer += 1
	check(closer == before.size(), "The students walk towards the gate (%d/%d)" % [closer, before.size()])
	# The student who lost a card on the way.
	check(morning.lost_student != null and morning.bench_at != Vector3.ZERO, "A student by a stone bench on the way")
	morning.meet_student()
	await talk(town, 0)
	await talk(town, 0)
	await talk(town, 0)
	check(morning.card_state == "looking" and morning.lost_card.visible, "Stopped to help: the card is somewhere by the bench")
	var minutes_before: int = town.minutes
	morning.pick_card()
	check(morning.card_state == "found" and town.minutes == minutes_before + Morning.SEARCH_MINUTES, "Found, %d minutes spent" % Morning.SEARCH_MINUTES)
	morning.meet_student()
	await talk(town, 0)
	check(State.has(morning.gear, "helped_student_card") and State.relation(morning.gear, "student_card") == 1 and town.story.view == null, "Given back: a flag and +1")
	# The notice board by the gate.
	morning.read_notice()
	await card(morning, 2)
	await card(morning, 0)
	await card(morning, 3)
	check(State.has_note(morning.gear, "lost_property") and not morning.choices.is_open(), "The notice board: lost property noted")
	check(Gear.read().flags.get("helped_student_card", false), "The morning's choices are saved")
	var saved: int = town.story.gear.minutes
	var then: int = town.minutes
	town.spend(5)
	var now: int = town.minutes
	check(now == then + 5 and town.story.gear.minutes == saved, "Time passes but Day 1's saved clock is kept")
	town.story._gate()
	var school: Node3D = null
	for i in range(2000):
		# Through the loading card (loading_screen.gd): up to 40 s.
		await create_timer(0.02).timeout
		if current_scene != null and current_scene != town and current_scene.get("school_day") != null:
			school = current_scene
			break
	check(school != null, "Through the gate: the school by day")
	if school != null:
		for i in range(40):
			await physics_frame
		check(school.school_day.clock_text() == "%02d:%02d" % [now / 60, now % 60], "The school keeps the town's time (%s)" % school.school_day.clock_text())
		check(school.school_day.subjects.map(func(s: Dictionary) -> String: return s.id) == Gear.read().today_subjects, "The morning's four subjects are the day's")
		check(not has_meta("school_day_minute"), "The handed-over time is used once")
	if had_save:
		var file := FileAccess.open(Gear.PATH, FileAccess.WRITE)
		file.store_buffer(saved_bytes)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
