class_name CombatModel
extends RefCounted

const Profiles = preload("res://scripts/content_profiles.gd")
const Night = preload("res://scripts/combat/night_rules.gd")
const NightEnemy = preload("res://scripts/combat/night_enemy_rules.gd")
## Pure battle state. All content effects use structured operations, never text parsing.

signal changed

var content = {}
var card_defs = {}
var enemy_defs = {}
var bond_defs = {}
var character_defs = {}
var relic_defs = {}
var record_defs = {}
var party = []
var trial_owner_ids = []
var hand = []
var draw_pile = []
var discard_pile = []
var exhaust_pile = []
var power_pile = []
var enemies = []
var records = []
var relics = []
var upgraded_roles = []
var hp = 70
var max_hp = 70
var block = 0
var energy = 2
var base_energy = 2
var stage = 1
var progress = 0
var balance_profile = "legacy"
var mechanics_profile = "legacy_v04"
var content_rules_profile = "legacy_v04"
var mechanics_options = {}
var resource_metrics = {}
var resource_ledger = []
var _resolution_serial = 0
var _resolution_stack = []
var _turn_formal_bond_activated = false
var _status_serial = 0
var _turn_strength_sources = []
var _counter_charge_metadata = []
var turn = 0
var strength = {}
var char_stats = {}
var result = ""
var log = []
var player_turn = true
var records_played = 0
var counter_count = 0
var counter_damage = 3
var cat_count = 0
var cat_base = 2
var cat_bonus = 0
var cat_exposed = 0
var last_owner_ids = []
var selected_uids = []
var selected_discard_uids = []
var search_choice = 0
var interactive_choices = true
var pending_choice = {}
var stats = {}
var rng = RandomNumberGenerator.new()
var _uid = 0
var _triggers = []
var _used = {}
var _active = {}
var _event_depth = 0
var _resolving = false
var _context = {}
var _turn_strength = {}
var _flat = []
var _discounts = []
var _scheduled = []
var _counter_bonus = 0
var _first_counter_bonus = 0
var _sealed_type = ""
var _last_card_type = ""
var _current_turn_card_type = ""
var _turn_owner_cards = {}
var _turn_cards = 0
var _turn_attacks = 0
var _turn_bonds = 0
var _turn_healed = false
var _first_counter_used = false
var _counter_charges = []
var _pending_action = {}
var _choice_approved = false
var _search_selected_uid = -1
var _search_plan = {}
var _deferred_choices = []
var _energy_events = []
var _energy_trace_complete = true
var night_state = {}
# Transient presentation only: independent of resource accounting, RNG, and saved state.
var presentation_events = []
var presentation_seq = 0
var presentation_epoch = 0

func _reset_presentation():
	presentation_epoch += 1
	presentation_events.clear()

func _presentation_event(kind, ctx = {}, details = {}):
	presentation_seq += 1
	var row = {"seq":presentation_seq,"epoch":presentation_epoch,"kind":str(kind),"turn":turn,"source":_source_id(ctx),"source_kind":str(ctx.get("source","effect")),"target_index":-1,"amount":0,"absorbed":0,"hp_loss":0,"resolution_id":int(ctx.get("resolution_id",0))}
	if not _resolution_stack.is_empty() and not ctx.get("_record_completed_resolution",false): row.resolution_id = int(_resolution_stack.back().id)
	row.merge(details.duplicate(true),true)
	presentation_events.append(row)
	if presentation_events.size() > 512: presentation_events.pop_front()

func setup(p_content, party_ids, deck_entries, current_hp = 70, maximum_hp = 70, p_stage = 1, relic_ids = [], record_ids = [], seed_value = 1, p_upgraded_roles = [], encounter = [], p_progress = 0):
	content = p_content
	mechanics_profile = "v05" if encounter.any(func(entry): return entry is Dictionary and str(entry.get("mechanics_profile", "legacy_v04")) == "v05") else "legacy_v04"
	# New battles use the current content; restored battles select their saved definition set.
	content_rules_profile = str(content.get("rules",{}).get("content_rules_profiles",{}).get("current","v054")) if mechanics_profile == "v05" else "legacy_v04"
	for entry in encounter:
		if entry is Dictionary and entry.has("content_rules_profile"): content_rules_profile = str(entry.content_rules_profile)
	if not Profiles.supports(content_rules_profile): return false
	if content_rules_profile == "night_v1": mechanics_profile = "v05"
	_reset_presentation()
	night_state = {}
	mechanics_options = _default_mechanics_options() if mechanics_profile == "v05" else {}
	for entry in encounter:
		if entry is Dictionary and entry.get("mechanics_options", {}) is Dictionary: mechanics_options.merge(entry.get("mechanics_options", {}), true)
	_index_definitions()
	resource_metrics.clear()
	resource_ledger.clear()
	_resolution_serial = 0
	_resolution_stack.clear()
	_turn_formal_bond_activated = false
	_status_serial = 0
	_turn_strength_sources = []
	_counter_charge_metadata = []
	party = party_ids.duplicate()
	trial_owner_ids.clear()
	upgraded_roles = p_upgraded_roles.duplicate()
	relics = relic_ids.duplicate()
	records = record_ids.duplicate()
	hp = current_hp
	max_hp = maximum_hp
	stage = p_stage
	progress = maxi(0, int(p_progress))
	balance_profile = "v04" if encounter.any(func(entry): return entry is Dictionary and str(entry.get("balance_profile", "legacy")) == "v04") else "legacy"
	base_energy = party.size() + 1
	turn = 0
	block = 0
	result = ""
	log.clear()
	hand.clear()
	draw_pile.clear()
	discard_pile.clear()
	exhaust_pile.clear()
	power_pile.clear()
	enemies.clear()
	strength.clear()
	_turn_strength.clear()
	char_stats.clear()
	_triggers.clear()
	_used.clear()
	_active.clear()
	_flat.clear()
	_discounts.clear()
	_scheduled.clear()
	last_owner_ids.clear()
	_uid = 0
	counter_count = 0
	counter_damage = 3
	_counter_bonus = 0
	_first_counter_bonus = 0
	_counter_charges.clear()
	_counter_charge_metadata.clear()
	pending_choice.clear()
	_pending_action.clear()
	_choice_approved = false
	_search_plan.clear()
	_deferred_choices.clear()
	_energy_events.clear()
	_energy_trace_complete = true
	_context.clear()
	_resolving = false
	_event_depth = 0
	cat_count = 0
	cat_base = 2
	cat_bonus = 0
	cat_exposed = 0
	_sealed_type = ""
	_last_card_type = ""
	_current_turn_card_type = ""
	stats = {"cards_played":0,"attacks":0,"skills":0,"bonds":0,"damage_dealt":0,"damage_taken":0,"healing":0,"records":0}
	rng.seed = seed_value
	for role in character_defs:
		strength[role] = 0
		_turn_strength[role] = 0
		char_stats[role] = {"cards":0,"attacks":0}
	for entry in deck_entries:
		var instance = make_card(entry)
		if card_defs.has(instance.id):
			draw_pile.append(instance)
			if instance.get("temporary",false):
				for owner in card_defs[instance.id].get("owner_ids",[]):
					if owner not in party and owner not in trial_owner_ids: trial_owner_ids.append(owner)
	_shuffle_array(draw_pile)
	var encounter_list = encounter if not encounter.is_empty() else ["0501101"]
	for entry in encounter_list:
		var ident = entry if entry is String else entry.get("id", "0501101")
		var definition = enemy_defs.get(ident, {})
		if definition.is_empty(): continue
		var enemy = definition.duplicate(true)
		var base_hp = int(definition.get("max_hp", 30))
		var hp_share = 1.0 if entry is String else clampf(float(entry.get("hp_share", 1.0)), 0.1, 3.0)
		var attack_share = 1.0 if entry is String else clampf(float(entry.get("attack_share", 1.0)), 0.1, 3.0)
		var curve = content.get("rules", {}).get("enemy_growth", {})
		var hp_rate = float(curve.get("hp_per_node", 0.075))
		var chapter_width = maxi(1, int(curve.get("nodes_per_step", 7)))
		var power_steps = int(floor(float(progress - 1) / chapter_width)) if progress > 0 else 0
		var hp_factor = 1.0 + hp_rate * (progress - 1) + float(curve.get("hp_per_step", .25)) * power_steps if progress > 0 else 1.0 + float(definition.get("hp_growth", 0.3)) * (stage - 1)
		var scaled_hp = maxi(1, int(floor(base_hp * hp_factor * hp_share + 0.5)))
		enemy.max_hp = scaled_hp if entry is String else int(entry.get("max_hp", scaled_hp))
		enemy.hp = enemy.max_hp if entry is String else int(entry.get("hp", enemy.max_hp))
		enemy.block = 0
		enemy.exposed = 0
		enemy.weaken = 0
		enemy.action_index = 0 if entry is String else maxi(0, int(entry.get("action_offset", 0)))
		enemy.phase_index = 0
		enemy.attack_share = attack_share
		enemy.intent = {}
		if balance_profile == "v04":
			enemy.normal_pool = str(entry.get("normal_pool", "easy")) if entry is Dictionary else "easy"
			_configure_v04_enemy(enemy)
		enemies.append(enemy)
	for role in party:
		var role_triggers = character_defs.get(role, {}).get("triggers", []).duplicate(true)
		if mechanics_profile == "v05" and role == "0203101":
			for trigger in role_triggers:
				if str(trigger.get("event", "")) == "player_turn_end":
					trigger["limit"] = "once_per_turn"
					if mechanics_options.get("soyo_active_heal",true): trigger["condition"] = "soyo_active_turn"
		if Night.enabled(self) and role == "0204101": role_triggers = role_triggers.filter(func(trigger):return trigger.get("event","") != "owner_attack")
		_install_triggers(role_triggers, "character:" + role, "passive", role)
	for ident in bond_defs:
		var bond = bond_defs[ident]
		if _all_in(bond.get("owner_ids", []), party):
			_install_triggers(bond.get("triggers", []), "bond:" + ident, "bond")
			if mechanics_profile == "v05" and ident == "0307101" and mechanics_options.get("anon_taki_next_strength",true):
				_install_triggers([{"event":"counter","limit":"once_per_turn","operations":[{"op":"strength","amount":1,"owner_id":"0202101","duration":"turn","when":"next_turn_start"}]}], "bond:0307101:next_strength", "bond")
	for ident in relics:
		_install_triggers(relic_defs.get(ident, {}).get("triggers", []), "relic:" + ident, "relic")
	player_turn = true
	if Night.enabled(self):
		Night.initialize(self)
		NightEnemy.initialize(self)
	_event("battle_start", {})
	_start_turn()
	_note("战斗开始：全队共享生命，角色力量分别结算。")
	_check_result()
	changed.emit()

func _default_mechanics_options():
	return {"block_resolution":true,"soyo_active_heal":true,"anon_soyo_energy_limit":1,"anon_soyo_draw_limit":2,"anon_taki_next_strength":true,"action_budget":true}

func _index_definitions():
	for category in ["cards", "characters", "bonds", "relics", "records", "enemies"]:
		var target = {"cards":card_defs,"characters":character_defs,"bonds":bond_defs,"relics":relic_defs,"records":record_defs,"enemies":enemy_defs}[category]
		target.clear()
		for entry in content.get(category, []):
			if not Profiles.enabled(entry,content_rules_profile): continue
			target[entry.id] = Profiles.definition(entry,content_rules_profile)

func get_night_presentation():
	return Night.presentation(self) if Night.enabled(self) else {}

func choose_cat_slot(slot, choice_id):
	return Night.choose(self,slot,choice_id) if Night.enabled(self) else false

func card_needs_target(card):
	return Night.needs_target(self,card) if Night.enabled(self) else false

func card_unavailable_reason(index):
	if index < 0 or index >= hand.size(): return "卡牌已不在当前手牌。"
	return Night.unavailable_reason(self,get_card(hand[index]),index) if Night.enabled(self) else ""

func _v05_blocks():
	return mechanics_profile == "v05" and bool(mechanics_options.get("block_resolution",true))

func make_card(entry):
	_uid += 1
	if entry is String:
		var instance = {"uid":_uid,"id":entry,"upgraded":false,"temporary":false}
		if Night.enabled(self): Night.remember(self,instance)
		return instance
	var instance = entry.duplicate(true)
	instance.uid = _uid
	if not instance.has("upgraded"): instance.upgraded = false
	if not instance.has("temporary"): instance.temporary = false
	if Night.enabled(self): Night.remember(self,instance)
	return instance

func get_card(instance):
	var ident = instance if instance is String else instance.get("id", "")
	var definition = card_defs.get(ident, {}).duplicate(true)
	if definition.is_empty(): return {}
	if not definition.has("description"): definition.description = definition.get("source_description", "")
	if instance is Dictionary and instance.get("upgraded", false):
		definition.name += "+"
		definition.operations = definition.get("upgrade_operations", definition.get("operations",[])).duplicate(true)
		definition.cost = int(definition.get("cost_upgraded",definition.get("cost",0)))
		definition.description = definition.get("description_upgraded",definition.description)
	if Night.enabled(self): definition = Night.effective_card(self,definition,instance)
	definition.base_cost = int(definition.get("cost", 0))
	definition.cost = _card_cost(definition)
	return definition

