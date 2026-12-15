extends Node3D
# The evening Peter comes back to Bến Trầu: seen from a bus seat, along the NEH wall, past the gate,
# over the salt road and the bridge, to the mouth of Hẻm 31. Only watched; Enter skips it. Then the
# house (home.tscn) takes over, with the "prologue" flag still set.
const BUS := "res://assets/vehicles/town_bus/town_bus.glb"
const NEXT := "res://scenes/home.tscn"
const GATE := Vector2(264, 26)
# Along the outside of the school wall, right past the gate, then a wide loop over the salt field
# onto the salt road (which dead-ends at the gate, so the bus joins it a little west of it).
const LEAD_IN := [Vector2(255, -50), Vector2(255, 26), Vector2(252, 38), Vector2(240, 37), Vector2(228, 24)]
const ROUTE := [["Đường Đồng Muối", Vector2(220, 17), Vector2(130, -2)], ["Cầu Mây", Vector2(130, -2), Vector2(70, -2)], ["Đường Cổ Đằng", Vector2(70, -2), Vector2(65, -2)], ["Đường Bến Trầu", Vector2(60, 4), Vector2(60, 38)]]
# Corner-cutting passes over the centre line; each one rounds the corners further.
const SMOOTHING := 4
const CRUISE := 12.0
const PAST_GATE := 5.0
# Comfortable bus braking and pick-up, m/s².
const BRAKING := 1.3
const PICK_UP := 1.0
# Sideways pull allowed in a bend, m/s²: a bus turns slowly.
const SIDEWAYS := 1.2
# How quickly the body follows the road's heading and height (1/s); lower is softer.
const STEER := 6.0
const SETTLE := 4.0
# Peter's eyes on a left-side seat, in the bus's own frame (nose towards +Z, left side towards +X):
# the 5th of 9 rows (the middle of the bus), just in front of his backrest.
const SEAT := Vector3(0.35, 1.88, 0.35)
# Turned to the left window and a little forward, the way people look out of a bus.
const LOOK := Vector3(-0.05, -1.885, 0)
# Between lines Peter may look around, as far as a seated person turns: forward to the driver,
# back over his shoulder, a little up and down.
const LOOK_SENSITIVITY := 0.0022
const TURN_FORWARD := -1.75
const TURN_BACK := 1.3
const TILT := 0.6
# Eases the view back to the window when Peter starts a line, so the player sees what he means (1/s).
const RECENTRE := 3.0
const Person := preload("res://scripts/town/town_person.gd")
# Passengers in the bus's frame: [look, cushion centre, cushion height]. All face the nose; Peter's
# own row (left, z -0.2) and the row in front of him (left, z 0.65) stay empty so the window is clear.
const PASSENGERS := [
	["Female_Adult_05", Vector2(-0.95, -0.2), 0.98],
	["Male_Adult_02", Vector2(-0.48, 1.4), 0.98],
	["Female_Adult_11", Vector2(0.95, 2.3), 0.98],
	["Male_Adult_14", Vector2(-0.95, -1.85), 1.47],
	["Female_Adult_02", Vector2(0.95, -1.0), 1.17],
	["Male_Child_01", Vector2(0.48, -1.0), 1.17],
	["Male_Adult_08", Vector2(0.48, -2.6), 1.47],
	["Female_Adult_07", Vector2(-0.95, 2.85), 1.17],
]
# Bác bảo vệ drives, in the cab at the front left (its seat cushion is higher than the passengers); seen from behind through its glass.
const DRIVER := ["Security_Male_01", Vector2(0.8, 4.75), 1.17]
# Hips sit a little behind the cushion's centre and just above it, as on the town's chairs.
const HIP_BACK := 0.1
const HIP_OVER_SEAT := 0.1
var world: Node3D
var points := PackedVector2Array()
var along := PackedFloat32Array()
var length := 0.0
var travelled := 0.0
var speed := CRUISE
var bus: Node3D
var camera: Camera3D
var engine: AudioStreamPlayer
var fade: ColorRect
var card: Label
var subtitle: Label
var subtitle_time := 0.0
var lines_said := {}
var done := false
var turn := 0.0
var tilt := 0.0
var riders: Array[Node3D] = []
var clock := 0.0
var hint: Label

