extends RefCounted
# Facade for the whole system. Keeps the three independent seeds, the configuration, the generated
# document, texture, tear pattern and puzzle state, and can save and load a puzzle (seeds + settings +
# state; the texture and tear are regenerated from the seeds, which are deterministic).
const Doc := preload("res://scripts/paper_puzzle/doc_gen.gd")
const Appearance := preload("res://scripts/paper_puzzle/appearance.gd")
const Tear := preload("res://scripts/paper_puzzle/tear_gen.gd")
const State := preload("res://scripts/paper_puzzle/puzzle_state.gd")
const Seeds := preload("res://scripts/paper_puzzle/pp_seeds.gd")

var config: Dictionary = default_config()
var seeds: Dictionary = {"document": 11, "appearance": 22, "tear": 33}
var composition: Dictionary = {}
var ink_image: Image
var texture_image: Image
var tear: Dictionary = {}
var state: State

static func default_config() -> Dictionary:
	return {
		"width": 210.0, "height": 297.0, "texture_width": 512,
		"style": "letter", "density": 0.6, "embed": [],
		"appearance": Appearance.default_params(),
		"tear": Tear.default_config(),
		"thickness": 0.4, "edge_jitter": 0.12,
		"snap_tolerance": 6.0, "rotation_tolerance_deg": 12.0,
	}

# Stage 1 and 2a: the document and its ink layer. Does not touch the paper look or the tear.
func generate_document() -> void:
	composition = Doc.compose({"width": config["width"], "height": config["height"], "style": config["style"], "density": config["density"], "embed": config["embed"]}, int(seeds["document"]))
	ink_image = Doc.render_ink(composition, int(config["texture_width"]))
	texture_image = null

# Stage 2b: the paper look baked with the ink into the one shared texture.
func generate_appearance() -> void:
	if ink_image == null:
		generate_document()
	texture_image = Appearance.bake(ink_image, config["appearance"], int(seeds["appearance"]))

# Stage 3: the tear pattern and a fresh scattered puzzle. Does not touch the texture.
func generate_fragments() -> bool:
	var tc: Dictionary = config["tear"].duplicate()
	tc["width"] = config["width"]
	tc["height"] = config["height"]
	tear = Tear.generate(tc, int(seeds["tear"]))
	if tear.is_empty():
		state = null
		return false
	state = State.new(tear, float(config["snap_tolerance"]), float(config["rotation_tolerance_deg"]))
	state.scatter(Seeds.mix(int(seeds["tear"]), 99))
	return true

func regenerate_all(with_texture: bool = true) -> bool:
	generate_document()
	if with_texture:
		generate_appearance()
	return generate_fragments()

func reset() -> void:
	if state != null:
		state.reset()

func reconstruct() -> void:
	if state != null:
		state.reconstruct()

# --- Save and load ---------------------------------------------------------------------------------------

static func _enc(v: Variant) -> Variant:
	if v is Color:
		var c: Color = v
		return {"_c": [c.r, c.g, c.b, c.a]}
	if v is Dictionary:
		var out: Dictionary = {}
		for k in v:
			out[k] = _enc(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for e in v:
			arr.append(_enc(e))
		return arr
	return v

static func _dec(v: Variant) -> Variant:
	if v is Dictionary:
		if v.has("_c") and v.size() == 1:
			var c: Array = v["_c"]
			return Color(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
		var out: Dictionary = {}
		for k in v:
			out[k] = _dec(v[k])
		return out
	if v is Array:
		var arr: Array = []
		for e in v:
			arr.append(_dec(e))
		return arr
	return v

func to_dict() -> Dictionary:
	return {"version": 1, "seeds": seeds.duplicate(), "config": _enc(config), "state": state.to_dict() if state != null else {}}

static func from_dict(data: Dictionary, with_texture: bool = true) -> RefCounted:
	var p = load("res://scripts/paper_puzzle/paper_puzzle.gd").new()
	var cfg: Dictionary = _dec(data["config"])
	p.config = default_config()
	p.config.merge(cfg, true)
	for k in ["document", "appearance", "tear"]:
		p.seeds[k] = int(data["seeds"][k])
	p.regenerate_all(with_texture)
	if p.state != null and not Dictionary(data.get("state", {})).is_empty():
		p.state.from_dict(data["state"])
	return p

func save_to(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	return true

static func load_from(path: String, with_texture: bool = true) -> RefCounted:
	if not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return null
	return from_dict(parsed, with_texture)
