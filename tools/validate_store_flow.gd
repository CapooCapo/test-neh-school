extends SceneTree
# The whole web store flow with the game in Peter's house (run by hub/test/store_flow.js, which
# starts the web stack and buys on the page): the courier knocks, E takes the box, then the skin
# can be worn. NEH_STORE_DEMO=1: a pretend wallet; deliveries go to a file of the test's own.
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")
func say(text: String) -> void:
	print(text)
func run() -> void:
	Deliveries.path = "user://test_store_flow_deliveries.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deliveries.path))
	var home: Node3D = load("res://scenes/home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	home.bridge.set_process(true)
	for i in range(30): await physics_frame
	home.player.enabled = true
	var delivery: Node = home.bridge.get_node("StoreDelivery")
	say("READY")
	# The courier keeps wall-clock time (8 s after the order); headless frames run faster.
	for i in range(120):
		if delivery.state == "waiting": break
		await create_timer(0.5).timeout
	say("COURIER %s %s" % [delivery.state, Deliveries.describe(delivery.box)])
	delivery.receive()
	say("TAKEN %s" % str(Deliveries.waiting().is_empty()))
	for i in range(60):
		if home.bridge.store != null and home.bridge.store.cloud != null and home.bridge.store.cloud.player_equipped_skin() == "skin-ong-gia-noel": break
		await create_timer(0.5).timeout
	var wardrobe: Control = home.wardrobe
	wardrobe.cloud = home.bridge.store.cloud
	say("WORN %s wardrobe=%s" % [home.bridge.store.cloud.player_equipped_skin(), wardrobe.state_of("skin-ong-gia-noel")])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deliveries.path))
	quit()
