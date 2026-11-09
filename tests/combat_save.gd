extends SceneTree

const Model = preload("res://scripts/combat/combat_model.gd")
const ANON = "0202101"
const RANA = "0204101"
const SOYO = "0203101"
var content = {}
var checks = 0
var failures = []

func _init():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	_test_live_state()
	_test_pending_search()
	_test_pending_record_cancel()
	_test_pending_opening()
	_test_bad_save()
	if failures.is_empty(): print("COMBAT_SAVE_OK: %d assertions" % checks)
	else:
		for message in failures: printerr("COMBAT_SAVE_FAIL: "+message)
	quit(0 if failures.is_empty() else 1)

func _check(condition,label):
	checks += 1
	if not condition: failures.append(label)

func _new_battle(relics = [], records = []):
	var deck = ["0102101","0103202","0100101","0100201","0100202","0100105","0102202","0100102","0100104","0100207","0100208","0100201","0100201","0100101","0100101"]
	var model = Model.new()
	model.setup(content,[ANON,SOYO],deck,65,80,2,relics,records,922337203685477123,[],[{"id":"0502101","hp":2000,"max_hp":2000}])
	return model

func _copy(model):
	var serialized = JSON.stringify(model.save_state())
	var parsed = JSON.parse_string(serialized)
	var restored = Model.new()
	_check(restored.restore_state(content,parsed),"JSON battle snapshot restores")
	_check(restored.rng.state==model.rng.state,"64-bit RNG state survives JSON")
	_check(restored.rng.seed==model.rng.seed,"64-bit RNG seed survives JSON")
	return restored

func _same(left,right,label):
	var left_state = left.save_state()
	var right_state = right.save_state()
	if left_state != right_state:
		for field in left_state:
			if left_state[field] != right_state.get(field): print("SAVE_DIFF ",label," ",field,": ",str(left_state[field])," <> ",str(right_state.get(field)))
	_check(left_state==right_state,label)

func _test_live_state():
	var a = _new_battle(["0401101","0401107","0403101"],["0705101"])
	a.energy = 99
	a.strength[ANON] = 3
	a.use_record(0,0,ANON)
	a.hand.append(a.make_card("0100301"))
	a.play_card(a.hand.size()-1)
	a.hand.append(a.make_card("0102101"))
	a.play_card(a.hand.size()-1)
	a.hand.append(a.make_card("0100208"))
	a.play_card(a.hand.size()-1)
	var b = _copy(a)
	_same(a,b,"All live zones, installed abilities, strength sources and delayed effects survive")
	a.end_turn()
	b.end_turn()
	_same(a,b,"Restored next turn is identical including shuffle/draw/enemy action")
	_check(a.strength[ANON]==3 and b.strength[ANON]==3,"Restored temporary record and passive strengths expire by source")
	for i in range(6):
		var playable = -1
		for index in range(a.hand.size()):
			if a.can_play(index): playable = index; break
		if playable<0: break
		a.play_card(playable)
		b.play_card(playable)
		if not a.pending_choice.is_empty():
			var uids = []
			for n in range(int(a.pending_choice.min)): uids.append(a.pending_choice.candidates[n].uid)
			a.choose_cards(uids)
			b.choose_cards(uids)
		_same(a,b,"Restored next card and follow-up choices remain deterministic")

func _test_pending_search():
	var a = _new_battle([],["0703104"])
	a.draw_pile.clear()
	a.discard_pile.append(a.make_card("0100103"))
	a.discard_pile.append(a.make_card("0100209"))
	a.discard_pile.append(a.make_card("0100210"))
	a.use_record(0)
	_check(a.pending_choice.get("kind","")=="search","Search snapshot has pending candidates")
	var b = _copy(a)
	_same(a,b,"Pending search and planned 64-bit shuffle preserve exactly")
	var uid = a.pending_choice.candidates.back().uid
	a.choose_cards([uid])
	b.choose_cards([uid])
	_same(a,b,"Pending search chooses same card and exact RNG after restore")

func _test_pending_record_cancel():
	var a = _new_battle([],["0703102"])
	a.use_record(0)
	var b = _copy(a)
	a.cancel_choice()
	b.cancel_choice()
	_same(a,b,"Pending record cancellation survives restore")
	_check(b.records.size()==1 and b.records_played==0,"Restored cancelled record consumes nothing")

func _test_pending_opening():
	var a = _new_battle(["0403107","0403115"])
	_check(not a.pending_choice.is_empty(),"Opening relic selection exists before save")
	var b = _copy(a)
	a.cancel_choice()
	b.cancel_choice()
	_same(a,b,"Deferred opening relic queue restores")
	var uid = a.pending_choice.candidates[0].uid
	a.choose_cards([uid])
	b.choose_cards([uid])
	_same(a,b,"Restored second opening relic accepts same choice")

func _test_bad_save():
	var m = Model.new()
	_check(not m.restore_state(content,{}),"Unknown battle save rejected")
	var a = _new_battle()
	var state = a.save_state()
	state.hand.append(state.hand[0].duplicate())
	_check(not m.restore_state(content,state),"Duplicate card instance save rejected")
