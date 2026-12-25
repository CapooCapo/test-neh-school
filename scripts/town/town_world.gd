extends Node3D
# Day time: the neighbourhood around Peter's home, ridden between nights at the school.
const Skins := preload("res://scripts/online/skins.gd")
const Plan := preload("res://scripts/town/town_plan.gd")
const Builder := preload("res://scripts/town/town_builder.gd")
const RoadGraph := preload("res://scripts/town/road_graph.gd")
const INTERACT_ON_FOOT := 2.8
const INTERACT_ON_BIKE := 6.0
const DAY_START := 7 * 60
const DAY_END := 22 * 60
# The clock barely moves on its own: a day is spent on what the player chooses to do.
const REAL_SECONDS_PER_MINUTE := 30.0
var plan: RefCounted
var road_graph: RefCounted
var builder: RefCounted
var sky: Node3D
var player: CharacterBody3D
var traffic: Node3D
var hud: Control
var story: Node
var interactions: Array = []
var diners: Node                # people at the street's tables (town_diners.gd)
# The quest line the compass, the goal line, the paper map and the docked phone follow: "story", "job"
# (the courier work) or "nav" (a place picked on the phone's map).
var tracked := "story"
var nav := {}                 # {node, label, position} of the place being guided to
var guide: Node
var bar: Node                 # the bartender job (bartender_job.gd)
var _seen_lines := {}
var _route_clock := 0.0
var current: Dictionary = {}
var last_street := -1
var street_audio: AudioStreamPlayer
var ending := false
var minutes := DAY_START
var life: Node
var idle_clock := 0.0
var click_sound: AudioStreamPlayer
var phone: Control
var job: Node
# Ngày 2's morning: from home to the school gate (scripts/day/school_morning.gd).
var school_morning: Node
# The evening after a school day: work, rumours, then the night or bed (scripts/day/school_evening.gd).
var school_evening: Node
var shuttle: Node3D
var job_events: Node

