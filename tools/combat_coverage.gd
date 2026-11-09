extends SceneTree
## Exhaustive smoke pass over the structured content. No UI or Chinese parsing.

const Battle = preload("res://scripts/combat/combat_model.gd")
var content = {}
var failures = []
var counts = {"card_variants":0,"record_uses":0,"bond_variants":0,"relic_events":0}
var roles = ["0201101","0202101","0203101","0204101","0205101"]
var deck = []

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for card in content.cards:
		if not card.get("generated",false) and not card.get("dual",false): deck.append(card.id)
	for definition in content.cards:
		for upgraded in [false,true]:
			var b = fresh()
			b.hand.clear()
			b.hand.append(b.make_card({"id":definition.id,"upgraded":upgraded}))
			for filler in ["0100101","0100201","0100202","0100101"]: b.hand.append(b.make_card(filler))
			b.discard_pile.append(b.make_card("0100201"))
			b.block = 5
			for role in roles: b.strength[role] = 2
			b.enemies[0].exposed = 2
			b.energy = 99
			var caster = definition.get("owner_ids",[])[0] if not definition.get("owner_ids",[]).is_empty() else roles[0]
			var preview = b.damage_preview(0,0,caster)
			check(preview >= 0,"negative preview "+definition.id)
			check(b.play_card(0,0,caster),"could not play "+definition.id+" upgraded="+str(upgraded))
			counts.card_variants += 1
			check_state(b,"card "+definition.id)
			b.end_turn()
			b.end_turn()
			check_state(b,"card round "+definition.id)
	for definition in content.records:
		var b = fresh()
		b.records = [definition.id]
		b.discard_pile.append(b.make_card("0100201"))
		b.selected_uids = [b.hand[0].uid]
		b.selected_discard_uids = [b.discard_pile[0].uid]
		check(b.use_record(0,0,"0202101"),"could not use record "+definition.id)
		check(b.records_played == 1,"record count "+definition.id)
		b.records.append(definition.id)
		check(not b.use_record(0,0,"0202101"),"record limit ignored "+definition.id)
		counts.record_uses += 1
		b.end_turn()
		check_state(b,"record "+definition.id)
	for definition in content.bonds:
		for upgraded in [false,true]:
			var b = fresh()
			if upgraded: b.upgraded_roles = roles.duplicate()
			var old_count = b.stats.bonds
			b._activate_bond(definition.id,{"source":"card","target":0,"caster":definition.owner_ids[0],"owner_ids":definition.owner_ids,"bond_ids":[]})
			check(b.stats.bonds == old_count + 1,"bond did not activate "+definition.id)
			counts.bond_variants += 1
			check_state(b,"bond "+definition.id)
	for definition in content.relics:
		for trigger in definition.get("triggers",[]):
			if trigger.event in ["acquire","recruit","card_reward","battle_win"]:continue
			var b = fresh([definition.id])
			var card = b.get_card(b.make_card("0102101"))
			var ctx = {"source":"card","card":card,"target":0,"caster":"0202101","owner_ids":["0202101"],"flat_current":0,"amp_current":0.0,"counter_damage":3,"hp_loss":10,"damage":10,"amount":10,"bond_ids":[]}
			b._event(trigger.event,ctx)
			counts.relic_events += 1
			check_state(b,"relic "+definition.id+" "+trigger.event)
	var report = {"passed":failures.is_empty(),"counts":counts,"failures":failures}
	var report_file = FileAccess.open("res://data/generated/combat_coverage.json",FileAccess.WRITE)
	report_file.store_string(JSON.stringify(report,"  "))
	print("CONTENT_COVERAGE "+JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func fresh(relics=[]):
	var b = Battle.new()
	b.interactive_choices = false
	b.setup(content,roles,deck,5000,10000,3,relics,[],9221,[],[{"id":"0502101","hp":100000,"max_hp":100000,"mechanics_profile":"v05"},{"id":"0503101","hp":100000,"max_hp":100000,"mechanics_profile":"v05"}])
	return b

func check(value,message):
	if not value:failures.append(message)

func check_state(b,label):
	check(b.hp >= 0 and b.hp <= b.max_hp,label+" hp bounds")
	check(b.block >= 0,label+" block bounds")
	check(b.energy >= 0,label+" energy bounds")
	for enemy in b.enemies:
		check(enemy.hp >= 0,label+" enemy hp bounds")
		check(enemy.exposed >= 0 and enemy.exposed <= 3,label+" exposed bounds")
	var uids = {}
	for pile in [b.hand,b.draw_pile,b.discard_pile,b.exhaust_pile,b.power_pile]:
		for card in pile:
			check(not uids.has(card.uid),label+" duplicate card instance "+str(card.uid))
			uids[card.uid] = true
	for line in b.log:
		check(not str(line).begins_with("未识别效果："),label+" "+str(line))
