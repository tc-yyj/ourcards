extends SceneTree
const Combat=preload("res://scripts/combat/combat_model.gd")
var content={}
var checks=[]
var failures=[]
var observations=[]

func _initialize():call_deferred("_run")
func check(name,passed):
	checks.append({"name":name,"passed":bool(passed)})
	if not passed:failures.append(name)
func make_model(party=["0203101","0205101","0204101"],options={},profile="v05",relics=[],enemy_count=3):
	var model=Combat.new()
	var encounter=[]
	for i in range(enemy_count):encounter.append({"id":"0501101","max_hp":1000,"balance_profile":"v04","mechanics_profile":profile,"content_rules_profile":"v052" if profile=="v05" else "legacy_v04","mechanics_options":options})
	model.setup(content,party,["0100101","0100201","0100101","0100201","0100101","0100201"],50,90,1,relics,[],5005,[],encounter,1)
	model.interactive_choices=false
	for enemy in model.enemies:
		enemy.actions=[{"name":"测试攻击","op":"attack","amount":1,"hits":1}]
		enemy.action_index=0
		model._set_intent(enemy)
	return model
func metric(model,kind,field="amount"):return int(model.resource_metrics.get(kind,{}).get(field,0))
func execute_block(model,amounts,kind="card",ident="test"):
	var operations=[]
	for amount in amounts:operations.append({"op":"block","amount":amount})
	model._execute_operations(operations,{"source":kind,"energy_origin":ident},kind,ident)
func roundtrip(model):
	var other=Combat.new()
	check("snapshot restore "+str(checks.size()),other.restore_state(content,JSON.parse_string(JSON.stringify(model.save_state()))))
	return other
