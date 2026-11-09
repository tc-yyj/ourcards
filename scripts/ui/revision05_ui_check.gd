extends SceneTree
const StatusRow=preload("res://scripts/ui/status_row.gd")
const CardView=preload("res://scripts/ui/card_view.gd")
## GPU-driven UI fixtures. Real player save and released builds are never used.
const OUT := "res://builds/qa/revision05/ui/source/"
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
	create_timer(100).timeout.connect(func():push_error("REVISION05_UI watchdog");quit(2))

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures.append(label)
		push_error("REVISION05_UI " + label)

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
		await revision05_cases()
		await frame_and_state_cases()
		await layout_matrix()
	main.queue_free();await process_frame;await create_timer(.2).timeout
	var file=FileAccess.open(OUT+"ui_report.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"details":details,"resources_before":resources_before,"resources_after":resource_hashes(),"driver_before":driver_before,"driver_after":FileAccess.get_sha256(get_script().resource_path),"scope":"GPU UI fixture tests; no completed journeys; isolated save only"},"  "))
	print("REVISION05_UI ",checks," checks; ",failures.size()," failures")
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
		if not main.run.pending_acquisition.is_empty():
			await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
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
			main.run._advance_stage();main.run._open_recruit();await recruit_fixture(role_id)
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
	for relative in ["scripts/main.gd","scripts/ui/hand_fan.gd","scripts/ui/route_map.gd","scripts/ui/enemy_view.gd","scripts/ui/card_view.gd","scripts/ui/status_row.gd","scripts/ui/bond_constellation.gd","scripts/run/run_controller.gd","scripts/run/map_generator.gd","scripts/combat/combat_model.gd","data/generated/content.json","data/run_defaults.json","data/events.json"]:
		var packed="res://"+str(relative)+"c"
		var path=packed if FileAccess.file_exists(packed) else "res://"+str(relative)
		result[path]=FileAccess.get_sha256(path)
	return result

func recruit_fixture(role_id: String):
	main.run.recruit(role_id)
	if main.run.screen=="recruit_review":
		for offer in main.run.recruit_plan.offers.duplicate(true):
			if str(offer.action)=="undecided":
				main.run.resolve_node("recruit_offer:"+str(offer.offer_id)+":reuse:"+str(int(offer.existing[0].uid)))
		main.run.resolve_node("recruit_confirm")
	main.run.acknowledge_acquisition()
	await frames()

func revision05_cases():
	for dimensions in [Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dimensions;await frames()
		var tag="%dx%d_v05"%[dimensions.x,dimensions.y]
		main._close_modal()
		main.run.persistence_enabled=false
		main.run.start_new("0202101",9500432);main.run.acknowledge_acquisition()
		main.run._add_card("0103201",false,"UI已有实例夹具")
		main.run.deck[-1].upgraded=true
		var permanent_uid=int(main.run.deck[-1].uid)
		main.run.acknowledge_acquisition()
		main.run.current_node=main.run.route[3][0];main.run.step=3
		main.run._open_trial();main.run.resolve_node("0203101")
		for entry in main.run.deck:
			if bool(entry.get("temporary",false)):entry.upgraded=true
		main.run.acknowledge_acquisition()
		main.run._advance_stage();main.run.choose_node("supply_2");await frames()
		var before={"deck":main.run.deck.duplicate(true),"trial":main.run.pending_trial_cards.duplicate(true),"party":main.run.party.duplicate(),"gold":main.run.gold}
		main._preview_character("0203101",false);await frames()
		await click(main.overlay.find_child("ConfirmCharacter",true,false));await frames()
		check(main.run.screen=="recruit_review" and main.run.party.size()==1,tag+" preview enters uncommitted recruit review")
		check(main.page.find_child("RecruitReviewConfirm",true,false).disabled,tag+" unresolved duplicate blocks confirm")
		check(canonical(before.deck)==canonical(main.run.deck) and canonical(before.trial)==canonical(main.run.pending_trial_cards),tag+" review does not mutate deck or trial")
		await capture(tag+"_recruit_undecided")
		await click(main.page.find_child("RecruitReviewCancel",true,false));await frames()
		check(main.run.screen=="recruit" and canonical(before.party)==canonical(main.run.party) and canonical(before.deck)==canonical(main.run.deck) and canonical(before.trial)==canonical(main.run.pending_trial_cards) and int(main.run.gold)==int(before.gold),tag+" recruit cancellation preserves all resources")
		main._preview_character("0203101",false);await frames()
		await click(main.overlay.find_child("ConfirmCharacter",true,false));await frames()
		var plan=main.run.recruit_plan.duplicate(true)
		var first_id=str(plan.offers[0].offer_id)
		var second_id=str(plan.offers[1].offer_id)
		var reuse_button=main.page.find_child("RecruitOffer_"+first_id+"_reuse_"+str(permanent_uid),true,false)
		check(reuse_button!=null and reuse_button.text=="保留现有，不新增",tag+" reuse button uses exact action text and UID")
		await click(reuse_button);await frames()
		var add_button=main.page.find_child("RecruitOffer_"+second_id+"_add",true,false)
		check(add_button!=null and add_button.text=="加入新副本",tag+" add button exact action text")
		await click(add_button);await frames()
		var diff=main.run.get_recruit_diff().duplicate(true)
		var ready_plan=main.run.recruit_plan.duplicate(true)
		check(bool(diff.ready) and not main.page.find_child("RecruitReviewConfirm",true,false).disabled,tag+" all duplicate choices enable atomic confirm")
		check(main.page.find_child("RecruitDeckDiff",true,false).text.contains("%d → %d"%[int(diff.before_count),int(diff.after_count)]),tag+" before after counts shown")
		await capture(tag+"_recruit_ready")
		main.run.persistence_enabled=true
		await click(main.page.find_child("HUDSettings",true,false));await frames()
		check(main.overlay.find_child("SettingsRulesVersion",true,false).text.contains("v0.5规则"),tag+" settings shows v05 rule profile")
		await click(button_text(main.overlay,"保存并返回标题"));await frames()
		await click(button_text(main.page,"继续旅程"));await frames()
		check(main.run.screen=="recruit_review" and canonical(main.run.recruit_plan)==canonical(ready_plan),tag+" isolated save restores review choices and UIDs")
		var txn=str(main.run.recruit_plan.txn_id)
		await click(main.page.find_child("RecruitReviewConfirm",true,false));await frames()
		check(main.run.party.size()==2 and main.run.deck.size()==int(diff.after_count),tag+" confirm commits exact deck count once")
		check(main.run.deck.any(func(entry):return int(entry.uid)==permanent_uid and bool(entry.upgraded)),tag+" permanent upgraded UID retained")
		check(main.run.pending_acquisition.any(func(entry):return str(entry.get("disposition",""))=="reused"),tag+" reused receipt explicitly shown")
		check(not main.run.confirm_recruit(txn),tag+" duplicate confirm cannot commit again")
		await capture(tag+"_recruit_receipt")
		await click(button_text(main.overlay,"已了解，继续旅程"));await frames()
		main.run.persistence_enabled=false
		main.run._advance_stage();main.run.choose_node("supply_3");await recruit_fixture("0205101")
		for node in main.run.get_map_nodes():
			if bool(node.get("available",false)) and str(node.type)=="battle":main.run.choose_node(str(node.id));break
		await frames()
		var enemy=main.run.model.enemies[0]
		enemy.weaken=3;enemy.block=5;enemy.exposed=3
		enemy.intent={"name":"分段攻击","op":"attack","display_amount":11,"amount":11,"hits":2,"damage_vector":[11,10],"total_damage":21}
		main.run.model.changed.emit();await frames()
		var view=get_nodes_in_group("enemy_views")[0]
		var intent=view.find_child("EnemyIntentValue",true,false)
		check(intent.text.contains("11 + 10") and intent.text.contains("21") and not intent.text.contains("11 × 2"),tag+" unequal damage vector displayed exactly")
		check(not intent.text.contains("8 +"),tag+" vector does not subtract weaken twice")
		check(main.page.find_child("HUDRulesVersion",true,false).text=="v0.5规则",tag+" HUD shows v05 profile")
		var constellation=get_nodes_in_group("bond_constellations")[0]
		var friendly=main.page.find_child("FriendlyStage",true,false)
		check(not constellation.get_global_rect().intersects(friendly.get_global_rect()),tag+" three-person group avoids constellation rectangle")
		var fan=get_nodes_in_group("hand_fans")[0]
		var highest=10000.0
		for card in fan.cards:
			for at in [Vector2.ZERO,Vector2(card.size.x,0),Vector2(0,card.size.y),card.size]:highest=minf(highest,(card.get_global_transform()*at).y)
		var values_clear=true
		for enemy_view in get_nodes_in_group("enemy_views"):
			var health=enemy_view.find_child("EnemyHealthValue",true,false)
			values_clear=values_clear and health.get_global_rect().end.y<highest-35
		check(values_clear,tag+" enemy health values clear hand including hover reserve")
		await capture(tag+"_trio_vector_layout")
		enemy.exposed=0;enemy.weaken=0
		enemy.intent={"name":"准备格挡","op":"block","amount":5,"display_amount":5,"pressure_start":4,"pressure_per_turn":2,"pressure":0}
		main.run.model.changed.emit();await frames()
		var heat_badge=get_nodes_in_group("enemy_views")[0].find_child("EnemyIntentBadge",true,false)
		check(heat_badge.tooltip_text.contains("整次攻击加伤预算") and not heat_badge.tooltip_text.contains("升温2层"),tag+" v05 non-attack intent uses budget units even before heat begins")
		main.run.run_rules_profile="legacy_v04";main.run.changed.emit();await frames()
		check(main.page.find_child("HUDRulesVersion",true,false).text=="旧版规则",tag+" legacy HUD profile distinct")
		var soyo=main.run.get_character("0203101")
		check(not main._character_description(soyo).contains("本回合打出素世角色牌"),tag+" legacy role tooltip does not show new condition")
		main._show_help();await frames()
		var help_text=""
		for label in main.overlay.find_children("*","Label",true,false):help_text+=label.text+"\n"
		check(help_text.contains("回能最多触发3次") and not help_text.contains("正式素世："),tag+" legacy help keeps legacy resource rules")
		main._close_modal();await frames()
		details.append({"case":tag,"recruit_diff":diff,"permanent_upgraded_uid":permanent_uid,"hand_top":highest,"enemy_health_clear":values_clear})

func plan_after(_diff: Dictionary):
	# Compare normalized saved state to the exact ready transaction preserved by the test.
	return JSON.parse_string(FileAccess.get_file_as_string(main.run.save_path)).get("recruit_plan",{})

func frame_and_state_cases():
	root.size=Vector2i(1280,720);await frames()
	main._close_modal()
	var panel=main._modal("两套卡框 · 插画占位与长文案夹具",Vector2(1650,940))
	var scroll=ScrollContainer.new();scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;panel.add_child(scroll)
	var grid=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",18);grid.add_theme_constant_override("v_separation",18);scroll.add_child(grid)
	var texture=GradientTexture2D.new();texture.width=960;texture.height=320
	texture.gradient=Gradient.new();texture.gradient.colors=PackedColorArray([Color("cbdced"),Color("e8d7e9")])
	var ids=["0100101","dual_0305101","0102103","dual_0307101","0103201"]
	var views: Array=[]
	for compact in [false,true]:
		for index in range(ids.size()):
			var data=main.run.get_card({"id":ids[index],"upgraded":index==2}).duplicate(true)
			if data.is_empty():data=main.run.get_card("0102101").duplicate(true)
			if index==1:data.description="获得2点格挡；下一次攻击固定加伤+2；本回合首次触发额外获得1点能量。普通连携可重复。此效果在本回合结束后消失。"
			data.temporary=index==4;data.illustration_texture=texture
			var view=CardView.new();view.configure(data,-1,Color("92a6cd"),true,compact);grid.add_child(view);views.append(view)
	await frames(25)
	for view in views:
		check(view.body_label.text==str(view.card_data.description),"card frame preserves complete effect text")
		check(view.body_label.get_theme_font_size("font_size")>=16,"card frame body font stays at least 16")
		check(view.content_column.get_combined_minimum_size().y+24<=view.size.y+1,"card frame fits text without cutting conditions")
		check(view.art_texture.texture.get_width()==960 and view.art_texture.texture.get_height()==320,"shared illustration master is 960x320")
		check(view.art_holder.custom_minimum_size.y<=(view.custom_minimum_size.x-28)/3.0+.01,"illustration shrinks before text")
	check(views[0].custom_minimum_size==Vector2(218,304) and views[5].custom_minimum_size==Vector2(250,326),"short sample keeps two distinct card frames")
	await capture("card_frames_3to1_short_long_upgrade_dual_temporary")
	main._close_modal();await frames()
	panel=main._modal("结构状态 · 容量与溢出夹具",Vector2(1420,900))
	var rows: Array=[]
	for cap in [4,6]:
		for count in [cap-1,cap,cap+1,cap+4]:
			panel.add_child(UISkin.label("容量%d / 条目%d"%[cap,count],20))
			var items: Array=[]
			for index in range(count):
				items.append({"id":"fixture_%02d"%index,"name":"状态%d"%index,"description":"结构化状态完整说明。","owner_type":"team","owner_id":"team","value":index,"stacks":null,"charges_remaining":null,"turns_remaining":null,"expiry":"mixed","priority":index%3,"sources":[{"name":"来源A","expiry":"after_enemy_phase"},{"name":"来源B","expiry":"battle_end"}]})
			items[0].counter_damage_queue=[3,6];items[0].charges_remaining=2
			items[0].value=null
			var row=StatusRow.new();row.configure(items,cap,"完整状态夹具");row.details_requested.connect(main._show_state_details);panel.add_child(row)
			rows.append({"node":row,"count":count,"cap":cap})
	await frames()
	for fixture in rows:
		var row=fixture.node
		check(row.get_child_count()==mini(int(fixture.count),int(fixture.cap)),"status row has correct occupied capacity")
		var overflow=row.find_child("StateOverflow",false,false)
		check((overflow!=null)==(int(fixture.count)>int(fixture.cap)),"status overflow appears only over capacity")
		if overflow!=null:check(overflow.text=="+%d"%(int(fixture.count)-int(fixture.cap)+1),"status overflow counts all hidden entries")
		var sorted=true
		for index in range(1,row.entries.size()):
			var previous=row.entries[index-1];var current=row.entries[index]
			sorted=sorted and (int(previous.priority)<int(current.priority) or (int(previous.priority)==int(current.priority) and str(previous.id)<str(current.id)))
		check(sorted,"status order priority then stable id")
	await capture("structured_status_capacity_matrix")
	var overflowing=rows[-1].node
	await click(overflowing.find_child("StateOverflow",false,false));await frames()
	var text=""
	for label in main.overlay.find_children("*","Label",true,false):text+=label.text+"\n"
	check(text.contains("来源A") and text.contains("来源B") and text.contains("本场战斗结束"),"state details retain multiple sources and separate expiry")
	check(text.contains("[3, 6]") and text.contains("剩余次数：2"),"counter queue and charges remain separate")
	check(not text.contains("剩余回合：0"),"non-turn state does not show zero-turn expiry")
	await capture("structured_status_full_detail")
	main._close_modal();await frames()

func layout_matrix():
	for dimensions in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(1024,768),Vector2i(960,540)]:
		root.size=dimensions;await frames()
		for party_count in [1,3]:
			main._close_modal();main.run.persistence_enabled=false
			main.run.start_new("0202101",9500432);main.run.acknowledge_acquisition()
			if party_count==3:
				for role in ["0203101","0205101"]:
					main.run._advance_stage();main.run.choose_node("supply_%d"%int(main.run.stage));await recruit_fixture(role)
			for node in main.run.get_map_nodes():
				if bool(node.get("available",false)) and str(node.type)=="battle":main.run.choose_node(str(node.id));break
			await frames()
			var enemy_template=main.run.model.enemies[0].duplicate(true)
			var hand_template=main.run.model.hand[0].duplicate(true)
			for enemy_count in [1,2,3]:
				for hand_count in [5,20]:
					move(Vector2(1850,110))
					main.run.model.enemies.clear();main.run.model.hand.clear()
					for index in range(enemy_count):
						var enemy=enemy_template.duplicate(true)
						enemy.block=5;enemy.exposed=3;enemy.weaken=3
						enemy.intent={"name":"长行动名称：下一次连续演奏攻击","op":"attack","hits":3,"display_amount":111,"amount":111,"damage_vector":[111,110,110],"total_damage":331}
						main.run.model.enemies.append(enemy)
					for index in range(hand_count):
						var card=hand_template.duplicate(true);card.uid=90000+index;main.run.model.hand.append(card)
					main.run.model.changed.emit();await frames(10)
					var fan=get_nodes_in_group("hand_fans")[0]
					var hand_scroll=main.page.find_child("HandScroll",true,false)
					var all_clear=true
					for end in [0,1]:
						hand_scroll.scroll_horizontal=0 if end==0 else 99999;await frames(3)
						var card=fan.cards[0 if end==0 else fan.cards.size()-1]
						move(card.get_global_transform()*Vector2(40 if end==0 else 120,70));await create_timer(.15).timeout;await frames(3)
						var top=10000.0
						for item in fan.cards:
							for corner in [Vector2.ZERO,Vector2(item.size.x,0),item.size,Vector2(0,item.size.y)]:top=minf(top,(item.get_global_transform()*corner).y)
						for view in get_nodes_in_group("enemy_views"):
							for field in ["EnemyIntentBadge","EnemyHealthBar","EnemyHealthValue","EnemyStatusRow"]:
								var control=view.find_child(field,true,false)
								if control!=null:all_clear=all_clear and control.get_global_rect().end.y<top-2
					check(all_clear,"layout %s party%d enemy%d hand%d critical values outside hover envelope"%[str(dimensions),party_count,enemy_count,hand_count])
					if party_count==3:
						var constellation=get_nodes_in_group("bond_constellations")[0]
						check(not constellation.get_global_rect().intersects(main.page.find_child("FriendlyStage",true,false).get_global_rect()),"layout three-person group avoids constellation")
					if party_count==3 and enemy_count==3 and hand_count==20:
						await capture("layout_%dx%d_3party_3enemy_20hand_hover"%[dimensions.x,dimensions.y])
						var bond=main.run.get_party_bonds()[0]
						for pulse in range(3):
							main.run.model.stats.bonds+=1
							main.run.model.log.append("连携「%s」触发"%str(bond.name))
							main.run.model.changed.emit();await frames(3)
						var constellation=get_nodes_in_group("bond_constellations")[0]
						check(constellation.flash_until>Time.get_ticks_msec() and not constellation.flashes.is_empty(),"repeated bond pulse remains local and nonblocking")
						await click(main.page.find_child("HUDSettings",true,false));await frames(3)
						check(main.modal_open and get_nodes_in_group("hand_fans")[0].hovered==null,"modal still takes input during repeated bond feedback")
						await click(button_text(main.overlay,"关闭  [Esc]"));await frames(3)
					details.append({"layout_window":[dimensions.x,dimensions.y],"actual_content":root.get_texture().get_size(),"party":party_count,"enemy":enemy_count,"hand":hand_count,"critical_clear":all_clear,"synthetic_fixture":"copied legal current enemy/card instances with unique hand UIDs; not complete games"})