func _ready() -> void:
	sky = preload("res://scripts/town/town_sky.gd").new()
	add_child(sky)
	plan = Plan.new($Layout.definitions())
	road_graph = RoadGraph.new(plan)
	builder = Builder.new()
	# Mười Gió's porch must be known before the street is built, so its gate is left out.
	preload("res://scripts/town/muoi_gio.gd").reserve(plan)
	builder.build(self, plan)
	# The prologue only rides through the streets on the bus; the day's systems stay off.
	if get_tree().has_meta("prologue"):
		var arrival: Node3D = preload("res://scripts/town/town_arrival.gd").new()
		add_child(arrival)
		arrival.setup(self)
		return
	var layer := CanvasLayer.new()
	add_child(layer)
	# Added before the HUD so the paper map covers it.
	var key_hints := preload("res://scripts/key_hints.gd").new()
	layer.add_child(key_hints)
	key_hints.setup([["WASD", "Di chuyển / lái xe"], ["Shift", "Chạy"], ["E", "Tương tác"], ["F", "Lên / xuống xe"], ["Space", "Phanh"], ["H", "Bấm còi"], ["V", "Đổi góc nhìn"], ["M", "Bản đồ"], ["Esc", "Tạm dừng"], ["K", "Hiện/Ẩn khung phím"]])
	hud = preload("res://scripts/town/town_hud.gd").new()
	layer.add_child(hud)
	hud.setup(self)
	# The same phone as at home: Tab lifts it, and the navigation app lives on it.
	phone = preload("res://scripts/home/home_phone.gd").new()
	layer.add_child(phone)
	phone.date_text = "Thứ Bảy, 15 tháng 11"
	phone.dismiss_requested.connect(toggle_phone)
	var maps: Control = preload("res://scripts/home/phone/phone_maps.gd").new()
	phone.install_maps(maps)
	maps.build(self)
	var call: Control = preload("res://scripts/home/phone/phone_call.gd").new()
	phone.install_app("phone", call)
	call.build()
	var culi: Control = preload("res://scripts/home/phone/phone_jobs.gd").new()
	phone.install_app("culi", culi)
	culi.build()
	_spawn_player()
	traffic = preload("res://scripts/town/town_traffic.gd").new()
	add_child(traffic)
	traffic.setup(plan, player, builder.scooter_mesh)
	life = preload("res://scripts/town/town_life.gd").new()
	add_child(life)
	life.setup(self)
	traffic.life = life
	diners = preload("res://scripts/town/town_diners.gd").new()
	diners.name = "Diners"
	add_child(diners)
	diners.setup(self)
	guide = preload("res://scripts/town/route_guide.gd").new()
	guide.name = "RouteGuide"
	add_child(guide)
	guide.setup(self)
	story = preload("res://scripts/town/town_story.gd").new()
	add_child(story)
	story.setup(self)
	job = preload("res://scripts/town/ship_job.gd").new()
	add_child(job)
	job.setup(self)
	bar = preload("res://scripts/town/bartender_job.gd").new()
	add_child(bar)
	bar.setup(self)
	phone.maps.order_chosen.connect(job.select)
	phone.maps.destination_picked.connect(set_nav)
	phone.maps.guidance_stopped.connect(clear_nav)
	click_sound = AudioStreamPlayer.new()
	click_sound.stream = load("res://assets/audio/door_bang.wav")
	click_sound.volume_db = -26
	click_sound.pitch_scale = 3.0
	add_child(click_sound)
	var bridge := preload("res://scripts/arg_bridge.gd").new()
	bridge.name = "ArgBridge"
	bridge.world = self
	add_child(bridge)
	street_audio = AudioStreamPlayer.new()
	var bed: AudioStreamWAV = load("res://assets/audio/town_street.wav").duplicate()
	bed.loop_mode = AudioStreamWAV.LOOP_FORWARD
	bed.loop_end = bed.data.size() / 2
	street_audio.stream = bed
	street_audio.volume_db = -14
	add_child(street_audio)
	street_audio.play()
	# Side jobs and hidden leads after a shift of part-time work (job_events.gd).
	job_events = preload("res://scripts/town/job_events.gd").new()
	add_child(job_events)
	job_events.setup(self)
	# The school shuttle between the NEH gate and Hẻm 31 (town_shuttle.gd).
	shuttle = preload("res://scripts/town/town_shuttle.gd").new()
	add_child(shuttle)
	shuttle.setup(self)
	if get_tree().has_meta("school_day"):
		preload("res://scripts/game_progress.gd").mark("day2")
		school_morning = preload("res://scripts/day/school_morning.gd").new()
		add_child(school_morning)
		school_morning.setup(self)
		sky.apply(phase_for(minutes))
	elif get_tree().has_meta("school_evening"):
		preload("res://scripts/game_progress.gd").mark("day2")
		school_evening = preload("res://scripts/day/school_evening.gd").new()
		add_child(school_evening)
		school_evening.setup(self)
		sky.apply(phase_for(minutes))
	else:
		_resume_day()
	_opening()

func _spawn_player() -> void:
	var lot: Dictionary = plan.place_lot("home")
	var door: Vector2 = lot.front - lot.normal * 0.5
	player = preload("res://scripts/town/town_player.gd").new()
	player.world = self
	add_child(player)
	player.global_position = Vector3(door.x, 0, door.y)
	# Faces down the alley with the scooter at hand, so the first minute is already riding.
	var tangent := Vector2(-lot.normal.y, lot.normal.x)
	player.look_yaw = atan2(-tangent.x, -tangent.y)
	player.heading = player.look_yaw
	var holder := Node3D.new()
	holder.name = "Scooter"
	add_child(holder)
	var body := MultiMeshInstance3D.new()
	var single := MultiMesh.new()
	single.transform_format = MultiMesh.TRANSFORM_3D
	single.use_colors = true
	single.mesh = builder.scooter_mesh
	single.instance_count = 1
	single.set_instance_transform(0, Transform3D.IDENTITY)
	single.set_instance_color(0, Color(0.46, 0.08, 0.08))
	body.multimesh = single
	holder.add_child(body)
	var spot: Vector2 = door + tangent * 2.0
	holder.global_position = Vector3(spot.x, 0, spot.y)
	holder.rotation.y = player.heading
	player.bike = holder
	_seat_rider()

