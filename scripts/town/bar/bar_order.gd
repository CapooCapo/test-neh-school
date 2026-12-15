extends RefCounted
# What one customer asked for: a drink from the menu and the changes they want to it (how much milk, how
# much ice, sugar or none). `targets()` is the recipe with those changes applied; the evaluator compares
# the cup to it.
const Data := preload("res://scripts/town/bar/bar_data.gd")
const GREETINGS := ["Cho tôi một ly %s.", "Làm giúp tôi một ly %s nhé.", "Lấy giúp một ly %s.", "Một ly %s nha."]
var drink: Resource
var mods := {}                  # "condensed": level, "ice": key of ICE_COUNTS, "sugar": count
var greeting := 0

static func random(drink_def: Resource, rng: RandomNumberGenerator) -> RefCounted:
	var order: RefCounted = load("res://scripts/town/bar/bar_order.gd").new()
	order.drink = drink_def
	order.greeting = rng.randi_range(0, GREETINGS.size() - 1)
	if drink_def.needs.has("condensed") and rng.randf() < 0.6:
		order.mods["condensed"] = ["little", "lots"][rng.randi_range(0, 1)]
	var ice := rng.randf()
	order.mods["ice"] = "none" if ice < 0.4 else ("normal" if ice < 0.65 else ("less" if ice < 0.82 else "lots"))
	if drink_def.id == "den" and rng.randf() < 0.4:
		order.mods["sugar"] = 0
	return order

func ice_key() -> String:
	return mods.get("ice", "none")

# The recipe with this customer's changes: ingredient -> rule, like BarDrinkDef.needs.
func targets() -> Dictionary:
	var result: Dictionary = drink.needs.duplicate(true)
	if mods.has("condensed") and result.has("condensed"):
		result["condensed"] = {"level": mods["condensed"]}
	if mods.has("sugar"):
		if int(mods["sugar"]) <= 0:
			result.erase("sugar")
		else:
			result["sugar"] = {"count": int(mods["sugar"])}
	var ice: int = Data.ICE_COUNTS[ice_key()]
	if ice > 0:
		result["ice"] = {"count": ice}
	return result

# What the customer says at the counter.
func line() -> String:
	var parts := PackedStringArray([drink.short_name])
	if mods.has("condensed") and mods["condensed"] != "medium":
		parts.append("%s sữa" % Data.LEVEL_NAMES[mods["condensed"]])
	if mods.get("sugar", 1) == 0:
		parts.append("không đường")
	if Data.ICE_NAMES[ice_key()] != "":
		parts.append(Data.ICE_NAMES[ice_key()])
	return GREETINGS[greeting] % ", ".join(parts)

# The same as short lines for the ticket pad.
func ticket_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var t := targets()
	for key in Data.LIQUIDS + Data.COUNTED:
		if not t.has(key):
			continue
		var rule: Dictionary = t[key]
		if rule.has("level"):
			lines.append("%s: %s" % [Data.NAMES[key], Data.LEVEL_NAMES[rule.level]])
		elif rule.has("min"):
			lines.append("%s: tới %d–%d%% ly" % [Data.NAMES[key], int(round(rule["min"] * 100.0)), int(round(rule["max"] * 100.0))])
		else:
			lines.append("%d %s %s" % [rule.count, Data.UNITS[key], Data.NAMES[key]])
	return lines
