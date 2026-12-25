extends SceneTree
# The web store's answers in the game (scripts/online/store_link.gd), with a stand-in cloud shop
# and bridge: no real account, no network.
# godot --headless --path . --script tools/validate_store_link.gd
const StoreLink := preload("res://scripts/online/store_link.gd")
const Deliveries := preload("res://scripts/online/store_deliveries.gd")
var failures := 0
var checks := 0

class FakeBridge extends Node:
	var sent: Array = []
	func send_text(text: String) -> void:
		sent.append(JSON.parse_string(text))

class FakeCloud extends Node:
	var signed := false
	var fail_sign_in := false
	var sign_ins := 0
	var money := 300
	var equipped := "skin-mac-dinh"
	var profile: Dictionary = {"player": {}, "inventory": []}
	func is_signed_in() -> bool:
		return signed
	func connect_cloud() -> bool:
		sign_ins += 1
		await get_tree().process_frame
		signed = not fail_sign_in
		return signed
	func load_shop() -> Array:
		return [{"id": "battery", "kind": "battery", "price": 30},
			{"id": "skin-hoc-tro", "name": "Đồng phục nữ sinh", "desc": "Áo dài", "kind": "skin", "price": 120, "stock": -1},
			{"id": "skin-tham-tu", "name": "Áo nhà điều tra", "kind": "skin", "price": 240, "stock": 3}]
	func owns(item: String) -> bool:
		return profile.inventory.any(func(entry: Dictionary) -> bool: return entry.itemId == item)
	var orders: Array = []
	func buy(item: String, qty: int = 1) -> Dictionary:
		await get_tree().process_frame
		var price: int = {"skin-hoc-tro": 120, "skin-tham-tu": 240, "battery": 30}[item] * qty
		if money < price:
			return {"status": "FAILED", "failReason": "không đủ tiền"}
		money -= price
		profile.inventory.append({"itemId": item, "qty": qty})
		orders.append({"orderId": "o%d" % orders.size(), "itemId": item, "qty": qty, "total": price, "status": "COMPLETED"})
		return {"status": "COMPLETED", "total": price}
	func list_orders() -> Array:
		return orders
	signal chat_message(message: Dictionary)
	var ws_up := true
	func load_chat(_room := "") -> Array:
		return [{"messageKey": "k1", "name": "hocsinh_ab12", "text": "Có ai chơi không?", "ts": "2026-12-25T10:00:00Z"}]
	func send_chat(text: String) -> bool:
		if ws_up:
			chat_message.emit.call_deferred({"type": "chat", "room": "campus", "id": "k2", "name": "hocsinh_test", "text": text, "ts": "2026-12-25T10:01:00Z"})
		return ws_up
	func get_me() -> Dictionary:
		return profile
	func equip_skin(item: String) -> Dictionary:
		if item != "skin-mac-dinh" and not owns(item):
			return {"ok": false, "message": "Chưa có trang phục này."}
		equipped = item
		return {"ok": true}
	func player_equipped_skin() -> String:
		return equipped
	func player_money() -> int:
		return money
	func player_name() -> String:
		return "hocsinh_test"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS / " if ok else "FAIL / ") + label)

func ask(link: Node, bridge: FakeBridge, message: Dictionary) -> Dictionary:
	link.receive(message)
	for i in range(30):
		for reply in bridge.sent:
			if int(reply.get("id", -1)) == int(message.id):
				return reply
		await process_frame
	return {}

