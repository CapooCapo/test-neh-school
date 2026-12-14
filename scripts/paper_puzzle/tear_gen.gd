extends RefCounted
# Procedural fragmentation: Voronoi cells of jittered seed points, clipped to the paper rectangle.
# The rectangle's outer boundary is never torn. Every boundary between two fragments is roughened
# ONCE and used by both neighbours, so fragments tile the paper with no gap and no overlap.
const Seeds := preload("res://scripts/paper_puzzle/pp_seeds.gd")
const WELD := 0.01

static func default_config() -> Dictionary:
	return {
		"width": 210.0, "height": 297.0,
		"count": 14,
		"size_variation": 0.8,
		"irregularity": 0.6,
		"edge_roughness": 0.6,
		"min_area": 0.35,
		"max_area": 2.6,
		"tries": 30,
	}

# Returns {} if no valid pattern was found within "tries" attempts.
# Result: {seed, attempt, width, height, config,
#   pieces: [{id, polygon, center, area, neighbors, boundaries, seed_point}],
#   boundaries: {"lo-hi": {id, a, b, points}}}
static func generate(config: Dictionary, tear_seed: int) -> Dictionary:
	var cfg: Dictionary = default_config()
	cfg.merge(config, true)
	for attempt in range(int(cfg["tries"])):
		var result: Dictionary = _attempt(cfg, tear_seed, attempt)
		if not result.is_empty():
			return result
	return {}

static func _clip(poly: Array, si: Vector2, sj: Vector2, j: int) -> Array:
	var mid: Vector2 = (si + sj) * 0.5
	var d: Vector2 = sj - si
	var out: Array = []
	var n: int = poly.size()
	for k in range(n):
		var a: Vector2 = poly[k][0]
		var la: int = poly[k][1]
		var b: Vector2 = poly[(k + 1) % n][0]
		var da: float = (a - mid).dot(d)
		var db: float = (b - mid).dot(d)
		var a_in: bool = da <= 0.0
		var b_in: bool = db <= 0.0
		if a_in and b_in:
			out.append([a, la])
		elif a_in and not b_in:
			out.append([a, la])
			out.append([a.lerp(b, da / (da - db)), j])
		elif (not a_in) and b_in:
			out.append([a.lerp(b, da / (da - db)), la])
	return out

static func _weld(p: Vector2, table: Array) -> int:
	for i in range(table.size()):
		var q: Vector2 = table[i]
		if absf(p.x - q.x) < WELD and absf(p.y - q.y) < WELD:
			return i
	table.append(p)
	return table.size() - 1

static func polygon_area(poly: PackedVector2Array) -> float:
	var s: float = 0.0
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5

static func polygon_centroid(poly: PackedVector2Array) -> Vector2:
	var area: float = polygon_area(poly)
	if absf(area) < 0.000001:
		return poly[0]
	var cx: float = 0.0
	var cy: float = 0.0
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var cr: float = a.x * b.y - b.x * a.y
		cx += (a.x + b.x) * cr
		cy += (a.y + b.y) * cr
	return Vector2(cx, cy) / (6.0 * area)

static func _cross(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)

static func _crosses(p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2) -> bool:
	var d1: float = _cross(p3, p4, p1)
	var d2: float = _cross(p3, p4, p2)
	var d3: float = _cross(p1, p2, p3)
	var d4: float = _cross(p1, p2, p4)
	return d1 * d2 < 0.0 and d3 * d4 < 0.0

static func is_simple(poly: PackedVector2Array) -> bool:
	var n: int = poly.size()
	for i in range(n):
		for j in range(i + 2, n):
			if i == 0 and j == n - 1:
				continue
			if _crosses(poly[i], poly[(i + 1) % n], poly[j], poly[(j + 1) % n]):
				return false
	return true

