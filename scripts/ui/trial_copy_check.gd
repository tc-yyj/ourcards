extends SceneTree

var main
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")
	create_timer(30).timeout.connect(func():push_error("TRIAL_COPY watchdog");quit(2))

func _check(ok: bool,message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("TRIAL_COPY "+message)

func _run() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	for dimensions in [Vector2i(1280,720),Vector2i(1024,768)]:
		root.size = dimensions
		await _frames()
		for stage in range(1,4):
			main.run.start_new("0202101",20261018)
			main.run.acknowledge_acquisition()
			main.run.stage = stage
			main.run.party = ["0202101","0203101","0201101"].slice(0,stage)
			main.run.route = main.run._make_route()
			main.run.message = ""
			main.run.changed.emit()
			await _frames()
			var tag := "%dx%d_stage%d" % [dimensions.x,dimensions.y,stage]
			var help: Label = _find_label(main.page,"战斗后选择卡牌，获得内容会单独展示。")
			_check(help!=null,tag+" 地图玩法说明存在")
			if help!=null:
				_check(help.get_visible_line_count()==help.get_line_count(),tag+" 地图说明所有行可见")
				if stage<3:
					_check(help.text.contains("招募对应角色可保留其试演牌") and help.text.contains("补给点可招募新成员"),tag+" 前两幕说明保留试演牌与招募")
				else:
					_check(help.text.contains("本位面结束归还试演牌") and help.text.contains("完成本次旅程") and not help.text.contains("可招募新成员"),tag+" 第三幕不再承诺后续招募")
			var save = _find_button(main.page,"保存并返回标题")
			_check(save!=null and save.get_global_rect().end.y<=1080,tag+" 三人侧栏保存按钮完整可见")
			if help!=null and save!=null: _check(help.get_global_rect().end.y<=save.global_position.y,tag+" 说明不遮挡保存按钮")
			await _capture("trial_copy_"+tag)
			main.run._add_card("0104101",true)
			main.run.acknowledge_acquisition()
			main._show_deck()
			await _frames()
			var deck_help: Label = _find_label(main.overlay,"角色专属牌与无色牌混合抽取。")
			_check(deck_help!=null and deck_help.get_visible_line_count()==deck_help.get_line_count(),tag+" 牌组提示完整可读")
			_check(deck_help.text.contains("招募对应角色可保留其试演牌与升级状态") if stage<3 else deck_help.text.contains("本位面结束归还试演借牌"),tag+" 牌组说明随位面切换")
			var borrowed: Array = main.overlay.find_children("*","PanelContainer",true,false).filter(func(node):return node.get_script()!=null and node.get_script().resource_path.ends_with("card_view.gd") and bool(node.card_data.get("temporary",false)))
			_check(not borrowed.is_empty() and borrowed[0].tooltip_text.contains("招募对应角色可转正保留") and borrowed[0].tooltip_text.contains("升级状态一并保留"),tag+" 借牌悬停说明保留升级规则")
			await _escape()
			_check(not main.modal_open,tag+" Esc关闭牌组恢复地图")
	main._show_help()
	await _frames()
	_check(_find_label(main.overlay,"第一位面选择首位角色").text.contains("第二、三位面招募新成员") and _find_label(main.overlay,"第一位面选择首位角色").text.contains("第三位面击败首领"),"玩法说明区分入口招募与终局")
	_check(_find_label(main.overlay,"回忆长廊可借用试演牌").text.contains("转正保留（含升级）"),"玩法说明解释借牌转正规则")
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	var f := FileAccess.open("res://builds/qa/trial_copy_report.json",FileAccess.WRITE)
	if f:f.store_string(JSON.stringify({"checks":checks,"failures":failures,"display":DisplayServer.get_name()},"  "))
	print("TRIAL_COPY_CHECKS ",checks," failures ",failures.size())
	quit(0 if failures.is_empty() else 1)

func _find_label(node: Node,prefix: String):
	if node is Label and node.text.contains(prefix) and not node.is_queued_for_deletion():return node
	for child in node.get_children():
		var found = _find_label(child,prefix)
		if found!=null:return found
	return null

func _find_button(node: Node,title: String):
	if node is Button and (node.text==title or node.text.ends_with("  " + title)) and not node.is_queued_for_deletion():return node
	for child in node.get_children():
		var found = _find_button(child,title)
		if found!=null:return found
	return null

func _escape() -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode=KEY_ESCAPE
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await _frames()

func _frames() -> void:
	for i in range(8):await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
