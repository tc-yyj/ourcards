extends SceneTree

var main
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("CARD_LAYOUT " + message)

func _run() -> void:
	root.size = Vector2i(1920,1080)
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames(3)
	main.run.start_new("0203101",20261018)
	main.run.acknowledge_acquisition()
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	main.run.model.hand = []
	var fixture := ["0103102","0101104","dual_0308101","0102199","0105103"]
	for i in range(fixture.size()):
		main.run.model.hand.append({"uid":88000+i,"id":fixture[i],"upgraded":i%2==1,"temporary":i==2})
	main.run.model.energy = 10
	main.run.model.changed.emit()
	await _frames(10)
	var hand := _hand()
	_check(hand.size()==5,"五张长标题/长规则/双色/升级牌均显示")
	for card in hand:
		_check_card(card,"手牌 "+str(card.card_data.name))
		_check(Rect2(Vector2.ZERO,Vector2(1920,1080)).encloses(_visual_bounds(card)),"长牌旋转后的四角完整处于屏幕 "+str(card.card_data.name))
	await _capture("cards_revision_long_hand")
	# Every base and upgraded card is measured with the real CJK font and wrapping.
	var v: VBoxContainer = main._modal("卡面完整性检查")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation",16)
	grid.add_theme_constant_override("v_separation",16)
	scroll.add_child(grid)
	var previews: Array = []
	for definition in main.run.content.get("cards",[]):
		for upgraded in [false,true]:
			var data: Dictionary = main.run.get_card({"id":str(definition.id),"upgraded":upgraded})
			data["preview_upgraded"] = upgraded
			var card = load("res://scripts/ui/card_view.gd").new()
			card.configure(data,-1,main._card_color(data),true,true)
			grid.add_child(card)
			previews.append(card)
	await _frames(12)
	for card in previews:
		_check_card(card,"预览 "+str(card.card_data.name))
	await _capture("cards_revision_all_previews")
	main._close_modal()
	await _frames(3)
	main.run.model.hand = []
	for i in range(20):
		main.run.model.hand.append({"uid":89000+i,"id":"0100101","upgraded":false,"temporary":false})
	main.run.model.enemies[0].hp = 500
	main.run.model.enemies[0].max_hp = 500
	main.run.model.changed.emit()
	await _frames(10)
	hand = _hand()
	_check(hand.size()==20,"二十张手牌没有数量上限或丢失")
	var hand_scroll: ScrollContainer = main.page.find_child("HandScroll",true,false)
	_check(hand_scroll.get_h_scroll_bar().max_value>hand_scroll.size.x,"长手牌启用横向滚动")
	hand_scroll.scroll_horizontal = int(hand_scroll.get_h_scroll_bar().max_value)
	await _frames(4)
	var last = hand.filter(func(card): return card.index==19)[0]
	var point: Vector2 = last.get_global_transform() * (last.size * .5)
	_check(hand_scroll.get_global_rect().has_point(point),"可滚动到第二十张手牌")
	var old_scroll := int(hand_scroll.scroll_horizontal)
	var wheel := InputEventMouseButton.new()
	wheel.position = point
	wheel.global_position = point
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel,true)
	await _frames(3)
	_check(int(hand_scroll.scroll_horizontal)<old_scroll,"鼠标悬在卡面上也可用滚轮查看长手牌")
	hand_scroll.scroll_horizontal = int(hand_scroll.get_h_scroll_bar().max_value)
	await _frames(3)
	point = last.get_global_transform() * (last.size * .5)
	var down := InputEventMouseButton.new()
	down.position = point
	down.global_position = point
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	root.push_input(down,true)
	await process_frame
	var up := InputEventMouseButton.new()
	up.position = point
	up.global_position = point
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	root.push_input(up,true)
	await _frames(5)
	_check(main.run.model.hand.size()==19 and not main.run.model.hand.any(func(entry):return int(entry.uid)==89019),"鼠标可正确打出滚动后的第二十张牌")
	await _capture("cards_revision_twenty_hand")
	print("CARD_LAYOUT_CHECKS ",checks," failures ",failures.size()," previews ",previews.size())
	var report := {"checks":checks,"failures":failures,"previews":previews.size(),"display":DisplayServer.get_name()}
	var f := FileAccess.open("res://builds/qa/card_layout_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(report,"  "))
	main.queue_free()
	await _frames(2)
	await create_timer(.2).timeout
	quit(0 if failures.is_empty() else 1)

func _check_card(card, name: String) -> void:
	_check(card.content_column.get_combined_minimum_size().y+24<=card.custom_minimum_size.y+2,name+" 内容不撑高卡面")
	_check(card.body_label.text==str(card.card_data.get("description",card.card_data.get("source_description",""))),name+" 规则文本完整保留")
	_check(card.body_label.get_visible_line_count()==card.body_label.get_line_count(),name+" 所有规则行均可见")
	_check(card.size.y<=card.custom_minimum_size.y+2,name+" 高度符合手牌/预览规格")

func _hand() -> Array:
	return get_nodes_in_group("hand_views").filter(func(card):return not card.is_queued_for_deletion())


func _visual_bounds(view: Control) -> Rect2:
	var transform := view.get_global_transform()
	var result := Rect2(transform * Vector2.ZERO,Vector2.ZERO)
	for corner in [Vector2(view.size.x,0),view.size,Vector2(0,view.size.y)]:
		result = result.expand(transform * corner)
	return result

func _frames(count: int) -> void:
	for i in range(count): await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
