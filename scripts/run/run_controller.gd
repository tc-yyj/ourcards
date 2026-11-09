extends RefCounted
class_name RunController

signal changed

const MapGenerator = preload("res://scripts/run/map_generator.gd")
const Combat = preload("res://scripts/combat/combat_model.gd")
const Profiles = preload("res://scripts/content_profiles.gd")
const NightRun = preload("res://scripts/run/night_run_rules.gd")
const SAVE_PATH := "user://ourcards_run_v1.json"
const SAVE_VERSION := 1

var content: Dictionary = {}
var defaults: Dictionary = {}
var screen: String = "title"
var message: String = ""
var party: Array = []
var deck: Array = []
var relics: Array = []
var records: Array = []
var upgraded_roles: Array = []
var stage: int = 1
var step: int = 0
var hp: int = 80
var max_hp: int = 80
var route: Array = []
var history: Array = []
var options: Array = []
var model = null
var current_node: Dictionary = {}
var seed_value: int = 1
var battles_won: int = 0
var persistence_enabled: bool = true
var save_path: String = SAVE_PATH
var last_battle_stats: Dictionary = {}
var _uid: int = 0
var _cards: Dictionary = {}
var _characters: Dictionary = {}
var _relics: Dictionary = {}
var _records: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _reward_destination: String = "map"
var _extra_recruit_id: String = ""
var _stage_boss_won: bool = false
var event_state: Dictionary = {}
var seen_events: Array = []
var pending_trial_cards: Array = []
var _events: Dictionary = {}
var supply_completed: bool = true
var pending_acquisition: Array = []
var acquisition_title: String = "获得物品"
var map_profile: String = "ensemble36_v1"
var generator_version: String = "ensemble36_v1"
var map_generation_report: Dictionary = {}
var gold: int = 0
var gold_history: Array = []
var shop_state: Dictionary = {}
var normal_encounters: int = 0
var stage_normal_encounters: int = 0
var _map_rng := RandomNumberGenerator.new()
var _enemy_rng := RandomNumberGenerator.new()
var run_rules_profile: String = "legacy_v04"
var content_rules_profile: String = "legacy_v04"
var experimental_rules: Dictionary = {}
var recruit_plan: Dictionary = {}
var last_recruit_summary: Dictionary = {}
var _last_recruit_txn: String = ""
var night_boss_ids: Dictionary = {}
var night_reward_state: Dictionary = {}


func _init() -> void:
	content = _read_json("res://data/generated/content.json")
	defaults = _read_json("res://data/run_defaults.json")
	for event in _read_json("res://data/events.json").get("events", []):
		_events[str(event.id)] = event
	for card in content.get("cards", []):
		_cards[str(card.id)] = card
	for character in content.get("characters", []):
		_characters[str(character.id)] = character
	for relic in content.get("relics", []):
		_relics[str(relic.id)] = relic
	for record in content.get("records", []):
		_records[str(record.id)] = record


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("缺少配置文件：" + path)
		return {}
	var value = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}


func show_selection() -> void:
	begin_journey()


func start_new(role_id: String, custom_seed: int = 0) -> void:
	if not _characters.has(role_id):
		return
	_reset_journey(custom_seed)
	_grant_initial_loadout(role_id)
	save_game()
	changed.emit()


func begin_journey(custom_seed: int = 0) -> void:
	_reset_journey(custom_seed)
	supply_completed = false
	screen = "map"
	message = "从地图最下方的集合补给点出发：选择首发角色，领取8张初始牌与补给。"
	save_game()
	changed.emit()


func _reset_journey(custom_seed: int) -> void:
	night_boss_ids = {}
	night_reward_state = {}
	seed_value = custom_seed if custom_seed != 0 else int(Time.get_unix_time_from_system())
	_rng.seed = seed_value + 700001
	_map_rng.seed = seed_value + 300007
	_enemy_rng.seed = seed_value + 900001
	map_profile = str(defaults.get("map_profile", "ensemble36_v1"))
	if map_profile != "legacy7": map_profile = "ensemble36_v1"
	run_rules_profile = str(defaults.get("run_rules_profile", "v05"))
	if run_rules_profile != "v05": run_rules_profile = "legacy_v04"
	content_rules_profile = str(defaults.get("content_rules_profile", "v054")) if run_rules_profile == "v05" else "legacy_v04"
	if run_rules_profile == "v05" and not content_rules_profile in ["v05", "v052", "v054", "night_v1"]: content_rules_profile = "v054"
	experimental_rules = defaults.get("experimental_rules", {}).duplicate(true)
	if not experimental_rules.has("recruitment"): experimental_rules["recruitment"] = "v05"
	if not experimental_rules.has("signature"): experimental_rules["signature"] = "v05"
	if not experimental_rules.has("mechanics_options"): experimental_rules["mechanics_options"] = {}
	recruit_plan = {}
	last_recruit_summary = {}
	_last_recruit_txn = ""
	generator_version = map_profile
	gold = 0
	gold_history = []
	shop_state = {}
	normal_encounters = 0
	stage_normal_encounters = 0
	party = []
	deck = []
	relics = []
	records = []
	upgraded_roles = []
	stage = 1
	step = 0
	_uid = 0
	battles_won = 0
	history = []
	model = null
	current_node = {}
	_stage_boss_won = false
	event_state = {}
	seen_events = []
	pending_trial_cards = []
	pending_acquisition = []
	acquisition_title = "获得物品"
	supply_completed = true
	_reward_destination = "map"
	_extra_recruit_id = ""
	options = []
	max_hp = int(defaults.get("initial_hp", 80))
	hp = max_hp
	route = _make_route()


func preview_initial_cards(role_id: String) -> Array:
	if not _characters.has(role_id):
		return []
	var result: Array = []
	for index in range(int(defaults.get("initial_attack_copies", 4))):
		result.append(_card_preview("0100101"))
	for index in range(int(defaults.get("initial_defend_copies", 4))):
		result.append(_card_preview("0100201"))
	var starters := _role_card_ids(role_id, 1)
	var preferred: Array = defaults.get("initial_role_card_ids", {}).get(role_id, [])
	if not preferred.is_empty():
		var legal: Array = preferred.filter(func(id): return starters.has(str(id)))
		if not legal.is_empty():
			starters = legal
	for index in range(mini(int(defaults.get("initial_role_cards", 4)), starters.size())):
		result.append(_card_preview(str(starters[index])))
	return result


func get_initial_preview(role_id: String) -> Array:
	return preview_initial_cards(role_id)


func choose_initial_role(role_id: String) -> void:
	if screen != "choose" or supply_completed or stage != 1 or not party.is_empty() or not _characters.has(role_id):
		return
	_grant_initial_loadout(role_id)
	save_game()
	changed.emit()


func _grant_initial_loadout(role_id: String) -> void:
	party = [role_id]
	records = defaults.get("initial_records", []).duplicate()
	acquisition_title = "首发补给 · " + str(get_character(role_id).get("name", role_id))
	if map_profile != "legacy7": _gain_gold(int(defaults.get("initial_gold", 70)), "首发补给")
	for item in preview_initial_cards(role_id):
		_add_card(str(item.id), false, "首发补给")
	for id in records:
		_queue_acquisition("record", str(id), {}, "new", "首发补给")
	for id in defaults.get("initial_relics", []):
		_gain_relic(str(id), "首发补给")
	supply_completed = true
	options = []
	screen = "map"
	message = "第一位面 · 登上弦卷家的游艇，寻找合奏的节拍。"
	history.append("以%s开始旅程" % get_character(role_id).get("name", role_id))


func get_card(entry) -> Dictionary:
	var id: String = str(entry.get("id", "")) if entry is Dictionary else str(entry)
	var card: Dictionary = _definition_for_run(_cards.get(id, {}))
	if entry is Dictionary and bool(entry.get("upgraded", false)):
		card["name"] = str(card.get("name", "")) + "+"
		card["operations"] = card.get("upgrade_operations", card.get("operations", [])).duplicate(true)
		card["description"] = card.get("description_upgraded", card.get("description", card.get("source_description", "")))
		card["cost"] = card.get("cost_upgraded", card.get("cost", 1))
	if content_rules_profile == "night_v1" and run_rules_profile == "v05": card = Profiles.combo_display(card,entry is Dictionary and bool(entry.get("upgraded",false)),party,upgraded_roles)
	return card


func get_character(id: String, profile_override: String = "") -> Dictionary:
	return _definition_for_run(_characters.get(id, {}), profile_override)


func get_bond(id: String) -> Dictionary:
	for bond in _content_entries("bonds"):
		if str(bond.get("id", "")) == id: return _definition_for_run(bond)
	return {}


func _definition_for_run(definition: Dictionary, profile_override: String = "") -> Dictionary:
	var profile := profile_override if not profile_override.is_empty() else ("legacy_v04" if run_rules_profile != "v05" else content_rules_profile)
	return Profiles.definition(definition,profile)


func _content_entries(category: String, profile_override: String = "") -> Array:
	var profile := profile_override if not profile_override.is_empty() else ("legacy_v04" if run_rules_profile != "v05" else content_rules_profile)
	var entries: Array = []
	for entry in content.get(category,[]):
		if Profiles.enabled(entry,profile): entries.append(Profiles.definition(entry,profile))
	return entries


func _uses_recruit_draft() -> bool:
	return run_rules_profile == "v05" and str(experimental_rules.get("recruitment", "v05")) == "v05"


func _uses_early_signature() -> bool:
	return run_rules_profile == "v05" and str(experimental_rules.get("signature", "v05")) == "v05"


func get_relic(id: String) -> Dictionary:
	return _relics.get(id, {})


func get_record(id: String) -> Dictionary:
	return _records.get(id, {})


func get_party_bonds() -> Array:
	var result: Array = []
	for bond in _content_entries("bonds"):
		var definition := _definition_for_run(bond)
		if _has_owners(definition.get("owner_ids", [])):
			result.append(definition)
	return result


func _has_owners(ids: Array) -> bool:
	for id in ids:
		if not party.has(str(id)):
			return false
	return true


func _card_preview(id: String, disposition: String = "new", entry: Dictionary = {}) -> Dictionary:
	var result := entry.duplicate(true)
	result["id"] = id
	result["upgraded"] = bool(result.get("upgraded", false))
	result["temporary"] = disposition == "borrowed" or (disposition != "retained" and bool(entry.get("temporary", false)))
	result["kind"] = "card"
	result["disposition"] = disposition
	result["acquisition_kind"] = "added" if disposition == "new" else disposition
	result["display_label"] = str({"new": "新增卡牌", "borrowed": "试演借牌", "retained": "试演转正", "upgraded": "卡牌升级", "reused": "沿用已有牌 · 未新增"}.get(disposition, "卡牌"))
	return result


func _acquisition_source() -> String:
	var event_id := str(event_state.get("id", ""))
	if _events.has(event_id):
		return "第%d位面 · 第%d关 · 事件「%s」" % [stage, step + 1, str(_events[event_id].get("name", "事件"))]
	if _reward_destination == "recruit_bonus" and not _extra_recruit_id.is_empty():
		return "遗物「再办一场Live！」 · %s入队补给" % str(get_character(_extra_recruit_id).get("name", _extra_recruit_id))
	if screen == "recruit":
		return "第%d位面 · 入队补给" % stage
	if str(current_node.get("type", "")) == "trial":
		return "第%d位面 · %s" % [stage, "合奏排练" if stage >= 3 else "回忆长廊"]
	if not current_node.is_empty():
		return "第%d位面 · 第%d关 · %s" % [stage, int(current_node.get("step", step)) + 1, _node_title(str(current_node.get("type", "")))]
	return "第%d位面 · 集合补给" % stage


func _queue_acquisition(kind: String, id: String, entry: Dictionary = {}, disposition: String = "new", source: String = "") -> void:
	var item := _card_preview(id, disposition, entry) if kind == "card" else {"kind": kind, "id": id, "disposition": disposition, "acquisition_kind": "added" if disposition == "new" else disposition}
	var definition: Dictionary = {}
	match kind:
		"card": definition = get_card(item)
		"relic":
			definition = get_relic(id)
			item["display_label"] = "获得遗物"
		"record":
			definition = get_record(id)
			item["display_label"] = "获得唱片"
		"role_upgrade":
			definition = get_character(id)
			item["display_label"] = "专武升阶"
			item["description"] = "该角色专武已升阶；一对角色均完成专武升阶后，对应羁绊升级。"
	item["source"] = _acquisition_source() if source.is_empty() else source
	item["name"] = str(definition.get("name", id))
	if not item.has("description"):
		item["description"] = str(definition.get("description", definition.get("source_description", "")))
	if kind == "card":
		item["entry"] = {"id": id, "uid": int(item.get("uid", 0)), "upgraded": bool(item.get("upgraded", false)), "temporary": bool(item.get("temporary", false))}
	pending_acquisition.append(item)
	if pending_acquisition.size() == 1 and not str(source).begins_with("首发"):
		acquisition_title = "获得物品 · " + str(item.source)


