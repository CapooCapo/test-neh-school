extends RefCounted
# Ngày 2's choices as they are kept in the gear (night_gear.gd): story flags, kiến thức, how people
# feel about Peter, and his notes. Rewards are guarded by their flag, so a reloaded day never pays
# twice. Flags (the Ngày 2 flow's table):
#   day2_phone_checked, day2_schedule_checked, helped_student_card, asked_friend_about_missing,
#   asked_teacher_about_equipment, lunch_with_<who>, chess_completed, comics_completed,
#   longjump_completed, circuit_repair_completed, homework_completed, delivery_completed,
#   bartending_completed, repair_job_completed, bookstore_job_completed, group_shared_all_info,
#   group_shared_verified_only, group_kept_info, night2_confirmed, night2_postponed, ...
const Gear := preload("res://scripts/night_gear.gd")

static func has(gear: Dictionary, id: String) -> bool:
	return bool(gear.get("flags", {}).get(id, false))

# Sets a flag; true the first time (when its reward is due).
static func mark(gear: Dictionary, id: String) -> bool:
	var flags: Dictionary = gear.get("flags", {})
	if flags.get(id, false):
		return false
	flags[id] = true
	gear.flags = flags
	return true

static func clear(gear: Dictionary, id: String) -> void:
	var flags: Dictionary = gear.get("flags", {})
	flags.erase(id)
	gear.flags = flags

static func relation(gear: Dictionary, who: String) -> int:
	return int(gear.get("relations", {}).get(who, 0))

static func relate(gear: Dictionary, who: String, amount := 1) -> void:
	var relations: Dictionary = gear.get("relations", {})
	relations[who] = int(relations.get(who, 0)) + amount
	gear.relations = relations

static func learn(gear: Dictionary, amount := 1) -> void:
	gear.knowledge = int(gear.get("knowledge", 0)) + amount

static func train(gear: Dictionary, amount := 1) -> void:
	gear.skill = int(gear.get("skill", 0)) + amount

# A note in Peter's notebook, once per id. `verified` false: only heard, not checked.
static func note(gear: Dictionary, id: String, title: String, text: String, verified := false) -> bool:
	var notes: Array = gear.get("notes", [])
	for entry in notes:
		if entry.id == id:
			return false
	notes.append({"id": id, "title": title, "text": text, "verified": verified})
	gear.notes = notes
	return true

static func has_note(gear: Dictionary, id: String) -> bool:
	return gear.get("notes", []).any(func(entry: Dictionary) -> bool: return entry.id == id)

static func save(gear: Dictionary) -> void:
	Gear.write(gear)

# --- Words (data/school_day.json) ---
const STORY := "res://data/school_day.json"
const PLACEHOLDER := "[lời thoại giữ chỗ · %s]"
# Who plays each part of the Ngày 2 flow until the story is written (cast in the JSON overrides).
const CAST := {"worried": "Ba Rô", "careful": "Huna", "contractor": "Bơ Tồ", "seatmate": "Bơ Tồ",
	"artist": "Bạn vẽ truyện", "lab_teacher": "Cô phụ trách thí nghiệm", "missing": "bạn học mất tích",
	"student": "Bạn học sinh", "librarian": "Cô thủ thư", "classmate": "Bạn cùng lớp"}

static func load_story() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STORY))
	return parsed if parsed is Dictionary else {}

# A line by its key; until it is written, a placeholder saying what it is about.
static func line(story: Dictionary, key: String, about: String) -> String:
	return str(story.get("lines", {}).get(key, PLACEHOLDER % about))

# How the group looks in a portrait, the same people as in the school (day_crowd.gd FRIENDS).
const LOOKS := {"worried": "Male_Child_01", "careful": "Female_Child_01", "contractor": "Male_Adult_08"}

static func look(part: String) -> String:
	return LOOKS.get(part, "Female_Child_01")

static func who(story: Dictionary, part: String) -> String:
	return str(story.get("cast", {}).get(part, CAST.get(part, part)))
