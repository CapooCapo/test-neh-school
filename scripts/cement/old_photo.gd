extends Node3D
# The old photo of the corridor by the sealed doorway, and the "now" photo taken again from the
# same spot. Both are rendered from the game world by one fixed camera, under the same light (the
# school's own lamps are switched off for the shot, a rig of two lamps lights it instead): the
# old one with the props of back then (door, clock, notice board, plant), the new one as it is
# (cabinet over the cemented door, bare wall, extinguisher). analyse() then finds what changed:
#   1. per pixel, the largest of the three channel differences |A - B|;
#   2. a threshold turns that into a mask;
#   3. the mask grows by DILATE pixels, so one object is not split into several pieces;
#   4. breadth-first search over 8 neighbours groups the mask into connected regions;
#   5. regions smaller than MIN_AREA pixels are dropped as noise;
#   6. a region lying wholly inside a bigger one's box is merged into it (a hole's island).
# The regions are what the player has to click in photo_compare.gd.
const SealedDoor := preload("res://scripts/cement/sealed_door.gd")
# Standing against the window of the short corridor, facing its wall square on.
const VIEW_FROM := Vector3(-30.6, 0.05, -39.4)
const EYE := 1.6
const LOOK_AT := Vector3(-35.0, 1.45, -41.9)
const FOV := 70.0
const RENDER_SIZE := Vector2i(960, 540)
# The analysis works on this smaller copy.
const ANALYSIS_SIZE := Vector2i(320, 180)
const THRESHOLD := 40
const MIN_AREA := 30
const DILATE := 2
# What changed, where. `anchor` is the point the player goes to look at in the world.
const DIFFS := [
	{"id": "door", "anchor": Vector3(-34.0, 1.3, -41.5), "seen": "Sau cái tủ là một ô cửa đã bị trát xi măng kín."},
	{"id": "clock", "anchor": Vector3(-37.3, 2.35, -41.8), "seen": "Chỗ treo đồng hồ giờ chỉ còn một cái đinh."},
	{"id": "board", "anchor": Vector3(-32.0, 1.6, -41.8), "seen": "Bảng tin đã bị gỡ, trên tường còn bốn lỗ vít."},
	{"id": "plant", "anchor": Vector3(-36.95, 0.5, -41.55), "seen": "Chậu cây không còn, thay vào đó là một bình cứu hỏa."},
]
var world: Node3D
var old_props: Node3D
var now_props: Node3D
var rig: Node3D
var viewport: SubViewport
var camera: Camera3D

func setup(school: Node3D) -> void:
	world = school
	name = "OldPhoto"
	old_props = Node3D.new()
	old_props.name = "Then"
	old_props.visible = false
	add_child(old_props)
	now_props = Node3D.new()
	now_props.name = "Now"
	add_child(now_props)
	_build_then()
	_build_now()
	rig = Node3D.new()
	rig.name = "PhotoLamps"
	rig.visible = false
	add_child(rig)
	for x in [-29.0, -35.5]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.95, 0.86)
		lamp.light_energy = 1.6
		lamp.omni_range = 9.0
		lamp.position = Vector3(x, 2.8, -40.5)
		rig.add_child(lamp)
	viewport = SubViewport.new()
	viewport.name = "PhotoViewport"
	viewport.size = RENDER_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 120.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.66, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.95, 0.86)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	camera.environment = env
	viewport.add_child(camera)
	camera.look_at_from_position(eye(), LOOK_AT)

static func eye() -> Vector3:
	return VIEW_FROM + Vector3.UP * EYE

# Which way the player faces to frame the shot (body yaw, head pitch).
static func view_yaw() -> float:
	var flat := LOOK_AT - VIEW_FROM
	return atan2(-flat.x, -flat.z)

static func view_pitch() -> float:
	var to := LOOK_AT - eye()
	return atan2(to.y, Vector2(to.x, to.z).length())

# Renders the corridor as it was (`then`) or as it is. Takes two frames; the school's lamps, the
# player and the guard are out of the picture meanwhile.
func render(then: bool) -> Image:
	var lamps: Array[bool] = []
	for lamp in world.local_lights:
		lamps.append(lamp.visible)
		lamp.visible = false
	var sealed: Node3D = world.get_node_or_null("SealedDoor")
	var hidden: Array[Node3D] = [world.player]
	var guard: Node3D = world.get_node_or_null("SecurityGuard")
	if guard != null and guard.visible: hidden.append(guard)
	for node in hidden: node.visible = false
	old_props.visible = then
	now_props.visible = not then
	if sealed != null: sealed.visible = not then
	rig.visible = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	rig.visible = false
	old_props.visible = false
	now_props.visible = true
	if sealed != null: sealed.visible = true
	for node in hidden: node.visible = true
	for i in range(lamps.size()):
		world.local_lights[i].visible = lamps[i]
	return image

# --- Analysis ---

