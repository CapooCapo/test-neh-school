extends Control
# The Cipher app: a message whose letters were all shifted by a secret number of places. The player
# changes a guess for that number and watches two things: the decoded text, and a chart of how often
# each letter appears in it, drawn against how often each letter appears in ordinary English. When
# the bars follow the orange ticks the text is readable. "Độ lệch" is the chi-squared distance from
# cipher_logic.gd: the smaller it is, the closer the text is to English.
# It draws everything itself and reads the mouse and keys itself, like the terminal app, because
# Godot's own buttons do not get the bent mouse inside the monitor.
#   Left/Right, A/D or the mouse wheel change the guess. H shows the hint. Ctrl+W closes the window.
signal exit_requested
signal solved(id: String)
const Logic := preload("res://scripts/computer/cipher_logic.gd")
const DATA := "res://data/cipher.json"
const PAD := 14.0
const FONT_SIZE := 15
const SMALL := 12
const PAPER := Color("f6f3e6")
const BOX := Color("fffdf5")
const INK := Color("1f2430")
const GREY := Color("6b7280")
const LINE := Color("c9c3a8")
const BUTTON := Color("e6e2cf")
const EDGE := Color("8f8a70")
const BAR := Color("4a7fd0")
const BAR_DONE := Color("3f9a4e")
const MARK := Color("d9822b")
const GOOD := Color("2f8f46")
var puzzle_id := ""
var plain := ""
var answer := 0
var cipher := ""
var decoded := ""
var shift := 0
var counts := PackedInt32Array()
var score := INF
var best := 0
var hint_shown := false
var is_solved := false
var minus_rect := Rect2()
var plus_rect := Rect2()
var hint_rect := Rect2()
var regular: Font = ThemeDB.fallback_font
var heavy: FontVariation

func _init(path := DATA) -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	heavy = FontVariation.new()
	heavy.base_font = regular
	heavy.variation_embolden = 0.7
	resized.connect(queue_redraw)
	_load(path)
	_refresh()

func _load(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text) if text != "" else null
	if not data is Dictionary:
		push_warning("app_cipher: could not read " + path)
		data = {}
	puzzle_id = str(data.get("id", "cipher"))
	plain = str(data.get("plain", "Replace this sample message with a real clue."))
	answer = posmod(int(data.get("shift", 7)), Logic.ALPHABET)
	cipher = Logic.shift_text(plain, answer)
	best = Logic.best_shift(cipher)
	shift = 0

func take_focus() -> void:
	grab_focus()

func set_shift(value: int) -> void:
	shift = posmod(value, Logic.ALPHABET)
	_refresh()

func _refresh() -> void:
	decoded = Logic.decode(cipher, shift)
	counts = Logic.letter_counts(decoded)
	score = Logic.chi_squared(counts)
	if not is_solved and decoded == plain:
		is_solved = true
		solved.emit(puzzle_id)
	queue_redraw()

