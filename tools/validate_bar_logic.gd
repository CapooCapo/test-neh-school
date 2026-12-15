extends SceneTree
# The bartender's rules without any scene: how pours are measured, what a cup holds, how a drink is
# graded against what the customer asked for, and the shift's state machine.
const Data := preload("res://scripts/town/bar/bar_data.gd")
const Vessel := preload("res://scripts/town/bar/bar_vessel.gd")
const Order := preload("res://scripts/town/bar/bar_order.gd")
const Evaluator := preload("res://scripts/town/bar/bar_evaluator.gd")
const Session := preload("res://scripts/town/bar/bar_session.gd")
const SECONDS := {"little": 1.1, "medium": 2.0, "lots": 3.0}
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	_pours()
	_vessel()
	_grading()
	_orders()
	_session()
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

func order_for(id: String, mods := {}) -> RefCounted:
	var order: RefCounted = Order.new()
	order.drink = Data.drink(id)
	order.mods = mods
	return order

# A cup made exactly as the order says, in a sensible order: milk in the cup, coffee through the jug,
# then the rest, then stirred.
func perfect(order: RefCounted) -> RefCounted:
	var cup: RefCounted = Vessel.new("cup")
	var need: Dictionary = order.targets()
	if need.has("condensed"):
		cup.pour("condensed", SECONDS[need.condensed.level])
	if need.has("coffee"):
		var jug: RefCounted = Vessel.new("jug")
		jug.pour("coffee", (need.coffee["min"] + need.coffee["max"]) * 0.5 / Data.RATE.coffee)
		jug.pour_into(cup)
	if need.has("lemon"):
		cup.add_count("lemon", need.lemon.count)
	if need.has("sugar"):
		cup.add_count("sugar", need.sugar.count)
	if need.has("water"):
		cup.pour("water", (need.water["min"] + need.water["max"]) * 0.5 / Data.RATE.water)
	if need.has("ice"):
		cup.add_count("ice", need.ice.count)
	cup.stir()
	return cup

func _pours() -> void:
	print("-- measuring a pour")
	var expect := {0.0: "none", 0.79: "none", 0.8: "little", 1.5: "little", 1.6: "medium", 2.5: "medium", 2.6: "lots", 3.5: "lots", 3.6: "over", 9.0: "over"}
	var ok := true
	for secs in expect:
		if Data.pour_level(secs) != expect[secs]:
			ok = false
			print("   %.2f s gave %s, wanted %s" % [secs, Data.pour_level(secs), expect[secs]])
	check(ok, "the seconds of a pour map to none, little, medium, lots and over")
	check(Data.level_rank("none") < Data.level_rank("little") and Data.level_rank("lots") < Data.level_rank("over"), "levels run in order")
	check(Data.drinks().size() == 3 and Data.drink("sua").display_name == "Cà phê sữa" and Data.drink("nope") == null, "the menu is a table of drink resources")

func _vessel() -> void:
	print("\n-- what a cup holds")
	var cup: RefCounted = Vessel.new("cup")
	check(cup.is_empty() and cup.total() == 0.0, "a new cup is empty")
	cup.pour("coffee", 2.5)
	check(absf(cup.amount("coffee") - 0.5) < 0.001 and cup.level("coffee") == "medium", "2.5 s of coffee fills half the cup")
	cup.stir()
	check(cup.stirred, "stirring a cup that has something in it")
	cup.add_count("sugar")
	check(not cup.stirred and cup.count("sugar") == 1, "anything added afterwards undoes the stirring")
	cup.pour("water", 4.0)
	check(cup.spills == 1 and absf(cup.total() - 1.0) < 0.001, "pouring past the brim spills and the cup stays full")
	var empty_cup: RefCounted = Vessel.new("cup")
	empty_cup.stir()
	check(not empty_cup.stirred, "an empty cup cannot be stirred")
	var jug: RefCounted = Vessel.new("jug")
	jug.pour("coffee", 2.0)
	var target: RefCounted = Vessel.new("cup")
	target.pour("condensed", 2.0)
	jug.pour_into(target)
	check(jug.is_empty() and absf(target.amount("coffee") - 0.4) < 0.001 and target.position_of("condensed") < target.position_of("coffee"), "the jug is tipped into the cup, after what was already in it")
	check(target.spills == 0 and absf(target.seconds["coffee"] - 2.0) < 0.001, "and nothing is lost on the way")
	target.empty()
	check(target.is_empty() and target.amount("coffee") == 0.0 and target.spills == 0, "emptying clears the cup")

