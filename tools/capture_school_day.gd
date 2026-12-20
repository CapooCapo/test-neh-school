extends SceneTree
# Ngày 2 · Ở trường, photographed: the gate, A-103 with the class, the questions and the
# teacher's follow-up, the seatmate, the 09:00 break (corridor, vending machine, the worried friend),
# the 11:00 notice, the lunch list and the lunch break's places (canteen and a table, club room,
# long jump, lab bench and its inspection, comics panels, notice board, library), a hinted question
# in Tiết 3, the group's talk at 16:15 and the list after school.
# godot --path . --fixed-fps 60 --resolution 1280x720 --script tools/capture_school_day.gd
const SchoolDay := preload("res://scripts/day/school_day.gd")
const Canteen := preload("res://scripts/day/canteen.gd")
const ClubRoom := preload("res://scripts/day/club_room.gd")
const LongJump := preload("res://scripts/day/long_jump.gd")
const LabRoom := preload("res://scripts/day/lab_room.gd")

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func shot(path: String) -> void:
	await create_timer(0.4).timeout
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func look(player: CharacterBody3D, from: Vector3, at: Vector3, eye := 1.62) -> void:
	player.global_position = from
	var flat := at - from
	player.rotation.y = atan2(-flat.x, -flat.z)
	player.camera.rotation = Vector3(atan2(at.y - from.y - eye, Vector2(flat.x, flat.z).length()), 0, 0)

func until(day: Node, check: Callable, limit := 900) -> void:
	for i in range(limit):
		if check.call(): return
		await physics_frame

