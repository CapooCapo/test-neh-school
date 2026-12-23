extends Node3D
# Peter's gaming PC on his desk: screen, tower, speakers, keyboard and mouse from one model
# (assets/home/gaming_desktop_pc.glb, CC BY 4.0, see ASSETS.md). The model is 685 loose pieces on
# a wooden slab: the slab and the power lead that hangs through it are left out, and the rest is
# joined into one mesh with a surface for each material.
const MODEL := preload("res://assets/home/gaming_desktop_pc.glb")
# Model units to metres: the screen comes out 0.65 m wide.
const SIZE := 0.1
const SLAB := "Cube_Material_0"
const LEFT_OUT := [SLAB, "BezierCurve_003_Material_091_0"]
const SCREEN := "MY SCREEN"
# The part of the screen's picture that is only wallpaper: its author's own taskbar and icons
# (real programs) stay out of the frame. x, y, width, height of the texture.
const WALLPAPER := Rect2(0.13, 0.055, 0.87, 0.945)

# `at` is the middle of the desk's top. The screen faces +Z.
func setup(at: Vector3) -> void:
	var model: Node3D = MODEL.instantiate()
	add_child(model)
	var tools := {}
	var box := AABB()
	var first := true
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var label := String(part.name)
		var place: Transform3D = global_transform.affine_inverse() * part.global_transform
		var bounds: AABB = place * part.get_aabb()
		if label in LEFT_OUT:
			continue
		box = bounds if first else box.merge(bounds)
		first = false
		for i in range(part.mesh.get_surface_count()):
			var material: Material = part.get_active_material(i)
			if label.begins_with(SCREEN):
				material = _wallpaper(material)
			if not tools.has(material):
				tools[material] = SurfaceTool.new()
			tools[material].append_from(part.mesh, i, place)
	model.free()
	var mesh := ArrayMesh.new()
	for material in tools:
		tools[material].set_material(material)
		tools[material].commit(mesh)
	var joined := MeshInstance3D.new()
	joined.name = "Computer"
	joined.mesh = mesh
	add_child(joined)
	# The model's front is its +X.
	var turn := Basis(Vector3.UP, -PI * 0.5) * Basis.from_scale(Vector3.ONE * SIZE)
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	joined.transform = Transform3D(turn, at - turn * foot)

func _wallpaper(material: Material) -> Material:
	var own: BaseMaterial3D = material.duplicate()
	own.uv1_scale = Vector3(WALLPAPER.size.x, WALLPAPER.size.y, 1.0)
	own.uv1_offset = Vector3(WALLPAPER.position.x, WALLPAPER.position.y, 0.0)
	return own
