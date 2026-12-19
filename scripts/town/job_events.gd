extends Node
# Side jobs on the way (việc phụ): after a shift of part-time work (town_world.gd job_done) now and
# then something happens somewhere in town, shown as its own quest line:
#  - "elder": an old man by the post office wants help across the road;
#  - "bullies": two young toughs pushing a kid round by the chess corner; speak up, fetch the street
#    warden, or walk on. Nobody fights: they back off or they don't;
#  - "case": a stallholder at the market lost her purse; look at the scene, ask the three nearby,
#    then say who took it (a small deduction, generated each time).
# Each kind once a day. Any of them, and the shift itself, may turn up something hidden about the
# case being investigated: a note in Peter's notebook, unverified (data/school_day.json "lines"
# job_info_*, placeholders until the story is written).
const Person := preload("res://scripts/town/town_person.gd")
const Choices := preload("res://scripts/day/town_choices.gd")
const ELDER_LOOK := "Male_Adult_14:grey"
const State := preload("res://scripts/day/day_state.gd")
const CHANCE := 0.6
const INFO_CHANCE := 0.4
const INFO_LINES := 4
const KINDS := ["elder", "bullies", "case"]
const PLACES := {"elder": "post", "bullies": "chess", "case": "market"}
const TITLES := {"elder": "Giúp cụ già qua đường", "bullies": "Mấy thanh niên bắt nạt em nhỏ", "case": "Chiếc ví bị mất ở chợ"}
const CASE_PAY := 5
const WARDEN_MINUTES := 10
# The purse case: who was round the stall, and three things the scene shows.
const SUSPECTS := ["Anh áo xanh", "Chị đội nón lá", "Cậu bé bán vé số"]
const SUSPECT_LOOKS := ["Male_Adult_02", "Female_Adult_11", "Male_Child_01"]
const TRAITS := [
	["giày dính bùn đỏ", "Dưới gầm sạp có dấu giày dính bùn đỏ, đất bùn đỏ chỉ có ở bãi đất sau chợ."],
	["mang túi vải xanh", "Chị bán hàng nhớ thoáng thấy một chiếc túi vải xanh lướt qua quầy."],
	["đứng sát quầy lúc 17:40", "Ví mất khoảng 17:40, lúc chị quay đi thối tiền cho khách."]]
var world: Node3D
var choices: Choices
var rng := RandomNumberGenerator.new()
var active := ""
var spot := Vector3.ZERO
var people: Array[Node3D] = []
var entry := {}
var shifts := 0
# The purse case: the culprit's index, each suspect's traits (indices into TRAITS), what is known.
var culprit := -1
var traits: Array = []
var seen_scene := false
var asked: Array = []
var tries := 0

func setup(town: Node3D) -> void:
	world = town
	name = "JobEvents"
	rng.randomize()
	choices = Choices.new()
	add_child(choices)
	choices.setup(world)

func gear() -> Dictionary:
	return world.story.gear

func _today() -> String:
	return "%d" % int(gear().get("school_day", 1))

func _story() -> Dictionary:
	return State.load_story()

func line(key: String, about: String) -> String:
	return State.line(_story(), key, about)

func wants_goal() -> bool:
	return active != ""

func objective() -> Dictionary:
	return {"text": "%s\n%s" % [TITLES[active], _goal_hint()], "position": spot}

func _goal_hint() -> String:
	match active:
		"elder": return "Trước Bưu Điện Cổ Đằng · E để hỏi chuyện"
		"bullies": return "Gần Góc Cờ · E để can"
		"case": return "Chợ Bến Trầu · E để xem chuyện gì"
	return ""

# A shift is over (town_world.gd job_done): maybe a hidden lead, maybe a side job.
func offer(kind: String) -> void:
	shifts += 1
	if rng.randf() < INFO_CHANCE or not State.has(gear(), "job_info_first"):
		State.mark(gear(), "job_info_first")
		hidden_info("lúc %s" % ("giao hàng" if kind == "ship" else "pha chế"))
	if active != "":
		return
	if shifts > 1 and rng.randf() > CHANCE:
		return
	var left: Array = KINDS.filter(func(k: String) -> bool: return not State.has(gear(), "side_%s_%s" % [k, _today()]))
	if left.is_empty():
		return
	start(left[rng.randi_range(0, left.size() - 1)])

# Something about the case, overheard at work or told after a good turn; unverified.
func hidden_info(where: String) -> bool:
	for n in range(1, INFO_LINES + 1):
		var id := "job_info_%d" % n
		if State.has_note(gear(), id):
			continue
		var text := line(id, "thông tin ẩn %d về vụ án, biết được %s" % [n, where])
		State.note(gear(), id, "Nghe được khi làm thêm", text, false)
		State.save(gear())
		world.hud.show_hint("Ghi vào sổ · %s (chưa xác minh)" % "thông tin mới về vụ án", 6.0)
		return true
	return false

