extends Node
# The courier who brings what was bought on the web store (store_deliveries.gd), a few seconds after
# the order, in Peter's house or in the town. E takes the box; only then is a skin in it worn.
#   home · a knock, the front door opens, the courier waits in the doorway; E at the door takes it.
#   town · the courier walks up from behind and follows until E is pressed next to him.
# Elsewhere (the school at night) the box waits for the next time Peter is home or in town.
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
const LOOK := "Male_Adult_06"
const WALK_SPEED := 1.7
const STOP_AT := 1.3
const LABEL := "Nhận hàng NEH Store"
var world: Node3D
var mode := ""
var state := ""
var box := {}
var shipper: Node3D
var parcel: Node3D
var entry := {}
var clock := 1.0
var knock: AudioStreamPlayer
var pickup: AudioStreamPlayer

static func mode_of(scene: Node) -> String:
	var path := scene.scene_file_path
	if path.ends_with("home.tscn"): return "home"
	if path.ends_with("town.tscn"): return "town"
	return ""

func setup(scene: Node3D, kind: String) -> void:
	world = scene
	mode = kind
	name = "StoreDelivery"
	knock = AudioStreamPlayer.new()
	knock.stream = load("res://assets/audio/door.wav")
	add_child(knock)
	pickup = AudioStreamPlayer.new()
	pickup.stream = load("res://assets/audio/pickup.wav")
	add_child(pickup)

func _process(delta: float) -> void:
	if state == "":
		clock -= delta
		if clock > 0.0:
			return
		clock = 1.0
		if _free_to_come():
			var next := Deliveries.due()
			if not next.is_empty():
				_arrive(next)
		return
	if mode == "town" and state in ["coming", "waiting"]:
		_follow(delta)
	if not entry.is_empty() and shipper != null:
		entry.position = shipper.global_position + Vector3.UP if mode == "town" else entry.position

func _free_to_come() -> bool:
	var player: Node = world.get("player")
	if player == null or not player.enabled:
		return false
	var story: Node = world.get("story")
	if story != null and story.has_method("talking_now") and story.talking_now(): return false
	if story != null and story.has_method("blocking") and story.blocking(): return false
	return true

func _arrive(next: Dictionary) -> void:
	box = next
	shipper = preload("res://scripts/humanoid_model.gd").new()
	shipper.look = LOOK
	shipper.target_height = 1.72
	world.add_child(shipper)
	parcel = _parcel()
	shipper.add_child(parcel)
	if mode == "home":
		var door: Array = world.FRONT_DOOR
		shipper.global_position = Vector3((door[0] + door[1]) * 0.5, 0.0, world.DEPTH + 0.5)
		shipper.rotation.y = PI
		world.front_door.set_open(true)
		world.interactions.erase(world.front_touch)
		entry = {"position": world.front_touch.position, "label": LABEL, "action": receive}
		world.interactions.append(entry)
		knock.play()
		world.think("Có người gõ cửa. Shipper Siêu Siêu Tốc giao hàng NEH Store, xuống cửa chính nhận nhé.", 6.0)
		state = "waiting"
	else:
		var player: Node3D = world.player
		var ahead := -player.global_basis.z
		ahead.y = 0.0
		ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
		shipper.global_position = player.global_position - ahead * 9.0
		entry = {"position": shipper.global_position + Vector3.UP, "label": LABEL, "action": receive, "urgent": true}
		world.interactions.append(entry)
		world.hud.show_hint("Shipper Siêu Siêu Tốc đang mang hàng NEH Store tới · lại gần bấm E để nhận", 7.0)
		state = "coming"
		shipper.animation.play("walk")

# In town he keeps up with Peter until he is next to him.
func _follow(delta: float) -> void:
	var player: Node3D = world.player
	var to := player.global_position - shipper.global_position
	to.y = 0.0
	var gap := to.length()
	if gap > 0.05:
		shipper.rotation.y = atan2(to.x, to.z)
	if gap > STOP_AT:
		shipper.global_position += to.normalized() * minf(WALK_SPEED * (2.0 if gap > 12.0 else 1.0) * delta, gap - STOP_AT)
		shipper.global_position.y = player.global_position.y
		if state != "coming":
			state = "coming"
			shipper.animation.play("walk")
	elif state != "waiting":
		state = "waiting"
		shipper.animation.play("idle")

func receive() -> void:
	if box.is_empty():
		return
	var taken := Deliveries.take(str(box.id))
	world.interactions.erase(entry)
	entry = {}
	pickup.play()
	if parcel != null:
		parcel.queue_free()
	var has_skin: bool = taken.get("lines", []).any(func(line: Dictionary) -> bool: return line.kind == "skin")
	var what := Deliveries.describe(taken)
	var next := "Mở tủ đồ trong phòng ngủ để mặc." if has_skin else "Đồ dùng đã vào túi NEH School Online."
	if mode == "home":
		world.think("Đã nhận hàng: %s. %s" % [what, next], 6.0)
	else:
		world.hud.show_hint("Đã nhận hàng NEH Store: %s · %s" % [what, "Về nhà mở tủ đồ để mặc, hoặc mặc ngay trên NEH Store." if has_skin else next], 7.0)
	box = {}
	state = "leaving"
	_leave()

func _leave() -> void:
	if mode == "town":
		shipper.rotation.y += PI
		shipper.animation.play("walk")
		var away := shipper.global_position - shipper.global_basis.z * -6.0
		create_tween().tween_property(shipper, "global_position", Vector3(away.x, shipper.global_position.y, away.z), 3.5)
	await get_tree().create_timer(3.6 if mode == "town" else 1.4).timeout
	if mode == "home":
		world.front_door.set_open(false)
		if not world.interactions.has(world.front_touch):
			world.interactions.append(world.front_touch)
	if is_instance_valid(shipper):
		shipper.queue_free()
	shipper = null
	state = ""
	clock = 2.0

# A taped cardboard box, held in front of his chest.
func _parcel() -> Node3D:
	var held := Node3D.new()
	held.name = "Parcel"
	held.position = Vector3(0, 1.02, 0.3)
	var card := StandardMaterial3D.new()
	card.albedo_color = Color(0.66, 0.5, 0.32)
	card.roughness = 0.95
	var tape := StandardMaterial3D.new()
	tape.albedo_color = Color(0.25, 0.62, 0.58)
	for part in [[Vector3(0.42, 0.28, 0.32), Vector3.ZERO, card], [Vector3(0.43, 0.04, 0.33), Vector3.ZERO, tape], [Vector3(0.06, 0.285, 0.33), Vector3.ZERO, tape]]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.position = part[1]
		piece.material_override = part[2]
		held.add_child(piece)
	return held
