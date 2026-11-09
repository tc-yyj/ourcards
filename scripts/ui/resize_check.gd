extends SceneTree

var main
var checks := 0
var failures: Array[String] = []
var sizes: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(45).timeout.connect(func(): push_error("RESIZE watchdog timeout"); quit(2))
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames(8)
	for resolution in [Vector2i(1280,720),Vector2i(1024,768)]:
		root.size = resolution
		await _frames(12)
		await _exercise(resolution)
	var report := {"checks":checks,"failures":failures,"sizes":sizes,"display":DisplayServer.get_name(),"user_save_writes":false}
	var f := FileAccess.open("res://builds/qa/resize_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(report,"  "))
	print("RESIZE_CHECKS ",checks," failures ",failures.size()," ",JSON.stringify(sizes))
	main.queue_free()
	await _frames(3)
	await create_timer(.2).timeout
	quit(0 if failures.is_empty() else 1)

func _exercise(resolution: Vector2i) -> void:
	var tag := "%dx%d" % [resolution.x,resolution.y]
	main.run.start_new("0202101",20261018)
	main.run.acknowledge_acquisition()
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	var members := ["0202101","0203101","0201101"]
	main.run.party = members.duplicate()
	main.run.stage = 3
	main.run.model.setup(main.run.content,members,main.run.deck,78,90,3,main.run.relics,[],123,[],["0501101","0501102","0502101"],14)
	main.run.model.hand = [_card(99001),_card(99002)]
	main.run.model.energy = 20
	for enemy in main.run.model.enemies:
		enemy.hp = 500
		enemy.max_hp = 500
	main.run.changed.emit()
	await _frames(12)
	var transform := root.get_final_transform()
	var view_size := root.get_visible_rect().size
	var info := {"window":str(resolution),"viewport":str(view_size),"main":str(main.size),"final_transform":str(transform),"screenshot":"res://builds/qa/resize_"+tag+"_battle.png"}
	sizes.append(info)
	print("RESIZE_INFO ",JSON.stringify(info))
	_check(main.size.is_equal_approx(Vector2(1920,1080)),tag+" 设计空间保持1920x1080")
	_check(is_equal_approx(transform.x.length(),transform.y.length()),tag+" 场景缩放比例一致不拉伸")
	_check(_live("role_actors").size()==3,tag+" 三名角色完整显示")
	_check(_live("enemy_views").size()==3,tag+" 三个敌人完整显示")
	if resolution==Vector2i(1024,768):
		_check(is_equal_approx(transform.origin.y,96.0),tag+" 上下各留96像素黑边")
		var before := JSON.stringify(main.run.model.save_state())
		for physical in [Vector2(512,48),Vector2(512,720)]:
			_raw_button(physical,true)
			_raw_button(physical,false)
			await _frames(3)
		_check(JSON.stringify(main.run.model.save_state())==before and not main.modal_open,tag+" 上下黑边点击不会误操作战场")
	var hand: Control = main.page.find_child("HandScroll",true,false)
	var health: Control = main.page.find_child("SharedTeamHealth",true,false)
	for card in _live("hand_views"):
		var visual := _visual_bounds(card)
		_check(not visual.intersects(health.get_global_rect()),tag+" 旋转卡面与血条不重叠")
		_check(Rect2(Vector2.ZERO,Vector2(1920,1080)).encloses(visual),tag+" 旋转手牌四角不被屏幕裁切")
	await _capture("resize_"+tag+"_battle")
	var enemies := _live("enemy_views")
	await _click(enemies[1].get_global_rect().get_center())
	_check(main.selected_target==1,tag+" 实际窗口坐标选中第二敌人")
	var first_hp := int(main.run.model.enemies[0].hp)
	var second_hp := int(main.run.model.enemies[1].hp)
	var first_card: Control = _live("hand_views")[0]
	await _click(first_card.get_global_transform() * (first_card.size * .5))
	_check(int(main.run.model.enemies[1].hp)<second_hp,tag+" 点击出牌命中选中敌人")
	_check(int(main.run.model.enemies[0].hp)==first_hp,tag+" 点击出牌未错中第一敌人")
	var third_hp := int(main.run.model.enemies[2].hp)
	var drag_card: Control = _live("hand_views")[0]
	var from: Vector2 = drag_card.get_global_transform() * (drag_card.size * .5)
	enemies = _live("enemy_views")
	var destination: Vector2 = enemies[2].get_global_rect().get_center()
	_motion(from,Vector2.ZERO,false)
	_button(from,true)
	await process_frame
	for i in range(1,10):
		_motion(from.lerp(destination,i/9.0),(destination-from)/9,true)
		await process_frame
	_button(destination,false)
	await _frames(8)
	_check(main.run.model.hand.is_empty(),tag+" 拖牌仅打出一张并清空手牌")
	_check(int(main.run.model.enemies[2].hp)<third_hp,tag+" 拖牌坐标正确命中第三敌人")
	main.run.model.hand = []
	for i in range(20): main.run.model.hand.append(_card(99100+i))
	main.run.model.changed.emit()
	await _frames(10)
	hand = main.page.find_child("HandScroll",true,false)
	_check(_live("hand_views").size()==20,tag+" 二十张手牌完整保留")
	_check(hand.get_h_scroll_bar().max_value>hand.size.x,tag+" 长手牌启用横向滚动")
	first_card = _live("hand_views")[0]
	var point: Vector2 = first_card.get_global_transform() * (first_card.size * .5)
	for i in range(18):
		_wheel(point,MOUSE_BUTTON_WHEEL_DOWN)
		await process_frame
	await _frames(3)
	_check(int(hand.scroll_horizontal)>0,tag+" 卡面悬停时滚轮横向滚动")
	hand.scroll_horizontal = int(hand.get_h_scroll_bar().max_value)
	await _frames(5)
	var last = _live("hand_views").filter(func(card):return card.index==19)[0]
	point = last.get_global_transform() * (last.size * .5)
	_check(hand.get_global_rect().has_point(point),tag+" 可滚动到第二十张牌")
	await _click(point)
	_check(main.run.model.hand.size()==19 and not main.run.model.hand.any(func(card):return int(card.uid)==99119),tag+" 正确打出滚动后的第二十张牌")
	await _capture("resize_"+tag+"_long_hand")
	await _key(KEY_ESCAPE)
	_check(main.modal_open,tag+" Esc打开设置")
	var close: Button = null
	for button in main.overlay.find_children("*","Button",true,false):
		if button.text=="关闭  [Esc]": close=button
	_check(close!=null,tag+" 设置提供关闭按钮")
	if close:
		_check(Rect2(Vector2.ZERO,Vector2(1920,1080)).encloses(close.get_global_rect()),tag+" 设置关闭按钮处于画面内")
		await _click(close.get_global_rect().get_center())
	_check(not main.modal_open and str(main.run.screen)=="battle",tag+" 点击设置关闭返回同一场战斗")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_check(not main.modal_open,tag+" Esc可打开并关闭设置")
	main.run.start_new("0202101",20261018)
	main.run.acknowledge_acquisition()
	await _frames(10)
	var maps := _live("route_maps")
	_check(maps.size()==1,tag+" 地图正常显示")
	if maps.size()==1:
		var choices: Array = maps[0].buttons.values().filter(func(button):return not button.disabled)
		_check(choices.size()==2,tag+" 地图仅开放两个起点")
		await _capture("resize_"+tag+"_map")
		if not choices.is_empty():
			await _click(choices[0].get_global_rect().get_center())
			_check(str(main.run.screen)=="battle",tag+" 地图实际窗口坐标可正确进入战斗")

func _card(uid: int) -> Dictionary:
	return {"uid":uid,"id":"0100101","upgraded":false,"temporary":false}

func _live(group: String) -> Array:
	return get_nodes_in_group(group).filter(func(node):return not node.is_queued_for_deletion())


func _visual_bounds(view: Control) -> Rect2:
	var transform := view.get_global_transform()
	var result := Rect2(transform * Vector2.ZERO,Vector2.ZERO)
	for corner in [Vector2(view.size.x,0),view.size,Vector2(0,view.size.y)]:
		result = result.expand(transform * corner)
	return result

func _check(condition: bool,message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("RESIZE "+message)

func _frames(count: int) -> void:
	for i in range(count): await process_frame

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")

func _click(point: Vector2) -> void:
	_motion(point,Vector2(1,1),false)
	await _frames(2)
	_button(point,true)
	await process_frame
	_button(point,false)
	await _frames(8)

# Deliver physical window coordinates and let the viewport apply its real stretch transform.
func _button(point: Vector2,pressed: bool) -> void:
	_raw_button(root.get_final_transform()*point,pressed)

func _raw_button(physical: Vector2,pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = physical
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	root.push_input(event,false)

func _motion(point: Vector2,relative: Vector2,down: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform()*point
	event.global_position = event.position
	event.relative = root.get_final_transform().basis_xform(relative)
	event.velocity = event.relative*60
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event,false)

func _wheel(point: Vector2,button: MouseButton) -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = root.get_final_transform()*point
		event.global_position = event.position
		event.button_index = button
		event.pressed = pressed
		root.push_input(event,false)

func _key(code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event,true)
		await process_frame
	await _frames(5)
