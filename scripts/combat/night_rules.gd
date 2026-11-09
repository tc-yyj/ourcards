extends RefCounted
const Profiles = preload("res://scripts/content_profiles.gd")
## Candidate rules are selected only by the saved night_v1 content profile.

static func enabled(m):
	return m.content_rules_profile == "night_v1"

static func initialize(m):
	m.night_state = {"version":1,"transform":{"active":false},"originals":{},"cats":[],"cat_serial":0,"choice_serial":0,"card_plan":{},"pending_cat":{},"powers":{},"status_total":0,"status_round":0,"status_enemy":{},"turn_types":{},"turn_attack_uids":[],"enemy_hit_uids":{},"block_tax":0}
	for i in range(m.enemies.size()): m.enemies[i].enemy_uid = i + 1

static func config(m):
	return m.content.get("rules",{}).get("night_v1",{})

static func personal(card):
	return card.get("personal_eligible",true) and not card.get("dual",false) and card.get("category","") != "special_combo" and card.get("owner_ids",[]).size() == 1 and card.get("type","") != "status" and card.get("card_family","") != "battle_status"

static func attack_modifiers(card):
	return card.get("attack_modifiers_eligible",true)

static func soyo_personal(card):
	return personal(card) and card.owner_ids == ["0203101"]

static func remember(m, instance):
	if not m.night_state.get("transform",{}).get("active",false): return
	var original = m.card_defs.get(str(instance.get("id","")),{})
	if soyo_personal(original):
		m.night_state.originals[str(instance.uid)] = {"id":str(instance.id),"uid":int(instance.uid),"upgraded":bool(instance.get("upgraded",false)),"temporary":bool(instance.get("temporary",false)),"owner_ids":["0203101"]}

static func effective_card(m, definition, instance):
	if definition.get("category","") == "special_combo": return Profiles.combo_display(definition,instance is Dictionary and bool(instance.get("upgraded",false)),m.party,m.upgraded_roles)
	if not m.night_state.get("transform",{}).get("active",false) or not soyo_personal(definition): return definition
	var form = config(m).get("form",{})
	var kick = m.card_defs.get(str(form.get("kick_effective_id","0103199")),{}).duplicate(true)
	if kick.is_empty(): return definition
	var upgraded = instance is Dictionary and bool(instance.get("upgraded",false))
	if upgraded:
		kick.operations = kick.upgrade_operations.duplicate(true)
		kick.cost = int(kick.get("cost_upgraded",1))
		kick.description = str(kick.get("description_upgraded",kick.description))
		kick.name += "+"
	kick.canonical_id = str(definition.id)
	kick.transformed_from = str(definition.get("name",definition.id))
	kick.effective_id = str(kick.id)
	kick.display_tags = ["变身飞踢"]
	return kick

static func unavailable_reason(m, card, index):
	if not bool(card.get("playable",true)): return "本场负面牌不可打出。"
	if card.get("category","") == "special_combo" and not m._all_in(card.get("owner_ids",[]),m.party): return "特殊连携需要两位角色均正式入队。"
	var payment = 0
	for op in card.get("operations",[]):
		if op.get("op","") == "lose_hp": payment += int(op.get("amount",0))
	if m.hp <= payment and payment > 0: return "生命必须高于本牌需要支付的%d点。" % payment
	if not card.get("operations",[]).is_empty() and str(card.operations[0].get("op","")) == "discard" and m.hand.size() <= 1: return "需要先弃置另一张手牌。"
	return ""

static func breeds(m):
	return config(m).get("cats",{}).get("breeds",[])

static func breed(m, ident):
	for item in breeds(m):
		if str(item.id) == str(ident): return item
	return {}

static func cat_display(m, cat, slot):
	var b = breed(m,cat.id)
	var effect = b.get("effect",{})
	var desc = {"white":"对固定敌目标造成%d伤害。","calico":"获得%d格挡。","tabby":"给固定敌目标施加%d层看破。"}.get(str(cat.id),"协同%d。") % int(effect.get("amount",0))
	return {"uid":int(cat.uid),"slot":slot,"id":str(cat.id),"name":str(b.get("display_name",cat.id)),"description":desc,"used_this_turn":int(cat.get("used",0)),"turn_limit":int(b.get("turn_limit_per_slot",0))}

