extends SceneTree
# godot --headless --path . --script tools/validate_folder.gd
const Logic := preload("res://scripts/computer/folder_logic.gd")
const AppFolder := preload("res://scripts/computer/app_folder.gd")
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
	var raw := FileAccess.get_file_as_string("res://data/locked_folder.json")
	check("the data file is readable", raw != "")
	check("the password is not written in the data file", not raw.to_lower().contains("seven"))
	var logic = Logic.new()
	check("the data file loads", logic.load_file("res://data/locked_folder.json") and logic.files.size() == 2)
	check("hash_of ignores case and surrounding spaces", Logic.hash_of("  SEVEN ") == Logic.hash_of("seven") and Logic.hash_of("Seven") == Logic.hash_of("seven"))
	check("the stored hash is the hash of the answer word", logic.hash_hex == Logic.hash_of("seven"))
	check("a different word has a different hash", Logic.hash_of("eight") != logic.hash_hex)

	var r: Dictionary = logic.try_password("eight", 1000)
	check("a wrong password is refused with 2 tries left", r["status"] == "wrong" and r["tries_left"] == 2 and not logic.unlocked)
	check("an empty password is not counted", logic.try_password("   ", 1100)["status"] == "empty" and logic.fails == 1)
	check("second wrong try leaves 1", logic.try_password("nine", 1200)["tries_left"] == 1)
	r = logic.try_password("ten", 1300)
	check("third wrong try locks the folder for 10 seconds", r["status"] == "locked" and absf(float(r["wait"]) - 10.0) < 0.01)
	check("while locked even the right password is refused", logic.try_password("seven", 5000)["status"] == "locked" and not logic.unlocked)
	check("after the lock the right password opens it", logic.try_password("SEVEN", 12000)["status"] == "open" and logic.unlocked)
	var fresh = Logic.new()
	fresh.load_file("res://data/locked_folder.json")
	fresh.try_password("x", 0)
	fresh.try_password("seven", 10)
	check("a right password resets the failed tries", fresh.fails == 0 and fresh.unlocked)
	var empty = Logic.new()
	check("a folder with no hash never opens", empty.try_password("", 0)["status"] == "empty" and empty.try_password("anything", 0)["status"] == "wrong")

	var app = AppFolder.new()
	app.typed = "wrong"
	app.submit()
	check("the window refuses a wrong word and clears the field", not app.logic.unlocked and app.typed == "" and app.message.contains("2"))
	app.typed = "seven"
	app.submit()
	check("the window opens on the right word", app.logic.unlocked and app.message == "")
	app.free()
