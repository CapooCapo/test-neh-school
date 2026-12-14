extends RefCounted
# Stage 1 and 2a. Generates the content of a complete A4 document from a document seed, as a list of
# drawing operations in millimetres (compose), then rasterises them into an RGBA ink layer (render_ink).
# Nothing here depends on the appearance or tear seeds. Templates define visual rules, not content.
const Seeds := preload("res://scripts/paper_puzzle/pp_seeds.gd")
const Ink := preload("res://scripts/paper_puzzle/pp_ink.gd")
const STYLES := ["letter", "diary", "report", "notes", "map", "historical", "personal", "mystery"]
const SYLLABLES := ["BA", "KO", "RE", "NI", "SU", "TA", "LO", "MI", "DE", "VA", "ZE", "PO", "RU", "SHA", "KEL", "MOR", "TIN", "VEL", "DAR", "NOS", "LIN", "PER", "QUI", "FAR"]
const STAMPS := ["SEEN", "COPY", "FILED", "VOID", "RECEIVED", "CHECKED"]
const FONT := {
	"A": ".###./#...#/#...#/#####/#...#/#...#/#...#", "B": "####./#...#/#...#/####./#...#/#...#/####.",
	"C": ".###./#...#/#..../#..../#..../#...#/.###.", "D": "####./#...#/#...#/#...#/#...#/#...#/####.",
	"E": "#####/#..../#..../####./#..../#..../#####", "F": "#####/#..../#..../####./#..../#..../#....",
	"G": ".###./#...#/#..../#.###/#...#/#...#/.###.", "H": "#...#/#...#/#...#/#####/#...#/#...#/#...#",
	"I": ".###./..#../..#../..#../..#../..#../.###.", "J": "..###/...#./...#./...#./...#./#..#./.##..",
	"K": "#...#/#..#./#.#../##.../#.#../#..#./#...#", "L": "#..../#..../#..../#..../#..../#..../#####",
	"M": "#...#/##.##/#.#.#/#.#.#/#...#/#...#/#...#", "N": "#...#/##..#/#.#.#/#..##/#...#/#...#/#...#",
	"O": ".###./#...#/#...#/#...#/#...#/#...#/.###.", "P": "####./#...#/#...#/####./#..../#..../#....",
	"Q": ".###./#...#/#...#/#...#/#.#.#/#..#./.##.#", "R": "####./#...#/#...#/####./#.#../#..#./#...#",
	"S": ".####/#..../#..../.###./....#/....#/####.", "T": "#####/..#../..#../..#../..#../..#../..#..",
	"U": "#...#/#...#/#...#/#...#/#...#/#...#/.###.", "V": "#...#/#...#/#...#/#...#/#...#/.#.#./..#..",
	"W": "#...#/#...#/#...#/#.#.#/#.#.#/##.##/#...#", "X": "#...#/#...#/.#.#./..#../.#.#./#...#/#...#",
	"Y": "#...#/#...#/.#.#./..#../..#../..#../..#..", "Z": "#####/....#/...#./..#../.#.../#..../#####",
	"0": ".###./#...#/#..##/#.#.#/##..#/#...#/.###.", "1": "..#../.##../..#../..#../..#../..#../.###.",
	"2": ".###./#...#/....#/...#./..#../.#.../#####", "3": "####./....#/....#/.###./....#/....#/####.",
	"4": "#...#/#...#/#...#/#####/....#/....#/....#", "5": "#####/#..../####./....#/....#/#...#/.###.",
	"6": ".###./#..../#..../####./#...#/#...#/.###.", "7": "#####/....#/...#./..#../.#.../.#.../.#...",
	"8": ".###./#...#/#...#/.###./#...#/#...#/.###.", "9": ".###./#...#/#...#/.####/....#/....#/.###.",
	".": "...../...../...../...../...../.##../.##..", ",": "...../...../...../...../.##../..#../.#...",
	"-": "...../...../...../#####/...../...../.....", ":": "...../.##../.##../...../.##../.##../.....",
	"!": "..#../..#../..#../..#../..#../...../..#..", "?": ".###./#...#/....#/...#./..#../...../..#..",
	"/": "....#/....#/...#./..#../.#.../#..../#....",
}
static var _glyph_cache: Dictionary = {}

