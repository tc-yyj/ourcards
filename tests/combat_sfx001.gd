extends SceneTree
const Combat=preload("res://scripts/combat/combat_model.gd")
var content={}
var checks=[]
var failures=[]
var fixtures=[]
func _initialize():call_deferred("_run")
func check(label,value):
	checks.append({"name":label,"passed":bool(value)})
	if not value:failures.append(label)
func fresh(roles=["0203101"],relics=[],count=1):
	var model=Combat.new()
	var encounter=[]
	for i in range(count):encounter.append({"id":"0501101","max_hp":1000,"mechanics_profile":"v05","content_rules_profile":"v052","balance_profile":"v04"})
	model.setup(content,roles,["0100101","0100201","0100101","0100201","0100201","0100101"],82,90,1,relics,[],531,[],encounter,0)
	model.interactive_choices=false
	for enemy in model.enemies:
		enemy.actions=[{"name":"受控10伤","op":"attack","amount":10,"hits":1}]
		enemy.action_index=0
		model._set_intent(enemy)
	return model
func events(model,after=0,kind=""):
	return model.presentation_events.filter(func(event):return event.seq>after and (kind=="" or event.kind==kind))
func put(model,ids):
	model.hand=[]
	for id in ids:model.hand.append(model.make_card(id))
func card(model,id):
	for i in range(model.hand.size()):
		if model.hand[i].id==id:return i
	return -1
