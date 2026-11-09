extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
func _initialize():
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var m = Combat.new()
	m.setup(data,["0203101","0205101"],["0103301","0100204","0100204","0100204"],80,80,2,[],[],204,[],[{"id":"0501101","max_hp":999,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	var power_index = -1
	for i in range(m.hand.size()):
		if m.hand[i].id == "0103301": power_index = i
	var installed = m.play_card(power_index,0)
	var trace = []
	var wall_uid = -1
	for n in range(6):
		var index = -1
		for i in range(m.hand.size()):
			if m.hand[i].id == "0100204": index = i; break
		if index < 0: break
		var uid = int(m.hand[index].uid)
		var energy_before = m.energy
		var block_before = m.block
		var accepted = m.play_card(index,0)
		if not m.pending_choice.is_empty():
			var candidates = m.pending_choice.candidates
			var choice = int(candidates[0].uid)
			for entry in candidates:
				if int(entry.uid) == wall_uid: choice = wall_uid
			if wall_uid < 0: wall_uid = choice
			accepted = m.choose_cards([choice])
		trace.append({"play":n+1,"uid":uid,"accepted":accepted,"energy":m.energy,"energy_delta":m.energy-energy_before,"block":m.block,"block_delta":m.block-block_before,"hand":m.hand.map(func(c):return int(c.uid)),"draw":m.draw_pile.map(func(c):return int(c.uid)),"discard":m.discard_pile.map(func(c):return int(c.uid)),"rng_state":str(m.rng.state)})
	var confirmed = installed and trace.size() == 6 and trace.slice(1).all(func(row):return row.hand.size() == 2 and row.draw.is_empty() and row.discard.size() == 2 and row.energy_delta == 0 and row.block_delta > 0) and m.exhaust_pile.is_empty()
	var report = {"issue_id":"NIGHT-P0-FILTER-POWER-LOOP","confirmed":confirmed,"profile":"night_v1","content_sha256":FileAccess.get_sha256("res://data/generated/content.json"),"power_installed_by_actual_play":installed,"trace":trace,"proof":"After initial filter, hand contains the already-installed 3-cost skill copy plus one filter; discard contains the other two filters. Every subsequent play draws both available filter copies then discards one, so shuffle permutation cannot affect availability. Cost0; installed power adds block on every actual play. This closed invariant gives unbounded block without advancing turn; not a step-limit success.","patch_not_applied":true}
	FileAccess.open("user://night_filter_loop_proof.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("NIGHT_FILTER_LOOP "+JSON.stringify(report))
	quit(0 if confirmed else 1)
