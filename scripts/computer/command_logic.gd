extends RefCounted
# The terminal's command brain. No UI. Meant to be simple to use:
#   - a few commands, typed forgivingly (case does not matter, a unique prefix is enough);
#   - ghost text: while typing, the best completion is shown dim after the cursor and Tab accepts it;
#   - lines the player already used come first, the most used first, so a repeated command costs
#     two keys. Ties go to the most recent line, then to the order commands were registered;
#   - Up/Down walk the history.
# An instance holds the commands and the usage history. Create one per terminal.
var commands := {}
var order: Array[String] = []
var usage := {}
var recent: Array[String] = []
var cursor := -1

# handler is called with the arguments (an Array of Strings) and returns the text to print.
# choices are the known arguments (for example file names) that Tab can complete.
func register(command_name: String, description: String, handler: Callable, choices: Array = []) -> void:
	var key: String = command_name.to_lower()
	if not commands.has(key):
		order.append(key)
	commands[key] = {"desc": description, "handler": handler, "choices": choices}

func set_choices(command_name: String, choices: Array) -> void:
	var key: String = command_name.to_lower()
	if commands.has(key):
		commands[key]["choices"] = choices

# Whitespace runs become one space and leading spaces go. One trailing space is kept because
# "open " (with the space) means the player now wants an argument.
static func normalize(line: String) -> String:
	var out := ""
	var after_space := true
	for i in range(line.length()):
		var ch: String = line[i]
		if ch == " " or ch == "\t":
			if not after_space:
				out += " "
			after_space = true
		else:
			out += ch
			after_space = false
	return out

# The commands whose name starts with the word (all of them if it is exactly a command name).
func matches(word: String) -> Array[String]:
	var low: String = word.to_lower()
	var out: Array[String] = []
	if commands.has(low):
		out.append(low)
		return out
	for command_name in order:
		if command_name.begins_with(low):
			out.append(command_name)
	return out

# The command a typed word means, or "" when it is unknown or ambiguous.
func resolve(word: String) -> String:
	var found: Array[String] = matches(word)
	return found[0] if found.size() == 1 else ""

# Runs a line. Returns {"ok": bool, "command": String, "output": String}. Only lines that run are
# remembered. Unknown or ambiguous words give a friendly message and are not remembered.
func run(line: String) -> Dictionary:
	var words: PackedStringArray = normalize(line).strip_edges().split(" ", false)
	if words.is_empty():
		return {"ok": false, "command": "", "output": ""}
	var found: Array[String] = matches(words[0])
	if found.is_empty():
		return {"ok": false, "command": "", "output": "Unknown command '%s'. Type help." % words[0]}
	if found.size() > 1:
		return {"ok": false, "command": "", "output": "Which one: %s?" % ", ".join(PackedStringArray(found))}
	var command_name: String = found[0]
	var args: Array = Array(words.slice(1))
	var text = commands[command_name]["handler"].call(args)
	var canonical: String = command_name
	if not args.is_empty():
		canonical += " " + " ".join(PackedStringArray(args))
	usage[canonical] = int(usage.get(canonical, 0)) + 1
	recent.append(canonical)
	cursor = -1
	return {"ok": true, "command": command_name, "output": str(text)}

func help_text() -> String:
	var lines: Array[String] = []
	for command_name in order:
		lines.append("%s - %s" % [command_name, commands[command_name]["desc"]])
	return "\n".join(PackedStringArray(lines))

# Every line the player could be completing: commands, command + known argument, and used lines.
func _pool() -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for command_name in order:
		var lines: Array[String] = [command_name]
		for choice in commands[command_name]["choices"]:
			lines.append(command_name + " " + str(choice))
		for line in lines:
			if not seen.has(line):
				seen[line] = true
				out.append(line)
	for line in recent:
		if not seen.has(line):
			seen[line] = true
			out.append(line)
	return out

# Used more first, then used more recently, then registered earlier.
static func _ranks_before(a: Dictionary, b: Dictionary) -> bool:
	if a["count"] != b["count"]:
		return a["count"] > b["count"]
	if a["last"] != b["last"]:
		return a["last"] > b["last"]
	return a["pos"] < b["pos"]

# Completions for the typed text, best first. Case is ignored when matching. The text itself is not
# a candidate. Empty input lists everything.
func candidates(input: String) -> Array[String]:
	var typed: String = normalize(input)
	var low: String = typed.to_lower()
	var ranked: Array = []
	var pool: Array[String] = _pool()
	for pos in range(pool.size()):
		var line: String = pool[pos]
		if line.to_lower().begins_with(low) and line.to_lower() != low:
			ranked.append({"line": line, "count": int(usage.get(line, 0)), "last": recent.rfind(line), "pos": pos})
	ranked.sort_custom(_ranks_before)
	var out: Array[String] = []
	for entry in ranked:
		out.append(entry["line"])
	return out

# The dim text to draw after what was typed. Empty input only suggests something once the player has
# used a command, so a fresh terminal stays quiet.
func ghost(input: String) -> String:
	var typed: String = normalize(input)
	if typed.is_empty() and recent.is_empty():
		return ""
	var found: Array[String] = candidates(typed)
	if found.is_empty():
		return ""
	return found[0].substr(typed.length())

# What Tab turns the input into.
func complete(input: String) -> String:
	return normalize(input) + ghost(input)

# Pressing Tab again cycles through the candidates. index counts the presses (0 is the first one).
func cycle(input: String, index: int) -> String:
	var found: Array[String] = candidates(input)
	if found.is_empty():
		return normalize(input)
	return found[posmod(index, found.size())]

# Up arrow: the previous line. With no history the current text stays.
func history_prev(current: String) -> String:
	if recent.is_empty():
		return current
	cursor = recent.size() - 1 if cursor == -1 else maxi(cursor - 1, 0)
	return recent[cursor]

# Down arrow: the next line, then back to the draft the player was typing.
func history_next(draft := "") -> String:
	if cursor == -1:
		return draft
	cursor += 1
	if cursor >= recent.size():
		cursor = -1
		return draft
	return recent[cursor]
