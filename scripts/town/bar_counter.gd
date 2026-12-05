extends Node3D
# The bar counter beside Cà Phê Bến Sông: a steel table with an espresso machine, a measuring jug, a glass,
# condensed milk, sugar, lemon, ice, a pitcher, a spoon, a bin and a clipboard of recipes. E at the table
# starts a shift (bartender_job.gd): the camera settles over the table and the player works it with the
# mouse, one hand at a time, like cooking the noodles. A customer comes to the far side of the table;
# click them to hear the order; make it; carry the glass to them.
#
#   Hand empty:  click the jug, glass, tin, pitcher or spoon to pick it up; click the sugar, lemon or ice
#                for a spoon / half a lemon / a cube; hold the mouse on the machine to run coffee.
#   Holding a vessel (jug, glass):  click the spot under the machine's spout to stand it there, the glass
#                to tip the jug into it, the bin to pour it away, the customer to hand the glass over.
#   Holding the tin or pitcher:  hold the mouse on the glass to pour (the seconds count); click elsewhere
#                to put it back.  Holding a spoon / lemon / ice:  click the glass to put it in.
#   Two kinds of customer: takeaway ones stand at the counter; dine-in ones sit at the café's own table. For a
#   dine-in order the player leaves the counter (leave_counter), walks to the seated customer and takes the
#   order there (E), comes back and makes the drink, puts the glass on the tray and carries it out (it shows in
#   their hand) and hands it over at the table (E). Going back to the counter with it puts it down again.
# The rules live in scripts/town/bar/ (session, vessel, evaluator); this node is the table and the hands.
signal hint_changed(text: String)
signal customer_spoke(customer: String, line: String)
signal answered(result: Dictionary)
signal shift_over(summary: Dictionary)
signal reading_changed(on: bool)
signal left_counter
signal customer_arrived(dine_in: bool)
const Data := preload("res://scripts/town/bar/bar_data.gd")
const Vessel := preload("res://scripts/town/bar/bar_vessel.gd")
const VesselView := preload("res://scripts/town/bar/bar_vessel_view.gd")
const Session := preload("res://scripts/town/bar/bar_session.gd")
const Person := preload("res://scripts/town/town_person.gd")
const MACHINE := "res://assets/audio/kitchen/free_stylized_coffee_machine_3d_model.glb"
const CLIPBOARD := "res://assets/kitchen/clipboard_with_pen_and_paper_low-poly.glb"
const SOUND_BREW := "res://assets/audio/kitchen/boil_loop.ogg"
const SOUND_POUR := "res://assets/audio/water_leak.wav"
const SOUND_SET := "res://assets/audio/kitchen/can_on_table.ogg"
const ICE_SOUND := preload("res://assets/audio/iceCup.mp3")
const MIX_SOUND := preload("res://assets/audio/mix.mp3")
const ICE_SLICE := Vector2(0.0, 0.72)
const MIX_SLICE := Vector2(0.9, 1.7)
# Metres, local y = 0 is the table top, +z toward the player, the customer stands on the far side.
const MACHINE_POS := Vector3(-0.12, 0.21, -0.17)
const MACHINE_SCALE := 0.42
const SPOUT := Vector3(-0.125, 0.2, -0.155)
const SLOT := Vector3(-0.125, 0.065, -0.155)
# Radius and the height band (table space) of the cup baked into the machine model.
const CUP_CUT := Vector3(0.06, 0.062, 0.13)
const CUP_HOME := Vector3(0.02, 0.0, 0.14)
const JUG_HOME := Vector3(-0.17, 0.0, 0.14)
const TIN_HOME := Vector3(0.2, 0.0, -0.07)
const PITCHER_HOME := Vector3(0.42, 0.0, 0.0)
const SUGAR_POS := Vector3(0.31, 0.0, -0.19)
const STIR_HOME := Vector3(0.3, 0.004, 0.17)
const LEMON_POS := Vector3(-0.42, 0.0, 0.0)
const ICE_POS := Vector3(-0.42, 0.0, -0.14)
const BIN_POS := Vector3(0.5, 0.0, 0.17)
const CLIP_POS := Vector3(-0.38, 0.004, 0.22)
const BOARD_POS := Vector3(1.0, -0.32, 0.1)
const TRAY_POS := Vector3(0.5, 0.0, -0.17)
# The glass in the player's hand while it is carried out (in the player's camera space).
const CARRY_POS := Vector3(0.22, -0.26, -0.5)
const CUSTOMER_POS := Vector3(0.28, -0.875, -0.82)
# Where a takeaway customer walks in from and back out to, from their place (the street side).
const CUSTOMER_PATH := Vector3(1.6, 0.0, -0.1)
const CUSTOMER_HAND := Vector3(0.26, 0.17, -0.42)
const HAND_Y := 0.12
const TABLE_X := 0.52
const TABLE_Z := Vector2(-0.25, 0.3)
# Lips of the pouring tools, in their own space (where the liquid leaves).
const LIPS := {"tin": Vector3(-0.03, 0.09, 0.0), "pitcher": Vector3(-0.04, 0.17, 0.0), "jug": Vector3(-0.045, 0.1, 0.0)}
const RADII := {"cup": 0.05, "jug": 0.045, "tin": 0.04, "pitcher": 0.06, "stir": 0.05, "sugar": 0.05, "lemon": 0.055, "ice": 0.055}
const NAMES := {"cup": "Ly", "jug": "Ca đong", "tin": "Sữa đặc", "pitcher": "Bình nước", "stir": "Muỗng khuấy", "sugar": "Đường", "lemon": "Chanh",
	"ice": "Đá", "machine": "Máy pha (giữ chuột)", "bin": "Thùng rác", "clip": "Công thức", "customer": "Khách", "spout": "Chỗ dưới vòi", "tray": "Khay · mang ra bàn"}
