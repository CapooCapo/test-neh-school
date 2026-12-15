extends RefCounted
# The look of Peter's computer: an early-2000s desktop with glossy blue title bars, a green menu
# button and a blue taskbar. Colours are our own; there is no real logo or system name anywhere.
# Gradients are drawn from small cached textures so rounded shapes keep several colour stops.

const CLIENT := Color("ece9d8")
const FRAME_ACTIVE := Color("0a48d0")
const FRAME_IDLE := Color("7f9bdc")
const TITLE_ACTIVE := [[0.0, Color("5aa2ff")], [0.12, Color("1a6cf2")], [0.5, Color("0b5ae0")], [0.88, Color("0a4fd2")], [1.0, Color("0d47b8")]]
const TITLE_IDLE := [[0.0, Color("b7cbf2")], [0.12, Color("94b0ea")], [0.5, Color("839fe0")], [1.0, Color("7690d4")]]
const TASKBAR := [[0.0, Color("4a90f5")], [0.08, Color("2b6be2")], [0.5, Color("2459d6")], [1.0, Color("1b45b4")]]
const TRAY := [[0.0, Color("2aa6f5")], [0.1, Color("1490e8")], [1.0, Color("0d6ccc")]]
const START := [[0.0, Color("8ad47c")], [0.15, Color("46a83e")], [0.6, Color("36922f")], [1.0, Color("2a7524")]]
const TASK := [[0.0, Color("5b9bff")], [0.15, Color("3c7ff0")], [1.0, Color("2f6ae0")]]
const TASK_ON := [[0.0, Color("1a49b6")], [1.0, Color("1e52c4")]]
const CLOSE := [[0.0, Color("f0a088")], [0.2, Color("e05a38")], [1.0, Color("c03c1c")]]
const CORNER := [[0.0, Color("8ab8ff")], [0.2, Color("3d7ef5")], [1.0, Color("2560e0")]]
const MENU_HEAD := [[0.0, Color("3a8cf5")], [0.15, Color("1a63e0")], [1.0, Color("0e4ec8")]]
const MENU_FOOT := [[0.0, Color("2f78ea")], [1.0, Color("1647b8")]]
const SELECT := Color("316ac5")

static var _ramps := {}
static var _fonts := {}

# A texture holding a gradient running top to bottom (or left to right).
static func ramp(stops: Array, across := false) -> GradientTexture2D:
	var key := str(stops) + str(across)
	if _ramps.has(key):
		return _ramps[key]
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colours := PackedColorArray()
	for stop in stops:
		offsets.append(stop[0])
		colours.append(stop[1])
	gradient.offsets = offsets
	gradient.colors = colours
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(1, 0) if across else Vector2(0, 1)
	texture.width = 64 if across else 4
	texture.height = 4 if across else 64
	_ramps[key] = texture
	return texture

static func lighter(stops: Array, amount: float) -> Array:
	var out := []
	for stop in stops:
		out.append([stop[0], stop[1].lightened(amount) if amount > 0.0 else stop[1].darkened(-amount)])
	return out

# A panel style filled with a gradient, for bars that need no rounded corners.
static func panel(stops: Array, margins := Vector4(0, 0, 0, 0)) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = ramp(stops)
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	return style

# Outline of a rectangle whose corners are rounded by radii (top left, top right, bottom right, bottom left).
static func rounded(rect: Rect2, radii: Vector4) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := [
		[rect.position + Vector2(radii.x, radii.x), radii.x, PI],
		[Vector2(rect.end.x - radii.y, rect.position.y + radii.y), radii.y, PI * 1.5],
		[rect.end - Vector2(radii.z, radii.z), radii.z, 0.0],
		[Vector2(rect.position.x + radii.w, rect.end.y - radii.w), radii.w, PI * 0.5],
	]
	for corner in corners:
		if corner[1] <= 0.0:
			points.append(corner[0])
			continue
		for step in range(7):
			var angle: float = corner[2] + step * (PI * 0.5) / 6.0
			points.append(corner[0] + Vector2(cos(angle), sin(angle)) * corner[1])
	return points

static func fill(canvas: CanvasItem, rect: Rect2, stops: Array, radii := Vector4.ZERO, across := false) -> void:
	var points := rounded(rect, radii)
	var uvs := PackedVector2Array()
	for point in points:
		uvs.append((point - rect.position) / rect.size)
	canvas.draw_polygon(points, PackedColorArray([Color.WHITE]), uvs, ramp(stops, across))

static func outline(canvas: CanvasItem, rect: Rect2, colour: Color, radii := Vector4.ZERO, width := 1.0) -> void:
	var points := rounded(rect.grow(-width * 0.5), radii)
	points.append(points[0])
	canvas.draw_polyline(points, colour, width, true)

static func font(bold := false, italic := false) -> Font:
	var key := str(bold) + str(italic)
	if _fonts.has(key):
		return _fonts[key]
	var face := FontVariation.new()
	face.base_font = ThemeDB.fallback_font
	if bold:
		face.variation_embolden = 0.7
	if italic:
		face.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.22, 1), Vector2.ZERO)
	_fonts[key] = face
	return face

