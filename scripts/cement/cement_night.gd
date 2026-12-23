extends Node
# Night 1, after the free day in town: the school at night, the old photo, the sealed room.
# - The bag: the torch, a slot kept for the axe, Peter's phone and what was bought (_pack_bag).
# - Guidance: the goal of the current step, a hint and a marker over where to go (cement_hud.gd).
# - The guard patrols indoors and goes round the grounds every 15-20 game minutes (cement_guard.gd).
# - Checkpoints: walking into the save room (A-101) and getting something that matters both save.
#   Caught, the night goes back to the latest save: place, clock and what had been found then;
#   anything got after it has to be got again.
const CementGuard := preload("res://scripts/cement/cement_guard.gd")
const Item := preload("res://scripts/cement/cement_item.gd")
const Hud := preload("res://scripts/cement/cement_hud.gd")
const OldPhoto := preload("res://scripts/cement/old_photo.gd")
const PhotoCompare := preload("res://scripts/cement/photo_compare.gd")
const SealedDoor := preload("res://scripts/cement/sealed_door.gd")
const GardenShed := preload("res://scripts/cement/garden_shed.gd")
const CementWall := preload("res://scripts/cement/cement_wall.gd")
const CementSafe := preload("res://scripts/cement/cement_safe.gd")
const ChapterEnd := preload("res://scripts/cement/chapter_end.gd")
const PrincipalComputer := preload("res://scripts/cement/principal_computer.gd")
const Distractions := preload("res://scripts/cement/distractions.gd")
const TornNote := preload("res://scripts/cement/torn_note.gd")
const CameraSystem := preload("res://scripts/cement/camera_system.gd")
const HidingSpot := preload("res://scripts/hiding_spot.gd")
const Gear := preload("res://scripts/night_gear.gd")
const SurvivalItem := preload("res://scripts/survival_item.gd")
const START := Vector3(12, 0.05, 75.2)
# 22:30 to 06:00 at 4 real seconds per game minute.
const SECONDS_PER_MINUTE := 4.0
const SAVE_ROOM := Rect2(-37, -12, 15, 18)
const SAVE_ROOM_NAME := "Phòng giáo viên A-101"
const SAVE_DOOR := Vector3(-29.5, 0.0, 6.0)
# The principal's desk (tools/build_map.gd, B-104): the old photo is in its drawer, on the
# chair's side. Closed, the drawer's front is flush with the desk.
const DRAWER_CLOSED := Vector3(-21.6, 0.675, -25.78)
const DRAWER_PULL := 0.38
const DRAWER_SIZE := Vector3(0.5, 0.13, 0.55)
const PHOTO_AT := DRAWER_CLOSED + Vector3(0, 0, 0.3)
const SHED_AT := GardenShed.AXE_AT + Vector3(0, 0.15, 0)
const CABINET_AT := Vector3(-34.0, 1.4, -41.4)
# Pushed aside: pulled out and turned side-on, clear of the doorway.
const CABINET_ASIDE := Vector3(-35.2, 0.0, -41.0)
const FAIL_SECONDS := 2.4
# Out in the grounds he hears the axe from this close; indoors the whole building rings with it.
const HEAR_WALL_OUTSIDE := 22.0
# A wall half broken is seen from this close, if nothing is in the way.
const SEE_WALL := 9.0
# Hidden in a locker or under a desk (not the shed's scripted visit): a guard this close hears a
# breath let out and pulls the player out; a little further off he is only a warning. Without a
# mic a breath let out is heard this far off, so he comes over to look.
const BREATH_CATCH := 2.2
const BREATH_NEAR := 6.0
const BREATH_GRACE := 0.6
const BREATH_NOISE := 3.5
# Noises that are not the player's own (a thrown can or chalk, a shelf pushed over):
# the guards go and look.
const DECOYS := ["can", "decoy", "shelf"]
# The axe's place in the bag: the second slot (key 2).
const AXE_SLOT := 1
const WALL_LOOK := Vector3(-33.0, 0.05, -40.4)
# Goal and hint of each step, in order (step()).
const STEPS := [
	["Tìm tấm ảnh cũ trong phòng hiệu trưởng", "Khu B, tầng 1, cửa B-104 · xem bàn làm việc"],
	["Tới chỗ người chụp đã đứng và chụp lại", "Hành lang khu B tầng 1, phía tây · tìm dấu X trên sàn"],
	["So hai ảnh · tìm 4 chỗ khác nhau (%d/4)", "E ở dấu X để mở lại hai ảnh"],
	["Xem tận nơi những chỗ đã thay đổi (%d/4)", "Cuối hành lang khu B tầng 1"],
	["Tìm dụng cụ phá tường ở nhà kho vườn sau", "Vườn sau, phía sau dãy B · cây rìu trên bàn"],
	["Phá lớp xi măng khi bác bảo vệ ra sân", "Đục một lỗ đủ chui qua (ngồi xuống) trước khi bác quay vào"],
	["Tìm mã và mở két sắt", ""],
	["Đã có tấm ảnh trong két sắt", "Mặt sau ghi ngày 13/12/2010 · E ở két để xem lại"],
]
const TIPS := [
	"F: bật / tắt đèn pin · Bác bảo vệ thấy ánh đèn từ rất xa",
	"C: ngồi xuống để đi êm · Chạy (Shift) gây tiếng động",
	"Trốn trong tủ hay gầm bàn: giữ Space (hoặc im lặng với mic) để nín thở khi bảo vệ tới gần",
	"Vào " + SAVE_ROOM_NAME + " để lưu · Bị bắt sẽ quay lại lần lưu gần nhất",
]
var world: Node3D
var guard: Node
var hud: Control
var state := {}
var checkpoint := {}
var fail_clock := -1.0
var in_save_room := false
var tip_index := 0
var tip_clock := 1.0
var photo: Node3D
var drawer: Node3D
var drawer_open := 0.0
var drawer_goal := 0.0
var old_photo: Node3D
var compare: Control
var retake: Node3D
var spots := {}
var then_image: Image
var now_image: Image
var regions := {}
var then_texture: Texture2D
var shed: Node
var wall: Node
var safe_part: Node
# The security cameras, the camera room and its guard (camera_system.gd).
var cameras: Node
# The shelves to push over (distractions.gd).
var distractions: Node
# The torn sheet with the safe's code and the disk that reads it (torn_note.gd).
var torn: Node
# The computer on the principal's desk (principal_computer.gd, principal_pc.gd).
var computer: Node
# He heard the axe and is on his way to look.
var wall_alarm := false
# The chapter's last screen, once the photo has been looked at and put away.
var ending: Control
# Bought for an older, bigger bag: what does not fit tonight waits at home.
var left_home: Array = []
# Seconds a breath has been let out with a guard at the hiding spot, the hint already given, and
# whether the lungs were empty last frame.
var breath_clock := 0.0
var breath_warned := false
var breath_empty := false
var breath_noise_clock := 0.0