func acknowledge_acquisition() -> void:
	if pending_acquisition.is_empty():
		return
	pending_acquisition = []
	acquisition_title = "获得物品"
	save_game()
	changed.emit()


func _add_card(id: String, temporary: bool = false, source: String = "") -> void:
	if not _permanent_card_allowed({"id":id}):
		return
	_uid += 1
	var entry := {"id": id, "uid": _uid, "upgraded": false, "temporary": temporary}
	deck.append(entry)
	_queue_acquisition("card", id, entry, "borrowed" if temporary else "new", source)


func _role_card_ids(role_id: String, at_stage: int = -1) -> Array:
	var result: Array = []
	var max_stage := stage if at_stage < 0 else at_stage
	for card in _content_entries("cards"):
		var definition := get_card(str(card.id))
		var owners: Array = definition.get("owner_ids", [])
		if owners.size() == 1 and str(owners[0]) == role_id and not bool(definition.get("generated", false)) and int(definition.get("min_stage", 1)) <= max_stage:
			result.append(str(card.id))
	return result


func _make_legacy_route() -> Array:
	var result: Array = []
	var length := 7
	for row in range(length):
		var kinds: Array = []
		if row == length - 1:
			kinds = ["boss"]
		elif row == int(defaults.get("audition_step", 3)):
			kinds = ["trial"]
		elif row == 0:
			kinds = ["battle", "battle"]
		elif row == length - 2:
			kinds = ["rest", "elite"]
		else:
			var choices := ["event", "rest", "elite"]
			kinds = ["battle", "event", choices[_rng.randi_range(0, choices.size() - 1)]]
		var branches: Array = []
		for column in range(kinds.size()):
			var kind: String = str(kinds[column])
			var node := {"id": "stage%d_step%d_%d" % [stage, row, column], "type": kind, "title": _node_title(kind), "description": _node_description(kind), "step": row, "column": column, "visited": false, "next_ids": [], "progress": (stage - 1) * length + row + 1}
			if kind == "battle":
				var normal_enemies: Array = _content_entries("enemies").filter(func(enemy): return str(enemy.get("tier", "normal")) == "normal")
				if not normal_enemies.is_empty():
					var opponent: Dictionary = normal_enemies[posmod(seed_value + row + stage + column, normal_enemies.size())]
					node["enemy_id"] = str(opponent.id)
					node["title"] += " · " + str(opponent.name)
					node["description"] += "\n对手：%s。%s" % [str(opponent.name), str(opponent.get("intent_description", ""))]
			if kind in ["battle", "elite", "boss"]:
				node["encounter"] = _make_encounter(kind, int(node.progress), str(node.get("enemy_id", "")), column)
				var names: Array = []
				for item in node.encounter:
					for enemy in _content_entries("enemies"):
						if str(enemy.id) == str(item.id):
							names.append(str(enemy.name))
				node["description"] += "\n阵容：%s（%d名敌人）。" % ["、".join(names), names.size()]
			branches.append(node)
		result.append(branches)
	_connect_route(result)
	return result


func stage_length(at_stage: int = -1) -> int:
	var act := stage if at_stage < 0 else at_stage
	return 7 if map_profile == "legacy7" else int([10, 13, 13][clampi(act - 1, 0, 2)])


func total_node_count() -> int:
	return 21 if map_profile == "legacy7" else 36


func global_node_index() -> int:
	var progress := step + 1
	for act in range(1, stage): progress += stage_length(act)
	return progress


func combat_progress_index() -> int:
	if map_profile == "legacy7": return (stage - 1) * 7 + step + 1
	return clampi((stage - 1) * 7 + 1 + int(round(float(step) * 6.0 / float(maxi(1, stage_length() - 1)))), 1, 21)


func get_boss_preview() -> Dictionary:
	if NightRun.enabled(self):
		var definition: Dictionary = NightRun.boss(self)
		return {"id":str(definition.id),"name":str(definition.name),"description":str(definition.get("intent_description","")),"floor":stage_length()} if not definition.is_empty() else {}
	var pool: Array = _content_entries("enemies").filter(func(enemy): return str(enemy.get("tier", "normal")) == "boss")
	if pool.is_empty(): return {}
	var enemy: Dictionary = pool[(stage - 1) % pool.size()]
	return {"id": str(enemy.id), "name": str(enemy.name), "description": str(enemy.get("intent_description", "观察首领意图，预留防御、回复与爆发。")), "floor": stage_length()}


func _make_route() -> Array:
	if map_profile == "legacy7": return _make_legacy_route()
	var generator := MapGenerator.new()
	var result: Array = generator.generate(int(_map_rng.randi()), stage)
	map_generation_report = generator.last_report.duplicate(true)
	var offset := 0
	for act in range(1, stage): offset += stage_length(act)
	for row in result:
		for node in row:
			node["progress"] = offset + int(node.step) + 1
			node["title"] = _node_title(str(node.type))
			node["description"] = _node_description(str(node.type))
			if str(node.type) in ["battle", "elite", "boss"]:
				node["encounter"] = _make_encounter(str(node.type), int(node.progress), "", int(node.column))
				var names: Array = []
				for item in node.encounter:
					for enemy in _content_entries("enemies"):
						if str(enemy.id) == str(item.id): names.append(str(enemy.name))
				node["description"] += "\n对手：" + "、".join(names) + "。"
	return result


func _connect_route(rows: Array) -> void:
	# Stable links are part of the save. Each node has an exit and an entrance;
	# outer branches remain distinct until the guaranteed trial/boss merge.
	for row_index in range(rows.size() - 1):
		var current: Array = rows[row_index]
		var following: Array = rows[row_index + 1]
		for node in current:
			node["next_ids"] = []
		for column in range(current.size()):
			var destination := int(round(float(column) * (following.size() - 1) / maxi(1, current.size() - 1)))
			current[column].next_ids.append(str(following[destination].id))
			if following.size() > 1 and _rng.randf() < 0.45:
				var adjacent := clampi(destination + (1 if column % 2 == 0 else -1), 0, following.size() - 1)
				if not current[column].next_ids.has(str(following[adjacent].id)):
					current[column].next_ids.append(str(following[adjacent].id))
		for destination in range(following.size()):
			if not current.any(func(node): return node.next_ids.has(str(following[destination].id))):
				var origin := int(round(float(destination) * (current.size() - 1) / maxi(1, following.size() - 1)))
				current[origin].next_ids.append(str(following[destination].id))


func get_map_edges() -> Array:
	var result: Array = []
	if not route.is_empty():
		for node in route[0]:
			result.append({"from": "supply_%d" % stage, "to": str(node.id)})
	for row in route:
		for node in row:
			for id in node.get("next_ids", []):
				result.append({"from": str(node.id), "to": str(id)})
	return result


func _node_available(node: Dictionary) -> bool:
	if screen != "map" or not supply_completed or int(node.step) != step:
		return false
	if step == 0:
		return true
	var previous: Array = route[step - 1]
	for origin in previous:
		if bool(origin.get("visited", false)) and origin.get("next_ids", []).has(str(node.id)):
			return true
	return false


func _make_encounter(kind: String, progress: int, preferred: String = "", column: int = 0) -> Array:
	if NightRun.enabled(self): return NightRun.encounter(self,kind,progress,column)
	var pool: Array = _content_entries("enemies").filter(func(enemy): return str(enemy.get("tier", "normal")) == ("normal" if kind == "battle" else kind))
	if pool.is_empty():
		return []
	if kind == "boss":
		return [{"id": str(pool[(stage - 1) % pool.size()].id)}]
	var main_id := preferred
	if main_id == "" or not pool.any(func(enemy): return str(enemy.id) == main_id):
		main_id = str(pool[posmod(seed_value + progress + column, pool.size())].id) if map_profile == "legacy7" else str(pool[_enemy_rng.randi_range(0, pool.size() - 1)].id)
	var count := 1
	if kind == "battle" and progress >= 3:
		count = 2 if posmod(seed_value + progress + column, 3) != 0 else 1
		if progress >= 11 and posmod(seed_value + progress + column, 4) == 0:
			count = 3
	var result: Array = []
	for index in range(count):
		var id := main_id if index == 0 else str(pool[posmod(seed_value + progress + index + column, pool.size())].id)
		result.append({"id": id, "hp_share": 1.0 if count == 1 else (0.58 if count == 2 else 0.40), "attack_share": 1.0 if count == 1 else (0.60 if count == 2 else 0.45), "action_offset": index})
	return result


func _node_title(kind: String) -> String:
	if kind == "trial" and stage >= 3: return "合奏排练"
	return str({"battle": "普通战斗", "elite": "精英战斗", "event": "甲板邂逅", "rest": "后台休整", "trial": "回忆长廊 · 试演", "boss": "位面首领", "shop": "乐器店", "chest": "器材箱", "ensemble": "合奏排练"}.get(kind, kind))


func _node_description(kind: String) -> String:
	if kind == "trial" and stage >= 3: return "围绕正式成员选择1张可用双色牌，或升级1张现有卡牌；只选一项，不再借用未入队角色。"
	return str({"battle": "观察敌人意图。胜利后从卡牌奖励中选一张，也可跳过。", "elite": "挑战更强敌人。胜利后额外获得遗物。", "event": "舞台之外的一次相遇，在收益与代价之间选择。", "rest": "回复生命，或升级一张卡牌。", "trial": "借用未入队角色的两张卡；下一位面招募该角色则转正保留，否则归还。", "boss": "挑战本位面首领，胜利后获得专武与下一幕同行机会。最终首领后直接结算旅程。", "shop": "使用金币购买卡牌、遗物或唱片；每家店可付费移除1张永久卡牌。", "chest": "安全领取1件未拥有的遗物；展示来源和效果。", "ensemble": "为正式成员选择1张可用双色牌，或升级1张现有卡牌；只选一项。"}.get(kind, ""))


func get_map_nodes() -> Array:
	if NightRun.enabled(self): NightRun.refresh_available(self)
	var result: Array = []
	var exits: Array = []
	if not route.is_empty():
		for node in route[0]:
			exits.append(str(node.id))
	result.append({"id": "supply_%d" % stage, "type": "supply", "title": "集合补给点", "description": "选择首发角色，领取8张初始牌与补给。" if party.is_empty() else "招募一名新队友，预览并领取其卡牌补给；匹配的试演牌转正保留。", "step": -1, "column": 0, "progress": 0, "visited": supply_completed, "completed": supply_completed, "available": screen == "map" and not supply_completed, "next_ids": exits})
	for row in route:
		for entry in row:
			var node: Dictionary = entry.duplicate(true)
			if NightRun.enabled(self) and str(node.get("type","")) in ["battle","elite"] and not node.get("night_encounter_finalized",false):
				node.erase("encounter")
				node["title"] = _node_title(str(node.type))
				node["description"] = _node_description(str(node.type)) + "\n抵达可选路线后揭示阵容。"
			if stage >= 3 and str(node.get("type", "")) == "trial":
				node["title"] = _node_title("trial")
				node["description"] = _node_description("trial")
			node["available"] = _node_available(node)
			node["completed"] = bool(node.get("visited", false))
			result.append(node)
	return result


func choose_node(node_id: String) -> void:
	if screen != "map" or step >= route.size():
		return
	if node_id == "supply_%d" % stage:
		if supply_completed:
			return
		if party.is_empty():
			screen = "choose"
			message = "集合补给 · 选择首发角色，确认后领取展示的8张初始牌。"
		else:
			_open_recruit()
		save_game()
		changed.emit()
		return
	var selected: Dictionary = {}
	for entry in route[step]:
		if str(entry.id) == node_id:
			selected = entry
	if selected.is_empty():
		return
	if not _node_available(selected):
		return
	current_node = selected
	message = str(selected.description)
	match str(selected.type):
		"battle", "elite", "boss":
			_begin_battle(str(selected.type))
		"rest":
			_open_rest()
		"event":
			_open_event()
		"trial":
			_open_trial()
		"shop":
			_open_shop()
		"chest":
			_open_chest()
		"ensemble":
			_open_ensemble()
	save_game()
	changed.emit()


