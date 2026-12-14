extends Node3D
# Stage 4 to 6 in the scene: builds one MeshInstance3D per fragment from a PaperPuzzle, and drives dragging,
# rotating, releasing and snapping through the puzzle state. Input comes from rays (pick / begin_drag / drag)
# so any camera or controller can use it. No physics colliders: picking is a point-in-polygon test on the
# table plane, which stays cheap for many fragments.
const FragMesh := preload("res://scripts/paper_puzzle/frag_mesh.gd")
signal merged(count: int)
signal completed
const SCALE := 0.001       # millimetres to metres
const STACK_STEP := 0.00025
const LIFT := 0.004
var puzzle
var table_y: float = 0.0
var nodes: Dictionary = {}
var local_polys: Dictionary = {}
var stack: Dictionary = {}
var stack_counter: int = 0
var drag_piece: int = -1
var last_point: Vector2 = Vector2.ZERO
var front_material: StandardMaterial3D
var back_material: StandardMaterial3D
var torn_material: StandardMaterial3D
var border_material: StandardMaterial3D
var original_quad: MeshInstance3D
var build_errors: Array = []

func _texture_from(image: Image) -> ImageTexture:
	var img: Image = image.duplicate()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _make_materials() -> void:
	front_material = StandardMaterial3D.new()
	front_material.roughness = 0.92
	front_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	back_material = StandardMaterial3D.new()
	back_material.albedo_color = Color(0.9, 0.87, 0.78)
	back_material.roughness = 1.0
	torn_material = StandardMaterial3D.new()
	torn_material.albedo_color = Color(0.95, 0.93, 0.86)
	torn_material.roughness = 1.0
	border_material = StandardMaterial3D.new()
	border_material.albedo_color = Color(0.9, 0.87, 0.78)
	border_material.roughness = 1.0

# The same texture is shared by every fragment, so changing it never rebuilds meshes.
func set_texture_image(image: Image) -> void:
	if front_material == null:
		return
	front_material.albedo_texture = _texture_from(image)
	if original_quad != null:
		(original_quad.material_override as StandardMaterial3D).albedo_texture = front_material.albedo_texture

func build(p) -> void:
	clear()
	puzzle = p
	_make_materials()
	if puzzle.texture_image != null:
		set_texture_image(puzzle.texture_image)
	else:
		front_material.albedo_color = Color(0.93, 0.9, 0.8)
	var W: float = puzzle.config["width"]
	var H: float = puzzle.config["height"]
	var thickness: float = float(puzzle.config["thickness"])
	for piece in puzzle.tear["pieces"]:
		var id: int = piece["id"]
		var res: Dictionary = FragMesh.build(piece, W, H, thickness, float(puzzle.config["edge_jitter"]), SCALE)
		if not res["ok"]:
			build_errors.append("piece %d: %s" % [id, String(res["error"])])
			continue
		var root := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = res["mesh"]
		var roles: Array = res["roles"]
		for s in range(roles.size()):
			match String(roles[s]):
				"front":
					mi.set_surface_override_material(s, front_material)
				"back":
					mi.set_surface_override_material(s, back_material)
				"torn":
					mi.set_surface_override_material(s, torn_material)
				_:
					mi.set_surface_override_material(s, border_material)
		root.add_child(mi)
		add_child(root)
		nodes[id] = root
		local_polys[id] = res["local_polygon"]
		stack[id] = id
	stack_counter = nodes.size()
	sync_all()

func clear() -> void:
	for id in nodes:
		nodes[id].queue_free()
	nodes.clear()
	local_polys.clear()
	stack.clear()
	build_errors.clear()
	drag_piece = -1
	if original_quad != null:
		original_quad.queue_free()
		original_quad = null

func sync_all() -> void:
	if puzzle == null or puzzle.state == null:
		return
	var half: float = float(puzzle.config["thickness"]) * SCALE * 0.5
	var lifted_group: int = puzzle.state.group_of(drag_piece) if drag_piece >= 0 else -1
	for id in nodes:
		var p: Dictionary = puzzle.state.pieces[id]
		var pos: Vector2 = p["pos"]
		var y: float = table_y + half + float(stack[id]) * STACK_STEP
		if int(p["group"]) == lifted_group:
			y += LIFT
		nodes[id].position = Vector3(pos.x * SCALE, y, pos.y * SCALE)
		nodes[id].rotation.y = -float(p["rot"])