func can_play(hand_index):
	if not player_turn or result != "" or _resolving or not pending_choice.is_empty(): return false
	if hand_index < 0 or hand_index >= hand.size(): return false
	var card = get_card(hand[hand_index])
	if Night.enabled(self) and not Night.unavailable_reason(self,card,hand_index).is_empty(): return false
	return not card.is_empty() and card.cost <= energy and card.get("type", "") != _sealed_type

func play_card(hand_index, target_index = 0, caster_id = ""):
	if not pending_choice.is_empty(): return false
	if not can_play(hand_index): return false
	var instance = hand[hand_index]
	var card = get_card(instance)
	if Night.enabled(self):
		if Night.prepare_card(self,card,{"kind":"card","index":hand_index,"target":target_index,"caster":caster_id},int(instance.uid)): return false
		if Night.needs_target(self,card) and (target_index < 0 or target_index >= enemies.size() or int(enemies[target_index].hp) <= 0): return false
	if interactive_choices and not _choice_approved and selected_uids.is_empty():
		if _request_choice(card.get("operations",[]),{"kind":"card","index":hand_index,"target":target_index,"caster":caster_id},instance.uid): return false
	_choice_approved = false
	var target = target_index if Night.enabled(self) else _valid_target(target_index)
	var caster = _choose_caster(card, caster_id)
	_resolving = true
	_presentation_event("card_play",{"source":"card","card":card},{"card_id":str(card.id),"card_uid":int(instance.uid),"cost":int(card.cost),"caster_id":str(caster),"target_index":target,"amount":1})
	energy -= card.cost
	_record_energy_change(-int(card.cost), str(card.name), "cost")
	_consume_discount(card)
	hand.remove_at(hand_index)
	_context = {"source":"card","card":card,"instance":instance,"target":target,"caster":caster,"owner_ids":card.get("owner_ids", []),"block_before_play":block,"exposed_snapshot":[],"flat_current":0,"amp_current":0.0,"exhaust":false,"bond_ids":[],"damage_segments":0,"target_enemy_uid":int(enemies[target].get("enemy_uid",target+1)) if target >= 0 and target < enemies.size() else -1}
	for enemy in enemies: _context.exposed_snapshot.append(int(enemy.exposed))
	if Night.enabled(self):
		if card.get("category","") == "special_combo" or not card.get("personal_eligible",true): _context.owner_ids = []
		Night.before_card(self,card,_context)
		NightEnemy.before_card(self,card,_context)
	_turn_cards += 1
	stats.cards_played += 1
	for owner in _context.get("owner_ids", []):
		_turn_owner_cards[owner] = int(_turn_owner_cards.get(owner, 0)) + 1
		if char_stats.has(owner): char_stats[owner].cards += 1
	if card.type == "attack":
		_turn_attacks += 1
		stats.attacks += 1
		for owner in _context.get("owner_ids", []):
			if char_stats.has(owner): char_stats[owner].attacks += 1
		var modifiers_eligible = not Night.enabled(self) or (Night.has_damage(card) and Night.attack_modifiers(card))
		if modifiers_eligible and not card.get("no_relic_attack", false): _event("before_attack", _context)
		for entry in (_flat if modifiers_eligible else []):
			if entry.get("owner_id", "") == "" or entry.get("owner_id") in card.get("owner_ids", []):
				_context.flat_current += int(entry.amount)
		if modifiers_eligible: _flat = _flat.filter(func(entry): return entry.get("owner_id", "") != "" and entry.get("owner_id") not in card.get("owner_ids", []))
	if card.type == "skill": stats.skills += 1
	_note("打出「%s」 · %d能量" % [card.name, card.cost])
	_execute_operations(card.get("operations", []), _context, "card", str(card.id), true)
	if not pending_choice.is_empty() and _pending_action.get("kind","")=="draw_discard":
		_context={}
		_resolving=false
		changed.emit()
		return true
	return _finish_card_resolution(card,instance)

func _finish_card_resolution(card,instance):
	# Character attacks finish before Anon's strength gain. Cats resolve once per card.
	if result == "" and card.type == "attack":
		if Night.enabled(self): Night.natural_cats(self,card,_context)
		if not Night.enabled(self) or card.get("personal_eligible",true): _event("owner_attack", _context)
		if not Night.enabled(self) or Night.attack_modifiers(card): _event("after_attack", _context)
	if result == "":
		if not Night.enabled(self) or card.get("personal_eligible",true): _event("owner_card_played", _context)
		if card.type == "skill": _event("skill_played", _context)
		if card.type == "power": _event("power_played", _context)
		if card.cost == 0: _event("zero_cost_played", _context)
		for owner in _context.get("owner_ids", []):
			if owner in last_owner_ids:
				var owner_context = _context.duplicate()
				owner_context.owner_ids = [owner]
				_event("same_owner_two_cards", owner_context)
		_resolve_links(card, _context)
	if Night.enabled(self): Night.after_card(self,_context)
	if card.type == "power": power_pile.append(instance)
	elif _context.get("exhaust", false): exhaust_pile.append(instance)
	else: discard_pile.append(instance)
	_current_turn_card_type = card.type
	if Night.enabled(self):
		if _context.get("exhaust",false): NightEnemy.status_exhausted(self,instance)
		NightEnemy.after_card(self,_context)
		NightEnemy.refresh(self)
	_context = {}
	_resolving = false
	_check_result()
	_check_cost_lock()
	changed.emit()
	return true

func use_record(record_index, target_index = 0, caster_id = ""):
	if not pending_choice.is_empty(): return false
	if not player_turn or _resolving or result != "" or records_played >= 1: return false
	if record_index < 0 or record_index >= records.size(): return false
	var definition = record_defs.get(records[record_index], {})
	if definition.is_empty(): return false
	if interactive_choices and not _choice_approved and selected_uids.is_empty() and selected_discard_uids.is_empty():
		if _request_choice(definition.get("operations",[]),{"kind":"record","index":record_index,"target":target_index,"caster":caster_id}): return false
	_choice_approved = false
	var caster = caster_id if caster_id in party else (party[0] if not party.is_empty() else "")
	var ctx = {"source":"record","target":_valid_target(target_index),"caster":caster,"owner_ids":[],"record":definition}
	for operation in definition.get("operations", []):
		if operation.get("op") == "recover" and discard_pile.is_empty(): return false
		if operation.get("op") == "search" and draw_pile.is_empty() and discard_pile.is_empty(): return false
		if operation.get("op") in ["redraw", "retain"] and hand.is_empty(): return false
	_resolving = true
	records.remove_at(record_index)
	records_played += 1
	stats.records += 1
	_note("播放唱片「%s」" % definition.name)
	_execute_operations(definition.get("operations", []), ctx, "record", str(definition.id))
	_event("record_played", ctx)
	_resolving = false
	_check_result()
	changed.emit()
	return true

func damage_preview(hand_index, target_index = 0, caster_id = ""):
	if hand_index < 0 or hand_index >= hand.size(): return 0
	var card = get_card(hand[hand_index])
	var target = _valid_target(target_index)
	var ctx = {"source":"card","card":card,"target":target,"caster":_choose_caster(card,caster_id),"owner_ids":card.get("owner_ids", []),"block_before_play":block,"flat_current":0,"amp_current":0.0,"damage_segments":0,"exposed_snapshot":[],"preview":true}
	for enemy in enemies: ctx.exposed_snapshot.append(int(enemy.exposed))
	for entry in (_flat if not Night.enabled(self) or Night.attack_modifiers(card) else []):
		if entry.get("owner_id", "") == "" or entry.get("owner_id") in card.get("owner_ids", []): ctx.flat_current += int(entry.amount)
	if card.get("type","") == "attack" and not card.get("no_relic_attack",false):
		for trigger in _triggers:
			if trigger.get("event","") != "before_attack": continue
			var owner = trigger.get("owner_id",trigger.get("_owner",""))
			if owner != "" and owner not in card.get("owner_ids",[]): continue
			var limit = trigger.get("limit","every")
			var key = str(trigger._key) + (":turn:%d" % turn if limit == "once_per_turn" else ":battle")
			if limit != "every" and _used.has(key): continue
			if limit == "first_turn" and turn != 1: continue
			for operation in trigger.get("operations",[]):
				if operation.get("op","") == "flat_current": ctx.flat_current += int(operation.amount)
				if operation.get("op","") == "amp_current": ctx.amp_current += float(operation.amount)
	var total = 0
	for operation in card.get("operations", []):
		if operation.get("op") != "damage": continue
		if operation.has("condition") and not operation.has("bonus") and not _condition(operation.condition, ctx): continue
		for hit in range(int(operation.get("hits", 1))):
			total += _damage_value(operation, ctx, target, int(ctx.damage_segments) == 0)
			ctx.damage_segments += 1
	return total

func end_turn():
	if Night.enabled(self): NightEnemy.end_turn(self); return
	if not player_turn or result != "" or _resolving or not pending_choice.is_empty(): return
	_presentation_event("turn_end",{"source":"player"},{"amount":1})
	_resolving = true
	_event("player_turn_end", {})
	if Night.enabled(self) and result == "": NightEnemy.player_turn_end(self)
	if result == "":
		var retained = []
		for card in hand:
			if int(card.get("retain_until", 0)) >= turn + 1: retained.append(card)
			else: discard_pile.append(card)
		hand = retained
		player_turn = false
		_sealed_type = ""
		for enemy in enemies:
			if result != "": break
			if int(enemy.hp) <= 0: continue
			if Night.enabled(self): _set_intent(enemy)
			var action = enemy.intent.duplicate(true)
			enemy.block = 0
			if action.get("op") in ["attack", "mimic"]:
				_enemy_attack(enemy, action)
			elif action.get("op") == "block":
				enemy.block += int(action.get("amount", 0))
				_note("%s 获得%d格挡" % [enemy.name, action.amount])
			elif action.get("op") == "seal":
				_sealed_type = action.get("card_type", "skill")
				_note("%s：下回合技能牌被封印" % enemy.name)
			elif Night.enabled(self): NightEnemy.execute(self,enemy,action)
			if Night.enabled(self): NightEnemy.after_action(enemy,action)
			enemy.action_index = int(enemy.action_index) + 1
			_check_result()
	# Round expiry follows all enemy actions and responses, never each attack card.
	for enemy in enemies:
		enemy.exposed = maxi(0, int(enemy.exposed) - 1)
		if Night.enabled(self): enemy.vulnerable = maxi(0,int(enemy.get("vulnerable",0))-1)
	_last_card_type = _current_turn_card_type
	for role in _turn_strength:
		strength[role] = int(strength.get(role, 0)) - int(_turn_strength[role])
		_turn_strength[role] = 0
	counter_count = 0
	_counter_charges.clear()
	_counter_charge_metadata.clear()
	_counter_bonus = 0
	_first_counter_bonus = 0
	_flat.clear()
	_discounts.clear()
	_resolving = false
	_check_result()
	if result == "": _start_turn()
	changed.emit()

func export_battle():
	return {"hp":hp,"max_hp":max_hp,"records":records.duplicate(),"result":result,"stats":stats.duplicate(true),"log":log.duplicate()}