static func default_config() -> Dictionary:
	return {"width": 210.0, "height": 297.0, "style": "letter", "density": 0.6, "embed": []}

static func glyph(ch: String) -> PackedStringArray:
	if _glyph_cache.is_empty():
		for key in FONT:
			_glyph_cache[key] = PackedStringArray(String(FONT[key]).split("/"))
	return _glyph_cache.get(ch, _glyph_cache["?"])

static func text_width(text: String, cell: float) -> float:
	return float(text.length()) * 6.0 * cell

# --- Templates: visual rules only ---------------------------------------------------------------------

static func _rule(style: String) -> Dictionary:
	match style:
		"diary":
			return {"mode": "hand", "ink": Color(0.1, 0.12, 0.3, 0.95), "cell": 0.95, "title": false, "ruled": true, "border": false, "blocks": ["para", "para", "para", "drawing", "symbols"], "signature": false, "stamp": false, "annotate": 0}
		"report":
			return {"mode": "printed", "ink": Color(0.1, 0.1, 0.12, 0.96), "cell": 0.85, "title": true, "ruled": false, "border": false, "blocks": ["para", "para", "diagram", "diagram", "symbols"], "signature": true, "stamp": true, "annotate": 0}
		"notes":
			return {"mode": "hand", "ink": Color(0.08, 0.08, 0.1, 0.95), "cell": 0.9, "title": false, "ruled": false, "border": false, "blocks": ["para", "diagram", "drawing", "symbols", "para"], "signature": false, "stamp": false, "annotate": 2}
		"map":
			return {"mode": "printed", "ink": Color(0.15, 0.12, 0.1, 0.95), "cell": 0.7, "title": true, "ruled": false, "border": true, "blocks": ["map", "map", "para"], "signature": false, "stamp": true, "annotate": 1}
		"historical":
			return {"mode": "printed", "ink": Color(0.22, 0.12, 0.06, 0.95), "cell": 0.95, "title": true, "ruled": false, "border": true, "blocks": ["para", "para", "para", "drawing"], "signature": true, "stamp": true, "annotate": 0}
		"personal":
			return {"mode": "hand", "ink": Color(0.18, 0.1, 0.1, 0.95), "cell": 1.05, "title": false, "ruled": false, "border": false, "blocks": ["para", "drawing", "para", "symbols"], "signature": true, "stamp": false, "annotate": 0}
		"mystery":
			return {"mode": "hand", "ink": Color(0.06, 0.06, 0.08, 0.96), "cell": 0.95, "title": false, "ruled": false, "border": false, "blocks": ["para", "symbols", "drawing", "diagram", "map"], "signature": false, "stamp": true, "annotate": 3}
	return {"mode": "printed", "ink": Color(0.1, 0.1, 0.14, 0.96), "cell": 0.9, "title": false, "ruled": false, "border": false, "blocks": ["para", "para", "para", "drawing"], "signature": true, "stamp": false, "annotate": 0}

# --- Composition -----------------------------------------------------------------------------------------

