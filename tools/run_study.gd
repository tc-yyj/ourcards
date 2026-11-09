extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const Combat = preload("res://scripts/combat/combat_model.gd")
const SOURCE_FILES := ["data/generated/content.json", "data/run_defaults.json", "data/events.json", "scripts/combat/combat_model.gd", "scripts/run/run_controller.gd"]
var report_path := "res://builds/qa/run_study.json"
var sample_count := 30
var profiles: Array = ["conservative", "aggressive"]
var simulation_ai := true
var reports: Array = []
var source_hashes: Dictionary = {}
var started_ms := 0
var live_profile := "conservative"
var pressure_override := ""
var phase_two_override := ""
var candidate_balance := false
var candidate_rana_upgrade := 15
var phase_pattern: Array = [8, 2, 18, 1]
var candidate_soyo_exhaust := true
var driver_hash := ""
var source_features: Dictionary = {}
var only_seed := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--report-path="): report_path = str(argument).trim_prefix("--report-path=")
		if str(argument).begins_with("--samples="): sample_count = maxi(1, str(argument).trim_prefix("--samples=").to_int())
		if str(argument).begins_with("--profile="): profiles = [str(argument).trim_prefix("--profile=")]
		if str(argument) == "--heuristic": simulation_ai = false
		if str(argument).begins_with("--pressure="): pressure_override = str(argument).trim_prefix("--pressure=")
		if str(argument).begins_with("--phase-two="): phase_two_override = str(argument).trim_prefix("--phase-two=")
		if str(argument) == "--candidate-balance": candidate_balance = true
		if str(argument).begins_with("--candidate-rana-upgrade="): candidate_rana_upgrade = int(str(argument).trim_prefix("--candidate-rana-upgrade="))
		if str(argument).begins_with("--phase-pattern="):
			var values := str(argument).trim_prefix("--phase-pattern=").split(",")
			if values.size() == 4: phase_pattern = [int(values[0]), int(values[1]), int(values[2]), int(values[3])]
		if str(argument) == "--keep-soyo-repeatable": candidate_soyo_exhaust = false
		if str(argument).begins_with("--only-seed="): only_seed = int(str(argument).trim_prefix("--only-seed="))
	call_deferred("_run")


func _hashes() -> Dictionary:
	var result: Dictionary = {}
	for path in SOURCE_FILES: result[path] = FileAccess.get_sha256("res://" + path)
	return result


func _run() -> void:
	started_ms = Time.get_ticks_msec()
	driver_hash = FileAccess.get_sha256("res://tools/run_study.gd")
	source_hashes = _hashes()
	var base = Run.new()
	base.persistence_enabled = false
	source_features = {"rules": base.content.get("rules", {}).duplicate(true), "source_workbook_sha256": base.content.get("source", {}).get("sha256", ""), "cards": {}, "final_boss": {}}
	for id in ["0102201", "0103201", "0104104", "0105103"]:
		var card: Dictionary = base.get_card(str(id))
		source_features.cards[str(id)] = {"operations": card.get("operations", []), "upgrade_operations": card.get("upgrade_operations", [])}
	for enemy in base.content.enemies:
		if str(enemy.id) == "0503103": source_features.final_boss = enemy.duplicate(true)
	var roles: Array = base.content.characters.map(func(role): return str(role.id))
	var combination_index := 0
	for a in range(roles.size()):
		for b in range(a + 1, roles.size()):
			for c in range(b + 1, roles.size()):
				for sample in range(sample_count):
					var team := [roles[a], roles[b], roles[c]]
					for index in range(sample % 3): team.push_back(team.pop_front())
					for profile in profiles:
						live_profile = str(profile)
						var seed_number := 8400001 + combination_index * 100000 + sample * 7919
						if only_seed != 0 and seed_number != only_seed: continue
						var game = Run.new()
						game.persistence_enabled = false
						configure_game(game)
						game.start_new(str(team[0]), seed_number)
						reports.append(play_run(game, team.slice(1), seed_number, str(profile)))
				combination_index += 1
				print("STUDY_PROGRESS " + JSON.stringify({"runs": reports.size(), "combinations": combination_index, "seconds": (Time.get_ticks_msec() - started_ms) / 1000.0}))
				write_report(false)
	write_report(true)
	var stuck: Array = reports.filter(func(report): return report.outcome not in ["victory", "defeat"])
	var changed := source_hashes != _hashes()
	print("RUN_STUDY " + JSON.stringify({"runs": reports.size(), "victories": reports.filter(func(report): return report.outcome == "victory").size(), "stuck": stuck.size(), "source_changed": changed, "seconds": (Time.get_ticks_msec() - started_ms) / 1000.0, "report": report_path}))
	quit(0 if stuck.is_empty() and not changed and not reports.is_empty() else 1)


