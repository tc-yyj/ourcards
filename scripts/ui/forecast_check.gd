extends SceneTree

const Combat = preload("res://scripts/combat/combat_model.gd")
const Forecast = preload("res://scripts/ui/combat_forecast.gd")
var content: Dictionary = {}
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("FORECAST_CHECK " + message)

func _model(party: Array, card_id: String, data: Dictionary = {}, enemy_count: int = 1):
	var model = Combat.new()
	var encounter: Array = []
	for i in range(enemy_count): encounter.append({"id":"0501101","hp":40,"max_hp":40})
	model.setup(content if data.is_empty() else data,party,[{"uid":1,"id":card_id,"upgraded":false,"temporary":false}],90,90,1,[],[],123,[],encounter,1)
	model.energy = 10
	return model

func _run() -> void:
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	var rana_base := 0
	for card in content.cards:
		if str(card.id)=="0104104":
			for operation in card.operations:
				if str(operation.get("op",""))=="damage": rana_base += int(operation.amount)*int(operation.get("hits",1))
	var rana_total := rana_base+4
	var forecast = Forecast.new()
	var model = _model(["0204101"],"0104104")
	model.enemies[0].hp = 13
	var before := JSON.stringify(model.save_state())
	var content_before := JSON.stringify(content)
	forecast.prepare(model)
	var result: Dictionary = forecast.analyze(0,0)
	_check(bool(result.get("exact",false)),"乐奈确定性连携支持完整预估")
	_check(int(result.get("hp_loss",0))==13 and bool(result.get("kills_target",false)),"%d主伤害+2猫技能+2被动可补刀13血敌人" % rana_base)
	_check(forecast.tooltip(0,0).contains("可击败"),"补刀明确显示可击败当前目标")
	_check(JSON.stringify(model.save_state())==before,"预估不改变原始生命、牌堆、能量、次数和RNG")
	_check(JSON.stringify(content)==content_before,"预估不修改共享卡牌内容")
	model.play_card(0,0)
	_check(model.enemies[0].hp==0,"预估与实际猫补刀结果一致")
	model = _model(["0204101"],"0104104")
	model.enemies[0].block = 5
	forecast.prepare(model)
	result = forecast.analyze(0,0)
	_check(result.get("hp_loss",-1)==rana_total-5 and result.get("block_loss",-1)==5,"区分本体+两次猫伤害与格挡后的生命损失")
	_check(forecast.tooltip(0,0).contains("格挡"),"有敌方格挡时展示破除的格挡")
	model = _model(["0204101"],"0104104",{},3)
	forecast.prepare(model)
	result = forecast.analyze(0,2)
	_check(result.get("hp_losses",[])==[0,0,rana_total],"多敌预估只命中第三个指定目标")
	var aoe_content := content.duplicate(true)
	for card in aoe_content.cards:
		if str(card.id)=="0104104": card.operations = [{"op":"damage","amount":3,"hits":1,"target":"all_enemies"}]
	model = _model(["0204101"],"0104104",aoe_content,3)
	forecast.prepare(model)
	result = forecast.analyze(0,1)
	_check(result.get("hp_losses",[])==[3,5,3],"群体攻击区分每个目标，白猫仍只追加当前目标")
	var random_content := content.duplicate(true)
	for card in random_content.cards:
		if str(card.id)=="0104104": card.operations.append({"op":"exposed","amount":1,"selection":"random_elite_priority","target":"enemy"})
	model = _model(["0204101"],"0104104",random_content,3)
	before = JSON.stringify(model.save_state())
	forecast.prepare(model)
	_check(not bool(forecast.analyze(0,0).get("exact",false)),"含随机目标时不显示确定预估")
	_check(JSON.stringify(model.save_state())==before,"拒绝随机预估也不触碰原始RNG")
	var choice_content := content.duplicate(true)
	for card in choice_content.cards:
		if str(card.id)=="0104104": card.operations.append({"op":"discard","amount":1,"selection":"chosen_hand"})
	model = _model(["0204101"],"0104104",choice_content)
	forecast.prepare(model)
	_check(not bool(forecast.analyze(0,0).get("exact",false)),"依赖选牌的攻击不自动替玩家做选择")
	var draw_content := content.duplicate(true)
	for card in draw_content.cards:
		if str(card.id)=="0104104": card.operations.append({"op":"draw","amount":1})
	model = _model(["0204101"],"0104104",draw_content)
	forecast.prepare(model)
	_check(not bool(forecast.analyze(0,0).get("exact",false)),"隐藏抽取结果不用于精确伤害预估")
	model = _model(["0201101","0204101"],"0104104")
	forecast.prepare(model)
	_check(bool(forecast.analyze(0,0).get("exact",false)),"已结束的回合开始随机效果不会错误屏蔽当前确定攻击")
	model._triggers.append({"event":"after_attack","operations":[{"op":"exposed","amount":1,"selection":"random_elite_priority","target":"enemy"}],"_key":"forecast_fixture","_source":"power"})
	forecast.prepare(model)
	_check(not bool(forecast.analyze(0,0).get("exact",false)),"当前出牌可触发随机能力时退回主攻击预览")
	# Reproduce the observed trial-Soyo line: snack -> Soyo power -> jazz -> Rana strike.
	model = Combat.new()
	var sequence: Array = []
	var sequence_ids := ["0104201","0103301","0104103","0104101"]
	for i in range(sequence_ids.size()): sequence.append({"uid":i+1,"id":sequence_ids[i],"upgraded":false,"temporary":i==1})
	model.setup(content,["0204101"],sequence,70,90,1,[],[],123,[],[{"id":"0501101","hp":23,"max_hp":23},{"id":"0501102","hp":40,"max_hp":40}],5)
	model.energy = 3
	_check(_play_id(model,"0104201") and _play_id(model,"0103301"),"试用素世前置投喂和能力牌顺序可执行")
	var jazz := _find_card(model,"0104103")
	before = JSON.stringify(model.save_state())
	forecast.prepare(model)
	result = forecast.analyze(jazz,0)
	_check(bool(result.get("exact",false)) and int(result.get("hp_loss",0))==12,"预览保留既有固定加伤与白猫加成：爵士5+7")
	_check(JSON.stringify(model.save_state())==before,"试用羁绊预览不消耗猫强化与固定加伤")
	_play_id(model,"0104103")
	var strike := _find_card(model,"0104101")
	forecast.prepare(model)
	result = forecast.analyze(strike,0)
	_check(int(result.get("hp_loss",0))==11 and bool(result.get("kills_target",false)),"第二次羁绊后预览8+3，恰好补刀剩余11生命")
	_play_id(model,"0104101")
	_check(model.enemies[0].hp==0 and model.enemies[1].hp==40,"实际3能量连携击败23血指定目标，其他敌人不受伤")
	_check(model.hp==72 and model.block==7 and model.energy==0,"试用连携同时回复2生命、获得7格挡，不激活素世正式被动")
	var limited_content := content.duplicate(true)
	limited_content.rules["bond_resource_limits"] = {"0305101":{"energy":3,"draw":2}}
	model = _model(["0202101","0203101","0204101"],"0104104",limited_content)
	model.upgraded_roles = ["0202101","0203101"]
	model.last_owner_ids = ["0203101"]
	forecast.prepare(model)
	_check(bool(forecast.analyze(0,0).get("exact",false)),"三人队伍无关的升阶抽牌羁绊不会遮蔽乐奈确定攻击")
	model = _model(["0202101","0203101"],"0102101",limited_content)
	model.upgraded_roles = ["0202101","0203101"]
	model.last_owner_ids = ["0203101"]
	forecast.prepare(model)
	_check(not bool(forecast.analyze(0,0).get("exact",false)),"本次连携确实会触发隐藏抽牌时退回主攻击预览")
	model._used["bond_resource:0305101:draw:turn:%d" % int(model.turn)] = 2
	forecast.prepare(model)
	_check(bool(forecast.analyze(0,0).get("exact",false)),"抽牌额度已耗尽时根据真实保存额度恢复确定预估")
	model = _model(["0204101"],"0104104")
	forecast.prepare(model)
	before = JSON.stringify(model.save_state())
	var started := Time.get_ticks_usec()
	for i in range(100):
		forecast.prepare(model)
		forecast.analyze(0,0)
	var total_us := Time.get_ticks_usec()-started
	_check(JSON.stringify(model.save_state())==before,"连续100次独立快照模拟不改变战斗")
	if DisplayServer.get_name()!="headless": await _ui_hover_check()
	print("COMBAT_FORECAST_CHECKS ",checks," failures ",failures.size()," average_us ",total_us/100.0)
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	var f := FileAccess.open("res://builds/qa/forecast_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"checks":checks,"failures":failures,"uncached_average_us":total_us/100.0},"  "))
	quit(0 if failures.is_empty() else 1)

func _find_card(model, id: String) -> int:
	for i in range(model.hand.size()):
		if str(model.hand[i].id)==id: return i
	return -1

func _play_id(model, id: String) -> bool:
	var index := _find_card(model,id)
	return index>=0 and model.play_card(index,0)

func _ui_hover_check() -> void:
	root.size = Vector2i(1920,1080)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	main.run.start_new("0204101",20261018)
	main.run.acknowledge_acquisition()
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	main.run.model.hand = [main.run.model.make_card("0104104")]
	main.run.model.enemies[0].hp = 13
	main.run.model.enemies[0].block = 0
	main.run.model.energy = 10
	main.run.model.changed.emit()
	for i in range(10): await process_frame
	var card = get_nodes_in_group("hand_views").filter(func(view):return not view.is_queued_for_deletion())[0]
	var before := JSON.stringify(main.run.model.save_state())
	var motion := InputEventMouseMotion.new()
	motion.position = card.get_global_transform() * (card.size * .5)
	motion.global_position = motion.position
	root.push_input(motion,true)
	await create_timer(.8).timeout
	_check(card.tooltip_text.contains("13") and card.tooltip_text.contains("可击败当前目标"),"真实鼠标悬停显示猫补刀总生命损失")
	_check(JSON.stringify(main.run.model.save_state())==before,"真实卡牌悬停不改变战斗和RNG")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/qa/forecast_revision_cat_lethal.png")
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
