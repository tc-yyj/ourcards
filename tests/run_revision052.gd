extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const OUT := "res://builds/qa/revision054/compat_run_revision052/"
const OLD_MAP := "res://builds/qa/revision05/cantrip_reachability/reachable_seed_7.json"
const OLD_BATTLE := "res://builds/qa/revision05/cantrip_reachability/checkpoints/loaded_7_10024.json"
const ROLES := ["0201101","0202101","0203101","0204101","0205101"]
var checks := 0
var failures: Array = []
var evidence: Dictionary = {}

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label); push_error(label)

func read(path: String) -> Dictionary:
	var value=JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

func write(path:String,state:Dictionary)->void:
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(state))

func load_isolated(path:String):
	var game=Run.new()
	game.save_path=path
	var ok=game.continue_game()
	game.persistence_enabled=false
	return {"game":game,"ok":ok}

func save_state(game,name:String)->Dictionary:
	game.save_path=OUT+name+".json"
	game.persistence_enabled=true
	game.save_game()
	game.persistence_enabled=false
	return read(game.save_path)

func start(profile:String="v052",role:String="0202101"):
	var game=Run.new()
	game.persistence_enabled=false
	game.defaults["content_rules_profile"]=profile
	game.start_new(role,952001)
	game.acknowledge_acquisition()
	return game

func has_exhaust(card:Dictionary)->bool:
	return card.get("operations",[]).any(func(op):return str(op.get("op",""))=="exhaust")

func normalized_entries(entries:Array)->Array:
	var result=entries.duplicate(true)
	for entry in result:
		entry.uid=int(entry.uid)
		entry.upgraded=bool(entry.get("upgraded",false))
		entry.temporary=bool(entry.get("temporary",false))
	return result