static func presentation(m):
	var cats = []
	for i in range(m.night_state.get("cats",[]).size()): cats.append(cat_display(m,m.night_state.cats[i],i))
	var active = bool(m.night_state.get("transform",{}).get("active",false))
	return {"profile":"night_v1","transform":{"active":active,"remaining_text":"本场战斗" if active else "未变身","hint":"素世个人牌变为飞踢，连携保留；战后恢复。","role_id":"0203101","texture_path":str(config(m).get("form_texture_path",""))},"cats":cats,"cat_capacity":3,"pending_cat":m.night_state.get("pending_cat",{}).duplicate(true)}

static func start_turn(m):
	for cat in m.night_state.get("cats",[]): cat.used = 0
	m.night_state.turn_types = {}
	m.night_state.turn_attack_uids = []
	m.night_state.enemy_hit_uids = {}
	m.night_state.status_round = 0

static func _offer(m, action, uid, key, mode, options, incoming = {}):
	m.night_state.choice_serial += 1
	var choice = {"kind":"cat_replace","mode":mode,"choice_id":"cat:%d:%d:%d" % [m.presentation_epoch,m.turn,m.night_state.choice_serial],"title":{"replace":"猫槽已满","breed":"选择新猫品种","select":"选择协同伙伴"}[mode],"prompt":{"replace":"替换保留该槽本回合已用次数，不触发离场效果；也可放弃新猫。","breed":"选择本次召唤的品种，再确认空槽或替换位置。","select":"选择一只仍有协同额度的猫；固定敌目标不会在结算后重选。"}[mode],"incoming":incoming,"options":options,"allow_decline":mode == "replace","allow_cancel":true}
	m.night_state.pending_cat = choice.duplicate(true)
	m.pending_choice = choice
	m._pending_action = {"kind":"night_card","action":action.duplicate(true),"uid":uid,"decision_key":key,"mode":mode}
	m.changed.emit()
	return true

static func prepare_card(m, card, action, uid):
	if not m.interactive_choices: return false
	if int(m.night_state.get("card_plan",{}).get("uid",-1)) != uid: m.night_state.card_plan = {"uid":uid,"decisions":{}}
	var decisions = m.night_state.card_plan.decisions
	var simulated = m.night_state.cats.duplicate(true)
	var ops = card.get("operations",[])
	for i in range(ops.size()):
		var op = ops[i]
		if op.get("op","") == "cat_add":
			var breed_id = str(op.get("breed_id",op.get("breed","white")))
			if breed_id.begins_with("$"):
				var key = "breed:%d" % i
				if not decisions.has(key):
					var options = []
					for b in range(breeds(m).size()): options.append({"slot":b,"label":str(breeds(m)[b].display_name),"description":"选择该品种；本次召唤不会自动触发协同。"})
					return _offer(m,action,uid,key,"breed",options)
				breed_id = str(breeds(m)[int(decisions[key])].id)
			for n in range(int(op.get("amount",1))):
				if simulated.size() < 3: simulated.append({"id":breed_id,"uid":-100-i,"used":0}); continue
				var key = "replace:%d:%d" % [i,n]
				if not decisions.has(key):
					var options = []
					for slot in range(simulated.size()):
						var display = cat_display(m,simulated[slot],slot)
						options.append({"slot":slot,"label":"替换第%d槽 · %s" % [slot+1,display.name],"description":"本回合已用%d次；替换后保留。" % display.used_this_turn})
					return _offer(m,action,uid,key,"replace",options,{"name":str(breed(m,breed_id).get("display_name",breed_id)),"description":"替换不触发额外结算。"})
				if int(decisions[key]) >= 0: simulated[int(decisions[key])].id = breed_id
		elif op.get("op","") == "cat_assist" and op.get("mode","") == "selected_cat":
			var key = "select:%d" % i
			if decisions.has(key): continue
			var options = []
			for slot in range(simulated.size()):
				var display = cat_display(m,simulated[slot],slot)
				if display.used_this_turn < display.turn_limit: options.append({"slot":slot,"label":display.name,"description":display.description})
			if not options.is_empty(): return _offer(m,action,uid,key,"select",options)
			decisions[key] = -1
	return false

