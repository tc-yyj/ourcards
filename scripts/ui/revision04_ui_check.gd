extends SceneTree
## GPU-driven UI fixtures. Real player save and released builds are never used.
const OUT := "res://builds/qa/revision04/ui_final/source/"
var main
var checks := 0
var failures: Array[String] = []
var details: Array = []
var safe_button_hit := false
var resources_before: Dictionary = {}
var driver_before := ""

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	resources_before = resource_hashes()
	driver_before = FileAccess.get_sha256(get_script().resource_path)
	call_deferred("_run")
	create_timer(100).timeout.connect(func():push_error("REVISION04_UI watchdog");quit(2))

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures.append(label)
		push_error("REVISION04_UI " + label)

func frames(count: int = 12):
	for i in range(count): await process_frame

func button_text(node: Node, text: String):
	for item in node.find_children("*","Button",true,false):
		if item.text == text and not item.is_queued_for_deletion(): return item
	return null

func click(control: Control):
	if control == null: return
	var ancestor=control.get_parent()
	while ancestor!=null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(control)
		ancestor=ancestor.get_parent()
	await frames(2)
	var point = control.get_global_transform() * (control.size*.5)
	move(point)
	for pressed in [true,false]:
		var event = InputEventMouseButton.new()
		event.position=point;event.global_position=point
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed
		root.push_input(event,true)

func move(point: Vector2):
	var event = InputEventMouseMotion.new()
	event.position=point;event.global_position=point
	root.push_input(event,true)

func capture(file: String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+file+".png")

func battle_fixture():
	main._close_modal()
	main.run.persistence_enabled=false
	main.run.start_new("0202101",7041301)
	main.run.acknowledge_acquisition()
	for node in main.run.get_map_nodes():
		if node.get("available",false) and node.get("type","")=="battle":
			main.run.choose_node(str(node.id));break
	await frames()
	check(main.run.model!=null,"battle fixture ready")

func modal_case(tag: String, count: int):
	await battle_fixture()
	if count == 20:
		var entry=main.run.model.hand[0].duplicate(true)
		main.run.model.hand.clear()
		for index in range(20):
			var copy=entry.duplicate(true);copy.uid=70000+index;main.run.model.hand.append(copy)
		main.run.model.changed.emit();await frames()
	var fan=get_nodes_in_group("hand_fans")[0]
	check(fan.cards.size()==count,tag+" hand count")
	move(fan.cards[0].get_global_transform()*Vector2(40,70));await frames()
	check(fan.hovered==fan.cards[0],tag+" card raises before modal")
	main._show_settings();await frames()
	check(fan.hovered==null and not fan.interaction_enabled,tag+" modal resets lift and freezes hand")
	check(main.overlay.get_parent() is CanvasLayer and main.overlay.get_parent().layer==20,tag+" modal independent canvas layer")
	var target=button_text(main.overlay,"退出游戏")
	check(target!=null,tag+" safe button exists")
	for connection in target.get_signal_connection_list("pressed"):
		target.disconnect("pressed",connection.callable)
	safe_button_hit=false
	target.pressed.connect(func():safe_button_hit=true)
	var point=target.get_global_transform()*(target.size*.5)
	move(point);await frames()
	var hovered=root.gui_get_hovered_control()
	check(hovered!=null and (hovered==target or target.is_ancestor_of(hovered)),tag+" settings correct GUI hit test")
	await click(target);await frames()
	check(safe_button_hit and main.run.model.turn==1,tag+" normal pointer click reaches modal only")
	await capture(tag+"_settings")
	await click(button_text(main.overlay,"关闭  [Esc]"));await frames()
	check(not main.modal_open and fan.interaction_enabled,tag+" close restores hand interaction")
	move(fan.cards[0].get_global_transform()*Vector2(40,70));await frames()
	check(fan.hovered==fan.cards[0],tag+" card raises after modal closes")
	main._show_route_overview();await frames()
	check(main.modal_open and not fan.interaction_enabled,tag+" map freezes hand")
	var route=main.overlay.find_children("*","Control",true,false).filter(func(node):return node.get_script()!=null and node.get_script().resource_path.contains("/route_map.gd"))[0]
	check(str(route.current_node_id)==str(main.run.current_node.id),tag+" route overview identifies current battle")
	var current=route.buttons[str(main.run.current_node.id)]
	check(current.get_global_rect().position.y>100 and current.get_global_rect().end.y<main.size.y-40,tag+" current battle scrolled into view")
	await capture(tag+"_map")
	await click(button_text(main.overlay,"关闭  [Esc]"));await frames()
	check(not main.modal_open and fan.interaction_enabled,tag+" map close restores hand")
	details.append({"case":tag,"hand":count,"hit":safe_button_hit})

