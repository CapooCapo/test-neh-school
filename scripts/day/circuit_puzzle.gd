extends Control
# The lab's wiring task (Ngày 2 side quest): two lamps in series on a power supply that can only
# take so much current. The player puts the formulas together from tiles (R = R₁ + R₂, then
# I = U / R), works out the current, then picks the resistor to add in series so the supply
# holds. A wrong step costs a little time (`missed`) and is tried again.
signal solved
signal missed
signal closed
enum Stage {SERIES, OHM, CURRENT, GUARD, DONE}
const TILES := ["I", "U", "R", "R₁", "R₂", "P", "=", "+", "−", "×", "/"]
const SERIES := ["R", "=", "R₁", "+", "R₂"]
const OHM := ["I", "=", "U", "/", "R"]
var rng := RandomNumberGenerator.new()
var stage := Stage.SERIES
# The circuit: supply voltage, the two lamps, the supply's limit.
var volts := 12
var r1 := 4
var r2 := 2
var limit := 1.5
var built: Array[String] = []
var options: Array = []
var panel: PanelContainer
var heading: Label
var diagram: Label
var task: Label
var line: Label
var tiles: GridContainer
var answers: HBoxContainer
var verdict: Label
var schematic: Control
var steps_row: HBoxContainer
const UI := preload("res://scripts/day/school_ui.gd")
const STEP_NAMES := ["Điện trở tương đương", "Định luật Ôm", "Tính I", "Chọn R3"]
# Quicksand's subscript digits are too small to read on a tile: shown as R1, R2, R3.
static func plain(text: String) -> String:
	return text.replace("₁", "1").replace("₂", "2").replace("₃", "3")

