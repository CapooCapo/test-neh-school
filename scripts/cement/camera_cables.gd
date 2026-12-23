extends Node3D
# The signal box on the wall by each of Night 1's cameras, at chest height where that camera does
# not look. Hold E and its cable comes out: that one camera goes blind and its screen loses the
# picture. Whoever sits at the screens notices after NOTICE_SECONDS and radios the patrolling
# guard, who walks over and plugs it back in; with the chair empty nobody notices. After CUTS_MAX
# times he locks the box. Which cables are out, and how often each was, is in the night's `state`.
const Item := preload("res://scripts/cement/cement_item.gd")
const Guard := preload("res://scripts/security_guard.gd")
# By camera label: the box's place on the wall, the way out of the wall, and the door of its room.
const BOXES := {
	"CAM 01": {"at": Vector3(-8.6, 1.4, 6.12), "out": Vector3(0, 0, 1)},
	"CAM 02": {"at": Vector3(-24.88, 1.4, 10.1), "out": Vector3(1, 0, 0)},
	"CAM 03": {"at": Vector3(-10.6, 1.4, 5.87), "out": Vector3(0, 0, -1), "door": 102},
	"CAM 04": {"at": Vector3(-1.38, 1.4, -4.5), "out": Vector3(1, 0, 0)},
	"CAM 05": {"at": Vector3(-7.6, 1.4, -39.12), "out": Vector3(0, 0, -1)},
	"CAM 06": {"at": Vector3(-10.12, 1.4, -37.6), "out": Vector3(-1, 0, 0), "door": 1104},
	"CAM 07": {"at": Vector3(7.85, 1.4, 5.87), "out": Vector3(0, 0, -1), "door": 103},
	"CAM 08": {"at": Vector3(24.88, 1.4, 10.1), "out": Vector3(-1, 0, 0)},
	"CAM 09": {"at": Vector3(-29.4, 1.4, -41.88), "out": Vector3(0, 0, 1)},
}
const BOX_SIZE := Vector3(0.22, 0.3, 0.09)
const PULL_SECONDS := 3.0
const PULL_REACH := 2.2
const NOTICE_SECONDS := 6.0
const MEND_SECONDS := 10.0
# How long he looks round once it is mended: the first time, and when it was pulled again.
const LOOK_SECONDS := 3.0
const LOOK_AGAIN_SECONDS := 8.0
const CUTS_MAX := 2
# Called off by a noise on the way, he is sent again after this long.
const RETRY_SECONDS := 12.0
const STAND_OFF := 0.7
const DOOR_NEAR := 3.0

var system: Node
var night: Node
var world: Node3D
# Label -> {item, plug, loose, led}.
var boxes := {}
# Label -> seconds its dead screen has been in front of the watcher's eyes.
var noticed := {}
var pulling := ""
var pull := 0.0
var pull_noise := 0.0
var retry_clock := 0.0
var last_errand := ""

func setup(cameras: Node) -> void:
	system = cameras
	night = system.night
	world = system.world
	name = "CameraCables"
	world.add_child(self)
	for cam in system.cameras:
		_build(cam)

func is_out(label: String) -> bool:
	return night.state.cables_out.has(label)

# Where someone stands to work on the box.
func stand(label: String) -> Vector3:
	var info: Dictionary = BOXES[label]
	return Vector3(info.at.x, system.F1, info.at.z) + info.out * STAND_OFF

# Back in line with the night's state, at the start and after a restore.
func reset() -> void:
	stop_pulling()
	noticed.clear()
	retry_clock = 0.0
	last_errand = ""
	for label in boxes:
		_show(label)

func _show(label: String) -> void:
	var box: Dictionary = boxes[label]
	var out := is_out(label)
	box.plug.visible = not out
	box.loose.visible = out
	box.led.material_override = system._mat(Color(1.0, 0.15, 0.1) if out else Color(0.2, 1.0, 0.35), 1.0)
	var locked: bool = night.state.cable_cuts.get(label, 0) >= CUTS_MAX
	box.item.prompt = "%s · đã mất tín hiệu" % label if out else ("%s · hộp dây đã bị khóa" % label if locked else "Giữ E / Rút dây %s" % label)

