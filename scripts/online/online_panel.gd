extends Control
## Full-screen card for the online features: "Chơi mạng" (rooms lobby) and "Cửa hàng" (cloud shop).
## The same dark card look as the settings panel; the cloud client (neh_cloud.gd) does the talking.
signal closed

const Brush := preload("res://scripts/brush_ui.gd")
const PAPER := Color(0.92, 0.89, 0.82)
const FADED := Color(0.62, 0.59, 0.54)
const BRASS := Color(0.86, 0.66, 0.28)
const GOOD := Color(0.62, 0.78, 0.52)
const BAD := Color(0.86, 0.46, 0.38)

var cloud: Node
var mode := "lobby"
var status_label: Label
var content: VBoxContainer
var room: Dictionary = {}
var shop_items: Array = []
var room_chat: Array = []
var online := -1
var _busy := false
var _refresh_clock := 0.0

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
	panel.custom_minimum_size = Vector2(840, 0)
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

	column.add_child(Brush.title("CHƠI MẠNG" if mode == "lobby" else "CỬA HÀNG", 44))
	column.add_child(Brush.underline(260))
	status_label = _text("Đang nối tới cổng trường…", 18, FADED)
	column.add_child(status_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 440)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)

	var back_row := HBoxContainer.new()
	back_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(back_row)
	Brush.button(back_row, "QUAY LẠI", func() -> void: closed.emit(), Vector2(260, 38), 18)

	cloud.cloud_ready.connect(_on_cloud_ready)
	cloud.cloud_error.connect(_on_cloud_error)
	cloud.shop_loaded.connect(_on_shop_loaded)
	cloud.order_updated.connect(_on_order_updated)
	cloud.room_event.connect(_on_room_event)
	cloud.chat_message.connect(_on_chat_message)
	cloud.presence_changed.connect(_on_presence)
	_open.call_deferred()

func _open() -> void:
	if cloud.is_signed_in():
		_on_cloud_ready(cloud.profile)
		return
	var ok: bool = await cloud.connect_cloud()
	if not ok:
		_set_status("Không nối được cổng trường — chơi offline vẫn bình thường.", BAD)
		_clear_content()
		content.add_child(_text("Kiểm tra mạng rồi mở lại. Địa chỉ máy chủ: " + str(cloud.api_base), 17, FADED))

func _process(delta: float) -> void:
	if cloud == null or not cloud.is_signed_in():
		return
	_refresh_clock -= delta
	if _refresh_clock > 0.0:
		return
	_refresh_clock = 3.0
	if not room.is_empty() and str(room.get("code", "")) != "":
		_poll_room.call_deferred()

# ---------------------------------------------------------------- helpers

func _text(body: String, size_px := 18, color := PAPER) -> Label:
	var label := Label.new()
	label.text = body
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label

func _set_status(body: String, color := FADED) -> void:
	status_label.text = body
	status_label.add_theme_color_override("font_color", color)

func _clear_content() -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()

func _action_button(parent: Container, label_text: String, press: Callable, accent := Brush.CREAM) -> Button:
	return Brush.button(parent, label_text, press, Vector2(320, 40), 18, accent)

# ---------------------------------------------------------------- cloud signals

func _on_cloud_ready(profile: Dictionary) -> void:
	var p: Dictionary = profile.get("player", {})
	var tag := " · online: %d" % online if online >= 0 else ""
	_set_status("Đã nối · %s · %d$%s" % [str(p.get("name", "?")), int(p.get("money", 0)), tag], GOOD)
	if mode == "shop":
		shop_items = await cloud.load_shop()
	else:
		_render_lobby_home()

func _on_cloud_error(message: String) -> void:
	_set_status(message, BAD)

func _on_presence(count: int) -> void:
	online = count
	if cloud.is_signed_in():
		var p: Dictionary = cloud.profile.get("player", {})
		_set_status("Đã nối · %s · %d$ · online: %d" % [str(p.get("name", "?")), int(p.get("money", 0)), count], GOOD)

# ---------------------------------------------------------------- shop

func _on_shop_loaded(items: Array) -> void:
	shop_items = items
	_render_shop()

