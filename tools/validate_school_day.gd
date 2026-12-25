extends SceneTree
# Ngày 2 · Ở trường (the Ngày 2 flow), part 1: the chapter in the menu, daylight, the question bank,
# students in the yard, friends and classmates, the desks of A-103, Tiết 1 (one question,
# explained, the seatmate's whispers, no follow-up and no choices), the 09:00
# break in the corridor (the worried friend, the vending machine), Tiết 2 (the careful friend's
# homework, SQ01), the lab teacher's notice at 11:00 and lunch at 12:00.
# Part 2: lunch (the list, the clues outside the limit, the canteen and a table, one main activity
# and one short one), 13:00, Tiết 3 (called on, with a hint), the afternoon break's cards, Tiết 4
# (group work), 16:15 (the group's talk), after school (homework with a hint, the lab's repair step
# by step, chess, the comics' panels, the long jump) and out into the town.
# The player's own save (user://night_gear.cfg) is put back afterwards.
# godot --headless --path . --fixed-fps 60 --script tools/validate_school_day.gd
const Progress := preload("res://scripts/game_progress.gd")
const SchoolDay := preload("res://scripts/day/school_day.gd")
const Gear := preload("res://scripts/night_gear.gd")
const State := preload("res://scripts/day/day_state.gd")
const LongJump := preload("res://scripts/day/long_jump.gd")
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

func face(player: CharacterBody3D, at: Vector3) -> void:
	var flat := at - player.global_position
	player.rotation.y = atan2(-flat.x, -flat.z)
	player.camera.rotation = Vector3(atan2(at.y - player.camera.global_position.y, Vector2(flat.x, flat.z).length()), 0, 0)

func wait_quiz(day: Node, open: bool, limit := 900) -> bool:
	for i in range(limit):
		if day.quiz.is_open() == open:
			return true
		await physics_frame
	return day.quiz.is_open() == open

func wait_card(day: Node, limit := 900) -> bool:
	for i in range(limit):
		if day.card.is_open():
			return true
		await physics_frame
	return day.card.is_open()

# Answers when called on, picks right or wrong, then reads every page of the explanation.
func answer(day: Node, rights: Array) -> void:
	for ok in rights:
		if day.quiz.stage == "call":
			day.quiz.choose(0)
			await frames(2)
		var slot: int = day.quiz.right_slot()
		var wrong := (slot + 1) % 4
		while day.quiz.buttons[wrong].disabled:
			wrong = (wrong + 1) % 4
		day.quiz.choose(slot if ok else wrong)
		await frames(2)
		while day.quiz.is_open() and day.quiz.stage in ["explain", "small"]:
			day.quiz.advance()
			await frames(2)

# Waits for the next card, then picks.
func pick(day: Node, index := 0) -> void:
	await wait_card(day)
	await frames(2)
	day.card.pick(index)
	await frames(2)

func card_index(day: Node, text: String) -> int:
	for i in range(day.card.buttons.size()):
		if day.card.buttons[i].visible and day.card.buttons[i].text.contains(text):
			return i
	return -1

func struck(day: Node) -> int:
	return day.quiz.buttons.filter(func(b: Button) -> bool: return b.disabled).size()