func write_report(complete: bool) -> void:
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify({"complete": complete, "driver_sha256": driver_hash, "driver_sha256_after": FileAccess.get_sha256("res://tools/run_study.gd"), "engine": Engine.get_version_info().get("string", ""), "source_features": source_features, "source_hashes": source_hashes, "source_hashes_after": _hashes(), "parameters": {"metrics_version": 2, "samples_per_combination": sample_count, "profiles": profiles, "combat_policy": "one-step model simulation including enemy actions" if simulation_ai else "heuristic", "record_policy": "model simulation including survival, lethal, energy usability and hand potential", "recruit_order": "all 10 triples; starter rotates every seed", "hand_choice": "engine deterministic automatic card picker", "pressure_memory_override": pressure_override, "phase_two_memory_override": phase_two_override, "phase_pattern": phase_pattern if phase_two_override == "on" else [], "candidate_balance_memory_override": candidate_balance, "candidate_rana_upgrade": candidate_rana_upgrade if candidate_balance else -1, "candidate_soyo_exhaust": candidate_soyo_exhaust if candidate_balance else false, "save_enabled": false}, "runs": reports.size(), "seconds": (Time.get_ticks_msec() - started_ms) / 1000.0, "reports": reports, "interpretation": "固定种子的机械策略观察；不能解释为玩家胜率。保守与激进策略使用同一出牌及构筑估值，主要区别是地图和事件风险偏好。"}, "\t"))
	file.close()


func configure_game(game) -> void:
	if candidate_balance:
		game.content.rules["bond_resource_limits"] = {"0305101": {"energy": 3, "draw": 2}}
		game.content.rules["enemy_pressure"] = {"normal_start": 6, "elite_start": 8, "boss_start": 10, "attack_per_turn": 1}
		for card in game.content.cards:
			if str(card.id) == "0104104":
				card.operations[0].amount = 12
				card.upgrade_operations[0].amount = candidate_rana_upgrade
			if str(card.id) == "0103201" and candidate_soyo_exhaust:
				card.operations[0].amount = 2
				card.upgrade_operations[0].amount = 3
				for key in ["operations", "upgrade_operations"]:
					if not card[key].any(func(op): return str(op.get("op", "")) == "exhaust"):
						card[key].append({"op": "exhaust", "amount": 0})
	if pressure_override == "off":
		game.content.rules.erase("enemy_pressure")
	elif pressure_override != "":
		var values: PackedStringArray = pressure_override.split(",")
		if values.size() == 4:
			game.content.rules["enemy_pressure"] = {"normal_start": int(values[0]), "elite_start": int(values[1]), "boss_start": int(values[2]), "attack_per_turn": int(values[3])}
	for enemy in game.content.enemies:
		if str(enemy.id) != "0503103": continue
		if phase_two_override == "off": enemy.erase("phase_two")
		elif phase_two_override == "on": enemy["phase_two"] = {"threshold": 0.5, "name": "终场风暴", "actions": [{"name": "双重风暴", "op": "attack", "amount": int(phase_pattern[0]), "hits": int(phase_pattern[1])}, {"name": "风暴回响", "op": "attack", "amount": int(phase_pattern[2]), "hits": int(phase_pattern[3])}]}


