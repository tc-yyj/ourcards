extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
var content
var checks = 0
var failures = []
var coverage = []

func check(value,label):
	checks += 1
	if not value: failures.append(label)

func battle(party, upgraded_roles = []):
	var m = Combat.new()
	m.setup(content,party,["0100101","0100101"],90,100,2,[],[],504,upgraded_roles,[{"id":"0501101","max_hp":2000,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	m.energy = 50
	m.hand.clear();m.draw_pile.clear();m.discard_pile.clear();m.exhaust_pile.clear()
	return m

func resolve(m):
	var count = 0
	while not m.pending_choice.is_empty() and count < 12:
		if m.pending_choice.get("kind","") == "cat_replace":
			var option = m.pending_choice.options[0]
			m.choose_cat_slot(int(option.slot),str(m.pending_choice.choice_id))
		else:
			var uids = []
			for i in range(int(m.pending_choice.get("min",1))):uids.append(int(m.pending_choice.candidates[i].uid))
			m.choose_cards(uids)
		count += 1
	return m.pending_choice.is_empty()

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for card in content.cards:
		if card.get("battle_negative",false) or card.get("category","") == "special_combo":continue
		for upgraded in [false,true]:
			var owners = card.get("owner_ids",[]).duplicate()
			if owners.is_empty():owners = ["0201101"]
			var m = battle(owners)
			m.hand.append(m.make_card({"id":card.id,"upgraded":upgraded}))
			m.hand.append(m.make_card("0100102"))
			m.discard_pile.append(m.make_card("0100102"))
			for i in range(6):m.draw_pile.append(m.make_card("0100102"))
			m.play_card(0,0)
			check(resolve(m),"all choices resolve "+str(card.id)+str(upgraded))
			check(m.stats.cards_played == 1,"one card commit "+str(card.id)+str(upgraded))
			check(not m.log.any(func(line):return "未识别效果" in line),"all operations supported "+str(card.id)+str(upgraded))
			check(Combat.new().restore_state(content,m.save_state()),"post-card restore "+str(card.id)+str(upgraded))
			coverage.append({"id":card.id,"upgraded":upgraded})
	for card in content.cards.filter(func(c):return c.get("category","") == "special_combo"):
		for card_up in [false,true]:
			for roles_up in [false,true]:
				var m = battle(card.owner_ids,card.owner_ids if roles_up else [])
				m.hand.append(m.make_card({"id":card.id,"upgraded":card_up}))
				for i in range(4):m.draw_pile.append(m.make_card("0100102"))
				var shown = m.get_card(m.hand[0])
				check(shown.get("tooltip_sections",[]).size() == 2,"authoritative C/B tooltip "+str(card.id))
				m.play_card(0,0)
				check(resolve(m) and m.stats.cards_played == 1 and m.stats.bonds == 1,"one C and one B "+str(card.id)+str(card_up)+str(roles_up))
				check(Combat.new().restore_state(content,m.save_state()),"combo matrix save "+str(card.id))
				coverage.append({"id":card.id,"card_upgraded":card_up,"both_roles_upgraded":roles_up})
	var m = battle(["0203101","0205101"])
	m.hand.append(m.make_card("0103301"))
	for i in range(3):m.hand.append(m.make_card("0100204"))
	m.play_card(0,0)
	var filter_uids = []
	for c in m.hand:filter_uids.append(int(c.uid))
	var played = []
	var captured = {}
	for n in range(6):
		var index = -1
		for i in range(m.hand.size()):
			if m.hand[i].id == "0100204":index = i;break
		if index < 0:break
		var uid = int(m.hand[index].uid)
		m.play_card(index,0)
		if not m.pending_choice.is_empty() and captured.is_empty(): captured = m.save_state()
		resolve(m)
		check(not played.has(uid),"filter UID never replays after v1.4")
		played.append(uid)
	check(played.size() == 3 and m.exhaust_pile.filter(func(c):return c.id == "0100204").size() == played.size(),"every used filter physically exhausts")
	check(m.night_state.powers.get("soyo_every_card_block_v1",0) == 1,"filter fix retains installed ability")
	if not captured.is_empty():
		var resumed = Combat.new();check(resumed.restore_state(content,captured),"v1.4 pending discard restores")
		resolve(resumed)
		check(resumed.exhaust_pile.any(func(c):return c.id == "0100204"),"pending restore exhausts committed copy")
		check(resumed.stats.cards_played == 2 and resumed.block == 1,"pending discard resumes without duplicate payment or power trigger")
	var report = {"checks":checks,"failures":failures,"passed":failures.is_empty(),"coverage":coverage}
	FileAccess.open("user://night_card_matrix_report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("NIGHT_CARD_MATRIX "+JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty(),"covered_card_states":coverage.size()}))
	quit(0 if failures.is_empty() else 1)