# --- Pulling it out ---

func _start_pull(label: String) -> void:
	if is_out(label) or night.state.cable_cuts.get(label, 0) >= CUTS_MAX:
		return
	pulling = label
	pull = 0.0
	pull_noise = 0.0

func stop_pulling() -> void:
	if pulling == "":
		return
	pulling = ""
	system._show_bar(-1.0)

func _tick_pull(delta: float) -> void:
	if pulling == "":
		return
	var p: CharacterBody3D = world.player
	if p.camera.global_position.distance_to(BOXES[pulling].at) > PULL_REACH or not Input.is_physical_key_pressed(KEY_E) or p.is_hidden():
		stop_pulling()
		return
	pull = minf(1.0, pull + delta / PULL_SECONDS)
	pull_noise -= delta
	if pull_noise <= 0.0:
		pull_noise = 0.7
		world.emit_noise(BOXES[pulling].at, 2.5, "steps")
	system._show_bar(pull, "Đang rút dây %s... giữ E" % pulling)
	if pull >= 1.0:
		var label := pulling
		stop_pulling()
		unplug(label)

func unplug(label: String) -> void:
	# Whoever pulls a cable knows about the cameras: their line is on the HUD from here on.
	night.state.cams_seen = true
	night.state.cables_out.append(label)
	night.state.cable_cuts[label] = night.state.cable_cuts.get(label, 0) + 1
	noticed.erase(label)
	world.soundscape.at("torch", BOXES[label].at, -8)
	_show(label)
	system.apply_cameras()
	night.hud.show_tip("%s mất tín hiệu · bảo vệ sẽ tới cắm lại" % label, 4.0)

# --- The guards ---

func tick(delta: float) -> void:
	_tick_pull(delta)
	retry_clock = maxf(0.0, retry_clock - delta)
	if night.state.cables_out.is_empty():
		return
	var going := errand()
	if going == "" and last_errand != "" and is_out(last_errand):
		retry_clock = RETRY_SECONDS
	last_errand = going
	if going != "":
		_open_door(going)
	if not system.watched():
		return
	var called := []
	for label in night.state.cables_out:
		noticed[label] = noticed.get(label, 0.0) + delta
		if noticed[label] >= NOTICE_SECONDS:
			called.append(label)
	if going == "" and retry_clock <= 0.0 and system.alert_clock <= 0.0 and not called.is_empty():
		_send(called)

# The camera whose cable the patrolling guard is on his way to, or working on; "" for none.
func errand() -> String:
	var g: Node3D = night.guard.guard
	for job in [g.task] + g.tasks:
		if job.has("cable"):
			return job.cable
	return ""

# To the nearest of them; the others wait their turn.
func _send(labels: Array) -> void:
	var g: Node3D = night.guard.guard
	if g.awareness >= 0.3:
		return
	labels.sort_custom(func(a: String, b: String) -> bool:
		return g.global_position.distance_to(BOXES[a].at) < g.global_position.distance_to(BOXES[b].at))
	var label: String = labels[0]
	var again: bool = night.state.cable_cuts.get(label, 0) >= CUTS_MAX
	var mend := Guard.wait(MEND_SECONDS, "documents")
	mend.cable = label
	var look := Guard.wait(LOOK_AGAIN_SECONDS if again else LOOK_SECONDS, "look_around", true)
	look.cable = label
	if not night.send_patrol([
		Guard.goto(stand(label), Guard.HUNT_WALK), Guard.face(BOXES[label].at), mend,
		Guard.act(plug_in.bind(label)), look,
	]):
		return
	world.soundscape.at("beep", system.SEAT + Vector3.UP, -8)
	world.progression.subtitle(system.WATCHER, "(bộ đàm) %s %smất tín hiệu, bác qua xem dây giúp!" % [label, "lại " if again else ""], 2.8)

func _open_door(label: String) -> void:
	if not BOXES[label].has("door"):
		return
	var door: Node3D = world.get_node_or_null("Architecture/ClassroomDoor%d" % BOXES[label].door)
	if door != null and not door.is_open and night.guard.guard.global_position.distance_to(door.global_position) < DOOR_NEAR:
		door.set_open(true, true)