func play_run(game, recruitment: Array, seed_number: int, profile: String) -> Dictionary:
	var planned_party: Array = [str(game.party[0])] + recruitment.duplicate()
	var battles: Array = []
	var support: Array = []
	var rewards: Array = []
	var nodes: Array = []
	var guard := 0
	while game.screen not in ["victory", "defeat"] and guard < 500:
		guard += 1
		match str(game.screen):
			"map":
				var available: Array = game.get_map_nodes().filter(func(node): return node.available)
				if available.is_empty(): break
				var chosen: Dictionary = available[0]
				var best := -10000.0
				for node in available:
					var value := score_node(game, node, profile)
					if value > best:
						best = value
						chosen = node
				nodes.append({"progress": game.global_node_index(), "type": str(chosen.type), "id": str(chosen.id), "entry_hp": game.hp, "choices": available.map(func(node): return str(node.type))})
				game.choose_node(str(chosen.id))
			"battle":
				battles.append(play_battle(game))
				if game.screen == "battle": break
			"reward":
				var selected := choose_reward(game, profile)
				var candidates: Array = game.options.map(func(option): return str(option.card_id))
				rewards.append({"progress": game.global_node_index(), "destination": game._reward_destination, "candidates": candidates, "chosen": candidates[selected] if selected >= 0 and selected < candidates.size() else "", "scores": candidates.map(func(id): return snappedf(reward_value(game, str(id)), 0.01))})
				game.choose_reward(selected)
			"recruit": game.recruit(str(recruitment.pop_front()))
			"trial":
				var chosen: Dictionary = game.options[posmod(seed_number, game.options.size())]
				game.resolve_node(str(chosen.id))
			"rest":
				var before: int = game.hp
				var action := "heal" if game.hp < game.max_hp * (0.9 if profile == "conservative" else 0.65) else "upgrade"
				game.resolve_node(action)
				if action == "upgrade" and game.screen == "rest":
					var best_uid := best_upgrade_option(game)
					if best_uid != "": game.resolve_node(best_uid)
					else: game.resolve_node("heal")
				support.append({"kind": "rest", "stage": game.stage, "progress": game.global_node_index() - 1, "option": action, "hp_gain": game.hp - before})
			"event":
				var selected := choose_event(game, profile)
				if selected == "": break
				var before: int = game.hp
				var id: String = str(game.event_state.get("id", ""))
				var progress: int = game.global_node_index()
				game.resolve_node(selected)
				support.append({"kind": "event", "id": id, "option": selected, "stage": game.stage, "progress": progress, "hp_gain": game.hp - before})
			_: break
	return {"seed": seed_number, "profile": profile, "starter": game.party[0], "planned_party": planned_party, "final_party": game.party, "outcome": game.screen, "stage": game.stage, "hp": game.hp, "max_hp": game.max_hp, "final_deck": game.deck.duplicate(true), "final_relics": game.relics.duplicate(), "final_records": game.records.duplicate(), "nodes": nodes, "battles": battles, "support": support, "rewards": rewards}


func score_node(game, node: Dictionary, profile: String) -> float:
	var ratio: float = float(game.hp) / game.max_hp
	var value := 0.0
	match str(node.type):
		"rest": value = (110.0 if ratio < 0.85 else 20.0) if profile == "conservative" else (110.0 if ratio < 0.40 else 15.0)
		"event": value = 65.0
		"battle": value = 45.0
		"elite": value = (35.0 if ratio > 0.85 else -10.0) if profile == "conservative" else (85.0 if ratio > 0.45 else 5.0)
	if ratio < (0.82 if profile == "conservative" else 0.50) and game.step + 1 < game.route.size():
		var exits: Array = node.get("next_ids", [])
		if game.route[game.step + 1].any(func(next): return str(next.type) == "rest" and exits.has(str(next.id))): value += 70.0
	return value


func choose_reward(game, profile: String) -> int:
	if game.options.is_empty(): return -1
	if profile == "baseline": return 0
	var selected := -1
	var best := -10000.0
	var average := 0.0
	for entry in game.deck: average += reward_value(game, str(entry.id), false)
	average /= maxi(1, game.deck.size())
	var threshold := average * (0.90 if game.deck.size() < 13 else (1.06 if game.deck.size() < 20 else 1.25))
	for index in range(game.options.size()):
		var value := reward_value(game, str(game.options[index].card_id))
		if value > best:
			best = value
			selected = index
	return selected if best >= threshold else -1


