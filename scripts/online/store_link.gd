extends Node
# The web store's side in the game (hub/web/store.js, store-nehschool.com in Cú Đêm).
# The hub keeps no account: it asks here and this answers with a store_reply carrying the same id,
# after asking the cloud shop with the player's own guest account (neh_cloud.gd). The wallet, what
# is owned and the skin worn are those of the in-game shop.
#   store_catalog  · every item on sale, what the player owns (with how many), the skin worn, the wallet
#   store_buy      · one item (Mua ngay), `qty` of it
#   store_checkout · the cart: `lines` [{itemId, qty}], bought one after the other
#   store_equip    · wear a skin already owned
#   store_orders   · the account's recent orders
#   chat_load / chat_send · Baboc's "Sân trường NEH" room (hub/web/baboc.js): the cloud's campus chat;
#                  its live messages are forwarded to the hub as {type:"chat_in"}
# What is bought comes as a box a courier brings a few seconds later (store_deliveries.gd,
# store_delivery.gd): until it is taken, a skin in it cannot be worn.
const Cloud := preload("res://scripts/online/neh_cloud.gd")
const Skins := preload("res://scripts/online/skins.gd")
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
const MAX_QTY := 9
const MAX_LINES := 12
var bridge: Node
var cloud: Node
var signing_in := false
# The shop's items by id, from the last load_shop (what may be bought at all).
var on_sale := {}

func handles(message: Dictionary) -> bool:
	return str(message.get("type", "")) in ["store_catalog", "store_buy", "store_checkout", "store_equip", "store_orders", "chat_load", "chat_send"]

func receive(message: Dictionary) -> void:
	var id: Variant = message.get("id")
	var reply := await _answer(message)
	reply["type"] = "store_reply"
	reply["id"] = id
	bridge.send_text(JSON.stringify(reply))

func _answer(message: Dictionary) -> Dictionary:
	if not await _signed_in():
		return {"ok": false, "message": "Chưa kết nối được NEH School Online. Kiểm tra mạng rồi tải lại trang."}
	var item := str(message.get("itemId", ""))
	match str(message.get("type", "")):
		"store_catalog":
			return await _catalog()
		"store_buy":
			var line := await _buy_line(item, int(message.get("qty", 1)))
			await cloud.get_me()
			var box := Deliveries.add([line])
			return {"ok": line.ok, "message": line.message, "lines": [line], "money": cloud.player_money(), "box": box}
		"store_checkout":
			return await _checkout(message.get("lines", []))
		"store_equip":
			if not Skins.SKINS.has(item):
				return {"ok": false, "message": "Không có trang phục này."}
			if Deliveries.waiting_for(item):
				return {"ok": false, "message": "%s đang được giao. Nhận hàng từ shipper rồi mới mặc được." % Skins.skin_name(item)}
			var done: Dictionary = await cloud.equip_skin(item)
			if bool(done.get("ok", false)):
				Skins.remember(item)
				return {"ok": true, "message": "Đã mặc %s." % Skins.skin_name(item)}
			return {"ok": false, "message": str(done.get("message", "Chưa có trang phục này."))}
		"chat_load":
			var said: Array = []
			for entry in await cloud.load_chat():
				if entry is Dictionary:
					said.append({"id": str(entry.get("messageKey", entry.get("id", ""))), "name": str(entry.get("name", "")), "text": str(entry.get("text", "")), "ts": str(entry.get("ts", ""))})
			return {"ok": true, "messages": said, "name": cloud.player_name()}
		"chat_send":
			var text := str(message.get("text", "")).strip_edges().left(280)
			if text == "":
				return {"ok": false, "message": "Tin nhắn trống."}
			if not cloud.send_chat(text):
				return {"ok": false, "message": "Phòng Sân trường chưa nối xong, thử lại sau ít giây."}
			return {"ok": true}
		"store_orders":
			var orders: Array = []
			for order in await cloud.list_orders():
				if order is Dictionary:
					orders.append({"orderId": str(order.get("orderId", "")), "itemId": str(order.get("itemId", "")),
						"itemName": str(order.get("itemName", order.get("itemId", ""))), "qty": int(order.get("qty", 1)),
						"total": int(order.get("total", 0)), "status": str(order.get("status", "")), "createdAt": str(order.get("createdAt", ""))})
			return {"ok": true, "orders": orders.slice(0, 20)}
	return {"ok": false, "message": "Yêu cầu không hợp lệ."}