func _front(place: String, side: float, out := 0.8) -> Dictionary:
	var lot: Dictionary = world.plan.place_lot(place)
	var normal: Vector2 = lot.normal
	var along := Vector2(-normal.y, normal.x)
	var at: Vector2 = lot.front - normal * out + along * side
	return {"at": Vector3(at.x, world.plan.ground(at), at.y), "normal": Vector3(normal.x, 0, normal.y), "along": Vector3(along.x, 0, along.y)}

func _person(look: String, at: Vector3, face: Vector3, motion := "idle", height := 1.64) -> Node3D:
	var body: Node3D = Person.new()
	body.look = look
	body.height = height
	body.motion = motion
	world.add_child(body)
	body.global_position = at
	var d := face - at
	body.rotation.y = atan2(d.x, d.z)
	people.append(body)
	return body

func start(kind: String) -> void:
	active = kind
	var front := _front(PLACES[kind], 3.0)
	spot = front.at
	match kind:
		"elder":
			_person(ELDER_LOOK, spot, spot - front.normal, "idle", 1.55)
		"bullies":
			var kid := _person("Male_Child_01", spot, spot + front.along, "idle", 1.35)
			_person("Male_Adult_02", spot + front.along * 1.1 - front.normal * 0.3, kid.global_position, "talk")
			_person("Male_Adult_08", spot + front.along * 1.0 + front.normal * 0.6, kid.global_position, "talk")
		"case":
			_person("Female_Adult_12", spot, spot - front.normal, "talk")
			_roll_case()
			for i in range(3):
				var at: Vector3 = spot + front.along * (2.0 + i * 1.3) - front.normal * (0.4 + 0.5 * (i % 2))
				_person(SUSPECT_LOOKS[i], at, spot, "idle", 1.35 if i == 2 else 1.64)
	world.add_interaction(spot, TITLES[kind], act, true)
	entry = world.interactions[-1]
	world.hud.show_hint("Việc phụ · %s · %s" % [TITLES[kind], _goal_hint()], 6.0)

func _finish() -> void:
	State.mark(gear(), "side_%s_%s" % [active, _today()])
	State.save(gear())
	world.interactions.erase(entry)
	for body in people:
		if is_instance_valid(body):
			body.queue_free()
	people.clear()
	active = ""

func act() -> void:
	match active:
		"elder": await _elder()
		"bullies": await _bullies()
		"case": await _case()

# --- The old man ---

func _elder() -> void:
	var picked: int = await choices.talk("Cụ ông", ELDER_LOOK, [["Cụ ông", line("elder_ask", "cụ đứng mãi ở mép đường, nhờ dắt qua đường")]],
		["Dắt cụ qua đường", "Chỉ cụ chỗ có vạch qua đường", "Để sau"])
	if picked == 2 or picked < 0:
		return
	if picked == 1:
		State.mark(gear(), "elder_pointed")
		await choices.card("Cụ ông", line("elder_pointed", "cụ cảm ơn, tự đi chậm ra vạch qua đường"), ["Tiếp"])
		_finish()
		return
	# Across together, slowly: the street goes by in a moment of black.
	world.player.enabled = false
	var tween := create_tween()
	tween.tween_property(world.hud.fade, "modulate:a", 1.0, 0.4)
	await tween.finished
	var front := _front(PLACES.elder, 3.0)
	var across: Vector3 = spot - front.normal * (_road_width() + 3.2)
	people[0].global_position = across
	world.player.global_position = across + front.along * 1.2 + Vector3(0, 0.1, 0)
	world.spend(4)
	var back := create_tween()
	back.tween_property(world.hud.fade, "modulate:a", 0.0, 0.5)
	await back.finished
	State.mark(gear(), "helped_elder")
	State.relate(gear(), "townsfolk")
	var told := rng.randf() < 0.5 and hidden_info("từ cụ ông được giúp qua đường")
	await choices.card("Cụ ông", line("elder_thanks", "cụ cảm ơn, kể chuyện ngày xưa") + ("\n\n(Cụ kể thêm một chuyện, ghi vào sổ)" if told else ""), ["Chào cụ"], "Người dân quý bạn hơn")
	_finish()

func _road_width() -> float:
	var lot: Dictionary = world.plan.place_lot(PLACES.elder)
	return float(world.plan.roads[lot.road].width) if lot.has("road") and lot.road is int else 8.0

# --- The bullies ---

