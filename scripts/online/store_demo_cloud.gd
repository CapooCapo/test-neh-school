extends Node
# A stand-in for the cloud shop (neh_cloud.gd) to try the whole web store flow without the real
# account: NEH_STORE_DEMO=1 when starting the game. A wallet of 1000$, every skin on sale (the
# character skins and Ông già Noel too), orders kept in memory for the session. store_link.gd and
# the wardrobe use it in place of the cloud; nothing reaches the real backend.
const Skins := preload("res://scripts/online/skins.gd")
# The cloud's catalogue as it is (GET /api/shop, 2026-12-25) plus the skins it does not sell yet.
const ITEMS := [
	{"id": "skin-hoc-tro", "kind": "skin", "name": "Đồng phục nữ sinh", "price": 120, "desc": "Bộ đồng phục NEH của nữ sinh năm nhất."},
	{"id": "skin-lop-truong", "kind": "skin", "name": "Áo lớp trưởng", "price": 140, "desc": "Sơ mi trắng gắn huy hiệu lớp trưởng."},
	{"id": "skin-phong-vien", "kind": "skin", "name": "Áo cô phóng viên", "price": 160, "desc": "Áo khoác mỏng của câu lạc bộ báo trường."},
	{"id": "skin-giao-vien", "kind": "skin", "name": "Áo giáo viên mới", "price": 200, "desc": "Cô giáo thực tập về trường."},
	{"id": "skin-thay-giao", "kind": "skin", "name": "Áo thầy dự bị", "price": 200, "desc": "Áo sơ mi của thầy giáo dạy thay."},
	{"id": "skin-tham-tu", "kind": "skin", "name": "Áo nhà điều tra", "price": 240, "desc": "Trang phục của người theo đuổi hồ sơ tới cùng.", "featured": true},
	{"id": "skin-bo-to", "kind": "skin", "name": "Bơ Tồ", "price": 180, "desc": "Sơ mi xanh xắn tay áo của Bơ Tồ, chủ quán Cà Phê Bến Sông."},
	{"id": "skin-bac-bao-ve", "kind": "skin", "name": "Bác bảo vệ", "price": 260, "desc": "Đồng phục bảo vệ Trường NEH: mũ kê-pi, cà vạt, quần túi hộp."},
	{"id": "skin-ong-gia-noel", "kind": "skin", "name": "Ông già Noel", "price": 300, "desc": "Bộ đồ đỏ, thắt lưng đen, mũ đỏ viền trắng và bộ râu bạc. Trang phục mùa Giáng Sinh.", "featured": true},
	{"id": "pin", "kind": "battery", "name": "Pin", "price": 30, "desc": "Thêm 50% pin cho đèn và máy ảnh."},
	{"id": "so-cuu", "kind": "medicine", "name": "Sơ cứu", "price": 40, "desc": "Hồi 30 sức khỏe."},
	{"id": "phan", "kind": "chalk", "name": "Phấn", "price": 10, "desc": "Ném ra để dụ tiếng động."},
	{"id": "den-pin", "kind": "torch", "name": "Đèn pin", "price": 60, "basePrice": 75, "discountPct": 20, "desc": "Đèn pin cũ của bác bảo vệ."},
	{"id": "tram-sac", "kind": "charger", "name": "Trạm sạc dự phòng", "price": 44, "basePrice": 55, "discountPct": 20, "stock": 5, "desc": "Sạc đầy pin đèn và máy ảnh một lần."},
]
var money := 1000
var worn := Skins.DEFAULT_SKIN
var profile: Dictionary = {"player": {"name": "hocsinh_thu", "money": 1000, "equippedSkin": Skins.DEFAULT_SKIN}, "inventory": []}
var orders: Array = []
# The campus chat, kept for the session: what is sent comes back like the cloud's broadcast.
signal chat_message(message: Dictionary)
var chat: Array = []

static func wanted() -> bool:
	return OS.get_environment("NEH_STORE_DEMO").strip_edges() not in ["", "0"]

func connect_cloud() -> bool:
	return true

func is_signed_in() -> bool:
	return true

func load_shop() -> Array:
	var out: Array = []
	for item in ITEMS:
		var copy: Dictionary = item.duplicate()
		copy["basePrice"] = int(item.get("basePrice", item.price))
		copy["stock"] = int(item.get("stock", -1))
		out.append(copy)
	return out

func owns(item_id: String) -> bool:
	return profile.inventory.any(func(entry: Dictionary) -> bool: return entry.itemId == item_id)

func buy(item_id: String, qty: int = 1) -> Dictionary:
	await get_tree().create_timer(0.3).timeout
	var item: Dictionary = {}
	for entry in ITEMS:
		if entry.id == item_id:
			item = entry
	if item.is_empty():
		return {"status": "ERROR", "message": "Không có món này."}
	var total: int = int(item.price) * qty
	if total > money:
		return {"status": "FAILED", "failReason": "Ví không đủ tiền"}
	money -= total
	profile.player.money = money
	var found := false
	for entry in profile.inventory:
		if entry.itemId == item_id:
			entry.qty += qty
			found = true
	if not found:
		profile.inventory.append({"itemId": item_id, "qty": qty})
	var order := {"orderId": "thu-%04d" % (orders.size() + 1), "itemId": item_id, "itemName": item.name, "qty": qty, "total": total, "status": "COMPLETED"}
	orders.push_front(order)
	return order

func get_me() -> Dictionary:
	return profile

func list_orders() -> Array:
	return orders

func equip_skin(item_id: String) -> Dictionary:
	if item_id != Skins.DEFAULT_SKIN and not owns(item_id):
		return {"ok": false, "message": "Chưa có trang phục này."}
	worn = item_id
	profile.player.equippedSkin = item_id
	return {"ok": true}

func player_equipped_skin() -> String:
	return worn

func player_money() -> int:
	return money

func load_chat(_room := "") -> Array:
	return chat

func send_chat(text: String) -> bool:
	var entry := {"type": "chat", "room": "campus", "id": "thu-%d" % chat.size(), "messageKey": "thu-%d" % chat.size(), "name": player_name(), "text": text, "ts": Time.get_datetime_string_from_system(true) + "Z"}
	chat.append(entry)
	chat_message.emit.call_deferred(entry)
	return true

func player_name() -> String:
	return str(profile.player.name)