func _grading() -> void:
	print("\n-- grading")
	for drink in Data.drinks():
		var order := order_for(drink.id)
		var result: Dictionary = Evaluator.evaluate(order, perfect(order))
		check(result.score == 10 and result.outcome == "perfect" and not result.wrong, "%s made as asked is perfect (%d)" % [drink.display_name, result.score])
	for ice in ["less", "normal", "lots"]:
		var order := order_for("sua", {"ice": ice})
		check(Evaluator.evaluate(order, perfect(order)).score == 10, "a cà phê sữa with %s ice made as asked is perfect" % ice)
	var plain := order_for("den", {"sugar": 0})
	check(Evaluator.evaluate(plain, perfect(plain)).score == 10 and not plain.targets().has("sugar"), "a black coffee without sugar needs none")

	var milk := order_for("sua")
	var wrong_order := Vessel.new("cup")
	var jug := Vessel.new("jug")
	jug.pour("coffee", 2.0)
	jug.pour_into(wrong_order)
	wrong_order.pour("condensed", 2.0)
	wrong_order.stir()
	var late: Dictionary = Evaluator.evaluate(milk, wrong_order)
	check(late.score == 8 and late.outcome == "fine" and late.remark.contains("thứ tự"), "milk after the coffee loses 2 and the customer says why (%d: %s)" % [late.score, late.remark])
	var lazy := perfect(milk)
	lazy.stirred = false
	check(Evaluator.evaluate(milk, lazy).score == 8, "forgetting to stir loses 2")
	var little := order_for("sua", {"condensed": "little"})
	check(Evaluator.evaluate(little, perfect(order_for("sua"))).score == 8, "medium milk when little was asked loses 2")
	var lots := perfect(order_for("sua", {"condensed": "lots"}))
	check(Evaluator.evaluate(little, lots).score == 6, "lots of milk when little was asked loses 4 and is still just fine")
	var over := Vessel.new("cup")
	over.pour("condensed", 3.9)
	var jug2 := Vessel.new("jug")
	jug2.pour("coffee", 2.0)
	jug2.pour_into(over)
	over.stir()
	check(Evaluator.evaluate(order_for("sua", {"condensed": "lots"}), over).score == 8, "milk poured for too long counts as one level too much")

	var thin := Vessel.new("cup")
	thin.pour("condensed", 2.0)
	var weak := Vessel.new("jug")
	weak.pour("coffee", 1.6)
	weak.pour_into(thin)
	thin.stir()
	var thin_result: Dictionary = Evaluator.evaluate(milk, thin)
	check(thin_result.score == 9 and thin_result.remark.contains("ít quá"), "coffee a little short loses 1 (%d: %s)" % [thin_result.score, thin_result.remark])
	var very := Vessel.new("cup")
	very.pour("condensed", 2.0)
	var tiny := Vessel.new("jug")
	tiny.pour("coffee", 1.5)
	tiny.pour_into(very)
	very.stir()
	check(Evaluator.evaluate(milk, very).score == 9, "coffee 0.05 short is still the near band")
	var hardly := Vessel.new("cup")
	hardly.pour("condensed", 2.0)
	var drop := Vessel.new("jug")
	drop.pour("coffee", 0.6)
	drop.pour_into(hardly)
	hardly.stir()
	check(Evaluator.evaluate(milk, hardly).score == 7, "coffee far short loses 3")

	var spilled := perfect(milk)
	spilled.spills = 1
	check(Evaluator.evaluate(milk, spilled).score == 8, "a spill loses 2")
	spilled.spills = 3
	check(Evaluator.evaluate(milk, spilled).score == 6, "spills lose at most 4")

	var extra_ice := perfect(milk)
	extra_ice.add_count("ice", 3)
	extra_ice.stir()
	check(Evaluator.evaluate(milk, extra_ice).score == 8, "ice nobody asked for loses 2")
	var short_ice := order_for("den", {"ice": "lots"})
	var ice_cup := perfect(order_for("den", {"ice": "normal"}))
	check(Evaluator.evaluate(short_ice, ice_cup).score == 8, "two ice cubes short loses 2")

	var lemonade := order_for("chanh")
	var sour := perfect(lemonade)
	sour.add_count("sugar")
	sour.stir()
	check(Evaluator.evaluate(lemonade, sour).score == 9, "one sugar too many loses 1")

	var no_milk := Vessel.new("cup")
	var only := Vessel.new("jug")
	only.pour("coffee", 2.0)
	only.pour_into(no_milk)
	no_milk.stir()
	var wrong: Dictionary = Evaluator.evaluate(milk, no_milk)
	check(wrong.wrong and wrong.score == 0 and wrong.outcome == "fail" and wrong.remark.contains("món"), "a cà phê sữa with no milk is the wrong drink (%s)" % wrong.remark)
	var water_in := perfect(milk)
	water_in.pour("water", 0.2)
	check(Evaluator.evaluate(milk, water_in).wrong, "a liquid that is not in the recipe makes it the wrong drink")
	var no_lemon := Vessel.new("cup")
	no_lemon.pour("water", 2.4)
	no_lemon.add_count("sugar", 2)
	no_lemon.stir()
	check(Evaluator.evaluate(lemonade, no_lemon).wrong, "lemonade without lemon is the wrong drink")
	check(Evaluator.evaluate(milk, Vessel.new("cup")).wrong, "an empty cup is the wrong drink")
	var hint := Vessel.new("cup")
	hint.pour("condensed", 0.5)
	var j := Vessel.new("jug")
	j.pour("coffee", 2.0)
	j.pour_into(hint)
	hint.stir()
	check(Evaluator.evaluate(milk, hint).wrong, "a few drops of milk do not count as milk")
	var many := perfect(lemonade)
	many.spills = 2
	many.stirred = false
	many.add_count("ice", 5)
	var bad: Dictionary = Evaluator.evaluate(lemonade, many)
	check(bad.score == 2 and bad.outcome == "fail" and not bad.wrong, "enough mistakes fail the drink without making it a wrong one (%d)" % bad.score)