const ARRIVE_DELAY := 1.4
const ANSWER_DELAY := 3.2
const LEAVE_AT := 1.6
const CUSTOMER_LOOKS := ["Female_Adult_05", "Male_Adult_01", "Female_Adult_02", "Male_Adult_06", "Female_Adult_12", "Male_Adult_14", "Female_Adult_07"]
const CUSTOMER_NAMES := ["Cô gái áo xanh", "Chú xe ôm", "Bạn học sinh", "Anh bán vé số", "Bác bảo vệ", "Chị bán hàng", "Cậu sinh viên", "Ông cụ đọc báo"]
var ui_parent: Control
var camera: Camera3D
var board: Node3D
var machine: Node3D
var session: RefCounted
var cup: RefCounted
var jug: RefCounted
var views := {}                 # "cup" / "jug" -> VesselView
var items := {}                 # props that can be picked up: id -> {"node", "home"}
var temp: Node3D                # the spoon of sugar, half lemon or ice cube in hand
var cup_at := "home"            # "home", "spout", "hand" or "gone"
var jug_at := "home"            # "home", "spout" or "hand"
var held := ""                  # "", "cup", "jug", "tin", "pitcher", "stir", "sugar", "lemon", "ice"
var pouring := false            # the mouse is down on the glass with the tin or pitcher
var brewing := false            # the mouse is down on the machine
var pour_seconds := 0.0
var active := false
var busy := false
var reading := false
var away := false               # the shift goes on but the player has walked out from behind the counter
var carrying := false           # the glass is in the player's hand on its way to a seated customer
var dining := {}                # {"seat": Callable(look) -> a seated Node3D, "spot": Vector3}; empty: everyone takes away
var tray: Node3D
var _seated := false
var _shift_back: Camera3D
var instant := false            # tests: animations finish at once
var real_mouse := true
var hover := ""
var pointer := Vector2(-1, -1)
var customer: Node3D
var customer_in := false        # at the counter
var plays := {"ice": 0, "mix": 0}
var _wait := 0.0
var _answer_clock := 0.0
var _left := false
var _tilt := 0.0
var _hand_goal := Vector3.ZERO
var _stream_pour: MeshInstance3D
var _stream_brew: MeshInstance3D
var _puddle: MeshInstance3D
var _tip: Label3D
var _brew_sound: AudioStreamPlayer
var _pour_sound: AudioStreamPlayer
var _set_sound: AudioStreamPlayer
var _ice_player: AudioStreamPlayer
var _mix_player: AudioStreamPlayer
var _stop_ice := 0.0
var _stop_mix := 0.0
var _clip: Node3D
var _clip_request := false
var _card: Control
var _last_hint := ""
var _return_camera: Camera3D

func build(ui: Control) -> void:
	ui_parent = ui
	real_mouse = DisplayServer.get_name() != "headless"
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.02
	add_child(camera)
	camera.transform = rest_camera()
	_table()
	_board()
	_machine()
	_vessels()
	_tools()
	_containers()
	_bin()
	_tray()
	_streams()
	_clipboard_placeholder()
	_brew_sound = _player(SOUND_BREW, -14.0)
	_pour_sound = _player(SOUND_POUR, -10.0)
	_set_sound = _player(SOUND_SET, -12.0)
	_ice_player = _player("", -4.0, ICE_SOUND)
	_mix_player = _player("", -6.0, MIX_SOUND)
	_tip = Label3D.new()
	_tip.font_size = 36
	_tip.pixel_size = 0.0006
	_tip.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tip.no_depth_test = true
	_tip.outline_size = 8
	_tip.outline_modulate = Color(0, 0, 0, 0.9)
	_tip.visible = false
	add_child(_tip)
	if ResourceLoader.exists(CLIPBOARD):
		ResourceLoader.load_threaded_request(CLIPBOARD)
		_clip_request = true

# Where the camera stands during a shift, in the table's own space.
func rest_camera() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, 0.84)).looking_at(Vector3(0.0, 0.2, -0.2))

func clip_camera() -> Transform3D:
	return Transform3D(Basis.IDENTITY, CLIP_POS + Vector3(0.0, 0.42, 0.12)).looking_at(CLIP_POS)

func _player(path: String, volume: float, stream: AudioStream = null) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream if stream != null else load(path)
	player.volume_db = volume
	add_child(player)
	return player

# ---- building the table ---------------------------------------------------------------------

