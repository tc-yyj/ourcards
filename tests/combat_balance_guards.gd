extends SceneTree
const Battle = preload("res://scripts/combat/combat_model.gd")
var checks = 0
var failures = []
var content = {}
const PAIR = ["0202101", "0203101"]
const BOND = "0305101"

func check(condition, label):
	checks += 1
	if not condition: failures.append(label)

func fresh():
	var b = Battle.new()
	b.setup(content,PAIR,["0100101","0100101","0100201","0100201","0100202","0102204","0103202","0103201"],1000,1000,2,[],[],29,PAIR,[{"id":"0501101","hp":100000,"max_hp":100000}],8)
	return b

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for card in content.cards:
		if card.id == "0102201":
			check(card.cost_upgraded == 0 and card.upgrade_operations[0].amount == 1,"Anon upgrade preserves zero-cost draw one")
			check(card.upgrade_operations[1].amount == 3,"Anon upgrade improves flat damage instead of repeatable draw")
		if card.id == "0103201":
			check(card.operations[-1].op == "exhaust" and card.upgrade_operations[-1].op == "exhaust","Soyo energy card exhausts in both upgrade states")
		if card.id == "0104104":
			check(card.operations[0].amount == 12 and card.upgrade_operations[0].amount == 15,"Rana finisher keeps twelve/fifteen main damage")
	check(content.rules.bond_resource_limits[BOND].energy == 3 and content.rules.bond_resource_limits[BOND].draw == 2,"export includes agreed resource caps")
	check(content.rules.enemy_pressure.boss_start == 10,"export includes final boss pressure timing")
	content.rules.bond_resource_limits = {BOND:{"energy":3,"draw":2}}
	content.rules.enemy_pressure = {"normal_start":6,"elite_start":8,"boss_start":10,"attack_per_turn":1}
	var b = fresh()
	b.energy = 0
	var before = b.hand.size()
	for i in range(6):
		var ctx = {"target":0,"owner_ids":PAIR,"bond_ids":[]}
		b._activate_bond(BOND,ctx)
		b._event_pair("pair_alternation",BOND,ctx)
	check(b.energy == 3,"six links refund only three energy")
	check(b.hand.size() == before+2+6,"only two extra draws; all six Ha remain generated")
	check(b.block == 18,"nonresource bond block is not capped")
	check(b.stats.bonds == 6,"all six links counted")
	var budget = b.get_bond_resource_budgets()[0]
	check(budget.resources[0].used == 3 and budget.resources[1].used == 2,"visible resource counters")
	var restored = Battle.new()
	check(restored.restore_state(content,JSON.parse_string(JSON.stringify(b.save_state()))),"resource budget snapshot restores")
	restored._activate_bond(BOND,{"target":0,"owner_ids":PAIR})
	check(restored.energy == 3 and restored.block == 21,"reloading cannot reset budget but preserves block")
	restored.end_turn()
	var next_energy = restored.energy
	restored._activate_bond(BOND,{"target":0,"owner_ids":PAIR})
	check(restored.energy == next_energy+1,"next turn energy budget refreshes")
	check(restored.get_bond_resource_budgets()[0].resources[1].used == 1,"next turn draw budget refreshes")
	for n in [1,5,14,21]:
		var p = Battle.new()
		p.setup(content,["0202101"],["0100101","0100201"],10000,10000,1,[],[],5,[],["0501101"],n)
		for t in range(1,10):
			var enemy = p.enemies[0]
			var expected = 7+int(floor(float(n-1)/4))+2*int(floor(float(n-1)/7))+maxi(0,t-5)
			if enemy.intent.op == "attack":
				check(int(enemy.intent.display_amount)==expected,"pressure intent n%d t%d" % [n,t])
				var old_hp = p.hp
				p.end_turn()
				check(old_hp-p.hp==expected,"pressure actual n%d t%d" % [n,t])
			else: p.end_turn()
	var legacy = fresh()
	legacy.turn = 14
	legacy._set_intent(legacy.enemies[0])
	var snapshot = legacy.save_state()
	# An old saved intent must be refreshed if the enabled pressure curve changes.
	snapshot.enemies[0].intent.display_amount = 0
	var migrated = Battle.new()
	check(migrated.restore_state(content,snapshot),"old intent snapshot accepted")
	check(int(migrated.enemies[0].intent.display_amount) == legacy._enemy_attack_amount(legacy.enemies[0],legacy.enemies[0].intent),"intent refreshes to actual current rules")
	for definition in content.enemies:
		if definition.id == "0503103":
			check(definition.phase_two.threshold == .5 and definition.phase_two.actions[0].amount == 6 and definition.phase_two.actions[1].amount == 16,"boss phase uses formal source values")
	var boss = Battle.new()
	boss.setup(content,["0202101","0204101","0205101"],["0100101"],1000,1000,3,[],[],7,[],[{"id":"0503103","hp":101,"max_hp":200}],21)
	check(boss.enemies[0].phase_index == 0 and boss.enemies[0].intent.op == "block","boss starts in visible prelude")
	boss.play_card(0,0)
	check(boss.enemies[0].hp == 95 and boss.enemies[0].phase_index == 0,"crossing half HP does not interrupt player turn")
	check(boss.enemies[0].intent.op == "block","locked prelude intent remains through player attacks")
	var boss_loaded = Battle.new()
	check(boss_loaded.restore_state(content,boss.save_state()),"mid-turn half HP save restores")
	check(boss_loaded.enemies[0].phase_index == 0 and boss_loaded.enemies[0].intent.op == "block","reload cannot advance a boss phase early")
	boss_loaded.end_turn()
	check(boss_loaded.hp == 1000,"previously telegraphed block executes before phase change")
	check(boss_loaded.enemies[0].phase_index == 1 and boss_loaded.enemies[0].intent.name == "双重风暴","next player turn shows new phase first intent")
	check(int(boss_loaded.enemies[0].intent.display_amount) == 15 and int(boss_loaded.enemies[0].intent.hits) == 2,"phase attack uses global growth exactly once")
	boss_loaded.end_turn()
	check(boss_loaded.hp == 970,"phase attack resolves the displayed 15x2")
	check(boss_loaded.enemies[0].intent.name == "风暴回响" and int(boss_loaded.enemies[0].intent.display_amount) == 25,"phase action index continues rather than resetting")
	print("BALANCE_GUARDS "+JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