func get_status_summary():
	if mechanics_profile=="v05":
		var rows = _get_v05_status_summary()
		return Night.status_rows(self,rows) if Night.enabled(self) else rows
	var summary = []
	if "0203101" in party:
		var healing = _soyo_end_heal_amount()
		summary.append({"name":"素世 · 回合末治疗","value":healing,"description":"每个玩家回合结束时回复%d点生命；本局保留旧角色规则。" % healing})
	if balance_profile == "v04":
		summary.append({"name":"演出升温", "description":"普通敌人从第4回合、精英从第7回合、首领从第9回合起逐轮增强攻击。普通敌人每轮增强2点，其余每轮增强1点；多段攻击将整次行动的成长分配到各段。"})
	for entry in _flat:
		var owner = str(entry.get("owner_id",""))
		var label = _role_name(owner) if owner!="" else "全队"
		summary.append({"name":"%s · 下次攻击+%d" % [label,int(entry.amount)],"description":"下一张符合归属的攻击牌，仅第一段基础伤害增加%d；本回合有效。" % int(entry.amount)})
	for entry in _discounts:
		var filter_name = "角色牌" if entry.get("filter","")=="role" else "卡牌"
		summary.append({"name":"%s减费%d" % [filter_name,int(entry.amount)],"description":"下%d张符合条件的%s费用减少%d，最低0；本回合有效。" % [int(entry.get("uses",1)),filter_name,int(entry.amount)]})
	if _sealed_type!="":
		var type_name = {"attack":"攻击牌","skill":"技能牌","power":"能力牌"}.get(_sealed_type,_sealed_type)
		summary.append({"name":"封印 · "+str(type_name),"description":"本玩家回合不能打出%s；本回合结束后解除。" % type_name})
	if counter_count>0 or _counter_bonus>0 or (_first_counter_bonus>0 and not _first_counter_used):
		var values = []
		for charge in _counter_charges: values.append(str(int(charge)+_counter_bonus))
		var first = "；本回合首次反击再+%d" % _first_counter_bonus if _first_counter_bonus>0 and not _first_counter_used else ""
		summary.append({"name":"反击 · 剩余%d次" % counter_count,"description":"每次敌人完整攻击行动后消耗1次，格挡也可触发；待用伤害：%s%s。敌人行动结束后清除本轮次数和加成。" % ["、".join(values) if not values.is_empty() else str(counter_damage+_counter_bonus),first]})
	if cat_count>0 or cat_bonus>0 or cat_exposed>0:
		var text = "当前白猫基础协同伤害%d。" % cat_base
		if cat_bonus>0: text += "下一次读取白猫属性的协同额外+%d，只消耗一次。" % cat_bonus
		if cat_exposed>0: text += "下次白猫协同对目标施加%d层看破。" % cat_exposed
		summary.append({"name":"白猫协同%s" % (" · 下次+%d" % cat_bonus if cat_bonus>0 else ""),"description":text})
	for role in _turn_strength:
		if int(_turn_strength[role])>0:
			summary.append({"name":"%s · 临时力量+%d" % [_role_name(role),int(_turn_strength[role])],"description":"当前总力量%d；仅临时来源在本轮到期撤销，其他来源保留。" % int(strength.get(role,0))})
	for instance in power_pile:
		var definition = get_card(instance)
		var states = []
		var prefix = "power:%s:%d:" % [instance.id,int(instance.uid)]
		for trigger in _triggers:
			if str(trigger._key).begins_with(prefix): states.append(_trigger_readiness(trigger))
		summary.append({"name":"能力 · "+str(definition.get("name",instance.id)),"description":str(definition.get("description",""))+"\n"+"；".join(states)})
	for trigger in _triggers:
		if trigger.get("_source","")!="relic" or trigger.get("event","") not in ["before_attack","before_counter","before_cat_attack","before_enemy_attack","before_hp_loss"]: continue
		var parts = str(trigger._key).split(":")
		var definition = relic_defs.get(parts[1],{}) if parts.size()>1 else {}
		summary.append({"name":str(definition.get("name","遗物效果"))+" · "+_trigger_readiness(trigger),"description":str(definition.get("source_description",""))})
	if not _scheduled.is_empty():
		var resources = []
		for operation in _scheduled:
			var label = {"block":"格挡","energy":"能量","draw":"抽牌","heal":"生命","strength":"临时力量"}.get(operation.get("op",""),operation.get("op","效果"))
			if operation.get("op","")=="strength": label = _role_name(str(operation.get("owner_id","")))+" · "+label
			resources.append("%s+%d" % [label,int(operation.get("amount",0))])
		summary.append({"name":"下回合开始 · 待结算","description":"、".join(resources)})
	if not trial_owner_ids.is_empty():
		var names = []
		for role in trial_owner_ids:names.append(_role_name(role))
		summary.append({"name":"试演连携 · "+"、".join(names),"description":"借牌可参与相邻角色连携；未入队角色不启用被动、不增加基础能量。"})
	return summary

func _trigger_readiness(trigger):
	var limit = str(trigger.get("limit","every"))
	if limit=="every": return "持续生效"
	if limit=="first_turn" and turn!=1: return "首回合效果已结束"
	var key = str(trigger._key) + (":turn:%d" % turn if limit=="once_per_turn" else ":battle")
	var scope = "本回合" if limit=="once_per_turn" else "本场"
	return scope+("已触发" if _used.has(key) else "待触发")

func save_state():
	# Definitions are reconstructed from the content file. Only live battle data is stored.
	var state = {"version":1,"source_hash":content.get("source",{}).get("sha256",""),"rng_seed":str(rng.seed),"rng_state":str(rng.state)}
	for field in _saved_fields():
		if field == "night_state" and content_rules_profile != "night_v1": continue
		var value = get(field)
		state[field] = _normalize_json_value(value)
	return state

func restore_state(p_content, state):
	if not state is Dictionary or int(state.get("version",0)) != 1: return false
	balance_profile = "legacy"
	night_state = {}
	mechanics_profile = str(state.get("mechanics_profile","legacy_v04"))
	content_rules_profile = str(state.get("content_rules_profile","v05" if mechanics_profile == "v05" else "legacy_v04"))
	if not Profiles.supports(content_rules_profile): return false
	if content_rules_profile == "night_v1" and mechanics_profile != "v05": return false
	mechanics_options = state.get("mechanics_options",_default_mechanics_options() if mechanics_profile=="v05" else {}).duplicate(true)
	resource_metrics = {}
	resource_ledger = []
	_resolution_serial = 0
	_resolution_stack = []
	_turn_formal_bond_activated = false
	_status_serial = 0
	_turn_strength_sources = []
	_counter_charge_metadata = []
	_energy_events = []
	_energy_trace_complete = state.has("_energy_events")
	for required in ["party","hand","draw_pile","discard_pile","exhaust_pile","power_pile","enemies","strength","_triggers","rng_seed","rng_state"]:
		if not state.has(required): return false
	if not state.rng_seed is String or not state.rng_state is String: return false
	for field in _saved_fields():
		if not state.has(field): continue
		var expected = get(field)
		var value = state[field]
		if expected is Dictionary and not value is Dictionary: return false
		if expected is Array and not value is Array: return false
		if expected is bool and not value is bool: return false
		if expected is String and not value is String: return false
		if expected is int and not (value is int or value is float): return false
	content = p_content
	_index_definitions()
	if not state.party is Array or state.party.is_empty(): return false
	for role in state.party:
		if not character_defs.has(role): return false
	var seen = {}
	var highest_uid = 0
	for pile_name in ["hand","draw_pile","discard_pile","exhaust_pile","power_pile"]:
		if not state[pile_name] is Array: return false
		for card in state[pile_name]:
			if not card is Dictionary or not card_defs.has(card.get("id","")): return false
			var ident = int(card.get("uid",0))
			if ident <= 0 or seen.has(ident): return false
			seen[ident] = true
			highest_uid = maxi(highest_uid,ident)
	if int(state.get("_uid",0)) < highest_uid: return false
	if not state.enemies is Array or state.enemies.is_empty(): return false
	for enemy in state.enemies:
		if not enemy is Dictionary or not enemy_defs.has(enemy.get("id","")): return false
		if int(enemy.get("hp",-1)) < 0 or int(enemy.get("max_hp",0)) < int(enemy.get("hp",0)): return false
	if int(state.get("max_hp",0)) < 1 or int(state.get("hp",-1)) < 0 or int(state.get("hp",0)) > int(state.get("max_hp",0)): return false
	if Night.enabled(self) and not Night.validate_state(self,state): return false
	_reset_presentation()
	for field in _saved_fields():
		if not state.has(field): continue
		set(field,_normalize_json_value(state[field]))
	for field in ["hp","max_hp","block","energy","base_energy","stage","progress","turn","records_played","counter_count","counter_damage","cat_count","cat_base","cat_bonus","cat_exposed","search_choice","_uid","_counter_bonus","_first_counter_bonus","_turn_cards","_turn_attacks","_turn_bonds","_search_selected_uid"]:
		set(field,int(get(field)))
	for pile in [hand,draw_pile,discard_pile,exhaust_pile,power_pile]:
		for card in pile:
			card.uid = int(card.uid)
			if card.has("retain_until"): card.retain_until = int(card.retain_until)
	for enemy in enemies:
		for field in ["hp","max_hp","block","exposed","weaken","action_index"]:
			if enemy.has(field): enemy[field] = int(enemy[field])
	_normalize_v05_live_triggers()
	rng.seed = str(state.rng_seed).to_int()
	rng.state = str(state.rng_state).to_int()
	_resolving = false
	_event_depth = 0
	_active.clear()
	_context.clear()
	for enemy in enemies: _set_intent(enemy)
	return true

func _saved_fields():
	return ["night_state","party","trial_owner_ids","hand","draw_pile","discard_pile","exhaust_pile","power_pile","enemies","records","relics","upgraded_roles","hp","max_hp","block","energy","base_energy","stage","progress","balance_profile","mechanics_profile","content_rules_profile","mechanics_options","resource_metrics","resource_ledger","_resolution_serial","_resolution_stack","_turn_formal_bond_activated","_status_serial","_turn_strength_sources","_counter_charge_metadata","turn","strength","char_stats","result","log","player_turn","records_played","counter_count","counter_damage","cat_count","cat_base","cat_bonus","cat_exposed","last_owner_ids","selected_uids","selected_discard_uids","search_choice","interactive_choices","pending_choice","stats","_uid","_triggers","_used","_turn_strength","_flat","_discounts","_scheduled","_counter_bonus","_first_counter_bonus","_sealed_type","_last_card_type","_current_turn_card_type","_turn_owner_cards","_turn_cards","_turn_attacks","_turn_bonds","_turn_healed","_first_counter_used","_counter_charges","_pending_action","_choice_approved","_search_selected_uid","_search_plan","_deferred_choices","_energy_events","_energy_trace_complete"]

func _normalize_json_value(value):
	# Godot JSON parses all numbers as floats; normalize integral IDs/counts recursively.
	if value is Dictionary:
		var normalized = {}
		for key in value: normalized[str(key)] = _normalize_json_value(value[key])
		return normalized
	if value is Array:
		var normalized = []
		for entry in value: normalized.append(_normalize_json_value(entry))
		return normalized
	if value is float and is_finite(value) and absf(value) < 9007199254740991.0 and value == floor(value): return int(value)
	return value

func _start_turn():
	turn += 1
	if Night.enabled(self):
		Night.start_turn(self)
		NightEnemy.start_turn(self)
	block = 0
	energy = base_energy
	_energy_events.clear()
	_energy_trace_complete = true
	_record_resource("energy_reset",{"source":"system"},{"amount":base_energy})
	player_turn = true
	records_played = 0
	_turn_owner_cards.clear()
	_turn_cards = 0
	_turn_attacks = 0
	_turn_bonds = 0
	_turn_healed = false
	_turn_formal_bond_activated = false
	_turn_strength_sources.clear()
	_first_counter_used = false
	_current_turn_card_type = ""
	last_owner_ids.clear()
	_note("—— 第%d回合 · 能量%d ——" % [turn, energy])
	var queued = _scheduled.duplicate(true)
	_scheduled.clear()
	for operation in queued:
		_execute_operations([operation], {"source":"scheduled","target":_first_living_enemy(),"owner_ids":[],"energy_origin":operation.get("_source_origin","")}, "scheduled",str(operation.get("_source_origin","queued")))
	_draw(5)
	_event("turn_start", {})
	if turn == 1: _event("opening_draw", {})
	for enemy in enemies:
		_advance_enemy_phase(enemy)
		_set_intent(enemy)
	_check_result()
	_check_cost_lock()

