extends Node
# Breaking through the cement in the sealed doorway with the axe from the shed.
# The slab (sealed_door.gd) is swapped at the first blow for a grid of COLS x ROWS cells, each
# with its own hardness. A blow on a cell spreads as a crack along the weakest way: Dijkstra from
# the cell hit, the cost of entering a cell being how hard it still is (less where its neighbours
# have already fallen out), and every cell reached within CRACK_BUDGET takes damage that fades
# with that distance. Cells worn to nothing fall out. The crack tree is drawn on the face.
# The way is open once there is a hole HOLE cells wide and high from the floor, enough to crawl
# through crouching: columns' broken heights from the floor, slid through a window HOLE.x wide.
# Each blow is loud: cement_night.gd decides whether the guard hears it.
signal struck(at: Vector3, fell: int)
signal opened

const SealedDoor := preload("res://scripts/cement/sealed_door.gd")
const GardenShed := preload("res://scripts/cement/garden_shed.gd")
const COLS := 10
const ROWS := 20
const CELL := Vector2(SealedDoor.OPENING.x / COLS, SealedDoor.OPENING.y / ROWS)
# 0.78 m wide, 1.22 m high: the player crouching (1.1 m tall, 0.56 m across) fits.
const HOLE := Vector2i(6, 9)
const POWER := 1.0
const CRACK_BUDGET := 2.0
# Each fallen neighbour takes this much off a cell's cost: an exposed edge gives way sooner.
const EXPOSED := 0.2
const HARDNESS := Vector2(0.75, 1.35)
const SWING_SECONDS := 0.85
const FACE_Z := SealedDoor.DOOR.z + SealedDoor.CEMENT_DEPTH * 0.5
const CHUNK_SECONDS := 5.0

var night: Node
var world: Node3D
var item: Node3D
var hard := PackedFloat32Array()
var hp := PackedFloat32Array()
# Crack segments as pairs of cell indices, in the order they appeared.
var cracks: Array[Vector2i] = []
var built := false
var blows := 0
var cells: MultiMeshInstance3D
var body: StaticBody3D
var shapes: Array[CollisionShape3D] = []
var crack_mesh: MeshInstance3D
var held_axe: Node3D
var swing_pivot: Node3D
var swing_clock := 0.0
# With the axe out both hands are on it: the torch is set down on the floor, lighting the wall,
# and picked up again (as it was) when the player steps away.
var axe_out := false
# Lit in hand just before the axe was taken up: then it is laid down lighting the wall.
var torch_was_on := false
var floor_torch: Node3D
var rng := RandomNumberGenerator.new()

func setup(chapter: Node, school: Node3D) -> void:
	night = chapter
	world = school
	name = "CementWall"
	item = preload("res://scripts/cement/cement_item.gd").new()
	item.name = "CementWallUse"
	item.size = Vector3(SealedDoor.OPENING.x, SealedDoor.OPENING.y, 0.2)
	item.position = Vector3(SealedDoor.DOOR.x, SealedDoor.OPENING.y * 0.5, FACE_Z + 0.1)
	item.prompt = "E / Cầm cây rìu lên"
	item.on_use = use_at_wall
	world.add_child(item)
	item.set_available(false)
	_build_held_axe()
	reset(false)

# --- The grid ---

static func index(col: int, row: int) -> int:
	return row * COLS + col

static func cell_center(i: int) -> Vector3:
	var col := i % COLS
	var row := i / COLS
	return Vector3(SealedDoor.DOOR.x - SealedDoor.OPENING.x * 0.5 + (col + 0.5) * CELL.x, (row + 0.5) * CELL.y, SealedDoor.DOOR.z)

func broken(i: int) -> bool:
	return hp[i] <= 0.0

func damaged() -> bool:
	return built and blows > 0