func _render_shop() -> void:
	_clear_content()
	if shop_items.is_empty():
		content.add_child(_text("Tiệm chưa có hàng.", 17, FADED))
		return
	var header := _text("Tiệm Không Tên — hàng trực tuyến. Ví của cậu: %d$" % cloud.player_money(), 17, FADED)
	content.add_child(header)
	for item in shop_items:
		var it: Dictionary = item
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		content.add_child(row)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		var title := str(it.get("name", it.get("id", "?")))
		if bool(it.get("featured", false)):
			title += "  ★ xoay vòng −%d%%" % int(it.get("discountPct", 0))
		words.add_child(_text(title, 20, BRASS if bool(it.get("featured", false)) else PAPER))
		words.add_child(_text(str(it.get("desc", "")), 15, FADED))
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
		var item_id := str(it.get("id", ""))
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

# ---------------------------------------------------------------- lobby: home

func _render_lobby_home() -> void:
	room = {}
	_clear_content()
	content.add_child(_text("Phòng trực tuyến: tạo phòng lấy mã, bạn khác vào bằng mã hoặc chọn trong danh sách. Bốn người một phòng.", 16, FADED))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	content.add_child(col)
	_action_button(col, "TẠO PHÒNG MỚI", _on_create_room)
	_action_button(col, "TÌM PHÒNG", _on_list_rooms)
	var code_row := HBoxContainer.new()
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
	join_btn.pressed.connect(func() -> void: _on_join_code(code_input.text.strip_edges().to_upper()))
	code_row.add_child(join_btn)

func _on_create_room() -> void:
	if _busy:
		return
	_busy = true
	_set_status("Đang tạo phòng…", FADED)
	var created: Dictionary = await cloud.create_room("", 4)
	_busy = false
	if not created.has("code"):
		_set_status(str(created.get("message", "Không tạo được phòng.")), BAD)
		return
	_enter_room(created)
	cloud.load_chat(str(created.code))

func _on_list_rooms() -> void:
	_set_status("Đang tìm phòng mở…", FADED)
	var rooms: Array = await cloud.list_rooms()
	room = {}
	_clear_content()
	content.add_child(_text("Phòng đang mở (%d)" % rooms.size(), 17, FADED))
	if rooms.is_empty():
		content.add_child(_text("Chưa có phòng nào. Tạo phòng mới đi.", 17, FADED))
		_action_button(content, "QUAY LẠI", _render_lobby_home)
		return
	for entry in rooms:
		var r: Dictionary = entry
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		content.add_child(row)
		var label := _text("%s · %s — %d/%d người · chủ: %s" % [str(r.get("code", "?")), str(r.get("title", "")), int(r.get("players", 0)), int(r.get("maxPlayers", 4)), str(r.get("hostName", "?"))], 17, PAPER)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var button := Button.new()
		button.text = "VÀO"
		button.custom_minimum_size = Vector2(100, 36)
		button.add_theme_font_size_override("font_size", 17)
		var code := str(r.get("code", ""))
		button.pressed.connect(_on_join_code.bind(code))
		row.add_child(button)
	_action_button(content, "QUAY LẠI", _render_lobby_home)

func _on_join_code(code: String) -> void:
	if code.length() != 4 or _busy:
		if code.length() != 4:
			_set_status("Mã phòng gồm 4 ký tự.", BAD)
		return
	_busy = true
	_set_status("Đang vào phòng %s…" % code, FADED)
	var joined: Dictionary = await cloud.join_room(code)
	_busy = false
	if not joined.has("code"):
		_set_status(str(joined.get("message", "Không vào được phòng.")), BAD)
		return
	_enter_room(joined)
	room_chat = await cloud.load_chat(code)
	_render_room()

# ---------------------------------------------------------------- lobby: room

func _enter_room(r: Dictionary) -> void:
	room = r
	room_chat = []
	_render_room()

func _poll_room() -> void:
	if room.is_empty() or _busy:
		return
	var code := str(room.get("code", ""))
	if code == "":
		return
	var fresh: Dictionary = await cloud.get_room(code)
	if not fresh.has("code"):
		_set_status(str(fresh.get("message", "Phòng đã đóng.")), BAD)
		_render_lobby_home()
		return
	room = fresh
	_render_room()

