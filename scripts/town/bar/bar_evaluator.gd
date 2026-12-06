extends RefCounted
# Judges a cup against an order. A drink starts at 10 and loses points for each thing that is off; a
# wrong drink (a core ingredient missing, or a liquid nobody asked for) is not graded at all, it can only
# be poured away.
#   10      perfect  : full price, and a tip if every cup of the shift is like this
#   6 - 9   fine     : a mild complaint
#   0 - 5   failed   : the customer refuses it and leaves
const Data := preload("res://scripts/town/bar/bar_data.gd")
const PERFECT := 10
const FINE := 6
const LOSS := {"liquid_near": 1, "liquid_far": 3, "level_near": 2, "level_far": 4, "count_near": 1, "count_far": 2,
	"extra": 2, "order": 2, "stir": 2, "spill": 2}
const MAX_SPILL_LOSS := 4
const REMARKS := {
	"perfect": ["Đúng vị tôi cần, cảm ơn!", "Ngon đấy, cảm ơn nhé!"],
	"fine": ["Tạm được.", "Hơi lệch một chút nhưng uống được."],
	"fail": ["Uống không nổi, tôi không trả đâu.", "Gì thế này? Tôi đi chỗ khác."],
	"wrong": ["Đây đâu phải món tôi gọi?", "Sai món rồi, tôi không lấy."],
}

# -> {"score": int, "outcome": "perfect"|"fine"|"fail", "wrong": bool, "issues": Array of {key, loss, text}, "remark": String}
static func evaluate(order: RefCounted, cup: RefCounted) -> Dictionary:
	var need: Dictionary = order.targets()
	var issues: Array = []
	var wrong := _wrong_drink(order, need, cup)
	if not wrong:
		for key in need:
			_check(key, need[key], cup, issues)
		for key in Data.COUNTED:
			if cup.count(key) > 0 and not need.has(key):
				issues.append({"key": key, "loss": LOSS.extra, "text": "có %s mà tôi đâu gọi" % Data.NAMES[key]})
		for pair in order.drink.order:
			var first: int = cup.position_of(pair[0])
			var second: int = cup.position_of(pair[1])
			if first == -1 or second == -1 or first > second:
				issues.append({"key": "order", "loss": LOSS.order, "text": "pha sai thứ tự, %s phải vào trước %s" % [Data.NAMES[pair[0]], Data.NAMES[pair[1]]]})
		if order.drink.stir and not cup.stirred:
			issues.append({"key": "stir", "loss": LOSS.stir, "text": "chưa khuấy đều"})
		if cup.spills > 0:
			issues.append({"key": "spill", "loss": mini(LOSS.spill * cup.spills, MAX_SPILL_LOSS), "text": "làm tràn ra ngoài"})
	var score := 0
	if not wrong:
		score = PERFECT
		for issue in issues:
			score -= issue.loss
		score = clampi(score, 0, PERFECT)
	var outcome := "perfect" if score >= PERFECT else ("fine" if score >= FINE else "fail")
	var remark := _remark(outcome, wrong, issues, order)
	return {"score": score, "outcome": outcome, "wrong": wrong, "issues": issues, "remark": remark}

# A core ingredient missing, a core pour too small to count, or a liquid that is not in the recipe.
static func _wrong_drink(order: RefCounted, need: Dictionary, cup: RefCounted) -> bool:
	for key in order.drink.core:
		if key in Data.LIQUIDS:
			if cup.amount(key) <= 0.0 or (key == "condensed" and cup.level(key) == "none"):
				return true
		elif cup.count(key) == 0:
			return true
	for key in Data.LIQUIDS:
		if cup.amount(key) > 0.0 and not need.has(key):
			return true
	return false

static func _check(key: String, rule: Dictionary, cup: RefCounted, issues: Array) -> void:
	var name: String = Data.NAMES[key]
	if rule.has("min"):
		var have: float = cup.amount(key)
		var gap := 0.0
		if have < rule["min"]:
			gap = rule["min"] - have
		elif have > rule["max"]:
			gap = have - rule["max"]
		if gap > 0.0:
			var far: bool = gap > Data.TOLERANCE
			var more: bool = have > rule["max"]
			issues.append({"key": key, "loss": LOSS.liquid_far if far else LOSS.liquid_near, "text": "%s %s" % [name, ("nhiều quá" if more else "ít quá")]})
	elif rule.has("level"):
		var diff: int = absi(Data.level_rank(cup.level(key)) - Data.level_rank(rule.level))
		if diff > 0:
			var more: bool = Data.level_rank(cup.level(key)) > Data.level_rank(rule.level)
			issues.append({"key": key, "loss": LOSS.level_near if diff == 1 else LOSS.level_far, "text": "%s %s" % [name, ("nhiều quá" if more else "ít quá")]})
	elif rule.has("count"):
		var have_count: int = cup.count(key)
		var diff_count: int = absi(have_count - int(rule.count))
		if diff_count > 0:
			issues.append({"key": key, "loss": LOSS.count_near if diff_count == 1 else LOSS.count_far, "text": "%s %s" % [name, ("nhiều quá" if have_count > rule.count else "chưa đủ")]})

static func _remark(outcome: String, wrong: bool, issues: Array, order: RefCounted) -> String:
	var pool: Array = REMARKS["wrong" if wrong else outcome]
	var line: String = pool[order.greeting % pool.size()]
	if wrong or issues.is_empty() or outcome == "perfect":
		return line
	var worst: Dictionary = issues[0]
	for issue in issues:
		if issue.loss > worst.loss:
			worst = issue
	var why: String = worst.text
	return "%s %s." % [line, why.substr(0, 1).to_upper() + why.substr(1)]
