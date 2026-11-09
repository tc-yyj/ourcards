extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
var content
var checks = 0
var failures = []
var trace = {}

func check(value,label):
	checks += 1
	if not value: failures.append(label)

func play(m,id,target):
	for i in range(m.hand.size()):
		if m.hand[i].id == id: return m.play_card(i,target)
	return false

func _initialize():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var m = Combat.new()
	m.setup(content,["0202101","0204101"],["0104204","0104205","0104201","0104104"],90,90,2,[],[],1902,[],[{"id":"0501101","max_hp":1,"mechanics_profile":"v05","content_rules_profile":"night_v1"},{"id":"0501102","max_hp":200,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	check(play(m,"0104204",0),"actual calico card")
	check(play(m,"0104205",0),"actual tabby card")
	check(play(m,"0104201",0),"actual pending white bonus card")
	var enemy_hp = int(m.enemies[1].hp)
	check(m.block == 2,"new calico initial assistance")
	m.end_turn()
	check(m.block == 0 and m.night_state.cats.all(func(c):return int(c.used) == 0),"actual turn refreshes all cat allowances")
	trace.cat_before = m.save_state()
	check(play(m,"0104104",0),"actual Rana attack lethal to fixed target")
	check(m.enemies[0].hp == 0 and m.enemies[1].hp == enemy_hp,"never retarget dead enemy")
	check(m.block == 4,"first available continues to eligible calico")
	check(m.night_state.cats[0].used == 0,"skipped white quota unspent")
	check(m.cat_bonus == 4,"dead-target white keeps real pending bonus")
	check(m.night_state.cats[1].used == 2,"calico uses one remaining allowance")
	check(m.stats.cards_played == 4,"all four ordinary card commits")
	var restored = Combat.new()
	check(restored.restore_state(content,JSON.parse_string(JSON.stringify(m.save_state()))),"cat outcome restores")
	check(restored.block == 4 and restored.night_state.cats[0].used == 0,"cat restored allowance and shield")
	trace.cat_after = m.save_state()
	for cap in ["lifetime","per_enemy","active"]:
		m = Combat.new()
		m.setup(content,["0201101"],["0100101"],900,900,3,[],[],1903,[],[{"id":"0503105","mechanics_profile":"v05","content_rules_profile":"night_v1"}])
		var boss = m.enemies[0]
		# Controlled valid saved-history fixture; use actual enemy end_turn execution.
		boss.hp = int(boss.max_hp / 2)
		m.end_turn()
		check(boss.phase_index == 1 and boss.action_index == 0,"phase changes next player turn "+cap)
		if cap == "lifetime": m.night_state.status_total = 12
		elif cap == "per_enemy": boss.status_generated = 6
		else:
			for i in range(4):
				var c = m.make_card("0199402" if i < 2 else "0199401")
				c.battle_generated_status = true;c.battle_only = true;c.temporary = true
				m.discard_pile.append(c)
		m._set_intent(boss)
		check(boss.intent.op == "block" and boss.intent.amount == 4,"preview fallback without marking wave "+cap)
		check(not boss.get("phase_status_wave_done",false),"preview does not consume first wave "+cap)
		var before = int(m.night_state.status_total)
		m.end_turn()
		check(boss.get("phase_status_wave_done",false),"actual capped first wave marked used "+cap)
		check(boss.block == 4 and int(m.night_state.status_total) == before,"fallback shield only actual accepted count "+cap)
		restored = Combat.new()
		check(restored.restore_state(content,JSON.parse_string(JSON.stringify(m.save_state()))),"capped wave restores "+cap)
		check(restored.enemies[0].get("phase_status_wave_done",false),"restored first wave never retries "+cap)
		trace["boss_"+cap] = m.save_state()
	var report = {"checks":checks,"failures":failures,"passed":failures.is_empty(),"trace":trace}
	var path = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://night2_rule_regression_report.json"
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("NIGHT2_RULE_REGRESSION "+JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
