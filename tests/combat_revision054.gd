extends SceneTree
const Combat=preload("res://scripts/combat/combat_model.gd")
var content={}
var checks=[]
var failures=[]
var observations=[]
func _initialize():call_deferred("_run")
func check(label,value):
	checks.append({"name":label,"passed":bool(value)})
	if not value:failures.append(label)
func fresh(profile="v054",roles=["0203101"],entry_hp=70,borrow=false,data={}):
	var model=Combat.new()
	var encounter={"id":"0501101","max_hp":1000,"mechanics_profile":"legacy_v04" if profile=="legacy_v04" else "v05","balance_profile":"v04"}
	if profile!="default":encounter.content_rules_profile=profile
	var deck=["0100101","0100201","0100101","0100201","0100201","0100101"]
	if borrow:deck.append({"id":"0104101","temporary":true})
	model.setup(data if not data.is_empty() else content,roles,deck,entry_hp,90,1,[],[],540,[],[encounter],0)
	model.interactive_choices=false
	for enemy in model.enemies:
		enemy.actions=[{"name":"受控观察","op":"block","amount":0}]
		enemy.action_index=0
		model._set_intent(enemy)
	return model
func put(model,ids):
	model.hand=[]
	for id in ids:model.hand.append(model.make_card(id))
func soyo_row(model):
	return model.get_status_summary().filter(func(row):return row.get("id","")=="soyo_end_heal" or row.get("name","")=="素世 · 回合末治疗")[0]
func passive_healing(model):return model.resource_metrics.get("healing",{}).get("sources",{}).get("character:0203101:0",{})
func activate_soyo(model):
	put(model,["0103101"])
	return model.play_card(0,0)
func tick_end(model):model._event("player_turn_end",{})
func report_case(name,model):
	observations.append({"name":name,"profile":model.content_rules_profile,"hp":model.hp,"value":model._soyo_end_heal_amount(),"row":soyo_row(model) if "0203101" in model.party else {},"passive_metrics":passive_healing(model),"presentation":model.presentation_events.duplicate(true)})