func _orders() -> void:
	print("\n-- what customers ask")
	var order := order_for("sua", {"condensed": "little", "ice": "lots"})
	var line: String = order.line()
	check(line.contains("cà phê sữa") and line.contains("ít sữa") and line.contains("nhiều đá"), "the order says the drink and the changes (%s)" % line)
	var black := order_for("den", {"sugar": 0})
	check(black.line().contains("không đường") and not black.line().contains("đá"), "no sugar, no ice (%s)" % black.line())
	check(order_for("chanh").line().contains("nước chanh") and order.ticket_lines().size() == 3, "the ticket lists each thing asked for")
	var a := RandomNumberGenerator.new()
	a.seed = 77
	var b := RandomNumberGenerator.new()
	b.seed = 77
	var same := true
	for _i in range(10):
		same = same and Order.random(Data.drinks()[a.randi() % 3], a).line() == Order.random(Data.drinks()[b.randi() % 3], b).line()
	check(same, "the same seed asks the same things")
	var kinds := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for _i in range(60):
		var o: RefCounted = Order.random(Data.drinks()[rng.randi() % 3], rng)
		kinds[o.line()] = true
		if o.drink.id != "sua" and o.mods.has("condensed"):
			same = false
	check(kinds.size() > 12 and same, "orders vary (%d different lines) and only milk drinks ask about milk" % kinds.size())

