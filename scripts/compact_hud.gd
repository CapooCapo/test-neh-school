extends Control

var world: Node3D
var refresh := 0.0
var ink := Color(0.77, 0.84, 0.81)
var slot_styles: Array[StyleBoxFlat] = []
var pill_style := StyleBoxFlat.new()
var heart := PackedVector2Array()
var bolt := PackedVector2Array()
const HEALTH_RED := Color(0.86, 0.20, 0.30)
const STAMINA_GREY := Color(0.80, 0.81, 0.85)

func _ready() -> void:
	for selected in [false, true]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.025, 0.045, 0.05, 0.80)
		style.border_color = Color(ink, 0.85 if selected else 0.20)
		style.set_border_width_all(2 if selected else 1)
		style.set_corner_radius_all(4)
		slot_styles.append(style)
	pill_style.set_corner_radius_all(8)
	pill_style.anti_aliasing = true
	for i in 40:
		var t := TAU * i / 40.0
		heart.append(Vector2(16 * pow(sin(t), 3), -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))) * 0.62)
	bolt = PackedVector2Array([Vector2(47, -44), Vector2(36, -29), Vector2(43, -29), Vector2(40, -18), Vector2(52, -34), Vector2(45, -34), Vector2(49, -44)])

func _process(delta: float) -> void:
	refresh -= delta
	if refresh <= 0:
		# The noise moves fast: a held breath is drawn more often.
		refresh = 0.10 if world == null or _breath_left() < 0.0 else 0.03
		queue_redraw()

