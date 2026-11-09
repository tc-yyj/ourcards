extends RefCounted
class_name ArtAssets
const Proportions = preload("res://scripts/ui/role_proportions.gd")
const NightCatalog = preload("res://scripts/ui/night_art_catalog.gd")
## UI art only. Missing and future content falls back to the native UI drawings.

const ROOT := "res://assets/art_ui027/"
const SOYO_CARD_NAMES := {"0103201":"长期素食","0103202":"伯爵红茶","0103203":"跟我回去！","0103301":"惊世一跪","0103101":"为什么要演奏春日影！","0103204":"飞鸟山战役","0103102":"熬夜","0103302":"魔法少女！变身","0103205":"欧内该！瓦达西，","0103206":"复式高层，望海临江","0103199":"魔法少女！飞踢"}
const SOYO_CARD_REF_FILES := {"0103201":"SOYO-REF-0103201-v02.png","0103202":"SOYO-REF-0103202-v02.jpg","0103203":"SOYO-REF-0103203-v02.png","0103301":"SOYO-REF-0103301-v02.png","0103101":"SOYO-REF-0103101-v02.png","0103204":"SOYO-REF-0103204-v02.png","0103102":"SOYO-REF-0103102-v02.jpg","0103302":"SOYO-REF-0103302-v02.png","0103205":"SOYO-REF-0103205-v02.png","0103206":"SOYO-REF-0103206-v02.png","0103199":"SOYO-REF-0103199-v02.png"}
const POLISH_CARD_REFS := {"0100101":{"name":"邦邦？启动！","file":"CARD-0100101-START-v01.png"},"0100201":{"name":"格挡","file":"CARD-0100201-GUARD-v01.png"},"0100211":{"name":"那我呢？","file":"APPROVED-0100211-v01.png"},"0100213":{"name":"人生还长，总能重来","file":"APPROVED-0100213-v01.png"},"0100302":{"name":"我们是MyGO！","file":"APPROVED-0100302-v01.png"},"0104102":{"name":"猫，猫，猫","file":"APPROVED-0104102-v01.png"},"0104105":{"name":"无趣的女孩子","file":"APPROVED-0104105-v01.png"},"0104301":{"name":"猫猫只想爽弹","file":"APPROVED-0104301-v01.png"},"0105201":{"name":"拉黑恶评","file":"RENAME-0105201-LAHEI-v02.png"},"0105205":{"name":"打工夜班","file":"UI-B001_0105205_夜班_动画风格协调_v01.png"}}
const OTHER_CARD_REFS := {
	"0100202":{"name":"你听我解释！","file":"CARD-REF-0100202-v04.png"},
	"0100206":{"name":"客服小祥","file":"CARD-REF-0100206-v04.png"},
	"0100207":{"name":"迷子集合","file":"CARD-REF-0100207-v04.png"},
	"0100301":{"name":"一辈子警察","file":"CARD-REF-0100301-v04.png"},
	"0101102":{"name":"千里追杀！","file":"CARD-REF-0101102-v04.png"},
	"0101103":{"name":"我会唱出来","file":"CARD-REF-0101103-v04.png"},
	"0101104":{"name":"一辈子组乐队","file":"CARD-REF-0101104-v04.png"},
	"0101201":{"name":"小石头！","file":"CARD-REF-0101201-v04.png"},
	"0101202":{"name":"灯的诗集","file":"CARD-REF-0101202-v04.png"},
	"0102101":{"name":"是又怎样！","file":"CARD-REF-0102101-v04.png"},
	"0102104":{"name":"对哈五分钟","file":"CARD-REF-0102104-v04.jpg"},
	"0102199":{"name":"哈！","file":"CARD-REF-0102199-v04.jpg"},
	"0102202":{"name":"伦敦归来","file":"CARD-REF-0102202-v04.png"},
	"0102204":{"name":"黑框眼镜","file":"CARD-REF-0102204-v04.png"},
	"0104101":{"name":"有趣的女人","file":"CARD-REF-0104101-v04.png"},
	"0104201":{"name":"抹茶芭菲！","file":"CARD-REF-0104201-v04.jpg"},
	"0105101":{"name":"压力怪","file":"CARD-REF-0105101-v04.png"},
	"0105103":{"name":"对哈！","file":"CARD-REF-0105103-v04.jpg"},
	"0105202":{"name":"蛤？！","file":"CARD-REF-0105202-v04.jpg"},
	"0105203":{"name":"不准碰灯！","file":"CARD-REF-0105203-v04.jpg"},
	"0105206":{"name":"竟敢无视灯!!!","file":"CARD-REF-0105206-v04.png"},
}
const ROLES := {
	"0201101": "tomori", "0202101": "anon", "0203101": "soyo",
	"0204101": "rana", "0205101": "taki",
}
const ICON_ALIASES := {
	"hp": "heart", "block": "shield", "gold": "coin", "relic": "bag",
	"deck": "cards", "draw": "cards", "discard": "cards", "exhaust": "cards",
	"remove": "trash", "trial": "music", "ensemble": "music", "supply": "chest",
	"victory": "check", "defeat": "close", "continue": "arrow",
}
static var _textures: Dictionary = {}
static var _portraits: Dictionary = {}
static var _night_catalog: Dictionary = {}
static var _night_catalog_loaded := false