func reward_value(game, id: String, consider_duplicates: bool = true) -> float:
	var card: Dictionary = game.get_card(id)
	var value := operations_reward_value(game, card.get("operations", []))
	var owners: Array = card.get("owner_ids", [])
	if owners.has("0204101") and str(card.get("type", "")) == "attack": value += 2.4
	if owners.has("0202101"): value += 1.5
	if owners.has("0205101") and card.get("operations", []).any(func(op): return str(op.get("op", "")) == "block"): value += 2.0
	var owned_count: int = game.deck.filter(func(entry): return str(entry.id) == id and not bool(entry.get("temporary", false))).size()
	if consider_duplicates and owned_count >= 2: value *= pow(0.72, owned_count - 1)
	var owned_cards: int = game.deck.filter(func(entry): return not game.get_card(entry).get("owner_ids", []).is_empty()).size()
	if owners.size() == 1 and game.party.has(str(owners[0])):
		var role_count: int = game.deck.filter(func(entry): return game.get_card(entry).get("owner_ids", []).has(str(owners[0]))).size()
		if role_count < float(owned_cards) / maxi(1, game.party.size()) * 0.6: value += 1.5
	return value / maxf(0.75, float(card.get("cost", 1)) + 0.15)


func operations_reward_value(game, operations: Array, depth: int = 0) -> float:
	if depth > 2: return 0.0
	var result := 0.0
	for operation in operations:
		var amount := float(operation.get("amount", 0))
		match str(operation.get("op", "")):
			"damage":
				var damage := amount * float(operation.get("hits", 1))
				if str(operation.get("value_from", "")) == "block": damage = 9.0
				if str(operation.get("condition", "")) == "target_exposed": damage += float(operation.get("bonus", 0)) * (0.8 if game.party.has("0201101") else 0.35)
				elif operation.has("bonus"): damage += float(operation.get("bonus", 0)) * 0.55
				if operation.has("condition") and not operation.has("bonus"): damage *= 0.65
				if str(operation.get("scale", "")) == "target_exposed": damage += float(operation.get("scale_amount", 0))
				if str(operation.get("scale", "")) == "turn_owner_cards": damage += float(operation.get("scale_amount", 0)) * 1.5
				result += damage
			"block": result += amount * 0.9
			"heal": result += amount * (0.6 if game.party.has("0203101") else 1.6)
			"draw": result += amount * 3.3
			"discard": result -= amount * 1.5
			"energy": result += amount * 6.5
			"exposed": result += amount * 2.5
			"weaken": result += amount * 1.5
			"strength": result += amount * 3.0
			"flat": result += amount * 1.1
			"amp": result += amount * 0.4
			"counter": result += amount * float(operation.get("damage", 3)) * 0.8
			"counter_damage": result += amount * 0.8
			"cats", "cat_base_bonus": result += amount * 4.0
			"cat_attack": result += amount
			"cat_bonus": result += amount * 0.8
			"power": result += 4.0 + operations_reward_value(game, operation.get("operations", []), depth + 1) * 2.0
			"generate": result += amount * 2.5
			"search", "recover": result += amount * 4.0
			"bond":
				for bond in game.content.bonds:
					if str(bond.id) == str(operation.get("bond_id", "")):
						result += operations_reward_value(game, bond.get("operations", []), depth + 1)
	return result


func best_upgrade_option(game) -> String:
	var best := -100000.0
	var selected := ""
	for option in game.options:
		if not option.has("card_id"): continue
		var card: Dictionary = game.get_card(str(option.card_id))
		var value := operations_reward_value(game, card.get("upgrade_operations", [])) - operations_reward_value(game, card.get("operations", []))
		if bool(option.get("temporary", false)): value *= 0.25
		if value > best:
			best = value
			selected = str(option.id)
	return selected