static func small(image: Image) -> Image:
	var copy := image.duplicate() as Image
	copy.convert(Image.FORMAT_RGB8)
	copy.resize(ANALYSIS_SIZE.x, ANALYSIS_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return copy

# diff: per-pixel difference (0-255); mask: 1 where it passes the threshold; regions: the connected
# groups, biggest first, each {count, rect (Rect2i), center (Vector2)}; dropped: groups too small.
static func analyse(then_image: Image, now_image: Image, threshold := THRESHOLD, min_area := MIN_AREA) -> Dictionary:
	var a := small(then_image)
	var b := small(now_image)
	var w := ANALYSIS_SIZE.x
	var h := ANALYSIS_SIZE.y
	var da := a.get_data()
	var db := b.get_data()
	var diff := PackedByteArray()
	diff.resize(w * h)
	var mask := PackedByteArray()
	mask.resize(w * h)
	var marked := 0
	var seeds := PackedInt32Array()
	for i in range(w * h):
		var d := maxi(absi(da[i * 3] - db[i * 3]), maxi(absi(da[i * 3 + 1] - db[i * 3 + 1]), absi(da[i * 3 + 2] - db[i * 3 + 2])))
		diff[i] = d
		if d > threshold:
			seeds.append(i)
			marked += 1
	# Grow each marked pixel into a square of DILATE pixels round it.
	for i in seeds:
		var sx := i % w
		var sy := i / w
		for y in range(maxi(0, sy - DILATE), mini(h, sy + DILATE + 1)):
			for x in range(maxi(0, sx - DILATE), mini(w, sx + DILATE + 1)):
				mask[y * w + x] = 1
	var label := PackedInt32Array()
	label.resize(w * h)
	label.fill(-1)
	var regions: Array = []
	var dropped := 0
	var queue := PackedInt32Array()
	for start in range(w * h):
		if mask[start] == 0 or label[start] != -1:
			continue
		# Breadth-first search from this pixel over its 8 neighbours.
		var id := regions.size()
		queue.resize(0)
		queue.append(start)
		label[start] = id
		var head := 0
		var min_x := w
		var min_y := h
		var max_x := 0
		var max_y := 0
		var sum := Vector2.ZERO
		while head < queue.size():
			var p := queue[head]
			head += 1
			var x := p % w
			var y := p / w
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
			sum += Vector2(x, y)
			for dy in range(-1, 2):
				var ny := y + dy
				if ny < 0 or ny >= h: continue
				for dx in range(-1, 2):
					var nx := x + dx
					if nx < 0 or nx >= w or (dx == 0 and dy == 0): continue
					var q := ny * w + nx
					if mask[q] == 1 and label[q] == -1:
						label[q] = id
						queue.append(q)
		var count := queue.size()
		regions.append({"count": count, "rect": Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1), "center": sum / count, "label": id})
	var kept: Array = []
	for region in regions:
		if region.count >= min_area:
			kept.append(region)
		else:
			dropped += 1
	kept.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.count > q.count)
	var merged := 0
	var owner := {}
	var outer: Array = []
	for region in kept:
		var host: Dictionary = {}
		for big in outer:
			if (big.rect as Rect2i).encloses(region.rect):
				host = big
				break
		if host.is_empty():
			outer.append(region)
		else:
			host.count += region.count
			owner[region.label] = host.label
			merged += 1
	if not owner.is_empty():
		for i in range(w * h):
			if owner.has(label[i]):
				label[i] = owner[label[i]]
	kept = outer
	return {"merged": merged, "diff": diff, "mask": mask, "label": label, "regions": kept, "dropped": dropped, "marked": marked,
		"threshold": threshold, "min_area": min_area, "size": ANALYSIS_SIZE}

# Where a world point lands in the analysis image.
func project(point: Vector3) -> Vector2:
	var at := camera.unproject_position(point)
	return Vector2(at.x / RENDER_SIZE.x * ANALYSIS_SIZE.x, at.y / RENDER_SIZE.y * ANALYSIS_SIZE.y)

static func project_from_view(point: Vector3) -> Vector2:
	# Same as project(), without a camera in the tree (headless tests).
	var basis := Basis.looking_at(LOOK_AT - eye(), Vector3.UP)
	var local := basis.inverse() * (point - eye())
	var f := 1.0 / tan(deg_to_rad(FOV) * 0.5)
	var aspect := float(RENDER_SIZE.x) / RENDER_SIZE.y
	var ndc := Vector2(local.x / -local.z * f / aspect, local.y / -local.z * f)
	return Vector2((ndc.x * 0.5 + 0.5) * ANALYSIS_SIZE.x, (0.5 - ndc.y * 0.5) * ANALYSIS_SIZE.y)

# Each difference gets the region its anchor falls in (or the nearest one): id -> region.
static func match_regions(regions: Array) -> Dictionary:
	var result := {}
	var free := regions.duplicate()
	for diff in DIFFS:
		var at := project_from_view(diff.anchor)
		var best: Dictionary = {}
		var best_distance := INF
		for region in free:
			var rect: Rect2i = region.rect
			var distance := 0.0 if rect.grow(3).has_point(Vector2i(at)) else at.distance_to(region.center)
			if distance < best_distance:
				best_distance = distance
				best = region
		if not best.is_empty() and best_distance < 40.0:
			result[diff.id] = best
			free.erase(best)
	return result