# Back to whole cement (or left broken through, if it already was when the save was made).
func reset(open: bool) -> void:
	if axe_out: _take_axe_out(false)
	if open and built:
		return
	if open:
		force_open()
		return
	blows = 0
	cracks.clear()
	swing_clock = 0.0
	rng.seed = 2010
	var noise := FastNoiseLite.new()
	noise.seed = 1312
	noise.frequency = 0.25
	hard.resize(COLS * ROWS)
	hp.resize(COLS * ROWS)
	for i in range(COLS * ROWS):
		var t := clampf(noise.get_noise_2d(i % COLS, i / COLS) * 0.9 + 0.5 + rng.randf_range(-0.15, 0.15), 0.0, 1.0)
		hard[i] = lerpf(HARDNESS.x, HARDNESS.y, t)
		hp[i] = hard[i]
	if built:
		for node in [cells, body, crack_mesh]: node.queue_free()
		shapes.clear()
		built = false
	_slab(true)

# Broken through already (a save made after it): the hole in the middle, from the floor.
func force_open() -> void:
	if not built:
		reset(false)
		_build_cells()
	var first := (COLS - HOLE.x) / 2
	for row in range(HOLE.y):
		for col in range(first, first + HOLE.x):
			hp[index(col, row)] = 0.0
	blows = maxi(blows, 1)
	_paint()
	item.set_available(false)

func _slab(whole: bool) -> void:
	var slab: Node3D = world.get_node_or_null("SealedDoor/Cement")
	if slab == null: return
	for child in slab.get_children():
		if child is MeshInstance3D: child.visible = whole
		elif child is CollisionShape3D: child.disabled = not whole

# The slab becomes cells that look just like it (same material, laid out in world space).
func _build_cells() -> void:
	var parent: Node3D = world.get_node("SealedDoor")
	var mat: StandardMaterial3D = SealedDoor._cement_material()
	mat.vertex_color_use_as_albedo = true
	# World-space triplanar, shifted so the cells carry on the slab's own texture without a jump.
	mat.uv1_world_triplanar = true
	mat.uv1_offset = -(SealedDoor.DOOR + Vector3(0, SealedDoor.OPENING.y * 0.5, 0)) * mat.uv1_scale
	var box := BoxMesh.new()
	box.size = Vector3(CELL.x, CELL.y, SealedDoor.CEMENT_DEPTH)
	box.material = mat
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	multimesh.instance_count = COLS * ROWS
	cells = MultiMeshInstance3D.new()
	cells.name = "CementCells"
	cells.multimesh = multimesh
	parent.add_child(cells)
	body = StaticBody3D.new()
	body.name = "CementCellsBody"
	parent.add_child(body)
	shapes.clear()
	for i in range(COLS * ROWS):
		var shape := CollisionShape3D.new()
		var collider := BoxShape3D.new()
		collider.size = box.size
		shape.shape = collider
		shape.position = cell_center(i)
		body.add_child(shape)
		shapes.append(shape)
	crack_mesh = MeshInstance3D.new()
	crack_mesh.name = "Cracks"
	crack_mesh.mesh = ImmediateMesh.new()
	crack_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.08, 0.075, 0.07)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack_mesh.material_override = ink
	parent.add_child(crack_mesh)
	built = true
	_slab(false)
	_paint()

func _paint() -> void:
	var multimesh := cells.multimesh
	for i in range(COLS * ROWS):
		if broken(i):
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), cell_center(i)))
			shapes[i].disabled = true
		else:
			# Worn cells are chipped: smaller, knocked back into the wall, a little askew.
			var worn := 1.0 - hp[i] / hard[i]
			var jitter := Vector3(_hash(i, 1) - 0.5, _hash(i, 2) - 0.5, 0) * CELL.x * 0.25 * worn
			var shrink := Vector3(1.0 - 0.3 * worn, 1.0 - 0.3 * worn, 1.0 - 0.45 * worn)
			var basis := Basis(Vector3(0, 0, 1), (_hash(i, 3) - 0.5) * 0.5 * worn).scaled(shrink)
			multimesh.set_instance_transform(i, Transform3D(basis, cell_center(i) + jitter - Vector3(0, 0, SealedDoor.CEMENT_DEPTH * 0.45 * worn * 0.5)))
			multimesh.set_instance_color(i, Color.WHITE.lerp(Color(0.5, 0.48, 0.45), worn))
	_draw_cracks()

