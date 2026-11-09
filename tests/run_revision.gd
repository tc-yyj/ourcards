extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const TEST_SAVE := "user://ourcards_test_revision.json"
const ANON := "0202101"
const SOYO := "0203101"
var failures: Array = []
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)


func fresh(event_id: String = ""):
	var game = Run.new()
	game.defaults["map_profile"] = "legacy7"
	game.defaults["run_rules_profile"] = "legacy_v04"
	game.persistence_enabled = false
	game.start_new(ANON, 1518)
	if event_id != "":
		game.route[0][0].type = "event"
		game.choose_node(str(game.route[0][0].id))
		game._open_event(event_id)
	return game


func roundtrip(game, label: String):
	game.persistence_enabled = true
	game.save_path = TEST_SAVE
	game.save_game()
	var restored = Run.new()
	restored.defaults["map_profile"] = "legacy7"
	restored.defaults["run_rules_profile"] = "legacy_v04"
	restored.save_path = TEST_SAVE
	check(restored.continue_game(), label + "可续玩")
	check(JSON.parse_string(JSON.stringify(restored.event_state)) == JSON.parse_string(JSON.stringify(game.event_state)), label + "事件子流程一致")
	check(JSON.stringify(restored.options) == JSON.stringify(game.options), label + "选项一致")
	check(JSON.parse_string(JSON.stringify(restored.route)) == JSON.parse_string(JSON.stringify(game.route)), label + "地图与边一致")
	check(restored._rng.state == game._rng.state, label + "随机状态一致")
	restored.persistence_enabled = false
	game.persistence_enabled = false
	return restored


func enter_supply(game) -> void:
	if game.screen == "victory":
		return
	check(game.screen == "map" and not game.supply_completed and game.step == 0, "换幕先到补给地图且不占关卡")
	var open: Array = game.get_map_nodes().filter(func(node): return node.available)
	check(open.size() == 1 and open[0].type == "supply", "换幕唯一可达的是入口补给")
	var before: int = game.deck.size()
	var progress: int = game.global_node_index()
	game.choose_node("supply_%d" % game.stage)
	check(game.screen == "recruit" and game.deck.size() == before and game.global_node_index() == progress, "点击补给进入招募且不发奖或推进")


func win(game) -> void:
	var combat = game.model
	check(combat != null and game.screen == "battle", "事件战斗真实启动")
	if combat == null: return
	combat.interactive_choices = false
	while not combat.pending_choice.is_empty():
		if combat.pending_choice.get("allow_cancel", true): combat.cancel_choice()
		else:
			var selected: Array = []
			for candidate in combat.pending_choice.candidates.slice(0, int(combat.pending_choice.min)):
				selected.append(candidate.uid)
			combat.choose_cards(selected)
	combat.energy = 99
	for enemy in combat.enemies:
		enemy.hp = 1
		enemy.block = 0
	for index in range(combat.enemies.size()):
		if game.screen != "battle": break
		combat.hand.append(combat.make_card("0100101"))
		combat.play_card(combat.hand.size() - 1, index)
	var wins: int = game.battles_won
	combat.changed.emit()
	check(game.battles_won == wins, "事件重复胜利信号不重复发奖")
	check(game.screen != "battle", "事件战斗结束后退出战斗页面")


