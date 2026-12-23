extends Control
# Viewfinder drawn while the player aims the camera (right click toggles it).
# Indicators sit below the clock and above the battery gauge of compact_hud
# so the two layers never overlap.

const MARGIN := 24.0
const LINE := 3.0
const INK := Color(1, 1, 1, 0.9)
const BATTERY_GREEN := Color(0.55, 0.78, 0.22)

var world: Node3D
var refresh := 0.0

func _process(delta: float) -> void:
	var p: CharacterBody3D = world.player
	var showing: bool = p.camera_aiming and p.held_visual.camera_raised() and p.selected_item() == "camera" and not p.is_hidden() and not world.survival.opening.playing and not world.survival.finished
	if showing != visible:
		visible = showing
	if not visible:
		return
	refresh -= delta
	if refresh <= 0:
		refresh = 0.25
		queue_redraw()

func _draw() -> void:
	var view := get_viewport_rect().size
	if world.player.camera_is_phone:
		_draw_phone_app(view)
		return
	_draw_corners(Rect2(Vector2(MARGIN, MARGIN), view - Vector2(MARGIN, MARGIN) * 2), Vector2(view.x * 0.155, view.y * 0.25))
	var focus := Rect2(view * Vector2(0.31, 0.32), view * Vector2(0.38, 0.345))
	_draw_corners(focus, Vector2(view.x * 0.06, view.y * 0.1))
	var center := view / 2
	draw_line(center - Vector2(11, 0), center + Vector2(11, 0), INK, LINE)
	draw_line(center - Vector2(0, 11), center + Vector2(0, 11), INK, LINE)
	_draw_indicators(Vector2(view.x - MARGIN - 32, 96))
	_draw_menu(Vector2(view.x - MARGIN - 32, view.y - 80))

# Night 0: the phone's camera app, held sideways. Brandless, like the phone at home.
const APP_BAR := Color(0, 0, 0, 0.55)
const APP_YELLOW := Color(1.0, 0.83, 0.29)

