extends RefCounted
# From "a photo taken on the phone" to "a clean scan on the computer". Pure static functions on raw
# bytes, no UI. Colour data is RGB8 (3 bytes per pixel); "gray" data is 1 byte per pixel. Width and
# height are always passed in, so everything can be tested without a scene.
#
# Chain, in the order the game uses it:
#   phone side   coverage + photo_quality + scan_verdict   did the player frame the papers well?
#                phone_filter                              makes a clean render look like a phone photo
#   computer     scan(): grayscale -> otsu_threshold -> bright_bounds -> crop -> percentile_levels
#                blit                                      put assembled pieces onto one sheet
#                warp_quad                                 straighten a tilted sheet
# Note for the story design: a photo plus a warp changes every byte, so data hidden in the lowest
# bits (image_logic.gd embed_text) does NOT survive this chain. The hint has to be visible on the
# paper (for example the cipher key written in faint ink) and the scan makes it readable.
const Img := preload("res://scripts/computer/image_logic.gd")
# A photo whose brightest and darkest pixels differ by less than this has no sheet in it.
const MIN_CONTRAST := 30

# --- Colour and grayscale ---------------------------------------------------------------------------

static func to_gray(data: PackedByteArray) -> PackedByteArray:
	var pixels: int = data.size() / 3
	var out := PackedByteArray()
	out.resize(pixels)
	for i in range(pixels):
		out[i] = clampi(roundi(0.299 * data[i * 3] + 0.587 * data[i * 3 + 1] + 0.114 * data[i * 3 + 2]), 0, 255)
	return out

