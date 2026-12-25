extends SceneTree
# What the web store sends: the box (store_deliveries.gd), the courier at Peter's door
# (store_delivery.gd) and the wardrobe in his room (wardrobe.gd), with a stand-in cloud account.
# Uses its own deliveries file; the player's is left alone.
# godot --headless --path . --script tools/validate_store_delivery.gd
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
const Skins := preload("res://scripts/online/skins.gd")
var failures := 0
var checks := 0

class FakeCloud extends Node:
	var worn := "skin-mac-dinh"
	var inventory := ["skin-hoc-tro", "skin-lop-truong"]
	func is_signed_in() -> bool:
		return true
	func owns(item: String) -> bool:
		return inventory.has(item)
	func player_equipped_skin() -> String:
		return worn
	func player_name() -> String:
		return "hocsinh_test"
	func player_money() -> int:
		return 120
	func equip_skin(item: String) -> Dictionary:
		worn = item
		return {"ok": true}

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func run() -> void:
	Deliveries.path = "user://test_store_deliveries.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deliveries.path))
	# The box on its own.
	check(Deliveries.add([{"itemId": "pin", "ok": false}]) == "", "Nothing bought: no box")
	var id := Deliveries.add([{"itemId": "skin-lop-truong", "name": "Áo lớp trưởng", "kind": "skin", "qty": 1, "ok": true},
		{"itemId": "pin", "name": "Pin", "kind": "battery", "qty": 2, "ok": true}])
	check(id != "" and Deliveries.waiting_for("skin-lop-truong") and Deliveries.waiting_for("pin"), "A box for what was bought")
	check(Deliveries.due().is_empty() and not Deliveries.due(Time.get_unix_time_from_system() + Deliveries.DELAY).is_empty(), "The courier comes %d s after the order" % Deliveries.DELAY)
	check(Deliveries.describe(Deliveries.boxes()[0]) == "Áo lớp trưởng, Pin ×2", "What is in it: %s" % Deliveries.describe(Deliveries.boxes()[0]))
	# The house: make the box due now.
	var list := Deliveries.boxes()
	list[0].at = Time.get_unix_time_from_system() - Deliveries.DELAY - 1.0
	var file := ConfigFile.new()
	file.set_value("store", "boxes", list)
	file.save(Deliveries.path)
	var home: Node3D = load("res://scenes/home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	await frames(10)
	home.player.enabled = true
	home.player.global_position = Vector3(4.2, 0.1, 11.5)
	var delivery: Node = home.bridge.get_node_or_null("StoreDelivery")
	check(delivery != null and delivery.mode == "home", "The courier is ready in the house")
	for i in range(240):
		if delivery.state == "waiting":
			break
		await physics_frame
	check(delivery.state == "waiting" and delivery.shipper != null and delivery.shipper.get_node_or_null("Parcel") != null, "He knocks and waits in the doorway with the box")
	check(home.front_door.is_open and not home.interactions.has(home.front_touch) and home.interactions.has(delivery.entry), "The door is open; E at it takes the box")
	check(home.thought.text.contains("Shipper"), "Peter is told: %s" % home.thought.text)
	# Not yet taken: the skin cannot be worn.
	var link: Node = home.bridge.store_link()
	var cloud := FakeCloud.new()
	link.cloud = cloud
	link.add_child(cloud)
	var refused: Dictionary = await link._answer({"type": "store_equip", "itemId": "skin-lop-truong"})
	check(not refused.ok and str(refused.message).contains("đang được giao") and cloud.worn == "skin-mac-dinh", "Before the box is taken the skin is not worn")
	# The wardrobe meanwhile.
	var wardrobe: Control = home.wardrobe
	wardrobe.cloud = cloud
	check(wardrobe.state_of("skin-lop-truong") == "coming" and wardrobe.state_of("skin-hoc-tro") == "owned" and wardrobe.state_of("skin-tham-tu") == "missing" and wardrobe.state_of("skin-mac-dinh") == "worn", "The wardrobe: coming, owned, missing, worn")
	wardrobe.selected = "skin-lop-truong"
	await wardrobe.wear_selected()
	check(cloud.worn == "skin-mac-dinh", "A skin on its way cannot be worn from the wardrobe")
	delivery.receive()
	check(Deliveries.boxes().is_empty() and not Deliveries.waiting_for("skin-lop-truong") and home.thought.text.contains("Đã nhận hàng"), "Taken: %s" % home.thought.text)
	check(home.thought.text.contains("tủ đồ"), "A skin in it: Peter is pointed at the wardrobe")
	await create_timer(1.8).timeout
	check(not home.front_door.is_open and home.interactions.has(home.front_touch) and delivery.shipper == null, "He leaves, the door shuts, the front door works again")
	# Now it is worn.
	var touch: Array = home.interactions.filter(func(entry: Dictionary) -> bool: return entry.label == "Mở tủ đồ")
	check(touch.size() == 1 and touch[0].position.distance_to(wardrobe.SPOT) < 0.01, "The wardrobe is a touch point in Peter's room")
	wardrobe.show()
	wardrobe.selected = "skin-lop-truong"
	wardrobe._fill()
	check(not wardrobe.wear.disabled and wardrobe.preview_name.text == "Áo lớp trưởng" and wardrobe.model != null, "Picked in the wardrobe: shown in 3D, can be worn")
	await wardrobe.wear_selected()
	check(cloud.worn == "skin-lop-truong" and wardrobe.wear.text == "Đang mặc", "Worn from the wardrobe")
	var rows: int = wardrobe.rows.size()
	check(rows == Skins.SKINS.size() and Skins.SKINS.has("skin-ong-gia-noel"), "Every skin is listed, Ông già Noel too (%d)" % rows)
	wardrobe.close()
	check(not wardrobe.visible and home.player.enabled, "Closed: Peter walks again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deliveries.path))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
