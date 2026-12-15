extends SceneTree
# godot --headless --path . --script tools/validate_image.gd
const Img := preload("res://scripts/computer/image_logic.gd")
var failures := 0

func check(label: String, ok: bool) -> void:
	if ok:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _init() -> void:
	run()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func noise(size: int, seed_value: int) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var data := PackedByteArray()
	data.resize(size)
	for i in range(size):
		data[i] = rng.randi() % 256
	return data

func run() -> void:
	var base: PackedByteArray = noise(64 * 64 * 3, 7)
	check("capacity is data/8 minus the 4 byte header", Img.capacity_bytes(base) == 64 * 64 * 3 / 8 - 4)
	check("capacity of a tiny buffer is 0", Img.capacity_bytes(PackedByteArray([1, 2, 3])) == 0)
	var text := "Mẹ của An ra phường ngày 07/09. Trường chỉ nhắc nhở."
	var hidden: PackedByteArray = Img.embed_text(base, text)
	check("embed returns same size", hidden.size() == base.size())
	check("extract returns the hidden text, including Vietnamese", Img.extract_text(hidden) == text)
	var worst := 0
	for i in range(base.size()):
		worst = maxi(worst, absi(int(hidden[i]) - int(base[i])))
	check("embedding changes each byte by at most 1", worst <= 1)
	check("embed does not modify the input", base == noise(64 * 64 * 3, 7))
	check("text too long for the image is refused", Img.embed_text(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]), "abc").is_empty())
	check("image without a message gives an empty string", Img.extract_text(PackedByteArray()) == "")
	check("an absurd length header is rejected", Img.extract_text(PackedByteArray([1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])) == "")
	var again: PackedByteArray = Img.embed_text(hidden, "second")
	check("embedding again replaces the message", Img.extract_text(again) == "second")
	var plane: PackedByteArray = Img.lsb_plane(hidden)
	check("lsb plane only has 0 and 255", plane.count(0) + plane.count(255) == plane.size())
	check("lsb plane matches the lowest bits", plane[0] == (255 if (hidden[0] & 1) == 1 else 0))
	var table: PackedByteArray = Img.levels_table(50, 200)
	check("levels: black point maps to 0", table[50] == 0 and table[0] == 0)
	check("levels: white point maps to 255", table[200] == 255 and table[255] == 255)
	check("levels: midpoint maps to about 128", absi(int(table[125]) - 128) <= 1)
	check("levels: gamma above 1 brightens the middle", Img.levels_table(0, 255, 2.0)[128] > Img.levels_table(0, 255, 1.0)[128])
	check("levels: identity settings change nothing", Img.levels(base, 0, 255, 1.0) == base)
	check("levels: white <= black returns the data unchanged", Img.levels(base, 100, 100) == base)
	var dark := PackedByteArray([0, 5, 10, 15, 20])
	check("levels: dark detail is stretched apart", Img.levels(dark, 0, 20) == PackedByteArray([0, 64, 128, 191, 255]))
	var image: Image = Image.create_from_data(64, 64, false, Image.FORMAT_RGB8, base)
	var carrier: Image = Img.embed_image(image, "clue")
	check("image wrapper hides and reads text", carrier != null and Img.extract_image(carrier) == "clue")
	check("image wrapper keeps size", carrier.get_width() == 64 and carrier.get_height() == 64)
	check("lsb image wrapper is the same size", Img.lsb_plane_image(carrier).get_width() == 64)
	check("levels image wrapper is the same size", Img.levels_image(carrier, 10, 200, 1.2).get_height() == 64)
	var tiny: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	check("embed_image on a too small image returns null", Img.embed_image(tiny, "this will not fit at all") == null)