# --- Interaction ---------------------------------------------------------------------------------------

func _plane_hit(world_origin: Vector3, world_dir: Vector3) -> Variant:
	var inv: Transform3D = global_transform.affine_inverse()
	var origin: Vector3 = inv * world_origin
	var dir: Vector3 = inv.basis * world_dir
	if absf(dir.y) < 0.000001:
		return null
	var t: float = (table_y - origin.y) / dir.y
	if t < 0.0:
		return null
	var hit: Vector3 = origin + dir * t
	return Vector2(hit.x / SCALE, hit.z / SCALE)

func pick(origin: Vector3, dir: Vector3) -> int:
	var hit: Variant = _plane_hit(origin, dir)
	if hit == null:
		return -1
	return piece_at(hit)

# Top-most fragment under a table point (millimetres).
func piece_at(point: Vector2) -> int:
	var ids: Array = nodes.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return stack[a] > stack[b])
	for id in ids:
		var p: Dictionary = puzzle.state.pieces[id]
		var local: Vector2 = (point - Vector2(p["pos"])).rotated(-float(p["rot"]))
		if Geometry2D.is_point_in_polygon(local, local_polys[id]):
			return id
	return -1

func begin_drag(origin: Vector3, dir: Vector3) -> bool:
	if puzzle == null or puzzle.state == null:
		return false
	var hit: Variant = _plane_hit(origin, dir)
	if hit == null:
		return false
	var id: int = piece_at(hit)
	if id < 0:
		return false
	drag_piece = id
	last_point = hit
	for m in puzzle.state.group_members(puzzle.state.group_of(id)):
		stack_counter += 1
		stack[m] = stack_counter
	_normalize_stack()
	sync_all()
	return true

# Keeps the stacking ranks 0..n-1 so the pile never grows taller as the player keeps moving pieces.
func _normalize_stack() -> void:
	var ids: Array = stack.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return stack[a] < stack[b])
	for rank in range(ids.size()):
		stack[ids[rank]] = rank
	stack_counter = ids.size()

# All fragments at the same height. Used once the paper is whole and flat.
func flatten() -> void:
	for id in stack:
		stack[id] = 0
	sync_all()

func drag(origin: Vector3, dir: Vector3) -> void:
	if drag_piece < 0:
		return
	var hit: Variant = _plane_hit(origin, dir)
	if hit == null:
		return
	puzzle.state.move_group(puzzle.state.group_of(drag_piece), Vector2(hit) - last_point)
	last_point = hit
	sync_all()

func rotate_dragged(angle: float) -> void:
	if drag_piece < 0:
		return
	puzzle.state.rotate_group(puzzle.state.group_of(drag_piece), angle, last_point)
	sync_all()

func end_drag() -> void:
	if drag_piece < 0:
		return
	var id: int = drag_piece
	drag_piece = -1
	var count: int = puzzle.state.try_snap(id)
	sync_all()
	if count > 0:
		merged.emit(count)
		if puzzle.state.is_complete():
			completed.emit()

# --- Previews ---------------------------------------------------------------------------------------------

# Shows the complete, untorn paper (the source texture on one plane) in place of the fragments.
func show_original(on: bool) -> void:
	for id in nodes:
		nodes[id].visible = not on
	if on:
		if original_quad == null:
			original_quad = MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(float(puzzle.config["width"]), float(puzzle.config["height"])) * SCALE
			original_quad.mesh = plane
			original_quad.material_override = front_material
			add_child(original_quad)
		original_quad.position = Vector3((puzzle.state.origin.x + float(puzzle.config["width"]) * 0.5) * SCALE, table_y + 0.0008, (puzzle.state.origin.y + float(puzzle.config["height"]) * 0.5) * SCALE)
		original_quad.visible = true
	elif original_quad != null:
		original_quad.visible = false