# Peter on the scooter, seen from behind while riding: dressed in the skin last worn (skins.gd,
# from the wardrobe, NEH Store or the online shop); without one, his everyday look.
const RIDER_LOOK := "Male_Adult_06"
var rider_skin := ""
func _seat_rider() -> void:
	var was: Node3D = player.rider
	rider_skin = Skins.worn()
	var rider: Node3D = preload("res://scripts/town/town_person.gd").new()
	rider.look = RIDER_LOOK if rider_skin == Skins.DEFAULT_SKIN else Skins.look(rider_skin)
	rider.motion = "sit"
	rider.position = Vector3(0, 0.46, 0.2)
	rider.rotation.y = PI
	rider.visible = was.visible if was != null else false
	player.bike.add_child(rider)
	rider.hold_handlebars()
	player.rider = rider
	if was != null:
		was.queue_free()

# An entry with `priority` is chosen over every other one in reach, however close those are; one marked
# `urgent` (a parcel's recipient) wins even over those, so it never loses to the shop's owner beside it.
func add_interaction(at: Vector3, label: String, action: Callable, priority := false) -> void:
	interactions.append({"position": at, "label": label, "action": action, "priority": priority})

func interact() -> void:
	if not current.is_empty() and story != null and not story.talking_now():
		player.velocity = Vector3.ZERO
		if player.riding():
			player.speed = 0.0
		current.action.call()

func _resume_day() -> void:
	preload("res://scripts/game_progress.gd").mark("town")
	minutes = mini(story.gear.minutes, DAY_END - 60)
	sky.apply(phase_for(minutes))

func _opening() -> void:
	hud.banner.text = "Khu phố Bến Trầu · " + clock_text()
	if school_morning != null:
		# Ngày 2 begins in the dark at 06:30, then the phone (school_morning.gd woke).
		hud.banner.text = "NGÀY %d\n%s" % [int(story.gear.get("school_day", 2)), clock_text()]
	await get_tree().create_timer(1.8).timeout
	var tween := create_tween()
	tween.tween_property(hud.fade, "modulate:a", 0.0, 1.2)
	tween.parallel().tween_property(hud.banner, "modulate:a", 0.0, 1.0)
	await tween.finished
	hud.banner.text = ""
	hud.banner.modulate.a = 1.0
	if school_morning != null:
		school_morning.woke()
	elif school_evening != null:
		hud.show_hint(school_evening.hint(), 6.0)
	else:
		hud.hint_once("Tới cổng trường bất cứ lúc nào để bắt đầu đêm · Tab: điện thoại")

# The gate is the only way into the night, whenever the player feels ready.
func enter_night() -> void:
	if school_evening != null:
		school_evening.day_over()
		return
	ending = true
	job.abort()
	bar.abort()
	clear_nav()
	phone.lower()
	player.enabled = false
	hud.banner.modulate.a = 0.0
	hud.banner.text = "22:30\nTRƯỜNG NEH"
	var tween := create_tween()
	tween.tween_property(hud.fade, "modulate:a", 1.0, 1.0)
	tween.parallel().tween_property(hud.banner, "modulate:a", 1.0, 1.0)
	await tween.finished
	await get_tree().create_timer(1.2).timeout
	get_tree().set_meta("cement_night", true)
	get_tree().change_scene_to_file("res://scenes/school_runtime.tscn")

