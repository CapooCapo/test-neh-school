extends Node3D

# The Night 0 dream, seen through Peter's eyes: Tuấn and Hồng talk him into hide-and-seek in the
# daylit schoolyard; he counts against the service wall, turns round, and it is night, the yard is
# empty and Phòng 103 lights up. Control is handed over exactly where he then stands.
const DURATION := 28.0
const EYE := Vector3(12, 1.67, 75.2) # The player's own eye at the handover.
const WALL_EYE := Vector3(14.4, 1.67, 77.2)
const TURN_AWAY := [9.0, 11.5]
const TURN_BACK := [20.8, 24.6] # A slow turn, straight after the count.
const NIGHTFALL := 18.6 # While the screen is black behind his closed eyes.
const LIGHT_ON := 25.4
const STUDENTS := [
	["Tuấn", "res://assets/characters/students/student_boy.glb", Vector3(13.3, 0.05, 72.5)],
	["Hồng", "res://assets/characters/students/student_girl.glb", Vector3(10.9, 0.05, 72.3)],
]
# [from, to, line]
const LINES := [
	[0.8, 3.6, "Hồng: Peter! Chơi trốn tìm không? Lần này cậu đi tìm nhé."],
	[3.8, 6.4, "Tuấn: Úp mặt vào tường, đếm tới mười rồi mới được quay lại đó!"],
	[6.6, 8.8, "Peter: Được rồi... nhưng cấm trốn ra khỏi trường đấy."],
	[20.3, 21.6, "Peter: Tớ đi tìm đây!"],
	[24.9, 27.4, "Peter: Cái gì thế này... tại sao trời lại tối rồi?"],
]
const COUNT_FROM := 11.8
const COUNT_STEP := 0.82
const NUMBERS := ["Một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín", "mười!"]

var director: Node3D
var playing := false
var paused := false
var elapsed := 0.0
var camera: Camera3D
var cast: Node3D
var actors: Array[Node3D] = []
var animations: Array[AnimationPlayer] = []
var layer: CanvasLayer
var subtitle: Label
var hint: Label
var fade: ColorRect
var foley: AudioStreamPlayer
var title_label: Label
var last_sample := 0.0
var is_day := false
var night := {}
var lure_was_visible := true

func start() -> void:
	process_priority = 2
	name = "OpeningCinematic"
	playing = true
	paused = false
	elapsed = 0
	last_sample = 0
	director.world.player.enabled = false
	director.world.player.velocity = Vector3.ZERO
	director.world.get_node("HUD").hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var lure: Node3D = director.world.progression.lure_light
	lure_was_visible = lure.visible
	lure.hide()
	_build_set()
	_build_ui()
	_daylight(true)
	sample(0)

func _build_set() -> void:
	camera = Camera3D.new()
	camera.name = "OpeningCamera"
	camera.fov = 70
	camera.far = 220
	add_child(camera)
	camera.current = true
	cast = Node3D.new()
	cast.name = "DreamFriends"
	add_child(cast)
	actors.clear()
	animations.clear()
	for student in STUDENTS:
		var body: Node3D = load(student[1]).instantiate()
		body.name = student[0]
		cast.add_child(body)
		actors.append(body)
		var player: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
		for clip in ["talk", "run", "idle"]:
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		animations.append(player)
	foley = AudioStreamPlayer.new()
	foley.stream = preload("res://assets/audio/footstep.wav")
	add_child(foley)

