extends Node3D
# The school at night. There is nothing supernatural in it: only the night guard, the evidence
# the group came for, and the way back out.
const VisualUpgrade := preload("res://scripts/visual_upgrade.gd")
const CityPlan := preload("res://scripts/city_backdrop/city_plan.gd")
const CityBuilder := preload("res://scripts/city_backdrop/city_builder.gd")
const Gear := preload("res://scripts/night_gear.gd")
const Settings := preload("res://scripts/game_settings.gd")
const Progress := preload("res://scripts/game_progress.gd")

@export_group("Night · guard hunt")
@export var hunt_enabled := true
@export_group("Night · opening and clock")
@export var play_opening_on_launch := true
@export_range(60.0, 3600.0, 30.0) var night_duration_seconds := 720.0
@export_range(10.0, 300.0, 5.0) var preparation_duration_seconds := 60.0
@export_group("Night · camera")
@export_range(0.6, 5.0, 0.1) var camera_shot_cooldown := 1.5
@export_group("Performance")
@export_enum("Nhẹ", "Cân bằng", "Cao") var quality_level := 1

# Night 1 is hunted by the guard through the whole school.
var guard_night := false
var cement_night: Node
# Ngày 2, the school by day (scripts/day/school_day.gd).
var school_day: Node
# AI A of Night 1 (hunt_director.gd); its `hunter` is the guard himself.
var hunt: Node
# Night 1's four students (hunt_team.gd); null on other nights.
var team: Node
# Online co-op: "server" (AWS game server, headless sim) or "client" (own player + avatars).
var online_role := ""
var online_players: Array = []
var online_ctx: Dictionary = {}
var online_play: Node = null
# The old kiting loops (kiting_course.gd). No night builds them any more: always null.
var kiting: Node3D
# A longer breath on Night 1: running is how a chase is stretched out, not how it is won.
# About 22 s of sprinting (player.SPRINT_DRAIN), against 7 s on other nights: with the yards bare,
# breath is what carries a student to the next door or locker.
const HUNT_STAMINA := 420.0
var camera_flash: Node
var light_budget := 12
var local_lights: Array[OmniLight3D] = []
var flicker_lights: Array[OmniLight3D] = []
var light_clock := 0.0
var performance_label: Label
var show_performance := false
var overlay_rect: ColorRect
var overlay_mat: ShaderMaterial
var paused_by_user := false
var normal_environment: Environment
var light_defaults := {}
var hit_flash := 0.0
var interaction_label: Label
var notice_label: Label
var notice_time := 0.0
# Every room opens once the night has its key; the prologue opens rooms one story beat at a time.
var has_master_key := false
var threat_audio: AudioStreamPlayer
var threat := 0.0
var alarm := 0.0
var elapsed := 0.0
var map_panel: Control
var progression: Node3D
var journal: Node
var soundscape: Node
var help_panel: PanelContainer
var key_hints: Control
var survival: Node3D
var test_cheats: Node
var cheat_finish_button: Button
var death_panel: ColorRect
var death_text: Label
@onready var player: CharacterBody3D = $Player

func _build_city_backdrop() -> void:
	var city := Node3D.new()
	city.name = "CityBackdrop"
	add_child(city)
	CityBuilder.new().build(city, CityPlan.new(CityPlan.layout()))

