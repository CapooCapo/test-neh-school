extends Control
# The Photos app on the computer: photos the player sent from the phone. "Quét" (scan) finds the
# sheet in the photo, cuts it out, stretches the contrast and resizes it to a fixed size, so the
# scanned sheet always has the same layout as the hole pattern of the corrupted file. A photo the
# phone judged unusable cannot be scanned; a so-so photo scans but blurred.
const Xp := preload("res://scripts/computer/xp_skin.gd")
const PhotoLogic := preload("res://scripts/computer/photo_logic.gd")
const LIST_W := 150.0
const SCAN_AT := Vector2(170, 56)
const SCAN_SIZE := Vector2i(350, 490)
var desk: Control
var selected := -1
var scans := {}
var scan_images := {}
var show_scan := false
var message := ""
var thumbs: Array[Rect2] = []
var scan_button := Rect2(LIST_W + 20, 14, 90, 30)
var view_button := Rect2(LIST_W + 120, 14, 150, 30)
var flip_button := Rect2(LIST_W + 280, 14, 130, 30)
var font: Font = ThemeDB.fallback_font

func _init(owner_desk: Control) -> void:
	desk = owner_desk
	custom_minimum_size = Vector2(692, 580)
	mouse_filter = Control.MOUSE_FILTER_STOP
	desk.media_changed.connect(_on_media)
	if not desk.photos.is_empty():
		selected = desk.photos.size() - 1

func _on_media() -> void:
	if selected < 0 and not desk.photos.is_empty():
		selected = desk.photos.size() - 1
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	accept_event()
	for i in range(thumbs.size()):
		if thumbs[i].has_point(event.position):
			selected = i
			show_scan = scans.has(i)
			message = ""
			queue_redraw()
			return
	if scan_button.has_point(event.position):
		scan()
	elif view_button.has_point(event.position) and scans.has(selected):
		show_scan = not show_scan
		queue_redraw()
	elif flip_button.has_point(event.position) and scan_images.has(selected):
		# The flat scan can come out upside down; turn it half a turn.
		var turned: Image = scan_images[selected]
		turned.rotate_180()
		scans[selected] = ImageTexture.create_from_image(turned)
		show_scan = true
		queue_redraw()

# Scans the selected photo. Returns true when a scan was made.
func scan() -> bool:
	if selected < 0 or selected >= desk.photos.size():
		message = "Chưa chọn ảnh."
		queue_redraw()
		return false
	var photo: Dictionary = desk.photos[selected]
	if photo["verdict"] == "retake":
		message = "Ảnh hỏng, không quét được. Hãy chụp lại."
		queue_redraw()
		return false
	var image: Image = photo["image"].duplicate()
	image.convert(Image.FORMAT_RGB8)
	var result: Dictionary = PhotoLogic.scan_flat(image.get_data(), image.get_width(), image.get_height(), SCAN_SIZE.x, SCAN_SIZE.y)
	if not result["ok"]:
		message = "Không tìm thấy tờ giấy trong ảnh."
		queue_redraw()
		return false
	var data: PackedByteArray = result["data"]
	if photo["verdict"] == "partial":
		data = PhotoLogic.box_blur_rgb(data, int(result["width"]), int(result["height"]))
	var sheet: Image = Image.create_from_data(int(result["width"]), int(result["height"]), false, Image.FORMAT_RGB8, data)
	scan_images[selected] = sheet
	scans[selected] = ImageTexture.create_from_image(sheet)
	show_scan = true
	message = "Đã quét." if photo["verdict"] == "ok" else "Ảnh hơi mờ, chữ có thể bị sót."
	queue_redraw()
	return true

func _draw_button(rect: Rect2, label: String) -> void:
	draw_rect(rect, Color("e6e2cf"))
	draw_rect(rect, Color("8f8a70"), false, 1.0)
	draw_string(font, Vector2(rect.position.x, rect.position.y + 20), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, Color("1f2430"))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Xp.CLIENT)
	draw_rect(Rect2(0, 0, LIST_W, size.y), Color("dedbc8"))
	draw_line(Vector2(LIST_W, 0), Vector2(LIST_W, size.y), Color("8f8a70"), 1.0)
	thumbs.clear()
	for i in range(desk.photos.size()):
		var rect := Rect2(8, 8 + i * 98, LIST_W - 16, 90)
		thumbs.append(rect)
		draw_texture_rect(desk.photos[i]["texture"], rect, false)
		if i == selected:
			draw_rect(rect.grow(2), Color("0a48d0"), false, 3.0)
		draw_string(font, rect.position + Vector2(4, 84), "%d%%" % roundi(float(desk.photos[i]["quality"]) * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	if desk.photos.is_empty():
		draw_string(font, Vector2(LIST_W + 24, 120), "Chưa có ảnh nào.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("3a3d45"))
		draw_string(font, Vector2(LIST_W + 24, 150), "Gửi ảnh từ điện thoại lên máy tính.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("6b7280"))
		return
	_draw_button(scan_button, "Quét")
	if scans.has(selected):
		_draw_button(view_button, "Xem ảnh gốc" if show_scan else "Xem bản quét")
		_draw_button(flip_button, "Xoay 180°")
	var area := Rect2(SCAN_AT, Vector2(SCAN_SIZE))
	draw_rect(area, Color(0.1, 0.1, 0.12))
	if selected >= 0 and selected < desk.photos.size():
		if show_scan and scans.has(selected):
			draw_texture_rect(scans[selected], area, false)
		else:
			var texture: Texture2D = desk.photos[selected]["texture"]
			var fit: float = minf(area.size.x / texture.get_width(), area.size.y / texture.get_height())
			var drawn := Vector2(texture.get_width(), texture.get_height()) * fit
			draw_texture_rect(texture, Rect2(area.position + (area.size - drawn) * 0.5, drawn), false)
	draw_rect(area, Color("8f8a70"), false, 1.0)
	draw_string(font, Vector2(LIST_W + 20, SCAN_AT.y + SCAN_SIZE.y + 24), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("3a3d45"))
