extends RefCounted
# What runtime_optimizer.gd needs from the old realm_prop_rules.gd (deleted with the spirit world):
# every batch keeps its place, and its category still tells furniture (2) from the rest
# (school_progression.gd clears the lure room's category-2 batches).

static func change_for(_node: Node3D, _school: Node3D) -> Transform3D:
	return Transform3D.IDENTITY

static func category_for(node: Node, school: Node) -> int:
	var path := String(school.get_path_to(node))
	if path.begins_with("Landscape/"):
		return 3
	if path.begins_with("Furniture/fountain/"):
		return 4
	if path.begins_with("Furniture/"):
		return 2
	if path.begins_with("HidingSpots/"):
		return 2
	if path.begins_with("Atmosphere/"):
		return -1
	if path.contains("TransparentWindow"):
		return -1
	return 1
