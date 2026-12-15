extends Node
# One game of caro against Bảy Rô, with no UI: turns, the engine's search on a thread, what the
# engine read in the player's move, and asking the AI gateway for his choice and his words.
# The view only draws and forwards clicks, so this node could also run on a headless server.
signal changed
signal placed(cell: int)
signal said(line: String)
signal status_changed(text: String)
signal over(result: String)
signal debug_changed
const Rules := preload("res://scripts/caro/caro_rules.gd")
const Bot := preload("res://scripts/caro/caro_bot.gd")
const People := preload("res://scripts/caro/caro_people.gd")
const AI := preload("res://scripts/caro/caro_ai.gd")
enum State {PLAYER, THINKING, ASKING_AI, OVER}
# Bảy Rô reacts to the same kind of event at most once every few player moves.
const EVENT_COOLDOWN := 3
const EVENT_PRIORITY := ["good_move", "threat_created", "missed_block"]
var memory: Dictionary # the save (night_gear): caro_losses, caro_last_decisive, caro_won
var ai: Node
var game: RefCounted
var bot := Bot.new()
var state := State.OVER
var thread: Thread
var last_cell := -1
var win_cells: Array = []
var events_now: Array = []
var advantage_now := "even"
var cooldown_until := {}
var player_moves := 0
var missed_note := ""
# Last engine turn for the debug panel: {picks, stats, chosen, by}.
var debug_info := {}

func setup(gear: Dictionary, gateway: Node = null) -> void:
	memory = gear
	ai = gateway if gateway != null else AI.new()
	add_child(ai)

func losses() -> int:
	return memory.caro_losses

func new_game() -> void:
	game = Rules.new()
	last_cell = -1
	win_cells = []
	cooldown_until = {}
	player_moves = 0
	missed_note = ""
	advantage_now = "even"
	debug_info = {}
	state = State.PLAYER
	changed.emit()
	status_changed.emit("Cậu cầm X, đi trước. Năm quân liền là thắng.")
	said.emit("…")
	var fallback: String = _pick("open_again" if losses() > 0 else "open_first")
	_ask("open", [], [], "", func(reply: Dictionary): said.emit(_calm_or(reply, fallback)))

func player_plays(cell: int) -> void:
	if state != State.PLAYER or not game.is_empty(cell):
		return
	var before: RefCounted = game.clone()
	_place(cell)
	player_moves += 1
	if _ended(cell):
		return
	var read := Bot.analyse_player_move(before, cell)
	if "missed_block" in read.events:
		missed_note = "cậu bỏ lỡ một nước chặn ở nước thứ %d" % player_moves
	events_now = []
	for kind in EVENT_PRIORITY:
		if kind in read.events and player_moves >= cooldown_until.get(kind, 0):
			events_now.append(kind)
			cooldown_until[kind] = player_moves + EVENT_COOLDOWN
	state = State.THINKING
	status_changed.emit("Bảy Rô đang nghĩ...")
	thread = Thread.new()
	thread.start(bot.candidates.bind(game.clone(), losses()))
	advantage_now = read.advantage

func _process(_delta: float) -> void:
	if thread == null or thread.is_alive():
		return
	var picks: Array = thread.wait_to_finish()
	thread = null
	if state != State.THINKING:
		return
	debug_info = {"picks": picks, "stats": bot.stats, "chosen": 0, "by": "engine"}
	var events := events_now
	# His own strong moves share the event cooldown, so he does not cry out every turn.
	var may_celebrate: bool = player_moves >= cooldown_until.get("baro_strong", 0)
	var only: Dictionary = picks[0]
	# A winning stone goes straight down: the end of the game has its own line.
	if picks.size() == 1 and (only.wins or events.is_empty() and not (only.strong and may_celebrate)):
		_baro_plays(only.cell, "")
		return
	state = State.ASKING_AI
	var tags := picks.map(func(entry): return {"tag": entry.tag, "strong": entry.strong and may_celebrate})
	_ask("turn", events, tags, "", func(reply: Dictionary): _turn_reply(reply, picks, events, may_celebrate))

func _turn_reply(reply: Dictionary, picks: Array, events: Array, may_celebrate: bool) -> void:
	if state != State.ASKING_AI:
		return
	# The gateway has checked the index; without a reply the engine's best move stands.
	var index: int = reply.get("move_index", 0)
	debug_info.chosen = index
	debug_info.by = "engine" if reply.is_empty() else "ai"
	var celebrate: bool = picks[index].strong and may_celebrate
	# Lines only follow facts the engine confirmed, so he never praises or celebrates out of thin air.
	var line := ""
	if celebrate:
		cooldown_until["baro_strong"] = player_moves + EVENT_COOLDOWN
		line = People.with_siu(_line_or(reply, _pick("baro_strong")))
	elif not events.is_empty():
		line = _calm_or(reply, _pick(events[0]))
	_baro_plays(picks[index].cell, line)

func _baro_plays(cell: int, line: String) -> void:
	debug_changed.emit()
	_place(cell)
	if not line.is_empty():
		said.emit(line)
	if _ended(cell):
		return
	state = State.PLAYER
	status_changed.emit("Tới lượt cậu.")

func _place(cell: int) -> void:
	game.play(cell)
	last_cell = cell
	changed.emit()
	placed.emit(cell)

func _ended(cell: int) -> bool:
	var line: Array = game.winning_line(cell)
	if not line.is_empty():
		win_cells = line
		finish("win" if game.board[cell] > 0 else "lose")
		return true
	if game.full():
		finish("draw")
		return true
	return false

func resign() -> void:
	if state == State.PLAYER:
		finish("lose")

# result is the player's: "win", "lose" (Bảy Rô won) or "draw".
func finish(result: String) -> void:
	state = State.OVER
	changed.emit()
	if result == "win":
		memory.caro_won = true
	elif result == "lose":
		memory.caro_losses += 1
		memory.caro_last_decisive = missed_note if not missed_note.is_empty() else "tôi nối được năm quân ở %s" % Rules.name_of(last_cell)
	over.emit(result)
	if result == "draw":
		said.emit("Kín bàn rồi. Ván nữa nhé?")
		return
	said.emit("…")
	var fallback: String = _pick(result)
	# Result "lose" means Bảy Rô won: that always ends in his cry.
	_ask("end", [], [], result, func(reply: Dictionary):
		said.emit(People.with_siu(_line_or(reply, fallback)) if result == "lose" else _calm_or(reply, fallback)))

# --- Lines ------------------------------------------------------------------------------------

func _pick(kind: String) -> String:
	var lines: Array = People.LINES[kind]
	return lines[randi() % lines.size()]

static func _line_or(reply: Dictionary, fallback: String) -> String:
	var line: String = reply.get("line", "")
	return line if not line.is_empty() else fallback

# The cry belongs to his wins and strong moves only; a stray one falls back to a written line.
static func _calm_or(reply: Dictionary, fallback: String) -> String:
	var line := _line_or(reply, fallback)
	return fallback if line.to_upper().contains("SIU") else line

func _ask(kind: String, events: Array, tags: Array, result: String, done: Callable) -> void:
	ai.ask({"kind": kind, "events": events, "advantage": advantage_now, "losses": losses(),
		"last_decisive": String(memory.caro_last_decisive), "candidates": tags, "result": result}, done)

func _exit_tree() -> void:
	if thread != null:
		thread.wait_to_finish()
