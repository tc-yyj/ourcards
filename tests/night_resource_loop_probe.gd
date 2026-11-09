extends SceneTree

const Combat = preload("res://scripts/combat/combat_model.gd")

func _initialize() -> void:
	var content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var model = Combat.new()
	model.interactive_choices = false
	model.setup(content,["0203101"],["0103201","0103201"],20,80,1,[],[],20261019,[],[{"id":"0501101","mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	var trace: Array = []
	for i in range(3):
		var before = {"energy":model.energy,"hp":model.hp,"hand":model.hand.map(func(c):return c.uid),"draw":model.draw_pile.map(func(c):return c.uid),"discard":model.discard_pile.map(func(c):return c.uid),"turn":model.turn}
		var uid: int = model.hand[0].uid
		var played: bool = model.play_card(0,0)
		var after = {"energy":model.energy,"hp":model.hp,"hand":model.hand.map(func(c):return c.uid),"draw":model.draw_pile.map(func(c):return c.uid),"discard":model.discard_pile.map(func(c):return c.uid),"turn":model.turn}
		trace.append({"play":i+1,"uid":uid,"accepted":played,"before":before,"after":after})
	var first: Dictionary = trace[0].after
	var third: Dictionary = trace[2].after
	var repeated: bool = first.hand == third.hand and first.draw == third.draw and first.discard == third.discard and first.turn == third.turn
	var confirmed: bool = repeated and third.energy > first.energy and third.hp > first.hp and model.exhaust_pile.is_empty()
	var report := {"issue_id":"NIGHT-P0-RESOURCE-LOOP","profile":"night_v1","content_sha256":FileAccess.get_sha256("res://data/generated/content.json"),"confirmed_positive_resource_cycle":confirmed,"cycle_actions":2,"cycle_energy_gain":third.energy-first.energy,"cycle_effective_heal_before_cap":third.hp-first.hp,"same_turn":first.turn,"trace":trace,"method":"actual core play_card, two physical copies, repeated hand/draw/discard identity with strictly increasing energy; not a step-limit pass","candidate_fix_not_applied":true}
	FileAccess.open("user://night_loop_proof.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("NIGHT_RESOURCE_LOOP " + JSON.stringify(report))
	quit(0 if confirmed else 1)
