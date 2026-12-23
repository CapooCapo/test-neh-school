extends Node
# Night 2's security cameras and the room they are watched from.
# - Nine cameras (security_camera.gd), one for each screen in the camera room: the halls, two
#   classrooms, both ends of the principal's corridor and his office. The red
#   light each one throws is what it sees. Seen while someone is watching the screens, the camera
#   guard radios the patrolling guard, who runs to the spot.
# - The camera room is A-106, at the end of block A's west hall, ground floor (made over at
#   runtime; the map is untouched). A second guard sits at the screens with his back to the door.
#   Behind him, his tea table of empty beer cans and late-night snacks between two sofas, and the
#   steel lockers to hide in.
# - One at a time, for a while: the cable in the box by each camera (camera_cables.gd).
# - Two ways to blind them all:
#   1. the main switch in the equipment store (room 990): the whole school goes dark and both guards
#      leave their places for it, the watcher to mend it, the other to look round. The power is back
#      once he has mended it, later still if the fuse was taken. He locks the box after CUTS_MAX;
#   2. the server rack beside his desk, hacked (hold E) or smashed with the axe: for good. He sits
#      too close to it, so first he has to be drawn away: a can or chalk thrown somewhere he will
#      hear it land.
#   Either way he swears at the system ("Chết tiệt cái hệ thống ngu ngốc!").
const SecurityCamera := preload("res://scripts/cement/security_camera.gd")
const Item := preload("res://scripts/cement/cement_item.gd")
const HidingSpot := preload("res://scripts/hiding_spot.gd")
const Guard := preload("res://scripts/security_guard.gd")
const CementGuardScript := preload("res://scripts/cement/cement_guard.gd")
const Cables := preload("res://scripts/cement/camera_cables.gd")
const SecurityRoom := preload("res://scripts/cement/security_room.gd")
# A player's noise this loud (running, landing, a vault) gets him out of his chair to look.
const LOUD := 10.0
# His side of the school: the west wing on the ground floor, the library.
const WING := Rect2(-38.0, 8.0, 16.0, 48.0)
# Cameras hang this far above their floor.
const CAM_HEIGHT := 2.75
const F1 := 0.05
const WATCHER := "Bảo vệ trực camera"
const CURSE := "Chết tiệt cái hệ thống ngu ngốc!"
# The camera room, A-106: x -38..-25, z 32..56, its door on the hall at (-25, 49).
const ROOM := Rect2(-38, 32, 13, 24)
const ROOM_NUMBER := 106
const ROOM_TITLE := "PHÒNG BẢO VỆ"
# His seat at the teacher's desk, facing the screens on the north wall.
const SEAT := Vector3(-30.6, F1, 48.85)
const SCREENS := Vector3(-30.6, 1.3, 47.15)
# The sitting clip keeps the hips at standing height (the clips lose their root motion); lowered
# this much the seat of his trousers is on the chair and his feet on the floor.
const SIT_DROP := 0.4
const RACK := Vector3(-32.3, F1, 47.5)
const TEA_TABLE := Vector3(-31.3, F1, 52.75)
const TEA_TOP := 0.45
const SOFA_GAP := 1.45
# Steel lockers on the south wall, each one big enough to stand in.
const LOCKERS := [Vector3(-28.6, F1, 55.45), Vector3(-27.6, F1, 55.45), Vector3(-26.6, F1, 55.45)]
const BREAKER := Vector3(-42.6, 1.45, -58.84)
# The main switch: where he stands to mend it, the store's door on the way, the real seconds it takes
# him with the fuse in place and without, and how often it can be cut in one night.
const REPAIR_STAND := Vector3(-42.6, F1, -57.9)
const STORE_DOOR := Vector3(-45.0, F1, -45.5)
const STORE_NUMBER := 990
const REPAIR_SECONDS := 15.0
const REPAIR_NO_FUSE_SECONDS := 45.0
const CUTS_MAX := 2
# The glow of the ceiling tubes and garden lamps (tools/build_map.gd), by which their glass is found
# in the runtime scene.
const LAMP_GLOWS := [Color(0.6, 0.82, 0.78), Color(0.91, 0.59, 0.26)]
# Should he never get there, the power comes back by itself.
const OUTAGE_LIMIT := 180.0
# Where the patrolling guard looks round meanwhile.
const STORE_LOOKS := [Vector3(-47.0, F1, -44.4), Vector3(-42.6, F1, -53.0)]
const HACK_SECONDS := 5.0
const SMASH_HITS := 3
# Seconds a camera must have someone before it counts, and between two calls on the radio.
const SEEN_SECONDS := 0.5
const ALERT_GAP := 12.0
# How long he stands looking round where the noise was before he goes back to his seat.
const LOOK_SECONDS := 9.0
const STAND_SECONDS := 2.0
const CAN_NOISE := 22.0
const CAMERAS := [
	{"label": "CAM 01", "place": "hành lang tầng 1 khu A", "at": Vector3(-9.0, 2.75, 7.5), "yaw": PI / 2, "pitch": -0.3, "pan": 0.45, "period": 10.0, "reach": 16.0, "phase": 0.0},
	{"label": "CAM 02", "place": "hành lang khu A phía tây", "at": Vector3(-23.5, 2.75, 10.5), "yaw": PI, "pitch": -0.28, "pan": 0.35, "period": 8.0, "reach": 17.0, "phase": 0.3},
	{"label": "CAM 03", "place": "lớp A-102", "at": Vector3(-7.85, 2.8, 5.55), "yaw": 0.4, "pitch": -0.3, "pan": 0.4, "period": 11.0, "reach": 17.0, "phase": 0.6},
	{"label": "CAM 04", "place": "hành lang nối khu A và khu B", "at": Vector3(1.5, 2.75, -5.0), "yaw": 0.0, "pitch": -0.24, "pan": 0.3, "period": 9.0, "reach": 18.0, "phase": 0.15},
	{"label": "CAM 05", "place": "hành lang tầng 1 khu B", "at": Vector3(-8.0, 2.75, -40.5), "yaw": PI / 2, "pitch": -0.3, "pan": 0.38, "period": 10.0, "reach": 16.0, "phase": 0.45},
	{"label": "CAM 06", "place": "phòng hiệu trưởng", "at": Vector3(-10.4, 2.8, -38.62), "yaw": 2.44, "pitch": -0.24, "pan": 0.3, "period": 12.0, "reach": 18.0, "half": 24.0, "phase": 0.8},
	{"label": "CAM 07", "place": "lớp A-103", "at": Vector3(7.85, 2.8, 5.55), "yaw": -0.4, "pitch": -0.3, "pan": 0.4, "period": 11.0, "reach": 17.0, "phase": 0.1},
	{"label": "CAM 08", "place": "hành lang khu A phía đông", "at": Vector3(23.5, 2.75, 10.5), "yaw": PI, "pitch": -0.28, "pan": 0.35, "period": 8.0, "reach": 17.0, "phase": 0.7},
	{"label": "CAM 09", "place": "hành lang khu B phía tây", "at": Vector3(-30.5, 2.75, -40.5), "yaw": -PI / 2, "pitch": -0.3, "pan": 0.38, "period": 10.0, "reach": 16.0, "phase": 0.25},
]
# Empty cans lying about: his three on the snack table, and a few left in classrooms.
const CANS := [
	{"id": "table_1", "table": true, "at": Vector3(-31.15, 0, 52.45)},
	{"id": "table_2", "table": true, "at": Vector3(-31.42, 0, 52.6)},
	{"id": "table_3", "table": true, "at": Vector3(-31.2, 0, 53.15)},
	{"id": "a102", "at": Vector3(-14.1, 0, -10.4)},
	{"id": "a102_2", "at": Vector3(-14.9, 0, -10.3)},
	{"id": "library", "at": Vector3(-34.0, 0, 13.3)},
]
enum Watcher { SEATED, AWAY }

