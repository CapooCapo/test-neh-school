extends SceneTree
# The rider on Peter's scooter wears the skin last worn (skins.gd worn/remember, town_world.gd
# _seat_rider), the Santa costume included, and changes clothes when the skin changes in town.
# Uses its own worn-skin file. godot --headless --path . --script tools/validate_rider_skin.gd
const Skins := preload("res://scripts/online/skins.gd")
var failures := 0
var checks := 0
func _initialize() -> void:
	preload("res://scripts/game_progress.gd").recording = false
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)
func run() -> void:
	Skins.worn_path = "user://test_rider_worn_skin.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Skins.worn_path))
	Skins._worn = ""
	check(Skins.worn() == Skins.DEFAULT_SKIN, "Nothing worn yet: the default")
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	for i in range(60): await process_frame
	var p: CharacterBody3D = town.player
	check(p.rider.look == town.RIDER_LOOK, "Default skin: Peter's everyday rider (%s)" % p.rider.look)
	Skins.remember("skin-ong-gia-noel")
	for i in range(5): await process_frame
	check(p.rider.look == "Male_Adult_14:santa" and p.rider.find_child("Costume", true, false) != null, "Santa worn: the rider in red with hat and beard")
	p.enabled = true
	p.global_position = Vector3(p.bike.global_position.x + 0.5, p.global_position.y, p.bike.global_position.z)
	p.toggle_bike()
	check(p.riding() and p.rider.visible, "Riding: the rider is seen")
	Skins.remember("skin-bac-bao-ve")
	for i in range(5): await process_frame
	check(p.rider.look == "Security_Male_01" and p.rider.visible and p.rider.get_parent() == p.bike, "Changed while riding: the new skin, still on the bike")
	Skins._worn = ""
	check(Skins.worn() == "skin-bac-bao-ve", "Kept on this machine for next time")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Skins.worn_path))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
