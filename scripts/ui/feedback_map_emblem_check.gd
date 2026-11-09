extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const Map = preload("res://scripts/ui/route_map.gd")
const Emblem = preload("res://scripts/ui/bond_constellation.gd")

var checks := 0
var failures: Array[String] = []
var screen: Control
var scroll: ScrollContainer
var route
var run
var emblem

func _initialize() -> void:
	call_deferred("_run")
	create_timer(30).timeout.connect(func():push_error("FEEDBACK_MAP watchdog");quit(2))

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("FEEDBACK_MAP " + message)

func _run() -> void:
	root.size = Vector2i(1280,720)
	screen = Control.new()
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Arial"])
	var ui_theme := Theme.new()
	ui_theme.default_font = font
	screen.theme = ui_theme
	var bg := ColorRect.new()
	bg.color = Color("edf3fa")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := UISkin.label("集合补给与 MyGO 羁绊罗盘",30)
	screen.add_child(title)
	title.position = Vector2(36,20)
	run = Run.new()
	run.persistence_enabled = false
	run.begin_journey(20261018)
	var solo = Emblem.new()
	solo.configure(run.content,["0202101"],[],[])
	screen.add_child(solo)
	solo.position = Vector2(20,115)
	solo.size = Vector2(360,235)
	var solo_label := UISkin.label("首发 · 爱音",21,UISkin.MUTED)
	screen.add_child(solo_label)
	solo_label.position = Vector2(100,82)
	emblem = Emblem.new()
	emblem.configure(run.content,["0202101","0203101","0205101"],["0204101"],["0202101","0203101"])
	screen.add_child(emblem)
	emblem.position = Vector2(20,440)
	emblem.size = Vector2(360,235)
	var group_label := UISkin.label("正式羁绊 / 升阶 / 试用",21,UISkin.MUTED)
	screen.add_child(group_label)
	group_label.position = Vector2(70,408)
	scroll = ScrollContainer.new()
	screen.add_child(scroll)
	scroll.position = Vector2(430,70)
	scroll.size = Vector2(1430,975)
	_show_route()
	await frames()
	scroll.scroll_vertical = 100000
	await frames()
	var supply_id := "supply_1"
	check(route.buttons.has(supply_id),"真实API中的补给节点出现在地图")
	check(route.active_control == route.buttons[supply_id],"首个可用控件是补给点")
	check(route.buttons.values().filter(func(button):return not button.disabled).size()==1,"未选角色时仅补给可交互")
	check(route.entries[supply_id].step == -1 and route.entries[supply_id].progress == 0,"补给点在第0关之前，不计进度")
	check(route.buttons[supply_id].size.x == 104,"补给图标大于普通节点")
	check(route.labels[supply_id].text.contains("角色选择"),"补给明确承担角色选择")
	for id in route.points:
		check(route.buttons[id].get_rect().position.x>=0 and route.buttons[id].get_rect().end.x<=route.size.x,"节点水平边界完整："+str(id))
		if id!=supply_id: check(route.points[supply_id].y>route.points[id].y,"补给位于所有正式节点下方："+str(id))
	check(route.edges == run.get_map_edges(),"可视连接完全来自真实API")
	check(route.edges.filter(func(edge):return str(edge.from)==supply_id).size()==run.route[0].size(),"补给连接全部第一层起点")
	check(route.current_node_id==supply_id,"初始位置箭头指向底部补给")
	check(route.buttons[supply_id].tooltip_text.contains("不计入地图进度"),"补给说明不计进度")
	check(route.buttons[str(run.route[0][0].id)].tooltip_text.contains("先前往"),"尚未选角色时路线说明门禁原因")
	await capture("feedback_map_supply_pending")
	await click(route.buttons[supply_id])
	check(run.screen=="choose","真实鼠标点击补给进入角色选择")
	check(run.step==0 and run.party.is_empty(),"进入补给不推进关卡，也不擅自选择角色")
	run.choose_initial_role("0202101")
	check(run.supply_completed and run.deck.size()==8,"完成首发补给真实发放8张牌")
	_show_route()
	await frames()
	scroll.scroll_vertical = 100000
	await frames()
	check(route.buttons[supply_id].text=="✓" and route.buttons[supply_id].disabled,"补给完成显示勾选且不能重复领取")
	check(route.labels[supply_id].text.contains("已完成"),"完成补给文案清晰")
	check(route.buttons.values().filter(func(button):return not button.disabled).size()==run.route[0].size(),"补给后解锁真实第一层分路")
	check(route.current_node_id==supply_id,"补给完成后当前位置仍在出发点")
	await capture("feedback_map_supply_completed")
	var center: Vector2 = emblem._point("0201101")
	check(emblem._point("0202101").x<center.x and emblem._point("0205101").x>center.x,"爱音左、立希右")
	check(emblem._point("0204101").y<center.y and emblem._point("0203101").y>center.y,"乐奈上、素世下")
	check(absf(center.distance_to(emblem._point("0204101"))-center.distance_to(emblem._point("0202101")))<.01,"徽章四向为圆形布局")
	check(emblem.bonds.size()==10,"仍保留全部十对羁绊")
	for id in emblem.IDS:
		check(not emblem._get_tooltip(emblem._point(id)).is_empty(),"每位成员星点均可悬停："+str(id))
	check(emblem._get_tooltip(emblem._point("0201101")).contains("尚未入队"),"中央灯没有被强制点亮")
	check(emblem._get_tooltip(emblem._point("0204101")).contains("试用"),"乐奈试用星点说明")
	check(emblem._get_tooltip(emblem._point("0202101")).contains("已升阶"),"升阶星点说明")
	for bond in emblem.bonds:
		var pair: Array = bond.get("owner_ids",[])
		var line: PackedVector2Array = emblem._curve(pair)
		var accessible := false
		for n in range(4,line.size()-4):
			if emblem._get_tooltip(line[n]).begins_with(str(bond.name)):
				accessible = true
				break
		check(accessible,"每条曲线有独立可悬停区："+str(bond.name))
	await motion(emblem.global_position+emblem._point("0202101"))
	check(emblem.hovered_role=="0202101","实际鼠标悬停星点响应")
	# Sparse column values are legal layout data and must not throw nodes beyond the viewport.
	var sparse = Map.new()
	var sparse_nodes: Array = run.get_map_nodes().duplicate(true)
	for entry in sparse_nodes:
		if int(entry.step)==0: entry.column=2+int(entry.column)*5
	sparse.configure(sparse_nodes,run.get_map_edges())
	screen.add_child(sparse)
	sparse.size = Vector2(1400,sparse.custom_minimum_size.y)
	sparse.visible = false
	await frames()
	for entry in sparse_nodes:
		check(sparse.buttons[str(entry.id)].get_rect().end.x<=1400,"稀疏列编号不会使节点越界："+str(entry.id))
	sparse.queue_free()
	var report := {"checks":checks,"failures":failures,"display":DisplayServer.get_name(),"save_io":false,"route_edges_from_api":true}
	var file := FileAccess.open("res://builds/qa/feedback_map_emblem_report.json",FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(report,"  "))
	print("FEEDBACK_MAP_CHECKS ",checks," failures ",failures.size())
	screen.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _show_route() -> void:
	if route!=null:
		scroll.remove_child(route)
		route.queue_free()
	route = Map.new()
	route.configure(run.get_map_nodes(),run.get_map_edges())
	route.node_selected.connect(run.choose_node)
	scroll.add_child(route)

func frames() -> void:
	for n in range(6):await process_frame

func motion(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position=at
	event.global_position=at
	root.push_input(event,true)
	await frames()

func click(control: Control) -> void:
	var at := control.global_position+control.size*.5
	await motion(at)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position=at
		event.global_position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await frames()

func capture(label: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/qa")
	root.get_texture().get_image().save_png("res://builds/qa/"+label+".png")
