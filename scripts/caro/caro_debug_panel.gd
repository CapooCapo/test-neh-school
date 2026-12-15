extends PanelContainer
# F3 overlay for the caro table (debug builds only): what the engine searched, which candidates
# it offered, who picked the stone, and how the last AI call went, so the AI path can be shown
# and checked live.
const Rules := preload("res://scripts/caro/caro_rules.gd")
var match_node: Node
var text: Label

func setup(caro_match: Node) -> void:
	match_node = caro_match
	position = Vector2(16, 16)
	custom_minimum_size.x = 300
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color(0, 0, 0, 0.78)
	shade.set_content_margin_all(10)
	add_theme_stylebox_override("panel", shade)
	text = Label.new()
	text.add_theme_font_size_override("font_size", 13)
	text.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
	add_child(text)
	match_node.debug_changed.connect(refresh)
	match_node.ai.traced.connect(func(_trace: Dictionary): refresh())
	refresh()

func refresh() -> void:
	var out := PackedStringArray(["AI DEBUG  [F3]", "provider: " + match_node.ai.describe()])
	var trace: Dictionary = match_node.ai.last_trace
	if not trace.is_empty():
		out.append("last call: %s · %s · %d ms" % [trace.kind, trace.status, trace.ms])
		if not trace.reason.is_empty():
			out.append("fallback: " + trace.reason)
		if not trace.reply.is_empty():
			out.append("reply: #%d \"%s\"" % [trace.reply.move_index, trace.reply.line])
	var info: Dictionary = match_node.debug_info
	if not info.is_empty():
		var stats: Dictionary = info.stats
		if stats.forced:
			out.append("engine: forced move")
		else:
			out.append("engine: depth %d · %d nodes · %d ms%s" % [stats.depth, stats.nodes, stats.ms, " · timed out" if stats.timed_out else ""])
		for i in range(info.picks.size()):
			var pick: Dictionary = info.picks[i]
			out.append("%s %d  %s  %s%s  (%d)" % ["→" if i == info.chosen else " ", i, Rules.name_of(pick.cell), pick.tag, " ★" if pick.strong else "", pick.score])
		out.append("picked by: " + info.by)
	text.text = "\n".join(out)
