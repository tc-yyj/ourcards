extends RefCounted
## UI-only forecast. It never calls play_card on the live model or reveals hidden cards.

const Combat = preload("res://scripts/combat/combat_model.gd")
const CHOICE_OR_HIDDEN_OPS = ["discard","redraw","retain","recover","search","draw"]
const CARD_PHASE_EVENTS = ["before_attack","owner_attack","after_attack","owner_card_played","skill_played","power_played","zero_cost_played","same_owner_two_cards","pair_alternation","bond","block_gained","before_cat_attack","before_hp_loss","hp_lost","no_affordable_card","battle_win"]
var snapshot: Dictionary = {}
var content: Dictionary = {}
var cache: Dictionary = {}

func prepare(model) -> void:
	snapshot = model.save_state()
	content = model.content
	cache.clear()

func analyze(hand_index: int, target: int, caster: String = "") -> Dictionary:
	var key := "%d:%d:%s" % [hand_index,target,caster]
	if cache.has(key): return cache[key]
	var result := _simulate(hand_index,target,caster)
	cache[key] = result
	return result

func _simulate(hand_index: int, target: int, caster: String) -> Dictionary:
	var unavailable := {"exact":false}
	if snapshot.is_empty() or not snapshot.get("pending_choice",{}).is_empty(): return unavailable
	var hand: Array = snapshot.get("hand",[])
	var enemies: Array = snapshot.get("enemies",[])
	if hand_index<0 or hand_index>=hand.size() or target<0 or target>=enemies.size(): return unavailable
	var clone = Combat.new()
	if not clone.restore_state(content,snapshot): return unavailable
	var card: Dictionary = clone.get_card(clone.hand[hand_index])
	if card.get("type","")!="attack" or not clone.can_play(hand_index): return unavailable
	if bool(card.get("dual",false)) and caster=="": return {"exact":false,"reason":"双色牌的完整伤害取决于所选出牌角色。"}
	if not _safe_operations(card.get("operations",[])): return unavailable
	for trigger in snapshot.get("_triggers",[]):
		if str(trigger.get("event","")) in CARD_PHASE_EVENTS and not _safe_operations(trigger.get("operations",[])):
			return unavailable
	# An unrelated upgraded pair in a three-member team must not hide a deterministic attack.
	for bond in _potential_bonds(card):
		var pair: Array = bond.get("owner_ids",[])
		var upgraded: bool = pair.all(func(id):return id in snapshot.get("upgraded_roles",[]))
		var operations: Array = bond.get("upgraded_operations" if upgraded else "operations",[])
		var effective_operations: Array = []
		var limits: Dictionary = content.get("rules",{}).get("bond_resource_limits",{}).get(str(bond.get("id","")),{})
		for operation in operations:
			var kind := str(operation.get("op",""))
			var use_key := "bond_resource:%s:%s:turn:%d" % [str(bond.get("id","")),kind,int(snapshot.get("turn",0))]
			if limits.has(kind) and int(snapshot.get("_used",{}).get(use_key,0))>=int(limits[kind]): continue
			effective_operations.append(operation)
		if not _safe_operations(effective_operations): return unavailable
	clone.interactive_choices = false
	var old_rng: int = clone.rng.state
	if not clone.play_card(hand_index,target,caster): return unavailable
	if clone.rng.state!=old_rng or not clone.pending_choice.is_empty(): return unavailable
	var hp_losses: Array[int] = []
	var block_losses: Array[int] = []
	var kills: Array[bool] = []
	for i in range(enemies.size()):
		hp_losses.append(maxi(0,int(enemies[i].hp)-int(clone.enemies[i].hp)))
		block_losses.append(maxi(0,int(enemies[i].get("block",0))-int(clone.enemies[i].get("block",0))))
		kills.append(int(enemies[i].hp)>0 and int(clone.enemies[i].hp)==0)
	return {"exact":true,"hp_loss":hp_losses[target],"block_loss":block_losses[target],"kills_target":kills[target],"hp_losses":hp_losses,"block_losses":block_losses,"kills":kills,"target":target}

func _safe_operations(operations: Array) -> bool:
	for operation in operations:
		if str(operation.get("op","")) in CHOICE_OR_HIDDEN_OPS: return false
		if str(operation.get("op",""))=="bond": return false
		if not str(operation.get("selection","")).is_empty(): return false
		if str(operation.get("target","")).contains("random"): return false
		if not _safe_operations(operation.get("operations",[])): return false
	return true

func _potential_bonds(card: Dictionary) -> Array:
	var result: Array = []
	if bool(card.get("break_chain",false)) or bool(card.get("dual",false)): return result
	var owners: Array = card.get("owner_ids",[])
	var previous: Array = snapshot.get("last_owner_ids",[])
	var available: Array = snapshot.get("party",[])+snapshot.get("trial_owner_ids",[])
	for bond in content.get("bonds",[]):
		var pair: Array = bond.get("owner_ids",[])
		if not pair.all(func(id):return id in available): continue
		var crossed := false
		for before in previous:
			for current in owners:
				if before!=current and before in pair and current in pair: crossed = true
		if crossed: result.append(bond)
	return result

func tooltip(hand_index: int, target: int, caster: String = "") -> String:
	var result := analyze(hand_index,target,caster)
	if not bool(result.get("exact",false)): return str(result.get("reason",""))
	var text := "预计削减当前目标 %d 点生命。" % int(result.hp_loss)
	if int(result.block_loss)>0: text += "\n预计破除 %d 点格挡。" % int(result.block_loss)
	text += "\n已计入生效的白猫、连携与格挡。"
	if bool(result.kills_target): text += "\n可击败当前目标。"
	var enemies: Array = snapshot.get("enemies",[])
	for i in range(result.hp_losses.size()):
		if i!=target and int(result.hp_losses[i])>0:
			text += "\n%s：生命 −%d%s" % [str(enemies[i].get("name","其他敌人")),int(result.hp_losses[i]),"（可击败）" if bool(result.kills[i]) else ""]
	return text
