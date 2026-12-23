extends SceneTree
# The bartender job: the table and its hands, a shift's HUD and pay, and getting the job through Culi24h.
# (How a cup is judged is tools/validate_bar_logic.gd.) The real save holds the player's money and job
# record, so this puts it back as it found it.
const Gear := preload("res://scripts/night_gear.gd")
const Service := preload("res://scripts/town/bar_service.gd")
const Counter := preload("res://scripts/town/bar_counter.gd")
const Data := preload("res://scripts/town/bar/bar_data.gd")
const Order := preload("res://scripts/town/bar/bar_order.gd")
const Session := preload("res://scripts/town/bar/bar_session.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	await _table()
	await _drinks()
	await _clipboard()
	await _dine_in()
	await _shift()
	await _job()
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

# ---- helpers --------------------------------------------------------------------------------

func new_table(ui: Control) -> Node3D:
	var table: Node3D = Counter.new()
	root.add_child(table)
	table.build(ui)
	table.instant = true
	table.real_mouse = false
	table.set_process(false)
	table.position = Vector3(10.0, 1.0, 5.0)
	table.rotation.y = 0.7
	return table

# The next customer arrives and is made to want `id` with `mods`; the order is heard.
func order_up(table: Node3D, id: String, mods := {"ice": "none"}) -> void:
	table.step(Counter.ARRIVE_DELAY + 0.1)
	var order: RefCounted = Order.new()
	order.drink = Data.drink(id)
	order.mods = mods
	table.session.orders[table.session.index] = order
	if table.dine_in():
		table.leave_counter()
		table.do_seat_action()
		table.resume(Transform3D.IDENTITY)
	else:
		if table.away:
			table.resume(Transform3D.IDENTITY)
		table.press("customer")

# Holds the pointer down for `seconds` on whatever is under it now (the machine, or the glass with a tin).
func hold(table: Node3D, key: String, seconds: float) -> void:
	table.press(key)
	var left := seconds
	while left > 0.0001:
		var slice := minf(0.1, left)
		table.step(slice)
		left -= slice
	table.release()

func pour(table: Node3D, tool: String, seconds: float) -> void:
	table.press(tool)
	hold(table, "cup", seconds)
	table.press("table")

func stir(table: Node3D) -> void:
	table.press("stir")
	table.press("cup")

func serve(table: Node3D) -> Dictionary:
	var before: int = table.session.results.size()
	if table.dine_in():
		# The last stir already took the glass out; otherwise Q (step_out) does.
		if not table.carrying:
			table.step_out()
		table.do_seat_action()
		return table.session.results[-1] if table.session.results.size() > before else {}
	table.press("cup")
	table.press("customer")
	return table.session.results[-1] if table.session.results.size() > before else {}

func next_one(table: Node3D) -> void:
	table.step(Counter.ANSWER_DELAY + 0.1)

# A perfect cà phê sữa: condensed first, coffee through the jug, stirred.
func make_sua(table: Node3D) -> void:
	pour(table, "tin", 2.0)
	table.press("jug")
	table.press("spout")
	hold(table, "machine", 2.0)
	table.press("jug")
	table.press("cup")
	stir(table)

# A perfect nước chanh: two lemons, two sugars, the pitcher, stirred.
func make_chanh(table: Node3D) -> void:
	for _n in range(2):
		table.press("lemon")
		table.press("cup")
	for _n in range(2):
		table.press("sugar")
		table.press("cup")
	pour(table, "pitcher", 2.4)
	stir(table)

# ---- the table ------------------------------------------------------------------------------

func _table() -> void:
	print("-- the table")
	var ui := Control.new()
	root.add_child(ui)
	var table := new_table(ui)
	var hints := []
	table.hint_changed.connect(func(text): hints.append(text))
	table.begin_shift(2, 7, Transform3D.IDENTITY, 0.0)
	await process_frame
	await process_frame
	check(table.active and table.camera.current and table.session.state == Session.State.WAITING, "a shift starts with the camera over the table and no one at the counter")
	check(hints.size() > 0 and hints[-1].contains("sắp tới"), "the hint says a customer is coming: %s" % hints[-1])
	table.camera.transform = table.rest_camera()
	table.press("cup")
	check(table.held == "", "nothing can be picked before the order is known")
	table.step(Counter.ARRIVE_DELAY + 0.1)
	check(table.session.state == Session.State.ORDERING and table.customer != null and table.customer_in, "after a moment a customer stands at the counter")
	check(table.customer.position.is_equal_approx(Counter.CUSTOMER_POS), "on the far side of the table")
	var line := []
	table.customer_spoke.connect(func(who, text): line.append([who, text]))
	table.press("cup")
	check(table.held == "" and table.session.state == Session.State.ORDERING, "still nothing can be picked before the order is heard")
	table.press("customer")
	check(table.session.state == Session.State.MAKING and line.size() == 1 and line[0][1] != "", "a click on the customer hears the order: %s" % line[0][1])
	var spots: Dictionary = table.targets()
	for key in ["machine", "bin", "clip", "sugar", "lemon", "ice", "customer", "cup", "jug", "tin", "pitcher", "stir"]:
		check(spots.has(key), "%s is a target" % key)
		var got: String = table.pick_at(table.screen_point(key))
		check(got == key, "a click on the %s picks it (got %s)" % [Counter.NAMES[key], got])
	check(not spots.has("spout"), "the spot under the spout is only a target while a vessel is in hand")
	table.press("jug")
	check(table.held == "jug" and table.targets().has("spout") and table.pick_at(table.screen_point("spout")) == "spout", "holding a vessel makes the spot under the spout a target")
	table.press("table")
	check(table.held == "" and table.jug_at == "home", "a click on empty table puts the jug back")
	check(table.pick_at(Vector2(2.0, 2.0)) == "", "a click on empty space picks nothing")
	table.press("tin")
	table.leave_counter()
	check(table.away and not table.active and table.held == "" and table.session.state == Session.State.MAKING, "the player can leave the counter at any time; what was in hand is put back")
	table.resume(Transform3D.IDENTITY)
	check(not table.away and table.active, "and step back in")
	table.end(null)
	check(not table.active and table.session == null and table.customer == null, "ending the shift clears the table")
	# A shift that starts with the player free: customers come first.
	var back := Camera3D.new()
	root.add_child(back)
	back.make_current()
	var arrivals := []
	table.customer_arrived.connect(func(seated): arrivals.append(seated))
	table.begin_shift(2, 7, Transform3D.IDENTITY, 0.0, back, true)
	await process_frame
	check(table.session != null and table.away and not table.active and back.current, "a shift can start with the player free and their own camera on")
	check(hints[-1].contains("Khách sắp tới"), "the hint says customers are coming: %s" % hints[-1])
	table.step(Counter.ARRIVE_DELAY + 0.1)
	check(arrivals == [false] and table.customer_in and hints[-1].contains("vào quầy"), "a customer arrives and the player is told to step in: %s" % hints[-1])
	table.press("customer")
	check(table.session.state == Session.State.ORDERING, "nothing at the counter answers while the player is away")
	table.resume(Transform3D.IDENTITY)
	table.press("customer")
	check(table.active and table.camera.current and table.session.state == Session.State.MAKING, "stepping in, the player hears the order")
	table.end(back)
	back.queue_free()
	table.queue_free()
	ui.queue_free()

# ---- making drinks --------------------------------------------------------------------------

func _drinks() -> void:
	print("\n-- the drinks")
	var ui := Control.new()
	root.add_child(ui)
	var table := new_table(ui)
	table.begin_shift(6, 3, Transform3D.IDENTITY, 0.0)
	await process_frame
	# Cà phê sữa, the whole road.
	order_up(table, "sua")
	table.press("tin")
	check(table.held == "tin", "the tin is picked up")
	hold(table, "cup", 2.0)
	check(table.cup.level("condensed") == "medium" and table.cup.log == ["condensed"], "holding the mouse on the glass pours condensed milk by seconds (%s)" % table.cup.level("condensed"))
	check(table.held == "tin" and not table.pouring, "letting go stops the pour and the tin stays in hand")
	table.press("table")
	table.press("machine")
	table.step(0.5)
	check(table.cup.amount("coffee") == 0.0 and table.jug.is_empty(), "the machine needs something under its spout")
	table.release()
	table.press("jug")
	table.press("spout")
	check(table.jug_at == "spout" and table.held == "", "the jug stands under the spout")
	hold(table, "machine", 2.0)
	check(absf(table.jug.amount("coffee") - 0.4) < 0.01 and table.cup.amount("coffee") == 0.0, "holding the machine runs coffee into the jug only (%.2f)" % table.jug.amount("coffee"))
	table.press("jug")
	check(table.jug_at == "hand", "the jug is lifted")
	table.press("cup")
	check(absf(table.cup.amount("coffee") - 0.4) < 0.01 and table.jug.is_empty() and table.jug_at == "home", "the jug is tipped into the glass and goes home empty")
	check(not table.cup.stirred and table.cup.position_of("condensed") < table.cup.position_of("coffee"), "the glass is not stirred yet, milk went in before coffee")
	stir(table)
	check(table.cup.stirred, "the spoon stirs it")
	var result := serve(table)
	check(not result.is_empty() and result.score == 10 and result.outcome == "perfect", "handing it over: a perfect 10 (%s)" % [result.get("issues", [])])
	check(table.session.state == Session.State.RESULT and table.cup_at == "gone", "the customer answers and the glass has left the table")
	next_one(table)
	check(table.session.state == Session.State.WAITING and table.cup_at == "home" and table.cup.is_empty(), "then the next customer is awaited with a fresh glass")

	# Wrong recipe, poured away.
	order_up(table, "den")
	table.press("tin")
	hold(table, "cup", 1.0)
	table.press("table")
	table.press("cup")
	table.press("bin")
	check(table.cup.is_empty() and table.cup_at == "home" and table.session.dumped == 1, "a wrong recipe is poured into the bin")
	check(table.session.state == Session.State.MAKING and table.session.results.size() == 1, "and the same order carries on with a clean glass")

	# Coffee straight into the glass under the spout, with sugar.
	table.press("cup")
	table.press("spout")
	check(table.cup_at == "spout", "the glass stands under the spout")
	hold(table, "machine", 2.8)
	check(absf(table.cup.amount("coffee") - 0.56) < 0.01, "coffee runs into the glass (%.2f)" % table.cup.amount("coffee"))
	table.press("sugar")
	check(table.held == "sugar" and table.temp != null, "a spoon of sugar is taken")
	table.press("cup")
	check(table.cup.count("sugar") == 1 and table.held == "", "and goes into the glass")
	stir(table)
	result = serve(table)
	check(result.score == 10, "a cà phê đen with one sugar is a 10 (%d)" % result.score)
	next_one(table)

	# Overflow.
	order_up(table, "sua")
	table.press("tin")
	hold(table, "cup", 20.0)
	check(table.cup.spills == 1 and absf(table.cup.total() - 1.0) < 0.001, "pouring past the brim spills once and fills no more")
	table.press("table")
	table.press("cup")
	table.press("bin")
	check(table.cup.is_empty() and table.cup.spills == 0, "after the bin the glass is new again")
	var failed := serve(table)
	check(failed.wrong and failed.score == 0 and failed.outcome == "fail", "an empty glass is the wrong drink and gets nothing")
	next_one(table)

	# Lemonade: solids, the pitcher.
	order_up(table, "chanh")
	make_chanh(table)
	check(table.cup.count("lemon") == 2 and table.cup.count("sugar") == 2 and absf(table.cup.amount("water") - 0.6) < 0.01, "two lemons, two sugars and the pitcher fill the glass")
	check(table.plays.mix >= 5, "the mixing sound plays for sugar, lemon and the spoon (%d)" % table.plays.mix)
	result = serve(table)
	check(result.score == 10, "a nước chanh as written is a 10 (%d)" % result.score)
	next_one(table)

	# Ice for a customer who asks for it; a cube per click.
	order_up(table, "sua", {"ice": "normal"})
	make_sua(table)
	for _n in range(3):
		table.press("ice")
		table.press("cup")
	check(table.cup.count("ice") == 3 and table.plays.ice == 3, "ice goes in a cube at a time and clinks")
	stir(table)
	result = serve(table)
	check(result.score == 10, "with the three cubes asked for it is a 10 (%d: %s)" % [result.score, result.issues])
	next_one(table)

	# One hand: nothing else can be taken while a tool is in hand.
	order_up(table, "chanh")
	table.press("tin")
	table.press("pitcher")
	check(table.held == "" and table.jug_at == "home", "with a tin in hand a click on another prop puts the tin back instead")
	table.press("cup")
	table.press("spout")
	table.press("jug")
	table.press("spout")
	check(table.held == "jug" and table.cup_at == "spout", "a second vessel cannot take the spot under the spout")
	table.press("table")
	table.end(null)
	table.queue_free()
	ui.queue_free()

# ---- the clipboard --------------------------------------------------------------------------

func _clipboard() -> void:
	print("\n-- the clipboard")
	var ui := Control.new()
	root.add_child(ui)
	var table := new_table(ui)
	var seen := []
	table.reading_changed.connect(func(on): seen.append(on))
	table.begin_shift(2, 3, Transform3D.IDENTITY, 0.0)
	await process_frame
	table.step(Counter.ARRIVE_DELAY + 0.1)
	table.press("clip")
	await process_frame
	check(table.reading and seen == [true] and table._card != null and table._card.get_parent() == ui, "a click on the clipboard zooms in and shows its card")
	var text := ""
	for line in table.recipe_card():
		text += line[0] + "\n"
	for drink in Data.drinks():
		check(text.contains(drink.display_name) and text.contains(drink.steps), "the card has the recipe for %s" % drink.display_name)
	check(text.contains("0,8–1,5") and text.contains("1,6–2,5") and text.contains("2,6–3,5"), "and the seconds for little, medium and lots of milk")
	table.press("tin")
	check(table.held == "", "nothing is picked up while reading")
	table.close_clipboard()
	await process_frame
	check(not table.reading and seen == [true, false] and table._card == null and table.active, "closing puts the paper down and the shift goes on")
	table.end(null)
	table.queue_free()
	ui.queue_free()

# ---- dine-in customers ----------------------------------------------------------------------

func _dine_in() -> void:
	print("\n-- dine-in customers")
	var ui := Control.new()
	root.add_child(ui)
	var table := new_table(ui)
	var seat := Node3D.new()
	root.add_child(seat)
	seat.position = Vector3(16.0, 1.0, 9.0)
	var spawned := []
	table.dining = {"seat": func(look: String) -> Node3D:
		var person: Node3D = preload("res://scripts/town/town_person.gd").new()
		person.look = look
		person.motion = "sit"
		root.add_child(person)
		person.position = seat.position
		spawned.append(person)
		return person, "spot": seat.position}
	var left := []
	table.left_counter.connect(func(): left.append(true))
	var lines := []
	table.customer_spoke.connect(func(who, text): lines.append(text))
	var back := Camera3D.new()
	root.add_child(back)
	table.begin_shift(3, 21, Transform3D.IDENTITY, 0.0, back)
	await process_frame
	table.session.kinds = ["dine_in", "takeaway", "dine_in"]
	check(table.dine_in() and table.session.current_kind() == "dine_in", "the first customer sits at the café's table")
	table.step(Counter.ARRIVE_DELAY + 0.1)
	check(table.session.state == Session.State.ORDERING and spawned.size() == 1 and table.customer == spawned[0] and not table.customer_in, "they sit down instead of coming to the counter")
	check(not table.targets().has("customer") and table.targets().has("tray"), "the counter has the tray for them and no one to click on")
	table.press("customer")
	check(table.session.state == Session.State.ORDERING, "clicking at the counter does not take their order")
	table.hear_order()
	check(table.session.state == Session.State.ORDERING and lines.is_empty(), "nor does E at the counter")
	check(table.seat_action() == "order", "the seated customer offers to give their order")
	table.leave_counter()
	check(table.away and not table.active and left.size() == 1 and back.current, "the player leaves the counter: their own camera is back")
	table.press("tin")
	check(table.held == "", "nothing at the table can be picked while away")
	check(table.session.state == Session.State.ORDERING, "the shift waits for the order")
	table.do_seat_action()
	check(table.session.state == Session.State.MAKING and lines.size() == 1, "E at the customer takes the order: %s" % lines[0])
	check(table.seat_action() == "", "with nothing to carry yet there is nothing to do at the seat")
	table.resume(Transform3D.IDENTITY)
	check(not table.away and table.active and table.camera.current, "back at the counter the player has the table again")
	var order: RefCounted = Order.new()
	order.drink = Data.drink("chanh")
	order.mods = {"ice": "none"}
	table.session.orders[0] = order
	make_chanh(table)
	check(table.carrying and table.away and table.cup_at == "carrying" and not table.cup.is_empty(), "the last stir finishes the drink: the player leaves the counter with the glass")
	check(table.items["cup"].node.get_parent() == back, "and shows in front of the player's view")
	check(table.seat_action() == "serve", "the seated customer waits for it")
	# Changing their mind: back to the counter puts the glass down again.
	table.resume(Transform3D.IDENTITY)
	check(not table.carrying and table.cup_at == "home" and table.items["cup"].node.get_parent() == table and not table.cup.is_empty(), "returning to the counter puts the glass back on the table with its drink")
	check(table.ready_to_carry() and table._last_hint.contains("Q: mang ly ra bàn khách"), "the hint says Q takes the glass out: %s" % table._last_hint)
	table.press("cup")
	check(table.held == "cup", "the glass is in hand")
	table.press("customer")
	check(table.session.state == Session.State.MAKING, "a dine-in customer cannot be served over the counter")
	table.step_out()
	check(table.carrying and table.away and table.held == "" and table.items["cup"].node.get_parent() == back, "Q leaves the counter with the glass, even from the hand")
	var served := []
	table.answered.connect(func(result): served.append(result))
	table.do_seat_action()
	check(served.size() == 1 and served[0].score == 10 and served[0].kind == "dine_in", "E at the customer hands it over and they judge it: %d/10" % served[0].score)
	check(table.cup_at == "gone" and not table.carrying and table.items["cup"].node.get_parent() == table, "the glass has left the player's hand")
	check(table.away and table.session.state == Session.State.RESULT, "the player is still outside while the customer answers")
	next_one(table)
	check(table.session.state == Session.State.WAITING and table.customer == null, "then the seat is empty and the next customer is awaited")
	table.resume(Transform3D.IDENTITY)
	table.step(Counter.ARRIVE_DELAY + 0.1)
	check(table.session.state == Session.State.ORDERING and not table.dine_in() and table.customer_in and table.targets().has("customer") and not table.targets().has("tray"), "a takeaway customer stands at the counter, with no tray")
	table.end(back)
	check(not table.away and table.session == null and back.current, "ending gives the player their camera")
	table.queue_free()
	seat.queue_free()
	back.queue_free()
	ui.queue_free()

# ---- a shift on the HUD ---------------------------------------------------------------------

func _shift() -> void:
	print("\n-- a shift")
	var ui := Control.new()
	root.add_child(ui)
	var service: Control = Service.new()
	ui.add_child(service)
	service.build()
	var table := new_table(ui)
	service.bind(table, 15)
	var summaries := []
	table.shift_over.connect(func(summary): summaries.append(summary))
	table.begin_shift(2, 5, Transform3D.IDENTITY, 0.0)
	await process_frame
	service._process(0.0)
	check(not service.title_label.visible and not service.ticket.visible, "no title and no ticket before the order")
	order_up(table, "chanh")
	check(service.ticket.visible and service.ticket_line.text.contains("nước chanh") and service.ticket_name.text != "", "the ticket shows who is asking and what they said (%s)" % service.ticket_line.text)
	make_chanh(table)
	var first := serve(table)
	check(service.feedback.text.contains("10/10") and service.feedback.text.contains(first.customer), "the customer's answer shows: %s" % service.feedback.text)
	next_one(table)
	service._process(0.0)
	check(not service.head.visible and service.hint_label.visible and service.hint_label.text.contains("Q"), "at the counter no buttons show, only the hint (with Q to leave)")
	table.leave_counter()
	service._process(0.0)
	check(not service.head.visible and not service.hint_label.visible, "away from the counter they are hidden: the player sees the customers")
	table.resume(Transform3D.IDENTITY)
	service._process(0.0)
	order_up(table, "den", {"ice": "none"})
	var bad := serve(table)
	check(bad.outcome == "fail" and service.feedback.text.contains("Sai món"), "an empty glass is the wrong drink (%s)" % service.feedback.text)
	next_one(table)
	check(table.session.state == Session.State.DONE and summaries.size() == 1 and service.summary_up, "after the last customer the board is up")
	var summary: Dictionary = summaries[0]
	check(summary.served == 2 and not summary.perfect_all and summary.tip == 0, "one failed cup means no tip")
	var all_text := ""
	for child in service.summary_box.get_children():
		if child is Label:
			all_text += child.text + "\n"
	check(all_text.contains("Lương giờ") and all_text.contains("không có") and all_text.contains("10/10"), "the board shows the hourly pay and why there is no tip")
	var got := []
	service.finished.connect(func(data): got.append(data))
	service.finished.emit(summary)
	check(got.size() == 1 and got[0].minutes >= 8, "the shift reports its minutes (%d)" % got[0].minutes)
	table.end(null)
	table.queue_free()
	service.queue_free()

	# A flawless shift earns the tip; stopping early pays what was served.
	var table2 := new_table(ui)
	var done := []
	table2.shift_over.connect(func(data): done.append(data))
	table2.begin_shift(2, 9, Transform3D.IDENTITY, 0.0)
	await process_frame
	for _n in range(2):
		order_up(table2, "sua")
		make_sua(table2)
		serve(table2)
		next_one(table2)
	check(done.size() == 1 and done[0].perfect_all and done[0].tip == 2 * Data.MAX_TIP, "every cup a 10: the tip is %d$ a cup (%d)" % [Data.MAX_TIP, done[0].tip])
	table2.end(null)
	table2.begin_shift(4, 9, Transform3D.IDENTITY, 0.0)
	order_up(table2, "sua")
	make_sua(table2)
	serve(table2)
	table2.stop_shift()
	check(done.size() == 2 and done[1].served == 1 and done[1].tip == Data.MAX_TIP, "stopping early pays what was served (%d cup)" % done[1].served)
	table2.end(null)
	table2.queue_free()
	ui.queue_free()

# ---- the job --------------------------------------------------------------------------------

func perfect_round(bar: Node) -> void:
	var table: Node3D = bar.counter
	order_up(table, "chanh")
	make_chanh(table)
	serve(table)
	next_one(table)

func _job() -> void:
	print("\n-- the job")
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	await process_frame
	var story: Node = town.story
	var bar: Node = town.bar
	var phone: Control = town.phone
	var culi: Control = phone.extras["culi"]
	var saved: Dictionary = story.gear.duplicate(true)
	for key in ["bar_applied", "bar_hired"]:
		story.gear[key] = false
	story.gear.bar_appt = -1
	story.gear.bar_shifts = 0
	story.gear.bar_earned = 0
	story.gear.bar_best = 0
	story.gear.town_day = 1
	story.gear.bar_called = []
	story.gear.bar_call_until = -1
	story.gear.bar_call_size = 0
	story.gear.money = 100
	town.minutes = 9 * 60
	bar._chat = ""
	bar._chatted = false
	culi.set_step("bar", 0)
	await process_frame
	check(culi.job_data("bar").company == "Cà Phê Bến Sông", "Culi24h lists the café's job")
	check(not town.interactions.has(bar._entry) and not bar.wants_goal(), "before applying the owner only makes small talk")
	bar.use_counter()
	check(not bar.active() and town.hud.hint.text.contains("Culi24h"), "before being hired E at the table only says whose it is")
	check(town.interactions.has(bar._board_entry) and town.interactions.has(bar._clip_entry), "the menu board and the clipboard can be read by anyone")
	bar.read_menu()
	check(bar.menu_card != null and not town.player.enabled and bar.at_table() and bar.menu_card.get_child(0).get_child_count() >= 5, "E at the board opens the menu")
	var menu := ""
	for child in bar.menu_card.get_child(0).get_children():
		if child is Label:
			menu += child.text + "\n"
	for drink in Data.drinks():
		check(menu.contains(drink.display_name), "the menu lists %s" % drink.display_name)
	bar.close_menu()
	check(bar.menu_card == null and town.player.enabled and not bar.at_table(), "and closing it gives the player back")
	bar.read_clipboard()
	await process_frame
	check(bar.counter.reading and not town.player.enabled and bar.at_table() and bar.counter.camera.current, "E at the clipboard moves the camera over the paper")
	bar.counter.close_clipboard()
	await process_frame
	check(not bar.counter.reading and town.player.enabled and not bar.at_table() and town.player.camera.current, "closing it gives the player and their camera back")

	town.toggle_phone()
	await create_timer(1.2).timeout
	phone.open_app("culi")
	await create_timer(0.5).timeout
	culi.set_tab("listings")
	await process_frame
	check(culi.apply_buttons.has("bar") and not culi.apply_buttons.bar.disabled, "the job can be applied for")
	culi.apply_buttons.bar.pressed.emit()
	check(story.gear.bar_applied and culi.step_of("bar") == 1 and culi.step_of("ship") != 1, "applying moves only this application")
	await create_timer(bar.REPLY_DELAY + 0.4).timeout
	check(bar._chat == "screen" and phone.threads[bar.THREAD].log.size() == 1, "the owner asks if the player has made coffee before")
	phone.reply_chosen.emit(1)
	await create_timer(bar.REPLY_DELAY + 0.4).timeout
	var first: int = bar._proposed
	check(bar._chat == "slot" and first > town.minutes and first % 30 == 0, "he proposes a time (%s)" % bar._clock(first))
	check(phone.threads[bar.THREAD].log[-1].text.contains("Chưa cũng không sao"), "and answers the player's inexperience kindly")
	phone.reply_chosen.emit(1)
	await create_timer(bar.REPLY_DELAY + 0.4).timeout
	check(bar._proposed == first + 60, "asking for another time moves it an hour later (%s)" % bar._clock(bar._proposed))
	var booked: int = bar._proposed
	phone.reply_chosen.emit(0)
	check(story.gear.bar_appt == booked and culi.step_of("bar") == 3, "agreeing books the interview")
	check(bar.wants_goal() and bar.objective().text.contains("Phỏng vấn"), "the quest line says where and when")
	await create_timer(bar.REPLY_DELAY + 0.4).timeout
	town.toggle_phone()
	await create_timer(0.8).timeout
	check(town.quest_lines().any(func(line): return line.id == "bar") and town.tracked == "bar", "the café joins the quest lines and is followed at once")
	await create_timer(0.7).timeout
	check(town.hud.goal.text.contains("Pha chế") and town.guide.active() and town.guide.label == bar.SHORT, "the goal line and the phone lead to the café")
	check(town.interactions.has(bar._entry) and bar._entry.label.contains("Phỏng vấn"), "the owner's spot now offers the interview")

	print("\n-- walkers go round the counter")
	var life: Node = town.life
	check(life.obstacles.size() >= 4, "the counter, its board and the places to stand are obstacles (%d)" % life.obstacles.size())
	var worst := INF
	var tested := 0
	for walker in life.walkers:
		var road: Dictionary = walker.road
		var start: float = walker.at
		var t := 3.0
		while t < road.path.size() - 4.0:
			walker.at = t
			life._place(walker, 0.0)
			var here := Vector2(walker.body.global_position.x, walker.body.global_position.z)
			for block in life.obstacles:
				if here.distance_to(block.at) < block.radius + 2.0:
					tested += 1
					worst = minf(worst, here.distance_to(block.at) - block.radius)
			t += 0.05
		walker.at = start
		life._place(walker, 0.0)
	var traffic: Node = town.traffic
	for entry in traffic.walkers:
		var keep: float = entry.at
		var road: Dictionary = entry.road
		var t := 0.0
		while t < road.path.size() - 2.0:
			entry.at = t
			entry.from = 0
			entry.to = road.path.size()
			traffic._stroll(entry, Vector2(entry.road.path[int(t)]), 0.0)
			var here := Vector2(entry.person.global_position.x, entry.person.global_position.z)
			for block in life.obstacles:
				if here.distance_to(block.at) < block.radius + 2.0:
					tested += 1
					worst = minf(worst, here.distance_to(block.at) - block.radius)
			t += 0.05
		entry.at = keep
	check(tested > 0, "walkers pass the counter (%d samples)" % tested)
	check(worst >= life.CLEARANCE * 0.9, "and none walks through it (closest %.2f m from an edge)" % worst)

	print("\n-- interview and shift")
	bar.talk()
	check(story.view.speech.text.contains("tới sớm"), "arriving early he asks the player to wait")
	bar._wait_for_appointment()
	check(town.minutes == booked, "waiting moves the clock to the agreed time")
	check(story.view.speech.text.contains("đúng giờ") and story.view.speech.text.contains("10"), "then the interview starts and mentions the 10 points")
	bar._hire()
	check(story.gear.bar_hired and story.gear.bar_appt == -1 and culi.step_of("bar") == 4, "the interview gets the job")
	check(story.view.speech.text.contains("nhắn Tili"), "he says he will text on busy days")
	story.close()
	check(not bar.wants_goal(), "the interview goal is gone")

	print("\n-- busy days and calls")
	check(bar.day_kind(1) == "hiring" and bar.DAYS.hiring.calls.is_empty() and bar.DAYS.busy.calls.size() == 2 and bar.DAYS.quiet.calls.is_empty(), "day 1 is the hiring day; busy days have two calls, quiet days none")
	var kinds := {}
	var busy_day := 0
	for day in range(2, 40):
		kinds[bar.day_kind(day)] = true
		if busy_day == 0 and bar.day_kind(day) == "busy":
			busy_day = day
	check(kinds.has("busy") and kinds.has("normal") and kinds.has("quiet") and not kinds.has("hiring"), "later days are busy, normal or quiet (%s)" % [kinds.keys()])
	# Day 1: hired, the player just comes in to work.
	town.minutes = 9 * 60 + 30
	await process_frame
	await process_frame
	check(bar.can_work() and not bar.on_call() and bar.shift_size() == bar.DAYS.hiring.customers and bar._chat == "", "on the hiring day the player can work without a call")
	check(bar._table_entry.label.contains("vào ca") and bar._entry.label.contains("Vào ca"), "the table and the owner offer a shift")
	bar.talk()
	check(story.view.speech.text.contains("vào ca luôn"), "and he says to come in")
	story.close()
	# A busy day: before the first call there is no work.
	story.gear.town_day = busy_day
	town.minutes = 9 * 60 + 30
	await process_frame
	check(bar._chat == "" and not bar.on_call() and bar._entry.label.contains("Nói chuyện"), "with no call the owner only chats")
	bar.use_counter()
	check(not bar.active() and town.hud.hint.text.contains("nhắn Tili"), "and E at the table says to wait for his text: %s" % town.hud.hint.text)
	bar.talk()
	check(story.view.speech.text.contains("chưa cần") and not story.view.speech.text.contains("Vào ca"), "talking to him says the same")
	story.close()
	await process_frame
	check(bar._table_entry.label.contains("chưa có ca"), "the table says there is no shift")
	# The morning rush: he texts.
	town.minutes = 10 * 60
	await process_frame
	await process_frame
	check(bar._chat == "call" and phone.threads[bar.THREAD].log[-1].text.contains("đông khách") and culi.step_of("bar") == 4, "at ten he texts that the café is busy: %s" % phone.threads[bar.THREAD].log[-1].text)
	phone.reply_chosen.emit(0)
	check(bar.on_call() and story.gear.bar_call_size == bar.DAYS.busy.customers and story.gear.bar_call_until == 10 * 60 + bar.CALL_WINDOW, "saying yes books the shift until %s" % bar._clock(story.gear.bar_call_until))
	check(bar.wants_goal() and bar.objective().text.contains("gọi đi làm"), "the quest line leads to the counter")
	var before: int = story.gear.money
	var clock_before: int = town.minutes
	await process_frame
	await process_frame
	check(bar._table_entry.label.contains("vào ca") and town.interactions.has(bar._table_entry) and bar._entry.label.contains("Vào ca"), "the table and the owner now offer the shift")
	bar.use_counter()
	check(bar.active() and bar.counter.session.orders.size() == bar.DAYS.busy.customers and not bar.on_call() and story.gear.bar_call_until == -1, "E at the table starts the called shift, %d customers, and uses up the call" % bar.DAYS.busy.customers)
	check(bar.active() and bar.counter.away and town.player.enabled and town.player.camera.current and not bar.at_table(), "E at the table starts the shift but leaves the player free")
	await process_frame
	await process_frame
	check(bar._table_entry.label.contains("Vào quầy") and not town.interactions.has(bar._clip_entry), "the table now offers to step in")
	bar.use_counter()
	check(bar.counter.active and bar.counter.camera.current and bar.at_table() and not town.player.enabled, "a second E steps behind the counter")
	bar.counter.leave_counter()
	check(bar.counter.away and town.player.enabled and town.player.camera.current and not bar.at_table(), "Rời quầy gives the player back their feet")
	await process_frame
	check(town.interactions.has(bar._entry) and bar._entry.label.contains("Xin nghỉ ca"), "during a shift the owner is who to ask to stop")
	bar.talk()
	check(story.view.speech.text.contains("Nghỉ giữa ca"), "he asks if the player wants to stop")
	story.close()
	check(bar.active(), "saying nothing keeps the shift going")
	bar.abort()
	check(not bar.active() and town.player.enabled, "stopping before anyone was served gives the player back")
	bar.use_counter()
	check(not bar.active(), "a used call does not start another shift")
	story.gear.town_day = 1
	town.minutes = clock_before
	story.gear.money = before
	bar.start_shift()
	var table: Node3D = bar.counter
	table.instant = true
	table.real_mouse = false
	table.set_process(false)
	check(bar.active() and table.away and town.player.enabled and table.session.orders.size() == bar.CUSTOMERS, "starting a shift sets %d customers coming, the player still free" % bar.CUSTOMERS)
	for _n in range(bar.CUSTOMERS):
		perfect_round(bar)
	check(bar.service.summary_up, "the last drink brings the board")
	var summary: Dictionary = bar.service.summary
	var minutes: int = summary.minutes
	bar.service.finished.emit(summary)
	var wage := int(round(bar.WAGE * minutes / 60.0))
	var tips: int = bar.CUSTOMERS * Data.MAX_TIP
	check(not bar.active() and town.player.enabled, "the counter closes and the player is free again")
	check(story.gear.money == before + wage + tips, "pay is the hours plus tips (%d + %d = %d)" % [wage, tips, story.gear.money - before])
	check(town.minutes == clock_before + minutes, "the shift took %d minutes of the day" % minutes)
	check(story.gear.bar_shifts == 1 and story.gear.bar_best == 10 and story.gear.bar_earned == wage + tips, "the job record counts the shift")

	print("\n-- night falling mid-shift")
	town.minutes = 12 * 60
	bar.start_shift()
	table = bar.counter
	table.instant = true
	table.real_mouse = false
	table.set_process(false)
	perfect_round(bar)
	before = story.gear.money
	var served: int = table.session.summary().minutes
	bar.abort()
	check(not bar.active() and story.gear.money == before + int(round(bar.WAGE * served / 60.0)) + Data.MAX_TIP, "what was served before the interruption is still paid")
	print("\n-- the afternoon call")
	story.gear.town_day = busy_day
	town.minutes = 16 * 60
	await process_frame
	await process_frame
	check(bar._chat == "call", "at four he texts again")
	phone.reply_chosen.emit(1)
	await create_timer(bar.REPLY_DELAY + 0.4).timeout
	check(not bar.on_call() and phone.threads[bar.THREAD].log[-1].text.contains("lần sau"), "saying no is fine with him")
	town.minutes = 17 * 60
	await process_frame
	check(bar._chat == "", "and there is no third call on a busy day")
	story.gear.bar_call_until = town.minutes + 30
	story.gear.bar_call_size = 6
	check(bar.on_call(), "a call that was said yes to")
	town.minutes += 31
	await process_frame
	await create_timer(1.0).timeout
	check(not bar.on_call() and story.gear.bar_call_until == -1 and phone.threads[bar.THREAD].log[-1].text.contains("Quá giờ"), "is called off when the player does not come in time")
	story.gear.town_day = 2
	while bar.day_kind(story.gear.town_day) != "quiet":
		story.gear.town_day += 1
	town.minutes = 15 * 60 + 10
	await process_frame
	check(bar._chat == "", "a quiet day brings no call (day %d)" % story.gear.town_day)
	bar.talk()
	check(story.view.speech.text.contains("vắng"), "and he says the café is quiet")
	story.close()
	story.gear.town_day = 1
	town.minutes = town.DAY_END - 60
	bar.talk()
	check(story.view.speech.text.contains("không còn ca nào"), "late in the day no shift is offered")
	story.close()
	check(bar.slot() == -1, "and no interview is booked either")

	story.gear = saved
	Gear.write(saved)
