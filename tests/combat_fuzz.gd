extends SceneTree

const Model = preload("res://scripts/combat/combat_model.gd")
var content = {}
var rng = RandomNumberGenerator.new()
var failures = []
var actions = 0
var choices = 0
var rounds = 0
var restores = 0

func _init():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	rng.seed = 7712301
	for seed_value in range(1,61):
		_run_battle(seed_value)
		if not failures.is_empty(): break
	var report = {"passed":failures.is_empty(),"battles":60,"actions":actions,"choices":choices,"rounds":rounds,"restores":restores,"failures":failures}
	print("COMBAT_FUZZ "+JSON.stringify(report))
	var file = FileAccess.open("res://tests/combat_fuzz_report.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	quit(0 if failures.is_empty() else 1)

func _run_battle(seed_value):
	var stage = (seed_value % 3)+1
	var all_roles = content.characters.map(func(role):return role.id)
	var roles = []
	for i in range(stage): roles.append(all_roles.pop_at(rng.randi_range(0,all_roles.size()-1)))
	var pool = []
	for card in content.cards:
		if card.generated or int(card.min_stage)>stage: continue
		var legal = true
		for role in card.owner_ids:
			if role not in roles: legal = false
		if legal: pool.append(card.id)
	var deck = []
	for i in range(22): deck.append({"id":pool[rng.randi_range(0,pool.size()-1)],"upgraded":rng.randf()<0.3})
	var relics = []
	for i in range(5):
		var ident = content.relics[rng.randi_range(0,content.relics.size()-1)].id
		if ident not in relics: relics.append(ident)
	var records = []
	for i in range(3): records.append(content.records[rng.randi_range(0,content.records.size()-1)].id)
	var model = Model.new()
	model.setup(content,roles,deck,10000,10000,stage,relics,records,seed_value,roles if seed_value%2==0 else [],[{"id":"0502101","hp":10000,"max_hp":10000,"attack_share":.6},{"id":"0501101","hp":10000,"max_hp":10000,"attack_share":.6,"action_offset":seed_value%3}],1+seed_value%21 if seed_value%2==1 else 0)
	for round_index in range(20):
		if model.result != "": break
		if round_index % 5 == 0: model = _roundtrip(model)
		for action_index in range(45):
			if model.result != "": break
			if not model.pending_choice.is_empty():
				if rng.randf()<0.15: model = _roundtrip(model)
				if rng.randf()<0.1: model.cancel_choice()
				else:
					var picked = []
					var candidate_uids = model.pending_choice.candidates.map(func(card):return card.uid)
					var pick_count = rng.randi_range(int(model.pending_choice.min),int(model.pending_choice.max))
					for i in range(pick_count): picked.append(candidate_uids.pop_at(rng.randi_range(0,candidate_uids.size()-1)))
					model.choose_cards(picked)
					choices += 1
			elif model.records.size()>0 and model.records_played==0 and rng.randf()<0.12:
				model.use_record(rng.randi_range(0,model.records.size()-1),rng.randi_range(0,model.enemies.size()-1),roles[rng.randi_range(0,roles.size()-1)])
			else:
				var playable = []
				for index in range(model.hand.size()):
					if model.can_play(index): playable.append(index)
				if playable.is_empty(): break
				model.play_card(playable[rng.randi_range(0,playable.size()-1)],rng.randi_range(0,model.enemies.size()-1))
			actions += 1
			_check(model,seed_value)
			if not failures.is_empty(): return
		if not model.pending_choice.is_empty(): model.cancel_choice()
		model.end_turn()
		rounds += 1
		_check(model,seed_value)
		if not failures.is_empty(): return

func _roundtrip(model):
	var state = model.save_state()
	var restored = Model.new()
	if not restored.restore_state(content,JSON.parse_string(JSON.stringify(state))):
		failures.append("Random battle snapshot failed restore")
		return model
	if restored.save_state()!=state: failures.append("Random battle snapshot changed live state")
	restores += 1
	return restored

func _check(model, seed_value):
	var prefix = "seed %d turn %d: " % [seed_value,model.turn]
	if model.hp<0 or model.hp>model.max_hp: failures.append(prefix+"HP out of range")
	if model.block<0 or model.energy<0: failures.append(prefix+"negative block/energy")
	if model._event_depth!=0 or not model._active.is_empty(): failures.append(prefix+"event handler leaked active state")
	var seen = {}
	for pile in [model.hand,model.draw_pile,model.discard_pile,model.exhaust_pile,model.power_pile]:
		for card in pile:
			if seen.has(card.uid): failures.append(prefix+"card exists in multiple zones uid"+str(card.uid))
			seen[card.uid] = true
	if seen.size()!=model._uid: failures.append(prefix+"card instance disappeared %d/%d" % [seen.size(),model._uid])
	for enemy in model.enemies:
		if enemy.hp<0 or enemy.hp>enemy.max_hp: failures.append(prefix+"enemy HP out of range")
		if enemy.exposed<0 or enemy.exposed>3: failures.append(prefix+"exposed out of range")
	for message in model.log:
		if str(message).begins_with("未识别效果"): failures.append(prefix+message)