func _ready() -> void:
	if online_role == "" and get_tree().has_meta("online_match"):
		var ctx = get_tree().get_meta("online_match")
		get_tree().remove_meta("online_match")
		if ctx is Dictionary:
			online_ctx = ctx
			online_role = "client"
	preload("res://scripts/campus_fixes.gd").apply(self)
	_build_ui()
	VisualUpgrade.apply(self)
	_prepare_environment()
	_build_city_backdrop()
	threat_audio = _loop_audio("ThreatHeartbeat", "res://assets/audio/threat_heartbeat.wav", -80)
	survival = preload("res://scripts/survival_director.gd").new()
	add_child(survival)
	survival.setup(self)
	soundscape = preload("res://scripts/soundscape.gd").new()
	add_child(soundscape)
	soundscape.setup(self)
	camera_flash = preload("res://scripts/camera_flash.gd").new()
	camera_flash.name = "CameraFlash"
	camera_flash.world = self
	add_child(camera_flash)
	journal = preload("res://scripts/case_journal.gd").new()
	journal.name = "CaseJournal"
	survival.add_child(journal)
	journal.setup(self)
	progression = preload("res://scripts/school_progression.gd").new()
	survival.add_child(progression)
	progression.setup(self)
	hunt = preload("res://scripts/hunt_director.gd").new()
	hunt.name = "HuntDirector"
	add_child(hunt)
	hunt.setup(self)
	test_cheats = preload("res://scripts/test_cheats.gd").new()
	test_cheats.name = "TestCheats"
	test_cheats.world = self
	add_child(test_cheats)
	var arg_bridge := preload("res://scripts/arg_bridge.gd").new()
	arg_bridge.name = "ArgBridge"
	arg_bridge.world = self
	add_child(arg_bridge)
	# Added before compact_hud so the inventory and gauges draw on top of the frame.
	var viewfinder := preload("res://scripts/camera_viewfinder.gd").new()
	viewfinder.name = "CameraViewfinder"
	viewfinder.world = self
	viewfinder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewfinder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewfinder.hide()
	get_node("HUD").get_child(0).add_child(viewfinder)
	var compact := preload("res://scripts/compact_hud.gd").new()
	compact.world = self
	compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compact.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_node("HUD").get_child(0).add_child(compact)
	key_hints = preload("res://scripts/key_hints.gd").new()
	key_hints.setup([["WASD", "Di chuyển"], ["Shift", "Chạy"], ["C", "Cúi"], ["Ctrl", "Đi êm"], ["Space", "Nhảy"], ["E", "Tương tác"], ["F", "Đèn pin"], ["G", "Phấn"], ["Q", "Bỏ đồ"], ["1–6", "Chọn đồ"], ["M", "Bản đồ"], ["J", "Nhật ký"], ["Esc", "Tạm dừng"], ["K", "Hiện/Ẩn khung phím"]])
	get_node("HUD").get_child(0).add_child(key_hints)
	for sign in find_children("HideSign", "Label3D", true, false):
		sign.hide()
	for child in $Atmosphere.get_children():
		if child is OmniLight3D:
			local_lights.append(child)
			if child.has_meta("flicker"):
				flicker_lights.append(child)
	var settings := ConfigFile.new()
	if settings.load("user://settings.cfg") == OK:
		quality_level = clampi(int(settings.get_value("graphics", "quality", quality_level)), 0, 2)
	set_quality(quality_level, false)
	Settings.track(normal_environment)
	player.damaged.connect(_on_damage)
	player.died.connect(_on_death)
	if online_role == "server":
		call_deferred("_begin_night_one_online")
	elif online_role == "client":
		call_deferred("_begin_night_one_online_client")
	elif get_tree().has_meta("night_one"):
		get_tree().remove_meta("next_survival_run")
		call_deferred("_begin_night_one")
	elif get_tree().has_meta("chapter_gate"):
		get_tree().remove_meta("chapter_gate")
		get_tree().remove_meta("next_survival_run")
		call_deferred("_begin_gate")
	elif get_tree().has_meta("chapter_corridor"):
		get_tree().remove_meta("next_survival_run")
		call_deferred("_begin_corridor")
	elif get_tree().has_meta("cement_night"):
		get_tree().remove_meta("next_survival_run")
		call_deferred("_begin_cement_night")
	elif get_tree().has_meta("school_day"):
		get_tree().remove_meta("next_survival_run")
		call_deferred("_begin_school_day")
	elif bool(get_tree().get_meta("next_survival_run", false)):
		get_tree().remove_meta("next_survival_run")
		survival.call_deferred("start_run")
	elif play_opening_on_launch and not OS.get_cmdline_args().has("--script"):
		# Script tools explicitly control their camera/mode; the menu or F6 plays Night 0.
		Progress.mark("night0")
		survival.call_deferred("start_run")

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	layer.layer = 10
	add_child(layer)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	performance_label = _label(ui, Vector2(1040, 124), 12, Color(0.65, 0.73, 0.73))
	performance_label.hide()
	interaction_label = _label(ui, Vector2(380, 608), 19, Color(0.88, 0.82, 0.65))
	interaction_label.size.x = 520
	interaction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_label = _label(ui, Vector2(30, 641), 15, Color(0.94, 0.74, 0.51))
	var crosshair := _label(ui, Vector2(635, 348), 18, Color(0.65, 0.71, 0.69, 0.7))
	crosshair.text = "·"
	death_panel = ColorRect.new()
	death_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_panel.color = Color(0.015, 0.02, 0.03, 0.88)
	death_panel.hide()
	ui.add_child(death_panel)
	death_text = _label(death_panel, Vector2(330, 270), 26, Color(0.82, 0.80, 0.74))
	death_text.text = "ĐÊM CHƯA HOÀN THÀNH\n\nR · Chơi lại"
	help_panel = PanelContainer.new()
	help_panel.position = Vector2(390, 130)
	help_panel.size = Vector2(500, 340)
	ui.add_child(help_panel)
	var help_text := Label.new()
	help_text.text = "TẠM DỪNG · Esc tiếp tục\n\nWASD đi · Shift chạy · Ctrl đi nhẹ · C cúi · Space nhảy\nE nhặt / mở / nấp · Space nín thở khi nấp\n1–6 / cuộn chuột chọn đồ · Chuột trái dùng\nQ thả đồ · F đèn pin · Giữ/thả G ném phấn để đánh lạc hướng\nMáy ảnh: chụp lại bằng chứng · 20% pin / ảnh\nJ sổ điều tra · M sơ đồ · F6 chất lượng · F7 FPS\nR chơi lại · N mở đầu\n\nLẻn vào trường, tìm bằng chứng, đừng để bác bảo vệ bắt.\nĐường hầm: Shift chạy · Space nhảy · Ctrl trượt khi lấy đà."
	help_text.add_theme_font_size_override("font_size", 18)
	var help_stack := VBoxContainer.new()
	help_panel.add_child(help_stack)
	help_stack.add_child(help_text)
	var cheat_hint := Label.new()
	cheat_hint.text = "H + P · TEST: bất tử, nhanh ×3"
	cheat_hint.add_theme_font_size_override("font_size", 14)
	help_stack.add_child(cheat_hint)
	cheat_finish_button = Button.new()
	cheat_finish_button.text = "TEST · Hoàn thành đêm, tới 06:00"
	cheat_finish_button.pressed.connect(func(): test_cheats.finish_night())
	help_stack.add_child(cheat_finish_button)
	help_panel.hide()
	map_panel = Control.new()
	map_panel.set_script(preload("res://scripts/campus_map.gd"))
	map_panel.size = Vector2(680, 590)
	map_panel.position = Vector2(300, 96)
	map_panel.set("player", player)
	map_panel.hide()
	ui.add_child(map_panel)