# The school is built for the night: daytime swaps the sky and turns the moon into a sun,
# keeping the night's values to put back.
func _daylight(on: bool) -> void:
	if on == is_day:
		return
	is_day = on
	var environment: Environment = director.world.normal_environment
	var moon: DirectionalLight3D = director.world.get_node("Atmosphere/Moonlight")
	if on:
		night = {"sky": environment.sky.sky_material, "ambient": environment.ambient_light_color,
			"fog": environment.fog_light_color, "light": moon.light_color, "basis": moon.global_basis}
		var sky := ProceduralSkyMaterial.new()
		sky.sky_top_color = Color(0.32, 0.55, 0.82)
		sky.sky_horizon_color = Color(0.72, 0.8, 0.86)
		environment.sky.sky_material = sky
		environment.ambient_light_color = Color(0.78, 0.83, 0.88)
		environment.fog_light_color = Color(0.5, 0.58, 0.66)
		moon.light_color = Color(1.0, 0.95, 0.86)
		moon.global_basis = Basis.from_euler(Vector3(-0.95, 0.5, 0))
	else:
		environment.sky.sky_material = night["sky"]
		environment.ambient_light_color = night["ambient"]
		environment.fog_light_color = night["fog"]
		moon.light_color = night["light"]
		moon.global_basis = night["basis"]

func _build_ui() -> void:
	layer = CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	for bottom in [false, true]:
		var bar := ColorRect.new()
		bar.color = Color(0.006, 0.012, 0.016, 0.97)
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE if bottom else Control.PRESET_TOP_WIDE)
		bar.offset_top = -95 if bottom else 0
		bar.offset_bottom = 0 if bottom else 75
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(bar)
	title_label = director.world._label(ui, Vector2(32, 14), 21, Color(0.72, 0.82, 0.82))
	hint = director.world._label(ui, Vector2(32, 43), 13, Color(0.55, 0.65, 0.67))
	title_label.hide()
	hint.text = "Enter · Bỏ qua"
	subtitle = director.world._label(ui, Vector2(60, 638), 21, Color(0.87, 0.89, 0.82))
	subtitle.size = Vector2(1160, 74)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	subtitle.add_theme_constant_override("outline_size", 6)
	fade = ColorRect.new()
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	# Under the bars and subtitles, so his counting stays readable with his eyes shut.
	ui.move_child(fade, 0)

func _input(event: InputEvent) -> void:
	if not playing:
		return
	# Consume cinematic input before both player and world gameplay handlers.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER:
			finish()
		elif event.keycode == KEY_ESCAPE:
			paused = not paused
			hint.text = "ĐANG DỪNG · ESC tiếp tục    ·    ENTER bỏ qua" if paused else "ENTER bỏ qua mở đầu    ·    ESC tạm dừng"
			for animation in animations:
				animation.speed_scale = 0 if paused else 1
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not playing or paused:
		return
	elapsed += delta
	if elapsed >= DURATION:
		finish()
	else:
		sample(elapsed)

# The lit classroom resets the moon and ambient every frame for the investigation, before this
# runs (process_priority 2): set them after it. The night half matches the investigation's dim,
# so nothing jumps at the handover.
func _light_levels(time: float) -> void:
	var lure_room: Node3D = director.world.progression.window_lure
	var moon: DirectionalLight3D = director.world.get_node("Atmosphere/Moonlight")
	var moonlight: float = director.world.light_defaults[moon][1]
	var day := time < NIGHTFALL
	moon.light_energy = 1.5 if day else moonlight * 0.4
	director.world.normal_environment.ambient_light_energy = lure_room.normal_ambient * (1.6 if day else 0.38)
	lure_room.visible = director.world.progression.lure_light.visible

func _animate(index: int, wanted: String) -> void:
	if animations[index].current_animation != wanted:
		animations[index].play(wanted, 0.25)

# Yaw 0 looks north (-Z), like the player's camera at the handover; PI faces the wall.
func _look(at: Vector3, yaw: float) -> void:
	camera.global_position = at
	camera.rotation = Vector3(0, yaw, 0)

func _crossed(moment: float, time: float) -> bool:
	return last_sample < moment and time >= moment

