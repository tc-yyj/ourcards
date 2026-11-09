extends SceneTree
const Combat=preload("res://scripts/combat/combat_model.gd")
const OUT="res://builds/qa/revision054/compat_combat_revision052.json"
var content={}
var checks=[]
var failures=[]
var loops=[]
var zero_cards=[]
const BASE=["0100101","0100101","0100201","0100201","0102101","0102101","0102204","0102103"]
func _initialize():call_deferred("_run")
func check(label,value):
	checks.append({"name":label,"passed":bool(value)})
	if not value:failures.append(label)
func fresh(profile="v052",deck=[],roles=["0202101","0204101"],seed_value=2):
	var model=Combat.new()
	var encounter={"id":"0501101","max_hp":100000,"balance_profile":"v04","mechanics_profile":"v05"}
	if profile!="default":encounter.content_rules_profile=profile
	model.setup(content,roles,deck if not deck.is_empty() else BASE,90,90,1,["0402101","0402102"],[],seed_value,[],[encounter],1)
	model.interactive_choices=false
	return model
func exhausted(card):return card.operations.any(func(op):return op.get("op","")=="exhaust")
func index_of(model,id):
	for i in range(model.hand.size()):
		if model.hand[i].id==id and model.can_play(i):return i
	return -1
func loop_case(profile,ids,upgraded):
	var deck=BASE.duplicate()
	for id in ids:deck.append({"id":id,"upgraded":upgraded})
	deck.append({"id":"0100202","upgraded":true})
	deck.append({"id":"0100202","upgraded":true})
	var model=fresh(profile,deck)
	var trace=[]
	var seen={}
	var cycle={}
	var paid=0
	var zero_streak=0
	for step in range(130):
		var chosen=index_of(model,"0100202") if paid<4 else -1
		if chosen<0:
			for i in range(model.hand.size()):
				if model.hand[i].id in ids and model.can_play(i):chosen=i;break
		if chosen<0:break
		var card=model.hand[chosen].duplicate(true)
		var cost=model.get_card(card).cost
		if not model.play_card(chosen,0):break
		if cost>0:paid+=1
		zero_streak=zero_streak+1 if cost==0 else 0
		var state={"hand":model.hand.duplicate(true),"draw":model.draw_pile.duplicate(true),"discard":model.discard_pile.duplicate(true),"exhaust":model.exhaust_pile.duplicate(true),"energy":model.energy,"turn":model.turn}
		var key=JSON.stringify(state)
		if seen.has(key) and cycle.is_empty():cycle={"period":step+1-int(seen[key]),"first":seen[key],"repeat":step+1}
		else:seen[key]=step+1
		trace.append({"id":card.id,"uid":card.uid,"cost":cost,"energy":model.energy,"strength":model.strength["0202101"],"block":model.block,"damage":model.stats.damage_dealt,"exhaust_count":model.exhaust_pile.size()})
		if zero_streak>=100 and not cycle.is_empty():break
	var report={"profile":profile,"ids":ids,"upgraded":upgraded,"trace":trace,"cycle":cycle,"zero_streak":zero_streak,"exhaust_count":model.exhaust_pile.size(),"damage":model.stats.damage_dealt,"controlled_fixture":true}
	loops.append(report)
	var label=profile+" "+str(ids)+" upgraded="+str(upgraded)
	if profile=="v052":
		check(label+" stops original cycle",cycle.is_empty() and trace.size()<30)
		check(label+" both copies exhausted",model.exhaust_pile.filter(func(card):return card.id in ids).size()==2)
	else:check(label+" frozen old period2 remains",cycle.get("period",0)==2 and zero_streak==100)
func card_effects():
	for id in ["0102201","0104203"]:
		for upgraded in [false,true]:
			var model=fresh()
			model.hand=[model.make_card({"id":id,"upgraded":upgraded})]
			model.draw_pile=[model.make_card("0100201")]
			model.discard_pile=[]
			model.exhaust_pile=[]
			var uid=model.hand[0].uid
			var before_strength=model.strength["0202101"]
			var before_block=model.block
			check(id+" play "+str(upgraded),model.play_card(0,0))
			check(id+" completes before exhaust "+str(upgraded),model.hand.size()>=1 and model.exhaust_pile.size()==1 and model.exhaust_pile[0].uid==uid)
			if id=="0102201":check(id+" draw flat passive retained "+str(upgraded),model._flat.size()==1 and int(model._flat[0].amount)==(3 if upgraded else 2) and model.strength["0202101"]==before_strength+1)
			else:check(id+" block amount retained "+str(upgraded),model.block-before_block==(6 if upgraded else 3))
			var restored=Combat.new()
			check(id+" exhausted snapshot restore "+str(upgraded),restored.restore_state(content,JSON.parse_string(JSON.stringify(model.save_state()))))
			check(id+" exhausted snapshot identity "+str(upgraded),restored.content_rules_profile=="v052" and restored.exhaust_pile==model.exhaust_pile)
			# These engine operations have no access to the exhaust pile. This is a boundary fixture,
			# not a claim that the shipped card pool contains a recover/copy card.
			restored._execute_operations([{"op":"recover","amount":10},{"op":"search","amount":10}],{"source":"card","owner_ids":[]},"card","qa_exhaust_access")
			check(id+" recover/search cannot touch exhaust "+str(upgraded),restored.exhaust_pile==model.exhaust_pile and not restored.hand.any(func(card):return card.uid==uid))
			restored._execute_operations([{"op":"generate","card_id":id,"amount":2}],{"source":"card","owner_ids":[]},"card","qa_finite_new_copies")
			var played=0
			for attempt in range(4):
				var chosen=index_of(restored,id)
				if chosen<0:break
				if restored.play_card(chosen,0):played+=1
			check(id+" finite generated copies exhaust independently "+str(upgraded),played==2 and restored.exhaust_pile.size()==3)
