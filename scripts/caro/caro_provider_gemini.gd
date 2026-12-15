extends RefCounted
# Adapter for Google's Gemini REST API (free tier works). It only moves text: build the HTTP
# call from the gateway's prompt, and turn Gemini's envelope back into the model's JSON value.
# Checking that value is the gateway's job (caro_ai.gd), so every provider is held to one rule.
const DEFAULT_MODEL := "gemini-3.8-flash"
const URL := "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent"
const BLOCKED := ["SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT"]
# The gateway gives up first (caro_ai.gd timeout); this only frees the socket afterwards.
const SOCKET_TIMEOUT := 15.0
var name := "gemini"
var model: String
var _key: String

func _init(api_key: String, model_name: String) -> void:
	_key = api_key
	model = model_name

static func payload(prompt: Dictionary) -> Dictionary:
	return {
		"systemInstruction": {"parts": [{"text": prompt.system}]},
		"contents": [{"role": "user", "parts": [{"text": prompt.user}]}],
		"generationConfig": {
			"thinkingConfig": {"thinkingLevel": "low"},
			"maxOutputTokens": 2048,
			# REST uses the protobuf enum; SDK MIME strings are not wire values.
			"responseFormat": {"text": {"mimeType": "APPLICATION_JSON", "schema": prompt.schema}},
		},
	}

# Calls done(reason, value): reason is "" on success, value the parsed JSON the model wrote.
func send(host: Node, prompt: Dictionary, done: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = SOCKET_TIMEOUT
	host.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			done.call("network_error_%d" % result, null)
		elif code != 200:
			done.call("http_%d" % code, null)
		else:
			var read := read_reply(body.get_string_from_utf8())
			done.call(read[0], read[1]))
	# The key travels in a header, never in the URL, so it stays out of proxy and server logs.
	var headers := ["Content-Type: application/json", "x-goog-api-key: " + _key]
	var error := http.request(URL % model.uri_encode(), headers, HTTPClient.METHOD_POST, JSON.stringify(payload(prompt)))
	if error != OK:
		http.queue_free()
		done.call("request_not_sent_%s" % error_string(error), null)

# Bad JSON is an expected answer here, not an engine error, so it is parsed without logging.
static func _parse(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null

# Gemini's envelope -> [reason, value]. Thought parts are the model's scratch work, not its answer.
static func read_reply(text: String) -> Array:
	var data = _parse(text)
	if not data is Dictionary:
		return ["invalid_envelope", null]
	var candidates = data.get("candidates")
	if not candidates is Array or candidates.is_empty() or not candidates[0] is Dictionary:
		var feedback = data.get("promptFeedback")
		return ["blocked_answer" if feedback is Dictionary and feedback.has("blockReason") else "invalid_envelope", null]
	var first: Dictionary = candidates[0]
	var finish = first.get("finishReason")
	if finish != "STOP":
		return ["blocked_answer" if finish in BLOCKED else "incomplete_answer", null]
	var content = first.get("content")
	var parts = content.get("parts") if content is Dictionary else null
	if not parts is Array:
		return ["invalid_envelope", null]
	var answer := ""
	for part in parts:
		if part is Dictionary and not part.get("thought", false) and part.get("text") is String:
			answer += part.text
	answer = answer.strip_edges()
	# Some models wrap JSON in a ```json fence even when asked not to.
	if answer.begins_with("```"):
		answer = answer.substr(answer.find("\n") + 1).trim_suffix("```").strip_edges()
	var value = _parse(answer)
	if value == null:
		return ["invalid_json", null]
	return ["", value]