var night: Node
var world: Node3D
var cameras: Array = []
# The cable box by each camera; none by day.
var cables: Node3D
var watcher: Guard
var watcher_state := Watcher.SEATED
# He comes back to a dead system: he swears when he sees it.
var curse_pending := false
# Seconds since the power went, and whether he is at the box mending it.
var outage := 0.0
var mending := false
# Lamp glass -> its own material_override, put back with the power.
var lamp_glass := {}
var dead_glass: StandardMaterial3D
var rack: Node3D
var rack_lights: Array[MeshInstance3D] = []
var rack_item: Node3D
var breaker: Node3D
var breaker_lever: Node3D
var can_items := {}
var thrown: Array[Node3D] = []
var screens: Array[MeshInstance3D] = []
var screen_text: Array[Label3D] = []
var screen_mats: Array[Material] = []
var no_signal := StandardMaterial3D.new()
var screen_glow: OmniLight3D
var feeds: Array[SubViewport] = []
var feed_eyes: Array[Camera3D] = []
var feed_clock := 0.0
var feed_index := 0
var hacking := false
var hack := 0.0
var hack_noise := 0.0
var hits := 0
var alert_clock := 0.0
var showing_bar := false
var lockers: Array[Node3D] = []
# By day (school_day.gd) the same room and cameras stand, on and showing their feeds, with none of
# the night's watching, power, server or cans.
var day_mode := false

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "CameraSystem"
	# After the guards have aimed their torch arms, before their bodies are posed.
	process_priority = 2
	for info in CAMERAS:
		var cam: Node3D = SecurityCamera.new()
		world.add_child(cam)
		cam.setup(info)
		cameras.append(cam)
	_make_over_room()
	_build_screens()
	_build_rack()
	_build_snacks()
	_build_breaker()
	cables = Cables.new()
	cables.setup(self)
	_find_lamp_glass()
	for info in CANS:
		_build_can(info)
	watcher = Guard.new()
	world.add_child(watcher)
	watcher.setup(world, world.progression)
	watcher.name = "CameraRoomGuard"
	watcher.caught.connect(func() -> void: night._fail(WATCHER + ": Ai đấy?! Đứng lại!"))

# The school by day: the camera room as it is at night, the cameras running, nobody hunted.
func setup_day(school: Node3D) -> void:
	world = school
	day_mode = true
	name = "CameraSystem"
	process_priority = 2
	for info in CAMERAS:
		var cam: Node3D = SecurityCamera.new()
		world.add_child(cam)
		cam.setup(info)
		# The red cone only shows the player what a camera sees at night; by day only the LED is on.
		cam.beam.visible = false
		cameras.append(cam)
	_make_over_room()
	_build_screens()
	_build_rack()
	rack_item.set_available(false)
	_build_snacks()
	for i in range(screens.size()):
		screen_text[i].text = ("%s · %s" % [cameras[i].label, cameras[i].place] if i == 1 else cameras[i].label) if i < cameras.size() else ""

# --- State ---

func live() -> bool:
	if day_mode:
		return true
	return not night.state.server and not power_off()

func power_off() -> bool:
	return night.state.power_out

func watched() -> bool:
	return live() and watcher_state == Watcher.SEATED and watcher.visible

# Back in line with the night's state, at the start and after a restore.
func reset(state: Dictionary) -> void:
	hacking = false
	hack = 0.0
	hits = 0
	_show_bar(-1.0)
	for can in thrown:
		if is_instance_valid(can): can.queue_free()
	thrown.clear()
	for id in can_items:
		can_items[id].set_available(not state.cans_taken.has(id))
	_sync_cans(state.cans)
	curse_pending = false
	cables.reset()
	_apply_power()
	sit()
	if power_off():
		_send_repair()

func _sync_cans(count: int) -> void:
	var p: CharacterBody3D = world.player
	while p.inventory.count("can") > count:
		var slot: int = p.inventory.rfind("can")
		if p.selected_slot == slot: p.select_slot(p.EMPTY_HANDS)
		p.inventory[slot] = ""
	while p.inventory.count("can") < count and p.add_item("can"):
		pass

