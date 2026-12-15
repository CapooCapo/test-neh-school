extends RefCounted
# The bartender's data tables and constants: ingredients, how a pour is measured, the menu.
const Def := preload("res://scripts/town/bar/bar_drink_def.gd")
const LIQUIDS := ["coffee", "water", "condensed"]
const COUNTED := ["sugar", "lemon", "ice"]
const NAMES := {"coffee": "cà phê", "water": "nước", "condensed": "sữa đặc", "sugar": "đường", "lemon": "chanh", "ice": "đá"}
const UNITS := {"sugar": "muỗng", "lemon": "nửa quả", "ice": "viên"}
# How much of the cup one second of pouring fills.
const RATE := {"coffee": 0.20, "water": 0.25, "condensed": 0.06}
# Seconds a pour must reach for each level: below the first bound nothing worth counting went in, then
# little, medium, lots, and past the last bound it is too much. (The brief's ranges are 0.8-1.5, 1.6-2.5
# and 2.6-3.5 s; the gaps between them belong to the lower level.)
const POUR_BOUNDS := [0.8, 1.55, 2.55, 3.55]
const LEVELS := ["little", "medium", "lots"]
const LEVEL_NAMES := {"little": "ít", "medium": "vừa", "lots": "nhiều"}
const ICE_COUNTS := {"none": 0, "less": 2, "normal": 3, "lots": 5}
const ICE_NAMES := {"none": "", "less": "ít đá", "normal": "đá", "lots": "nhiều đá"}
const TOLERANCE := 0.08
const MAX_TIP := 3

# "none", "little", "medium", "lots" or "over" for a pour of this many seconds.
static func pour_level(seconds: float) -> String:
	if seconds < POUR_BOUNDS[0]:
		return "none"
	if seconds < POUR_BOUNDS[1]:
		return "little"
	if seconds < POUR_BOUNDS[2]:
		return "medium"
	if seconds <= POUR_BOUNDS[3]:
		return "lots"
	return "over"

# Position of a level on the little..lots scale; "over" is one past lots, "none" one before little.
static func level_rank(level: String) -> int:
	match level:
		"none":
			return -1
		"over":
			return 3
	return LEVELS.find(level)

static func _def(id: String, name: String, short: String, needs: Dictionary, core: Array, order: Array, steps: String) -> Resource:
	var drink := Def.new()
	drink.id = id
	drink.display_name = name
	drink.short_name = short
	drink.needs = needs
	drink.core = PackedStringArray(core)
	drink.order = order
	drink.steps = steps
	return drink

static func drinks() -> Array:
	return [
		_def("den", "Cà phê đen", "cà phê đen", {"coffee": {"min": 0.50, "max": 0.65}, "sugar": {"count": 1}}, ["coffee"], [],
			"Xay cà phê vào ca, đổ sang ly, 1 muỗng đường, khuấy."),
		_def("sua", "Cà phê sữa", "cà phê sữa", {"condensed": {"level": "medium"}, "coffee": {"min": 0.35, "max": 0.50}}, ["condensed", "coffee"], [["condensed", "coffee"]],
			"Rót sữa đặc vào ly trước, xay cà phê vào ca, đổ sang ly, khuấy."),
		_def("chanh", "Nước chanh", "nước chanh", {"water": {"min": 0.55, "max": 0.70}, "lemon": {"count": 2}, "sugar": {"count": 2}}, ["water", "lemon"], [],
			"Vắt 2 nửa quả chanh, 2 muỗng đường, rót nước, khuấy."),
	]

static func drink(id: String) -> Resource:
	for entry in drinks():
		if entry.id == id:
			return entry
	return null