static func compose(config: Dictionary, doc_seed: int) -> Dictionary:
	var cfg: Dictionary = default_config()
	cfg.merge(config, true)
	var rng: RandomNumberGenerator = Seeds.rng(doc_seed)
	var W: float = cfg["width"]
	var H: float = cfg["height"]
	var style: String = String(cfg["style"])
	if style == "random" or not STYLES.has(style):
		style = STYLES[rng.randi_range(0, STYLES.size() - 1)]
	var rule: Dictionary = _rule(style)
	var density: float = clampf(float(cfg["density"]), 0.0, 1.0)
	var margin: float = rng.randf_range(16.0, 24.0)
	var ops: Array = []
	var ctx: Dictionary = {"rng": rng, "ops": ops, "x0": margin, "x1": W - margin, "y_max": H - margin - 24.0, "W": W, "H": H, "rule": rule}
	if rule["border"]:
		_border(ctx, margin)
	var y: float = margin
	if rule["title"]:
		y += _title(ctx, y)
	var guard: int = 0
	while y < float(ctx["y_max"]) - 16.0 and guard < 60:
		guard += 1
		if rng.randf() < (1.0 - density) * 0.5:
			y += rng.randf_range(8.0, 20.0)
			continue
		var blocks: Array = rule["blocks"]
		var kind: String = blocks[rng.randi_range(0, blocks.size() - 1)]
		var used: float = _place(ctx, kind, y, density)
		y += maxf(used, 8.0)
	if rule["signature"]:
		_signature(ctx)
	if rule["stamp"]:
		_stamp(ctx)
	for _i in range(int(rule["annotate"])):
		_annotation(ctx)
	if style == "mystery":
		_circle_words(ctx)
	var embed: Array = cfg["embed"]
	for i in range(embed.size()):
		var e: Dictionary = embed[i]
		ops.append({"t": "text", "x": float(e["x"]), "y": float(e["y"]), "cell": float(e.get("cell", 1.6)), "text": String(e["ch"]), "mode": "hand", "color": Color(0.45, 0.05, 0.05, 0.95), "slant": 0.12, "wobble": 0.08, "seed": Seeds.mix(doc_seed, 900 + i)})
	return {"style": style, "width": W, "height": H, "ops": ops, "seed": doc_seed}

static func _word(rng: RandomNumberGenerator) -> String:
	var w: String = ""
	for _i in range(rng.randi_range(1, 3)):
		w += SYLLABLES[rng.randi_range(0, SYLLABLES.size() - 1)]
	if rng.randf() < 0.08:
		w += str(rng.randi_range(1, 99))
	return w

static func _line(rng: RandomNumberGenerator, max_chars: int, fill: float) -> String:
	var target: int = maxi(3, int(float(max_chars) * fill))
	var text: String = ""
	while true:
		var w: String = _word(rng)
		var candidate: String = w if text.is_empty() else text + " " + w
		if candidate.length() > target or candidate.length() > max_chars:
			break
		text = candidate
	return text if not text.is_empty() else "OK"

static func _text_op(ctx: Dictionary, x: float, y: float, cell: float, text: String, mode: String, color: Color) -> Dictionary:
	var rng: RandomNumberGenerator = ctx["rng"]
	var op: Dictionary = {"t": "text", "x": x, "y": y, "cell": cell, "text": text, "mode": mode, "color": color, "slant": 0.0, "wobble": 0.0, "seed": rng.randi()}
	if mode == "hand":
		op["slant"] = rng.randf_range(0.08, 0.25)
		op["wobble"] = 0.12
	ctx["ops"].append(op)
	return op

static func _line_op(ctx: Dictionary, pts: PackedVector2Array, width: float, color: Color) -> void:
	ctx["ops"].append({"t": "line", "pts": pts, "w": width, "color": color})

static func _jit(rng: RandomNumberGenerator, p: Vector2, amount: float) -> Vector2:
	return p + Vector2(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount))

static func _border(ctx: Dictionary, margin: float) -> void:
	var W: float = ctx["W"]
	var H: float = ctx["H"]
	var color: Color = ctx["rule"]["ink"]
	var m: float = margin * 0.5
	for inset in [0.0, 2.2]:
		var r: Rect2 = Rect2(m + inset, m + inset, W - 2.0 * (m + inset), H - 2.0 * (m + inset))
		ctx["ops"].append({"t": "rect", "r": r, "w": 0.8 if inset == 0.0 else 0.3, "color": color})

static func _title(ctx: Dictionary, y: float) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var cell: float = 1.6
	var text: String = _word(rng)
	var second: String = _word(rng)
	if text_width(text + " " + second, cell) < float(ctx["x1"]) - float(ctx["x0"]):
		text += " " + second
	var x: float = (float(ctx["x0"]) + float(ctx["x1"]) - text_width(text, cell)) * 0.5
	_text_op(ctx, maxf(x, float(ctx["x0"])), y, cell, text, "printed", ctx["rule"]["ink"])
	_line_op(ctx, PackedVector2Array([Vector2(ctx["x0"], y + 7.0 * cell + 3.0), Vector2(ctx["x1"], y + 7.0 * cell + 3.0)]), 0.5, ctx["rule"]["ink"])
	return 7.0 * cell + 9.0

