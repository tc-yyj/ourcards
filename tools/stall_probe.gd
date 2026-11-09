extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const Combat = preload("res://scripts/combat/combat_model.gd")
var reports: Array = []
var report_path := "res://builds/qa/stall_probe.json"


func _hashes() -> Dictionary:
	var result: Dictionary = {}
	for path in ["data/generated/content.json", "data/run_defaults.json", "data/events.json", "scripts/combat/combat_model.gd", "scripts/run/run_controller.gd", "tools/stall_probe.gd"]:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--report-path="):
			report_path = str(argument).trim_prefix("--report-path=")
	var source_hashes := _hashes()
	var game = Run.new()
	game.persistence_enabled = false
	game.start_new("0203101", 1)
	for pressure in [false, true]:
		for progress in [1, 5, 7, 14, 21]:
			for mode in ["actual", "no_passive_healing", "no_repeatable_healing"]:
				for seed_number in range(10):
					reports.append(probe(game, int(progress), str(mode), 731 + seed_number * 7919, pressure))
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"source_hashes": source_hashes, "source_hashes_after": _hashes(), "reports": reports, "purpose": "用真实8张素世起手，不攻击、不用唱片，仅防御/能量技能，验证可否在普通敌人前无限回满。actual为正式治疗规则，no_passive_healing为关闭被动治疗，no_repeatable_healing为关闭被动及卡牌治疗；仅内存对照。"}, "\t"))
	file.close()
	for pressure in [false, true]:
		for progress in [1, 5, 7, 14, 21]:
			var mode := "actual"
			var samples: Array = reports.filter(func(item): return int(item.progress) == int(progress) and str(item.mode) == mode and bool(item.pressure) == pressure)
			print("STALL " + JSON.stringify({"progress": progress, "mode": mode, "pressure": pressure, "samples": samples.size(), "reached_full": samples.filter(func(item): return int(item.first_full_turn) > 0).size(), "survived_60_turns": samples.filter(func(item): return str(item.result) != "lose").size(), "mean_peak_hp": samples.reduce(func(accum, item): return accum + float(item.peak_hp), 0.0) / samples.size(), "mean_death_turn": samples.reduce(func(accum, item): return accum + (float(item.rounds) if str(item.result) == "lose" else 0.0), 0.0) / maxi(1, samples.filter(func(item): return str(item.result) == "lose").size()), "mean_final_hp": samples.reduce(func(accum, item): return accum + float(item.final_hp), 0.0) / samples.size()}))
	quit()


func probe(game, progress: int, mode: String, seed_number: int, pressure: bool = false) -> Dictionary:
	var content: Dictionary = game.content.duplicate(true)
	content.rules.erase("enemy_pressure")
	if pressure:
		content.rules["enemy_pressure"] = {"normal_start": 6, "elite_start": 8, "boss_start": 10, "attack_per_turn": 1}
	if mode != "actual":
		for character in content.characters:
			if str(character.id) == "0203101":
				for trigger in character.triggers:
					for operation in trigger.operations:
						if str(operation.get("op", "")) == "heal": operation.amount = 0
	if mode == "no_repeatable_healing":
		for card in content.cards:
			for operation in card.get("operations", []):
				if str(operation.get("op", "")) == "heal": operation.amount = 0
	var combat = Combat.new()
	combat.interactive_choices = false
	combat.setup(content, ["0203101"], game.deck, 20, 90, 1, [], [], seed_number, [], ["0501101"], progress)
	var first_full := 0
	var peak_hp := 20
	var rounds := 0
	while combat.result == "" and rounds < 60:
		rounds += 1
		var guard := 0
		while guard < 30:
			guard += 1
			var selected := -1
			var best := -10000.0
			for index in range(combat.hand.size()):
				if not combat.can_play(index): continue
				var card: Dictionary = combat.get_card(combat.hand[index])
				if str(card.get("type", "")) == "attack": continue
				var value := 0.0
				for operation in card.get("operations", []):
					match str(operation.get("op", "")):
						"energy": value += int(operation.amount) * 10
						"heal": value += int(operation.amount) * 2
						"block": value += int(operation.amount)
					if value > best:
						best = value
						selected = index
			if selected < 0: break
			combat.play_card(selected)
			peak_hp = maxi(peak_hp, int(combat.hp))
			if combat.hp == combat.max_hp and first_full == 0: first_full = rounds
		combat.end_turn()
		peak_hp = maxi(peak_hp, int(combat.hp))
		if combat.hp == combat.max_hp and first_full == 0: first_full = rounds
	return {"progress": progress, "mode": mode, "pressure": pressure, "seed": seed_number, "first_full_turn": first_full, "peak_hp": peak_hp, "final_hp": combat.hp, "rounds": rounds, "result": combat.result, "healing": combat.stats.healing, "damage_taken": combat.stats.damage_taken, "cards_played": combat.stats.cards_played}