func _apply(operation, ctx):
	if operation.has("when") and operation.when == "next_turn_start":
		if operation.has("condition") and not _condition(operation.condition,ctx): return
		var scheduled = operation.duplicate(true)
		scheduled.erase("when")
		scheduled.erase("condition")
		if str(operation.get("op", "")) == "energy":
			scheduled["_energy_label"] = _energy_source_name(ctx)
		if mechanics_profile == "v05":
			scheduled["_source_origin"] = _source_id(ctx)
			_record_resource("scheduled",ctx,{"operation":str(operation.get("op","")),"amount":int(operation.get("amount",0)),"owner_id":str(operation.get("owner_id",""))})
		_scheduled.append(scheduled)
		return
	if operation.has("condition") and not operation.has("bonus") and not _condition(operation.condition, ctx): return
	if Night.enabled(self) and Night.apply(self,operation,ctx): return
	var amount = int(operation.get("amount", 0))
	var target = int(ctx.get("target", _first_living_enemy()))
	var source_kind = ctx.get("source", "effect")
	match operation.get("op", ""):
		"damage":
			var targets = range(enemies.size()) if operation.get("target", "enemy") == "all_enemies" else [target]
			for enemy_index in targets:
				for hit in range(int(operation.get("hits", 1))):
					if enemy_index < 0 or enemy_index >= enemies.size() or int(enemies[enemy_index].hp) <= 0: break
					var damage = _damage_value(operation, ctx, enemy_index, int(ctx.get("damage_segments", 0)) == 0)
					_deal_enemy_damage(enemy_index, damage, ctx.get("card", {}).get("name", "直接伤害"),ctx,hit)
					ctx.damage_segments = int(ctx.get("damage_segments", 0)) + 1
		"block":
			_gain_block(amount, source_kind,ctx)
		"block_event_bonus":
			ctx.block_bonus = int(ctx.get("block_bonus",0)) + amount
			_record_resource("block_modifier",ctx,{"amount":amount})
		"draw": _draw(amount,source_kind,ctx)
		"draw_discard":
			_draw(int(operation.get("draw",amount)),source_kind,ctx)
			var required=mini(maxi(0,amount),hand.size())
			if required>0:
				if interactive_choices:
					pending_choice={"kind":"discard_after_draw","title":"抽牌已完成 · 选择要弃置的牌","candidates":hand.duplicate(true),"min":required,"max":required,"allow_cancel":false}
					_pending_action={"kind":"draw_discard","context":ctx.duplicate(true),"remaining_operations":[]}
				else:
					var choices=_choose_hand(required)
					for choice in choices:
						hand.erase(choice)
						discard_pile.append(choice)
					_record_resource("discard",ctx,{"amount":choices.size()})
					_event("effect_discard",ctx)
		"heal": _heal(amount,ctx)
		"energy":
			energy += amount
			var energy_label = str(operation.get("_energy_label", _energy_source_name(ctx)))
			_record_energy_change(amount, energy_label, str(source_kind),ctx)
			_note("%s：能量%+d（剩余%d）" % [energy_label, amount, energy])
		"strength":
			var owner = operation.get("owner_id", ctx.get("caster", ""))
			if operation.get("target", "") == "owner": owner = ctx.get("trigger_owner", ctx.get("caster", ""))
			if owner != "":
				strength[owner] = int(strength.get(owner,0)) + amount
				if operation.get("duration", "") == "turn": _turn_strength[owner] = int(_turn_strength.get(owner,0)) + amount
				if mechanics_profile=="v05" and operation.get("duration","")=="turn":
					var source=_status_source(ctx,"after_enemy_phase",1)
					source.amount=amount
					source.owner_id=str(owner)
					_turn_strength_sources.append(source)
				_note("%s 力量+%d" % [_role_name(owner),amount])
				_record_resource("strength",ctx,{"owner_id":str(owner),"amount":amount,"temporary":operation.get("duration","")=="turn"})
		"exposed":
			if Night.enabled(self) and operation.get("target", "") == "all_enemies":
				for enemy_index in range(enemies.size()):
					if int(enemies[enemy_index].get("hp",0)) <= 0: continue
					var single = operation.duplicate(true)
					single.target = "enemy"
					var single_context = ctx.duplicate(true)
					single_context.target = enemy_index
					_apply(single,single_context)
				return
			if operation.get("selection", "") != "": target = _random_enemy(operation.get("selection", "") == "random_elite_priority")
			if target >= 0 and target < enemies.size():
				enemies[target].exposed = mini(3, int(enemies[target].exposed) + amount)
				_note("%s 看破%d层" % [enemies[target].name,enemies[target].exposed])
		"weaken":
			if target >= 0 and target < enemies.size():
				enemies[target].weaken = int(enemies[target].get("weaken",0)) + amount
				if mechanics_profile=="v05" and mechanics_options.get("action_budget",true): _set_intent(enemies[target])
		"flat": _flat.append(_tag_status_effect(operation,ctx))
		"flat_current": ctx.flat_current = int(ctx.get("flat_current",0)) + amount
		"amp_current": ctx.amp_current = float(ctx.get("amp_current",0.0)) + float(operation.get("amount",0.0))
		"counter":
			counter_count += amount
			_record_resource("counter_charges",ctx,{"amount":amount})
			for i in range(amount):
				_counter_charges.append(int(operation.get("damage",counter_damage)))
				if mechanics_profile=="v05": _counter_charge_metadata.append({"damage":int(operation.get("damage",counter_damage)),"source":_status_source(ctx,"after_enemy_phase",1)})
			if mechanics_profile=="v05" and _counter_charge_metadata.size()==_counter_charges.size():
				_counter_charge_metadata.sort_custom(func(a,b):return int(a.damage)>int(b.damage))
				_counter_charges=_counter_charge_metadata.map(func(entry):return int(entry.damage))
			else:
				_counter_charges.sort()
				_counter_charges.reverse()
		"counter_damage": _counter_bonus += amount
		"counter_damage_current": ctx.counter_damage = int(ctx.get("counter_damage",0)) + amount
		"counter_first_bonus": _first_counter_bonus += amount
		"cats": cat_count += amount
		"cat_bonus": cat_bonus += amount
		"cat_base_bonus": cat_base += amount
		"cat_exposed": cat_exposed += amount
		"cat_bonus_current": ctx.cat_bonus_current = int(ctx.get("cat_bonus_current",0)) + amount
		"cat_attack": _cat_attack(operation, ctx)
		"discard":
			var choices = _choose_hand(amount)
			for card in choices:
				hand.erase(card)
				discard_pile.append(card)
			_record_resource("discard",ctx,{"amount":choices.size()})
			if not choices.is_empty() and source_kind in ["card","power"]: _event("effect_discard", ctx)
		"redraw":
			var choices = _choose_hand(amount,operation.has("max_amount"))
			for card in choices: hand.erase(card)
			if operation.get("return_to","") == "draw":
				draw_pile.append_array(choices)
				if operation.get("shuffle_before_draw",false): _shuffle_array(draw_pile)
				_draw(choices.size(),source_kind,ctx)
			else:
				_draw(choices.size(),source_kind,ctx)
				discard_pile.append_array(choices)
			if not choices.is_empty() and source_kind in ["card","power"] and operation.get("return_to","") != "draw": _event("effect_discard", ctx)
		"retain":
			for card in _choose_hand(amount,true): card.retain_until = turn + 1
		"recover":
			var pool = discard_pile.duplicate()
			if not selected_discard_uids.is_empty():
				pool.sort_custom(func(a,b): return (1 if a.uid in selected_discard_uids else 0) > (1 if b.uid in selected_discard_uids else 0))
			for i in range(mini(amount,pool.size())):
				var card = pool[i]
				discard_pile.erase(card)
				hand.append(card)
			selected_discard_uids.clear()
		"search":
			var available = []
			var shuffle_events = 0
			var plan = _search_plan if not _search_plan.is_empty() else _simulate_search(amount)
			available = plan.choices.duplicate()
			draw_pile = plan.draw.duplicate()
			discard_pile = plan.discard.duplicate()
			rng.state = str(plan.rng_state).to_int()
			shuffle_events = plan.shuffles
			_search_plan.clear()
			if not available.is_empty():
				var chosen_index = clampi(search_choice,0,available.size()-1)
				for i in range(available.size()):
					if available[i].uid == _search_selected_uid: chosen_index = i
				var chosen = available.pop_at(chosen_index)
				hand.append(chosen)
				available.reverse()
				draw_pile.append_array(available)
			if source_kind != "record":
				for i in range(shuffle_events): _event("shuffle",{"source":source_kind,"owner_ids":[]})
			search_choice = 0
			_search_selected_uid = -1
		"generate":
			for i in range(mini(amount,20)):
				var generated = make_card(str(operation.get("card_id","")))
				generated.temporary = true
				if card_defs.has(generated.id): hand.append(generated)
			_note("生成%d张「%s」" % [amount,card_defs.get(operation.get("card_id",""),{}).get("name","衍生牌")])
		"exhaust": ctx.exhaust = true
		"cost_reduction": _discounts.append(_tag_status_effect(operation,ctx))
		"power":
			var instance_uid = ctx.get("instance",{}).get("uid",0)
			_install_triggers([operation],"power:%s:%d" % [ctx.get("card",{}).get("id",""),instance_uid],"power",str(operation.get("owner_id","")))
		"bond": _activate_bond(str(operation.get("bond_id","")),ctx)
		"max_hp": max_hp += amount
		"reduce_hp_loss": ctx.hp_loss = maxi(0,int(ctx.get("hp_loss",0))-amount)
		"reduce_attack": ctx.attack_amount = maxi(0,int(ctx.get("attack_amount",0))-amount)
		"reward_card", "reward_candidates": pass # Run rewards are owned by RunController.
		_: _note("未识别效果：%s" % operation.get("op",""))

func _damage_value(operation, ctx, target, first_segment):
	var base = int(operation.get("amount",0))
	if operation.get("value_from","") == "block": base += block
	if operation.has("bonus") and _condition(operation.get("condition",""),ctx): base += int(operation.bonus)
	var scale_value = 0
	match operation.get("scale", ""):
		"target_exposed": scale_value = int(enemies[target].exposed) if target >= 0 and target < enemies.size() else 0
		"turn_owner_cards":
			scale_value = int(_turn_owner_cards.get(operation.get("scale_owner",""),0))
			if ctx.get("preview",false) and operation.get("scale_owner","") in ctx.get("owner_ids",[]): scale_value += 1
		"turn_bonds": scale_value = _turn_bonds
	base += scale_value * int(operation.get("scale_amount",0))
	if operation.get("fixed",false) or ctx.get("source","") == "record": return maxi(0,base)
	var caster = str(ctx.get("caster",""))
	var card_owners = ctx.get("card",{}).get("owner_ids",[])
	if not card_owners.is_empty(): base += int(strength.get(caster,0))
	if Night.enabled(self) and not Night.attack_modifiers(ctx.get("card",{})): return maxi(0,base)
	if Night.enabled(self) and str(ctx.get("card",{}).get("type","")) != "attack": return maxi(0,base)
	if first_segment: base += int(ctx.get("flat_current",0))
	var amp = 0.0 if operation.get("exclude_amp",false) else float(ctx.get("amp_current",0.0))
	var exposed = 0
	if not operation.get("exclude_exposed",false):
		var snapshot = ctx.get("exposed_snapshot",[])
		exposed = int(snapshot[target]) if target >= 0 and target < snapshot.size() else (int(enemies[target].exposed) if target >= 0 and target < enemies.size() else 0)
	if Night.enabled(self):
		var vulnerable = 1.5 if target >= 0 and target < enemies.size() and int(enemies[target].get("vulnerable",0)) > 0 else 1.0
		return maxi(0,int(floor(float(base) * (1.0 + amp) * (1.0 + exposed * 0.2) * vulnerable)))
	return maxi(0,int(floor(float(base) * (1.0 + amp) * (1.0 + exposed * 0.2) + 0.5)))

func _deal_enemy_damage(index, amount, label, ctx = {}, segment = 0):
	if index < 0 or index >= enemies.size(): return
	var enemy = enemies[index]
	if int(enemy.hp) <= 0: return
	var absorbed = mini(int(enemy.block),amount)
	enemy.block -= absorbed
	var loss = mini(int(enemy.hp),maxi(0,amount-absorbed))
	if Night.enabled(self):
		NightEnemy.hit(self,enemy,ctx,amount)
		loss = NightEnemy.limit_hp_loss(enemy,loss)
	enemy.hp -= loss
	if Night.enabled(self) and enemy.hp > 0: _set_intent(enemy)
	stats.damage_dealt += loss
	_presentation_event("enemy_hit",ctx,{"target_index":index,"enemy_index":index,"target_team":"enemy","amount":int(amount),"absorbed":absorbed,"hp_loss":loss,"segment":int(segment),"label":str(label),"origin_source":str(ctx.get("origin_source", ""))})
	_note("%s → %s：%d伤害%s" % [label,enemy.name,amount,"（格挡%d）" % absorbed if absorbed > 0 else ""])
	_check_result()

func _gain_block(amount, source_kind, ctx = {}):
	if amount <= 0: return
	if _v05_blocks():
		var implicit = _resolution_stack.is_empty()
		if implicit: _begin_resolution(str(source_kind),_source_id(ctx),ctx)
		var event_ctx = ctx.duplicate(true)
		event_ctx.source = source_kind
		event_ctx.block_bonus = 0
		if source_kind != "record": _event("before_block_gain",event_ctx)
		var bonus = int(event_ctx.get("block_bonus",0))
		var scope = _resolution_stack.back()
		block += amount + bonus
		scope.block_base = int(scope.block_base) + amount
		scope.block_bonus = int(scope.block_bonus) + bonus
		scope.block_total = int(scope.block_total) + amount + bonus
		_note("格挡+%d%s" % [amount+bonus,"（含追加%d）" % bonus if bonus>0 else ""])
		_record_resource("block_gain",ctx,{"amount":amount+bonus,"base":amount,"bonus":bonus})
		if implicit: _end_resolution()
		return
	block += amount
	_presentation_event("block_gain",ctx,{"target_team":"player","amount":int(amount),"base":int(amount),"bonus":0})
	_note("格挡+%d" % amount)
	# Records are inventory actions and never activate character/bond card passives.
	if source_kind != "record": _event("block_gained", {"source":source_kind,"amount":amount,"owner_ids":[]})

func _heal(amount,ctx = {}):
	var actual = mini(max_hp-hp,maxi(0,amount))
	_record_resource("healing",ctx,{"amount":actual,"attempted":maxi(0,amount),"effective":actual,"overflow":maxi(0,amount)-actual})
	hp += actual
	stats.healing += actual
	if actual > 0:
		_presentation_event("heal",ctx,{"target_team":"player","amount":actual,"attempted":maxi(0,amount),"overflow":maxi(0,amount)-actual})
		_turn_healed = true
		_note("全队回复%d生命" % actual)

