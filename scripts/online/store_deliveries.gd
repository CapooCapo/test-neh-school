extends RefCounted
# Boxes on their way from the web store (store-nehschool.com) to Peter. The cloud shop hands an
# order over at once; in the game it comes as a box a courier brings (store_delivery.gd), and a skin
# in a box not yet taken cannot be worn (store_link.gd, wardrobe.gd, online_panel.gd).
# A box: {id, at (unix seconds when ordered), lines: [{itemId, name, kind, qty}]}.
const PATH := "user://store_deliveries.cfg"
# How long after the order the courier turns up.
const DELAY := 8.0
static var path := PATH

static func boxes() -> Array:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return []
	var out: Array = file.get_value("store", "boxes", [])
	return out.filter(func(box: Variant) -> bool: return box is Dictionary and box.get("lines") is Array)

static func _write(list: Array) -> void:
	var file := ConfigFile.new()
	file.set_value("store", "boxes", list)
	file.save(path)

# A box for what an order bought; "" if nothing was.
static func add(lines: Array) -> String:
	var kept: Array = []
	for line in lines:
		if line is Dictionary and line.get("ok", true):
			kept.append({"itemId": str(line.get("itemId", "")), "name": str(line.get("name", line.get("itemId", ""))),
				"kind": str(line.get("kind", "")), "qty": int(line.get("qty", 1))})
	if kept.is_empty():
		return ""
	var list := boxes()
	var id := "%d-%d" % [int(Time.get_unix_time_from_system()), randi() % 100000]
	list.append({"id": id, "at": Time.get_unix_time_from_system(), "lines": kept})
	_write(list)
	return id

# The first box whose courier is due, or {}.
static func due(now := -1.0) -> Dictionary:
	var at := Time.get_unix_time_from_system() if now < 0.0 else now
	for box in boxes():
		if at - float(box.get("at", 0.0)) >= DELAY:
			return box
	return {}

static func take(id: String) -> Dictionary:
	var list := boxes()
	for i in range(list.size()):
		if str(list[i].get("id", "")) == id:
			var box: Dictionary = list[i]
			list.remove_at(i)
			_write(list)
			return box
	return {}

# Item ids still in a box (skins among them cannot be worn yet).
static func waiting() -> Array:
	var ids: Array = []
	for box in boxes():
		for line in box.lines:
			if not ids.has(line.itemId):
				ids.append(line.itemId)
	return ids

static func waiting_for(item_id: String) -> bool:
	return waiting().has(item_id)

# "Áo lớp trưởng, Pin ×2"
static func describe(box: Dictionary) -> String:
	var parts: PackedStringArray = []
	for line in box.get("lines", []):
		parts.append(str(line.name) + ("" if int(line.qty) <= 1 else " ×%d" % int(line.qty)))
	return ", ".join(parts)