static func choose(m, slot, choice_id):
	if m.pending_choice.get("kind","") != "cat_replace" or str(m.pending_choice.get("choice_id","")) != choice_id: return false
	var action = m._pending_action.duplicate(true)
	var choice = m.pending_choice.duplicate(true)
	if action.get("kind","") != "night_card": return false
	if slot == -1:
		if not choice.get("allow_decline",false): return false
	elif not choice.options.any(func(option):return int(option.slot) == slot): return false
	var request = action.action
	var index = int(request.get("index",-1))
	if index < 0 or index >= m.hand.size() or int(m.hand[index].uid) != int(action.uid): return false
	m.night_state.card_plan.decisions[action.decision_key] = int(m.night_state.cats[slot].uid) if action.mode == "select" and slot >= 0 else slot
	m.pending_choice.clear(); m._pending_action.clear(); m.night_state.pending_cat = {}
	var accepted = m.play_card(index,int(request.get("target",-1)),str(request.get("caster","")))
	if not accepted and m.pending_choice.is_empty(): m.changed.emit()
	return accepted or not m.pending_choice.is_empty()

static func cancel(m):
	m.night_state.card_plan = {}
	m.night_state.pending_cat = {}

static func before_card(m, card, ctx):
	m.night_state.highlight_target = int(ctx.get("target",-1))
	ctx.power_layers_before = int(m.night_state.powers.get("soyo_every_card_block_v1",0))
	ctx.night_decisions = m.night_state.get("card_plan",{}).get("decisions",{}).duplicate(true)
	m.night_state.card_plan = {}
	ctx.explicit_cat_wave = card.get("operations",[]).any(func(op):return op.get("op","") == "cat_assist" and op.get("mode","") == "all_cats")
	ctx.last_new_cat_uid = -1
	var type = str(card.get("type",""))
	m.night_state.turn_types[type] = int(m.night_state.turn_types.get(type,0)) + 1
	if type == "attack": m.night_state.turn_attack_uids.append(int(ctx.instance.uid))

static func apply(m, operation, ctx):
	var op = str(operation.get("op",""))
	match op:
		"soyo_transform":
			if m.night_state.transform.get("active",false): return true
			m.night_state.transform = {"active":true,"source_uid":int(ctx.get("instance",{}).get("uid",0)),"form_id":str(operation.get("form_id","soyo_magical_v1"))}
			for pile in [m.hand,m.draw_pile,m.discard_pile,m.exhaust_pile,m.power_pile]:
				for instance in pile: remember(m,instance)
			if ctx.get("instance") is Dictionary: remember(m,ctx.instance)
			m._presentation_event("transform",ctx,{"role_id":"0203101","active":true})
			return true
		"vulnerable":
			var target = int(ctx.get("target",-1))
			if target >= 0 and target < m.enemies.size() and m.enemies[target].hp > 0:
				m.enemies[target].vulnerable = mini(3,int(m.enemies[target].get("vulnerable",0)) + int(operation.get("amount",0)))
			return true
		"lose_hp":
			var loss = int(operation.get("amount",0))
			m.hp -= loss
			m._record_resource("life_payment",ctx,{"amount":loss})
			m._presentation_event("player_hit",ctx,{"amount":loss,"hp_loss":loss,"absorbed":0,"source":"life_payment","target_team":"player"})
			return true
		"counter_charge":
			var converted = operation.duplicate(true); converted.op = "counter"
			m._apply(converted,ctx)
			return true
		"discard_committed":
			m._apply({"op":"draw_discard","draw":0,"amount":int(operation.get("amount",1))},ctx)
			return true
		"power":
			if operation.get("power_id","") != "soyo_every_card_block_v1": return false
			m.night_state.powers.soyo_every_card_block_v1 = int(m.night_state.powers.get("soyo_every_card_block_v1",0)) + 1
			return true
		"cats", "cat_add":
			var breed_id = str(operation.get("breed_id",operation.get("breed","white")))
			var index = int(ctx.get("night_op_index",0))
			if breed_id.begins_with("$"):
				var selected = int(ctx.get("night_decisions",{}).get("breed:%d" % index,0))
				breed_id = str(breeds(m)[selected].id)
			ctx.last_new_cat_uid = -1
			for n in range(int(operation.get("amount",1))):
				var slot = m.night_state.cats.size()
				var used = 0
				if slot >= 3:
					slot = int(ctx.get("night_decisions",{}).get("replace:%d:%d" % [index,n],-1))
					if slot < 0: continue
					used = int(m.night_state.cats[slot].get("used",0))
				m.night_state.cat_serial += 1
				var cat = {"uid":m.night_state.cat_serial,"id":breed_id,"used":used}
				if slot == m.night_state.cats.size(): m.night_state.cats.append(cat)
				else: m.night_state.cats[slot] = cat
				ctx.last_new_cat_uid = int(cat.uid)
				m._presentation_event("cat_add",ctx,{"slot":slot,"cat_uid":int(cat.uid),"breed_id":breed_id})
			m.cat_count = m.night_state.cats.size()
			return true
		"cat_assist", "cat_attack":
			if op == "cat_attack" and operation.get("fixed",false):
				var target = int(ctx.get("target",m.night_state.get("highlight_target",-1)))
				if m.night_state.cats.any(func(cat):return cat.id == "white") and target >= 0 and target < m.enemies.size() and m.enemies[target].hp > 0:
					m._deal_enemy_damage(target,int(operation.get("amount",2)),"白猫尾奏",{"source":"power","owner_ids":[]})
			else:
				var converted = operation.duplicate(true)
				if op == "cat_attack": converted.mode = "first_available"; converted.times = int(operation.get("hits",1))
				assist(m,converted,ctx)
			return true
	return false