func setup(school: Node3D) -> void:
	world = school
	name = "CementNight"
	world.night_duration_seconds = 360.0 * SECONDS_PER_MINUTE
	world.progression.bypass_for_test()
	world.progression.free_roam = true
	world.player.global_position = START
	world.player.rotation.y = 0.0
	hud = Hud.new()
	world.get_node("HUD").get_child(0).add_child(hud)
	hud.setup(world)
	guard = CementGuard.new()
	add_child(guard)
	guard.setup(world)
	guard.caught.connect(_on_caught)
	guard.went_out.connect(func() -> void: hud.show_tip("Bác bảo vệ ra sân rồi · phá tường ngay!" if step() == 5 else "Bác bảo vệ vừa ra sân tuần tra"))
	guard.came_in.connect(func() -> void: hud.show_tip("Bác đã vào trong · đi ngang mà thấy bức tường đục dở thì bác sẽ tuần tra gắt hơn!" if step() == 5 and wall.damaged() else "Bác bảo vệ đã vào lại trong trường", 5.0))
	_build_save_room()
	old_photo = OldPhoto.new()
	world.add_child(old_photo)
	old_photo.setup(world)
	compare = PhotoCompare.new()
	world.get_node("HUD").get_child(0).add_child(compare)
	compare.setup(world)
	compare.found_changed.connect(_on_found)
	compare.missed.connect(func() -> void: add_minutes(1.0))
	_build_photo()
	_build_retake()
	_build_spots()
	shed = GardenShed.new()
	add_child(shed)
	shed.setup(self, world)
	shed.finished.connect(func() -> void: _save("Đã lấy được cây rìu"))
	wall = CementWall.new()
	add_child(wall)
	wall.setup(self, world)
	wall.struck.connect(_on_wall_struck)
	wall.opened.connect(_on_wall_opened)
	safe_part = CementSafe.new()
	add_child(safe_part)
	safe_part.setup(self, world)
	safe_part.opened.connect(func() -> void: hud.show_tip("Két sắt đã mở", 3.0))
	safe_part.photo_taken.connect(func() -> void: _save("Tấm ảnh trong két sắt"))
	torn = TornNote.new()
	add_child(torn)
	torn.setup(self, world)
	computer = PrincipalComputer.new()
	add_child(computer)
	computer.setup(self, world)
	cameras = CameraSystem.new()
	add_child(cameras)
	cameras.setup(self, world)
	distractions = Distractions.new()
	add_child(distractions)
	distractions.setup(self, world)
	_pack_bag()
	ending = ChapterEnd.new()
	world.get_node("HUD").get_child(0).add_child(ending)
	ending.setup()
	safe_part.card.closed.connect(func() -> void:
		if state.safe: end_chapter())
	state = _fresh_state()
	torn.prepare()
	_apply_state()
	cameras.reset(state)
	distractions.reset(state)
	_print_photo()
	guard.start(minute())
	_save("")