func _draw_cracks() -> void:
	var mesh: ImmediateMesh = crack_mesh.mesh
	mesh.clear_surfaces()
	if cracks.is_empty(): return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := Vector3(0, 0, SealedDoor.CEMENT_DEPTH * 0.5 + 0.004)
	for segment in cracks:
		if broken(segment.x) or broken(segment.y): continue
		var a := cell_center(segment.x) + face
		var b := cell_center(segment.y) + face
		# A kink half way, the same every time for the same pair.
		var side := Vector3(-(b - a).y, (b - a).x, 0).normalized()
		var kink := (a + b) * 0.5 + side * (fposmod(sin(segment.x * 12.9898 + segment.y * 78.233) * 43758.5453, 1.0) - 0.5) * 0.06
		_strip(mesh, a, kink, 0.018)
		_strip(mesh, kink, b, 0.013)
	mesh.surface_end()

static func _hash(i: int, salt: int) -> float:
	return fposmod(sin(i * 12.9898 + salt * 78.233) * 43758.5453, 1.0)

static func _strip(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float) -> void:
	var side := Vector3(-(b - a).y, (b - a).x, 0).normalized() * width * 0.5
	for p in [a - side, a + side, b + side, a - side, b + side, b - side]:
		mesh.surface_add_vertex(p)

# --- A blow ---

func neighbours(i: int) -> Array[int]:
	var col := i % COLS
	var row := i / COLS
	var out: Array[int] = []
	if col > 0: out.append(i - 1)
	if col < COLS - 1: out.append(i + 1)
	if row > 0: out.append(i - COLS)
	if row < ROWS - 1: out.append(i + COLS)
	return out

func cost(i: int) -> float:
	var open := 0
	for n in neighbours(i):
		if broken(n): open += 1
	return maxf(0.1, hp[i] * (1.0 - EXPOSED * open)) + 0.1

# Dijkstra from the cell hit over the cells still standing. Returns how many fell out.
func strike(start: int) -> int:
	if not built: _build_cells()
	blows += 1
	var dist := {start: 0.0}
	var parent := {}
	var done := {}
	var open: Array[int] = [start]
	var fell := 0
	while not open.is_empty():
		var best := 0
		for k in range(1, open.size()):
			if dist[open[k]] < dist[open[best]]: best = k
		var u: int = open[best]
		open.remove_at(best)
		if done.has(u): continue
		done[u] = true
		var d: float = dist[u]
		if d > CRACK_BUDGET: break
		hp[u] -= POWER * pow(1.0 - d / CRACK_BUDGET, 1.5)
		if parent.has(u):
			var pair := Vector2i(mini(parent[u], u), maxi(parent[u], u))
			if not cracks.has(pair): cracks.append(pair)
		if hp[u] <= 0.0:
			hp[u] = 0.0
			fell += 1
		for v in neighbours(u):
			if broken(v) or done.has(v): continue
			var nd := d + cost(v)
			if nd < dist.get(v, INF):
				dist[v] = nd
				parent[v] = u
				open.append(v)
	_paint()
	return fell

# How high a HOLE.x-wide hole from the floor already is, in cells: per column the run of fallen
# cells from the bottom, then the best window's lowest column.
func hole_rows() -> int:
	var heights: Array[int] = []
	for col in range(COLS):
		var h := 0
		while h < ROWS and broken(index(col, h)): h += 1
		heights.append(h)
	var best := 0
	for start in range(COLS - HOLE.x + 1):
		var low := ROWS
		for col in range(start, start + HOLE.x): low = mini(low, heights[col])
		best = maxi(best, low)
	return best

func is_open() -> bool:
	return built and hole_rows() >= HOLE.y