func setup(town: Node3D) -> void:
	world = town
	name = "Arrival"
	world.sky.apply(3)
	_build_route()
	bus = load(BUS).instantiate()
	add_child(bus)
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = 900.0
	camera.position = SEAT
	camera.rotation = LOOK
	bus.add_child(camera)
	camera.current = true
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.9, 0)
	lamp.light_color = Color(1.0, 0.86, 0.66)
	lamp.light_energy = 0.6
	lamp.omni_range = 6.0
	bus.add_child(lamp)
	for rider in PASSENGERS:
		riders.append(_sit(rider))
	var driver := _sit(DRIVER)
	# Hands on the wheel, a little above his lap (person space: +Z forward, +Y up from the bus floor).
	driver.animation.advance(0.01)
	driver.animation.active = false
	driver._reach("R", Vector3(-0.2, 1.47, 0.5))
	driver._reach("L", Vector3(0.2, 1.47, 0.5))
	engine = AudioStreamPlayer.new()
	var stream: AudioStreamWAV = load("res://assets/audio/arrival_engine.wav").duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = stream.data.size() / 2
	engine.stream = stream
	engine.volume_db = -16
	add_child(engine)
	_build_ui()
	_place()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if OS.get_cmdline_args().has("--script"):
		fade.hide()
		return
	_open()

# A seated townsperson on a bus seat: the body stands on the floor under the seat, and the sitting
# clip's hips are lifted onto the cushion, the way town_diners seats people on plastic chairs.
func _sit(rider: Array) -> Node3D:
	var body: Node3D = Person.new()
	body.look = rider[0]
	body.motion = "sit"
	if body.look.contains("Child"):
		body.height = 1.3
	bus.add_child(body)
	var seat: Vector2 = rider[1]
	body.position = Vector3(seat.x, 0.0, seat.y - HIP_BACK)
	body.animation.advance(0.0)
	var skeleton: Skeleton3D = body.skeleton
	var pelvis := skeleton.find_bone(String(skeleton.get_bone_name(0)) + " Pelvis")
	var hips: Vector3 = body.to_local(skeleton.global_transform * skeleton.get_bone_global_pose(pelvis).origin)
	body.visual.position += Vector3(-hips.x, rider[2] + HIP_OVER_SEAT - hips.y, -hips.z)
	return body

func _build_route() -> void:
	var centre := PackedVector2Array(LEAD_IN)
	for part in ROUTE:
		var road: Dictionary = world.plan.road_named(part[0])
		var first: int = world.plan._closest_index(road, part[1])
		var last: int = world.plan._closest_index(road, part[2])
		var step := 1 if last >= first else -1
		var i := first
		while i != last:
			centre.append(road.path[i])
			i += step
	# Chaikin corner cutting: the joins between the lead-in, the roads and the junctions become
	# curves the bus can actually drive, instead of kinks it snaps around.
	for round in range(SMOOTHING):
		var rounded := PackedVector2Array([centre[0]])
		for i in range(centre.size() - 1):
			rounded.append(centre[i].lerp(centre[i + 1], 0.25))
			rounded.append(centre[i].lerp(centre[i + 1], 0.75))
		rounded.append(centre[-1])
		centre = rounded
	# Keeps right like the town's traffic: right of travel is (-tangent.y, tangent.x) with Z south.
	for i in range(centre.size()):
		var tangent := (centre[mini(i + 8, centre.size() - 1)] - centre[maxi(i - 8, 0)]).normalized()
		points.append(centre[i] + Vector2(-tangent.y, tangent.x) * 1.6)
	along.append(0.0)
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
		along.append(length)

func _at(distance: float) -> Vector2:
	var i := clampi(along.bsearch(distance) - 1, 0, points.size() - 2)
	return points[i].lerp(points[i + 1], clampf(inverse_lerp(along[i], along[i + 1], distance), 0.0, 1.0))

# Without delta the bus is set exactly on the route (start, skipping, tests); with it the body eases
# towards the route's heading and height, so kerbs and bends are felt, not snapped through.
func _place(delta := -1.0) -> void:
	var here := _at(travelled)
	var ahead := _at(minf(travelled + 4.0, length)) - here
	if ahead.length() < 0.01:
		ahead = here - _at(travelled - 1.0)
	var height: float = world.plan.ground(here)
	var heading := atan2(ahead.x, ahead.y)
	if delta < 0.0:
		bus.position = Vector3(here.x, height, here.y)
		bus.rotation.y = heading
		return
	bus.position = Vector3(here.x, lerpf(bus.position.y, height, 1.0 - exp(-SETTLE * delta)), here.y)
	bus.rotation.y = lerp_angle(bus.rotation.y, heading, 1.0 - exp(-STEER * delta))

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	card = _label(fade, 40, Color(0.97, 0.94, 0.86))
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subtitle = _label(layer, 22, Color(0.93, 0.92, 0.86))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle.offset_top = -110
	subtitle.offset_bottom = -60
	subtitle.offset_left = -560
	subtitle.offset_right = 560
	hint = _label(layer, 16, Color(0.8, 0.8, 0.76, 0.7))
	hint.text = "ENTER · Bỏ qua"
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	hint.offset_left = -400
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.offset_top = 24
	hint.offset_right = -28