func _pack_bag() -> void:
	var p: CharacterBody3D = world.player
	var gear := Gear.read()
	# Medals and hand torches from older saves no longer do anything.
	var bought: Array = gear.bag.filter(func(kind): return not kind in ["medal", "crank", "torch"])
	left_home = bought.slice(Gear.BAG_ROOM)
	p.inventory.assign(["torch", "", "camera", "", "", ""])
	p.reserved_slot = AXE_SLOT
	p.camera_is_phone = true
	for kind in bought.slice(0, Gear.BAG_ROOM):
		p.add_item(kind)
	p.select_item("torch")
	p.stamina_care = 1.0 - Gear.BOOST_CARE * gear.boosts

# The night is done: its pay, and what is left in the bag goes home.
func _settle_gear() -> void:
	var gear := Gear.read()
	# Axe and cans belong to the school; the phone is not the camera the shop knows.
	var kept: Array = world.player.inventory.filter(func(kind): return not kind in ["axe", "can", "camera"])
	if gear.camera:
		kept.append("camera")
	Gear.finish_night(gear, kept, [])
	if not left_home.is_empty():
		gear.bag.append_array(left_home)
		Gear.write(gear)

static func _fresh_state() -> Dictionary:
	return {"code": CementSafe.random_code(), "photo": false, "retaken": false, "found": [], "visited": [], "axe": false, "wall": false, "opened": false, "safe": false,
		"wall_found": false, "cams_seen": false, "server": false, "power_out": false, "power_cuts": 0, "fuse_taken": false, "fuse_missing": false, "cans": 0, "cans_taken": [],
		"shelves": [], "cables_out": [], "cable_cuts": {},
		"scraps": [], "joined": false, "note_photos": [], "disk": false, "disk_in": false, "file_read": false}

# Game minutes since 22:30.
func minute() -> float:
	return (world.survival.preparation_time + world.survival.run_time) / SECONDS_PER_MINUTE

func add_minutes(minutes: float) -> void:
	if world.survival.phase == world.survival.Phase.NIGHT:
		world.survival.run_time += minutes * SECONDS_PER_MINUTE
	else:
		world.survival.preparation_time += minutes * SECONDS_PER_MINUTE

func step() -> int:
	if not state.photo: return 0
	if not state.retaken: return 1
	if state.found.size() < OldPhoto.DIFFS.size(): return 2
	if state.visited.size() < OldPhoto.DIFFS.size(): return 3
	if not state.axe: return 4
	if not state.wall: return 5
	if not state.safe: return 6
	return 7

func _hint() -> String:
	if shed != null and shed.busy(): return "Gầm bàn trong kho · không phát ra tiếng động"
	if step() == 5:
		var rows: int = wall.hole_rows() if wall.built else 0
		var made := "Lỗ chui: cao %.1f / %.1f m" % [rows * CementWall.CELL.y, CementWall.HOLE.y * CementWall.CELL.y]
		return made + " · " + ("đập bây giờ: an toàn" if not wall_heard() else "đập bây giờ bác sẽ nghe thấy!")
	if step() == 6:
		return torn.goal()[0] if not state.opened else "Tấm ảnh nằm trong két"
	return STEPS[step()][1]

func _guard_extra() -> String:
	var on_guard := " · đang tuần tra gắt hơn" if state.wall_found else ""
	if step() != 5: return on_guard
	var seconds: float = guard.seconds_until_back()
	if seconds < 0.0: return on_guard
	return on_guard + " · quay vào sau khoảng %d phút" % maxi(1, roundi(seconds / SECONDS_PER_MINUTE))

func goal() -> String:
	if shed != null and shed.busy(): return "Trốn đi! Bác bảo vệ đang tới nhà kho"
	var text: String = STEPS[step()][0]
	match step():
		2: return text % state.found.size()
		3: return text % state.visited.size()
	return text