static func gray_to_rgb(gray: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(gray.size() * 3)
	for i in range(gray.size()):
		out[i * 3] = gray[i]
		out[i * 3 + 1] = gray[i]
		out[i * 3 + 2] = gray[i]
	return out

# Black and white points for a levels stretch: the value that low_pct percent of the pixels fall
# at or below, and the one high_pct percent fall at or below. Always returns white > black.
static func percentile_levels(gray: PackedByteArray, low_pct := 2.0, high_pct := 98.0) -> Vector2i:
	var hist := _histogram(gray)
	var total: int = gray.size()
	if total == 0:
		return Vector2i(0, 255)
	var black := 0
	var white := 255
	var seen := 0
	var got_black := false
	for v in range(256):
		seen += hist[v]
		if not got_black and float(seen) >= float(total) * low_pct / 100.0:
			black = v
			got_black = true
		if float(seen) >= float(total) * high_pct / 100.0:
			white = v
			break
	if white <= black:
		white = mini(black + 1, 255)
		black = white - 1
	return Vector2i(black, white)

static func _histogram(gray: PackedByteArray) -> PackedInt32Array:
	var hist := PackedInt32Array()
	hist.resize(256)
	hist.fill(0)
	for v in gray:
		hist[v] += 1
	return hist

# Otsu's method: the threshold that best separates dark from bright pixels, found by maximising the
# variance between the two groups. Pixels above the returned value are the bright group.
static func otsu_threshold(gray: PackedByteArray) -> int:
	var hist := _histogram(gray)
	var total: int = gray.size()
	if total == 0:
		return 128
	var sum_all := 0.0
	for i in range(256):
		sum_all += float(i) * float(hist[i])
	var weight_back := 0
	var sum_back := 0.0
	var best := 0.0
	var threshold := 0
	for t in range(256):
		weight_back += hist[t]
		if weight_back == 0:
			continue
		var weight_front: int = total - weight_back
		if weight_front == 0:
			break
		sum_back += float(t) * float(hist[t])
		var mean_back: float = sum_back / float(weight_back)
		var mean_front: float = (sum_all - sum_back) / float(weight_front)
		var between: float = float(weight_back) * float(weight_front) * (mean_back - mean_front) * (mean_back - mean_front)
		if between > best:
			best = between
			threshold = t
	return threshold

# Bounding box of the bright pixels (value above threshold). A row or column only counts when at
# least min_count of its pixels are bright, so a few stray noisy pixels do not stretch the box.
# Returns an empty Rect2i when nothing qualifies.
static func bright_bounds(gray: PackedByteArray, w: int, h: int, threshold: int, min_count := 3) -> Rect2i:
	var col_count := PackedInt32Array()
	col_count.resize(w)
	col_count.fill(0)
	var row_count := PackedInt32Array()
	row_count.resize(h)
	row_count.fill(0)
	for y in range(h):
		for x in range(w):
			if gray[y * w + x] > threshold:
				col_count[x] += 1
				row_count[y] += 1
	var x0 := -1
	var x1 := -1
	for x in range(w):
		if col_count[x] >= min_count:
			if x0 < 0:
				x0 = x
			x1 = x
	var y0 := -1
	var y1 := -1
	for y in range(h):
		if row_count[y] >= min_count:
			if y0 < 0:
				y0 = y
			y1 = y
	if x0 < 0 or y0 < 0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

# --- Cropping, pasting, straightening ----------------------------------------------------------------

# channels is 3 for RGB, 1 for gray. The rect is clipped to the image.
static func crop(data: PackedByteArray, w: int, h: int, rect: Rect2i, channels := 3) -> PackedByteArray:
	var r: Rect2i = rect.intersection(Rect2i(0, 0, w, h))
	var out := PackedByteArray()
	if r.size.x <= 0 or r.size.y <= 0:
		return out
	out.resize(r.size.x * r.size.y * channels)
	for y in range(r.size.y):
		for x in range(r.size.x):
			for c in range(channels):
				out[(y * r.size.x + x) * channels + c] = data[((r.position.y + y) * w + r.position.x + x) * channels + c]
	return out

# Copies an RGB piece onto an RGB canvas at (x, y). Parts outside the canvas are clipped. Returns a
# new canvas; the input is not changed.
static func blit(canvas: PackedByteArray, cw: int, ch: int, piece: PackedByteArray, pw: int, ph: int, x: int, y: int) -> PackedByteArray:
	var out: PackedByteArray = canvas.duplicate()
	for py in range(ph):
		var cy: int = y + py
		if cy < 0 or cy >= ch:
			continue
		for px in range(pw):
			var cx: int = x + px
			if cx < 0 or cx >= cw:
				continue
			for c in range(3):
				out[(cy * cw + cx) * 3 + c] = piece[(py * pw + px) * 3 + c]
	return out

static func _bilinear(data: PackedByteArray, w: int, h: int, fx: float, fy: float) -> Vector3:
	var x: float = clampf(fx, 0.0, float(w - 1))
	var y: float = clampf(fy, 0.0, float(h - 1))
	var x0: int = floori(x)
	var y0: int = floori(y)
	var x1: int = mini(x0 + 1, w - 1)
	var y1: int = mini(y0 + 1, h - 1)
	var tx: float = x - float(x0)
	var ty: float = y - float(y0)
	var out := Vector3.ZERO
	for c in range(3):
		var top: float = lerpf(data[(y0 * w + x0) * 3 + c], data[(y0 * w + x1) * 3 + c], tx)
		var bottom: float = lerpf(data[(y1 * w + x0) * 3 + c], data[(y1 * w + x1) * 3 + c], tx)
		out[c] = lerpf(top, bottom, ty)
	return out

# Cuts a quadrilateral out of the image and stretches it to a rectangle (out_w by out_h): the
# "straighten the tilted sheet" step. corners are top-left, top-right, bottom-right, bottom-left in
# source pixels. Bilinear interpolation, so it matches a true perspective warp only for mild tilt.
static func warp_quad(data: PackedByteArray, w: int, h: int, corners: PackedVector2Array, out_w: int, out_h: int) -> PackedByteArray:
	var out := PackedByteArray()
	if corners.size() != 4 or out_w < 1 or out_h < 1:
		return out
	out.resize(out_w * out_h * 3)
	var span_x: float = float(maxi(out_w - 1, 1))
	var span_y: float = float(maxi(out_h - 1, 1))
	for y in range(out_h):
		var v: float = float(y) / span_y
		for x in range(out_w):
			var u: float = float(x) / span_x
			var top: Vector2 = corners[0].lerp(corners[1], u)
			var bottom: Vector2 = corners[3].lerp(corners[2], u)
			var src: Vector2 = top.lerp(bottom, v)
			var px: Vector3 = _bilinear(data, w, h, src.x, src.y)
			var at: int = (y * out_w + x) * 3
			out[at] = clampi(roundi(px.x), 0, 255)
			out[at + 1] = clampi(roundi(px.y), 0, 255)
			out[at + 2] = clampi(roundi(px.z), 0, 255)
	return out

# --- Sharpness ----------------------------------------------------------------------------------------

static func box_blur_gray(gray: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(gray.size())
	for y in range(h):
		for x in range(w):
			var sum := 0
			var n := 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var sx: int = x + dx
					var sy: int = y + dy
					if sx >= 0 and sx < w and sy >= 0 and sy < h:
						sum += gray[sy * w + sx]
						n += 1
			out[y * w + x] = roundi(float(sum) / float(n))
	return out

# Variance of the Laplacian: a standard blur measure. A sharp picture has strong edges and a high
# value; a blurred or flat one is near 0.
static func laplacian_variance(gray: PackedByteArray, w: int, h: int) -> float:
	if w < 3 or h < 3:
		return 0.0
	var sum := 0.0
	var sum_sq := 0.0
	var n := 0
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var lap: float = 4.0 * gray[y * w + x] - gray[(y - 1) * w + x] - gray[(y + 1) * w + x] - gray[y * w + x - 1] - gray[y * w + x + 1]
			sum += lap
			sum_sq += lap * lap
			n += 1
	var mean: float = sum / float(n)
	return sum_sq / float(n) - mean * mean

# --- Phone side: framing and the photo look -----------------------------------------------------------

# Share of the subject (for example the assembled papers on the table, in screen space) that is
# inside the camera frame, 0 to 1.
static func coverage(subject: Rect2, frame: Rect2) -> float:
	var area: float = subject.size.x * subject.size.y
	if area <= 0.0:
		return 0.0
	var inter: Rect2 = subject.intersection(frame)
	return clampf((inter.size.x * inter.size.y) / area, 0.0, 1.0)

# 0 to 1: how well the shot was taken. coverage is from coverage(), tilt_deg is how far the camera
# is rolled or the sheet is turned (30 degrees or more ruins it), shake is 0 for steady to 1 for
# a smeared shot. The three multiply, so one bad factor is enough to fail.
static func photo_quality(cover: float, tilt_deg: float, shake: float) -> float:
	return clampf(cover, 0.0, 1.0) * clampf(1.0 - absf(tilt_deg) / 30.0, 0.0, 1.0) * clampf(1.0 - shake, 0.0, 1.0)

# What the computer says about a photo of that quality.
static func scan_verdict(quality: float) -> Dictionary:
	if quality >= 0.75:
		return {"status": "ok", "message": "Ảnh rõ, đã quét xong."}
	if quality >= 0.45:
		return {"status": "partial", "message": "Ảnh hơi mờ hoặc lệch, chữ có thể bị sót."}
	return {"status": "retake", "message": "Ảnh hỏng. Hãy chụp lại."}

# Makes a clean render look like a phone photo: a dark vignette toward the corners, a colour tint
# (default is slightly warm) and per-channel grain. Deterministic for a seed. vignette is the
# darkening at the very corner (0 to 1), grain the largest noise step added to a channel.
static func phone_filter(data: PackedByteArray, w: int, h: int, seed_value: int, vignette := 0.35, grain := 6.0, tint := Vector3(1.03, 1.0, 0.95)) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedByteArray()
	out.resize(data.size())
	var cx: float = float(w - 1) * 0.5
	var cy: float = float(h - 1) * 0.5
	for y in range(h):
		var ny: float = 0.0 if cy == 0.0 else (float(y) - cy) / cy
		for x in range(w):
			var nx: float = 0.0 if cx == 0.0 else (float(x) - cx) / cx
			var factor: float = 1.0 - vignette * clampf((nx * nx + ny * ny) * 0.5, 0.0, 1.0)
			for c in range(3):
				var at: int = (y * w + x) * 3 + c
				var v: float = float(data[at]) * factor * tint[c] + (rng.randf() * 2.0 - 1.0) * grain
				out[at] = clampi(roundi(v), 0, 255)
	return out

# --- Computer side: the scan --------------------------------------------------------------------------

# The whole scan of a photo: find the bright sheet, cut it out and stretch its contrast so faint ink
# becomes readable. Returns {"ok", "rect", "threshold", "width", "height", "data"} where data is RGB
# of the cropped, contrast-stretched sheet. ok is false when no sheet was found.
static func scan(photo: PackedByteArray, w: int, h: int, low_pct := 2.0, high_pct := 98.0) -> Dictionary:
	var gray: PackedByteArray = to_gray(photo)
	var lowest := 255
	var highest := 0
	for v in gray:
		lowest = mini(lowest, v)
		highest = maxi(highest, v)
	if highest - lowest < MIN_CONTRAST:
		return {"ok": false, "rect": Rect2i(), "threshold": 0, "width": 0, "height": 0, "data": PackedByteArray()}
	var threshold: int = otsu_threshold(gray)
	var rect: Rect2i = bright_bounds(gray, w, h, threshold)
	if rect.size.x <= 0 or rect.size.y <= 0:
		return {"ok": false, "rect": rect, "threshold": threshold, "width": 0, "height": 0, "data": PackedByteArray()}
	var sheet: PackedByteArray = crop(gray, w, h, rect, 1)
	var points: Vector2i = percentile_levels(sheet, low_pct, high_pct)
	var stretched: PackedByteArray = Img.levels(sheet, points.x, points.y, 1.0)
	return {"ok": true, "rect": rect, "threshold": threshold, "width": rect.size.x, "height": rect.size.y, "data": gray_to_rgb(stretched)}

# --- Flattening a tilted photo ---------------------------------------------------------------------------
# A phone photo of a sheet is seldom square on. find_quad locates the four corners of the bright sheet,
# homography / map_point describe the perspective mapping from a flat rectangle to those corners, and
# scan_flat warps the photo back to a flat rectangle of a fixed size, so every cell of the flat scan lands
# where the same cell of the corrupted file's holes is.

# Corners of the bright sheet as top-left, top-right, bottom-right, bottom-left. Each corner is the bright
# pixel furthest in its diagonal direction (use a blurred gray image so stray specks do not count).
# Returns an empty array when there is no bright area.
static func find_quad(gray: PackedByteArray, w: int, h: int, threshold: int) -> PackedVector2Array:
	var sums := PackedInt32Array()
	sums.resize(w + h)
	sums.fill(0)
	var diffs := PackedInt32Array()
	diffs.resize(w + h)
	diffs.fill(0)
	var total := 0
	for y in range(h):
		for x in range(w):
			if gray[y * w + x] > threshold:
				sums[x + y] += 1
				diffs[x - y + h] += 1
				total += 1
	if total < 50:
		return PackedVector2Array()
	var s_lo := 0
	while sums[s_lo] == 0:
		s_lo += 1
	var s_hi := sums.size() - 1
	while sums[s_hi] == 0:
		s_hi -= 1
	var d_lo := 0
	while diffs[d_lo] == 0:
		d_lo += 1
	var d_hi := diffs.size() - 1
	while diffs[d_hi] == 0:
		d_hi -= 1
	var acc: Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var cnt: Array = [0, 0, 0, 0]
	for y in range(h):
		for x in range(w):
			if gray[y * w + x] <= threshold:
				continue
			var p := Vector2(x, y)
			if x + y <= s_lo + 1:
				acc[0] += p
				cnt[0] += 1
			if x - y + h >= d_hi - 1:
				acc[1] += p
				cnt[1] += 1
			if x + y >= s_hi - 1:
				acc[2] += p
				cnt[2] += 1
			if x - y + h <= d_lo + 1:
				acc[3] += p
				cnt[3] += 1
	var out := PackedVector2Array()
	for i in range(4):
		if cnt[i] == 0:
			return PackedVector2Array()
		out.append(acc[i] / float(cnt[i]))
	return out

# Convex and big enough to be a sheet.
static func valid_quad(q: PackedVector2Array, w: int, h: int) -> bool:
	if q.size() != 4:
		return false
	var sign_seen := 0
	var area := 0.0
	for i in range(4):
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % 4]
		var c: Vector2 = q[(i + 2) % 4]
		var cr: float = (b - a).cross(c - b)
		if absf(cr) < 0.0001:
			return false
		var s: int = 1 if cr > 0.0 else -1
		if sign_seen != 0 and s != sign_seen:
			return false
		sign_seen = s
		area += a.cross(b)
	return absf(area) * 0.5 >= 0.05 * float(w * h)

# Perspective map from the unit square to the quad (top-left, top-right, bottom-right, bottom-left):
# [a, b, c, d, e, f, g, h] with x = (a u + b v + c) / (g u + h v + 1), y = (d u + e v + f) / (g u + h v + 1).
static func homography(q: PackedVector2Array) -> Array:
	var x0: float = q[0].x
	var y0: float = q[0].y
	var x1: float = q[1].x
	var y1: float = q[1].y
	var x2: float = q[2].x
	var y2: float = q[2].y
	var x3: float = q[3].x
	var y3: float = q[3].y
	var dx1: float = x1 - x2
	var dx2: float = x3 - x2
	var dx3: float = x0 - x1 + x2 - x3
	var dy1: float = y1 - y2
	var dy2: float = y3 - y2
	var dy3: float = y0 - y1 + y2 - y3
	if absf(dx3) < 0.000000001 and absf(dy3) < 0.000000001:
		return [x1 - x0, x3 - x0, x0, y1 - y0, y3 - y0, y0, 0.0, 0.0]
	var den: float = dx1 * dy2 - dx2 * dy1
	var g: float = (dx3 * dy2 - dx2 * dy3) / den
	var hh: float = (dx1 * dy3 - dx3 * dy1) / den
	return [x1 - x0 + g * x1, x3 - x0 + hh * x3, x0, y1 - y0 + g * y1, y3 - y0 + hh * y3, y0, g, hh]

static func map_point(hm: Array, u: float, v: float) -> Vector2:
	var den: float = float(hm[6]) * u + float(hm[7]) * v + 1.0
	return Vector2((float(hm[0]) * u + float(hm[1]) * v + float(hm[2])) / den, (float(hm[3]) * u + float(hm[4]) * v + float(hm[5])) / den)

# Like warp_quad, but with the true perspective mapping, so straight lines stay straight.
static func warp_perspective(data: PackedByteArray, w: int, h: int, corners: PackedVector2Array, out_w: int, out_h: int) -> PackedByteArray:
	var out := PackedByteArray()
	if corners.size() != 4 or out_w < 1 or out_h < 1:
		return out
	out.resize(out_w * out_h * 3)
	var hm: Array = homography(corners)
	var span_x: float = float(maxi(out_w - 1, 1))
	var span_y: float = float(maxi(out_h - 1, 1))
	for y in range(out_h):
		var v: float = float(y) / span_y
		for x in range(out_w):
			var src: Vector2 = map_point(hm, float(x) / span_x, v)
			var px: Vector3 = _bilinear(data, w, h, src.x, src.y)
			var at: int = (y * out_w + x) * 3
			out[at] = clampi(roundi(px.x), 0, 255)
			out[at + 1] = clampi(roundi(px.y), 0, 255)
			out[at + 2] = clampi(roundi(px.z), 0, 255)
	return out

# Finds the sheet in an RGB photo, flattens it to out_w by out_h and stretches the contrast. When the
# output is portrait the sheet is turned so its long sides are vertical. The result can still be upside
# down (180 degrees); the Photos app has a button for that.
# Returns {ok, quad, threshold, width, height, data (RGB)}.
static func scan_flat(photo: PackedByteArray, w: int, h: int, out_w: int, out_h: int, low_pct := 2.0, high_pct := 98.0) -> Dictionary:
	var fail := {"ok": false, "quad": PackedVector2Array(), "threshold": 0, "width": 0, "height": 0, "data": PackedByteArray()}
	var gray: PackedByteArray = to_gray(photo)
	var lowest := 255
	var highest := 0
	for v in gray:
		lowest = mini(lowest, v)
		highest = maxi(highest, v)
	if highest - lowest < MIN_CONTRAST:
		return fail
	var blurred: PackedByteArray = box_blur_gray(gray, w, h)
	var threshold: int = otsu_threshold(blurred)
	var quad: PackedVector2Array = find_quad(blurred, w, h, threshold)
	if not valid_quad(quad, w, h):
		return fail
	var top: float = quad[0].distance_to(quad[1])
	var left: float = quad[0].distance_to(quad[3])
	if (out_h >= out_w and top > left * 1.1) or (out_h < out_w and left > top * 1.1):
		quad = PackedVector2Array([quad[3], quad[0], quad[1], quad[2]])
	var flat: PackedByteArray = warp_perspective(photo, w, h, quad, out_w, out_h)
	var flat_gray: PackedByteArray = to_gray(flat)
	var points: Vector2i = percentile_levels(flat_gray, low_pct, high_pct)
	# The levels come from the gray picture but are applied to every channel, so colours survive:
	# red ink stays red and black print stays black.
	var stretched: PackedByteArray = Img.levels(flat, points.x, points.y, 1.0)
	return {"ok": true, "quad": quad, "threshold": threshold, "width": out_w, "height": out_h, "data": stretched}

# Blur for RGB data, channel by channel (the gray blur would drop the colour).
static func box_blur_rgb(data: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h * 3)
	for c in range(3):
		var plane := PackedByteArray()
		plane.resize(w * h)
		for i in range(w * h):
			plane[i] = data[i * 3 + c]
		var blurred: PackedByteArray = box_blur_gray(plane, w, h)
		for i in range(w * h):
			out[i * 3 + c] = blurred[i]
	return out