func fixture(name,model,after):fixtures.append({"name":name,"events":events(model,after),"hp":model.hp,"energy":model.energy})
func _run():
	content=JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var model=fresh()
	check("setup starts epoch1 with actual opening draw",model.presentation_epoch==1 and events(model,0,"draw").size()==1 and events(model,0,"draw")[0].amount==5)
	check("energy reset is not successful gain",events(model,0,"energy_gain").is_empty())
	var before=model.save_state()
	var seq=model.presentation_seq
	model._presentation_event("probe",{"source":"qa"},{"amount":1})
	check("presentation emission leaves complete saved state and RNG unchanged",model.save_state()==before)
	check("presentation fields excluded from saved fields",not model._saved_fields().any(func(field):return str(field).begins_with("presentation")) and not before.has("presentation_events"))
	model=fresh()
	put(model,["0103101"])
	seq=model.presentation_seq
	check("Soyo card genuinely accepted",model.play_card(0,0))
	model.end_turn()
	var heal=events(model,seq,"heal")
	var hurt=events(model,seq,"player_hit")
	check("82 heal4 then hurt10 gives76",model.hp==76 and heal.size()==1 and heal[0].amount==4 and hurt.size()==1 and hurt[0].amount==10 and hurt[0].hp_loss==10)
	check("heal and hurt are separate ordered events",heal[0].seq<hurt[0].seq and heal[0].source.begins_with("character:") and hurt[0].enemy_index==0 and hurt[0].target_index==-1)
	check("accepted turn end once",events(model,seq,"turn_end").size()==1)
	fixture("same phase heal4 then hurt10",model,seq)
	model=fresh(["0203101","0202101"])
	put(model,["0103201"])
	seq=model.presentation_seq
	check("pay1 gain2 real card accepted",model.play_card(0,0))
	var gains=events(model,seq,"energy_gain")
	check("pay1 gain2 emits positive2 rather than net1",model.energy==4 and gains.size()==1 and gains[0].amount==2 and gains[0].source=="card:0103201")
	check("accepted card schema once",events(model,seq,"card_play").size()==1 and events(model,seq,"card_play")[0].cost==1 and events(model,seq,"card_play")[0].card_id=="0103201")
	fixture("pay1 gain2",model,seq)
	seq=model.presentation_seq
	model._heal(100,{"source":"record","record":{"id":"0703105"}})
	var successful=events(model,seq,"heal")
	check("overheal reports actual and overflow",successful.size()==1 and successful[0].amount==6 and successful[0].attempted==100 and successful[0].overflow==94 and successful[0].source=="record:0703105")
	seq=model.presentation_seq
	model._heal(4,{"source":"record"})
	check("full health has no successful heal event",events(model,seq).is_empty())
	for shield in [10,3]:
		model=fresh()
		model.block=shield
		seq=model.presentation_seq
		model._enemy_attack(model.enemies[0],{"name":"受控6伤","amount":6,"hits":1})
		var hits=events(model,seq,"player_hit")
		check("player full/partial absorption "+str(shield),hits.size()==1 and hits[0].amount==6 and hits[0].absorbed==mini(shield,6) and hits[0].hp_loss==maxi(0,6-shield))
		check("no duplicate absorbed event "+str(shield),events(model,seq,"block_absorb").is_empty() and events(model,seq,"block_absorbed").is_empty())
	model=fresh(["0203101"],[],2)
	model.enemies[0].block=4
	model.enemies[1].block=10
	seq=model.presentation_seq
	model._execute_operations([{"op":"damage","amount":6,"hits":2,"target":"all_enemies","fixed":true}],{"source":"record","record":{"id":"0703108"},"target":0,"owner_ids":[],"damage_segments":0},"record","qa_multi")
	var hits=events(model,seq,"enemy_hit")
	check("two targets two hits yield four exact events",hits.size()==4 and hits.map(func(e):return e.target_index)==[0,0,1,1] and hits.map(func(e):return e.segment)==[0,1,0,1])
	check("target-specific actual absorption and HP loss",hits.map(func(e):return e.absorbed)==[4,0,6,4] and hits.map(func(e):return e.hp_loss)==[2,6,0,2])
	check("record hit has explicit structured origin",hits.all(func(e):return e.source=="record:0703108" and e.source_kind=="record"))
	fixture("dual target multi hit",model,seq)
	seq=model.presentation_seq
	model._cat_attack({"amount":2},{"source":"bond","target":1})
	model._deal_enemy_damage(0,3,"反击",{"source":"counter","target":0})
	check("cat and counter unified enemy hit outlet",events(model,seq,"enemy_hit").map(func(e):return e.source)==["cat","counter"])
	model=fresh(["0203101","0205101","0204101"],["0401103"])
	seq=model.presentation_seq
	model._execute_operations([{"op":"block","amount":2},{"op":"block","amount":4}],{"source":"card","card":{"id":"qa_block"},"owner_ids":[]},"card","qa_block")
	var blocks=events(model,seq,"block_gain")
	check("coalesced block plus pot emits once",blocks.size()==1 and blocks[0].amount==8 and blocks[0].base==6 and blocks[0].bonus==2 and model.counter_count==1)
	fixture("merged block and relic modifier",model,seq)
	model=fresh(["0202101","0203101"])
	seq=model.presentation_seq
	var ctx={"source":"card","target":0,"owner_ids":[],"bond_ids":[]}
	model._activate_bond("0305101",ctx)
	model._activate_bond("0305101",ctx)
	check("same resolution bond emitted once",events(model,seq,"bond").size()==1 and events(model,seq,"bond")[0].bond_id=="0305101")
	var count_before=model.presentation_seq
	model.get_status_summary()
	model.get_resource_accounting()
	check("status refresh emits no bond or sound event",model.presentation_seq==count_before)
	model=fresh()
	model.draw_pile=[model.make_card("0100201"),model.make_card("0100201")]
	model.discard_pile=[]
	seq=model.presentation_seq
	model._draw(5,"record",{"source":"record","record":{"id":"qa_draw"}})
	check("batch draw records actual2 requested5",events(model,seq,"draw").size()==1 and events(model,seq,"draw")[0].amount==2 and events(model,seq,"draw")[0].requested==5)
	model=fresh()
	seq=model.presentation_seq
	model._execute_operations([{"op":"energy","amount":2,"when":"next_turn_start"}],{"source":"card","card":{"id":"qa_delayed"}},"card","qa_delayed")
	check("scheduled energy not played on scheduling",events(model,seq,"energy_gain").is_empty())
	model.end_turn()
	check("scheduled energy emitted at real next turn gain",events(model,seq,"energy_gain").size()==1 and events(model,seq,"energy_gain")[0].amount==2 and events(model,seq,"energy_gain")[0].source=="card:qa_delayed" and events(model,seq,"energy_gain")[0].turn==2)
	fixture("scheduled energy",model,seq)
	model=fresh()
	model.interactive_choices=true
	put(model,["0100210","0100201"])
	seq=model.presentation_seq
	check("preflight choice is not card acceptance",not model.play_card(0) and not model.pending_choice.is_empty() and events(model,seq,"card_play").is_empty())
	model.cancel_choice()
	check("cancel preflight remains silent",model.pending_choice.is_empty() and events(model,seq).is_empty())
	model.play_card(0)
	check("preflight confirm accepts once",model.choose_cards([model.pending_choice.candidates[0].uid]) and events(model,seq,"card_play").size()==1)
	model=fresh()
	model.interactive_choices=true
	put(model,["0100206","0100201","0100201"])
	model.draw_pile=[model.make_card("0100201"),model.make_card("0100201")]
	seq=model.presentation_seq
	check("draw discard accepts and emits once before post draw choice",model.play_card(0) and not model.pending_choice.is_empty() and events(model,seq,"card_play").size()==1)
	var paused=model.save_state()
	var restored=Combat.new()
	check("paused real card snapshot restores without replay",restored.restore_state(content,paused) and restored.presentation_events.is_empty())
	var end_seq=model.presentation_seq
	model.end_turn()
	check("end turn rejected during choice is silent",model.presentation_seq==end_seq)
	model.cancel_choice()
	check("mandatory post draw cancel changes no events",not model.pending_choice.is_empty() and model.presentation_seq==end_seq)
	check("invalid post draw selection silent",not model.choose_cards([-999]) and model.presentation_seq==end_seq)
	var selected=[]
	for i in range(model.pending_choice.min):selected.append(model.pending_choice.candidates[i].uid)
	check("post draw continuation accepted without second card sound",model.choose_cards(selected) and events(model,seq,"card_play").size()==1)
	check("restored continuation also has no card replay",restored.choose_cards(selected) and events(restored,0,"card_play").is_empty())
	model=fresh()
	seq=model.presentation_seq
	check("invalid card request rejected silently",not model.play_card(-1) and model.presentation_seq==seq)
	model.energy=0
	put(model,["0100101"])
	check("unaffordable card rejected silently",not model.play_card(0) and model.presentation_seq==seq)
	model._resolving=true
	model.end_turn()
	check("resolving turn end rejected silently",model.presentation_seq==seq)
	model=fresh()
	seq=model.presentation_seq
	for i in range(610):model._apply({"op":"energy","amount":1},{"source":"qa_burst"})
	check("ledger remains bounded300 independent of event cursor",model.resource_ledger.size()==300 and model.presentation_seq==seq+610)
	check("presentation bounded512 with unique monotonic sequence",model.presentation_events.size()==512 and model.presentation_events.front().seq==model.presentation_seq-511 and model.presentation_events.back().seq==model.presentation_seq)
	var unique={}
	for e in model.presentation_events:unique[e.seq]=true
	check("all retained event sequences unique",unique.size()==512)
	var epoch=model.presentation_epoch
	seq=model.presentation_seq
	var saved=model.save_state()
	check("restore clears presentation and advances epoch",model.restore_state(content,saved) and model.presentation_events.is_empty() and model.presentation_epoch==epoch+1 and model.presentation_seq==seq)
	model._heal(1,{"source":"record"})
	check("post restore live gain gets new seq and epoch",model.presentation_events.size()==1 and model.presentation_events[0].seq==seq+1 and model.presentation_events[0].epoch==epoch+1)
	epoch=model.presentation_epoch
	seq=model.presentation_seq
	check("rejected restore does not clear live cursor",not model.restore_state(content,{"version":0}) and model.presentation_epoch==epoch and model.presentation_seq==seq and model.presentation_events.size()==1)
	model.setup(content,["0203101"],["0100201"],82,90,1,[],[],3,[],[{"id":"0501101","mechanics_profile":"v05","content_rules_profile":"v052"}],0)
	check("reused model setup advances epoch without resetting seq",model.presentation_epoch==epoch+1 and model.presentation_seq>seq and model.presentation_events.all(func(e):return e.epoch==model.presentation_epoch and e.seq>seq))
	seq=model.presentation_seq
	model._deal_enemy_damage(0,100000,"终结",{"source":"qa"})
	model._check_result()
	check("battle win once after real terminal hit",events(model,seq,"battle_win").size()==1 and events(model,seq,"enemy_hit").size()==1)
	model=fresh()
	model.hp=2
	seq=model.presentation_seq
	model._enemy_attack(model.enemies[0],{"amount":10,"hits":2})
	model._check_result()
	check("lethal first segment emits actual loss then defeat once",events(model,seq,"player_hit").size()==1 and events(model,seq,"player_hit")[0].hp_loss==2 and events(model,seq,"battle_lose").size()==1)
	var output="res://builds/qa/sfx001/combat_events.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds/qa/sfx001"))
	var file=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"fixtures":fixtures,"model_sha256":FileAccess.get_sha256("res://scripts/combat/combat_model.gd")}));file.close()
	print("COMBAT_SFX001 "+JSON.stringify({"passed":checks.size()-failures.size(),"total":checks.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
