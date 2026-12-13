extends SceneTree
# godot --headless --path . --script tools/validate_vigenere.gd
const Vig := preload("res://scripts/computer/vigenere_logic.gd")
const SAMPLE := "The old school stood at the end of the lane, and for many years nobody walked past it without slowing down. Its windows were dark, its gate was chained, and the clock above the entrance had stopped at a quarter past four. Neighbours said that the caretaker still came on some evenings to check the doors, although nobody could remember seeing him arrive. A student who graduated long ago once wrote that the best lessons were taught in the corridor after the bell, when the teachers had gone home and the rooms were quiet. People still talk about the chess club that met on Fridays, about the library with its crooked shelves, and about the garden behind the gym where the first tree was planted. When the school closed, the records were boxed and carried away, and what remained was mostly dust, a few chairs, and a notice board with papers that nobody had taken down for years and years."
var failures := 0

func check(label: String, ok: bool) -> void:
	if ok:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _init() -> void:
	run()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func run() -> void:
	check("textbook example: ATTACKATDAWN with LEMON", Vig.encrypt("ATTACKATDAWN", "LEMON") == "LXFOPVEFRNHR")
	check("decrypt undoes the textbook example", Vig.decrypt("LXFOPVEFRNHR", "LEMON") == "ATTACKATDAWN")
	check("case and punctuation are kept, key skips non-letters", Vig.encrypt("Hello, World!", "ab") == "Hflmo, Xosle!")
	check("key letter case does not matter", Vig.encrypt("Hello", "KeY") == Vig.encrypt("Hello", "key"))
	check("empty key leaves text unchanged", Vig.encrypt("Hello", "") == "Hello")
	check("key with no letters leaves text unchanged", Vig.encrypt("Hello", "123 !") == "Hello")
	check("key A is the identity", Vig.encrypt(SAMPLE, "A") == SAMPLE)
	check("non-ASCII passes through", Vig.encrypt("Đà Nẵng", "B") == "Đà Oẵoh")
	for key in ["KEY", "LEMON", "SECRET", "MIDNIGHT", "ABCDEFG", "NIGHT"]:
		var cipher: String = Vig.encrypt(SAMPLE, key)
		check("round trip with " + key, Vig.decrypt(cipher, key) == SAMPLE)
		var length: int = Vig.estimate_key_length(cipher)
		check("key length found for " + key, length == key.length())
		check("key recovered for " + key, Vig.recover_key(cipher, length) == key)
		var result: Dictionary = Vig.crack(cipher)
		check("crack returns key and plain text for " + key, result["key"] == key and result["plain"] == SAMPLE)
	check("English index of coincidence is high", Vig.index_of_coincidence(SAMPLE) > 0.06)
	check("encrypted text index of coincidence is lower", Vig.index_of_coincidence(Vig.encrypt(SAMPLE, "MIDNIGHT")) < 0.05)
	check("index of coincidence is 0 for under 2 letters", Vig.index_of_coincidence("a") == 0.0 and Vig.index_of_coincidence("") == 0.0)
	check("column picks every L-th letter", Vig.column("ABCDEFG", 3, 1) == "BE")
	check("letters_only upper-cases and drops the rest", Vig.letters_only("a-b 1c") == "ABC")
	check("estimate on empty text is 0", Vig.estimate_key_length("") == 0)
	check("crack on empty text does not fail", Vig.crack("")["length"] == 0)