static func shadowed(canvas: CanvasItem, at: Vector2, line: String, size: int, colour: Color, width := -1.0, bold := false, italic := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var face := font(bold, italic)
	canvas.draw_string(face, at + Vector2(1, 1), line, align, width, size, Color(0, 0, 0, 0.45))
	canvas.draw_string(face, at, line, align, width, size, colour)

# The picture for an app, drawn in a box of side s with its top left at origin.
static func glyph(canvas: CanvasItem, kind: String, origin: Vector2, s: float) -> void:
	canvas.draw_set_transform(origin, 0.0, Vector2.ONE * (s / 44.0))
	var face := ThemeDB.fallback_font
	match kind:
		"terminal":
			canvas.draw_rect(Rect2(0, 2, 44, 38), Color("1b1f27"))
			canvas.draw_rect(Rect2(0, 2, 44, 7), Color("8fb2e8"))
			canvas.draw_rect(Rect2(0, 2, 44, 38), Color("5a6070"), false, 2.0)
			canvas.draw_string(face, Vector2(5, 32), ">_", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("6af07e"))
		"mail":
			canvas.draw_rect(Rect2(1, 9, 42, 28), Color("f6f3e6"))
			canvas.draw_rect(Rect2(1, 9, 42, 28), Color("8f8a70"), false, 1.5)
			canvas.draw_polyline(PackedVector2Array([Vector2(2, 10), Vector2(22, 26), Vector2(42, 10)]), Color("3a5fa8"), 2.5, true)
		"recover":
			canvas.draw_rect(Rect2(0, 4, 44, 36), Color("f2efe4"))
			canvas.draw_rect(Rect2(4, 8, 36, 28), Color("4a8fd8"))
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(4, 36), Vector2(18, 20), Vector2(30, 36)]), Color("4ca642"))
			canvas.draw_polyline(PackedVector2Array([Vector2(26, 8), Vector2(22, 18), Vector2(30, 24), Vector2(24, 36)]), Color.WHITE, 1.8)
			canvas.draw_rect(Rect2(0, 4, 44, 36), Color("8f8a70"), false, 1.5)
		"cipher":
			canvas.draw_arc(Vector2(22, 18), 11, PI, TAU, 16, Color("b8bec8"), 4.0, true)
			canvas.draw_rect(Rect2(6, 18, 32, 24), Color("e9b440"))
			canvas.draw_rect(Rect2(6, 18, 32, 24), Color("9a6d12"), false, 1.5)
			canvas.draw_circle(Vector2(22, 28), 3.5, Color("4a3410"))
			canvas.draw_rect(Rect2(21, 29, 2, 7), Color("4a3410"))
		"photos":
			canvas.draw_rect(Rect2(2, 6, 40, 32), Color("f6f3e6"))
			canvas.draw_rect(Rect2(6, 10, 32, 24), Color("6a9fd8"))
			canvas.draw_circle(Vector2(14, 18), 4, Color("f2c94c"))
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(6, 34), Vector2(18, 22), Vector2(26, 30), Vector2(32, 24), Vector2(38, 34)]), Color("4ca642"))
			canvas.draw_rect(Rect2(2, 6, 40, 32), Color("8f8a70"), false, 1.5)
		"floppy":
			canvas.draw_rect(Rect2(3, 3, 38, 38), Color("2f4f8f"))
			canvas.draw_rect(Rect2(11, 3, 22, 13), Color("c9ccd2"))
			canvas.draw_rect(Rect2(25, 5, 5, 9), Color("2f4f8f"))
			canvas.draw_rect(Rect2(8, 24, 28, 17), Color("f2efe4"))
			canvas.draw_rect(Rect2(3, 3, 38, 38), Color("1c2f5c"), false, 1.5)
		"file":
			canvas.draw_rect(Rect2(8, 3, 28, 38), Color("f6f3e6"))
			canvas.draw_rect(Rect2(8, 3, 28, 38), Color("8f8a70"), false, 1.5)
			canvas.draw_rect(Rect2(14, 12, 16, 4), Color("d94a4a"))
			canvas.draw_rect(Rect2(14, 22, 10, 4), Color("d94a4a"))
			canvas.draw_rect(Rect2(14, 31, 16, 4), Color("9aa0ab"))
		"folder":
			canvas.draw_rect(Rect2(6, 12, 32, 26), Color("e8c04a"))
			canvas.draw_rect(Rect2(6, 8, 14, 6), Color("d2a82e"))
			canvas.draw_rect(Rect2(18, 24, 10, 9), Color("3a3d45"))
			canvas.draw_arc(Vector2(23, 24), 4.5, PI, TAU, 12, Color("3a3d45"), 2.0)
		"trash":
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(9, 12), Vector2(35, 12), Vector2(32, 42), Vector2(12, 42)]), Color("b9c4d2"))
			canvas.draw_rect(Rect2(6, 7, 32, 5), Color("dde3ec"))
			for x in [16.0, 22.0, 28.0]:
				canvas.draw_line(Vector2(x, 16), Vector2(x, 38), Color("6d7a8c"), 1.5)
		"power":
			canvas.draw_rect(Rect2(2, 2, 40, 40), Color("e0603a"))
			canvas.draw_rect(Rect2(2, 2, 40, 40), Color.WHITE, false, 2.5)
			canvas.draw_arc(Vector2(22, 24), 11, -PI * 0.3, PI * 1.3, 20, Color.WHITE, 4.0, true)
			canvas.draw_line(Vector2(22, 9), Vector2(22, 23), Color.WHITE, 4.0)
		"start":
			canvas.draw_circle(Vector2(22, 22), 17, Color(1, 1, 1, 0.95))
			canvas.draw_circle(Vector2(22, 22), 12, Color("3c9a34"))
			canvas.draw_circle(Vector2(22, 22), 5, Color(1, 1, 1, 0.95))
	canvas.draw_set_transform(Vector2.ZERO)
