extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const OUT="res://builds/qa/revision054/ui_source/"
const OLD_BATTLE="res://builds/qa/revision05/cantrip_reachability/checkpoints/loaded_7_10024.json"
const ROLES=["0201101","0202101","0203101","0204101","0205101"]
var main
var checks:=0
var failures: Array=[]
var details: Dictionary={}
var before: Dictionary={}

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	before=hashes()
	call_deferred("run_check")
	create_timer(55).timeout.connect(func():quit(2))

func check(value: bool,label: String):
	checks+=1
	if not value:failures.append(label);push_error("UI054 "+label)

func hashes() -> Dictionary:
	var result: Dictionary={}
	for file in ["scripts/main.gd","scripts/run/run_controller.gd","scripts/combat/combat_model.gd","scripts/ui/ui_audio.gd","data/generated/content.json","data/run_defaults.json"]:
		result[file]=FileAccess.get_sha256("res://"+file)
	return result

func read(path: String) -> Dictionary:
	var value=JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

func write(path: String,data: Dictionary):
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(data,"  "))

func canonical(value):
	if value is Array:return value.map(func(item):return canonical(item))
	if value is Dictionary:
		var result: Dictionary={}
		for key in value:result[key]=canonical(value[key])
		return result
	if value is float and value==floor(value):return int(value)
	return value

func stripped(definition: Dictionary) -> Dictionary:
	var result=definition.duplicate(true)
	for key in ["legacy_definition","v05_definition","v052_definition"]:result.erase(key)
	return result

func exhaust(card: Dictionary) -> bool:
	return card.get("operations",[]).any(func(op):return str(op.get("op",""))=="exhaust")

func frames(count:=10):
	for i in range(count):await process_frame

func capture(name: String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+name+".png")

func texts(parent: Node) -> String:
	var result: Array[String]=[]
	for node in parent.find_children("*","Label",true,false):result.append(str(node.text))
	return "\n".join(result)

func click(point: Vector2):
	var motion=InputEventMouseMotion.new();motion.position=point;motion.global_position=point;root.push_input(motion,true)
	for pressed in [true,false]:
		var event=InputEventMouseButton.new();event.position=point;event.global_position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event,true)
	await frames()

func isolated_restore(state: Dictionary,name: String) -> Dictionary:
	var path=OUT+name+".json"
	write(path,state)
	var restored=Run.new();restored.save_path=path
	var ok=restored.continue_game()
	restored.persistence_enabled=false
	return {"ok":ok,"run":restored}

func save(run,name: String) -> Dictionary:
	run.save_path=OUT+name+".json";run.persistence_enabled=true
	run.save_game();run.persistence_enabled=false
	return read(run.save_path)

func start(run,profile: String,role: String="0203101"):
	run.persistence_enabled=false
	run.defaults["run_rules_profile"]="legacy_v04" if profile=="legacy_v04" else "v05"
	run.defaults["content_rules_profile"]=profile
	run.start_new(role,954001)
	run.acknowledge_acquisition()
	run.choose_node(str(run.route[0][0].id))

