extends SceneTree
# The caro AI path without a network: the gateway's checks, fallbacks and timeout against a
# scripted fake provider, Gemini's envelope parsing, and a whole turn where the "model" picks
# Bảy Rô's stone.
# godot --headless --path . --script tools/validate_caro_ai.gd
const AI := preload("res://scripts/caro/caro_ai.gd")
const Fake := preload("res://scripts/caro/caro_provider_fake.gd")
const Gemini := preload("res://scripts/caro/caro_provider_gemini.gd")
const CaroMatch := preload("res://scripts/caro/caro_match.gd")
const People := preload("res://scripts/caro/caro_people.gd")
const Rules := preload("res://scripts/caro/caro_rules.gd")
const TURN := {"kind": "turn", "events": ["good_move"], "advantage": "even", "losses": 0, "last_decisive": "",
	"candidates": [{"tag": "tạo 3 mở", "strong": true}, {"tag": "chặn đường", "strong": false}, {"tag": "giữ thế", "strong": false}], "result": ""}
const OPEN := {"kind": "open", "events": [], "advantage": "even", "losses": 2, "last_decisive": "", "candidates": [], "result": ""}
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

# One gateway call with the fake answering `answer`; returns [reply, trace].
func ask(gateway: Node, request: Dictionary, answer) -> Array:
	gateway.provider.queue = [answer]
	var box := []
	gateway.ask(request, func(reply: Dictionary): box.append(reply))
	for i in range(240):
		if not box.is_empty():
			break
		await process_frame
	return [box[0] if not box.is_empty() else null, gateway.last_trace]

func envelope(text: String, finish := "STOP") -> String:
	return JSON.stringify({"candidates": [{"finishReason": finish, "content": {"parts": [{"text": "draft", "thought": true}, {"text": text}]}}]})

