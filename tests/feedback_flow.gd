extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const ANON := "0202101"
const SOYO := "0203101"
const TAKI := "0205101"
var failures: Array = []
var assertions := 0
var test_path: String


func _initialize() -> void:
	test_path = "user://ourcards_feedback_flow_%d.json" % Time.get_ticks_usec()
	call_deferred("_run")


func check(value: bool, label: String) -> void:
	assertions += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh():
	var game = Run.new()
	game.defaults["map_profile"] = "legacy7"
	game.defaults["run_rules_profile"] = "legacy_v04"
	game.save_path = test_path
	return game


func checkpoint(game, label: String):
	game.save_game()
	var restored = fresh()
	check(restored.continue_game(), label + "可恢复")
	check(restored.screen == game.screen and restored.party == game.party and restored.step == game.step and restored.stage == game.stage, label + "流程保持")
	check(restored.supply_completed == game.supply_completed, label + "补给完成标记保持")
	check(JSON.stringify(restored.pending_acquisition) == JSON.stringify(game.pending_acquisition), label + "获得清单保持")
	check(restored.acquisition_title == game.acquisition_title and restored.deck == game.deck and restored.records == game.records and restored.relics == game.relics, label + "物品不重复发放")
	return restored


func available(game) -> Array:
	return game.get_map_nodes().filter(func(node): return bool(node.available))


