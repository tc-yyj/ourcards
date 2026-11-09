extends RefCounted

static func initialize(m):
	for enemy in m.enemies:
		if enemy.id == "0502102": enemy.limiter_charges = 3

static func personal_owners(m):
	var owners = []
	for owner in m._turn_owner_cards:
		if owner in m.party and int(m._turn_owner_cards[owner]) > 0: owners.append(owner)
	return owners

static func before_card(m, card, ctx):
	var counts = m.night_state.get("repeat_card_counts",{})
	var id = str(card.id)
	counts[id] = int(counts.get(id,0)) + 1
	m.night_state.repeat_card_counts = counts
	ctx.sampler_repeat = counts[id] >= 2

static func after_card(m, ctx):
	if not ctx.get("sampler_repeat",false): return
	for enemy in m.enemies:
		if enemy.id != "0501111" or enemy.hp <= 0: continue
		if int(enemy.get("sampler_used",0)) >= 2: continue
		enemy.sampler_used = int(enemy.get("sampler_used",0)) + 1
		enemy.block += 3
		m._note("%s：重复采样，格挡+3。" % enemy.name)

static func start_turn(m):
	m.night_state.repeat_card_counts = {}
	for enemy in m.enemies:
		enemy.sampler_used = 0
		enemy.status_cleanup_reduction = 0

static func hit(m, enemy, ctx, attempted):
	if attempted <= 0 or ctx.get("source","") != "card" or ctx.get("card",{}).get("type","") != "attack": return
	var key = str(enemy.get("enemy_uid",m.enemies.find(enemy)+1))
	var hits = m.night_state.enemy_hit_uids.get(key,[])
	var uid = int(ctx.get("instance",{}).get("uid",0))
	if uid > 0 and not hits.has(uid): hits.append(uid)
	m.night_state.enemy_hit_uids[key] = hits

static func limit_hp_loss(enemy, loss):
	if enemy.id == "0502102" and loss > 0 and int(enemy.get("limiter_charges",0)) > 0:
		enemy.limiter_charges = int(enemy.limiter_charges) - 1
		return mini(6,loss)
	return loss

static func adjust_intent(m, enemy):
	var action = enemy.intent
	var delta = 0
	if action.has("hits_if_hp_ratio_at_or_below"):
		var rule = action.hits_if_hp_ratio_at_or_below
		if float(enemy.hp) <= float(enemy.max_hp) * float(rule.threshold): enemy.reduced_hits = true
		if enemy.get("reduced_hits",false): action.hits = int(rule.hits)
	if action.has("cancel_if"):
		var hits = m.night_state.enemy_hit_uids.get(str(enemy.get("enemy_uid",0)),[])
		action.description = "本玩家回合不同攻击牌命中：%d/2；猫、反击与空攻击不计。" % hits.size()
		if hits.size() >= 2:
			enemy.intent = action.cancel_replacement.duplicate(true)
			enemy.intent.display_text = "打断成功 · 失拍0"
			return
	if action.has("bonus_at_player_end"):
		var rule = action.bonus_at_player_end
		if rule.get("source","") == "remaining_self_block": delta += mini(int(rule.get("cap",0)),int(enemy.get("night_old_block",enemy.block)) if not m.player_turn else int(enemy.block))
		elif rule.get("source","") == "armed_attack_cards" and enemy.get("armed_counter",false): delta += mini(int(rule.get("cap",0)),m.night_state.turn_attack_uids.size()*int(rule.get("per",0)))
		elif rule.get("type","") == "reduction_by_distinct_formal_owner_cards" and personal_owners(m).size() >= int(rule.get("at_least",2)): delta -= int(rule.get("reduction",0))
	if action.has("reduction_if"):
		var rule = action.reduction_if
		var satisfied = false
		if rule.has("played_type"): satisfied = int(m.night_state.turn_types.get(str(rule.played_type),0)) >= int(rule.get("at_least",1))
		elif rule.has("played_types_all"): satisfied = rule.played_types_all.all(func(type):return int(m.night_state.turn_types.get(type,0)) > 0)
		if satisfied: delta -= int(rule.get("total",0))
	if action.has("reduction_by_distinct_formal_personal_owner"):
		var rule = action.reduction_by_distinct_formal_personal_owner
		delta -= mini(int(rule.total_cap),mini(int(rule.max_owners),personal_owners(m).size())*int(rule.per))
	if enemy.id == "0503105": delta -= int(enemy.get("status_cleanup_reduction",0))
	action.night_budget_delta = delta
	if delta != 0: action.name = str(action.get("name","行动")) + "（条件%+d总量）" % delta
	if action.get("op","") in ["ally_block","ally_heal"]:
		var key = "%d:%d:%d" % [m.turn,int(enemy.get("phase_index",0)),int(enemy.action_index)]
		if str(enemy.get("support_lock_key","")) != key:
			var ally = ally_target(m,enemy)
			enemy.support_lock_uid = int(ally.get("enemy_uid",0))
			enemy.support_lock_key = key
		action.target_enemy_uid = int(enemy.get("support_lock_uid",0))
		for ally in m.enemies:
			if int(ally.get("enemy_uid",0)) == action.target_enemy_uid: action.target_name = str(ally.name)
		action.display_text = "%s%d → %s" % ["格挡" if action.op == "ally_block" else "治疗",int(action.get("amount",0)),str(action.get("target_name","已退场目标"))]
		action.description = "支援目标已锁定；若退场则跳过，不改投其他目标。"
	if action.get("op","") == "add_battle_status":
		var preview = preview_status_items(m,enemy,action)
		if preview.is_empty():
			enemy.intent = {"name":"干扰已封顶 · 改为格挡4","display_text":"封顶：格挡4","op":"block","amount":4,"status_capped":true}
			if action.has("first_cycle_count"): enemy.intent.capped_first_wave = true
		else:
			var pieces = []
			var total = 0
			for id in preview:
				pieces.append("%s×%d" % [str(m.card_defs.get(id,{}).get("name",id)),int(preview[id])]); total += int(preview[id])
			action.display_count = total
			action.display_text = "、".join(pieces) + " → 本场弃牌堆"
			action.description = "只在本场；本轮最多%d张、活跃最多4张、全场接收最多12张，本敌最多%d张。封顶时改为格挡4。" % [1 if m.stage == 1 else 2,int(action.get("per_enemy_battle_cap",12))]
	if enemy.id == "0501116" and action.get("op","") == "ally_heal" and int(enemy.get("ally_heal_used",0)) >= int(action.get("per_enemy_battle_cap",3)):
		enemy.intent = {"name":"治疗次数已用尽 · 海螺回声","op":"attack","amount":5,"hits":1}

