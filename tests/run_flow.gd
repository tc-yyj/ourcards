extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
var failures: Array = []
var summaries: Array = []
var assertion_count: int = 0
var report_path: String = "res://tests/run_flow_result.json"


func _new_test_run():
	var game = Run.new()
	game.defaults["map_profile"] = "legacy7"
	game.defaults["run_rules_profile"] = "legacy_v04"
	game.save_path = "user://ourcards_test_run_flow.json"
	return game


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--report-path="):
			report_path = str(argument).trim_prefix("--report-path=")
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	assertion_count += 1
	if not condition:
		failures.append(label)
		if failures.size() <= 10:
			push_error(label)


func _run() -> void:
	var base = _new_test_run()
	check(base.content.get("characters", []).size() == 5, "五个可选角色")
	for character in base.content.get("characters", []):
		var game = _new_test_run()
		game.start_new(str(character.id), 20261018)
		check(game.party.size() == 1 and game.stage == 1, "单人开局:" + str(character.name))
		check(game.deck.size() == 8, "起始牌组8张:" + str(character.name))
		check(game.deck.filter(func(c): return c.id == "0100101").size() == 2 and game.deck.filter(func(c): return c.id == "0100201").size() == 2, "两打击两防御:" + str(character.name))
		if str(character.id) == "0203101":
			var starter_ids: Array = game.deck.map(func(c): return str(c.id))
			check(starter_ids.has("0103102") and not starter_ids.has("0103301"), "素世开局可体验回复进攻配合")
		check(game.hp == game.max_hp and game.max_hp == 90, "初始船票生效")
		check(game.get_map_nodes().filter(func(n): return n.available).size() == 2, "首层可选两个节点")
		check(str(game.route[0][0].enemy_id) != str(game.route[0][1].enemy_id), "首层两条战斗路线对手不同")
		var before = game.deck.duplicate(true)
		var saved_hp: int = game.hp
		var restored = _new_test_run()
		check(restored.continue_game(), "续玩读取成功")
		check(restored.deck == before and restored.hp == saved_hp and restored.party == game.party, "续玩保持牌组角色生命")
		_play_run(game)
	# Exercise every three-character combination, including teams without Soyo healing.
	var roles: Array = base.content.get("characters", []).map(func(c): return str(c.id))
	for a in range(roles.size()):
		for b in range(a + 1, roles.size()):
			for c in range(b + 1, roles.size()):
				for sample in range(2):
					var game = _new_test_run()
					game.start_new(str(roles[a]), 3100 + a * 31 + b * 7 + c + sample * 100)
					_play_run(game, [roles[b], roles[c]])
	# Exercise stage transition and audition removal without bypassing a battle result.
	var travel = _new_test_run()
	travel.start_new("0202101", 77)
	travel.step = 3
	travel.route[2][0].visited = true
	travel.choose_node(str(travel.route[3][0].id))
	check(travel.screen == "trial", "必经试演")
	travel.resolve_node("0203101")
	check(travel.deck.filter(func(c): return c.temporary).size() == 2, "试演临时借两牌")
	travel._advance_stage()
	check(travel.stage == 2 and travel.screen == "map" and not travel.supply_completed and travel.step == 0, "位面切换先进入入口补给地图")
	travel.choose_node("supply_2")
	check(travel.screen == "recruit" and travel.party.size() == 1 and travel.step == 0, "点击补给才招募且不消耗关卡")
	check(travel.deck.filter(func(c): return c.temporary).is_empty(), "离开位面删除全部借牌")
	travel.recruit("0203101")
	check(travel.party.size() == 2 and travel.screen == "map", "正式招募第二人")
	var node_id: String = str(travel.route[0][0].id)
	travel.choose_node(node_id)
	check(travel.model.base_energy == 3, "第二位面基础能量3")
	travel.model = null
	travel.screen = "map"
	travel.step = 5
	travel.route[4][0].visited = true
	travel.choose_node(str(travel.route[5][0].id))
	travel.resolve_node("upgrade")
	if not travel.options.is_empty():
		travel.resolve_node(str(travel.options[0].id))
	check(travel.deck.filter(func(c): return c.upgraded).size() == 1, "休整升级单张牌")
	travel._clear_save()
	var report := {"assertions": assertion_count, "failures": failures, "autoplay": summaries, "status": "passed" if failures.is_empty() else "failed"}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	else:
		check(false, "测试报告可写:" + report_path)
	print(JSON.stringify({"status": report.status, "assertions": assertion_count, "runs": summaries.size(), "wins": summaries.filter(func(s): return s.screen == "victory").size(), "failures": failures.slice(0, 10)}))
	quit(0 if failures.is_empty() else 1)


