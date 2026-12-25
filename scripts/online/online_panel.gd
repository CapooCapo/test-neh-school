extends Control
## Full-screen online card: "Chơi mạng" (the lobby on the AWS Godot game server) and
## "Cửa hàng" (the cloud shop + skins). neh_cloud.gd handles accounts/shop; net_client.gd + NetRpc
## handle the lobby and the co-op match. Same dark card look as the settings card.
signal closed

const Brush := preload("res://scripts/brush_ui.gd")
const Skins := preload("res://scripts/online/skins.gd")
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
const NetClientScript := preload("res://scripts/net/net_client.gd")
const PAPER := Color(0.92, 0.89, 0.82)
const FADED := Color(0.62, 0.59, 0.54)
const BRASS := Color(0.86, 0.66, 0.28)
const GOOD := Color(0.62, 0.78, 0.52)
const BAD := Color(0.86, 0.46, 0.38)

var cloud: Node
var mode := "lobby"
var status_label: Label
var content: VBoxContainer
var preview_stage: Node3D
var preview_model: Node3D
var preview_name: Label
var name_label: Label
var shop_items: Array = []
var online := -1
var _busy := false
var _wired := false
var _leaving := false
var _entering_match := false
var _pending_action := ""

# lobby / Godot game server
var net: Node
var net_rpc: Node
var hello: Dictionary = {}
var rooms: Array = []
var room: Dictionary = {}
var room_chat: Array = []
var _connect_result := ""

func setup(p_mode: String, p_cloud: Node) -> void:
	mode = p_mode
	cloud = p_cloud
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.012, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1020, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.05, 0.98)
	style.border_color = Color(Brush.CREAM, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	column.add_child(Brush.title("CHƠI MẠNG · SẢNH CHỜ" if mode == "lobby" else "CỬA HÀNG", 44))
	column.add_child(Brush.underline(300))
	status_label = _text("Đang nối tới cổng trường…", 18, FADED)
	column.add_child(status_label)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	column.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 450)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(280, 0)
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)
	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = Vector2(280, 330)
	holder.stretch = true
	side.add_child(holder)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(280, 330)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(viewport)
	preview_stage = Node3D.new()
	viewport.add_child(preview_stage)
	var cam := Camera3D.new()
	cam.fov = 38.0
	preview_stage.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.9, 2.75), Vector3(0, 0.88, 0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32, 28, 0)
	light.light_energy = 1.5
	preview_stage.add_child(light)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, -140, 0)
	rim.light_energy = 0.5
	preview_stage.add_child(rim)
	var pedestal := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.42
	disc.bottom_radius = 0.48
	disc.height = 0.06
	pedestal.mesh = disc
	var pedestal_mat := StandardMaterial3D.new()
	pedestal_mat.albedo_color = Color(0.16, 0.14, 0.13)
	pedestal_mat.roughness = 0.9
	pedestal.material_override = pedestal_mat
	pedestal.position.y = -0.03
	preview_stage.add_child(pedestal)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.06, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.72, 0.82)
	env.ambient_light_energy = 0.9
	world_env.environment = env
	preview_stage.add_child(world_env)
	preview_name = _text("", 15, FADED)
	preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(preview_name)

	var back_row := HBoxContainer.new()
	back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(back_row)
	Brush.button(back_row, "QUAY LẠI", _on_back, Vector2(260, 38), 18)

	cloud.cloud_ready.connect(_on_cloud_ready)
	cloud.cloud_error.connect(_on_cloud_error)
	cloud.shop_loaded.connect(_on_shop_loaded)
	cloud.order_updated.connect(_on_order_updated)
	_open.call_deferred()

func _process(delta: float) -> void:
	if preview_model != null and is_instance_valid(preview_model):
		preview_model.rotation.y += delta * 0.55

func _on_back() -> void:
	_leave_before_close()
	closed.emit()

func _exit_tree() -> void:
	_leave_before_close()

