extends RefCounted

const SUPPORTED := ["legacy_v04","v05","v052","v054","night_v1"]
const SNAPSHOTS := ["legacy_definition","v05_definition","v052_definition","v054_definition"]

static func supports(profile: String) -> bool:
	return profile in SUPPORTED

static func enabled(entry: Dictionary, profile: String) -> bool:
	return not entry.has("introduced_profile") or str(entry.introduced_profile) == profile

static func definition(entry: Dictionary, profile: String) -> Dictionary:
	if not enabled(entry,profile): return {}
	var key: String = {"legacy_v04":"legacy_definition","v05":"v05_definition","v052":"v052_definition","v054":"v054_definition"}.get(profile,"")
	var result: Dictionary = entry.duplicate(true)
	if not str(key).is_empty() and entry.get(key) is Dictionary:
		result = entry[key].duplicate(true)
	for snapshot in SNAPSHOTS: result.erase(snapshot)
	return result

static func combo_display(card: Dictionary, card_upgraded: bool, formal_party: Array, upgraded_roles: Array) -> Dictionary:
	if card.get("category","") != "special_combo": return card
	var owners: Array = card.get("owner_ids",[])
	var both: bool = owners.size() == 2 and owners.all(func(owner):return owner in formal_party and owner in upgraded_roles)
	for state in card.get("night_copy_states",[]):
		if bool(state.card_upgraded) != card_upgraded or bool(state.both_formal_roles_upgraded) != both: continue
		card.tooltip_sections = [{"title":"卡牌效果","text":str(state.core_description)},{"title":"羁绊效果","text":str(state.bond_description)}]
		card.description = str(state.core_description)+" 发动对应羁绊一次。"+str(state.get("resolution_tail",""))
		card.tooltip_lines = card.get("tooltip_lines",[]).duplicate()
		card.tooltip_lines.append(str(state.get("upgrade_explanation","")))
		break
	return card