func _draw_phone_app(view: Vector2) -> void:
	var font := get_theme_default_font()
	var center := view / 2
	draw_rect(Rect2(0, 0, 64, view.y), APP_BAR)
	draw_rect(Rect2(view.x - 150, 0, 150, view.y), APP_BAR)
	# Left: flash, HDR, timer, settings.
	var bolt := Vector2(32, center.y - 150)
	draw_colored_polygon(PackedVector2Array([bolt + Vector2(3, -12), bolt + Vector2(-7, 2), bolt + Vector2(0, 2), bolt + Vector2(-3, 12), bolt + Vector2(7, -2), bolt + Vector2(0, -2)]), INK)
	draw_string(font, Vector2(16, center.y - 55), "HDR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	draw_arc(Vector2(32, center.y + 40), 10, 0, TAU, 24, INK, 1.5)
	draw_line(Vector2(32, center.y + 40), Vector2(32, center.y + 33), INK, 1.5)
	draw_line(Vector2(32, center.y + 40), Vector2(37, center.y + 40), INK, 1.5)
	var gear := Vector2(32, center.y + 135)
	draw_arc(gear, 6, 0, TAU, 16, INK, 1.5)
	for i in 8:
		var dir := Vector2.RIGHT.rotated(i * TAU / 8)
		draw_line(gear + dir * 8, gear + dir * 12, INK, 2.5)
	# Right: modes, the shutter, the last shot and the lens switch.
	var column := view.x - 75
	for mode in [["CHÂN DUNG", -150, INK], ["ẢNH", -112, APP_YELLOW], ["VIDEO", -74, INK]]:
		var width := font.get_string_size(mode[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(column - width / 2, center.y + mode[1]), mode[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, mode[2])
	draw_arc(Vector2(column, center.y), 37, 0, TAU, 48, INK, 3)
	draw_circle(Vector2(column, center.y), 30, Color(1, 1, 1, 0.95))
	draw_rect(Rect2(column - 22, center.y + 90, 44, 44), Color(0.25, 0.27, 0.3, 0.9))
	draw_rect(Rect2(column - 22, center.y + 90, 44, 44), INK, false, 1.5)
	var swap := Vector2(column, center.y + 190)
	draw_arc(swap, 14, 0, TAU, 32, Color(1, 1, 1, 0.25), 28)
	draw_arc(swap, 7, -0.4, PI - 0.4, 12, INK, 1.5)
	draw_arc(swap, 7, PI - 0.4, TAU - 0.4, 12, INK, 1.5)
	# Bottom centre: zoom stops, 1x chosen.
	for stop in [[-52, ".5", false], [0, "%.1fx" % world.player.phone_zoom if world.player.phone_zoom > 1.0 else "1x", true], [52, "2", false]]:
		var at := Vector2(center.x + stop[0], view.y - 58)
		draw_circle(at, 21 if stop[2] else 16, Color(0, 0, 0, 0.5))
		var width := font.get_string_size(stop[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, at + Vector2(-width / 2, 5), stop[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, APP_YELLOW if stop[2] else INK)
	# The focus square, with its exposure sun beside it.
	_draw_corners(Rect2(center - Vector2(48, 48), Vector2(96, 96)), Vector2(18, 18), APP_YELLOW)
	var sun := center + Vector2(64, 0)
	draw_line(sun - Vector2(0, 30), sun + Vector2(0, 30), APP_YELLOW, 1.2)
	draw_circle(sun, 5, APP_YELLOW)

func _draw_corners(rect: Rect2, arm: Vector2, ink := INK) -> void:
	var a := rect.position
	var b := rect.end
	for corner in [a, Vector2(b.x, a.y), Vector2(a.x, b.y), b]:
		var dir := Vector2(1 if corner.x == a.x else -1, 1 if corner.y == a.y else -1)
		draw_polyline(PackedVector2Array([corner + Vector2(arm.x * dir.x, 0), corner, corner + Vector2(0, arm.y * dir.y)]), ink, LINE)

# Right-aligned row: [HD] [4K] 25FPS  battery 99%
func _draw_indicators(right_top: Vector2) -> void:
	var font := get_theme_default_font()
	var percent: int = roundi(world.player.battery)
	var percent_text := "%d%%" % percent
	var x := right_top.x - font.get_string_size(percent_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, Vector2(x, right_top.y + 15), percent_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	x -= 52
	var body := Rect2(Vector2(x, right_top.y + 2), Vector2(42, 16))
	draw_rect(Rect2(body.position + Vector2(-4, 5), Vector2(4, 6)), INK)
	draw_rect(body, INK, false, 1.5)
	var fill := Rect2(body.position + Vector2(3, 3), Vector2((body.size.x - 6) * percent / 100.0, body.size.y - 6))
	draw_rect(fill, BATTERY_GREEN)
	x -= 66
	draw_string(font, Vector2(x, right_top.y + 16), "25FPS", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
	x -= 42
	draw_rect(Rect2(Vector2(x, right_top.y), Vector2(34, 20)), INK, false, 1.5)
	draw_string(font, Vector2(x + 7, right_top.y + 16), "4K", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
	x -= 42
	draw_rect(Rect2(Vector2(x, right_top.y), Vector2(34, 20)), INK)
	draw_string(font, Vector2(x + 6, right_top.y + 16), "HD", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.BLACK)

func _draw_menu(right_bottom: Vector2) -> void:
	var font := get_theme_default_font()
	var icon_x := right_bottom.x - 16
	for i in range(3):
		var y := right_bottom.y - 12 + i * 5
		draw_line(Vector2(icon_x + (0 if i == 1 else 4), y), Vector2(icon_x + 16, y), INK, 1.5)
		if i != 1:
			draw_line(Vector2(icon_x - 1, y), Vector2(icon_x + 2, y), INK, 1.5)
	var text_width := font.get_string_size("MENU", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string(font, Vector2(icon_x - 6 - text_width, right_bottom.y), "MENU", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