func choose_event(game, profile: String) -> String:
	var legal: Array = game.options.filter(func(option): return not bool(option.get("disabled", false)))
	if legal.is_empty(): return ""
	var phase := str(game.event_state.get("phase", "main"))
	if phase.begins_with("card:"):
		if phase == "card:upgrade": return best_upgrade_option(game)
		var selected := str(legal[0].id)
		var worst := 100000.0
		for option in legal:
			if option.has("card_id"):
				var value := reward_value(game, str(option.card_id), false)
				if value < worst:
					worst = value
					selected = str(option.id)
		return selected
	if phase in ["targeted_role", "borrow_role"]:
		var selected := str(legal[0].id)
		var smallest := 100000
		for option in legal:
			var role := str(option.id).trim_prefix("role:")
			var count: int = game.deck.filter(func(entry): return game.get_card(entry).get("owner_ids", []).has(role)).size()
			if count < smallest:
				smallest = count
				selected = str(option.id)
		return selected
	if phase == "record_choice":
		var selected := str(legal[0].id)
		var best := -1.0
		for option in legal:
			if not str(option.id).begins_with("record:"): continue
			var id := str(option.id).trim_prefix("record:")
			var value := operations_reward_value(game, game.get_record(id).get("operations", []))
			if value > best:
				best = value
				selected = str(option.id)
		return selected
	if phase in ["record_trade", "record_replace"]:
		var worst := 100000.0
		var selected := str(legal[0].id)
		for index in range(game.records.size()):
			var value := operations_reward_value(game, game.get_record(str(game.records[index])).get("operations", []))
			if value < worst:
				worst = value
				selected = ("trade:" if phase == "record_trade" else "replace:") + str(index)
		if phase == "record_replace" and operations_reward_value(game, game.get_record(str(game.event_state.new_record)).get("operations", [])) < worst: return "event_leave"
		return selected
	if phase == "encore_offer":
		return "encore_continue" if game.hp > game.max_hp * (0.4 if profile == "aggressive" else 0.75) else "event_leave"
	var desired: Array = []
	match str(game.event_state.get("id", "")):
		"event_01": desired = ["croquette_heal" if game.hp < game.max_hp - 4 else "croquette_max"]
		"event_02": desired = ["setlist_remove", "setlist_role"] if game.deck.size() >= 13 and game.hp > 18 else ["setlist_role"]
		"event_03": desired = ["practice_upgrade", "practice_leave"] if game.hp > game.max_hp * 0.75 else ["practice_leave"]
		"event_04": desired = ["listening_trade", "listening_random"] if game.records.size() >= 2 else ["listening_random"]
		"event_05": desired = ["ring_accept", "ring_leave"] if profile == "aggressive" and game.hp > game.max_hp * 0.4 else ["ring_leave"]
		"event_06": desired = ["circle_accept", "circle_leave"] if profile == "aggressive" and game.hp > game.max_hp * 0.5 else ["circle_leave"]
		"event_07": desired = ["alley_follow", "alley_leave"] if profile == "aggressive" or game.records.size() < 2 else ["alley_leave"]
		"event_08": desired = ["score_current"]
		"event_09": desired = ["notes_dual", "notes_upgrade"] if game.deck.size() < 16 else ["notes_upgrade", "notes_dual"]
		"event_10": desired = ["encore_accept", "encore_leave"] if profile == "aggressive" and game.hp > game.max_hp * 0.5 else ["encore_leave"]
	for id in desired:
		if legal.any(func(option): return str(option.id) == str(id)): return str(id)
	return str(legal[0].id)