# One block placed at y. Returns the height used. Blocks that do not fit become a paragraph.
static func _place(ctx: Dictionary, kind: String, y: float, density: float) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var room: float = float(ctx["y_max"]) - y
	match kind:
		"drawing":
			var s: float = rng.randf_range(30.0, 52.0)
			if room >= s + 6.0:
				return _drawing(ctx, y, s)
		"diagram":
			if room >= 28.0:
				return _diagram(ctx, y)
		"map":
			var h: float = rng.randf_range(55.0, 85.0)
			if room >= h + 6.0:
				return _map(ctx, y, h)
		"symbols":
			if room >= 14.0:
				return _symbols(ctx, y)
	return _para(ctx, y, int(rng.randi_range(3, 6) * (0.5 + density)))

static func _para(ctx: Dictionary, y: float, lines_wanted: int) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var rule: Dictionary = ctx["rule"]
	var cell: float = rule["cell"]
	var line_h: float = cell * 10.0
	var n: int = mini(maxi(lines_wanted, 1), int((float(ctx["y_max"]) - y) / line_h))
	if n < 1:
		return float(ctx["y_max"]) - y + 1.0
	var x0: float = ctx["x0"]
	var x1: float = ctx["x1"]
	var max_chars: int = int((x1 - x0) / (6.0 * cell))
	for l in range(n):
		var fill: float = rng.randf_range(0.85, 1.0) if l < n - 1 else rng.randf_range(0.3, 0.8)
		_text_op(ctx, x0, y + float(l) * line_h, cell, _line(rng, max_chars, fill), rule["mode"], rule["ink"])
		if rule["ruled"]:
			var ry: float = y + float(l) * line_h + 8.6 * cell
			_line_op(ctx, PackedVector2Array([Vector2(x0, ry), Vector2(x1, ry)]), 0.25, Color(0.3, 0.4, 0.75, 0.4))
	return float(n) * line_h + rng.randf_range(4.0, 9.0)

static func _drawing(ctx: Dictionary, y: float, s: float) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var x0: float = ctx["x0"]
	var x1: float = ctx["x1"]
	var x: float = rng.randf_range(x0, maxf(x0, x1 - s))
	var color: Color = ctx["rule"]["ink"]
	match rng.randi_range(0, 3):
		0:
			var base: Rect2 = Rect2(x + s * 0.1, y + s * 0.4, s * 0.8, s * 0.55)
			_stroke(ctx, [base.position, base.position + Vector2(base.size.x, 0), base.end, base.position + Vector2(0, base.size.y), base.position], color)
			_stroke(ctx, [base.position + Vector2(-s * 0.05, 0), Vector2(x + s * 0.5, y + s * 0.05), base.position + Vector2(base.size.x + s * 0.05, 0)], color)
			_stroke(ctx, [Vector2(x + s * 0.42, y + s * 0.95), Vector2(x + s * 0.42, y + s * 0.65), Vector2(x + s * 0.58, y + s * 0.65), Vector2(x + s * 0.58, y + s * 0.95)], color)
		1:
			var c: Vector2 = Vector2(x + s * 0.5, y + s * 0.5)
			_circle_stroke(ctx, c, s * 0.42, color)
			_circle_stroke(ctx, c + Vector2(-s * 0.15, -s * 0.1), s * 0.05, color)
			_circle_stroke(ctx, c + Vector2(s * 0.15, -s * 0.1), s * 0.05, color)
			_stroke(ctx, [c + Vector2(-s * 0.2, s * 0.15), c + Vector2(-s * 0.08, s * 0.25), c + Vector2(s * 0.08, s * 0.25), c + Vector2(s * 0.2, s * 0.15)], color)
		2:
			_stroke(ctx, [Vector2(x + s * 0.5, y + s * 0.95), Vector2(x + s * 0.5, y + s * 0.55)], color)
			_circle_stroke(ctx, Vector2(x + s * 0.5, y + s * 0.35), s * 0.3, color)
			_stroke(ctx, [Vector2(x + s * 0.5, y + s * 0.8), Vector2(x + s * 0.65, y + s * 0.65)], color)
		_:
			var pts: Array = []
			for i in range(40):
				var a: float = float(i) * 0.4
				var r: float = s * 0.45 * float(i) / 40.0
				pts.append(Vector2(x + s * 0.5 + cos(a) * r, y + s * 0.5 + sin(a) * r))
			_stroke(ctx, pts, color)
	return s + 6.0

