extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
const Enemy = preload("res://scripts/combat/night_enemy_rules.gd")
const NightRun = preload("res://scripts/run/night_run_rules.gd")
const Run = preload("res://scripts/run/run_controller.gd")
var content
var checks = 0
var failures = []
var coverage = []

class CaptureCombat:
	extends "res://scripts/combat/combat_model.gd"
	var status_snapshot = {}
	func _presentation_event(kind,ctx = {},details = {}):
		super(kind,ctx,details)
		if kind == "status_exhausted" and status_snapshot.is_empty(): status_snapshot = save_state()

func check(value,label):
	checks += 1
	if not value: failures.append(label)

func battle(ids, act = 1, captured = false):
	var m = CaptureCombat.new() if captured else Combat.new()
	var entries = []
	for id in ids: entries.append({"id":id,"max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1","balance_profile":"v04"})
	m.setup(content,["0203101","0204101","0201101"], ["0100101","0100101"],500,500,act,[],[],641,[],entries,1+(act-1)*7)
	m.energy = 30
	return m

func neutral_enemies(m):
	for enemy in m.enemies:
		enemy.actions = [{"op":"block","amount":0,"name":"wait"}]
		enemy.action_index = 0
		m._set_intent(enemy)

func status(m,id):
	var instance = m.make_card(id)
	instance.battle_generated_status = true;instance.battle_only = true;instance.temporary = true
	m.hand.append(instance)
	return instance

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var templates = content.rules.night_v1.encounter_templates
	var run = Run.new();run.persistence_enabled = false
	var reachable = []
	for witness in templates.all_26_reachable:
		var w = witness.witness
		run.stage = int(w.act);run.stage_normal_encounters = int(w.stage_normal_encounters_before)
		run.party = ["0201101","0202101","0203101"].slice(0,int(w.formal_party_size));run.content_rules_profile = "night_v1";run.run_rules_profile = "v05"
		var actual = false
		if witness.tier == "boss": actual = NightRun.boss(run).get("id","") in templates.boss_pools[int(w.act)-1].candidate_ids
		else:
			for count in [1,2,3]:
				for template in NightRun.eligible_templates(run,str(w.kind),int(w.global_map_node_index),count):
					if template.entries.any(func(entry):return entry.id == witness.id): actual = true
		check(actual,"reachable legal template "+str(witness.id))
		if actual: reachable.append(witness.id)
		var entry = content.enemies.filter(func(enemy):return enemy.id == witness.id)[0]
		var ids = [str(entry.id)]
		if entry.get("night_design",{}).get("requires_ally",false): ids.append("0501101")
		var m = battle(ids,int(w.act))
		for i in range(3): m.end_turn()
		check(m.turn == 4 and not m.log.any(func(line):return "未识别效果" in line),"three actual enemy actions "+str(witness.id))
		var restored = Combat.new()
		check(restored.restore_state(content,m.save_state()),"enemy runtime restores "+str(witness.id))
		check(restored.enemies[0].max_hp == m.enemies[0].max_hp and restored.enemies[0].actions == m._normalize_json_value(m.enemies[0].actions),"restoring never reapplies growth "+str(witness.id))
		coverage.append({"id":witness.id,"turns":m.turn,"restored":true})
	check(reachable.size() == 26,"all 26 reachable in real selector")
	var m = battle(["0501109","0501101"],2)
	m.enemies[1].actions = [{"op":"block","amount":0}];m._set_intent(m.enemies[1]);m.end_turn()
	check(m.enemies[1].block == 4,"support new shield survives later ally action")
	m = battle(["0501109","0501101","0501102"],2)
	var locked = int(m.enemies[0].intent.target_enemy_uid)
	m.enemies[1].hp = 0
	neutral_enemies(m)
	m.enemies[0].actions = [{"op":"ally_block","amount":4}]
	# Restore the already displayed support lock rather than choosing a different survivor.
	m.enemies[0].support_lock_uid = locked;m.enemies[0].support_lock_key = "%d:0:0" % m.turn
	m._set_intent(m.enemies[0]);m.end_turn()
	check(m.enemies[2].block == 0,"dead locked support target is skipped without retarget")
	m = battle(["0501106"])
	m.enemies[0].attack_share = 0.6;m.enemies[0].block = 4;m.enemies[0].action_index = 1;m._set_intent(m.enemies[0])
	var preview = int(m.enemies[0].intent.total_damage);var hp = m.hp;m.end_turn()
	check(preview == 7 and hp-m.hp == 7,"low bass old shield condition before share exactly once")
	m = battle(["0502102"]);m.enemies[0].block = 50
	m._deal_enemy_damage(0,10,"blocked",{});check(m.enemies[0].limiter_charges == 3,"fully blocked does not consume limiter")
	m.enemies[0].block = 0;hp = m.enemies[0].hp;m._deal_enemy_damage(0,20,"positive",{})
	check(m.enemies[0].limiter_charges == 2 and hp-m.enemies[0].hp == 6,"limiter caps only positive HP loss")
	m = battle(["0501114"]);m.enemies[0].hp = 249;m._set_intent(m.enemies[0]);check(m.enemies[0].intent.hits == 2,"shaker half immediately lowers hits")
	m.enemies[0].hp = m.enemies[0].max_hp;m._set_intent(m.enemies[0]);check(m.enemies[0].intent.hits == 2,"shaker reduced hits remain latched after healing")
	m = battle(["0501105"])
	Enemy.inject(m,m.enemies[0],{"card_id":"0199401","count":2,"per_enemy_battle_cap":3})
	check(m.discard_pile.filter(func(c):return c.get("battle_generated_status",false)).size() == 1,"act1 status generation cap one")
	check(m.discard_pile.back().battle_only and m.discard_pile.back().source_enemy_uid == 1,"injected status preserves battle and source metadata")
	Enemy.inject(m,m.enemies[0],{"card_id":"0199401","count":1,"per_enemy_battle_cap":3})
	check(m.enemies[0].block == 4,"fully capped status falls back to shield four")
	m = battle(["0501101"],1,true);neutral_enemies(m);m._triggers.clear();m.hand.clear();m.draw_pile.clear();m.discard_pile.clear()
	status(m,"0199403");status(m,"0199404");m.block = 2;m.hp = 5
	m.end_turn()
	check(m.hp == 4,"status UID order reduce shield then nonattack damage")
	check(m.status_snapshot.night_state.status_cleanup.cursor == 1,"real status event captures processed cursor")
	var resumed = Combat.new();check(resumed.restore_state(content,m.status_snapshot),"actual mid-status checkpoint restores")
	resumed.end_turn();check(resumed.hp == m.hp and resumed.exhaust_pile.size() == m.exhaust_pile.size(),"resuming status cursor never doubles shield or HP loss")
	m = battle(["0501101"]);m.hand.clear();status(m,"0199404");m.enemies[0].hp = 1
	m._deal_enemy_damage(0,5,"terminal",{})
	check(m.result == "win" and m.hp == 500 and m.hand.is_empty(),"last enemy death prevents remaining negative outcomes and clears statuses")
	run = Run.new();run.persistence_enabled = false;run.defaults.content_rules_profile = "night_v1";run.start_new("0201101",9441);run.acknowledge_acquisition()
	run.stage = 2;run.party = ["0201101","0202101"];run.supply_completed = true;run.stage_normal_encounters = 0;run.step = 0;run.screen = "map";run.route = run._make_route()
	var node = run.get_map_nodes().filter(func(n):return n.get("available",false) and n.get("type","") == "battle")[0]
	run.choose_node(str(node.id));run.model.hand = [run.model.make_card("0101101")];run.model.energy = 9
	for enemy in run.model.enemies:enemy.hp = 1;enemy.block = 0
	check(run.model.play_card(0,0) and run.screen == "reward","actual battle victory enters reward")
	var special = run.options.filter(func(option):return option.get("kind","") == "special_combo")
	check(special.size() == 1 and run.options.size() == 4,"regular3 plus independent special1")
	check(run._reward_pool().all(func(id):return run.get_card(str(id)).get("category","") != "special_combo"),"all ordinary reward/shop pools exclude special")
	var reward_index = run.options.find(special[0]);var before_deck = run.deck.size()
	run.choose_reward(reward_index)
	check(run.deck.size() == before_deck+1 and not run.deck.back().upgraded,"claim one independent nonupgraded special instance")
	run.choose_reward(reward_index);check(run.deck.size() == before_deck+1,"same reward cannot be claimed twice")
	var report = {"checks":checks,"failures":failures,"passed":failures.is_empty(),"enemy_coverage":coverage}
	print("NIGHT_ENEMY_REWARD "+JSON.stringify(report))
	FileAccess.open("user://night_enemy_reward_report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	quit(0 if failures.is_empty() else 1)