# Cameras, screens and the rack lit or dark for the way things are now.
func _apply_power() -> void:
	var dead: bool = night.state.server
	for light in rack_lights:
		light.visible = not dead and not power_off()
	breaker_lever.rotation.x = -0.9 if power_off() else 0.9
	breaker.prompt = _breaker_prompt()
	world.progression.blackout = power_off()
	world._update_light_budget()
	for glass in lamp_glass:
		glass.material_override = dead_glass if power_off() else lamp_glass[glass]
	world.get_node("SaveRoomLamp").visible = not power_off()
	night.computer.set_power(not power_off())
	rack_item.set_available(not dead)
	screen_glow.visible = not power_off()
	apply_cameras()

# Each camera and its screen: dark without power, no picture without the server or its own cable.
func apply_cameras() -> void:
	for cam in cameras:
		cam.set_live(live() and not cables.is_out(cam.label))
	for i in range(screens.size()):
		var dead: bool = night.state.server or i < cameras.size() and cables.is_out(cameras[i].label)
		screens[i].visible = not power_off()
		screen_text[i].visible = not power_off()
		var cam_name: String = "%s · %s" % [cameras[i].label, cameras[i].place] if i == 1 else cameras[i].label
		screen_text[i].text = "MẤT TÍN HIỆU" if dead else (cam_name if i < cameras.size() else "")
		if screen_mats.size() > i:
			screens[i].material_override = no_signal if dead else screen_mats[i]

func set_shown(shown: bool) -> void:
	for cam in cameras:
		cam.visible = shown

# --- Each frame ---

func _process(delta: float) -> void:
	if day_mode:
		for cam in cameras:
			cam.tick(delta)
		_tick_feed(delta)
		return
	if night.fail_clock >= 0.0 or night.ending.is_open() or not world.simulation_active():
		return
	if power_off():
		outage += delta
		if outage >= OUTAGE_LIMIT:
			_restore_power()
	for cam in cameras:
		cam.tick(delta)
	_tick_watcher()
	_tick_notice()
	_tick_cameras(delta)
	_tick_hack(delta)
	cables.tick(delta)
	_tick_feed(delta)
	night.hud.show_cameras(status_text(), status_color())

func status_text() -> String:
	if power_off(): return "○ Trường mất điện · bảo vệ đang %s" % ("sửa cầu dao" if mending else "tới cầu dao để sửa")
	if not night.state.cams_seen: return ""
	if night.state.server: return "○ Camera: đã bị vô hiệu hóa"
	if watcher_state == Watcher.AWAY: return "◐ Camera: không ai ngồi xem · bảo vệ đã rời ghế"
	var out: Array = night.state.cables_out
	if not out.is_empty():
		return "● Camera đang hoạt động · mất tín hiệu: %s%s" % [", ".join(out), " (bảo vệ đang tới cắm lại)" if cables.errand() != "" else ""]
	return "● Camera đang hoạt động · rút dây từng cái, hoặc tắt hết ở A-106 / cầu dao tổng"

func status_color() -> Color:
	if night.state.server or power_off(): return Color(0.62, 0.9, 0.62)
	if watcher_state == Watcher.AWAY: return Color(1.0, 0.86, 0.5)
	return Color(1.0, 0.55, 0.5)

# The first camera the player sets eyes on: a thought, and the HUD line from then on.
func _tick_notice() -> void:
	if night.state.cams_seen or not live():
		return
	var p: CharacterBody3D = world.player
	var skip: Array[RID] = [p.get_rid()]
	for cam in cameras:
		if cam.noticed_from(p.camera, skip):
			night.state.cams_seen = true
			world.progression.subtitle("", "Hmm... Phải đi tắt camera trong phòng bảo vệ.", 3.5)
			night.hud.show_tip("Vùng sáng đỏ là chỗ camera nhìn thấy · phòng bảo vệ A-106, cuối hành lang trái tầng 1", 6.0)
			return

func _tick_cameras(delta: float) -> void:
	alert_clock = maxf(0.0, alert_clock - delta)
	var p: CharacterBody3D = world.player
	var hidden: bool = p.is_hidden()
	var skip: Array[RID] = [p.get_rid()]
	for cam in cameras:
		var sees: bool = not hidden and cam.sees(p.sight_point(), skip)
		cam.watching = cam.watching + delta if sees else 0.0
		if sees and cam.watching >= SEEN_SECONDS and alert_clock <= 0.0 and watched():
			_alert(cam)

# Someone on the screens: the watcher calls it in and the patrolling guard runs to the spot.
func _alert(cam: Node3D) -> void:
	alert_clock = ALERT_GAP
	cam.alarm = 2.5
	var spot: Vector3 = world.player.global_position
	world.soundscape.at("beep", cam.global_position, -6)
	world.progression.subtitle(WATCHER, "(bộ đàm) Có người ở %s! Ra xem ngay!" % cam.place, 2.8)
	night.hud.show_tip("Camera %s đã thấy bạn · bác bảo vệ đang tới" % cam.label, 4.0)
	var g: Node3D = night.guard.guard
	if night.guard.scripted or night.wall_alarm or not g.visible or not g.sensing:
		return
	g.tasks.clear()
	g.run([Guard.face(spot), Guard.goto(spot, Guard.HUNT_RUSH, true), Guard.wait(3.0, "look_around", true)])

# --- The watcher ---

func sit() -> void:
	watcher.stop()
	watcher.place(SEAT, SCREENS)
	watcher.sensing = true
	watcher.hearing_cap = CementGuardScript.HEARING_CAP
	watcher.hunting = false
	watcher.catch_on_sight = true
	watcher.torch.visible = false
	watcher.model.position.y = -SIT_DROP
	watcher_state = Watcher.SEATED
	watcher.run([Guard.wait(1.0e9, "sit")])
	if curse_pending:
		curse_pending = false
		world.progression.subtitle(WATCHER, CURSE, 3.0)

