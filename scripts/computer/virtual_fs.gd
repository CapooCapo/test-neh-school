extends RefCounted
# Peter's disk, read from data/computer.json. Everything lives in memory: nothing here touches the
# player's real files. Folders come from the "folders" list and from the paths of files.
const DATA := "res://data/computer.json"
const HOME := "/home/peter"
# path -> text of the file
var files := {}
# path -> true
var dirs := {"/": true}

func _init(path := DATA) -> void:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text) if text != "" else null
	if not data is Dictionary:
		push_warning("virtual_fs: could not read " + path)
		return
	for folder in data.get("folders", []):
		add_dir(str(folder))
	for entry in data.get("files", []):
		add_file(str(entry.get("path", "")), str(entry.get("body", "")))

func add_dir(path: String) -> void:
	path = resolve("/", path)
	while path != "/":
		dirs[path] = true
		path = path.get_base_dir()

func add_file(path: String, body: String) -> void:
	path = resolve("/", path)
	if path == "/":
		return
	files[path] = body
	add_dir(path.get_base_dir())

func is_dir(path: String) -> bool:
	return dirs.has(path)

func is_file(path: String) -> bool:
	return files.has(path)

# An absolute path from where the shell stands and what was typed: handles ~, . and ..
func resolve(cwd: String, target: String) -> String:
	if target == "" or target == "~":
		return HOME
	if target.begins_with("~/"):
		target = HOME + target.substr(1)
	var parts: Array = [] if target.begins_with("/") else Array(cwd.split("/", false))
	for part in target.split("/", false):
		if part == ".":
			continue
		if part == "..":
			if not parts.is_empty():
				parts.pop_back()
		else:
			parts.append(part)
	return "/" + "/".join(parts)

# Names inside a folder, folders first and marked with a slash; dot names only when asked.
func list(dir: String, hidden := false) -> Array:
	var prefix := dir if dir == "/" else dir + "/"
	var folders := []
	var plain := []
	for path in dirs:
		var name := _child(prefix, path)
		if name != "" and (hidden or not name.begins_with(".")):
			folders.append(name + "/")
	for path in files:
		var name := _child(prefix, path)
		if name != "" and (hidden or not name.begins_with(".")):
			plain.append(name)
	folders.sort()
	plain.sort()
	return folders + plain

func _child(prefix: String, path: String) -> String:
	if not path.begins_with(prefix) or path.length() == prefix.length():
		return ""
	var rest := path.substr(prefix.length())
	return "" if rest.contains("/") else rest

# The path as a prompt shows it, with the home folder written as ~.
func pretty(path: String) -> String:
	if path == HOME:
		return "~"
	if path.begins_with(HOME + "/"):
		return "~" + path.substr(HOME.length())
	return path