# --- Input -----------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		grab_focus()
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if minus_rect.has_point(event.position):
					set_shift(shift - 1)
				elif plus_rect.has_point(event.position):
					set_shift(shift + 1)
				elif hint_rect.has_point(event.position):
					hint_shown = true
					queue_redraw()
			MOUSE_BUTTON_WHEEL_UP:
				set_shift(shift + 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				set_shift(shift - 1)
		accept_event()
		return
	if not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.keycode
	if event.ctrl_pressed and key == KEY_W:
		accept_event()
		exit_requested.emit()
		return
	match key:
		KEY_LEFT, KEY_A:
			set_shift(shift - 1)
		KEY_RIGHT, KEY_D:
			set_shift(shift + 1)
		KEY_H:
			hint_shown = true
			queue_redraw()
		_:
			return
	accept_event()

# --- Drawing ---------------------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var width := size.x - PAD * 2.0
	var line_h: float = regular.get_height(FONT_SIZE) + 3.0
	var y := PAD
	y = _block("Bản mã", cipher, y, width, line_h, GREY)
	y = _controls(y)
	var title := "Bản giải · ĐÃ GIẢI MÃ" if is_solved else "Bản giải"
	y = _block(title, decoded, y, width, line_h, GOOD if is_solved else GREY)
	_chart(y, width)

# A small heading and a framed box of wrapped text. Returns where the next thing may start.
func _block(title: String, text: String, top: float, width: float, line_h: float, title_colour: Color) -> float:
	draw_string(heavy, Vector2(PAD, top + heavy.get_ascent(SMALL)), title, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, title_colour)
	var rows: Array[String] = _wrap(text, width - 16.0)
	var box := Rect2(PAD, top + 17.0, width, rows.size() * line_h + 10.0)
	draw_rect(box, BOX)
	draw_rect(box, LINE, false, 1.0)
	for i in range(rows.size()):
		var at := Vector2(box.position.x + 8.0, box.position.y + 5.0 + i * line_h + regular.get_ascent(FONT_SIZE))
		draw_string(regular, at, rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)
	return box.end.y + 8.0

func _controls(top: float) -> float:
	var label := "Đoán số bước dịch:"
	var label_y: float = top + (28.0 - regular.get_height(FONT_SIZE)) * 0.5 + regular.get_ascent(FONT_SIZE)
	draw_string(regular, Vector2(PAD, label_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)
	var x: float = PAD + regular.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + 12.0
	minus_rect = Rect2(x, top, 30.0, 28.0)
	plus_rect = Rect2(x + 76.0, top, 30.0, 28.0)
	_button(minus_rect, "-")
	draw_string(heavy, Vector2(x + 30.0, label_y), str(shift), HORIZONTAL_ALIGNMENT_CENTER, 46.0, FONT_SIZE, INK)
	_button(plus_rect, "+")
	hint_rect = Rect2(size.x - PAD - 96.0, top, 96.0, 28.0)
	_button(hint_rect, "Gợi ý (H)")
	var note := "Không có chữ cái"
	if not is_inf(score):
		note = "Độ lệch: %.1f" % score
	draw_string(regular, Vector2(plus_rect.end.x + 14.0, label_y), note, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, GREY)
	if hint_shown:
		var hint := "Gợi ý: độ lệch thấp nhất ở %d bước." % best
		draw_string(regular, Vector2(PAD, top + 34.0 + regular.get_ascent(SMALL)), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, MARK)
	return top + 54.0

func _button(rect: Rect2, label: String) -> void:
	draw_rect(rect, BUTTON)
	draw_rect(rect, EDGE, false, 1.0)
	var drop: float = (rect.size.y - heavy.get_height(FONT_SIZE)) * 0.5 + heavy.get_ascent(FONT_SIZE)
	draw_string(heavy, rect.position + Vector2(0.0, drop), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, FONT_SIZE, INK)

# Bars are the decoded text's letter shares; each orange tick is where ordinary English would put
# that letter. The axis always reaches at least 15 percent so the picture does not jump about.
# A legend names the two marks and a percent scale on the left gives the heights a meaning.
func _chart(top: float, width: float) -> void:
	var left_margin := 30.0
	var area := Rect2(PAD + left_margin, top + 24.0, width - left_margin, size.y - PAD - 14.0 - (top + 24.0))
	if area.size.y < 30.0:
		return
	var head_y: float = top + heavy.get_ascent(SMALL)
	draw_string(heavy, Vector2(PAD, head_y), "Tần suất chữ cái", HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, GREY)
	var lx: float = PAD + 112.0
	draw_rect(Rect2(lx, head_y - 9.0, 10.0, 10.0), BAR_DONE if is_solved else BAR)
	draw_string(regular, Vector2(lx + 14.0, head_y), "bản giải", HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, GREY)
	draw_line(Vector2(lx + 74.0, head_y - 4.0), Vector2(lx + 88.0, head_y - 4.0), MARK, 2.0)
	var legend := "tiếng Anh thông thường (%d chữ cái)" % Logic.letter_total(counts)
	draw_string(regular, Vector2(lx + 92.0, head_y), legend, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, GREY)
	var shares: PackedFloat32Array = Logic.frequencies(counts)
	var ceiling := 15.0
	for i in range(Logic.ALPHABET):
		ceiling = maxf(ceiling, maxf(shares[i], float(Logic.ENGLISH[i])) * 1.1)
	var step := 5.0
	var level := 0.0
	while level <= ceiling:
		var gy: float = area.end.y - level / ceiling * area.size.y
		draw_line(Vector2(area.position.x, gy), Vector2(area.end.x, gy), LINE, 1.0)
		draw_string(regular, Vector2(PAD, gy + 4.0), "%d%%" % int(level), HORIZONTAL_ALIGNMENT_RIGHT, left_margin - 4.0, SMALL - 1, GREY)
		level += step
	var slot: float = area.size.x / Logic.ALPHABET
	var colour := BAR_DONE if is_solved else BAR
	for i in range(Logic.ALPHABET):
		var left: float = area.position.x + slot * i
		var bar_h: float = shares[i] / ceiling * area.size.y
		draw_rect(Rect2(left + slot * 0.2, area.end.y - bar_h, slot * 0.6, bar_h), colour)
		var mark_y: float = area.end.y - float(Logic.ENGLISH[i]) / ceiling * area.size.y
		draw_line(Vector2(left + slot * 0.12, mark_y), Vector2(left + slot * 0.88, mark_y), MARK, 2.0)
		draw_string(regular, Vector2(left, area.end.y + 12.0), char(65 + i), HORIZONTAL_ALIGNMENT_CENTER, slot, SMALL - 1, GREY)

func _wrap(text: String, limit: float) -> Array[String]:
	var rows: Array[String] = []
	for paragraph in text.split("\n"):
		var row := ""
		for word in paragraph.split(" "):
			var trial: String = word if row == "" else row + " " + word
			if row != "" and regular.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x > limit:
				rows.append(row)
				row = word
			else:
				row = trial
		rows.append(row)
	return rows
