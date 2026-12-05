extends RefCounted
# One bartender shift as a state machine: a customer comes to the counter, tells their order, the player
# makes it, hands it over and the customer answers; then the next, until the shift is done.
#
#   WAITING   no one at the counter (the next customer is on their way)
#   ORDERING  a customer stands at the counter; E hears the order
#   MAKING    the order is known, the player is making the drink (dumping it just starts the cup again)
#   RESULT    the customer's answer is showing
#   DONE      everyone has been served
#
# Pay is by the hour (the job); a tip of MAX_TIP per cup is paid only if every cup of the shift was perfect.
# The session knows nothing about the scene: the table feeds it (cup, serve, dump) and reads state and results.
signal state_changed(from_state: int, to_state: int)
signal order_taken(order: RefCounted)
signal served(result: Dictionary)
signal finished(summary: Dictionary)
enum State { WAITING, ORDERING, MAKING, RESULT, DONE }
const DINE_IN_SHARE := 0.45
const Data := preload("res://scripts/town/bar/bar_data.gd")
const Order := preload("res://scripts/town/bar/bar_order.gd")
const Vessel := preload("res://scripts/town/bar/bar_vessel.gd")
const Evaluator := preload("res://scripts/town/bar/bar_evaluator.gd")
var state := State.WAITING
var orders: Array = []
var customers: Array = []
var kinds: Array = []           # "takeaway" (at the counter) or "dine_in" (seated; the player takes the order there and carries the drink out)
var results: Array = []
var index := 0
var dumped := 0
var elapsed := 0.0              # seconds spent on the current drink
var seconds_total := 0.0

func start(count: int, seed_value: int, customer_names: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var menu := Data.drinks()
	orders = []
	customers = []
	results = []
	index = 0
	dumped = 0
	elapsed = 0.0
	seconds_total = 0.0
	var names := customer_names.duplicate()
	for i in range(names.size() - 1, 0, -1):
		names.insert(rng.randi_range(0, i), names.pop_at(i))
	for n in range(count):
		orders.append(Order.random(menu[rng.randi_range(0, menu.size() - 1)], rng))
		customers.append(names[n % names.size()] if not names.is_empty() else "Khách")
	# Kinds come from their own stream so the orders above stay the same whatever the mix.
	var mix := RandomNumberGenerator.new()
	mix.seed = seed_value + 77
	kinds = []
	for n in range(count):
		kinds.append("dine_in" if mix.randf() < DINE_IN_SHARE else "takeaway")
	if count >= 3:
		if not kinds.has("dine_in"):
			kinds[1] = "dine_in"
		if not kinds.has("takeaway"):
			kinds[0] = "takeaway"
	_to(State.WAITING)

func _to(next: int) -> void:
	var from := state
	state = next
	if from != next:
		state_changed.emit(from, next)

func current_order() -> RefCounted:
	return orders[index] if index < orders.size() else null

func current_kind() -> String:
	return kinds[index] if index < kinds.size() else "takeaway"

func current_customer() -> String:
	return customers[index] if index < customers.size() else ""

# The next customer reaches the counter. Only from WAITING.
func customer_arrives() -> bool:
	if state != State.WAITING or index >= orders.size():
		return false
	_to(State.ORDERING)
	return true

# E at a waiting customer: they say what they want and the drink can be made.
func take_order() -> RefCounted:
	if state != State.ORDERING:
		return null
	elapsed = 0.0
	_to(State.MAKING)
	order_taken.emit(current_order())
	return current_order()

func tick(delta: float) -> void:
	if state == State.MAKING:
		elapsed += delta

func new_cup() -> RefCounted:
	return Vessel.new("cup")

# The player hands the cup over. Judged at once; the answer shows until next_customer().
func serve(cup: RefCounted) -> Dictionary:
	if state != State.MAKING:
		return {}
	var graded: Dictionary = Evaluator.evaluate(current_order(), cup)
	graded["customer"] = current_customer()
	graded["drink"] = current_order().drink.display_name
	graded["kind"] = current_kind()
	graded["seconds"] = elapsed
	graded["minutes"] = 4 + int(elapsed / 10.0)
	seconds_total += elapsed
	results.append(graded)
	_to(State.RESULT)
	served.emit(graded)
	return graded

# A cup poured away; the same order carries on with a fresh cup (the time already spent still counts).
func dump() -> bool:
	if state != State.MAKING:
		return false
	dumped += 1
	return true

# After the answer: the next customer comes, or the shift ends.
func next_customer() -> bool:
	if state != State.RESULT:
		return false
	index += 1
	if index >= orders.size():
		_to(State.DONE)
		finished.emit(summary())
	else:
		_to(State.WAITING)
	return true

# Ends the shift early (the player stops): what was served so far is paid.
func stop() -> void:
	if state != State.DONE:
		_to(State.DONE)
		finished.emit(summary())

func all_perfect() -> bool:
	if results.is_empty():
		return false
	for result in results:
		if result.outcome != "perfect":
			return false
	return true

func average_score() -> float:
	if results.is_empty():
		return 0.0
	var total := 0
	for result in results:
		total += result.score
	return float(total) / results.size()

# Hours are paid by the job from `minutes`; the tip is this session's own.
func summary() -> Dictionary:
	var minutes := 0
	for result in results:
		minutes += result.minutes
	return {
		"served": results.size(),
		"minutes": minutes,
		"average": average_score(),
		"perfect_all": all_perfect(),
		"tip": Data.MAX_TIP * results.size() if all_perfect() else 0,
		"dumped": dumped,
		"results": results,
	}