func setup() -> void:
	name = "CircuitPuzzle"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The physics worksheet: graph paper, the circuit drawn on it, the four steps along the top.
	panel = UI.GraphPaper.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(800, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", UI.paper_box(Vector4(30, 18, 30, 18)))
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	panel.add_child(stack)
	var top := HBoxContainer.new()
	stack.add_child(top)
	heading = UI.label(21, UI.INK, 700)
	heading.text = "Phiếu thực hành · Đấu nối mạch điện"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	var subject := UI.badge("VẬT LÝ", UI.BLUE, UI.NAVY, 12)
	subject.custom_minimum_size = Vector2(76, 26)
	top.add_child(subject)
	steps_row = HBoxContainer.new()
	steps_row.add_theme_constant_override("separation", 6)
	stack.add_child(steps_row)
	for i in range(STEP_NAMES.size()):
		var chip := UI.label(12, UI.INK, 700, false)
		chip.text = "%d · %s" % [i + 1, STEP_NAMES[i]]
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps_row.add_child(chip)
	schematic = Control.new()
	schematic.custom_minimum_size = Vector2(740, 158)
	schematic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	schematic.draw.connect(_draw_schematic)
	stack.add_child(schematic)
	diagram = UI.label(14, UI.INK_SOFT, 600)
	diagram.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(diagram)
	task = UI.label(17, UI.INK, 700)
	stack.add_child(task)
	line = UI.label(28, UI.STICKY, 700)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.custom_minimum_size.y = 50
	line.add_theme_stylebox_override("normal", UI.box(Color(0, 0, 0, 0.55), UI.PAPER_EDGE, 1, 4, Vector4(12, 4, 12, 4)))
	stack.add_child(line)
	tiles = GridContainer.new()
	tiles.columns = 11
	tiles.add_theme_constant_override("h_separation", 6)
	stack.add_child(tiles)
	for tile in TILES:
		var button := _button(plain(tile), _press.bind(tile), "tile")
		button.custom_minimum_size = Vector2(60, 46)
		if tile in ["=", "+", "−", "×", "/"]:
			for state in ["normal", "hover"]:
				var style := button.get_theme_stylebox(state) as StyleBoxFlat
				style.bg_color = Color(0.07, 0.065, 0.04, 0.96) if state == "normal" else Color(0.14, 0.12, 0.06, 0.99)
				style.border_color = Color(UI.STICKY, 0.6 if state == "normal" else 1.0)
		tiles.add_child(button)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_child(_button("Xóa", _clear_line, "ghost"))
	tools.add_child(_button("Kiểm tra", _check_line, "ghost"))
	tools.add_child(_button("Thôi · Esc", close, "ghost"))
	tiles.set_meta("tools", tools)
	stack.add_child(tools)
	answers = HBoxContainer.new()
	answers.add_theme_constant_override("separation", 10)
	stack.add_child(answers)
	verdict = UI.label(15, UI.INK, 600)
	verdict.custom_minimum_size.y = 40
	stack.add_child(verdict)
	hide()

func _button(text: String, press: Callable, look := "paper") -> Button:
	var button := Button.new()
	button.text = text
	UI.style_button(button, look, 20 if look == "tile" else 16)
	button.custom_minimum_size.y = 40
	button.pressed.connect(press)
	return button

# The circuit as a physics drawing: the supply on the left, the two lamps and the resistor to
# find along the top, an ammeter at the bottom. The part the current step is about is ringed.
func _draw_schematic() -> void:
	var c := schematic
	var font := UI.font(600)
	var ink := UI.INK
	var w := c.size.x
	var left := 70.0
	var right := w - 70.0
	var top := 34.0
	var bottom := 128.0
	var mid := (top + bottom) * 0.5
	var focus := Color(UI.BLUE, 0.22)
	var lamp_x := [left + (right - left) * 0.3, left + (right - left) * 0.52]
	var r3_x := left + (right - left) * 0.78
	var meter_x := (left + right) * 0.5
	# Wires.
	c.draw_polyline(PackedVector2Array([Vector2(left, mid - 10), Vector2(left, top), Vector2(right, top), Vector2(right, bottom), Vector2(left, bottom), Vector2(left, mid + 10)]), ink, 2.0, true)
	# The supply: a long and a short plate.
	if stage == Stage.OHM:
		c.draw_circle(Vector2(left, mid), 30, focus)
	c.draw_line(Vector2(left - 18, mid - 10), Vector2(left + 18, mid - 10), ink, 2.0)
	c.draw_line(Vector2(left - 9, mid + 10), Vector2(left + 9, mid + 10), ink, 5.0)
	var supply := "U = %d V" % volts
	c.draw_string(font, Vector2(left - 26 - font.get_string_size(supply, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, mid + 5), supply, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	c.draw_string(font, Vector2(left + 22, mid - 14), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.BAD)
	# The lamps.
	var resistances := [r1, r2]
	for i in range(2):
		var at := Vector2(lamp_x[i], top)
		if stage == Stage.SERIES:
			c.draw_circle(at, 30, focus)
		c.draw_circle(at, 17, UI.PAPER)
		c.draw_arc(at, 17, 0, TAU, 32, ink, 2.0, true)
		var d := 17 * 0.7071
		c.draw_line(at + Vector2(-d, -d), at + Vector2(d, d), ink, 2.0, true)
		c.draw_line(at + Vector2(-d, d), at + Vector2(d, -d), ink, 2.0, true)
		var name_text := "Đèn %d · R%d = %d Ω" % [i + 1, i + 1, resistances[i]]
		c.draw_string(font, at + Vector2(-70, 38), name_text, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, ink)
	# The resistor still to choose.
	var r3 := Rect2(r3_x - 28, top - 9, 56, 18)
	if stage == Stage.GUARD:
		c.draw_circle(Vector2(r3_x, top), 34, focus)
	c.draw_rect(r3, UI.PAPER)
	if stage == Stage.GUARD:
		c.draw_rect(r3, UI.BLUE, false, 2.5)
	else:
		var x := r3.position.x
		while x < r3.end.x:
			c.draw_line(Vector2(x, r3.position.y), Vector2(minf(x + 5, r3.end.x), r3.position.y), Color(ink, 0.5), 1.5)
			c.draw_line(Vector2(x, r3.end.y), Vector2(minf(x + 5, r3.end.x), r3.end.y), Color(ink, 0.5), 1.5)
			x += 9
		c.draw_line(r3.position, Vector2(r3.position.x, r3.end.y), Color(ink, 0.5), 1.5)
		c.draw_line(Vector2(r3.end.x, r3.position.y), r3.end, Color(ink, 0.5), 1.5)
	c.draw_string(font, Vector2(r3_x - 40, top + 38), "R3 = ?", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, UI.BLUE if stage == Stage.GUARD else Color(ink, 0.6))
	# The ammeter.
	var meter := Vector2(meter_x, bottom)
	if stage == Stage.CURRENT:
		c.draw_circle(meter, 30, focus)
	c.draw_circle(meter, 15, UI.PAPER)
	c.draw_arc(meter, 15, 0, TAU, 32, ink, 2.0, true)
	c.draw_string(UI.font(700), meter + Vector2(-6, 6), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	c.draw_string(font, meter + Vector2(24, -9), "Ampe kế · nguồn chịu tối đa %s A" % _num(limit), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.BAD)

func _paint_steps() -> void:
	var at := mini(int(stage), STEP_NAMES.size())
	for i in range(steps_row.get_child_count()):
		var chip: Label = steps_row.get_child(i)
		var done := i < at
		var now := i == at
		chip.add_theme_color_override("font_color", UI.NAVY if now else (UI.GOOD if done else UI.INK_SOFT))
		chip.add_theme_stylebox_override("normal", UI.box(UI.BLUE if now else (Color(UI.GOOD, 0.12) if done else Color(UI.INK, 0.05)), Color.TRANSPARENT, 0, 12, Vector4(8, 4, 8, 4)))
		chip.text = ("✓ " if done else "%d · " % (i + 1)) + STEP_NAMES[i]

# Values with whole answers: I = U / (R₁ + R₂) and the resistor to add, U / limit − (R₁ + R₂).
func roll() -> void:
	while true:
		volts = [6, 9, 12, 18, 24][rng.randi_range(0, 4)]
		r1 = rng.randi_range(2, 8)
		r2 = rng.randi_range(1, 6)
		var sum := r1 + r2
		if volts % sum != 0:
			continue
		var limits := []
		for candidate in [0.5, 1.0, 1.5, 2.0, 3.0]:
			var need: float = volts / candidate
			if candidate < float(volts) / sum and is_equal_approx(need, roundf(need)) and need - sum >= 1.0:
				limits.append(candidate)
		if limits.is_empty():
			continue
		limit = limits[rng.randi_range(0, limits.size() - 1)]
		return

func current() -> int:
	return volts / (r1 + r2)

func guard_resistor() -> int:
	return roundi(volts / limit) - (r1 + r2)

func open() -> void:
	roll()
	stage = Stage.SERIES
	diagram.text = "Hai đèn mắc nối tiếp vào nguồn U = %d V · nguồn chỉ chịu được dòng tối đa %s A" % [volts, _num(limit)]
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_stage()

func is_open() -> bool:
	return visible

func close() -> void:
	if not visible:
		return
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

static func _num(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(value).replace(".", ",")

func _show_stage() -> void:
	built.clear()
	_update_line()
	verdict.text = ""
	for child in answers.get_children():
		child.queue_free()
	_paint_steps()
	schematic.queue_redraw()
	var building := stage in [Stage.SERIES, Stage.OHM]
	tiles.visible = building
	tiles.get_meta("tools").visible = building
	match stage:
		Stage.SERIES: task.text = "Bước 1/4 · Hai đèn mắc nối tiếp. Ghép công thức điện trở tương đương R."
		Stage.OHM: task.text = "Bước 2/4 · Ghép định luật Ôm để tính cường độ dòng điện I qua mạch."
		Stage.CURRENT:
			task.text = "Bước 3/4 · R = %d + %d = %d Ω. Vậy I = U / R = ?" % [r1, r2, r1 + r2]
			_offer([current(), current() * 2, maxi(1, current() - 1) if current() > 1 else 3, volts + r1 + r2], "%d A")
		Stage.GUARD:
			task.text = "Bước 4/4 · I = %d A vượt quá %s A nguồn chịu được. Mắc thêm điện trở R3 nối tiếp: R3 nhỏ nhất là bao nhiêu?" % [current(), _num(limit)]
			_offer([guard_resistor(), guard_resistor() + 3, maxi(1, guard_resistor() - 1) if guard_resistor() > 1 else guard_resistor() + 1, roundi(volts / limit)], "%d Ω")

func _offer(values: Array, format: String) -> void:
	var unique: Array = []
	for value in values:
		if not unique.has(value):
			unique.append(value)
	var extra := 1
	while unique.size() < 4:
		if not unique.has(values[0] + extra * 5):
			unique.append(values[0] + extra * 5)
		extra += 1
	options = unique.duplicate()
	for i in range(options.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = options[i]
		options[i] = options[j]
		options[j] = swap
	for i in range(options.size()):
		var pick := _button("%d · %s" % [i + 1, format % options[i]], choose.bind(i))
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y = 46
		answers.add_child(pick)

func _press(tile: String) -> void:
	if built.size() < 7:
		built.append(tile)
		_update_line()

func _clear_line() -> void:
	built.clear()
	_update_line()

func _update_line() -> void:
	line.text = plain(" ".join(built)) if not built.is_empty() else "…"

# The formula being built, checked against the stage's.
func _check_line() -> void:
	var want: Array = SERIES if stage == Stage.SERIES else OHM
	var got: Array = built.duplicate()
	var ok := got == want
	if not ok and stage == Stage.SERIES:
		ok = got == ["R", "=", "R₂", "+", "R₁"]
	if ok:
		stage = Stage.OHM if stage == Stage.SERIES else Stage.CURRENT
		_show_stage()
		verdict.text = "Đúng công thức."
		verdict.add_theme_color_override("font_color", UI.GOOD)
	else:
		missed.emit()
		verdict.text = "Chưa đúng. " + ("Mắc nối tiếp thì các điện trở cộng lại." if stage == Stage.SERIES else "Dòng điện tỉ lệ thuận với U và tỉ lệ nghịch với R.")
		verdict.add_theme_color_override("font_color", UI.BAD)
		built.clear()
		_update_line()

# The right value of the current stage.
func answer() -> int:
	return current() if stage == Stage.CURRENT else guard_resistor()

func choose(index: int) -> void:
	if not visible or not stage in [Stage.CURRENT, Stage.GUARD] or index < 0 or index >= options.size():
		return
	if options[index] != answer():
		missed.emit()
		verdict.text = "Chưa đúng, tính lại nhé." if stage == Stage.CURRENT else "Chưa đúng. Nguồn chịu được I ≤ %s A nên R tổng ≥ U / I = %d Ω." % [_num(limit), roundi(volts / limit)]
		verdict.add_theme_color_override("font_color", UI.BAD)
		return
	if stage == Stage.CURRENT:
		stage = Stage.GUARD
		_show_stage()
		return
	stage = Stage.DONE
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	solved.emit()

# Builds a formula from its tiles (for tests and the key shortcut-free flow).
func enter(formula: Array) -> void:
	built.clear()
	for tile in formula:
		_press(tile)
	_check_line()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key == KEY_ESCAPE:
		close()
	elif key >= KEY_1 and key <= KEY_4 and stage in [Stage.CURRENT, Stage.GUARD]:
		choose(key - KEY_1)
	elif key == KEY_BACKSPACE and not built.is_empty():
		built.pop_back()
		_update_line()
	elif key in [KEY_ENTER, KEY_KP_ENTER] and stage in [Stage.SERIES, Stage.OHM]:
		_check_line()
	else:
		return
	get_viewport().set_input_as_handled()
