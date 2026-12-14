extends Control
# The corrupted file. Its window has missing chunks: the cells in the file's "mask" are not drawn,
# so whatever lies behind the window shows through them. Drag this window over the scanned sheet in
# the Photos app and line them up; the letters that show through the holes, read left to right and
# top to bottom, are the key. Cells are the same size as the cells of the scan (SCAN_CELL pixels).
# Only this control leaves the holes empty; the OS gives the window no background of its own.
const P := preload("res://scripts/computer/paper_logic.gd")
const PAD := 12.0
const STRIP := 26.0
const DARK := Color("15171d")
const BAR_RED := Color(1.0, 0.2, 0.3, 0.7)
const BAR_CYAN := Color(0.2, 0.9, 1.0, 0.7)
var file: Dictionary
var cols := 12
var rows := 9
var cell := float(P.SCAN_CELL)
var holes := {}
var font: Font = ThemeDB.fallback_font

func _init(data: Dictionary = {}) -> void:
	file = data
	cols = int(data.get("cols", 12))
	rows = int(data.get("rows", 9))
	cell = float(data.get("cell", P.SCAN_CELL))
	for spot in data.get("mask", []):
		holes[spot] = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(cols * cell + PAD * 2.0, rows * cell + PAD * 2.0 + STRIP)
	size = custom_minimum_size

# Where the grid starts inside this control.
func grid_origin() -> Vector2:
	return Vector2(PAD, PAD + STRIP)

func hole_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for spot in holes:
		out.append(P.hole_rect(spot, cell, 2.0))
	return out

func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, STRIP), Color("3a1f26"))
	draw_string(font, Vector2(10, 19), "%s  ·  khối dữ liệu hỏng: %d" % [String(file.get("name", "?")), holes.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("ffb4b4"))
	draw_rect(Rect2(0, STRIP, PAD, size.y - STRIP), DARK)
	draw_rect(Rect2(size.x - PAD, STRIP, PAD, size.y - STRIP), DARK)
	draw_rect(Rect2(0, STRIP, size.x, PAD), DARK)
	draw_rect(Rect2(0, size.y - PAD, size.x, PAD), DARK)
	var origin: Vector2 = grid_origin()
	var hex := "0123456789ABCDEF"
	for y in range(rows):
		for x in range(cols):
			var spot := Vector2i(x, y)
			var rect := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
			if holes.has(spot):
				draw_rect(P.hole_rect(spot, cell, 2.0).grow(1.5), Color(1.0, 0.35, 0.35, 0.8), false, 1.5)
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector2i(x * 31 + 7, y * 17 + 3))
			draw_rect(rect, DARK)
			draw_string(font, rect.position + Vector2(0, cell * 0.64), hex[rng.randi_range(0, 15)] + hex[rng.randi_range(0, 15)], HORIZONTAL_ALIGNMENT_CENTER, cell, int(cell * 0.38), Color(0.35, 0.4, 0.5, 0.75))
			if rng.randf() < 0.12:
				draw_rect(Rect2(rect.position + Vector2(0, rng.randf() * cell * 0.8), Vector2(cell, 3.0)), BAR_RED if rng.randf() < 0.5 else BAR_CYAN)
