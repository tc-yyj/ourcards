extends SceneTree
var main
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
func _initialize() -> void:
	call_deferred("_run")
	create_timer(80).timeout.connect(func():push_error("FEEDBACK_UI watchdog");quit(2))
func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("FEEDBACK_UI " + message)
func _run() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled=false
	await _frames()
	for dimensions in [Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dimensions
		await _frames()
		var tag := "%dx%d" % [dimensions.x,dimensions.y]
		main._new_game()
		await _frames()
		_check(main.run.screen=="map" and main.run.party.is_empty() and main.run.deck.is_empty(),tag+" 新旅程先到地图，无角色/牌")
		var route=main.page.find_child("*",true,false)
		var supply: Button = _find_supply(main.page)
		_check(supply!=null and not supply.disabled,tag+" 最底补给点可点击")
		_check(main.page.find_child("MapLegend",true,false)!=null,tag+" 固定地图图例")
		await _capture("feedback_ui_"+tag+"_map_supply")
		_click(supply)
		await _frames()
		_check(main.run.screen=="choose",tag+" 点击补给进入首发选择")
		main._preview_character("0202101",true)
		await _frames()
		_check(_cards(main.overlay).size()==8,tag+" 首发预览显示8张实卡面")
		_check(main.overlay.find_children("AcquiredItem_relic*","",true,false).size()==2,tag+" 首发预览显示2件遗物")
		await _capture("feedback_ui_"+tag+"_preview")
		_click(main.overlay.find_child("ConfirmCharacter",true,false))
		await _frames()
		_check(main.run.party==["0202101"] and main.run.deck.size()==8,tag+" 确认首发获得8牌")
		_check(main.modal_kind=="acquisition" and _cards(main.overlay).size()==8,tag+" 领取后再次显示实卡结果")
		_check(main.run.pending_acquisition.size()==11,tag+" 初始8牌2遗物1唱片均有结果")
		var continue_button: Button=main.overlay.find_child("AcquisitionContinue",true,false)
		_check(continue_button!=null and continue_button.get_global_rect().end.y<=1080,tag+" 继续按钮始终可见")
		var expand_button: Button = main.overlay.find_child("ExpandAcquiredCards",true,false)
		_check(expand_button!=null and main.overlay.find_children("AcquiredItem_relic*","",true,false).size()==2,tag+" 已获得遗物纵向清单可读")
		await _capture("feedback_ui_"+tag+"_receipt_list")
		_click(expand_button)
		await _frames()
		await _capture("feedback_ui_"+tag+"_receipt_cards")
		var receipt_scroll: ScrollContainer=main.overlay.find_child("AcquisitionScroll",true,false)
		receipt_scroll.scroll_vertical=9999
		await _frames()
		await _capture("feedback_ui_"+tag+"_receipt_items")
		main._dismiss_modal()
		_check(main.modal_open and not main.run.pending_acquisition.is_empty(),tag+" Esc不会跳过已领取结果")
		_click(continue_button)
		await _frames()
		_check(main.run.pending_acquisition.is_empty() and not main.modal_open and main.run.deck.size()==8,tag+" ack只清提示不重复发牌")
		main.run.choose_node("0_0")
		if main.run.model==null:
			for node in main.run.get_map_nodes():
				if node.get("available",false) and node.get("type","")=="battle":
					main.run.choose_node(str(node.id));break
		await _frames()
		_check(main.run.model!=null,tag+" 地图可进入第一战")
		var orb: Control=main.page.find_child("EnergyOrb",true,false)
		var remaining: Label=main.page.find_child("RemainingEnergy",true,false)
		var recovery: Label=main.page.find_child("EnergyRecovery",true,false)
		_check(remaining!=null and remaining.text=="3" and not remaining.text.contains("/"),tag+" 当前能量独立大数字3")
		_check(recovery!=null and recovery.text=="每回合恢复 2",tag+" 基础恢复值另列2")
		_check(orb.tooltip_text.contains("山吹的三刀流鼓棒") and orb.tooltip_text.contains("下回合"),tag+" 能量说明具体遗物来源和重置")
		_check(main.page.find_child("RunHUD",true,false)!=null and main.page.find_child("RecordSlot2",true,false)!=null,tag+" 战斗贯穿资源栏及三唱片槽")
		_check(main.page.find_child("RelicIcon_0402102",true,false)!=null,tag+" 遗物用小图标且可悬停")
		await _capture("feedback_ui_"+tag+"_battle_energy")
		var health: Control=main.page.find_child("SharedTeamHealth",true,false)
		var hand: Control=main.page.find_child("HandScroll",true,false)
		_check(health.get_global_rect().end.y<hand.global_position.y+39,tag+" 我方生命栏避让扇形手牌")
		var friendly: Control=main.page.find_child("FriendlyStage",true,false)
		_check(friendly.get_global_rect().end.y+12<health.global_position.y,tag+" 角色脚下力量文字不被生命条遮挡")
		main._show_route_overview()
		await _frames()
		_check(main.modal_open and main.run.screen=="battle",tag+" 战中地图为只读总览")
		main._dismiss_modal()
		await _frames()
		_click(main.page.find_child("RecordSlot0",true,false))
		await _frames()
		_check(main.overlay.find_child("PlayRecord",true,false)!=null,tag+" 唱片槽点击可确认效果")
		var old_energy: int=main.run.model.energy
		_click(main.overlay.find_child("PlayRecord",true,false))
		await _frames()
		_check(main.run.model.records.is_empty() and main.run.model.energy==old_energy,tag+" 播放唱片更新槽位且不扣能量")
		main.run._prepare_reward()
		main.run.changed.emit()
		await _frames()
		if not main.run.pending_acquisition.is_empty():
			_click(main.overlay.find_child("AcquisitionContinue",true,false))
			await _frames()
		var reward_card: Control=main.page.find_child("RewardCard0",true,false)
		_check(reward_card!=null and reward_card.get_global_rect().end.y<=1080,tag+" 中央奖励实卡完整可见")
		await _capture("feedback_ui_"+tag+"_reward_cards")
		var before_deck: int=main.run.deck.size()
		_click(reward_card)
		await _frames()
		_check(main.run.deck.size()==before_deck+1 and main.modal_kind=="acquisition",tag+" 直接点卡面获得并展示结果")
		await _capture("feedback_ui_"+tag+"_single_card_receipt")
		_click(main.overlay.find_child("AcquisitionContinue",true,false))
		await _frames()
		for event_index in range(1,11):
			main.run._open_event("event_%02d" % event_index)
			main.run.changed.emit()
			await _frames()
			var first: Button=main.page.find_child("EventOption0",true,false)
			_check(first!=null and first.get_global_rect().end.x<=1920,tag+" 事件%d纵向选项可读" % event_index)
		main.run._open_event("event_05")
		main.run.changed.emit()
		await _frames()
		var event_option: Button=main.page.find_child("EventOption0",true,false)
		_check(event_option!=null and event_option.get_global_rect().end.x<=1920,tag+" 事件叙事使用纵向选项")
		await _capture("feedback_ui_"+tag+"_event")
		# A preserved upgraded audition card must be visible separately from new recruit cards.
		main.run.start_new("0202101",20261018)
		main.run.acknowledge_acquisition()
		main.run.stage=2
		main.run.screen="recruit"
		main.run.pending_trial_cards=[{"id":"0103101","uid":9990,"upgraded":true,"temporary":true}]
		main.run.changed.emit()
		await _frames()
		main._preview_character("0203101",false)
		await _frames()
		var preview_cards: Array=_cards(main.overlay)
		_check(preview_cards.size()==5 and preview_cards.any(func(card):return bool(card.card_data.get("upgraded",false))),tag+" 招募预览新增4牌及已升级借牌转正")
		await _capture("feedback_ui_"+tag+"_recruit_preview")
		_click(main.overlay.find_child("ConfirmCharacter",true,false))
		await _frames()
		_check(main.run.party.size()==2 and main.run.deck.size()==13,tag+" 招募确认保留借牌仅一次")
		_check(main.modal_kind=="acquisition" and main.run.pending_acquisition.size()==5,tag+" 招募展示领取结果")
		_click(main.overlay.find_child("AcquisitionContinue",true,false))
		await _frames()
		_check(not main.modal_open,tag+" 招募结果可确认继续")
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	var report := {"checks":checks,"failures":failures,"captures":captures,"display":DisplayServer.get_name()}
	var f:=FileAccess.open("res://builds/qa/feedback_ui_report.json",FileAccess.WRITE)
	if f:f.store_string(JSON.stringify(report,"  "))
	print("FEEDBACK_UI_CHECKS ",checks," failures ",failures.size())
	quit(0 if failures.is_empty() else 1)
func _find_supply(node: Node):
	if node is Button and node.text=="补给" and not node.is_queued_for_deletion():return node
	for child in node.get_children():
		var found=_find_supply(child)
		if found!=null:return found
	return null
func _cards(node: Node) -> Array:
	return node.find_children("*","PanelContainer",true,false).filter(func(child):return child.get_script()!=null and child.get_script().resource_path.ends_with("card_view.gd") and not child.is_queued_for_deletion())
func _click(control: Control) -> void:
	if control==null:return
	var point: Vector2=control.get_global_transform()*(control.size*.5)
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=point
		event.global_position=point
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		root.push_input(event,true)
func _frames() -> void:
	for index in range(10):await process_frame
func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	var target: String="res://builds/qa/"+name+".png"
	root.get_texture().get_image().save_png(target)
	captures.append(target)

