extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
var content
var checks = 0
var failures = []

func check(value, label):
	checks += 1
	if not value: failures.append(label)

func battle(party = ["0203101"], encounter = []):
	var m = Combat.new()
	m.setup(content,party,["0100101","0100101"],40,80,1,[],[],2345,[],encounter if not encounter.is_empty() else [{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	m.energy = 30
	return m

func hand(m, ids):
	m.hand.clear();m.draw_pile.clear();m.discard_pile.clear();m.exhaust_pile.clear();m.power_pile.clear()
	for id in ids: m.hand.append(m.make_card(id))

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var m = battle()
	hand(m,["0103201","0103201"])
	check(m.play_card(0,0),"fixed first supply plays")
	check(m.play_card(0,0),"fixed second supply plays")
	check(m.hand.is_empty() and m.exhaust_pile.size() == 2,"both physical supplies exhausted; no cycle")
	check(m.energy == 32 and m.hp == 44,"fixed supply retains resource benefits")
	var restored = Combat.new()
	check(restored.restore_state(content,m.save_state()),"fixed supply state restores")
	check(restored.exhaust_pile.size() == 2 and restored.energy == m.energy,"load cannot resurrect or repay supply")
	m = battle(); hand(m,["0103101"]); m.hp = 5; m.block = 20
	check(not m.can_play(0),"life payment rejects lethal precommit")
	m.hp = 6
	check(m.play_card(0,0) and m.hp == 1 and m.block == 20,"life payment bypasses block without enemy damage")
	m = battle(["0202101"]);hand(m,["0102202"])
	for i in range(4):m.draw_pile.append(m.make_card("0100101"))
	var energy_before = m.energy
	check(m.play_card(0,0),"London commits before draw discard")
	check(m.pending_choice.get("kind","") == "discard_after_draw" and m.hand.size() == 3 and m.hp == 39 and m.energy == energy_before,"London draws before forced discard; energy not yet paid out")
	restored = Combat.new()
	check(restored.restore_state(content,m.save_state()),"committed draw-discard state restores")
	check(restored.choose_cards([int(restored.hand[0].uid)]),"restored London resumes")
	check(restored.energy == energy_before + 1 and restored.hp == 39 and restored.hand.size() == 2,"London continuation exactly once without redraw or repayment")
	check(not restored.choose_cards([]),"cannot resolve committed choice twice")
	m = battle();hand(m,["0103301","0103301","0105102"])
	check(m.play_card(0,0) and m.block == 0,"new power layer does not trigger installation")
	check(m.play_card(0,0) and m.block == 1,"second power triggers only old layer")
	energy_before = m.energy
	check(m.play_card(0,0) and m.block == 13,"third card uses two power layers separate from body10")
	check(m.energy == energy_before - 2 and m._scheduled.size() == 2,"empty attack schedules instead of giving resources immediately")
	m.enemies[0].actions = [{"name":"wait","op":"block","amount":0}];m._set_intent(m.enemies[0]);m.end_turn()
	check(m.energy == m.base_energy + 2 and m._scheduled.is_empty(),"next-turn resource schedule executes once")
	m = battle();hand(m,["0103302",{"id":"0103202","upgraded":true},"0100201","dual_0302101"])
	var form_uid = int(m.hand[0].uid)
	check(m.play_card(0,0),"form plays as original skill")
	check(m.exhaust_pile.size() == 1 and m.exhaust_pile[0].uid == form_uid,"form own instance exhausts")
	check(m.get_card(m.exhaust_pile[0]).id == "0103199","form source UID also displays kick in exhaust")
	check(m.get_card(m.hand[0]).operations[0].amount == 13,"original upgraded instance gets upgraded kick")
	check(m.get_card(m.hand[1]).id == "0100201" and m.get_card(m.hand[2]).id == "dual_0302101","colorless and links stay original")
	check(m.night_state.originals.has(str(form_uid)),"in-flight form source identity registered")
	restored = Combat.new()
	check(restored.restore_state(content,m.save_state()),"active form restores with original identities")
	var bad = m.save_state();bad.night_state.originals.erase(str(form_uid))
	check(not Combat.new().restore_state(content,bad),"active form missing source mapping rejected")
	var hp_before = m.enemies[0].hp
	check(m.play_card(0,0),"upgraded effective kick plays")
	check(m.enemies[0].hp == hp_before - 13 and m.block == 3 and m.enemies[0].vulnerable == 1,"kick follows damage-block-vulnerable order")
	m = battle(["0204101"])
	check(m.night_state.cats.size() == 1,"formal Rana starts one white cat")
	hand(m,["0104204","0104205","0104102"])
	check(m.play_card(0,0) and m.night_state.cats.size() == 2,"calico joins and assists")
	check(m.play_card(0,0) and m.night_state.cats.size() == 3,"tabby joins and assists")
	energy_before = m.energy
	check(not m.play_card(0,0) and m.pending_choice.kind == "cat_replace","full cat slot waits before payment")
	check(m.energy == energy_before and m.hand.size() == 1,"full slot prechoice changes no cost or cards")
	var choice_id = str(m.pending_choice.choice_id)
	check(m.choose_cat_slot(2,choice_id),"replace chosen slot")
	check(m.night_state.cats[2].id == "white" and m.night_state.cats[2].used == 2,"replacement preserves used then new cat assists once")
	check(not m.choose_cat_slot(2,choice_id),"stale cat choice rejected")
	check(m.night_state.cats.size() == 3,"cat capacity remains three")
	restored = Combat.new()
	check(restored.restore_state(content,m.save_state()),"mixed cats and used quotas restore")
	m = battle(["0201101","0204101"])
	m._apply({"op":"cat_add","breed":"calico","amount":1},{})
	hand(m,["dual_0303101"])
	check(not m.play_card(0,0) and m.pending_choice.mode == "select","special selected-cat choice is precommit")
	check(m.choose_cat_slot(1,str(m.pending_choice.choice_id)),"selected calico resolves core and bond")
	check(m.night_state.cats[0].used == 0 and m.night_state.cats[1].used == 1 and m.stats.bonds == 1,"selected cat one quota and exactly one bond")
	for card_up in [false,true]:
		for roles_up in [false,true]:
			m = battle(["0201101","0202101"])
			m.upgraded_roles = m.party.duplicate() if roles_up else []
			hand(m,[{"id":"dual_0301101","upgraded":card_up}])
			check(m.play_card(0,0),"link matrix play %s/%s" % [card_up,roles_up])
			check(m.stats.bonds == 1 and m.block == (3 if roles_up else 2),"link roles choose B0/B1 once")
			var owned = m._flat.filter(func(x):return x.get("owner_id","") == "0202101")
			check(owned.size() == 1 and owned[0].amount == (4 if card_up else 2),"card upgrade chooses own C0/C1 independently")
	print("NIGHT_MECHANICS " + JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty()}))
	FileAccess.open("user://night_mechanics_report.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty()},"  "))
	quit(0 if failures.is_empty() else 1)