func _begin_battle(kind: String) -> void:
	if kind == "battle" and str(current_node.get("type", "")) == "battle" and not bool(current_node.get("encounter_counted", false)):
		normal_encounters += 1
		stage_normal_encounters += 1
		current_node["encounter_counted"] = true
	var encounter: Array = current_node.get("encounter", []) if str(current_node.get("type", "")) == kind else []
	if encounter.is_empty():
		encounter = _make_encounter(kind, global_node_index(), str(current_node.get("enemy_id", "")), int(current_node.get("column", 0)))
	if map_profile != "legacy7":
		for item in encounter:
			item["balance_profile"] = "v04"
			item["normal_index"] = normal_encounters
			item["normal_pool"] = "easy" if stage_normal_encounters <= 2 else "hard"
	if run_rules_profile == "v05":
		for item in encounter:
			item["mechanics_profile"] = "v05"
			item["mechanics_options"] = experimental_rules.get("mechanics_options", {}).duplicate(true)
	for item in encounter:
		item["content_rules_profile"] = "legacy_v04" if run_rules_profile != "v05" else content_rules_profile
	model = Combat.new()
	screen = "battle"
	model.changed.connect(_on_combat_changed)
	model.setup(content, party, deck, hp, max_hp, stage, relics, records, seed_value + stage * 1000 + step * 17 + int(event_state.get("battle_number", 0)) * 131, upgraded_roles, encounter, combat_progress_index())


func _on_combat_changed() -> void:
	if model == null or screen != "battle":
		return
	if str(model.result) != "":
		var outcome: Dictionary = model.export_battle()
		hp = int(outcome.get("hp", hp))
		max_hp = int(outcome.get("max_hp", max_hp))
		records = outcome.get("records", records).duplicate()
		last_battle_stats = outcome.get("stats", {})
		if str(model.result) == "lose":
			screen = "defeat"
			message = "这次演出暂时落幕。换一个组合，再寻找彼此的节拍。"
			_clear_save()
		else:
			battles_won += 1
			_prepare_reward()
	if screen != "defeat":
		save_game()
	changed.emit()


func _prepare_reward() -> void:
	if not str(event_state.get("battle_reward", "")).is_empty():
		_event_battle_won()
		return
	var kind := str(current_node.get("type", "battle"))
	if kind == "boss" and stage >= 3 and map_profile != "legacy7":
		if bool(defaults.get("boss_grants_weapon", true)):
			for id in party:
				if not upgraded_roles.has(id):
					upgraded_roles.append(id)
					_queue_acquisition("role_upgrade", str(id), {}, "upgraded", "第三位面 · 最终首领胜利")
					break
		history.append("第三位面首领击败 · %d场战斗胜利" % battles_won)
		_advance_stage()
		return
	if map_profile != "legacy7":
		_gain_gold(int(defaults.get("elite_gold", 38)) if kind == "elite" else (int(defaults.get("boss_gold", 55)) if kind == "boss" else int(defaults.get("battle_gold", 18))), "第%d位面 · 第%d关 · %s胜利" % [stage, step + 1, _node_title(kind)])
	var gains: Array = []
	var pending_record := ""
	if kind == "elite" or kind == "boss":
		var relic_id := _random_relic()
		if relic_id != "":
			_gain_relic(relic_id)
			gains.append("遗物「%s」" % get_relic(relic_id).get("name", relic_id))
	if _rng.randf() < float(defaults.get("record_drop_chance", 0.6)):
		var record_id := _random_record()
		if records.size() < 3:
			records.append(record_id)
			_queue_acquisition("record", record_id)
			gains.append("唱片《%s》" % get_record(record_id).get("name", record_id))
		else:
			pending_record = record_id
	if kind == "boss" and bool(defaults.get("boss_grants_weapon", true)):
		for id in party:
			if not upgraded_roles.has(id):
				upgraded_roles.append(id)
				_queue_acquisition("role_upgrade", str(id), {}, "upgraded")
				gains.append("%s的专武 · 升阶" % get_character(str(id)).get("name", id))
				break
	_stage_boss_won = kind == "boss"
	_reward_destination = "advance" if _stage_boss_won else "map"
	night_reward_state = {}
	options = _battle_card_options(int(defaults.get("reward_candidates", 3)) + (1 if relics.has("0403108") else 0))
	if NightRun.enabled(self): NightRun.append_special_reward(self,kind)
	screen = "reward"
	message = "战斗胜利！选择一张牌加入牌组，也可跳过。"
	if not gains.is_empty():
		message += "\n获得：" + "、".join(gains)
	history.append("位面%d · %s胜利" % [stage, kind])
	if pending_record != "":
		# Card rewards and stage progression wait for the inventory choice. The
		# completed reward is saved, never generated a second time on resume.
		event_state = {"id": "battle_record_reward", "reward_continuation": {"options": options.duplicate(true), "message": message, "destination": _reward_destination}}
		_event_gain_record(pending_record)


func _reward_pool(only_role: String = "") -> Array:
	var pool: Array = []
	for card in _content_entries("cards"):
		var definition := get_card(str(card.id))
		if NightRun.enabled(self) and definition.get("category","") == "special_combo": continue
		if bool(definition.get("generated", false)) or bool(definition.get("battle_only",false)) or int(definition.get("min_stage", 1)) > stage:
			continue
		var owners: Array = definition.get("owner_ids", [])
		if only_role != "":
			if owners.size() != 1 or str(owners[0]) != only_role:
				continue
		elif not _has_owners(owners):
			continue
		pool.append(str(card.id))
	return pool


func _card_options(pool: Array, count: int) -> Array:
	var candidates: Array = pool.duplicate()
	var result: Array = []
	while not candidates.is_empty() and result.size() < count:
		var position := _rng.randi_range(0, candidates.size() - 1)
		var id: String = str(candidates.pop_at(position))
		var card := get_card(id)
		result.append({"id": id, "card_id": id, "title": str(card.get("name", id)), "description": str(card.get("description", card.get("source_description", "")))})
	return result


func _battle_card_options(count: int = 3) -> Array:
	# Keep character cards visible as the shared library grows. Two character
	# candidates and one neutral/duet candidate remain choices, never forced loot.
	var pool := _reward_pool()
	var roles: Array = pool.filter(func(id): return get_card(str(id)).get("owner_ids", []).size() == 1)
	var other: Array = pool.filter(func(id): return get_card(str(id)).get("owner_ids", []).size() != 1)
	var result := _card_options(roles, mini(2, count))
	if result.size() < count:
		result.append_array(_card_options(other, 1))
	var selected: Array = result.map(func(option): return str(option.card_id))
	if result.size() < count:
		result.append_array(_card_options(pool.filter(func(id): return not selected.has(str(id))), count - result.size()))
	return result


func choose_reward(index: int, expected_option_id: String = "") -> void:
	if screen != "reward":
		return
	if not expected_option_id.is_empty():
		if index < 0 or index >= options.size() or str(options[index].get("option_id",options[index].get("id",""))) != expected_option_id: return
	if NightRun.enabled(self) and not night_reward_state.is_empty() and options.any(func(option):return option.get("kind","") == "special_combo"):
		if not NightRun.can_claim(self,index): return
		night_reward_state.reward_consumed = true
	if index >= 0 and index < options.size():
		_add_card(str(options[index].card_id))
		if NightRun.enabled(self) and not night_reward_state.is_empty(): night_reward_state.acquired_card_instance_uid = _uid
	if _reward_destination == "event_encore":
		_event_encore_offer()
		save_game()
	elif _reward_destination == "event_complete":
		_complete_node()
	elif _reward_destination == "recruit_bonus":
		_extra_recruit_id = ""
		screen = "map"
		message = "新的声音加入了牌组。选择下一站。"
		save_game()
	elif _reward_destination == "advance":
		_advance_stage()
	else:
		_complete_node()
	changed.emit()


func skip_reward() -> void:
	choose_reward(-1)


func _advance_stage() -> void:
	if stage >= 3:
		deck = deck.filter(func(entry): return not bool(entry.get("temporary", false)))
		pending_trial_cards = []
		options = []
		event_state = {}
		model = null
		screen = "victory"
		message = "三个位面全部完成。不同的声音，终于合成了这一场演出。"
		_clear_save()
		return
	pending_trial_cards = deck.filter(func(entry): return bool(entry.get("temporary", false))).duplicate(true)
	deck = deck.filter(func(entry): return not bool(entry.get("temporary", false)))
	stage += 1
	stage_normal_encounters = 0
	shop_state = {}
	step = 0
	route = _make_route()
	current_node = {}
	model = null
	options = []
	supply_completed = false
	screen = "map"
	message = "第%d位面 · 前往地图最下方的集合补给点，招募下一位队友。" % stage
	save_game()


func _open_recruit() -> void:
	recruit_plan = {}
	options = []
	for character in _content_entries("characters"):
		if not party.has(str(character.id)):
			var kept_count := pending_trial_cards.filter(func(entry): return get_card(entry).get("owner_ids", []).has(str(character.id))).size()
			var definition := get_character(str(character.id))
			var description := str(definition.get("source_description", ""))
			if kept_count > 0:
				description += "\n招募后保留%d张已试演牌，升级状态也会保留。" % kept_count
			description += "\n" + recruit_supply_description(str(character.id))
			if _uses_recruit_draft(): description += "已有同ID牌时可加入副本，或沿用现有实例。确认前可返回。"
			options.append({"id": str(character.id), "title": str(definition.get("name", character.id)), "description": description, "kept_trial_count": kept_count})
	screen = "recruit"
	message = "第%d位面 · 招募一名正式队友，基础能量提高至%d。" % [stage, stage + 1]


func _recruit_card_ids(role_id: String) -> Array:
	var new_cards := _role_card_ids(role_id)
	var candidates: Array = []
	var preferred: Array = _trial_package_ids(role_id) if _uses_recruit_draft() else defaults.get("initial_role_card_ids", {}).get(role_id, [])
	for id in preferred:
		if new_cards.has(str(id)) and not candidates.has(str(id)):
			candidates.append(str(id))
	for id in new_cards:
		if not candidates.has(str(id)):
			candidates.append(str(id))
	var count := int(defaults.get("recruit_role_cards_v05", 2)) if _uses_recruit_draft() else int(defaults.get("recruit_role_cards", 3))
	var result: Array = candidates.slice(0, mini(count, candidates.size()))
	if bool(defaults.get("recruit_dual_card", true)) and not NightRun.enabled(self):
		var proposed_party := party.duplicate()
		if not proposed_party.has(role_id):
			proposed_party.append(role_id)
		for card in _content_entries("cards"):
			var definition := get_card(str(card.id))
			if bool(definition.get("dual", false)) and definition.get("owner_ids", []).has(role_id) and definition.get("owner_ids", []).all(func(owner): return proposed_party.has(str(owner))):
				result.append(str(card.id))
				break
	return result


func recruit_supply_description(role_id: String) -> String:
	if not NightRun.enabled(self):
		return "入队补给：%d张角色牌与1张可用双色牌。" % (2 if _uses_recruit_draft() else 3)
	var kept := pending_trial_cards.filter(func(entry): return get_card(entry).get("owner_ids", []).has(role_id)).size()
	var returned := pending_trial_cards.size() - kept
	return "入队补给：%d张个人配套候选；试演转正%d张，归还其他角色借牌%d张。最终增减以入队整合为准，转正保留UID与升级。" % [_recruit_card_ids(role_id).size(), kept, returned]


func preview_recruit_cards(role_id: String) -> Array:
	if not _characters.has(role_id) or party.has(role_id):
		return []
	var result: Array = []
	for entry in pending_trial_cards:
		if get_card(entry).get("owner_ids", []).has(role_id):
			result.append(_card_preview(str(entry.id), "retained", entry))
	for id in _recruit_card_ids(role_id):
		result.append(_card_preview(str(id)))
	return result


func get_recruit_preview(role_id: String) -> Array:
	return preview_recruit_cards(role_id)


func recruit(role_id: String) -> void:
	if _uses_recruit_draft():
		prepare_recruit(role_id)
	else:
		_recruit_immediate(role_id)


func _recruit_revision() -> String:
	return _recruit_revision_from(party, deck, pending_trial_cards, stage, step, _uid)


func _recruit_revision_from(roles: Array, cards: Array, trials: Array, act: int, position: int, next_uid: int) -> String:
	var entries: Array = []
	for collection in [cards, trials]:
		var serial: Array = []
		for entry in collection:
			serial.append("%s:%d:%d:%d" % [str(entry.id), int(entry.uid), 1 if bool(entry.get("upgraded", false)) else 0, 1 if bool(entry.get("temporary", false)) else 0])
		entries.append("/".join(serial))
	return ("%s|%s|%d|%d|%d" % [",".join(roles), "|".join(entries), act, position, next_uid]).sha256_text()


