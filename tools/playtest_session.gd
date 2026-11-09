extends SceneTree
## Local QA driver. Never loaded by the game or included in the playable export.
## Commands and observations stay in builds/playtest, with all player saving disabled.
var main
var last_sequence = -1
var history = []
var finished = false
var folder = "res://builds/playtest"

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--session="): folder = "res://builds/playtest/" + arg.trim_prefix("--session=")
	call_deferred("_run")

func _run():
	DirAccess.make_dir_recursive_absolute(folder)
	root.size = Vector2i(1600, 900)
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	observe()
	while not finished:
		await create_timer(.12).timeout
		if not FileAccess.file_exists(folder + "/command.json"): continue
		var command = JSON.parse_string(FileAccess.get_file_as_string(folder + "/command.json"))
		if not command is Dictionary or int(command.get("sequence", -1)) <= last_sequence: continue
		last_sequence = int(command.sequence)
		history.append(command.duplicate(true))
		execute(command)
		await _frames()
		if bool(command.get("capture", false)) and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder + "/screen.png")
		observe()
	main.queue_free()
	await process_frame
	quit()

func _frames():
	await process_frame
	await process_frame
	await process_frame

func execute(c):
	var game = main.run
	match str(c.get("action", "")):
		"start": game.start_new(str(c.get("role", "0204101")), int(c.get("seed", 20261018)))
		"node": game.choose_node(str(c.id))
		"play":
			if game.model == null: return
			var index = -1
			for i in range(game.model.hand.size()):
				if int(game.model.hand[i].uid) == int(c.get("uid", -1)): index = i
			if index >= 0:
				main._close_modal()
				game.model.play_card(index, int(c.get("target",0)), str(c.get("caster", "")))
		"batch":
			for item in c.get("commands", []): execute(item)
		"end":
			if game.model != null: game.model.end_turn()
		"record":
			if game.model != null:
				main._close_modal()
				game.model.use_record(int(c.get("index",0)), int(c.get("target",0)), str(c.get("caster","")))
		"choice":
			if game.model != null:
				main._close_modal()
				game.model.choose_cards(c.get("uids", []).map(func(uid): return int(uid)))
		"cancel_choice":
			if game.model != null:
				main._close_modal()
				game.model.cancel_choice()
		"reward": game.choose_reward(int(c.get("index",0)))
		"skip": game.skip_reward()
		"recruit": game.recruit(str(c.id))
		"option": game.resolve_node(str(c.id))
		"checkpoint":
			game.save_path = folder + "/checkpoint.json"
			game.persistence_enabled = true
			game.save_game()
			game.persistence_enabled = false
		"load_checkpoint":
			game.save_path = str(c.get("path", folder + "/checkpoint.json"))
			game.persistence_enabled = true
			game.continue_game()
			game.persistence_enabled = false
		"quit": finished = true

func observe():
	var game = main.run
	var state = {"sequence":last_sequence,"screen":game.screen,"party":game.party,"stage":game.stage,"step":game.step,"progress":game.global_node_index(),"hp":game.hp,"max_hp":game.max_hp,"message":game.message,"options":game.options,"deck":[],"relics":[],"records":[],"map":game.get_map_nodes(),"event":game.event_state,"modal":main.modal_open,"history":game.history.slice(-12)}
	for item in game.deck:
		var card = game.get_card(item)
		state.deck.append({"id":item.id,"uid":item.uid,"name":card.name,"cost":card.cost,"temporary":item.temporary,"upgraded":item.upgraded})
	for id in game.relics:
		var relic = game.get_relic(str(id))
		state.relics.append({"id":id,"name":relic.name,"description":relic.source_description})
	for id in game.records:
		var record = game.get_record(str(id))
		state.records.append({"id":id,"name":record.name,"description":record.source_description})
	if game.model != null and game.screen == "battle":
		var b = game.model
		state["battle"] = {"turn":b.turn,"energy":b.energy,"hp":b.hp,"max_hp":b.max_hp,"block":b.block,"strength":b.strength,"enemies":b.enemies,"draw_count":b.draw_pile.size(),"discard_count":b.discard_pile.size(),"hand":[],"cats":b.cat_count,"counters":b.counter_count,"records":b.records,"pending_choice":b.pending_choice,"log":b.log.slice(-16),"stats":b.stats}
		for i in range(b.hand.size()):
			var card = b.get_card(b.hand[i])
			state.battle.hand.append({"index":i,"id":card.id,"uid":b.hand[i].uid,"name":card.name,"cost":card.cost,"owners":card.owner_ids,"description":card.description,"can_play":b.can_play(i),"preview":b.damage_preview(i,0),"operations":card.operations})
	var file = FileAccess.open(folder + "/state.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(state,"  "))
	file = FileAccess.open(folder + "/actions.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(history,"  "))
