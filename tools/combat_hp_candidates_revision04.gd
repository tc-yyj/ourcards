extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
var simulation_ai = true
var content = {}
var output = {"method":"paired battle-entry checkpoints from source30_planned; same cards, shuffled piles, party, HP and relics; only enemy HP changed in memory; one-step AI", "reports":[]}
func _initialize(): call_deferred("_run")
func _run():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var fixtures = JSON.parse_string(FileAccess.get_file_as_string("res://builds/qa/revision04_combat/planned_hp_fixtures.json"))
	if not fixtures.mismatches.is_empty(): print(fixtures.mismatches); quit(2); return
	for encounter in fixtures.fixtures:
		for candidate in ["baseline", "moderate", "proposed"]:
			var combat = Combat.new()
			if not combat.restore_state(content, encounter.entry_state): quit(2); return
			combat.interactive_choices = false
			var factor = 1.0
			if candidate != "baseline":
				if encounter.kind == "elite": factor = 1.2 if int(encounter.stage) == 2 or candidate == "moderate" else 1.35
				else: factor = 1.1 if candidate == "moderate" else 1.15
			for enemy in combat.enemies:
				var before_max = int(enemy.max_hp)
				enemy.max_hp = int(round(before_max * factor))
				enemy.hp = int(enemy.hp) + int(enemy.max_hp) - before_max
			var state = combat.save_state()
			var rounds = 0
			var actions = 0
			var records_used = 0
			var phase_two_turns = 0
			while combat.result == "" and rounds < 80:
				rounds += 1
				if combat.enemies.any(func(e):return int(e.get("phase_index",0))>0):phase_two_turns+=1
				resolve_pending(combat)
				if not use_record_if_helpful(combat, content, str(encounter.kind)).is_empty(): records_used+=1
				resolve_pending(combat)
				var guard = 0
				while combat.result == "" and guard < 100:
					guard += 1
					var decision = choose_action(combat, content)
					if int(decision.get("index", -1)) < 0:
						var used = combat.records_played
						if not use_record_if_helpful(combat, content, str(encounter.kind)).is_empty():records_used+=1
						resolve_pending(combat)
						if combat.result == "" and combat.records_played > used: continue
						break
					if not combat.play_card(int(decision.index), int(decision.get("target",0)), str(decision.get("caster",""))): break
					actions += 1
					resolve_pending(combat)
				if combat.result == "": combat.end_turn()
			output.reports.append({"seed":encounter.seed,"progress":encounter.progress,"stage":encounter.stage,"kind":encounter.kind,"candidate":candidate,"factor":factor,"party":combat.party,"result":combat.result,"entry_hp":state.hp,"exit_hp":combat.hp,"rounds":rounds,"actions":actions,"damage":combat.stats.damage_taken,"healing":combat.stats.healing,"net_loss":int(state.hp)-int(combat.hp),"records_used":records_used,"phase_two_turns":phase_two_turns,"original_exit_hp":encounter.original_exit_hp,"original_rounds":encounter.original_rounds})
		if output.reports.size()%30==0:print("HP_CANDIDATE_PROGRESS "+str(output.reports.size()))
	output["source_sha256"] = FileAccess.get_sha256("res://scripts/combat/combat_model.gd")
	var file = FileAccess.open("res://builds/qa/revision04_combat/planned_hp_paired.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(output))
	file.close()
	quit()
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