func sample(time: float) -> void:
	title_label.text = "22:30 · TRƯỜNG NEH"
	_daylight(time < NIGHTFALL)
	cast.visible = time < NIGHTFALL
	for i in actors.size():
		var actor := actors[i]
		var home: Vector3 = STUDENTS[i][2]
		var run_time := time - (9.4 + i * 0.35)
		if run_time < 0:
			actor.position = home
			actor.rotation.y = atan2(EYE.x - home.x, EYE.z - home.z)
			var speaking := time < 3.7 if i == 1 else time >= 3.7 and time < 6.5
			_animate(i, "talk" if speaking else "idle")
		else:
			# Off across the yard, away from the wall he will face.
			var away := Vector3(-0.45 if i == 1 else 0.4, 0, -1).normalized()
			actor.position = home + away * minf(run_time, 4.0) * 4.2
			actor.rotation.y = atan2(away.x, away.z)
			_animate(i, "run")
	# Their steps fade while he counts.
	for step in range(14):
		if _crossed(9.6 + step * 0.32, time):
			foley.volume_db = -8 - step * 2.2
			foley.pitch_scale = 1.15 + (step % 2) * 0.1
			foley.play()
	if time < TURN_AWAY[0]:
		_look(EYE, 0)
	elif time < TURN_BACK[0]:
		var turning := smoothstep(TURN_AWAY[0], TURN_AWAY[1], time)
		_look(EYE.lerp(WALL_EYE, turning), lerpf(0, PI, turning))
		# Eyes shut against the wall: the head dips a little.
		camera.rotation.x = -0.12 * smoothstep(COUNT_FROM - 0.5, COUNT_FROM + 1, time)
	else:
		var turning := smoothstep(TURN_BACK[0], TURN_BACK[1], time)
		_look(WALL_EYE.lerp(EYE, turning), lerpf(PI, TAU, turning))
		camera.rotation.x = -0.12 * (1 - turning)
	var lure: Node3D = director.world.progression.lure_light
	# A short stutter, then on, like a tube that has not been switched on for years.
	lure.visible = time >= LIGHT_ON and not (time < LIGHT_ON + 0.7 and fmod(time - LIGHT_ON, 0.23) > 0.12)
	_light_levels(time)
	subtitle.text = ""
	for line in LINES:
		if time >= line[0] and time < line[1]:
			subtitle.text = line[2]
	var counted := floori((time - COUNT_FROM) / COUNT_STEP) + 1
	if counted > 0 and time < 20.3:
		subtitle.text = "Peter: " + "... ".join(NUMBERS.slice(0, mini(counted, NUMBERS.size())))
	var shut := smoothstep(COUNT_FROM, NIGHTFALL - 0.4, time) * (1 - smoothstep(NIGHTFALL + 0.3, 20.6, time))
	fade.color.a = clampf(maxf(1 - time / 0.9, maxf(shut, clampf((time - 27.4) / 0.6, 0, 1))), 0, 1)
	last_sample = time

func finish() -> void:
	if not playing:
		return
	playing = false
	paused = false
	# Skipping and watching end the same way: night, alone, the classroom lit.
	_daylight(false)
	director.world.progression.lure_light.visible = lure_was_visible
	remove_companions()
	foley.stop()
	layer.hide()
	_release_after_frame(layer)
	camera.current = false
	_release_after_frame(camera)
	_release_after_frame(foley)
	director.complete_opening()

func remove_companions() -> void:
	if is_instance_valid(cast):
		_release_after_frame(cast)
	actors.clear()
	animations.clear()

func _release_after_frame(node: Node) -> void:
	# A fast skip can free a newly created skinned mesh before the renderer has
	# consumed its material dependencies. Hide immediately, release after a frame.
	var retained_materials: Array[Material] = []
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override != null:
			retained_materials.append(mesh.material_override)
		if mesh.mesh != null:
			for surface in range(mesh.mesh.get_surface_count()):
				var material: Material = mesh.get_surface_override_material(surface)
				if material != null:
					retained_materials.append(material)
	if node is Node3D:
		node.hide()
	node.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(node):
		node.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	retained_materials.clear()