func _run():
	content=JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for amounts in [[6],[2,4]]:
		var model=make_model()
		execute_block(model,amounts)
		check("same-scope block one event "+str(amounts),model.block==6 and model.counter_count==1 and metric(model,"block_events")==1)
		var before=int(model.enemies[0].hp)
		model.end_turn()
		check("counter/cat/heal chain once "+str(amounts),metric(model,"counters")==1 and metric(model,"cat_attacks")==1 and metric(model,"healing","effective")==1 and before-int(model.enemies[0].hp)==5)
	var pot=make_model(["0203101","0205101","0204101"],{},"v05",["0401103"])
	execute_block(pot,[2,4])
	check("pot modifies parent block event rather than new counter",pot.block==8 and pot.counter_count==1 and metric(pot,"block_events")==1 and metric(pot,"block_events","bonus")==2)
	execute_block(pot,[5],"card","second_card")
	check("different card remains independent; pot once per turn",pot.block==13 and pot.counter_count==2 and metric(pot,"block_events")==2)
	var old=make_model(["0203101","0205101","0204101"],{},"legacy_v04",["0401103"])
	execute_block(old,[6])
	check("legacy pot retains frozen two counter behavior",old.block==8 and old.counter_count==2)
	var disabled=make_model(["0203101","0205101","0204101"],{"block_resolution":false},"v05",["0401103"])
	execute_block(disabled,[6])
	check("block experiment can disable correction alone",disabled.counter_count==2)
	var bond=make_model()
	bond._activate_bond("0309101",{"source":"card","owner_ids":["0203101"],"bond_ids":[]})
	check("actual Soyo/Taki 2+4 is one bond event",bond.block==6 and bond.counter_count==1 and metric(bond,"block_events")==1)
	var nested=make_model()
	nested._execute_operations([{"op":"block","amount":5},{"op":"bond","bond_id":"0309101"}],{"source":"card","owner_ids":["0203101"],"bond_ids":[]},"card","nested")
	check("card body and activated bond retain separate sources",nested.block==11 and nested.counter_count==2 and metric(nested,"block_events")==2)
	var power=make_model()
	power._install_triggers([{"event":"bond","operations":[{"op":"block","amount":1},{"op":"block","amount":2}]}],"power:separate:1","power")
	power._activate_bond("0309101",{"source":"card","bond_ids":[]})
	check("independent power remains separate and internally coalesced",power.block==9 and power.counter_count==2 and metric(power,"block_events")==2)
	var ordering=make_model(["0205101"],{},"v05",["0401103"],1)
	var before=int(ordering.enemies[0].hp)
	ordering._execute_operations([{"op":"block","amount":2},{"op":"damage","amount":0,"value_from":"block","target":"enemy"},{"op":"block","amount":4}],{"source":"card","target":0,"owner_ids":[],"damage_segments":0},"card","ordering")
	check("block numeric timing and pot increment precede interleaved damage",before-int(ordering.enemies[0].hp)==4 and ordering.block==8 and ordering.counter_count==1)
	var record=make_model(["0205101"],{},"v05",["0401103"],1)
	execute_block(record,[5],"record","record:guard")
	check("record block preserves no cardpassive boundary",record.block==5 and record.counter_count==0)
	var recursion=make_model(["0205101"])
	recursion._install_triggers([{"event":"probe","no_recursive":true,"operations":[{"op":"heal","amount":1}]}],"power:probe:1","power")
	recursion._event("probe",{"_blocked_sources":["power:probe:1:0"]})
	check("no_recursive inherited source suppresses later re-entry",recursion.hp==50)
	recursion._event("probe",{})
	check("unrelated independent trigger still runs",recursion.hp==51)
	for active in [false,true]:
		var soyo=make_model(["0203101"])
		if active:soyo._turn_owner_cards["0203101"]=1
		soyo._event("player_turn_end",{})
		soyo._event("player_turn_end",{})
		check("solo Soyo active condition and once "+str(active),soyo.hp==(54 if active else 50))
	var formal=make_model(["0203101","0202101","0205101"])
	formal._activate_bond("0307101",{"source":"card","bond_ids":[]})
	formal._event("player_turn_end",{})
	check("any fully formal pair qualifies Soyo",formal.hp==54)
	var trial=make_model(["0203101"])
	trial.trial_owner_ids=["0202101"]
	trial._activate_bond("0305101",{"source":"card","bond_ids":[]})
	trial._event("player_turn_end",{})
	check("trial pair does not qualify formal-bond healing",trial.hp==50 and not trial._turn_formal_bond_activated)
	var borrowed=make_model(["0202101"])
	borrowed.trial_owner_ids=["0203101"]
	borrowed._turn_owner_cards["0203101"]=1
	borrowed._event("player_turn_end",{})
	check("borrow-only Soyo has no formal passive",borrowed.hp==50)
	var colorless=make_model(["0203101"])
	colorless._turn_cards=1
	colorless._event("player_turn_end",{})
	check("only neutral cards cannot qualify Soyo healing",colorless.hp==50)
	var overflow=make_model(["0203101"])
	overflow.hp=89
	overflow._turn_owner_cards["0203101"]=1
	overflow._event("player_turn_end",{})
	check("healing effective and overflow tracked separately",overflow.hp==90 and metric(overflow,"healing","attempted")==4 and metric(overflow,"healing","effective")==1 and metric(overflow,"healing","overflow")==3)
	var consumed_heal=overflow.get_status_summary().filter(func(row):return row.id=="soyo_end_heal")[0]
	check("consumed end-turn healing status has zero remaining charges",consumed_heal.charges_remaining==0 and not consumed_heal.active and consumed_heal.name=="素世 · 回合末治疗已结算")
	var no_condition=make_model(["0203101"],{"soyo_active_heal":false})
	no_condition._event("player_turn_end",{})
	check("Soyo candidate can disable condition without other changes",no_condition.hp==54)
	for energy_limit in [1,3]:
		var energy=make_model(["0202101","0203101"],{"anon_soyo_energy_limit":energy_limit})
		energy.upgraded_roles=energy.party.duplicate()
		var initial=int(energy.energy)
		for i in range(4):energy._activate_bond("0305101",{"source":"card","bond_ids":[]})
		check("energy budget independent from upgraded draw "+str(energy_limit),energy.energy==initial+energy_limit and int(energy._used.get("bond_resource:0305101:draw:turn:1",0))==2)
		var loaded=roundtrip(energy)
		loaded._activate_bond("0305101",{"source":"card","bond_ids":[]})
		check("saved budget cannot reset by reload "+str(energy_limit),loaded.energy==energy.energy and loaded.mechanics_options.anon_soyo_energy_limit==energy_limit)
		loaded.end_turn()
		initial=loaded.energy
		loaded._activate_bond("0305101",{"source":"card","bond_ids":[]})
		check("new turn independently resets budget "+str(energy_limit),loaded.energy==initial+1)
	var shared=make_model(["0202101","0203101"])
	shared._activate_bond("0305101",{"source":"card","bond_ids":[]})
	var shared_energy=shared.energy
	shared.last_owner_ids=["0202101"]
	var previous_hand=shared.hand.size()
	shared._resolve_links({"owner_ids":["0203101"],"dual":false},{"source":"card","owner_ids":["0203101"],"bond_ids":[]})
	check("direct activation and auto alternation share energy budget but Ha still generates",shared.energy==shared_energy and shared.hand.size()==previous_hand+1)
	var taki=make_model(["0202101","0205101"],{},"v05",[],2)
	taki.strength["0202101"]=3
	taki.counter_count=2
	taki._counter_charges=[3,3]
	taki.block=100
	check("scheduled strength not immediate",taki.strength["0202101"]==3 and taki._scheduled.is_empty())
	taki.end_turn()
	check("first of multiple counters queues and applies only one next-turn strength",taki.turn==2 and taki.strength["0202101"]==4 and taki._turn_strength["0202101"]==1)
	taki=roundtrip(taki)
	taki.end_turn()
	check("next expiry removes temporary amount and retains persistent strength",taki.strength["0202101"]==3)
	var trial_taki=make_model(["0202101"])
	trial_taki.trial_owner_ids=["0205101"]
	trial_taki._event("counter",{"source":"counter"})
	check("borrowed Taki does not install Anon/Taki team passive",trial_taki._scheduled.is_empty())
	var cases=[{"h":1,"s":1.0,"expected":[15]},{"h":2,"s":1.0,"expected":[11,10]},{"h":3,"s":1.0,"expected":[9,9,9]},{"h":2,"s":0.6,"expected":[7,6]},{"h":2,"s":0.45,"expected":[5,4]}]
	for case in cases:
		var vector=make_model(["0202101"],{},"v05",[],1)
		vector.progress=21
		vector.turn=1
		vector.enemies[0].attack_share=case.s
		var action={"op":"attack","amount":6,"hits":case.h}
		check("action integer budget "+str(case),vector._enemy_attack_vector(vector.enemies[0],action)==case.expected)
		vector.enemies[0].actions=[action]
		vector._set_intent(vector.enemies[0])
		var hp_before=vector.hp
		vector._enemy_attack(vector.enemies[0],vector.enemies[0].intent)
		check("intent exact vector agrees with applied total "+str(case),hp_before-vector.hp==case.expected.reduce(func(a,b):return int(a)+int(b),0) and vector.enemies[0].intent.damage_vector==case.expected)
	var pressure=make_model(["0202101"],{},"v05",[],1)
	pressure.progress=21
	pressure.turn=6
	check("action total includes once-per-action pressure",pressure._enemy_attack_vector(pressure.enemies[0],{"op":"attack","amount":6,"hits":2})==[14,13])
	var legacy_action=make_model(["0202101"],{"action_budget":false},"v05",[],1)
	legacy_action.progress=21
	check("action budget can independently retain v04 integer rounding",legacy_action._enemy_attack_vector(legacy_action.enemies[0],{"op":"attack","amount":6,"hits":2})==[11,11])
	var weakening=make_model(["0205101"],{},"v05",[],1)
	weakening.progress=21
	weakening.enemies[0].weaken=3
	weakening.counter_count=2
	weakening._counter_charges=[3,3]
	weakening.block=5
	weakening._enemy_attack(weakening.enemies[0],{"op":"attack","amount":6,"hits":2})
	check("post-allocation weaken first then per-segment block and one counter",weakening.hp==37 and weakening.counter_count==1 and metric(weakening,"enemy_hits","damage")==18)
	var weak_intent=make_model(["0202101"],{},"v05",[],1)
	weak_intent.progress=21
	weak_intent.enemies[0].actions=[{"op":"attack","amount":6,"hits":2}]
	weak_intent._apply({"op":"weaken","amount":3},{"source":"card","target":0})
	check("applying weaken refreshes true intent once",weak_intent.enemies[0].intent.damage_vector==[8,10])
	var choice=make_model(["0205101"],{},"v05",["0401103"],1)
	choice.interactive_choices=true
	choice._install_triggers([{"event":"probe_choice","operations":[{"op":"block","amount":2},{"op":"discard","amount":1},{"op":"block","amount":4}]}],"power:choice:1","power")
	choice._event("probe_choice",{})
	check("trigger choice suspends before block resolution starts",not choice.pending_choice.is_empty() and choice.block==0)
	choice=roundtrip(choice)
	var chosen_uid=choice.pending_choice.candidates[0].uid
	check("trigger choice resumes one coalesced block event after JSON restore",choice.choose_cards([chosen_uid]) and choice.block==8 and choice.counter_count==1 and metric(choice,"block_events")==1)
	check("repeated choice confirmation cannot duplicate effects",not choice.choose_cards([chosen_uid]) and choice.block==8 and choice.counter_count==1)
	var special=content.duplicate(true)
	for card in special.cards:
		if str(card.id)=="0100101":
			card.legacy_definition=card.duplicate(true)
			card.description="v05-new"
			card.operations[0].amount=99
	var selection=Combat.new()
	selection.setup(special,["0202101"],["0100101"],50,90,1,[],[],5,[],[{"id":"0501101","mechanics_profile":"v05"}])
	check("v05 definitions use current values",int(selection.get_card("0100101").operations[0].amount)==99)
	var selection_state=selection.save_state()
	selection_state.mechanics_profile="legacy_v04"
	selection_state.content_rules_profile="legacy_v04"
	check("restore selects legacy definitions before indexing",selection.restore_state(special,selection_state) and int(selection.get_card("0100101").operations[0].amount)==6)
	var filter_card={"id":"test_filter","name":"实际抽后弃牌","type":"skill","owner_ids":["0202101"],"cost":0,"operations":[{"op":"block","amount":2},{"op":"draw_discard","draw":2,"amount":2},{"op":"block","amount":4},{"op":"exhaust"}],"description":"test"}
	var filtered=make_model(["0202101","0205101"],{},"v05",["0401103"],1)
	filtered.content=filtered.content.duplicate(true)
	filtered.content.cards.append(filter_card)
	filtered.card_defs.test_filter=filter_card
	filtered.hand=[filtered.make_card("test_filter")]
	filtered.discard_pile.clear()
	filtered.draw_pile=[filtered.make_card("0100101"),filtered.make_card("0100201"),filtered.make_card("0100101")]
	filtered.interactive_choices=true
	check("draw_discard plays and pauses after actual draw",filtered.play_card(0) and filtered.hand.size()==2 and filtered.pending_choice.kind=="discard_after_draw" and filtered.block==4 and filtered.counter_count==0)
	check("draw_discard defers role passive until completion",int(filtered.strength["0202101"])==0 and filtered.stats.cards_played==1)
	var draws_before=metric(filtered,"draw")
	filtered.cancel_choice()
	check("draw_discard cannot cancel or repeat free draw",not filtered.pending_choice.is_empty() and metric(filtered,"draw")==draws_before and not filtered.play_card(0))
	var filtered_content=filtered.content
	var loaded_filter=Combat.new()
	check("draw_discard pending resolution saves and restores",loaded_filter.restore_state(filtered_content,JSON.parse_string(JSON.stringify(filtered.save_state()))))
	var filter_picks=[]
	for card in loaded_filter.pending_choice.candidates:filter_picks.append(card.uid)
	check("draw_discard confirmation finishes original card only once",loaded_filter.choose_cards(filter_picks) and loaded_filter.hand.is_empty() and loaded_filter.block==8 and loaded_filter.counter_count==1 and loaded_filter.exhaust_pile.size()==1 and int(loaded_filter.strength["0202101"])==1 and loaded_filter.stats.cards_played==1 and loaded_filter._resolution_stack.is_empty())
	if not checks.back().passed:print("FILTER_STATE "+JSON.stringify({"hand":loaded_filter.hand,"block":loaded_filter.block,"counter":loaded_filter.counter_count,"exhaust":loaded_filter.exhaust_pile,"strength":loaded_filter.strength,"stats":loaded_filter.stats,"scopes":loaded_filter._resolution_stack,"pending":loaded_filter.pending_choice,"log":loaded_filter.log}))
	check("draw_discard repeated confirmation cannot redraw",not loaded_filter.choose_cards(filter_picks) and metric(loaded_filter,"draw")==draws_before)
	var short_draw=make_model(["0202101"],{},"v05",[],1)
	short_draw.card_defs.test_filter=filter_card
	short_draw.hand=[short_draw.make_card("test_filter")]
	short_draw.draw_pile=[short_draw.make_card("0100101")]
	short_draw.discard_pile.clear()
	short_draw.interactive_choices=true
	check("draw_discard clamps discard amount to actual hand",short_draw.play_card(0) and int(short_draw.pending_choice.max)==1 and int(short_draw.pending_choice.min)==1)
	check("short draw confirms without deadlock",short_draw.choose_cards([short_draw.hand[0].uid]) and short_draw.pending_choice.is_empty())
	for upgraded in [false,true]:
		var real_filter=make_model(["0202101"],{},"v05",[],1)
		real_filter.hand=[real_filter.make_card({"id":"0100206","upgraded":upgraded}),real_filter.make_card("0100101"),real_filter.make_card("0100201")]
		real_filter.draw_pile=[]
		real_filter.discard_pile=[]
		real_filter.interactive_choices=true
		check("real card uses post-draw discard "+str(upgraded),real_filter.play_card(0) and real_filter.pending_choice.kind=="discard_after_draw" and int(real_filter.pending_choice.max)==2)
		var picks=real_filter.pending_choice.candidates.map(func(card):return card.uid)
		check("real card no draw availability can end empty without deadlock "+str(upgraded),real_filter.choose_cards(picks) and real_filter.hand.is_empty() and real_filter.discard_pile.size()==3)
		var full_filter=make_model(["0202101"],{},"v05",[],1)
		full_filter.hand=[full_filter.make_card({"id":"0100206","upgraded":upgraded}),full_filter.make_card("0100101"),full_filter.make_card("0100201")]
		full_filter.discard_pile=[]
		full_filter.draw_pile=[]
		for i in range(3 if upgraded else 2):full_filter.draw_pile.append(full_filter.make_card("0100101"))
		full_filter.interactive_choices=true
		check("real card full draw is reflected in actual candidates "+str(upgraded),full_filter.play_card(0) and full_filter.hand.size()==(5 if upgraded else 4))
		picks=full_filter.pending_choice.candidates.slice(0,3 if upgraded else 2).map(func(card):return card.uid)
		check("full draw n discard n gives net minus one "+str(upgraded),full_filter.choose_cards(picks) and full_filter.hand.size()==2)
	var status=make_model(["0202101","0203101","0205101"],{},"v05",[],1)
	status.strength["0202101"]=2
	status._apply({"op":"strength","owner_id":"0202101","amount":1,"duration":"turn"},{"source":"card","energy_origin":"card:current_strength"})
	status._apply({"op":"strength","owner_id":"0202101","amount":1,"duration":"turn","when":"next_turn_start"},{"source":"bond","energy_origin":"bond:0307101"})
	status.counter_count=2
	status._counter_charges=[3,6]
	status.enemies[0].exposed=3
	status.enemies[0].weaken=3
	status.turn=6
	status._set_intent(status.enemies[0])
	status.upgraded_roles=status.party.duplicate()
	var structured=status.get_status_summary()
	check("status contract fields always separate scalar layer charges and duration",structured.all(func(row):return row.has("id") and row.has("owner_type") and row.has("owner_id") and row.has("value") and row.has("stacks") and row.has("charges_remaining") and row.has("turns_remaining") and row.has("expiry") and row.has("sources") and row.has("priority")))
	var counter_status=structured.filter(func(row):return row.id=="counter_charges")[0]
	check("counter status retains exact 3 and6 queue with2 charges",counter_status.counter_damage_queue==[3,6] and counter_status.charges_remaining==2 and counter_status.value==null)
	var exposed_status=structured.filter(func(row):return row.id=="exposed:0")[0]
	var weaken_status=structured.filter(func(row):return row.id=="weaken:0")[0]
	check("enemy layer count and reduction points use distinct units",exposed_status.stacks==3 and exposed_status.value==null and exposed_status.turns_remaining==null and weaken_status.value==3 and weaken_status.stacks==null and weaken_status.charges_remaining==1)
	var current_strength=structured.filter(func(row):return row.id=="strength:0202101")[0]
	var next_strength=structured.filter(func(row):return str(row.id).begins_with("scheduled:"))[0]
	check("current and next-turn temporary strength sources retain distinct expiry",current_strength.owner_type=="role" and current_strength.value==3 and current_strength.expiry=="mixed" and current_strength.sources.size()==2 and next_strength.owner_id=="0202101" and next_strength.activates_at=="next_player_turn_start" and next_strength.expiry=="after_next_enemy_phase")
	var energy_status=structured.filter(func(row):return row.id=="bond_budget:0305101:energy")[0]
	var draw_status=structured.filter(func(row):return row.id=="bond_budget:0305101:draw")[0]
	check("energy1 draw2 budgets are separate status rows",energy_status.limit==1 and energy_status.charges_remaining==1 and draw_status.limit==2 and draw_status.charges_remaining==2)
	var pressure_status=structured.filter(func(row):return row.id=="pressure:0")[0]
	check("pressure uses per-action damage budget without fake stacks",pressure_status.unit=="damage_per_action" and pressure_status.value==6 and pressure_status.stacks==null and pressure_status.turns_remaining==null)
	var status_clone=roundtrip(status)
	check("structured status fixture survives JSON restore exactly",status_clone.get_status_summary()==structured)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds/qa/revision054"))
	var status_file=FileAccess.open("res://builds/qa/revision054/compat_status_fixture.json",FileAccess.WRITE)
	status_file.store_string(JSON.stringify({"fixture":"legal state fixture: mixed strength, next strength, counter3/6, exposed3, weaken3, energy1/draw2","statuses":structured,"restored":status_clone.get_status_summary()},"\t"));status_file.close()
	var flags=roundtrip(pot)
	check("profile options metrics ledger and resolution fields persist",flags.mechanics_profile==pot.mechanics_profile and flags.mechanics_options==pot.mechanics_options and flags.resource_metrics==pot.resource_metrics and flags.resource_ledger==pot.resource_ledger and flags._resolution_serial==pot._resolution_serial)
	var old_state=old.save_state()
	for field in ["mechanics_profile","mechanics_options","resource_metrics","resource_ledger","_resolution_serial","_resolution_stack","_turn_formal_bond_activated"]:old_state.erase(field)
	check("old snapshot defaults to frozen mechanics on a previously v05 object",flags.restore_state(content,old_state) and flags.mechanics_profile=="legacy_v04" and flags.resource_metrics.is_empty())
	var report={"checks":checks,"count":checks.size(),"failures":failures,"model_sha256":FileAccess.get_sha256("res://scripts/combat/combat_model.gd")}
	var file=FileAccess.open("res://builds/qa/revision054/compat_combat_revision05.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"));file.close()
	print("COMBAT_REVISION05 "+JSON.stringify({"checks":checks.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