func run_check():
	main=load("res://scenes/main/main.tscn").instantiate();root.add_child(main)
	main.run.persistence_enabled=false;main.run.save_path=OUT+"isolated_active.json"
	main.audio.configure_settings(OUT+"isolated_settings.cfg");main.audio.set_muted(true)
	root.size=Vector2i(1280,720);await frames()
	check(main._ui_content_profile()=="v054","title reads v054 new-game default")
	check(main._rules_version_text()=="v0.5.4内容 · v0.5机制","title separates v054 content / v05 mechanics")
	check(main._character_description(main.run.get_character("0203101")).contains("回复3生命"),"title role wording uses explicit new-game definition, not uninitialized legacy")
	main._show_help();await frames()
	check(texts(main.overlay).contains("回合末回复3生命1次"),"title help reads current selected healing3")
	await capture("title_v054_help");main._close_modal()
	for role in ROLES:
		var run=Run.new();start(run,"v054",role)
		check(run.content_rules_profile=="v054" and run.run_rules_profile=="v05","new profile identity "+role)
		check(run.deck.size()==8 and run.model.hand.size()==5 and run.model.base_energy==2,"initial deck8 draw5 energy2 unchanged "+role)
		check(run.model.content_rules_profile=="v054" and run.model.mechanics_profile=="v05","encounter forwards profiles "+role)
		var state=save(run,"first_battle_"+role)
		check(str(state.content_rules_profile)=="v054" and str(state.battle_snapshot.content_rules_profile)=="v054","nested saved identity "+role)
		var loaded=isolated_restore(state,"restore_"+role)
		check(loaded.ok and canonical(loaded.run.model.save_state())==canonical(run.model.save_state()),"first battle roundtrip exact "+role)
	var profile_values: Dictionary={}
	for profile in ["v054","v052","v05","legacy_v04"]:
		main._close_modal();start(main.run,profile);await frames()
		var amount=3 if profile=="v054" else 4
		var role=main.run.get_character("0203101")
		check(main._character_turn_end_heal(role)==amount,"selected character trigger amount "+profile)
		check(main._character_description(role).contains(str(amount)),"role description selected numeric value "+profile)
		for id in ["0102201","0104203"]:
			for upgraded in [false,true]:check(exhaust(main.run.get_card({"id":id,"upgraded":upgraded}))==(profile in ["v054","v052"]),"cantrip exhaust preserved "+profile+id+str(upgraded))
		var status=main.run.model.get_status_summary()
		var rows=status.filter(func(row):return str(row.get("id",""))=="soyo_end_heal")
		if profile!="legacy_v04":
			check(rows.size()==1 and int(rows[0].value)==amount and str(rows[0].description).contains("治疗%d一次"%amount),"structured status amount and wording "+profile)
			var chip=main.page.find_child("State_soyo_end_heal",true,false)
			check(chip!=null,"formal Soyo structured state chip visible "+profile)
			if chip!=null:
				check(chip.tooltip_text.contains("实际值：%d"%amount),"state tooltip selected value "+profile)
				await click(chip.get_global_rect().get_center())
				check(main.modal_open and texts(main.overlay).contains("实际值：%d"%amount),"real pointer opens numeric status detail "+profile)
				await capture(profile+"_status_detail");main._close_modal();await frames()
		main._show_help();await frames()
		var help=texts(main.overlay)
		if profile!="legacy_v04":check(help.contains("回合末回复%d生命1次"%amount),"help amount follows profile "+profile)
		check(help.contains("本局包含v0.5.2卡牌修复")== (profile in ["v054","v052"]),"two-card exhaust help only appropriate profiles "+profile)
		await capture(profile+"_help");main._close_modal();await frames()
		main._show_settings();await frames()
		check(main.overlay.find_child("SettingsRulesVersion",true,false).text.contains(main._rules_version_text()),"settings identifies active saved profile "+profile)
		check(main.overlay.find_child("MuteSFX",true,false)!=null,"SFX mute control remains "+profile)
		main._close_modal();await frames()
		var saved=save(main.run,"profile_"+profile)
		var restored=isolated_restore(saved,"profile_restored_"+profile)
		check(restored.ok and restored.run.content_rules_profile==profile,"all profile save/restore identity "+profile)
		check(main._character_turn_end_heal(restored.run.get_character("0203101"))==amount,"saved role numeric definition retained "+profile)
		profile_values[profile]={"heal":amount,"content":main.run.content_rules_profile,"mechanics":main.run.run_rules_profile}
	# Complete v052 definitions: do not silently inherit current fields other than metadata.
	var frozen=Run.new();frozen.run_rules_profile="v05";frozen.content_rules_profile="v052"
	for category in ["cards","characters","bonds"]:
		for raw in frozen.content.get(category,[]):
			var selected=frozen.get_card(str(raw.id)) if category=="cards" else (frozen.get_character(str(raw.id)) if category=="characters" else frozen.get_bond(str(raw.id)))
			check(raw.has("v052_definition") and canonical(selected)==canonical(stripped(raw.v052_definition)),"complete frozen052 definition "+category+str(raw.id))
	# Real v05 battle lacks content identity and must never inherit today's default.
	var old_source_hash=FileAccess.get_sha256(OLD_BATTLE)
	var legacy_state=read(OLD_BATTLE)
	var old=isolated_restore(legacy_state,"real_v05_copy")
	check(old.ok and old.run.content_rules_profile=="v05" and old.run.model.content_rules_profile=="v05","genuine missing-profile v05 stays frozen")
	check(main._character_turn_end_heal(old.run.get_character("0203101"))==4 and not exhaust(old.run.get_card("0102201")),"genuine v05 heal4 and old zero-cost rule preserved")
	check(FileAccess.get_sha256(OLD_BATTLE)==old_source_hash,"genuine old fixture immutable")
	# Corrupt nested identity is rejected before partial restoration.
	var valid=read(OUT+"first_battle_0203101.json")
	for nested in ["v052","v05","legacy_v04","unknown"]:
		var bad=valid.duplicate(true);bad.battle_snapshot.content_rules_profile=nested
		var loaded=isolated_restore(bad,"rejected_nested_"+nested)
		check(not loaded.ok and loaded.run.party.is_empty(),"reject contradictory nested content "+nested)
	main.queue_free();await process_frame
	details={"checks":checks,"failures":failures,"profiles":profile_values,"resources_before":before,"resources_after":hashes(),"scope":"Targeted source GPU UI/profile save compatibility; zero full journeys; isolated save and audio settings only."}
	write(OUT+"report.json",details)
	print("UI054 "+JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
