extends SceneTree

const Combat = preload("res://scripts/combat/combat_model.gd")
var content = {}
var checks = []
var failures = []

func _initialize(): call_deferred("_run")

func check(label, condition):
	checks.append({"name":label,"passed":bool(condition)})
	if not condition: failures.append(label)

func battle(party = ["0202101"], deck = ["0102101", "0102201"], p_stage = 1, profile = "v04", enemy = "0501101", pool = "easy", progress = 1):
	var model = Combat.new()
	var entries = []
	for id in deck:
		var definition = content.cards.filter(func(card): return str(card.id) == str(id))[0]
		entries.append({"id":id,"temporary":definition.get("owner_ids", []).any(func(owner): return owner not in party)})
	model.setup(content, party, entries, 70, 90, p_stage, [], [], 4004, [], [{"id":enemy,"max_hp":600,"balance_profile":profile,"normal_pool":pool}], progress)
	model.interactive_choices = false
	return model

func play_id(model, id):
	for i in range(model.hand.size()):
		if str(model.hand[i].id) == id: return model.play_card(i,0)
	return false

func bring_to_hand(model, id):
	if model.hand.any(func(card): return str(card.id)==id): return
	for pile in [model.draw_pile,model.discard_pile]:
		for i in range(pile.size()):
			if str(pile[i].id)==id:
				model.hand.append(pile.pop_at(i))
				return

