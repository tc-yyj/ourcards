extends RefCounted

static func enabled(run):
	return run.content_rules_profile == "night_v1"

static func boss(run):
	var key = str(run.stage)
	var pool = run._content_entries("enemies").filter(func(e):return e.get("tier","") == "boss" and e.get("act_pool",[]).any(func(act):return int(act) == run.stage))
	if pool.is_empty(): return {}
	if not run.night_boss_ids.has(key):
		for row in run.route:
			for node in row:
				if node.get("type","") == "boss" and not node.get("encounter",[]).is_empty():
					var saved_id = str(node.encounter[0].id)
					if pool.any(func(e):return str(e.id) == saved_id): run.night_boss_ids[key] = saved_id
		if not run.night_boss_ids.has(key): run.night_boss_ids[key] = str(pool[run._enemy_rng.randi_range(0,pool.size()-1)].id)
	for e in pool:
		if str(e.id) == str(run.night_boss_ids[key]): return e
	return pool[0]

static func safe_group(group):
	var tags = {"polluter":0,"support":0,"control":0,"multi":0,"heavy":0}
	for e in group:
		var design = e.get("night_design",{})
		for tag in ["polluter","support","control"]:
			if design.get(tag,false): tags[tag] += 1
		if e.get("actions",[]).any(func(a):return int(a.get("hits",1)) > 1): tags.multi += 1
		if str(e.id) in ["0501104","0501106","0501108"]: tags.heavy += 1
		if design.get("requires_ally",false) and group.size() == 1: return false
	return tags.polluter <= 1 and tags.support <= 1 and tags.control <= 1 and tags.multi <= 1 and tags.heavy <= 1

static func template_data(run):
	return run.content.get("rules",{}).get("night_v1",{}).get("encounter_templates",{})

static func eligible_templates(run, kind, progress, count):
	var data = template_data(run)
	var rules = {}
	for entry in data.get("enemy_rules",[]): rules[str(entry.id)] = entry
	var offset = 0
	for act in range(1,run.stage): offset += run.stage_length(act)
	var pool = []
	for template in data.get("normal_and_elite_templates",[]):
		if template.kind != kind or not template.act_pool.any(func(act):return int(act) == run.stage) or int(template.enemy_count) != count: continue
		if run.party.size() < int(template.get("min_formal_party_size",1)) or progress < int(template.get("min_global_map_node_index",1)) or progress-offset < int(template.get("min_act_node_index",1)): continue
		var valid = true
		var ids = []
		var tags = {}
		for item in template.entries:
			var rule = rules.get(str(item.id),{})
			if rule.is_empty() or not rule.act_pool.any(func(act):return int(act) == run.stage) or int(rule.get("min_formal_party_size",1)) > run.party.size() or str(item.id) in ids: valid = false; break
			if rule.get("requires_ally",false) and count < 2: valid = false; break
			if kind == "battle" and run.stage_normal_encounters < 2 and str(item.id) not in ["0501101","0501102","0501103"]: valid = false; break
			ids.append(str(item.id))
			for tag in rule.get("tags",[]): tags[tag] = int(tags.get(tag,0))+1
		for tag in data.get("validation_rules",{}).get("max_tag_instances",{}):
			if int(tags.get(tag,0)) > int(data.validation_rules.max_tag_instances[tag]): valid = false
		for forbidden in data.get("validation_rules",{}).get("forbidden_pairs",[]):
			if forbidden.enemy_ids[0] == forbidden.enemy_ids[1]:
				if ids.count(str(forbidden.enemy_ids[0])) >= 2: valid = false
			elif forbidden.enemy_ids.all(func(id):return id in ids): valid = false
		if valid: pool.append(template)
	return pool

static func encounter(run, kind, progress, column):
	if kind == "boss":
		var definition = boss(run)
		return [{"id":str(definition.id),"template_id":"B_%s_solo" % definition.id,"action_offset":0,"hp_share":1.0,"attack_share":1.0}] if not definition.is_empty() else []
	var wanted = 1
	if kind == "battle" and progress >= 3:
		wanted = 2 if posmod(run.seed_value+progress+column,3) != 0 else 1
		if progress >= 11 and posmod(run.seed_value+progress+column,4) == 0: wanted = 3
	for count in range(wanted,0,-1):
		var pool = eligible_templates(run,kind,progress,count)
		if pool.is_empty(): continue
		var chosen = pool[run._enemy_rng.randi_range(0,pool.size()-1)]
		var entries = chosen.entries.duplicate(true)
		for entry in entries: entry.template_id = str(chosen.id)
		return entries
	return [{"id":"0501101","template_id":"fallback_old_normal","action_offset":0,"hp_share":1.0,"attack_share":1.0}]

static func refresh_available(run):
	if run.screen != "map" or not run.supply_completed: return
	for row in run.route:
		for node in row:
			if not run._node_available(node) or node.get("night_encounter_finalized",false) or node.get("type","") not in ["battle","elite","boss"]: continue
			node.encounter = encounter(run,str(node.type),int(node.get("progress",1)),int(node.get("column",0)))
			node.night_encounter_finalized = true
			var names = []
			for item in node.encounter:
				for e in run._content_entries("enemies"):
					if e.id == item.id: names.append(str(e.name))
			node.title = run._node_title(str(node.type)) + " · " + "、".join(names)
			node.description = run._node_description(str(node.type)) + "\n阵容：" + "、".join(names)

static func append_special_reward(run, kind):
	if run.stage < 2 or kind not in ["battle","elite"]: return
	var pool = run._content_entries("cards").filter(func(c):return c.get("category","") == "special_combo" and int(c.get("min_stage",2)) <= run.stage and c.get("owner_ids",[]).all(func(owner):return owner in run.party))
	if pool.is_empty(): return
	var reward_id = "%d:%s:%d" % [run.seed_value,str(run.current_node.get("id","")),run.battles_won]
	var rng = RandomNumberGenerator.new()
	rng.seed = int((reward_id+":special_reward").sha256_text().substr(0,15).hex_to_int())
	var chosen = pool[rng.randi_range(0,pool.size()-1)]
	var option_id = "special:"+reward_id+":"+str(chosen.id)
	for i in range(run.options.size()):
		run.options[i].option_id = "regular:%s:%d:%s" % [reward_id,i,str(run.options[i].card_id)]
		run.options[i].reward_id = reward_id
	run.night_reward_state = {"reward_id":reward_id,"special_combo_option_id":option_id,"special_combo_card_id":str(chosen.id),"eligible_formal_owner_ids_snapshot":run.party.duplicate(),"reward_consumed":false,"acquired_card_instance_uid":0}
	run.options.append({"kind":"special_combo","card_id":str(chosen.id),"option_id":option_id,"reward_id":reward_id})

static func can_claim(run, index):
	if run.night_reward_state.get("reward_consumed",false): return false
	if index < 0 or index >= run.options.size(): return true
	var option = run.options[index]
	if option.get("kind","") != "special_combo": return true
	if str(option.get("option_id","")) != str(run.night_reward_state.get("special_combo_option_id","")): return false
	var card = run.get_card(str(option.card_id))
	return card.get("owner_ids",[]).all(func(owner):return owner in run.party)