func _cat_attack(operation, ctx):
	var target = _valid_target(int(ctx.get("target",0)))
	if target < 0: return
	var use_stats = operation.get("use_cat_stats",false)
	for i in range(int(operation.get("hits",1))):
		if result != "": break
		target = _valid_target(target)
		var cat_ctx = {"target":target,"source":"cat","owner_ids":[],"cat_bonus_current":0}
		_event("before_cat_attack",cat_ctx)
		var amount = (cat_base + cat_bonus if use_stats else int(operation.get("amount",2))) + int(cat_ctx.cat_bonus_current)
		var previous_hp = int(enemies[target].hp)
		if use_stats: cat_bonus = 0
		if mechanics_profile=="v05" and cat_exposed > 0 and target >= 0 and target < enemies.size():
			enemies[target].exposed = mini(3,int(enemies[target].exposed)+cat_exposed)
			cat_exposed = 0
		_deal_enemy_damage(target,maxi(0,amount),"白猫协同",cat_ctx,i)
		_record_resource("cat_attacks",ctx,{"amount":1,"attempted_damage":maxi(0,amount),"damage":previous_hp-int(enemies[target].hp)})
		if mechanics_profile!="v05" and cat_exposed > 0 and target >= 0 and target < enemies.size():
			enemies[target].exposed = mini(3,int(enemies[target].exposed)+cat_exposed)
			cat_exposed = 0

func _enemy_attack_amount(enemy, action):
	if mechanics_profile=="v05" and mechanics_options.get("action_budget",true):
		return int(_enemy_attack_vector(enemy,action)[0])
	var curve = content.get("rules", {}).get("enemy_growth", {})
	var interval = maxi(1, int(curve.get("attack_every_nodes", 4)))
	var growth = int(floor(float(progress - 1) / interval)) if progress > 0 else int(enemy.get("damage_growth", 2)) * (stage - 1)
	if progress > 0:
		growth += int(curve.get("attack_per_step", 2)) * int(floor(float(progress - 1) / maxi(1, int(curve.get("nodes_per_step", 7)))))
	var hits = maxi(1, int(action.get("hits", 1)))
	var adjustment = growth + get_enemy_pressure(enemy)
	if balance_profile == "v04":
		# Growth is an action budget. Multi-hit actions no longer multiply it by their hit count.
		adjustment = int(ceil(float(adjustment) / hits))
	return maxi(0, int(floor((int(action.get("amount", 0)) + adjustment) * float(enemy.get("attack_share", 1.0)) + 0.5)))

func _enemy_attack_vector(enemy,action):
	var hits=maxi(1,int(action.get("hits",1)))
	if mechanics_profile!="v05" or not mechanics_options.get("action_budget",true):
		var vector=[]
		for hit in range(hits): vector.append(_enemy_attack_amount(enemy,action))
		return vector
	var curve=content.get("rules",{}).get("enemy_growth",{})
	var growth=int(floor(float(progress-1)/maxi(1,int(curve.get("attack_every_nodes",4))))) if progress>0 else int(enemy.get("damage_growth",2))*(stage-1)
	if progress>0: growth+=int(curve.get("attack_per_step",2))*int(floor(float(progress-1)/maxi(1,int(curve.get("nodes_per_step",7)))))
	var total=maxi(0,int(floor((int(action.get("amount",0))*hits+growth+get_enemy_pressure(enemy)+(int(action.get("night_budget_delta",0)) if Night.enabled(self) else 0))*float(enemy.get("attack_share",1.0))+0.5)))
	var vector=[]
	for hit in range(hits): vector.append(int(total/hits)+(1 if hit<total%hits else 0))
	return vector

func get_enemy_pressure(enemy):
	if balance_profile == "v04":
		var tier = str(enemy.get("tier", "normal"))
		var start = {"normal":4, "elite":7, "boss":9}.get(tier, 9)
		return maxi(0, turn - int(start) + 1) * (2 if tier == "normal" else 1)
	var pressure = content.get("rules", {}).get("enemy_pressure", {})
	if pressure.is_empty(): return 0
	var start = int(pressure.get(str(enemy.get("tier", "normal")) + "_start", 1000000))
	return maxi(0, turn - start + 1) * maxi(0, int(pressure.get("attack_per_turn", 1)))

func _configure_v04_enemy(enemy):
	# New runs opt into this profile explicitly. Restoring a saved encounter never rebalances it.
	if str(enemy.get("balance_configured_profile", "")) == "v04": return
	enemy.balance_configured_profile = "v04"
	var tier = str(enemy.get("tier", "normal"))
	if tier == "elite":
		_scale_enemy_starting_hp(enemy, float([1.0, 1.20, 1.35][clampi(stage - 1, 0, 2)]))
		for action in enemy.get("actions", []):
			if str(action.get("op", "")) == "attack": action.amount = int(action.get("amount", 0)) + maxi(0, stage - 1)
		return
	if tier == "boss" and str(enemy.id) == "0503103":
		_scale_enemy_starting_hp(enemy, 1.15)
		for action in enemy.get("actions", []) + enemy.get("phase_two", {}).get("actions", []):
			if int(action.get("hits", 1)) > 1: action.amount = int(action.get("amount", 0)) + 1
		return
	if tier != "normal": return
	var hard = str(enemy.get("normal_pool", "easy")) == "hard"
	var factor = (1.0 + 0.06 * maxi(0, stage - 1)) * (1.12 if hard else 1.0)
	_scale_enemy_starting_hp(enemy, factor)
	var bonus = 2 * maxi(0, stage - 1)
	enemy.attack_share = float(enemy.get("attack_share", 1.0)) * (1.0 + 0.08 * maxi(0, stage - 1))
	if str(enemy.id) == "0501101":
		enemy.actions = [{"name":"挥击", "op":"attack", "amount":7 + bonus, "hits":1}, {"name":"追拍", "op":"attack", "amount":6 + bonus, "hits":1}, {"name":"整装", "op":"block", "amount":5} ] if hard else [{"name":"挥击", "op":"attack", "amount":7 + bonus, "hits":1}, {"name":"整装", "op":"block", "amount":5}, {"name":"重拍", "op":"attack", "amount":9 + bonus, "hits":1}]
		enemy.cycle_description = "挥击→追拍→整装" if hard else "挥击→整装→重拍"
	elif str(enemy.id) == "0501102":
		var opening = {"name":"试音", "op":"attack", "amount":6 + bonus, "hits":1} if stage > 1 else {"name":"观察玩家", "op":"block", "amount":5}
		enemy.actions = [{"name":"试音", "op":"attack", "amount":6 + bonus, "hits":1}, {"name":"模仿", "op":"mimic", "amount":9 + bonus, "hits":1}, {"name":"重奏", "op":"attack", "amount":11 + bonus, "hits":1} ] if hard else [opening, {"name":"模仿", "op":"mimic", "amount":8 + bonus, "hits":1}, {"name":"攻击", "op":"attack", "amount":10 + bonus, "hits":1}]
		enemy.cycle_description = "试音→模仿→重奏" if hard else ("试音→模仿→攻击" if stage > 1 else "观察玩家→模仿→攻击")

func _scale_enemy_starting_hp(enemy, factor):
	var previous_max = int(enemy.max_hp)
	enemy.max_hp = maxi(1, int(round(previous_max * float(factor))))
	# Preserve any explicit opening damage while keeping a full-health encounter full.
	enemy.hp = clampi(int(enemy.hp) + int(enemy.max_hp) - previous_max, 0, int(enemy.max_hp))

func _record_energy_change(amount, label, kind, ctx = {}):
	if int(amount) == 0: return
	_energy_events.append({"amount":int(amount), "name":str(label), "kind":str(kind), "balance":int(energy)})
	_record_resource("energy",{"source":kind,"energy_origin":label},{"amount":int(amount),"gained":maxi(0,int(amount)),"spent":maxi(0,-int(amount))})
	if int(amount) > 0 and str(kind) != "reset": _presentation_event("energy_gain",ctx if not ctx.is_empty() else {"source":kind,"energy_origin":label},{"target_team":"player","amount":int(amount),"label":str(label)})

func _energy_source_name(ctx):
	var origin = str(ctx.get("energy_origin", ""))
	var pieces = origin.split(":")
	if pieces.size() >= 2:
		var ident = str(pieces[1])
		match str(pieces[0]):
			"relic": return "遗物「%s」" % str(relic_defs.get(ident, {}).get("name", ident))
			"bond": return "羁绊「%s」" % str(bond_defs.get(ident, {}).get("name", ident))
			"character": return "%s的角色能力" % _role_name(ident)
			"power": return "能力「%s」" % str(card_defs.get(ident, {}).get("name", ident))
	if ctx.has("record"): return "唱片《%s》" % str(ctx.record.get("name", "唱片"))
	if ctx.has("card"): return "卡牌「%s」" % str(ctx.card.get("name", "卡牌"))
	return {"scheduled":"上回合安排", "bond":"角色羁绊", "passive":"角色能力", "relic":"遗物效果", "power":"能力效果", "record":"唱片效果"}.get(str(ctx.get("source", "")), "效果")

func get_energy_breakdown():
	var gained = 0
	var spent = 0
	var sources = []
	for entry in _energy_events:
		var amount = int(entry.get("amount", 0))
		if amount > 0:
			gained += amount
			var found = false
			for source in sources:
				if str(source.name) == str(entry.name) and str(source.kind) == str(entry.kind):
					source.amount = int(source.amount) + amount
					found = true
					break
			if not found: sources.append({"name":str(entry.name), "kind":str(entry.kind), "amount":amount})
		else:
			spent -= amount
	return {"current":int(energy), "base":int(base_energy), "gained":gained, "spent":spent, "sources":sources, "history":_energy_events.duplicate(true), "complete":_energy_trace_complete}

func get_bond_resource_budgets():
	var result_budgets = []
	for ident in content.get("rules", {}).get("bond_resource_limits", {}):
		var bond = bond_defs.get(ident, {})
		if bond.is_empty() or not _all_in(bond.get("owner_ids", []), party + trial_owner_ids): continue
		var limits = _bond_resource_limits(ident)
		var upgraded = _all_in(bond.get("owner_ids", []), upgraded_roles)
		var entry = {"id":ident,"name":bond.name,"upgraded":upgraded,"resources":[]}
		for kind in ["energy", "draw"]:
			if not limits.has(kind) or (kind == "draw" and not upgraded): continue
			var key = "bond_resource:%s:%s:turn:%d" % [ident, kind, turn]
			entry.resources.append({"kind":kind,"used":int(_used.get(key, 0)),"limit":int(limits[kind])})
		result_budgets.append(entry)
	return result_budgets

func _bond_resource_limits(ident):
	var limits = content.get("rules",{}).get("bond_resource_limits",{}).get(ident,{}).duplicate(true)
	if str(ident)=="0305101":
		if mechanics_profile=="v05":
			limits["energy"] = maxi(0,int(mechanics_options.get("anon_soyo_energy_limit",1)))
			limits["draw"] = maxi(0,int(mechanics_options.get("anon_soyo_draw_limit",2)))
		else:
			# Frozen v04 budgets must not inherit the current content's v05 tuning.
			limits["energy"] = 3
			limits["draw"] = 2
	return limits

func _enemy_attack(enemy, action):
	var index = enemies.find(enemy)
	var attack_amount = _enemy_attack_amount(enemy, action)
	var vector=_enemy_attack_vector(enemy,action)
	var ctx = {"source":"enemy","enemy_index":index,"attack_amount":attack_amount,"owner_ids":[]}
	_event("before_enemy_attack",ctx)
	attack_amount = int(ctx.attack_amount)
	for hit in range(int(action.get("hits",1))):
		if hp <= 0: break
		var value = int(vector[hit]) if mechanics_profile=="v05" and mechanics_options.get("action_budget",true) else attack_amount
		if hit == 0:
			if mechanics_profile=="v05" and mechanics_options.get("action_budget",true): value=maxi(0,value-(int(vector[0])-attack_amount))
			value = maxi(0,value-int(enemy.get("weaken",0)))
			enemy.weaken = 0
		var absorbed = mini(block,value)
		block -= absorbed
		_record_resource("block_absorbed",ctx,{"amount":absorbed})
		var loss_ctx = {"source":"enemy","hp_loss":maxi(0,value-absorbed),"owner_ids":[]}
		if int(loss_ctx.hp_loss) > 0: _event("before_hp_loss",loss_ctx)
		var loss = mini(hp,int(loss_ctx.hp_loss))
		hp -= loss
		stats.damage_taken += loss
		_presentation_event("player_hit",ctx,{"source":"enemy:"+str(index),"target_team":"player","enemy_index":index,"amount":value,"absorbed":absorbed,"hp_loss":loss,"segment":hit,"label":str(action.get("name","攻击"))})
		_record_resource("enemy_hits",ctx,{"amount":1,"segment":hit,"damage":value,"absorbed":absorbed,"hp_loss":loss})
		_note("%s %s：%d伤害，格挡%d，失去%d生命" % [enemy.name,action.get("name","攻击"),value,absorbed,loss])
		if loss > 0: _event("hp_lost",{"source":"enemy","amount":loss,"target":index,"owner_ids":[]})
		_check_result()
	# Prototype: one counter charge per complete enemy attack action, including blocked attacks.
	if result == "" and counter_count > 0 and int(enemy.hp) > 0:
		counter_count -= 1
		var charge_damage = int(_counter_charges.pop_front()) if not _counter_charges.is_empty() else counter_damage
		var charge_metadata = _counter_charge_metadata.pop_front() if not _counter_charge_metadata.is_empty() else {}
		var counter_ctx = {"source":"counter","target":index,"counter_damage":charge_damage+_counter_bonus,"owner_ids":[]}
		# Presentation provenance only; damage and trigger ownership stay unchanged.
		counter_ctx["origin_source"] = str(charge_metadata.get("source", {}).get("id", ""))
		if not _first_counter_used: counter_ctx.counter_damage += _first_counter_bonus
		_first_counter_used = true
		_event("before_counter",counter_ctx)
		var previous_hp=int(enemy.hp)
		_deal_enemy_damage(index,int(counter_ctx.counter_damage),"反击",counter_ctx)
		_record_resource("counters",counter_ctx,{"amount":1,"attempted_damage":int(counter_ctx.counter_damage),"damage":previous_hp-int(enemy.hp)})
		_event("counter",counter_ctx)