func _run():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var anon = battle()
	var before_hp = anon.enemies[0].hp
	var preview = -1
	for i in range(anon.hand.size()):
		if anon.hand[i].id == "0102101": preview = anon.damage_preview(i)
	check("Anon damage card resolves before own turn-strength gain", play_id(anon,"0102101") and int(before_hp)-int(anon.enemies[0].hp)==preview and int(anon.strength["0202101"])==1)
	var exposed = battle()
	exposed.enemies[0].exposed = 3
	play_id(exposed,"0102101")
	check("attack does not consume exposed", int(exposed.enemies[0].exposed)==3)
	exposed.end_turn()
	check("exposed expires once after whole enemy phase", int(exposed.enemies[0].exposed)==2)
	var taki = battle(["0202101"],["0105301","0105203"])
	check("borrowed Taki does not install formal passive", taki.counter_count==0 and not taki.party.has("0205101"))
	check("borrowed Taki power can deploy",play_id(taki,"0105301"))
	check("borrowed Taki guard creates own counter charge",play_id(taki,"0105203") and taki.counter_count==1)
	var target_hp = int(taki.enemies[0].hp)
	taki.end_turn()
	check("borrowed Taki package deals 6+3 counter without formal Taki",target_hp-int(taki.enemies[0].hp)==9)
	var rana = battle(["0202101"],["0104302","0104101","0102101","0102101","0102101","0102101","0102101","0102101","0102101","0102101"])
	bring_to_hand(rana,"0104302")
	check("borrowed Rana has no cat passive",rana.cat_count==0)
	check("borrowed Rana power deploys first turn",play_id(rana,"0104302"))
	rana.end_turn()
	bring_to_hand(rana,"0104101")
	var before_hand = rana.hand.size()
	check("borrowed Rana attack triggers draw without formal Rana",play_id(rana,"0104101") and rana.hand.size()==before_hand)
	rana.end_turn()
	bring_to_hand(rana,"0104101")
	before_hand = rana.hand.size()
	check("borrowed Rana package triggers on later turns too",play_id(rana,"0104101") and rana.hand.size()==before_hand)
	var easy = battle(["0202101"],["0102101"],3,"v04","0501102","easy",15)
	check("later easy mirror opens with visible attack",easy.enemies[0].intent.op=="attack")
	var hard = battle(["0202101"],["0102101"],3,"v04","0501101","hard",15)
	check("hard ordinary encounter offers two active attacks then preparation",hard.enemies[0].actions[0].op=="attack" and hard.enemies[0].actions[1].op=="attack" and hard.enemies[0].actions[2].op=="block")
	check("hard pool has greater HP than same easy pool", hard.enemies[0].max_hp > battle(["0202101"],["0102101"],3,"v04","0501101","easy",15).enemies[0].max_hp)
	for stage_index in [1,2,3]:
		var elite = battle(["0202101"],["0102101"],stage_index,"v04","0502101","easy",stage_index*7)
		var expected_hp = [600,720,810][stage_index-1]
		check("elite HP factor stage "+str(stage_index),int(elite.enemies[0].max_hp)==expected_hp and int(elite.enemies[0].hp)==expected_hp)
		elite._configure_v04_enemy(elite.enemies[0])
		check("v04 initialization cannot apply twice stage "+str(stage_index),int(elite.enemies[0].max_hp)==expected_hp)
	var final_boss = battle(["0202101"],["0102101"],3,"v04","0503103","easy",21)
	check("v04 final boss HP factor is 1.15",int(final_boss.enemies[0].max_hp)==690 and int(final_boss.enemies[0].hp)==690)
	var first_boss = battle(["0202101"],["0102101"],1,"v04","0503101","easy",7)
	check("earlier bosses do not receive final boss HP multiplier",int(first_boss.enemies[0].max_hp)==600)
	var legacy_elite = battle(["0202101"],["0102101"],3,"legacy","0502101","easy",21)
	check("legacy elite HP does not receive new profile factor",int(legacy_elite.enemies[0].max_hp)==600)
	var repeat = battle(["0202101"],["0102101"],3,"v04","0502101","easy",21)
	repeat.enemies[0].hp = 513
	for cycle in range(5):
		var next = Combat.new()
		var restored = next.restore_state(content,JSON.parse_string(JSON.stringify(repeat.save_state())))
		check("repeated JSON restore preserves damaged elite without rescaling "+str(cycle),restored and int(next.enemies[0].hp)==513 and int(next.enemies[0].max_hp)==810)
		repeat=next
	for pair in [["0501101",4,2],["0502101",7,1],["0503101",9,1]]:
		var model = battle(["0202101"],["0102101"],3,"v04",pair[0],"hard",15)
		model.turn = int(pair[1])-1
		check("no premature pressure for "+str(pair[0]),model.get_enemy_pressure(model.enemies[0])==0)
		model.turn += 1
		check("pressure threshold for "+str(pair[0]),model.get_enemy_pressure(model.enemies[0])==int(pair[2]))
		model.turn += 10
		check("pressure continues growing rather than capped farming loop for "+str(pair[0]),model.get_enemy_pressure(model.enemies[0])==int(pair[2])*11)
	var multi = battle(["0202101"],["0102101"],3,"v04","0503103","easy",21)
	multi.turn = 1
	var action = {"op":"attack","amount":6,"hits":2}
	var new_amount = multi._enemy_attack_amount(multi.enemies[0],action)
	multi.balance_profile = "legacy"
	var old_amount = multi._enemy_attack_amount(multi.enemies[0],action)
	check("multi-hit growth no longer duplicates full growth on every segment",new_amount==11 and old_amount==15)
	var state = hard.save_state()
	var loaded = Combat.new()
	check("v04 battle JSON snapshot restores",loaded.restore_state(content,JSON.parse_string(JSON.stringify(state))))
	check("profile and pool persist through save",loaded.balance_profile=="v04" and loaded.enemies[0].normal_pool=="hard")
	check("restoring does not apply enemy buffs twice",int(loaded.enemies[0].max_hp)==int(hard.enemies[0].max_hp) and loaded.enemies[0].actions==hard.enemies[0].actions and loaded.enemies[0].intent==hard.enemies[0].intent)
	var original = battle(["0202101"],["0102101"],3,"legacy","0501102","easy",15)
	var old_state = original.save_state()
	old_state.erase("balance_profile")
	check("old snapshot restores without new field",loaded.restore_state(content,old_state))
	check("restoring legacy after v04 resets profile rather than leaking it",loaded.balance_profile=="legacy" and loaded.enemies[0].actions[0].op=="block")
	var reloaded = Combat.new()
	check("legacy snapshot still restores through JSON",reloaded.restore_state(content,JSON.parse_string(JSON.stringify(old_state))))
	check("legacy combat behavior unchanged after JSON restore",reloaded._normalize_json_value(reloaded.enemies[0].intent)==reloaded._normalize_json_value(original.enemies[0].intent))
	var large_hand = battle()
	for i in range(15): large_hand.hand.append(large_hand.make_card("0102101"))
	check("hand remains unlimited",large_hand.hand.size()>10)
	var file = FileAccess.open("res://builds/qa/revision04_combat/rules_tests.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"count":checks.size()},"\t"))
	file.close()
	print("COMBAT_REVISION04 "+JSON.stringify({"checks":checks.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
