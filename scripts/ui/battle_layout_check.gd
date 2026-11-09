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
		push_error("BATTLE_LAYOUT " + message)

func _run() -> void:
	root.size = Vector2i(1920,1080)
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	main.run.start_new("0202101", 20261018)
	main.run.acknowledge_acquisition()
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	var members := ["0202101", "0203101", "0201101"]
	main.run.party = members.duplicate()
	main.run.stage = 3
	main.run.model.setup(main.run.content,members,main.run.deck,78,90,3,main.run.relics,["0701101","0705101"],123,["0202101","0203101"],["0501101","0501102","0502101"],14)
	main.run.model.trial_owner_ids = ["0204101"]
	main.run.model.strength = {"0202101":3,"0203101":1,"0201101":0}
	main.run.model.block = 12
	main.run.model.enemies[1].exposed = 2
	main.run.changed.emit()
	await _frames()
	await create_timer(.25).timeout
	var actors := get_nodes_in_group("role_actors").filter(func(node): return not node.is_queued_for_deletion())
	var enemies := get_nodes_in_group("enemy_views").filter(func(node): return not node.is_queued_for_deletion())
	var stars := get_nodes_in_group("bond_constellations").filter(func(node): return not node.is_queued_for_deletion())
	_check(actors.size() == 3, "三位角色各有场上模型")
	_check(enemies.size() == 3, "三位敌人各有独立模型和意图")
	_check(stars.size() == 1, "唯一固定五人羁绊星座")
	_check(main.page.find_children("SharedTeamHealth","",true,false).size() == 1, "队伍仅有一条共享血条")
	for actor in actors:
		_check(actor.get_global_rect().get_center().x < root.size.x * .5, "我方站在左侧")
	for enemy in enemies:
		_check(enemy.get_global_rect().get_center().x > root.size.x * .5, "敌方站在右侧")
	var cards := get_nodes_in_group("hand_views").filter(func(node): return not node.is_queued_for_deletion())
	var team_states: Control = main.page.find_child("TeamStates",true,false)
	var hand_area: Control = main.page.find_child("HandScroll",true,false)
	_check(not team_states.get_global_rect().intersects(hand_area.get_global_rect()),"白猫/反击/状态入口不被手牌遮挡")
	var health_area: Control = main.page.find_child("SharedTeamHealth",true,false)
	_check(not team_states.get_global_rect().intersects(health_area.get_global_rect()),"战斗状态入口不遮挡共享血条")
	for card in cards:
		var visual := _visual_bounds(card)
		_check(visual.get_center().y >= root.size.y * .65, "扇形手牌中心处于屏幕下方")
		_check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(visual), "旋转手牌四角完整显示")
		_check(not visual.intersects(health_area.get_global_rect()), "真实旋转卡面不遮挡共享血条")
	var star = stars[0]
	_check(star._get_tooltip(star._point("0204101")).contains("试用"), "借牌成员标明试用")
	_check(star._point("0201101").x > star._point("0202101").x, "爱音在灯左侧")
	_check(star._point("0201101").y < star._point("0203101").y, "素世在灯下方")
	_check(star._point("0204101").y < star._point("0201101").y, "乐奈在灯上方")
	_check(star._point("0205101").x > star._point("0201101").x, "立希在灯右侧")
	_check(star.bonds.size()==10,"包含十对羁绊而非仅四条辐射")
	_check(not star._get_tooltip(star._point("0201101")).contains("尚未"),"正式角色星点可读")
	if not DisplayServer.get_name() == "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://builds/qa")
		root.get_texture().get_image().save_png("res://builds/qa/battle_revision_three_vs_three.png")
	# Real pointer selection and drag target the second/third enemy, never the first by accident.
	main.run.model.hand = [{"uid":99001,"id":"0100101","upgraded":false,"temporary":false},{"uid":99002,"id":"0100101","upgraded":false,"temporary":false}]
	main.run.model.energy = 8
	main.run.model.changed.emit()
	await _frames()
	enemies = get_nodes_in_group("enemy_views").filter(func(node): return not node.is_queued_for_deletion())
	var second: Vector2 = enemies[1].get_global_transform() * (enemies[1].size * .5)
	_motion(second,Vector2.ZERO,false)
	_button(second,true)
	await process_frame
	_button(second,false)
	await _frames()
	_check(main.selected_target==1,"鼠标可以选中第二个敌人")
	var first_hp := int(main.run.model.enemies[0].hp)
	var second_hp := int(main.run.model.enemies[1].hp)
	var card = _live_cards()[0]
	var from: Vector2 = card.get_global_transform() * (card.size * .5)
	_motion(from,Vector2.ZERO,false)
	_button(from,true)
	await process_frame
	_button(from,false)
	await _frames()
	_check(int(main.run.model.enemies[1].hp)<second_hp,"点击攻击命中当前选中的第二个敌人")
	_check(int(main.run.model.enemies[0].hp)==first_hp,"选中其他目标后不会误伤第一个敌人")
	card = _live_cards()[0]
	from = card.get_global_transform() * (card.size * .5)
	enemies = get_nodes_in_group("enemy_views").filter(func(node): return not node.is_queued_for_deletion())
	var third: Vector2 = enemies[2].get_global_transform() * (enemies[2].size * .5)
	var third_hp := int(main.run.model.enemies[2].hp)
	_motion(from,Vector2.ZERO,false)
	_button(from,true)
	await process_frame
	for i in range(1,9):
		_motion(from.lerp(third,i/8.0),(third-from)/8,true)
		await process_frame
	_button(third,false)
	await _frames()
	_check(int(main.run.model.enemies[2].hp)<third_hp,"真实鼠标拖牌可命中第三个敌人")
	_check(main.run.model.hand.is_empty(),"拖牌仅消耗一张牌")
	# A real alternating pair resolves a pulse on its own line.
	main.run.model.hand = [{"uid":99003,"id":"0102101","upgraded":false,"temporary":false},{"uid":99004,"id":"0101101","upgraded":false,"temporary":false}]
	main.run.model.energy = 10
	main.run.model.changed.emit()
	await _frames()
	main._play_card(0)
	await _frames()
	main._play_card(0)
	await _frames()
	_check(not main.flashing_bonds.is_empty() and main.bond_flash_until > Time.get_ticks_msec(),"实际交替出牌触发星座连线脉冲")
	# A solo Anon start must keep the center point unfilled; Tomori is never forced.
	star = get_nodes_in_group("bond_constellations").filter(func(node): return not node.is_queued_for_deletion())[0]
	star.configure(main.run.content,["0202101"],[],[])
	_check(star._get_tooltip(star._point("0201101")).contains("尚未入队"),"灯的位置不强制入队")
	main.run.relics.clear()
	for i in range(mini(14,main.run.content.relics.size())): main.run.relics.append(str(main.run.content.relics[i].id))
	main.run.model.records = ["0701101","0704102","0705101"]
	main.run.changed.emit()
	await _frames()
	var inventory: Control = main.page.find_child("BattleInventory",true,false)
	var star_title: Control = main.page.find_child("BondMapTitle",true,false)
	var relic_scroll: ScrollContainer = main.page.find_child("RelicScroll",true,false)
	_check(inventory.get_global_rect().end.x<=1920,"十四遗物与三唱片不会撑出屏幕")
	_check(inventory.get_global_rect().end.y<star_title.global_position.y,"遗物滚动条不会盖住羁绊标题")
	var icons: Array = relic_scroll.find_children("RelicIcon_*","Button",true,false)
	_check(icons.size()==main.run.relics.size(),"十四件遗物均有独立图标，不因压缩丢失")
	for icon in icons:
		_check(icon.tooltip_text.contains("遗物 · ") and icon.tooltip_text.contains("\n"),"遗物图标可查看名称与效果")
	var strip: Control = relic_scroll.get_child(0)
	_check(strip.size.x<=relic_scroll.size.x or relic_scroll.get_h_scroll_bar().max_value>relic_scroll.size.x,"遗物图标能完整容纳或使用横向滚动")
	if not DisplayServer.get_name()=="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://builds/qa/battle_revision_inventory_stress.png")
	main.run.start_new("0202101",20261018)
	main.run.acknowledge_acquisition()
	await _frames()
	var maps := get_nodes_in_group("route_maps").filter(func(node): return not node.is_queued_for_deletion())
	_check(maps.size()==1,"地图使用真实路径图")
	if maps.size()==1:
		_check(maps[0].edges.size()==main.run.get_map_edges().size(),"地图绘制路径与可走路径一致")
		_check(maps[0].buttons.values().filter(func(button): return not button.disabled).size()==2,"开局仅两条起点路线可选")
	if not DisplayServer.get_name() == "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://builds/qa/map_revision_routes.png")
	print("BATTLE_LAYOUT_CHECKS ",checks," failures ",failures.size())
	var report := {"checks":checks,"failures":failures,"display":DisplayServer.get_name()}
	var f := FileAccess.open("res://builds/qa/battle_layout_report.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(report,"  "))
	main.queue_free()
	await process_frame
	await create_timer(.2).timeout
	quit(0 if failures.is_empty() else 1)

func _frames() -> void:
	await process_frame
	await process_frame
	await process_frame

func _live_cards() -> Array:
	return get_nodes_in_group("hand_views").filter(func(node): return not node.is_queued_for_deletion())


func _visual_bounds(view: Control) -> Rect2:
	var transform := view.get_global_transform()
	var result := Rect2(transform * Vector2.ZERO,Vector2.ZERO)
	for corner in [Vector2(view.size.x,0),view.size,Vector2(0,view.size.y)]:
		result = result.expand(transform * corner)
	return result

func _button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	root.push_input(event,true)

func _motion(point: Vector2, relative: Vector2, down: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event,true)