func prepare_recruit(role_id: String) -> Dictionary:
	if not _uses_recruit_draft() or screen != "recruit" or party.has(role_id) or not _characters.has(role_id): return {}
	if supply_completed or party.size() != stage - 1: return {}
	var retained: Array = pending_trial_cards.filter(func(entry): return get_card(entry).get("owner_ids", []).has(role_id)).duplicate(true)
	var revision := _recruit_revision()
	recruit_plan = {"schema_version": 1, "txn_id": ("%d:%d:%s:%s" % [seed_value, stage, role_id, revision]).sha256_text(), "base_revision": revision, "role_id": role_id, "retained": retained, "offers": [], "before_count": deck.size()}
	var offered := _recruit_card_ids(role_id)
	for index in range(offered.size()):
		var id := str(offered[index])
		var existing: Array = (deck + retained).filter(func(entry): return str(entry.id) == id).duplicate(true)
		recruit_plan.offers.append({"offer_id": "o%d" % index, "card_id": id, "action": "add" if existing.is_empty() else "undecided", "target_uid": -1, "existing": existing})
	_refresh_recruit_review()
	save_game()
	changed.emit()
	return recruit_plan.duplicate(true)


func get_recruit_diff() -> Dictionary:
	if recruit_plan.is_empty(): return {}
	var added: Array = []
	var reused: Array = []
	var undecided := 0
	for offer in recruit_plan.get("offers", []):
		if str(offer.get("action", "")) == "add": added.append({"offer_id": str(offer.offer_id), "id": str(offer.card_id), "upgraded": false, "temporary": false})
		elif str(offer.get("action", "")) == "reuse":
			for entry in offer.get("existing", []):
				if not reused.any(func(existing): return int(existing.uid) == int(entry.uid)): reused.append(entry.duplicate(true))
		else: undecided += 1
	var minimum: int = int(recruit_plan.get("before_count", deck.size())) + recruit_plan.get("retained", []).size() + added.size()
	var returned: Array = pending_trial_cards.filter(func(entry): return not get_card(entry).get("owner_ids", []).has(str(recruit_plan.role_id))).duplicate(true)
	return {"txn_id": str(recruit_plan.txn_id), "role_id": str(recruit_plan.role_id), "before_count": int(recruit_plan.get("before_count", deck.size())), "after_count": minimum, "maximum_after_count": minimum + undecided, "retained": recruit_plan.get("retained", []).duplicate(true), "added": added, "reused": reused, "returned": returned, "undecided_count": undecided, "ready": undecided == 0, "base_energy_before": party.size() + 1, "base_energy_after": party.size() + 2}


func _refresh_recruit_review() -> void:
	screen = "recruit_review"
	options = []
	for offer in recruit_plan.get("offers", []):
		var card := get_card(str(offer.card_id))
		options.append({"id": "recruit_offer:%s:add" % str(offer.offer_id), "title": "加入副本 · " + str(card.get("name", offer.card_id)), "description": str(card.get("description", "")) + "\n新增1张基础实例，已有牌保持原状。", "card_id": str(offer.card_id), "kind": "recruit_add", "offer_id": str(offer.offer_id), "selected": str(offer.get("action", "")) == "add"})
		for entry in offer.get("existing", []):
			var old_card := get_card(entry)
			options.append({"id": "recruit_offer:%s:reuse:%d" % [str(offer.offer_id), int(entry.uid)], "title": "保留现有，不新增副本 · " + str(old_card.get("name", entry.id)), "description": "保留全部%d个同ID实例及各自UID/升级（含实例#%d）。本项不新增牌，不赠升级。" % [offer.get("existing", []).size(), int(entry.uid)], "card_id": str(entry.id), "kind": "recruit_reuse", "offer_id": str(offer.offer_id), "target_uid": int(entry.uid), "upgraded": bool(entry.get("upgraded", false)), "selected": str(offer.get("action", "")) == "reuse" and int(offer.get("target_uid", -1)) == int(entry.uid)})
	var diff := get_recruit_diff()
	recruit_plan["after_count"] = int(diff.get("after_count", deck.size()))
	options.append({"id": "recruit_confirm", "title": "确认入队与牌组变更", "description": "牌组%d → %d张；新增%d，试演转正%d，沿用%d。%s" % [int(diff.before_count), int(diff.after_count), diff.added.size(), diff.retained.size(), diff.reused.size(), "请先处理所有同ID选择。" if not bool(diff.ready) else "本次不收费。"], "kind": "recruit_confirm", "disabled": not bool(diff.ready)})
	options.append({"id": "recruit_cancel", "title": "返回角色选择", "description": "取消未提交变更；角色、卡牌、借牌和资源保持原状。", "kind": "cancel"})
	message = "入队整合 · %s。选择加入新副本或保留现有不新增，确认后一次提交。" % str(get_character(str(recruit_plan.get("role_id", ""))).get("name", ""))


func set_recruit_offer(offer_id: String, action: String, target_uid: int = -1) -> bool:
	if screen != "recruit_review" or recruit_plan.is_empty() or not action in ["add", "reuse"] or str(recruit_plan.get("base_revision", "")) != _recruit_revision(): return false
	for offer in recruit_plan.get("offers", []):
		if str(offer.offer_id) != offer_id: continue
		if action == "reuse":
			if target_uid < 0 and not offer.get("existing", []).is_empty(): target_uid = int(offer.existing[0].uid)
			if not offer.get("existing", []).any(func(entry): return int(entry.uid) == target_uid and str(entry.id) == str(offer.card_id)): return false
		offer["action"] = action
		offer["target_uid"] = target_uid if action == "reuse" else -1
		_refresh_recruit_review()
		save_game()
		changed.emit()
		return true
	return false


func cancel_recruit_plan() -> void:
	if screen != "recruit_review": return
	_open_recruit()
	save_game()
	changed.emit()


func confirm_recruit(txn_id: String = "") -> bool:
	if screen != "recruit_review" or recruit_plan.is_empty(): return false
	if txn_id.is_empty(): txn_id = str(recruit_plan.get("txn_id", ""))
	if txn_id == _last_recruit_txn or txn_id != str(recruit_plan.get("txn_id", "")) or str(recruit_plan.get("base_revision", "")) != _recruit_revision(): return false
	var role_id := str(recruit_plan.get("role_id", ""))
	if not _characters.has(role_id) or party.has(role_id) or supply_completed or party.size() != stage - 1: return false
	var diff := get_recruit_diff()
	if not bool(diff.get("ready", false)): return false
	var offered := _recruit_card_ids(role_id)
	if offered.size() != recruit_plan.get("offers", []).size(): return false
	for index in range(offered.size()):
		var offer: Dictionary = recruit_plan.offers[index]
		if str(offer.get("card_id", "")) != str(offered[index]): return false
		if str(offer.get("action", "")) == "reuse":
			var target := int(offer.get("target_uid", -1))
			if not (deck + diff.retained).any(func(entry): return int(entry.uid) == target and str(entry.id) == str(offer.card_id)): return false
		elif str(offer.get("action", "")) != "add": return false
	var source := "第%d位面 · %s入队整合" % [stage, str(get_character(role_id).get("name", role_id))]
	party.append(role_id)
	acquisition_title = "入队整合 · " + str(get_character(role_id).get("name", role_id))
	var retained_uids: Array = []
	for entry in pending_trial_cards:
		if get_card(entry).get("owner_ids", []).has(role_id):
			entry["temporary"] = false
			deck.append(entry)
			retained_uids.append(int(entry.uid))
			_queue_acquisition("card", str(entry.id), entry, "retained", source)
	pending_trial_cards = []
	var reused_receipts: Array = []
	var added_entries: Array = []
	for offer in recruit_plan.offers:
		if str(offer.action) == "add":
			_add_card(str(offer.card_id), false, source)
			added_entries.append(deck.back().duplicate(true))
		else:
			for entry in deck:
				if str(entry.id) == str(offer.card_id) and not retained_uids.has(int(entry.uid)) and not reused_receipts.has(int(entry.uid)):
					_queue_acquisition("card", str(entry.id), entry, "reused", source)
					reused_receipts.append(int(entry.uid))
	supply_completed = true
	_last_recruit_txn = txn_id
	last_recruit_summary = diff.duplicate(true)
	last_recruit_summary["added"] = added_entries
	last_recruit_summary["retained"] = deck.filter(func(entry): return retained_uids.has(int(entry.uid))).duplicate(true)
	var reused_uids: Array = diff.reused.map(func(entry): return int(entry.uid))
	last_recruit_summary["reused"] = deck.filter(func(entry): return reused_uids.has(int(entry.uid))).duplicate(true)
	last_recruit_summary["source"] = source
	last_recruit_summary["after_count"] = deck.size()
	last_recruit_summary["committed"] = true
	recruit_plan = {}
	history.append("招募%s：牌组%d→%d，新增%d，试演转正%d，沿用%d" % [str(get_character(role_id).get("name", role_id)), int(diff.before_count), deck.size(), diff.added.size(), diff.retained.size(), diff.reused.size()])
	if relics.has("0403103"):
		_extra_recruit_id = role_id
		_reward_destination = "recruit_bonus"
		options = _card_options(_role_card_ids(role_id), 3)
		screen = "reward"
		message = "遗物「再办一场Live！」：额外选择一张新队友的牌。"
	else:
		options = []
		screen = "map"
		message = "%s正式入队。牌组%d→%d张，沿用牌与试演升级均已保留。" % [str(get_character(role_id).get("name", role_id)), int(diff.before_count), deck.size()]
	save_game()
	changed.emit()
	return true


func _recruit_immediate(role_id: String) -> void:
	if screen != "recruit" or party.has(role_id) or not _characters.has(role_id):
		return
	party.append(role_id)
	acquisition_title = "入队补给 · " + str(get_character(role_id).get("name", role_id))
	var source := "第%d位面 · %s入队补给" % [stage, str(get_character(role_id).get("name", role_id))]
	var kept_count := 0
	for entry in pending_trial_cards:
		if get_card(entry).get("owner_ids", []).has(role_id):
			entry["temporary"] = false
			deck.append(entry)
			_queue_acquisition("card", str(entry.id), entry, "retained", source)
			kept_count += 1
	pending_trial_cards = []
	if kept_count > 0:
		history.append("%s正式入队，保留%d张试演牌及其升级状态" % [get_character(role_id).get("name", role_id), kept_count])
	var new_cards := _role_card_ids(role_id)
	for id in _recruit_card_ids(role_id):
		_add_card(str(id), false, source)
	supply_completed = true
	history.append("招募了%s" % get_character(role_id).get("name", role_id))
	if relics.has("0403103"):
		_extra_recruit_id = role_id
		_reward_destination = "recruit_bonus"
		options = _card_options(new_cards, 3)
		screen = "reward"
		message = "遗物「再办一场Live！」：额外选择一张新队友的牌。"
	else:
		screen = "map"
		message = "%s加入队伍。寻找新的配合吧！" % get_character(role_id).get("name", role_id)
		if kept_count > 0:
			message += "\n%d张试演牌已转为永久保留。" % kept_count
	save_game()
	changed.emit()


func _open_rest() -> void:
	screen = "rest"
	var amount := maxi(1, int(round(max_hp * float(defaults.get("rest_heal_ratio", 0.3)))))
	options = [{"id": "heal", "title": "稍作休息", "description": "回复%d点生命（当前%d/%d）。" % [amount, hp, max_hp]}, {"id": "upgrade", "title": "打磨这段旋律", "description": "选择一张卡牌进行升级，强化其核心效果。", "disabled": deck.all(func(entry): return bool(entry.get("upgraded", false)))}]
	message = "后台休整 · 回复生命或升级卡牌，选择一项。"


func _open_event(forced_id: String = "", record_history: bool = true) -> void:
	var pool: Array = []
	for id in _events:
		if int(_events[id].get("min_party", 1)) <= party.size():
			pool.append(str(id))
	var unseen: Array = pool.filter(func(id): return not seen_events.has(id))
	if not unseen.is_empty():
		pool = unseen
	var event_id := forced_id if _events.has(forced_id) else str(pool[_rng.randi_range(0, pool.size() - 1)])
	if not seen_events.has(event_id):
		seen_events.append(event_id)
	event_state = {"id": event_id, "phase": "main", "battle_number": 0}
	var event: Dictionary = _events[event_id]
	screen = "event"
	message = str(event.name) + "\n" + str(event.description)
	options = event.options.duplicate(true)
	_refresh_event_options()
	if record_history:
		history.append("遇见事件：%s" % str(event.name))


func ensemble_description() -> String:
	return "选择升级1张已有卡牌，也可离开；没有尚未升级的卡牌时只能离开。" if NightRun.enabled(self) else "从正式队伍的可用双色牌中选1张，或升级1张已有卡牌；只选一项，也可放弃。"


