extends RefCounted
# How far the player has come. A chapter opens the moment it is reached and stays open; the menu
# only starts a chapter from its first part.
const CHAPTERS := [
	{"id": "return", "title": "Trở về", "text": "Căn nhà số 14, Hẻm 31", "part": "prologue"},
	{"id": "dreaming", "title": "Giấc mơ", "text": "Lẻn vào Trường NEH", "part": "day2"},
	{"id": "waking", "title": "Tỉnh giấc", "text": "Chỉ là một giấc mơ?", "part": "home"},
	{"id": "action", "title": "Hành động", "text": "Tấm ảnh cũ", "part": "night1"},
	# The meadow (dream_meadow.tscn) is kept for the endgame: listed, but locked until it is built.
	{"id": "truth", "title": "Sự thật", "text": "", "part": "meadow", "locked": true},
]
# The scenes the chapters are made of: [chapter index, scene, meta]. Scripts mark their progress by
# these ids, and `-- --chapter <id>` enters one directly for testing.
const PARTS := {
	"prologue": [0, "res://scenes/town.tscn", "prologue"],
	# The dream opens on a school day; its end turns into Night 0's hide-and-seek (school_day.gd).
	"day2": [1, "res://scenes/school_runtime.tscn", "school_day"],
	"night0": [1, "res://scenes/school_runtime.tscn", ""],
	"corridor": [1, "res://scenes/school_runtime.tscn", "chapter_corridor"],
	"dream": [1, "res://scenes/dream_shore.tscn", ""],
	"home": [2, "res://scenes/home.tscn", ""],
	"town": [2, "res://scenes/town.tscn", ""],
	"night1": [3, "res://scenes/school_runtime.tscn", "cement_night"],
	"meadow": [4, "res://scenes/dream_meadow.tscn", ""],
}
const METAS := ["prologue", "chapter_corridor", "night_one", "cement_night", "school_day", "next_survival_run"]
static var path := "user://progress.cfg"
static var recording := true

static func _file() -> ConfigFile:
	var file := ConfigFile.new()
	file.load(path)
	return file

# A part's chapter, or a chapter by its own id.
static func index_of(id: String) -> int:
	if PARTS.has(id):
		return PARTS[id][0]
	for i in range(CHAPTERS.size()):
		if CHAPTERS[i].id == id:
			return i
	return -1

static func furthest() -> int:
	return mini(_file().get_value("progress", "furthest", -1), CHAPTERS.size() - 1)

# Saves from older, longer chapter lists come back to the last chapter that can be played.
static func latest() -> int:
	var index := mini(_file().get_value("progress", "latest", -1), CHAPTERS.size() - 1)
	while index > 0 and CHAPTERS[index].get("locked", false):
		index -= 1
	return index

static func unlocked(index: int) -> bool:
	if CHAPTERS[index].get("locked", false):
		return false
	return index == 0 or index <= furthest() or CHAPTERS[index].get("open", false)

# Test tools drive scenes in any order, so only a real session records anything.
static func mark(id: String) -> void:
	if not recording or OS.get_cmdline_args().has("--script") and path == "user://progress.cfg":
		return
	var index := index_of(id)
	# A scene that is not a chapter, or one still locked (the meadow), leaves the progress alone.
	if index < 0 or CHAPTERS[index].get("locked", false):
		return
	var file := _file()
	file.set_value("progress", "furthest", maxi(index, file.get_value("progress", "furthest", -1)))
	file.set_value("progress", "latest", index)
	file.save(path)

static func wipe() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func enter(tree: SceneTree, index: int) -> void:
	enter_part(tree, CHAPTERS[index].part)

static func enter_part(tree: SceneTree, id: String) -> void:
	for meta in METAS:
		if tree.has_meta(meta):
			tree.remove_meta(meta)
	var part: Array = PARTS[id]
	if part[2] != "":
		tree.set_meta(part[2], true)
	tree.paused = false
	tree.root.get_node("GameShell").change_scene(part[1])