func _session() -> void:
	print("\n-- a shift")
	var session: RefCounted = Session.new()
	var states := []
	session.state_changed.connect(func(from, to): states.append(to))
	session.start(3, 12, ["A", "B", "C"])
	check(session.state == Session.State.WAITING and session.orders.size() == 3 and session.customers.size() == 3, "a shift starts with three orders and nobody at the counter")
	check(session.take_order() == null and not session.dump() and session.serve(Vessel.new()).is_empty() and not session.next_customer(), "nothing can be done before a customer arrives")
	check(session.customer_arrives() and session.state == Session.State.ORDERING and not session.customer_arrives(), "a customer arrives once")
	check(session.serve(Vessel.new()).is_empty(), "an order cannot be served before it is heard")
	var heard: RefCounted = session.take_order()
	check(heard == session.current_order() and session.state == Session.State.MAKING, "E hears the order and the making begins")
	session.tick(12.0)
	check(session.dump() and session.dumped == 1 and session.state == Session.State.MAKING, "a cup poured away keeps the same order going")
	var answer: Dictionary = session.serve(perfect(heard))
	check(answer.score == 10 and answer.customer == session.customers[0] and answer.minutes == 5 and session.state == Session.State.RESULT, "serving grades the cup (%s, %d minutes)" % [answer.customer, answer.minutes])
	check(not session.dump() and session.serve(Vessel.new()).is_empty(), "nothing more to do with the answer showing")
	check(session.next_customer() and session.state == Session.State.WAITING and session.index == 1, "then the next customer is on their way")
	for n in range(2):
		session.customer_arrives()
		var o: RefCounted = session.take_order()
		session.tick(3.0)
		session.serve(perfect(o))
		session.next_customer()
	check(session.state == Session.State.DONE and session.results.size() == 3, "after the last answer the shift is done")
	var summary: Dictionary = session.summary()
	check(summary.perfect_all and summary.tip == Data.MAX_TIP * 3 and summary.served == 3 and summary.minutes == 5 + 4 + 4, "every cup perfect earns the tip (%d$)" % summary.tip)
	check(states.size() == 12 and states[0] == Session.State.ORDERING and states.back() == Session.State.DONE, "every change of state is announced (%d)" % states.size())

	var second: RefCounted = Session.new()
	var seen := []
	second.finished.connect(func(s): seen.append(s))
	second.start(3, 12, ["A", "B", "C"])
	second.customer_arrives()
	second.take_order()
	second.serve(perfect(second.current_order()))
	second.next_customer()
	second.customer_arrives()
	var o2: RefCounted = second.take_order()
	var flawed := perfect(o2)
	flawed.stirred = false
	second.serve(flawed)
	second.stop()
	check(seen.size() == 1 and second.state == Session.State.DONE and not second.next_customer(), "stopping early ends the shift and announces it once")
	var early: Dictionary = seen[0]
	check(early.served == 2 and not early.perfect_all and early.tip == 0, "one imperfect cup and there is no tip")
	var none: RefCounted = Session.new()
	none.start(2, 1, [])
	none.stop()
	check(none.summary().tip == 0 and not none.summary().perfect_all and none.summary().served == 0, "a shift with nothing served earns no tip")
	var mixed: RefCounted = Session.new()
	mixed.start(6, 11, ["a", "b", "c"])
	var again: RefCounted = Session.new()
	again.start(6, 11, ["a", "b", "c"])
	check(mixed.kinds.size() == 6 and mixed.kinds == again.kinds, "each customer is takeaway or dine-in, the same for the same seed")
	check(mixed.kinds.has("dine_in") and mixed.kinds.has("takeaway"), "a shift of three or more has both kinds")
	check(mixed.current_kind() == mixed.kinds[0], "the session knows the kind of the current customer")
	var plain: RefCounted = Session.new()
	plain.start(6, 11, ["a", "b", "c"])
	check(plain.orders[3].drink.id == mixed.orders[3].drink.id and plain.customers == mixed.customers, "the kinds do not change the orders or the names")
