extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
const Run = preload("res://scripts/run/run_controller.gd")
const Profiles = preload("res://scripts/content_profiles.gd")
var content
var checks := 0
var failures: Array = []

func check(ok, label):
	checks += 1
	if not ok:
		failures.append(label)
		print("CHECK_FAIL ",label)

func battle(party = ["0202101"], relics = []):
	var model = Combat.new()
	model.setup(content,party,["0100101","0100201"],40,80,1,relics,[],81108,[],[{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	model.hand.clear();model.draw_pile.clear();model.discard_pile.clear();model.exhaust_pile.clear();model.power_pile.clear()
	model.energy = 20
	return model

func settle_discard(model):
	if not model.pending_choice.is_empty():
		check(model.choose_cards([int(model.hand[0].uid)]),"committed discard resolves")

func _initialize():
	DirAccess.make_dir_recursive_absolute("res://builds/qa/collab_b002")
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for upgraded in [false,true]:
		var model = battle()
		model.hand = [model.make_card({"id":"0102202","upgraded":upgraded})]
		model.hp = 1
		check(not model.can_play(0),"London at 1HP cannot commit")
		model.hp = 2; model.block = 99
		for i in range(5): model.draw_pile.append(model.make_card("0100101"))
		var energy: int = model.energy
		check(model.play_card(0,0),"London at 2HP commits")
		check(model.hp == 1 and model.block == 99 and model.hand.size() == (4 if upgraded else 3) and model.energy == energy,"London payment bypasses shield and draws expected count before energy")
		check(not model.cancel_choice(),"committed London cannot cancel after draw")
		var restored = Combat.new()
		check(restored.restore_state(content, model.save_state()),"London pending continuation restores")
		settle_discard(restored)
		check(restored.hp == 1 and restored.energy == energy+1 and restored.exhaust_pile.size()==1 and restored.exhaust_pile[0].id=="0102202","restored London pays once, grants energy once, and exhausts original instance")
		check(not restored.choose_cards([]),"London continuation cannot resolve twice")
		model = battle()
		model.hand = [model.make_card({"id":"0102202","upgraded":upgraded}),model.make_card({"id":"0102202","upgraded":upgraded})]
		for i in range(8):model.draw_pile.append(model.make_card("0100101"))
		for copy in range(2):
			var index: int = -1
			for i in range(model.hand.size()):
				if model.hand[i].id=="0102202":index=i;break
			check(model.play_card(index,0),"each physical London copy plays")
			if not model.pending_choice.is_empty():
				var other: Array = model.hand.filter(func(card):return card.id!="0102202")
				check(model.choose_cards([int(other[0].uid)]),"discard a different card while retaining second London")
		check(model.exhaust_pile.size()==2,"both London copies exhaust")
		model.hand.clear(); model.draw_pile.clear(); model._draw(10)
		check(not model.hand.any(func(card):return card.id=="0102202"),"ordinary reshuffle cannot retrieve exhausted London")
	var model = battle(["0202101","0204101"],["0401101","0401107"])
	model.hand=[model.make_card("0102199"),model.make_card("0102101")]
	model.strength["0202101"]=3
	model._flat=[{"owner_id":"","amount":5}]
	model.enemies[0].exposed=3;model.enemies[0].vulnerable=2
	var cats: Array = model.night_state.cats.duplicate(true)
	var before_used: Dictionary = model._used.duplicate(true)
	var before_strength: int = model.strength["0202101"]
	var hp: int = model.enemies[0].hp
	var generic_cards: int = model.stats.cards_played
	var generic_attacks: int = model.stats.attacks
	check(model.damage_preview(0,0)==4,"Ha preview is 1 plus Anon strength despite flat/exposed/vulnerable")
	check(model.play_card(0,0) and hp-model.enemies[0].hp==4,"Ha actual damage matches preview")
	check(model.strength["0202101"]==before_strength and int(model._turn_owner_cards.get("0202101",0))==0 and model.char_stats["0202101"].cards==0 and model.char_stats["0202101"].attacks==0,"Ha cannot receive personal count or Anon personal growth")
	check(model.stats.cards_played==generic_cards+1 and model.stats.attacks==generic_attacks+1,"Ha retains generic card and attack counts")
	check(model._flat.size()==1 and model._used==before_used,"Ha does not claim flat or first-attack relic budgets")
	check(model.last_owner_ids.is_empty() and model.night_state.cats==cats,"Ha breaks personal chain and consumes no cat budget")
	check(model.exhaust_pile.size()==1 and model.exhaust_pile[0].id=="0102199","Ha exhausts")
	model.play_card(0,0)
	check(model._flat.is_empty() and model._used.size()>before_used.size(),"next eligible personal attack receives saved flat and relic budgets")
	model = battle(["0202101","0203101"])
	model.hand=[model.make_card("0102101"),model.make_card("0103101"),model.make_card("dual_0305101")]
	model.play_card(0,0);model.play_card(0,0)
	check(model.hand.filter(func(card):return card.id=="0102199").size()==1,"one automatic alternation generates one Ha")
	for i in range(4):model.draw_pile.append(model.make_card("0100101"))
	model.play_card(0,0)
	if not model.pending_choice.is_empty():
		var neutral: Array = model.hand.filter(func(card):return card.id=="0100101")
		check(model.choose_cards([int(neutral[0].uid)]),"active combo discards neutral card while retaining prior Ha")
	check(model.hand.filter(func(card):return card.id=="0102199").size()==2,"active combo adds only its explicit one Ha")
	# A committed B001 continuation keeps its already accepted operation contract.
	var old_content: Dictionary = content.duplicate(true)
	for card in old_content.cards:
		if card.id=="0102202": card.operations=card.operations.filter(func(op):return op.op!="exhaust")
	model = Combat.new()
	model.setup(old_content,["0202101"],["0102202"],40,80,1,[],[],81108,[],[{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	model.hand=[model.make_card("0102202")];model.draw_pile.clear();model.discard_pile.clear()
	for i in range(4):model.draw_pile.append(model.make_card("0100101"))
	model.play_card(0,0)
	var old_restored = Combat.new()
	check(old_restored.restore_state(content,model.save_state()),"old committed London contract restores without rewriting operations")
	settle_discard(old_restored)
	check(old_restored.discard_pile.any(func(card):return card.id=="0102202"),"old committed pre-B002 London finishes its old non-exhaust contract")
	for profile in ["legacy_v04","v05","v052","v054"]:
		var london: Dictionary = Profiles.definition(content.cards.filter(func(card):return card.id=="0102202")[0],profile)
		check(not london.operations.any(func(op):return op.op=="exhaust"),profile+" frozen London remains unchanged")
		var ha: Dictionary = Profiles.definition(content.cards.filter(func(card):return card.id=="0102199")[0],profile)
		check(not ha.has("personal_eligible") and not ha.has("attack_modifiers_eligible"),profile+" frozen Ha identity remains unchanged")
		var run = Run.new();run.persistence_enabled=false;run.start_new("0202101",81108);run.content_rules_profile=profile
		check(run.preview_trial_cards("0204101").map(func(card):return card.id)==["0104302","0104101"],profile+" keeps original Rana trial package")
	var run = Run.new();run.persistence_enabled=false;run.start_new("0202101",81108)
	check(run.preview_trial_cards("0204101").map(func(card):return card.id)==["0104102","0104101"],"night Rana preview uses summon plus attack")
	model = battle(["0202101"])
	model.trial_owner_ids=["0204101"]
	model.hand=[model.make_card("0104102"),model.make_card("0104101")]
	model.energy=2
	check(model.night_state.cats.is_empty() and model.base_energy==2,"borrowed Rana has no formal starting cat or energy")
	check(model.play_card(0,0) and model.play_card(0,0),"borrowed summon and attack work within two energy")
	check(model.night_state.cats.size()==1 and int(model.night_state.cats[0].used)<=2 and model.party==["0202101"],"trial demonstrates a cat within slot quota without joining party")
	run._advance_stage();run._open_recruit()
	run.defaults.trial_packages["0204101"]=["0104302","0104101"] # emulate saved candidate plan from B001
	run.prepare_recruit("0204101")
	run.persistence_enabled=true;run.save_path="res://builds/qa/collab_b002/old_recruit_plan.json";run.save_game()
	var restored = Run.new();restored.save_path=run.save_path
	check(restored.continue_game(),"pre-adjustment recruit plan loads")
	check(restored.screen=="recruit" and restored.recruit_plan.is_empty() and restored.message.contains("配套候选已更新"),"old recruit choices return with explanation instead of silent substitution")
	restored.prepare_recruit("0204101")
	check(restored.recruit_plan.offers.map(func(offer):return offer.card_id)==["0104102","0104101"] and restored.confirm_recruit(),"player can explicitly prepare and confirm the new package")
	var report := {"checks":checks,"failures":failures,"passed":failures.is_empty(),"display":DisplayServer.get_name()}
	FileAccess.open("res://builds/qa/collab_b002/report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("COLLAB_B002 ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