func _refresh_event_options() -> void:
	for option in options:
		var action := str(option.get("action", ""))
		if str(event_state.get("id", "")) == "event_09" and str(option.get("id", "")) == "notes_dual":
			action = "role_card" if NightRun.enabled(self) else "dual_card"
			option["action"] = action
			option["description"] = "从当前正式成员的个人牌中选择1张，也可放弃。" if NightRun.enabled(self) else "从当前正式成员可用的双色牌中选择1张，也可放弃。"
		if action == "borrow_role" and stage >= 3:
			option["title"] = "为身边的伙伴排练"
			option["description"] = "进入合奏排练：" + ensemble_description()
		var cost := int(option.get("cost_hp", 0))
		option["disabled"] = (cost > 0 and hp <= cost) or (action == "remove_neutral" and _event_card_entries(true, false).is_empty()) or (action == "upgrade_role" and _event_card_entries(false, true).is_empty()) or (action == "trade_record" and records.is_empty())
		if NightRun.enabled(self) and str(event_state.get("id", "")) == "event_09":
			if action == "role_card" and _event_personal_pool().is_empty():
				option["disabled"] = true
				option["description"] = "当前正式成员在本位面没有可领取的个人牌，可选择离开。"
			elif action == "upgrade_role" and _event_card_entries(false, true).is_empty():
				option["description"] = "当前没有尚未升级的角色牌，可选择离开。"
	if NightRun.enabled(self) and str(event_state.get("id", "")) == "event_09" and not options.any(func(option): return str(option.get("id", "")) == "event_leave"):
		options.append({"id":"event_leave", "title":"离开", "description":"不领取或升级卡牌，继续旅程。"})


func _event_personal_pool() -> Array:
	return _reward_pool().filter(func(id): return get_card(str(id)).get("owner_ids", []).size() == 1)


func _event_empty_personal_reward() -> void:
	screen = "event"
	event_state["phase"] = "empty_reward"
	options = [{"id":"event_leave", "title":"离开", "description":"不领取卡牌，继续旅程。"}]
	message = "事件奖励 · 当前正式成员在本位面没有可领取的个人牌，可离开继续旅程。"


func _event_card_entries(neutral_only: bool, upgrade_only: bool) -> Array:
	var result: Array = []
	for entry in deck:
		if neutral_only and bool(entry.get("temporary", false)): continue
		var owners: Array = get_card(entry).get("owner_ids", [])
		if neutral_only and not owners.is_empty():
			continue
		if upgrade_only and (owners.is_empty() or bool(entry.get("upgraded", false))):
			continue
		result.append(entry)
	return result


func _event_offer_cards(pool: Array, encore: bool = false) -> void:
	night_reward_state = {}
	options = _card_options(pool, 3)
	_reward_destination = "event_encore" if encore else "event_complete"
	screen = "reward"
	message = "事件奖励 · 选择1张卡牌加入牌组，也可跳过。"
	if options.is_empty():
		if NightRun.enabled(self) and str(event_state.get("id", "")) == "event_09":
			_event_empty_personal_reward()
		elif encore:
			_event_encore_offer()
		else:
			_complete_node()


func _event_role_options(phase: String, borrowed: bool = false) -> void:
	screen = "event"
	event_state["phase"] = phase
	options = []
	for character in _content_entries("characters"):
		var role_id := str(character.id)
		if party.has(role_id) == borrowed:
			continue
		var names: Array = preview_trial_cards(role_id).map(func(entry): return str(get_card(entry).get("name", entry.id)))
		options.append({"id": "role:" + role_id, "title": str(get_character(role_id).get("name", role_id)), "description": "临时借用可配合组合：%s。单张费用不超过2，可跨回合部署；下一位面招募同角色则保留，否则归还。不授予正式入队被动。" % "、".join(names) if borrowed else "从该角色的3张专属牌中选择1张。"})
	message = "选择一名%s角色。" % ("未入队" if borrowed else "正式入队")


func _event_card_picker(action: String, cost: int) -> void:
	var candidates := _event_card_entries(action == "remove", action == "upgrade")
	if candidates.is_empty() or hp <= cost:
		return
	event_state["phase"] = "card:" + action
	event_state["cost_hp"] = cost
	options = []
	for entry in candidates:
		var card := get_card(entry)
		options.append({"id": "card:%d" % int(entry.uid), "title": ("移除 · " if action == "remove" else "升级 · ") + str(card.name), "description": str(card.get("description_upgraded", card.get("description", ""))) if action == "upgrade" else str(card.get("description", "")), "card_id": str(entry.id), "temporary": bool(entry.get("temporary", false))})
	options.append({"id": "event_back", "title": "返回", "description": "返回事件选项，不支付代价。"})
	message = "选择1张%s牌，确认后失去%d点生命。" % ["无色" if action == "remove" else "角色", cost]


func _event_record_offer(ids: Array, require_choice: bool = false) -> void:
	screen = "event"
	event_state["phase"] = "record_choice"
	event_state["record_choices"] = ids.duplicate()
	options = []
	for id in ids:
		var record := get_record(str(id))
		options.append({"id": "record:" + str(id), "title": "获得《%s》" % record.get("name", id), "description": str(record.get("description", record.get("source_description", "")))})
	if not require_choice:
		options.append({"id": "event_leave", "title": "放弃唱片", "description": "离开事件，不获得唱片。"})
	message = "选择1张唱片。" + ("携带已满，之后可替换1张或放弃。" if records.size() >= 3 else "")


func _event_gain_record(id: String) -> void:
	if records.size() < 3:
		records.append(id)
		_queue_acquisition("record", id)
		history.append("获得唱片《%s》" % get_record(id).get("name", id))
		_finish_record_acquisition()
		return
	screen = "event"
	event_state["phase"] = "record_replace"
	event_state["new_record"] = id
	options = []
	for index in range(records.size()):
		options.append({"id": "replace:%d" % index, "title": "替换《%s》" % get_record(str(records[index])).get("name", records[index]), "description": "交出这张唱片，获得《%s》。" % get_record(id).get("name", id)})
	options.append({"id": "event_leave", "title": "保留原有唱片", "description": "放弃新唱片，继续选择卡牌奖励。" if event_state.has("reward_continuation") else "放弃新唱片并离开。"})
	message = "唱片已满 · 为《%s》腾出一个位置？" % get_record(id).get("name", id)


func _finish_record_acquisition() -> void:
	if event_state.has("reward_continuation"):
		var continuation: Dictionary = event_state.reward_continuation
		options = continuation.options.duplicate(true)
		message = str(continuation.message)
		_reward_destination = str(continuation.destination)
		event_state = {}
		screen = "reward"
	else:
		_complete_node()


func _begin_event_battle(kind: String, reward: String) -> void:
	event_state["battle_reward"] = reward
	event_state["battle_number"] = int(event_state.get("battle_number", 0)) + 1
	event_state["phase"] = "battle"
	_begin_battle(kind)
	message = "%s · %s\n本场仅发放事件明确写明的奖励。" % [str(_events.get(str(event_state.get("id", "")), {}).get("name", "事件战斗")), "精英遭遇" if kind == "elite" else "普通遭遇"]


func _event_battle_won() -> void:
	var reward := str(event_state.get("battle_reward", ""))
	event_state.erase("battle_reward")
	model = null
	history.append("事件战斗胜利：%s" % str(_events.get(str(event_state.get("id", "")), {}).get("name", "事件")))
	match reward:
		"targeted_role":
			_event_role_options("targeted_role")
		"relic", "encore_second":
			var relic_id := _random_relic()
			_gain_relic(relic_id)
			var gain_text := "事件胜利，获得遗物「%s」。" % get_relic(relic_id).get("name", "无剩余遗物")
			_complete_node()
			message = gain_text
		"record":
			_event_record_offer([_random_record()])
		"encore_first":
			_event_offer_cards(_reward_pool(), true)
			options = _battle_card_options(3)
		_:
			_complete_node()


func _event_encore_offer() -> void:
	screen = "event"
	event_state["phase"] = "encore_offer"
	options = [{"id": "encore_continue", "title": "再演一首", "description": "追加1场精英战斗；胜利获得1件随机遗物。当前生命%d/%d。不额外发放普通战利品。" % [hp, max_hp]}, {"id": "event_leave", "title": "谢幕离开", "description": "保留已经获得的卡牌，结束本事件。"}]
	message = "观众的安可呼声 · 这次可以谢幕，也可以再挑战一次。"


func _resolve_event(option_id: String) -> void:
	var selected: Dictionary = {}
	for option in options:
		if str(option.get("id", "")) == option_id:
			selected = option
	if selected.is_empty() or bool(selected.get("disabled", false)):
		return
	var phase := str(event_state.get("phase", "main"))
	if option_id in ["event_leave", "encore_leave"]:
		_finish_record_acquisition()
		return
	if option_id == "event_back":
		# Reopen the same event without adding another encounter to history.
		var id := str(event_state.get("id", ""))
		_open_event(id, false)
		return
	if phase.begins_with("card:"):
		var uid := option_id.trim_prefix("card:").to_int()
		var cost := int(event_state.get("cost_hp", 0))
		if hp <= cost:
			return
		for entry in deck:
			if int(entry.uid) == uid:
				hp -= cost
				if phase == "card:remove":
					deck.erase(entry)
				else:
					entry["upgraded"] = true
					_queue_acquisition("card", str(entry.id), entry, "upgraded")
				_complete_node()
				return
	elif phase in ["targeted_role", "borrow_role"]:
		var role_id := option_id.trim_prefix("role:")
		if phase == "borrow_role":
			for card in preview_trial_cards(role_id):
				_add_card(str(card.id), true)
			_complete_node()
		else:
			_event_offer_cards(_reward_pool(role_id))
	elif phase == "record_trade":
		var index := option_id.trim_prefix("trade:").to_int()
		if index < 0 or index >= records.size():
			return
		var old_id := str(records[index])
		records.remove_at(index)
		var choices: Array = _records.keys().filter(func(id): return str(id) != old_id)
		var picks: Array = []
		while picks.size() < 3 and not choices.is_empty():
			picks.append(str(choices.pop_at(_rng.randi_range(0, choices.size() - 1))))
		_event_record_offer(picks, true)
	elif phase == "record_choice":
		_event_gain_record(option_id.trim_prefix("record:"))
	elif phase == "record_replace":
		var index := option_id.trim_prefix("replace:").to_int()
		if index >= 0 and index < records.size():
			var old_id := str(records[index])
			records[index] = str(event_state.new_record)
			_queue_acquisition("record", str(event_state.new_record))
			pending_acquisition.back()["replaced_id"] = old_id
			history.append("获得唱片《%s》" % get_record(str(event_state.new_record)).get("name", event_state.new_record))
			_finish_record_acquisition()
	elif phase == "encore_offer":
		if option_id == "encore_continue" and int(event_state.get("battle_number", 0)) == 1:
			_begin_event_battle("elite", "encore_second")
	else:
		match str(selected.get("action", "")):
			"heal":
				hp = mini(max_hp, hp + int(selected.get("amount", 0)))
				_complete_node()
			"max_hp":
				max_hp += int(selected.get("amount", 0))
				_complete_node()
			"leave": _complete_node()
			"remove_neutral": _event_card_picker("remove", int(selected.get("cost_hp", 0)))
			"upgrade_role": _event_card_picker("upgrade", int(selected.get("cost_hp", 0)))
			"role_card":
				_event_offer_cards(_event_personal_pool())
			"dual_card":
				var pool: Array = _reward_pool().filter(func(id): return get_card(str(id)).get("owner_ids", []).size() == 2)
				_event_offer_cards(pool)
			"borrow_role":
				if stage >= 3: _open_ensemble()
				else: _event_role_options("borrow_role", true)
			"trade_record":
				event_state["phase"] = "record_trade"
				options = []
				for index in range(records.size()):
					options.append({"id": "trade:%d" % index, "title": "交出《%s》" % get_record(str(records[index])).get("name", records[index]), "description": "交出后，从3张不同于该唱片的唱片中选1张。"})
				options.append({"id": "event_back", "title": "返回", "description": "返回事件，不交出唱片。"})
				message = "选择要交换的唱片。"
			"random_record": _event_record_offer([_random_record()])
			"combat": _begin_event_battle(str(selected.get("battle_kind", "battle")), str(selected.get("reward", "")))
			"combat_roll":
				var kind := "battle" if _rng.randf() < float(selected.get("normal_probability", 0.75)) else "elite"
				_begin_event_battle(kind, str(selected.get("reward", "relic")))
			"alley_roll":
				if _rng.randf() < float(selected.get("record_probability", 0.6)):
					_event_record_offer([_random_record()])
				else:
					_begin_event_battle("battle", "record")