func _target() -> Vector3:
	if shed != null and shed.busy(): return GardenShed.BENCH + Vector3.UP * 0.6
	match step():
		0: return PHOTO_AT
		1, 2: return OldPhoto.VIEW_FROM + Vector3.UP * 0.2
		3:
			var feet: Vector3 = world.player.global_position
			var best := Vector3.INF
			for diff in OldPhoto.DIFFS:
				if not state.visited.has(diff.id) and (best == Vector3.INF or feet.distance_to(diff.anchor) < feet.distance_to(best)):
					best = diff.anchor
			return best
		4: return SHED_AT
		5: return SealedDoor.DOOR + Vector3.UP * 1.3
		6: return torn.goal()[1] if not state.opened else CementSafe.SAFE_AT + Vector3.UP * 0.9
	return Vector3.INF

func ui_open() -> bool:
	return compare != null and compare.is_open() or safe_part != null and safe_part.ui_open() or ending != null and ending.is_open() \
		or computer != null and computer.ui_open() or torn != null and torn.is_open()

func locks_player() -> bool:
	return fail_clock >= 0.0 or ending != null and ending.is_open()

# The photo is out of the safe and has been looked at: the night is over.
func end_chapter() -> void:
	if ending.is_open(): return
	guard.guard.sensing = false
	guard.stop()
	cameras.freeze()
	wall.set_active(false)
	hud.hide()
	_settle_gear()
	ending.open(safe_part.photo_texture, "Tấm ảnh trong két sắt · %s · Nhận %d$" % [CementSafe.DATE, Gear.NIGHT_PAY])

# Sends the patrolling guard on an errand, unless he is already after something.
func send_patrol(jobs: Array) -> bool:
	var g: Node3D = guard.guard
	if guard.scripted or wall_alarm or not g.visible or not g.sensing:
		return false
	g.tasks.clear()
	g.run(jobs)
	return true

func hear(at: Vector3, radius: float, source: String) -> void:
	var g: Node3D = guard.guard
	if source in DECOYS:
		# Not the player's own noise: he goes to look, but it tells him nothing about anyone.
		var floors := roundi(absf(at.y - g.global_position.y) / 3.9)
		if g.visible and g.sensing and not guard.scripted and not wall_alarm and g.heard_clock <= 0.0 \
				and g.global_position.distance_to(at) <= radius * pow(CementGuard.Guard.FLOOR_MUFFLE, floors):
			g.heard_clock = 3.0
			g.investigate(at)
	else:
		g.hear(at, radius, source)
	cameras.hear(at, radius, source)

func _process(delta: float) -> void:
	if fail_clock >= 0.0:
		fail_clock += delta
		if fail_clock >= FAIL_SECONDS:
			_restore()
		return
	if ending.is_open():
		return
	hud.visible = not ui_open()
	drawer_open = move_toward(drawer_open, drawer_goal, delta * 2.5)
	drawer.position = DRAWER_CLOSED + Vector3(0, 0, DRAWER_PULL * drawer_open)
	if not world.simulation_active():
		return
	guard.tick(minute())
	_tick_hidden_breath(delta)
	_check_save_room()
	wall.set_active(step() == 5)
	_check_wall_seen()
	hud.show_goal(goal(), _hint(), _target())
	hud.show_guard(guard.outside_now(), _guard_extra())
	tip_clock -= delta
	if tip_clock <= 0.0 and tip_index < TIPS.size():
		hud.show_tip(TIPS[tip_index], 5.0)
		tip_index += 1
		tip_clock = 6.0

# --- Hiding: held breath ---

# In a locker or under a desk: silence into the mic is the held breath; without a mic, SPACE,
# until the lungs give out. A breath let out with a guard at the spot and he pulls the player out.
func _tick_hidden_breath(delta: float) -> void:
	var p: CharacterBody3D = world.player
	if not p.is_hidden():
		p.holding_breath = false
		p.breath = 100.0
		p.breath_exhausted = false
		p.breathing_clock = 0.0
		breath_clock = 0.0
		breath_warned = false
		breath_empty = false
		breath_noise_clock = 0.0
		return
	if shed.busy():
		breath_clock = 0.0
		return
	GameShell.mic.want()
	var by_mic: bool = GameShell.mic.active()
	var wants_hold: bool = GameShell.mic.quiet() if by_mic else Input.is_physical_key_pressed(KEY_SPACE)
	p.tick_survival(delta, wants_hold, by_mic)
	breath_noise_clock = maxf(0.0, breath_noise_clock - delta)
	if not by_mic and not p.holding_breath and breath_noise_clock <= 0.0:
		breath_noise_clock = 0.75
		world.emit_noise(p.global_position, BREATH_NOISE, "breath")
	if p.breath_exhausted and not breath_empty:
		hud.show_tip("Hết hơi · ho có thể lộ chỗ nấp. Thả Space để hồi hơi.", 3.0)
	breath_empty = p.breath_exhausted
	var near: Node3D = _guard_at_hiding(p.global_position, BREATH_NEAR)
	if near != null and not breath_warned:
		breath_warned = true
		hud.show_tip("Bảo vệ đang tới gần", 3.0)
	elif near == null:
		breath_warned = false
	if not p.holding_breath and _guard_at_hiding(p.global_position, BREATH_CATCH) != null:
		breath_clock += delta
		if breath_clock >= BREATH_GRACE:
			_heard_while_hidden()
	else:
		breath_clock = 0.0