func _run() -> void:
	_starters_and_map()
	_simple_events()
	_records()
	_battle_record_rewards()
	_encounters()
	_borrow_and_notes()
	_encore()
	_trial_retention()
	_old_save_migration()
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("RUN_REVISION " + JSON.stringify({"passed": failures.is_empty(), "checks": checks, "events": 10, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _battle_record_rewards() -> void:
	for kind in ["battle", "elite", "boss"]:
		for accept in [false, true]:
			var game = fresh()
			game.defaults["record_drop_chance"] = 1.0
			game.records = game.content.records.slice(0, 3).map(func(record): return str(record.id))
			var original_records: Array = game.records.duplicate()
			game.route[0][0].type = kind
			game.choose_node(str(game.route[0][0].id))
			var old_model = game.model
			win(game)
			check(game.screen == "event" and game.event_state.get("phase", "") == "record_replace", "满槽%s胜利仍产生唱片替换选择" % kind)
			var continuation: Dictionary = game.event_state.reward_continuation.duplicate(true)
			var reward_ids: Array = continuation.options.map(func(option): return str(option.card_id))
			var new_record := str(game.event_state.new_record)
			var deck_size: int = game.deck.size()
			var relics_before: Array = game.relics.duplicate()
			var upgrades_before: Array = game.upgraded_roles.duplicate()
			var state_before: int = game._rng.state
			check(game.options.size() == 4 and game.options[-1].id == "event_leave", "满槽UI提供3张替换和放弃选项")
			check(game.options[-1].description.contains("卡牌奖励"), "放弃文案说明继续卡牌奖励")
			check(game.step == 0 and game.stage == 1 and game.deck.size() == 8, "唱片选择前不吞卡奖或提前推进")
			game = roundtrip(game, "%s唱片待替换%s" % [kind, str(accept)])
			game.resolve_node("replace:1" if accept else "event_leave")
			check(game.screen == "reward" and game.event_state.is_empty(), "替换或放弃后恢复卡牌奖励")
			check(game.options.map(func(option): return str(option.card_id)) == reward_ids and game.message == continuation.message, "恢复原候选牌与获得说明")
			check(game._rng.state == state_before and game.relics == relics_before and game.upgraded_roles == upgrades_before, "恢复奖励不重掷唱片卡牌或遗物专武")
			check(game.records.size() == 3 and (game.records[1] == new_record if accept else game.records == original_records), "唱片仅替换指定槽或保持原样")
			check(game.step == 0 and game.stage == 1 and game.deck.size() == deck_size, "唱片操作本身不推进关卡或增加牌")
			old_model.changed.emit()
			game.resolve_node("replace:1")
			check(game.screen == "reward" and game.options.map(func(option): return str(option.card_id)) == reward_ids, "过期替换按钮或战斗信号不重复发奖")
			game = roundtrip(game, "%s唱片完成卡奖待领取" % kind)
			game.choose_reward(0)
			check(game.deck.size() == deck_size + 1, "唱片之后卡牌奖励仍可领取一次")
			check(game.screen == "map" and (not game.supply_completed if kind == "boss" else game.supply_completed), "唱片之后恢复普通路线或下一幕入口补给")
			var after_cards: int = game.deck.size()
			game.choose_reward(0)
			check(game.deck.size() == after_cards, "过期卡牌奖励不可再次领取")
	var final_game = fresh()
	final_game.stage = 3
	final_game.route = final_game._make_route()
	final_game.records = final_game.content.records.slice(0, 3).map(func(record): return str(record.id))
	final_game.defaults["record_drop_chance"] = 1.0
	final_game.route[0][0].type = "boss"
	final_game.choose_node(str(final_game.route[0][0].id))
	win(final_game)
	final_game = roundtrip(final_game, "最终首领唱片")
	final_game.resolve_node("event_leave")
	final_game.skip_reward()
	check(final_game.screen == "victory", "最终首领满槽唱片放弃后能正常通关")
	for capacity in [2, 3]:
		var game = fresh()
		game.records = game.content.records.slice(0, capacity).map(func(record): return str(record.id))
		game.defaults["record_drop_chance"] = 0.0
		game.choose_node(str(game.route[0][0].id))
		win(game)
		check(game.screen == "reward" and game.records.size() == capacity, "未掉落时无论容量都直接卡牌奖励")
	var corrupted = fresh()
	corrupted.records = corrupted.content.records.slice(0, 3).map(func(record): return str(record.id))
	corrupted.defaults["record_drop_chance"] = 1.0
	corrupted.choose_node(str(corrupted.route[0][0].id))
	win(corrupted)
	corrupted.persistence_enabled = true
	corrupted.save_path = TEST_SAVE
	corrupted.save_game()
	var state: Dictionary = corrupted._read_json(TEST_SAVE)
	var malformed: Dictionary = state.duplicate(true)
	malformed.event_state.reward_continuation.options = "invalid"
	check(not corrupted._valid_saved_run(malformed), "拒绝缺少合法待领卡奖的唱片存档")
	malformed = state.duplicate(true)
	malformed.event_state.reward_continuation.destination = "advance"
	check(not corrupted._valid_saved_run(malformed), "普通战唱片存档不得伪造跨幕推进")
	corrupted.persistence_enabled = false


func _starters_and_map() -> void:
	var base = fresh()
	for character in base.content.characters:
		var game = fresh()
		game.start_new(str(character.id), 551)
		check(game.deck.size() == 8, "每人8张起手" + str(character.name))
		var role_cards: Array = game.deck.filter(func(entry): return not game.get_card(entry).owner_ids.is_empty())
		check(role_cards.size() == 4, "每人4角色牌" + str(character.name))
		check(role_cards[0].id == role_cards[1].id and game.get_card(role_cards[0]).type == "attack", "角色打击重复两张" + str(character.name))
		check(int(game.get_card(role_cards[2]).cost) == 1 and int(game.get_card(role_cards[3]).cost) == 2, "角色特殊牌费用1与2" + str(character.name))
		check(game.get_card(role_cards[0]).owner_ids == [str(character.id)], "角色打击具有个人归属" + str(character.name))
	check(base.get_map_edges().size() > 0, "地图有持久化连接")
	for row_index in range(base.route.size() - 1):
		for node in base.route[row_index]:
			check(not node.next_ids.is_empty(), "每节点存在出口")
			for target in node.next_ids:
				check(base.route[row_index + 1].any(func(n): return str(n.id) == str(target)), "边仅连接下一层")
		for target in base.route[row_index + 1]:
			check(base.route[row_index].any(func(n): return n.next_ids.has(str(target.id))), "每节点至少一个入口")
	base.current_node = base.route[0][0]
	base._complete_node()
	var available: Array = base.get_map_nodes().filter(func(n): return n.available)
	check(available.size() > 0 and available.size() < base.route[1].size(), "选路限制真正排除一部分下一层")
	for node in base.route[1]:
		if not base.route[0][0].next_ids.has(str(node.id)):
			base.choose_node(str(node.id))
			check(base.screen == "map" and base.step == 1, "无法点击无连接的同层节点")
	base = roundtrip(base, "地图分支")
	check(base.get_map_nodes().filter(func(n): return n.available).size() == available.size(), "续玩保留可走分支")
	base.stage = 2
	base.step = 0
	check(base.global_node_index() == 8, "跨幕进度不归零")
	var dual_count := 0
	var triple_count := 0
	for progress in range(1, 22):
		for column in range(3):
			var encounter: Array = base._make_encounter("battle", progress, "", column)
			check(encounter.size() >= 1 and encounter.size() <= 3, "普通阵容1至3敌")
			if progress <= 2: check(encounter.size() == 1, "开局单敌教学")
			if encounter.size() == 2:
				dual_count += 1
				check(is_equal_approx(float(encounter[0].hp_share), 0.58) and is_equal_approx(float(encounter[1].attack_share), 0.60), "双敌预算共享")
			if encounter.size() == 3:
				triple_count += 1
				check(is_equal_approx(float(encounter[0].hp_share), 0.4) and is_equal_approx(float(encounter[2].attack_share), 0.45), "三敌预算共享")
	check(dual_count > 0 and triple_count > 0, "路线支持双敌和三敌")
	for character in base.content.characters:
		var game = fresh()
		if str(character.id) == ANON: game.start_new("0201101", 198)
		game._advance_stage()
		enter_supply(game)
		var before: int = game.deck.size()
		game.recruit(str(character.id))
		var added: Array = game.deck.slice(before)
		check(added.size() == 4, "正式招募3角色加1双色:" + str(character.name))
		check(added[0].id != added[1].id and added[1].id != added[2].id, "招募角色三牌不重复:" + str(character.name))
		check(game.get_card(added[1]).cost == 1 and game.get_card(added[2]).cost == 2, "招募包含1费及2费特殊:" + str(character.name))
		check(game.get_card(added[3]).owner_ids.size() == 2, "招募双色须立即可用:" + str(character.name))


func _simple_events() -> void:
	var game = fresh("event_01")
	game.hp = 40
	game.resolve_node("croquette_heal")
	check(game.hp == 52 and game.step == 1, "可乐饼回血12")
	game = fresh("event_01")
	game.resolve_node("croquette_max")
	check(game.hp == 90 and game.max_hp == 93 and game.step == 1, "生命上限只增3不回血")
	game = fresh("event_02")
	game.resolve_node("setlist_remove")
	check(game.hp == 90 and game.options.size() == 5, "删牌选择前不扣血且只列4无色牌")
	game.resolve_node("event_back")
	check(game.hp == 90 and game.history.filter(func(item): return str(item).begins_with("遇见事件：排练前")).size() == 1, "取消删牌不扣血不重复事件历史")
	game.resolve_node("setlist_remove")
	game = roundtrip(game, "删牌确认前")
	var choice_id := str(game.options[0].id)
	game.resolve_node(choice_id)
	game.resolve_node(choice_id)
	check(game.hp == 84 and game.deck.size() == 7 and game.step == 1, "扣6删无色仅结算一次")
	game = fresh("event_02")
	game.resolve_node("setlist_role")
	check(game.screen == "reward" and game.options.size() == 3, "正式角色牌三选一")
	check(game.options.all(func(option): return game.get_card(str(option.card_id)).owner_ids == [ANON]), "角色奖励不混入无色和未招募角色")
	game.choose_reward(0)
	check(game.deck.size() == 9 and game.step == 1, "事件卡牌只发1张")
	game = fresh("event_03")
	game.resolve_node("practice_upgrade")
	check(game.options.filter(func(option): return option.has("card_id")).size() == 4, "加练只升级角色牌")
	game.resolve_node(str(game.options[0].id))
	check(game.hp == 82 and game.deck.filter(func(entry): return entry.upgraded).size() == 1, "加练扣8升级一次")
	game = fresh("event_03")
	game.hp = 8
	game._open_event("event_03")
	check(bool(game.options[0].disabled), "生命代价不能致死")
	game.resolve_node("practice_upgrade")
	check(game.hp == 8 and str(game.event_state.phase) == "main", "低生命无法绕过禁用按钮")
	game.resolve_node("practice_leave")
	check(game.step == 1, "加练可安全离开")


func _records() -> void:
	var game = fresh("event_04")
	var old_record := str(game.records[0])
	game.resolve_node("listening_trade")
	game.resolve_node("trade:0")
	check(game.records.is_empty() and game.options.size() == 3, "交换先交出原唱片并三选一")
	check(game.options.all(func(option): return str(option.id) != "record:" + old_record), "交换候选不含交出唱片")
	game = roundtrip(game, "唱片交换候选")
	game.resolve_node(str(game.options[0].id))
	check(game.records.size() == 1 and game.records[0] != old_record and game.step == 1, "唱片交换恢复后一进一出")
	game = fresh("event_04")
	game.records = ["0701101", "0702101", "0703101"]
	game.resolve_node("listening_random")
	game.resolve_node(str(game.options[0].id))
	check(game.screen == "event" and game.event_state.phase == "record_replace" and game.records.size() == 3, "满仓唱片进入替换")
	var desired := str(game.event_state.new_record)
	game = roundtrip(game, "唱片替换")
	game.resolve_node("replace:1")
	check(game.records.size() == 3 and game.records[1] == desired and game.step == 1, "唱片替换不溢出")
	game = fresh("event_04")
	game.records = []
	game._open_event("event_04")
	check(bool(game.options[0].disabled), "没有唱片无法交换")
	game.resolve_node("listening_random")
	game.resolve_node("event_leave")
	check(game.records.is_empty() and game.step == 1, "随机唱片可以放弃")


func _encounters() -> void:
	var game = fresh("event_05")
	game.resolve_node("ring_accept")
	check(game.model.progress == 1, "事件战使用所在节点进度")
	game = roundtrip(game, "事件战斗中")
	win(game)
	check(game.event_state.phase == "targeted_role" and game.deck.size() == 8 and game.relics.size() == 2 and game.records.size() == 1, "补位战无普通掉落并选择正式角色")
	game.resolve_node("role:" + ANON)
	game = roundtrip(game, "定向奖励")
	game.choose_reward(0)
	check(game.step == 1 and game.deck.size() == 9, "定向奖励只推进1节点")
	var seen_normal := false
	var seen_elite := false
	var seen_record := false
	var seen_battle := false
	for seed_number in range(1, 80):
		game = fresh("event_06")
		game._rng.seed = seed_number * 7919 + 20261018
		game.resolve_node("circle_accept")
		var id := str(game.model.enemies[0].id)
		var elite: bool = game.content.enemies.any(func(enemy): return str(enemy.id) == id and str(enemy.tier) == "elite")
		seen_elite = seen_elite or elite
		seen_normal = seen_normal or not elite
		if seed_number <= 3:
			win(game)
			check(game.relics.size() == 3 and game.records.size() == 1 and game.deck.size() == 8 and game.step == 1, "压轴普通或精英均只给1遗物")
		game = fresh("event_07")
		game._rng.seed = seed_number * 7919 + 20261018
		game.resolve_node("alley_follow")
		if game.screen == "battle":
			seen_battle = true
			if seed_number <= 3:
				win(game)
				game.resolve_node(str(game.options[0].id))
				check(game.records.size() == 2 and game.deck.size() == 8 and game.relics.size() == 2, "猫巷战斗仅奖励唱片")
		else:
			seen_record = true
	check(seen_normal and seen_elite, "75/25事件两种战斗分支可达")
	check(seen_record and seen_battle, "60/40事件两种分支可达")


func _borrow_and_notes() -> void:
	var game = fresh("event_08")
	game.resolve_node("score_borrow")
	check(game.options.size() == 4 and game.options.all(func(option): return str(option.id) != "role:" + ANON), "借谱只列未入队角色")
	game.resolve_node("role:" + SOYO)
	check(game.party == [ANON] and game.deck.filter(func(entry): return entry.temporary).size() == 2, "借谱不增加正式成员")
	game._advance_stage()
	enter_supply(game)
	check(game.deck.filter(func(entry): return entry.temporary).is_empty(), "事件借牌离幕移除")
	game = fresh("event_08")
	game.resolve_node("score_current")
	game.choose_reward(0)
	check(game.deck.size() == 9 and game.deck.filter(func(entry): return entry.temporary).is_empty(), "借谱也可选永久正式角色牌")
	game = fresh("event_09")
	game.party.append(SOYO)
	game.stage = 2
	game._open_event("event_09")
	game.resolve_node("notes_dual")
	check(game.options.size() > 0 and game.options.all(func(option): return game.get_card(str(option.card_id)).owner_ids.size() == 2), "合奏只给当前可用双色牌")
	game.choose_reward(0)
	check(game.deck.size() == 9 and game.step == 1, "合奏双色选择正常推进")
	game = fresh("event_09")
	game.party.append(SOYO)
	game.stage = 2
	game._open_event("event_09")
	game.resolve_node("notes_upgrade")
	game.resolve_node(str(game.options[0].id))
	check(game.hp == 90 and game.deck.filter(func(entry): return entry.upgraded).size() == 1, "合奏免费升级角色牌")
	var seen: Array = []
	game = fresh()
	for index in range(9):
		game._open_event()
		check(not seen.has(str(game.event_state.id)) and str(game.event_state.id) != "event_09", "单人事件不重复且合奏笔记不出现")
		seen.append(str(game.event_state.id))


func _encore() -> void:
	var game = fresh("event_10")
	game.resolve_node("encore_accept")
	win(game)
	check(game.screen == "reward" and game._reward_destination == "event_encore", "安可首战只有卡牌奖励")
	game.choose_reward(0)
	check(game.deck.size() == 9 and game.screen == "event" and game.step == 0, "安可卡牌后仍留在同节点")
	game = roundtrip(game, "安可继续邀请")
	game.resolve_node("encore_continue")
	check(game.model.progress == 1 and game.event_state.battle_number == 2, "安可第二战不增加节点进度")
	win(game)
	check(game.step == 1 and game.relics.size() == 3 and game.records.size() == 1 and game.deck.size() == 9, "两战只得1卡1遗物且推进1节点")
	game.resolve_node("encore_continue")
	check(game.step == 1 and game.battles_won == 2, "安可不能开启第三战")
	game = fresh("event_10")
	game.resolve_node("encore_accept")
	win(game)
	game.skip_reward()
	game.resolve_node("event_leave")
	check(game.step == 1 and game.battles_won == 1 and game.deck.size() == 8, "安可可以跳过卡牌并谢幕")


func _old_save_migration() -> void:
	var game = fresh()
	game.persistence_enabled = true
	game.save_path = TEST_SAVE
	game.save_game()
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	old.erase("event_state")
	old.erase("seen_events")
	for row in old.route:
		for node in row: node.erase("next_ids")
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var restored = Run.new()
	restored.defaults["map_profile"] = "legacy7"
	restored.defaults["run_rules_profile"] = "legacy_v04"
	restored.save_path = TEST_SAVE
	check(restored.continue_game(), "旧版无地图边存档可加载")
	check(restored.route[0][0].next_ids.size() == restored.route[1].size(), "旧版存档保留自由下一层路线")
	var again = Run.new()
	again.defaults["map_profile"] = "legacy7"
	again.defaults["run_rules_profile"] = "legacy_v04"
	again.save_path = TEST_SAVE
	check(again.continue_game() and again.get_map_edges() == restored.get_map_edges(), "同一旧档反复加载地图一致")
	check(FileAccess.get_file_as_string(TEST_SAVE) == JSON.stringify(old), "加载旧档不写入原存档")


func _trial_retention() -> void:
	var game = fresh("event_08")
	game.resolve_node("score_borrow")
	game.resolve_node("role:" + SOYO)
	game._add_card("0103201", true)
	game._add_card("0101101", true)
	var keep: Array = game.deck.filter(func(entry): return entry.temporary and game.get_card(entry).owner_ids.has(SOYO)).duplicate(true)
	check(keep.size() == 3, "试演同角色多来源借牌均可保留")
	for entry in game.deck:
		if int(entry.uid) == int(keep[0].uid): entry.upgraded = true
	game._advance_stage()
	enter_supply(game)
	check(game.deck.filter(func(entry): return entry.temporary).is_empty() and game.pending_trial_cards.size() == 4, "幕末借牌移到招募暂存")
	check(game.options.any(func(option): return str(option.id) == SOYO and int(option.kept_trial_count) == 3), "招募界面展示可保留数")
	game = roundtrip(game, "试演暂存的招募界面")
	check(game.pending_trial_cards.size() == 4, "招募续玩保留全部暂存牌")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	for corruption in ["wrong_type", "unknown_card", "duplicate_uid", "out_of_uid_range", "not_temporary"]:
		var bad: Dictionary = saved.duplicate(true)
		match corruption:
			"wrong_type": bad.pending_trial_cards = "invalid"
			"unknown_card": bad.pending_trial_cards[0].id = "missing"
			"duplicate_uid": bad.pending_trial_cards[0].uid = bad.deck[0].uid
			"out_of_uid_range": bad.pending_trial_cards[0].uid = int(bad.uid) + 1
			"not_temporary": bad.pending_trial_cards[0].temporary = false
		check(not game._valid_saved_run(bad), "损坏试演暂存拒绝:" + corruption)
	game.recruit(ANON)
	game.recruit("missing")
	check(game.pending_trial_cards.size() == 4 and game.party == [ANON], "无效或重复角色不消耗暂存")
	var before: int = game.deck.size()
	game.recruit(SOYO)
	check(game.deck.size() == before + 7, "三张试演转正额外叠加三角色一双色招募包")
	check(game.pending_trial_cards.is_empty(), "招募完成归还其他借牌并清空暂存")
	for kept in keep:
		var matches: Array = game.deck.filter(func(entry): return int(entry.uid) == int(kept.uid))
		check(matches.size() == 1 and not bool(matches[0].temporary), "转正保持UID且取消临时状态")
	var retained: Array = game.deck.filter(func(entry): return int(entry.uid) == int(keep[0].uid))
	check(retained[0].upgraded, "转正保留已升级状态")
	var count: int = game.deck.size()
	game.recruit(SOYO)
	check(game.deck.size() == count and game.party.size() == 2, "招募重复点击不能再转正发牌")
	game = roundtrip(game, "借牌转正后的地图")
	check(game.pending_trial_cards.is_empty() and game.deck.size() == count, "转正状态续玩准确")
	game = fresh("event_08")
	game.resolve_node("score_borrow")
	game.resolve_node("role:" + SOYO)
	game._advance_stage()
	enter_supply(game)
	game.recruit("0201101")
	check(game.deck.size() == 12 and game.pending_trial_cards.is_empty() and not game.deck.any(func(entry): return game.get_card(entry).owner_ids == [SOYO]), "未选试演角色则全部归还")
	game.stage = 3
	game._add_card("0104101", true)
	game._advance_stage()
	enter_supply(game)
	check(game.screen == "victory" and game.pending_trial_cards.is_empty() and not game.deck.any(func(entry): return entry.temporary), "第三幕通关无招募故归还全部借牌")
	game = fresh("event_08")
	game.resolve_node("score_borrow")
	game.resolve_node("role:" + SOYO)
	game._gain_relic("0403103")
	game._advance_stage()
	enter_supply(game)
	game.recruit(SOYO)
	check(game.screen == "reward" and game.deck.size() == 14 and game.pending_trial_cards.is_empty(), "招募遗物奖励前已完成且仅完成一次转正")
	game = roundtrip(game, "借牌转正后的招募遗物奖励")
	game.choose_reward(0)
	check(game.screen == "map" and game.step == 0 and game.deck.size() == 15, "续玩额外奖励不跳节点或重复试演转正")