static func _stroke(ctx: Dictionary, pts: Array, color: Color) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var out := PackedVector2Array()
	for p in pts:
		out.append(_jit(rng, p, 0.5))
	_line_op(ctx, out, 0.55, color)

static func _circle_stroke(ctx: Dictionary, c: Vector2, r: float, color: Color) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var out := PackedVector2Array()
	var n: int = maxi(10, int(r * 2.0))
	for i in range(n + 1):
		var a: float = TAU * float(i) / float(n)
		out.append(c + Vector2(cos(a), sin(a)) * (r + rng.randf_range(-0.4, 0.4)))
	_line_op(ctx, out, 0.55, color)

static func _diagram(ctx: Dictionary, y: float) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var x0: float = ctx["x0"]
	var x1: float = ctx["x1"]
	var n: int = rng.randi_range(3, 4)
	var gap: float = 14.0
	var bw: float = ((x1 - x0) - gap * float(n - 1)) / float(n)
	var cell: float = 0.7
	var color: Color = ctx["rule"]["ink"]
	for i in range(n):
		var bx: float = x0 + float(i) * (bw + gap)
		ctx["ops"].append({"t": "rect", "r": Rect2(bx, y, bw, 16.0), "w": 0.5, "color": color})
		var label: String = _word(rng)
		while text_width(label, cell) > bw - 3.0:
			label = label.substr(0, label.length() - 1)
		_text_op(ctx, bx + (bw - text_width(label, cell)) * 0.5, y + 6.0, cell, label, "printed", color)
		if i < n - 1:
			var ax: float = bx + bw
			_line_op(ctx, PackedVector2Array([Vector2(ax, y + 8.0), Vector2(ax + gap, y + 8.0)]), 0.5, color)
			_line_op(ctx, PackedVector2Array([Vector2(ax + gap - 2.0, y + 6.0), Vector2(ax + gap, y + 8.0), Vector2(ax + gap - 2.0, y + 10.0)]), 0.5, color)
	return 16.0 + rng.randf_range(8.0, 14.0)

static func _map(ctx: Dictionary, y: float, h: float) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var x0: float = ctx["x0"]
	var x1: float = ctx["x1"]
	var color: Color = ctx["rule"]["ink"]
	ctx["ops"].append({"t": "rect", "r": Rect2(x0, y, x1 - x0, h), "w": 0.7, "color": color})
	var gx: float = x0 + 10.0
	while gx < x1:
		_line_op(ctx, PackedVector2Array([Vector2(gx, y), Vector2(gx, y + h)]), 0.2, Color(color.r, color.g, color.b, 0.3))
		gx += 10.0
	var gy: float = y + 10.0
	while gy < y + h:
		_line_op(ctx, PackedVector2Array([Vector2(x0, gy), Vector2(x1, gy)]), 0.2, Color(color.r, color.g, color.b, 0.3))
		gy += 10.0
	var river := PackedVector2Array()
	var ry: float = y + rng.randf_range(h * 0.2, h * 0.8)
	for i in range(12):
		river.append(Vector2(x0 + (x1 - x0) * float(i) / 11.0, clampf(ry + sin(float(i) * 0.8) * 6.0 + rng.randf_range(-2.0, 2.0), y + 2.0, y + h - 2.0)))
	_line_op(ctx, river, 1.1, Color(0.2, 0.3, 0.6, 0.7))
	var spots: Array = []
	for i in range(rng.randi_range(3, 4)):
		var p: Vector2 = Vector2(rng.randf_range(x0 + 10.0, x1 - 20.0), rng.randf_range(y + 8.0, y + h - 14.0))
		spots.append(p)
		_circle_stroke(ctx, p, 2.0, color)
		_text_op(ctx, p.x + 3.0, p.y - 3.0, 0.6, String.chr(65 + i), "printed", color)
	for i in range(spots.size() - 1):
		var a: Vector2 = spots[i]
		var b: Vector2 = spots[i + 1]
		var steps: int = maxi(2, int(a.distance_to(b) / 4.0))
		for s in range(steps):
			if s % 2 == 0:
				_line_op(ctx, PackedVector2Array([a.lerp(b, float(s) / float(steps)), a.lerp(b, float(s + 1) / float(steps))]), 0.6, Color(0.55, 0.1, 0.1, 0.9))
	var last: Vector2 = spots[spots.size() - 1]
	_line_op(ctx, PackedVector2Array([last + Vector2(-2.5, -2.5), last + Vector2(2.5, 2.5)]), 0.9, Color(0.6, 0.05, 0.05, 0.95))
	_line_op(ctx, PackedVector2Array([last + Vector2(-2.5, 2.5), last + Vector2(2.5, -2.5)]), 0.9, Color(0.6, 0.05, 0.05, 0.95))
	return h + 8.0