func _open_trial() -> void:
	if stage >= 3:
		_open_ensemble()
		return
	screen = "trial"
	options = []
	for character in _content_entries("characters"):
		if not party.has(str(character.id)):
			var names: Array = preview_trial_cards(str(character.id)).map(func(entry): return str(get_card(entry).get("name", entry.id)))
			options.append({"id": str(character.id), "title": "试演 · " + str(get_character(str(character.id)).get("name", character.id)), "description": "借用组合：%s。单张费用不超过2，可跨回合部署并配合。下一位面招募同角色则保留，否则归还；不增加基础能量或正式入队被动。" % "、".join(names)})
	message = "回忆长廊 · 让尚未同行的声音短暂加入这一场演出。下一位面正式招募同一角色，可保留其全部试演牌及升级状态；其余归还。"


func preview_trial_cards(role_id: String) -> Array:
	var ids := _trial_package_ids(role_id)
	return ids.filter(func(id): return _cards.has(str(id))).map(func(id): return _card_preview(str(id), "borrowed"))


func _trial_package_ids(role_id: String) -> Array:
	if not NightRun.enabled(self) and defaults.get("legacy_trial_packages", {}).has(role_id):
		return defaults.legacy_trial_packages[role_id]
	return defaults.get("trial_packages", {}).get(role_id, [])


func _recruit_offers_current() -> bool:
	var ids := _recruit_card_ids(str(recruit_plan.get("role_id", "")))
	var offers: Array = recruit_plan.get("offers", [])
	if ids.size() != offers.size(): return false
	for index in range(ids.size()):
		if str(ids[index]) != str(offers[index].get("card_id", "")): return false
	return true


func _gain_gold(amount: int, source: String) -> void:
	if amount <= 0: return
	gold += amount
	gold_history.append({"amount": amount, "source": source, "balance": gold})
	pending_acquisition.append({"kind": "gold", "id": "gold", "amount": amount, "name": "%d金币" % amount, "description": "可在乐器店购买成长物或移除1张永久卡牌。当前持有%d金币。" % gold, "source": source, "display_label": "获得金币", "disposition": "new", "acquisition_kind": "added"})
	acquisition_title = "获得物品 · " + source


func _spend_gold(amount: int, source: String) -> bool:
	if amount < 0 or gold < amount: return false
	gold -= amount
	gold_history.append({"amount": -amount, "source": source, "balance": gold})
	return true


func _open_shop() -> void:
	if str(shop_state.get("node_id", "")) != str(current_node.get("id", "")):
		var inventory: Array = []
		for card in _battle_card_options(3):
			inventory.append({"id": "buy_card:" + str(card.card_id), "content_id": str(card.card_id), "title": str(card.title), "description": str(card.description), "price": int(defaults.get("shop_card_price", 45)), "kind": "card", "sold": false})
		var relic_id := _random_relic()
		if not relic_id.is_empty(): inventory.append({"id": "buy_relic:" + relic_id, "content_id": relic_id, "title": str(get_relic(relic_id).get("name", relic_id)), "description": str(get_relic(relic_id).get("description", get_relic(relic_id).get("source_description", ""))), "price": int(defaults.get("shop_relic_price", 110)), "kind": "relic", "sold": false})
		var record_id := _random_record()
		if not record_id.is_empty(): inventory.append({"id": "buy_record:" + record_id, "content_id": record_id, "title": str(get_record(record_id).get("name", record_id)), "description": str(get_record(record_id).get("description", get_record(record_id).get("source_description", ""))), "price": int(defaults.get("shop_record_price", 35)), "kind": "record", "sold": false})
		shop_state = {"node_id": str(current_node.id), "inventory": inventory, "removed": false, "remove_price": int(defaults.get("shop_remove_price", 60))}
	_refresh_shop()


func _refresh_shop() -> void:
	screen = "shop"
	options = shop_state.get("inventory", []).duplicate(true)
	for option in options:
		option["disabled"] = bool(option.get("sold", false)) or gold < int(option.price) or (str(option.kind) == "record" and records.size() >= 3) or (str(option.kind) == "relic" and relics.has(str(option.content_id)))
		if str(option.kind) == "record" and records.size() >= 3: option["description"] += "\n唱片已满；本店不提供替换服务。"
	options.append({"id": "shop_remove", "title": "整理谱面 · 移除1张牌", "description": "每家店限1次。只能移除永久卡牌；确认选牌后才扣费。", "price": int(shop_state.get("remove_price", 60)), "kind": "remove", "sold": bool(shop_state.get("removed", false)), "disabled": bool(shop_state.get("removed", false)) or gold < int(shop_state.get("remove_price", 60)) or deck.filter(func(entry): return not bool(entry.get("temporary", false))).size() <= 1})
	options.append({"id": "shop_leave", "title": "离开乐器店", "description": "保留剩余金币，继续前进。", "price": 0, "kind": "leave", "sold": false, "disabled": false})
	message = "乐器店 · 当前%d金币。库存和每店删牌次数会随旅程保存。" % gold


func _resolve_shop(option_id: String) -> void:
	if screen == "shop_remove":
		if option_id == "shop_cancel":
			_refresh_shop()
			return
		if not option_id.begins_with("remove:") or bool(shop_state.get("removed", false)): return
		var uid := option_id.trim_prefix("remove:").to_int()
		for entry in deck:
			if int(entry.uid) == uid and not bool(entry.get("temporary", false)) and deck.size() > 1:
				if _spend_gold(int(shop_state.get("remove_price", 60)), "乐器店 · 移除" + str(get_card(entry).name)):
					deck.erase(entry)
					shop_state["removed"] = true
					_refresh_shop()
				return
		return
	var selected: Dictionary = {}
	for option in options:
		if str(option.get("id", "")) == option_id: selected = option
	if selected.is_empty() or bool(selected.get("disabled", false)): return
	if option_id == "shop_leave":
		_complete_node()
		return
	if option_id == "shop_remove":
		screen = "shop_remove"
		options = []
		for entry in deck:
			if bool(entry.get("temporary", false)): continue
			var card := get_card(entry)
			options.append({"id": "remove:%d" % int(entry.uid), "title": "移除 · " + str(card.name), "description": "确认后支付%d金币。%s" % [int(shop_state.get("remove_price", 60)), str(card.get("description", ""))], "card_id": str(entry.id), "upgraded": bool(entry.get("upgraded", false)), "uid": int(entry.uid)})
		options.append({"id": "shop_cancel", "title": "返回商店", "description": "不删牌、不扣金币。"})
		message = "选择1张永久卡牌移除。借用卡牌不可移除。"
		return
	for stock in shop_state.get("inventory", []):
		if str(stock.id) != option_id or bool(stock.get("sold", false)): continue
		if not _spend_gold(int(stock.price), "第%d位面乐器店 · %s" % [stage, str(stock.title)]): return
		stock["sold"] = true
		var source := "第%d位面 · 第%d关 · 乐器店购买" % [stage, step + 1]
		match str(stock.kind):
			"card": _add_card(str(stock.content_id), false, source)
			"relic": _gain_relic(str(stock.content_id), source)
			"record":
				records.append(str(stock.content_id))
				_queue_acquisition("record", str(stock.content_id), {}, "new", source)
		_refresh_shop()
		return


func _open_chest() -> void:
	screen = "chest"
	var id := _random_relic()
	var relic := get_relic(id)
	options = [{"id": "chest_open", "title": "领取 · " + str(relic.get("name", "器材补给已领完")), "description": str(relic.get("description", relic.get("source_description", "没有剩余遗物，可以继续前进。"))), "relic_id": id, "kind": "relic"}]
	message = "器材箱 · 安全领取1件遗物。确认后展示效果与获得来源。"


func _open_ensemble() -> void:
	_grant_rehearsal_signature()
	_ensure_ensemble_choices()
	screen = "ensemble"
	options = [{"id": "ensemble_upgrade", "title": "打磨现有旋律", "description": "升级1张已有卡牌，保持牌组精简。", "disabled": deck.all(func(entry): return bool(entry.get("upgraded", false)))}]
	for id in current_node.get("ensemble_card_ids", []):
		var card := get_card(str(id))
		options.append({"id": "ensemble_card:" + str(id), "title": "合奏 · " + str(card.get("name", id)), "description": str(card.get("description", card.get("source_description", ""))), "card_id": str(id)})
	options.append({"id": "ensemble_leave", "title": "保留当前编曲", "description": "不加牌，直接继续前进。"})
	message = "合奏排练 · 围绕正式成员打磨构筑。" + ensemble_description()


func _grant_rehearsal_signature() -> void:
	if not _uses_early_signature() or stage != 3 or party.size() < 3: return
	if not str(current_node.get("type", "")) in ["ensemble", "trial"] or int(current_node.get("step", -1)) != 3: return
	var role_id := str(party[2])
	if upgraded_roles.has(role_id): return
	upgraded_roles.append(role_id)
	current_node["signature_awarded"] = role_id
	_queue_acquisition("role_upgrade", role_id, {}, "upgraded", "第三位面 · 固定合奏排练 · 专武升阶")
	history.append("%s在合奏排练完成专武升阶，后续战斗可使用升阶羁绊" % str(get_character(role_id).get("name", role_id)))


func _ensure_ensemble_choices(migrating: bool = false) -> void:
	if NightRun.enabled(self):
		# Old night saves can contain already generated dual candidates. They are
		# no longer a legal source; clearing them consumes no reward randomness.
		current_node["ensemble_card_ids"] = []
		return
	if current_node.has("ensemble_card_ids"): return
	var pool: Array = _reward_pool().filter(func(id): return get_card(str(id)).get("owner_ids", []).size() == 2)
	var ids: Array = []
	if migrating:
		# Existing choice pages retain their exact visible order. Older upgrade
		# pages never saved those candidates, so reconstruct once without touching
		# the reward stream; subsequent returns and saves retain this selection.
		for option in options:
			if str(option.get("id", "")).begins_with("ensemble_card:") and pool.has(str(option.get("card_id", ""))):
				ids.append(str(option.card_id))
		if ids.is_empty():
			var migration_rng := RandomNumberGenerator.new()
			migration_rng.seed = seed_value + stage * 4537 + str(current_node.get("id", "ensemble")).hash()
			var candidates := pool.duplicate()
			while not candidates.is_empty() and ids.size() < 3:
				ids.append(str(candidates.pop_at(migration_rng.randi_range(0, candidates.size() - 1))))
	else:
		for card in _card_options(pool, 3): ids.append(str(card.card_id))
	current_node["ensemble_card_ids"] = ids


func _open_upgrade_picker(back_id: String = "rest_back") -> void:
	options = []
	for entry in deck:
		if bool(entry.get("upgraded", false)): continue
		var card := get_card(entry)
		options.append({"id": "upgrade:%d" % int(entry.uid), "title": str(card.name) + " → 升级", "description": str(card.get("description_upgraded", card.get("description", ""))), "card_id": str(entry.id), "temporary": bool(entry.get("temporary", false))})
	options.append({"id": back_id, "title": "返回", "description": "返回之前的选项，不消耗本次行动。"})
	message = "选择1张尚未升级的卡牌。"