func _tick_watcher() -> void:
	if watcher_state != Watcher.SEATED:
		return
	# A noise turned him round (security_guard investigate); back to the screens after.
	if watcher.task.get("anim", "") == "sit":
		var to := SCREENS - watcher.global_position
		watcher.yaw_goal = atan2(-to.x, -to.z)
		watcher.model.hand_target = Vector3(INF, INF, INF)

func freeze() -> void:
	watcher.sensing = false
	hacking = false
	cables.stop_pulling()
	_show_bar(-1.0)

# Every noise of the night passes here (cement_night.hear). A can or chalk landing draws him out
# of his chair; anything else he only turns to.
#
# Near his room (the west wing, ground floor) he gets up and goes himself. Anything loud further
# off he only knows of through a camera's microphone, and radios the patrol guard to it instead.
func hear(at: Vector3, radius: float, source: String) -> void:
	if not watcher.visible:
		return
	var decoy: bool = source in night.DECOYS
	if (decoy or radius >= LOUD) and not near_room(at):
		var cam := _camera_hearing(at, radius)
		if cam != null:
			_radio_noise(at, cam)
		elif not decoy:
			watcher.hear(at, radius, source)
		return
	if decoy:
		distract(at, radius, source)
	elif radius >= LOUD and watcher_state == Watcher.SEATED and _in_earshot(at, radius):
		distract(at, radius, "player")
	elif watcher_state == Watcher.AWAY and watcher.task.get("anim", "") == "listen":
		# Still getting out of his chair: he is coming anyway, more noise does not hurry him.
		return
	else:
		watcher.hear(at, radius, source)

static func near_room(at: Vector3) -> bool:
	return WING.has_point(Vector2(at.x, at.z)) and absf(at.y - SEAT.y) < 2.0

# The nearest live camera close enough to pick the noise up, while he is at the screens.
func _camera_hearing(at: Vector3, radius: float) -> Node3D:
	if not watched() or not watcher.sensing:
		return null
	var best: Node3D = null
	var best_distance := INF
	for cam in cameras:
		if not cam.live: continue
		var floors := roundi(absf(at.y - (cam.global_position.y - CAM_HEIGHT)) / 3.9)
		var distance: float = cam.global_position.distance_to(at)
		if distance <= radius * pow(Guard.FLOOR_MUFFLE, floors) and distance < best_distance:
			best = cam
			best_distance = distance
	return best

# "There's a noise by CAM xx": the patrol guard walks over and has a look.
func _radio_noise(at: Vector3, cam: Node3D) -> bool:
	if alert_clock > 0.0:
		return false
	var g: Node3D = night.guard.guard
	if night.guard.scripted or night.wall_alarm or not g.visible or not g.sensing:
		return false
	alert_clock = ALERT_GAP
	var map := g.get_world_3d().navigation_map
	var spot := NavigationServer3D.map_get_closest_point(map, at + Vector3.UP * 0.3)
	world.soundscape.at("beep", SEAT + Vector3.UP, -8)
	world.progression.subtitle(WATCHER, "(bộ đàm) Có tiếng động chỗ %s, bác qua xem giúp!" % cam.place, 2.8)
	night.hud.show_tip("%s nghe thấy tiếng động · bảo vệ trực camera gọi bác tuần tra tới" % cam.label, 4.0)
	g.tasks.clear()
	g.run([Guard.face(spot), Guard.goto(spot, Guard.HUNT_WALK), Guard.wait(LOOK_SECONDS * 0.6, "look_around", true)])
	return true

func _in_earshot(at: Vector3, radius: float) -> bool:
	var floors := roundi(absf(at.y - watcher.global_position.y) / 3.9)
	return watcher.global_position.distance_to(at) <= radius * pow(Guard.FLOOR_MUFFLE, floors)

func distract(at: Vector3, radius: float, source: String) -> bool:
	if watcher_state != Watcher.SEATED or not watcher.sensing:
		return false
	var floors := roundi(absf(at.y - watcher.global_position.y) / 3.9)
	if watcher.global_position.distance_to(at) > radius * pow(Guard.FLOOR_MUFFLE, floors):
		return false
	# Nothing behind the partitions: the navmesh still has the whole classroom.
	at = SecurityRoom.keep_out_of_back(at)
	var route: Array = watcher.route_to(at)
	if route.is_empty() or Guard.path_length(route, watcher.global_position) > 70.0:
		watcher.investigate(at)
		return false
	# Where he can stand: on the floor beside it, not on whatever it lies on.
	var map := watcher.get_world_3d().navigation_map
	var stand := NavigationServer3D.map_get_closest_point(map, at + Vector3.UP * 0.3)
	if stand.distance_to(at) < 3.0:
		at = Vector3(stand.x, F1, stand.z)
	# He gets up and listens, still turned to the screens, before he looks round and goes: the
	# door is a few steps from his chair, and turning at once would catch anyone in the doorway.
	var jobs: Array = [
		Guard.wait(STAND_SECONDS, "listen"), Guard.face(at),
		Guard.act(func() -> void: world.progression.subtitle(WATCHER, "Ai chạy ngoài đó thế?!" if source == "player" else "Tiếng gì ngoài kia?", 2.0)),
		Guard.goto(at, Guard.HUNT_WALK),
		Guard.wait(LOOK_SECONDS, "look_around", true),
		Guard.act(func() -> void: world.progression.subtitle(WATCHER, "Không có ai... chắc nghe nhầm." if source == "player" else "Chắc con mèo nào...", 2.0)),
	]
	leave_seat(jobs)
	return true

# Up from the screens to do `jobs`, then back to his chair.
func leave_seat(jobs: Array) -> void:
	watcher_state = Watcher.AWAY
	watcher.torch.visible = true
	watcher.model.position.y = 0.0
	jobs.append(Guard.goto(SEAT, Guard.HUNT_WALK))
	# Deferred: sit() hands him a new job list, which the act job's own _next() would cut short.
	jobs.append(Guard.act(func() -> void: sit.call_deferred()))
	watcher.run(jobs)

# --- Turning them off ---