func _render_room() -> void:
	_clear_content()
	var code := str(room.get("code", ""))
	var title := "%s · %s" % [code, str(room.get("title", ""))]
	var head := _text(title, 24, BRASS)
	content.add_child(head)
	var st := str(room.get("status", "OPEN"))
	content.add_child(_text("Trạng thái: %s · %d/%d người · chủ phòng: %s" % [_status_name(st), int(room.get("players", 0)), int(room.get("maxPlayers", 4)), str(room.get("hostName", "?"))], 16, FADED))
	if st == "PLAYING":
		content.add_child(_text("Phòng đã bắt đầu. Backend đã sẵn sàng — vào trận thật sẽ là bước gameplay tiếp theo.", 17, GOOD))
	for member in room.get("members", []):
		var m: Dictionary = member
		var line := "• %s" % str(m.get("name", "?"))
		if bool(m.get("host", false)):
			line += "  (chủ phòng)"
		line += "  —  " + ("sẵn sàng" if bool(m.get("ready", false)) else "chưa sẵn sàng")
		content.add_child(_text(line, 18, PAPER))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	content.add_child(col)
	var me_ready := bool(room.get("joined", false))
	var ready_btn := _action_button(col, "SẴN SÀNG / BỎ SẴN SÀNG", _on_toggle_ready)
	ready_btn.disabled = not me_ready or st != "OPEN"
	if bool(room.get("isHost", false)) and st == "OPEN":
		_action_button(col, "BẮT ĐẦU", _on_start_room)
	_action_button(col, "RỜI PHÒNG", _on_leave_room)

	content.add_child(_text("Chat trong phòng" + ("" if cloud.is_ws_open() else " (chưa nối WebSocket)"), 16, FADED))
	for entry in room_chat.slice(maxi(0, room_chat.size() - 10)):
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
		if text != "" and cloud.send_room_chat(code, text):
			input.text = ""
		else:
			_set_status("Chưa gửi được: WebSocket chưa nối.", BAD)
	)
	row.add_child(send)

func _status_name(status: String) -> String:
	match status:
		"OPEN":
			return "đang mở"
		"PLAYING":
			return "đã bắt đầu"
		"CLOSED":
			return "đã đóng"
	return status

func _on_toggle_ready() -> void:
	var members: Array = room.get("members", [])
	var my_name: String = cloud.player_name()
	var mine := false
	for m in members:
		if str(m.get("name", "")) == my_name:
			mine = bool(m.get("ready", false))
	var updated: Dictionary = await cloud.set_ready(str(room.get("code", "")), not mine)
	if updated.has("code"):
		room = updated
		_render_room()

func _on_start_room() -> void:
	var updated: Dictionary = await cloud.start_room(str(room.get("code", "")))
	if updated.has("code"):
		room = updated
		_render_room()
	else:
		_set_status(str(updated.get("message", "Không bắt đầu được.")), BAD)
	_render_room()

func _on_leave_room() -> void:
	var code := str(room.get("code", ""))
	await cloud.leave_room(code)
	room = {}
	room_chat = []
	_render_lobby_home()

func _on_room_event(event: Dictionary) -> void:
	if room.is_empty():
		return
	if str(event.get("code", "")) != str(room.get("code", "")):
		return
	var code := str(room.get("code", ""))
	if str(event.get("event", "")) == "closed":
		_set_status("Phòng đã đóng.", FADED)
		room = {}
		_render_lobby_home()
		return
	var fresh: Dictionary = await cloud.get_room(code)
	if fresh.has("code"):
		room = fresh
	else:
		room = {}
		_render_lobby_home()
		return
	# System line so the room chat shows joins / ready / start as they happen.
	match str(event.get("event", "")):
		"joined":
			room_chat.append({"name": "phòng", "text": "%s đã vào phòng." % str(event.get("name", "?"))})
		"left":
			room_chat.append({"name": "phòng", "text": "%s đã rời phòng." % str(event.get("name", "?"))})
		"ready":
			room_chat.append({"name": "phòng", "text": "%s %s." % [str(event.get("name", "?")), "đã sẵn sàng" if bool(event.get("ready", false)) else "bỏ sẵn sàng"]})
		"started":
			room_chat.append({"name": "phòng", "text": "Chủ phòng đã bắt đầu!"})
	_render_room()

func _on_chat_message(msg: Dictionary) -> void:
	if room.is_empty():
		return
	if str(msg.get("room", "")) != "room#" + str(room.get("code", "")):
		return
	room_chat.append({"name": str(msg.get("name", "?")), "text": str(msg.get("text", ""))})
	if room_chat.size() > 40:
		room_chat = room_chat.slice(room_chat.size() - 40)
	if not room.is_empty():
		_render_room()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