func _bullies() -> void:
	var g := gear()
	var bold := int(g.get("skill", 0)) >= 2 or int(g.get("knowledge", 0)) >= 4
	var picked: int = await choices.card(TITLES.bullies, line("bullies_scene", "hai thanh niên chặn một em nhỏ đòi tiền"), [
		"Lên tiếng can ngăn" + ("" if bold else " (dễ không ăn thua)"),
		"Gọi bác dân phòng (mất %d phút)" % WARDEN_MINUTES, "Bỏ đi"])
	match picked:
		0:
			if not bold and rng.randf() < 0.5:
				await choices.card(TITLES.bullies, line("bullies_ignore", "chúng cười cợt, không thèm để ý; phải tìm cách khác"), ["Tiếp"])
				return
			await choices.card(TITLES.bullies, line("bullies_leave", "bị nói thẳng giữa phố, chúng lầm bầm bỏ đi"), ["Tiếp"])
		1:
			world.spend(WARDEN_MINUTES)
			await choices.card(TITLES.bullies, line("bullies_warden", "bác dân phòng tới, hai thanh niên tản đi"), ["Tiếp"])
		_:
			return
	for i in range(1, people.size()):
		people[i].hide()
	State.mark(gear(), "stopped_bullies")
	State.relate(gear(), "townsfolk")
	var told := rng.randf() < 0.5 and hidden_info("từ em nhỏ được giúp")
	await choices.card("Em nhỏ", line("bullies_thanks", "em nhỏ cảm ơn") + ("\n\n(Em kể một chuyện đã thấy, ghi vào sổ)" if told else ""), ["Tiếp"])
	_finish()

# --- The purse at the market ---

func _roll_case() -> void:
	culprit = rng.randi_range(0, 2)
	traits = []
	seen_scene = false
	asked = []
	tries = 0
	for i in range(3):
		if i == culprit:
			traits.append([0, 1, 2])
		else:
			# One or two of the three, never all.
			var mine: Array = [0, 1, 2]
			mine.remove_at(rng.randi_range(0, 2))
			if rng.randf() < 0.5:
				mine.remove_at(rng.randi_range(0, 1))
			traits.append(mine)
	# Two innocents never look the same.
	var other := [0, 1, 2].filter(func(i: int) -> bool: return i != culprit)
	if traits[other[0]] == traits[other[1]]:
		var first: Array = traits[other[0]]
		traits[other[1]] = [(first[0] + 1) % 3] if first.size() == 1 else [first[0]]

func suspect_text(i: int) -> String:
	var parts := []
	for t in range(TRAITS.size()):
		parts.append(("✓ " if traits[i].has(t) else "✗ ") + TRAITS[t][0])
	return "\n".join(parts)

func _case() -> void:
	while active == "case":
		var options := ["Xem hiện trường" + (" ✓" if seen_scene else "")]
		for i in range(3):
			options.append("Hỏi %s" % SUSPECTS[i].to_lower() + (" ✓" if asked.has(i) else ""))
		options.append({"text": "Chỉ ra người lấy ví", "disabled": not seen_scene or asked.size() < 3})
		options.append("Để sau")
		var picked: int = await choices.card("Chiếc ví bị mất · Chợ Bến Trầu", line("case_open", "cô bán rau hốt hoảng: ví tiền vừa bị lấy mất") + "\n\nXem hiện trường và hỏi cả ba người đứng gần trước khi kết luận.", options)
		if picked == 0:
			seen_scene = true
			world.spend(3)
			await choices.card("Hiện trường", "\n\n".join(TRAITS.map(func(t: Array) -> String: return "· " + t[1])), ["Ghi nhớ"])
		elif picked <= 3:
			var who := picked - 1
			if not asked.has(who):
				asked.append(who)
				world.spend(2)
			await choices.card(SUSPECTS[who], line("case_suspect_%d" % who, "%s kể mình đang làm gì lúc đó" % SUSPECTS[who].to_lower()) + "\n\nBạn để ý:\n" + suspect_text(who), ["Tiếp"])
		elif picked == 4:
			var names: Array = SUSPECTS.duplicate()
			names.append("Chưa chắc, xem lại")
			var accused: int = await choices.card("Ai lấy ví?", "Người khớp với cả ba dấu vết ở hiện trường.", names)
			if accused == 3:
				continue
			await _verdict(accused)
		else:
			return

func _verdict(accused: int) -> void:
	tries += 1
	if accused != culprit:
		State.relate(gear(), "townsfolk", -1)
		var again := tries < 2
		await choices.card("Không phải người này", line("case_wrong", "người bị chỉ phân trần, cô bán rau ngại ngùng xin lỗi") + ("\n\nCòn một lần nữa." if again else "\n\nCô bán rau đành báo công an phường."), ["Tiếp"])
		if not again:
			_finish()
		return
	State.mark(gear(), "case_solved")
	State.relate(gear(), "townsfolk")
	gear().money = int(gear().money) + CASE_PAY
	var told := hidden_info("khi giúp phá vụ mất ví ở chợ")
	await choices.card("Tìm ra rồi", line("case_right", "%s trả lại ví, cô bán rau cảm ơn" % SUSPECTS[culprit].to_lower()) + "\n\n+%d$ tiền cảm ơn" % CASE_PAY + ("\n(Cô kể thêm một chuyện, ghi vào sổ)" if told else ""), ["Tiếp"], "Phá xong vụ án nhỏ")
	State.save(gear())
	_finish()
