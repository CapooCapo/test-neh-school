extends SceneTree
# Hiding in a steel locker or under a desk on Night 1: with a guard at the spot, a breath let out
# gets you pulled out; holding it (SPACE without a mic, silence on the mic) keeps you hidden, and
# the lungs give out if SPACE is held too long. The sheds own visit is covered in
# validate_cement_night.gd.
# godot --headless --path . --fixed-fps 60 --script tools/validate_hiding_breath.gd
const CementGuard := preload("res://scripts/cement/cement_guard.gd")
const HidingSpot := preload("res://scripts/hiding_spot.gd")
const Gear := preload("res://scripts/night_gear.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)

func frames(count: int) -> void:
	for i in range(count): await physics_frame

func hold_space(down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE
	key.pressed = down
	Input.parse_input_event(key)

# A guard standing at the spot, nothing to patrol; he only senses the player.
func stand_guard(night: Node, at: Vector3, look: Vector3) -> Node3D:
	night.guard.stop()
	night.guard.scripted = false
	night.guard.next_out = INF
	var g: Node3D = night.guard.guard
	g.place(at, look)
	g.hunting = true
	g.catch_on_sight = true
	g.sensing = true
	g.hearing_cap = CementGuard.HEARING_CAP
	g.run([])
	return g

func hide_in(player: CharacterBody3D, spot: Node3D) -> void:
	player.begin_hide(spot)
	spot.occupant = player

func wait_caught(night: Node, seconds: float) -> bool:
	for i in range(roundi(seconds * 60)):
		await physics_frame
		if night.locks_player():
			return true
	return night.locks_player()

func wait_restored(night: Node, player: CharacterBody3D) -> bool:
	for i in range(roundi(night.FAIL_SECONDS * 60) + 40):
		await physics_frame
		if not night.locks_player() and not player.is_hidden():
			return true
	return false

func run() -> void:
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh())
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(20)
	var night: Node = school.cement_night
	var player: CharacterBody3D = school.player
	# The one bar every hiding place shares.
	var meter: Control = school.find_children("*", "Control", true, false).filter(func(node): return node.has_method("breath_meter"))[0]
	night.tip_index = 99
	night.guard.stop()
	night.guard.next_out = INF
	var mic: Node = root.get_node("GameShell").mic
	var mic_enabled: bool = mic.enabled
	var mic_test: float = mic.test_level
	var locker: Node3D = null
	var table: Node3D = null
	for spot in school.get_node("HidingSpots").get_children():
		if locker == null and spot.kind == HidingSpot.Kind.LOCKER and spot.name.begins_with("HallA_0"):
			locker = spot
		if table == null and spot.kind == HidingSpot.Kind.TABLE and spot.name == "WarehouseTable":
			table = spot
	for spot in school.get_node("HidingSpots").get_children():
		if locker == null and spot.kind == HidingSpot.Kind.LOCKER: locker = spot
		if table == null and spot.kind == HidingSpot.Kind.TABLE: table = spot
	check(locker != null and table != null, "A steel locker and a desk to hide in (%s, %s)" % [locker.name if locker else "-", table.name if table else "-"])
	# Without a mic (or with it switched off) SPACE is the held breath.
	mic.enabled = false
	mic.test_level = NAN
	# The locker, no SPACE held, the guard at its door: pulled out after the grace.
	stand_guard(night, locker.approach_position(), locker.hide_position())
	hide_in(player, locker)
	var caught := await wait_caught(night, 2.0)
	check(caught, "A breath let out with the guard at the locker: caught")
	check(await wait_restored(night, player), "Back at the save, out of the locker")
	# Holding SPACE: stays hidden and the breath drains slowly.
	stand_guard(night, locker.approach_position(), locker.hide_position())
	hold_space(true)
	hide_in(player, locker)
	await frames(90)
	check(meter.breath_meter()[2] == "GIỮ SPACE ĐỂ IM LẶNG" and is_equal_approx(meter.breath_meter()[0], player.breath), "Without a mic the bar is the breath left and says SPACE")
	check(not night.locks_player() and player.holding_breath and player.breath < 100.0, "SPACE held at the locker: hidden, breath %.0f" % player.breath)
	hold_space(false)
	caught = await wait_caught(night, 2.0)
	check(caught, "Letting go of SPACE at the locker: caught")
	await wait_restored(night, player)
	# Held too long, the lungs give out (a cough) and the guard hears it.
	stand_guard(night, locker.approach_position(), locker.hide_position())
	hold_space(true)
	hide_in(player, locker)
	caught = await wait_caught(night, 8.0)
	check(caught and player.breath_exhausted, "SPACE held until the breath is gone: a cough gives you away")
	hold_space(false)
	await wait_restored(night, player)
	# Far enough off, a breath let out is not heard.
	stand_guard(night, locker.hide_position() + Vector3(4.0, 0.0, 0.0), locker.hide_position())
	hide_in(player, locker)
	await frames(90)
	check(not night.locks_player(), "A guard 4 m off does not hear a breath")
	player.end_hide()
	await frames(3)
	# Under the desk the same.
	stand_guard(night, table.approach_position(), table.hide_position())
	hide_in(player, table)
	caught = await wait_caught(night, 2.0)
	check(caught, "A breath let out with the guard at the desk: caught")
	await wait_restored(night, player)
	# With the mic on: silence holds it as long as the player likes; a sound gives them away.
	mic.enabled = true
	mic.test_level = -80.0
	stand_guard(night, locker.approach_position(), locker.hide_position())
	hide_in(player, locker)
	await frames(120)
	check(not night.locks_player() and player.holding_breath and player.breath == 100.0, "Silent on the mic at the locker: hidden, breath never drains")
	check(meter.breath_meter()[3] and meter.breath_meter()[0] < 10.0 and meter.breath_meter()[2] == "IM LẶNG", "The bar shows a quiet room")
	mic.test_level = 0.0
	await frames(3)
	check(meter.breath_meter()[0] > 99.0, "... and fills up with a sound")
	caught = await wait_caught(night, 2.0)
	check(caught, "A sound on the mic at the locker: caught")
	await wait_restored(night, player)
	check(meter.breath_meter().is_empty(), "Out of the locker the bar is gone")
	# A mic that gives only silence (headless has none): starting up it gives nobody away, then
	# SPACE takes over, and the next hide does not wait for it again.
	mic.test_level = NAN
	mic.player.stop()
	mic.dead = false
	stand_guard(night, locker.approach_position(), locker.hide_position())
	hide_in(player, locker)
	await frames(70)
	check(not night.locks_player() and mic.starting(), "The mic still starting up: not caught")
	caught = await wait_caught(night, 2.0)
	check(caught and mic.dead, "It never hears anything: SPACE is needed again")
	await wait_restored(night, player)
	mic.player.stop()
	stand_guard(night, locker.approach_position(), locker.hide_position())
	hide_in(player, locker)
	caught = await wait_caught(night, 1.0)
	check(caught, "The next hide needs SPACE at once")
	await wait_restored(night, player)
	# The room's hiss: one knock while measuring does not raise it.
	mic.calibrated = false
	mic.room_levels.clear()
	mic.level_db = -80.0
	mic.calibrate_left = mic.CALIBRATE_SECONDS
	for i in range(65):
		mic.measure(0.9 if i == 5 else 0.003, 1.0 / 60.0)
	check(mic.calibrated and mic.floor_db < -40.0, "One knock is not taken for the room's hiss (%.0f dB)" % mic.floor_db)
	if player.is_hidden():
		player.end_hide()
	hold_space(false)
	mic.enabled = mic_enabled
	mic.test_level = mic_test
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else:
		FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