func _label(parent: Node, pos: Vector2, size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if survival.opening.playing or journal != null and journal.panel_visible() or progression != null and progression.panel_visible():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_N and online_role != "client":
			survival.start_run()
		if event.keycode == KEY_F6:
			set_quality((quality_level + 1) % 3)
		if event.keycode == KEY_F7:
			show_performance = not show_performance
			performance_label.visible = show_performance
		if event.keycode == KEY_R and online_role != "client":
			get_tree().set_meta("next_survival_run", survival.active)
			get_tree().reload_current_scene()
		if survival.finished:
			if survival.won and online_role != "client" and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
				if get_tree().has_meta("chapter_corridor"):
					get_tree().remove_meta("chapter_corridor")
				if get_tree().has_meta("night_one"):
					var hunter: Node = hunt.hunter
					Gear.finish_night(Gear.read(), player.inventory, hunter.confiscated if hunter != null else [])
				var after_night_one := get_tree().has_meta("night_one")
				get_tree().remove_meta("night_one")
				# Home to bed after Night 1: the meadow dream comes before the next morning.
				get_tree().change_scene_to_file("res://scenes/dream_meadow.tscn" if after_night_one else "res://scenes/town.tscn")
			return
		if event.keycode == KEY_M and not progression.controls_player():
			paused_by_user = false
			map_panel.visible = not map_panel.visible
			player.enabled = (not map_panel.visible or survival.active) and player.health > 0 and not survival.won
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if map_panel.visible else Input.MOUSE_MODE_CAPTURED
		# Escape with nothing open is left to GameShell's pause menu.
		if event.keycode == KEY_ESCAPE and map_panel.visible:
			get_viewport().set_input_as_handled()
			map_panel.hide()
			paused_by_user = false
			player.enabled = player.health > 0
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	if simulation_active():
		elapsed += delta
	var environmental_story: bool = survival.active and progression.stage <= progression.Stage.BASEMENT_DESCENT
	# The heartbeat follows the guard on your heels, not a meter.
	var nearest := 16.0
	var hunter: Node3D = hunt.hunter if hunt != null else null
	if simulation_active() and hunter != null and hunter.is_hunting() and hunter.target == player:
		nearest = player.global_position.distance_to(hunter.global_position)
	threat = move_toward(threat, 1.0 - minf(nearest, 16.0) / 16.0, delta * 1.2)
	threat_audio.volume_db = lerpf(-60, -9, threat)
	threat_audio.pitch_scale = 0.95 + threat * 0.55
	if threat > 0.01 and not threat_audio.playing:
		threat_audio.play()
	elif threat <= 0.01 and threat_audio.playing:
		threat_audio.stop()
	hit_flash = maxf(0, hit_flash - delta * 1.8)
	overlay_mat.set_shader_parameter("hit", hit_flash)
	overlay_mat.set_shader_parameter("danger", threat)
	overlay_mat.set_shader_parameter("panic", player.fear / 100)
	alarm = maxf(0, alarm - delta * 2)
	overlay_mat.set_shader_parameter("alarm", alarm)
	overlay_mat.set_shader_parameter("photo_flash", camera_flash.intensity)
	overlay_rect.visible = hit_flash > 0.001 or alarm > 0.001 or threat > 0.001 or player.fear > 1 or camera_flash.intensity > 0
	light_clock -= delta
	if light_clock <= 0.0:
		light_clock = 0.35
		_update_light_budget()
	if show_performance:
		performance_label.text = "%s · %s\n%d FPS\n%d lượt vẽ" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]
	var target: Node3D = player.get_interaction_target() if simulation_active() else null
	interaction_label.text = target.interaction_text() if target != null else ""
	notice_time = maxf(0, notice_time - delta)
	notice_label.visible = notice_time > 0 and not environmental_story and not journal.panel_visible() and not progression.panel_visible()
	interaction_label.visible = not journal.panel_visible() and not progression.panel_visible() and not map_panel.visible
	help_panel.visible = paused_by_user and not survival.opening.playing
	# The phone's camera app fills the right edge where the key list sits.
	key_hints.visible = not survival.opening.playing and not (school_day != null and school_day.ui_open()) and not (player.camera_is_phone and player.camera_aiming and player.held_visual.camera_raised())
	cheat_finish_button.visible = test_cheats.enabled and not survival.finished
	if player.is_hidden():
		interaction_label.text = "E · Ra ngoài"
	elif target != null and target.has_method("request_toggle"):
		interaction_label.text = "E · Cửa khóa" if target.is_locked() else ("E · Đóng cửa" if target.is_open else "E · Mở cửa")
	elif target != null and target.has_method("hide_position"):
		interaction_label.text = "E · Nấp"
	if kiting != null and not player.is_hidden() and not kiting.prompt().is_empty():
		interaction_label.text = kiting.prompt()
	# The rescue bar carries its own prompt.
	if team != null and not team.prompt().is_empty():
		interaction_label.text = ""
	if environmental_story and target != null and not player.is_hidden() and target.get("keep_interaction_text") != true:
		interaction_label.text = "E"
	for light in flicker_lights:
		if light.visible:
			light.light_energy = flicker_energy(light)

