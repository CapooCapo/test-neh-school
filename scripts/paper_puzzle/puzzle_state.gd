extends RefCounted
# Stage 6 logic, no nodes. Every fragment stores its own table position and rotation. Matching uses the
# ORIGINAL geometric relationship between neighbours (centre offsets), never the picture. Fragments that
# snap are merged into one group that moves and rotates as one rigid body.
# Table coordinates are millimetres; a fragment's position is where its original centre currently is.
var pieces: Dictionary = {}     # int -> {"pos": Vector2, "rot": float, "group": int}
var centers: Dictionary = {}    # int -> Vector2, original paper centre
var neighbors: Dictionary = {}  # int -> Array[int]
var snap_tolerance: float = 6.0
var rotation_tolerance: float = deg_to_rad(12.0)
var origin: Vector2 = Vector2(0, -148.5)  # table position of the paper's top-left corner when assembled
var scatter_seed: int = 1
var scatter_area: Rect2 = Rect2(-60, -250, 560, 500)

func _init(tear: Dictionary, snap_tol: float = 6.0, rot_tol_deg: float = 12.0) -> void:
	snap_tolerance = snap_tol
	rotation_tolerance = deg_to_rad(rot_tol_deg)
	for piece in tear["pieces"]:
		var id: int = piece["id"]
		centers[id] = piece["center"]
		neighbors[id] = piece["neighbors"]
		pieces[id] = {"pos": piece["center"], "rot": 0.0, "group": id}

func group_of(id: int) -> int:
	return int(pieces[id]["group"])

func group_members(gid: int) -> Array:
	var out: Array = []
	for id in pieces:
		if int(pieces[id]["group"]) == gid:
			out.append(int(id))
	out.sort()
	return out

func group_count() -> int:
	var seen: Dictionary = {}
	for id in pieces:
		seen[pieces[id]["group"]] = true
	return seen.size()

func is_complete() -> bool:
	return group_count() == 1

# Random loose layout. Every fragment gets its own position and rotation and its own group.
func scatter(seed_value: int, area: Rect2 = Rect2()) -> void:
	scatter_seed = seed_value
	if area.size != Vector2.ZERO:
		scatter_area = area
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ids: Array = pieces.keys()
	ids.sort()
	for id in ids:
		pieces[id]["pos"] = Vector2(rng.randf_range(scatter_area.position.x, scatter_area.end.x), rng.randf_range(scatter_area.position.y, scatter_area.end.y))
		pieces[id]["rot"] = rng.randf_range(-PI, PI)
		pieces[id]["group"] = id

func reset() -> void:
	scatter(scatter_seed)

# Puts every fragment at its original place and merges everything into one group.
func reconstruct() -> void:
	for id in pieces:
		pieces[id]["pos"] = origin + Vector2(centers[id])
		pieces[id]["rot"] = 0.0
		pieces[id]["group"] = 0

func move_group(gid: int, delta: Vector2) -> void:
	for id in group_members(gid):
		pieces[id]["pos"] = Vector2(pieces[id]["pos"]) + delta

func rotate_group(gid: int, angle: float, pivot: Vector2) -> void:
	for id in group_members(gid):
		var p: Dictionary = pieces[id]
		p["pos"] = pivot + (Vector2(p["pos"]) - pivot).rotated(angle)
		p["rot"] = wrapf(float(p["rot"]) + angle, -PI, PI)

# Is fragment m (from one group) at the right place relative to its original neighbour n?
func aligned(m: int, n: int) -> bool:
	var pm: Dictionary = pieces[m]
	var pn: Dictionary = pieces[n]
	var expected: Vector2 = Vector2(pn["pos"]) + (Vector2(centers[m]) - Vector2(centers[n])).rotated(float(pn["rot"]))
	var dist: float = Vector2(pm["pos"]).distance_to(expected)
	var drot: float = absf(angle_difference(float(pm["rot"]), float(pn["rot"])))
	return dist <= snap_tolerance and drot <= rotation_tolerance

# Called when the player lets go of fragment id. Snaps and merges as long as something fits.
# Returns how many merges happened.
func try_snap(id: int) -> int:
	var merged: int = 0
	var changed: bool = true
	while changed:
		changed = false
		var gid: int = group_of(id)
		for m in group_members(gid):
			for n in neighbors[m]:
				if group_of(n) == gid:
					continue
				if aligned(m, n):
					_snap_group_to(m, n)
					_merge(gid, group_of(n))
					merged += 1
					changed = true
					break
			if changed:
				break
	return merged

# Moves m's whole group rigidly so that m sits exactly where n's original neighbour relation says.
func _snap_group_to(m: int, n: int) -> void:
	var pm: Dictionary = pieces[m]
	var pn: Dictionary = pieces[n]
	var target: Vector2 = Vector2(pn["pos"]) + (Vector2(centers[m]) - Vector2(centers[n])).rotated(float(pn["rot"]))
	var d_rot: float = angle_difference(float(pm["rot"]), float(pn["rot"]))
	var pivot: Vector2 = pm["pos"]
	for k in group_members(int(pm["group"])):
		var pk: Dictionary = pieces[k]
		pk["pos"] = target + (Vector2(pk["pos"]) - pivot).rotated(d_rot)
		pk["rot"] = wrapf(float(pk["rot"]) + d_rot, -PI, PI)

func _merge(moving_group: int, stationary_group: int) -> void:
	for id in pieces:
		if int(pieces[id]["group"]) == moving_group:
			pieces[id]["group"] = stationary_group

func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for id in pieces:
		var p: Dictionary = pieces[id]
		out[str(id)] = [Vector2(p["pos"]).x, Vector2(p["pos"]).y, float(p["rot"]), int(p["group"])]
	return {"pieces": out, "scatter_seed": scatter_seed}

func from_dict(data: Dictionary) -> void:
	scatter_seed = int(data.get("scatter_seed", scatter_seed))
	var src: Dictionary = data["pieces"]
	for key in src:
		var id: int = int(key)
		if not pieces.has(id):
			continue
		var a: Array = src[key]
		pieces[id]["pos"] = Vector2(float(a[0]), float(a[1]))
		pieces[id]["rot"] = float(a[2])
		pieces[id]["group"] = int(a[3])