func _run():
	main=load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled=false
	main.run.save_path=OUT+"isolated_ui_save.json"
	await frames()
	for dimensions in [Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dimensions;await frames()
		var tag="%dx%d"%[dimensions.x,dimensions.y]
		await modal_case(tag+"_5",5)
		await modal_case(tag+"_20",20)
	if OS.get_cmdline_user_args().has("--full-ui"):
		await economy_cases()
	main.queue_free();await process_frame;await create_timer(.2).timeout
	var file=FileAccess.open(OUT+"ui_report.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"details":details,"resources_before":resources_before,"resources_after":resource_hashes(),"driver_before":driver_before,"driver_after":FileAccess.get_sha256(get_script().resource_path),"scope":"GPU UI fixture tests; no completed journeys; isolated save only"},"  "))
	print("REVISION04_UI ",checks," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)

func economy_cases():
	for dimensions in [Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dimensions;await frames()
		var tag="%dx%d"%[dimensions.x,dimensions.y]
		main._close_modal()
		main.run.persistence_enabled=false
		main.run.begin_journey()
		main.run.choose_node("supply_1");await frames()
		await click(button_text(main.page,"预览初始牌组"));await frames()
		check(main.modal_open and main.overlay.find_child("AcquiredItem_gold",true,false)!=null,tag+" initial preview includes starting gold")
		await capture(tag+"_initial_preview")
		await click(main.overlay.find_child("ConfirmCharacter",true,false));await frames()
		check(int(main.run.gold)==70 and main.run.pending_acquisition.any(func(item):return str(item.get("kind",""))=="gold"),tag+" starting gold receipt is explicit")
		await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
		main.run.current_node=main.run.route[3][0];main.run.step=3
		main.run._open_trial();main.run.changed.emit();await frames()
		var trial_role=str(main.run.options[0].id)
		await click(main.page.find_child("NodeOption_"+trial_role,true,false));await frames()
		check(main.overlay.find_child("TrialPreview",true,false)!=null and main.overlay.find_children("AcquiredCard_*","PanelContainer",true,false).size()==2,tag+" trial shows two actual cards before borrowing")
		await capture(tag+"_trial_preview")
		await click(main.overlay.find_child("ConfirmTrial",true,false));await frames()
		check(main.run.pending_acquisition.size()==2 and main.run.pending_acquisition.all(func(item):return str(item.get("disposition",""))=="borrowed"),tag+" trial confirmation borrows shown pair")
		await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
		main.run.start_new("0202101",8400431)
		main.run.acknowledge_acquisition()
		main.run.model=null
		main.run.gold=500
		var shop_node: Dictionary={}
		for row in main.run.route:
			for node in row:
				if str(node.type)=="shop" and shop_node.is_empty(): shop_node=node
		check(not shop_node.is_empty(),tag+" generated shop fixture exists")
		main.run.current_node=shop_node
		main.run.step=int(shop_node.step)
		main.run._open_shop()
		main.run.changed.emit();await frames()
		check(main.run.screen=="shop",tag+" shop opens")
		check(main.page.find_child("HUDGold",true,false)!=null,tag+" gold HUD exists")
		await capture(tag+"_shop")
		var bought_ids: Array=[]
		for buy_index in range(2):
			var choice: Dictionary={}
			for option in main.run.options:
				if not bool(option.get("sold",false)) and not bool(option.get("disabled",false)) and int(option.get("price",0))>0 and str(option.get("kind",""))!="remove":
					choice=option;break
			check(not choice.is_empty(),tag+" purchasable stock %d"%buy_index)
			if choice.is_empty():continue
			var old_gold=int(main.run.gold)
			var target=main.page.find_child("ShopBuy_"+str(choice.id).replace(":","_"),true,false)
			await click(target);await frames()
			check(int(main.run.gold)==old_gold-int(choice.price),tag+" purchase charges exact price %d"%buy_index)
			check(main.modal_open and not main.run.pending_acquisition.is_empty(),tag+" purchase displays receipt %d"%buy_index)
			await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
			check(main.run.screen=="shop",tag+" receipt returns to same shop %d"%buy_index)
			var sold_button=main.page.find_child("ShopBuy_"+str(choice.id).replace(":","_"),true,false)
			check(sold_button!=null and sold_button.disabled,tag+" purchased item disabled %d"%buy_index)
			bought_ids.append(str(choice.id))
		var service: Dictionary={}
		for option in main.run.options:
			if str(option.get("kind",""))=="remove" or str(option.get("id",""))=="shop_remove":service=option;break
		check(not service.is_empty(),tag+" removal service available")
		if not service.is_empty():
			var old_gold=int(main.run.gold)
			var old_deck=main.run.deck.duplicate(true)
			await click(main.page.find_child("ShopBuy_"+str(service.id).replace(":","_"),true,false));await frames()
			check(main.run.screen=="shop_remove",tag+" removal selection screen")
			await click(main.page.find_child("NodeOption_shop_cancel",true,false));await frames()
			check(main.run.screen=="shop" and int(main.run.gold)==old_gold and canonical(main.run.deck)==canonical(old_deck),tag+" removal cancel free and unchanged")
			await click(main.page.find_child("ShopBuy_"+str(service.id).replace(":","_"),true,false));await frames()
			var removal_id=""
			for option in main.run.options:
				if str(option.id).begins_with("remove:"):removal_id=str(option.id);break
			await click(main.page.find_child("NodeOption_"+removal_id.replace(":","_"),true,false));await frames()
			check(main.run.deck.size()==old_deck.size()-1 and int(main.run.gold)==old_gold-int(service.price),tag+" confirmed remove charges once")
			if main.modal_open:
				await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
			await capture(tag+"_shop_after_remove")
		var snapshot={"gold":main.run.gold,"stock":main.run.shop_state.duplicate(true),"deck":main.run.deck.duplicate(true)}
		await click(main.page.find_child("HUDSettings",true,false));await frames()
		main.run.persistence_enabled=true
		await click(button_text(main.overlay,"保存并返回标题"));await frames()
		check(main.run.screen=="title" and FileAccess.file_exists(main.run.save_path),tag+" shop isolated save written")
		await click(button_text(main.page,"继续旅程"));await frames()
		check(main.run.screen=="shop" and int(main.run.gold)==int(snapshot.gold) and canonical(main.run.shop_state)==canonical(snapshot.stock) and canonical(main.run.deck)==canonical(snapshot.deck),tag+" continue preserves shop inventory and gold")
		main.run.persistence_enabled=false
		main.run.gold=0;main.run.changed.emit();await frames()
		var poor_disabled=true
		for option in main.run.options:
			if int(option.get("price",0))>0:
				var buy=main.page.find_child("ShopBuy_"+str(option.id).replace(":","_"),true,false)
				poor_disabled=poor_disabled and buy!=null and buy.disabled
		check(poor_disabled,tag+" unaffordable purchase disabled")
		await capture(tag+"_shop_insufficient_gold")
		main.run.stage=3
		main.run.party=["0202101","0203101","0205101"]
		main.run.current_node={"id":"ui_ensemble","type":"ensemble","step":3,"column":2}
		main.run._open_ensemble();main.run.changed.emit();await frames()
		check(main.run.screen=="ensemble" and not str(main.run.message).contains("下一位面"),tag+" third-act rehearsal has no false recruitment promise")
		await capture(tag+"_ensemble")
		await click(main.page.find_child("NodeOption_ensemble_upgrade",true,false));await frames()
		check(main.run.screen=="ensemble_upgrade",tag+" rehearsal upgrade choices open")
		await click(main.page.find_child("NodeOption_ensemble_back",true,false));await frames()
		check(main.run.screen=="ensemble",tag+" rehearsal upgrade cancel returns")
		main.run.current_node={"id":"ui_chest","type":"chest","step":6,"column":2}
		main.run._open_chest();main.run.changed.emit();await frames()
		await click(main.page.find_child("NodeOption_chest_open",true,false));await frames()
		check(not main.run.pending_acquisition.is_empty() and main.modal_open,tag+" chest reward receipt visible")
		await capture(tag+"_chest_receipt")
		await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
		main.run.screen="victory";main.run.changed.emit();await frames()
		check(main.page.find_child("EndingHistory",true,false)!=null and button_text(main.page,"查看最终牌组")!=null,tag+" victory summary inspectable")
		var progress=main.page.find_child("HUDProgress",true,false)
		check(progress!=null and progress.text.contains("36 / 36") and progress.text.contains("已完成"),tag+" new-profile victory shows 36/36 completed")
		await capture(tag+"_victory_summary")
		main.run.map_profile="legacy7";main.run.changed.emit();await frames()
		progress=main.page.find_child("HUDProgress",true,false)
		check(progress!=null and progress.text.contains("21 / 21") and progress.text.contains("已完成"),tag+" legacy-profile victory shows 21/21 completed")
		await capture(tag+"_legacy_victory_summary")
		main.run.map_profile="ensemble36_v1";main.run.changed.emit();await frames()
		await click(button_text(main.page,"查看最终牌组"));await frames()
		check(main.modal_open,tag+" final deck can be inspected")
		main._close_modal();await frames()
		var upgraded_id=str(main.run.party[0])
		if not main.run.upgraded_roles.has(upgraded_id):main.run.upgraded_roles.append(upgraded_id)
		main.run._queue_acquisition("role_upgrade",upgraded_id,{},"upgraded","最终首领 · UI回归夹具")
		main.run.changed.emit();await frames()
		check(main.run.screen=="victory" and main.modal_open,tag+" terminal weapon receipt shown above victory summary")
		await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
		check(main.run.screen=="victory" and not main.modal_open,tag+" terminal receipt resumes inspectable summary")
		main.run.start_new("0202101",8400431);main.run.acknowledge_acquisition()
		for role_id in ["0203101","0205101"]:
			main.run._advance_stage();main.run._open_recruit();main.run.recruit(role_id);main.run.acknowledge_acquisition()
		main.run.changed.emit();await frames()
		check(main.run.stage==3 and main.run.route.size()==13 and main.run.party.size()==3,tag+" genuine third-act map fixture")
		var page_maps=main.page.find_children("*","Control",true,false).filter(func(node):return node.get_script()!=null and node.get_script().resource_path.contains("/route_map.gd"))
		var route=page_maps[0]
		var supply=route.buttons["supply_3"]
		check(absf(supply.position.x+supply.size.x*.5-route.size.x*.5)<1,tag+" supply stays centered at bottom")
		check(route.nodes.any(func(node):return str(node.type)=="ensemble") and route.nodes.any(func(node):return str(node.type)=="chest") and route.nodes.any(func(node):return str(node.type)=="shop"),tag+" route includes new node categories")
		await capture(tag+"_act3_map_bottom")
		var route_scroll=route.get_parent()
		route_scroll.scroll_vertical=0;await frames()
		check(route.buttons.values().any(func(button):return button.tooltip_text.contains("首领") and button.get_global_rect().position.y>100 and button.get_global_rect().end.y<main.size.y),tag+" full route scroll reaches boss")
		await capture(tag+"_act3_map_top")
		details.append({"case":tag+"_economy","bought":bought_ids,"gold":snapshot.gold})

func canonical(value):
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)))

func resource_hashes() -> Dictionary:
	var result: Dictionary={}
	for relative in ["scripts/main.gd","scripts/ui/hand_fan.gd","scripts/ui/route_map.gd","scripts/ui/enemy_view.gd","scripts/run/run_controller.gd","scripts/run/map_generator.gd","scripts/combat/combat_model.gd","data/generated/content.json","data/run_defaults.json","data/events.json"]:
		var packed="res://"+str(relative)+"c"
		var path=packed if FileAccess.file_exists(packed) else "res://"+str(relative)
		result[path]=FileAccess.get_sha256(path)
	return result