func run() -> void:
	had_save = FileAccess.file_exists(Gear.PATH)
	if had_save:
		saved_bytes = FileAccess.get_file_as_bytes(Gear.PATH)
	var fresh := Gear.fresh()
	fresh.money = 10
	Gear.write(fresh)
	var index := Progress.index_of("day2")
	check(index >= 0 and index == Progress.index_of("night0") and Progress.CHAPTERS[index].part == "day2", "The school day opens the dream chapter, Night 0's")
	check(Progress.PARTS.day2[1] == "res://scenes/school_runtime.tscn" and Progress.PARTS.day2[2] == "school_day" and Progress.METAS.has("school_day"), "It enters the school with its own meta")
	var bank := SchoolDay.load_bank()
	var ids := []
	var sound := true
	for subject in bank:
		ids.append(subject.id)
		for item in subject.questions:
			var answers: Array = item.a
			var unique := {}
			for a in answers: unique[a] = true
			sound = sound and answers.size() == 4 and unique.size() == 4 and str(item.get("why", "")) != "" and str(item.q) != ""
		sound = sound and subject.questions.size() >= 8
		for item in subject.get("big", []):
			var unique := {}
			for a in item.a: unique[a] = true
			sound = sound and item.a.size() == 4 and unique.size() == 4 and item.notes.size() == 4 and str(item.explain) != ""
		sound = sound and subject.get("big", []).size() >= 3
	check(ids == ["ly", "hoa", "sinh", "toan", "giaithuat", "laptrinh", "su"], "Seven subjects: lý, hóa, sinh, toán, giải thuật, lập trình, sử")
	check(sound, "Every subject has 8+ small and 3+ theory questions, four different answers, explained")
	check(SchoolDay.PERIODS.size() == 4 and SchoolDay.clock_of(SchoolDay.MORNING) == "07:30" and SchoolDay.clock_of(SchoolDay.RECESS) == "09:00" and SchoolDay.clock_of(SchoolDay.AFTERNOON_ENDS) == "16:15", "Timetable: 2 periods + 09:00 break, lunch, 2 periods, out at 16:15")

	set_meta("school_day", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(30)
	var day: Node = school.school_day
	check(day != null and school.cement_night == null, "The school day is running, not Night 2")
	var player: CharacterBody3D = school.player
	var sun: DirectionalLight3D = school.get_node("Atmosphere/Moonlight")
	await process_frame
	check(is_equal_approx(sun.light_energy, 1.5) and school.normal_environment.sky.sky_material is ProceduralSkyMaterial, "Daylight: a blue sky and the sun up")
	check(day.clock_text().begins_with("06:3"), "Without the town, the day starts at 06:30 (%s)" % day.clock_text())
	check(day.goal() == "Tới lớp A-103 cùng các bạn" and school.progression.current_goal() == day.goal(), "First goal: walk to A-103")
	check(player.inventory.filter(func(k: String) -> bool: return k != "").is_empty(), "No torch or chalk in the bag by day")
	var four := {}
	for subject in day.subjects: four[subject.id] = true
	check(day.subjects.size() == 4 and four.size() == 4, "Four periods, four subjects (%s)" % ", ".join(day.subjects.map(func(s: Dictionary) -> String: return s.title)))
	var desks := 0
	for batch in school.get_node("RuntimeGeometry").get_children():
		if batch.get_meta("realm_category", -1) != 2: continue
		for pose in batch.multimesh.placements:
			var at: Vector3 = batch.global_transform * pose.origin
			if school.progression.in_lure_room(at) and pose.basis.get_scale().length() > 0.01:
				desks += 1
	check(desks >= 40, "A-103 keeps its desks and chairs by day (%d pieces)" % desks)
	check(day.crowd.friends.size() == 3 and day.crowd.classmates.size() == SchoolDay.CLASSMATES, "Three friends and %d classmates" % SchoolDay.CLASSMATES)
	var yard: Array = []
	for walker in day.crowd.walkers:
		if not day.crowd.friends.has(walker.body):
			yard.append([walker.body, walker.body.global_position])
	check(yard.size() == SchoolDay.YARD_STUDENTS, "%d students crossing the yard" % yard.size())
	var minute_before: float = day.minute
	await frames(240)
	var moved := 0
	for entry in yard:
		if not is_instance_valid(entry[0]) or entry[0].global_position.distance_to(entry[1]) > 2.0:
			moved += 1
	check(moved >= yard.size() - 1, "The yard's students walk in (%d/%d moved)" % [moved, yard.size()])
	check(day.minute > minute_before + 2.0, "The clock runs while walking (%.1f → %.1f)" % [minute_before, day.minute])

	player.global_position = Vector3(14.5, 0.05, 0.0)
	await frames(3)
	check(day.step == SchoolDay.Step.SIT and day.goal() == "Ngồi vào chỗ của bạn", "Inside A-103: sit down")
	player.global_position = Vector3(14.5, 0.05, SchoolDay.MY_SEAT.z + 0.4)
	face(player, day.seat_item.global_position)
	await frames(2)
	check(player.get_interaction_target() == day.seat_item, "The seat answers E")
	day.seat_item.interact(player)
	await frames(2)
	check(day.seated and day.step == SchoolDay.Step.LESSON and school.progression.controls_player(), "Seated: the player is held in the chair")
	# Tiết 1.
	check(await wait_quiz(day, true), "Tiết 1's questions open")
	check(day.minute >= SchoolDay.MORNING and day.crowd.teacher != null and day.period == 0, "07:30 or later, a teacher at the board (%s)" % day.clock_text())
	check(school.progression.panel_visible() and not school.simulation_active(), "The questions pause the day")
	var shown: Array = day.quiz.buttons.filter(func(b: Button) -> bool: return b.visible)
	check(day.quiz.stage == "call" and day.quiz.question.text == day.line("called_on", "") and day.quiz.name_tag.text == day.subjects[0].teacher and shown.size() == 3, "First the teacher calls: '%s', answer / hint / don't know" % day.quiz.question.text)
	day.quiz.choose(0)
	await frames(2)
	check(day.quiz.stage == "ask" and day.quiz.header.text.contains("Câu hỏi") and day.quiz.questions.size() == 1 and day.quiz.is_big() and struck(day) == 0, "Then one question, all four answers open")
	var big: Dictionary = day.quiz.questions[0]
	var wrong_slot: int = (day.quiz.right_slot() + 1) % 4
	var wrong_text := str(day.quiz.buttons[wrong_slot].text)
	var wrong_note := str(big.notes[day.quiz.order[wrong_slot]])
	day.quiz.choose(wrong_slot)
	await frames(2)
	check(day.quiz.stage == "explain" and not day.quiz.cards.visible and day.quiz.verdict.text.contains("Chưa đúng"), "Wrong: the explanation is a dialogue of its own, the answer cards go away")
	check(day.quiz.question.text.contains(wrong_text) and day.quiz.question.text.contains(wrong_note) and day.quiz.go.visible, "Page 1: what the picked answer means")
	await frames(400)
	check(day.quiz.is_open(), "No timer: the explanation stays until the player goes on")
	day.quiz.advance()
	await frames(2)
	check(day.quiz.question.text.contains(str(big.a[0])) and day.quiz.question.text.contains(str(big.explain)) and not day.quiz.verdict.visible, "Page 2: the right answer and why")
	day.quiz.advance()
	await frames(2)
	check(not day.quiz.is_open() and day.right == 0 and day.asked == 1 and int(day.gear.knowledge) == 0, "Wrong: no kiến thức (%d)" % int(day.gear.knowledge))
	var picked_any := false
	var whispered := false
	var heard := false
	for i in range(1200):
		if day.step == SchoolDay.Step.RECESS and not day.busy:
			break
		picked_any = picked_any or day.card.is_open()
		var sub: Label = school.progression.subtitle_label
		whispered = whispered or sub.visible and sub.text.begins_with(State.who(day.story, "seatmate") + " (thì thầm)")
		heard = heard or day.whispering and day.whisper.playing
		await physics_frame
	check(whispered and not picked_any, "After Tiết 1 the seatmate whispers, nothing to pick")
	check(heard and not day.whispering, "The whispering is heard while he talks, quiet after")
	check(day.step == SchoolDay.Step.RECESS and day.clock_text().begins_with("09:0"), "09:00 · the break (%s)" % day.clock_text())
	check(not day.seated and day.door_spot.visible and day.chatter_spot.visible and day.vending_spot.visible, "Out in the corridor: a friend at the door, a classmate, the vending machine")
	check(day.life.mode == "break" and day.crowd.classmates.is_empty(), "The 09:00 break fills the corridors and yard (%d)" % day.life.population())
	check(day.target().distance_to(day.door_spot.global_position) < 0.1, "The marker points at the worried friend")
	check(day.phone != null and day.phone.phone.threads.has("nhom") and day.phone.schedule.list_box.get_child_count() == 9, "The phone at school: the group's chat and today's calendar")
	day.talk_worried()
	await frames(3)
	check(not day.card.is_open() and State.has(day.gear, "asked_friend_about_missing") and State.has_note(day.gear, "last_contact") and State.relation(day.gear, "worried") == 1, "The break has no menus: talking at the door gives a flag, a note, +1")
	day.use_vending()
	await frames(3)
	check(not day.card.is_open() and int(day.gear.money) == 9, "One press at the machine: a can, 1$ (%d$)" % int(day.gear.money))
	day.read_notice()
	await frames(3)
	check(not day.card.is_open() and State.has_note(day.gear, "activities"), "The notice board read in passing, noted")
	# Tiết 2.
	day.sit()
	check(await wait_card(day) and day.period == 1 and not day.quiz.is_open(), "Tiết 2: %s, a lecture with no question" % day.subjects[1].title)
	check(day.minute >= SchoolDay.RECESS_ENDS, "09:15 or later (%s)" % day.clock_text())
	check(day.card.heading.text == State.who(day.story, "careful"), "After Tiết 2: the careful friend")
	await pick(day, 1)
	await pick(day, 0)
	check(State.has(day.gear, "homework_open") and not day.homework_subject.is_empty(), "Homework taken on (SQ01, %s)" % day.homework_subject.get("title", ""))
	await wait_card(day)
	check(day.clock_text().begins_with("11:0") and day.card.heading.text == State.who(day.story, "lab_teacher"), "11:00 · the lab teacher's notice")
	await pick(day, 0)
	await pick(day, 0)
	check(State.has(day.gear, "asked_teacher_about_equipment") and State.has_note(day.gear, "equipment_list"), "Asked about the equipment: noted, not evidence")
	for i in range(600):
		if day.step == SchoolDay.Step.BREAK and not day.busy:
			break
		await physics_frame
	check(day.step == SchoolDay.Step.BREAK and day.clock_text().begins_with("12:0"), "12:00 · lunch (%s)" % day.clock_text())
	check(not day.seated and not school.progression.controls_player() and player.camera.position.y > 1.5, "Up from the chair and free to walk")
	check(day.crowd.classmates.is_empty() and day.crowd.teacher == null, "The class has gone")
	await frames(150)
	var said: Array = day.phone.phone.threads["nhom"].log
	check(not day.card.is_open() and String(said[-1].text).contains("câu lạc bộ"), "No list at lunch: the group texts instead (%s)" % said[-1].text)
	check(day.searching and day.library_spot.visible and day.target() != Vector3.INF, "The clue search is on, the marker on the nearest clue")
	await part_two(school, day, player)
	if had_save:
		var file := FileAccess.open(Gear.PATH, FileAccess.WRITE)
		file.store_buffer(saved_bytes)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)