# The cell under the player's crosshair, or the nearest one still standing next to it; -1 if none.
func aimed_cell() -> int:
	var camera: Camera3D = world.player.camera
	var from := camera.global_position
	var dir := -camera.global_basis.z
	if absf(dir.z) < 0.05: return -1
	var t := (FACE_Z - from.z) / dir.z
	if t < 0.0 or t > 3.0: return -1
	var p := from + dir * t
	var col := floori((p.x - (SealedDoor.DOOR.x - SealedDoor.OPENING.x * 0.5)) / CELL.x)
	var row := floori(p.y / CELL.y)
	var best := -1
	var best_d := INF
	for dr in range(-2, 3):
		for dc in range(-2, 3):
			var c := col + dc
			var r := row + dr
			if c < 0 or c >= COLS or r < 0 or r >= ROWS or broken(index(c, r)): continue
			var dd := float(dc * dc + dr * dr)
			if dd < best_d:
				best_d = dd
				best = index(c, r)
	return best

# The axe in hand: its slot (2) chosen, the player not hidden nor in a screen.
func holding() -> bool:
	var p: CharacterBody3D = world.player
	return p.selected_item() == "axe" and not p.is_hidden() and not night.ui_open()

# E at the wall without the axe in hand takes it up; with it, a blow. A click (player.gd) swings
# it anywhere: at the cement it strikes, elsewhere it cuts the air.
func use_at_wall() -> void:
	if not holding():
		world.player.select_item("axe")
		return
	swing()

func swing() -> bool:
	if not holding() or swing_clock > 0.0:
		return false
	swing_clock = SWING_SECONDS
	var target := aimed_cell() if item.visible and not is_open() else -1
	if target < 0:
		return true
	var fell := strike(target)
	var at := cell_center(target) + Vector3(0, 0, SealedDoor.CEMENT_DEPTH * 0.5)
	world.soundscape.at("chair_impact", at, -4.0)
	if fell > 0:
		world.soundscape.at("floor_thud", at, -10.0)
	_dust(at)
	_chunks(at, mini(fell, 3))
	struck.emit(at, fell)
	if is_open():
		item.set_available(false)
		opened.emit()
	return true

# --- Feel: the axe in hand, dust, falling chunks ---

func _build_held_axe() -> void:
	held_axe = Node3D.new()
	held_axe.name = "HeldAxe"
	held_axe.position = Vector3(0.36, -0.52, -0.62)
	held_axe.scale = Vector3.ONE * 0.75
	world.player.camera.add_child(held_axe)
	swing_pivot = Node3D.new()
	held_axe.add_child(swing_pivot)
	var model := Node3D.new()
	# Handle upright from the fist, head at the top, blade facing forward.
	model.rotation = Vector3(0, PI * 0.5, PI * 0.5)
	model.position = Vector3(0, 0.3, 0)
	# Turned on the handle so the blade's profile shows.
	var turn := Node3D.new()
	turn.rotation.y = -1.15
	swing_pivot.add_child(turn)
	turn.add_child(model)
	GardenShed.build_axe(model)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_axe.hide()

func _dust(at: Vector3) -> void:
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.amount = 28
	dust.lifetime = 1.3
	dust.explosiveness = 0.95
	dust.direction = Vector3(0, 0.3, 1)
	dust.spread = 55
	dust.initial_velocity_min = 0.6
	dust.initial_velocity_max = 1.6
	dust.gravity = Vector3(0, -1.2, 0)
	dust.damping_min = 1.5
	dust.damping_max = 2.5
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.4
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.68, 0.64, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = mat
	dust.mesh = quad
	dust.position = at
	world.add_child(dust)
	dust.emitting = true
	get_tree().create_timer(2.0).timeout.connect(dust.queue_free)

