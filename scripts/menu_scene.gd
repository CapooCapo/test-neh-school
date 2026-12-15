extends Node3D
# The menu backdrop: an empty classroom on a sunny afternoon, turned into a detective's case
# room. A clean blackboard, clues pinned to a cork board and tied with red string, and a chess
# game left unfinished on a desk by the window.
const Rules := preload("res://scripts/chess/chess_rules.gd")
const Settings := preload("res://scripts/game_settings.gd")
const WALL := "res://assets/polyhaven_corridor/textures/%s_diff.jpg"
const POSITION := "r1bqk2r/ppp2ppp/2n2n2/3pp3/1b1PP3/2N2N2/PPP2PPP/R1BQKB1R w KQkq - 0"
const EYE := Vector3(2.9, 1.3, 2.9)
const GAZE := Vector3(-0.9, 0.95, -4.0)
const BACK_WALL := -8.27
# Where the clues sit on the cork board, in its own plane (metres from its centre).
const CLUES := [[Vector2(-0.8, 0.35), Color(0.96, 0.95, 0.9)], [Vector2(0.05, 0.45), Color(1.0, 0.88, 0.4)],
	[Vector2(0.85, 0.25), Color(0.96, 0.95, 0.9)], [Vector2(-0.45, -0.35), Color(1.0, 0.88, 0.4)], [Vector2(0.6, -0.4), Color(0.96, 0.95, 0.9)]]
const STRINGS := [[0, 1], [1, 2], [0, 3], [3, 4], [1, 4]]
var camera: Camera3D
var clock := 0.0

func _ready() -> void:
	_sky()
	_room()
	_furniture()
	_case_board()
	camera = Camera3D.new()
	camera.fov = 58.0
	add_child(camera)
	camera.look_at_from_position(EYE, GAZE)
	camera.current = true

func _sky() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.7, 0.83, 0.95)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(1.0, 0.95, 0.86)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.ssao_enabled = true
	environment.glow_enabled = true
	environment.glow_intensity = 0.3
	environment.fog_enabled = true
	environment.fog_density = 0.003
	environment.fog_light_color = Color(1.0, 0.93, 0.8)
	Settings.track(environment)
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	# Low afternoon sun through the window wall, so the posts cast bars of light across the desks.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, 102, 0)
	sun.light_color = Color(1.0, 0.86, 0.62)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 2.8, -2)
	fill.light_color = Color(1.0, 0.96, 0.9)
	fill.light_energy = 0.7
	fill.omni_range = 12.0
	add_child(fill)

func _texture(name_of: String, tint: Color, scale_by: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load(WALL % name_of)
	paint.albedo_color = tint
	paint.uv1_triplanar = true
	paint.uv1_world_triplanar = true
	paint.uv1_scale = Vector3.ONE * scale_by
	paint.roughness = 0.9
	return paint

func _flat(colour: Color, roughness := 0.8) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = roughness
	return paint

func _box(at: Vector3, size: Vector3, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = paint
	part.position = at
	add_child(part)
	return part

func _room() -> void:
	var wall := _flat(Color(0.95, 0.9, 0.78), 0.9)
	var floor_tile := _texture("floor_tiles_02", Color(0.86, 0.8, 0.72), 0.5)
	_box(Vector3(0, -0.1, -2), Vector3(11, 0.2, 14), floor_tile)
	_box(Vector3(0, 3.3, -2), Vector3(11, 0.2, 14), _flat(Color(0.97, 0.96, 0.93), 0.9))
	_box(Vector3(-5.4, 1.6, -2), Vector3(0.2, 3.4, 14), wall)
	_box(Vector3(0, 1.6, -8.4), Vector3(11, 3.4, 0.2), wall)
	_box(Vector3(0, 1.6, 4.6), Vector3(11, 3.4, 0.2), wall)
	# The window wall: posts with open panes between them, and a white frame bar across each.
	for z in [-8.0, -5.0, -2.0, 1.0, 4.0]:
		_box(Vector3(5.4, 1.6, z), Vector3(0.25, 3.4, 0.8), wall)
	_box(Vector3(5.4, 0.45, -2), Vector3(0.25, 0.9, 14), wall)
	_box(Vector3(5.4, 3.0, -2), Vector3(0.25, 0.6, 14), wall)
	_box(Vector3(5.4, 1.75, -2), Vector3(0.06, 0.05, 14), _flat(Color(0.96, 0.96, 0.94), 0.4))
	_box(Vector3(-0.8, 1.7, BACK_WALL), Vector3(6.0, 1.7, 0.06), _flat(Color(0.14, 0.32, 0.24), 0.6))

# A cork board beside the blackboard: photos and notes pinned up, joined with red string.
func _case_board() -> void:
	var centre := Vector3(3.6, 1.7, BACK_WALL)
	_box(centre, Vector3(2.4, 1.4, 0.05), _flat(Color(0.7, 0.52, 0.32), 0.95))
	var spots: Array[Vector3] = []
	for clue in CLUES:
		var at := centre + Vector3(clue[0].x, clue[0].y, 0.035)
		_box(at, Vector3(0.32, 0.24, 0.01), _flat(clue[1]))
		_box(at + Vector3(0, 0.09, 0.01), Vector3(0.03, 0.03, 0.02), _flat(Color(0.85, 0.12, 0.1), 0.4))
		spots.append(at + Vector3(0, 0.09, 0.02))
	var string := _flat(Color(0.8, 0.1, 0.08), 0.6)
	for pair in STRINGS:
		var from: Vector3 = spots[pair[0]]
		var to: Vector3 = spots[pair[1]]
		var line := _box((from + to) * 0.5, Vector3(from.distance_to(to), 0.012, 0.006), string)
		line.rotation.z = atan2(to.y - from.y, to.x - from.x)

func _model(asset: String, at: Vector3, tall: float, turn: Vector3) -> Node3D:
	var item: Node3D = load("res://assets/polyhaven_corridor/%s/%s.gltf" % [asset, asset]).instantiate()
	add_child(item)
	item.position = at
	item.rotation = turn
	item.scale = Vector3.ONE * tall
	return item

func _top_of(item: Node3D) -> float:
	var top := 0.0
	for part in item.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (part.global_transform * part.get_aabb()).end.y)
	return top

func _furniture() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 2009
	for x in [-3.6, -1.2, 1.2, 3.6]:
		for z in [-5.0, -3.0, -1.0, 1.0]:
			var spin: float = dice.randf_range(-0.08, 0.08)
			_model("SchoolDesk_01", Vector3(x, 0, z), 1.0, Vector3(0, spin, 0))
			_model("SchoolChair_01", Vector3(x + dice.randf_range(-0.1, 0.1), 0, z + 0.75), 1.0, Vector3(0, PI + spin, 0))
	var chess: Node3D = preload("res://scripts/chess/chess_table.gd").new()
	add_child(chess)
	var desk: Node3D = _model("SchoolDesk_01", Vector3(2.15, 0, 1.75), 1.0, Vector3(0, 0.5, 0))
	chess.position = Vector3(2.15, _top_of(desk), 1.75)
	chess.rotation.y = PI + 0.5
	chess.scale = Vector3.ONE * 0.8
	chess.lay(Rules.new(POSITION).board)

func _process(delta: float) -> void:
	clock += delta
	camera.position = EYE + Vector3(sin(clock * 0.13) * 0.22, sin(clock * 0.19) * 0.05, 0)
	camera.look_at(GAZE)