func plug_in(label: String) -> void:
	if not is_out(label):
		return
	night.state.cables_out.erase(label)
	noticed.erase(label)
	world.soundscape.at("torch", BOXES[label].at, -8)
	_show(label)
	system.apply_cameras()
	var locked: bool = night.state.cable_cuts.get(label, 0) >= CUTS_MAX
	world.progression.subtitle("Bác bảo vệ", "Lại tuột nữa à? Thôi khóa luôn cái hộp này." if locked else "Tuột dây thôi mà. Xong rồi đấy.", 2.6)
	night.hud.show_tip("%s đã được cắm lại" % label, 3.0)

# --- Building ---

func _build(cam: Node3D) -> void:
	var info: Dictionary = BOXES[cam.label]
	var grey: Material = system._mat(Color(0.55, 0.57, 0.56), 0.0, 0.4)
	var dark: Material = system._mat(Color(0.1, 0.1, 0.11))
	var item: Node3D = Item.new()
	item.name = "Cable_" + cam.label.replace(" ", "")
	item.size = Vector3(0.36, 0.46, 0.24)
	# Its +z points out of the wall.
	item.position = info.at + info.out * BOX_SIZE.z * 0.5
	item.rotation.y = atan2(info.out.x, info.out.z)
	item.on_use = _start_pull.bind(cam.label)
	add_child(item)
	var face := BOX_SIZE.z * 0.5
	system._box(item.visual, BOX_SIZE, Vector3.ZERO, grey)
	system._box(item.visual, Vector3(0.17, 0.12, 0.006), Vector3(0, -0.06, face), dark)
	var sign := Label3D.new()
	sign.text = cam.label
	sign.font_size = 22
	sign.pixel_size = 0.0018
	sign.outline_size = 0
	sign.modulate = Color(0.08, 0.08, 0.09)
	sign.position = Vector3(-0.02, 0.09, face + 0.003)
	item.visual.add_child(sign)
	var led: MeshInstance3D = system._box(item.visual, Vector3(0.014, 0.014, 0.008), Vector3(0.08, 0.09, face), dark)
	# In: the plug sits in the socket, its lead looping down under the box. Out: it hangs loose.
	var plug := Node3D.new()
	item.visual.add_child(plug)
	var yellow: Material = system._mat(Color(0.9, 0.72, 0.12))
	system._box(plug, Vector3(0.045, 0.045, 0.05), Vector3(0, -0.06, face + 0.025), yellow)
	system._box(plug, Vector3(0.014, 0.12, 0.014), Vector3(0, -0.13, face + 0.04), yellow)
	system._box(plug, Vector3(0.014, 0.014, 0.05), Vector3(0, -0.185, face + 0.02), yellow)
	var loose := Node3D.new()
	item.visual.add_child(loose)
	system._box(loose, Vector3(0.014, 0.34, 0.014), Vector3(0.03, -0.32, face - 0.01), yellow)
	system._box(loose, Vector3(0.045, 0.05, 0.045), Vector3(0.03, -0.5, face - 0.01), yellow)
	boxes[cam.label] = {"item": item, "plug": plug, "loose": loose, "led": led}
	_run_conduit(cam, info, grey)

# The conduit that shows which camera the box belongs to: up the wall, then across to its bracket.
func _run_conduit(cam: Node3D, info: Dictionary, mat: Material) -> void:
	var top: float = cam.position.y + 0.18
	var wall: Vector3 = info.at + info.out * 0.015
	var foot: float = info.at.y + BOX_SIZE.y * 0.5
	system._box(self, Vector3(0.025, top - foot, 0.025), Vector3(wall.x, (top + foot) * 0.5, wall.z), mat)
	var to := Vector3(cam.position.x, top, cam.position.z)
	var from := Vector3(wall.x, top, wall.z)
	# Along the wall first, then straight out from it.
	var corner := Vector3(from.x, top, to.z) if absf(info.out.x) > 0.5 else Vector3(to.x, top, from.z)
	for leg in [[from, corner], [corner, to]]:
		var span: Vector3 = leg[1] - leg[0]
		if span.length() > 0.02:
			system._box(self, span.abs() + Vector3.ONE * 0.025, (leg[0] + leg[1]) * 0.5, mat)