func _draw(amount, source_kind = "system", ctx = {}):
	var actual = 0
	for i in range(mini(amount,100)):
		if draw_pile.is_empty(): _shuffle_discard(source_kind,ctx)
		if draw_pile.is_empty(): break
		hand.append(draw_pile.pop_back())
		actual += 1
	var draw_ctx = ctx.duplicate()
	if not draw_ctx.has("source"): draw_ctx.source=source_kind
	_record_resource("draw",draw_ctx,{"amount":actual,"requested":amount})
	if actual > 0: _presentation_event("draw",draw_ctx,{"target_team":"player","amount":actual,"requested":int(amount)})

func _shuffle_discard(source_kind = "system", ctx = {}):
	if discard_pile.is_empty(): return
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	_shuffle_array(draw_pile)
	if source_kind != "record":
		var event_ctx = ctx.duplicate()
		event_ctx.source = source_kind
		event_ctx.owner_ids = []
		_event("shuffle",event_ctx)

func _shuffle_array(array):
	for i in range(array.size()-1,0,-1):
		var swap_index = rng.randi_range(0,i)
		var entry = array[i]
		array[i] = array[swap_index]
		array[swap_index] = entry

func _install_triggers(entries, prefix, source_kind, owner = ""):
	for i in range(entries.size()):
		var trigger = entries[i].duplicate(true)
		if _v05_blocks() and trigger.get("event","")=="block_gained" and trigger.get("no_recursive",false) and trigger.get("operations",[]).all(func(operation): return operation.get("op","")=="block"):
			trigger.event = "before_block_gain"
			for operation in trigger.get("operations",[]): operation.op = "block_event_bonus"
		trigger._key = "%s:%d" % [prefix,i]
		trigger._source = source_kind
		trigger._owner = owner
		_triggers.append(trigger)

func _normalize_v05_live_triggers():
	if mechanics_profile!="v05": return
	for trigger in _triggers:
		if str(trigger.get("_key","")).begins_with("character:0203101:") and trigger.get("event","")=="player_turn_end":
			trigger.limit="once_per_turn"
			if mechanics_options.get("soyo_active_heal",true):trigger.condition="soyo_active_turn"
			elif trigger.get("condition","")=="soyo_active_turn":trigger.erase("condition")
		if _v05_blocks() and trigger.get("event","")=="block_gained" and trigger.get("no_recursive",false) and trigger.get("operations",[]).all(func(operation):return operation.get("op","")=="block"):
			trigger.event="before_block_gain"
			for operation in trigger.operations:operation.op="block_event_bonus"
	if mechanics_options.get("anon_taki_next_strength",true) and _all_in(["0202101","0205101"],party) and not _triggers.any(func(trigger):return str(trigger.get("_key","")).begins_with("bond:0307101:next_strength:")):
		_install_triggers([{"event":"counter","limit":"once_per_turn","operations":[{"op":"strength","amount":1,"owner_id":"0202101","duration":"turn","when":"next_turn_start"}]}],"bond:0307101:next_strength","bond")

func _event(event_name, ctx):
	if _event_depth >= 16: return
	_event_depth += 1
	for trigger in _triggers.duplicate():
		if trigger.get("event","") != event_name: continue
		var owner = trigger.get("owner_id",trigger.get("_owner",""))
		if owner != "" and event_name in ["owner_card_played","owner_attack","after_attack","before_attack"] and owner not in ctx.get("owner_ids",[]): continue
		var key = str(trigger._key)
		if _active.has(key): continue
		if mechanics_profile=="v05" and key in ctx.get("_blocked_sources",[]): continue
		var limit = trigger.get("limit","every")
		var use_key = key + (":turn:%d" % turn if limit == "once_per_turn" else ":battle")
		if limit == "first_turn" and turn != 1: continue
		if limit != "every" and _used.has(use_key): continue
		if trigger.has("condition") and not _condition(trigger.condition,ctx): continue
		_used[use_key] = true
		if interactive_choices and not _resolving and _has_selection_operation(trigger.get("operations",[])):
			var choice_context = ctx.duplicate(true)
			choice_context.source = trigger._source
			choice_context.trigger_owner = owner
			choice_context.energy_origin = str(trigger._key)
			if mechanics_profile=="v05" and trigger.get("no_recursive",false):
				choice_context._blocked_sources = ctx.get("_blocked_sources",[]).duplicate()
				choice_context._blocked_sources.append(key)
			var choice_action = {"kind":"trigger","operations":trigger.get("operations",[]).duplicate(true),"context":choice_context,"allow_cancel":trigger.get("optional",false)}
			if pending_choice.is_empty():
				if not _request_choice(choice_action.operations,choice_action):
					_execute_operations(choice_action.operations,choice_context,"trigger",key)
			else: _deferred_choices.append(choice_action)
			continue
		_active[key] = true
		var old_source = ctx.get("source","")
		var old_owner = ctx.get("trigger_owner","")
		var old_energy_origin = ctx.get("energy_origin", "")
		var old_blocked = ctx.get("_blocked_sources",[]).duplicate()
		if mechanics_profile=="v05" and trigger.get("no_recursive",false):
			ctx._blocked_sources = old_blocked.duplicate()
			ctx._blocked_sources.append(key)
		ctx.source = trigger._source
		ctx.trigger_owner = owner
		ctx.energy_origin = str(trigger._key)
		_execute_operations(trigger.get("operations",[]),ctx,"trigger",key)
		ctx.source = old_source
		ctx.trigger_owner = old_owner
		ctx.energy_origin = old_energy_origin
		if mechanics_profile=="v05": ctx._blocked_sources=old_blocked
		_active.erase(key)
	_event_depth -= 1

func _resolve_links(card, ctx):
	var owners = card.get("owner_ids",[])
	if Night.enabled(self) and not Night.personal(card):
		last_owner_ids.clear()
		return
	if card.get("break_chain",false):
		last_owner_ids.clear()
		return
	if card.get("dual",false):
		last_owner_ids = owners.duplicate()
		return
	if owners.is_empty():
		last_owner_ids.clear()
		return
	for ident in bond_defs:
		var bond = bond_defs[ident]
		var pair = bond.get("owner_ids",[])
		if not _all_in(pair,party if Night.enabled(self) else party+trial_owner_ids): continue
		var crossed = false
		for previous in last_owner_ids:
			for current in owners:
				if previous != current and previous in pair and current in pair: crossed = true
		if crossed:
			_activate_bond(ident,ctx)
			var pair_context = ctx.duplicate()
			pair_context.pair_id = ident
			_event_pair("pair_alternation",ident,pair_context)
	last_owner_ids = owners.duplicate()

func _event_pair(event_name, bond_id, ctx):
	# Pair-only events must not activate unrelated party bonds.
	for trigger in _triggers:
		if trigger.get("event","") != event_name or not str(trigger.get("_key","")).begins_with("bond:"+bond_id+":"): continue
		var pair_ctx = ctx.duplicate()
		pair_ctx.source = "bond"
		pair_ctx.energy_origin = "bond:" + str(bond_id)
		_execute_operations(trigger.get("operations",[]),pair_ctx,"trigger",str(trigger.get("_key",bond_id)))

func _activate_bond(ident, ctx):
	if not bond_defs.has(ident): return
	if ident in ctx.get("bond_ids",[]): return
	if not ctx.has("bond_ids"): ctx.bond_ids = []
	ctx.bond_ids.append(ident)
	var bond = bond_defs[ident]
	if not _all_in(bond.get("owner_ids",[]),party if Night.enabled(self) else party+trial_owner_ids): return
	var upgraded = _all_in(bond.get("owner_ids",[]),upgraded_roles)
	_turn_bonds += 1
	stats.bonds += 1
	_presentation_event("bond",{"source":"bond","energy_origin":"bond:"+str(ident)},{"amount":1,"bond_id":str(ident),"upgraded":bool(upgraded)})
	if _all_in(bond.get("owner_ids",[]),party): _turn_formal_bond_activated=true
	_note("连携「%s」%s" % [bond.name," · 升阶" if upgraded else ""])
	var bond_ctx = ctx.duplicate()
	bond_ctx.source = "bond"
	bond_ctx.energy_origin = "bond:" + str(ident)
	_record_resource("bonds",bond_ctx,{"amount":1,"formal_amount":1 if _all_in(bond.get("owner_ids",[]),party) else 0,"bond_id":ident})
	var resource_limits = _bond_resource_limits(ident)
	_begin_resolution("bond",ident,bond_ctx)
	for operation in bond.get("upgraded_operations" if upgraded else "operations",[]):
		var kind = str(operation.get("op", ""))
		if resource_limits.has(kind):
			var key = "bond_resource:%s:%s:turn:%d" % [ident, kind, turn]
			var used = int(_used.get(key, 0))
			if used >= int(resource_limits[kind]): continue
			_used[key] = used + 1
		_apply(operation,bond_ctx)
	_end_resolution()
	_event("bond",bond_ctx)

func _condition(condition, ctx):
	var target = int(ctx.get("target",_first_living_enemy()))
	match condition:
		"soyo_active_turn": return _soyo_heal_eligible()
		"target_exposed": return target >= 0 and target < enemies.size() and int(enemies[target].exposed) > 0
		"turn_role_card_played": return not _turn_owner_cards.is_empty()
		"turn_healed": return _turn_healed
		"block_before_play": return int(ctx.get("block_before_play",block)) > 0
		"has_block": return block > 0
		"any_enemy_exposed":
			for enemy in enemies:
				if int(enemy.hp) > 0 and int(enemy.exposed) > 0: return true
			return false
		"battle_three_skills": return int(stats.get("skills",0)) >= 3
		"no_attack_in_hand":
			for card in hand:
				if get_card(card).get("type","") == "attack": return false
			return true
		"no_attack_this_turn": return _turn_attacks == 0
	return true

func _soyo_heal_eligible():
	return "0203101" in party and (int(_turn_owner_cards.get("0203101",0))>0 or _turn_formal_bond_activated)

func _soyo_end_heal_amount():
	# Read the selected content profile, never the current default or a hardcoded balance value.
	for trigger in character_defs.get("0203101",{}).get("triggers",[]):
		if str(trigger.get("event","")) != "player_turn_end": continue
		for operation in trigger.get("operations",[]):
			if str(operation.get("op","")) == "heal": return maxi(0,int(operation.get("amount",0)))
	return 0

func _execute_operations(operations,ctx,kind="effect",ident="",stop_on_result=false,resume_scope=false):
	if not resume_scope: _begin_resolution(kind,ident,ctx)
	for index in range(operations.size()):
		if stop_on_result and result!="": break
		if Night.enabled(self): ctx.night_op_index = index
		_apply(operations[index],ctx)
		if not pending_choice.is_empty() and _pending_action.get("kind","")=="draw_discard":
			_pending_action.remaining_operations=operations.slice(index+1)
			return
	_end_resolution()

func _begin_resolution(kind,ident,ctx):
	if not _v05_blocks(): return
	_resolution_serial+=1
	var metadata=ctx.duplicate(true)
	metadata.source=ctx.get("source",kind)
	_resolution_stack.append({"id":_resolution_serial,"kind":kind,"source_id":str(ident),"parent_id":int(_resolution_stack.back().id) if not _resolution_stack.is_empty() else int(ctx.get("resolution_id",0)),"context":metadata,"block_base":0,"block_bonus":0,"block_total":0})