func _leave_before_close() -> void:
	if _leaving or _entering_match:
		return
	_leaving = true
	if net == null or not is_instance_valid(net):
		return
	if net.is_inside_tree() and net_rpc != null and net_rpc.is_inside_tree() and not room.is_empty() and net.is_connected_to_server():
		net_rpc.request_leave()
	# Give the reliable leave RPC a moment to flush, then drop the connection so the game server
	# sees no players and can auto-stop the EC2 instance when nobody is playing.
	var ref: Node = net
	var opened := int(ref.session)
	var timer: SceneTreeTimer = get_tree().create_timer(0.25)
	if timer != null:
		timer.timeout.connect(func() -> void:
			if is_instance_valid(ref) and ref.is_inside_tree() and int(ref.session) == opened:
				ref.close()
		)

func _wire_net() -> void:
	if _wired or net == null:
		return
	_wired = true
	net.connected.connect(_on_net_connected)
	net.connect_failed.connect(_on_net_failed)
	net.disconnected.connect(_on_net_dropped)
	net_rpc.hello_ok.connect(_on_hello)
	net_rpc.hello_failed.connect(_on_hello_failed)
	net_rpc.rooms_listed.connect(_on_rooms_listed)
	net_rpc.room_updated.connect(_on_room_updated)
	net_rpc.lobby_error.connect(_on_lobby_error)
	net_rpc.lobby_chat.connect(_on_lobby_chat)
	net_rpc.match_started.connect(_on_match_started)

# ---------------------------------------------------------------- helpers

func _text(body: String, size_px := 18, color := PAPER) -> Label:
	var label := Label.new()
	label.text = body
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label

func _line(body: String, size_px := 18, color := PAPER) -> Label:
	var label := Label.new()
	label.text = body
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label

func _set_status(body: String, color := FADED) -> void:
	if status_label == null:
		return
	status_label.text = body
	status_label.add_theme_color_override("font_color", color)

func _clear_content() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

func _action_button(parent: Container, label_text: String, press: Callable, accent := Brush.CREAM) -> Button:
	return Brush.button(parent, label_text, press, Vector2(320, 40), 18, accent)

