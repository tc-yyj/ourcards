extends SceneTree
## Native UI fixtures use an in-memory run; never load or save the player's journey.

const OUT := "res://builds/qa/ui027/"
var output_dir := OUT
var main
var checks := 0
var failures: Array[String] = []
var captures: Array[String] = []
var gpu := false

func _initialize() -> void:
	gpu = DisplayServer.get_name() != "headless"
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--ui-report-dir="): output_dir = str(argument).trim_prefix("--ui-report-dir=").trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(output_dir)
	call_deferred("_run")
	create_timer(100).timeout.connect(func(): push_error("UI027 watchdog"); quit(2))

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error("UI027 " + label)

func frames(count: int = 8) -> void:
	for index in range(count): await process_frame

func capture(label: String) -> void:
	if not gpu: return
	await RenderingServer.frame_post_draw
	var file := output_dir + label + ".png"
	root.get_texture().get_image().save_png(file)
	captures.append(file)

func named(name_text: String):
	return main.page.find_child(name_text, true, false)

func button_text(text: String, scope: Node = null):
	var parent: Node = main if scope == null else scope
	for item in parent.find_children("*", "Button", true, false):
		if item.text == text and not item.is_queued_for_deletion(): return item
	return null

func fresh() -> void:
	main._close_modal()
	main.run.persistence_enabled = false
	main.run.start_new("0202101", 270054)
	main.run.acknowledge_acquisition()
	await frames()

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	if gpu: DisplayServer.window_set_position(Vector2i(-12000, -12000))
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await frames()
	main.run.begin_journey(270054)
	main.run.choose_node("supply_1")
	await frames()
	check(str(main.run.screen) == "choose", "real supply enters character library")
	check(named("RoleLibraryGrid") != null, "expandable character grid exists")
	check(named("RoleLibraryGrid").get_child_count() == 5, "all current roles present")
	var original_characters: Array = main.run.content.characters.duplicate(true)
	var original_cache: Dictionary = main.run._characters.duplicate(true)
	for index in range(19):
		var extra := {"id":"qa_future_%d"%index, "name":"扩展成员%d"%index, "role":"待登台", "color":"#24b5da", "source_description":"扩展布局检查"}
		main.run.content.characters.append(extra)
		main.run._characters[extra.id] = extra
	main._render()
	await frames()
	check(named("RoleLibraryGrid").get_child_count() == 24, "native roster supports 24 entries")
	named("RoleSelect_qa_future_18").pressed.emit()
	await frames()
	check(main.ui_role_selection == "qa_future_18", "future role without a portrait remains selectable")
	check(named("RoleLibraryScroll").size.y < named("RoleLibraryGrid").size.y, "expanded roster scrolls inside library")
	main.run.content.characters = original_characters
	main.run._characters = original_cache
	main.ui_role_selection = "0203101"
	main._render()
	await frames()
	named("RoleSearch").text = "爱音"
	named("RoleSearch").text_changed.emit("爱音")
	check(named("RoleLibraryGrid").get_children().filter(func(node): return node.visible).size() == 1, "native search filters roles")
	named("RoleSearch").text = ""
	named("RoleSearch").text_changed.emit("")
	named("RoleSelect_0202101").pressed.emit()
	await frames()
	check(main.ui_role_selection == "0202101", "role selection changes profile")
	await capture("01_character_library")
	named("PreviewSelectedCharacter").pressed.emit()
	await frames()
	check(main.modal_kind == "preview", "native initial preview opens")
	main.overlay.find_child("ConfirmCharacter", true, false).pressed.emit()
	await frames()
	check(main.run.party == ["0202101"], "initial confirmation grants selected role")
	check(main.run.deck.size() == 8, "initial deck still has 8 cards")
	check(main.run.gold == 70, "initial gold remains actual rules")
	main.run.acknowledge_acquisition()
	await frames()
	await capture("02_map")
	main.ui_roster_school = "月之森女子学园"
	main.run.party.append("0203101")
	main.run.screen = "recruit"
	main.run.changed.emit()
	await frames()
	check(main.ui_roster_school == "全部学校", "unavailable school filter resets for recruit candidates")
	check(named("RoleLibraryGrid").get_children().any(func(node): return node.visible), "recruit list remains visible after school reset")
	main.run.party.erase("0203101")
	main.run.screen = "map"
	main.run.changed.emit()
	await frames()
	main._show_inventory()
	await frames()
	var inventory_tabs = main.overlay.find_child("InventoryTabs", true, false)
	check(inventory_tabs != null and inventory_tabs.get_tab_count() == 3, "real inventory has three tabs")
	inventory_tabs.current_tab = 1
	await frames()
	var records = main.overlay.find_children("InventoryItem_*", "Button", true, false).filter(func(node): return node.get_script() != null and node.get_script().resource_path.ends_with("record_disc.gd"))
	check(records.size() == main.run.records.size(), "record discs reflect real inventory")
	check(records.all(func(record): return record.text.is_empty() and not record.tooltip_text.is_empty()), "record names only in hover details")
	await capture("03_inventory_records")
	inventory_tabs.current_tab = 2
	await frames()
	await capture("04_inventory_bonds")
	main._close_modal()
	main.run.current_node = {"id":"ui027_shop", "type":"shop"}
	main.run.gold = 500
	main.run._open_shop()
	main.run.changed.emit()
	await frames()
	await capture("05_shop")
	var stock: Dictionary = main.run.options.filter(func(option): return str(option.get("kind", "")) == "card")[0]
	var before_count: int = main.run.deck.size()
	var before_gold: int = main.run.gold
	var buy_name := "ShopBuy_" + str(stock.id).replace(":", "_")
	check(named(buy_name) != null and not named(buy_name).disabled, "real card purchase button enabled")
	named(buy_name).pressed.emit()
	await frames()
	check(main.run.deck.size() == before_count + 1, "purchase adds actual permanent card")
	check(main.run.gold == before_gold - int(stock.price), "purchase uses real price")
	main.run.acknowledge_acquisition()
	await frames()
	check(named(buy_name).disabled, "purchased stock becomes disabled")
	main.run.hp = 20
	main.run._open_rest()
	main.run.changed.emit()
	await frames()
	check(named("NodeOption_heal") != null, "rest uses native room choice")
	await capture("06_rest")
	named("NodeOption_heal").pressed.emit()
	await frames()
	check(main.run.hp > 20, "rest button restores actual shared health")
	await fresh()
	main.run._advance_stage()
	main.run.choose_node("supply_2")
	await frames()
	check(str(main.run.screen) == "recruit", "second supply opens native recruitment")
	named("RoleSelect_0203101").pressed.emit()
	await frames()
	named("PreviewSelectedCharacter").pressed.emit()
	await frames()
	main.overlay.find_child("ConfirmCharacter", true, false).pressed.emit()
	await frames()
	check(str(main.run.screen) == "recruit_review", "recruit preview enters actual transaction review")
	for offer in main.run.recruit_plan.get("offers", []):
		if str(offer.get("action", "")) == "undecided":
			named("RecruitOffer_"+str(offer.offer_id)+"_add").pressed.emit()
			await frames()
	check(not named("RecruitReviewConfirm").disabled, "completed recruit choices enable confirmation")
	await capture("12_recruit_review")
	named("RecruitReviewConfirm").pressed.emit()
	await frames()
	check("0203101" in main.run.party, "native recruit confirmation grants the selected member")
	main.run.acknowledge_acquisition()
	await fresh()
	main.run._open_event("event_05")
	main.run.changed.emit()
	await frames()
	check(named("EventOption0") != null, "event real options rendered")
	await capture("07_event")
	await fresh()
	for node in main.run.get_map_nodes():
		if bool(node.get("available", false)) and str(node.get("type", "")) == "battle": main.run.choose_node(str(node.id)); break
	await frames()
	check(main.run.model != null, "battle model still starts")
	check(get_nodes_in_group("role_actors").size() >= 1, "battle uses new role actor")
	await capture("08_battle")
	main._show_settings()
	await frames()
	check(main.overlay.find_child("SoundVolumeSlider", true, false) != null, "settings keeps real audio control")
	check(main.overlay.theme == main.theme, "modal canvas inherits the complete bright theme")
	check(named("HUDInventory").icon != null and named("HUDInventory").custom_minimum_size.x >= 128, "header icon reserves visible width")
	check(button_text("退出游戏", main.overlay) != null, "settings keeps exit action")
	check(not get_nodes_in_group("hand_fans")[0].interaction_enabled, "modal still blocks hand input")
	await capture("09_settings")
	main._dismiss_modal()
	await frames()
	check(get_nodes_in_group("hand_fans")[0].interaction_enabled, "closing modal restores hand input")
	main.run.model = null
	main.run.screen = "reward"
	main.run.options = [{"id":"0", "card_id":"0100101"}, {"id":"1", "card_id":"0100201"}]
	main.run.changed.emit()
	await frames()
	check(named("RewardCard0") != null and named("SkipRewardButton") != null, "reward selection has real signal controls")
	await capture("10_reward")
	main.run.screen = "victory"
	main.run.changed.emit()
	await frames()
	check(button_text("开启新旅程") != null, "ending keeps new journey action")
	await capture("11_victory")
	for window_size in [Vector2i(1280,720), Vector2i(960,540)]:
		root.size = window_size
		await frames()
		check(button_text("开启新旅程").get_global_rect().end.x <= main.size.x + 1, "ending stays inside design bounds " + str(window_size))
	check(not main.run.persistence_enabled, "all test transactions keep persistence disabled")
	var report := {"checks":checks, "failures":failures, "captures":captures, "display":DisplayServer.get_name(), "player_save_touched":false}
	FileAccess.open(output_dir+"report.json", FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("UI027_CHECKS ", checks, " failures ", failures.size())
	main.queue_free()
	await frames(3)
	quit(0 if failures.is_empty() else 1)