func _breaker_prompt() -> String:
	if power_off():
		return "Cầu dao đang ngắt" if night.state.fuse_taken else "E / Lấy cầu chì mang đi"
	return "Hộp cầu dao đã bị khóa" if night.state.power_cuts >= CUTS_MAX else "E / Gạt cầu dao tổng"

func _use_breaker() -> void:
	if power_off():
		_take_fuse()
	else:
		_cut_power()

func _cut_power() -> void:
	if power_off() or night.state.power_cuts >= CUTS_MAX:
		return
	night.state.power_out = true
	night.state.power_cuts += 1
	world.soundscape.at("breaker", BREAKER, -6)
	world.emit_noise(BREAKER, 6.0, "steps")
	_apply_power()
	world.progression.subtitle(WATCHER, CURSE, 3.0)
	night.hud.show_tip("Cả trường mất điện · hai bảo vệ đang tới đây, rời đi ngay!", 4.5)
	_send_repair()
	_call_patrol()

# Once a night: with the fuse gone he has to find a spare.
func _take_fuse() -> void:
	if night.state.fuse_taken:
		return
	night.state.fuse_taken = true
	night.state.fuse_missing = true
	breaker.prompt = _breaker_prompt()
	world.soundscape.at("torch", BREAKER, -12)
	night.hud.show_tip("Đã lấy cầu chì · bảo vệ sẽ sửa lâu hơn", 3.5)

# The watcher leaves his screens for the main switch, mends it and walks back to his chair.
func _send_repair() -> void:
	outage = 0.0
	mending = false
	if not watcher.visible or not watcher.sensing:
		return
	leave_seat([
		Guard.wait(1.0, "listen"),
		Guard.goto(STORE_DOOR, Guard.HUNT_RUSH, true), Guard.door(STORE_NUMBER, true),
		Guard.goto(REPAIR_STAND, Guard.HUNT_RUSH, true), Guard.face(BREAKER),
		Guard.act(_start_mending), Guard.act(_restore_power),
	])

func _start_mending() -> void:
	if not power_off():
		return
	mending = true
	var missing: bool = night.state.fuse_missing
	world.progression.subtitle(WATCHER, "Cầu chì đâu mất rồi?! Phải tìm cái khác..." if missing else "Lại nhảy cầu dao...", 2.6)
	# Put in front of what he does next: the power comes back when the wait is over.
	watcher.tasks.push_front(Guard.wait(REPAIR_NO_FUSE_SECONDS if missing else REPAIR_SECONDS, "documents"))

func _restore_power() -> void:
	mending = false
	if not power_off():
		return
	night.state.power_out = false
	night.state.fuse_missing = false
	world.soundscape.at("breaker", BREAKER, -6)
	_apply_power()
	var locked: bool = night.state.power_cuts >= CUTS_MAX
	world.progression.subtitle(WATCHER, "Có điện rồi. Lần này khóa luôn cái hộp lại." if locked else "Có điện lại rồi.", 2.6)
	night.hud.show_tip("Đã có điện lại" + ("" if night.state.server else " · camera hoạt động trở lại"), 4.0)

# The patrolling guard comes to see who was at the switch, unless he is already after something.
func _call_patrol() -> void:
	var jobs: Array = [Guard.face(BREAKER)]
	for at in STORE_LOOKS:
		jobs.append(Guard.goto(at, Guard.HUNT_RUSH, true))
		jobs.append(Guard.wait(6.0, "look_around", true))
	night.send_patrol(jobs)

func _start_hack() -> void:
	if night.state.server:
		return
	if power_off():
		night.hud.show_tip("Máy chủ đang mất điện · đợi có điện lại hoặc dùng rìu", 3.0)
		return
	hacking = true

func _tick_hack(delta: float) -> void:
	if not hacking:
		return
	var p: CharacterBody3D = world.player
	var near := p.global_position.distance_to(RACK) < 2.0
	if not near or not Input.is_physical_key_pressed(KEY_E) or night.state.server or p.is_hidden():
		hacking = false
		_show_bar(-1.0)
		return
	hack = minf(1.0, hack + delta / HACK_SECONDS)
	hack_noise -= delta
	if hack_noise <= 0.0:
		hack_noise = 0.7
		world.emit_noise(RACK, 2.5, "steps")
	_show_bar(hack, "Đang xóa cấu hình máy chủ camera... giữ E")
	if hack >= 1.0:
		hacking = false
		_show_bar(-1.0)
		kill_server("hack")

# A swing of the axe (player.gd, after cement_wall.gd has had it): three on the rack end it.
func axe_swung() -> void:
	var p: CharacterBody3D = world.player
	if night.state.server or p.global_position.distance_to(RACK) > 2.2:
		return
	var to: Vector3 = RACK + Vector3.UP - p.camera.global_position
	if (-p.camera.global_basis.z).angle_to(to) > 0.8:
		return
	hits += 1
	world.soundscape.at("chair_impact", RACK + Vector3.UP, -2)
	world.emit_noise(RACK, 25.0, "smash")
	night.hud.show_tip("Bổ vào máy chủ %d/%d" % [hits, SMASH_HITS], 2.0)
	if hits >= SMASH_HITS:
		world.soundscape.at("smash", RACK + Vector3.UP, -2)
		kill_server("smash")

func kill_server(how: String) -> void:
	night.state.server = true
	_apply_power()
	if watcher_state == Watcher.SEATED:
		world.progression.subtitle(WATCHER, CURSE, 3.0)
	else:
		curse_pending = true
	night.hud.show_tip("Hệ thống camera đã bị %s · camera tắt hẳn" % ("vô hiệu hóa" if how == "hack" else "phá hỏng"), 4.5)
	night._save("Đã vô hiệu hóa hệ thống camera")

# --- Cans ---

func _take_can(id: String) -> void:
	if not world.player.add_item("can"):
		night.hud.show_tip("Túi đã đầy", 2.0)
		return
	night.state.cans_taken.append(id)
	can_items[id].set_available(false)
	world.soundscape.at("can_clatter", can_items[id].global_position, -24)
	night.hud.show_tip("Lon rỗng · giữ chuột trái rồi thả để ném ra xa, bảo vệ sẽ đi xem", 4.0)