func _run():
	content=JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var model=fresh("default")
	check("new setup defaults v054 with v05 mechanics",model.content_rules_profile=="v054" and model.mechanics_profile=="v05")
	check("formal current content v054",content.rules.content_rules_profiles.current=="v054")
	for profile in ["legacy_v04","v05","v052","v054"]:
		model=fresh(profile)
		var expected=3 if profile=="v054" else 4
		check(profile+" selected healing definition",model._soyo_end_heal_amount()==expected)
		check(profile+" selected status value and text",soyo_row(model).value==expected and str(soyo_row(model).description).contains(str(expected)))
		var matches=true
		for category in ["cards","characters","bonds"]:
			var indexed={"cards":model.card_defs,"characters":model.character_defs,"bonds":model.bond_defs}[category]
			for entry in content[category]:
				var definition=entry
				if profile=="legacy_v04":definition=entry.legacy_definition
				elif profile=="v05":definition=entry.v05_definition
				elif profile=="v052":definition=entry.v052_definition
				if indexed[entry.id]!=definition:matches=false
		check(profile+" all card role bond definitions selected completely",matches)
		check(profile+" real Soyo card accepted",activate_soyo(model))
		var state=model.save_state()
		var restored=Combat.new()
		check(profile+" active in-flight state restore",restored.restore_state(content,JSON.parse_string(JSON.stringify(state))) and restored.content_rules_profile==profile and restored.presentation_events.is_empty())
		tick_end(restored)
		check(profile+" resumed in-flight passive keeps exact amount",restored.hp==70+expected and restored._soyo_end_heal_amount()==expected)
		if profile!="legacy_v04":
			check(profile+" passive attempts selected value",passive_healing(restored).attempted==expected and passive_healing(restored).effective==expected)
		if profile=="v05":
			state.erase("content_rules_profile")
			var migrated=Combat.new()
			check("missing content profile old v05 stays v05",migrated.restore_state(content,state) and migrated.content_rules_profile=="v05" and migrated._soyo_end_heal_amount()==4)
			check("old missing profile status remains4",soyo_row(migrated).value==4)
		if profile=="legacy_v04":
			state.erase("content_rules_profile");state.erase("mechanics_profile")
			var migrated=Combat.new()
			check("missing both profiles remains legacy4",migrated.restore_state(content,state) and migrated.content_rules_profile=="legacy_v04" and migrated._soyo_end_heal_amount()==4)
		report_case(profile+" restored active passive",restored)
	model=fresh()
	check("new active card accepted",activate_soyo(model))
	check("new active status ready3",soyo_row(model).active and soyo_row(model).value==3)
	model.end_turn()
	check("new actual end-turn heals3",model.hp==73 and passive_healing(model).attempted==3 and passive_healing(model).effective==3)
	for entry_hp in [89,90]:
		model=fresh("v054",["0203101"],entry_hp)
		activate_soyo(model)
		var before_seq=model.presentation_seq
		tick_end(model)
		var metric=passive_healing(model)
		check("shortage/overflow correct hp="+str(entry_hp),model.hp==90 and metric.attempted==3 and metric.effective==90-entry_hp and metric.overflow==3-(90-entry_hp))
		var heals=model.presentation_events.filter(func(event):return event.seq>before_seq and event.kind=="heal")
		check("SFX only effective healing hp="+str(entry_hp),(heals.size()==1 and heals[0].amount==1) if entry_hp==89 else heals.is_empty())
		tick_end(model)
		check("new passive max once per same turn hp="+str(entry_hp),passive_healing(model).attempted==3 and soyo_row(model).charges_remaining==0 and not soyo_row(model).active)
		report_case("overflow entry "+str(entry_hp),model)
	model=fresh()
	model.end_turn()
	check("empty turn no passive heal",model.hp==70 and passive_healing(model).is_empty())
	model=fresh()
	put(model,["0100201"])
	model.play_card(0)
	model.end_turn()
	check("neutral card alone not eligible",model.hp==70 and passive_healing(model).is_empty())
	model=fresh("v054",["0202101"],70,true)
	put(model,[{"id":"0103101","temporary":true}])
	model.play_card(0)
	model.end_turn()
	check("borrowed Soyo card without formal Soyo grants no passive",model.hp==70 and passive_healing(model).is_empty())
	model=fresh("v054",["0203101","0202101"],70,true)
	put(model,["0102101",{"id":"0104101","temporary":true}])
	model.play_card(0);model.play_card(0)
	check("borrowed bond actually triggered",model.stats.bonds>0 and not model._turn_formal_bond_activated)
	model.end_turn()
	check("borrowed-member bond does not qualify formal Soyo passive",model.hp==70 and passive_healing(model).is_empty())
	model=fresh("v054",["0203101","0202101","0204101"])
	put(model,["0102101","0104101"])
	model.play_card(0);model.play_card(0)
	check("formal other pair bond enables Soyo without Soyo card",model._turn_formal_bond_activated and not model._turn_owner_cards.has("0203101") and soyo_row(model).active)
	tick_end(model);tick_end(model)
	check("formal bond gives3 only once",model.hp==73 and passive_healing(model).attempted==3)
	report_case("formal other pair",model)
	var data=content.duplicate(true)
	for role in data.characters:
		if role.id=="0203101":role.triggers[0].operations[0].amount=11
	model=fresh("v054",["0203101"],70,false,data)
	check("label derives arbitrary selected trigger rather than3 or4",model._soyo_end_heal_amount()==11 and soyo_row(model).value==11 and str(soyo_row(model).description).contains("11"))
	model=fresh("v052",["0203101"],70,false,data)
	check("old definition unaffected by current candidate11",model._soyo_end_heal_amount()==4 and soyo_row(model).value==4)
	var old_run=JSON.parse_string(FileAccess.get_file_as_string("res://builds/qa/revision05_2/actual_controller/isolated/first_battle_0203101.json"))
	var old=old_run.battle_snapshot
	model=Combat.new()
	check("real frozen052 snapshot restore",old.content_rules_profile=="v052" and model.restore_state(content,old) and model.content_rules_profile=="v052" and model._soyo_end_heal_amount()==4)
	for field in ["hand","draw_pile","discard_pile","exhaust_pile","energy","_used","_triggers"]:
		check("real old snapshot preserves "+field,model.get(field)==model._normalize_json_value(old[field]))
	check("real old snapshot clears transient sound events",model.presentation_epoch==1 and model.presentation_events.is_empty() and not model.save_state().has("presentation_events"))
	model.hp=model.max_hp-10 # Controlled missing-health condition on a copy, never a real save write.
	activate_soyo(model)
	var before_hp=model.hp
	tick_end(model)
	check("real052 copied snapshot passive still4",model.hp==before_hp+4 and soyo_row(model).value==4)
	var epoch=model.presentation_epoch
	var seq=model.presentation_seq
	check("SFX epoch preserved across v052 restore",model.restore_state(content,model.save_state()) and model.presentation_epoch==epoch+1 and model.presentation_seq==seq and model.presentation_events.is_empty())
	model=fresh()
	var invalid=model.save_state();invalid.content_rules_profile="unknown054"
	check("unknown profile still rejected",not Combat.new().restore_state(content,invalid))
	check("v052 cantrips retain exhaust in v054",model.get_card("0102201").operations.any(func(op):return op.op=="exhaust") and model.get_card("0104203").operations.any(func(op):return op.op=="exhaust"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds/qa/revision054"))
	var file=FileAccess.open("res://builds/qa/revision054/combat_targeted.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"observations":observations,"model_sha256":FileAccess.get_sha256("res://scripts/combat/combat_model.gd"),"content_sha256":FileAccess.get_sha256("res://data/generated/content.json"),"scope":"targeted selected profile/status/heal compatibility only; no balance run batch"}));file.close()
	print("COMBAT_REVISION054 "+JSON.stringify({"passed":checks.size()-failures.size(),"total":checks.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