func resolve_node(option_id: String) -> void:
	if screen == "recruit_review":
		if option_id == "recruit_confirm": confirm_recruit()
		elif option_id == "recruit_cancel": cancel_recruit_plan()
		elif option_id.begins_with("recruit_offer:"):
			var parts: PackedStringArray = option_id.split(":")
			if parts.size() >= 3:
				set_recruit_offer(str(parts[1]), str(parts[2]), int(parts[3]) if parts.size() >= 4 else -1)
	elif screen in ["shop", "shop_remove"]:
		_resolve_shop(option_id)
	elif screen == "chest":
		if option_id == "chest_open" and not options.is_empty():
			_gain_relic(str(options[0].get("relic_id", "")))
			_complete_node()
	elif screen in ["ensemble", "ensemble_upgrade"]:
		if option_id == "ensemble_upgrade" and deck.any(func(entry): return not bool(entry.get("upgraded", false))):
			screen = "ensemble_upgrade"
			_open_upgrade_picker("ensemble_back")
		elif option_id == "ensemble_back": _open_ensemble()
		elif option_id == "ensemble_leave": _complete_node()
		elif not NightRun.enabled(self) and option_id.begins_with("ensemble_card:") and options.any(func(option): return str(option.id) == option_id):
			_add_card(option_id.trim_prefix("ensemble_card:"))
			_complete_node()
		elif option_id.begins_with("upgrade:") and screen == "ensemble_upgrade":
			for entry in deck:
				if int(entry.uid) == option_id.trim_prefix("upgrade:").to_int() and not bool(entry.get("upgraded", false)):
					entry["upgraded"] = true
					_queue_acquisition("card", str(entry.id), entry, "upgraded")
					_complete_node()
					break
	elif screen == "trial":
		if party.has(option_id) or not _characters.has(option_id):
			return
		var cards := preview_trial_cards(option_id)
		for card in cards:
			_add_card(str(card.id), true)
		history.append("试演借用了%s的牌" % get_character(option_id).get("name", option_id))
		_complete_node()
	elif screen == "rest":
		if option_id == "heal":
			hp = mini(max_hp, hp + maxi(1, int(round(max_hp * float(defaults.get("rest_heal_ratio", 0.3))))))
			_complete_node()
		elif option_id == "rest_back":
			_open_rest()
		elif option_id == "upgrade":
			if deck.any(func(entry): return not bool(entry.get("upgraded", false))):
				_open_upgrade_picker()
		elif option_id.begins_with("upgrade:"):
			var selected_uid := option_id.trim_prefix("upgrade:").to_int()
			for entry in deck:
				if int(entry.uid) == selected_uid and not bool(entry.get("upgraded", false)):
					entry["upgraded"] = true
					_queue_acquisition("card", str(entry.id), entry, "upgraded")
					history.append("升级了%s" % get_card(entry).get("name", entry.id))
					_complete_node()
					break
	elif screen == "event":
		_resolve_event(option_id)
	if screen in ["rest", "event", "trial", "reward", "battle", "map", "shop", "shop_remove", "chest", "ensemble", "ensemble_upgrade", "recruit_review", "recruit"]:
		save_game()
	changed.emit()


func _complete_node() -> void:
	if not current_node.is_empty():
		current_node["visited"] = true
	step += 1
	model = null
	options = []
	event_state = {}
	screen = "map"
	message = "下一段旋律已经开始。选择前进路线。"
	save_game()


func _random_relic() -> String:
	var pool: Array = []
	for relic in _content_entries("relics"):
		# This relic pays out only at a later recruitment. The final act has
		# already filled the party, so new runs cannot offer a dead reward.
		if map_profile != "legacy7" and stage >= 3 and str(relic.id) == "0403103": continue
		if run_rules_profile == "v05" and stage >= 3 and not party.has("0204101") and str(relic.id) == "0403102": continue
		if not relics.has(str(relic.id)) and str(relic.id) != "0401104":
			pool.append(str(relic.id))
	return "" if pool.is_empty() else str(pool[_rng.randi_range(0, pool.size() - 1)])


func _random_record() -> String:
	var pool: Array = _content_entries("records")
	return "" if pool.is_empty() else str(pool[_rng.randi_range(0, pool.size() - 1)].id)


func _gain_relic(id: String, source: String = "") -> void:
	if id == "" or relics.has(id) or not _relics.has(id):
		return
	relics.append(id)
	_queue_acquisition("relic", id, {}, "new", source)
	for trigger in get_relic(id).get("triggers", []):
		if str(trigger.get("event", "")) != "acquire":
			continue
		for effect in trigger.get("operations", []):
			match str(effect.get("op", "")):
				"max_hp":
					max_hp += int(effect.get("amount", 0))
				"heal":
					hp = mini(max_hp, hp + int(effect.get("amount", 0)))


func proceed() -> void:
	if screen == "victory" or screen == "defeat":
		screen = "title"
		model = null
		changed.emit()
	elif screen == "reward":
		skip_reward()


func has_save() -> bool:
	return persistence_enabled and FileAccess.file_exists(save_path)


func _permanent_card_allowed(entry: Dictionary, profile_override: String = "") -> bool:
	var id := str(entry.get("id",""))
	if not _cards.has(id) or bool(entry.get("battle_only",false)) or bool(entry.get("battle_generated_status",false)): return false
	var definition := _definition_for_run(_cards[id],profile_override)
	return not definition.is_empty() and not bool(definition.get("battle_only",false))


func save_game() -> void:
	if not persistence_enabled:
		return
	if screen == "title" or screen == "defeat" or screen == "victory":
		return
	if party.is_empty() and not (stage == 1 and not supply_completed and screen in ["map", "choose"]):
		return
	for entry in deck + pending_trial_cards:
		if not entry is Dictionary or not _permanent_card_allowed(entry):
			push_error("本场临时牌或不兼容内容不能写入永久牌组，原存档保留。")
			return
	var state := {"version": SAVE_VERSION, "source_hash": content.get("source", {}).get("sha256", ""), "screen": screen, "seed_value": seed_value, "rng_state": str(_rng.state), "party": party, "deck": deck, "relics": relics, "records": records, "upgraded_roles": upgraded_roles, "stage": stage, "step": step, "hp": hp, "max_hp": max_hp, "route": route, "current_node": current_node, "history": history, "options": options, "message": message, "uid": _uid, "battles_won": battles_won, "reward_destination": _reward_destination, "event_state": event_state, "seen_events": seen_events, "pending_trial_cards": pending_trial_cards}
	if NightRun.enabled(self):
		state["act_boss_ids"] = night_boss_ids
		state["night_reward_state"] = night_reward_state
	state["map_profile"] = map_profile
	state["run_rules_profile"] = run_rules_profile
	state["content_rules_profile"] = "legacy_v04" if run_rules_profile != "v05" else content_rules_profile
	state["experimental_rules"] = experimental_rules
	state["recruit_plan"] = recruit_plan
	state["last_recruit_summary"] = last_recruit_summary
	state["last_recruit_txn"] = _last_recruit_txn
	state["extra_recruit_id"] = _extra_recruit_id
	state["generator_version"] = generator_version
	state["map_rng_state"] = str(_map_rng.state)
	state["enemy_rng_state"] = str(_enemy_rng.state)
	state["gold"] = gold
	state["gold_history"] = gold_history
	state["shop_state"] = shop_state
	state["normal_encounters"] = normal_encounters
	state["stage_normal_encounters"] = stage_normal_encounters
	state["map_generation_report"] = map_generation_report
	state["supply_completed"] = supply_completed
	state["pending_acquisition"] = pending_acquisition
	state["acquisition_title"] = acquisition_title
	if screen == "battle" and model != null:
		state["battle_snapshot"] = model.save_state()
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file == null:
		push_warning("暂时无法保存旅程。")
		return
	file.store_string(JSON.stringify(state))
	file.close()
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(save_path + ".tmp"), ProjectSettings.globalize_path(save_path))
	if error != OK:
		push_warning("旅程保存失败，原存档仍保留。错误码：%d" % error)


func _valid_saved_run(state: Dictionary) -> bool:
	# Validate before assigning fields so a partial or incompatible save cannot
	# leave the running controller half restored.
	if int(state.get("version", 0)) != SAVE_VERSION:
		return false
	var saved_content := _saved_content_profile(state)
	if not Profiles.supports(saved_content): return false
	for key in ["party", "deck", "route", "relics", "records", "upgraded_roles", "history", "options"]:
		if not state.get(key) is Array:
			return false
	if not state.get("act_boss_ids",state.get("night_boss_ids",{})) is Dictionary or not state.get("night_reward_state",{}) is Dictionary: return false
	if not state.get("current_node", {}) is Dictionary:
		return false
	if not str(state.get("screen", "")) in ["map", "choose", "battle", "reward", "recruit", "recruit_review", "rest", "event", "trial", "shop", "shop_remove", "chest", "ensemble", "ensemble_upgrade"]:
		return false
	var saved_stage := int(state.get("stage", 0))
	var initial_supply: bool = saved_stage == 1 and state.party.is_empty() and state.deck.is_empty() and not bool(state.get("supply_completed", true)) and str(state.screen) in ["map", "choose"] and int(state.get("step", -1)) == 0
	if saved_stage < 1 or saved_stage > 3 or (state.party.is_empty() and not initial_supply) or state.party.size() > saved_stage:
		return false
	if state.has("supply_completed") and not state.supply_completed is bool:
		return false
	if str(state.screen) == "choose" and not initial_supply:
		return false
	if not bool(state.get("supply_completed", true)) and not initial_supply and (state.party.size() != saved_stage - 1 or int(state.get("step", -1)) != 0 or not str(state.screen) in ["map", "recruit", "recruit_review"]):
		return false
	var seen_roles: Array = []
	for role in state.party:
		if not _characters.has(str(role)) or seen_roles.has(str(role)):
			return false
		seen_roles.append(str(role))
	if int(state.get("max_hp", 0)) < 1 or int(state.get("hp", 0)) < 1 or int(state.get("hp", 0)) > int(state.max_hp):
		return false
	var seen_uids: Array = []
	for card in state.deck:
		if not card is Dictionary or not _permanent_card_allowed(card,saved_content):
			return false
		var card_uid := int(card.get("uid", 0))
		if card_uid < 1 or seen_uids.has(card_uid):
			return false
		seen_uids.append(card_uid)
	if state.deck.is_empty() and not initial_supply:
		return false
	if not seen_uids.is_empty() and int(state.get("uid", 0)) < seen_uids.max():
		return false
	if not state.get("pending_trial_cards", []) is Array:
		return false
	for card in state.get("pending_trial_cards", []):
		if not card is Dictionary or not _permanent_card_allowed(card,saved_content) or not bool(card.get("temporary", false)):
			return false
		var card_uid := int(card.get("uid", 0))
		if card_uid < 1 or seen_uids.has(card_uid) or card_uid > int(state.get("uid", 0)):
			return false
		seen_uids.append(card_uid)
	if not state.get("pending_acquisition", []) is Array or not state.get("acquisition_title", "获得物品") is String:
		return false
	for item in state.get("pending_acquisition", []):
		if not item is Dictionary or not item.get("source") is String or not item.get("name") is String or not item.get("description") is String or not item.get("display_label") is String:
			return false
		var item_id := str(item.get("id", ""))
		var item_kind := str(item.get("kind", ""))
		if str(item.source).is_empty() or str(item.name).is_empty() or not item.get("acquisition_kind") is String:
			return false
		if not str(item.get("disposition", "")) in ["new", "borrowed", "retained", "upgraded", "reused"]:
			return false
		match item_kind:
			"card":
				if not _cards.has(item_id) or not item.get("entry") is Dictionary or str(item.entry.get("id", "")) != item_id or not item.get("upgraded") is bool or not item.get("temporary") is bool:
					return false
				if not _permanent_card_allowed(item.entry,saved_content): return false
				if item.entry.get("upgraded") != item.upgraded or item.entry.get("temporary") != item.temporary:
					return false
				var item_uid := int(item.get("uid", 0))
				if item_uid < 1 or item_uid > int(state.get("uid", 0)) or int(item.entry.get("uid", 0)) != item_uid:
					return false
				if str(item.disposition) == "borrowed" and not item.temporary: return false
				if str(item.disposition) == "retained" and item.temporary: return false
				if str(item.disposition) == "reused" and item.temporary: return false
			"relic":
				if not _relics.has(item_id) or not state.relics.has(item_id) or str(item.disposition) != "new": return false
			"record":
				if not _records.has(item_id) or str(item.disposition) != "new": return false
			"role_upgrade":
				if not _characters.has(item_id) or not state.upgraded_roles.has(item_id) or str(item.disposition) != "upgraded": return false
			"gold":
				if item_id != "gold" or int(item.get("amount", 0)) <= 0 or str(item.disposition) != "new": return false
			_: return false
	for id in state.relics:
		if not _relics.has(str(id)):
			return false
	for id in state.records:
		if not _records.has(str(id)):
			return false
	if state.records.size() > 3:
		return false
	var saved_event = state.get("event_state", {})
	if saved_event is Dictionary and saved_event.has("reward_continuation"):
		var continuation = saved_event.reward_continuation
		if str(state.screen) != "event" or str(saved_event.get("id", "")) != "battle_record_reward" or str(saved_event.get("phase", "")) != "record_replace" or state.records.size() != 3 or not _records.has(str(saved_event.get("new_record", ""))):
			return false
		if not continuation is Dictionary or not continuation.get("options") is Array or not continuation.get("message") is String or not str(continuation.get("destination", "")) in ["map", "advance"]:
			return false
		if (str(continuation.destination) == "advance") != (str(state.current_node.get("type", "")) == "boss"):
			return false
		for option in continuation.options:
			if not option is Dictionary or not _cards.has(str(option.get("card_id", ""))):
				return false
	for id in state.upgraded_roles:
		if not seen_roles.has(str(id)):
			return false
	var saved_profile := str(state.get("map_profile", "legacy7"))
	if not saved_profile in ["legacy7", "ensemble36_v1"]: return false
	var saved_rules := str(state.get("run_rules_profile", "legacy_v04"))
	if not saved_rules in ["v05", "legacy_v04"]: return false
	if state.has("content_rules_profile") and not state.content_rules_profile is String: return false
	if (saved_rules == "legacy_v04") != (saved_content == "legacy_v04"): return false
	if str(state.screen) == "battle" and state.get("battle_snapshot", {}) is Dictionary and not state.get("battle_snapshot", {}).is_empty():
		var snapshot: Dictionary = state.battle_snapshot
		var snapshot_mechanics := str(snapshot.get("mechanics_profile", "legacy_v04"))
		var snapshot_content := str(snapshot.get("content_rules_profile", "v05" if snapshot_mechanics == "v05" else "legacy_v04"))
		if snapshot.has("content_rules_profile") and not snapshot.content_rules_profile is String: return false
		if snapshot_content != saved_content or (snapshot_mechanics == "v05") != (saved_rules == "v05"): return false
	if not state.get("experimental_rules", {}) is Dictionary or not state.get("recruit_plan", {}) is Dictionary or not state.get("last_recruit_summary", {}) is Dictionary: return false
	if not state.get("experimental_rules", {}).get("mechanics_options", {}) is Dictionary: return false
	if str(state.screen) == "recruit_review":
		var plan: Dictionary = state.get("recruit_plan", {})
		if saved_rules != "v05" or str(state.get("experimental_rules", {}).get("recruitment", "v05")) != "v05" or int(plan.get("schema_version", 0)) != 1: return false
		if not _characters.has(str(plan.get("role_id", ""))) or state.party.has(str(plan.get("role_id", ""))) or bool(state.get("supply_completed", true)): return false
		if not plan.get("offers") is Array or not plan.get("retained") is Array or not plan.get("base_revision") is String or not plan.get("txn_id") is String: return false
		var plan_uids: Array = []
		for entry in plan.retained:
			if not entry is Dictionary or not _cards.has(str(entry.get("id", ""))) or int(entry.get("uid", 0)) < 1 or not bool(entry.get("temporary", false)): return false
			if plan_uids.has(int(entry.uid)): return false
			plan_uids.append(int(entry.uid))
		var offer_ids: Array = []
		for offer in plan.offers:
			if not offer is Dictionary or not offer.get("existing") is Array or not _cards.has(str(offer.get("card_id", ""))) or not str(offer.get("action", "")) in ["add", "reuse", "undecided"]: return false
			if not offer.get("offer_id") is String or str(offer.offer_id).is_empty() or offer_ids.has(str(offer.offer_id)): return false
			offer_ids.append(str(offer.offer_id))
			for entry in offer.existing:
				if not entry is Dictionary or str(entry.get("id", "")) != str(offer.card_id) or int(entry.get("uid", 0)) < 1: return false
	var expected_length := 7 if saved_profile == "legacy7" else int([10, 13, 13][saved_stage - 1])
	if state.route.size() != expected_length: return false
	if int(state.get("gold", 0)) < 0 or not state.get("gold_history", []) is Array or not state.get("shop_state", {}) is Dictionary: return false
	if str(state.screen) in ["shop", "shop_remove"]:
		var shop: Dictionary = state.get("shop_state", {})
		if str(shop.get("node_id", "")) != str(state.current_node.get("id", "")) or not shop.get("inventory") is Array or int(shop.get("remove_price", -1)) < 0: return false
		for stock in shop.inventory:
			if not stock is Dictionary or int(stock.get("price", -1)) < 0 or not stock.get("sold") is bool: return false
			if str(stock.get("kind", "")) == "card" and not _cards.has(str(stock.get("content_id", ""))): return false
			if str(stock.get("kind", "")) == "relic" and not _relics.has(str(stock.get("content_id", ""))): return false
			if str(stock.get("kind", "")) == "record" and not _records.has(str(stock.get("content_id", ""))): return false
	var saved_step := int(state.get("step", -1))
	if saved_step < 0 or saved_step >= state.route.size():
		return false
	var node_ids: Array = []
	var has_edges: bool = state.route[0][0].has("next_ids") if state.route[0] is Array and not state.route[0].is_empty() and state.route[0][0] is Dictionary else false
	for row_index in range(state.route.size()):
		var row = state.route[row_index]
		if not row is Array or row.is_empty():
			return false
		for node in row:
			if not node is Dictionary or int(node.get("step", -1)) != row_index:
				return false
			var id := str(node.get("id", ""))
			if id == "" or node_ids.has(id) or not str(node.get("type", "")) in ["battle", "elite", "boss", "trial", "event", "rest", "shop", "chest", "ensemble"]:
				return false
			node_ids.append(id)
			if has_edges:
				if not node.get("next_ids") is Array:
					return false
				var exits: Array = node.next_ids
				if row_index == state.route.size() - 1:
					if not exits.is_empty(): return false
				else:
					if exits.is_empty() or not state.route[row_index + 1] is Array: return false
					var unique_exits: Array = []
					for target in exits:
						if unique_exits.has(str(target)) or not state.route[row_index + 1].any(func(next): return next is Dictionary and str(next.get("id", "")) == str(target)):
							return false
						unique_exits.append(str(target))
	for option in state.options:
		if not option is Dictionary:
			return false
	var needs_node: bool = str(state.screen) in ["battle", "rest", "event", "trial", "shop", "shop_remove", "chest", "ensemble", "ensemble_upgrade"] or (str(state.screen) == "reward" and str(state.get("reward_destination", "map")) != "recruit_bonus")
	if needs_node:
		var node_id := str(state.get("current_node", {}).get("id", ""))
		if not node_ids.has(node_id):
			return false
		if not state.route[saved_step].any(func(node): return str(node.id) == node_id):
			return false
	return true