static func status_capacity(m, enemy, action):
	var accepted = int(m.night_state.get("status_total",0))
	var round_count = int(m.night_state.get("status_round",0))
	var active = 0
	for pile in [m.hand,m.draw_pile,m.discard_pile]:
		for card in pile:
			if card.get("battle_generated_status",false): active += 1
	return maxi(0,mini(mini(12-accepted,(1 if m.stage == 1 else 2)-round_count),mini(4-active,int(action.get("per_enemy_battle_cap",12))-int(enemy.get("status_generated",0)))))

static func preview_status_items(m, enemy, action):
	var capacity = status_capacity(m,enemy,action)
	var count = int(action.get("count",1))
	if action.has("first_cycle_count"): count = int(action.get("later_cycle_count",1)) if enemy.get("phase_status_wave_done",false) else int(action.first_cycle_count)
	var ids = action.get("card_ids",[str(action.get("card_id","0199401"))])
	var repeating = 0
	for pile in [m.hand,m.draw_pile,m.discard_pile]:
		for card in pile:
			if card.id == "0199402": repeating += 1
	var result = {}
	for n in range(count):
		if capacity <= 0: break
		var id = str(ids[mini(n,ids.size()-1)])
		if id == "0199402" and repeating >= 2: continue
		if id == "0199402": repeating += 1
		result[id] = int(result.get(id,0))+1
		capacity -= 1
	return result

