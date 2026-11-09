extends SceneTree

const Model = preload("res://scripts/combat/combat_model.gd")
const ANON = "0202101"
const RANA = "0204101"
const SOYO = "0203101"
const TAKI = "0205101"
var content = {}
var checked = 0
var failures = []

func _init():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	_test_anon()
	_test_strength_isolation()
	_test_exposed_rounding()
	_test_record_source()
	_test_links()
	_test_dual()
	_test_cats()
	_test_counter()
	_test_piles()
	_test_results()
	_test_upgrade()
	_test_selections()
	_test_powers_and_optional_relics()
	_test_trial_links()
	if failures.is_empty():
		print("COMBAT_RULES_OK: %d assertions" % checked)
		quit(0)
	else:
		for problem in failures: printerr("COMBAT_RULES_FAIL: "+problem)
		quit(1)

func _fresh(roles = [ANON], records = [], relics = []):
	var model = Model.new()
	model.setup(content,roles,[],80,80,1,relics,records,17,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	model.energy = 99
	return model

func _give(model, ident, upgraded = false):
	model.hand.append(model.make_card({"id":ident,"upgraded":upgraded}))
	return model.hand.size()-1

func _expect(actual, expected, label):
	checked += 1
	if actual != expected: failures.append("%s: expected %s, got %s" % [label,str(expected),str(actual)])

func _test_anon():
	var m = _fresh()
	m.strength[ANON] = 2
	m.play_card(_give(m,"0102101"))
	_expect(m.enemies[0].hp,988,"Anon two hits read strength before gain")
	_expect(m.strength[ANON],3,"Anon gains one strength after whole card")
	m.enemies[0].exposed = 3
	m.play_card(_give(m,"0102199"))
	_expect(m.enemies[0].hp,984,"Ha uses personal strength, ignores exposed")
	_expect(m.strength[ANON],4,"Ha triggers one owner passive")
	_expect(m.exhaust_pile.size(),1,"Ha exhausts")

func _test_strength_isolation():
	var m = _fresh([RANA])
	m.strength[ANON] = 20
	m.strength[RANA] = 1
	m.play_card(_give(m,"0104101"))
	_expect(m.enemies[0].hp,991,"Rana card reads Rana only, then cat2")
	m.enemies[0].exposed = 2
	m.play_card(_give(m,"0100101"))
	_expect(m.enemies[0].hp,983,"Colorless attack ignores all strength")

func _test_exposed_rounding():
	var m = _fresh()
	m.strength[ANON] = 2
	m.enemies[0].exposed = 2
	m._apply({"op":"flat","amount":2},{})
	m.play_card(_give(m,"0102101"))
	_expect(m.enemies[0].hp,981,"First hit11 and second8 rounded independently")
	_expect(m.enemies[0].exposed,2,"Attacks do not consume exposed")
	m.end_turn()
	_expect(m.enemies[0].exposed,1,"Exposed decays once after enemy phase")
	_expect(m.strength[ANON],2,"Only temporary strength is removed")
	_expect(m.energy,2,"Energy resets to base")

func _test_record_source():
	var m = _fresh([ANON,RANA],["0705101","0704101"])
	m.strength[ANON] = 3
	m.strength[RANA] = 1
	_expect(m.use_record(0,0,RANA),true,"Targeted strength record usable")
	_expect(m.strength[ANON],3,"Record does not alter other character")
	_expect(m.strength[RANA],3,"Record adds two to target")
	_expect(m.use_record(0),false,"Only one record per player turn")
	m.end_turn()
	_expect(m.strength[RANA],1,"Record expires only its own two strength")
	_expect(m.strength[ANON],3,"Record expiry preserves another source")
	m.enemies[0].exposed = 3
	m.use_record(0)
	_expect(m.enemies[0].hp,988,"Record direct damage ignores strength and exposed")
	var block_record = _fresh([TAKI],["0702101"])
	block_record.use_record(0)
	_expect(block_record.counter_count,0,"Record block does not trigger character passive")

func _test_links():
	var m = _fresh([ANON,SOYO])
	m.play_card(_give(m,"0102101"))
	m.play_card(_give(m,"0103202"))
	_expect(m.stats.bonds,1,"Adjacent role switch triggers one bond")
	var generated = -1
	for i in range(m.hand.size()):
		if m.hand[i].id == "0102199": generated = i
	_expect(generated >= 0,true,"Anon Soyo alternation generates Ha")
	if generated >= 0:
		m.play_card(generated)
		m.play_card(_give(m,"0103202"))
		_expect(m.stats.bonds,1,"Ha breaks alternation and cannot self-generate")

func _test_dual():
	var m = _fresh([ANON,SOYO])
	m.play_card(_give(m,"dual_0305101"))
	_expect(m.stats.bonds,1,"Dual activates its corresponding bond once")
	_expect(m.block,2,"Dual bond grants base two block")
	_expect(m.energy,99,"Dual pays one and gains one")

func _test_cats():
	var m = _fresh([RANA])
	m.cat_bonus = 4
	m.play_card(_give(m,"0104102"))
	_expect(m.enemies[0].hp,986,"Multihit card triggers cat exactly once, consuming bonus")
	_expect(m.cat_bonus,0,"Next cat bonus consumed once")

func _test_counter():
	var m = _fresh([TAKI])
	m.play_card(_give(m,"0105201"))
	_expect(m.counter_count,1,"Taki gains one counter per block event")
	m.end_turn()
	_expect(m.hp,80,"Block absorbs enemy attack")
	_expect(m.enemies[0].hp,997,"Blocked attack still triggers counter")
	_expect(m.counter_count,0,"Counter charges expire after enemy phase")

func _test_piles():
	var deck = []
	for i in range(20): deck.append("0100101")
	var m = Model.new()
	m.setup(content,[ANON],deck,80,80,1,[],[],5,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	_expect(m.hand.size(),5,"Draw five at turn start")
	m._apply({"op":"draw","amount":20},{})
	_expect(m.hand.size(),20,"No hand limit")
	m.end_turn()
	_expect(m.hand.size(),5,"Discard pile reshuffles and next turn draws five")
	_expect(m.hand.size()+m.draw_pile.size()+m.discard_pile.size(),20,"Ordinary cards conserved across shuffle")

func _test_results():
	var m = _fresh([ANON],[],["0402105"])
	m.hp = 60
	m.enemies[0].hp = 1
	m.play_card(_give(m,"0100101"))
	_expect(m.result,"win","Lethal attack wins immediately")
	_expect(m.hp,62,"Battle win relic heals once")
	_expect(m.play_card(_give(m,"0100101")),false,"No more actions after victory")
	var dying = _fresh()
	dying.hp = 1
	dying.end_turn()
	_expect(dying.result,"lose","Enemy lethal ends battle")
	_expect(dying.hp,0,"Shared HP clamps at zero")

func _test_upgrade():
	var m = _fresh()
	var index = _give(m,"0100101",true)
	_expect(m.get_card(m.hand[index]).operations[0].amount,9,"Upgrade uses declared per-card operation")
	m.play_card(index)
	_expect(m.enemies[0].hp,991,"Upgraded colorless strike deals nine")

func _test_selections():
	var m = _fresh([ANON],["0703102","0703104","0703105","0703106"])
	var old_card = m.make_card("0100201")
	var new_card = m.make_card("0100101")
	m.hand.append(old_card)
	m.draw_pile.append(new_card)
	var draw_discard = _give(m,"0100204")
	var energy_before = m.energy
	_expect(m.play_card(draw_discard),false,"Choice pauses card before consumption")
	_expect(m.energy,energy_before,"Pending choice has not spent energy")
	_expect(m.pending_choice.candidates.size(),2,"Draw then discard includes newly drawn card")
	_expect(m.choose_cards([new_card.uid]),true,"Can discard the newly drawn card")
	_expect(m.hand.size(),1,"Only other old card remains after draw discard")
	_expect(m.hand[0].uid,old_card.uid,"Selected new card went to discard")
	m.hand.append(m.make_card("0100102"))
	m.hand.append(m.make_card("0100103"))
	m.draw_pile.append(m.make_card("0100202"))
	var old_uid = m.hand[0].uid
	var hand_count = m.hand.size()
	_expect(m.use_record(0),false,"Redraw record requests selection")
	_expect(m.choose_cards([old_uid]),true,"Redraw accepts one of up to three")
	_expect(m.hand.size(),hand_count,"Choosing one redraw keeps hand count")
	var old_in_hand = false
	for card in m.hand:
		if card.uid == old_uid: old_in_hand = true
	_expect(old_in_hand,false,"Redraw replacement cannot immediately be old selected card")
	m.end_turn()
	var records_before = m.records.size()
	var rng_before = m.rng.state
	var draw_before = m.draw_pile.duplicate()
	var discard_before = m.discard_pile.duplicate()
	_expect(m.use_record(0),false,"Search record pauses to show top cards")
	_expect(m.pending_choice.kind,"search","Search pending choice kind")
	m.cancel_choice()
	_expect(m.records.size(),records_before,"Cancel search keeps record")
	_expect(m.rng.state,rng_before,"Cancel search preserves RNG state")
	_expect(m.draw_pile,draw_before,"Cancel search preserves draw order")
	_expect(m.discard_pile,discard_before,"Cancel search preserves discard order")
	m.use_record(0)
	var chosen_search = m.pending_choice.candidates.back().uid
	m.choose_cards([chosen_search])
	var found = false
	for card in m.hand:
		if card.uid == chosen_search: found = true
	_expect(found,true,"Search adds exactly selected top candidate to hand")
	_expect(m.records.size(),records_before-1,"Search consumes record only after selection")
	m.end_turn()
	m.use_record(0)
	var retained_uid = m.pending_choice.candidates[0].uid
	m.choose_cards([retained_uid])
	var retained_count = 0
	for card in m.hand:
		if int(card.get("retain_until",0)) > 0: retained_count += 1
	_expect(retained_count,1,"Retain one does not silently retain max two")
	m.end_turn()
	var still_retained = false
	for card in m.hand:
		if card.uid == retained_uid: still_retained = true
	_expect(still_retained,true,"Selected retained card survives turn end")

func _test_powers_and_optional_relics():
	var m = _fresh()
	m.play_card(_give(m,"0100301"))
	_expect(m.power_pile.size(),1,"Power enters independent ability area")
	_expect(m.discard_pile.size(),0,"Installed power never enters discard")
	m.end_turn()
	_expect(m.hand.size(),0,"Installed power cannot reshuffle into hand")
	_expect(m.power_pile.size(),1,"Installed power stays in ability area")
	var deck = []
	for i in range(12): deck.append("0100101")
	var opening = Model.new()
	opening.setup(content,[ANON],deck,80,80,1,["0403107","0403115"],[],11,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	_expect(opening.pending_choice.is_empty(),false,"Optional opening redraw asks choice")
	_expect(opening.hand.size(),5,"Optional opening has not forcibly discarded")
	var old_uids = opening.hand.map(func(card): return card.uid)
	opening.cancel_choice()
	_expect(opening.pending_choice.is_empty(),false,"Second optional relic queues after first")
	opening.cancel_choice()
	_expect(opening.pending_choice.is_empty(),true,"Both optional relics can be declined")
	_expect(opening.hand.map(func(card): return card.uid),old_uids,"Declining optional relics leaves hand intact")
	var accept = Model.new()
	accept.setup(content,[ANON],deck,80,80,1,["0403107"],[],11,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	var chosen_uid = accept.pending_choice.candidates[0].uid
	_expect(accept.choose_cards([chosen_uid]),true,"Optional opening discard can be accepted")
	_expect(accept.hand.size(),5,"Accepted opening discard draws replacement")
	_expect(chosen_uid in accept.discard_pile.map(func(card): return card.uid),true,"Accepted selected opening card goes to discard")

func _test_trial_links():
	var m = Model.new()
	m.setup(content,[SOYO],[{"id":"0102101","temporary":true}],60,80,1,[],[],19,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	_expect(m.trial_owner_ids,[ANON],"Borrowed card enables trial owner for links")
	_expect(m.base_energy,2,"Trial role does not increase base energy")
	m.energy = 99
	m.play_card(0)
	_expect(m.strength[ANON],0,"Borrowed Anon card does not install absent Anon passive")
	m.play_card(_give(m,"0103202"))
	_expect(m.stats.bonds,1,"One formal role and one trial role can link")
	var generated = 0
	for card in m.hand:
		if card.id=="0102199": generated+=1
	_expect(generated,0,"Trial does not install formal same-team passive")