func flicker_energy(light: OmniLight3D) -> float:
	return 0.40 * campus_light_scale() * (0.70 + 0.30 * sin(elapsed * 7.0 + light.position.z))

func campus_light_scale() -> float:
	if progression != null and progression.power_surge: return 1.0
	return 0.16 if survival.active and survival.phase == survival.Phase.PREPARATION and not progression.briefing_complete else 1.0

func set_quality(level: int, persist := true) -> void:
	quality_level = clampi(level, 0, 2)
	light_budget = [8, 12, 24][quality_level]
	get_viewport().scaling_3d_scale = [0.75, 1.0, 1.0][quality_level]
	get_viewport().positional_shadow_atlas_size = [0, 1024, 2048][quality_level]
	player.flashlight.shadow_enabled = quality_level > 0
	$Atmosphere/Moonlight.shadow_enabled = quality_level > 0
	$Atmosphere/Moonlight.directional_shadow_max_distance = [40.0, 65.0, 110.0][quality_level]
	VisualUpgrade.set_quality(normal_environment, quality_level)
	_update_light_budget()
	if persist:
		Settings.write("quality", quality_level)

func _update_light_budget() -> void:
	if progression != null and progression.blackout:
		for lamp in local_lights: lamp.hide()
		return
	var position_seen := player.global_position
	local_lights.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
		return a.global_position.distance_squared_to(position_seen) < b.global_position.distance_squared_to(position_seen))
	for index in range(local_lights.size()):
		local_lights[index].visible = index < light_budget
		local_lights[index].light_energy = light_defaults[local_lights[index]][1] * campus_light_scale()

