extends RefCounted
## How the online features find the game server and what each bought skin looks like.
## Server address: env NEH_GAME_SERVER ("host" or "host:port"), else user://neh_cloud.cfg,
## else the deployment returned by GET /api/server, else DEFAULT_HOST.
const DEFAULT_HOST := ""
const DEFAULT_PORT := 7777
const API := "https://neh.astrialtech.com"
const DEFAULT_SKIN := "skin-mac-dinh"
# Shop item ids (seeds/shop_items.json in neh-school-cloud) map to a Rocketbox look.
const SKINS := {
	"skin-mac-dinh": {"name": "Học sinh NEH", "look": "Male_Child_01"},
	"skin-hoc-tro": {"name": "Đồng phục nữ sinh", "look": "Female_Child_01"},
	"skin-lop-truong": {"name": "Áo lớp trưởng", "look": "Male_Adult_01"},
	"skin-phong-vien": {"name": "Áo cô phóng viên", "look": "Female_Adult_02"},
	"skin-giao-vien": {"name": "Áo giáo viên mới", "look": "Female_Adult_12"},
	"skin-thay-giao": {"name": "Áo thầy dự bị", "look": "Male_Adult_14"},
	"skin-tham-tu": {"name": "Áo nhà điều tra", "look": "Female_Adult_07"},
	# The two characters whose look is not on sale yet (the web store's "Nhân vật" collection);
	# sold once neh-school-cloud seeds them (docs/store_character_skins.json).
	"skin-bo-to": {"name": "Bơ Tồ", "look": "Male_Adult_08"},
	"skin-bac-bao-ve": {"name": "Bác bảo vệ", "look": "Security_Male_01"},
	# Seasonal: Male_Adult_14 in a red suit, hat and beard (humanoid_model.gd "santa").
	"skin-ong-gia-noel": {"name": "Ông già Noel", "look": "Male_Adult_14:santa"},
}

# The skin last worn, kept on this machine so the town's rider (town_world.gd) wears it at once,
# without waiting for the cloud. Written wherever a skin is put on or the account is read.
static var worn_path := "user://worn_skin.cfg"
static var _worn := ""

static func worn() -> String:
	if _worn == "":
		var file := ConfigFile.new()
		_worn = str(file.get_value("skin", "worn", DEFAULT_SKIN)) if file.load(worn_path) == OK else DEFAULT_SKIN
	return _worn

static func remember(item_id: String) -> void:
	if item_id == "" or item_id == worn():
		return
	_worn = item_id
	var file := ConfigFile.new()
	file.set_value("skin", "worn", item_id)
	file.save(worn_path)

static func skin_info(item_id: String) -> Dictionary:
	if SKINS.has(item_id):
		return SKINS[item_id]
	return SKINS[DEFAULT_SKIN]

static func look(item_id: String) -> String:
	return str(skin_info(item_id).get("look", "Male_Child_01"))

static func skin_name(item_id: String) -> String:
	return str(skin_info(item_id).get("name", "Học sinh NEH"))

static func host_port() -> Array:
	var env := OS.get_environment("NEH_GAME_SERVER").strip_edges()
	if env != "":
		return split_host(env)
	var cfg := ConfigFile.new()
	if cfg.load("user://neh_cloud.cfg") == OK:
		var saved := str(cfg.get_value("cloud", "game_server", "")).strip_edges()
		if saved != "":
			return split_host(saved)
	return [DEFAULT_HOST, DEFAULT_PORT]

# A server named by hand is used as it is: the cloud's own is neither asked about nor woken.
static func named_by_hand() -> bool:
	var cfg := ConfigFile.new()
	return OS.get_environment("NEH_GAME_SERVER").strip_edges() != "" or cfg.load("user://neh_cloud.cfg") == OK and str(cfg.get_value("cloud", "game_server", "")).strip_edges() != ""

static func split_host(text: String) -> Array:
	var host := text
	var port := DEFAULT_PORT
	if text.contains(":"):
		var parts := text.split(":")
		host = parts[0]
		port = int(parts[1])
	return [host, port]