# The nearest guard (patrolling, or at the camera screens) within `radius` of a hiding spot.
func _guard_at_hiding(at: Vector3, radius: float) -> Node3D:
	var best: Node3D = null
	for g in [guard.guard, cameras.watcher]:
		if g == null or not g.visible or not g.sensing:
			continue
		var distance: float = g.global_position.distance_to(at)
		if distance <= radius and (best == null or distance < best.global_position.distance_to(at)):
			best = g
	return best

# A breath let out at the locker/desk: he hears it and pulls the player out.
func _heard_while_hidden() -> void:
	breath_clock = 0.0
	var p: CharacterBody3D = world.player
	var g: Node3D = _guard_at_hiding(p.global_position, BREATH_CATCH)
	if g == null:
		return
	var locker: bool = p.hidden_spot.kind == HidingSpot.Kind.LOCKER
	var who: String = "Bảo vệ trực camera" if g == cameras.watcher else "Bác bảo vệ"
	world.progression.subtitle(who, "Ai trốn trong tủ đấy?!" if locker else "Ai dưới gầm bàn đấy?!", 2.0)
	g.awareness = 1.0
	g._check_caught()

# --- Checkpoints ---

func _save(reason: String) -> void:
	var p: CharacterBody3D = world.player
	state.cans = p.inventory.count("can")
	checkpoint = {"state": state.duplicate(true), "at": p.global_position, "yaw": p.rotation.y,
		"prep": world.survival.preparation_time, "run": world.survival.run_time, "phase": world.survival.phase,
		"battery": p.battery, "health": p.health, "bag": p.inventory.duplicate(),
		"taken": world.survival.items.map(func(item): return item.collected),
		"dropped": _dropped_items().map(func(item): return [item.kind, item.position])}
	if reason != "":
		hud.show_tip("Đã lưu · " + reason, 3.0)

func _dropped_items() -> Array:
	return world.survival.get_children().filter(func(child): return child is SurvivalItem and child.dropped and not child.collected)

# The bag, the health and the supplies lying about, as they were at the save.
func _restore_supplies() -> void:
	var p: CharacterBody3D = world.player
	p.cancel_chalk_charge()
	p.health = checkpoint.health
	p.inventory.assign(checkpoint.bag)
	for i in range(world.survival.items.size()):
		var item: Node3D = world.survival.items[i]
		item.reset_item()
		if checkpoint.taken[i]:
			item.collected = true
			item.hide()
			item.get_node("Interaction").collision_layer = 0
	for item in _dropped_items():
		item.queue_free()
	for entry in checkpoint.dropped:
		var item := SurvivalItem.new()
		item.world = world
		item.kind = entry[0]
		item.dropped = true
		item.position = entry[1]
		world.survival.add_child(item)

func _check_save_room() -> void:
	var feet: Vector3 = world.player.global_position
	var inside := SAVE_ROOM.has_point(Vector2(feet.x, feet.z)) and feet.y < 3.0
	if inside and not in_save_room and guard.guard.awareness < 0.3:
		_save(SAVE_ROOM_NAME)
	in_save_room = inside

func _on_caught() -> void:
	_fail("Bác bảo vệ: Đứng lại! Bắt được rồi nhé!")

func _fail(text: String) -> void:
	if fail_clock >= 0.0:
		return
	fail_clock = 0.0
	guard.guard.sensing = false
	cameras.freeze()
	world.player.velocity = Vector3.ZERO
	hud.show_fail(text)

