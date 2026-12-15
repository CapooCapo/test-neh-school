extends Node3D
# How a vessel (bar_vessel.gd) looks on the table: a clear glass or measuring jug with the liquids stacked
# in the order they went in (they run together once stirred), ice floating, lemon slices, a little sugar
# at the bottom until it is stirred in, and faint marks at a quarter, half and three quarters.
# Everything is built from primitives so a model can replace the shell later; `refresh` only reads the
# vessel. Local y = 0 is the base of the vessel.
const Data := preload("res://scripts/town/bar/bar_data.gd")
const COLOURS := {"coffee": Color(0.20, 0.10, 0.05), "water": Color(0.80, 0.90, 0.95, 0.8), "condensed": Color(0.96, 0.90, 0.76)}
const LEMON_TINT := Color(0.95, 0.93, 0.55)
var radius := 0.034
var height := 0.11
var floor_h := 0.006
var layers: Array = []
var cubes: Array = []
var slices: Array = []
var sugar: MeshInstance3D
var blend := 0.0                # 0 = layers, 1 = one stirred colour

func inner_h() -> float:
	return height - floor_h

# Where the surface of the liquid is, in this node's space.
func surface(vessel: RefCounted) -> float:
	return floor_h + minf(vessel.total(), 1.0) * inner_h()

func build(r: float, h: float, handle: bool, shell_colour: Color) -> void:
	radius = r
	height = h
	var glass := StandardMaterial3D.new()
	glass.albedo_color = shell_colour
	glass.roughness = 0.1
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shell := CylinderMesh.new()
	shell.bottom_radius = r
	shell.top_radius = r * 1.08
	shell.height = h
	shell.radial_segments = 28
	shell.rings = 1
	shell.cap_top = false
	_add(shell, glass, Vector3(0, h * 0.5, 0))
	var base := CylinderMesh.new()
	base.bottom_radius = r
	base.top_radius = r
	base.height = floor_h
	_add(base, glass, Vector3(0, floor_h * 0.5, 0))
	if handle:
		# A measuring jug: blue-tinted glass, a steel rim and handle, a pouring spout on the -x side.
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.78, 0.8, 0.84)
		steel.metallic = 0.85
		steel.roughness = 0.3
		var rim := TorusMesh.new()
		rim.inner_radius = r * 1.06
		rim.outer_radius = r * 1.06 + 0.0035
		_add(rim, steel, Vector3(0, h, 0))
		var foot := CylinderMesh.new()
		foot.bottom_radius = r * 1.06
		foot.top_radius = r * 1.06
		foot.height = 0.006
		_add(foot, steel, Vector3(0, 0.003, 0))
		var ring := TorusMesh.new()
		ring.inner_radius = h * 0.2
		ring.outer_radius = h * 0.2 + 0.006
		var grip := _add(ring, steel, Vector3(r * 1.1 + h * 0.1, h * 0.52, 0))
		grip.rotation.x = PI * 0.5
		grip.scale = Vector3(0.8, 1.0, 1.0)
		var lip := BoxMesh.new()
		lip.size = Vector3(r * 0.9, h * 0.1, r * 0.8)
		var spout := _add(lip, glass, Vector3(-r * 1.15, h - h * 0.02, 0))
		spout.rotation.z = 0.45
		var notch := _add(rim.duplicate(), steel, Vector3(-r * 1.25, h + 0.002, 0))
		notch.scale = Vector3(0.45, 0.45, 0.45)
		notch.rotation.x = PI * 0.5
	var mark := StandardMaterial3D.new()
	mark.albedo_color = Color(1, 1, 1, 0.55)
	mark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for quarter in [0.25, 0.5, 0.75]:
		var tick := TorusMesh.new()
		tick.inner_radius = r * (1.0 + 0.04 * quarter)
		tick.outer_radius = r * (1.0 + 0.04 * quarter) + 0.0016
		var line := _add(tick, mark, Vector3(0, floor_h + quarter * inner_h(), 0))
		line.scale = Vector3(1.0, 0.7, 1.0)
	for n in range(3):
		var column := CylinderMesh.new()
		column.bottom_radius = r * 0.93
		column.top_radius = r * 0.93
		column.height = 1.0
		# Drawn after the glass so a dark drink is not washed out by the two faces of the shell.
		var liquid := StandardMaterial3D.new()
		liquid.render_priority = 1
		var layer := _add(column, liquid, Vector3.ZERO)
		layer.visible = false
		layers.append(layer)
	var grains := CylinderMesh.new()
	grains.bottom_radius = r * 0.6
	grains.top_radius = r * 0.5
	grains.height = 1.0
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.98, 0.98, 0.96)
	sugar = _add(grains, white, Vector3(0, floor_h, 0))
	sugar.visible = false