func run() -> void:
	set_meta("school_day", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	for i in range(150): await physics_frame
	var player: CharacterBody3D = school.player
	var day: Node = school.school_day
	look(player, SchoolDay.START, Vector3(1.5, 1.6, 40))
	await shot("docs/school-day-gate.png")
	look(player, Vector3(14.5, 0.05, 4.4), Vector3(14.5, 1.0, -6))
	await shot("docs/school-day-class.png")
	print("people in class time: ", day.life.population())
	player.set_physics_process(false)
	look(player, Vector3(-14.5, 0.05, 4.6), Vector3(-14.5, 1.0, -6))
	await shot("docs/school-day-other-class.png")
	look(player, Vector3(-14.5, 3.95, 4.6), Vector3(-14.5, 4.9, -6))
	await shot("docs/school-day-floor2-class.png")
	look(player, Vector3(-29.5, 0.05, 4.6), Vector3(-29.5, 1.0, -6))
	await shot("docs/school-day-staff.png")
	player.set_physics_process(true)
	player.global_position = Vector3(14.5, 0.05, 4.4)
	day.sit()
	await until(day, func() -> bool: return day.quiz.is_open())
	await shot("docs/school-day-quiz.png")
	day.quiz.choose((day.quiz.right_slot() + 1) % 4)
	await shot("docs/school-day-answer.png")
	day.quiz.advance()
	for i in range(2):
		day.quiz.choose(day.quiz.right_slot())
		day.quiz.advance()
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-followup.png")
	day.card.pick(2)
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-seatmate.png")
	day.card.pick(3)
	await until(day, func() -> bool: return day.step == SchoolDay.Step.RECESS and not day.busy)
	player.set_physics_process(false)
	look(player, Vector3(10.5, 0.05, 8.6), Vector3(18.0, 1.2, 5.6))
	await shot("docs/school-day-recess.png")
	look(player, SchoolDay.VENDING + Vector3(-1.2, 0, 2.4), SchoolDay.VENDING + Vector3(0, 1.0, 0))
	await shot("docs/school-day-vending.png")
	day.talk_worried()
	await shot("docs/school-day-worried.png")
	player.set_physics_process(true)
	day.sit()
	await until(day, func() -> bool: return day.quiz.is_open())
	for i in range(3):
		day.quiz.choose(day.quiz.right_slot())
		day.quiz.advance()
	for pick in [2, 2]:
		await until(day, func() -> bool: return day.card.is_open())
		day.card.pick(pick)
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-lab-notice.png")
	day.card.pick(2)
	await until(day, func() -> bool: return day.step == SchoolDay.Step.BREAK and not day.busy)
	await create_timer(2.4).timeout
	await shot("docs/school-day-lunch-text.png")
	day.phone.toggle()
	await until(day, func() -> bool: return day.phone.is_open() and not day.phone.phone.locked)
	await create_timer(1.0).timeout
	day.phone.phone.open_thread("nhom")
	await create_timer(0.8).timeout
	await shot("docs/school-day-lunch-chat.png")
	day.phone.toggle()
	await create_timer(0.8).timeout
	# Placed by hand from here on: physics would drop the camera between shots.
	player.set_physics_process(false)
	look(player, Vector3(14.5, 0.05, 1.5), Vector3(14.5, 1.2, 8))
	await shot("docs/school-day-noon.png")
	print("people at lunch: ", day.life.population())
	look(player, Vector3(0.0, 0.05, 58.0), Vector3(0.0, 1.0, 30.0))
	await shot("docs/school-day-yard-break.png")
	look(player, Vector3(-28.0, 0.05, 7.6), Vector3(0.0, 1.2, 7.6))
	await shot("docs/school-day-corridor-break.png")
	look(player, Vector3(26.0, 0.05, 54.5), Vector3(31.5, 0.8, 36))
	await shot("docs/school-day-canteen.png")
	look(player, Canteen.COUNTER + Vector3(0, 0.05, 2.0), Canteen.COUNTER + Vector3(0, 1.1, 0))
	day.open_menu()
	await shot("docs/school-day-menu.png")
	day.card.pick(0)
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-table.png")
	day.card.pick(4)
	await until(day, func() -> bool: return day.card.is_open())
	day.card.pick(0)
	day.lunch_main = ""
	look(player, Vector3(-26.0, 3.95, 49.0), Vector3(-36.0, 4.4, 38.5))
	await shot("docs/school-day-club.png")
	look(player, Vector3(-28.6, 3.95, 42.2), Vector3(-34.0, 4.8, 33.0))
	await shot("docs/school-day-club-chess.png")
	look(player, Vector3(-28.8, 3.95, 47.8), Vector3(-36.5, 4.4, 43.0))
	await shot("docs/school-day-club-comics.png")
	look(player, Vector3(-27.2, 3.95, 49.6), Vector3(-34.5, 4.3, 54.5))
	await shot("docs/school-day-club-jump.png")
	look(player, Vector3(-31.5, 3.95, 52.5), ClubRoom.MEMORY)
	await shot("docs/school-day-memory.png")
	look(player, LongJump.RUN_START + Vector3(-3.0, 0.05, 3.0), Vector3(LongJump.LANE_X, 0.2, 58))
	await shot("docs/school-day-longjump.png")
	look(player, Vector3(29.5, 3.95, 5.0), Vector3(29.5, 4.6, -8.0))
	await shot("docs/school-day-lab-room.png")
	look(player, LabRoom.TASK + Vector3(-1.0, 0.05, 2.4), LabRoom.TASK + Vector3(0, 0.9, 0))
	await shot("docs/school-day-lab.png")
	day.circuit.open()
	await shot("docs/school-day-circuit.png")
	day.circuit.enter(["R", "=", "R₁", "+", "R₂"])
	day.circuit.enter(["I", "=", "U", "/", "R"])
	await shot("docs/school-day-circuit-current.png")
	day.circuit.close()
	day.ask_lab()
	await until(day, func() -> bool: return day.card.is_open())
	day.card.pick(0)
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-lab-inspect.png")
	day.card.pick(SchoolDay.PARTS.size() + 1)
	day.lunch_main = ""
	day.meet_artist()
	await until(day, func() -> bool: return day.card.is_open())
	day.card.pick(0)
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-comics.png")
	day.card.pick(day.card.buttons.filter(func(b: Button) -> bool: return b.visible).size() - 1)
	look(player, SchoolDay.NOTICE + Vector3(-1.0, 0.05, 3.0), SchoolDay.NOTICE + Vector3(0, 1.4, 0))
	await shot("docs/school-day-notice.png")
	look(player, Vector3(-26.0, 0.05, 25.0), Vector3(-36.0, 1.1, 15.5))
	await shot("docs/school-day-library.png")
	look(player, Vector3(-28.6, 0.05, 19.6), Vector3(-35.5, 0.7, 27.5))
	await shot("docs/school-day-library-reading.png")
	look(player, Vector3(-31.3, 0.05, 20.0), Vector3(-31.3, 1.3, 9.0))
	await shot("docs/school-day-library-stacks.png")
	look(player, Vector3(-30.4, 0.05, 25.2), Vector3(-27.6, 1.0, 28.8))
	await shot("docs/school-day-library-desk.png")
	look(player, Vector3(-26.4, 0.05, 53.0), Vector3(-30.6, 1.3, 47.4))
	await shot("docs/school-day-guard-room.png")
	look(player, Vector3(-30.5, 0.05, 25.6), Vector3(-27.6, 1.0, 28.6))
	day.searching = true
	day.take_clue("library")
	await shot("docs/school-day-clue.png")
	day.card.pick(0)
	day._call_back()
	player.set_physics_process(true)
	day.sit()
	await until(day, func() -> bool: return day.card.is_open())
	day.card.pick(1)
	await until(day, func() -> bool: return day.quiz.is_open())
	await shot("docs/school-day-hint.png")
	for i in range(3):
		day.quiz.choose(day.quiz.right_slot())
		day.quiz.advance()
	for pick in [2, 0]:
		await until(day, func() -> bool: return day.card.is_open())
		day.card.pick(pick)
	await until(day, func() -> bool: return day.quiz.is_open())
	for i in range(3):
		day.quiz.choose(day.quiz.right_slot())
		day.quiz.advance()
	await until(day, func() -> bool: return day.card.is_open())
	day.card.pick(2)
	await until(day, func() -> bool: return day.hangout == "asked" and not day.busy)
	await create_timer(1.0).timeout
	await shot("docs/school-day-hangout.png")
	day.phone.toggle()
	await until(day, func() -> bool: return day.phone.is_open() and not day.phone.phone.locked)
	await create_timer(1.0).timeout
	day.phone.phone.open_thread("nhom")
	await create_timer(0.8).timeout
	await shot("docs/school-day-hangout-chat.png")
	day.phone._on_reply(0)
	await until(day, func() -> bool: return day.step == SchoolDay.Step.DISCUSS and day.card.is_open() and not day.busy)
	await shot("docs/school-day-discuss.png")
	for i in range(day.story.get("discussion", []).size()):
		await until(day, func() -> bool: return day.card.is_open())
		day.card.pick(0)
		await process_frame
	await until(day, func() -> bool: return day.card.is_open())
	await shot("docs/school-day-choice.png")
	day.card.pick(1)
	await create_timer(1.0).timeout
	await shot("docs/school-day-after.png")
	quit()
