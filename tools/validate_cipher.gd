extends SceneTree
# Checks the cipher logic, then runs a small smoke test of the Cipher app.
#   godot --headless --path . --script tools/validate_cipher.gd
const Logic := preload("res://scripts/computer/cipher_logic.gd")
const AppCipher := preload("res://scripts/computer/app_cipher.gd")
# Long enough for letter counting to be reliable; nothing here is story text.
const SAMPLES := [
	"This is a sample message for the cipher app. Replace it with a real clue when the story is ready, and keep it long enough for the letter counts to be useful.",
	"The market opens before sunrise and the vendors lay out their goods on long wooden tables while the street slowly fills with people.",
	"A good password is easy for you to remember and hard for anyone else to guess, so choose a phrase rather than a single word.",
	"Records from the old office were copied onto paper, sorted into boxes and carried across the river on a small boat.",
]
var failures := 0
var solved_count := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	logic_checks()
	await app_checks()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func logic_checks() -> void:
	check(Logic.shift_text("Hello, World! 123 Đà", 3) == "Khoor, Zruog! 123 Đà", "shift keeps case, punctuation, digits and non-ASCII letters")
	check(Logic.shift_text("A", -1) == "Z", "shifting back from A wraps to Z")
	check(Logic.shift_text("abc", 27) == "bcd", "a shift of 27 is a shift of 1")
	check(Logic.shift_text("abc", 26) == "abc", "a shift of 26 changes nothing")
	for i in range(SAMPLES.size()):
		var text: String = SAMPLES[i]
		var broken := 0
		for amount in range(-30, 31):
			if Logic.decode(Logic.shift_text(text, amount), amount) != text:
				broken += 1
		check(broken == 0, "sample %d: decode undoes shift_text for every amount from -30 to 30" % i)
	check(Logic.letter_counts("aA")[0] == 2, "counting ignores case")
	check(Logic.letter_total(Logic.letter_counts("Hello, World! 123")) == 10, "only letters are counted")
	var shares: PackedFloat32Array = Logic.frequencies(Logic.letter_counts(SAMPLES[0]))
	var sum := 0.0
	for value in shares:
		sum += value
	check(absf(sum - 100.0) < 0.01, "frequencies add up to 100 percent")
	var plain_score: float = Logic.chi_squared(Logic.letter_counts(SAMPLES[0]))
	var rot13_score: float = Logic.chi_squared(Logic.letter_counts(Logic.shift_text(SAMPLES[0], 13)))
	check(plain_score < rot13_score, "English text scores closer to English than the same text shifted by 13")
	for i in range(SAMPLES.size()):
		var misses := 0
		for amount in range(Logic.ALPHABET):
			if Logic.best_shift(Logic.shift_text(SAMPLES[i], amount)) != amount:
				misses += 1
		check(misses == 0, "sample %d: best_shift recovers all 26 shifts" % i)
	check(Logic.letter_total(Logic.letter_counts("")) == 0, "empty text has no letters")
	check(Logic.best_shift("") == 0, "best_shift on empty text returns 0")
	check(Logic.best_shift("123 !?") == 0, "best_shift on text without letters returns 0")
	check(is_inf(Logic.chi_squared(Logic.letter_counts("123"))), "no letters gives an infinite score")

func app_checks() -> void:
	var app := AppCipher.new()
	app.size = Vector2(552, 360)
	root.add_child(app)
	await process_frame
	app.solved.connect(func(_id): solved_count += 1)
	check(app.shift == 0, "app starts at shift 0")
	var right := InputEventKey.new()
	right.keycode = KEY_RIGHT
	right.pressed = true
	app._gui_input(right)
	check(app.shift == 1, "right arrow raises the shift")
	var left := InputEventKey.new()
	left.keycode = KEY_LEFT
	left.pressed = true
	app._gui_input(left)
	app._gui_input(left)
	check(app.shift == 25, "left arrow below 0 wraps to 25")
	check(not app.is_solved, "wrong shifts do not solve it")
	app.set_shift(app.answer)
	check(app.is_solved, "the right shift solves it")
	check(solved_count == 1, "the solved signal fired once")
	app.set_shift(app.answer + 1)
	app.set_shift(app.answer)
	check(solved_count == 1, "the solved signal does not fire again")
	check(Logic.best_shift(app.cipher) == app.answer, "the hint finds the real shift")
	await process_frame
	app.queue_free()