func _chunks(at: Vector3, count: int) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.55, 0.52)
	for k in range(count):
		var chunk := RigidBody3D.new()
		chunk.collision_layer = 0
		chunk.collision_mask = 1
		var size := Vector3(rng.randf_range(0.05, 0.11), rng.randf_range(0.04, 0.09), rng.randf_range(0.05, 0.1))
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		mesh.material_override = mat
		chunk.add_child(mesh)
		var shape := CollisionShape3D.new()
		var collider := BoxShape3D.new()
		collider.size = size
		shape.shape = collider
		chunk.add_child(shape)
		chunk.position = at + Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.05, 0.05), 0.08)
		chunk.linear_velocity = Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.2, 1.0), rng.randf_range(0.6, 1.4))
		chunk.angular_velocity = Vector3(rng.randf_range(-6, 6), rng.randf_range(-6, 6), rng.randf_range(-6, 6))
		world.add_child(chunk)
		get_tree().create_timer(CHUNK_SECONDS).timeout.connect(chunk.queue_free)

# The axe comes out when its slot is chosen; the hands holding anything else (held_item.gd) are
# already empty for it, and the torch went off with its slot.
func _take_axe_out(out: bool) -> void:
	axe_out = out
	held_axe.visible = out
	if out:
		world.soundscape.cue("pickup", -20)

# At the wall with the axe the torch that was on lies on the floor, its beam on the cement; it is
# picked up again on stepping away, and lit in hand if its slot is chosen there.
func _pick_torch_up() -> void:
	if floor_torch == null: return
	floor_torch.queue_free()
	floor_torch = null
	var p: CharacterBody3D = world.player
	if p.selected_item() == "torch" and p.battery > 0:
		p.flashlight.show()

# On the floor beside the wall, its beam on the cement.
func _set_torch_down() -> void:
	floor_torch = Node3D.new()
	floor_torch.name = "FloorTorch"
	floor_torch.position = Vector3(SealedDoor.DOOR.x + 0.85, 0.06, FACE_Z + 1.1)
	world.add_child(floor_torch)
	floor_torch.look_at(Vector3(SealedDoor.DOOR.x, 0.75, FACE_Z), Vector3.UP)
	var model: Node3D = preload("res://scripts/security_guard.gd").torch_mesh()
	# The guard's torch points along -z from its grip; lay it on the floor along the beam.
	model.rotation = Vector3(-PI * 0.5, 0, 0)
	model.position = Vector3(0, 0.03, 0.05)
	floor_torch.add_child(model)
	var light := SpotLight3D.new()
	light.light_color = Color(1.0, 0.94, 0.8)
	light.light_energy = 2.2
	light.spot_range = 5.0
	light.spot_angle = 38.0
	light.shadow_enabled = true
	light.position = Vector3(0, 0.04, -0.12)
	floor_torch.add_child(light)

# Ready to break: the use box is there and the axe comes out within reach of the wall.
func set_active(active: bool) -> void:
	item.set_available(active and not is_open())

func _process(delta: float) -> void:
	swing_clock = maxf(0.0, swing_clock - delta)
	var p: CharacterBody3D = world.player
	# Whether the torch was lit in hand just before the axe was taken up.
	if p.selected_item() == "torch":
		torch_was_on = p.flashlight.visible
	var hold := holding()
	if hold != axe_out: _take_axe_out(hold)
	if hold: p.flashlight.hide()
	var near: bool = item.visible and p.global_position.distance_to(item.global_position) < 3.2
	if hold and near and floor_torch == null and torch_was_on and p.battery > 0:
		_set_torch_down()
	elif floor_torch != null and not (hold and near):
		_pick_torch_up()
	item.prompt = "E / Bổ rìu vào lớp xi măng" if hold else "E / Cầm cây rìu lên (phím 2)"
	# Down and back up: a quick chop, then the slower lift.
	var t := 1.0 - swing_clock / SWING_SECONDS
	var chop := 0.0
	if swing_clock > 0.0:
		chop = sin(clampf(t / 0.3, 0.0, 1.0) * PI * 0.5) if t < 0.3 else 1.0 - smoothstep(0.3, 1.0, t)
	swing_pivot.rotation = Vector3(lerpf(0.12, -1.25, chop), 0, lerpf(0.0, -0.15, chop))
	swing_pivot.position = Vector3(0, lerpf(0.0, 0.05, chop), lerpf(0.0, -0.15, chop))