func run() -> void:
	var gateway: Node = AI.new()
	gateway.provider = Fake.new()
	root.add_child(gateway)

	var got: Array = await ask(gateway, TURN, {"move_index": 1, "line": "  Cú đó đẹp\nnhư sút phạt.  "})
	check(got[0] == {"move_index": 1, "line": "Cú đó đẹp như sút phạt."}, "a valid reply is used, its line tidied")
	check(got[1].status == "ai" and got[1].reason == "", "the trace marks it as AI")
	got = await ask(gateway, TURN, {"move_index": 5, "line": "x"})
	check(got[0] == {} and got[1].reason == "index_out_of_range", "a stone outside the candidates is refused")
	got = await ask(gateway, TURN, {"move_index": 1.5, "line": "x"})
	check(got[0] == {} and got[1].reason == "bad_shape", "a fractional index is refused")
	got = await ask(gateway, TURN, {"move_index": "1", "line": "x"})
	check(got[0] == {} and got[1].reason == "bad_shape", "an index written as text is refused")
	got = await ask(gateway, TURN, [1, "x"])
	check(got[0] == {} and got[1].reason == "not_an_object", "a reply that is not an object is refused")
	got = await ask(gateway, TURN, "http_429")
	check(got[0] == {} and got[1].status == "offline" and got[1].reason == "http_429", "a provider error falls back")
	got = await ask(gateway, OPEN, {"move_index": 2, "line": "x".repeat(400)})
	check(got[0].move_index == -1 and got[0].line.length() == AI.LINE_LIMIT, "open has no stone to pick and the line is clipped")
	gateway.timeout = 0.2
	got = await ask(gateway, TURN, Fake.HANG)
	check(got[0] == {} and got[1].reason == "timeout", "a provider that never answers times out")
	gateway.timeout = 6.0

	var prompt: Dictionary = gateway.provider.prompts[0]
	var facts = JSON.parse_string(prompt.user)
	check(facts.candidates[2] == {"index": 2.0, "tag": "giữ thế", "strong": false}, "candidates reach the model indexed")
	var secret_sent := false
	for entry in People.REVEAL:
		secret_sent = secret_sent or prompt.user.contains(entry[1]) or prompt.system.contains(entry[1])
	check(not secret_sent, "the story secret is never sent to the model")
	var long_request := TURN.duplicate(true)
	long_request.candidates[0].tag = "t".repeat(90)
	long_request.losses = 500
	long_request.last_decisive = "d".repeat(500)
	facts = JSON.parse_string(AI.prompt_for(long_request).user)
	check(facts.candidates[0].tag.length() == AI.TAG_LIMIT and facts.losses == 99 and facts.last_decisive.length() == AI.MEMORY_LIMIT, "every field sent is clipped")

	gateway.provider = null
	gateway.offline_reason = "missing_api_key"
	got = await ask_offline(gateway)
	check(got[0] == {} and got[1].reason == "missing_api_key", "without a key the game stays offline")
	check(AI.CONFIG_PATH.begins_with("user://"), "the key file lives in user://, never packed into an export")
	OS.set_environment("CARO_AI_PROVIDER", "offline")
	gateway.configure()
	check(gateway.provider == null and gateway.offline_reason == "disabled", "CARO_AI_PROVIDER=offline turns the AI off")
	OS.set_environment("CARO_AI_PROVIDER", "fake")
	gateway.configure()
	check(gateway.provider is Fake, "CARO_AI_PROVIDER=fake picks the fake adapter")

	check(Gemini.read_reply(envelope("{\"move_index\": 0, \"line\": \"Hay\"}")) == ["", {"move_index": 0.0, "line": "Hay"}], "Gemini: the answer part is read, the thought part skipped")
	check(Gemini.read_reply(envelope("```json\n{\"move_index\": 1, \"line\": \"\"}\n```"))[1] == {"move_index": 1.0, "line": ""}, "Gemini: a fenced answer is unwrapped")
	check(Gemini.read_reply(envelope("{}", "SAFETY"))[0] == "blocked_answer", "Gemini: a blocked answer is reported")
	check(Gemini.read_reply(envelope("{}", "MAX_TOKENS"))[0] == "incomplete_answer", "Gemini: a cut-off answer is reported")
	check(Gemini.read_reply(envelope("not json"))[0] == "invalid_json", "Gemini: broken JSON is reported")
	check(Gemini.read_reply("<html>")[0] == "invalid_envelope", "Gemini: a non-JSON body is reported")
	check(Gemini.read_reply("{\"promptFeedback\": {\"blockReason\": \"OTHER\"}}")[0] == "blocked_answer", "Gemini: a blocked prompt is reported")
	gateway.queue_free()

	await whole_turn()
	print("failures ", failures)
	quit(failures)

func ask_offline(gateway: Node) -> Array:
	var box := []
	gateway.ask(TURN, func(reply: Dictionary): box.append(reply))
	await process_frame
	await process_frame
	return [box[0] if not box.is_empty() else null, gateway.last_trace]

# A whole turn through CaroMatch: the model's index decides which engine candidate is played,
# and a cry it was not entitled to is replaced by a written line.
func whole_turn() -> void:
	var fake := Fake.new()
	var gateway: Node = AI.new()
	gateway.provider = fake
	var caro: Node = CaroMatch.new()
	root.add_child(caro)
	caro.setup({"caro_losses": 0, "caro_last_decisive": "", "caro_won": false}, gateway)
	var lines := []
	caro.said.connect(func(line: String): lines.append(line))
	fake.queue = [{"move_index": -1, "line": "Vào sân thôi, cậu."}, {"move_index": 2, "line": ""}]
	caro.new_game()
	for i in range(30):
		await process_frame
	check(lines.back() == "Vào sân thôi, cậu.", "the model's greeting is spoken")
	caro.player_plays(Rules.cell_of(7, 7))
	for i in range(300):
		if caro.state == caro.State.PLAYER:
			break
		await process_frame
	var picks: Array = caro.debug_info.get("picks", [])
	check(picks.size() == 3 and caro.game.history.size() == 2 and caro.game.history[1] == picks[2].cell, "the model's index picks Bảy Rô's stone")
	check(caro.debug_info.by == "ai" and caro.debug_info.chosen == 2 and caro.debug_info.stats.nodes > 0, "the debug info records who picked and the search")
	check(CaroMatch._calm_or({"line": "SIUUU, hay!"}, "viết sẵn") == "viết sẵn", "an unearned cry falls back to a written line")
	caro.queue_free()
