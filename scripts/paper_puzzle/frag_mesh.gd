extends RefCounted
# Stage 4 and 5. Turns one fragment polygon into an independent 3D mesh: front, back and side walls.
# Paper (x, y) in millimetres maps to local (x, 0, y) minus the fragment centre, times "scale".
# UVs are u = x / W and v = y / H in ORIGINAL paper coordinates, so every fragment samples the same
# document texture at its own original place.
const Seeds := preload("res://scripts/paper_puzzle/pp_seeds.gd")
const EDGE := 0.001

# Result: {ok, mesh: ArrayMesh, roles: Array[String] (one per surface: front/back/torn/border),
#          local_polygon: PackedVector2Array (mm, relative to the centre), error}
static func build(piece: Dictionary, W: float, H: float, thickness: float, edge_jitter: float, scale: float = 1.0) -> Dictionary:
	var poly: PackedVector2Array = _clean(piece["polygon"])
	var center: Vector2 = piece["center"]
	var local := PackedVector2Array()
	for p in poly:
		local.append(p - center)
	var tri: PackedInt32Array = Geometry2D.triangulate_polygon(local)
	if tri.is_empty():
		return {"ok": false, "error": "triangulation failed", "roles": [], "local_polygon": local}
	var n: int = poly.size()
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	var uvs := PackedVector2Array()
	var half: float = thickness * 0.5
	for i in range(n):
		var jitter: float = 0.0
		if not _on_border(poly[i], W, H):
			jitter = (_hash01(poly[i]) * 2.0 - 1.0) * edge_jitter * thickness
		top.append(Vector3(local[i].x, half + jitter, local[i].y) * scale)
		bottom.append(Vector3(local[i].x, -half, local[i].y) * scale)
		uvs.append(Vector2(poly[i].x / W, poly[i].y / H))
	var area_sign: float = 1.0 if _signed_area(local) > 0.0 else -1.0

	var mesh := ArrayMesh.new()
	var roles: Array = []
	# Front: normal +Y.
	var front_idx := PackedInt32Array()
	var back_idx := PackedInt32Array()
	for t in range(0, tri.size(), 3):
		var a: int = tri[t]
		var b: int = tri[t + 1]
		var c: int = tri[t + 2]
		if Plane(top[a], top[b], top[c]).normal.y < 0.0:
			var tmp: int = b
			b = c
			c = tmp
		front_idx.append_array(PackedInt32Array([a, b, c]))
		back_idx.append_array(PackedInt32Array([a, c, b]))
	var up := PackedVector3Array()
	var down := PackedVector3Array()
	for _i in range(n):
		up.append(Vector3.UP)
		down.append(Vector3.DOWN)
	_add_surface(mesh, top, up, uvs, front_idx)
	roles.append("front")
	# Back: same vertices at the bottom, reversed winding, normal -Y. Checked against the plane normal.
	var back_fixed := PackedInt32Array()
	for t in range(0, back_idx.size(), 3):
		var a: int = back_idx[t]
		var b: int = back_idx[t + 1]
		var c: int = back_idx[t + 2]
		if Plane(bottom[a], bottom[b], bottom[c]).normal.y > 0.0:
			var tmp: int = b
			b = c
			c = tmp
		back_fixed.append_array(PackedInt32Array([a, b, c]))
	_add_surface(mesh, bottom, down, uvs, back_fixed)
	roles.append("back")

	# Side walls, separate quads with flat outward normals. Torn walls and border walls are different surfaces.
	var torn := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "i": PackedInt32Array()}
	var border := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "i": PackedInt32Array()}
	for i in range(n):
		var j: int = (i + 1) % n
		var e: Vector2 = local[j] - local[i]
		if e.length() < EDGE:
			continue
		var outward: Vector3 = Vector3(e.y, 0.0, -e.x).normalized() * area_sign
		var target: Dictionary = border if _edge_on_border(poly[i], poly[j], W, H) else torn
		var base: int = target["v"].size()
		var len_uv: float = e.length() * 0.1
		target["v"].append_array(PackedVector3Array([top[i], top[j], bottom[i], bottom[j]]))
		for _k in range(4):
			target["n"].append(outward)
		target["uv"].append_array(PackedVector2Array([Vector2(0, 0), Vector2(len_uv, 0), Vector2(0, 1), Vector2(len_uv, 1)]))
		var q1: Array = [base, base + 1, base + 2]
		var q2: Array = [base + 1, base + 3, base + 2]
		for tri_q in [q1, q2]:
			var va: Vector3 = target["v"][tri_q[0]]
			var vb: Vector3 = target["v"][tri_q[1]]
			var vc: Vector3 = target["v"][tri_q[2]]
			var normal: Vector3 = Plane(va, vb, vc).normal
			if normal.dot(outward) < 0.0:
				target["i"].append_array(PackedInt32Array([tri_q[0], tri_q[2], tri_q[1]]))
			else:
				target["i"].append_array(PackedInt32Array([tri_q[0], tri_q[1], tri_q[2]]))
	if not torn["i"].is_empty():
		_add_surface(mesh, torn["v"], torn["n"], torn["uv"], torn["i"])
		roles.append("torn")
	if not border["i"].is_empty():
		_add_surface(mesh, border["v"], border["n"], border["uv"], border["i"])
		roles.append("border")
	return {"ok": true, "mesh": mesh, "roles": roles, "local_polygon": local, "error": ""}

