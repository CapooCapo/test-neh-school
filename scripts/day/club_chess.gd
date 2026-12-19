extends Node3D
# A friendly game in the school's chess club, with the town's chess screen (chess_view.gd). That
# screen talks to a town and its story; this node stands in for both: the floor under the table
# (plan.ground), the clock (spend), the wallet (pay, gear) and closing (close).
const View := preload("res://scripts/chess/chess_view.gd")
const Gear := preload("res://scripts/night_gear.gd")
const ROSTER := {
	"club": {"name": "Bạn câu lạc bộ cờ", "look": "Male_Adult_01", "height": 1.62, "level": "kid", "pay": 0, "minutes": 20,
		"rule": "Ván giao hữu, không ăn tiền. Thắng thì được ghi tên lên bảng câu lạc bộ.",
		"open": "Ngồi đi, cầm Trắng đi trước nhé.", "win": "Hay đấy, mai đánh tiếp.", "lose": "Về tập thêm khai cuộc nha.", "draw": "Hòa, cũng được.",
		"check": ["Ơ, chiếu à?", "Để xem nào."], "taunt": ["Nghĩ kỹ chưa?", "Nước này hơi lạ.", "Sắp vào học rồi đó."]},
	"captain": {"name": "Đội trưởng câu lạc bộ", "look": "Male_Adult_02", "height": 1.7, "level": "mid", "pay": 0, "minutes": 30,
		"rule": "Đội trưởng đánh chắc tay hơn. Không giới hạn thời gian.",
		"open": "Đánh nghiêm túc nhé.", "win": "Cậu nên vào đội tuyển.", "lose": "Chưa đủ đâu.", "draw": "Ván này hòa là hợp lý.",
		"check": ["Ừm.", "Được."], "taunt": ["Tính trước ba nước.", "Đừng vội."]},
}

class Floor:
	var height := 0.0
	func ground(_at: Vector2) -> float:
		return height

var plan := Floor.new()
var gear := {}
var day: Node
var table: Node3D
var view: Control
var wins := 0
signal finished(result: String)

func setup(school_day: Node, board: Node3D, floor_height: float) -> void:
	name = "ClubChess"
	day = school_day
	table = board
	plan.height = floor_height
	gear = school_day.gear if school_day.get("gear") is Dictionary else Gear.read()

# `level`: one of ROSTER's ids to play only that opponent; empty, the whole roster to pick from.
func open(level := "") -> void:
	if view != null:
		return
	if day.get("gear") is Dictionary:
		gear = day.gear
	view = View.new()
	view.roster = {level: ROSTER[level]} if ROSTER.has(level) else ROSTER
	view.heading = "Câu lạc bộ cờ vua · ván giao hữu"
	day.world.get_node("HUD").get_child(0).add_child(view)
	view.setup(self, self, table)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func is_open() -> bool:
	return view != null

func close() -> void:
	if view == null:
		return
	var result := "quit"
	if view.state == View.State.OVER:
		result = "win" if view.status.text.begins_with("Thắng") else ("draw" if view.status.text.begins_with("Hòa") else "lose")
	if result == "win":
		wins += 1
	view.queue_free()
	view = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	day.world.player.camera.make_current()
	finished.emit(result)

func pay(amount: int) -> void:
	gear.money += amount
	Gear.write(gear)

func spend(minutes: int) -> void:
	day.add_minutes(minutes)

func street_click() -> void:
	pass
