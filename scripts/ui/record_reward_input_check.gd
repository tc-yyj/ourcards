extends SceneTree

var main
var checks := 0
var failures: Array[String] = []
var qa_save := ""
var protected_path := ""
var protected_hash := ""

func _initialize() -> void:
	call_deferred("_run")
	create_timer(30).timeout.connect(func(): push_error("RECORD_REWARD_INPUT watchdog");quit(2))

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("RECORD_REWARD_INPUT " + message)

func _run() -> void:
	root.size = Vector2i(1920,1080)
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	qa_save = "res://builds/qa/record_reward_input_%d.json" % Time.get_ticks_usec()
	protected_path = ProjectSettings.globalize_path("user://ourcards_run_v1.json")
	protected_hash = _protected_hash()
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.save_path = qa_save
	main.run.persistence_enabled = true
	main.run.defaults.record_drop_chance = 1.0
	await _frames()
	await _win_with_full_records(false)
	var original: Array = main.run.records.duplicate()
	var pending := str(main.run.event_state.get("new_record",""))
	var continuation: Dictionary = main.run.event_state.reward_continuation.duplicate(true)
	var event_snapshot := JSON.stringify(main.run.event_state)
	var options_snapshot := JSON.stringify(main.run.options)
	await _capture("record_reward_revision_full")
	await _key(KEY_ESCAPE)
	await _click(_find_button(main.overlay,"保存并返回标题"))
	_check(main.run.screen=="title","满槽替换选择可从设置保存返回标题")
	await _click(_find_button(main.page,"继续旅程"))
	_check(main.run.screen=="event" and str(main.run.event_state.get("phase",""))=="record_replace","继续旅程恢复战利品唱片替换页")
	_check(JSON.stringify(main.run.event_state)==event_snapshot and JSON.stringify(main.run.options)==options_snapshot,"读档不重新抽取唱片或卡牌候选")
	var replace_option: Dictionary = main.run.options.filter(func(option):return str(option.id)=="replace:1")[0]
	await _click(_find_button(main.page,str(replace_option.title)))
	_check(main.run.screen=="reward","真实点击替换后继续进入卡牌奖励")
	_check(main.run.records==[original[0],pending,original[2]],"仅替换选中的第二张唱片并保持三格上限")
	_check(JSON.stringify(main.run.options)==JSON.stringify(continuation.options),"替换唱片不更换已生成的卡牌奖励")
	await _ack_acquisition()
	await _capture("record_reward_revision_cards")
	var old_size := int(main.run.deck.size())
	await _click(main.page.find_child("RewardCard0",true,false))
	_check(main.run.screen=="map" and main.run.step==1 and main.run.deck.size()==old_size+1,"领取卡牌后正常推进一个地图节点")
	await _ack_acquisition()
	await _win_with_full_records(false)
	original = main.run.records.duplicate()
	continuation = main.run.event_state.reward_continuation.duplicate(true)
	await _click(_find_button(main.page,"保留原有唱片"))
	_check(main.run.screen=="reward" and main.run.records==original,"真实点击放弃新唱片保留原三张并进入卡奖")
	_check(JSON.stringify(main.run.options)==JSON.stringify(continuation.options),"放弃唱片不丢失或重抽卡牌奖励")
	await _click(_find_button(main.page,"跳过选牌"))
	_check(main.run.screen=="map" and main.run.step==1,"放弃唱片并跳过卡奖仍正常推进一次")
	# Boss rewards must not recruit before the pending inventory choice and card reward finish.
	main.run.persistence_enabled = false
	await _win_with_full_records(true)
	_check(main.run.stage==1 and main.run.screen=="event","首领胜利先等待唱片选择，不提前跨位面")
	_check(main.run.upgraded_roles.has("0202101"),"首领专武升阶已经正确发放")
	await _click(_find_button(main.page,"保留原有唱片"))
	_check(main.run.screen=="reward" and main.run.stage==1,"首领奖励唱片放弃后仍需完成卡奖")
	await _click(_find_button(main.page,"跳过选牌"))
	_check(main.run.screen=="map" and main.run.stage==2 and not main.run.supply_completed,"首领唱片与卡奖结算后才进入第二位面入口补给")
	var route = get_nodes_in_group("route_maps").filter(func(node):return not node.is_queued_for_deletion())[0]
	await _click(route.buttons["supply_2"])
	_check(main.run.screen=="recruit" and main.run.party.size()==1 and main.run.step==0,"真实点击第二位面底部补给才进入招募")
	_check(_protected_hash()==protected_hash,"真实玩家存档哈希未变")
	var protected_ok := _protected_hash()==protected_hash
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(qa_save))
	var report := {"checks":checks,"failures":failures,"display":DisplayServer.get_name(),"protected_save_unchanged":protected_ok}
	var f := FileAccess.open("res://builds/qa/record_reward_input_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(report,"  "))
	print("RECORD_REWARD_INPUT_CHECKS ",checks," failures ",failures.size())
	quit(0 if failures.is_empty() else 1)

func _win_with_full_records(boss: bool) -> void:
	main.run.start_new("0202101",20261018)
	main.run.acknowledge_acquisition()
	main.run.records = ["0701101","0705101","0702101"]
	if boss:
		main.run.step = main.run.route.size()-1
		main.run.current_node = main.run.route.back()[0]
		main.run._begin_battle("boss")
	else:
		var node: Dictionary = main.run.get_map_nodes().filter(func(entry):return bool(entry.available))[0]
		main.run.choose_node(str(node.id))
	main.run.model.records = main.run.records.duplicate()
	main.run.model.hand = [{"uid":99001,"id":"0100101","upgraded":false,"temporary":false}]
	main.run.model._uid = 99001
	main.run.model.energy = 3
	for enemy in main.run.model.enemies: enemy.hp = 1
	main.run.changed.emit()
	await _frames()
	var views: Array = get_nodes_in_group("hand_views").filter(func(card):return not card.is_queued_for_deletion())
	_check(views.size()==1,"胜利前真实攻击手牌存在")
	await _click(views[0])
	await _ack_acquisition()
	_check(main.run.screen=="event" and str(main.run.event_state.get("phase",""))=="record_replace","实际最后一击后满三格唱片进入替换页")
	_check(main.run.options.size()==4,"替换页包含三张旧唱片和保留选项")
	_check(main.run.records.size()==3,"待选择期间唱片库存不越过三格")
	for option in main.run.options:
		var button = _find_button(main.page,str(option.title))
		_check(button!=null and button.get_global_rect().end.x<=1920,"满唱片选项按钮可见且不横向溢出")

func _protected_hash() -> String:
	return FileAccess.get_sha256(protected_path) if FileAccess.file_exists(protected_path) else "absent"


func _ack_acquisition() -> void:
	await _frames()
	if main.run.pending_acquisition.is_empty(): return
	var confirm: Button = main.overlay.find_child("AcquisitionContinue",true,false)
	if confirm == null: confirm = main.overlay.find_child("AcknowledgeAcquisition",true,false)
	_check(confirm != null and main.modal_open,"已获得物品有独立确认按钮")
	await _click(confirm)
	_check(main.run.pending_acquisition.is_empty() and not main.modal_open,"确认获得物品后不重复领取并返回底层流程")

func _find_button(node: Node, title: String):
	if node is Button and (node.text==title or node.text.ends_with("  " + title)) and not node.is_queued_for_deletion(): return node
	for child in node.get_children():
		var found = _find_button(child,title)
		if found!=null:return found
	return null

func _click(control: Control) -> void:
	_check(control!=null,"真实鼠标点击目标存在")
	if control==null:return
	var point := control.get_global_transform() * (control.size * .5)
	var motion := InputEventMouseMotion.new()
	motion.position=point
	motion.global_position=point
	root.push_input(motion,true)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position=point
		event.global_position=point
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await _frames()

func _key(code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await _frames()

func _frames() -> void:
	for i in range(8):await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