static func cat_can_assist(m, cat, target):
	if int(cat.used) >= int(breed(m,cat.id).get("turn_limit_per_slot",0)): return false
	if cat.id == "calico": return m.enemies.any(func(enemy):return int(enemy.hp) > 0)
	return target >= 0 and target < m.enemies.size() and int(m.enemies[target].hp) > 0

static func assist(m, operation, ctx):
	var mode = str(operation.get("mode","first_available"))
	var times = int(operation.get("times",operation.get("amount",1)))
	var target = int(ctx.get("target",m.night_state.get("highlight_target",-1)))
	for wave in range(times):
		if m.result != "": break
		var selected = []
		if mode == "all_cats": selected = m.night_state.cats.map(func(cat):return int(cat.uid))
		elif mode == "new_cat": selected = [int(ctx.get("last_new_cat_uid",-1))]
		elif mode == "selected_cat": selected = [int(ctx.get("night_decisions",{}).get("select:%d" % int(ctx.get("night_op_index",0)),-1))]
		else:
			for cat in m.night_state.cats:
				if cat_can_assist(m,cat,target):
					selected = [int(cat.uid)]; break
		for uid in selected:
			if m.result != "": break
			var cat = null
			for entry in m.night_state.cats:
				if int(entry.uid) == uid: cat = entry; break
			if cat == null: continue
			var definition = breed(m,cat.id)
			if not cat_can_assist(m,cat,target): continue
			cat.used += 1
			var effect = definition.get("effect",{})
			var cat_ctx = {"source":"cat","target":target,"owner_ids":[],"cat_uid":uid,"cat_bonus_current":0}
			if cat.id == "white":
				m._event("before_cat_attack",cat_ctx)
				if m.cat_exposed > 0: m._apply({"op":"exposed","amount":int(m.cat_exposed)},cat_ctx); m.cat_exposed = 0
				var amount = int(m.cat_base) + int(m.cat_bonus) + int(cat_ctx.get("cat_bonus_current",0))
				m.cat_bonus = 0
				m._deal_enemy_damage(target,amount,"白猫协同",cat_ctx)
			elif cat.id == "calico": m._execute_operations([effect.duplicate(true)],cat_ctx,"cat","cat:%d" % uid)
			else: m._apply(effect,cat_ctx)
			m._record_resource("cat_attacks",cat_ctx,{"amount":1,"breed_id":str(cat.id),"cat_uid":uid})
			m._presentation_event("cat_assist",cat_ctx,{"cat_uid":uid,"breed_id":str(cat.id),"used_this_turn":int(cat.used)})

