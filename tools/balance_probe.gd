extends SceneTree
## Heuristic play probe, not a balance guarantee. Does not load/save a player run.
const Battle = preload("res://scripts/combat/combat_model.gd")
const Run = preload("res://scripts/run/run_controller.gd")
var content = {}

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var results = []
	for role in content.characters:
		var starter = Run.new()
		starter.persistence_enabled = false
		starter.start_new(str(role.id), 1)
		for enemy_id in ["0501101","0502101","0503101"]:
			var summary = {"role":role.name,"role_id":role.id,"enemy_id":enemy_id,"wins":0,"losses":0,"stalls":0,"total_turns":0,"total_remaining_hp":0}
			for seed_value in range(1,11):
				var b = Battle.new()
				b.interactive_choices = false
				b.setup(content,[role.id],starter.deck,starter.hp,starter.max_hp,1,starter.relics,starter.records,seed_value,[],[enemy_id])
				while b.result=="" and b.turn<=40:
					if not b.records.is_empty() and b.hp<=b.max_hp-12:b.use_record(0)
					for action in range(60):
						if b.result!="":break
						var best = -1
						var best_score = 0.0
						for index in range(b.hand.size()):
							if not b.can_play(index):continue
							var value = score(b,index)
							if value>best_score:best=index;best_score=value
						if best<0:break
						b.play_card(best,0)
					if b.result=="":b.end_turn()
				if b.result=="win":summary.wins+=1
				elif b.result=="lose":summary.losses+=1
				else:summary.stalls+=1
				summary.total_turns+=b.turn
				summary.total_remaining_hp+=b.hp
			summary["average_turns"]=summary.total_turns/10.0
			summary["average_remaining_hp"]=summary.total_remaining_hp/10.0
			results.append(summary)
	var report = {"purpose":"Initial twelve-card heuristic battle probe, each fight starts at full HP and has no route rewards; not a human difficulty estimate.","battles":150,"results":results}
	var f = FileAccess.open("res://data/generated/balance_probe.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	print("BALANCE_PROBE "+JSON.stringify(results))
	quit()

func score(b,index):
	var card = b.get_card(b.hand[index])
	var cost = maxi(1,int(card.cost))
	var value = 0.1
	var incoming = 0
	for enemy in b.enemies:
		if enemy.hp>0 and enemy.intent.get("op","") in ["attack","mimic"]:incoming+=int(enemy.intent.get("amount",0))*int(enemy.intent.get("hits",1))
	var required_block = maxi(0,incoming-b.block)
	var attack_count = 0
	for item in b.hand:
		if b.get_card(item).type=="attack":attack_count+=1
	for operation in card.operations:
		var amount = float(operation.get("amount",0))
		match operation.op:
			"energy":value+=100.0*amount/cost
			"power":value+=55.0/cost
			"block":value+=minf(amount,required_block)*9.0/cost
			"heal":value+=minf(amount,b.max_hp-b.hp)*5.0/cost
			"exposed":value+=(35.0/cost if b.enemies[0].exposed<2 and attack_count>0 else 0.0)
			"draw":value+=25.0*amount/cost
			"flat":value+=(20.0/cost if attack_count>0 else 0.0)
			"weaken":value+=minf(amount,incoming)*8.0/cost
			"counter_damage":value+=(amount*5.0/cost if incoming>0 and b.counter_count>0 else 0.0)
			"counter":value+=(20.0/cost if incoming>0 else 0.0)
	if card.type=="attack":
		var damage = b.damage_preview(index)
		value+=damage*5.0/cost
		if damage>=b.enemies[0].hp:value+=1000.0
	return value
