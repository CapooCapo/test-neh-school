extends Node
# The garden shed behind the library (walls and shelves: tools/build_map.gd build_garden_shed):
# its door, a workbench to hide under and the axe lying on it.
# Taking the axe brings the guard: he walks up, shines his torch in through the door's pane, opens
# it and steps in for a few seconds, then goes. Under the bench the player must hold their breath
# (Space) the whole time he is inside; a breath, or being in the open, and he has you.
# The axe is only saved once he has gone, so being caught means taking it again.
signal finished

const Item := preload("res://scripts/cement/cement_item.gd")
const HidingSpot := preload("res://scripts/hiding_spot.gd")
const Guard := preload("res://scripts/security_guard.gd")
const F1 := 0.05
# The doorway in the south wall (build_map.gd SHED_DOOR_X, SHED.end.y), hinged on its west side,
# swinging in.
const HINGE := Vector3(-18.55, 0.0, -68.5)
const DOOR_SIZE := Vector3(1.1, 2.15, 0.05)
# The pane in the leaf (leaf-local x from the hinge, y from the floor).
const PANE := Rect2(0.3, 1.15, 0.5, 0.6)
# The workbench along the north wall, its open side towards the door.
const BENCH := Vector3(-17.5, 0.06, -71.69)
const AXE_AT := Vector3(-17.0, 1.21, -71.4)
# Where he comes from, where he stands to look in, how far in he steps.
const GUARD_FROM := Vector3(-6.0, F1, -66.0)
const AT_DOOR := Vector3(-18.0, F1, -67.4)
const IN_DOOR := Vector3(-18.0, F1, -68.7)
const INSIDE := Vector3(-18.0, F1, -69.5)
const SHINE_SECONDS := 2.2
const LOOK_SECONDS := 2.6
# Held breath lasts this long; a breath let out while he is inside is heard after this grace.
const BREATH_SECONDS := 9.0
const BREATH_GRACE := 0.6

var night: Node
var world: Node3D
var door: Node3D
var door_item: Node3D
var door_open := 0.0
var door_goal := 0.0
var bench: Node3D
var axe: Node3D
# "" (nothing going on), "coming" (on his way and at the door), "inside", "leaving".
var phase := ""
var breath := 1.0
var let_out := 0.0
# Tests hold the breath without a keyboard.
var test_hold := false

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "GardenShed"
	_build_door()
	_build_bench()
	_build_axe()

# --- The shed ---

func _build_door() -> void:
	door = Node3D.new()
	door.name = "ShedDoor"
	door.position = HINGE
	world.add_child(door)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.33, 0.24, 0.16)
	wood.roughness = 0.85
	var w := DOOR_SIZE.x
	var h := DOOR_SIZE.y
	var t := DOOR_SIZE.z
	var body := StaticBody3D.new()
	body.name = "Leaf"
	body.collision_layer = 1
	body.collision_mask = 0
	door.add_child(body)
	# Four boards round the pane, so his torch really comes through it.
	for part: Rect2 in [Rect2(0, 0, w, PANE.position.y), Rect2(0, PANE.end.y, w, h - PANE.end.y),
			Rect2(0, PANE.position.y, PANE.position.x, PANE.size.y), Rect2(PANE.end.x, PANE.position.y, w - PANE.end.x, PANE.size.y)]:
		var center := Vector3(part.get_center().x, part.get_center().y, 0)
		var size := Vector3(part.size.x, part.size.y, t)
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		mesh.material_override = wood
		mesh.position = center
		body.add_child(mesh)
		var shape := CollisionShape3D.new()
		var collider := BoxShape3D.new()
		collider.size = size
		shape.shape = collider
		shape.position = center
		body.add_child(shape)
	var glass := MeshInstance3D.new()
	glass.name = "Pane"
	var quad := QuadMesh.new()
	quad.size = PANE.size
	glass.mesh = quad
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.6, 0.7, 0.75, 0.12)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.roughness = 0.1
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = Vector3(PANE.get_center().x, PANE.get_center().y, 0)
	body.add_child(glass)
	var handle := MeshInstance3D.new()
	var knob := BoxMesh.new()
	knob.size = Vector3(0.04, 0.16, 0.1)
	handle.mesh = knob
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.2, 0.2, 0.2)
	iron.metallic = 0.6
	handle.material_override = iron
	handle.position = Vector3(w - 0.12, 1.0, 0)
	body.add_child(handle)
	door_item = Item.new()
	door_item.name = "ShedDoorUse"
	door_item.size = Vector3(w, 2.0, 0.3)
	door_item.position = Vector3(w * 0.5, 1.0, 0)
	door_item.prompt = "E / Mở cửa nhà kho"
	door_item.on_use = toggle_door
	door.add_child(door_item)

