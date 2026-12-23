extends SceneTree
# The safe (scripts/cement/cement_safe.gd; its code: validate_torn_note.gd): the keypad turns a
# wrong code away (a game minute) and opens on the right one; caught before the photo is taken, the safe is shut again;
# the photo is taken, saved and turned over to its date; put away, the chapter ends. The code is
# drawn anew each night and kept through a restore.
# godot --headless --path . --fixed-fps 60 --script tools/validate_cement_safe.gd
const OldPhoto := preload("res://scripts/cement/old_photo.gd")
const CementSafe := preload("res://scripts/cement/cement_safe.gd")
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
	for i in range(count):
		await physics_frame

# Esc as the player presses it, through the whole input chain.
func escape() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)
		await process_frame

func run() -> void:
	# The bag comes from the save and the night's pay goes into it: put the real one back after.
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh())
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(20)
	var night: Node = school.cement_night
	var safe: Node = night.safe_part
	var player: CharacterBody3D = school.player
	night.guard.stop()
	var code: String = night.state.code
	check(code.length() == 4 and code.is_valid_int() and code != code[0].repeat(4), "A four-digit code: " + code)
	var codes := {}
	for i in range(20): codes[CementSafe.random_code()] = true
	check(codes.size() > 15, "The code differs from night to night (%d of 20)" % codes.size())
	night.state.photo = true
	night.state.retaken = true
	night.state.found = ["door", "clock", "board", "plant"]
	night.state.visited = ["door", "clock", "board", "plant"]
	night._apply_state()
	# Through the cement.
	night.state.axe = true
	night.state.wall = true
	night._apply_state()
	await frames(2)
	check(night.wall.is_open() and night.step() == 6, "Wall broken through: next the safe")
	check(not night._hint().contains(code) and not night._hint().contains(" ".join(code.split(""))), "The hint does not give the code away: " + night._hint())
	check(safe.use.visible and safe.use.prompt.contains("Nhập mã"), "The safe asks for its code")
	player.global_position = Vector3(-34.5, 0.05, -45.8)
	night._save("test")
	safe._use()
	check(safe.keypad.is_open() and night.ui_open(), "E at the safe: the keypad, game paused")
	await escape()
	check(not safe.keypad.is_open(), "A real Esc closes the keypad (nothing else takes the key)")
	safe._use()
	var before: float = night.minute()
	var wrong := "1234" if code != "1234" else "4321"
	for key in wrong.split(""): safe.keypad.press(key)
	safe.keypad.press("✓")
	check(not night.state.opened and night.minute() - before > 0.9, "A wrong code: shut, a minute lost")
	for key in code.split(""): safe.keypad.press(key)
	safe.keypad.press("✓")
	await frames(60)
	check(night.state.opened and not safe.keypad.is_open(), "The right code: it opens")
	await frames(90)
	check(absf(safe.door.rotation.y - CementSafe.DOOR_OPEN) < 0.05, "The door swings open")
	# Caught now: the safe is shut again (it was not open at the save).
	night.guard.guard.caught.emit()
	await frames(int(night.FAIL_SECONDS * 60) + 10)
	check(not night.state.opened and safe.door_goal == 0.0, "Caught: back to the save, safe shut")
	check(night.state.code == code, "The same code after the restore")
	safe.open_door()
	safe._use()
	check(night.state.safe and night.checkpoint.state.safe and night.step() == 7, "Taking the photo saves; the night's steps are done")
	check(safe.card.is_open() and not safe.inside_photo.visible, "The photo is held up, gone from the safe")
	safe.card.turn_over()
	await frames(30)
	check(safe.card.showing_back and safe.card.back.visible and safe.card.back_text.text == "13/12/2010", "Turned over: 13/12/2010")
	check(not night.ending.is_open(), "No ending while the photo is still held up")
	safe.card.close()
	await frames(10)
	check(Gear.read().money == Gear.START_MONEY + Gear.NIGHT_PAY and night.ending.line.text.contains("150$"), "The night's pay is in the save and on the last screen")
	check(Gear.read().bag.is_empty() and Gear.read().camera, "Axe, cans and phone are not taken home as goods")
	check(night.ending.is_open() and night.ui_open() and night.locks_player() and not night.hud.visible, "Photo put away: the chapter ends, the game held")
	check(not night.guard.guard.sensing, "The guard no longer looks for anyone")
	check(not night.ending.ready_to_leave(), "Enter does nothing while the screen fades in")
	await frames(200)
	check(night.ending.ready_to_leave() and night.ending.title.text.contains("Căn phòng bị bịt"), "Then Enter goes back to the menu")
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else:
		FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