static func natural_cats(m, card, ctx):
	if personal(card) and card.owner_ids == ["0204101"] and card.type == "attack" and not ctx.get("explicit_cat_wave",false):
		assist(m,{"mode":"all_cats","times":1},ctx)

static func after_card(m, ctx):
	var layers = int(ctx.get("power_layers_before",0))
	if layers > 0 and m.result == "":
		m._execute_operations([{"op":"block","amount":layers}],{"source":"power","owner_ids":[],"power_id":"soyo_every_card_block_v1"},"power","soyo_every_card_block_v1")
	if m.night_state.transform.get("active",false): remember(m,ctx.instance)

static func has_damage(card):
	return card.get("operations",[]).any(func(op):return op.get("op","") == "damage")

static func needs_target(m, card):
	for op in card.get("operations",[]):
		if op.get("op","") in ["damage","exposed","weaken","vulnerable"] and op.get("target","enemy") == "enemy": return true
		if op.get("op","") == "cat_assist":
			if op.get("mode","") == "new_cat":
				for add_index in range(card.operations.size()):
					var add = card.operations[add_index]
					if add.get("op","") != "cat_add": continue
					if int(m.night_state.get("card_plan",{}).get("decisions",{}).get("replace:%d:0" % add_index,0)) < 0: continue
					var ident = str(add.get("breed",add.get("breed_id","white")))
					if ident != "calico": return true
			elif m.night_state.cats.any(func(cat):return cat.id != "calico" and int(cat.used) < int(breed(m,cat.id).get("turn_limit_per_slot",0))): return true
		if op.get("op","") == "cat_attack" and not m.night_state.cats.is_empty(): return true
		if op.get("op","") == "bond":
			var bond = m.bond_defs.get(str(op.get("bond_id","")),{})
			var branch = "upgraded_operations" if m._all_in(bond.get("owner_ids",[]),m.upgraded_roles) else "operations"
			if bond.get(branch,[]).any(func(effect):return effect.get("op","") == "cat_attack") and m.night_state.cats.any(func(cat):return cat.id != "calico" and int(cat.used) < int(breed(m,cat.id).get("turn_limit_per_slot",0))): return true
	if personal(card) and str(card.get("type","")) == "attack" and "0204101" in m.party:
		if card.owner_ids == ["0204101"] or (card.owner_ids == ["0202101"] and "0202101" in m.party):
			return m.night_state.cats.any(func(cat):return cat.id != "calico" and int(cat.used) < int(breed(m,cat.id).get("turn_limit_per_slot",0)))
	if personal(card):
		for bond in m.bond_defs.values():
			var owners = bond.get("owner_ids",[])
			if not m._all_in(owners,m.party): continue
			var crossed = false
			for previous in m.last_owner_ids:
				if previous != card.owner_ids[0] and previous in owners and card.owner_ids[0] in owners: crossed = true
			var branch = "upgraded_operations" if m._all_in(owners,m.upgraded_roles) else "operations"
			if crossed and bond.get(branch,[]).any(func(op):return op.get("op","") == "cat_attack"):
				return m.night_state.cats.any(func(cat):return cat.id != "calico" and int(cat.used) < int(breed(m,cat.id).get("turn_limit_per_slot",0)))
	return false