# Sepia copy for the framed print on the principal's wall.
static func print_image(image: Image) -> Image:
	var copy := image.duplicate() as Image
	copy.convert(Image.FORMAT_RGB8)
	copy.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	for y in range(180):
		for x in range(320):
			var c := copy.get_pixel(x, y)
			var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			var v := clampf(1.25 - Vector2(x / 320.0 - 0.5, y / 180.0 - 0.5).length() * 1.1, 0.55, 1.0)
			copy.set_pixel(x, y, Color(minf(1, l * 1.07 + 0.06), l * 0.88 + 0.04, l * 0.66 + 0.02) * v)
	return copy

# --- The props of then and now ---

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, rough := 0.8) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _paint(color, rough)
	mesh.position = at
	parent.add_child(mesh)
	return mesh

func _paint(color: Color, rough := 0.8) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	return mat

func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, facing_z := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 24
	mesh.mesh = cylinder
	mesh.material_override = _paint(color)
	mesh.position = at
	if facing_z: mesh.rotation.x = PI / 2
	parent.add_child(mesh)
	return mesh

func _build_then() -> void:
	# The door, still a door: dark wood, a narrow window, a handle.
	var door := SealedDoor.DOOR
	_box(old_props, door + Vector3(0, 1.33, 0.02), Vector3(1.22, 2.66, 0.05), Color(0.30, 0.21, 0.14))
	_box(old_props, door + Vector3(-0.3, 1.75, 0.05), Vector3(0.22, 0.7, 0.02), Color(0.75, 0.8, 0.82), 0.2)
	_box(old_props, door + Vector3(0.45, 1.05, 0.07), Vector3(0.16, 0.04, 0.05), Color(0.7, 0.62, 0.35), 0.3)
	# A round wall clock.
	var clock: Vector3 = DIFFS[1].anchor
	_cylinder(old_props, clock + Vector3(0, 0, -0.01), 0.22, 0.05, Color(0.12, 0.12, 0.13), true)
	_cylinder(old_props, clock + Vector3(0, 0, 0.01), 0.185, 0.04, Color(0.93, 0.91, 0.85), true)
	_box(old_props, clock + Vector3(0.0, 0.06, 0.04), Vector3(0.025, 0.14, 0.01), Color(0.05, 0.05, 0.05))
	_box(old_props, clock + Vector3(0.07, 0.0, 0.04), Vector3(0.15, 0.022, 0.01), Color(0.05, 0.05, 0.05))
	# A cork notice board with papers pinned to it.
	var board: Vector3 = DIFFS[2].anchor
	_box(old_props, board, Vector3(1.1, 0.8, 0.04), Color(0.2, 0.13, 0.08))
	_box(old_props, board + Vector3(0, 0, 0.015), Vector3(1.0, 0.7, 0.02), Color(0.62, 0.43, 0.24))
	for paper in [[Vector2(-0.3, 0.12), Color(0.95, 0.94, 0.88)], [Vector2(0.03, 0.1), Color(0.96, 0.9, 0.6)], [Vector2(0.32, 0.04), Color(0.95, 0.94, 0.88)], [Vector2(-0.1, -0.18), Color(0.8, 0.88, 0.95)]]:
		_box(old_props, board + Vector3(paper[0].x, paper[0].y, 0.03), Vector3(0.24, 0.32, 0.005), paper[1], 0.9)
	# A big potted plant in the corner.
	var plant: Vector3 = DIFFS[3].anchor
	_cylinder(old_props, Vector3(plant.x, 0.22, plant.z), 0.22, 0.44, Color(0.55, 0.28, 0.16))
	var leaves := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.42
	sphere.height = 0.9
	leaves.mesh = sphere
	leaves.material_override = _paint(Color(0.16, 0.36, 0.14))
	leaves.position = Vector3(plant.x, 0.9, plant.z)
	old_props.add_child(leaves)

func _build_now() -> void:
	# A nail where the clock hung, the board's four screw holes, an extinguisher by the corner.
	var clock: Vector3 = DIFFS[1].anchor
	_box(now_props, clock + Vector3(0, 0.12, 0.0), Vector3(0.012, 0.012, 0.03), Color(0.3, 0.3, 0.3), 0.3)
	var board: Vector3 = DIFFS[2].anchor
	for corner in [Vector2(-0.5, 0.35), Vector2(0.5, 0.35), Vector2(-0.5, -0.35), Vector2(0.5, -0.35)]:
		_box(now_props, board + Vector3(corner.x, corner.y, -0.015), Vector3(0.015, 0.015, 0.01), Color(0.15, 0.15, 0.15))
	var plant: Vector3 = DIFFS[3].anchor
	_cylinder(now_props, Vector3(plant.x, 0.3, plant.z - 0.15), 0.09, 0.5, Color(0.72, 0.08, 0.06))
	_cylinder(now_props, Vector3(plant.x, 0.6, plant.z - 0.15), 0.03, 0.1, Color(0.1, 0.1, 0.1))
