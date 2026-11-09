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
		push_error("EVENT_UI " + text)

func _run() -> void:
	root.size = Vector2i(1920,1080)
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	main.run.start_new("0202101",20261018)
	main.run.acknowledge_acquisition()
	main.run.party.append("0203101")
	for index in range(1,11):
		main.run.hp = 3 if index in [2,3] else 90
		main.run._open_event("event_%02d" % index)
		main.run.changed.emit()
		await _frames()
		_check(main.run.screen=="event","事件%d进入独立事件页" % index)
		for option in main.run.options:
			var button = _find_button(main.page,str(option.title))
			_check(button!=null,"事件%d选项文本可读" % index)
			if button==null: continue
			_check(button.disabled==bool(option.get("disabled",false)),"事件%d不可选状态与规则一致" % index)
			_check(button.get_global_rect().end.x<=1920,"事件%d选项不超出屏幕" % index)
			if button.disabled:
				_check(not button.tooltip_text.is_empty(),"不可选事件提供具体原因")
				var before: String = JSON.stringify(main.run.event_state)
				var pos: Vector2 = button.get_global_transform() * (button.size * .5)
				_click(pos)
				await _frames()
				_check(JSON.stringify(main.run.event_state)==before,"真实鼠标点击禁用选项不会推进事件")
		if index==10: await _capture("event_revision_encore")
	main.run.hp = 90
	main.run._add_card("0102101",true)
	main.run.acknowledge_acquisition()
	main.run._event_card_picker("upgrade",0)
	main.run.changed.emit()
	await _frames()
	var temporary_previews: Array = main.page.find_children("*","PanelContainer",true,false).filter(func(node): return node.get_script()!=null and node.get_script().resource_path.ends_with("card_view.gd") and bool(node.card_data.get("temporary",false)))
	_check(not temporary_previews.is_empty(),"事件升级临时卡保留临时标记")
	if not temporary_previews.is_empty():
		_check(bool(temporary_previews[0].card_data.get("preview_upgraded",false)),"事件升级显示升级后规则")
	await _capture("event_revision_upgrade_picker")
	# Event combat releases its model when it opens a targeted reward. UI effects must retain the action snapshot.
	main.run._open_event("event_05")
	main.run.changed.emit()
	await _frames()
	var accept = _find_button(main.page,"接下补位")
	accept.pressed.emit()
	await _frames()
	_check(main.run.screen=="battle","事件按钮可进入遭遇战")
	for enemy in main.run.model.enemies: enemy.hp = 1
	main.run.model.hand = [{"uid":91000,"id":"0100101","upgraded":false,"temporary":false}]
	main.run.model.energy = 5
	main.run.model.changed.emit()
	await _frames()
	main._play_card(0)
	await _frames()
	_check(main.run.screen=="event" and main.run.event_state.get("phase","")=="targeted_role","最后一击后UI正确进入事件定向奖励")
	_check(main.run.model==null,"事件释放战斗模型后特效没有访问失效对象")
	print("EVENT_UI_CHECKS ",checks," failures ",failures.size())
	var f := FileAccess.open("res://builds/qa/event_ui_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"checks":checks,"failures":failures,"display":DisplayServer.get_name()},"  "))
	await create_timer(.4).timeout
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	quit(0 if failures.is_empty() else 1)

func _find_button(node: Node, text: String):
	if node is Button and (node.text==text or node.text.ends_with("  " + text)) and not node.is_queued_for_deletion(): return node
	for child in node.get_children():
		var found = _find_button(child,text)
		if found!=null: return found
	return null

func _click(point: Vector2) -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event,true)

func _frames() -> void:
	for i in range(8): await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
