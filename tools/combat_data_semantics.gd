extends SceneTree
const Battle = preload("res://scripts/combat/combat_model.gd")
var content = {}
var failures = []
var checked = 0

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var fixtures = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/verification_cases.json"))
	for case in fixtures.cases: run_case(case)
	run_regressions()
	# Upgrade data must be the same effects the model actually presents/executes.
	for definition in content.cards:
		if definition.generated:continue
		var b = fresh(definition.get("owner_ids",[]), [], true)
		var actual = b.get_card(b.make_card({"id":definition.id,"upgraded":true}))
		check(actual.operations == definition.upgrade_operations,"upgrade_operations mismatch "+definition.id)
		check(actual.cost == definition.cost_upgraded,"upgrade cost mismatch "+definition.id)
		checked += 1
	var report = {"passed":failures.is_empty(),"checks":checked,"failures":failures}
	var f = FileAccess.open("res://data/generated/combat_data_semantics.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"  "))
	print("DATA_SEMANTICS "+JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func fresh(owners,relics=[], current_rules=false):
	var party = owners.duplicate()
	if party.is_empty():party = ["0202101"]
	var b = Battle.new()
	b.interactive_choices = false
	var encounter = {"id":"0501101","hp":100000,"max_hp":100000}
	if current_rules: encounter.mechanics_profile = "v05"
	b.setup(content,party,["0100101","0100201","0100202","0100101","0100201","0100202","0100101","0100201"],5000,10000,1,relics,[],103,[],[encounter])
	b.hand.clear()
	b.energy = 99
	return b

func run_case(case):
	checked += 1
	var label = case.name
	var definition = {}
	var ident = str(case.get("card_id",case.get("record_id","")))
	for item in content.cards if case.has("card_id") else content.records:
		if item.id == ident:definition = item;break
	var owners = definition.get("owner_ids",[])
	if case.has("record_id") and case.has("target_character"):owners = case.get("strength",{}).keys()
	var b = fresh(owners)
	for role in case.get("strength",{}):b.strength[role] = case.strength[role]
	b.enemies[0].exposed = case.get("enemy_exposed",0)
	if case.has("cat_base_damage"):b.cat_base = case.cat_base_damage
	if case.has("cat_next_bonus"):b.cat_bonus = case.cat_next_bonus
	if case.has("flat"):b._flat.append({"amount":case.flat})
	var before_hp = b.enemies[0].hp
	var before_energy = b.energy
	var caster = case.get("target_character",owners[0] if not owners.is_empty() else "0202101")
	if case.has("card_id"):
		b.hand.append(b.make_card(ident))
		if case.has("expected_damage_segments"):
			var expected = 0
			for amount in case.expected_damage_segments:expected += int(amount)
			check(b.damage_preview(0,0,caster)==expected,label+" preview expected "+str(expected)+" got "+str(b.damage_preview(0,0,caster)))
		check(b.play_card(0,0,caster),label+" play failed")
	else:
		b.records = [ident]
		check(b.use_record(0,0,caster),label+" record failed")
	if case.has("expected_damage_segments"):
		var expected = 0
		for amount in case.expected_damage_segments:expected += int(amount)
		for amount in case.get("expected_cat_segments",[]):expected += int(amount)
		# Rana normally has a 2-damage passive cat even when not explicitly in the case.
		if "0204101" in owners and not case.has("expected_cat_segments") and case.has("card_id") and definition.get("type","")=="attack":expected += 2
		check(before_hp-b.enemies[0].hp == expected,label+" actual damage expected "+str(expected)+" got "+str(before_hp-b.enemies[0].hp))
	if case.has("expected_anon_strength_after"):check(b.strength["0202101"]==case.expected_anon_strength_after,label+" strength after")
	if case.has("expected_exposed_after_attack"):check(b.enemies[0].exposed==case.expected_exposed_after_attack,label+" attack consumed exposed")
	if case.has("expected_bond_count_delta"):check(b.stats.bonds==case.expected_bond_count_delta,label+" duplicate/missing link")
	if case.has("expected_block_delta"):check(b.block==case.expected_block_delta,label+" block")
	if case.has("expected_energy_from_effects"):check(b.energy==before_energy-int(definition.cost)+case.expected_energy_from_effects,label+" energy")
	if case.has("expected_strength_after_record"):
		for role in case.expected_strength_after_record:check(b.strength[role]==case.expected_strength_after_record[role],label+" selected role")
	b.end_turn()
	if case.has("expected_exposed_after_enemy_phase"):check(b.enemies[0].exposed==case.expected_exposed_after_enemy_phase,label+" exposed round expiry")
	if case.has("expected_strength_after_expiry"):
		for role in case.expected_strength_after_expiry:check(b.strength[role]==case.expected_strength_after_expiry[role],label+" source expiry")

func run_regressions():
	checked += 10
	var b = fresh(["0205101"])
	play(b,"0105203")
	b.enemies[0].intent = {"name":"测试攻击","op":"attack","amount":1,"hits":1}
	var before = b.enemies[0].hp
	b.end_turn()
	check(before-b.enemies[0].hp==6,"specified counter6 ignored or lower passive charge used first")
	b = fresh(["0202101","0201101"],["0401106"])
	b.bond_defs.clear()
	play(b,"0102101")
	play(b,"0101201")
	play(b,"0102101")
	check(b.block==0,"same owner relic incorrectly activates across another role")
	b = fresh(["0202101"],["0401106"])
	play(b,"0102101")
	play(b,"0102101")
	check(b.block==3,"same owner relic misses consecutive role cards")
	b = fresh(["0202101"])
	for i in range(5):b.hand.append(b.make_card("0100201"))
	var old_uids = []
	for card in b.hand:old_uids.append(card.uid)
	b.records = ["0703102"]
	b.selected_uids = [old_uids[0]]
	b.use_record(0)
	for uid in old_uids.slice(1):check(uid in b.hand.map(func(card):return card.uid),"up-to redraw replaced unselected hand card")
	check(old_uids[0] in b.discard_pile.map(func(card):return card.uid),"redraw selected card did not wait until replacement draw")
	b = fresh(["0202101"])
	for i in range(5):b.hand.append(b.make_card("0100201"))
	b.records = ["0703105"]
	b.selected_uids = [b.hand[0].uid]
	b.use_record(0)
	check(b.hand.filter(func(card):return card.has("retain_until")).size()==1,"up-to retain selected1 became retain2")
	b = fresh(["0202101"])
	for i in range(3):b.hand.append(b.make_card("0100201"))
	b.interactive_choices = true
	b.records = ["0703102"]
	b.use_record(0)
	check(not b.pending_choice.is_empty() and b.records.size()==1 and b.records_played==0,"record choice consumed before confirmation")
	b.cancel_choice()
	check(b.records.size()==1 and b.records_played==0 and b.hand.size()==3,"record cancel consumed resource")
	b = fresh(["0205101"])
	b.records = ["0702101"]
	b.use_record(0)
	check(b.block==12 and b.counter_count==0,"record block activated Taki passive")
	b = fresh(["0202101"])
	b.hand.append(b.make_card("0102103"))
	var preview = b.damage_preview(0)
	before = b.enemies[0].hp
	b.play_card(0)
	check(before-b.enemies[0].hp==preview,"owner count scaling preview differs from actual")
	b = fresh(["0202101"],["0401101","0401107"])
	b.hand.append(b.make_card("0102101"))
	preview = b.damage_preview(0)
	before = b.enemies[0].hp
	b.play_card(0)
	check(before-b.enemies[0].hp==preview,"first attack relic preview differs from actual")

func play(b,ident):
	b.hand.append(b.make_card(ident))
	b.play_card(b.hand.size()-1)

func check(value,message):
	if not value:failures.append(message)