func text_at(value: String, at: Vector2, color := Color(0.77, 0.84, 0.81), font_size := 16) -> void:
	draw_string(get_theme_default_font(), at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func pill(rect: Rect2, amount: float, color: Color) -> void:
	pill_style.bg_color = Color(0.10, 0.11, 0.13, 0.75)
	draw_style_box(pill_style, rect)
	var fill := rect.size.x * clampf(amount / 100, 0, 1)
	if fill > 0:
		# Never thinner than the bar is tall, so the rounded ends stay round.
		pill_style.bg_color = color
		draw_style_box(pill_style, Rect2(rect.position, Vector2(maxf(fill, rect.size.y), rect.size.y)))

func meter(at: Vector2, amount: float, color: Color, width := 100.0) -> void:
	draw_rect(Rect2(at, Vector2(width, 3)), Color(0.08, 0.12, 0.14, 0.8))
	draw_rect(Rect2(at, Vector2(width * clampf(amount / 100, 0, 1), 3)), color)

# The one bar of every hiding place: what fills it (0-100), its colour, its words, and whether the
# mic decides. Empty when there is nothing to hold.
func breath_meter() -> Array:
	var left := _breath_left()
	if left < 0.0:
		return []
	var mic: Node = GameShell.mic
	if mic.active():
		# Fills with the room's loudness; full and red is what the guard would hear.
		return [minf(mic.loudness(), 1.0) * 100, mic.noise_color(), "IM LẶNG", true]
	return [left, Color(0.46, 0.69, 0.78), "GIỮ SPACE ĐỂ IM LẶNG", false]

# The breath left (0-100) in the scene that is counting it; -1 when none is.
func _breath_left() -> float:
	var story: Node = world.progression
	if story != null and story.guard_part != null and story.guard_part.blocks_jump():
		return story.guard_part.breath
	if not world.player.is_hidden():
		return -1.0
	if world.cement_night != null and world.cement_night.shed.busy():
		return world.cement_night.shed.breath * 100.0
	return world.player.breath

func _draw() -> void:
	if world == null or world.survival.opening.playing:
		return
	# The school day has its own HUD (scripts/day/day_hud.gd).
	if world.get("school_day") != null:
		return
	var p: CharacterBody3D = world.player
	var width := get_viewport_rect().size.x
	var height := get_viewport_rect().size.y
	text_at(world.survival.clock_text() if world.survival.active else "22:30", Vector2(width - 110, 40), ink, 22)
	for i in range(world.journal.entries.size()):
		var center := Vector2(width - 110 + i * 21, 63)
		var diamond := PackedVector2Array([center + Vector2(0, -5), center + Vector2(5, 0), center + Vector2(0, 5), center + Vector2(-5, 0)])
		var found: bool = world.journal.found.has(i)
		if found:
			draw_colored_polygon(diamond, Color(0.52, 0.79, 0.81))
		else:
			draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(ink, 0.4), 1)
	if world.has_master_key:
		draw_arc(Vector2(width - 137, 61), 4, 0, TAU, 12, ink, 1.5)
		draw_line(Vector2(width - 133, 61), Vector2(width - 124, 61), ink, 1.5)
		draw_line(Vector2(width - 126, 61), Vector2(width - 126, 65), ink, 1.5)
	# Health and stamina: an icon and a rounded bar each, always shown, no words.
	draw_colored_polygon(Transform2D(0, Vector2(44, height - 58)) * heart, HEALTH_RED)
	pill(Rect2(70, height - 65, 220, 14), p.health, HEALTH_RED)
	draw_colored_polygon(Transform2D(0, Vector2(0, height)) * bolt, STAMINA_GREY)
	pill(Rect2(70, height - 38, 190, 12), p.stamina / p.max_stamina * 100, STAMINA_GREY)
	var crank: bool = p.selected_item() == "crank"
	var charge: float = p.crank_charge if crank else p.battery
	if crank or p.flashlight.visible or p.selected_item() == "camera" or p.selected_item() == "battery" or p.battery < 20:
		var at := Vector2(width - 130, height - 44)
		draw_rect(Rect2(at, Vector2(26, 12)), ink, false, 1)
		draw_rect(Rect2(at + Vector2(26, 4), Vector2(3, 4)), ink)
		draw_rect(Rect2(at + Vector2(3, 3), Vector2(20 * charge / 100, 6)), ink)
		text_at(str(int(charge)), at + Vector2(38, 12))
	# Clear of the "E · Ra ngoài" prompt.
	var breath := breath_meter()
	if not breath.is_empty():
		meter(Vector2(width / 2 - 45, height - 190), breath[0], breath[1], 90)
		draw_string(get_theme_default_font(), Vector2(width / 2 - 150, height - 200), breath[2], HORIZONTAL_ALIGNMENT_CENTER, 300, 12, Color(ink, 0.6))
		if breath[3]:
			draw_mic(Vector2(width / 2 - 56, height - 191), Color(ink, 0.7))
	if p.fear > 35:
		meter(Vector2(60, height - 20), p.fear, Color(0.63, 0.28, 0.25), 105)
	if world.survival.hunt_remaining > 0:
		draw_circle(Vector2(width - 148, 33), 3 + sin(world.elapsed * 6), Color(0.8, 0.25, 0.2))
	if not world.survival.finished:
		text_at("J", Vector2(30, 40), Color(ink, 0.65), 13)
		if world.test_cheats.used_this_run:
			text_at("TEST · ON" if world.test_cheats.enabled else "TEST · OFF", Vector2(56, 40), Color(0.91, 0.73, 0.40), 12)
		# Looking through the viewfinder: the bag stays out of the frame.
		if p.camera_aiming and p.held_visual.camera_raised():
			return
		# Six physical slots, compact icons, one label for the selected item.
		var start := Vector2(width / 2 - 171, height - 66)
		for i in range(p.BAG_SIZE):
			var at := start + Vector2(i * 58, 0)
			var selected: bool = i == p.selected_slot
			draw_style_box(slot_styles[1 if selected else 0], Rect2(at, Vector2(52, 45)))
			text_at(str(i + 1), at + Vector2(5, 12), Color(ink, 0.75), 11)
			_draw_item(p.inventory[i], at + Vector2(26, 27), ink if selected else Color(ink, 0.55))
			if p.inventory[i] == "camera" and world.camera_flash.cooldown > 0:
				meter(at + Vector2(5, 40), 100 * (1 - world.camera_flash.cooldown / world.camera_shot_cooldown), ink, 42)
		var kind: String = p.selected_item()
		if not kind.is_empty():
			var name_text: String = p.item_name(kind)
			if kind == "camera":
				name_text += " · 20%"
			elif kind == "crank":
				name_text += " · chuột phải để bấm sạc"
			elif kind == "chalk" or kind == "can":
				name_text += " · giữ chuột trái, thả để ném"
			elif kind == "axe":
				name_text += " · chuột trái để bổ"
			text_at(name_text, start + Vector2(0, -9), ink, 13)
		if p.chalk_charging:
			meter(Vector2(width / 2 - 55, height - 139), p.chalk_charge_fraction() * 100, Color(0.82, 0.77, 0.52), 110)
			text_at("×%.1f" % lerpf(1, p.CHALK_MAX_RANGE_MULTIPLIER, p.chalk_charge_fraction()), Vector2(width / 2 - 15, height - 149), ink, 13)

