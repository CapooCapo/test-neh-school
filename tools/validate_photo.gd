extends SceneTree
# godot --headless --path . --script tools/validate_photo.gd
const P := preload("res://scripts/computer/photo_logic.gd")
var failures := 0

func check(label: String, ok: bool) -> void:
	if ok:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _init() -> void:
	run()
	test_flatten()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func flat_rgb(w: int, h: int, value: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(w * h * 3)
	data.fill(value)
	return data

func flat_gray(w: int, h: int, value: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(w * h)
	data.fill(value)
	return data

func checker(w: int, h: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(w * h)
	for y in range(h):
		for x in range(w):
			data[y * w + x] = 220 if (x + y) % 2 == 0 else 30
	return data

func run() -> void:
	var rgb := PackedByteArray([255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255])
	var gray: PackedByteArray = P.to_gray(rgb)
	check("to_gray weights red, green, blue", gray.size() == 4 and gray[0] == 76 and gray[1] == 150 and gray[2] == 29 and gray[3] == 255)
	check("gray_to_rgb repeats the value", P.gray_to_rgb(PackedByteArray([7, 9])) == PackedByteArray([7, 7, 7, 9, 9, 9]))

	var two := PackedByteArray()
	for i in range(100):
		two.append(40 if i < 50 else 200)
	var t: int = P.otsu_threshold(two)
	check("otsu separates two groups", t >= 40 and t < 200)
	check("otsu of nothing is 128", P.otsu_threshold(PackedByteArray()) == 128)
	var points: Vector2i = P.percentile_levels(two, 2.0, 98.0)
	check("percentile levels find the two ends", points.x == 40 and points.y == 200)
	var same: Vector2i = P.percentile_levels(flat_gray(10, 10, 90))
	check("percentile levels always keep white above black", same.y > same.x)

	var scene := flat_gray(20, 20, 20)
	for y in range(4, 12):
		for x in range(5, 15):
			scene[y * 20 + x] = 200
	var box: Rect2i = P.bright_bounds(scene, 20, 20, 100)
	check("bright bounds find the sheet", box == Rect2i(5, 4, 10, 8))
	scene[0] = 255
	check("one stray bright pixel does not stretch the box", P.bright_bounds(scene, 20, 20, 100) == Rect2i(5, 4, 10, 8))
	check("no bright pixels gives an empty rect", P.bright_bounds(flat_gray(10, 10, 20), 10, 10, 100) == Rect2i())

	var cropped: PackedByteArray = P.crop(scene, 20, 20, Rect2i(5, 4, 10, 8), 1)
	check("crop keeps exactly the sheet", cropped.size() == 80 and cropped.count(200) == 80)
	check("crop clips to the image", P.crop(scene, 20, 20, Rect2i(15, 15, 30, 30), 1).size() == 25)
	check("crop outside the image is empty", P.crop(scene, 20, 20, Rect2i(40, 40, 5, 5), 1).is_empty())

	var canvas: PackedByteArray = flat_rgb(10, 10, 0)
	var piece: PackedByteArray = flat_rgb(3, 2, 255)
	var pasted: PackedByteArray = P.blit(canvas, 10, 10, piece, 3, 2, 2, 3)
	check("blit puts the piece in place", pasted[(3 * 10 + 2) * 3] == 255 and pasted[(4 * 10 + 4) * 3] == 255 and pasted[(3 * 10 + 5) * 3] == 0)
	check("blit does not change the input canvas", canvas.count(0) == 300)
	check("blit clips at the edge without error", P.blit(canvas, 10, 10, piece, 3, 2, 9, 9).count(255) == 3)
	check("blit clips at negative positions", P.blit(canvas, 10, 10, piece, 3, 2, -2, -1).count(255) == 3)

	var grad := PackedByteArray()
	grad.resize(20 * 10 * 3)
	for y in range(10):
		for x in range(20):
			for c in range(3):
				grad[(y * 20 + x) * 3 + c] = x * 10
	var ident: PackedByteArray = P.warp_quad(grad, 20, 10, PackedVector2Array([Vector2(0, 0), Vector2(19, 0), Vector2(19, 9), Vector2(0, 9)]), 20, 10)
	check("warp with the full image as quad changes nothing", ident == grad)
	var part: PackedByteArray = P.warp_quad(grad, 20, 10, PackedVector2Array([Vector2(2, 0), Vector2(12, 0), Vector2(12, 9), Vector2(2, 9)]), 11, 10)
	check("warp cuts out and keeps the gradient", part.size() == 11 * 10 * 3 and part[0] == 20 and part[10 * 3] == 120)
	var shrunk: PackedByteArray = P.warp_quad(grad, 20, 10, PackedVector2Array([Vector2(0, 0), Vector2(19, 0), Vector2(19, 9), Vector2(0, 9)]), 10, 5)
	check("warp can shrink: the last column is the last source column", shrunk[9 * 3] == 190)
	check("warp with bad corners returns nothing", P.warp_quad(grad, 20, 10, PackedVector2Array(), 4, 4).is_empty())

	var sharp: PackedByteArray = checker(16, 16)
	var blurred: PackedByteArray = P.box_blur_gray(sharp, 16, 16)
	check("flat picture has no sharpness", P.laplacian_variance(flat_gray(16, 16, 100), 16, 16) == 0.0)
	check("sharp picture beats the blurred one", P.laplacian_variance(sharp, 16, 16) > P.laplacian_variance(blurred, 16, 16) * 2.0)
	check("tiny picture gives 0", P.laplacian_variance(flat_gray(2, 2, 5), 2, 2) == 0.0)

	check("coverage: subject fully inside", P.coverage(Rect2(10, 10, 20, 20), Rect2(0, 0, 100, 100)) == 1.0)
	check("coverage: a quarter inside", absf(P.coverage(Rect2(0, 0, 100, 100), Rect2(50, 50, 100, 100)) - 0.25) < 0.001)
	check("coverage: no overlap", P.coverage(Rect2(0, 0, 10, 10), Rect2(50, 50, 10, 10)) == 0.0)
	check("coverage: empty subject", P.coverage(Rect2(0, 0, 0, 10), Rect2(0, 0, 100, 100)) == 0.0)
	check("quality: a perfect shot is 1", P.photo_quality(1.0, 0.0, 0.0) == 1.0)
	check("quality: half coverage halves it", absf(P.photo_quality(0.5, 0.0, 0.0) - 0.5) < 0.001)
	check("quality: 15 degrees of tilt halves it", absf(P.photo_quality(1.0, 15.0, 0.0) - 0.5) < 0.001)
	check("quality: 40 degrees of tilt ruins it", P.photo_quality(1.0, 40.0, 0.0) == 0.0)
	check("quality: shake lowers it", absf(P.photo_quality(1.0, 0.0, 0.5) - 0.5) < 0.001)
	check("verdict thresholds", P.scan_verdict(0.9)["status"] == "ok" and P.scan_verdict(0.6)["status"] == "partial" and P.scan_verdict(0.2)["status"] == "retake")

	var flat: PackedByteArray = flat_rgb(33, 33, 128)
	var shot: PackedByteArray = P.phone_filter(flat, 33, 33, 5, 0.4, 0.0, Vector3(1, 1, 1))
	check("filter keeps the centre", shot[(16 * 33 + 16) * 3] == 128)
	check("filter darkens the corner", shot[0] < 100)
	var grainy: PackedByteArray = P.phone_filter(flat, 33, 33, 5, 0.0, 6.0, Vector3(1, 1, 1))
	var worst := 0
	for i in range(grainy.size()):
		worst = maxi(worst, absi(int(grainy[i]) - 128))
	check("grain stays within its amplitude and is not constant", worst <= 7 and grainy.count(128) < grainy.size())
	check("filter is deterministic for a seed", P.phone_filter(flat, 33, 33, 5) == P.phone_filter(flat, 33, 33, 5))
	check("filter differs for another seed", P.phone_filter(flat, 33, 33, 5) != P.phone_filter(flat, 33, 33, 6))
	var warm: PackedByteArray = P.phone_filter(flat, 33, 33, 5, 0.0, 0.0, Vector3(1.1, 1.0, 0.9))
	check("tint shifts the channels", warm[(16 * 33 + 16) * 3] > 128 and warm[(16 * 33 + 16) * 3 + 2] < 128)

	var w := 120
	var h := 80
	var photo: PackedByteArray = flat_rgb(w, h, 55)
	var sheet_w := 60
	var sheet_h := 40
	var paper: PackedByteArray = flat_rgb(sheet_w, sheet_h, 190)
	for y in range(8, 32):
		for x in range(8, 52):
			if (x + y) % 3 == 0:
				for c in range(3):
					paper[(y * sheet_w + x) * 3 + c] = 90
	photo = P.blit(photo, w, h, paper, sheet_w, sheet_h, 30, 20)
	var taken: PackedByteArray = P.phone_filter(photo, w, h, 11)
	var result: Dictionary = P.scan(taken, w, h)
	var found: Rect2i = result["rect"]
	check("scan finds the sheet in a phone photo", result["ok"] and absi(found.position.x - 30) <= 4 and absi(found.position.y - 20) <= 4 and absi(found.size.x - sheet_w) <= 8 and absi(found.size.y - sheet_h) <= 8)
	check("scan output matches the sheet size", result["width"] == found.size.x and result["height"] == found.size.y and result["data"].size() == found.size.x * found.size.y * 3)
	var out: PackedByteArray = result["data"]
	var low := 255
	var high := 0
	for i in range(0, out.size(), 3):
		low = mini(low, out[i])
		high = maxi(high, out[i])
	check("scan stretches the contrast across the range", high - low >= 200)
	check("scan of a picture with no sheet is not ok", not P.scan(flat_rgb(20, 20, 60), 20, 20)["ok"])

# Flattening a tilted photo.
func test_flatten() -> void:
	var q := PackedVector2Array([Vector2(40, 30), Vector2(150, 45), Vector2(160, 200), Vector2(25, 185)])
	var hm: Array = P.homography(q)
	var near := true
	for i in range(4):
		near = near and P.map_point(hm, float(i == 1 or i == 2), float(i >= 2)).distance_to(q[i]) < 0.001
	check("the perspective map sends the unit square corners to the quad corners", near)
	var centre: Variant = Geometry2D.line_intersects_line(q[0], q[2] - q[0], q[1], q[3] - q[1])
	check("the centre of the flat sheet maps to where the diagonals cross", centre != null and P.map_point(hm, 0.5, 0.5).distance_to(Vector2(centre)) < 0.001)
	var bil: Vector2 = q[0].lerp(q[3], 0.5).lerp(q[1].lerp(q[2], 0.5), 0.5)
	check("that differs from the plain bilinear guess, so the perspective matters", P.map_point(hm, 0.5, 0.5).distance_to(bil) > 0.3)

	var w := 200
	var h := 240
	var photo := PackedByteArray()
	photo.resize(w * h * 3)
	photo.fill(40)
	# Paint a flat pattern through the same mapping: a bright sheet with a dark cross through its middle.
	for iy in range(700):
		for ix in range(600):
			var u := float(ix) / 599.0
			var v := float(iy) / 699.0
			var p: Vector2 = P.map_point(hm, u, v)
			var value := 230
			if (u > 0.45 and u < 0.55) or (v > 0.45 and v < 0.55):
				value = 20
			var at: int = (clampi(roundi(p.y), 0, h - 1) * w + clampi(roundi(p.x), 0, w - 1)) * 3
			photo[at] = value
			photo[at + 1] = value
			photo[at + 2] = value
	# A red patch near the top left of the flat sheet.
	for iy in range(700):
		for ix in range(600):
			var u2 := float(ix) / 599.0
			var v2 := float(iy) / 699.0
			if u2 > 0.1 and u2 < 0.2 and v2 > 0.1 and v2 < 0.2:
				var p2: Vector2 = P.map_point(hm, u2, v2)
				var at2: int = (clampi(roundi(p2.y), 0, h - 1) * w + clampi(roundi(p2.x), 0, w - 1)) * 3
				photo[at2] = 200
				photo[at2 + 1] = 30
				photo[at2 + 2] = 30
	var blurred: PackedByteArray = P.box_blur_gray(P.to_gray(photo), w, h)
	var found: PackedVector2Array = P.find_quad(blurred, w, h, P.otsu_threshold(blurred))
	var corners_ok := found.size() == 4
	if corners_ok:
		for i in range(4):
			corners_ok = corners_ok and found[i].distance_to(q[i]) < 4.0
	check("find_quad finds the four corners of a tilted sheet (within 4 px)", corners_ok)
	check("the found quad is valid", P.valid_quad(found, w, h))
	var flat: Dictionary = P.scan_flat(photo, w, h, 100, 140)
	check("scan_flat succeeds on the tilted sheet", flat["ok"] and flat["width"] == 100 and flat["height"] == 140 and flat["data"].size() == 100 * 140 * 3)
	if flat["ok"]:
		var d: PackedByteArray = flat["data"]
		var dark_cross: bool = d[(70 * 100 + 50) * 3] < 90 and d[(20 * 100 + 50) * 3] < 90 and d[(70 * 100 + 15) * 3] < 90
		var bright_corner: bool = d[(15 * 100 + 15) * 3] > 170 and d[(125 * 100 + 85) * 3] > 170
		check("colour survives the scan: the red patch is still clearly red", d[(20 * 100 + 15) * 3] > d[(20 * 100 + 15) * 3 + 1] + 100)
		check("the cross is straight and centred in the flat scan, and the corners are bright (no black wedges)", dark_cross and bright_corner)
	check("scan_flat of a picture with no sheet is not ok", not P.scan_flat(flat_rgb(60, 60, 60), 60, 60, 50, 70)["ok"])
	var tiny := PackedVector2Array([Vector2(1, 1), Vector2(3, 1), Vector2(3, 3), Vector2(1, 3)])
	check("a tiny or twisted quad is not valid", not P.valid_quad(tiny, 200, 240) and not P.valid_quad(PackedVector2Array([Vector2(0, 0), Vector2(100, 100), Vector2(100, 0), Vector2(0, 100)]), 200, 240))