static func inject(m, enemy, action):
	var ids = action.get("card_ids",[str(action.get("card_id","0199401"))]).duplicate()
	var count = int(action.get("count",1))
	if action.has("first_cycle_count"):
		count = int(action.get("later_cycle_count",1)) if enemy.get("phase_status_wave_done",false) else int(action.first_cycle_count)
		enemy.phase_status_wave_done = true
	var accepted = 0
	for n in range(count):
		if status_capacity(m,enemy,action) <= 0: break
		var id = str(ids[mini(n,ids.size()-1)])
		if id == "0199402":
			var active = 0
			for pile in [m.hand,m.draw_pile,m.discard_pile]:
				for card in pile:
					if card.id == id: active += 1
			if active >= 2: continue
		var instance = m.make_card(id)
		instance.temporary = true
		instance.battle_only = true
		instance.battle_generated_status = true
		instance.generated = true
		instance.source_enemy_uid = int(enemy.get("enemy_uid",0))
		m.night_state.status_total += 1
		m.night_state.status_round += 1
		enemy.status_generated = int(enemy.get("status_generated",0)) + 1
		instance.generation_serial = int(m.night_state.status_total)
		m.discard_pile.append(instance)
		accepted += 1
		m._presentation_event("status_injected",{"source":"enemy"},{"card_id":id,"card_uid":int(instance.uid),"enemy_uid":instance.source_enemy_uid,"pile":"discard"})
	if accepted == 0:
		enemy.block += 4
		m._note("%s：干扰已封顶，改为格挡4。" % enemy.name)
	else: m._note("%s：%d张本场负面牌加入共享弃牌堆。" % [enemy.name,accepted])

static func ally_target(m, enemy):
	var selected = null
	for ally in m.enemies:
		if ally == enemy or ally.hp <= 0: continue
		if selected == null or float(ally.hp)/float(ally.max_hp) < float(selected.hp)/float(selected.max_hp): selected = ally
	return enemy if selected == null else selected

static func execute(m, enemy, action):
	match str(action.get("op","")):
		"add_battle_status": inject(m,enemy,action); return true
		"apply_team_modifier":
			m.night_state.block_tax = int(action.get("amount",2))
			m._note("下个玩家回合首次格挡来源减少%d。" % m.night_state.block_tax)
			return true
		"ally_block":
			var ally = locked_ally(m,action)
			if ally == null: return true
			ally.block += int(action.get("amount",0))
			m._note("%s：%s格挡+%d。" % [enemy.name,ally.name,int(action.amount)])
			return true
		"ally_heal":
			var ally = locked_ally(m,action)
			if ally == null: return true
			var healed = mini(int(action.get("amount",0)),int(ally.max_hp)-int(ally.hp))
			if healed > 0: ally.hp += healed; enemy.ally_heal_used = int(enemy.get("ally_heal_used",0)) + 1
			return true
	return false

static func locked_ally(m, action):
	for ally in m.enemies:
		if int(ally.get("enemy_uid",0)) == int(action.get("target_enemy_uid",-1)) and ally.hp > 0: return ally
	return null

static func after_action(enemy, action):
	if action.get("capped_first_wave",false): enemy.phase_status_wave_done = true
	if action.has("arm_counter"): enemy.armed_counter = true
	elif action.get("op","") == "attack": enemy.armed_counter = false

static func status_exhausted(m, instance):
	if not instance.get("battle_generated_status",false): return
	for enemy in m.enemies:
		if enemy.id == "0503105" and enemy.intent.get("op","") == "attack" and int(enemy.get("enemy_uid",0)) == int(instance.get("source_enemy_uid",-1)):
			enemy.status_cleanup_reduction = mini(4,int(enemy.get("status_cleanup_reduction",0))+2)

static func player_turn_end(m):
	var cleanup_state = m.night_state.get("status_cleanup",{})
	if cleanup_state.get("phase","") != "processing":
		var pending = m.hand.filter(func(card):return card.get("battle_generated_status",false) and card.id != "0199402")
		pending.sort_custom(func(a,b):return int(a.uid) < int(b.uid))
		cleanup_state = {"phase":"processing","uids":pending.map(func(card):return int(card.uid)),"cursor":0,"processed":[]}
		m.night_state.status_cleanup = cleanup_state
	while int(cleanup_state.cursor) < cleanup_state.uids.size():
		if m.result != "": break
		var uid = int(cleanup_state.uids[int(cleanup_state.cursor)])
		var instance = null
		for card in m.hand:
			if int(card.uid) == uid: instance = card; break
		if instance == null:
			cleanup_state.cursor += 1
			continue
		if instance.id == "0199403": m.block = maxi(0,int(m.block)-2)
		elif instance.id == "0199404":
			var absorbed = mini(m.block,1)
			m.block -= absorbed
			m.hp -= 1-absorbed
			m.stats.damage_taken += 1-absorbed
			m._presentation_event("player_hit",{"source":"status"},{"amount":1,"absorbed":absorbed,"hp_loss":1-absorbed,"target_team":"player"})
		m.hand.erase(instance)
		m.exhaust_pile.append(instance)
		status_exhausted(m,instance)
		cleanup_state.cursor += 1
		cleanup_state.processed.append(uid)
		m._presentation_event("status_exhausted",{"source":"status"},{"card_id":str(instance.id),"card_uid":int(instance.uid)})
		m._check_result()
	cleanup_state.phase = "completed"
	m.night_state.block_tax = 0

