extends RefCounted
# The password folder on the computer. The password is never stored: only its SHA-256 is, so the
# answer cannot be read from the data file. Three wrong tries lock the folder for a while.
# Time is passed in (milliseconds) so the lock can be tested without waiting.
const MAX_TRIES := 3
const LOCK_MS := 10000
var title := "Hồ sơ"
var hint := ""
var hash_hex := ""
var files: Array = []
var fails := 0
var locked_until := 0
var unlocked := false

# Same word, any case, spaces around it ignored.
static func normalize(text: String) -> String:
	return text.strip_edges().to_lower()

static func hash_of(text: String) -> String:
	return normalize(text).sha256_text()

func configure(data: Dictionary) -> void:
	title = str(data.get("title", title))
	hint = str(data.get("hint", ""))
	hash_hex = str(data.get("password_sha256", "")).to_lower()
	files = data.get("files", [])
	fails = 0
	locked_until = 0
	unlocked = false

func load_file(path: String) -> bool:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text) if text != "" else null
	if not data is Dictionary:
		push_warning("folder_logic: could not read " + path)
		return false
	configure(data)
	return true

func seconds_left(now_ms: int) -> float:
	return maxf(0.0, float(locked_until - now_ms) / 1000.0)

# Returns {status, tries_left, wait}. status: "open", "wrong", "locked" or "empty".
func try_password(text: String, now_ms: int) -> Dictionary:
	if now_ms < locked_until:
		return {"status": "locked", "tries_left": 0, "wait": seconds_left(now_ms)}
	if normalize(text).is_empty():
		return {"status": "empty", "tries_left": MAX_TRIES - fails, "wait": 0.0}
	if hash_hex != "" and hash_of(text) == hash_hex:
		unlocked = true
		fails = 0
		return {"status": "open", "tries_left": MAX_TRIES, "wait": 0.0}
	fails += 1
	if fails >= MAX_TRIES:
		fails = 0
		locked_until = now_ms + LOCK_MS
		return {"status": "locked", "tries_left": 0, "wait": seconds_left(now_ms)}
	return {"status": "wrong", "tries_left": MAX_TRIES - fails, "wait": 0.0}