func _run() -> void:
	var game = fresh()
	game.begin_journey(8819)
	check(game.party.is_empty() and game.deck.is_empty() and game.screen == "map", "开始旅程先显示地图而非自动首发")
	check(game.route.size() == 7 and game.step == 0 and game.global_node_index() == 1, "入口补给不占七关且不推进进度")
	check(available(game).size() == 1 and available(game)[0].type == "supply" and int(available(game)[0].step) == -1, "入口只允许底部补给")
	check(game.get_map_edges().filter(func(edge): return edge.from == "supply_1").size() == game.route[0].size(), "补给连到所有首层节点")
	game.choose_node(str(game.route[0][0].id))
	check(game.screen == "map" and game.party.is_empty(), "补给前不能进入战斗")
	game = checkpoint(game, "入口地图")
	var route_before := JSON.stringify(game.route)
	var seed_before: int = game.seed_value
	game.choose_node("supply_1")
	check(game.screen == "choose", "点击入口才选择首发")
	game = checkpoint(game, "首发选择")
	var initial_preview: Array = game.get_initial_preview(ANON)
	check(initial_preview.size() == 8, "首发预览八张牌")
	game.choose_initial_role("missing")
	check(game.party.is_empty(), "非法首发不发物品")
	game.choose_initial_role(ANON)
	check(game.party == [ANON] and game.deck.size() == 8 and game.screen == "map" and game.supply_completed, "领取首发补给后可前进")
	check(JSON.stringify(game.route) == route_before and game.seed_value == seed_before, "选择角色保留原地图与种子")
	check(initial_preview.map(func(card): return card.id) == game.deck.map(func(card): return card.id), "首发预览与实得完全相同")
	check(game.pending_acquisition.filter(func(item): return item.kind == "card").size() == 8, "八张初始牌全部记入获得展示")
	check(game.pending_acquisition.filter(func(item): return item.kind == "relic").size() == game.relics.size(), "初始遗物可见")
	check(game.pending_acquisition.filter(func(item): return item.kind == "record").size() == game.records.size(), "初始唱片可见")
	for item in game.pending_acquisition:
		check(not str(item.source).is_empty() and not str(item.name).is_empty() and not str(item.description).is_empty(), "获得内容有来源名称效果")
	var initial_receipt: Array = game.pending_acquisition.duplicate(true)
	game.choose_initial_role(ANON)
	game.choose_node("supply_1")
	check(game.deck.size() == 8 and game.pending_acquisition == initial_receipt, "重复首发/已完成补给无重复领取")
	game = checkpoint(game, "未确认获得清单")
	var state: Dictionary = game._read_json(test_path)
	for malformed in [{"kind": "unknown", "id": "none"}, {"kind": "card", "id": "missing", "source": "伪造", "name": "伪造", "description": "伪造", "display_label": "新增", "disposition": "new"}, {"kind": "relic", "id": str(game.relics[0]), "source": 7, "name": "伪造", "description": "伪造", "display_label": "新增", "disposition": "new"}]:
		var invalid := state.duplicate(true)
		invalid.pending_acquisition = [malformed]
		check(not game._valid_saved_run(invalid), "损坏获得清单拒绝恢复")
	game.acknowledge_acquisition()
	check(game.pending_acquisition.is_empty() and game.screen == "map" and game.step == 0 and game.deck.size() == 8, "确认只清展示不改变流程物品")
	game = checkpoint(game, "确认后的入口")
	check(game.pending_acquisition.is_empty(), "读档不会再次弹已确认获得")
	game.acknowledge_acquisition()
	check(game.deck.size() == 8, "重复确认不发牌")
	check(available(game).size() == 2 and available(game).all(func(node): return node.type == "battle"), "补给完成开放原首层两战斗")
	# Select an ordinary reward without relying on the user's game or an AI win.
	game.current_node = game.route[0][0]
	game.defaults.record_drop_chance = 0.0
	game._prepare_reward()
	var chosen_reward: String = str(game.options[0].card_id)
	game.choose_reward(0)
	check(game.deck.size() == 9 and game.pending_acquisition.size() == 1 and game.pending_acquisition[0].id == chosen_reward, "战后选择一牌真实入组并展示")
	check(str(game.pending_acquisition[0].source).contains("普通战斗"), "战后卡牌来源明确")
	game = checkpoint(game, "战后获得牌")
	game.acknowledge_acquisition()
	# Borrow two Soyo cards and upgrade one: recruitment must retain the UID.
	game.step = 3
	game.route[2][0].visited = true
	game.choose_node(str(game.route[3][0].id))
	game.resolve_node(SOYO)
	check(game.pending_acquisition.size() == 2 and game.pending_acquisition.all(func(item): return item.kind == "card" and item.acquisition_kind == "borrowed" and item.temporary), "回忆借牌展示两张临时牌")
	var borrowed: Array = game.deck.filter(func(entry): return bool(entry.temporary))
	borrowed[0].upgraded = true
	var retained_uid: int = int(borrowed[0].uid)
	game.acknowledge_acquisition()
	game._advance_stage()
	check(game.stage == 2 and game.screen == "map" and not game.supply_completed and game.party.size() == 1, "二位面不自动招募先显示地图补给")
	check(game.global_node_index() == 8 and game.route.size() == 7 and game.step == 0, "二位面补给不增加全局进度")
	check(available(game).size() == 1 and available(game)[0].id == "supply_2", "二位面只开放补给")
	game.recruit(SOYO)
	check(game.party.size() == 1, "未点击补给不能招募")
	game.choose_node(str(game.route[0][0].id))
	check(game.screen == "map", "补给前正式关卡锁定")
	game = checkpoint(game, "二位面补给前")
	game.choose_node("supply_2")
	check(game.screen == "recruit", "点击二位面补给打开招募")
	var recruit_preview: Array = game.get_recruit_preview(SOYO)
	check(recruit_preview.size() == 6 and recruit_preview.filter(func(item): return item.acquisition_kind == "retained").size() == 2, "招募预览含两张转正三角色一双色")
	check(recruit_preview.any(func(item): return int(item.get("uid", 0)) == retained_uid and item.upgraded and not item.temporary), "招募预览保留升级UID并转为永久")
	game = checkpoint(game, "二位面招募选择")
	var deck_before: int = game.deck.size()
	game.recruit(SOYO)
	check(game.party == [ANON, SOYO] and game.supply_completed and game.screen == "map", "正式补给招募完成")
	check(game.deck.size() == deck_before + recruit_preview.size(), "补给获得数量与预览相同")
	check(game.pending_acquisition.map(func(item): return item.id) == recruit_preview.map(func(item): return item.id), "补给实得顺序与预览相同")
	check(game.deck.any(func(entry): return int(entry.uid) == retained_uid and entry.upgraded and not entry.temporary), "试演升级原牌保留不重置UID")
	check(game.pending_trial_cards.is_empty(), "未匹配试演清空")
	var recruited_size: int = game.deck.size()
	game.recruit(SOYO)
	game.choose_node("supply_2")
	check(game.deck.size() == recruited_size and game.party.size() == 2, "重复补给/招募不能刷牌")
	game = checkpoint(game, "补给所得未确认")
	game.acknowledge_acquisition()
	game._advance_stage()
	check(game.stage == 3 and game.screen == "map" and available(game).size() == 1 and available(game)[0].id == "supply_3", "三位面同样在底部补给招募")
	check(game.global_node_index() == 15, "三位面正式首关仍是第十五节点")
	game.choose_node("supply_3")
	game.recruit(TAKI)
	check(game.party.size() == 3 and game.supply_completed, "第三位面补给完成三人队")
	game.acknowledge_acquisition()
	# Every item acquisition must be visible; existing relics must not pretend new.
	var duplicate_relic: String = str(game.relics[0])
	game._gain_relic(duplicate_relic)
	check(game.pending_acquisition.is_empty(), "已有遗物不会伪装重新获得")
	var new_relic: String = str(game._random_relic())
	game._gain_relic(new_relic, "测试精英战胜利")
	check(game.pending_acquisition.size() == 1 and game.pending_acquisition[0].kind == "relic" and game.pending_acquisition[0].source == "测试精英战胜利", "新遗物记录名称效果来源")
	game = checkpoint(game, "新遗物获得")
	game.acknowledge_acquisition()
	game.current_node = game.route[0][0]
	game.event_state = {"id": str(game._events.keys()[0]), "phase": "main"}
	game.screen = "event"
	game.records = ["0701101", "0702101", "0703101"]
	var new_record: String = "0703102"
	game._event_gain_record(new_record)
	check(game.screen == "event" and game.pending_acquisition.is_empty(), "唱片满槽尚未替换不显示假获得")
	game.save_game()
	game = checkpoint(game, "唱片替换前")
	game.resolve_node("replace:1")
	check(game.records.size() == 3 and str(game.records[1]) == new_record and game.pending_acquisition.size() == 1, "确认替换唱片后才获得")
	check(game.pending_acquisition[0].kind == "record" and game.pending_acquisition[0].replaced_id == "0702101", "唱片替换清单含交出唱片")
	game = checkpoint(game, "唱片替换后")
	game.acknowledge_acquisition()
	# Legacy saves have no new fields and must retain their old cards and state.
	var legacy = fresh()
	legacy.start_new(ANON, 912)
	var legacy_state: Dictionary = legacy._read_json(test_path)
	legacy_state.erase("supply_completed")
	legacy_state.erase("pending_acquisition")
	legacy_state.erase("acquisition_title")
	var legacy_file := FileAccess.open(test_path, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(legacy_state))
	legacy_file.close()
	var old = fresh()
	check(old.continue_game() and old.supply_completed and old.pending_acquisition.is_empty(), "旧存档自动视为已补给且无历史获得弹窗")
	check(old.deck == legacy.deck and old.party == legacy.party and available(old).size() == 2, "旧档牌组与可达路线保留")
	# A boss grants independently visible relic, record and weapon improvement.
	var boss = fresh()
	boss.start_new(ANON, 366)
	boss.acknowledge_acquisition()
	boss.defaults.record_drop_chance = 1.0
	boss.current_node = boss.route[0][0]
	boss.current_node.type = "boss"
	boss._prepare_reward()
	check(boss.pending_acquisition.filter(func(item): return item.kind == "relic").size() == 1, "首领遗物明确展示一次")
	check(boss.pending_acquisition.filter(func(item): return item.kind == "record").size() == 1, "首领唱片明确展示一次")
	check(boss.pending_acquisition.filter(func(item): return item.kind == "role_upgrade" and item.disposition == "upgraded").size() == 1, "专武提升展示升阶而非伪装新遗物")
	check(boss.pending_acquisition.all(func(item): return str(item.source).contains("位面首领")), "首领三种物品均注明获得场合")
	boss = checkpoint(boss, "首领物品获得待选卡")
	boss.acknowledge_acquisition()
	check(boss.screen == "reward" and boss.options.size() == 3, "确认首领物品后仍需选牌")
	boss.choose_reward(0)
	check(boss.pending_acquisition.size() == 1 and boss.pending_acquisition[0].kind == "card" and boss.stage == 2 and not boss.supply_completed, "首领选牌后清单与下幕补给同时保存")
	boss = checkpoint(boss, "首领卡牌与下幕补给")
	boss.acknowledge_acquisition()
	check(available(boss).size() == 1 and available(boss)[0].type == "supply", "确认首领牌后仍必须点击入口补给")
	# Paid event upgrades show the actual improved card and preserve its UID.
	var practice = fresh()
	practice.start_new(ANON, 233)
	practice.acknowledge_acquisition()
	practice.current_node = practice.route[0][0]
	practice.current_node.type = "event"
	practice._open_event("event_03")
	practice.resolve_node("practice_upgrade")
	var upgrade_uid: int = int(str(practice.options[0].id).trim_prefix("card:"))
	var size_before: int = practice.deck.size()
	practice.resolve_node(str(practice.options[0].id))
	check(practice.deck.size() == size_before and practice.pending_acquisition.size() == 1, "事件升级展示改变的牌且不添新副本")
	check(practice.pending_acquisition[0].upgraded and practice.pending_acquisition[0].acquisition_kind == "upgraded" and int(practice.pending_acquisition[0].uid) == upgrade_uid, "升级获得清单展示正确强化版原卡")
	check(str(practice.pending_acquisition[0].source).contains("立希的加练清单"), "事件强化标明具体来源")
	practice = checkpoint(practice, "事件升级结果")
	for character in legacy.content.get("characters", []):
		var compatible = fresh()
		compatible.start_new(str(character.id), 900)
		check(compatible.screen == "map" and compatible.party == [str(character.id)] and compatible.deck.size() == 8 and available(compatible).size() == 2, "旧start_new程序入口保持兼容")
		compatible._clear_save()
	game._clear_save()
	var result := {"status": "passed" if failures.is_empty() else "failed", "assertions": assertions, "failures": failures, "user_save_touched": false}
	var report := FileAccess.open("res://builds/qa/feedback_flow_result.json", FileAccess.WRITE)
	if report != null:
		report.store_string(JSON.stringify(result, "\t"))
		report.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