# Night 0's tunnel, reached straight from the chapter menu.
func _begin_corridor() -> void:
	survival.start_run(false)
	survival.begin_midnight()
	progression.begin_first_chase()

# Test entry (-- --chapter gate): Night 0 from the guard's shout at the chained gate, torch in hand.
func _begin_gate() -> void:
	survival.start_run(false)
	player.global_position = Vector3(1.0, 0.05, 63.0)
	player.rotation.y = 0.0
	progression.escape.take_desk_torch()
	progression.begin_escape()

# Night 1, reached through the school gate after the free day (cement_night.gd).
func _begin_cement_night() -> void:
	Progress.mark("night1")
	survival.start_run(false)
	cement_night = preload("res://scripts/cement/cement_night.gd").new()
	add_child(cement_night)
	cement_night.setup(self)

func _begin_school_day() -> void:
	Progress.mark("day2")
	survival.start_run(false)
	school_day = preload("res://scripts/day/school_day.gd").new()
	add_child(school_day)
	school_day.setup(self)

func _night_one_scene_setup() -> void:
	guard_night = true
	# The yards are the ordinary ones, with nothing to run rings round. The guard's map is the finer
	# one baked for this night (tools/bake_hunt_navigation.gd).
	var course := preload("res://scripts/kiting_course.gd")
	if ResourceLoader.exists(course.NAVIGATION):
		NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, course.NAV_CELL)
		NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, course.NAV_CELL_HEIGHT)
		$Navigation.navigation_mesh = load(course.NAVIGATION)
	survival.start_run(false)
	progression.begin_night_one()

# The earlier Night 1: four students hunted until 06:00. No longer reached in the game, only by
# the tools that set the night_one meta; its hunter is to be reused in the merged night.
func _begin_night_one() -> void:
	Progress.mark("night1")
	_night_one_scene_setup()
	var gear := Gear.read()
	player.inventory.assign(Gear.loadout(gear))
	player.select_item("torch")
	player.stamina_care = 1.0 - Gear.BOOST_CARE * gear.boosts
	player.max_stamina = HUNT_STAMINA
	player.stamina = HUNT_STAMINA
	team = preload("res://scripts/hunt_team.gd").new()
	add_child(team)
	team.setup(self)
	hunt.hunting_night = true
	notify("Cả nhóm trụ tới 06:00 · Bị bắt thì chờ đồng đội cứu")

# The navigation map is synced on a physics tick after the mesh is assigned; spawning a puppet
# or the guard before that returns the origin for every nav query and puts the guard on top of a
# fresh player. Wait for the first sync before setting the team up.
func _wait_navigation_ready() -> void:
	var map: RID = get_world_3d().navigation_map
	var probe := Vector3(12.0, 0.05, 75.2)
	for i in range(240):
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			continue
		var got := NavigationServer3D.map_get_closest_point(map, probe)
		if got != Vector3.ZERO and got.distance_to(probe) < 4.0:
			await get_tree().physics_frame
			return

# Dedicated server: the real school runs headless; each connected player is a puppet.
func _begin_night_one_online() -> void:
	_night_one_scene_setup()
	await _wait_navigation_ready()
	player.max_stamina = HUNT_STAMINA
	player.stamina = HUNT_STAMINA
	team = preload("res://scripts/hunt_team.gd").new()
	add_child(team)
	team.setup_online_server(self, online_players)
	hunt.hunting_night = true

# Game client: own player with normal controls, avatars + guard driven by server snapshots.
func _begin_night_one_online_client() -> void:
	_night_one_scene_setup()
	await _wait_navigation_ready()
	var gear := Gear.read()
	player.inventory.assign(Gear.loadout(gear))
	player.select_item("torch")
	player.stamina_care = 1.0 - Gear.BOOST_CARE * gear.boosts
	player.max_stamina = HUNT_STAMINA
	player.stamina = HUNT_STAMINA
	survival.online_client = true
	team = preload("res://scripts/hunt_team.gd").new()
	add_child(team)
	team.setup_online_client(self, online_ctx.get("members", []), int(online_ctx.get("you", multiplayer.get_unique_id())))
	hunt.hunting_night = true
	if not hunt.started and hunt._ready_to_hunt():
		hunt.start()
	hunt.set_physics_process(false)
	if hunt.hunter != null:
		hunt.hunter.set_physics_process(false)
		hunt.hunter.set_process(false)
		hunt.hunter.set_process_unhandled_input(false)
	online_play = preload("res://scripts/net/online_play.gd").new()
	online_play.name = "OnlinePlay"
	online_play.world = self
	online_play.ctx = online_ctx
	add_child(online_play)
	notify("Chơi mạng · %d người · Trụ tới 06:00" % team.members.size())

