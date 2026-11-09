extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const TEST_SAVE := "user://ourcards_test_run_save.json"
var failures: Array = []
var assertions := 0


func _initialize() -> void:
	call_deferred("_run")


func check(value: bool, description: String) -> void:
	assertions += 1
	if not value:
		failures.append(description)
		push_error(description)


func fresh():
	var game = Run.new()
	game.defaults["map_profile"] = "legacy7"
	game.defaults["run_rules_profile"] = "legacy_v04"
	game.save_path = TEST_SAVE
	return game


func checkpoint(game, label: String):
	game.save_game()
	var restored = fresh()
	check(restored.continue_game(), label + "读取成功")
	check(restored.screen == game.screen and restored.stage == game.stage and restored.step == game.step, label + "流程位置一致")
	check(JSON.stringify(restored.deck) == JSON.stringify(game.deck), label + "永久牌组一致")
	check(restored.party == game.party and restored.relics == game.relics and restored.records == game.records, label + "队伍物品一致")
	check(restored._rng.state == game._rng.state, label + "旅程随机状态一致")
	check(JSON.stringify(restored.options) == JSON.stringify(game.options), label + "选择选项一致")
	if game.screen == "battle":
		check(restored.model != null, label + "战斗恢复")
		if restored.model != null:
			check(JSON.stringify(restored.model.save_state()) == JSON.stringify(game.model.save_state()), label + "战斗完整快照一致")
	return restored


func _run() -> void:
	var game = fresh()
	game.start_new("0202101", 9518)
	game.choose_node(str(game.route[0][0].id))
	var battle = game.model
	var first := -1
	for index in range(battle.hand.size()):
		if battle.can_play(index):
			first = index
			break
	check(first >= 0 and battle.play_card(first, 0), "战斗真实出牌")
	var restored = checkpoint(game, "回合中")
	if restored.model != null:
		game.model.end_turn()
		restored.model.end_turn()
		check(JSON.stringify(restored.model.save_state()) == JSON.stringify(game.model.save_state()), "续玩下一回合抽牌与敌人行动相同")
	# A record opens a real pre-payment card picker; save while it is open.
	game.records = ["0703102"]
	game.model.records = game.records.duplicate()
	game.model.use_record(0)
	check(not game.model.pending_choice.is_empty(), "换牌唱片打开选择")
	var pending = checkpoint(game, "唱片选择中")
	if pending.model != null:
		var selected: Array = []
		for item in game.model.pending_choice.get("candidates", []).slice(0, 2):
			selected.append(item.uid)
		game.model.choose_cards(selected)
		pending.model.choose_cards(selected)
		check(JSON.stringify(game.model.save_state()) == JSON.stringify(pending.model.save_state()), "续玩选择结算相同且仅消耗一次唱片")
	# Winning calls the normal Run listener and produces loot once.
	game.model.enemies[0].hp = 1
	game.model.energy = 10
	game.model.hand.append(game.model.make_card("0100101"))
	game.model.play_card(game.model.hand.size() - 1, 0)
	check(game.screen == "reward" and game.battles_won == 1, "战后奖励正常产生")
	var reward = checkpoint(game, "奖励页")
	var deck_count: int = reward.deck.size()
	reward.choose_reward(0)
	check(reward.screen == "map" and reward.step == 1 and reward.battles_won == 1, "续玩奖励只推进一次")
	check(reward.deck.size() == deck_count + 1 and reward.route[0][0].visited, "续玩节点标记与新卡正确")
	reward.choose_reward(0)
	check(reward.deck.size() == deck_count + 1 and reward.step == 1, "过期奖励不能重复领取")
	# Each non-combat screen autosaves as soon as entered.
	for kind in ["rest", "event", "trial"]:
		var sample = fresh()
		sample.start_new("0202101", 75)
		sample.route[0][0].type = kind
		sample.choose_node(str(sample.route[0][0].id))
		var automatic = fresh()
		check(automatic.continue_game() and automatic.screen == kind, kind + "进入即自动保存")
		var choice = checkpoint(sample, kind)
		if kind == "rest":
			choice.resolve_node("upgrade")
			var upgrade = fresh()
			check(upgrade.continue_game() and upgrade.options == choice.options, "升级选择页自动保存")
			upgrade.resolve_node(str(upgrade.options[0].id))
			check(upgrade.deck.filter(func(c): return c.upgraded).size() == 1 and upgrade.step == 1, "续玩升级一次并离开节点")
		elif kind == "trial":
			choice.resolve_node(str(choice.options[0].id))
			check(choice.deck.filter(func(c): return c.temporary).size() == 2 and choice.step == 1, "续玩试演获得两张借牌")
			choice.route[1][0].type = "rest"
			choice.choose_node(str(choice.route[1][0].id))
			choice.resolve_node("upgrade")
			check(choice.options.filter(func(o): return bool(o.get("temporary", false))).size() == 2, "升级预览保留借牌临时标记")
		else:
			choice._open_event("event_01")
			choice.save_game()
			var event_restore = fresh()
			check(event_restore.continue_game() and event_restore.event_state.id == "event_01", "事件子流程保存")
			event_restore.resolve_node("croquette_max")
			check(event_restore.max_hp == 93 and event_restore.hp == 90 and event_restore.step == 1, "续玩事件一次结算且上限不回血")
	# Recruitment bonus rewards intentionally have no current map node.
	var recruit = fresh()
	recruit.start_new("0202101", 3)
	recruit._gain_relic("0403103")
	recruit._advance_stage()
	check(recruit.screen == "map" and not recruit.supply_completed and recruit.step == 0, "新位面先在补给点而非自动招募")
	recruit = checkpoint(recruit, "入口补给页")
	recruit.choose_node("supply_2")
	check(recruit.screen == "recruit" and recruit.party.size() == 1 and recruit.step == 0, "点击补给后招募且进度不变")
	recruit = checkpoint(recruit, "招募页")
	recruit.recruit("0203101")
	check(recruit.screen == "reward", "招募遗物额外奖励")
	recruit = checkpoint(recruit, "招募奖励页")
	recruit.skip_reward()
	check(recruit.screen == "map" and recruit.step == 0 and recruit.party.size() == 2, "招募奖励不会跳过第一节点")
	# Reject malformed saves without mutating the fresh controller.
	var valid = JSON.parse_string(FileAccess.get_file_as_string(TEST_SAVE))
	for corruption in ["missing_deck", "wrong_party_type", "unknown_card", "duplicate_uid", "out_of_route", "wrong_screen", "empty_route"]:
		var bad: Dictionary = valid.duplicate(true)
		match corruption:
			"missing_deck": bad.erase("deck")
			"wrong_party_type": bad.party = "not an array"
			"unknown_card": bad.deck[0].id = "missing"
			"duplicate_uid": bad.deck[1].uid = bad.deck[0].uid
			"out_of_route": bad.step = 99
			"wrong_screen": bad.screen = "unknown"
			"empty_route": bad.route = []
		var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
		file.store_string(JSON.stringify(bad))
		file.close()
		var invalid = fresh()
		check(not invalid.continue_game() and invalid.screen == "title" and invalid.party.is_empty(), "损坏存档安全拒绝:" + corruption)
	recruit._clear_save()
	print(JSON.stringify({"status": "passed" if failures.is_empty() else "failed", "assertions": assertions, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
