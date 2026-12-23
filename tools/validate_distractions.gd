extends SceneTree
# The shelves of Night 1 (scripts/cement/distractions.gd): who comes when one is pushed over, the
# hall stays open, each shelf once, and what a restore gives back.
# godot --headless --path . --fixed-fps 60 --script tools/validate_distractions.gd
const Distractions := preload("res://scripts/cement/distractions.gd")
const Gear := preload("res://scripts/night_gear.gd")
# Upstairs in the far wing, off every route.
const AWAY := Vector3(-23.5, 3.95, 30.0)
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	print(("PASS" if condition else "FAIL"), " / ", label)
	if not condition: failures += 1

func frames(count: int) -> void:
	for i in range(count): await physics_frame

# Runs until `done`, at most `seconds`; returns how long it took, or -1.
func wait_for(done: Callable, seconds: float) -> float:
	for i in range(roundi(seconds * 60)):
		if done.call(): return i / 60.0
		await physics_frame
	return -1.0

func run() -> void:
	# An empty bag whatever the save holds; the real save is put back after.
	var backup := FileAccess.get_file_as_bytes(Gear.PATH)
	Gear.write(Gear.fresh())
	set_meta("cement_night", true)
	var school: Node3D = load("res://scenes/school_runtime.tscn").instantiate()
	root.add_child(school)
	current_scene = school
	await frames(30)
	var night: Node = school.cement_night
	var cams: Node = night.cameras
	var d: Node = night.distractions
	var player: CharacterBody3D = school.player
	var patrol: Node3D = night.guard.guard
	var seated := func() -> bool: return cams.watcher_state == cams.Watcher.SEATED
	var fail_again := func() -> void:
		night._fail("test")
		await frames(roundi(night.FAIL_SECONDS * 60) + 10)
		player.global_position = AWAY
	night.tip_index = 99
	night.guard.next_out = INF
	player.flashlight.hide()
	player.global_position = AWAY
	night._save("start")

	# The shelves: whoever is near comes, the hall stays open.
	night.guard.start(night.minute(), Vector3(-10.0, 0.05, 7.5))
	night.guard.next_out = INF
	var shelf: Vector3 = Distractions.SHELVES.hall_a
	player.global_position = shelf + Vector3(1.5, 0.05, 1.0)
	d.shelves.hall_a.item.interact(player)
	player.global_position = AWAY
	await frames(40)
	var pivot: Node3D = d.shelves.hall_a.pivot
	check(pivot.global_basis.y.x < -0.99, "It goes over along the wall, away from whoever pushed it")
	var space := school.get_world_3d().direct_space_state
	var gap := PhysicsShapeQueryParameters3D.new()
	var body := BoxShape3D.new()
	body.size = Vector3(5.0, 1.6, 1.2)
	gap.shape = body
	gap.transform.origin = Vector3(10.0, 1.0, 7.9)
	gap.collision_mask = 1
	gap.exclude = [player.get_rid()]
	check(space.intersect_shape(gap, 1).is_empty(), "Beside it the hall is still open")
	var took := await wait_for(func() -> bool: return patrol.global_position.distance_to(shelf) < 3.0, 30.0)
	check(took > 0.0, "The guard down the hall comes to look (%.0f s)" % took)
	check(seated.call(), "Too far off for the watcher")
	check(not d.shelves.hall_a.item.visible and d.shelves.hall_b.item.visible, "Each shelf once")

	# Caught: everything as it was at the save.
	await fail_again.call()
	check(night.state.shelves.is_empty() and is_equal_approx(pivot.global_basis.y.y, 1.0) and d.shelves.hall_a.item.visible, "Restored: the shelf can be pushed again")
	d.shelves.hall_b.item.interact(player)
	await frames(40)
	night._save("used")
	await fail_again.call()
	check(absf(d.shelves.hall_b.pivot.global_basis.y.x) > 0.99 and not d.shelves.hall_b.item.visible, "A shelf that was down at the save is down again")
	check(night.fail_clock < 0.0, "Nobody was caught by any of it")
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Gear.PATH))
	else:
		FileAccess.open(Gear.PATH, FileAccess.WRITE).store_buffer(backup)
	print("RESULT / %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
