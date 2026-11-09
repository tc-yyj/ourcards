extends SceneTree

var main

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _capture("title")
	main.run.show_selection()
	await _capture("choose")
	main.run.start_new("0202101")
	await _capture("map")
	main.run.step = 6
	main.run.changed.emit()
	await _capture("map_late")
	main.run.step = 0
	main.run.changed.emit()
	for n in main.run.get_map_nodes():
		if n.get("available", false) and str(n.get("type", "")) in ["battle", "combat"]:
			main.run.choose_node(str(n["id"]))
			break
	await _capture("battle")
	main._show_deck()
	await _capture("deck")
	main._close_modal()
	main.run.stage = 3
	main.run.party = ["0202101", "0203101", "0205101"]
	main.run.model.setup(main.run.content, main.run.party, main.run.deck, 63, 90, 3, [], ["0701101", "0705101"], 8, [], ["0501101", "0501101", "0501101"])
	main.run.changed.emit()
	await _capture("battle_three")
	main.run.model.hand.append_array(main.run.model.hand.duplicate(true))
	main.run.model.hand.append_array(main.run.model.hand.duplicate(true))
	main.run.model.changed.emit()
	await _capture("battle_many_cards")
	main.run.model.enemies[0].weaken = 3
	main.run.model.enemies[0].exposed = 2
	main.run.model.enemies[0].block = 4
	main.run.model._flat = [{"op":"flat","amount":3,"owner_id":"0202101"}]
	main.run.model._sealed_type = "skill"
	main.run.model.changed.emit()
	await _capture("battle_statuses")
	main._show_statuses()
	await _capture("statuses")
	main._close_modal()
	main.run.options = [{"id":"a", "title":"选择", "card_id":"0102101"}, {"id":"b", "title":"选择", "card_id":"0103201"}, {"id":"c", "title":"选择", "card_id":"0105201"}]
	main.run.screen = "reward"
	main.run.changed.emit()
	await _capture("reward")
	main.run.screen = "recruit"
	main.run.party = ["0202101"]
	main.run.changed.emit()
	await _capture("recruit")
	main.run.screen = "rest"
	main.run.options = [{"id":"heal", "title":"暂时休息", "description":"回复一部分共享生命。"}, {"id":"upgrade", "title":"练习曲目", "description":"升级一张牌，强化其效果。"}]
	main.run.changed.emit()
	await _capture("rest")
	main.run.screen = "battle"
	main.run.party = ["0202101", "0203101", "0205101"]
	main.run.model.hand = main.run.model.hand.slice(0, 5)
	main.run.model.pending_choice = {"title":"选择要弃置的卡牌", "kind":"discard", "candidates":main.run.model.hand, "min":1, "max":1}
	main.run.changed.emit()
	await _capture("choice")
	main.run.model.pending_choice = {}
	main.run.screen = "victory"
	main.run.changed.emit()
	await _capture("victory")
	main._show_help()
	await _capture("help")
	main._show_glossary()
	await _capture("glossary")
	var glossary_scroll: ScrollContainer = main.overlay.find_children("*", "ScrollContainer", true, false)[0]
	glossary_scroll.scroll_vertical = 510
	await _capture("glossary_status")
	glossary_scroll.scroll_vertical = 100000
	await _capture("glossary_flow")
	main._show_settings()
	await _capture("settings")
	await create_timer(1.0).timeout
	main.queue_free()
	await process_frame
	quit()

func _capture(label: String) -> void:
	await process_frame
	await process_frame
	await create_timer(.2).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/ui_checks")
	root.get_texture().get_image().save_png("res://builds/ui_checks/" + label + ".png")
	print("UI_CAPTURE ", label)
