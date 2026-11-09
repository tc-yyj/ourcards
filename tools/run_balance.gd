extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
var report_path := "res://builds/qa/run_balance.json"
var sample_count := 5
var reports: Array = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--report-path="): report_path = str(argument).trim_prefix("--report-path=")
		if str(argument).begins_with("--samples="): sample_count = maxi(1, str(argument).trim_prefix("--samples=").to_int())
	call_deferred("_run")


func _run() -> void:
	var base = Run.new()
	base.persistence_enabled = false
	var roles: Array = base.content.characters.map(func(role): return str(role.id))
	for a in range(roles.size()):
		for b in range(a + 1, roles.size()):
			for c in range(b + 1, roles.size()):
				for sample in range(sample_count):
					var team := [roles[a], roles[b], roles[c]]
					for index in range(sample % 3): team.push_back(team.pop_front())
					var game = Run.new()
					game.persistence_enabled = false
					var seed_number := 421000 + a * 10000 + b * 1000 + c * 100 + sample * 7919
					game.start_new(str(team[0]), seed_number)
					reports.append(play_run(game, team.slice(1), seed_number))
	var victory_count := reports.filter(func(report): return report.outcome == "victory").size()
	var stuck: Array = reports.filter(func(report): return report.outcome not in ["victory", "defeat"])
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"runs": reports.size(), "victories": victory_count, "stuck": stuck.size(), "reports": reports, "interpretation": "机械策略的观察样本；胜率不是玩家胜率，也不是平衡性通过标准。事件与休整路线取决于当前生命；所有存档关闭。"}, "\t"))
		file.close()
	print("RUN_BALANCE " + JSON.stringify({"runs": reports.size(), "victories": victory_count, "defeats": reports.size() - victory_count - stuck.size(), "stuck": stuck.size(), "report": report_path}))
	quit(0 if stuck.is_empty() else 1)


func play_run(game, recruitment: Array, seed_number: int) -> Dictionary:
	var planned_party: Array = [str(game.party[0])] + recruitment.duplicate()
	var battles: Array = []
	var support: Array = []
	var guard := 0
	var traversed := 0
	while game.screen not in ["victory", "defeat"] and guard < 400:
		guard += 1
		match str(game.screen):
			"map":
				var candidates: Array = game.get_map_nodes().filter(func(node): return node.available)
				if candidates.is_empty(): break
				var chosen: Dictionary = candidates[0]
				var best := -10000.0
				for node in candidates:
					var value := 0.0
					match str(node.type):
						"rest": value = 100.0 if game.hp < game.max_hp * 0.78 else 15.0
						"event": value = 60.0
						"battle": value = 40.0
						"elite": value = 30.0 if game.hp > game.max_hp * 0.8 else -20.0
					# A visible route can be planned one stop ahead. Prefer the lane
					# that preserves recovery rather than greedily taking an event
					# whose only exit is an elite encounter while already wounded.
					if game.hp < game.max_hp * 0.8 and game.step + 1 < game.route.size():
						var next_ids: Array = node.get("next_ids", [])
						if game.route[game.step + 1].any(func(next): return str(next.type) == "rest" and next_ids.has(str(next.id))):
							value += 65.0
					if value > best:
						best = value
						chosen = node
				game.choose_node(str(chosen.id))
				traversed += 1
			"battle":
				var combat = game.model
				combat.interactive_choices = false
				var entry_hp: int = combat.hp
				var rounds := 0
				var actions := 0
				var progress: int = game.global_node_index()
				var kind: String = str(game.current_node.type)
				var enemy_names: Array = combat.enemies.map(func(enemy): return str(enemy.name))
				while game.screen == "battle" and rounds < 100:
					rounds += 1
					resolve_pending(combat)
					var action_guard := 0
					while game.screen == "battle" and action_guard < 120:
						action_guard += 1
						var best := -1
						var score := -100000.0
						var target := first_target(combat)
						for index in range(combat.hand.size()):
							if not combat.can_play(index): continue
							var value := score_card(combat.get_card(combat.hand[index]), combat, index, target)
							if value > score:
								score = value
								best = index
						if best < 0: break
						if not combat.play_card(best, target): break
						actions += 1
						resolve_pending(combat)
					if game.screen == "battle":
						if combat.hp <= combat.max_hp - 12 and not combat.records.is_empty():
							combat.use_record(0, first_target(combat), str(combat.party[0]))
							resolve_pending(combat)
						if game.screen == "battle": combat.end_turn()
				battles.append({"stage": game.stage, "progress": progress, "kind": kind, "enemies": enemy_names, "entry_hp": entry_hp, "exit_hp": combat.hp, "max_hp": combat.max_hp, "net_hp_loss": entry_hp - combat.hp, "rounds": rounds, "actions": actions, "result": combat.result, "party": combat.party.duplicate(), "deck_size": game.deck.size()})
				if rounds >= 100: break
			"reward": game.choose_reward(0)
			"recruit": game.recruit(str(recruitment.pop_front()))
			"trial":
				game.resolve_node(str(game.options[posmod(seed_number, game.options.size())].id))
			"rest":
				var before: int = game.hp
				game.resolve_node("heal")
				support.append({"kind": "rest", "stage": game.stage, "hp_gain": game.hp - before})
			"event":
				var chosen: Dictionary = {}
				for option in game.options:
					if bool(option.get("disabled", false)): continue
					if chosen.is_empty(): chosen = option
					if str(option.get("action", "")) in ["heal", "role_card", "leave"] or str(option.id) == "event_leave":
						chosen = option
						break
				if chosen.is_empty(): break
				var before: int = game.hp
				var id: String = str(game.event_state.get("id", ""))
				game.resolve_node(str(chosen.id))
				support.append({"kind": "event", "id": id, "option": str(chosen.id), "stage": game.stage, "hp_gain": game.hp - before})
			_: break
	return {"seed": seed_number, "starter": game.party[0], "planned_party": planned_party, "final_party": game.party, "outcome": game.screen, "stage": game.stage, "hp": game.hp, "max_hp": game.max_hp, "traversed_nodes": traversed, "battles": battles, "support": support}