func _material(colour: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = rough
	material.metallic = metal
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

func _mesh(shape: Mesh, material: Material, at: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	node.position = at
	(parent if parent != null else self).add_child(node)
	return node

func _cylinder(radius: float, height: float, top_radius := -1.0) -> CylinderMesh:
	var shape := CylinderMesh.new()
	shape.bottom_radius = radius
	shape.top_radius = radius if top_radius < 0.0 else top_radius
	shape.height = height
	shape.radial_segments = 28
	shape.rings = 1
	return shape

func _table() -> void:
	_mesh(BoxMesh.new(), _material(Color(0.13, 0.14, 0.16), 1.0), Vector3(0, -0.025, 0)).scale = Vector3(1.24, 0.05, 0.72)
	_mesh(BoxMesh.new(), _material(Color(0.2, 0.34, 0.32), 0.8), Vector3(0, -0.46, 0)).scale = Vector3(1.14, 0.82, 0.6)

# The board beside the table lists the drinks; E reads it (bartender_job.read_menu).
func _board() -> void:
	board = Node3D.new()
	board.position = BOARD_POS
	# Turned to face the street side, where customers come up to the counter.
	board.rotation.y = -0.25 + PI
	add_child(board)
	var frame := _mesh(BoxMesh.new(), _material(Color(0.5, 0.36, 0.24), 0.5), Vector3.ZERO, board)
	frame.scale = Vector3(0.58, 0.78, 0.03)
	var slate := _mesh(BoxMesh.new(), _material(Color(0.1, 0.17, 0.15), 0.9), Vector3(0, 0, 0.016), board)
	slate.scale = Vector3(0.5, 0.7, 0.01)
	for side in [-1.0, 1.0]:
		var leg := _mesh(BoxMesh.new(), _material(Color(0.5, 0.36, 0.24), 0.5), Vector3(side * 0.22, -0.3, -0.07), board)
		leg.scale = Vector3(0.03, 0.6, 0.03)
		leg.rotation.x = -0.28
	var chalk := Color(0.96, 0.95, 0.88)
	var lines := [["THỰC ĐƠN", 0.27, 54, Color(1.0, 0.85, 0.35)]]
	var y := 0.13
	for drink in Data.drinks():
		lines.append([drink.display_name, y, 38, chalk])
		y -= 0.1
	lines.append(["thêm đá · ít sữa · không đường", -0.17, 24, Color(0.7, 0.85, 0.8)])
	lines.append(["bấm E để xem", -0.27, 26, Color(0.7, 0.85, 0.8)])
	for line in lines:
		var text := Label3D.new()
		text.text = line[0]
		text.font_size = line[2]
		text.pixel_size = 0.0007
		text.modulate = line[3]
		text.position = Vector3(0, line[1], 0.024)
		board.add_child(text)

func _machine() -> void:
	machine = Node3D.new()
	machine.position = MACHINE_POS
	add_child(machine)
	var model: Node3D = load(MACHINE).instantiate()
	model.scale = Vector3.ONE * MACHINE_SCALE
	model.rotation.y = -PI * 0.5
	machine.add_child(model)
	for found in model.find_children("*", "MeshInstance3D", true, false):
		_strip_cup(found, model)

# The model has a cup baked into its tray. Its triangles are cut out so the jug and the glass the player
# stands under the spout are the only cups there.
func _strip_cup(node: MeshInstance3D, model: Node3D) -> void:
	var shape: ArrayMesh = node.mesh
	var arrays := shape.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(shape.surface_get_material(0))
	var frame := Basis(Vector3.UP, model.rotation.y) * MACHINE_SCALE
	for at in range(0, indices.size(), 3):
		var middle := Vector3.ZERO
		for corner in range(3):
			middle += vertices[indices[at + corner]]
		var spot: Vector3 = MACHINE_POS + frame * (middle / 3.0)
		var dx := spot.x - SLOT.x
		var dz := spot.z - SLOT.z
		if dx * dx + dz * dz < CUP_CUT.x * CUP_CUT.x and spot.y > CUP_CUT.y and spot.y < CUP_CUT.z:
			continue
		for corner in range(3):
			var i := indices[at + corner]
			tool.set_normal(normals[i])
			tool.set_uv(uvs[i])
			tool.add_vertex(vertices[i])
	tool.generate_tangents()
	var cut: ArrayMesh = tool.commit()
	node.mesh = cut

func _vessels() -> void:
	cup = Vessel.new("cup")
	jug = Vessel.new("jug")
	var glass := VesselView.new()
	glass.build(0.034, 0.11, false, Color(0.82, 0.92, 0.97, 0.3))
	add_child(glass)
	views["cup"] = glass
	var measure := VesselView.new()
	measure.build(0.03, 0.1, true, Color(0.55, 0.78, 0.9, 0.32))
	add_child(measure)
	views["jug"] = measure
	items["cup"] = {"node": glass, "home": CUP_HOME}
	items["jug"] = {"node": measure, "home": JUG_HOME}
	glass.position = CUP_HOME
	measure.position = JUG_HOME
	_puddle = _mesh(_cylinder(0.07, 0.002), _material(Color(0.25, 0.14, 0.08), 0.3), Vector3(0, 0.001, 0))
	_puddle.visible = false

func _tools() -> void:
	var tin := Node3D.new()
	add_child(tin)
	var body := _mesh(_cylinder(0.031, 0.09), _material(Color(0.95, 0.9, 0.75), 0.5), Vector3(0, 0.045, 0), tin)
	_mesh(_cylinder(0.0315, 0.03), _material(Color(0.8, 0.14, 0.12), 0.5), Vector3(0, 0.0, 0), body)
	_mesh(_cylinder(0.026, 0.004), _material(Color(0.4, 0.4, 0.42), 0.3, 0.6), Vector3(0, 0.046, 0), body)
	var label := Label3D.new()
	label.text = "SỮA ĐẶC"
	label.font_size = 26
	label.pixel_size = 0.0004
	label.position = Vector3(0, 0.02, 0.032)
	label.modulate = Color(0.2, 0.2, 0.3)
	tin.add_child(label)
	tin.position = TIN_HOME
	items["tin"] = {"node": tin, "home": TIN_HOME}
	var pitcher := Node3D.new()
	add_child(pitcher)
	var glass := _material(Color(0.75, 0.9, 0.98, 0.5), 0.1)
	_mesh(_cylinder(0.04, 0.17, 0.044), glass, Vector3(0, 0.085, 0), pitcher)
	_mesh(_cylinder(0.037, 0.1, 0.04), _material(Color(0.7, 0.88, 0.97, 0.7), 0.1), Vector3(0, 0.055, 0), pitcher)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.012
	handle.outer_radius = 0.032
	_mesh(handle, glass, Vector3(0.048, 0.09, 0), pitcher).rotation.x = PI * 0.5
	pitcher.position = PITCHER_HOME
	items["pitcher"] = {"node": pitcher, "home": PITCHER_HOME}
	var stir := Node3D.new()
	add_child(stir)
	_spoon(stir, Color(0.85, 0.86, 0.9), 0.17, false)
	stir.position = STIR_HOME
	stir.rotation.y = 0.5
	items["stir"] = {"node": stir, "home": STIR_HOME}

# A spoon lying along x; the bowl is at the origin.
func _spoon(parent: Node3D, colour: Color, length: float, heap: bool) -> void:
	var steel := _material(colour, 0.25, 0.8)
	var stick := _mesh(_cylinder(0.0032, length), steel, Vector3(length * 0.5, 0.0, 0.0), parent)
	stick.rotation.z = PI * 0.5
	var scoop := SphereMesh.new()
	scoop.radius = 0.011
	scoop.height = 0.012
	_mesh(scoop, steel, Vector3.ZERO, parent)
	if heap:
		var mound := SphereMesh.new()
		mound.radius = 0.009
		mound.height = 0.012
		_mesh(mound, _material(Color(0.98, 0.98, 0.96), 0.9), Vector3(0, 0.006, 0), parent)

func _containers() -> void:
	var jar := _mesh(_cylinder(0.036, 0.1, 0.032), _material(Color(0.85, 0.93, 0.95, 0.4), 0.1), SUGAR_POS + Vector3(0, 0.05, 0))
	_mesh(_cylinder(0.033, 0.075, 0.029), _material(Color(0.97, 0.97, 0.95), 0.9), Vector3(0, -0.01, 0), jar)
	_mesh(_cylinder(0.035, 0.01, 0.038), _material(Color(0.7, 0.5, 0.3), 0.5), Vector3(0, 0.054, 0), jar)
	var lemon_bowl := _mesh(_cylinder(0.034, 0.03, 0.058), _material(Color(0.62, 0.6, 0.55), 0.6), LEMON_POS + Vector3(0, 0.015, 0))
	for n in range(3):
		var half := SphereMesh.new()
		half.radius = 0.024
		half.height = 0.034
		_mesh(half, _material(Color(0.98, 0.84, 0.16), 0.45), Vector3(-0.02 + n * 0.02, 0.026, 0.008 * n), lemon_bowl).rotation.y = n * 1.3
	var ice_bowl := _mesh(_cylinder(0.034, 0.034, 0.06), _material(Color(0.45, 0.58, 0.72), 0.4), ICE_POS + Vector3(0, 0.017, 0))
	for n in range(5):
		var cube := _ice_cube(Vector3(-0.025 + (n % 3) * 0.025, 0.026 + (n / 3) * 0.02, 0.0 if n % 2 == 0 else 0.015))
		ice_bowl.add_child(cube)
		cube.rotation = Vector3(0.3 * n, 0.5 * n, 0.2)

func _ice_cube(at: Vector3) -> MeshInstance3D:
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.027
	var node := MeshInstance3D.new()
	node.mesh = cube
	node.material_override = _material(Color(0.8, 0.94, 1.0, 0.85), 0.05)
	node.position = at
	return node

func _bin() -> void:
	var bucket := _mesh(_cylinder(0.04, 0.09, 0.05), _material(Color(0.22, 0.26, 0.3), 0.5, 0.1), BIN_POS + Vector3(0, 0.045, 0))
	_mesh(_cylinder(0.04, 0.003), _material(Color(0.05, 0.05, 0.06), 0.9), Vector3(0, 0.046, 0), bucket)

func _tray() -> void:
	tray = Node3D.new()
	tray.position = TRAY_POS
	add_child(tray)
	_mesh(_cylinder(0.065, 0.006, 0.06), _material(Color(0.78, 0.8, 0.82), 0.3, 0.7), Vector3(0, 0.003, 0), tray)
	var label := Label3D.new()
	label.text = "MANG RA BÀN"
	label.font_size = 20
	label.pixel_size = 0.0004
	label.rotation.x = -PI * 0.5
	label.position = Vector3(0, 0.008, 0.0)
	label.modulate = Color(0.25, 0.27, 0.3)
	tray.add_child(label)
	tray.visible = false

func _streams() -> void:
	_stream_pour = _mesh(_cylinder(0.003, 1.0), _material(Color(1, 1, 1), 0.1), Vector3.ZERO)
	_stream_pour.visible = false
	_stream_brew = _mesh(_cylinder(0.0028, 1.0), _material(Color(0.2, 0.1, 0.05), 0.15), Vector3.ZERO)
	_stream_brew.visible = false

# A flat stand-in for the clipboard until its model (a big file) has loaded.
func _clipboard_placeholder() -> void:
	_clip = Node3D.new()
	_clip.position = CLIP_POS
	_clip.rotation.y = PI * 0.5 - 0.15
	add_child(_clip)
	_mesh(BoxMesh.new(), _material(Color(0.6, 0.42, 0.25), 0.6), Vector3(0, 0.004, 0), _clip).scale = Vector3(0.24, 0.008, 0.34)
	_mesh(BoxMesh.new(), _material(Color(0.97, 0.97, 0.95), 0.9), Vector3(0, 0.0095, 0.01), _clip).scale = Vector3(0.21, 0.002, 0.29)

func _poll_clipboard() -> void:
	if not _clip_request or ResourceLoader.load_threaded_get_status(CLIPBOARD) != ResourceLoader.THREAD_LOAD_LOADED:
		return
	_clip_request = false
	var model: Node3D = (ResourceLoader.load_threaded_get(CLIPBOARD) as PackedScene).instantiate()
	for child in _clip.get_children():
		child.queue_free()
	_clip.add_child(model)

# ---- pointer --------------------------------------------------------------------------------

func _local_ray(point: Vector2) -> Array:
	var inverse := global_transform.affine_inverse()
	return [inverse * camera.project_ray_origin(point), (inverse.basis * camera.project_ray_normal(point)).normalized()]

# Every spot the pointer could mean right now: key -> {"at", "radius"}.
func targets() -> Dictionary:
	var spots := {
		"machine": {"at": MACHINE_POS + Vector3(0, -0.03, 0), "radius": 0.16},
		"bin": {"at": BIN_POS + Vector3(0, 0.04, 0), "radius": 0.055},
		"clip": {"at": CLIP_POS + Vector3(0, 0.01, 0), "radius": 0.12},
		"sugar": {"at": SUGAR_POS + Vector3(0, 0.05, 0), "radius": RADII.sugar},
		"lemon": {"at": LEMON_POS + Vector3(0, 0.03, 0), "radius": RADII.lemon},
		"ice": {"at": ICE_POS + Vector3(0, 0.03, 0), "radius": RADII.ice},
	}
	if customer_in:
		spots["customer"] = {"at": CUSTOMER_POS + Vector3(0, 1.05, 0), "radius": 0.34}
	for id in ["cup", "jug", "tin", "pitcher", "stir"]:
		if id == "cup" and (cup_at == "gone" or cup_at == "carrying"):
			continue
		var node: Node3D = items[id].node
		spots[id] = {"at": node.position + Vector3(0, 0.05, 0), "radius": RADII[id]}
	if dine_in():
		spots["tray"] = {"at": TRAY_POS + Vector3(0, 0.01, 0), "radius": 0.07}
	if held == "cup" or held == "jug":
		spots["spout"] = {"at": SLOT + Vector3(0, 0.05, 0), "radius": 0.06}
	if held != "":
		spots.erase(held)
	return spots

# The nearest thing under a point on the screen; smaller props win where they overlap (the glass in
# front of the machine). "table" when it is only the table top, "" when it is not even that.
func pick_at(point: Vector2) -> String:
	var ray := _local_ray(point)
	var from: Vector3 = ray[0]
	var along: Vector3 = ray[1]
	var best := ""
	var best_size := INF
	var spots := targets()
	for key in spots:
		var offset: Vector3 = spots[key].at - from
		var t := offset.dot(along)
		if t <= 0.0:
			continue
		var miss := (offset - along * t).length()
		if miss <= float(spots[key].radius) and float(spots[key].radius) < best_size:
			best = key
			best_size = float(spots[key].radius)
	if best != "":
		return best
	var plane := _plane_hit(point, 0.0)
	if plane != Vector3.INF and absf(plane.x) <= TABLE_X + 0.1 and plane.z >= TABLE_Z.x - 0.2 and plane.z <= TABLE_Z.y + 0.1:
		return "table"
	return ""

# Where the pointer meets the horizontal plane at `height` above the table, in table space.
func _plane_hit(point: Vector2, height: float) -> Vector3:
	var ray := _local_ray(point)
	var from: Vector3 = ray[0]
	var along: Vector3 = ray[1]
	if absf(along.y) < 0.0001:
		return Vector3.INF
	var t := (height - from.y) / along.y
	if t <= 0.0:
		return Vector3.INF
	return from + along * t

func screen_point(key: String) -> Vector2:
	return camera.unproject_position(to_global(targets()[key].at))

func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if reading and event.keycode in [KEY_E, KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
			get_viewport().set_input_as_handled()
			close_clipboard()
		elif not reading and event.keycode == KEY_E and session != null and session.state == Session.State.ORDERING:
			get_viewport().set_input_as_handled()
			hear_order()
		elif not reading and event.keycode == KEY_ESCAPE:
			_drop_hand()
		elif not reading and event.keycode == KEY_Q:
			get_viewport().set_input_as_handled()
			step_out()
		return
	if event is InputEventMouseMotion:
		pointer = event.position
		hover = pick_at(pointer)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = event.position
		if reading:
			if event.pressed:
				close_clipboard()
			return
		if event.pressed:
			var key := pick_at(event.position)
			if key != "":
				press(key)
		else:
			release()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and not reading:
		_drop_hand()

# ---- a shift --------------------------------------------------------------------------------

# A shift begins: the camera leaves `from` (the player's eye) and settles over the table.
# With `start_away` the player is not put behind the counter: they walk about until a customer comes and
# then step in themselves (E at the counter: resume).
func begin_shift(count: int, seed_value: int, from: Transform3D, fly := 0.9, back: Camera3D = null, start_away := false) -> void:
	_shift_back = back
	away = false
	_reset_table()
	session = Session.new()
	session.finished.connect(func(summary): _on_finished(summary))
	session.start(count, seed_value, CUSTOMER_NAMES)
	_wait = 0.0
	if start_away:
		away = true
		active = false
		_set_hint()
		return
	active = true
	camera.global_transform = from
	camera.make_current()
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "transform", rest_camera(), 0.0 if instant else fly)
	_wait = 0.0
	_set_hint()

# The shift is over: the player's own camera takes the view back and the table is left as it was.
func end(back: Camera3D) -> void:
	active = false
	away = false
	reading = false
	_close_card()
	_reset_table()
	_remove_customer()
	session = null
	for stream in [_stream_pour, _stream_brew]:
		stream.visible = false
	_brew_sound.stop()
	_pour_sound.stop()
	_tip.visible = false
	if back != null:
		back.make_current()

func stop_shift() -> void:
	if session != null:
		session.stop()

func _on_finished(summary: Dictionary) -> void:
	_remove_customer()
	_drop_hand()
	shift_over.emit(summary)

func _reset_table() -> void:
	held = ""
	pouring = false
	brewing = false
	busy = false
	_tilt = 0.0
	carrying = false
	if temp != null:
		temp.queue_free()
		temp = null
	cup = Vessel.new("cup")
	jug = Vessel.new("jug")
	cup_at = "home"
	jug_at = "home"
	for id in items:
		var node: Node3D = items[id].node
		if node.get_parent() != self:
			node.reparent(self, false)
		node.position = items[id].home
		node.rotation = Vector3.ZERO
		node.scale = Vector3.ONE
		node.visible = true
	items["stir"].node.rotation.y = 0.5
	for view in views.values():
		view.clear_floaters()
		view.blend = 0.0
	_puddle.visible = false

func _remove_customer() -> void:
	customer_in = false
	_seated = false
	if customer != null:
		customer.queue_free()
		customer = null

# ---- customers ------------------------------------------------------------------------------

# Takeaway or dine-in (the session decides; with no dining table everyone takes away).
func dine_in() -> bool:
	return session != null and not dining.is_empty() and session.current_kind() == "dine_in"

func _spawn_customer() -> void:
	_remove_customer()
	if dine_in():
		customer = dining.seat.call(CUSTOMER_LOOKS[session.index % CUSTOMER_LOOKS.size()])
		_seated = true
		_left = false
		return
	customer = Person.new()
	customer.look = CUSTOMER_LOOKS[session.index % CUSTOMER_LOOKS.size()]
	customer.motion = "walk"
	add_child(customer)
	customer.rotation.y = 0.0
	_left = false
	if instant:
		customer.position = CUSTOMER_POS
		customer.play("idle")
	else:
		# In from the street side (local +x), facing the way they walk, then turning to the counter.
		customer.position = CUSTOMER_POS + CUSTOMER_PATH
		customer.rotation.y = atan2(-CUSTOMER_PATH.x, -CUSTOMER_PATH.z)
		var arriving := customer
		var tween := create_tween()
		tween.tween_property(arriving, "position", CUSTOMER_POS, 1.4)
		tween.tween_property(arriving, "rotation:y", 0.0, 0.3)
		tween.tween_callback(func(): if is_instance_valid(arriving): arriving.play("idle"))
	customer_in = true

func _send_customer_away() -> void:
	if customer == null or _left:
		return
	_left = true
	customer_in = false
	if _seated:
		return
	if instant:
		return
	customer.play("walk")
	var gone := customer
	var tween := create_tween()
	tween.tween_property(gone, "rotation:y", atan2(CUSTOMER_PATH.x, CUSTOMER_PATH.z), 0.3)
	tween.tween_property(gone, "position", CUSTOMER_POS + CUSTOMER_PATH, 1.4)
	tween.tween_callback(func(): if is_instance_valid(gone) and gone == customer: _remove_customer())

# E or a click on the waiting customer: they say what they want.
func hear_order(at_seat := false) -> void:
	if session == null or session.state != Session.State.ORDERING:
		return
	if dine_in() and not at_seat:
		_set_hint()
		return
	var order: RefCounted = session.take_order()
	if customer != null and not _seated:
		customer.play("talk")
	customer_spoke.emit(session.current_customer(), order.line())
	_set_hint()

# ---- hands ----------------------------------------------------------------------------------

func making() -> bool:
	return session != null and session.state == Session.State.MAKING

func press(key: String) -> void:
	if not active or reading or busy or session == null:
		return
	if key == "clip":
		open_clipboard()
		return
	if key == "customer" and session.state == Session.State.ORDERING:
		hear_order()
		return
	if not making():
		_set_hint()
		return
	if held == "":
		_pick_up(key)
		return
	_use_held(key)

func release() -> void:
	if brewing:
		brewing = false
		_end_pours()
	if pouring:
		pouring = false
		_end_pours()
		_set_hint()

func _end_pours() -> void:
	if cup != null:
		cup.end_pour()
	if jug != null:
		jug.end_pour()

func _vessel(id: String) -> RefCounted:
	return cup if id == "cup" else jug

func _pick_up(key: String) -> void:
	match key:
		"cup", "jug", "tin", "pitcher", "stir":
			held = key
			if key == "cup":
				cup_at = "hand"
			elif key == "jug":
				jug_at = "hand"
			_play_set()
		"sugar":
			held = "sugar"
			temp = Node3D.new()
			_spoon(temp, Color(0.85, 0.86, 0.9), 0.12, true)
			add_child(temp)
			temp.position = SUGAR_POS + Vector3(0, 0.1, 0)
		"lemon":
			held = "lemon"
			temp = Node3D.new()
			var half := SphereMesh.new()
			half.radius = 0.024
			half.height = 0.034
			_mesh(half, _material(Color(0.98, 0.84, 0.16), 0.45), Vector3.ZERO, temp)
			add_child(temp)
			temp.position = LEMON_POS + Vector3(0, 0.08, 0)
		"ice":
			held = "ice"
			temp = Node3D.new()
			temp.add_child(_ice_cube(Vector3.ZERO))
			add_child(temp)
			temp.position = ICE_POS + Vector3(0, 0.08, 0)
		"machine":
			brewing = true
		_:
			pass
	_set_hint()

func _use_held(key: String) -> void:
	match held:
		"cup":
			match key:
				"spout":
					_place("cup")
				"bin":
					_pour_away("cup")
				"customer":
					if session.state == Session.State.MAKING and customer_in and not dine_in():
						_hand_over()
				"tray":
					if dine_in():
						_carry_out()
				_:
					_put_back("cup")
		"jug":
			match key:
				"cup":
					if cup_at != "gone":
						_tip_jug()
				"spout":
					_place("jug")
				"bin":
					_pour_away("jug")
				_:
					_put_back("jug")
		"tin", "pitcher":
			if key == "cup" and cup_at != "hand" and cup_at != "gone":
				pouring = true
				pour_seconds = 0.0
			else:
				_put_back(held)
		"stir":
			if key == "cup" and cup_at != "gone":
				_stir()
			else:
				_put_back("stir")
		"sugar", "lemon", "ice":
			if key == "cup" and cup_at != "gone":
				_add_solid(held)
			else:
				_discard_temp()
	_set_hint()

# Right click or Esc: whatever is in hand goes back.
func _drop_hand() -> void:
	if held == "" or busy:
		return
	if held in ["sugar", "lemon", "ice"]:
		_discard_temp()
	else:
		_put_back(held)
	pouring = false
	_set_hint()

func _discard_temp() -> void:
	if temp != null:
		temp.queue_free()
		temp = null
	held = ""

func _home_of(id: String) -> Vector3:
	return items[id].home

func _put_back(id: String) -> void:
	if id == "cup":
		cup_at = "home"
	elif id == "jug":
		jug_at = "home"
	held = ""
	pouring = false
	_run([{"node": items[id].node, "to": _home_of(id), "rot": Vector3.ZERO, "t": 0.25}])
	_play_set()

# A vessel stands under the spout (if nothing else does).
func _place(id: String) -> void:
	if _under_spout() != "":
		return
	if id == "cup":
		cup_at = "spout"
	else:
		jug_at = "spout"
	held = ""
	_run([{"node": items[id].node, "to": SLOT, "rot": Vector3.ZERO, "t": 0.2}])
	_play_set()

# The jug is tipped into the glass: everything liquid in it goes in, what does not fit spills.
func _tip_jug() -> void:
	busy = true
	var node: Node3D = items["jug"].node
	var over: Vector3 = _cup_node().position + Vector3(0.0, 0.17, 0.0) - Basis(Vector3.BACK, 1.1) * LIPS.jug
	held = ""
	jug_at = "home"
	_run([
		{"node": node, "to": over, "rot": Vector3(0, 0, 1.1), "t": 0.4},
		{"call": func(): _pour_into_cup()},
		{"wait": 0.5},
		{"node": node, "to": JUG_HOME, "rot": Vector3.ZERO, "t": 0.4},
		{"call": func(): busy = false},
	])

func _pour_into_cup() -> void:
	jug.pour_into(cup)
	cup.end_pour()
	_play_slice(_mix_player, Vector2(0.9, 1.1))

func _cup_node() -> Node3D:
	return items["cup"].node

func _add_solid(kind: String) -> void:
	busy = true
	var piece := temp
	temp = null
	held = ""
	var cup_top := _cup_node().position + Vector3(0, 0.17, 0)
	_run([
		{"node": piece, "to": cup_top, "t": 0.2},
		{"call": func(): _drop_solid(kind, piece)},
		{"call": func(): busy = false},
	])

func _drop_solid(kind: String, piece: Node3D) -> void:
	if is_instance_valid(piece):
		piece.queue_free()
	match kind:
		"sugar", "lemon":
			cup.add_count(kind)
			plays.mix += 1
			_play_slice(_mix_player, MIX_SLICE)
		"ice":
			cup.add_count("ice")
			plays.ice += 1
			_play_slice(_ice_player, ICE_SLICE)

# The spoon goes into the glass, turns, and goes back.
func _stir() -> void:
	busy = true
	var node: Node3D = items["stir"].node
	var centre: Vector3 = _cup_node().position
	held = ""
	var steps := [{"node": node, "to": centre + Vector3(0.0, 0.1, 0.0), "rot": Vector3(0, 0, -1.3), "t": 0.25}]
	for n in range(6):
		steps.append({"node": node, "to": centre + Vector3(cos(n * 1.05) * 0.012, 0.1, sin(n * 1.05) * 0.012), "t": 0.12})
	steps.append({"call": func(): _finish_stir()})
	steps.append({"node": node, "to": STIR_HOME, "rot": Vector3(0, 0.5, 0), "t": 0.3})
	steps.append({"call": func(): busy = false})
	# Every recipe ends with a stir: for a seated customer that is the drink done, so the player takes it out.
	steps.append({"wait": 0.35})
	steps.append({"call": func(): if ready_to_carry(): _carry_out()})
	_run(steps)

func _finish_stir() -> void:
	cup.stir()
	plays.mix += 1
	_play_slice(_mix_player, MIX_SLICE)

# A vessel is poured into the bin and goes home empty.
func _pour_away(id: String) -> void:
	busy = true
	var node: Node3D = items[id].node
	var over := BIN_POS + Vector3(-0.04, 0.16, 0.0)
	held = ""
	if id == "cup":
		cup_at = "home"
	else:
		jug_at = "home"
	_run([
		{"node": node, "to": over, "rot": Vector3(0, 0, 1.9), "t": 0.4},
		{"call": func(): _empty(id)},
		{"wait": 0.3},
		{"node": node, "to": _home_of(id), "rot": Vector3.ZERO, "t": 0.4},
		{"call": func(): busy = false},
	])

func _empty(id: String) -> void:
	if id == "cup":
		session.dump()
		cup.empty()
	else:
		jug.empty()

# The glass goes across the table to the customer, who answers.
func _hand_over() -> void:
	busy = true
	var node: Node3D = _cup_node()
	held = ""
	cup_at = "gone"
	_run([
		{"node": node, "to": CUSTOMER_HAND, "rot": Vector3.ZERO, "t": 0.5},
		{"call": func(): _deliver()},
		{"call": func(): node.visible = false},
		{"call": func(): busy = false},
	])

func _deliver() -> void:
	var result: Dictionary = session.serve(cup)
	_answer_clock = 0.0
	if customer != null and not _seated:
		customer.play("talk")
	answered.emit(result)
	_set_hint()

# ---- walking out ----------------------------------------------------------------------------

# A seated customer's drink is being made: leaving the counter always takes the glass along.
func ready_to_carry() -> bool:
	return session != null and not away and not busy and not carrying and dine_in() \
		and session.state == Session.State.MAKING and cup_at != "gone"

# Q: leave the counter, with the glass if it is a seated customer's drink.
func step_out() -> void:
	if ready_to_carry():
		if held != "" and held != "cup":
			_drop_hand()
		held = ""
		_carry_out()
	else:
		leave_counter()

# The glass goes on the tray and into the player's hand; they walk out to the seated customer.
func _carry_out() -> void:
	var node: Node3D = _cup_node()
	held = ""
	cup_at = "carrying"
	carrying = true
	if _shift_back != null:
		node.reparent(_shift_back, false)
		node.position = CARRY_POS
		node.rotation = Vector3.ZERO
		node.scale = Vector3.ONE * 1.1
	else:
		node.visible = false
	leave_counter()

# The player steps away from the counter: their own camera comes back and they can walk. The shift's clock
# keeps running.
func leave_counter() -> void:
	if session == null or away or busy or reading:
		return
	_drop_hand()
	release()
	away = true
	active = false
	_tip.visible = false
	if _shift_back != null:
		_shift_back.make_current()
	left_counter.emit()
	_set_hint()

# The player is back behind the counter (from where they stood); a glass they were carrying is put down.
func resume(from: Transform3D) -> void:
	if session == null or not away:
		return
	away = false
	active = true
	if carrying:
		_put_down_carried()
	camera.global_transform = from
	camera.make_current()
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "transform", rest_camera(), 0.0 if instant else 0.6)
	_set_hint()

func _put_down_carried() -> void:
	carrying = false
	var node: Node3D = _cup_node()
	if node.get_parent() != self:
		node.reparent(self, false)
	node.scale = Vector3.ONE
	node.visible = true
	node.position = items["cup"].home
	cup_at = "home"

# What E does at the seated customer: "order" (take it), "serve" (hand over the glass) or "".
func seat_action() -> String:
	if session == null or not _seated or customer == null or _left:
		return ""
	if session.state == Session.State.ORDERING:
		return "order"
	if carrying and session.state == Session.State.MAKING:
		return "serve"
	return ""

func do_seat_action() -> void:
	match seat_action():
		"order":
			hear_order(true)
		"serve":
			carrying = false
			var node: Node3D = _cup_node()
			if node.get_parent() != self:
				node.reparent(self, false)
			node.scale = Vector3.ONE
			node.visible = false
			node.position = items["cup"].home
			cup_at = "gone"
			_deliver()

# ---- animation ------------------------------------------------------------------------------

# Steps: {"node", "to", "rot", "t"} move a prop; {"call"} runs something; {"wait"} pauses.
func _run(steps: Array) -> void:
	if instant:
		for step in steps:
			if step.has("node") and step.has("to"):
				step.node.position = step.to
			if step.has("node") and step.has("rot"):
				step.node.rotation = step.rot
			if step.has("call"):
				step.call.call()
		return
	var tween := create_tween()
	for step in steps:
		if step.has("node"):
			var node: Node3D = step.node
			var secs: float = step.get("t", 0.3)
			if step.has("to"):
				tween.tween_property(node, "position", step.to, secs).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
				if step.has("rot"):
					tween.parallel().tween_property(node, "rotation", step.rot, secs)
			elif step.has("rot"):
				tween.tween_property(node, "rotation", step.rot, secs)
		if step.has("wait"):
			tween.tween_interval(step.wait)
		if step.has("call"):
			tween.tween_callback(step.call)

func _play_set() -> void:
	if not instant:
		_set_sound.play()

func _play_slice(player: AudioStreamPlayer, slice: Vector2) -> void:
	player.play(slice.x)
	var end := Time.get_ticks_msec() / 1000.0 + (slice.y - slice.x)
	if player == _ice_player:
		_stop_ice = end
	else:
		_stop_mix = end

# ---- every frame ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	_poll_clipboard()
	if session == null:
		return
	if (pouring or brewing) and real_mouse and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		release()
	step(delta)
	_tick_sounds()

# One frame of the table. Tests call this with their own delta.
func step(delta: float) -> void:
	if session == null:
		return
	session.tick(delta)
	match session.state:
		Session.State.WAITING:
			_wait += delta
			if _wait >= ARRIVE_DELAY and session.customer_arrives():
				_wait = 0.0
				_spawn_customer()
				customer_arrived.emit(dine_in())
				_set_hint()
		Session.State.RESULT:
			_answer_clock += delta
			if _answer_clock >= LEAVE_AT:
				_send_customer_away()
			if _answer_clock >= ANSWER_DELAY and not busy:
				_next()
	_pour(delta)
	_move_hand(delta)
	_show(delta)

func _next() -> void:
	_send_customer_away()
	if _seated:
		_remove_customer()
	session.next_customer()
	if session.state == Session.State.DONE:
		return
	cup = Vessel.new("cup")
	jug = Vessel.new("jug")
	cup_at = "home"
	jug_at = "home"
	for id in ["cup", "jug"]:
		var node: Node3D = items[id].node
		node.position = items[id].home
		node.rotation = Vector3.ZERO
		node.visible = true
	for view in views.values():
		view.clear_floaters()
	_puddle.visible = false
	_wait = 0.0
	_set_hint()

# Running a pour: the machine into whatever stands under its spout, or the tin / pitcher into the glass.
func _pour(delta: float) -> void:
	var under := _under_spout()
	var brew_stream := false
	if brewing and making():
		brew_stream = true
		if under != "":
			_vessel(under).pour("coffee", delta)
	if pouring and making():
		pour_seconds += delta
		cup.pour("condensed" if held == "tin" else "water", delta)
	_stream_brew.visible = brew_stream
	if brew_stream:
		var top := SLOT.y
		if under != "":
			top += views[under].surface(_vessel(under)) + 0.004
		_stream_to(_stream_brew, SPOUT, top)
	machine.rotation.z = sin(Time.get_ticks_msec() / 40.0) * 0.004 if brew_stream else 0.0
	_loop(_brew_sound, brew_stream)
	_loop(_pour_sound, pouring and making())

func _under_spout() -> String:
	if cup_at == "spout":
		return "cup"
	if jug_at == "spout":
		return "jug"
	return ""

func _stream_to(node: MeshInstance3D, from: Vector3, to_y: float) -> void:
	var length := maxf(from.y - to_y, 0.005)
	node.scale = Vector3(1.0, length, 1.0)
	node.position = Vector3(from.x, to_y + length * 0.5, from.z)

func _loop(player: AudioStreamPlayer, on: bool) -> void:
	if on and not player.playing:
		player.play()
	elif not on and player.playing:
		player.stop()

func _tick_sounds() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _ice_player.playing and now >= _stop_ice:
		_ice_player.stop()
	if _mix_player.playing and now >= _stop_mix:
		_mix_player.stop()

# The prop in hand follows the pointer over the table; the tin and pitcher tip over the glass while pouring.
func _move_hand(delta: float) -> void:
	if held == "" or busy:
		_stream_pour.visible = false
		return
	var node: Node3D = temp if temp != null else items[held].node
	var goal := _hand_goal
	var plane := _plane_hit(pointer, HAND_Y + 0.02)
	if plane != Vector3.INF:
		goal = Vector3(clampf(plane.x, -TABLE_X, TABLE_X), HAND_Y, clampf(plane.z, TABLE_Z.x, TABLE_Z.y))
	_hand_goal = goal
	var pose := goal
	var tilt_goal := 0.0
	if held in ["tin", "pitcher"] and pouring:
		tilt_goal = 1.0
		pose = _cup_node().position + Vector3(0.0, 0.16, 0.0) - Basis(Vector3.BACK, _tilt * 1.05) * LIPS[held]
	_tilt = move_toward(_tilt, tilt_goal, 1.0 if instant else delta * 3.2)
	node.position = pose if instant else node.position.lerp(pose, minf(delta * 14.0, 1.0))
	if held in ["tin", "pitcher"]:
		node.rotation.z = _tilt * 1.05
	var streaming: bool = held in ["tin", "pitcher"] and pouring and _tilt > 0.85
	_stream_pour.visible = streaming
	if streaming:
		var item := "condensed" if held == "tin" else "water"
		(_stream_pour.material_override as StandardMaterial3D).albedo_color = VesselView.COLOURS[item]
		var from: Vector3 = node.position + node.basis * LIPS[held]
		var surface: float = _cup_node().position.y + views["cup"].surface(cup) + 0.004
		if cup.total() >= 1.0:
			surface = 0.006
		_stream_to(_stream_pour, from, surface)
		_stream_pour.position.x = from.x
		_stream_pour.position.z = from.z

func _show(delta: float) -> void:
	views["cup"].refresh(cup, delta)
	views["jug"].refresh(jug, delta)
	tray.visible = dine_in()
	_puddle.visible = cup.spills > 0
	if _puddle.visible:
		var at := _cup_node().position
		_puddle.position = Vector3(at.x, 0.001, at.z)
		(_puddle.material_override as StandardMaterial3D).albedo_color = Color(0.3, 0.17, 0.09) if cup.amount("coffee") > 0.0 else Color(0.8, 0.9, 0.95, 0.8)
	# The prop under the pointer is raised a little and named.
	var spots := targets()
	for id in items:
		(items[id].node as Node3D).scale = Vector3.ONE * (1.06 if (hover == id and held == "" and not busy and making()) else 1.0)
	_tip.visible = false
	if hover != "" and hover != "table" and spots.has(hover) and not reading:
		_tip.visible = true
		_tip.text = NAMES.get(hover, hover)
		_tip.position = spots[hover].at + Vector3(0, 0.1, 0.03)
	if not instant:
		_poll_hint()

# ---- hints ----------------------------------------------------------------------------------

func _poll_hint() -> void:
	if pouring:
		_set_pour_text("condensed" if held == "tin" else "water")
	elif brewing and making() and _under_spout() == "":
		_emit_hint("Đặt ca đong hoặc ly dưới vòi trước khi xay cà phê.")

func _set_pour_text(item: String) -> void:
	var text := "%s: %.1f giây" % [Data.NAMES[item], pour_seconds]
	if item == "condensed":
		var level := Data.pour_level(pour_seconds)
		text += " · %s" % ({"none": "chưa đủ", "little": "ít", "medium": "vừa", "lots": "nhiều", "over": "quá tay"}[level])
	else:
		text += " · ly đầy %d%%" % int(round(cup.total() * 100.0))
	_emit_hint(text)

func _set_hint() -> void:
	var text := ""
	if session == null or session.state == Session.State.RESULT or session.state == Session.State.DONE:
		text = ""
		if away and session != null and session.state == Session.State.RESULT:
			text = ""
	elif away:
		if carrying:
			text = "Mang ly tới khách ngồi bàn, bấm E để giao · muốn pha lại thì vào quầy (E), ly sẽ đặt xuống bàn."
		elif session.state == Session.State.ORDERING and dine_in():
			text = "Có khách ngồi bàn: tới chỗ khách, bấm E để lấy order."
		elif session.state == Session.State.ORDERING:
			text = "Có khách đứng ở quầy: vào quầy pha chế (E) để nghe order."
		elif session.state == Session.State.WAITING:
			text = "Đang trong ca. Khách sắp tới, khi có khách thì vào quầy (E)."
		else:
			text = "Vào quầy pha chế (E) để pha tiếp."
	elif session.state == Session.State.WAITING:
		text = "Khách sắp tới… · Q: rời quầy"
	elif session.state == Session.State.ORDERING:
		if dine_in():
			text = ""
		else:
			text = "Bấm vào khách (hoặc E) để nghe gọi món."
	elif held == "":
		var out := "Q: mang ly ra bàn khách" if ready_to_carry() else "Q: rời quầy"
		text = "Bấm vào ca, ly, sữa, bình nước, muỗng, đường, chanh, đá để cầm lên · giữ chuột trên máy để xay cà phê · bấm tờ công thức để đọc · %s." % out
	else:
		var give := "bấm khay để mang ra bàn khách" if dine_in() else "bấm vào khách để giao"
		text = {
			"cup": "Đang cầm ly: %s · bấm chỗ dưới vòi để đặt · bấm thùng để đổ bỏ · chuột phải để đặt xuống." % give,
			"jug": "Đang cầm ca: bấm vào ly để rót sang · bấm chỗ dưới vòi để đặt · bấm thùng để đổ bỏ.",
			"tin": "Đang cầm sữa đặc: giữ chuột trên ly để rót, thả để dừng · bấm chỗ trống để đặt lại.",
			"pitcher": "Đang cầm bình nước: giữ chuột trên ly để rót, thả để dừng · bấm chỗ trống để đặt lại.",
			"stir": "Đang cầm muỗng: bấm vào ly để khuấy.",
			"sugar": "Một muỗng đường: bấm vào ly để cho vào.",
			"lemon": "Nửa quả chanh: bấm vào ly để vắt.",
			"ice": "Một viên đá: bấm vào ly để thả.",
		}[held]
	_emit_hint(text)

func _emit_hint(text: String) -> void:
	if text != _last_hint:
		_last_hint = text
		hint_changed.emit(text)

# ---- the clipboard --------------------------------------------------------------------------

# Camera over the clipboard and its recipes on screen; E, Esc or a click puts it down. Outside a shift
# `from` is the player's eye and `back` the camera to give the view back to.
func open_clipboard(from: Transform3D = Transform3D.IDENTITY, back: Camera3D = null) -> void:
	if reading:
		return
	reading = true
	active = true
	_return_camera = back
	_tip.visible = false
	if from != Transform3D.IDENTITY:
		camera.global_transform = from
		camera.make_current()
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "transform", clip_camera(), 0.0 if instant else 0.6)
	_open_card()
	reading_changed.emit(true)