func _end_resolution():
	if not _v05_blocks() or _resolution_stack.is_empty(): return
	var scope=_resolution_stack.pop_back()
	if Night.enabled(self): NightEnemy.block_scope(self,scope)
	if int(scope.block_total)<=0: return
	var ctx=scope.context.duplicate(true)
	ctx.amount=int(scope.block_total)
	ctx.block_base=int(scope.block_base)
	ctx.block_bonus=int(scope.block_bonus)
	ctx.resolution_id=int(scope.id)
	ctx.parent_resolution_id=int(scope.parent_id)
	ctx.resolution_source=str(scope.source_id)
	ctx._record_completed_resolution=true
	_record_resource("block_events",ctx,{"amount":1,"total_block":int(scope.block_total),"base":int(scope.block_base),"bonus":int(scope.block_bonus)})
	var block_feedback={"target_team":"player","amount":int(scope.block_total),"base":int(scope.block_base),"bonus":int(scope.block_bonus)}
	if ctx.has("power_id"):block_feedback["power_id"]=str(ctx.power_id)
	_presentation_event("block_gain",ctx,block_feedback)
	if str(ctx.get("source",""))!="record": _event("block_gained",ctx)

func _source_id(ctx):
	if str(ctx.get("energy_origin",""))!="": return str(ctx.energy_origin)
	if ctx.has("card"): return "card:"+str(ctx.card.get("id",""))
	if ctx.has("record"): return "record:"+str(ctx.record.get("id",""))
	return str(ctx.get("source","effect"))

func _record_resource(kind,ctx,details):
	if mechanics_profile!="v05": return
	var source=_source_id(ctx)
	var totals=resource_metrics.get(kind,{"events":0,"sources":{}})
	totals.events=int(totals.get("events",0))+1
	var source_totals=totals.sources.get(source,{"events":0})
	source_totals.events=int(source_totals.get("events",0))+1
	for key in details:
		if details[key] is int or details[key] is float:
			totals[key]=int(totals.get(key,0))+int(details[key])
			source_totals[key]=int(source_totals.get(key,0))+int(details[key])
	totals.sources[source]=source_totals
	resource_metrics[kind]=totals
	var row={"turn":turn,"kind":kind,"source":source,"source_kind":str(ctx.get("source","effect")),"resolution_id":int(ctx.get("resolution_id",0)),"parent_resolution_id":int(ctx.get("parent_resolution_id",0))}
	if not _resolution_stack.is_empty() and not ctx.get("_record_completed_resolution",false):
		row.resolution_id=int(_resolution_stack.back().id)
		row.parent_resolution_id=int(_resolution_stack.back().parent_id)
	row.merge(details,true)
	resource_ledger.append(row)
	if resource_ledger.size()>300: resource_ledger.pop_front()

func get_resource_accounting():
	return {"profile":mechanics_profile,"options":mechanics_options.duplicate(true),"metrics":resource_metrics.duplicate(true),"recent_events":resource_ledger.duplicate(true),"soyo_heal_eligible":_soyo_heal_eligible(),"formal_bond_this_turn":_turn_formal_bond_activated}

func _status_source(ctx,expiry="battle_end",turns=null):
	return {"id":_source_id(ctx),"kind":str(ctx.get("source","effect")),"name":_energy_source_name(ctx),"expiry":expiry,"turns_remaining":turns}

func _tag_status_effect(operation,ctx):
	var effect=operation.duplicate(true)
	if mechanics_profile=="v05":
		_status_serial+=1
		effect._status_id=_status_serial
		effect._status_source=_status_source(ctx,"after_enemy_phase",1)
	return effect

func _status_row(ident,name,description,owner_type="team",owner_id="team",value=null,stacks=null,charges=null,turns=null,expiry="battle_end",priority=4,sources=[]):
	return {"id":ident,"name":name,"description":description,"owner_type":owner_type,"owner_id":str(owner_id),"value":value,"stacks":stacks,"charges_remaining":charges,"turns_remaining":turns,"expiry":expiry,"priority":priority,"sources":sources}

func _get_v05_status_summary():
	var rows=[]
	if _sealed_type!="":
		var type_name={"attack":"攻击牌","skill":"技能牌","power":"能力牌"}.get(_sealed_type,_sealed_type)
		rows.append(_status_row("seal:"+_sealed_type,"封印 · "+str(type_name),"本玩家回合不能打出%s；玩家回合结束解除。"%type_name,"team","team",null,null,null,1,"player_turn_end",0,[{"id":"enemy:seal","name":"敌方封印","kind":"enemy","expiry":"player_turn_end","turns_remaining":1}]))
	for index in range(enemies.size()):
		var enemy=enemies[index]
		if int(enemy.hp)<=0:continue
		var source=[{"id":"enemy:"+str(index),"name":str(enemy.name),"kind":"enemy","expiry":"battle_end","turns_remaining":null}]
		if int(enemy.exposed)>0:
			rows.append(_status_row("exposed:"+str(index),"看破","每层使攻击牌伤害提高20%，最多3层；敌方全部行动结束后减1层。","enemy",str(index),null,int(enemy.exposed),null,null,"decay_after_enemy_phase",3,source))
		if int(enemy.get("weaken",0))>0:
			rows.append(_status_row("weaken:"+str(index),"首段减伤","下次攻击的第一段伤害减少%d；分段预算分配后生效。"%int(enemy.weaken),"enemy",str(index),int(enemy.weaken),null,1,null,"next_attack_first_hit",1,source))
		var pressure=get_enemy_pressure(enemy)
		if pressure>0:
			var row=_status_row("pressure:"+str(index),"演出升温","当前每次完整攻击的基础加伤预算为%d；按整次行动分配，不代表每段加伤或状态层数。"%pressure,"enemy",str(index),pressure,null,null,null,"battle_end",0,source)
			row["unit"]="damage_per_action"
			row["starts_turn"]=int(enemy.get("intent",{}).get("pressure_start",0))
			rows.append(row)
		if int(enemy.get("phase_index",0))>0:
			rows.append(_status_row("phase:"+str(index),str(enemy.get("phase_two",{}).get("name","第二阶段")),"已进入新的行动阶段；以当前展示的逐段攻击意图为准。","enemy",str(index),1,null,null,null,"battle_end",0,source))
	for owner in party:
		var current=int(strength.get(owner,0))
		if current==0:continue
		var temporary=int(_turn_strength.get(owner,0))
		var sources=_turn_strength_sources.filter(func(source):return str(source.get("owner_id",""))==str(owner)).duplicate(true)
		var persistent=current-temporary
		if persistent!=0:sources.append({"id":"persistent_strength:"+str(owner),"name":"本场持续力量","kind":"effect","amount":persistent,"expiry":"battle_end","turns_remaining":null})
		rows.append(_status_row("strength:"+str(owner),"力量","%s当前力量%d，其中临时%d；临时部分在本轮敌方行动后移除。"%[_role_name(owner),current,temporary],"role",owner,current,null,null,1 if persistent==0 else null,"after_enemy_phase" if persistent==0 else ("mixed" if temporary!=0 else "battle_end"),3 if temporary!=0 else 4,sources))
	var grouped={}
	for effect in _flat:
		var owner=str(effect.get("owner_id",""))
		if not grouped.has(owner):grouped[owner]={"amount":0,"sources":[]}
		grouped[owner].amount+=int(effect.amount)
		var source=effect.get("_status_source",{"id":"flat","name":"固定加伤","kind":"effect","expiry":"next_attack_or_enemy_phase_end","turns_remaining":1}).duplicate(true)
		source.amount=int(effect.amount)
		source.expiry="next_attack_or_enemy_phase_end"
		grouped[owner].sources.append(source)
	for owner in grouped:
		rows.append(_status_row("next_attack_flat:"+owner,"下次攻击加伤","下一张符合归属的攻击牌仅第一段基础伤害+%d；使用或本轮结束时移除。"%int(grouped[owner].amount),"team" if owner=="" else "role","team" if owner=="" else owner,int(grouped[owner].amount),null,1,1,"next_attack_or_enemy_phase_end",1,grouped[owner].sources))
	for index in range(_discounts.size()):
		var effect=_discounts[index]
		rows.append(_status_row("discount:"+str(effect.get("_status_id",index)),"卡牌减费","符合条件的卡牌费用-%d，剩余%d次；费用最低0，本回合有效。"%[int(effect.amount),int(effect.get("uses",1))],"team","team",int(effect.amount),null,int(effect.get("uses",1)),1,"uses_or_enemy_phase_end",2,[effect.get("_status_source",{"id":"discount","name":"减费效果","kind":"effect","expiry":"uses_or_enemy_phase_end","turns_remaining":1})]))
	if counter_count>0:
		var queue=[]
		var sources=[]
		for index in range(counter_count):
			var amount=int(_counter_charges[index]) if index<_counter_charges.size() else counter_damage
			amount+=_counter_bonus
			if index==0 and not _first_counter_used:amount+=_first_counter_bonus
			for trigger in _triggers:
				if trigger.get("event","")!="before_counter":continue
				var limit=str(trigger.get("limit","every"))
				var key=str(trigger._key)+(":turn:%d"%turn if limit=="once_per_turn" else ":battle")
				if limit!="every" and (_used.has(key) or index>0):continue
				for operation in trigger.get("operations",[]):
					if operation.get("op","")=="counter_damage_current":amount+=int(operation.get("amount",0))
			queue.append(amount)
			if index<_counter_charge_metadata.size():sources.append(_counter_charge_metadata[index].source.duplicate(true))
		var row=_status_row("counter_charges","反击 · 剩余%d次"%counter_count,"每次完整敌人攻击后消耗1次，格挡可触发。各次伤害依次为%s；本轮敌方行动后清除。"%str(queue),"team","team",null,null,counter_count,1,"after_enemy_phase",2,sources)
		row.counter_damage_queue=queue
		row.base_counter_damage_queue=_counter_charges.duplicate()
		rows.append(row)
	if _first_counter_bonus>0 and not _first_counter_used:
		rows.append(_status_row("first_counter_bonus","首次反击加伤","本回合首次反击额外+%d伤害；没有反击次数时不会自行发动。"%_first_counter_bonus,"team","team",_first_counter_bonus,null,1,1,"first_counter_or_enemy_phase_end",1,[]))
	if cat_count>0:
		rows.append(_status_row("cats","白猫协同","当前白猫协同基础伤害%d；正式乐奈攻击及符合条件的羁绊可调用。"%cat_base,"team","team",cat_count,null,null,null,"battle_end",4,[{"id":"character:0204101","name":"白猫协同","kind":"passive","expiry":"battle_end","turns_remaining":null}]))
	if cat_bonus>0:
		rows.append(_status_row("cat_bonus","下次白猫加伤","下一次读取白猫属性的协同额外+%d伤害，使用一次后移除。"%cat_bonus,"team","team",cat_bonus,null,1,null,"next_cat_attack",1,[]))
	if cat_exposed>0:
		rows.append(_status_row("cat_exposed","白猫待用看破","下次白猫协同先给目标施加%d层看破，再造成伤害。"%cat_exposed,"team","team",null,cat_exposed,1,null,"next_cat_attack",1,[]))
	for instance in power_pile:
		var definition=get_card(instance)
		rows.append(_status_row("power:"+str(instance.uid),"能力 · "+str(definition.get("name",instance.id)),str(definition.get("description","")),"team","team",null,null,null,null,"battle_end",4,[{"id":"card:"+str(instance.id),"name":str(definition.get("name",instance.id)),"kind":"power","expiry":"battle_end","turns_remaining":null}]))
	for index in range(_scheduled.size()):
		var operation=_scheduled[index]
		var owner=str(operation.get("owner_id",""))
		var kind=str(operation.get("op",""))
		var name={"strength":"下回合临时力量","energy":"下回合能量","draw":"下回合抽牌","block":"下回合格挡","heal":"下回合治疗"}.get(kind,"下回合效果")
		var row=_status_row("scheduled:"+str(index)+":"+str(operation.get("_source_origin","")),str(name),"下个玩家回合开始获得%d；%s。"%[int(operation.get("amount",0)),"临时力量在该回合敌方行动后移除" if kind=="strength" else "到时结算"],"role" if owner!="" else "team",owner if owner!="" else "team",int(operation.get("amount",0)),null,1,null,"after_next_enemy_phase" if kind=="strength" else "next_player_turn_start",1,[{"id":str(operation.get("_source_origin","scheduled")),"name":"已安排效果","kind":"scheduled","expiry":"after_next_enemy_phase" if kind=="strength" else "next_player_turn_start","turns_remaining":null}])
		row.activates_at="next_player_turn_start"
		rows.append(row)
	for budget in get_bond_resource_budgets():
		for resource in budget.resources:
			var kind=str(resource.kind)
			var row=_status_row("bond_budget:"+str(budget.id)+":"+kind,"连携回能额度" if kind=="energy" else "连携抽牌额度","本回合已用%d/%d次；下一回合重置，回能和抽牌各自计数。"%[int(resource.used),int(resource.limit)],"team","team",1,null,maxi(0,int(resource.limit)-int(resource.used)),1,"next_player_turn_start",2,[{"id":"bond:"+str(budget.id),"name":str(budget.name),"kind":"bond","expiry":"next_player_turn_start","turns_remaining":1}])
			row.resource_kind=kind
			row.limit=int(resource.limit)
			row.used=int(resource.used)
			rows.append(row)
	if "0203101" in party and mechanics_options.get("soyo_active_heal",true):
		var consumed=_triggers.any(func(trigger):return str(trigger.get("_key","")).begins_with("character:0203101:") and trigger.get("event","")=="player_turn_end" and _used.has(str(trigger._key)+":turn:%d"%turn))
		var ready=_soyo_heal_eligible() and not consumed
		var healing=_soyo_end_heal_amount()
		var row=_status_row("soyo_end_heal","素世 · 回合末治疗%s"%("已就绪" if ready else "未就绪"),"本回合打出素世角色牌，或触发双方正式入队的任意羁绊后，回合末治疗%d一次；空过、无色牌或唱片不单独满足。"%healing,"role","0203101",healing,null,1,1,"player_turn_end",1,[{"id":"character:0203101","name":"素世角色能力","kind":"passive","expiry":"player_turn_end","turns_remaining":1}])
		if consumed:
			row.name="素世 · 回合末治疗已结算"
			row.charges_remaining=0
		row.active=ready
		rows.append(row)
	rows.sort_custom(func(a,b):return int(a.priority)<int(b.priority) or (int(a.priority)==int(b.priority) and str(a.id)<str(b.id)))
	return rows

