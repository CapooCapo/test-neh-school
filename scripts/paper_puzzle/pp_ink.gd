extends RefCounted
# A small RGBA8 raster with antialiased primitives. Used to draw the document's ink layer.
var w: int
var h: int
var data: PackedByteArray

func _init(width: int, height: int) -> void:
	w = width
	h = height
	data = PackedByteArray()
	data.resize(w * h * 4)
	data.fill(0)

func blend(x: int, y: int, col: Color, cov: float) -> void:
	if x < 0 or y < 0 or x >= w or y >= h:
		return
	var a: float = col.a * cov
	if a <= 0.004:
		return
	var i: int = (y * w + x) * 4
	var da: float = float(data[i + 3]) / 255.0
	var oa: float = a + da * (1.0 - a)
	var k: float = da * (1.0 - a)
	data[i] = clampi(roundi((col.r * a + float(data[i]) / 255.0 * k) / oa * 255.0), 0, 255)
	data[i + 1] = clampi(roundi((col.g * a + float(data[i + 1]) / 255.0 * k) / oa * 255.0), 0, 255)
	data[i + 2] = clampi(roundi((col.b * a + float(data[i + 2]) / 255.0 * k) / oa * 255.0), 0, 255)
	data[i + 3] = clampi(roundi(oa * 255.0), 0, 255)

func disc(cx: float, cy: float, r: float, col: Color) -> void:
	var x0: int = int(floor(cx - r - 1.0))
	var x1: int = int(ceil(cx + r + 1.0))
	var y0: int = int(floor(cy - r - 1.0))
	var y1: int = int(ceil(cy + r + 1.0))
	for y in range(maxi(y0, 0), mini(y1, h - 1) + 1):
		for x in range(maxi(x0, 0), mini(x1, w - 1) + 1):
			var d: float = Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			var cov: float = clampf(r + 0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				blend(x, y, col, cov)

func line(a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var r: float = maxf(width * 0.5, 0.5)
	var length: float = a.distance_to(b)
	var steps: int = maxi(1, int(length / maxf(r * 0.7, 0.4)))
	for s in range(steps + 1):
		var p: Vector2 = a.lerp(b, float(s) / float(steps))
		disc(p.x, p.y, r, col)

func polyline(points: PackedVector2Array, width: float, col: Color) -> void:
	for i in range(points.size() - 1):
		line(points[i], points[i + 1], width, col)

# Filled rectangle with fractional edges (partial pixel coverage).
func rect_fill(x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
	for iy in range(maxi(int(floor(y0)), 0), mini(int(ceil(y1)), h)):
		var cy: float = minf(y1, float(iy + 1)) - maxf(y0, float(iy))
		if cy <= 0.0:
			continue
		for ix in range(maxi(int(floor(x0)), 0), mini(int(ceil(x1)), w)):
			var cx: float = minf(x1, float(ix + 1)) - maxf(x0, float(ix))
			if cx > 0.0:
				blend(ix, iy, col, cx * cy)

func circle_outline(c: Vector2, r: float, width: float, col: Color) -> void:
	var n: int = maxi(12, int(TAU * r / 2.0))
	var prev: Vector2 = c + Vector2(r, 0)
	for i in range(1, n + 1):
		var p: Vector2 = c + Vector2(cos(TAU * float(i) / float(n)), sin(TAU * float(i) / float(n))) * r
		line(prev, p, width, col)
		prev = p

func to_image() -> Image:
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
