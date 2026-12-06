extends SceneTree
# Props must not be buried in the buildings: no scooter parked on the street overlaps a building plot.
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	var builder = town.builder
	var stuck := 0
	for transform in builder.street_scooters:
		if not builder.scooter_clear(transform):
			stuck += 1
	check(builder.street_scooters.size() > 80, "the street still has scooters parked (%d)" % builder.street_scooters.size())
	check(stuck == 0, "none of them is inside a building (%d stuck)" % stuck)
	# Tables and chairs are solid: walking at a table from any side is stopped before reaching it.
	for _n in range(3):
		await physics_frame
	var player: CharacterBody3D = town.player
	var blocked := 0
	var tried := 0
	for table in builder.tables.filter(func(t): return t.get("stall", false)) + builder.tables.slice(0, 4):
		var centre: Vector3 = table.frame.origin
		for angle in [0.4, 2.0, 3.6, 5.1]:
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			var start := Transform3D(Basis.IDENTITY, centre + dir * 2.2 + Vector3.UP * (player.global_position.y - town.plan.ground(Vector2(player.global_position.x, player.global_position.z)) + 0.05))
			tried += 1
			if player.test_move(start, -dir * 2.2):
				blocked += 1
	check(tried > 0 and blocked == tried, "walking into a table set is blocked (%d/%d)" % [blocked, tried])
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)