static func _symbols(ctx: Dictionary, y: float) -> float:
	var rng: RandomNumberGenerator = ctx["rng"]
	var x: float = ctx["x0"]
	var color: Color = ctx["rule"]["ink"]
	var n: int = rng.randi_range(5, 9)
	for _i in range(n):
		if x + 8.0 > float(ctx["x1"]):
			break
		var c: Vector2 = Vector2(x + 4.0, y + 5.0)
		match rng.randi_range(0, 3):
			0:
				_circle_stroke(ctx, c, 3.0, color)
			1:
				_stroke(ctx, [c + Vector2(-3, -3), c + Vector2(3, 3)], color)
				_stroke(ctx, [c + Vector2(-3, 3), c + Vector2(3, -3)], color)
			2:
				_stroke(ctx, [c + Vector2(0, -3.5), c + Vector2(3.5, 3), c + Vector2(-3.5, 3), c + Vector2(0, -3.5)], color)
			_:
				_stroke(ctx, [c + Vector2(-4, 0), c + Vector2(-2, -3), c + Vector2(0, 3), c + Vector2(2, -3), c + Vector2(4, 0)], color)
		x += 12.0
	return 14.0

static func _signature(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var x: float = float(ctx["x1"]) - 62.0
	var y: float = float(ctx["H"]) - 42.0
	var pts := PackedVector2Array()
	for i in range(16):
		x += rng.randf_range(2.5, 4.0)
		pts.append(Vector2(minf(x, float(ctx["x1"])), y + sin(float(i) * 1.3) * 4.0 + rng.randf_range(-1.0, 1.0)))
	_line_op(ctx, pts, 0.55, Color(0.08, 0.1, 0.35, 0.95))

static func _stamp(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var c: Vector2 = Vector2(rng.randf_range(float(ctx["x0"]) + 22.0, float(ctx["x1"]) - 22.0), rng.randf_range(float(ctx["H"]) * 0.55, float(ctx["H"]) - 46.0))
	var color: Color = Color(0.7, 0.12, 0.12, 0.8)
	ctx["ops"].append({"t": "circle", "c": c, "r": 14.0, "w": 0.9, "color": color})
	ctx["ops"].append({"t": "circle", "c": c, "r": 11.5, "w": 0.4, "color": color})
	var word: String = STAMPS[rng.randi_range(0, STAMPS.size() - 1)]
	var cell: float = 0.55
	_text_op(ctx, c.x - text_width(word, cell) * 0.5, c.y - 3.5 * cell, cell, word, "printed", color)

static func _annotation(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var word: String = _word(rng)
	var cell: float = 0.9
	var w: float = text_width(word, cell)
	var x: float = rng.randf_range(float(ctx["x0"]), float(ctx["x1"]) - w)
	var y: float = rng.randf_range(float(ctx["x0"]), float(ctx["y_max"]))
	var color: Color = Color(0.65, 0.1, 0.1, 0.9)
	_text_op(ctx, x, y, cell, word, "hand", color)
	_line_op(ctx, PackedVector2Array([Vector2(x, y + 8.5 * cell), Vector2(x + w, y + 8.5 * cell + rng.randf_range(-1.0, 1.0))]), 0.5, color)

static func _circle_words(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var texts: Array = []
	for op in ctx["ops"]:
		if op["t"] == "text":
			texts.append(op)
	if texts.is_empty():
		return
	for _i in range(2):
		var op: Dictionary = texts[rng.randi_range(0, texts.size() - 1)]
		var w: float = text_width(String(op["text"]), float(op["cell"]))
		_circle_stroke(ctx, Vector2(float(op["x"]) + w * rng.randf_range(0.2, 0.8), float(op["y"]) + 3.5 * float(op["cell"])), 9.0, Color(0.65, 0.1, 0.1, 0.85))

# --- Rendering -----------------------------------------------------------------------------------------

# Rasterises the composition to an RGBA ink layer: transparent background, ink only.
static func render_ink(comp: Dictionary, res_w: int) -> Image:
	var W: float = comp["width"]
	var H: float = comp["height"]
	var res_h: int = roundi(float(res_w) * H / W)
	var k: float = float(res_w) / W
	var ink: Ink = Ink.new(res_w, res_h)
	for op in comp["ops"]:
		match String(op["t"]):
			"text":
				_draw_text(ink, op, k)
			"line":
				var pts := PackedVector2Array()
				for p in op["pts"]:
					pts.append(p * k)
				ink.polyline(pts, float(op["w"]) * k, op["color"])
			"rect":
				var r: Rect2 = op["r"]
				var corners := PackedVector2Array([r.position * k, Vector2(r.end.x, r.position.y) * k, r.end * k, Vector2(r.position.x, r.end.y) * k, r.position * k])
				ink.polyline(corners, float(op["w"]) * k, op["color"])
			"circle":
				ink.circle_outline(Vector2(op["c"]) * k, float(op["r"]) * k, float(op["w"]) * k, op["color"])
	return ink.to_image()

static func _draw_text(ink: Ink, op: Dictionary, k: float) -> void:
	var cell: float = float(op["cell"]) * k
	var x: float = float(op["x"]) * k
	var y: float = float(op["y"]) * k
	var col: Color = op["color"]
	var hand: bool = String(op["mode"]) == "hand"
	var slant: float = float(op["slant"])
	var wobble: float = float(op["wobble"])
	var rng: RandomNumberGenerator = Seeds.rng(int(op["seed"]))
	var text: String = String(op["text"])
	for i in range(text.length()):
		var ch: String = text[i]
		if ch == " ":
			continue
		var rows: PackedStringArray = glyph(ch)
		var gx: float = x + float(i) * 6.0 * cell
		if not hand:
			for r in range(7):
				for c in range(5):
					if rows[r][c] == "#":
						ink.rect_fill(gx + float(c) * cell, y + float(r) * cell, gx + float(c + 1) * cell, y + float(r + 1) * cell, col)
			continue
		var gy: float = y + rng.randf_range(-wobble, wobble) * cell
		var c2: float = cell * (1.0 + rng.randf_range(-0.08, 0.08))
		var pts: Dictionary = {}
		for r in range(7):
			for c in range(5):
				if rows[r][c] == "#":
					pts[Vector2i(c, r)] = Vector2(gx + (float(c) + 0.5) * c2 + slant * float(6 - r) * c2 + rng.randf_range(-0.12, 0.12) * c2, gy + (float(r) + 0.5) * c2 + rng.randf_range(-0.12, 0.12) * c2)
		for key in pts:
			var p: Vector2 = pts[key]
			ink.disc(p.x, p.y, maxf(c2 * 0.38, 0.6), col)
			for step in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var other: Vector2i = key + step
				if pts.has(other):
					ink.line(p, pts[other], maxf(c2 * 0.7, 1.0), col)