func profiles():
	var current=fresh("v052")
	check("explicit frozen v052 content keeps v05 mechanics",current.content_rules_profile=="v052" and current.mechanics_profile=="v05")
	for profile in ["legacy_v04","v05","v052"]:
		var model=fresh(profile)
		for category in ["cards","characters","bonds"]:
			var definitions={"cards":model.card_defs,"characters":model.character_defs,"bonds":model.bond_defs}[category]
			for entry in content[category]:
				var expected=entry.get("legacy_definition",entry) if profile=="legacy_v04" else entry.get("v05_definition",entry) if profile=="v05" else entry.get("v052_definition",entry)
				check(profile+" definition "+entry.id,definitions[entry.id]==expected)
		var state=model.save_state()
		var restored=Combat.new()
		check(profile+" explicit save restore",restored.restore_state(content,JSON.parse_string(JSON.stringify(state))) and restored.content_rules_profile==profile)
		if profile!="v052":
			state.erase("content_rules_profile")
			if profile=="legacy_v04":state.erase("mechanics_profile")
			check(profile+" missing new field stays old",restored.restore_state(content,state) and restored.content_rules_profile==profile and not exhausted(restored.get_card("0102201")))
	var invalid=current.save_state()
	invalid.content_rules_profile="unknown_future"
	check("invalid content profile rejected",not Combat.new().restore_state(content,invalid))
	invalid.content_rules_profile=52
	check("nonstring content profile rejected",not Combat.new().restore_state(content,invalid))
	var actual=JSON.parse_string(FileAccess.get_file_as_string("res://builds/qa/revision05/zero_cost_audit/reachable_pck_result.json"))
	var old=actual.get("entry_battle",{})
	check("actual original PCK v05 snapshot lacks new profile",old.get("mechanics_profile","")=="v05" and not old.has("content_rules_profile"))
	var restored=Combat.new()
	check("actual PCK old battle restores frozen v05",restored.restore_state(content,old) and restored.content_rules_profile=="v05" and not exhausted(restored.get_card("0102201")) and not exhausted(restored.get_card({"id":"0104203","upgraded":true})))
	for field in ["party","hand","draw_pile","discard_pile","exhaust_pile","power_pile","energy","_used","_flat","_scheduled","mechanics_options"]:
		check("actual old snapshot preserves "+field,restored.get(field)==restored._normalize_json_value(old[field]))
	var directory=DirAccess.open("res://builds/qa/revision04/checkpoints")
	var found=false
	if directory:
		for file in directory.get_files():
			if not file.ends_with(".json"):continue
			var run=JSON.parse_string(FileAccess.get_file_as_string("res://builds/qa/revision04/checkpoints/"+file))
			var state=run.get("battle_snapshot",{})
			if state.is_empty():continue
			var legacy=Combat.new()
			check("actual v04 snapshot restore",legacy.restore_state(content,state) and legacy.content_rules_profile=="legacy_v04" and legacy.mechanics_profile=="legacy_v04")
			check("actual v04 snapshot definition",legacy.card_defs["0100206"]==content.cards.filter(func(c):return c.id=="0100206")[0].legacy_definition)
			found=true
			break
	check("actual v04 checkpoint fixture available",found)
func all_zero_variants():
	var model=fresh()
	for entry in content.cards:
		for upgraded in [false,true]:
			var card=model.get_card({"id":entry.id,"upgraded":upgraded})
			if card.cost!=0:continue
			var probe=fresh()
			probe.hand=[probe.make_card({"id":entry.id,"upgraded":upgraded}),probe.make_card("0100201"),probe.make_card("0100201"),probe.make_card("0100201")]
			probe.draw_pile=[]
			for i in range(8):probe.draw_pile.append(probe.make_card("0100201"))
			var uid=probe.hand[0].uid
			var did_play=probe.play_card(0,0)
			check("actual zero variant plays "+entry.id+" "+str(upgraded),did_play and probe.pending_choice.is_empty())
			check("actual zero variant exhaustion agrees "+entry.id+" "+str(upgraded),probe.exhaust_pile.any(func(c):return c.uid==uid)==exhausted(card))
			zero_cards.append({"id":entry.id,"upgraded":upgraded,"cost":card.cost,"operations":card.operations,"exhausts":exhausted(card)})
			if entry.id not in ["0102201","0104203"]:
				var old=fresh("v05").get_card({"id":entry.id,"upgraded":upgraded})
				check("unaffected zero variant frozen equality "+entry.id+" "+str(upgraded),card.operations==old.operations and card.cost==old.cost)
func _run():
	content=JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	profiles()
	card_effects()
	for ids in [["0102201","0102201"],["0104203","0104203"],["0102201","0104203"]]:
		for upgraded in [false,true]:
			loop_case("v05",ids,upgraded)
			loop_case("v052",ids,upgraded)
	all_zero_variants()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds/qa/revision054"))
	var file=FileAccess.open(OUT,FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"loop_comparisons":loops,"zero_variants":zero_cards,"model_sha256":FileAccess.get_sha256("res://scripts/combat/combat_model.gd"),"content_sha256":FileAccess.get_sha256("res://data/generated/content.json")}))
	file.close()
	print("COMBAT_REVISION052 "+JSON.stringify({"passed":checks.size()-failures.size(),"total":checks.size(),"failures":failures,"zero_variants":zero_cards.size()}))
	quit(0 if failures.is_empty() else 1)