func _saved_content_profile(state: Dictionary) -> String:
	# Old saves predate the content profile. Their own mechanics identity,
	# never today's new-game defaults, selects the frozen definitions.
	return str(state.get("content_rules_profile", "v05" if str(state.get("run_rules_profile", "legacy_v04")) == "v05" else "legacy_v04"))


func continue_game() -> bool:
	if not persistence_enabled:
		return false
	var state := _read_json(save_path)
	if not _valid_saved_run(state):
		return false
	night_boss_ids = state.get("act_boss_ids",state.get("night_boss_ids",{})).duplicate(true)
	night_reward_state = state.get("night_reward_state",{}).duplicate(true)
	map_profile = str(state.get("map_profile", "legacy7"))
	run_rules_profile = str(state.get("run_rules_profile", "legacy_v04"))
	content_rules_profile = _saved_content_profile(state)
	experimental_rules = state.get("experimental_rules", {}).duplicate(true)
	recruit_plan = state.get("recruit_plan", {}).duplicate(true)
	last_recruit_summary = state.get("last_recruit_summary", {}).duplicate(true)
	_last_recruit_txn = str(state.get("last_recruit_txn", ""))
	_extra_recruit_id = str(state.get("extra_recruit_id", ""))
	if not recruit_plan.is_empty():
		for entry in recruit_plan.get("retained", []): entry["uid"] = int(entry.get("uid", 0))
		for offer in recruit_plan.get("offers", []):
			offer["target_uid"] = int(offer.get("target_uid", -1))
			for entry in offer.get("existing", []): entry["uid"] = int(entry.get("uid", 0))
	generator_version = str(state.get("generator_version", map_profile))
	gold = int(state.get("gold", 0))
	gold_history = state.get("gold_history", []).duplicate(true)
	shop_state = state.get("shop_state", {}).duplicate(true)
	if not shop_state.is_empty():
		shop_state["remove_price"] = int(shop_state.get("remove_price", 60))
		for stock in shop_state.get("inventory", []): stock["price"] = int(stock.get("price", 0))
	normal_encounters = int(state.get("normal_encounters", 0))
	stage_normal_encounters = int(state.get("stage_normal_encounters", 0))
	map_generation_report = state.get("map_generation_report", {}).duplicate(true)
	party = state.party
	deck = state.deck
	supply_completed = bool(state.get("supply_completed", true))
	pending_acquisition = state.get("pending_acquisition", []).duplicate(true)
	acquisition_title = str(state.get("acquisition_title", "获得物品"))
	for item in pending_acquisition:
		if str(item.get("kind", "")) == "card":
			item["uid"] = int(item.get("uid", 0))
			item.entry["uid"] = int(item.entry.get("uid", 0))
	pending_trial_cards = state.get("pending_trial_cards", [])
	for entry in deck + pending_trial_cards:
		entry["uid"] = int(entry.get("uid", 0))
		entry["upgraded"] = bool(entry.get("upgraded", false))
		entry["temporary"] = bool(entry.get("temporary", false))
	relics = state.get("relics", [])
	records = state.get("records", [])
	upgraded_roles = state.get("upgraded_roles", [])
	stage = int(state.stage)
	step = int(state.step)
	hp = int(state.hp)
	max_hp = int(state.max_hp)
	route = state.route
	for row in route:
		for entry in row:
			entry["step"] = int(entry.get("step", 0))
			entry["column"] = int(entry.get("column", 0))
	# Migrate pre-branch saves in memory; no save is overwritten by loading.
	if not route[0][0].has("next_ids"):
		for row_index in range(route.size()):
			for entry in route[row_index]:
				entry["next_ids"] = []
				if row_index + 1 < route.size():
					for destination in route[row_index + 1]:
						entry.next_ids.append(str(destination.id))
	history = state.get("history", [])
	options = state.get("options", [])
	for option in options:
		if option.has("kept_trial_count"):
			option["kept_trial_count"] = int(option.kept_trial_count)
	screen = str(state.get("screen", "map"))
	message = str(state.get("message", ""))
	_uid = int(state.get("uid", deck.size()))
	battles_won = int(state.get("battles_won", 0))
	seed_value = int(state.get("seed_value", 1))
	_rng.seed = seed_value
	_rng.state = str(state.get("rng_state", "1")).to_int()
	_map_rng.seed = seed_value + 300007
	_map_rng.state = str(state.get("map_rng_state", str(_map_rng.state))).to_int()
	_enemy_rng.seed = seed_value + 900001
	_enemy_rng.state = str(state.get("enemy_rng_state", str(_enemy_rng.state))).to_int()
	_reward_destination = str(state.get("reward_destination", "map"))
	event_state = state.get("event_state", {}) if state.get("event_state", {}) is Dictionary else {}
	seen_events = state.get("seen_events", []) if state.get("seen_events", []) is Array else []
	model = null
	current_node = {}
	var saved_node: Dictionary = state.get("current_node", {})
	for row in route:
		for entry in row:
			if str(entry.get("id", "")) == str(saved_node.get("id", "")):
				current_node = entry
	if screen == "event" and event_state.is_empty():
		_open_event()
	if screen == "recruit_review" and (str(recruit_plan.get("base_revision", "")) != _recruit_revision() or not _recruit_offers_current()):
		_open_recruit()
		message += "\n原整合快照或配套候选已更新，请重新选择并确认；未提交任何变更。"
	if screen in ["ensemble", "ensemble_upgrade"]:
		_ensure_ensemble_choices(true)
		if NightRun.enabled(self):
			if screen == "ensemble": _open_ensemble()
			else: _open_upgrade_picker("ensemble_back")
	if NightRun.enabled(self) and str(event_state.get("id", "")) == "event_09":
		if screen == "event" and str(event_state.get("phase", "main")) == "main":
			_refresh_event_options()
		elif screen == "reward" and _reward_destination == "event_complete":
			var legal := _event_personal_pool()
			options = options.filter(func(option): return legal.has(str(option.get("card_id", ""))))
			if options.is_empty(): _event_empty_personal_reward()
	if stage >= 3 and screen == "trial":
		_open_ensemble()
	if stage >= 3 and screen == "event" and str(event_state.get("id", "")) == "event_08":
		if str(event_state.get("phase", "main")) == "borrow_role":
			_open_ensemble()
		elif str(event_state.get("phase", "main")) == "main":
			for option in options:
				if str(option.get("action", "")) == "borrow_role":
					option["title"] = "为身边的伙伴排练"
					option["description"] = "进入合奏排练：" + ensemble_description()
	if screen == "battle":
		var snapshot: Dictionary = state.get("battle_snapshot", {})
		model = Combat.new()
		if not snapshot.is_empty() and model.restore_state(content, snapshot):
			model.changed.connect(_on_combat_changed)
		else:
			model = null
			screen = "map"
			message = "战斗存档不可用，已恢复到本节点开始前。"
	changed.emit()
	return true


func _clear_save() -> void:
	if persistence_enabled and FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
