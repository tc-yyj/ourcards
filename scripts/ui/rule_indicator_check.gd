extends SceneTree

var main
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures.append(text)
		push_error("RULE_INDICATOR " + text)

func _run() -> void:
	root.size = Vector2i(1920,1080)
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	main.run.start_new("0202101",20261018)
	main.run.acknowledge_acquisition()
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	var candidate: Dictionary = main.run.content.duplicate(true)
	candidate.rules["enemy_pressure"] = {"normal_start":6,"elite_start":8,"boss_start":10,"attack_per_turn":1}
	candidate.rules["bond_resource_limits"] = {"0305101":{"energy":3,"draw":2}}
	main.run.content = candidate
	main.run.party = ["0202101","0203101"]
	main.run.model.setup(candidate,main.run.party,main.run.deck,90,90,2,[],[],123,main.run.party,[{"id":"0501101","attack_share":.6},{"id":"0501102","attack_share":.6}],10)
	main.run.model.turn = 7
	main.run.model._used["bond_resource:0305101:energy:turn:7"] = 2
	main.run.model._used["bond_resource:0305101:draw:turn:7"] = 1
	for enemy in main.run.model.enemies: main.run.model._set_intent(enemy)
	main.run.model.enemies[0].weaken = 2
	main.run.changed.emit()
	await _frames()
	var pressure: Label = main.page.find_child("EnemyPressureIndicator",true,false)
	_check(pressure!=null and pressure.text.contains("第6回合") and pressure.text.contains("当前2层"),"升温读取配置时点与当前层数")
	_check(not pressure.text.contains("伤害+1"),"多敌份额下不承诺每层直接增加1伤害")
	var budget: Control = main.page.find_child("BondResourceBudgets",true,false)
	_check(budget!=null,"开启资源额度时展示本回合预算")
	_check(_labels(budget).any(func(label):return label.text.contains("回能 2/3") and label.text.contains("抽牌 1/2")),"回能与抽牌使用次数正确")
	var stars = get_nodes_in_group("bond_constellations").filter(func(node):return not node.is_queued_for_deletion())[0]
	var pair: Dictionary = candidate.bonds.filter(func(bond):return str(bond.id)=="0305101")[0]
	var tooltip: String = stars._bond_tooltip(pair)
	_check(tooltip.contains("本回合回能触发：2 / 3") and tooltip.contains("本回合抽牌触发：1 / 2"),"羁绊连线说明包含实时资源额度")
	_check(tooltip.contains(str(pair.source_upgraded_description)),"双升阶羁绊说明读取升阶值")
	var enemy = get_nodes_in_group("enemy_views").filter(func(node):return not node.is_queued_for_deletion() and int(node.index)==0)[0]
	var first := maxi(0,int(main.run.model.enemies[0].intent.display_amount)-2)
	_check(_labels(enemy).any(func(label):return label.text.contains("挥击  %d" % first)),"首段减伤后意图显示当前实际首段数值")
	_check(enemy.tooltip_text.contains("首段减伤2"),"意图说明明确减伤只作用首段")
	_check(main.page.find_child("EnemyPhaseIndicator",true,false)==null,"普通怪不展示首领阶段提示")
	await _capture("rules_revision_pressure_and_budgets")
	main.run.model.setup(candidate,main.run.party,main.run.deck,90,90,3,[],[],123,main.run.party,["0503103"],21)
	main.run.stage = 3
	main.run.model.enemies[0]["phase_two"] = {"name":"终场风暴","threshold":.5,"actions":[{"name":"终场声浪","op":"attack","amount":6,"hits":2},{"name":"最后重击","op":"attack","amount":16,"hits":1}]}
	main.run.model._set_intent(main.run.model.enemies[0])
	main.run.changed.emit()
	await _frames()
	var phase: Label = main.page.find_child("EnemyPhaseIndicator",true,false)
	_check(phase!=null and phase.text.contains("风暴前奏") and phase.text.contains("50%") and phase.text.contains("下个玩家回合"),"首阶段明确预告血线和延后切换时点")
	main.run.model.enemies[0].phase_index = 1
	main.run.model.enemies[0].action_index = 0
	main.run.model._set_intent(main.run.model.enemies[0])
	main.run.changed.emit()
	await _frames()
	phase = main.page.find_child("EnemyPhaseIndicator",true,false)
	_check(phase!=null and phase.text.contains("终场风暴") and not phase.text.contains("下个玩家回合"),"第二阶段显示当前终场风暴，不再重复未来预告")
	await _capture("rules_revision_optional_boss_phase")
	candidate.rules.enemy_pressure = {}
	candidate.rules.bond_resource_limits = {}
	main.run.model.enemies[0].phase_two = {}
	for data in main.run.model.enemies: main.run.model._set_intent(data)
	main.run.changed.emit()
	await _frames()
	_check(main.page.find_child("EnemyPressureIndicator",true,false)==null,"关闭升温配置后提示自然消失")
	_check(main.page.find_child("BondResourceBudgets",true,false)==null,"关闭资源额度后不遗留预算条")
	_check(main.page.find_child("EnemyPhaseIndicator",true,false)==null,"关闭首领阶段后不遗留预告条")
	print("RULE_INDICATOR_CHECKS ",checks," failures ",failures.size())
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	var f := FileAccess.open("res://builds/qa/rule_indicator_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"checks":checks,"failures":failures,"display":DisplayServer.get_name()},"  "))
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	quit(0 if failures.is_empty() else 1)

func _labels(node: Node) -> Array:
	var result: Array = []
	if node is Label: result.append(node)
	for child in node.get_children(): result.append_array(_labels(child))
	return result

func _frames() -> void:
	for i in range(8): await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