static func status_rows(m, rows):
	var result = rows.filter(func(row):return str(row.get("id","")) != "cats")
	if not m.night_state.cats.is_empty():
		var details = []
		for i in range(m.night_state.cats.size()):
			var displayed = cat_display(m,m.night_state.cats[i],i)
			details.append("第%d槽%s · 已用%d/%d" % [i+1,displayed.name,displayed.used_this_turn,displayed.turn_limit])
		result.append(m._status_row("night_cats","协同伙伴","；".join(details),"team","team",m.night_state.cats.size(),null,null,null,"battle_end",2,[]))
	for i in range(m.night_state.cats.size()):
		var cat = cat_display(m,m.night_state.cats[i],i)
		result.append(m._status_row("cat_slot:%d" % i,cat.name,cat.description+"本回合已用%d/%d次。替换保留槽已用次数。" % [cat.used_this_turn,cat.turn_limit],"role","0204101",cat.used_this_turn,null,maxi(0,cat.turn_limit-cat.used_this_turn),1,"battle_end",2,[]))
	if m.night_state.transform.get("active",false): result.append(m._status_row("soyo_transform","魔法少女形态","本场素世个人牌实际变为飞踢；连携、无色与其他角色牌保留，战后恢复。","role","0203101",null,null,null,null,"battle_end",1,[]))
	var layers = int(m.night_state.powers.get("soyo_every_card_block_v1",0))
	if layers > 0: result.append(m._status_row("soyo_every_card_block_v1","惊世一跪","此后每张牌获得%d格挡；本次刚新增层从下一张牌起生效。" % layers,"team","team",layers,null,null,null,"battle_end",2,[]))
	for i in range(m.enemies.size()):
		var turns = int(m.enemies[i].get("vulnerable",0))
		if turns > 0 and m.enemies[i].hp > 0: result.append(m._status_row("vulnerable:%d" % i,"易伤","攻击牌伤害×1.5；与看破乘算，每段最终向下取整一次。敌方阶段结束减1。","enemy",str(i),null,turns,null,turns,"after_enemy_phase",1,[]))
	return result

static func validate_state(m, state):
	var night = state.get("night_state",{})
	if not night is Dictionary or int(night.get("version",0)) != 1: return false
	for key in ["transform","originals","powers","card_plan","pending_cat","turn_types","enemy_hit_uids"]:
		if not night.get(key) is Dictionary: return false
	for key in ["cat_serial","choice_serial","status_total","status_round"]:
		if not night.get(key) is int and not night.get(key) is float: return false
		if int(night[key]) < 0: return false
	if int(night.status_total) > 12 or int(night.status_round) > (1 if int(state.get("stage",1)) == 1 else 2): return false
	if not night.get("turn_attack_uids") is Array or not night.transform.get("active") is bool: return false
	if not night.get("cats") is Array or night.cats.size() > 3: return false
	var seen = []
	for cat in night.cats:
		if not cat is Dictionary or breed(m,cat.get("id","")).is_empty() or int(cat.get("uid",0)) <= 0 or int(cat.uid) in seen or int(cat.get("used",-1)) < 0: return false
		seen.append(int(cat.uid))
	if not seen.is_empty() and int(night.cat_serial) < seen.max(): return false
	if not night.get("transform") is Dictionary or not night.get("originals") is Dictionary: return false
	if night.transform.get("active",false):
		if int(night.transform.get("source_uid",0)) <= 0 or not night.originals.has(str(int(night.transform.source_uid))): return false
		for pile_name in ["hand","draw_pile","discard_pile","exhaust_pile","power_pile"]:
			for instance in state.get(pile_name,[]):
				if soyo_personal(m.card_defs.get(str(instance.get("id","")),{})):
					var original = night.originals.get(str(int(instance.uid)),{})
					if original.get("id","") != instance.id or bool(original.get("upgraded",false)) != bool(instance.get("upgraded",false)): return false
	if state.get("pending_choice",{}).get("kind","") == "cat_replace":
		if str(night.pending_cat.get("choice_id","")) != str(state.pending_choice.get("choice_id","")) or str(state.get("_pending_action",{}).get("kind","")) != "night_card": return false
		if not night.card_plan.get("decisions") is Dictionary: return false
	var cleanup_state = night.get("status_cleanup",{})
	if not cleanup_state is Dictionary: return false
	if cleanup_state.get("phase","") == "processing":
		if not cleanup_state.get("uids") is Array or not cleanup_state.get("processed") is Array: return false
		if int(cleanup_state.get("cursor",-1)) < 0 or int(cleanup_state.cursor) > cleanup_state.uids.size() or cleanup_state.processed.size() > int(cleanup_state.cursor): return false
	return true
