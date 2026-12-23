extends Node3D
# The cooking corner of Peter's kitchen, between and on the counters home_world.gd builds: the gas
# stove with its pot and pan, the sink, the chopping board, a bowl and the chilli sauce, and the
# lamp over them. Only furniture.
const KIT := "res://assets/kitchen/%s.glb"
const TOP := 0.92
const STOVE := Vector3(5.2, TOP, 0.42)
const BURNER := 0.166
const BURNER_TOP := 0.2
const BOARD := Vector3(4.0, TOP, 0.44)
const BOWL := Vector3(4.56, TOP, 0.46)
const SINK := Vector3(3.2, TOP, 0.42)
const SINK_SIZE := Vector3(0.6, TOP, 0.66)

func setup() -> void:
	_model("gas_stove", 0.68, STOVE)
	_model("pot", 0.3, STOVE + Vector3(-BURNER, BURNER_TOP, 0))
	# The pan's handle is along its +X; its round body sits 0.08 m the other way from the
	# model's centre. Put the body over the burner, handle out to the front right.
	var turn := Basis(Vector3.UP, -0.6)
	_model("pan", 0.42, STOVE + Vector3(BURNER, BURNER_TOP, 0) - turn * Vector3(-0.081, 0, 0), turn)
	_board()
	_sink()
	_model("bowl", 0.19, BOWL)
	var chili := _model("chili_sauce", 0.19, Vector3(4.36, TOP, 0.2))
	_label(chili, "TƯƠNG ỚT", Vector3(0, 0.085, 0.034), 30, Color(1, 0.96, 0.86), 0.0)
	var light := OmniLight3D.new()
	light.position = Vector3(4.4, 1.75, 0.75)
	light.omni_range = 2.2
	light.light_energy = 0.55
	light.light_color = Color(1.0, 0.93, 0.82)
	add_child(light)

# Kenney's sink cabinet, stretched to fill the gap left for it in the counter run.
func _sink() -> void:
	var model: Node3D = load(KIT % "sink").instantiate()
	add_child(model)
	var box := AABB()
	var first := true
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var piece: AABB = part.transform * part.mesh.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	var stretch := Vector3(SINK_SIZE.x / box.size.x, SINK_SIZE.y / box.size.y, SINK_SIZE.z / box.size.z)
	# Turned around so the tap is at the back, against the wall.
	var turn := Basis(Vector3.UP, PI)
	var anchor := Vector3(box.get_center().x, box.position.y, box.get_center().z) * stretch
	model.transform = Transform3D(turn * Basis.from_scale(stretch), Vector3(SINK.x, 0, SINK.z) - turn * anchor)

func _board() -> void:
	var board: Node3D = load("res://assets/kitchen/cutting_board/wooden_cutting_board.gltf").instantiate()
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.add_child(board)
	_fit(pivot, board, 0.36, Basis.IDENTITY)
	pivot.position = BOARD

func _model(file: String, longest: float, at: Vector3, tilt := Basis.IDENTITY, parent: Node3D = null) -> Node3D:
	var pivot := Node3D.new()
	(parent if parent != null else self).add_child(pivot)
	var model: Node3D = load(KIT % file).instantiate()
	pivot.add_child(model)
	_fit(pivot, model, longest, tilt)
	pivot.position = at
	return pivot

# Scales the model so its longest side is `longest`, standing on the pivot's origin.
func _fit(pivot: Node3D, model: Node3D, longest: float, tilt: Basis) -> void:
	model.transform = Transform3D(tilt, Vector3.ZERO)
	var inverse := pivot.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var piece: AABB = (inverse * part.global_transform) * part.mesh.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	var size := longest / maxf(box.size.x, maxf(box.size.y, box.size.z))
	var centre := box.get_center()
	model.transform = Transform3D(tilt.scaled(Vector3.ONE * size), Vector3(-centre.x, -box.position.y, -centre.z) * size)

func _label(on: Node3D, text: String, at: Vector3, font_size: int, colour: Color, turn: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0006
	label.modulate = colour
	label.outline_modulate = Color(0.45, 0.04, 0.03)
	label.outline_size = 10
	label.position = at
	label.rotation.z = turn
	on.add_child(label)
	return label