func play_battle(game) -> Dictionary:
	var combat = game.model
	combat.interactive_choices = false
	var entry_hp: int = combat.hp
	var stage_number: int = game.stage
	var rounds := 0
	var actions := 0
	var progress: int = game.global_node_index()
	var kind: String = str(game.current_node.type)
	var event_id: String = str(game.event_state.get("id", "")) if kind == "event" else ""
	var enemies: Array = combat.enemies.map(func(enemy): return {"id": str(enemy.id), "hp": int(enemy.max_hp), "attack_share": float(enemy.get("attack_share", 1.0))})
	var entry_records: Array = combat.records.duplicate()
	var record_categories := {"heal": 0, "block": 0, "energy": 0, "draw": 0, "damage": 0, "other": 0}
	for record_id in entry_records:
		var categories: Array = []
		for operation in combat.record_defs.get(str(record_id), {}).get("operations", []):
			var category := str(operation.get("op", ""))
			if record_categories.has(category) and not categories.has(category): categories.append(category)
		if categories.is_empty(): categories.append("other")
		for category in categories: record_categories[category] = int(record_categories[category]) + 1
	var record_use_log: Array = []
	var plays: Dictionary = {}
	var seen_cards: Dictionary = {}
	var seen_uids: Dictionary = {}
	var idle_turns := 0
	var pressure_turns := 0
	var first_pressure_turn := 0
	var wasted_energy := 0
	var max_turn_actions := 0
	var action_limit_hits := 0
	var phase_two_turns := 0
	var first_phase_two_turn := 0
	var phase_two_entry_hp := 0
	while game.screen == "battle" and rounds < 80:
		rounds += 1
		if combat.enemies.any(func(enemy): return int(enemy.hp) > 0 and int(enemy.get("phase_index", 0)) > 0):
			phase_two_turns += 1
			if first_phase_two_turn == 0:
				first_phase_two_turn = rounds
				phase_two_entry_hp = int(combat.hp)
		if combat.enemies.any(func(enemy): return int(enemy.hp) > 0 and int(enemy.get("intent", {}).get("pressure", 0)) > 0):
			pressure_turns += 1
			if first_pressure_turn == 0: first_pressure_turn = rounds
		resolve_pending(combat)
		var played_record: Dictionary = use_record_if_helpful(combat, game.content, kind)
		if not played_record.is_empty(): record_use_log.append(played_record)
		resolve_pending(combat)
		if game.screen != "battle": break
		var action_guard := 0
		var turn_actions := 0
		while game.screen == "battle" and action_guard < 100:
			action_guard += 1
			for entry in combat.hand:
				if not seen_uids.has(int(entry.uid)):
					seen_uids[int(entry.uid)] = true
					seen_cards[str(entry.id)] = int(seen_cards.get(str(entry.id), 0)) + 1
			var decision := choose_action(combat, game.content)
			if int(decision.get("index", -1)) < 0:
				var used_records: int = combat.records_played
				played_record = use_record_if_helpful(combat, game.content, kind)
				if not played_record.is_empty(): record_use_log.append(played_record)
				resolve_pending(combat)
				if game.screen == "battle" and int(combat.records_played) > used_records: continue
				break
			var card_id := str(combat.hand[int(decision.index)].id)
			if not combat.play_card(int(decision.index), int(decision.get("target", 0)), str(decision.get("caster", ""))): break
			plays[card_id] = int(plays.get(card_id, 0)) + 1
			actions += 1
			turn_actions += 1
			resolve_pending(combat)
		if turn_actions == 0: idle_turns += 1
		max_turn_actions = maxi(max_turn_actions, turn_actions)
		if action_guard >= 100 and game.screen == "battle": action_limit_hits += 1
		if game.screen == "battle":
			wasted_energy += int(combat.energy)
			combat.end_turn()
	return {"stage": stage_number, "progress": progress, "kind": kind, "event_id": event_id, "enemies": enemies, "entry_hp": entry_hp, "exit_hp": combat.hp, "post_loot_hp": game.hp, "loot_healing": maxi(0, int(game.hp) - int(combat.hp)), "loot_max_hp_change": int(game.max_hp) - int(combat.max_hp), "max_hp": combat.max_hp, "net_hp_loss": entry_hp - combat.hp, "rounds": rounds, "actions": actions, "idle_turns": idle_turns, "pressure_turns": pressure_turns, "first_pressure_turn": first_pressure_turn, "phase_two_turns": phase_two_turns, "first_phase_two_turn": first_phase_two_turn, "phase_two_entry_hp": phase_two_entry_hp, "wasted_energy": wasted_energy, "max_turn_actions": max_turn_actions, "action_limit_hits": action_limit_hits, "records_at_entry": entry_records, "record_categories_at_entry": record_categories, "record_use_log": record_use_log, "result": combat.result, "party": combat.party.duplicate(), "deck_size": game.deck.size(), "stats": combat.stats.duplicate(true), "char_stats": combat.char_stats.duplicate(true), "played_cards": plays, "seen_cards": seen_cards}


func resolve_pending(combat) -> void:
	var guard := 0
	while not combat.pending_choice.is_empty() and guard < 20:
		guard += 1
		if bool(combat.pending_choice.get("allow_cancel", true)): combat.cancel_choice()
		else:
			var picks: Array = []
			for candidate in combat.pending_choice.candidates.slice(0, int(combat.pending_choice.get("min", 1))): picks.append(candidate.uid)
			combat.choose_cards(picks)


func first_target(combat) -> int:
	var selected := 0
	var lowest := 100000
	for index in range(combat.enemies.size()):
		var enemy: Dictionary = combat.enemies[index]
		if int(enemy.hp) > 0 and int(enemy.hp) + int(enemy.block) < lowest:
			lowest = int(enemy.hp) + int(enemy.block)
			selected = index
	return selected