static func _roughen(a: Vector2, b: Vector2, rng: RandomNumberGenerator, irregularity: float, roughness: float, W: float, H: float) -> PackedVector2Array:
	var length: float = a.distance_to(b)
	var out := PackedVector2Array()
	if length < 0.0001:
		return out
	var n: int = maxi(3, int(length / (18.0 - 12.0 * roughness)))
	var amp: float = minf(irregularity * length * 0.5, 0.12 * length * (0.5 + irregularity))
	var dir: Vector2 = (b - a) / length
	var normal := Vector2(-dir.y, dir.x)
	for k in range(1, n):
		var t: float = (float(k) + rng.randf_range(-0.3, 0.3)) / float(n)
		var taper: float = pow(sin(PI * t), 0.6)
		var side: float = 1.0 if k % 2 == 1 else -1.0
		if rng.randf() >= 0.8:
			side = -side
		var d: float = amp * taper * rng.randf_range(0.2, 1.0) * side
		var q: Vector2 = a.lerp(b, t) + normal * d
		out.append(Vector2(clampf(q.x, 0.05, W - 0.05), clampf(q.y, 0.05, H - 0.05)))
	return out

static func _attempt(cfg: Dictionary, tear_seed: int, attempt: int) -> Dictionary:
	var W: float = cfg["width"]
	var H: float = cfg["height"]
	var count: int = maxi(2, int(cfg["count"]))
	var variation: float = clampf(float(cfg["size_variation"]), 0.0, 1.0)
	var irregularity: float = clampf(float(cfg["irregularity"]), 0.0, 1.0) * pow(0.92, float(attempt))
	var roughness: float = clampf(float(cfg["edge_roughness"]), 0.0, 1.0)
	var rng: RandomNumberGenerator = Seeds.rng(tear_seed, attempt)

	var cols: int = maxi(1, roundi(sqrt(float(count) * W / H)))
	var rows: int = maxi(1, ceili(float(count) / float(cols)))
	var cw: float = W / float(cols)
	var ch: float = H / float(rows)
	var cells: Array = []
	for r in range(rows):
		for c in range(cols):
			cells.append(Vector2i(c, r))
	for i in range(cells.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	cells = cells.slice(0, count)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var seeds: Array = []
	for cell in cells:
		var jx: float = rng.randf_range(-1.0, 1.0) * variation * 0.45 * cw
		var jy: float = rng.randf_range(-1.0, 1.0) * variation * 0.45 * ch
		seeds.append(Vector2((float(cell.x) + 0.5) * cw + jx, (float(cell.y) + 0.5) * ch + jy))

	# Voronoi cells by clipping the rectangle with each bisector. Edge labels = neighbour id, -1 = paper border.
	var table: Array = []
	var cell_ids: Array = []
	var cell_labels: Array = []
	for i in range(count):
		var poly: Array = [[Vector2(0, 0), -1], [Vector2(W, 0), -1], [Vector2(W, H), -1], [Vector2(0, H), -1]]
		for j in range(count):
			if j != i:
				poly = _clip(poly, seeds[i], seeds[j], j)
		var ids: Array = []
		var labs: Array = []
		for entry in poly:
			var vid: int = _weld(entry[0], table)
			if not ids.is_empty() and ids[ids.size() - 1] == vid:
				labs[labs.size() - 1] = entry[1]
				continue
			ids.append(vid)
			labs.append(entry[1])
		if ids.size() > 1 and ids[0] == ids[ids.size() - 1]:
			ids.pop_back()
			labs.pop_back()
		if ids.size() < 3:
			return {}
		cell_ids.append(ids)
		cell_labels.append(labs)

	var mean_area: float = W * H / float(count)
	for i in range(count):
		var verts := PackedVector2Array()
		for vid in cell_ids[i]:
			verts.append(table[vid])
		var a: float = absf(polygon_area(verts))
		if a < float(cfg["min_area"]) * mean_area or a > float(cfg["max_area"]) * mean_area:
			return {}

	# Both neighbours must list the same boundary with the same end points.
	var seen: Dictionary = {}
	for i in range(count):
		var ids: Array = cell_ids[i]
		for k in range(ids.size()):
			var lab: int = cell_labels[i][k]
			if lab < 0:
				continue
			var key := "%d-%d" % [mini(i, lab), maxi(i, lab)]
			var a_id: int = ids[k]
			var b_id: int = ids[(k + 1) % ids.size()]
			var ends: String = "%d,%d" % [mini(a_id, b_id), maxi(a_id, b_id)]
			if not seen.has(key):
				seen[key] = []
			seen[key].append([i, ends])
	for key in seen:
		var entries: Array = seen[key]
		if entries.size() != 2 or entries[0][1] != entries[1][1] or entries[0][0] == entries[1][0]:
			return {}

	# Shared boundaries, roughened once from a canonical direction (lower vertex id to higher).
	var boundaries: Dictionary = {}
	var pieces: Array = []
	for i in range(count):
		var ids: Array = cell_ids[i]
		var poly := PackedVector2Array()
		var nbrs: Array = []
		var bids: Array = []
		for k in range(ids.size()):
			var a_id: int = ids[k]
			var b_id: int = ids[(k + 1) % ids.size()]
			var lab: int = cell_labels[i][k]
			poly.append(table[a_id])
			if lab < 0:
				continue
			var key := "%d-%d" % [mini(i, lab), maxi(i, lab)]
			if not boundaries.has(key):
				var ca: int = mini(a_id, b_id)
				var cb: int = maxi(a_id, b_id)
				var brng: RandomNumberGenerator = Seeds.rng(tear_seed, mini(i, lab), maxi(i, lab), attempt)
				var mid_points: PackedVector2Array = _roughen(table[ca], table[cb], brng, irregularity, roughness, W, H)
				var full := PackedVector2Array()
				full.append(table[ca])
				full.append_array(mid_points)
				full.append(table[cb])
				boundaries[key] = {"id": key, "a": mini(i, lab), "b": maxi(i, lab), "points": full, "from": ca}
			var pts: PackedVector2Array = boundaries[key]["points"]
			var forward: bool = a_id == int(boundaries[key]["from"])
			if forward:
				for m in range(1, pts.size() - 1):
					poly.append(pts[m])
			else:
				for m in range(pts.size() - 2, 0, -1):
					poly.append(pts[m])
			if not nbrs.has(lab):
				nbrs.append(lab)
			bids.append(key)
		if not is_simple(poly):
			return {}
		nbrs.sort()
		pieces.append({
			"id": i, "polygon": poly, "center": polygon_centroid(poly), "area": absf(polygon_area(poly)),
			"neighbors": nbrs, "boundaries": bids, "seed_point": seeds[i],
		})
	var total: float = 0.0
	for piece in pieces:
		total += float(piece["area"])
	if absf(total - W * H) > 0.01:
		return {}
	return {"ok": true, "seed": tear_seed, "attempt": attempt, "width": W, "height": H, "config": cfg, "pieces": pieces, "boundaries": boundaries}

# Independent check of a generated pattern. Returns {ok, errors}.
static func validate(result: Dictionary) -> Dictionary:
	var errors: Array = []
	if result.is_empty():
		return {"ok": false, "errors": ["empty result"]}
	var W: float = result["width"]
	var H: float = result["height"]
	var total: float = 0.0
	for piece in result["pieces"]:
		var poly: PackedVector2Array = piece["polygon"]
		total += absf(polygon_area(poly))
		if not is_simple(poly):
			errors.append("piece %d self-intersects" % int(piece["id"]))
		for p in poly:
			if p.x < -0.001 or p.y < -0.001 or p.x > W + 0.001 or p.y > H + 0.001:
				errors.append("piece %d leaves the paper" % int(piece["id"]))
				break
		for n in piece["neighbors"]:
			if not result["pieces"][n]["neighbors"].has(int(piece["id"])):
				errors.append("adjacency %d-%d is not symmetric" % [int(piece["id"]), int(n)])
	if absf(total - W * H) > 0.01:
		errors.append("area %.4f differs from paper %.4f" % [total, W * H])
	for key in result["boundaries"]:
		var b: Dictionary = result["boundaries"][key]
		var users: int = 0
		for piece in result["pieces"]:
			if piece["boundaries"].has(key):
				users += 1
		if users != 2:
			errors.append("boundary %s used by %d pieces" % [key, users])
		var pts: PackedVector2Array = b["points"]
		for q in pts:
			var on_border: bool = absf(q.x) < 0.001 or absf(q.y) < 0.001 or absf(q.x - W) < 0.001 or absf(q.y - H) < 0.001
			if on_border and q != pts[0] and q != pts[pts.size() - 1]:
				errors.append("tear %s touches the paper border" % key)
				break
	return {"ok": errors.is_empty(), "errors": errors}
