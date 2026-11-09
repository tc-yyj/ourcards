extends SceneTree
## Fixed-seed battle samples for numerical tuning, separate from functional checks.
## Each fight starts at full HP; this does not estimate a human player's run win rate.
const Battle = preload("res://scripts/combat/combat_model.gd")
var content = {}
var starters = {
	"0201101":["0101101","0101101","0101201","0101102"],
	"0202101":["0102101","0102101","0102204","0102103"],
	"0203101":["0103101","0103101","0103201","0103102"],
	"0204101":["0104101","0104101","0104201","0104104"],
	"0205101":["0105102","0105102","0105202","0105103"]}
var role_ids = ["0201101","0202101","0203101","0204101","0205101"]

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var samples = [
		{"n":1,"formation":["0501101"],"kind":"normal_single"},
		{"n":4,"formation":formation(2),"kind":"normal_pair"},
		{"n":7,"formation":["0503101"],"kind":"boss_1"},
		{"n":8,"formation":formation(2),"kind":"normal_pair"},
		{"n":11,"formation":formation(3),"kind":"normal_trio"},
		{"n":14,"formation":["0503102"],"kind":"boss_2"},
		{"n":15,"formation":formation(3),"kind":"normal_trio"},
		{"n":18,"formation":["0502101"],"kind":"elite"},
		{"n":21,"formation":["0503103"],"kind":"boss_3"}]
	var results = []
	for role_index in range(role_ids.size()):
		for sample in samples:
			var act = mini(3, int((sample.n - 1) / 7) + 1)
			var party = [role_ids[role_index]]
			for member in range(1, act): party.append(role_ids[(role_index + member) % role_ids.size()])
			var deck = ["0100101","0100101","0100201","0100201"]
			deck.append_array(starters[party[0]])
			for member in party.slice(1):
				var cards = starters[member]
				deck.append_array([cards[0], cards[2], cards[3]])
			# Represent a small, imperfect set of reward additions without granting a perfect combo.
			for reward in range(int((sample.n - 1) / 3)):
				var member = party[reward % party.size()]
				deck.append(starters[member][2 if reward % 2 == 0 else 0])
			var report = {"starter":party[0],"party":party,"node":sample.n,"kind":sample.kind,"cards":deck.size(),"wins":0,"losses":0,"stalls":0,"turns":0,"hp_loss":0,"damage_taken":0,"healed":0,"max_actions_in_turn":0}
			for seed_value in range(1, 11):
				var b = Battle.new()
				b.interactive_choices = false
				b.setup(content, party, deck, 90, 90, act, ["0402101","0402102"], ["0701101"], seed_value, party.slice(0, maxi(0,act-1)), sample.formation, sample.n)
				while b.result == "" and b.turn <= 45:
					if b.hp <= b.max_hp - 12 and not b.records.is_empty(): b.use_record(0, first_target(b), str(party[0]))
					var actions = 0
					while b.result == "" and actions < 100:
						var choice = choose(b)
						if choice.index < 0: break
						if not b.play_card(choice.index, choice.target): break
						actions += 1
					report.max_actions_in_turn = maxi(report.max_actions_in_turn, actions)
					if b.result == "": b.end_turn()
				if b.result == "win": report.wins += 1
				elif b.result == "lose": report.losses += 1
				else: report.stalls += 1
				report.turns += b.turn
				report.hp_loss += 90 - b.hp
				report.damage_taken += b.stats.damage_taken
				report.healed += b.stats.healing
			report.average_turns = report.turns / 10.0
			report.average_hp_loss = report.hp_loss / 10.0
			results.append(report)
	var total_wins = 0
	var stalls = 0
	for item in results:
		total_wins += item.wins
		stalls += item.stalls
	var report = {"purpose":"450 full-health battle samples with fixed heuristic and illustrative reward additions; not a human run win rate.","battles":450,"wins":total_wins,"stalls":stalls,"results":results}
	var f = FileAccess.open("res://data/generated/progression_balance_report.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	for item in results: print("SAMPLE ", item.starter, " n",item.node," ",item.kind," wins=",item.wins," turns=",item.average_turns," hp_loss=",item.average_hp_loss)
	print("PROGRESSION_BALANCE ",JSON.stringify({"battles":450,"wins":total_wins,"stalls":stalls}))
	quit(0 if stalls == 0 else 1)

func formation(count):
	var entries = []
	for i in range(count): entries.append({"id":"0501101" if i % 2 == 0 else "0501102","hp_share":.58 if count==2 else .4,"attack_share":.6 if count==2 else .45,"action_offset":i % 3})
	return entries

func first_target(b):
	var target = -1
	var lowest = 1000000
	for i in range(b.enemies.size()):
		if b.enemies[i].hp > 0 and b.enemies[i].hp + b.enemies[i].block < lowest:
			target = i
			lowest = b.enemies[i].hp + b.enemies[i].block
	return target

func choose(b):
	var choice = {"index":-1,"target":first_target(b),"score":-100000.0}
	var threat = 0
	for enemy in b.enemies:
		if enemy.hp > 0 and enemy.intent.op == "attack": threat += int(enemy.intent.display_amount) * int(enemy.intent.get("hits", 1))
	for index in range(b.hand.size()):
		if not b.can_play(index): continue
		var card = b.get_card(b.hand[index])
		for target in range(b.enemies.size()):
			if b.enemies[target].hp <= 0: continue
			var damage = b.damage_preview(index, target)
			var score = minf(damage, b.enemies[target].hp + b.enemies[target].block) * 1.6
			if damage >= b.enemies[target].hp + b.enemies[target].block and damage > 0: score += 15
			for operation in card.operations:
				var amount = float(operation.get("amount", 0))
				match str(operation.op):
					"energy": score += amount * 13
					"draw": score += amount * (5 if b.energy > card.cost else 1)
					"block": score += minf(amount, maxi(0, threat - b.block)) * 1.8
					"heal": score += minf(amount, b.max_hp - b.hp) * 2
					"exposed": score += minf(amount, 3-int(b.enemies[target].exposed)) * (4 if b.energy > card.cost else 1)
					"counter_damage": score += amount * .8 if threat > 0 and b.counter_count > 0 else 0
					"counter": score += amount * 3 if threat > 0 else 0
					"flat", "strength", "cat_bonus": score += amount * .9 if b.energy > card.cost else 0
					"power": score += 5 if b.turn < 4 else 1
					"weaken": score += minf(amount, threat) * 1.5
			var divisor = maxf(.65, float(card.cost))
			score /= divisor
			if score > choice.score: choice = {"index":index,"target":target,"score":score}
	return choice