func _restore() -> void:
	fail_clock = -1.0
	hud.clear_fail()
	var p: CharacterBody3D = world.player
	if p.is_hidden():
		p.hidden_spot.release()
		p.hidden_spot = null
		p.get_node("Collision").shape.height = 1.75
		p.get_node("Collision").position.y = 0.9
		p.camera.fov = 73
	p.set_crouching(false, true)
	p.velocity = Vector3.ZERO
	p.camera.position = Vector3(0, 1.62, 0)
	p.global_position = checkpoint.at
	p.rotation.y = checkpoint.yaw
	p.battery = checkpoint.battery
	_restore_supplies()
	world.survival.preparation_time = checkpoint.prep
	world.survival.run_time = checkpoint.run
	world.survival.phase = checkpoint.phase
	state = checkpoint.state.duplicate(true)
	_apply_state()
	# Not in _apply_state: that also runs mid-night, and this puts the watcher back in his chair.
	cameras.reset(state)
	distractions.reset(state)
	# He starts again from the far end of his patrol, away from where you come back.
	var far: Vector3 = CementGuard.INSIDE[0].at
	for stop in CementGuard.INSIDE:
		if stop.at.distance_to(p.global_position) > far.distance_to(p.global_position):
			far = stop.at
	guard.start(minute(), far)
	hud.show_tip("Quay lại lần lưu gần nhất", 3.0)

# Puts the world back in line with `state` (at the start and after a restore).
func _apply_state() -> void:
	retake.set_available(state.photo)
	photo.set_available(not state.photo and drawer_goal > 0.0)
	for id in spots:
		spots[id].set_available(state.found.size() >= OldPhoto.DIFFS.size() and not state.visited.has(id))
	var cabinet: Node3D = world.get_node_or_null("SealedDoor/Cabinet")
	if cabinet != null:
		var aside: bool = state.visited.has("door")
		cabinet.position = CABINET_ASIDE if aside else SealedDoor.CABINET_AT
		cabinet.rotation.y = PI / 2 if aside else 0.0
	sync_axe()
	shed.reset(state)
	wall.reset(state.wall)
	wall_alarm = false
	guard.set_alert(state.wall_found)
	safe_part.reset()
	torn.refresh()

# The axe in the bag exactly while the state has it, in the slot kept for it; gone again after a
# restore to before it was got.
func sync_axe() -> void:
	var p: CharacterBody3D = world.player
	var slot: int = p.inventory.find("axe")
	if state.axe and slot < 0:
		p.inventory[AXE_SLOT] = "axe"
	elif not state.axe and slot >= 0:
		if p.selected_slot == slot:
			p.select_slot(p.inventory.find("torch") if p.inventory.has("torch") else p.EMPTY_HANDS)
		p.inventory[slot] = ""

# --- Places ---

func _build_save_room() -> void:
	var sign := Label3D.new()
	sign.name = "SaveRoomSign"
	sign.text = "PHÒNG LƯU"
	sign.font_size = 34
	sign.outline_size = 8
	sign.modulate = Color(1.0, 0.86, 0.6)
	sign.position = SAVE_DOOR + Vector3(0, 2.35, 0.22)
	world.add_child(sign)
	# Left open, so its warm lamp spills into the hall.
	var door: Node3D = world.get_node_or_null("Architecture/ClassroomDoor101")
	if door != null: door.set_open(true, true)
	var lamp := OmniLight3D.new()
	lamp.name = "SaveRoomLamp"
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 1.3
	lamp.omni_range = 8.0
	lamp.position = Vector3(SAVE_ROOM.get_center().x, 1.7, SAVE_ROOM.get_center().y)
	world.add_child(lamp)

