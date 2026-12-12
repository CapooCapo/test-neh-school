extends Control
# The Terminal app: a black and white command line over Peter's virtual disk. It draws its own
# text in a fixed-width face and reads keys itself, so it works the same inside the bent monitor.
#   Enter runs a line, Up/Down walk the history, Tab completes, Ctrl+L clears, Ctrl+C drops the line,
#   the mouse wheel and PageUp/PageDown scroll back.
signal exit_requested
const Fs := preload("res://scripts/computer/virtual_fs.gd")
const FONT_SIZE := 15
const PAD := Vector2(10, 8)
const KEEP := 400
const INK := Color(0.84, 0.84, 0.84)
const BRIGHT := Color.WHITE
const PAPER := Color.BLACK
const COMMANDS := ["cat", "cd", "clear", "date", "echo", "exit", "help", "history", "ls", "pwd", "whoami"]
var fs: Fs
var cwd := Fs.HOME
# Each line is {"t": text, "p": how many leading characters are drawn bright (the prompt)}.
var lines: Array = []
var input := ""
var caret := 0
var history: Array[String] = []
# Where Up/Down is in the history; history.size() means the line being typed.
var history_at := 0
var draft := ""
# How many rows the view is scrolled back from the bottom.
var scroll := 0
var blink := 0.0
var mono: SystemFont

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "Liberation Mono", "Courier New", "monospace"])
	fs = Fs.new()
	say("PeterOS 1.0")
	say("Gõ 'help' để xem các lệnh.")
	say("")

func prompt() -> String:
	return "peter@peter-pc:%s$ " % fs.pretty(cwd)

func say(text: String, bright := 0) -> void:
	for part in text.split("\n"):
		lines.append({"t": part, "p": bright})
		bright = 0
	while lines.size() > KEEP:
		lines.pop_front()
	queue_redraw()

func take_focus() -> void:
	grab_focus()

# --- Typing ----------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll_by(3)
			MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_by(-3)
			_:
				grab_focus()
		accept_event()
		return
	if not event is InputEventKey or not event.pressed:
		return
	accept_event()
	blink = 0.0
	var key: Key = event.keycode
	if event.ctrl_pressed:
		match key:
			KEY_L:
				lines.clear()
			KEY_C:
				say(prompt() + input + "^C", prompt().length())
				_set_input("")
		_after_key()
		return
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			submit()
		KEY_BACKSPACE:
			if caret > 0:
				input = input.erase(caret - 1)
				caret -= 1
		KEY_DELETE:
			input = input.erase(caret)
		KEY_LEFT:
			caret = maxi(caret - 1, 0)
		KEY_RIGHT:
			caret = mini(caret + 1, input.length())
		KEY_HOME:
			caret = 0
		KEY_END:
			caret = input.length()
		KEY_UP:
			_walk_history(-1)
		KEY_DOWN:
			_walk_history(1)
		KEY_TAB:
			complete()
		KEY_PAGEUP:
			_scroll_by(_rows_visible() - 1)
			queue_redraw()
			return
		KEY_PAGEDOWN:
			_scroll_by(1 - _rows_visible())
			queue_redraw()
			return
		_:
			if event.unicode >= 32:
				type_text(char(event.unicode))
	_after_key()

func _after_key() -> void:
	scroll = 0
	queue_redraw()

func type_text(text: String) -> void:
	input = input.insert(caret, text)
	caret += text.length()
	queue_redraw()

func _set_input(text: String) -> void:
	input = text
	caret = text.length()

func _walk_history(step: int) -> void:
	if history.is_empty():
		return
	if history_at == history.size():
		draft = input
	history_at = clampi(history_at + step, 0, history.size())
	_set_input(draft if history_at == history.size() else history[history_at])

func _scroll_by(rows: int) -> void:
	scroll = clampi(scroll + rows, 0, maxi(_rows().size() - _rows_visible(), 0))
	queue_redraw()

# --- Commands --------------------------------------------------------------------------------------

func submit() -> void:
	var line := input
	say(prompt() + line, prompt().length())
	_set_input("")
	if line.strip_edges() != "" and (history.is_empty() or history.back() != line):
		history.append(line)
	history_at = history.size()
	draft = ""
	run(line)

func run(line: String) -> void:
	var words := Array(line.strip_edges().split(" ", false))
	if words.is_empty():
		return
	var command: String = words.pop_front()
	match command:
		"help":
			say("Các lệnh:")
			say("  ls [-a] [thư mục]   liệt kê tệp")
			say("  cd [thư mục]        chuyển thư mục (~ là thư mục nhà, .. là lùi lại)")
			say("  pwd                 thư mục hiện tại")
			say("  cat <tệp>           đọc tệp")
			say("  echo <chữ>          in ra dòng chữ")
			say("  history             các lệnh đã gõ")
			say("  whoami, date        người dùng, ngày giờ")
			say("  clear               xóa màn hình (Ctrl+L)")
			say("  exit                đóng Terminal")
			say("Tab: tự điền tên.  Lên/Xuống: lệnh cũ.")
		"ls":
			_ls(words)
		"cd":
			var target := fs.resolve(cwd, words[0] if not words.is_empty() else "")
			if fs.is_dir(target):
				cwd = target
			elif fs.is_file(target):
				say("cd: %s: không phải thư mục" % words[0])
			else:
				say("cd: %s: không có thư mục này" % words[0])
		"pwd":
			say(cwd)
		"cat":
			if words.is_empty():
				say("cat: thiếu tên tệp")
			for target in words:
				var path := fs.resolve(cwd, target)
				if fs.is_file(path):
					say(fs.files[path])
				elif fs.is_dir(path):
					say("cat: %s: là thư mục" % target)
				else:
					say("cat: %s: không có tệp này" % target)
		"echo":
			say(" ".join(words))
		"history":
			for i in range(history.size()):
				say("%4d  %s" % [i + 1, history[i]])
		"whoami":
			say("peter")
		"date":
			say(Time.get_datetime_string_from_system(false, true))
		"clear":
			lines.clear()
		"exit":
			exit_requested.emit()
		_:
			say("%s: không tìm thấy lệnh. Gõ 'help' để xem các lệnh." % command)

