extends SceneTree

var main
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("UI_CHECK " + message)

func _run() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	main._new_game()
	await _frames()
	_check(main.run.screen == "map" and main.run.party.is_empty(), "标题的新旅程按钮先进入底部补给地图")
	main.run.choose_node("supply_1")
	await _frames()
	_check(main.run.screen == "choose", "点击入口补给进入角色选择")
	main._preview_character("0202101", true)
	await _frames()
	var initial_confirm: Button = main.overlay.find_child("ConfirmCharacter", true, false)
	_check(initial_confirm != null and main.run.party.is_empty(), "首发卡牌补给预览确认前未发放")
	initial_confirm.pressed.emit()
	await _frames()
	var acknowledge: Button = main.overlay.find_child("AcquisitionContinue", true, false)
	if acknowledge == null: acknowledge = main.overlay.find_child("AcknowledgeAcquisition", true, false)
	_check(acknowledge != null and main.run.pending_acquisition.size() == (11 if str(main.run.map_profile)=="legacy7" else 12), "确认首发后展示八牌两遗物一唱片及当前版本金币")
	acknowledge.pressed.emit()
	await _frames()
	_check(main.run.screen == "map", "选择角色进入地图")
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	await _frames()
	_check(main.run.screen == "battle", "地图节点进入战斗")
	var deck_focus = _find_prefix(main.page, "牌组 ")
	if deck_focus != null:
		deck_focus.grab_focus()
	var turn_before_shortcut: int = main.run.model.turn
	var space_key := InputEventKey.new()
	space_key.keycode = KEY_SPACE
	space_key.pressed = true
	root.push_input(space_key, true)
	space_key = InputEventKey.new()
	space_key.keycode = KEY_SPACE
	space_key.pressed = false
	root.push_input(space_key, true)
	await _frames()
	_check(main.run.model.turn == turn_before_shortcut + 1 and not main.modal_open, "按钮持有键盘焦点时空格仍结束回合")
	main.run.model.hand = [{"uid":9001,"id":"0100201","upgraded":false,"temporary":false},{"uid":9002,"id":"0100101","upgraded":false,"temporary":false}]
	main.run.model.energy = 5
	main.run.model.changed.emit()
	await _frames()
	var card = _hand(0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	card.gui_input.emit(down)
	_check(main.run.model.hand.size() == 2, "鼠标按下不抢先出牌，保留拖动机会")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	card.gui_input.emit(up)
	card.gui_input.emit(down)
	card.gui_input.emit(up)
	_check(main.run.model.hand.size() == 1, "旧卡片瞬间重复点击不会误打相邻卡牌")
	await _frames()
	_check(main.run.model.hand.size() == 1, "鼠标抬起正确打出一张牌")
	_check(main.run.model.block >= 5, "点击防御牌获得格挡")
	_check(main.run.model.energy == 4, "点击出牌正确扣能量")
	card = _hand(0)
	card.gui_input.emit(down)
	card.dragged = true
	card.gui_input.emit(up)
	_check(main.run.model.hand.size() == 1, "拖牌不会同时触发点击出牌")
	var enemy = get_nodes_in_group("enemy_views")[0]
	var old_hp := int(main.run.model.enemies[0].hp)
	enemy.card_dropped.emit(0, 0, 9002)
	await _frames()
	_check(main.run.model.enemies[0].hp < old_hp, "拖牌到敌人正确出牌并伤害目标")
	main._show_deck()
	_check(main.modal_open, "牌组窗口可打开")
	main._dismiss_modal()
	_check(not main.modal_open, "牌组窗口可关闭")
	main.run.model.hand = [{"uid":9010,"id":"0103203","upgraded":false,"temporary":false},{"uid":9011,"id":"0100101","upgraded":false,"temporary":false},{"uid":9012,"id":"0100201","upgraded":false,"temporary":false}]
	main.run.model.energy = 5
	main.run.model.changed.emit()
	await _frames()
	main._play_card(0)
	await _frames()
	_check(not main.run.model.pending_choice.is_empty(), "需弃牌的卡正确请求选择")
	_check(main.modal_open, "待选择卡牌自动打开选择窗口")
	var selection = _find_button(main.overlay, "选择")
	_check(selection != null, "选牌窗口存在可用选项")
	if selection != null:
		selection.button_pressed = true
		var confirm = _find_prefix(main.overlay, "确认选择")
		_check(confirm != null and not confirm.disabled, "选择数量有效时可确认")
		if confirm != null:
			confirm.pressed.emit()
	await _frames()
	_check(main.run.model.pending_choice.is_empty(), "真实UID选牌后成功完成出牌")
	main.run.party = ["0202101", "0203101"]
	main.run.model.party = main.run.party.duplicate()
	main.run.model.hand = [{"uid":9030,"id":"dual_0305101","upgraded":false,"temporary":false},{"uid":9031,"id":"0100101","upgraded":false,"temporary":false}]
	main.run.model.energy = 5
	main.run.model.changed.emit()
	await _frames()
	main._play_card(0)
	var caster = _find_button(main.overlay, "千早爱音")
	_check(caster != null, "双色牌显示出牌角色选择")
	if caster != null:
		caster.pressed.emit()
		_check(not main.run.model.hand.any(func(c): return int(c.uid) == 9030), "双色角色选择正常打出原牌")
		caster.pressed.emit()
	_check(main.run.model.hand.any(func(c): return int(c.uid) == 9031), "双色角色选择旧按钮双击不会误打下一张牌")
	await _frames()
	main.run.model.hand = [{"uid":9020,"id":"0100201","upgraded":false,"temporary":false}]
	main.run.model._sealed_type = "skill"
	main.run.model.changed.emit()
	await _frames()
	_check(not _hand(0).playable, "封牌状态下手牌显示为不可打出")
	main._show_statuses()
	_check(main.modal_open, "战斗状态详情可以打开")
	main._close_modal()
	main.run.model.pending_choice = {"title":"必须完成的选择","kind":"discard","candidates":main.run.model.hand,"min":1,"max":1,"allow_cancel":false}
	main.run.changed.emit()
	await _frames()
	main._dismiss_modal()
	_check(main.modal_open and not main.run.model.pending_choice.is_empty(), "必须完成的选牌不会被Esc取消")
	_check(_find_button(main.overlay, "取消出牌") == null, "必须完成的选牌不显示误导取消按钮")
	main.run.model.pending_choice = {}
	main._close_modal()
	main.run.model.counter_count = 1
	main.run.model._counter_charges = [3]
	main.run.model._counter_bonus = 0
	main.run.model._first_counter_bonus = 0
	main.run.model.enemies[0].intent = {"name":"测试挥击","op":"attack","amount":7,"hits":1}
	main.run.model.block = 100
	main.run.changed.emit()
	await _frames()
	var turn_before := int(main.run.model.turn)
	var enemy_hp_before := int(main.run.model.enemies[0].hp)
	var end_button = _find_button(main.page, "结束回合  [空格]")
	_check(end_button != null, "结束回合真实按钮存在")
	end_button.pressed.emit()
	end_button.pressed.emit()
	_check(int(main.run.model.turn) == turn_before + 1, "旧结束回合按钮同帧双击只推进一个回合")
	_check(int(main.run.model.enemies[0].hp) == enemy_hp_before - 3, "敌方回合真实反击造成伤害")
	_check(_has_label(main.effects, "−3"), "反击造成的敌人生命变化出现浮字")
	_check(_has_label(main.effects, "第 %d 回合" % (turn_before + 1)), "新回合出现清晰短提示")
	await _frames()
	main.run.model.records = ["0701101", "0705101"]
	main._confirm_record(0)
	_check(main.overlay.find_children("*", "OptionButton", true, false).is_empty(), "普通治疗唱片不显示无关角色选择")
	main._close_modal()
	await _frames()
	main._confirm_record(1)
	_check(main.overlay.find_children("*", "OptionButton", true, false).size() == 1, "角色强化唱片显示受益角色选择")
	var play_record = _find_button(main.overlay, "播放")
	play_record.pressed.emit()
	_check(int(main.run.model.strength.get("0202101", 0)) == 2, "强化唱片正确给予所选角色力量")
	print("UI_INTERACTION_CHECKS ", checks, " failures ", failures.size())
	await create_timer(1.0).timeout
	main.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _frames() -> void:
	await process_frame
	await process_frame

func _hand(index: int):
	for card in get_nodes_in_group("hand_views"):
		if card.index == index and not card.is_queued_for_deletion():
			return card
	return null

func _find_button(node: Node, text: String):
	if node is Button and (node.text == text or node.text.ends_with("  " + text)) and not node.is_queued_for_deletion():
		return node
	for child in node.get_children():
		var found = _find_button(child, text)
		if found != null:
			return found
	return null

func _find_prefix(node: Node, text: String):
	if node is Button and node.text.begins_with(text) and not node.is_queued_for_deletion():
		return node
	for child in node.get_children():
		var found = _find_prefix(child, text)
		if found != null:
			return found
	return null

func _has_label(node: Node, text: String) -> bool:
	if node is Label and (node.text == text or node.text.ends_with("  " + text)) and not node.is_queued_for_deletion():
		return true
	for child in node.get_children():
		if _has_label(child, text):
			return true
	return false