# The desk drawer and the photo lying in it. E opens the drawer, E again takes the photo.
func _build_photo() -> void:
	drawer = Item.new()
	drawer.name = "PrincipalDrawer"
	drawer.size = Vector3(DRAWER_SIZE.x, 0.2, 0.16)
	drawer.position = DRAWER_CLOSED
	drawer.prompt = "E / Mở ngăn kéo"
	drawer.on_use = _toggle_drawer
	world.add_child(drawer)
	# The interaction box sits on the drawer's front, outside the desk's own collider.
	drawer.get_node("Interaction").position = Vector3(0, 0, DRAWER_SIZE.z * 0.5 + 0.04)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.32, 0.34, 0.33)
	metal.metallic = 0.4
	metal.roughness = 0.5
	var inside := StandardMaterial3D.new()
	inside.albedo_color = Color(0.17, 0.18, 0.18)
	var h := DRAWER_SIZE.y
	var w := DRAWER_SIZE.x
	var d := DRAWER_SIZE.z
	for part in [[Vector3(0, -h * 0.5 + 0.005, 0), Vector3(w, 0.01, d), inside],
			[Vector3(-w * 0.5 + 0.005, 0, 0), Vector3(0.01, h, d), inside], [Vector3(w * 0.5 - 0.005, 0, 0), Vector3(0.01, h, d), inside],
			[Vector3(0, 0, -d * 0.5 + 0.005), Vector3(w, h, 0.01), inside],
			[Vector3(0, 0, d * 0.5 - 0.008), Vector3(w + 0.02, h + 0.02, 0.016), metal],
			[Vector3(0, 0, d * 0.5 + 0.012), Vector3(0.14, 0.02, 0.02), metal]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		mesh.mesh = box
		mesh.material_override = part[2]
		mesh.position = part[0]
		drawer.visual.add_child(mesh)
	photo = Item.new()
	photo.name = "OldPhoto"
	photo.size = Vector3(0.3, 0.1, 0.25)
	photo.prompt = "E / Lấy tấm ảnh cũ"
	photo.position = Vector3(0, -h * 0.5 + 0.02, 0.02)
	photo.on_use = _view_photo
	drawer.add_child(photo)
	var print_face := MeshInstance3D.new()
	print_face.name = "Print"
	var face := QuadMesh.new()
	face.size = Vector2(0.24, 0.135)
	print_face.mesh = face
	print_face.rotation = Vector3(-PI / 2, 0.18, 0)
	var sepia := StandardMaterial3D.new()
	sepia.albedo_color = Color(0.62, 0.52, 0.38)
	print_face.material_override = sepia
	photo.visual.add_child(print_face)
	photo.set_available(false)

func _toggle_drawer() -> void:
	drawer_goal = 0.0 if drawer_goal > 0.0 else 1.0
	drawer.prompt = "E / Đóng ngăn kéo" if drawer_goal > 0.0 else "E / Mở ngăn kéo"
	world.soundscape.at("door", drawer.global_position, -20)
	photo.set_available(not state.photo and drawer_goal > 0.0)

func _view_photo() -> void:
	if not state.photo:
		state.photo = true
		_apply_state()
		_save("Tấm ảnh cũ")
		hud.show_tip("Đã lấy tấm ảnh cũ · tìm đúng chỗ người chụp đã đứng", 4.0)
	compare.open_view(then_texture)

# Renders the corridor as it was and puts the sepia print on the photo in the drawer.
# Not in the chapter's first frames: shot then, the school is not drawn yet and the print shows
# bare ground and a wall.
func _print_photo() -> void:
	if DisplayServer.get_name() == "headless": return
	for i in range(5): await get_tree().process_frame
	cameras.set_shown(false)
	then_image = await old_photo.render(true)
	cameras.set_shown(true)
	if then_image == null or then_image.is_empty():
		return
	then_texture = ImageTexture.create_from_image(then_image)
	var print_texture := ImageTexture.create_from_image(OldPhoto.print_image(then_image))
	var face: MeshInstance3D = photo.visual.get_node("Print")
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = print_texture
	mat.roughness = 0.6
	face.material_override = mat

# The tape cross where the photographer stood. E there takes the photo again.
func _build_retake() -> void:
	retake = Item.new()
	retake.name = "PhotoSpot"
	retake.size = Vector3(1.0, 0.5, 1.0)
	retake.position = OldPhoto.VIEW_FROM + Vector3.UP * 0.2
	retake.prompt = "E / Chụp lại bằng điện thoại"
	retake.on_use = _retake
	world.add_child(retake)
	var tape := StandardMaterial3D.new()
	tape.albedo_color = Color(0.86, 0.8, 0.55)
	tape.roughness = 0.9
	for angle in [PI / 4, -PI / 4]:
		var strip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.55, 0.004, 0.06)
		strip.mesh = box
		strip.material_override = tape
		strip.position = Vector3(0, -0.14, 0)
		strip.rotation.y = angle
		retake.visual.add_child(strip)

func _retake() -> void:
	var p: CharacterBody3D = world.player
	if state.retaken and then_image != null and now_image != null:
		compare.open_compare(then_image, now_image, regions, state.found)
		return
	p.global_position = OldPhoto.VIEW_FROM
	p.rotation.y = OldPhoto.view_yaw()
	p.camera.rotation = Vector3(OldPhoto.view_pitch(), 0, 0)
	p.velocity = Vector3.ZERO
	world.camera_flash.intensity = 1.0
	world.soundscape.cue("torch", -10)
	# The cameras are not in the old photo; kept out of the new one so they are not a fifth change.
	cameras.set_shown(false)
	if then_image == null or then_image.is_empty():
		then_image = await old_photo.render(true)
	now_image = await old_photo.render(false)
	cameras.set_shown(true)
	regions = OldPhoto.match_regions(OldPhoto.analyse(then_image, now_image).regions)
	state.retaken = true
	compare.open_compare(then_image, now_image, regions, state.found)