func _label(parent: Node, size_px: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size_px >= 40:
		preload("res://scripts/horror_type.gd").title(label)
	parent.add_child(label)
	return label

func _open() -> void:
	set_process(false)
	card.text = "Nhiều năm sau..."
	await get_tree().create_timer(2.6).timeout
	if done:
		return
	engine.play()
	set_process(true)
	var tween := create_tween()
	tween.tween_property(card, "modulate:a", 0.0, 0.8)
	tween.tween_property(fade, "modulate:a", 0.0, 1.4)

func say(text: String, seconds := 3.6) -> void:
	subtitle.text = "Peter: " + text
	subtitle_time = seconds

func _process(delta: float) -> void:
	if done:
		return
	var here := _at(travelled)
	var to_gate := here.distance_to(GATE)
	var left := length - travelled
	# The fastest speed from which steady braking still reaches the gate crawl and the final stop
	# in time, so the bus eases down instead of reacting at the last moment.
	var target := minf(CRUISE, sqrt(PAST_GATE * PAST_GATE + 2.0 * BRAKING * maxf(to_gate - 28.0, 0.0)))
	target = minf(target, maxf(sqrt(2.0 * BRAKING * left), 0.5))
	# Bends ahead: the speed each one allows (gentle sideways pull), reached by steady braking.
	for metres in range(0, 42, 3):
		var at := travelled + metres
		if at + 8.0 > length:
			break
		var first := _at(at + 4.0) - _at(at)
		var second := _at(at + 8.0) - _at(at + 4.0)
		var bend := absf(first.angle_to(second)) / 4.0
		if bend > 0.001:
			var allowed := sqrt(SIDEWAYS / bend)
			target = minf(target, sqrt(allowed * allowed + 2.0 * BRAKING * metres))
	speed = move_toward(speed, target, (PICK_UP if target > speed else BRAKING) * delta)
	travelled = minf(travelled + speed * delta, length)
	_place(delta)
	_look(delta)
	engine.pitch_scale = lerpf(0.7, 1.05, speed / CRUISE)
	_lines(to_gate, here)
	if subtitle_time > 0.0:
		subtitle_time -= delta
		if subtitle_time <= 0.0:
			subtitle.text = ""
	if left < 0.3:
		finish()

# While Peter speaks the view eases back to his window; once he is quiet the mouse turns his head.
func _look(delta: float) -> void:
	var talking := subtitle_time > 0.0
	if talking:
		var back := 1.0 - exp(-RECENTRE * delta)
		turn = lerpf(turn, 0.0, back)
		tilt = lerpf(tilt, 0.0, back)
	camera.rotation = LOOK + Vector3(tilt, turn, 0)
	hint.text = "ENTER · Bỏ qua" if talking else "CHUỘT · Nhìn quanh    ENTER · Bỏ qua"
	# The riders give a little with the bus: a slow sway, stronger the faster it goes.
	clock += delta
	for i in riders.size():
		riders[i].rotation.z = sin(clock * 1.7 + i * 1.3) * 0.012 * speed / CRUISE

func _lines(to_gate: float, here: Vector2) -> void:
	if travelled > 6.0:
		_once("home", "Bến Trầu... đi xa ngần ấy năm, giờ mới về.")
	if to_gate < 14.0:
		_once("gate", "Vẫn y như ngày đó.")
	if here.x < 105.0:
		_once("alley", "Qua mấy con hẻm nữa là tới nhà.")

func _once(key: String, text: String) -> void:
	if not lines_said.has(key):
		lines_said[key] = true
		say(text)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and subtitle_time <= 0.0 and not done:
		turn = clampf(turn - event.relative.x * LOOK_SENSITIVITY, TURN_FORWARD, TURN_BACK)
		tilt = clampf(tilt - event.relative.y * LOOK_SENSITIVITY, -TILT, TILT)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		finish()

# Watching to the end and skipping leave the same way: black, then the house.
func finish() -> void:
	if done:
		return
	done = true
	set_process(false)
	fade.show()
	card.text = ""
	card.modulate.a = 1.0
	await create_tween().tween_property(fade, "modulate:a", 1.0, 1.0).finished
	engine.stop()
	get_tree().change_scene_to_file(NEXT)