func _add(shape: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	node.position = at
	add_child(node)
	return node

func _colour_of(item: String) -> Color:
	return COLOURS.get(item, Color.WHITE)

# The colour everything makes once it is mixed.
func mixed(vessel: RefCounted) -> Color:
	var total: float = vessel.total()
	if total <= 0.0:
		return Color.WHITE
	var tint := Color(0, 0, 0, 0)
	for item in Data.LIQUIDS:
		var share: float = vessel.amount(item) / total
		tint += _colour_of(item) * share
	if vessel.count("lemon") > 0:
		tint = tint.lerp(LEMON_TINT, 0.5 if vessel.amount("coffee") <= 0.0 else 0.12)
	tint.a = 0.92
	return tint

func refresh(vessel: RefCounted, delta: float) -> void:
	blend = move_toward(blend, 1.0 if vessel.stirred else 0.0, delta * 2.5)
	var inner := inner_h()
	var y := floor_h
	var used := 0
	var mix := mixed(vessel)
	for item in vessel.log:
		if not vessel.amounts.has(item) or used >= layers.size():
			continue
		var layer: MeshInstance3D = layers[used]
		var span: float = minf(vessel.amount(item), 1.0) * inner
		layer.visible = span > 0.0005
		layer.scale = Vector3(1.0, maxf(span, 0.0001), 1.0)
		layer.position.y = y + span * 0.5
		(layer.material_override as StandardMaterial3D).albedo_color = _colour_of(item).lerp(mix, blend)
		(layer.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		y += span
		used += 1
	for n in range(used, layers.size()):
		layers[n].visible = false
	var top := minf(y, floor_h + inner)
	sugar.visible = vessel.count("sugar") > 0 and blend < 0.5
	sugar.scale = Vector3(1.0, 0.004 + 0.003 * minf(vessel.count("sugar"), 4), 1.0)
	_float(cubes, minf(vessel.count("ice"), 8), top, true)
	_float(slices, minf(vessel.count("lemon"), 6), top, false)

# Ice cubes and lemon slices bob at the surface: as many as the vessel holds.
func _float(list: Array, count: int, top: float, ice: bool) -> void:
	while list.size() > count:
		list.pop_back().queue_free()
	while list.size() < count:
		var n := list.size()
		var piece := MeshInstance3D.new()
		var shape: Mesh
		var material := StandardMaterial3D.new()
		if ice:
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE * radius * 0.7
			shape = cube
			material.albedo_color = Color(0.8, 0.94, 1.0, 0.85)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.roughness = 0.05
			piece.rotation = Vector3(0.4 * n, 0.9 * n, 0.2 * n)
		else:
			var disc := CylinderMesh.new()
			disc.bottom_radius = radius * 0.55
			disc.top_radius = radius * 0.55
			disc.height = 0.004
			shape = disc
			material.albedo_color = Color(0.98, 0.85, 0.2)
		piece.mesh = shape
		piece.material_override = material
		piece.set_meta("spot", Vector2.from_angle(n * 2.4 + (0.6 if ice else 0.0)) * radius * (0.25 + 0.12 * (n % 3)))
		add_child(piece)
		list.append(piece)
	for piece: MeshInstance3D in list:
		var spot: Vector2 = piece.get_meta("spot")
		piece.position = Vector3(spot.x, minf(top, height - 0.012) + (radius * 0.2 if ice else 0.003), spot.y)

func clear_floaters() -> void:
	for piece in cubes + slices:
		piece.queue_free()
	cubes = []
	slices = []