func resolve_pending(combat) -> void:
	var guard := 0
	while not combat.pending_choice.is_empty() and guard < 20:
		guard += 1
		if bool(combat.pending_choice.get("allow_cancel", true)):
			combat.cancel_choice()
		else:
			var picks: Array = []
			for candidate in combat.pending_choice.candidates.slice(0, int(combat.pending_choice.get("min", 1))): picks.append(candidate.uid)
			combat.choose_cards(picks)


func first_target(combat) -> int:
	var target := 0
	var lowest := 100000
	for index in range(combat.enemies.size()):
		var enemy: Dictionary = combat.enemies[index]
		if int(enemy.hp) > 0 and int(enemy.hp) + int(enemy.block) < lowest:
			lowest = int(enemy.hp) + int(enemy.block)
			target = index
	return target


func score_card(card: Dictionary, combat, index: int, target: int) -> float:
	var score := float(combat.damage_preview(index, target)) * 1.5
	for operation in card.get("operations", []):
		var amount := float(operation.get("amount", 0))
		match str(operation.get("op", "")):
			"block":
				var threat := 0.0
				for enemy in combat.enemies:
					if int(enemy.hp) <= 0: continue
					var intent: Dictionary = enemy.get("intent", {})
					if str(intent.get("op", "")) in ["attack", "mimic"]:
						threat += float(intent.get("display_amount", intent.get("amount", 0))) * float(intent.get("hits", 1))
				score += minf(amount, maxf(0, threat - combat.block)) * 1.7
			"heal": score += minf(amount, combat.max_hp - combat.hp) * 2
			"draw": score += amount * (4 if combat.energy > 0 else 1)
			"energy": score += amount * 9
			"exposed": score += amount * 4
			"power": score += 4
			"counter": score += amount * 3
			"amp", "flat", "strength": score += 4
	return score / maxf(0.6, float(card.get("cost", 1)))
