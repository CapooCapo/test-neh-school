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
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)