func close_clipboard() -> void:
	if not reading:
		return
	reading = false
	_close_card()
	if session != null:
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(camera, "transform", rest_camera(), 0.0 if instant else 0.5)
	else:
		active = false
		if _return_camera != null:
			_return_camera.make_current()
	reading_changed.emit(false)

func _open_card() -> void:
	_close_card()
	_card = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.96, 0.9, 0.96)
	style.border_color = Color(0.5, 0.36, 0.24)
	style.set_border_width_all(5)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(24)
	_card.add_theme_stylebox_override("panel", style)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_card.offset_right = -40
	_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.z_index = 60
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	_card.add_child(column)
	for entry in recipe_card():
		var label := Label.new()
		label.text = entry[0]
		label.add_theme_font_size_override("font_size", entry[1])
		label.add_theme_color_override("font_color", entry[2])
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 520
		column.add_child(label)
	ui_parent.add_child(_card)

func _close_card() -> void:
	if _card != null:
		_card.queue_free()
		_card = null

# The text on the clipboard: [text, size, colour] per line.
func recipe_card() -> Array:
	var ink := Color(0.16, 0.12, 0.08)
	var accent := Color(0.55, 0.2, 0.1)
	var lines := [["CÔNG THỨC · CÀ PHÊ BẾN SÔNG", 22, accent]]
	for drink in Data.drinks():
		lines.append([drink.display_name, 18, accent])
		lines.append([drink.steps, 15, ink])
	lines.append(["Khách dặn thêm", 18, accent])
	lines.append(["Sữa đặc (giữ chuột khi rót): ít 0,8–1,5 giây · vừa 1,6–2,5 giây · nhiều 2,6–3,5 giây. Quá 3,5 giây là quá tay.", 15, ink])
	lines.append(["Đá: ít 2 viên · thường 3 viên · nhiều 5 viên. Không đường thì bỏ đường.", 15, ink])
	lines.append(["Mực nước trên ly: vạch trắng là 1/4, 1/2, 3/4. Cà phê đen 50–65% · cà phê sữa 35–50% · nước chanh 55–70%.", 15, ink])
	lines.append(["Tràn là mất điểm, sai thứ tự hoặc quên khuấy cũng vậy. Sai món thì đổ bỏ vào thùng rác. Mười điểm mới có boa.", 15, ink])
	lines.append(["E, Esc hoặc bấm chuột để đặt xuống.", 13, Color(0.45, 0.4, 0.35)])
	return lines
