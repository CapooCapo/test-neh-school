extends Control
# Two screens over the game, which is paused while they are up:
# - "view": the old photo on its own, big, as found on the principal's wall;
# - "compare": the old photo and the one just taken side by side. Click a place that changed, on
#   either picture; a wrong click costs a game minute. Tab shows the machine's comparison
#   (old_photo.gd analyse): the difference image, the mask and the connected regions, with the
#   threshold on [ and ] so the committee can watch the regions split and merge.
signal found_changed(ids: Array)
signal missed
signal closed

const OldPhoto := preload("res://scripts/cement/old_photo.gd")
const CLICK_SLACK := 4
const REGION_COLORS := [Color(1.0, 0.45, 0.35), Color(0.4, 0.8, 1.0), Color(0.55, 0.95, 0.45), Color(1.0, 0.85, 0.3), Color(0.85, 0.55, 1.0), Color(1.0, 0.6, 0.85)]
var world: Node3D
var mode := ""
var then_texture: Texture2D
var now_texture: Texture2D
# id -> region (old_photo.gd), what the player has to find.
var targets := {}
var found: Array = []
var misses: Array = []
var analysing := false
var analysis := {}
var analysis_texture: ImageTexture
var then_image: Image
var now_image: Image
var left: TextureRect
var right: TextureRect
var title: Label
var help: Label
var stats: Label
var backdrop: ColorRect
# Circles round what was found, crosses where a click missed: drawn over both pictures (a
# Control's own drawing goes under its children).
var marks: Control

func setup(school: Node3D) -> void:
	world = school
	name = "PhotoCompare"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = ColorRect.new()
	backdrop.color = Color(0.02, 0.025, 0.03, 0.94)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var sepia := ShaderMaterial.new()
	sepia.shader = preload("res://scripts/cement/old_photo.gdshader")
	left = _picture(sepia)
	right = _picture(null)
	title = _label(24, Color(1.0, 0.92, 0.78))
	help = _label(15, Color(0.85, 0.83, 0.78))
	stats = _label(14, Color(0.86, 0.9, 0.92))
	for label in [title, help, stats]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(label)
	marks = Control.new()
	marks.name = "Marks"
	marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	add_child(marks)
	hide()

func _picture(mat: Material) -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	add_child(rect)
	return rect

func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func is_open() -> bool:
	return visible

func open_view(then: Texture2D) -> void:
	mode = "view"
	then_texture = then
	analysing = false
	_open()

func open_compare(then: Image, now: Image, regions: Dictionary, already: Array) -> void:
	mode = "compare"
	then_image = then
	now_image = now
	then_texture = ImageTexture.create_from_image(then)
	now_texture = ImageTexture.create_from_image(now)
	targets = regions
	found = already.duplicate()
	misses.clear()
	analysing = false
	analysis = OldPhoto.analyse(then, now)
	_paint_analysis()
	_open()

func _open() -> void:
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_layout()

func close() -> void:
	if not visible: return
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()

func complete() -> bool:
	return targets.size() > 0 and found.size() >= targets.size()

func _layout() -> void:
	var view := get_viewport_rect().size
	left.texture = then_texture
	if mode == "view":
		right.hide()
		var w := minf(view.x * 0.72, (view.y - 200.0) * 16.0 / 9.0)
		left.position = Vector2((view.x - w) * 0.5, 96)
		left.size = Vector2(w, w * 9.0 / 16.0)
		title.text = "Tấm ảnh cũ trong ngăn kéo bàn hiệu trưởng"
		help.text = "Một góc hành lang khu B, tầng 1. Bây giờ chỗ đó trông thế nào?\nTới đúng chỗ người chụp đã đứng và chụp lại.      Esc / E: cất ảnh"
		stats.text = ""
	else:
		right.show()
		right.texture = analysis_texture if analysing else now_texture
		var margin := 36.0
		var gap := 22.0
		var w := minf((view.x - margin * 2.0 - gap) * 0.5, (view.y - 240.0) * 16.0 / 9.0)
		var h := w * 9.0 / 16.0
		var x0 := (view.x - w * 2.0 - gap) * 0.5
		left.position = Vector2(x0, 104)
		right.position = Vector2(x0 + w + gap, 104)
		left.size = Vector2(w, h)
		right.size = Vector2(w, h)
		title.text = ("Đã tìm đủ %d chỗ khác nhau" if complete() else "So hai ảnh · Tìm %d chỗ khác nhau") % targets.size() + "   (%d/%d)" % [found.size(), targets.size()]
		help.text = "Chuột trái: khoanh chỗ đã thay đổi (bấm sai mất 1 phút)      Tab: %s      Esc: đóng" % ("xem ảnh bây giờ" if analysing else "xem máy so ảnh")
		stats.text = _analysis_text() if analysing else ""
	title.position = Vector2(0, 40)
	title.size = Vector2(view.x, 40)
	var bottom := left.position.y + left.size.y
	help.position = Vector2(60, bottom + 18)
	help.size = Vector2(view.x - 120, 50)
	stats.position = Vector2(60, bottom + 64)
	stats.size = Vector2(view.x - 120, 90)
	marks.queue_redraw()

