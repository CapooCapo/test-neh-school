extends Node3D
# Peter's desk, built here: a dark board with cut corners and a shallow bay where he sits, on two
# slanted steel legs with long feet, a beam under the back and a rail between the legs.
# Origin on the floor under the middle of the board; he sits on the +Z side.
const SIZE := Vector3(1.44, 0.76, 0.74)
const BOARD := 0.028
const CORNER := 0.07
# The bay: half its width at the edge and at its bottom, and how deep it is cut.
const BAY := Vector3(0.34, 0.26, 0.05)
const LEG_X := 0.58
const TUBE := 0.05

func _ready() -> void:
	var board := _paint(Color(0.075, 0.078, 0.085), 0.55, 0.0)
	var steel := _paint(Color(0.12, 0.125, 0.135), 0.4, 0.5)
	var top := MeshInstance3D.new()
	top.mesh = _board()
	top.material_override = board
	add_child(top)
	var under := SIZE.y - BOARD
	for side in [-1.0, 1.0]:
		var x: float = LEG_X * side
		_box(Vector3(TUBE, 0.03, SIZE.z - 0.1), Vector3(x, 0.015, 0), steel)
		_box(Vector3(TUBE, 0.03, SIZE.z - 0.16), Vector3(x, under - 0.015, 0), steel)
		# From the front of the foot up to the back of the board.
		var low := Vector3(x, 0.03, 0.16)
		var high := Vector3(x, under - 0.03, -0.16)
		var leg := _box(Vector3(TUBE, low.distance_to(high) + 0.03, 0.07), (low + high) * 0.5, steel)
		leg.rotation.x = atan2(high.z - low.z, high.y - low.y)
	_box(Vector3(LEG_X * 2.0, 0.06, 0.03), Vector3(0, under - 0.04, -0.26), steel)
	_box(Vector3(LEG_X * 2.0, 0.025, 0.025), Vector3(0, 0.42, -0.02), steel)

func _paint(color: Color, roughness: float, metal: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = roughness
	paint.metallic = metal
	return paint

func _box(size: Vector3, at: Vector3, paint: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = paint
	mesh.position = at
	add_child(mesh)
	return mesh

# The outline seen from above, x and z.
static func outline() -> PackedVector2Array:
	var x := SIZE.x * 0.5
	var z := SIZE.z * 0.5
	return PackedVector2Array([
		Vector2(-x + CORNER, -z), Vector2(x - CORNER, -z), Vector2(x, -z + CORNER), Vector2(x, z - CORNER), Vector2(x - CORNER, z),
		Vector2(BAY.x, z), Vector2(BAY.y, z - BAY.z), Vector2(-BAY.y, z - BAY.z), Vector2(-BAY.x, z),
		Vector2(-x + CORNER, z), Vector2(-x, z - CORNER), Vector2(-x, -z + CORNER)])

func _board() -> ArrayMesh:
	var points := outline()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := Geometry2D.triangulate_polygon(points)
	for face in [[SIZE.y, Vector3.UP], [SIZE.y - BOARD, Vector3.DOWN]]:
		for i in range(0, faces.size(), 3):
			_triangle(tool, [points[faces[i]], points[faces[i + 1]], points[faces[i + 2]]].map(func(p): return Vector3(p.x, face[0], p.y)), face[1])
	for i in range(points.size()):
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var out := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
		var corners := [Vector3(a.x, SIZE.y, a.y), Vector3(b.x, SIZE.y, b.y), Vector3(b.x, SIZE.y - BOARD, b.y), Vector3(a.x, SIZE.y - BOARD, a.y)]
		_triangle(tool, [corners[0], corners[1], corners[2]], out)
		_triangle(tool, [corners[0], corners[2], corners[3]], out)
	return tool.commit()

# Wound so that it is seen from the side `normal` points to (front faces are clockwise).
func _triangle(tool: SurfaceTool, points: Array, normal: Vector3) -> void:
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(normal) > 0.0:
		points = [points[0], points[2], points[1]]
	for point in points:
		tool.set_normal(normal)
		tool.add_vertex(point)