func _catalog() -> Dictionary:
	var items: Array = await _load_shop()
	Skins.remember(cloud.player_equipped_skin())
	var owned := {}
	for entry in cloud.profile.get("inventory", []):
		if entry is Dictionary and int(entry.get("qty", 0)) >= 1:
			owned[str(entry.get("itemId", ""))] = int(entry.get("qty", 0))
	var out: Array = [{"id": Skins.DEFAULT_SKIN, "name": Skins.skin_name(Skins.DEFAULT_SKIN), "desc": "Trang phục mặc định, ai cũng có.", "kind": "skin", "price": 0, "basePrice": 0, "stock": -1}]
	for item in items:
		if str(item.get("id", "")) == Skins.DEFAULT_SKIN:
			continue
		out.append({"id": str(item.get("id", "")), "name": str(item.get("name", "")), "desc": str(item.get("desc", "")),
			"kind": str(item.get("kind", "")), "price": int(item.get("price", 0)), "basePrice": int(item.get("basePrice", item.get("price", 0))),
			"discountPct": int(item.get("discountPct", 0)), "featured": bool(item.get("featured", false)), "stock": int(item.get("stock", -1))})
	return {"ok": true, "demo": cloud.has_method("wanted"), "items": out, "owned": owned.keys(), "counts": owned, "waiting": Deliveries.waiting(), "equipped": cloud.player_equipped_skin(),
		"defaultSkin": Skins.DEFAULT_SKIN, "money": cloud.player_money(), "name": cloud.player_name()}

func _load_shop() -> Array:
	var items: Array = (await cloud.load_shop()).filter(func(item: Variant) -> bool: return item is Dictionary)
	on_sale.clear()
	for item in items:
		on_sale[str(item.get("id", ""))] = item
	return items

# One line of an order: {itemId, qty, ok, message}. Skins are one each and never bought twice.
func _buy_line(item: String, qty: int) -> Dictionary:
	if on_sale.is_empty():
		await _load_shop()
	var line := {"itemId": item, "qty": clampi(qty, 1, MAX_QTY), "ok": false, "message": ""}
	if not on_sale.has(item) or item == Skins.DEFAULT_SKIN:
		line.message = "Món này chưa bán."
		return line
	var name := str(on_sale[item].get("name", item))
	line["name"] = name
	line["kind"] = str(on_sale[item].get("kind", ""))
	if str(on_sale[item].get("kind", "")) == "skin":
		line.qty = 1
		if cloud.owns(item):
			line.message = "Bạn đã có %s." % name
			return line
	var order: Dictionary = await cloud.buy(item, line.qty)
	match str(order.get("status", "")):
		"COMPLETED":
			line.ok = true
			line.message = "%s ×%d (−%d$)" % [name, line.qty, int(order.get("total", 0))]
		"PENDING":
			line.message = "%s: đơn đang xử lý" % name
		"FAILED":
			line.message = "%s: %s" % [name, str(order.get("failReason", "bị trả lại"))]
		_:
			line.message = "%s: %s" % [name, str(order.get("message", "không mua được"))]
	return line

func _checkout(lines: Variant) -> Dictionary:
	if not lines is Array or lines.is_empty():
		return {"ok": false, "message": "Giỏ hàng trống."}
	await _load_shop()
	var done: Array = []
	for entry in lines.slice(0, MAX_LINES):
		if entry is Dictionary:
			done.append(await _buy_line(str(entry.get("itemId", "")), int(entry.get("qty", 1))))
	await cloud.get_me()
	var bought := done.filter(func(line: Dictionary) -> bool: return line.ok).size()
	var box := Deliveries.add(done)
	var message := "Đã mua %d/%d món. Shipper sẽ giao tới trong ít giây." % [bought, done.size()] if bought > 0 else "Không mua được món nào."
	return {"ok": bought == done.size(), "message": message, "lines": done, "money": cloud.player_money(), "box": box}

# One sign-in for every page; a second page asked meanwhile waits for it.
func signed_in() -> bool:
	return await _signed_in()

func _signed_in() -> bool:
	if cloud == null and preload("res://scripts/online/store_demo_cloud.gd").wanted():
		# NEH_STORE_DEMO=1: a pretend wallet, to try the whole flow without the real account.
		cloud = preload("res://scripts/online/store_demo_cloud.gd").new()
		cloud.name = "StoreDemoCloud"
		add_child(cloud)
	if cloud == null:
		cloud = Cloud.new()
		cloud.name = "StoreCloud"
		add_child(cloud)
	while signing_in:
		await get_tree().create_timer(0.2).timeout
	if cloud.is_signed_in():
		return true
	signing_in = true
	var ok: bool = await cloud.connect_cloud()
	signing_in = false
	if ok and cloud.has_signal("chat_message") and not cloud.chat_message.is_connected(_on_chat):
		cloud.chat_message.connect(_on_chat)
	return ok

# The campus chat's live messages, for Baboc's room (game rooms' own chats stay out).
func _on_chat(msg: Dictionary) -> void:
	if str(msg.get("room", "")).begins_with("room#"):
		return
	bridge.send_text(JSON.stringify({"type": "chat_in", "id": str(msg.get("id", "")), "name": str(msg.get("name", "")), "text": str(msg.get("text", "")), "ts": str(msg.get("ts", ""))}))