func _play_run(game, recruit_order: Array = []) -> void:
	var node_count: int = 0
	var safety: int = 0
	var actions: int = 0
	while game.screen != "victory" and game.screen != "defeat" and safety < 300:
		safety += 1
		match game.screen:
			"map":
				var choices: Array = game.get_map_nodes().filter(func(n): return n.available)
				if choices.is_empty():
					check(false, "地图没有可达节点")
					break
				var chosen = choices[0]
				for node in choices:
					if str(node.type) == "rest" and game.hp < game.max_hp * 0.85:
						chosen = node
					elif str(node.type) == "event" and str(chosen.type) != "rest":
						chosen = node
				game.choose_node(str(chosen.id))
				if str(chosen.type) == "supply":
					check(game.screen == "recruit" and game.step == 0 and game.party.size() == game.stage - 1, "下一位面入口补给只打开招募")
				else:
					node_count += 1
			"battle":
				var combat = game.model
				combat.interactive_choices = false
				var rounds: int = 0
				while game.screen == "battle" and rounds < 90:
					rounds += 1
					var choice_guard: int = 0
					while not combat.pending_choice.is_empty() and choice_guard < 10:
						choice_guard += 1
						if bool(combat.pending_choice.get("allow_cancel", true)):
							combat.cancel_choice()
						else:
							var chosen: Array = []
							for item in combat.pending_choice.get("candidates", []).slice(0, int(combat.pending_choice.get("min", 1))):
								chosen.append(item.uid)
							combat.choose_cards(chosen)
					var card_guard: int = 0
					while game.screen == "battle" and card_guard < 100:
						card_guard += 1
						var best: int = -1
						var score: float = -100000.0
						for index in range(combat.hand.size()):
							if not combat.can_play(index):
								continue
							var card: Dictionary = combat.get_card(combat.hand[index])
							var value := _score_card(card, combat, index)
							if value > score:
								score = value
								best = index
						if best < 0:
							break
						var target: int = 0
						for index in range(combat.enemies.size()):
							if int(combat.enemies[index].hp) > 0:
								target = index
								break
						if not combat.play_card(best, target):
							check(false, "可用牌未能打出")
							break
						actions += 1
					if game.screen == "battle":
						if combat.hp < combat.max_hp - 10 and not combat.records.is_empty():
							combat.use_record(0, 0, str(combat.party[0]))
						if game.screen == "battle":
							combat.end_turn()
				check(rounds < 90, "战斗在90回合内终结")
				if rounds >= 90:
					break
			"reward":
				game.choose_reward(0)
			"ensemble":
				game.resolve_node("ensemble_leave")
			"trial":
				game.resolve_node(str(game.options[0].id))
			"recruit":
				var chosen_role: String = str(game.options[0].id)
				if not recruit_order.is_empty():
					chosen_role = str(recruit_order.pop_front())
				elif not game.party.has("0203101"):
					chosen_role = "0203101"
				game.recruit(chosen_role)
			"rest":
				game.resolve_node("heal")
			"event":
				var choice: Dictionary = {}
				for option in game.options:
					if bool(option.get("disabled", false)):
						continue
					if choice.is_empty(): choice = option
					if str(option.get("action", "")) in ["heal", "role_card", "leave"] or str(option.id) == "event_leave":
						choice = option
						break
				if choice.is_empty():
					check(false, "事件存在可选项")
					break
				game.resolve_node(str(choice.id))
			_:
				check(false, "未知流程页面:" + str(game.screen))
				break
	check(safety < 300, "流程没有卡死")
	summaries.append({"starter": game.party[0], "party": game.party, "screen": game.screen, "stage": game.stage, "hp": game.hp, "nodes": node_count, "actions": actions, "wins": game.battles_won})


func _score_card(card: Dictionary, combat, index: int) -> float:
	var score: float = float(combat.damage_preview(index, 0)) * 1.5
	for operation in card.get("operations", []):
		var amount: float = float(operation.get("amount", 0))
		match str(operation.get("op", "")):
			"block":
				var threat: float = 0
				for enemy in combat.enemies:
					var intent: Dictionary = enemy.get("intent", {})
					threat += float(intent.get("display_amount", intent.get("amount", 0))) * float(intent.get("hits", 1)) if str(intent.get("op", "")) in ["attack", "mimic"] else 0.0
				score += minf(amount, maxf(0, threat - combat.block)) * 1.7
			"heal": score += minf(amount, combat.max_hp - combat.hp) * 2
			"draw": score += amount * (4 if combat.energy > 0 else 1)
			"energy": score += amount * 9
			"exposed": score += amount * 4
			"power": score += 4
			"counter": score += amount * 3
			"amp", "flat", "strength": score += 4
	return score / maxf(0.6, float(card.get("cost", 1)))