func clone_combat(content: Dictionary, state: Dictionary):
	var clone = Combat.new()
	if not clone.restore_state(content, state): return null
	clone.interactive_choices = false
	return clone


func total_enemy_hp(combat) -> int:
	var amount := 0
	for enemy in combat.enemies: amount += maxi(0, int(enemy.hp))
	return amount


func choose_action(combat, content: Dictionary) -> Dictionary:
	var selected := {"index": -1, "score": -100000.0, "target": first_target(combat), "caster": ""}
	var state: Dictionary = combat.save_state()
	var baseline = clone_combat(content, state) if simulation_ai else null
	if baseline != null: baseline.end_turn()
	for index in range(combat.hand.size()):
		if not combat.can_play(index): continue
		var card: Dictionary = combat.get_card(combat.hand[index])
		var targets: Array = []
		if card.get("operations", []).any(func(op): return str(op.get("target", "")) == "enemy"):
			for enemy_index in range(combat.enemies.size()):
				if int(combat.enemies[enemy_index].hp) > 0: targets.append(enemy_index)
		else: targets = [first_target(combat)]
		var caster := ""
		var strongest := -10000
		for owner in card.get("owner_ids", []):
			if int(combat.strength.get(str(owner), 0)) > strongest:
				strongest = int(combat.strength.get(str(owner), 0))
				caster = str(owner)
		for target in targets:
			var value := 0.0
			if simulation_ai:
				var after = clone_combat(content, state)
				if after == null or not after.play_card(index, int(target), caster): continue
				value = simulation_value(combat, after, baseline, card)
			else:
				value = heuristic_value(combat, card, index, int(target))
			if value > float(selected.score): selected = {"index": index, "target": int(target), "caster": caster, "score": value}
	return selected


func simulation_value(before, after, baseline, card: Dictionary) -> float:
	var immediate_damage := total_enemy_hp(before) - total_enemy_hp(after)
	var remaining_energy: int = after.energy
	var new_hand := maxi(0, after.hand.size() - before.hand.size() + 1)
	var energy_gain := maxi(0, int(after.energy) - int(before.energy))
	var strength_gain := 0
	for owner in after.strength: strength_gain += int(after.strength[owner]) - int(before.strength.get(owner, 0))
	var permanent := 5.0 if str(card.get("type", "")) == "power" else 0.0
	var cat_gain := maxi(0, int(after.cat_count) - int(before.cat_count)) * 5.0 + maxi(0, int(after.cat_base) - int(before.cat_base)) * 4.0
	if after.result == "": after.end_turn()
	var damage_advantage := total_enemy_hp(baseline) - total_enemy_hp(after)
	var hp_advantage := int(after.hp) - int(baseline.hp)
	var value := damage_advantage * 1.1 + immediate_damage * 0.4 + hp_advantage * 1.8
	value += new_hand * (3.0 if remaining_energy > 0 else 0.7) + energy_gain * 7.0 + strength_gain * 1.8 + permanent + cat_gain
	if str(after.result) == "win": value += 30.0
	if str(after.result) == "lose": value -= 150.0
	return value / maxf(0.70, float(card.get("cost", 1)))


func heuristic_value(combat, card: Dictionary, index: int, target: int) -> float:
	var value := float(combat.damage_preview(index, target)) * 1.5
	for operation in card.get("operations", []):
		var amount := float(operation.get("amount", 0))
		match str(operation.get("op", "")):
			"block":
				var threat := 0.0
				for enemy in combat.enemies:
					if int(enemy.hp) <= 0: continue
					var intent: Dictionary = enemy.get("intent", {})
					if str(intent.get("op", "")) in ["attack", "mimic"]: threat += float(intent.get("display_amount", intent.get("amount", 0))) * float(intent.get("hits", 1))
				value += minf(amount, maxf(0, threat - combat.block)) * 1.7
			"heal": value += minf(amount, combat.max_hp - combat.hp) * 2
			"draw": value += amount * (4 if combat.energy > 0 else 1)
			"energy": value += amount * 9
			"exposed": value += amount * 4
			"power": value += 4
			"counter": value += amount * 3
			"amp", "flat", "strength": value += 4
	return value / maxf(0.6, float(card.get("cost", 1)))