static func block_scope(m, scope):
	var tax = mini(int(scope.get("block_total",0)),int(m.night_state.get("block_tax",0)))
	if tax <= 0: return
	m.night_state.block_tax = 0
	m.block = maxi(0,m.block-tax)
	scope.block_total = int(scope.block_total)-tax
	m._record_resource("block_tax",scope.context,{"amount":tax})

static func refresh(m):
	if m.result != "": return
	for enemy in m.enemies: m._set_intent(enemy)

static func cleanup(m):
	for name in ["hand","draw_pile","discard_pile","exhaust_pile","power_pile"]:
		m.set(name,m.get(name).filter(func(card):return not card.get("battle_generated_status",false)))
	m.pending_choice.clear()
	m.night_state.pending_cat = {}
	m.night_state.card_plan = {}
	m.night_state.cats = []
	m.night_state.transform = {"active":false}
	m.night_state.originals = {}
	m.night_state.powers = {}
	m.night_state.end_turn_phase = "idle"
	m._scheduled.clear()
	m._pending_action.clear()
	m.cat_count = 0
	m.cat_bonus = 0
	m.cat_exposed = 0

static func end_turn(m):
	if m.result != "" or not m.pending_choice.is_empty(): return
	var phase = str(m.night_state.get("end_turn_phase","idle"))
	if phase == "idle":
		if not m.player_turn or m._resolving: return
		m._presentation_event("turn_end",{"source":"player"},{"amount":1})
		m._resolving = true
		m.night_state.end_turn_phase = "turn_end_effects"
		m._event("player_turn_end",{})
		if m.result != "": m._resolving = false; m.changed.emit(); return
		m.night_state.end_turn_phase = "status_cleanup"
	if m.night_state.end_turn_phase == "status_cleanup":
		player_turn_end(m)
		if m.result != "": m._resolving = false; m.changed.emit(); return
		m.night_state.end_turn_phase = "prepare_enemies"
	if m.night_state.end_turn_phase == "prepare_enemies":
		var retained = []
		for card in m.hand:
			if int(card.get("retain_until",0)) >= m.turn+1: retained.append(card)
			else: m.discard_pile.append(card)
		m.hand = retained
		m.player_turn = false
		m._sealed_type = ""
		for enemy in m.enemies:
			enemy.night_old_block = int(enemy.block)
			enemy.block = 0
		m.night_state.enemy_cursor = 0
		m.night_state.end_turn_phase = "enemy_actions"
	if m.night_state.end_turn_phase == "enemy_actions":
		while int(m.night_state.enemy_cursor) < m.enemies.size():
			if m.result != "": break
			var enemy = m.enemies[int(m.night_state.enemy_cursor)]
			if enemy.hp > 0:
				m._set_intent(enemy)
				var action = enemy.intent.duplicate(true)
				match str(action.get("op","")):
					"attack","mimic": m._enemy_attack(enemy,action)
					"block": enemy.block += int(action.get("amount",0))
					"seal": m._sealed_type = str(action.get("card_type","skill"))
					_: execute(m,enemy,action)
				after_action(enemy,action)
				enemy.action_index = int(enemy.action_index)+1
			m.night_state.enemy_cursor += 1
			m._check_result()
		m.night_state.end_turn_phase = "expiry" if m.result == "" else "idle"
	if m.result == "" and m.night_state.end_turn_phase == "expiry":
		for enemy in m.enemies:
			enemy.exposed = maxi(0,int(enemy.exposed)-1)
			enemy.vulnerable = maxi(0,int(enemy.get("vulnerable",0))-1)
		m._last_card_type = m._current_turn_card_type
		for role in m._turn_strength:
			m.strength[role] = int(m.strength.get(role,0))-int(m._turn_strength[role])
			m._turn_strength[role] = 0
		m.counter_count = 0
		m._counter_charges.clear(); m._counter_charge_metadata.clear()
		m._counter_bonus = 0; m._first_counter_bonus = 0
		m._flat.clear(); m._discounts.clear()
		m.night_state.end_turn_phase = "idle"
		m.night_state.status_cleanup = {"phase":"idle"}
		m._resolving = false
		m._check_result()
		if m.result == "": m._start_turn()
	m._resolving = false
	m.changed.emit()