func draw_mic(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at + Vector2(-2.5, -6), Vector2(5, 8)), color)
	draw_arc(at + Vector2(0, -1), 5, 0, PI, 10, color, 1.2)
	draw_line(at + Vector2(0, 4), at + Vector2(0, 7), color, 1.2)

func _draw_item(kind: String, at: Vector2, color: Color) -> void:
	match kind:
		"camera" when world.player.camera_is_phone:
			draw_rect(Rect2(at - Vector2(7, 12), Vector2(14, 24)), color, false, 1.5)
			draw_line(at + Vector2(-3, 9), at + Vector2(3, 9), color, 1.5)
			draw_arc(at + Vector2(3, -8), 1.5, 0, TAU, 8, color, 1.2)
		"camera":
			draw_rect(Rect2(at - Vector2(13, 8), Vector2(26, 16)), color, false, 1.5)
			draw_arc(at, 5, 0, TAU, 20, color, 1.5)
			draw_rect(Rect2(at + Vector2(-4, -12), Vector2(9, 4)), color)
		"torch":
			draw_rect(Rect2(at + Vector2(-3, -6), Vector2(6, 16)), color, false, 1.5)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -11), at + Vector2(6, -11), at + Vector2(3, -5), at + Vector2(-3, -5)]), color)
		"crank":
			draw_rect(Rect2(at + Vector2(-6, -8), Vector2(12, 18)), color, false, 1.5)
			draw_arc(at + Vector2(9, 1), 6, -1.4, 1.4, 10, color, 1.5)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-8, -12), at + Vector2(8, -12), at + Vector2(5, -8), at + Vector2(-5, -8)]), color)
		"battery":
			draw_rect(Rect2(at - Vector2(7, 10), Vector2(14, 20)), color, false, 1.5)
			draw_rect(Rect2(at + Vector2(-3, -13), Vector2(6, 3)), color)
			draw_line(at - Vector2(3, 3), at + Vector2(3, -3), color, 1.5)
			draw_line(at - Vector2(0, 6), at, color, 1.5)
		"medicine":
			draw_rect(Rect2(at - Vector2(11, 9), Vector2(22, 18)), color, false, 1.5)
			draw_rect(Rect2(at - Vector2(2, 6), Vector2(4, 12)), color)
			draw_rect(Rect2(at - Vector2(6, 2), Vector2(12, 4)), color)
		"chalk":
			draw_line(at + Vector2(-7, 8), at + Vector2(7, -8), color, 6)
		"can":
			draw_rect(Rect2(at - Vector2(6, 10), Vector2(12, 20)), color, false, 1.5)
			draw_line(at + Vector2(-6, -6), at + Vector2(6, -6), color, 1.0)
			draw_line(at + Vector2(-6, 6), at + Vector2(6, 6), color, 1.0)
		"axe":
			# Handle on the slant, the head across its top.
			draw_line(at + Vector2(-9, 12), at + Vector2(6, -9), color, 2.5)
			draw_colored_polygon(PackedVector2Array([at + Vector2(1, -13), at + Vector2(12, -9), at + Vector2(14, -1), at + Vector2(6, -6)]), color)
		"medal":
			draw_arc(at + Vector2(0, 3), 7, 0, TAU, 20, color, 2)
			draw_line(at + Vector2(-5, -12), at + Vector2(0, -4), color, 2)
			draw_line(at + Vector2(5, -12), at + Vector2(0, -4), color, 2)