func simulation_active() -> bool:
	return (progression == null or not progression.narrative_paused()) and player.enabled and player.health > 0 and (not map_panel.visible or survival != null and survival.active) and not paused_by_user and (survival == null or not survival.opening.playing and not survival.finished)

# Whether the night's hunter, fear and decoys are in play.
func night_hunt() -> bool:
	return guard_night

func emit_noise(position_heard: Vector3, radius: float, source: String) -> void:
	if online_play != null:
		online_play.net_noise(position_heard, radius, source)
	# The prologue's guard listens through the story; Night 1's through the hunt director.
	if progression != null and simulation_active():
		progression.hear_noise(position_heard, radius, source)
	if not simulation_active() or not night_hunt():
		return
	if hunt != null and hunt.hunter != null:
		hunt.hunter.hear(position_heard, radius, source)

func notify(message: String) -> void:
	notice_label.text = message.left(85)
	notice_time = 2.5

func collect_master_key() -> void:
	has_master_key = true

func _loop_audio(label: String, path: String, volume: float) -> AudioStreamPlayer:
	var sound := AudioStreamPlayer.new()
	sound.name = label
	var stream: AudioStreamWAV = load(path).duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 2
	sound.stream = stream
	sound.volume_db = volume
	add_child(sound)
	return sound

func _prepare_environment() -> void:
	normal_environment = $Atmosphere/MoonlitEnvironment.environment.duplicate(true)
	$Atmosphere/MoonlitEnvironment.environment = normal_environment
	for light in $Atmosphere.get_children():
		if light is Light3D:
			light_defaults[light] = [light.light_color, light.light_energy]
	var layer := CanvasLayer.new()
	layer.name = "ScreenOverlay"
	layer.layer = 5
	add_child(layer)
	var overlay := ColorRect.new()
	overlay_rect = overlay
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_mat = ShaderMaterial.new()
	overlay_mat.shader = preload("res://assets/materials/screen_overlay.gdshader")
	overlay.material = overlay_mat
	layer.add_child(overlay)

# The guard's patrol loop on Night 1.
func campus_patrol_route(variant: int) -> Array[Vector3]:
	# Shared circulation rather than room entrances or a timed two-point shuttle. Every circuit
	# covers A, B, the service yard and both upper floors.
	var route: Array[Vector3] = [
		Vector3(8, 0, 48), Vector3(23.5, 0, 48), Vector3(23.5, 0, 14),
		Vector3(12, 0, 7.5), Vector3(1.5, 0, -18), Vector3(18, 0, -40.5),
		Vector3(-18, 0, -40.5), Vector3(-37, 0, -40.5), Vector3(-45, 0, -44),
		Vector3(-39.5, 0, -16), Vector3(-18, 0, 7.5), Vector3(-23.5, 0, 48),
		Vector3(-23.5, 3.9, 14), Vector3(12, 3.9, 7.5), Vector3(39.5, 3.9, -16),
		Vector3(18, 3.9, -40.5), Vector3(-18, 3.9, -40.5), Vector3(-18, 3.9, 7.5),
		Vector3(-23.5, 7.8, 14), Vector3(-39.5, 7.8, -16), Vector3(-18, 7.8, -40.5),
		Vector3(18, 7.8, -40.5), Vector3(1.5, 7.8, -18), Vector3(12, 7.8, 7.5),
		Vector3(18, 7.8, 7.5), Vector3(23.5, 7.8, 48), Vector3(-23.5, 0, 14)]
	if posmod(variant, 2) == 1:
		route.reverse()
	return route

func _on_damage(_amount: float) -> void:
	hit_flash = 1.0
	soundscape.cue("hurt", -12)

func _on_death() -> void:
	camera_flash.clear_light()
	journal.close()
	progression.close()
	death_text.text = "ĐÊM CHƯA HOÀN THÀNH\n\nR · Chơi lại"
	map_panel.hide()
	death_panel.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