func hand_potential(combat) -> float:
	var best := 0.0
	for index in range(combat.hand.size()):
		if combat.can_play(index):
			best = maxf(best, heuristic_value(combat, combat.get_card(combat.hand[index]), index, first_target(combat)))
	return best


func use_record_if_helpful(combat, content: Dictionary, kind: String = "battle") -> Dictionary:
	if combat.records.is_empty() or int(combat.records_played) >= 1: return {}
	var snapshot: Dictionary = combat.save_state()
	var baseline = clone_combat(content, snapshot)
	if baseline == null: return {}
	baseline.end_turn()
	var old_potential := hand_potential(combat)
	var selected := {"index": -1, "value": -100000.0, "target": first_target(combat), "caster": str(combat.party[0])}
	for index in range(combat.records.size()):
		var definition: Dictionary = combat.record_defs.get(str(combat.records[index]), {})
		var operations: Array = definition.get("operations", [])
		# Retention protects leftovers. Marking cards we immediately spend is waste.
		if operations.any(func(op): return str(op.get("op", "")) == "retain") and old_potential > 0.1: continue
		var casters: Array = combat.party.duplicate() if operations.any(func(op): return str(op.get("op", "")) == "strength") else [str(combat.party[0])]
		var targets: Array = []
		if operations.any(func(op): return str(op.get("target", "")) == "enemy"):
			for enemy_index in range(combat.enemies.size()):
				if int(combat.enemies[enemy_index].hp) > 0: targets.append(enemy_index)
		else: targets = [first_target(combat)]
		for caster in casters:
			for target in targets:
				var after = clone_combat(content, snapshot)
				if after == null or not after.use_record(index, int(target), str(caster)): continue
				var immediate_damage := total_enemy_hp(combat) - total_enemy_hp(after)
				var new_hand := maxi(0, after.hand.size() - combat.hand.size())
				var potential_gain := maxf(0, hand_potential(after) - old_potential)
				var gained_energy := maxi(0, int(after.energy) - int(combat.energy))
				var spendable := 0
				for card_index in range(after.hand.size()):
					if after.can_play(card_index): spendable += maxi(0, int(after.get_card(after.hand[card_index]).cost))
				var usable_energy := mini(gained_energy, maxi(0, spendable - int(combat.energy)))
				var strength_gain := 0
				for owner in after.strength: strength_gain += maxi(0, int(after.strength[owner]) - int(combat.strength.get(owner, 0)))
				if after.result == "": after.end_turn()
				var value := (total_enemy_hp(baseline) - total_enemy_hp(after)) * 1.1 + immediate_damage * 0.4 + (int(after.hp) - int(baseline.hp)) * 1.8
				value += potential_gain * 0.8 + new_hand * 1.5 + usable_energy * 7.0 + strength_gain * 1.8
				if operations.any(func(op): return str(op.get("op", "")) == "retain"):
					value += maxi(0, after.hand.size() - baseline.hand.size()) * 2.0 + maxf(0, hand_potential(after) - hand_potential(baseline)) * 0.3
				if str(after.result) == "win": value += 30.0
				if str(after.result) == "lose": value -= 150.0
				if str(baseline.result) == "lose" and str(after.result) != "lose": value += 40.0
				if value > float(selected.value): selected = {"index": index, "value": value, "target": int(target), "caster": str(caster)}
	var threshold := 4.0 if kind == "boss" else (5.0 if combat.records.size() >= 3 else 12.0)
	if int(selected.index) >= 0 and float(selected.value) >= threshold:
		var id := str(combat.records[int(selected.index)])
		var before := {"hp": int(combat.hp), "block": int(combat.block), "energy": int(combat.energy), "hand": combat.hand.size(), "healing": int(combat.stats.healing)}
		if combat.use_record(int(selected.index), int(selected.target), str(selected.caster)):
			return {"id": id, "turn": int(combat.turn), "hp_before": before.hp, "hp_after": int(combat.hp), "healing": int(combat.stats.healing) - int(before.healing), "block_gain": int(combat.block) - int(before.block), "energy_gain": int(combat.energy) - int(before.energy), "hand_gain": combat.hand.size() - int(before.hand), "caster": str(selected.caster), "model_value": float(selected.value)}
	return {}