func _small_button(parent: Container, label_text: String, press: Callable, width := 110) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(width, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(press)
	parent.add_child(button)
	return button

func _refresh_preview() -> void:
	if preview_stage == null or cloud == null:
		return
	if preview_model != null and is_instance_valid(preview_model):
		preview_model.queue_free()
	preview_model = null
	var item_id: String = cloud.player_equipped_skin() if cloud.is_signed_in() else Skins.DEFAULT_SKIN
	var model: Node3D = preload("res://scripts/humanoid_model.gd").new()
	model.look = Skins.look(item_id)
	model.target_height = 1.78
	preview_stage.add_child(model)
	preview_model = model
	if preview_name != null and cloud.is_signed_in():
		var p: Dictionary = cloud.profile.get("player", {})
		preview_name.text = "%s\nTrang phục: %s" % [str(p.get("name", "?")), Skins.skin_name(item_id)]

func _account_line() -> String:
	if cloud == null or not cloud.is_signed_in():
		return "Chưa đăng nhập"
	var p: Dictionary = cloud.profile.get("player", {})
	return "%s · %d$" % [str(p.get("name", "?")), int(p.get("money", 0))]

# ---------------------------------------------------------------- open / cloud

func _open() -> void:
	if cloud.is_signed_in():
		_on_cloud_ready(cloud.profile)
		return
	_set_status("Đang mở sổ tài khoản (Cognito)…", FADED)
	var ok: bool = await cloud.connect_cloud()
	if ok:
		# connect_cloud emits cloud_ready, which runs _on_cloud_ready once.
		return
	_set_status("Không nối được cổng trường — chơi offline vẫn bình thường.", BAD)
	_clear_content()
	content.add_child(_text("Kiểm tra mạng rồi mở lại. Địa chỉ máy chủ: " + str(cloud.api_base), 17, FADED))

func _on_cloud_ready(profile: Dictionary) -> void:
	_set_status("Đã nối · " + _account_line(), GOOD)
	_refresh_preview()
	if mode == "shop":
		shop_items = await cloud.load_shop()
		_render_shop()
	else:
		await _ensure_lobby(false)

func _on_cloud_error(message: String) -> void:
	_set_status(message, BAD)

# ---------------------------------------------------------------- shop

func _on_shop_loaded(items: Array) -> void:
	shop_items = items
	_render_shop()

func _render_shop() -> void:
	_clear_content()
	_refresh_preview()
	if shop_items.is_empty():
		content.add_child(_text("Tiệm chưa có hàng.", 17, FADED))
		return
	content.add_child(_text("Tiệm Không Tên — hàng trực tuyến. Ví của cậu: %d$" % cloud.player_money(), 17, FADED))
	var gear := []
	var skins := []
	for item in shop_items:
		if str(item.get("kind", "")) == "skin":
			skins.append(item)
		else:
			gear.append(item)
	for it in gear:
		_shop_row(it, false)
	if not skins.is_empty():
		content.add_child(_text("TRANG PHỤC — mặc trong sảnh chờ; đồng đội thấy trong trận", 16, BRASS))
		_shop_row({"id": Skins.DEFAULT_SKIN, "name": "Học sinh NEH", "desc": "Trang phục mặc định, ai cũng có.", "kind": "skin", "price": 0, "stock": -1, "default": true}, true)
		for it in skins:
			_shop_row(it, true)

func _shop_row(it: Dictionary, is_skin: bool) -> void:
	var item_id: String = str(it.get("id", ""))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	content.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var title := str(it.get("name", item_id))
	var equipped: bool = cloud.player_equipped_skin() == item_id
	if equipped:
		title += " · đang mặc"
	if bool(it.get("featured", false)):
		title += "  ★ xoay vòng −%d%%" % int(it.get("discountPct", 0))
	words.add_child(_text(title, 20, BRASS if (bool(it.get("featured", false)) or equipped) else PAPER))
	words.add_child(_text(str(it.get("desc", "")), 15, FADED))
	if is_skin:
		var price := "%d$" % int(it.get("price", 0))
		if bool(it.get("default", false)):
			price = "miễn phí"
		elif int(it.get("discountPct", 0)) > 0:
			price += " (gốc %d$)" % int(it.get("basePrice", 0))
		words.add_child(_text(price, 16, PAPER))
		var owned: bool = bool(it.get("default", false)) or bool(cloud.owns(item_id))
		if not owned:
			var buy := _small_button(row, "MUA", _on_buy_pressed.bind(item_id), 110)
			var stock := int(it.get("stock", -1))
			buy.disabled = stock == 0 or _busy
		elif equipped:
			var wearing := _small_button(row, "ĐANG MẶC", func() -> void: pass, 110)
			wearing.disabled = true
		elif Deliveries.waiting_for(item_id):
			# Bought on the web store: worn once the courier's box is taken (store_delivery.gd).
			var coming := _small_button(row, "ĐANG GIAO", func() -> void: pass, 110)
			coming.disabled = true
		else:
			_small_button(row, "MẶC", _on_equip_pressed.bind(item_id), 110)
		return
	var price := "%d$" % int(it.get("price", 0))
	if int(it.get("discountPct", 0)) > 0:
		price += " (gốc %d$)" % int(it.get("basePrice", 0))
	var stock := int(it.get("stock", -1))
	price += "  · còn %s" % ("∞" if stock < 0 else str(stock))
	words.add_child(_text(price, 16, PAPER))
	var button := Button.new()
	button.text = "MUA"
	button.custom_minimum_size = Vector2(110, 38)
	button.add_theme_font_size_override("font_size", 18)
	button.disabled = stock == 0 or _busy
	button.pressed.connect(_on_buy_pressed.bind(item_id))
	row.add_child(button)

func _on_buy_pressed(item_id: String) -> void:
	if _busy:
		return
	_busy = true
	_set_status("Đang mua %s… (Step Functions xử lý đơn)" % item_id, FADED)
	var order: Dictionary = await cloud.buy(item_id, 1)
	_busy = false
	_on_order_updated(order)
	await cloud.get_me()
	shop_items = await cloud.load_shop()
	_render_shop()

func _on_equip_pressed(item_id: String) -> void:
	if _busy:
		return
	_busy = true
	var res: Dictionary = await cloud.equip_skin(item_id)
	_busy = false
	if bool(res.get("ok", false)):
		Skins.remember(item_id)
		_set_status("Đã mặc: %s" % Skins.skin_name(item_id), GOOD)
		_refresh_preview()
		_render_shop()
	else:
		_set_status(str(res.get("message", "Không mặc được trang phục này.")), BAD)

func _on_order_updated(order: Dictionary) -> void:
	var status := str(order.get("status", ""))
	if status == "COMPLETED":
		_set_status("Đã mua %s ×%d (−%d$)" % [str(order.get("itemName", order.get("itemId", ""))), int(order.get("qty", 1)), int(order.get("total", 0))], GOOD)
	elif status == "FAILED":
		_set_status("Đơn bị trả lại: %s" % str(order.get("failReason", "không rõ")), BAD)
	elif status == "ERROR":
		_set_status(str(order.get("message", "Không mua được.")), BAD)
	elif status == "PENDING":
		_set_status("Đơn đang xử lý — xem lại tiệm sau ít giây.", FADED)

# ---------------------------------------------------------------- lobby: connection

func _ensure_lobby(wake := false) -> void:
	if net != null and net.is_connected_to_server() and not hello.is_empty():
		_render_lobby_home()
		return
	_set_status("Đang tìm máy chủ sảnh chờ…", FADED)
	var hp := Skins.host_port()
	var host := str(hp[0])
	var port := int(hp[1])
	if cloud.is_signed_in() and not Skins.named_by_hand():
		var st: Dictionary = await cloud.server_status()
		if str(st.get("host", "")) != "":
			host = str(st.host)
		if int(st.get("port", 0)) > 0:
			port = int(st.port)
		if str(st.get("state", "")) in ["stopped", "stopping", "booting", "not_found"]:
			if not wake:
				# Server is off (terminated after 5 minutes idle — scale to zero). Show the lobby
				# home without waking: the first player who creates or joins a room calls wake.
				_set_status("Máy chủ sảnh đang tắt (tự tắt sau 5 phút không có người chơi). Bấm TẠO PHÒNG MỚI / TÌM PHÒNG / VÀO BẰNG MÃ để gọi Lambda bật máy chủ.", FADED)
				_render_lobby_home()
				return
			_set_status("Máy chủ sảnh đang tắt — Lambda đang tạo máy chủ (khoảng 1 phút)…", FADED)
			await cloud.wake_server()
			if not await _wait_server_running(120.0):
				_set_status("Máy chủ sảnh chưa lên. Thử lại sau ít phút.", BAD)
				_clear_content()
				_offline_buttons()
				return
			# Scale-to-zero: the instance is created on demand, so its public IP only exists
			# once it is running. Re-read the address before connecting.
			st = await cloud.server_status()
			if str(st.get("host", "")) != "":
				host = str(st.host)
			if int(st.get("port", 0)) > 0:
				port = int(st.port)
	if host == "":
		_set_status("Chưa có địa chỉ máy chủ sảnh (NEH_GAME_SERVER hoặc /api/server).", BAD)
		_clear_content()
		_offline_buttons()
		return
	net = get_tree().root.get_node_or_null("NetClient")
	if net == null:
		net = NetClientScript.new()
		net.name = "NetClient"
		get_tree().root.add_child(net)
	net_rpc = net.net_rpc
	_wire_net()
	_clear_content()
	content.add_child(_text("Đang kết nối tới máy chủ sảnh %s:%d…" % [host, port], 17, FADED))
	if not await _connect_retry(host, port, 90.0):
		_set_status("Không kết nối được máy chủ sảnh %s:%d — bấm THỬ LẠI." % [host, port], BAD)
		_clear_content()
		_offline_buttons()
		return
	_set_status("Đã kết nối máy chủ sảnh — đang xác thực tài khoản…", FADED)
	net_rpc.request_hello(cloud.access_token)

func _offline_buttons() -> void:
	_action_button(content, "THỬ LẠI", _ensure_lobby)

func _wait_server_running(seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		var st: Dictionary = await cloud.server_status()
		if str(st.get("state", "")) == "running":
			return true
		_set_status("Máy chủ sảnh đang khởi động… còn %ds" % int((deadline - Time.get_ticks_msec()) / 1000.0), FADED)
		await get_tree().create_timer(4.0).timeout
	return false

func _connect_retry(host: String, port: int, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		_connect_result = ""
		net.connect_to(host, port)
		var step := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < step:
			if _connect_result == "ok":
				return true
			if _connect_result == "fail":
				break
			await get_tree().create_timer(0.1).timeout
		net.close()
		await get_tree().create_timer(2.0).timeout
	return false

func _on_net_connected() -> void:
	_connect_result = "ok"

func _on_net_failed(_message: String) -> void:
	_connect_result = "fail"

func _on_net_dropped(reason: String) -> void:
	if _leaving:
		return
	hello = {}
	room = {}
	_set_status(reason, BAD)

func _on_hello(data: Dictionary) -> void:
	hello = data
	_set_status("Đã nối · %s · %d$" % [str(data.get("name", "?")), int(data.get("money", 0))], GOOD)
	if not room.is_empty():
		return
	_render_lobby_home()
	if _pending_action != "":
		var action := _pending_action
		_pending_action = ""
		_run_lobby_action(action)

func _on_hello_failed(message: String) -> void:
	_set_status(message, BAD)

func _on_lobby_error(message: String) -> void:
	_set_status(message, BAD)

func _my_peer() -> int:
	if net == null:
		return 0
	return int(net.multiplayer.get_unique_id())

# ---------------------------------------------------------------- lobby: home

func _render_lobby_home() -> void:
	room = {}
	_clear_content()
	content.add_child(_text("SẢNH CHỜ — tạo phòng lấy mã, gửi mã cho bạn (hoặc để bạn tìm trong danh sách). Tối đa 4 người; khi chủ phòng bắt đầu, cả nhóm vào thẳng trường với bác bảo vệ thật.", 16, FADED))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	content.add_child(col)
	_action_button(col, "TẠO PHÒNG MỚI", _on_create_room)
	_action_button(col, "TÌM PHÒNG", _on_list_rooms)
	var code_row := HBoxContainer.new()
	code_row.alignment = BoxContainer.ALIGNMENT_CENTER
	code_row.add_theme_constant_override("separation", 10)
	content.add_child(code_row)
	var code_input := LineEdit.new()
	code_input.name = "RoomCodeInput"
	code_input.placeholder_text = "Mã phòng (4 ký tự)"
	code_input.max_length = 4
	code_input.custom_minimum_size = Vector2(200, 38)
	code_input.add_theme_font_size_override("font_size", 18)
	code_row.add_child(code_input)
	var join_btn := Button.new()
	join_btn.text = "VÀO BẰNG MÃ"
	join_btn.add_theme_font_size_override("font_size", 18)
	join_btn.custom_minimum_size = Vector2(180, 38)
	join_btn.pressed.connect(func() -> void: _request_join(code_input.text.strip_edges().to_upper()))
	code_row.add_child(join_btn)

	content.add_child(_text("Tên hiển thị trong sảnh và trên đầu nhân vật của bạn:", 15, FADED))
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 10)
	content.add_child(name_row)
	var name_edit := LineEdit.new()
	name_edit.name = "NameInput"
	name_edit.text = str(cloud.profile.get("player", {}).get("name", ""))
	name_edit.max_length = 24
	name_edit.custom_minimum_size = Vector2(260, 36)
	name_row.add_child(name_edit)
	_small_button(name_row, "ĐỔI TÊN", func() -> void: _on_rename(name_edit.text), 130)

	content.add_child(_text("Cách chơi chung", 16, BRASS))
	content.add_child(_text("• Chủ phòng bấm TẠO PHÒNG MỚI, gửi mã 4 ký tự cho bạn (hoặc bạn bấm TÌM PHÒNG để thấy phòng đang mở).", 15, PAPER))
	content.add_child(_text("• Cả phòng bấm SẴN SÀNG; chủ phòng bấm BẮT ĐẦU — tất cả vào thẳng sân trường lúc nửa đêm.", 15, PAPER))
	content.add_child(_text("• Trong trận: điều khiển như chơi đơn. Bác bảo vệ do máy chủ AWS điều khiển; bị bắt thì thoát bằng A/D luân phiên, hoặc chờ đồng đội giữ E mở khóa phòng giam.", 15, PAPER))
	content.add_child(_text("• Trang phục mua ở Cửa hàng sẽ hiện trên nhân vật trong sảnh và trên đầu bạn trong mắt đồng đội.", 15, FADED))

func _on_rename(new_name: String) -> void:
	var text := new_name.strip_edges()
	if text.length() < 2:
		_set_status("Tên cần từ 2 đến 24 ký tự.", BAD)
		return
	var res: Dictionary = await cloud.set_player_name(text)
	if bool(res.get("ok", false)):
		_set_status("Đã đổi tên thành %s." % str(res.get("name", text)), GOOD)
		_refresh_preview()
		if net_rpc != null and net != null and net.is_connected_to_server():
			net_rpc.request_hello(cloud.access_token)
	else:
		_set_status(str(res.get("message", "Không đổi được tên.")), BAD)

func _lobby_ready() -> bool:
	return net != null and net.is_connected_to_server() and not hello.is_empty() and net_rpc != null

func _run_lobby_action(action: String) -> void:
	if net_rpc == null or hello.is_empty():
		return
	if action == "create":
		_set_status("Đang tạo phòng…", FADED)
		net_rpc.request_create(4)
	elif action == "list":
		_set_status("Đang tìm phòng mở…", FADED)
		net_rpc.request_list()
	elif action.begins_with("join:"):
		var code := action.substr(5)
		_set_status("Đang vào phòng %s…" % code, FADED)
		net_rpc.request_join(code)

# The first room action wakes the stopped EC2 server through the Lambda (POST /api/server/wake),
# reconnects, then runs the action that was waiting for the connection.
func _on_create_room() -> void:
	if _busy:
		return
	if not _lobby_ready():
		_pending_action = "create"
		_ensure_lobby(true)
		return
	_busy = true
	_set_status("Đang tạo phòng…", FADED)
	net_rpc.request_create(4)
	await get_tree().create_timer(0.5).timeout
	_busy = false

func _on_list_rooms() -> void:
	if not _lobby_ready():
		_pending_action = "list"
		_ensure_lobby(true)
		return
	_set_status("Đang tìm phòng mở…", FADED)
	net_rpc.request_list()

func _on_rooms_listed(list: Array) -> void:
	rooms = list
	_clear_content()
	content.add_child(_text("Phòng đang mở (%d)" % rooms.size(), 17, FADED))
	if rooms.is_empty():
		content.add_child(_text("Chưa có phòng nào. Tạo phòng mới đi.", 17, FADED))
		_action_button(content, "QUAY LẠI", _render_lobby_home)
		return
	var me := _my_peer()
	for entry in rooms:
		var r: Dictionary = entry
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		content.add_child(row)
		var label := _text("%s · %s — %d/%d người · chủ: %s" % [str(r.get("code", "?")), str(r.get("title", "")), int(r.get("players", 0)), int(r.get("maxPlayers", 4)), str(r.get("hostName", "?"))], 17, PAPER)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_small_button(row, "VÀO", _request_join.bind(str(r.get("code", ""))), 100)
	_action_button(content, "QUAY LẠI", _render_lobby_home)

func _request_join(code: String) -> void:
	if code.length() != 4:
		_set_status("Mã phòng gồm 4 ký tự.", BAD)
		return
	if not _lobby_ready():
		_pending_action = "join:" + code
		_ensure_lobby(true)
		return
	_set_status("Đang vào phòng %s…" % code, FADED)
	net_rpc.request_join(code)

# ---------------------------------------------------------------- lobby: room

func _on_room_updated(new_room: Dictionary, line: String) -> void:
	if new_room.is_empty():
		room = {}
		room_chat = []
		if line != "":
			_set_status(line, FADED)
		_render_lobby_home()
		return
	var same := str(room.get("code", "")) == str(new_room.get("code", ""))
	room = new_room
	if not same:
		room_chat = []
	for msg in new_room.get("chat", []):
		if msg is Dictionary and not room_chat.any(func(m): return str(m.get("name", "")) == str(msg.get("name", "")) and str(m.get("text", "")) == str(msg.get("text", ""))):
			room_chat.append(msg)
	if line != "":
		room_chat.append({"name": "phòng", "text": line})
		_set_status(line, FADED)
	if room_chat.size() > 40:
		room_chat = room_chat.slice(room_chat.size() - 40)
	_render_room()

func _on_lobby_chat(data: Dictionary) -> void:
	if room.is_empty() or str(data.get("room", "")) != str(room.get("code", "")):
		return
	room_chat.append({"name": str(data.get("name", "?")), "text": str(data.get("text", ""))})
	if room_chat.size() > 40:
		room_chat = room_chat.slice(room_chat.size() - 40)
	_render_room()

func _render_room() -> void:
	_clear_content()
	var code := str(room.get("code", ""))
	var st := str(room.get("status", "OPEN"))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	content.add_child(head)
	var code_label := _line("MÃ PHÒNG: %s" % code, 32, BRASS)
	code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(code_label)
	_small_button(head, "SAO CHÉP MÃ", func() -> void:
		DisplayServer.clipboard_set(code)
		_set_status("Đã sao chép mã %s — gửi cho bạn bè để họ vào bằng mã." % code, GOOD)
	, 150)
	content.add_child(_text("%s · %s · %d/%d người · chủ phòng: %s" % [_status_name(st), str(room.get("title", "")), int(room.get("members", []).size()), int(room.get("maxPlayers", 4)), _host_name()], 16, FADED))
	if st == "PLAYING":
		content.add_child(_text("Trận đang chạy — nếu màn chơi chưa mở, bấm BẮT ĐẦU lại.", 17, GOOD))
	for member in room.get("members", []):
		var m: Dictionary = member
		var line := "• %s" % str(m.get("name", "?"))
		if bool(m.get("host", false)):
			line += "  (chủ phòng)"
		if int(m.get("peer", 0)) == _my_peer():
			line += "  (bạn)"
		line += "  —  " + ("sẵn sàng" if bool(m.get("ready", false)) else "chưa sẵn sàng")
		line += "  ·  " + Skins.skin_name(str(m.get("skin", Skins.DEFAULT_SKIN)))
		content.add_child(_text(line, 18, PAPER))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	content.add_child(col)
	var i_ready := false
	var all_ready := true
	for member in room.get("members", []):
		if int(member.get("peer", 0)) == _my_peer():
			i_ready = bool(member.get("ready", false))
		if not bool(member.get("ready", false)):
			all_ready = false
	if st == "OPEN":
		_action_button(col, "BỎ SẴN SÀNG" if i_ready else "SẴN SÀNG", func() -> void:
			if net_rpc != null:
				net_rpc.request_set_ready(not i_ready)
		)
		if bool(room.get("isHost", false)):
			var start_btn := _action_button(col, "BẮT ĐẦU", func() -> void:
				if net_rpc != null:
					net_rpc.request_start()
			)
			start_btn.disabled = not all_ready
	_action_button(col, "RỜI PHÒNG", func() -> void:
		if net_rpc != null:
			net_rpc.request_leave()
	)

	content.add_child(_text("Chat trong phòng", 16, FADED))
	for entry in room_chat.slice(maxi(0, room_chat.size() - 12)):
		var msg: Dictionary = entry
		content.add_child(_text("%s: %s" % [str(msg.get("name", "?")), str(msg.get("text", ""))], 16, PAPER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	content.add_child(row)
	var input := LineEdit.new()
	input.name = "RoomChatInput"
	input.placeholder_text = "Nhắn gì đó cho cả phòng…"
	input.max_length = 280
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size = Vector2(300, 36)
	row.add_child(input)
	var send := Button.new()
	send.text = "GỬI"
	send.custom_minimum_size = Vector2(90, 36)
	send.add_theme_font_size_override("font_size", 17)
	send.pressed.connect(func() -> void:
		var text := input.text.strip_edges()
		if text != "" and net_rpc != null:
			net_rpc.request_chat(text)
			input.text = ""
	)
	row.add_child(send)

func _host_name() -> String:
	for member in room.get("members", []):
		if bool(member.get("host", false)):
			return str(member.get("name", "?"))
	return "?"

func _status_name(status: String) -> String:
	match status:
		"OPEN":
			return "đang mở"
		"PLAYING":
			return "đã bắt đầu"
		"CLOSED":
			return "đã đóng"
	return status

func _on_match_started(data: Dictionary) -> void:
	if mode != "lobby":
		return
	_entering_match = true
	var ctx := {
		"code": str(data.get("code", "")),
		"you": int(data.get("you", _my_peer())),
		"members": data.get("members", []),
	}
	get_tree().set_meta("online_match", ctx)
	_set_status("Chủ phòng đã bắt đầu — đang vào trường…", GOOD)
	var shell := get_tree().root.get_node_or_null("GameShell")
	if shell != null:
		shell.change_scene("res://scenes/school_runtime.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/school_runtime.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_leave_before_close()
		closed.emit()
