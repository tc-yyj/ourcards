extends SceneTree

const Combat = preload("res://scripts/combat/combat_model.gd")
var checks := 0
var failures: Array = []
var main

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)

func frames(count := 4) -> void:
	for i in range(count): await process_frame

func request(action: String, fields: Dictionary = {}) -> Dictionary:
	var state: Dictionary = main._battle_view_state()
	var result: Dictionary = {"action":action}
	for key in ["model_id","epoch","turn","sequence"]: result[key] = state[key]
	result.merge(fields,true)
	return result

func _initialize() -> void:
	call_deferred("run_checks")
	create_timer(30).timeout.connect(func():quit(2))

func run_checks() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	await frames()
	main.run.persistence_enabled = false
	main.run.screen = "battle"
	main.run.party = ["0201101"]
	main.run.model = Combat.new()
	var model = main.run.model
	model.setup(main.run.content,["0201101"],["0101101","0101101","0101101","0101101","0101101","0101101"],80,80,1,[],[],345,[],[{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"v054"}])
	main.run.changed.emit()
	main._baseline_presentation_audio(model)
	await frames()
	var state: Dictionary = main._battle_view_state()
	check(state.available and state.hand.size() == 5,"real main provides current battle state")
	var initial_state: String = JSON.stringify(model.save_state())
	var stale: Dictionary = request("end_turn")
	stale.epoch -= 1
	check(not main._request_battle_action(stale).accepted,"stale epoch rejected")
	check(JSON.stringify(model.save_state()) == initial_state,"stale request changes no rules or RNG")
	var invalid_uid: Dictionary = request("play_card",{"index":0,"uid":-999,"target":0})
	check(not main._request_battle_action(invalid_uid).accepted,"wrong card instance rejected")
	var play: Dictionary = request("play_card",{"index":0,"uid":int(model.hand[0].uid),"target":0})
	var energy_before: int = model.energy
	var hp_before: int = model.enemies[0].hp
	var response: Dictionary = main._request_battle_action(play)
	check(response.accepted,"current request reaches actual core card resolver")
	check(model.energy < energy_before and model.enemies[0].hp < hp_before,"actual cost and damage resolve once")
	check(not response.feedback.events.is_empty(),"actual core events returned")
	var after_once: String = JSON.stringify(model.save_state())
	check(not main._request_battle_action(play).accepted,"repeated card request rejected")
	check(JSON.stringify(model.save_state()) == after_once,"repeat request cannot spend or damage twice")
	var turn_before: int = model.turn
	var end: Dictionary = request("end_turn")
	check(main._request_battle_action(end).accepted,"end turn request accepted")
	check(model.turn == turn_before + 1,"one turn actually advances")
	check(not main._request_battle_action(end).accepted,"stale end-turn request cannot advance twice")
	await create_timer(2.0).timeout
	main._disconnect_audio_model()
	main.run.model = null
	model = null
	main.queue_free()
	main = null
	await frames(4)
	print("BATTLE_ACTION_BRIDGE " + JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty(),"persistence_enabled":false}))
	quit(0 if failures.is_empty() else 1)