static func _add_surface(mesh: ArrayMesh, verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

static func _clean(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > EDGE:
			out.append(p)
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= EDGE:
		out.remove_at(out.size() - 1)
	return out

static func _signed_area(poly: PackedVector2Array) -> float:
	var s: float = 0.0
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5

# Same position gives the same value, so two neighbours' coincident vertices get the same height.
static func _hash01(p: Vector2) -> float:
	var x: int = roundi(p.x * 100.0)
	var y: int = roundi(p.y * 100.0)
	var n: int = x * 374761393 + y * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0

static func _on_border(p: Vector2, W: float, H: float) -> bool:
	return absf(p.x) < 0.001 or absf(p.y) < 0.001 or absf(p.x - W) < 0.001 or absf(p.y - H) < 0.001

static func _edge_on_border(a: Vector2, b: Vector2, W: float, H: float) -> bool:
	return (absf(a.x) < 0.001 and absf(b.x) < 0.001) or (absf(a.x - W) < 0.001 and absf(b.x - W) < 0.001) or (absf(a.y) < 0.001 and absf(b.y) < 0.001) or (absf(a.y - H) < 0.001 and absf(b.y - H) < 0.001)

# Checks a built mesh. Returns {ok, errors, front_area (projected, scale 1)}.
static func validate(result: Dictionary, W: float, H: float, scale: float = 1.0) -> Dictionary:
	var errors: Array = []
	if not result.get("ok", false):
		return {"ok": false, "errors": [String(result.get("error", "build failed"))], "front_area": 0.0}
	var mesh: ArrayMesh = result["mesh"]
	var roles: Array = result["roles"]
	var front_area: float = 0.0
	for s in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var role: String = roles[s]
		if idx.size() % 3 != 0 or idx.is_empty():
			errors.append("%s: bad index count" % role)
			continue
		if uvs.size() != verts.size():
			errors.append("%s: uv count differs from vertex count" % role)
		for t in range(0, idx.size(), 3):
			var a: Vector3 = verts[idx[t]]
			var b: Vector3 = verts[idx[t + 1]]
			var c: Vector3 = verts[idx[t + 2]]
			var tri_area: float = (b - a).cross(c - a).length() * 0.5
			if tri_area < 0.000000000001:
				errors.append("%s: degenerate triangle" % role)
				break
			var ny: float = Plane(a, b, c).normal.y
			if role == "front":
				if ny <= 0.0:
					errors.append("front: normal not up")
					break
				front_area += absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) * 0.5
			elif role == "back" and ny >= 0.0:
				errors.append("back: normal not down")
				break
		if role == "front":
			for i in range(verts.size()):
				if uvs[i].x < -0.0001 or uvs[i].x > 1.0001 or uvs[i].y < -0.0001 or uvs[i].y > 1.0001:
					errors.append("front: uv outside 0..1")
					break
	return {"ok": errors.is_empty(), "errors": errors, "front_area": front_area / (scale * scale)}
