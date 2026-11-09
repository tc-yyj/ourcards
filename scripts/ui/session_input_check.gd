extends SceneTree

var main
var checks := 0
var failures: Array[String] = []
var qa_save := ""
var protected_hash := ""
var protected_path := ""

func _initialize() -> void:
	call_deferred("_run")
	create_timer(30).timeout.connect(func(): push_error("SESSION_INPUT watchdog");quit(2))

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("SESSION_INPUT " + message)

func _run() -> void:
	root.size = Vector2i(1920,1080)
	root.gui_embed_subwindows = true
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	qa_save = "res://builds/qa/session_input_%d.json" % Time.get_ticks_usec()
	protected_path = ProjectSettings.globalize_path("user://ourcards_run_v1.json")
	protected_hash = FileAccess.get_sha256(protected_path) if FileAccess.file_exists(protected_path) else "absent"
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.save_path = qa_save
	main.run.persistence_enabled = true
	await _frames()
	await _click(_find_button(main.page,"开始新的旅程"))
	_check(main.run.screen=="map" and main.run.party.is_empty(),"标题先显示集合补给入口地图")
	var initial_route = get_nodes_in_group("route_maps").filter(func(node):return not node.is_queued_for_deletion())[0]
	await _click(initial_route.buttons["supply_1"])
	_check(main.run.screen=="choose", "实际鼠标点击入口补给进入角色选择")
	# Select a member in the expandable roster before opening its shared preview.
	await _click(main.page.find_child("RoleSelect_0202101",true,false))
	var starter = main.page.find_child("PreviewSelectedCharacter",true,false)
	_check(starter!=null,"真实角色启程按钮存在")
	await _click(starter)
	_check(main.modal_open and main.run.party.is_empty(),"选择角色先展示未领取的卡牌预览")
	await _click(main.overlay.find_child("ConfirmCharacter",true,false))
	await _ack_acquisition()
	var route = get_nodes_in_group("route_maps").filter(func(node):return not node.is_queued_for_deletion())[0]
	var node: Dictionary = main.run.get_map_nodes().filter(func(entry):return bool(entry.available))[0]
	await _click(route.buttons[str(node.id)])
	_check(main.run.screen=="battle","实际鼠标从标题、角色选择和地图进入战斗")
	main.run.model.hp = 77
	main.run.model.block = 9
	main.run.model.energy = 3
	var snapshot := JSON.stringify(main.run.model.save_state())
	await _key(KEY_ESCAPE)
	_check(main.modal_open,"Esc真实输入打开设置")
	await _click(_find_button(main.overlay,"保存并返回标题"))
	_check(main.run.screen=="title" and FileAccess.file_exists(qa_save),"设置保存到专用QA文件并返回标题")
	var resume = _find_button(main.page,"继续旅程")
	_check(resume!=null and not resume.disabled,"专用QA存档对应继续按钮可用")
	await _click(resume)
	_check(main.run.screen=="battle","继续旅程恢复战斗页")
	_check(JSON.stringify(main.run.model.save_state())==snapshot,"UI保存与加载完整保留手牌、敌人、能量、格挡和RNG")
	_reset_pair_battle()
	main.run.model.records = ["0705101","0701101"]
	main.run.changed.emit()
	await _frames()
	var before_record := JSON.stringify(main.run.model.save_state())
	await _click(main.page.find_child("RecordSlot0",true,false))
	_check(main.modal_open,"点击顶部唱片打开受益角色选择")
	await _choose_second_character()
	await _key(KEY_ESCAPE)
	_check(not main.modal_open,"Esc取消唱片选择窗口")
	_check(JSON.stringify(main.run.model.save_state())==before_record,"取消唱片不消耗库存、次数、能量或改变角色力量")
	await _click(main.page.find_child("RecordSlot0",true,false))
	await _choose_second_character()
	var energy := int(main.run.model.energy)
	await _click(_find_button(main.overlay,"播放"))
	_check(int(main.run.model.strength.get("0203101",0))==2 and int(main.run.model.strength.get("0202101",0))==0,"实际下拉选择使素世获得力量，爱音不误领")
	_check(main.run.model.records.size()==1 and int(main.run.model.records_played)==1,"播放后仅消耗一张唱片与本回合次数")
	_check(int(main.run.model.energy)==energy,"唱片真实使用不消耗能量")
	var remaining: Button = main.page.find_child("RecordSlot0",true,false)
	_check(remaining!=null and remaining.disabled and remaining.tooltip_text.contains("春日影"),"使用唱片后剩余春日影唱片本回合变为不可用")
	await _click(remaining)
	_check(not main.modal_open,"真实点击不可用唱片不会打开误导弹窗")
	_reset_pair_battle()
	main.run.model.energy = 3
	main.run.changed.emit()
	await _frames()
	await _click(_hand_card("0102101"))
	await _click(_hand_card("0103201"))
	var generated = _hand_card("0102199")
	_check(generated!=null and main.run.model.hand.size()==1,"角色被动连携生成哈后立刻新增可见手牌")
	_check(main.run.model.exhaust_pile.any(func(entry):return str(entry.id)=="0103201"),"素世补能牌使用后进入消耗堆")
	_check(generated.get_global_rect().end.y<=1080 and bool(generated.playable),"生成手牌完整显示且可立即打出")
	_check(generated.tooltip_text.contains("战斗生成") and not generated.tooltip_text.contains("归还"),"战斗生成牌与回忆借牌使用不同的持续说明")
	await _capture("session_revision_generated_ha")
	var before_ha_energy := int(main.run.model.energy)
	await _click(generated)
	_check(main.run.model.hand.is_empty(),"实际点击生成哈会消耗这张牌且不会无限再生成")
	_check(int(main.run.model.energy)==before_ha_energy,"生成哈实际不消耗能量")
	_check(main.run.model.exhaust_pile.size()==2,"生成哈与补能牌均显示在消耗堆")
	await _click(main.page.find_child("DrawPileButton",true,false))
	var tabs: TabContainer = main.overlay.find_children("*","TabContainer",true,false)[0]
	var bar := tabs.get_tab_bar()
	var tab_rect := bar.get_tab_rect(2)
	await _click_point(bar.global_position+tab_rect.get_center())
	_check(tabs.current_tab==2,"牌堆窗口可用真实鼠标切到消耗页")
	await _capture("session_revision_exhaust_pile")
	await _key(KEY_ESCAPE)
	_check(not main.modal_open,"Esc关闭牌堆后可继续战斗")
	_check((FileAccess.get_sha256(protected_path) if FileAccess.file_exists(protected_path) else "absent")==protected_hash,"真实玩家存档内容未发生改变")
	main.run.persistence_enabled = false
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(qa_save))
	print("SESSION_INPUT_CHECKS ",checks," failures ",failures.size())
	var f := FileAccess.open("res://builds/qa/session_input_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"checks":checks,"failures":failures,"protected_save_unchanged":(FileAccess.get_sha256(protected_path) if FileAccess.file_exists(protected_path) else "absent")==protected_hash,"display":DisplayServer.get_name()},"  "))
	quit(0 if failures.is_empty() else 1)

func _reset_pair_battle() -> void:
	main.run.party = ["0202101","0203101"]
	main.run.stage = 2
	main.run.step = 0
	main.run.hp = 78
	main.run.max_hp = 90
	main.run.deck = [{"uid":1,"id":"0102101","upgraded":false,"temporary":false},{"uid":2,"id":"0103201","upgraded":false,"temporary":false}]
	main.run._uid = 2
	main.run.route = main.run._make_route()
	main.run.current_node = main.run.route[0][0]
	main.run._begin_battle("battle")
	main.run.changed.emit()


func _ack_acquisition() -> void:
	await _frames()
	if main.run.pending_acquisition.is_empty(): return
	var confirm: Button = main.overlay.find_child("AcquisitionContinue",true,false)
	if confirm == null: confirm = main.overlay.find_child("AcknowledgeAcquisition",true,false)
	_check(confirm != null and main.modal_open,"实际获得清单有确认按钮")
	await _click(confirm)
	_check(main.run.pending_acquisition.is_empty() and not main.modal_open,"确认获得清单后恢复流程")

func _choose_second_character() -> void:
	var controls: Array = main.overlay.find_children("*","OptionButton",true,false)
	_check(controls.size()==1,"强化唱片提供角色下拉框")
	if controls.is_empty(): return
	var chooser: OptionButton = controls[0]
	await _click(chooser)
	var popup := chooser.get_popup()
	_check(popup.visible,"真实点击打开角色下拉菜单")
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check(chooser.selected==1,"真实键盘输入可在下拉菜单选择素世")

func _hand_card(id: String):
	for card in get_nodes_in_group("hand_views"):
		if not card.is_queued_for_deletion() and str(card.card_data.get("id",""))==id: return card
	return null

func _find_button(node: Node, text: String):
	if node is Button and (node.text==text or node.text.ends_with("  " + text)) and not node.is_queued_for_deletion(): return node
	for child in node.get_children():
		var found = _find_button(child,text)
		if found!=null: return found
	return null

func _buttons(node: Node, text: String) -> Array:
	var result: Array = []
	if node is Button and (node.text==text or node.text.ends_with("  " + text)) and not node.is_queued_for_deletion(): result.append(node)
	for child in node.get_children(): result.append_array(_buttons(child,text))
	return result

func _has_label(node: Node, text: String) -> bool:
	if node is Label and (node.text==text or node.text.ends_with("  " + text)): return true
	for child in node.get_children():
		if _has_label(child,text): return true
	return false

func _click(control: Control) -> void:
	_check(control!=null,"真实点击目标控件存在")
	if control==null: return
	await _click_point(control.get_global_transform() * (control.size * .5))

func _click_point(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event,true)
		await process_frame
	await _frames()

func _key(code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event,true)
		await process_frame
	await _frames()

func _frames() -> void:
	for i in range(8): await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