# A thrown can (chalk_decoy.gd) lies where it stopped and can be picked up again.
func can_landed(can: Node3D) -> void:
	thrown.append(can)
	var pick: Node3D = Item.new()
	pick.name = "PickCan"
	pick.size = Vector3(0.4, 0.3, 0.4)
	pick.prompt = "E / Nhặt lon rỗng"
	pick.on_use = func() -> void:
		if world.player.add_item("can"):
			thrown.erase(can)
			can.queue_free()
	can.add_child(pick)

# --- Building ---

# Whatever is under (x, z): the top of a desk, or the floor.
func _top(x: float, z: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 2.4, z), Vector3(x, -0.5, z), 1)
	query.exclude = [world.player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else Vector3(x, 0.0, z)

func _mat(color: Color, emission := 0.0, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.45 if metal > 0.0 else 0.85
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, solid := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		shape.shape = bounds
		body.position = at
		body.add_child(shape)
		parent.add_child(body)
	return mesh

func _model(path: String, at: Vector3, height: float, yaw := 0.0) -> Node3D:
	var model: Node3D = load(path).instantiate()
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	holder.add_child(model)
	var bounds := AABB()
	var started := false
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# Not in the tree yet: the mesh's place in the model, parent by parent.
		var xf := Transform3D.IDENTITY
		var node: Node = mesh
		while node != model:
			xf = (node as Node3D).transform * xf
			node = node.get_parent()
		var part: AABB = xf * mesh.get_aabb()
		bounds = bounds.merge(part) if started else part
		started = true
	if started and bounds.size.y > 0.0:
		var k := height / bounds.size.y
		model.scale = Vector3.ONE * k
		model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * k
	return holder

func _can_mesh(tint: Color) -> Node3D:
	var can := Node3D.new()
	var body := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.033
	tube.bottom_radius = 0.033
	tube.height = 0.12
	tube.radial_segments = 14
	body.mesh = tube
	body.material_override = _mat(tint, 0.0, 0.7)
	body.position.y = 0.06
	can.add_child(body)
	var lid := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.03
	disc.bottom_radius = 0.033
	disc.height = 0.008
	lid.mesh = disc
	lid.material_override = _mat(Color(0.78, 0.79, 0.8), 0.0, 0.9)
	lid.position.y = 0.124
	can.add_child(lid)
	return can

# A-106's desks go and the guard's office goes in (security_room.gd); its sign becomes his.
func _make_over_room() -> void:
	SecurityRoom.new().setup(world)
	var door: Node3D = world.get_node_or_null("Architecture/ClassroomDoor%d" % ROOM_NUMBER)
	if door != null:
		door.set("room_label", ROOM_TITLE)
		door.set_open(true, true)
	for node in world.get_node("Architecture").get_children():
		if node is Label3D:
			var text: String = node.text
			if text.begins_with("A-%d" % ROOM_NUMBER):
				node.text = "A-%d / %s" % [ROOM_NUMBER, ROOM_TITLE]
			elif ROOM.has_point(Vector2(node.global_position.x, node.global_position.z)) and node.global_position.y < 3.0:
				node.hide()
	var chair := _model("res://assets/kenney_furniture/chairDesk.glb", SEAT + Vector3(0, 0, 0.12), 0.95, PI)
	chair.name = "WatcherChair"
	world.add_child(chair)
	# An office chair in black, not the pink of the school's own.
	var fabric := _mat(Color(0.08, 0.08, 0.09))
	for part: MeshInstance3D in chair.find_children("*", "MeshInstance3D", true, false):
		part.material_override = fabric

func _build_screens() -> void:
	var room := Node3D.new()
	room.name = "CameraWall"
	world.add_child(room)
	var frame := _mat(Color(0.06, 0.06, 0.07), 0.0, 0.3)
	var desk_top := SecurityRoom.DESK_TOP + F1
	# Three on the desk, a bank of six above on the wall.
	var spots: Array = []
	for i in range(3):
		spots.append({"at": Vector3(SEAT.x + (i - 1) * 0.62, desk_top + 0.24, 47.5), "size": Vector2(0.56, 0.34), "turn": (1 - i) * 0.25})
	for row in range(2):
		for col in range(3):
			spots.append({"at": Vector3(SEAT.x + (col - 1) * 0.86, 1.62 + row * 0.56, SecurityRoom.NORTH_Z + 0.17), "size": Vector2(0.8, 0.5), "turn": 0.0})
	for spot in spots:
		var holder := Node3D.new()
		holder.position = spot.at
		holder.rotation.y = spot.turn
		room.add_child(holder)
		_box(holder, Vector3(spot.size.x + 0.04, spot.size.y + 0.04, 0.05), Vector3.ZERO, frame)
		var face := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = spot.size
		face.mesh = quad
		face.position.z = 0.027
		face.material_override = _mat(Color(0.16, 0.2, 0.22), 0.6)
		holder.add_child(face)
		screens.append(face)
		var caption := Label3D.new()
		caption.font_size = 30
		caption.pixel_size = 0.0018
		caption.outline_size = 4
		caption.modulate = Color(0.85, 1.0, 0.85)
		caption.position = Vector3(-spot.size.x * 0.5 + 0.08, spot.size.y * 0.5 - 0.04, 0.03)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		holder.add_child(caption)
		screen_text.append(caption)
		if spots.find(spot) < 3:
			_box(holder, Vector3(0.06, 0.2, 0.06), Vector3(0, -spot.size.y * 0.5 - 0.1, -0.03), frame)
	_box(room, Vector3(0.5, 0.03, 0.18), Vector3(SEAT.x, desk_top + 0.015, 47.88), _mat(Color(0.1, 0.1, 0.11)))
	_box(room, Vector3(0.06, 0.025, 0.1), Vector3(SEAT.x + 0.38, desk_top + 0.012, 47.9), _mat(Color(0.1, 0.1, 0.11)))
	screen_glow = OmniLight3D.new()
	screen_glow.light_color = Color(0.55, 0.72, 0.85)
	screen_glow.light_energy = 0.7
	screen_glow.omni_range = 4.5
	screen_glow.position = Vector3(SEAT.x, 1.5, 47.9)
	room.add_child(screen_glow)
	no_signal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	no_signal.albedo_color = Color(0.08, 0.16, 0.5)
	# Screen i shows camera i, live: a small render of what that camera sees, refreshed a few times
	# a second (one screen per tick, in turn), like a CCTV wall. The middle desk screen is the big one.
	if DisplayServer.get_name() == "headless":
		for screen in screens: screen_mats.append(screen.material_override)
		return
	for i in range(screens.size()):
		var feed := SubViewport.new()
		feed.size = Vector2i(384, 216) if i == 1 else Vector2i(256, 144)
		feed.render_target_update_mode = SubViewport.UPDATE_ONCE
		room.add_child(feed)
		var eye := Camera3D.new()
		eye.fov = 62
		eye.far = 40
		feed.add_child(eye)
		feeds.append(feed)
		feed_eyes.append(eye)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = feed.get_texture()
		mat.albedo_color = Color(1.15, 1.35, 1.2)
		screens[i].material_override = mat
	for screen in screens: screen_mats.append(screen.material_override)

func _tick_feed(delta: float) -> void:
	if feeds.is_empty() or not live() or (not day_mode and night.state.server):
		return
	feed_clock -= delta
	if feed_clock > 0.0 or world.player.global_position.distance_to(SEAT) > 16.0:
		return
	feed_clock = 0.05
	feed_index = (feed_index + 1) % mini(feeds.size(), cameras.size())
	var cam: Node3D = cameras[feed_index]
	feed_eyes[feed_index].global_transform = Transform3D(cam.head.global_basis, cam.lens())
	feeds[feed_index].render_target_update_mode = SubViewport.UPDATE_ONCE

func _build_rack() -> void:
	rack = Node3D.new()
	rack.name = "ServerRack"
	rack.position = RACK
	world.add_child(rack)
	# A 42U cabinet: steel frame and sides, a tinted glass door, the servers lit behind it.
	var black := _mat(Color(0.07, 0.07, 0.08), 0.0, 0.4)
	_box(rack, Vector3(0.62, 1.9, 0.6), Vector3(0, 0.95, -0.06), black)
	_box(rack, Vector3(0.62, 1.9, 0.7), Vector3(0, 0.95, 0.0), black, true).visible = false
	for x in [-0.29, 0.29]:
		_box(rack, Vector3(0.04, 1.9, 0.05), Vector3(x, 0.95, 0.335), black)
	_box(rack, Vector3(0.62, 0.06, 0.05), Vector3(0, 1.87, 0.335), black)
	_box(rack, Vector3(0.62, 0.1, 0.05), Vector3(0, 0.05, 0.335), black)
	for i in range(6):
		_box(rack, Vector3(0.4, 0.008, 0.02), Vector3(0, 1.91, -0.25 + i * 0.1), _mat(Color(0.2, 0.21, 0.22)))
	var face := _mat(Color(0.3, 0.31, 0.33), 0.0, 0.5)
	var bezel := _mat(Color(0.42, 0.44, 0.46), 0.0, 0.6)
	for i in range(7):
		var y := 0.3 + i * 0.22
		_box(rack, Vector3(0.52, 0.17, 0.02), Vector3(0, y, 0.255), face)
		for k in range(5):
			_box(rack, Vector3(0.06, 0.13, 0.005), Vector3(-0.2 + k * 0.07, y, 0.267), bezel)
		for j in range(3):
			var color: Color = [Color(0.3, 1.0, 0.4), Color(1.0, 0.7, 0.2), Color(0.3, 0.7, 1.0)][(i + j) % 3]
			var led := _box(rack, Vector3(0.018, 0.018, 0.01), Vector3(0.16 + j * 0.04, y, 0.27), _mat(color, 5.0))
			rack_lights.append(led)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.6, 0.65, 0.12)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.3
	glass.roughness = 0.08
	_box(rack, Vector3(0.54, 1.72, 0.01), Vector3(0, 0.96, 0.345), glass)
	_box(rack, Vector3(0.025, 0.3, 0.03), Vector3(0.24, 1.0, 0.37), _mat(Color(0.6, 0.62, 0.64), 0.0, 0.85))
	var sign := Label3D.new()
	sign.text = "MÁY CHỦ CAMERA"
	sign.font_size = 22
	sign.pixel_size = 0.0022
	sign.modulate = Color(0.85, 0.85, 0.8)
	sign.position = Vector3(0, 1.87, 0.362)
	rack.add_child(sign)
	rack_item = Item.new()
	rack_item.name = "ServerUse"
	rack_item.size = Vector3(0.8, 1.6, 0.5)
	rack_item.position = RACK + Vector3(0, 0.95, 0.5)
	rack_item.prompt = "Giữ E / Vô hiệu hóa máy chủ · rìu: chuột trái để phá"
	rack_item.on_use = _start_hack
	world.add_child(rack_item)

# Behind him, a low black tea table between two sofas (| H |), his cans and supper on it; the
# steel lockers by the wall to hide in.
func _build_snacks() -> void:
	var black := _mat(Color(0.05, 0.05, 0.055), 0.0, 0.2)
	var t := TEA_TABLE
	_box(world, Vector3(0.62, 0.04, 1.05), t + Vector3(0, TEA_TOP - 0.02, 0), black, true)
	_box(world, Vector3(0.52, 0.02, 0.95), t + Vector3(0, 0.12, 0), black)
	for dx in [-0.27, 0.27]:
		for dz in [-0.48, 0.48]:
			_box(world, Vector3(0.04, TEA_TOP - 0.04, 0.04), t + Vector3(dx, (TEA_TOP - 0.04) * 0.5, dz), black)
	for side in [-1, 1]:
		var sofa := _model("res://assets/polyhaven_town/models/Sofa_01/Sofa_01.gltf", t + Vector3(side * SOFA_GAP, 0, 0), 0.8, -side * PI / 2)
		sofa.name = "Sofa"
		world.add_child(sofa)
		for mesh: MeshInstance3D in sofa.find_children("*", "MeshInstance3D", true, false):
			for surface in range(mesh.mesh.get_surface_count()):
				var source := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
				if source == null: continue
				var leather := source.duplicate() as StandardMaterial3D
				leather.albedo_color = Color(0.78, 0.55, 0.4)
				mesh.set_surface_override_material(surface, leather)
		var body := _box(world, Vector3(0.85, 0.8, 1.9), t + Vector3(side * SOFA_GAP, 0.4, 0), black, true)
		body.visible = false
	for i in range(LOCKERS.size()):
		var locker: Node3D = HidingSpot.new()
		locker.name = "SteelLocker%d" % (i + 1)
		locker.kind = HidingSpot.Kind.LOCKER
		locker.world = world
		locker.position = LOCKERS[i]
		locker.rotation.y = PI
		world.add_child(locker)
		# Like every other hiding place, no sign: E shows when you are at it.
		var sign: Label3D = locker.get_node_or_null("Cover/HideSign")
		if sign != null: sign.hide()
		lockers.append(locker)
	var top := t.y + TEA_TOP
	var cup := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.055
	tube.bottom_radius = 0.042
	tube.height = 0.1
	cup.mesh = tube
	cup.material_override = _mat(Color(0.92, 0.9, 0.84))
	cup.position = t + Vector3(-0.1, TEA_TOP + 0.05, 0.2)
	world.add_child(cup)
	var band := _box(world, Vector3(0.115, 0.025, 0.115), Vector3(cup.position.x, top + 0.07, cup.position.z), _mat(Color(0.75, 0.16, 0.12)))
	band.name = "NoodleCupBand"
	var bag := _box(world, Vector3(0.22, 0.05, 0.15), t + Vector3(0.05, TEA_TOP + 0.025, -0.02), _mat(Color(0.9, 0.55, 0.15)))
	bag.rotation.y = 0.4
	bag.name = "SnackBag"
	var chopsticks := _model("res://assets/kitchen/chopsticks.glb", t + Vector3(-0.1, TEA_TOP + 0.1, 0.2), 0.02, 1.4)
	world.add_child(chopsticks)
	# Two already crushed on their side.
	for spec in [[t + Vector3(-0.14, TEA_TOP + 0.033, -0.4), 0.7], [t + Vector3(0.17, TEA_TOP + 0.033, 0.2), 2.1]]:
		var crushed := _can_mesh(Color(0.12, 0.38, 0.2))
		crushed.position = spec[0] - Vector3(0, 0.033, 0)
		crushed.rotation = Vector3(PI / 2, spec[1], 0)
		crushed.scale = Vector3(1, 0.7, 1)
		world.add_child(crushed)

func _build_can(info: Dictionary) -> void:
	var at: Vector3 = info.at
	var base := Vector3(at.x, TEA_TABLE.y + TEA_TOP, at.z) if info.get("table", false) else _top(at.x, at.z)
	var item: Node3D = Item.new()
	item.name = "Can_" + info.id
	item.size = Vector3(0.3, 0.3, 0.3)
	item.position = base + Vector3(0, 0.1, 0)
	item.prompt = "E / Lấy lon rỗng"
	item.on_use = _take_can.bind(info.id)
	world.add_child(item)
	var can := _can_mesh(Color(0.12, 0.38, 0.2) if info.get("table", false) else Color(0.7, 0.12, 0.1))
	can.position = Vector3(0, -0.1, 0)
	item.visual.add_child(can)
	can_items[info.id] = item

# The override goes on the nodes: the materials belong to the scene file and outlive this night.
func _find_lamp_glass() -> void:
	dead_glass = _mat(Color(0.3, 0.34, 0.33))
	for node in world.get_node("RuntimeGeometry").find_children("*", "GeometryInstance3D", true, false):
		var mat := node.material_override as StandardMaterial3D
		if mat != null and mat.emission_enabled and LAMP_GLOWS.any(func(c: Color) -> bool: return c.is_equal_approx(mat.emission)):
			lamp_glass[node] = node.material_override

func _build_breaker() -> void:
	var box := Node3D.new()
	box.name = "MainBreaker"
	box.position = BREAKER
	world.add_child(box)
	var grey := _mat(Color(0.5, 0.52, 0.5), 0.0, 0.5)
	_box(box, Vector3(0.6, 0.8, 0.16), Vector3(0, 0, 0.08), grey)
	_box(box, Vector3(0.5, 0.18, 0.02), Vector3(0, 0.2, 0.17), _mat(Color(0.95, 0.8, 0.1)))
	var sign := Label3D.new()
	sign.text = "⚡ CẦU DAO TỔNG"
	sign.font_size = 22
	sign.pixel_size = 0.0022
	sign.modulate = Color(0.1, 0.1, 0.1)
	sign.outline_size = 0
	sign.position = Vector3(0, 0.2, 0.185)
	box.add_child(sign)
	var pivot := Node3D.new()
	pivot.position = Vector3(0, -0.12, 0.2)
	box.add_child(pivot)
	_box(pivot, Vector3(0.06, 0.2, 0.06), Vector3(0, 0.1, 0), _mat(Color(0.75, 0.12, 0.1)))
	breaker_lever = pivot
	breaker = Item.new()
	breaker.name = "BreakerUse"
	breaker.size = Vector3(0.7, 0.9, 0.4)
	breaker.position = BREAKER + Vector3(0, 0, 0.3)
	breaker.prompt = "E / Gạt cầu dao tổng"
	breaker.on_use = _use_breaker
	world.add_child(breaker)

# The hack's progress, on the bar the shed's held breath uses; below 0 hides it.
func _show_bar(amount: float, text := "") -> void:
	if amount < 0.0:
		if showing_bar:
			night.hud.show_breath(-1.0, "")
		showing_bar = false
		return
	showing_bar = true
	night.hud.show_breath(amount, text)