func canonical(value):
	if value is Array:return value.map(func(item):return canonical(item))
	if value is Dictionary:
		var result={}
		for key in value:result[key]=canonical(value[key])
		return result
	if value is float and value==floor(value):return int(value)
	return value

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var pinned_game=start("v052")
	check(pinned_game.content_rules_profile=="v052","旧052专项显式固定内容档；新默认由054专项验证")
	for role in ROLES:
		var game=start("v052",role)
		check(game.run_rules_profile=="v05" and game.content_rules_profile=="v052","五首发内容与机制分离"+role)
		check(game.preview_initial_cards(role).size()==8 and game.deck.size()==8,"五首发初始8张未改"+role)
		game.choose_node(str(game.route[0][0].id))
		check(game.model.mechanics_profile=="v05" and game.model.content_rules_profile=="v052","五首发入场内容传模"+role)
		var saved=save_state(game,"first_battle_"+role)
		check(str(saved.content_rules_profile)=="v052" and str(saved.battle_snapshot.get("content_rules_profile",""))=="v052","五首发嵌套内容同档"+role)
		var loaded=load_isolated(game.save_path)
		check(loaded.ok and loaded.game.screen=="battle" and loaded.game.model!=null,"五首发实战存读"+role)
		if loaded.game.model!=null:check(loaded.game.model.save_state()==game.model.save_state(),"五首发实战快照相同"+role)
	var versions={}
	for profile in ["v052","v05","legacy_v04"]:
		var game=start(profile)
		if profile=="legacy_v04":
			game.defaults["run_rules_profile"]="legacy_v04"
			game.start_new("0202101",952002)
			game.acknowledge_acquisition()
		check(game.content_rules_profile==profile,"新局显式内容档"+profile)
		for id in ["0102201","0104203"]:
			for upgraded in [false,true]:
				check(has_exhaust(game.get_card({"id":id,"upgraded":upgraded}))==(profile=="v052"),"两卡基础升级消耗隔离"+profile+id+str(upgraded))
		for category in ["cards","characters","bonds"]:
			for raw in game.content.get(category,[]):
				var chosen:Dictionary=game.get_card(str(raw.id)) if category=="cards" else (game.get_character(str(raw.id)) if category=="characters" else game.get_bond(str(raw.id)))
				var field="v052_definition" if profile=="v052" else "v05_definition" if profile=="v05" else "legacy_definition"
				var expected:Dictionary=raw.get(field,raw)
				check(not chosen.has("v052_definition") and not chosen.has("v05_definition") and not chosen.has("legacy_definition"),"展示定义无嵌套版本"+profile+str(raw.id))
				for key in ["name","owner_ids","cost","operations","upgrade_operations","description","description_upgraded","triggers","upgraded_operations"]:
					if expected.has(key):check(chosen.get(key)==expected.get(key),"完整内容版本字段"+profile+category+str(raw.id)+key)
				if category=="cards":
					var plus=game.get_card({"id":str(raw.id),"upgraded":true})
					check(plus.get("operations",[])==expected.get("upgrade_operations",expected.get("operations",[])),"升级效果按内容档"+profile+str(raw.id))
		var saved=save_state(game,"map_"+profile)
		var loaded=load_isolated(game.save_path)
		check(loaded.ok and loaded.game.content_rules_profile==profile,"三内容身份存读"+profile)
		versions[profile]={"saved":saved.content_rules_profile,"restored":loaded.game.content_rules_profile}
	# Genuine immutable-v05 acquisition and battle fixtures have no content field.
	for source in [OLD_MAP,OLD_BATTLE]:
		var original=read(source)
		check(not original.has("content_rules_profile"),"真实旧v05无新字段"+source)
		var before_hash=FileAccess.get_sha256(source)
		var loaded=load_isolated(source)
		check(loaded.ok and loaded.game.run_rules_profile=="v05" and loaded.game.content_rules_profile=="v05","真实旧v05不被新默认覆盖"+source)
		check(loaded.game.deck==normalized_entries(original.deck) and loaded.game.party==original.party and loaded.game.upgraded_roles==original.upgraded_roles,"真实旧v05 UID升级角色保留"+source)
		check(loaded.game.gold==int(original.gold),"真实旧v05金币保留"+source)
		check(not has_exhaust(loaded.game.get_card("0102201")) and not has_exhaust(loaded.game.get_card({"id":"0104203","upgraded":true})),"真实旧v05卡规则不静默更换"+source)
		if source==OLD_BATTLE:
			check(loaded.game.screen=="battle" and loaded.game.model!=null,"真实旧战斗未回地图重置")
			if loaded.game.model!=null:
				check(loaded.game.model.content_rules_profile=="v05","真实旧战斗内容身份")
				for field in ["hand","draw_pile","discard_pile","exhaust_pile","power_pile","energy","turn","stats","_turn_cards","_turn_strength","_flat"]:
					check(canonical(loaded.game.model.save_state().get(field))==canonical(original.battle_snapshot.get(field)),"真实旧战斗活跃状态"+field)
		else:
			# This real route connects to a shop, then its next ordinary battle.
			# The visible rightmost battle on the first row is not connected.
			loaded.game.choose_node("stage3_step4_2")
			loaded.game.resolve_node("shop_leave")
			var nodes=loaded.game.get_map_nodes().filter(func(n):return n.available and str(n.type)=="battle")
			check(not nodes.is_empty(),"旧真实18牌后续正常战斗可达")
			if not nodes.is_empty():
				loaded.game.choose_node(str(nodes[0].id))
				check(loaded.game.model.content_rules_profile=="v05" and not has_exhaust(loaded.game.model.get_card({"id":"0102201"})),"旧真实旅程后续战斗仍旧定义")
		var out=save_state(loaded.game,"old_roundtrip_"+source.get_file())
		var again=load_isolated(loaded.game.save_path)
		check(again.ok and again.game.content_rules_profile=="v05" and out.battle_snapshot.content_rules_profile=="v05","旧档新字段落盘往返")
		check(FileAccess.get_sha256(source)==before_hash,"真实旧证据原文件未改")
	# Missing pre-v05 run identity always maps to legacy, regardless of defaults.
	for map_kind in ["legacy7","ensemble36_v1"]:
		var old=Run.new()
		old.persistence_enabled=false
		old.defaults["run_rules_profile"]="legacy_v04"
		old.defaults["map_profile"]=map_kind
		old.start_new("0202101",952003)
		old.acknowledge_acquisition()
		old.choose_node(str(old.route[0][0].id))
		var saved=save_state(old,"legacy_missing_"+map_kind)
		for key in ["content_rules_profile","run_rules_profile"]:saved.erase(key)
		saved.battle_snapshot.erase("content_rules_profile")
		saved.battle_snapshot.erase("mechanics_profile")
		write(old.save_path,saved)
		var loaded=load_isolated(old.save_path)
		check(loaded.ok and loaded.game.content_rules_profile=="legacy_v04" and loaded.game.model.content_rules_profile=="legacy_v04","v03/v04缺字段隔离"+map_kind)
	# Reject corrupt/contradictory profile saves before partially assigning state.
	var battle=start()
	battle.choose_node(str(battle.route[0][0].id))
	var valid=save_state(battle,"mismatch_base")
	var variants=[]
	for bad in ["unknown",null,52,"legacy_v04"]:
		var changed=valid.duplicate(true)
		changed.content_rules_profile=bad
		variants.append(changed)
	var nested=valid.duplicate(true)
	nested.battle_snapshot.content_rules_profile="v05"
	variants.append(nested)
	nested=valid.duplicate(true)
	nested.battle_snapshot.erase("content_rules_profile")
	variants.append(nested)
	nested=valid.duplicate(true)
	nested.battle_snapshot.mechanics_profile="legacy_v04"
	variants.append(nested)
	for i in range(variants.size()):
		var path=OUT+"invalid_%d.json"%i
		write(path,variants[i])
		var loaded=load_isolated(path)
		check(not loaded.ok and loaded.game.screen=="title" and loaded.game.party.is_empty(),"非法内容身份无半恢复%d"%i)
	evidence={"checks":checks,"failures":failures,"versions":versions,"old_map":OLD_MAP,"old_battle":OLD_BATTLE,"source_sha256":FileAccess.get_sha256("res://scripts/run/run_controller.gd"),"default_sha256":FileAccess.get_sha256("res://data/run_defaults.json"),"content_sha256":FileAccess.get_sha256("res://data/generated/content.json")}
	write(OUT+"result.json",evidence)
	print("RUN_REVISION052 "+JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