func _analysis_text() -> String:
	return "Máy so ảnh · 1) hiệu từng điểm ảnh |A − B| (kênh lệch nhiều nhất)   2) ngưỡng %d → %d điểm khác   3) nở vùng %d điểm\n4) gom vùng liên thông 8 hướng bằng BFS   5) bỏ %d vùng nhỏ hơn %d điểm   6) gộp %d vùng nằm trọn trong vùng lớn → %d vùng      [ / ]: đổi ngưỡng" % [analysis.threshold, analysis.marked, OldPhoto.DILATE, analysis.dropped, analysis.min_area, analysis.merged, analysis.regions.size()]

# The machine's view: difference brightness in grey, each kept region in its own colour.
func _paint_analysis() -> void:
	var size: Vector2i = analysis.size
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var colour_of := {}
	for i in range(analysis.regions.size()):
		colour_of[analysis.regions[i].label] = REGION_COLORS[i % REGION_COLORS.size()]
	var diff: PackedByteArray = analysis.diff
	var label: PackedInt32Array = analysis.label
	for y in range(size.y):
		for x in range(size.x):
			var i := y * size.x + x
			var id := label[i]
			if id >= 0 and colour_of.has(id):
				image.set_pixel(x, y, colour_of[id])
			elif id >= 0:
				image.set_pixel(x, y, Color(0.55, 0.55, 0.55))
			else:
				var g := diff[i] / 255.0 * 0.6
				image.set_pixel(x, y, Color(g, g, g))
	analysis_texture = ImageTexture.create_from_image(image)

func _rescan(step: int) -> void:
	var threshold := clampi(int(analysis.threshold) + step, 4, 200)
	analysis = OldPhoto.analyse(then_image, now_image, threshold)
	_paint_analysis()
	_layout()

# Image point (analysis pixels) under a screen point, on either picture.
func _image_point(at: Vector2) -> Vector2:
	for rect: TextureRect in [left, right]:
		if rect.visible and Rect2(rect.position, rect.size).has_point(at):
			var local := (at - rect.position) / rect.size
			return Vector2(local.x * OldPhoto.ANALYSIS_SIZE.x, local.y * OldPhoto.ANALYSIS_SIZE.y)
	return Vector2(-1, -1)

# The difference at an image point, or "" for a miss.
func hit(point: Vector2) -> String:
	for id in targets:
		var rect: Rect2i = targets[id].rect
		if rect.grow(CLICK_SLACK).has_point(Vector2i(point)):
			return id
	return ""

func click(point: Vector2) -> bool:
	var id := hit(point)
	if id != "":
		if not found.has(id):
			found.append(id)
			world.soundscape.cue("torch", -14)
			found_changed.emit(found)
		_layout()
		return true
	misses.append({"at": point, "time": 1.2})
	missed.emit()
	_layout()
	return false

func _gui_input(event: InputEvent) -> void:
	if mode == "compare" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point := _image_point(event.position)
		if point.x >= 0:
			click(point)
		accept_event()

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			close()
		KEY_E:
			if mode == "view": close()
		KEY_TAB:
			if mode == "compare":
				analysing = not analysing
				_layout()
		KEY_BRACKETLEFT:
			if analysing: _rescan(-5)
		KEY_BRACKETRIGHT:
			if analysing: _rescan(5)
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible: return
	for miss in misses:
		miss.time -= delta
	misses = misses.filter(func(m: Dictionary) -> bool: return m.time > 0.0)
	marks.queue_redraw()

func _to_screen(rect: TextureRect, point: Vector2) -> Vector2:
	return rect.position + Vector2(point.x / OldPhoto.ANALYSIS_SIZE.x, point.y / OldPhoto.ANALYSIS_SIZE.y) * rect.size

func _draw_marks() -> void:
	if mode != "compare": return
	var scale := left.size.x / OldPhoto.ANALYSIS_SIZE.x
	for id in found:
		var region: Dictionary = targets[id]
		var rect: Rect2i = region.rect
		var radius := maxf(rect.size.x, rect.size.y) * 0.5 * scale + 10.0
		var center := Vector2(rect.position) + Vector2(rect.size) * 0.5
		for picture in [left, right]:
			marks.draw_arc(_to_screen(picture, center), radius, 0, TAU, 48, Color(1.0, 0.85, 0.4), 3.0, true)
	for miss in misses:
		var alpha := clampf(miss.time / 0.6, 0, 1)
		for picture in [left, right]:
			var at := _to_screen(picture, miss.at)
			marks.draw_line(at + Vector2(-9, -9), at + Vector2(9, 9), Color(1, 0.3, 0.25, alpha), 3.0)
			marks.draw_line(at + Vector2(-9, 9), at + Vector2(9, -9), Color(1, 0.3, 0.25, alpha), 3.0)
		marks.draw_string(get_theme_default_font(), _to_screen(right, miss.at) + Vector2(12, -10), "+1 phút", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.5, 0.4, alpha))
	if analysing:
		for i in range(analysis.regions.size()):
			var region: Dictionary = analysis.regions[i]
			var top_left := _to_screen(right, Vector2(region.rect.position))
			var size := Vector2(region.rect.size) * scale
			marks.draw_rect(Rect2(top_left, size), REGION_COLORS[i % REGION_COLORS.size()], false, 2.0)
			marks.draw_string(get_theme_default_font(), top_left + Vector2(2, -4), "%d · %d px" % [i + 1, region.count], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, REGION_COLORS[i % REGION_COLORS.size()])
