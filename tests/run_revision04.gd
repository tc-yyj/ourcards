extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const Maps = preload("res://scripts/run/map_generator.gd")
var checks: int = 0
var failures: Array = []
var report: Dictionary = {}


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)


func _initialize() -> void:
	var fallbacks := 0
	var min_branches := 999
	for act in range(1, 4):
		var generator := Maps.new()
		var fallback_rng := RandomNumberGenerator.new()
		fallback_rng.seed = 904036 + act
		var fallback: Array = generator._roads(act, fallback_rng, true)
		generator._rooms(fallback, act, fallback_rng, true)
		check(bool(generator.validate(fallback, act).valid), "保底地图实际检查%d" % act)
	for seed_value in range(500):
		for act in range(1, 4):
			var generator := Maps.new()
			var rows: Array = generator.generate(940000 + seed_value, act)
			check(bool(generator.last_report.valid), "地图%d幕%d" % [seed_value, act])
			check(rows.size() == [10, 13, 13][act - 1], "地图长度")
			min_branches = mini(min_branches, int(generator.last_report.meaningful_branches))
			if bool(generator.last_report.fallback): fallbacks += 1
	var run := Run.new()
	run.defaults["run_rules_profile"] = "legacy_v04"
	run.persistence_enabled = false
	run.start_new("0202101", 940036)
	check(run.route.size() == 10 and run.total_node_count() == 36, "新局36节点")
	check(run.gold == 70 and run.get_boss_preview().size() > 0, "初始金币与首领可见")
	check(run.pending_acquisition.any(func(item): return str(item.get("kind", "")) == "gold" and str(item.get("source", "")) == "首发补给" and int(item.get("amount", 0)) == 70), "初始金币获得来源")
	run.acknowledge_acquisition()
	var same := Run.new()
	same.defaults["run_rules_profile"] = "legacy_v04"
	same.persistence_enabled = false
	same.start_new("0202101", 940036)
	check(JSON.stringify(run.route) == JSON.stringify(same.route), "地图种子复现")
	# Reward draws cannot change the following act's roads or enemy formations.
	run._card_options(run._reward_pool(), 3)
	run.stage = 2
	same.stage = 2
	check(JSON.stringify(run._make_route()) == JSON.stringify(same._make_route()), "奖励与地图敌人随机独立")
	for role_id in ["0201101", "0202101", "0203101", "0204101", "0205101"]:
		var cards: Array = run.preview_trial_cards(role_id)
		check(cards.size() == 2, "试演两张" + role_id)
		check(cards.all(func(entry): return int(run.get_card(entry).cost) <= 2), "试演单张费用" + role_id)
	check(run.preview_trial_cards("0205101").any(func(entry): return str(entry.id) == "0105203"), "立希反击有来源")
	check(run.preview_trial_cards("0204101").any(func(entry): return str(entry.id) == "0104101"), "乐奈可循环攻击")
	run.stage = 1
	run.step = 1
	run.current_node = run.route[1][0]
	run.current_node["type"] = "shop"
	run._open_shop()
	var before_gold: int = run.gold
	var before_deck: int = run.deck.size()
	run.resolve_node("shop_remove")
	check(run.screen == "shop_remove", "商店删牌选择页")
	run.resolve_node("shop_cancel")
	check(run.gold == before_gold and run.deck.size() == before_deck, "取消删牌不收费")
	run.resolve_node("shop_remove")
	var borrowed_uid: int = run._uid + 1
	run._add_card("0105203", true)
	run.resolve_node("remove:%d" % borrowed_uid)
	check(run.gold == before_gold and run.deck.any(func(entry): return int(entry.uid) == borrowed_uid), "借牌不可商店删除")
	var permanent_uid: int = int(run.deck[0].uid)
	run.resolve_node("remove:%d" % permanent_uid)
	check(run.gold == before_gold - 60 and bool(run.shop_state.removed), "删牌扣费一次")
	run.resolve_node("shop_remove")
	check(run.screen == "shop", "每店删牌次数上限")
	run.gold = 300
	run._refresh_shop()
	var card_stock: Dictionary = run.options.filter(func(option): return str(option.get("kind", "")) == "card")[0]
	run.resolve_node(str(card_stock.id))
	var after_buy: int = run.gold
	var after_cards: int = run.deck.size()
	run.resolve_node(str(card_stock.id))
	check(run.gold == after_buy and run.deck.size() == after_cards and after_buy == 255, "库存售罄不重复扣款发货")
	# Isolated save covers inventory and deletion counters, never player save_path.
	run.persistence_enabled = true
	run.save_path = "res://builds/qa/revision04/run_isolated.json"
	run.save_game()
	var restored := Run.new()
	restored.defaults["run_rules_profile"] = "legacy_v04"
	restored.save_path = run.save_path
	check(restored.continue_game(), "商店存档加载")
	check(restored.gold == run.gold and JSON.stringify(restored.shop_state) == JSON.stringify(run.shop_state), "商店状态往返")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(run.save_path))
	# Genuine pre-v04 field absence selects legacy for the entire remaining run.
	var legacy := Run.new()
	legacy.defaults["run_rules_profile"] = "legacy_v04"
	legacy.defaults["map_profile"] = "legacy7"
	legacy.save_path = "res://builds/qa/revision04/run_legacy.json"
	legacy.start_new("0202101", 940037)
	var legacy_state = JSON.parse_string(FileAccess.get_file_as_string(legacy.save_path))
	for key in ["map_profile", "generator_version", "map_rng_state", "enemy_rng_state", "gold", "gold_history", "shop_state", "normal_encounters", "stage_normal_encounters", "map_generation_report"]: legacy_state.erase(key)
	var file := FileAccess.open(legacy.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy_state))
	file.close()
	var old := Run.new()
	old.defaults["run_rules_profile"] = "legacy_v04"
	old.save_path = legacy.save_path
	check(old.continue_game() and old.map_profile == "legacy7", "旧存档缺字段兼容")
	old.persistence_enabled = false
	old._advance_stage()
	check(old.stage == 2 and old.route.size() == 7 and old.total_node_count() == 21, "旧局后续不串新地图")
	run.persistence_enabled = false
	run.stage = 3
	run.party = ["0202101", "0201101", "0203101"]
	run.step = 3
	run.route = run._make_route()
	run.current_node = run.route[3][0]
	run._open_trial()
	check(run.screen == "ensemble" and not run.message.contains("下一位面"), "第三幕合奏代替借牌")
	check(run.options.filter(func(option): return str(option.id).begins_with("ensemble_card:")).all(func(option): return run.get_card(str(option.card_id)).get("owner_ids", []).all(func(id): return run.party.has(str(id)))), "合奏只有正式队伍双色")
	var fixed_candidates: String = JSON.stringify(run.current_node.ensemble_card_ids)
	var fixed_reward_state: String = str(run._rng.state)
	run.resolve_node("ensemble_upgrade")
	run.resolve_node("ensemble_back")
	check(run.screen == "ensemble" and run.step == 3, "合奏升级返回不消耗节点")
	check(JSON.stringify(run.current_node.ensemble_card_ids) == fixed_candidates and str(run._rng.state) == fixed_reward_state, "合奏升级返回不重抽不耗随机序列")
	run.persistence_enabled = true
	run.save_path = "res://builds/qa/revision04/ensemble_isolated.json"
	run.resolve_node("ensemble_upgrade")
	var ensemble_loaded := Run.new()
	ensemble_loaded.defaults["run_rules_profile"] = "legacy_v04"
	ensemble_loaded.save_path = run.save_path
	check(ensemble_loaded.continue_game(), "合奏选升级中途存档加载")
	ensemble_loaded.persistence_enabled = false
	ensemble_loaded.resolve_node("ensemble_back")
	check(JSON.stringify(ensemble_loaded.current_node.ensemble_card_ids) == fixed_candidates and str(ensemble_loaded._rng.state) == fixed_reward_state, "合奏存档后返回候选与随机序列固定")
	# Old choice pages retain their visible candidates; old upgrade pages lacked
	# the metadata and migrate once without consuming the reward RNG.
	for phase in ["ensemble", "ensemble_upgrade"]:
		if phase == "ensemble": run.resolve_node("ensemble_back")
		else: run.resolve_node("ensemble_upgrade")
		run.save_game()
		var old_ensemble = JSON.parse_string(FileAccess.get_file_as_string(run.save_path))
		old_ensemble.current_node.erase("ensemble_card_ids")
		for row in old_ensemble.route:
			for node in row: node.erase("ensemble_card_ids")
		var migration_file := FileAccess.open(run.save_path, FileAccess.WRITE)
		migration_file.store_string(JSON.stringify(old_ensemble))
		migration_file.close()
		var migrated := Run.new()
		migrated.defaults["run_rules_profile"] = "legacy_v04"
		migrated.save_path = run.save_path
		check(migrated.continue_game(), "旧合奏页面加载" + phase)
		migrated.persistence_enabled = false
		var migrated_candidates: String = JSON.stringify(migrated.current_node.ensemble_card_ids)
		migrated.resolve_node("ensemble_upgrade")
		migrated.resolve_node("ensemble_back")
		check(JSON.stringify(migrated.current_node.ensemble_card_ids) == migrated_candidates and str(migrated._rng.state) == fixed_reward_state, "旧合奏迁移不重抽不耗随机序列" + phase)
	run.persistence_enabled = false
	run.current_node = run.route[1].filter(func(node): return str(node.type) == "event")[0]
	run.step = 1
	run._open_event("event_08")
	check(run.options.all(func(option): return not str(option.get("description", "")).contains("下一位面")), "第三幕事件无未来招募承诺")
	run.resolve_node("score_borrow")
	check(run.screen == "ensemble", "第三幕借谱事件转合奏排练")
	var event_candidates: String = JSON.stringify(run.current_node.ensemble_card_ids)
	var event_rng: String = str(run._rng.state)
	for iteration in range(5):
		run.resolve_node("ensemble_upgrade")
		run.resolve_node("ensemble_back")
	check(JSON.stringify(run.current_node.ensemble_card_ids) == event_candidates and str(run._rng.state) == event_rng, "第三幕事件合奏往返不重抽不耗随机序列")
	run.upgraded_roles = ["0202101", "0201101"]
	run.step = 12
	run.current_node = run.route[12][0]
	run.pending_acquisition = []
	run._prepare_reward()
	check(run.screen == "victory" and run.options.filter(func(option): return option.has("card_id")).is_empty(), "最终首领直接战绩")
	check(run.upgraded_roles.has("0203101") and run.pending_acquisition.any(func(item): return str(item.get("kind", "")) == "role_upgrade" and str(item.get("id", "")) == "0203101"), "最终专武计入战绩并回执")
	var relic_run := Run.new()
	relic_run.defaults["run_rules_profile"] = "legacy_v04"
	relic_run.persistence_enabled = false
	relic_run.start_new("0202101", 940039)
	relic_run.stage = 3
	for roll in range(100):
		check(relic_run._random_relic() != "0403103", "第三幕不投放招募后遗物%d" % roll)
	for act in [1, 2]:
		relic_run.stage = act
		var appeared := false
		for roll in range(1000):
			if relic_run._random_relic() == "0403103": appeared = true
		check(appeared, "前两幕保留招募后遗物投放%d" % act)
	relic_run.map_profile = "legacy7"
	relic_run.stage = 3
	var legacy_appeared := false
	for roll in range(1000):
		if relic_run._random_relic() == "0403103": legacy_appeared = true
	check(legacy_appeared, "旧局保留第三幕原有投放行为")
	report = {"checks": checks, "failures": failures, "maps_checked": 1500, "fallbacks": fallbacks, "minimum_meaningful_branches": min_branches, "success": failures.is_empty()}
	var out := FileAccess.open("res://builds/qa/revision04/run_revision04_report.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(report, "\t"))
	out.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