func part_two(school: Node3D, day: Node, player: CharacterBody3D) -> void:
	check(day.life.mode == "break" and day.life.population() >= 120, "Students all over the school at lunch (%d)" % day.life.population())
	# The friends and the three clues: outside lunch's limit.
	day.talk_friends()
	await frames(3)
	check(not day.card.is_open(), "Talking to the friends in the corridor: no menu")
	for id in ["notice", "library", "club"]:
		day.take_clue(id)
		await pick(day)
	check(day.found.size() == 3 and Gear.read().school_clues.size() == 3 and day.lunch_main == "", "Three clues found, lunch's main activity still free")
	# The canteen and a table.
	day.minute = SchoolDay.NOON + 5.0
	day.open_menu()
	await pick(day, 0)
	await wait_card(day)
	check(int(day.gear.money) == 5 and day.ate and day.card.body.text.contains("Bàn bên cạnh"), "Lunch: 4$, something said at the next table (%d$ left)" % int(day.gear.money))
	check(day.card.buttons.size() >= 5, "Pick a table: three friends, the artist, alone")
	await pick(day, 1)
	await pick(day, 0)
	await pick(day, 0)
	check(State.has(day.gear, "lunch_with_careful") and State.has_note(day.gear, "equipment_numbers_more"), "Lunch with the careful friend: flag and note")
	check(day.lunch_main == "Căn-tin" and day.minute >= SchoolDay.LUNCH_MAIN_ENDS, "The canteen takes most of lunch (%s)" % day.clock_text())
	day.play_chess()
	await pick(day, 0)
	await wait_card(day)
	check(not day.chess.is_open() and day.hud.tip.text.contains("để sau giờ học"), "A second main activity is refused")
	day.use_library()
	await pick(day, 2)
	await pick(day, 0)
	check(day.lunch_extra and State.has_note(day.gear, "library_research"), "One short one after it: research at the library")
	day.use_vending()
	await frames(3)
	check(day.hud.tip.text.contains("không kịp"), "Nothing more fits")
	# 13:00: back to class.
	player.global_position = Vector3(14.5, 0.05, 4.0)
	day.minute = SchoolDay.AFTERNOON - 0.05
	for i in range(30):
		await physics_frame
		if day.step == SchoolDay.Step.BACK:
			break
	check(day.step == SchoolDay.Step.BACK and day.crowd.classmates.size() == SchoolDay.CLASSMATES and day.life.mode == "class", "13:00: the classes fill up again")
	day.sit()
	check(await wait_quiz(day, true) and day.period == 2 and day.quiz.stage == "call" and day.quiz.buttons[1].text == "Xin gợi ý", "Tiết 3: called on, answer / hint / don't know")
	day.quiz.choose(1)
	await frames(2)
	check(day.quiz.stage == "ask" and struck(day) == 2 and not day.quiz.buttons[day.quiz.right_slot()].disabled, "With a hint: two wrong answers struck out")
	var knowledge: int = int(day.gear.knowledge)
	await answer(day, [true])
	check(int(day.gear.knowledge) == knowledge + 1, "A hinted period is worth half (+1)")
	for i in range(600):
		if State.has_note(day.gear, "school_notice"):
			break
		await physics_frame
	check(day.clock_text().begins_with("14:30") and not day.card.is_open(), "14:30 · the afternoon break, no menu (%s)" % day.clock_text())
	check(String(day.phone.phone.threads["truong"].log[-1].text) == day.line("afternoon_notice", ""), "The school's notice comes to the phone, noted")
	await wait_card(day)
	check(day.period == 3 and day.card.heading.text.contains("Bài tập nhóm"), "Tiết 4: group work")
	knowledge = int(day.gear.knowledge)
	await pick(day, 0)
	check(not day.quiz.is_open() and State.has(day.gear, "group_work_joined") and int(day.gear.knowledge) == knowledge + 1, "Group work joined: +1 kiến thức, no question")
	for i in range(900):
		if day.hangout == "asked" and not day.busy:
			break
		await physics_frame
	check(day.step == SchoolDay.Step.AFTER and day.clock_text().begins_with("16:1") and day.right == 1 and day.asked == 2, "16:15 · out of class, free (%d/%d right today)" % [day.right, day.asked])
	check(not day.card.is_open() and day.crowd.classmates.is_empty() and String(day.phone.phone.threads["nhom"].log[-1].text).contains("chỗ cũ"), "No list: the group texts 'Ra chỗ cũ không?'")
	check(day.phone.phone.replies.get_child_count() == 2, "Two answers in the chat: Ok / Không đi")
	day.phone._on_reply(0)
	for i in range(600):
		if day.step == SchoolDay.Step.DISCUSS and day.card.is_open():
			break
		await physics_frame
	check(day.step == SchoolDay.Step.DISCUSS and player.global_position.y > 11.0 and day.crowd.friends.all(func(f: Node3D) -> bool: return f.visible and f.global_position.distance_to(player.global_position) < 4.0), "Ok: straight up to the rooftop with the group, the talk begins")
	for i in range(day.story.get("discussion", []).size()):
		await pick(day)
	await wait_card(day)
	check(day.card.buttons.size() == 3 and day.card.body.text.contains("✓"), "What the group has, then: go on, check first, or rest")
	await pick(day, 1)
	check(State.has(day.gear, "group_verify") and str(Gear.read().night_plan) == "", "Check first: kept; tonight is for the evening meeting")
	await frames(3)
	check(day.step == SchoolDay.Step.AFTER and not day.card.is_open(), "Then free until 17:30, no list")
	var walking: int = day.crowd.walkers.size()
	check(day.life.mode == "clubs" and day.life.population() >= 150 and walking >= 15, "After school the clubs are busiest: %d people, %d walking" % [day.life.population(), walking])
	# Huna's homework, with a hint.
	knowledge = int(day.gear.knowledge)
	day.ask_homework("careful")
	await wait_card(day)
	check(day.card.buttons[2].disabled, "Asking Huna herself is for the classmate's homework")
	await pick(day, 1)
	check(await wait_quiz(day, true) and day.quiz_mode == "homework" and struck(day) == 2, "Homework with a hint: %s" % day.homework_subject.get("title", ""))
	check(day.quiz.questions.size() == 1 and day.quiz.is_big() and day.quiz.name_tag.text == "Bài tập", "Homework is one big question")
	await answer(day, [true])
	check(not day.quiz.is_open(), "One answer and its explanation close the homework")
	await pick(day, 0)
	check(State.has(day.gear, "homework_completed") and int(day.gear.knowledge) == knowledge + 1, "Homework done: +1 kiến thức with the hint")
	# The lab's repair.
	var money: int = int(day.gear.money)
	day.ask_lab()
	await pick(day, 0)
	await wait_card(day)
	check(day.card.buttons[SchoolDay.PARTS.size()].disabled, "Inspect the parts before repairing")
	await pick(day, SchoolDay.PARTS.find(day.lab_fault))
	await wait_card(day)
	check(day.card.body.text.begins_with("Hỏng"), "The faulty part shows itself (%s)" % day.lab_fault)
	await pick(day, 0)
	await pick(day, SchoolDay.PARTS.size())
	await frames(5)
	check(day.circuit.is_open(), "The circuit's formula sheet")
	day.circuit.enter(["R", "=", "R₁", "+", "R₂"])
	day.circuit.enter(["I", "=", "U", "/", "R"])
	for i in range(2):
		day.circuit.choose(day.circuit.options.find(day.circuit.answer()))
	await wait_card(day)
	check(day.card.heading.text.begins_with("Nối mạch"), "Then the wiring")
	var wrong := -1
	for i in range(day.card.buttons.size()):
		var text: String = day.card.buttons[i].text
		if SchoolDay.WIRING.has(text) and text != SchoolDay.WIRING[0]:
			wrong = i
			break
	await pick(day, wrong)
	await wait_card(day)
	check(day.card.heading.text == "Sai cấu hình", "A wire in the wrong place: try again")
	await pick(day, 0)
	for part in SchoolDay.WIRING:
		await wait_card(day)
		await pick(day, card_index(day, part))
	await wait_card(day)
	check(day.lab_done and State.has(day.gear, "circuit_repair_completed") and int(day.gear.money) == money + SchoolDay.LAB_PAY, "The circuit runs: +%d$" % SchoolDay.LAB_PAY)
	check(day.lab.bulbs.all(func(b: MeshInstance3D) -> bool: return b.material_override != null and b.material_override.emission_enabled), "The bench's bulbs light up")
	await pick(day, 0)
	# Chess.
	day.play_chess()
	await pick(day, 0)
	await frames(2)
	check(day.chess.is_open() and day.chess.view.roster.size() == 1 and not school.simulation_active(), "Easy chess: one opponent, the day paused")
	day.chess.close()
	await wait_card(day)
	check(day.card.heading.text == "Sau ván cờ", "After the game: tactics, members, or done")
	await pick(day, 2)
	# The comics' panels, in order.
	day.meet_artist()
	await pick(day, 0)
	for slot in range(SchoolDay.COMIC_PANELS):
		await wait_card(day)
		await pick(day, card_index(day, day.line("comic_panel_%d" % (slot + 1), "khung tranh %d" % (slot + 1))))
	await wait_card(day)
	check(State.has(day.gear, "comics_completed") and State.has(day.gear, "comics_no_hint"), "The panels in order, no hint needed")
	await pick(day, 0)
	# The long jump, in competition.
	day.sign_up()
	await pick(day, 1)
	check(day.signed_up and day.jump_mode == "contest" and day.jump.tries_left == LongJump.TRIES, "The long jump: %d tries in competition" % LongJump.TRIES)
	day.start_jump()
	check(day.jump.armed, "At the runway: ready")
	player.global_position = LongJump.RUN_START + Vector3(0, 0.1, 0)
	player.rotation.y = 0.0
	player.camera.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	# A headless run has no captured mouse, so the body is driven here: a sprint down the runway
	# and a jump just before the board, with the real floor and collisions.
	player.set_physics_process(false)
	await frames(2)
	var jumped := false
	var dt := 1.0 / 60.0
	for i in range(400):
		var v := player.velocity
		v.z = -6.2
		v.x = 0.0
		v.y = 0.0 if player.is_on_floor() and v.y <= 0.0 else v.y - 9.8 * dt
		if not jumped and player.is_on_floor() and player.global_position.z < LongJump.BOARD_Z + 0.45:
			v.y = 4.6
			jumped = true
		player.velocity = v
		player.move_and_slide()
		await physics_frame
		if day.jump.tries_left < LongJump.TRIES:
			break
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	check(day.jump.tries_left == LongJump.TRIES - 1 and not day.jump.last_foul and day.jump.last > 2.5, "A run-up jump lands in the pit (%.2f m)" % day.jump.last)
	check(absf(float(Gear.read().long_jump_best) - day.jump.last) < 0.01, "The best jump is kept")
	day.jump.tries_left = 0
	day._on_jumped(day.jump.last, false)
	check(State.has(day.gear, "longjump_completed") and not day.signed_up, "Three tries: the competition is over")
	var kept := Gear.read()
	check(int(kept.knowledge) == int(day.gear.knowledge) and kept.notes.size() == day.gear.notes.size() and State.has(kept, "comics_completed"), "Flags, kiến thức and notes are saved (%d notes)" % kept.notes.size())
	# Home.
	# Saying no instead: nothing more to choose, free to go.
	var feet := player.global_position
	day.hangout = "asked"
	day.phone.ask("hangout", "Ba Rô", "Ra chỗ cũ không?", ["Ok", "Không đi"])
	day.phone._on_reply(1)
	await frames(10)
	check(day.hangout == "no" and day.step == SchoolDay.Step.AFTER and not day.card.is_open() and player.global_position.distance_to(feet) < 0.5, "Không đi: no more choices, still free where he is")
	day.go_home()
	var night: Node = null
	for i in range(2000):
		# Through the loading card (loading_screen.gd): up to 40 s.
		await create_timer(0.02).timeout
		if current_scene != null and current_scene != school:
			night = current_scene
			break
	# The day is the start of the dream: after school the school itself is loaded again for Night 0.
	check(night != null and night.scene_file_path == "res://scenes/school_runtime.tscn" and not has_meta("school_day") and not has_meta("school_evening"), "After school: back into the school for Night 0, not the town")