func _on_found(ids: Array) -> void:
	var before: int = state.found.size()
	state.found = ids.duplicate()
	if before < OldPhoto.DIFFS.size() and state.found.size() >= OldPhoto.DIFFS.size():
		_apply_state()
		_save("Đã so xong hai ảnh")

# One thing to look at for each change, there in the corridor.
func _build_spots() -> void:
	for diff in OldPhoto.DIFFS:
		var spot := Item.new()
		spot.name = "Changed_" + diff.id
		spot.size = Vector3(0.9, 0.9, 0.5) if diff.id != "door" else Vector3(1.6, 2.4, 0.4)
		spot.position = diff.anchor + (Vector3(0, 0, 0.35) if diff.id == "door" else Vector3.ZERO)
		spot.prompt = "E / Đẩy cái tủ sang bên" if diff.id == "door" else "E / Xem kỹ chỗ này"
		spot.on_use = _look_at_spot.bind(diff)
		world.add_child(spot)
		spots[diff.id] = spot

func _look_at_spot(diff: Dictionary) -> void:
	if state.visited.has(diff.id):
		return
	state.visited.append(diff.id)
	hud.show_tip(diff.seen, 5.0)
	if diff.id == "door":
		world.soundscape.at("door", SealedDoor.DOOR, -10)
		world.emit_noise(SealedDoor.DOOR, 9.0, "steps")
	_apply_state()
	if state.visited.size() >= OldPhoto.DIFFS.size():
		_save("Ô cửa bị trát xi măng")

# --- The cement ---

# Whether he would hear a blow now: always from inside the building, from the grounds only near.
func wall_heard() -> bool:
	var g: Node3D = guard.guard
	if not g.visible: return false
	return CementGuard.indoors(g.global_position) or g.global_position.distance_to(SealedDoor.DOOR) < HEAR_WALL_OUTSIDE

func _on_wall_struck(_at: Vector3, _fell: int) -> void:
	if wall_alarm or not wall_heard():
		return
	# He comes to see what the banging is; finding the wall broken puts him on his guard (_check_wall_seen).
	wall_alarm = true
	var g: Node3D = guard.guard
	g.tasks.clear()
	var G := CementGuard.Guard
	g.run([G.face(SealedDoor.DOOR), G.goto(WALL_LOOK, G.HUNT_RUSH, true), G.wait(3.0, "look_around", true)])
	world.progression.subtitle("Bác bảo vệ", "Tiếng gì ở cuối hành lang thế?!", 2.2)
	hud.show_tip("Bác nghe thấy tiếng đập! Bác đang tới", 3.5)

# The broken cement seen (half done or through): not the end, but from then on he patrols harder
# (cement_guard.gd alert). Only his own eyes on the player catch them.
func _check_wall_seen() -> void:
	if state.wall_found or not (wall.damaged() or state.wall) or fail_clock >= 0.0:
		return
	var g: Node3D = guard.guard
	if not g.visible or g.global_position.y > 2.0 or g.global_position.distance_to(SealedDoor.DOOR) > SEE_WALL:
		return
	var eye: Vector3 = g.global_position + Vector3.UP * 1.6
	var spot := Vector3(SealedDoor.DOOR.x, 1.0, CementWall.FACE_Z + 0.08)
	var query := PhysicsRayQueryParameters3D.create(eye, spot, 1)
	query.exclude = [world.player.get_rid()]
	if world.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		_wall_found()

func _wall_found() -> void:
	state.wall_found = true
	guard.set_alert(true)
	wall_alarm = false
	var g: Node3D = guard.guard
	var G := CementGuard.Guard
	g.tasks.clear()
	g.run([G.face(SealedDoor.DOOR), G.wait(4.0, "look_around", true)])
	world.progression.subtitle("Bác bảo vệ", "Ai đục bức tường này?! Phải kiểm tra kỹ hơn mới được.", 3.2)
	hud.show_tip("Bác đã thấy bức tường bị đục · từ giờ bác tuần tra gắt hơn, hay quay lại chỗ này", 5.0)

func _on_wall_opened() -> void:
	state.wall = true
	_save("Đã đục thủng tường")
	hud.show_tip("Lỗ đã đủ rộng · ngồi xuống (C) để chui vào", 5.0)
