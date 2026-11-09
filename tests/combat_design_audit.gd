extends SceneTree

const Model = preload("res://scripts/combat/combat_model.gd")
const ANON = "0202101"
const RANA = "0204101"
var content = {}
var checked = 0
var failures = []

func _init():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	_search_order()
	_discard_sources()
	_record_shuffle()
	_cost_lock()
	_cat_two_actions()
	_enemy_mimic()
	_enemy_seal()
	_first_limits()
	_record_outcomes()
	for failure in failures: printerr("DESIGN_AUDIT_FAIL "+failure)
	print("DESIGN_AUDIT "+JSON.stringify({"passed":failures.is_empty(),"checks":checked,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _check(actual,expected,label):
	checked += 1
	if actual!=expected: failures.append("%s: expected %s, got %s" % [label,str(expected),str(actual)])

func _fresh(relics = [],records = [],roles = [ANON],enemy = "0501101",upgraded = []):
	var model = Model.new()
	model.setup(content,roles,[],80,80,1,relics,records,41,upgraded,[{"id":enemy,"hp":1000,"max_hp":1000}])
	model.energy = 99
	return model

func _give(model,ident):
	model.hand.append(model.make_card(ident))
	return model.hand.size()-1

func _search_order():
	var m = _fresh([],["0703104"])
	for ident in ["0100101","0100201","0100202","0100102"]: m.draw_pile.append(m.make_card(ident))
	var original = m.draw_pile.map(func(card):return card.uid)
	m.use_record(0)
	_check(m.pending_choice.candidates.map(func(card):return card.uid),[original[3],original[2],original[1]],"Search presents top three in draw order")
	m.choose_cards([original[2]])
	_check(m.draw_pile.map(func(card):return card.uid),[original[0],original[1],original[3]],"Search unchosen cards return to original top order")
	var short = _fresh([],["0703104"])
	short.draw_pile.append(short.make_card("0100101"))
	short.draw_pile.append(short.make_card("0100201"))
	short.discard_pile.append(short.make_card("0100202"))
	short.use_record(0)
	_check(short.pending_choice.candidates.size(),2,"Partial search looks only at existing draw pile")
	short.choose_cards([short.pending_choice.candidates[0].uid])
	_check(short.discard_pile.size(),1,"Partial search never pads from discard")

func _discard_sources():
	var m = _fresh(["0403111"],["0703102"])
	for i in range(4): m.hand.append(m.make_card("0100201"))
	for i in range(8): m.draw_pile.append(m.make_card("0100101"))
	m.use_record(0)
	m.choose_cards([m.pending_choice.candidates[0].uid])
	_check(m.hand.size(),4,"Record redraw cannot trigger card-effect discard relic")
	m.interactive_choices = false
	m.play_card(_give(m,"0100204"))
	_check(m.hand.size(),5,"Actual card discard still grants one relic draw")
	var deck = []
	for i in range(12):deck.append("0100101")
	var opening = Model.new()
	opening.setup(content,[ANON],deck,80,80,1,["0403107","0403111"],[],41,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	opening.choose_cards([opening.pending_choice.candidates[0].uid])
	_check(opening.hand.size(),5,"Opening relic discard cannot trigger card-effect discard relic")

func _record_shuffle():
	var m = _fresh(["0403106"],["0703102"])
	_give(m,"0100201")
	for i in range(5):m.discard_pile.append(m.make_card("0100101"))
	m.use_record(0)
	m.choose_cards([m.pending_choice.candidates[0].uid])
	_check(m.hand.size(),1,"Record-induced shuffle does not trigger unrelated draw relic")
	m._apply({"op":"draw","amount":4},{"source":"card"})
	for i in range(5):m.discard_pile.append(m.make_card("0100102"))
	var before = m.hand.size()
	m._apply({"op":"draw","amount":1},{"source":"card"})
	_check(m.hand.size()-before,2,"Later normal first shuffle still triggers unused relic")

func _cost_lock():
	var m = _fresh(["0403114"])
	m.energy = 1
	for i in range(3):m.draw_pile.append(m.make_card("0100201"))
	m.play_card(_give(m,"0100101"))
	_check(m.hand.size(),0,"Empty hand is not a hand blocked by cost")
	_check(m.pending_choice.is_empty(),true,"Empty hand does not request cucumber discard")
	var sealed = _fresh(["0403114"])
	_give(sealed,"0100201")
	sealed._sealed_type = "skill"
	sealed._check_cost_lock()
	_check(sealed.pending_choice.is_empty(),true,"Seal is not classified as insufficient energy")
	var locked = _fresh(["0403114"])
	locked.energy = 1
	_give(locked,"0100104")
	for i in range(4):locked.draw_pile.append(locked.make_card("0100201"))
	locked.play_card(_give(locked,"0100101"))
	_check(locked.pending_choice.is_empty(),false,"Actual hand blocked by cost triggers draw-discard")
	_check(locked.pending_choice.allow_cancel,false,"Mandatory relic resolution cannot skip only its discard")
	locked.cancel_choice()
	_check(locked.pending_choice.is_empty(),false,"Mandatory pending resolution rejects cancel")
	locked.choose_cards([locked.pending_choice.candidates[0].uid])
	_check(locked.hand.size(),2,"Cucumber draws two then discards the selected one")
	var opening = Model.new()
	opening.setup(content,[ANON],["0102106","0102106","0102106","0102106","0102106","0102106"],80,80,1,["0403114"],[],41,[],[{"id":"0501101","hp":1000,"max_hp":1000}])
	_check(opening.pending_choice.is_empty(),false,"Cost-locked starting hand also triggers relic")

func _cat_two_actions():
	var m = _fresh(["0403102"],[],[ANON,RANA],"0501101",[ANON,RANA])
	m.cat_bonus = 4
	m.play_card(_give(m,"dual_0306101"))
	_check(m.enemies[0].hp,989,"Two cat actions use next bonus and first-cat relic only on first action")
	_check(m.cat_bonus,0,"Next-cat bonus consumed once")

func _enemy_mimic():
	var attack = _fresh([],[],[ANON],"0501102")
	attack.play_card(_give(attack,"0100101"))
	attack.end_turn()
	_check(attack.enemies[0].intent.op,"attack","Mimic copies previous round attack")
	_check(attack.enemies[0].intent.amount,8,"Mimic attack uses configured eight damage")
	attack.play_card(_give(attack,"0100201"))
	_check(attack.enemies[0].intent.op,"attack","Current player cards cannot change already announced mimic")
	attack.end_turn()
	_check(attack.hp,77,"Locked mimic attack remains eight against five block")
	var defense = _fresh([],[],[ANON],"0501102")
	defense.play_card(_give(defense,"0100201"))
	defense.end_turn()
	_check(defense.enemies[0].intent.op,"block","Mimic copies previous round defensive card")
	defense.play_card(_give(defense,"0100101"))
	defense.end_turn()
	_check(defense.hp,80,"Defensive mimic never becomes attack due to current cards")
	_check(defense.enemies[0].block,5,"Defensive mimic gains prototype five block")

func _enemy_seal():
	var m = _fresh([],[],[ANON],"0503102")
	m.end_turn()
	m.end_turn()
	var skill = _give(m,"0100201")
	_check(m.can_play(skill),false,"Skill seal applies to next full player turn")
	var attack = _give(m,"0100101")
	_check(m.can_play(attack),true,"Skill seal leaves attack cards playable")
	m.end_turn()
	_check(m.can_play(0),true,"Seal expires after exactly one player turn")

func _first_limits():
	var m = _fresh(["0401101","0401107"])
	var first = m.damage_preview(_give(m,"0100101"))
	_check(first,10,"First-attack modifiers combine before rounding")
	m.play_card(0)
	_check(m.damage_preview(_give(m,"0100101")),6,"First-attack relics cannot apply a second time this turn")
	m.end_turn()
	_check(m.damage_preview(0),10,"First-attack relics reset next player turn")

func _record_outcomes():
	var win = _fresh(["0402105"],["0704101"])
	win.hp = 60
	win.enemies[0].hp = 5
	win.use_record(0)
	_check(win.result,"win","Record direct damage still checks battle victory")
	_check(win.hp,62,"Record victory still applies normal battle-win relic")
	var counter = _fresh([],["0706102"],["0205101"])
	counter.play_card(_give(counter,"0105201"))
	counter.use_record(0)
	counter.end_turn()
	_check(counter.hp,80,"Record weaken directly lowers next enemy attack")
	_check(counter.enemies[0].hp,997,"Normal enemy attack responses still counter after record weaken")
