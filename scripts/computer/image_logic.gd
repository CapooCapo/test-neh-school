extends RefCounted
# Image recovery functions on raw bytes (RGB8: three bytes per pixel), so they can be tested without
# a scene. The Image wrappers at the bottom convert an Image to bytes and back.
#   levels: the black point and white point sliders of a photo editor, plus gamma. Dark detail that
#     looks like pure black is stretched into view.
#   lsb_plane: shows only the least significant bit of every byte. A picture that hides data in
#     those bits looks like noise to the eye, but the plane shows the pattern.
#   embed_text / extract_text: hide and read UTF-8 text in those bits. Layout: 4 bytes of length
#     (big endian), then the text, one bit per image byte, most significant bit first.
const HEADER_BYTES := 4

# How many text bytes fit in an image of this many data bytes.
static func capacity_bytes(data: PackedByteArray) -> int:
	return maxi(0, (data.size() >> 3) - HEADER_BYTES)

# One lookup table value per input value 0..255. Input at or below black gives 0, at or above white
# gives 255, in between it is stretched and then curved by gamma (above 1 brightens the middle).
static func levels_table(black: int, white: int, gamma := 1.0) -> PackedByteArray:
	var table := PackedByteArray()
	table.resize(256)
	for v in range(256):
		var t := 0.0
		if white > black:
			t = clampf(float(v - black) / float(white - black), 0.0, 1.0)
		if gamma > 0.0:
			t = pow(t, 1.0 / gamma)
		table[v] = clampi(roundi(t * 255.0), 0, 255)
	return table

static func levels(data: PackedByteArray, black: int, white: int, gamma := 1.0) -> PackedByteArray:
	if white <= black:
		return data.duplicate()
	var table: PackedByteArray = levels_table(black, white, gamma)
	var out := PackedByteArray()
	out.resize(data.size())
	for i in range(data.size()):
		out[i] = table[data[i]]
	return out

# 255 where the lowest bit of the byte is 1, otherwise 0.
static func lsb_plane(data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(data.size())
	for i in range(data.size()):
		out[i] = 255 if (data[i] & 1) == 1 else 0
	return out

# Returns a changed copy. Returns an empty array when the text does not fit.
static func embed_text(data: PackedByteArray, text: String) -> PackedByteArray:
	var payload: PackedByteArray = text.to_utf8_buffer()
	if payload.size() > capacity_bytes(data):
		return PackedByteArray()
	var stream := PackedByteArray()
	var length: int = payload.size()
	stream.append((length >> 24) & 0xFF)
	stream.append((length >> 16) & 0xFF)
	stream.append((length >> 8) & 0xFF)
	stream.append(length & 0xFF)
	stream.append_array(payload)
	var out: PackedByteArray = data.duplicate()
	var at := 0
	for byte in stream:
		for bit in range(7, -1, -1):
			out[at] = (out[at] & 0xFE) | ((byte >> bit) & 1)
			at += 1
	return out

static func _read_bytes(data: PackedByteArray, from_byte: int, count: int) -> PackedByteArray:
	var out := PackedByteArray()
	var at: int = from_byte * 8
	for _n in range(count):
		var value := 0
		for _b in range(8):
			value = (value << 1) | (data[at] & 1)
			at += 1
		out.append(value)
	return out

# Returns "" when no plausible message is there (length larger than the image can hold).
static func extract_text(data: PackedByteArray) -> String:
	if data.size() < HEADER_BYTES * 8:
		return ""
	var head: PackedByteArray = _read_bytes(data, 0, HEADER_BYTES)
	var length: int = (head[0] << 24) | (head[1] << 16) | (head[2] << 8) | head[3]
	if length <= 0 or length > capacity_bytes(data):
		return ""
	return _read_bytes(data, HEADER_BYTES, length).get_string_from_utf8()

# --- Image wrappers --------------------------------------------------------------------------------

static func to_rgb_bytes(image: Image) -> PackedByteArray:
	var copy: Image = image.duplicate()
	copy.convert(Image.FORMAT_RGB8)
	return copy.get_data()

static func from_rgb_bytes(data: PackedByteArray, width: int, height: int) -> Image:
	return Image.create_from_data(width, height, false, Image.FORMAT_RGB8, data)

static func levels_image(image: Image, black: int, white: int, gamma := 1.0) -> Image:
	return from_rgb_bytes(levels(to_rgb_bytes(image), black, white, gamma), image.get_width(), image.get_height())

static func lsb_plane_image(image: Image) -> Image:
	return from_rgb_bytes(lsb_plane(to_rgb_bytes(image)), image.get_width(), image.get_height())

static func embed_image(image: Image, text: String) -> Image:
	var data: PackedByteArray = embed_text(to_rgb_bytes(image), text)
	if data.is_empty():
		return null
	return from_rgb_bytes(data, image.get_width(), image.get_height())

static func extract_image(image: Image) -> String:
	return extract_text(to_rgb_bytes(image))
