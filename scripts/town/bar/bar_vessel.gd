extends RefCounted
# Anything that holds a drink: the cup the customer gets, or the small jug the coffee runs into first.
# It only keeps what went in and in which order; judging it is bar_evaluator.gd.
const Data := preload("res://scripts/town/bar/bar_data.gd")
var kind := "cup"
var capacity := 1.0
var seconds := {}               # liquid -> seconds it was poured for
var amounts := {}               # liquid -> fraction of the cup
var counts := {}                # sugar / lemon / ice -> how many
var log: Array = []             # each ingredient once, in the order it first went in
var stirred := false
var spills := 0
var _over := false             # a pour is still running past the brim (one spill, however long)

func _init(vessel_kind := "cup") -> void:
	kind = vessel_kind

func total() -> float:
	var sum := 0.0
	for key in amounts:
		sum += amounts[key]
	return sum

func is_empty() -> bool:
	return log.is_empty()

func amount(item: String) -> float:
	return amounts.get(item, 0.0)

func count(item: String) -> int:
	return counts.get(item, 0)

func level(item: String) -> String:
	return Data.pour_level(seconds.get(item, 0.0))

# Index of an ingredient in the order things went in, or -1.
func position_of(item: String) -> int:
	return log.find(item)

func _note(item: String) -> void:
	if not log.has(item):
		log.append(item)
	stirred = false

# Pours `secs` seconds of a liquid. Whatever does not fit runs over the brim: it is lost and counts as a
# spill. Returns the fraction that really went in.
func pour(item: String, secs: float) -> float:
	return receive(item, secs, secs * Data.RATE[item])

# Takes a liquid of a known volume (a pour, or what was in the jug).
func receive(item: String, secs: float, volume: float) -> float:
	if volume <= 0.0:
		return 0.0
	var room := maxf(capacity - total(), 0.0)
	var added := minf(volume, room)
	if added < volume - 0.0001:
		if not _over:
			spills += 1
		_over = true
	if added <= 0.0:
		return 0.0
	var share := added / volume
	amounts[item] = amount(item) + added
	seconds[item] = seconds.get(item, 0.0) + secs * share
	_note(item)
	return added

# The pour stopped: the next one that runs over is a new spill.
func end_pour() -> void:
	_over = false

func add_count(item: String, n := 1) -> void:
	counts[item] = count(item) + n
	_note(item)

func stir() -> void:
	if not is_empty():
		stirred = true

# Tips everything liquid into `other` in the order it went in (the jug into the cup). Solids stay put.
func pour_into(other: RefCounted) -> void:
	for item in log:
		if amounts.has(item):
			other.receive(item, seconds[item], amounts[item])
			other.end_pour()
	empty()

func empty() -> void:
	seconds = {}
	amounts = {}
	counts = {}
	log = []
	stirred = false
	spills = 0
	_over = false