func _choose_hand(amount, exact_selection = false):
	var chosen = []
	var selected_explicitly = not selected_uids.is_empty()
	for card in hand:
		if card.uid in selected_uids and chosen.size() < amount: chosen.append(card)
	if not exact_selection or not selected_explicitly:
		for card in hand:
			if chosen.size() >= amount: break
			if card not in chosen: chosen.append(card)
	selected_uids.clear()
	return chosen

func choose_cards(uids):
	if pending_choice.is_empty(): return false
	var unique = []
	for uid in uids:
		if uid not in unique: unique.append(uid)
	if unique.size() < int(pending_choice.min) or unique.size() > int(pending_choice.max): return false
	var valid_uids = []
	for card in pending_choice.candidates: valid_uids.append(card.uid)
	for uid in unique:
		if uid not in valid_uids: return false
	var selection_kind = pending_choice.kind
	if selection_kind == "recover": selected_discard_uids = unique
	elif selection_kind == "search": _search_selected_uid = unique[0]
	else: selected_uids = unique
	var action = _pending_action.duplicate()
	pending_choice.clear()
	_pending_action.clear()
	_choice_approved = true
	if action.kind=="draw_discard":
		_choice_approved=false
		selected_uids=[]
		_context=action.context.duplicate(true)
		_resolving=true
		var discarded=0
		for card in hand.duplicate():
			if int(card.uid) in unique:
				hand.erase(card)
				discard_pile.append(card)
				discarded+=1
		_record_resource("discard",_context,{"amount":discarded})
		_event("effect_discard",_context)
		_execute_operations(action.remaining_operations,_context,"card",str(_context.get("card",{}).get("id","")),true,true)
		if not pending_choice.is_empty() and _pending_action.get("kind","")=="draw_discard":
			_context={}
			_resolving=false
			changed.emit()
			return true
		return _finish_card_resolution(_context.card,_context.instance)
	if action.kind == "trigger":
		_choice_approved = false
		_resolving = true
		_execute_operations(action.operations,action.context,"trigger",_source_id(action.context))
		_resolving = false
		_flush_deferred_choices()
		_check_cost_lock()
		changed.emit()
		return true
	if action.kind == "card": return play_card(int(action.index),int(action.target),str(action.caster))
	return use_record(int(action.index),int(action.target),str(action.caster))

func cancel_choice():
	if pending_choice.is_empty(): return
	if Night.enabled(self): Night.cancel(self)
	if not pending_choice.get("allow_cancel",true): return
	pending_choice.clear()
	_pending_action.clear()
	_search_plan.clear()
	_choice_approved = false
	selected_uids.clear()
	selected_discard_uids.clear()
	_search_selected_uid = -1
	_flush_deferred_choices()
	_check_cost_lock()
	changed.emit()

func _has_selection_operation(operations):
	for operation in operations:
		if operation.get("op","") in ["discard","redraw","retain","recover","search"]: return true
	return false

func _flush_deferred_choices():
	while pending_choice.is_empty() and not _deferred_choices.is_empty():
		var action = _deferred_choices.pop_front()
		if not _request_choice(action.operations,action):
			_execute_operations(action.operations,action.context,"trigger",_source_id(action.context))

func _request_choice(operations, action, exclude_uid = -1):
	var draws_before = 0
	for operation in operations:
		var kind = str(operation.get("op",""))
		if kind == "draw": draws_before += int(operation.get("amount",0))
		if kind not in ["discard","redraw","retain","recover","search"]: continue
		var candidates = []
		var amount = int(operation.get("amount",1))
		if kind == "recover": candidates = discard_pile.duplicate()
		elif kind == "search":
			_search_plan = _simulate_search(amount)
			candidates = _search_plan.choices.duplicate()
		else:
			for card in hand:
				if card.uid != exclude_uid: candidates.append(card)
			if draws_before > 0:
				var simulated = _simulate_draw(draws_before)
				candidates.append_array(simulated.choices)
		if candidates.is_empty(): continue
		var maximum = mini(amount,candidates.size())
		var minimum = maximum if kind == "discard" else 1
		if kind in ["search","recover"]: maximum = 1
		var labels = {"discard":"选择要弃置的牌","redraw":"选择要替换的牌","retain":"选择保留至下回合的牌","recover":"选择一张弃牌回到手中","search":"查看牌堆顶牌，选择一张加入手牌"}
		pending_choice = {"kind":kind,"title":labels[kind],"candidates":candidates,"min":minimum,"max":maximum,"allow_cancel":action.get("allow_cancel",true)}
		_pending_action = action.duplicate()
		changed.emit()
		return true
	return false

func _simulate_draw(amount):
	var simulated_rng = RandomNumberGenerator.new()
	simulated_rng.seed = rng.seed
	simulated_rng.state = rng.state
	var simulated_draw = draw_pile.duplicate()
	var simulated_discard = discard_pile.duplicate()
	var choices = []
	var shuffles = 0
	for i in range(amount):
		if simulated_draw.is_empty() and not simulated_discard.is_empty():
			simulated_draw.append_array(simulated_discard)
			simulated_discard.clear()
			for n in range(simulated_draw.size()-1,0,-1):
				var swap_index = simulated_rng.randi_range(0,n)
				var entry = simulated_draw[n]
				simulated_draw[n] = simulated_draw[swap_index]
				simulated_draw[swap_index] = entry
			shuffles += 1
		if simulated_draw.is_empty(): break
		choices.append(simulated_draw.pop_back())
	return {"choices":choices,"draw":simulated_draw,"discard":simulated_discard,"rng_state":str(simulated_rng.state),"shuffles":shuffles}

func _simulate_search(amount):
	# Looking at cards is not drawing. A partial draw pile is never padded with discard.
	var available = draw_pile.size() if not draw_pile.is_empty() else discard_pile.size()
	return _simulate_draw(mini(amount,available))

func _card_cost(card):
	if card.get("fixed_cost",false): return int(card.get("cost",0))
	var cost = int(card.get("cost",0))
	for discount in _discounts:
		if discount.get("filter","") != "role" or not card.get("owner_ids",[]).is_empty(): cost -= int(discount.amount)
	return maxi(0,cost)

func _consume_discount(card):
	var kept = []
	for discount in _discounts:
		if discount.get("filter","") != "role" or not card.get("owner_ids",[]).is_empty():
			discount.uses = int(discount.get("uses",1)) - 1
			if int(discount.uses) > 0: kept.append(discount)
		else: kept.append(discount)
	_discounts = kept

func _choose_caster(card, requested):
	var owners = card.get("owner_ids",[])
	if owners.is_empty(): return ""
	if requested in owners: return requested
	return owners[0]

func _advance_enemy_phase(enemy):
	var phase = enemy.get("phase_two", {})
	if phase.is_empty() or int(enemy.get("phase_index", 0)) > 0 or int(enemy.hp) <= 0: return
	if float(enemy.hp) <= float(enemy.max_hp) * float(phase.get("threshold", .5)):
		enemy.phase_index = 1
		enemy.action_index = 0
		_note("%s进入「%s」，新的行动意图已展示。" % [enemy.name, phase.get("name", "第二阶段")])

func _set_intent(enemy):
	if int(enemy.hp) <= 0:
		enemy.intent = {"name":"退场","op":"none","amount":0,"hits":0}
		return
	var actions = enemy.get("phase_two", {}).get("actions", []) if int(enemy.get("phase_index", 0)) > 0 else enemy.get("actions", [])
	if actions.is_empty(): enemy.intent = {"name":"攻击","op":"attack","amount":7,"hits":1}
	else: enemy.intent = actions[int(enemy.action_index) % actions.size()].duplicate(true)
	if enemy.intent.get("op","") == "mimic":
		if _last_card_type == "attack":
			enemy.intent.op = "attack"
			enemy.intent.name = "模仿·攻击"
		else:
			enemy.intent.op = "block"
			enemy.intent.name = "模仿·格挡"
			enemy.intent.amount = 5
	if Night.enabled(self): NightEnemy.adjust_intent(self,enemy)
	enemy.intent.display_amount = _enemy_attack_amount(enemy, enemy.intent) if enemy.intent.get("op", "") in ["attack", "mimic"] else int(enemy.intent.get("amount", 0))
	if mechanics_profile=="v05" and mechanics_options.get("action_budget",true) and enemy.intent.get("op","") in ["attack","mimic"]:
		enemy.intent.damage_vector=_enemy_attack_vector(enemy,enemy.intent)
		enemy.intent.damage_vector[0]=maxi(0,int(enemy.intent.damage_vector[0])-int(enemy.get("weaken",0)))
		enemy.intent.total_damage=enemy.intent.damage_vector.reduce(func(total,amount):return int(total)+int(amount),0)
		enemy.intent.display_amount=int(enemy.intent.damage_vector[0])
	var pressure = content.get("rules", {}).get("enemy_pressure", {})
	if not pressure.is_empty():
		enemy.intent.pressure = get_enemy_pressure(enemy)
		enemy.intent.pressure_start = int({"normal":4, "elite":7, "boss":9}.get(str(enemy.get("tier", "normal")), 9)) if balance_profile == "v04" else int(pressure.get(str(enemy.get("tier", "normal")) + "_start", 1000000))
		enemy.intent.pressure_per_turn = 2 if balance_profile == "v04" and str(enemy.get("tier", "normal")) == "normal" else int(pressure.get("attack_per_turn", 1))
	if not enemy.get("phase_two", {}).is_empty():
		enemy.intent.phase_name = enemy.phase_two.get("name", "第二阶段") if int(enemy.get("phase_index", 0)) > 0 else "风暴前奏"
		enemy.intent.phase_threshold = float(enemy.phase_two.get("threshold", .5))
		enemy.intent.phase_active = int(enemy.get("phase_index", 0)) > 0

func _valid_target(index):
	if index >= 0 and index < enemies.size() and int(enemies[index].hp) > 0: return index
	return _first_living_enemy()

func _first_living_enemy():
	for i in range(enemies.size()):
		if int(enemies[i].hp) > 0: return i
	return -1

func _random_enemy(elite_priority = false):
	var choices = []
	for i in range(enemies.size()):
		if int(enemies[i].hp) > 0 and (not elite_priority or enemies[i].get("tier","") in ["elite","boss"]): choices.append(i)
	if choices.is_empty() and elite_priority: return _random_enemy(false)
	return choices[rng.randi_range(0,choices.size()-1)] if not choices.is_empty() else -1

func _all_in(required, available):
	if required.is_empty(): return false
	for ident in required:
		if ident not in available: return false
	return true

func _has_affordable_card():
	for instance in hand:
		var card = get_card(instance)
		if Night.enabled(self) and not card.get("playable",true): continue
		if card.cost <= energy and card.type != _sealed_type: return true
	return false

func _check_cost_lock():
	if result != "" or not player_turn or not pending_choice.is_empty() or hand.is_empty(): return
	for card in hand:
		var definition = get_card(card)
		if Night.enabled(self) and not definition.get("playable",true): continue
		if int(definition.get("cost",0)) <= energy: return
	_event("no_affordable_card",{"source":"system","owner_ids":[]})

func _check_result():
	if result != "": return
	if hp <= 0:
		hp = 0
		result = "lose"
		_presentation_event("battle_lose",{"source":"system"},{"amount":1})
		player_turn = false
		_note("演出暂告结束：全队生命归零。")
	elif not enemies.is_empty() and _first_living_enemy() == -1:
		result = "win"
		_presentation_event("battle_win",{"source":"system"},{"amount":1})
		player_turn = false
		_event("battle_win",{"source":"system","owner_ids":[]})
		_note("战斗胜利！")
	if result != "" and Night.enabled(self): NightEnemy.cleanup(self)

func _role_name(ident):
	return character_defs.get(ident,{}).get("name",ident)

func _note(message):
	log.append(str(message))
	if log.size() > 250: log.pop_front()
