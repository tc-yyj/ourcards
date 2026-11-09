extends RefCounted
## Detached display data. Rule decisions and mutations stay in the core model.

static func snapshot(run, selected_target: int, input_blocked: bool = false) -> Dictionary:
	var state := {"schema_version":1,"screen":str(run.screen),"available":false,"input_blocked":input_blocked}
	var model = run.model
	if model == null:
		return state
	state.merge({"available":true,"model_id":model.get_instance_id(),"epoch":int(model.presentation_epoch),"sequence":int(model.presentation_seq),"turn":int(model.turn),"selected_target":selected_target,"result":str(model.result),"player_turn":bool(model.player_turn),"profile":str(model.content_rules_profile),"hp":int(model.hp),"max_hp":int(model.max_hp),"block":int(model.block),"energy":model.get_energy_breakdown().duplicate(true),"statuses":model.get_status_summary().duplicate(true),"pending_choice":model.pending_choice.duplicate(true),"bond_budgets":model.get_bond_resource_budgets().duplicate(true)},true)
	var cards: Array = []
	for i in range(model.hand.size()):
		var instance: Dictionary = model.hand[i]
		var definition: Dictionary = model.get_card(instance).duplicate(true)
		definition["temporary"] = bool(instance.get("temporary",false))
		definition["generated"] = bool(instance.get("generated",definition.get("generated",false))) and not definition.has("transformed_from")
		definition["battle_generated_status"] = bool(instance.get("battle_generated_status",false))
		definition["battle_only"] = bool(instance.get("battle_only",definition.get("battle_only",false)))
		definition["battle_negative"] = bool(definition.get("battle_negative",false)) or definition.battle_generated_status
		definition["special_link"] = bool(definition.get("special_link",false))
		definition["upgraded"] = bool(instance.get("upgraded",false))
		definition["instance_uid"] = int(instance.get("uid",-1))
		var needs_target: bool = model.card_needs_target(definition) if model.has_method("card_needs_target") and str(model.content_rules_profile) == "night_v1" else false
		var target_valid: bool = selected_target >= 0 and selected_target < model.enemies.size() and int(model.enemies[selected_target].get("hp",0)) > 0
		cards.append({"index":i,"uid":definition.instance_uid,"card":definition,"playable":bool(model.can_play(i)) and not input_blocked,"target_required":needs_target,"target_uid":int(model.enemies[selected_target].get("enemy_uid",selected_target+1)) if target_valid else -1,"target_name":str(model.enemies[selected_target].get("name","")) if target_valid else "","unavailable_reason":str(model.card_unavailable_reason(i)) if model.has_method("card_unavailable_reason") else ""})
	state["hand"] = cards
	state["pending_card"] = pending_card(model)
	state["enemies"] = model.enemies.duplicate(true)
	var roles: Array = []
	for role_id in model.party:
		roles.append({"id":str(role_id),"definition":run.get_character(str(role_id)).duplicate(true),"strength":int(model.strength.get(str(role_id),0)),"upgraded":model.upgraded_roles.has(role_id)})
	state["roles"] = roles
	state["trial_owner_ids"] = model.trial_owner_ids.duplicate(true)
	state["records"] = model.records.duplicate(true)
	state["relics"] = model.relics.duplicate(true)
	state["piles"] = {"draw":model.draw_pile.size(),"discard":model.discard_pile.size(),"exhaust":model.exhaust_pile.size(),"power":model.power_pile.size()}
	state["night"] = model.get_night_presentation().duplicate(true) if model.has_method("get_night_presentation") else {}
	return state

static func feedback(model, epoch: int, after_sequence: int) -> Dictionary:
	var changed_epoch := epoch != int(model.presentation_epoch)
	var events: Array = []
	if not changed_epoch:
		for event in model.presentation_events:
			if int(event.get("epoch",-1)) == epoch and int(event.get("seq",0)) > after_sequence:
				events.append(event.duplicate(true))
	return {"epoch":int(model.presentation_epoch),"sequence":int(model.presentation_seq),"reset":changed_epoch,"events":events}

static func pending_card(model) -> Dictionary:
	if str(model.content_rules_profile) != "night_v1" or model.pending_choice.is_empty(): return {}
	var action: Dictionary = model.get("_pending_action")
	var instance: Dictionary = {}
	var source_uid: int = int(action.get("uid",-1))
	if source_uid > 0:
		for entry in model.hand:
			if int(entry.get("uid",-2)) == source_uid:
				instance = entry
				break
	elif str(action.get("kind","")) == "card":
		var index: int = int(action.get("index",-1))
		if index >= 0 and index < model.hand.size(): instance = model.hand[index]
	elif str(action.get("kind","")) == "draw_discard":
		instance = action.get("context",{}).get("instance",{})
	if instance.is_empty(): return {}
	var card: Dictionary = model.get_card(instance).duplicate(true)
	return {"uid":int(instance.get("uid",-1)),"card":card,"tooltip_lines":card.get("tooltip_lines",[]).duplicate(true)}
