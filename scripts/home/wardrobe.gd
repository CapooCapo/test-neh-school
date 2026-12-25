extends Control
# The wardrobe in Peter's bedroom (home_world.gd, the tall cupboard by the east wall): pick the skin
# worn in NEH School Online. The list is every skin (skins.gd): owned ones can be worn, those still
# in a courier's box are "being delivered" (store_deliveries.gd), the rest point at NEH Store.
# The account is the store's (arg_bridge.store_link(), the same guest account as the in-game shop).
# Look: school_ui.gd, the game's dark panels with Grenze.
const UI := preload("res://scripts/day/school_ui.gd")
const Skins := preload("res://scripts/online/skins.gd")
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
# The front of the cupboard (home_world.gd builds it at x 5.7, z 2.3 upstairs).
const SPOT := Vector3(5.1, 2.9 + 1.2, 2.3)
var world: Node3D
var cloud: Node
var selected := Skins.DEFAULT_SKIN
var busy := false
var panel: PanelContainer
var account: Label
var list: VBoxContainer
var status: Label
var preview_name: Label
var preview_state: Label
var wear: Button
var stage: Node3D
var model: Node3D
var rows := {}

func setup(home: Node3D) -> void:
	world = home
	name = "Wardrobe"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	home._add_touch(SPOT, "Mở tủ đồ", open)
	_build()

func is_open() -> bool:
	return visible

func open() -> void:
	if visible:
		return
	show()
	world.player.enabled = false
	world.player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_status("Đang mở tủ đồ…", UI.INK_SOFT)
	_fill()
	var link: Node = world.bridge.store_link()
	if not await link.signed_in():
		account.text = "Chưa kết nối được NEH School Online"
		_set_status("Không lấy được tủ đồ. Kiểm tra mạng rồi mở lại.", UI.BAD)
		return
	cloud = link.cloud
	selected = cloud.player_equipped_skin()
	Skins.remember(selected)
	_set_status("", UI.INK_SOFT)
	_fill()

func close() -> void:
	hide()
	world.player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_TAB]:
		get_viewport().set_input_as_handled()
		close()

func _process(delta: float) -> void:
	if visible and model != null:
		model.rotation.y += delta * 0.5

# --- What each skin is to Peter ---

func state_of(id: String) -> String:
	if cloud == null or not cloud.is_signed_in():
		return "unknown"
	if id == cloud.player_equipped_skin():
		return "worn"
	if Deliveries.waiting_for(id):
		return "coming"
	if id == Skins.DEFAULT_SKIN or cloud.owns(id):
		return "owned"
	return "missing"

const STATE_TEXT := {"worn": "Đang mặc", "coming": "Đang giao", "owned": "Đã có", "missing": "Chưa có", "unknown": ""}

func wear_selected() -> void:
	if busy or state_of(selected) != "owned":
		return
	busy = true
	_set_status("Đang thay đồ…", UI.INK_SOFT)
	var done: Dictionary = await cloud.equip_skin(selected)
	busy = false
	if bool(done.get("ok", false)):
		Skins.remember(selected)
		_set_status("Đã mặc %s. Lái xe ngoài phố hay vào sảnh chơi mạng là thấy." % Skins.skin_name(selected), UI.GOOD)
	else:
		_set_status(str(done.get("message", "Không thay được.")), UI.BAD)
	_fill()

func pick(id: String) -> void:
	selected = id
	_fill()

# --- Drawing ---

func _fill() -> void:
	if cloud != null and cloud.is_signed_in():
		account.text = "%s · Ví %d$" % [cloud.player_name(), cloud.player_money()]
	for child in list.get_children():
		child.queue_free()
	rows.clear()
	for id in Skins.SKINS:
		var state := state_of(id)
		var row := Button.new()
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text = "%s%s" % [Skins.skin_name(id), ("   · " + STATE_TEXT[state]) if STATE_TEXT[state] != "" else ""]
		row.custom_minimum_size = Vector2(0, 40)
		UI.style_button(row, "row", 17)
		if id == selected:
			row.add_theme_stylebox_override("normal", UI.box(Color(0.07, 0.12, 0.13, 0.99), UI.BLUE, 1, 4, Vector4(12, 8, 12, 8)))
		if state == "missing":
			row.add_theme_color_override("font_color", UI.INK_SOFT)
		row.pressed.connect(pick.bind(id))
		list.add_child(row)
		rows[id] = row
	var state := state_of(selected)
	preview_name.text = Skins.skin_name(selected)
	preview_state.text = {"worn": "Bạn đang mặc trang phục này.", "coming": "Đang được giao: nhận hộp từ shipper rồi mới mặc được.",
		"owned": "Đã có trong tủ đồ.", "missing": "Chưa có · mua ở store-nehschool.com trong trình duyệt Cú Đêm.", "unknown": ""}[state]
	wear.text = "Đang mặc" if state == "worn" else "Mặc trang phục này"
	wear.disabled = state != "owned" or busy
	_show_model(selected)

func _show_model(id: String) -> void:
	if model != null and model.get_meta("skin", "") == id:
		return
	if model != null:
		model.queue_free()
	model = preload("res://scripts/humanoid_model.gd").new()
	model.look = Skins.look(id)
	model.target_height = 1.78
	model.set_meta("skin", id)
	stage.add_child(model)

func _set_status(text: String, colour: Color) -> void:
	status.text = text
	status.add_theme_color_override("font_color", colour)

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(900, 560)
	panel.position = -panel.custom_minimum_size * 0.5
	panel.add_theme_stylebox_override("panel", UI.box(UI.PAPER, UI.PAPER_EDGE, 1, 6, Vector4(24, 20, 24, 20)))
	add_child(panel)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	panel.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(440, 0)
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	var title := UI.label(30, UI.INK, 700, false)
	title.text = "Tủ đồ"
	left.add_child(title)
	account = UI.label(15, UI.INK_SOFT, 500, false)
	left.add_child(account)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	status = UI.label(14, UI.INK_SOFT, 500)
	left.add_child(status)
	var hint := UI.label(13, UI.INK_SOFT, 400)
	hint.text = "Trang phục mặc ở NEH School Online: hiện ở sảnh chờ và dưới tên bạn trong trận. Esc để đóng."
	left.add_child(hint)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size = Vector2(380, 380)
	right.add_child(frame)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	frame.add_child(viewport)
	stage = Node3D.new()
	viewport.add_child(stage)
	var cam := Camera3D.new()
	cam.fov = 32.0
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 3.6), Vector3(0, 0.92, 0), Vector3.UP)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-32, 28, 0)
	key.light_energy = 1.5
	stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, -150, 0)
	rim.light_energy = 0.6
	stage.add_child(rim)
	var light_env := WorldEnvironment.new()
	light_env.environment = Environment.new()
	light_env.environment.background_mode = Environment.BG_CLEAR_COLOR
	light_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	light_env.environment.ambient_light_color = Color(0.62, 0.64, 0.7)
	light_env.environment.ambient_light_energy = 0.5
	stage.add_child(light_env)
	preview_name = UI.label(26, UI.INK, 700, false)
	preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(preview_name)
	preview_state = UI.label(14, UI.INK_SOFT, 500)
	preview_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(preview_state)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	right.add_child(buttons)
	wear = Button.new()
	wear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.style_button(wear, "row", 17)
	wear.pressed.connect(wear_selected)
	buttons.add_child(wear)
	var shut := Button.new()
	shut.text = "Đóng"
	UI.style_button(shut, "row", 17)
	shut.pressed.connect(close)
	buttons.add_child(shut)