# A shift of part-time work is over: now and then something overheard about the principal or the
# school's past (data/school_day.json "rumors", each heard once).
const RUMOR_CHANCE := 0.5
func job_done(kind: String) -> void:
	var gear: Dictionary = story.gear
	# The Ngày 2 flow's flags (day_state.gd): a shift done counts on the evening's tally.
	var flags: Dictionary = gear.get("flags", {})
	flags["delivery_completed" if kind == "ship" else "bartending_completed"] = true
	gear.flags = flags
	var line := ""
	if randf() < RUMOR_CHANCE or gear.get("rumors", []).is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/school_day.json"))
		var heard: Array = gear.get("rumors", [])
		for entry in (parsed.rumors if parsed is Dictionary else []):
			if entry.where == "job" and not heard.has(entry.id):
				heard.append(entry.id)
				gear.rumors = heard
				line = "Nghe lỏm: " + entry.text
				break
	story.pay(0)
	if line != "":
		hud.show_hint(line, 9.0)
	if job_events != null:
		job_events.offer(kind)

func clock_text() -> String:
	return "%02d:%02d" % [minutes / 60, minutes % 60]

func phase_for(time: int) -> int:
	return 0 if time < 11 * 60 else (1 if time < 15 * 60 else (2 if time < 18 * 60 else 3))

func spend(amount: int) -> void:
	minutes = mini(minutes + amount, DAY_END)
	# The school morning is its own day: Day 1's saved clock stays as it was.
	if amount > 0 and school_morning == null and school_evening == null:
		story.gear.minutes = minutes
		story.pay(0)
	sky.apply(phase_for(minutes))
	if minutes >= DAY_END and not ending and not story.talking_now():
		enter_night()

# Tab: take the phone out or put it away. Nobody reads a phone at full throttle.
# The phone lies small in the corner with its map while there is a way to follow (home_phone.gd dock).
func wants_dock() -> bool:
	return guide.active() and player.enabled and not hud.map_open and not ending and not story.talking_now()

func toggle_phone() -> void:
	if ending or story.talking_now():
		return
	if not phone.is_open() and player.riding() and absf(player.speed) > 1.0:
		hud.show_hint("Dừng xe lại rồi hãy xem điện thoại.", 3.0)
		return
	phone.toggle()
	var open: bool = phone.is_open()
	player.enabled = not open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func street_click() -> void:
	click_sound.play()

func on_hub_message(message: Dictionary) -> void:
	story.on_hub_message(message)

func hub_state() -> Dictionary:
	return {"evidence": [], "stage": "DAY_FREE"}

func _unhandled_input(event: InputEvent) -> void:
	if story == null:
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		if event is InputEventMouseButton and event.pressed and not ending and not story.talking_now() and not phone.is_open() and not bar.at_table():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	match event.keycode:
		KEY_M:
			if not ending and not story.talking_now():
				hud.map_open = not hud.map_open
		KEY_TAB:
			toggle_phone()
		KEY_T:
			if not ending and not story.talking_now() and not phone.is_open():
				cycle_quest()
		KEY_ESCAPE:
			if phone.is_open():
				toggle_phone()
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	if story == null or player == null:
		return
	# A skin put on meanwhile (NEH Store in Cú Đêm): the rider changes clothes.
	if player.rider != null and Skins.worn() != rider_skin:
		_seat_rider()
	phone.dock(wants_dock())
	if ending:
		return
	if player.enabled and player.velocity.length() > 0.1:
		idle_clock += delta
		if idle_clock >= job.seconds_per_minute():
			idle_clock = 0.0
			spend(1)
	var lines := quest_lines()
	var at := 0
	for i in range(lines.size()):
		if lines[i].id == tracked:
			at = i
	var line: Dictionary = lines[at]
	var goal: Dictionary = line.goal
	hud.goal.text = goal.text if lines.size() < 2 else "%s · T: đổi sang %s\n%s" % [line.title, lines[(at + 1) % lines.size()].title, goal.text]
	_tick_route(delta)
	phone.clock_label.text = clock_text()
	hud.clock.text = "%s · %s · %d$" % [sky.PHASES[sky.phase].title, clock_text(), story.gear.money]
	hud.targets = [{"position": goal.position, "label": "", "color": Color(1.0, 0.82, 0.24), "distance": true}]
	if not player.riding() and player.global_position.distance_to(player.bike.global_position) > 12.0:
		hud.targets.append({"position": player.bike.global_position, "label": "Xe", "color": Color(0.70, 0.86, 1.0), "low": true})
	_pick_interaction()
	_street_name()

