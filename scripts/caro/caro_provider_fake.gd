extends RefCounted
# Stands in for a model in tests and offline demos, with the same send() as the real adapters.
# Each queued entry is one answer: a String is a failure reason (HANG never answers at all, to
# exercise the timeout), anything else is the value the "model" wrote.
const HANG := "hang"
var name := "fake"
var model := "scripted"
var queue: Array = []
var prompts: Array = []

func send(_host: Node, prompt: Dictionary, done: Callable) -> void:
	prompts.append(prompt)
	var next = queue.pop_front() if not queue.is_empty() else {"move_index": 0, "line": ""}
	if next is String:
		if next != HANG:
			done.call_deferred(next, null)
		return
	done.call_deferred("", next)