func run() -> void:
	# Bought things come as boxes: kept in a file of the test's own, not the player's.
	Deliveries.path = "user://test_store_link_deliveries.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deliveries.path))
	var bridge := FakeBridge.new()
	root.add_child(bridge)
	var link: Node = StoreLink.new()
	link.bridge = bridge
	bridge.add_child(link)
	var cloud := FakeCloud.new()
	link.cloud = cloud
	link.add_child(cloud)
	check(link.handles({"type": "store_buy"}) and not link.handles({"type": "door_bang"}), "Only store_* messages are the store's")
	# Two pages at once: one sign-in.
	link.receive({"type": "store_catalog", "id": 1})
	var first := await ask(link, bridge, {"type": "store_catalog", "id": 2})
	await process_frame
	check(cloud.sign_ins == 1, "Two pages at once sign in once (%d)" % cloud.sign_ins)
	check(first.type == "store_reply" and first.id == 2 and first.ok, "The reply carries the page's id")
	var ids: Array = first.items.map(func(item: Dictionary) -> String: return item.id)
	check(ids == ["skin-mac-dinh", "battery", "skin-hoc-tro", "skin-tham-tu"], "Every item, the free default first: %s" % str(ids))
	check(first.money == 300 and first.equipped == "skin-mac-dinh" and first.name == "hocsinh_test", "Wallet, worn skin and name")
	var bought := await ask(link, bridge, {"type": "store_buy", "id": 3, "itemId": "skin-hoc-tro"})
	check(bought.ok and str(bought.message).contains("Đồng phục nữ sinh") and cloud.money == 180, "Bought: %s" % str(bought.get("message", "")))
	var again := await ask(link, bridge, {"type": "store_buy", "id": 4, "itemId": "skin-hoc-tro"})
	check(not again.ok and cloud.money == 180, "Never bought twice")
	var free := await ask(link, bridge, {"type": "store_buy", "id": 5, "itemId": "skin-mac-dinh"})
	var unknown := await ask(link, bridge, {"type": "store_buy", "id": 6, "itemId": "skin-khong-co"})
	check(not free.ok and not unknown.ok and cloud.money == 180, "The default and unknown skins are not sold")
	var dear := await ask(link, bridge, {"type": "store_buy", "id": 7, "itemId": "skin-tham-tu"})
	check(not dear.ok and str(dear.message).contains("không đủ tiền"), "Too dear: the shop's reason")
	var boxed := await ask(link, bridge, {"type": "store_equip", "id": 20, "itemId": "skin-hoc-tro"})
	check(not boxed.ok and Deliveries.waiting_for("skin-hoc-tro") and cloud.equipped == "skin-mac-dinh", "Bought: in the courier's box, not worn yet")
	Deliveries.take(str(Deliveries.boxes()[0].id))
	var worn := await ask(link, bridge, {"type": "store_equip", "id": 8, "itemId": "skin-hoc-tro"})
	check(worn.ok and cloud.equipped == "skin-hoc-tro", "Owned: worn")
	var not_owned := await ask(link, bridge, {"type": "store_equip", "id": 9, "itemId": "skin-tham-tu"})
	check(not not_owned.ok and cloud.equipped == "skin-hoc-tro", "Not owned: not worn")
	var listed := await ask(link, bridge, {"type": "store_catalog", "id": 10})
	check(listed.owned.has("skin-hoc-tro") and listed.equipped == "skin-hoc-tro" and listed.money == 180, "The list shows what changed")
	# The cart: three lines, one already owned, one too many of; bought one after the other.
	var paid := await ask(link, bridge, {"type": "store_checkout", "id": 12, "lines": [{"itemId": "battery", "qty": 2}, {"itemId": "skin-hoc-tro", "qty": 1}, {"itemId": "battery", "qty": 99}]})
	var oks: Array = paid.lines.map(func(line: Dictionary) -> bool: return line.ok)
	check(oks == [true, false, false] and cloud.money == 120, "Checkout line by line (bought, owned, too dear): %s, %d$ left" % [str(oks), cloud.money])
	check(int(paid.lines[2].qty) == 9 and str(paid.message).begins_with("Đã mua"), "At most 9 of one item: %s" % str(paid.message))
	var counted := await ask(link, bridge, {"type": "store_catalog", "id": 13})
	check(int(counted.counts.get("battery", 0)) == 2, "How many of an item are owned: %s" % str(counted.counts))
	var history := await ask(link, bridge, {"type": "store_orders", "id": 14})
	check(history.ok and history.orders.size() == 2 and history.orders[0].itemId == "skin-hoc-tro", "Recent orders: %d" % history.orders.size())
	var empty := await ask(link, bridge, {"type": "store_checkout", "id": 15, "lines": []})
	check(not empty.ok and str(empty.message).contains("trống"), "An empty cart buys nothing")
	# Baboc's campus room: history, sending, and the live message forwarded to the hub.
	var campus := await ask(link, bridge, {"type": "chat_load", "id": 30})
	check(campus.ok and campus.messages.size() == 1 and campus.messages[0].name == "hocsinh_ab12" and campus.name == "hocsinh_test", "Campus history for Baboc")
	var sent := await ask(link, bridge, {"type": "chat_send", "id": 31, "text": "Chào mọi người"})
	await process_frame
	await process_frame
	var forwarded: Array = bridge.sent.filter(func(m: Dictionary) -> bool: return m.get("type") == "chat_in")
	check(sent.ok and forwarded.size() == 1 and forwarded[0].text == "Chào mọi người", "Sent to the campus; the broadcast goes to Baboc")
	cloud.chat_message.emit({"type": "chat", "room": "room#ABCD", "id": "r1", "name": "x", "text": "phòng riêng", "ts": ""})
	check(bridge.sent.filter(func(m: Dictionary) -> bool: return m.get("type") == "chat_in").size() == 1, "A game room's own chat stays out of Baboc")
	cloud.ws_up = false
	var down := await ask(link, bridge, {"type": "chat_send", "id": 32, "text": "alo"})
	check(not down.ok and str(down.message).contains("chưa nối"), "Campus not connected yet: said so")
	# No cloud: a clear answer, nothing bought.
	cloud.signed = false
	cloud.fail_sign_in = true
	var offline := await ask(link, bridge, {"type": "store_buy", "id": 21, "itemId": "skin-tham-tu"})
	check(not offline.ok and str(offline.message).contains("Chưa kết nối"), "Offline: %s" % str(offline.get("message", "")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Deliveries.path))
	print("%d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
