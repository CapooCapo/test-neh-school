extends SceneTree
# godot --headless --path . --script tools/validate_pp_mesh.gd
# Geometry validation of the 3D fragments and the texture continuity requirement (UV = original paper position).
const Tear := preload("res://scripts/paper_puzzle/tear_gen.gd")
const FragMesh := preload("res://scripts/paper_puzzle/frag_mesh.gd")
const SCALE := 0.001
var failures := 0

func check(label: String, ok: bool) -> void:
	if ok:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _init() -> void:
	run()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func run() -> void:
	var cfg: Dictionary = Tear.default_config()
	var W: float = cfg["width"]
	var H: float = cfg["height"]
	var tear: Dictionary = Tear.generate(cfg, 5)
	check("a tear pattern exists", not tear.is_empty())
	if tear.is_empty():
		return
	var thickness := 0.4
	var all_ok := true
	var total_front := 0.0
	var uv_ok := true
	var with_border := 0
	var roles_ok := true
	var thick_ok := true
	var tris := 0
	var first_error := ""
	for piece in tear["pieces"]:
		var res: Dictionary = FragMesh.build(piece, W, H, thickness, 0.12, SCALE)
		var v: Dictionary = FragMesh.validate(res, W, H, SCALE)
		if not v["ok"]:
			all_ok = false
			first_error = "piece %d: %s" % [int(piece["id"]), str(v["errors"])]
			continue
		total_front += float(v["front_area"])
		var roles: Array = res["roles"]
		roles_ok = roles_ok and roles.has("front") and roles.has("back") and roles.has("torn")
		if roles.has("border"):
			with_border += 1
		var mesh: ArrayMesh = res["mesh"]
		var center: Vector2 = piece["center"]
		for s in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(s)
			tris += int(PackedInt32Array(arrays[Mesh.ARRAY_INDEX]).size() / 3)
			if roles[s] == "front":
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				for i in range(verts.size()):
					var paper := Vector2(verts[i].x, verts[i].z) / SCALE + center
					if absf(uvs[i].x - paper.x / W) > 0.0001 or absf(uvs[i].y - paper.y / H) > 0.0001:
						uv_ok = false
					thick_ok = thick_ok and verts[i].y >= thickness * SCALE * 0.5 * 0.7 and verts[i].y <= thickness * SCALE * 0.5 * 1.3
	check("every fragment mesh is valid (no degenerate triangles, correct normals, uv in 0..1)", all_ok)
	if not first_error.is_empty():
		print(first_error)
	check("every fragment has front, back and torn side surfaces", roles_ok)
	check("fragments on the paper edge also have border side walls", with_border >= 4)
	check("front area of all fragments equals the paper area (%.1f of %.1f mm2)" % [total_front, W * H], absf(total_front - W * H) < 0.5)
	check("texture continuity: every front vertex's UV is its original paper position over W, H", uv_ok)
	check("front surface height stays within the allowed edge jitter of half the thickness", thick_ok)
	print("      %d triangles for %d fragments" % [tris, tear["pieces"].size()])

	# Rough edges are not straight: a torn side wall has more than one quad per tear.
	var piece0: Dictionary = tear["pieces"][0]
	check("the polygon of a fragment has many more vertices than its cell (ragged edges)", piece0["polygon"].size() > 12)
