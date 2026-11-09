extends SceneTree
const Combat = preload("res://scripts/combat/combat_model.gd")
var main
var checks = 0
var failures = []
func check(value,label):
	checks += 1
	if not value: failures.append(label)
func frames(count = 4):
	for i in range(count): await process_frame
func request(action, fields = {}):
	var state = main._battle_view_state()
	var req = {"action":action}
	for key in ["model_id","epoch","turn","sequence"]:req[key] = state[key]
	req.merge(fields,true)
	return req
func flights():
	return main.effects.get_children().filter(func(c):return str(c.name).begins_with("PlayedCardFlight")).size()
func play_first():
	var m = main.run.model
	return main._request_battle_action(request("play_card",{"index":0,"uid":int(m.hand[0].uid),"target":0}))
func _initialize():
	call_deferred("run_checks")
	create_timer(25).timeout.connect(func():quit(2))
func run_checks():
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	await frames()
	main.run.persistence_enabled = false
	main.run.screen = "battle"
	main.run.party = ["0204101"]
	main.run.content_rules_profile = "night_v1"
	var m = Combat.new()
	m.setup(main.run.content,["0204101"],["0104204","0104204"],80,80,2,[],[],1904,[],[{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	# Full-slot presentation fixture; rule effects themselves are exercised by the separate actual-card regression.
	m.night_state.cats = [{"id":"white","uid":1,"used":0},{"id":"calico","uid":2,"used":0},{"id":"tabby","uid":3,"used":0}]
	m.night_state.cat_serial = 3
	m.cat_count = 3
	main.run.model = m
	main._baseline_presentation_audio(m)
	main.run.changed.emit()
	await frames()
	var energy = m.energy
	check(play_first().accepted and not m.pending_choice.is_empty(),"native main enters cat precommit")
	check(flights() == 0 and m.stats.cards_played == 0 and m.energy == energy,"precommit has no flight, payment or commit")
	check(main._request_battle_action(request("cancel_choice")).accepted,"cancel accepted")
	check(flights() == 0 and m.stats.cards_played == 0 and m.energy == energy,"cancel does not fly, pay or commit")
	await frames()
	check(play_first().accepted and not m.pending_choice.is_empty(),"replacement reopens")
	var snapshot = JSON.parse_string(JSON.stringify(m.save_state()))
	var restored = Combat.new()
	check(restored.restore_state(main.run.content,snapshot),"precommit snapshot restores")
	main._disconnect_audio_model()
	main.run.model = restored
	m = restored
	main._close_modal()
	main._baseline_presentation_audio(m)
	main.run.changed.emit()
	await frames()
	var confirm = request("choose_cat",{"slot":2,"choice_id":str(m.pending_choice.choice_id)})
	check(main._request_battle_action(confirm).accepted,"restored final cat choice commits")
	check(m.stats.cards_played == 1 and m.energy == energy-1,"exactly one ordinary payment and commit")
	check(flights() == 1,"one existing card flight after final choice")
	check(not main._request_battle_action(confirm).accepted,"stale repeat is rejected")
	check(flights() == 1 and m.stats.cards_played == 1 and m.energy == energy-1,"repeat cannot replay flight or cost")
	await create_timer(1.5).timeout
	main._close_modal()
	m.hand.clear()
	m.hand.append(m.make_card("0104101"))
	main.run.changed.emit()
	await frames()
	check(play_first().accepted,"ordinary card still commits")
	check(m.stats.cards_played == 2 and flights() == 1,"ordinary card keeps one existing flight")
	await create_timer(1.5).timeout
	main._disconnect_audio_model()
	main.run.model = null
	main.queue_free()
	await frames()
	print("NIGHT2_CAT_FLIGHT "+JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