# Every quest line the player has going: the story always, the courier job once it has a goal (an
# appointment, an accepted offer or a shift), and a place picked on the phone's map. A line that appears
# is followed at once; T moves on to the next, and a line that ends hands back to the story.
func quest_lines() -> Array:
	var lines: Array = [{"id": "story", "title": "Cốt truyện", "goal": story.objective()}]
	if job.wants_goal():
		lines.append({"id": "job", "title": "Giao hàng", "goal": job.objective()})
	if bar.wants_goal():
		lines.append({"id": "bar", "title": "Pha chế", "goal": bar.objective()})
	if job_events != null and job_events.wants_goal():
		lines.append({"id": "side", "title": "Việc phụ", "goal": job_events.objective()})
	if not nav.is_empty():
		lines.append({"id": "nav", "title": "Dẫn đường", "goal": {"text": "Tới %s" % nav.label, "position": nav.position}})
	var present := {}
	for line in lines:
		present[line.id] = true
		if line.id != "story" and not _seen_lines.has(line.id):
			tracked = line.id
	_seen_lines = present
	if not present.has(tracked):
		tracked = "story"
	return lines

func cycle_quest() -> void:
	var lines := quest_lines()
	if lines.size() < 2:
		return
	var at := 0
	for i in range(lines.size()):
		if lines[i].id == tracked:
			at = i
	var next: Dictionary = lines[(at + 1) % lines.size()]
	tracked = next.id
	hud.show_hint("Đang theo: %s" % next.title, 3.0)

# Guide the player to a place chosen on the phone's map.
func set_nav(node: int, label: String) -> void:
	var at: Vector2 = road_graph.positions[node]
	nav = {"node": node, "label": label, "position": Vector3(at.x, plan.ground(at), at.y)}
	_route_clock = 0.0
	phone.maps.set_guiding(true)
	quest_lines()
	hud.show_hint("Dẫn đường tới %s · T đổi tuyến" % label, 5.0)

func clear_nav() -> void:
	if nav.is_empty():
		return
	nav = {}
	phone.maps.set_guiding(false)
	quest_lines()
	if tracked != "job":
		guide.clear()

# Keeps the route of the followed line fresh; the courier job tends its own.
func _tick_route(delta: float) -> void:
	_route_clock -= delta
	if _route_clock > 0.0:
		return
	_route_clock = 0.4
	if tracked == "nav" and not nav.is_empty():
		guide.follow(nav.node, nav.label)
		if guide.arrived:
			var label: String = nav.label
			clear_nav()
			hud.show_hint("Đã tới %s" % label, 4.0)
	elif tracked == "bar":
		guide.follow(road_graph.place_node("cafe"), bar.SHORT)
	elif tracked == "story":
		guide.clear()

func tracks_job() -> bool:
	quest_lines()
	return tracked == "job"

func _rank(entry: Dictionary) -> int:
	if entry.is_empty():
		return -1
	return 2 if entry.get("urgent", false) else (1 if entry.get("priority", false) else 0)

func _pick_interaction() -> void:
	var reach: float = INTERACT_ON_BIKE if player.riding() else INTERACT_ON_FOOT
	var best := reach
	current = {}
	if player.enabled:
		for entry in interactions:
			var distance: float = Vector2(entry.position.x - player.global_position.x, entry.position.z - player.global_position.z).length()
			var outranks: bool = _rank(entry) > _rank(current)
			if distance < reach and (outranks or (distance < best and _rank(entry) == _rank(current))):
				best = distance
				current = entry
	var text := ""
	if not current.is_empty() and not story.talking_now():
		text = "E · %s" % current.label
	elif player.can_mount():
		text = "F · Lên xe"
	hud.prompt.text = text

func _street_name() -> void:
	var near: Dictionary = plan.nearest(Vector2(player.global_position.x, player.global_position.z))
	if near.is_empty() or near.distance > plan.roads[near.road].width * 0.5 + 1.0:
		return
	if near.road != last_street:
		last_street = near.road
		hud.announce_street(plan.roads[near.road].name)