static func night_catalog() -> Dictionary:
	if not _night_catalog_loaded:
		_night_catalog_loaded = true
		_night_catalog = NightCatalog.DATA.duplicate(true)
	return _night_catalog

static func cat_texture(breed_id: String) -> Texture2D:
	return _texture(str(night_catalog().get("cats", {}).get(breed_id, {}).get("head", "")))

static func cat_mark(breed_id: String) -> Texture2D:
	return _texture(str(night_catalog().get("cats", {}).get(breed_id, {}).get("mark", "")))

static func form_path(role_id: String) -> String:
	var entry: Dictionary = night_catalog().get("forms", {}).get(role_id, {})
	var path := str(entry.get("path", ""))
	return path if path.begins_with("res://assets/art") else ""

static func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[path] as Texture2D

static func role_texture(id: String) -> Texture2D:
	if not ROLES.has(id):
		return null
	return _texture(ROOT + str(ROLES[id]) + ".png")

static func portrait_texture(id: String) -> Texture2D:
	if _portraits.has(id):
		return _portraits[id] as Texture2D
	var source := role_texture(id)
	if source == null:
		return null
	var portrait := AtlasTexture.new()
	portrait.atlas = source
	portrait.region = Proportions.portrait_region(id)
	portrait.filter_clip = true
	_portraits[id] = portrait
	return portrait

static func icon(key: String) -> Texture2D:
	var clean := key.to_lower().replace("status_", "").trim_prefix("ico_")
	if clean in ["strength", "exposed", "weaken", "counter", "cats", "pressure", "sealed"]:
		return _texture(ROOT + "status/ICO_status_" + clean + "_v01.svg")
	clean = str(ICON_ALIASES.get(clean, clean))
	return _texture(ROOT + "icons/" + clean + ".svg")

static func relic_texture(id: String) -> Texture2D:
	return _texture(ROOT + "ticket.png") if id == "0402101" else null

static func ink_icon(key: String) -> Texture2D:
	var clean := str(ICON_ALIASES.get(key.to_lower(), key.to_lower()))
	return _texture(ROOT + "icons_ink/" + clean + ".svg")

static func _card_art_base_name(name: String) -> String:
	# Only the standard trailing upgrade marker is normalized; names still gate IDs.
	return name.trim_suffix("+") if name.ends_with("+") else name

static func card_texture(card: Dictionary) -> Texture2D:
	if card.get("illustration_texture") is Texture2D:
		return card.get("illustration_texture") as Texture2D
	var id := str(card.get("id", card.get("card_id", "")))
	var raw_name := str(card.get("name", ""))
	var base_name := _card_art_base_name(raw_name)
	if POLISH_CARD_REFS.has(id):
		var polish_ref: Dictionary = POLISH_CARD_REFS[id]
		if base_name == str(polish_ref.name):
			return _texture("res://assets/art_polish_20261109/"+str(polish_ref.file))
	if OTHER_CARD_REFS.has(id):
		var other_ref: Dictionary = OTHER_CARD_REFS[id]
		if base_name == str(other_ref.name):
			return _texture("res://assets/art_other_card_ref_20261109_v04/"+str(other_ref.file))
	if SOYO_CARD_NAMES.has(id) and base_name == str(SOYO_CARD_NAMES[id]):
		return _texture("res://assets/art_soyo_card_ref_20261108_v02/"+str(SOYO_CARD_REF_FILES[id]))
	if id == "0103199":
		var form_art: Dictionary = night_catalog().get("cards", {}).get("0103199", {})
		var form_art_path := str(form_art.get("path", ""))
		if form_art_path.begins_with("res://assets/art"): return _texture(form_art_path)
	var entry: Dictionary = night_catalog().get("cards", {}).get(id, {})
	var path := str(entry.get("path", ""))
	var names: Array = entry.get("card_names", [])
	var name_matches := names.is_empty() or base_name in names
	if path.begins_with("res://assets/art") and name_matches:
		return _texture(path)
	# The old score-handover illustration was authored for the old card topic.
	# A user-renamed/reworked card must not silently inherit that subject by ID.
	return _texture(ROOT + "soyo-card.png") if id == "0103201" and str(card.get("name", "")) == "我什么都愿意做" else null

static func background_texture() -> Texture2D:
	return _texture(ROOT + "room.png")

static func enemy_texture(id: String) -> Texture2D:
	return _texture(ROOT + "waiter.png") if id == "0501101" else null