func _ls(words: Array) -> void:
	var dot_files := false
	var targets := []
	for word in words:
		if word.begins_with("-"):
			dot_files = dot_files or word.contains("a")
		else:
			targets.append(word)
	if targets.is_empty():
		targets.append(".")
	for target in targets:
		var path := fs.resolve(cwd, target)
		if fs.is_file(path):
			say(target)
		elif not fs.is_dir(path):
			say("ls: %s: không có tệp hay thư mục này" % target)
		else:
			if targets.size() > 1:
				say(target + ":")
			var names := fs.list(path, dot_files)
			if not names.is_empty():
				say("  ".join(names))

# Tab: the first word completes to a command, later words to a path on the disk.
func complete() -> void:
	var before := input.substr(0, caret)
	var start := before.rfind(" ") + 1
	var word := before.substr(start)
	var options := []
	var folder_part := ""
	if start == 0:
		for command in COMMANDS:
			if command.begins_with(word):
				options.append(command + " ")
	else:
		var cut := word.rfind("/") + 1
		folder_part = word.substr(0, cut)
		var stem := word.substr(cut)
		var folder := fs.resolve(cwd, folder_part if folder_part != "" else ".")
		if fs.is_dir(folder):
			for entry in fs.list(folder, stem.begins_with(".")):
				if entry.begins_with(stem):
					options.append(entry if entry.ends_with("/") else entry + " ")
	if options.is_empty():
		return
	var shared: String = options[0]
	for option in options:
		while not option.begins_with(shared):
			shared = shared.left(-1)
	var stem_now := word.substr(word.rfind("/") + 1) if start > 0 else word
	if shared.length() > stem_now.length():
		input = input.substr(0, caret - stem_now.length()) + shared + input.substr(caret)
		caret += shared.length() - stem_now.length()
	elif options.size() > 1:
		say(prompt() + input, prompt().length())
		var names := []
		for option in options:
			names.append(option.strip_edges())
		say("  ".join(names))

# --- Drawing ---------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not has_focus():
		return
	var was := blink < 0.5
	blink = fmod(blink + delta, 1.0)
	if was != (blink < 0.5):
		queue_redraw()

func _cell() -> Vector2:
	# Measured over many letters: one letter's width is rounded, and the error adds up along a line.
	var sample := "M".repeat(20)
	return Vector2(mono.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x / 20.0, mono.get_height(FONT_SIZE) + 2.0)

func _columns() -> int:
	return maxi(int((size.x - PAD.x * 2.0) / _cell().x), 8)

func _rows_visible() -> int:
	return maxi(int((size.y - PAD.y * 2.0) / _cell().y), 1)

# Every line cut to the width of the window, the typing line last: [text, bright count].
# The typing line keeps one spare cell at its end so the caret always has room.
func _rows() -> Array:
	var columns := _columns()
	var rows := []
	var all := lines.duplicate()
	all.append({"t": prompt() + input + " ", "p": prompt().length()})
	for line in all:
		var text: String = line.t
		var start := 0
		while true:
			rows.append([text.substr(start, columns), line.p - start])
			start += columns
			if start >= text.length():
				break
	return rows

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var cell := _cell()
	var columns := _columns()
	var rows := _rows()
	var last := rows.size() - scroll
	var first := maxi(last - _rows_visible(), 0)
	var ascent := mono.get_ascent(FONT_SIZE)
	for i in range(first, last):
		var text: String = rows[i][0]
		var bright := clampi(rows[i][1], 0, text.length())
		var at := PAD + Vector2(0, (i - first) * cell.y + ascent)
		if bright > 0:
			draw_string(mono, at, text.left(bright), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, BRIGHT)
		draw_string(mono, at + Vector2(bright * cell.x, 0), text.substr(bright), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)
	# The caret: a white block, with the character under it drawn black.
	if not has_focus() or blink >= 0.5 or scroll > 0:
		return
	var typed := prompt() + input + " "
	var spot := prompt().length() + caret
	var typing_rows := ceili(float(typed.length()) / columns)
	var row := rows.size() - typing_rows + floori(float(spot) / columns)
	if row < first or row >= last:
		return
	var corner := PAD + Vector2((spot % columns) * cell.x, (row - first) * cell.y)
	draw_rect(Rect2(corner, cell), BRIGHT)
	draw_string(mono, corner + Vector2(0, ascent), typed[spot], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, PAPER)