func toggle_door() -> void:
	set_door(door_goal <= 0.0, true)

func set_door(open: bool, heard := false) -> void:
	door_goal = 1.0 if open else 0.0
	door_item.prompt = "E / Đóng cửa nhà kho" if open else "E / Mở cửa nhà kho"
	if heard:
		world.soundscape.at("door", HINGE + Vector3(0.5, 1.0, 0), -14)
		world.emit_noise(HINGE, 5.0, "door")

func _build_bench() -> void:
	bench = HidingSpot.new()
	bench.name = "ShedBench"
	bench.kind = HidingSpot.Kind.TABLE
	bench.world = world
	bench.position = BENCH
	world.add_child(bench)
	var sign: Label3D = bench.get_node_or_null("Cover/HideSign")
	if sign != null: sign.text = "GẦM BÀN / E"

func _build_axe() -> void:
	axe = Item.new()
	axe.name = "ShedAxe"
	axe.size = Vector3(0.9, 0.3, 0.4)
	axe.position = AXE_AT
	axe.prompt = "E / Lấy cây rìu"
	axe.on_use = take_axe
	world.add_child(axe)
	build_axe(axe.visual)

# The axe's shape, lying along x with the head at +x and the blade towards +z.
static func build_axe(parent: Node3D) -> void:
	var handle_mat := StandardMaterial3D.new()
	handle_mat.albedo_color = Color(0.78, 0.58, 0.34)
	handle_mat.roughness = 0.8
	var steel := StandardMaterial3D.new()
	# A head painted red, as fire axes are; the edge ground bare.
	steel.albedo_color = Color(0.68, 0.12, 0.08)
	steel.metallic = 0.3
	steel.roughness = 0.5
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color(0.75, 0.76, 0.76)
	edge.metallic = 0.8
	edge.roughness = 0.3
	# Lying flat on the bench: the handle along x, the head at its east end, blade towards the door.
	for part in [[Vector3(-0.05, 0.02, 0), Vector3(0.78, 0.035, 0.045), handle_mat],
			[Vector3(0.33, 0.025, 0.04), Vector3(0.09, 0.05, 0.2), steel],
			[Vector3(0.33, 0.025, 0.145), Vector3(0.11, 0.045, 0.02), edge],
			[Vector3(0.33, 0.025, -0.08), Vector3(0.05, 0.05, 0.05), steel]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		mesh.mesh = box
		mesh.material_override = part[2]
		mesh.position = part[0]
		parent.add_child(mesh)

# --- The guard comes ---

func busy() -> bool:
	return phase != ""

func breath_needed() -> bool:
	return phase == "inside"

func take_axe() -> void:
	if night.state.axe:
		return
	night.state.axe = true
	night.sync_axe()
	axe.set_available(false)
	world.soundscape.cue("pickup", -16)
	night.hud.show_tip("Cây rìu ở ô số 2 · bấm phím 2 để cầm", 4.0)
	_guard_comes()

func _guard_comes() -> void:
	var patrol: Node = night.guard
	var g: Guard = patrol.guard
	patrol.scripted = true
	g.stop()
	g.place(GUARD_FROM, AT_DOOR)
	g.sensing = true
	g.catch_on_sight = true
	g.hunting = false
	phase = "coming"
	breath = 1.0
	let_out = 0.0
	if not g.task_done.is_connected(_on_guard_job):
		g.task_done.connect(_on_guard_job)
	var look_in := HINGE + Vector3(0.55, 0.9, -1.4)
	g.run([
		Guard.goto(AT_DOOR, Guard.WALK),
		Guard.face(look_in),
		Guard.mark("at_door"),
		Guard.wait(SHINE_SECONDS, "look_around", true),
		Guard.act(func() -> void: set_door(true, true)),
		Guard.mark("inside"),
		Guard.walk([IN_DOOR, INSIDE], 1.3),
		Guard.wait(LOOK_SECONDS, "look_around", true),
		Guard.say("Hừm... không có ai.", 2.2),
		Guard.walk([IN_DOOR, AT_DOOR], 1.5),
		Guard.act(func() -> void: set_door(false, true)),
		Guard.mark("outside"),
		Guard.goto(AT_DOOR + Vector3(6.0, 0, 1.2), Guard.WALK),
		Guard.mark("shed_done"),
	])
	night.hud.show_tip("Có tiếng bước chân ngoài nhà kho! Trốn xuống gầm bàn (E)", 4.5)

func _on_guard_job(tag: String) -> void:
	match tag:
		"at_door":
			night.hud.show_tip("Bác ấy đang soi đèn vào · chuẩn bị nín thở (giữ Space)", 3.0)
		"inside":
			phase = "inside"
		"outside":
			phase = "leaving"
			night.hud.show_breath(-1.0, "")
		"shed_done":
			_finish()

func _finish() -> void:
	phase = ""
	night.hud.show_breath(-1.0, "")
	var patrol: Node = night.guard
	patrol.scripted = false
	patrol.start(night.minute(), patrol.guard.global_position)
	finished.emit()

# Back to how `state` says the shed is (start, restore): no scene, door shut, the axe on the bench
# unless it was already got.
func reset(state: Dictionary) -> void:
	phase = ""
	breath = 1.0
	let_out = 0.0
	night.guard.scripted = false
	night.hud.show_breath(-1.0, "")
	set_door(false)
	door_open = 0.0
	door.rotation.y = 0.0
	axe.set_available(not state.axe)

func held() -> bool:
	return test_hold or Input.is_physical_key_pressed(KEY_SPACE)

func _process(delta: float) -> void:
	door_open = move_toward(door_open, door_goal, delta * 1.8)
	door.rotation.y = ease(door_open, -1.6) * PI * 0.5
	if phase == "" or not world.simulation_active() or night.locks_player():
		return
	if phase != "inside":
		breath = minf(1.0, breath + delta * 0.3)
		if phase == "coming" and world.player.is_hidden():
			night.hud.show_breath(breath, "Bác ấy ngay ngoài cửa · sắp phải nín thở (Space)")
		return
	var p: CharacterBody3D = world.player
	if not p.is_hidden():
		night.hud.show_breath(-1.0, "")
		return
	var holding := held() and breath > 0.0
	if holding:
		breath = maxf(0.0, breath - delta / BREATH_SECONDS)
		let_out = 0.0
	else:
		let_out += delta
	night.hud.show_breath(breath, "ĐANG NÍN THỞ · ĐỪNG BUÔNG" if holding else "BÁC ẤY Ở TRONG KHO · GIỮ SPACE ĐỂ NÍN THỞ")
	if let_out >= BREATH_GRACE:
		_heard()

# A breath under the bench, with him a step away: he bends down and looks.
func _heard() -> void:
	var g: Guard = night.guard.guard
	world.progression.subtitle("Bác bảo vệ", "Ai dưới gầm bàn đấy?!", 2.0)
	g.awareness = 1.0
	g._check_caught()
