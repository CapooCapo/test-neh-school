extends SceneTree
# The game's side of hub/test/store_bulk.js: in Peter's house, every courier that comes is let in
# and his box taken; what each box held is printed. Pretend wallet (NEH_STORE_DEMO=1).
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")
func run() -> void:
	var home: Node3D = load("res://scenes/home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	home.bridge.set_process(true)
	for i in range(30): await physics_frame
	home.player.enabled = true
	var delivery: Node = home.bridge.get_node("StoreDelivery")
	print("READY")
	# Up to 90 s of wall-clock time: take every box that comes; stop once the hub says it is done.
	var quiet := 0.0
	while quiet < 90.0:
		if delivery.state == "waiting":
			var lines: Array = delivery.box.lines.map(func(l: Dictionary) -> String: return "%s*%d" % [l.itemId, l.qty])
			print("BOX ", ",".join(lines))
			delivery.receive()
			print("TAKEN left=%d" % Deliveries.boxes().size())
		if FileAccess.file_exists("user://store_bulk_done"):
			break
		await create_timer(0.5).timeout
		quiet += 0.5
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://store_bulk_done"))
	quit()
