extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const Combat = preload("res://scripts/combat/combat_model.gd")
const Director = preload("res://scripts/ui/battle_motion_director.gd")
var checks := 0
var failures: Array = []
var captures: Array = []

class FeedbackHost extends Control:
	var numbers: Array = []
	func _floating_number(text, at, color, font_size, delay):
		numbers.append({"text":text,"delay":delay})
		var label := Label.new()
		add_child(label)
		return label

func check(ok, label):
	checks += 1
	if not ok:
		failures.append(label)
		print("CHECK_FAIL ", label)

func fresh():
	var run = Run.new()
	run.persistence_enabled = false
	run.start_new("0202101", 81108)
	run.acknowledge_acquisition()
	return run

func reload_run(run, label):
	run.persistence_enabled = true
	run.save_path = "res://builds/qa/collab_b001/" + label + ".json"
	run.save_game()
	var restored = Run.new()
	restored.save_path = run.save_path
	check(restored.continue_game(), label + " saved state restores")
	return restored

func event_run():
	var run = fresh()
	run._advance_stage()
	run._open_recruit()
	run.prepare_recruit("0203101")
	run.confirm_recruit()
	run.step = 1
	run.current_node = run.route[1][0]
	run.current_node.type = "event"
	run._open_event("event_09")
	return run

func _initialize():
	DirAccess.make_dir_recursive_absolute("res://builds/qa/collab_b001")
	create_timer(40).timeout.connect(func(): print("B001 watchdog"); quit(2))
	call_deferred("_run")

func _run():
	for borrowed in ["", "0204101", "0205101"]:
		var run = fresh()
		var borrowed_uid := 0
		if not borrowed.is_empty():
			run._add_card("0104101" if borrowed == "0204101" else "0105101", true)
			run.deck.back().upgraded = true
			borrowed_uid = int(run.deck.back().uid)
		run._advance_stage()
		run._open_recruit()
		var before: Array = run.deck.duplicate(true)
		check(run._recruit_card_ids("0204101").size() == 2, "night recruitment has exactly two personal offers")
		check(not run.recruit_supply_description("0204101").contains("1张可用双色"), "night recruit description has no dual gift")
		var plan: Dictionary = run.prepare_recruit("0204101")
		check(plan.offers.size() == 2, "actual plan matches description")
		run.cancel_recruit_plan()
		check(run.deck == before and run.party == ["0202101"], "cancel recruitment changes no deck or party")
		run.prepare_recruit("0204101")
		for offer in run.recruit_plan.offers:
			if str(offer.action) == "undecided": run.set_recruit_offer(str(offer.offer_id), "reuse", int(offer.existing[0].uid))
		run = reload_run(run, "recruit_" + borrowed)
		var txn: String = str(run.recruit_plan.txn_id)
		check(run.confirm_recruit(txn), "recruit confirmation succeeds")
		check(not run.confirm_recruit(txn), "repeated recruit confirmation rejected")
		var retained: Array = run.deck.filter(func(entry): return int(entry.uid) == borrowed_uid)
		if borrowed == "0204101": check(retained.size() == 1 and retained[0].upgraded and not retained[0].temporary, "matching trial keeps UID/upgrade and becomes permanent")
		elif borrowed == "0205101": check(retained.is_empty() and run.pending_trial_cards.is_empty(), "other trial returns instead of becoming permanent")
	var run = event_run()
	check(run.options.filter(func(option): return option.id == "notes_dual")[0].action == "role_card", "notes_dual stable ID now offers personal cards")
	# Simulate an already generated night event page from before this change.
	run.options[0].action = "dual_card"
	run = reload_run(run, "generated_old_event")
	check(run.options.filter(func(option): return option.id == "notes_dual")[0].action == "role_card", "generated night event migrates action on load")
	run.resolve_node("notes_dual")
	check(run.screen == "reward" and not run.options.is_empty(), "event personal reward is reachable")
	check(run.options.all(func(option): return run.get_card(str(option.card_id)).get("owner_ids", []).size() == 1), "event reward excludes dual and special combo")
	var offered: Array = run.options.duplicate(true)
	var rng_before: int = run._rng.state
	run = reload_run(run, "personal_reward")
	check(run.options == offered and run._rng.state == rng_before, "reward restore preserves candidates and RNG without reroll")
	var count_before: int = run.deck.size()
	run.choose_reward(0)
	run.choose_reward(0)
	check(run.deck.size() == count_before + 1, "event card claimed exactly once")
	run = event_run()
	var uid: int = run.deck.filter(func(entry): return not run.get_card(entry).get("owner_ids", []).is_empty())[0].uid
	run.resolve_node("notes_upgrade")
	run = reload_run(run, "upgrade_picker")
	run.resolve_node("card:%d" % uid)
	run.resolve_node("card:%d" % uid)
	check(run.deck.filter(func(entry): return int(entry.uid) == uid)[0].upgraded, "event upgrades original UID once")
	run = event_run()
	run.party = ["missing_role_a", "missing_role_b"]
	run.deck = []
	run._open_event("event_09")
	check(run.options[0].disabled and run.options[0].description.contains("没有可领取"), "empty personal pool explains disabled choice")
	check(run.options[1].disabled and run.options[1].description.contains("没有尚未升级"), "empty upgrade pool explains disabled choice")
	run.resolve_node("event_leave")
	check(run.screen == "map", "empty event can leave")
	run = event_run()
	run._advance_stage()
	run._open_recruit()
	run.prepare_recruit("0204101")
	run.confirm_recruit()
	run.step = 3
	run.current_node = run.route[3][0]
	run.current_node.type = "ensemble"
	run.current_node.ensemble_card_ids = ["0106101"]
	run._open_ensemble()
	check(run.current_node.ensemble_card_ids.is_empty(), "night rehearsal clears old generated dual candidates")
	check(not run.options.any(func(option): return str(option.id).begins_with("ensemble_card:")), "night rehearsal exposes upgrade and leave only")
	run.current_node.ensemble_card_ids = ["0106101"]
	run.options.append({"id":"ensemble_card:0106101","card_id":"0106101"})
	run = reload_run(run, "old_ensemble")
	check(run.current_node.ensemble_card_ids.is_empty() and not run.options.any(func(option): return str(option.id).begins_with("ensemble_card:")), "restored old rehearsal cannot claim stale dual choice")
	run.resolve_node("ensemble_upgrade")
	run.resolve_node("ensemble_back")
	check(run.screen == "ensemble", "rehearsal upgrade can cancel")
	for entry in run.deck: entry.upgraded = true
	run._open_ensemble()
	check(run.options[0].disabled and run.message.contains("只能离开"), "fully upgraded rehearsal explains leave-only state")
	run.resolve_node("ensemble_leave")
	check(run.screen == "map", "rehearsal can leave")
	run = event_run()
	run.content_rules_profile = "v054"
	run._open_event("event_09")
	check(run.options[0].action == "dual_card", "frozen older content retains dual event behavior")
	await motion_checks()
	var report := {"checks":checks,"failures":failures,"passed":failures.is_empty(),"display":DisplayServer.get_name(),"motion_samples":captures}
	FileAccess.open("res://builds/qa/collab_b001/report.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("COLLAB_B001 ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func motion_checks():
	var content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for blocked in [100,2,0,-1]:
		var model = Combat.new()
		model.setup(content,["0205101","0202101"],["0105203","0102101"],80,80,1,[],[],81108,[],[{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
		model.hand = [model.make_card("0100201" if blocked == -1 else "0105203"),model.make_card("0102101")]
		model.energy = 20
		model.play_card(0,0)
		model.play_card(0,0) # last caster is Anon; the counter charge belongs to Taki.
		var host := FeedbackHost.new()
		root.add_child(host)
		var director = Director.new()
		host.add_child(director)
		director.setup(host,host)
		director.baseline(model)
		var seq: int = model.presentation_seq
		model.block = maxi(0, blocked)
		model._enemy_attack(model.enemies[0],{"name":"多段验收","amount":8,"hits":3})
		var events: Array = model.presentation_events.filter(func(event): return int(event.seq)>seq)
		director._last_caster_id = "0202101"
		director.ingest(model,events)
		var counter: Array = events.filter(func(event): return str(event.source_kind)=="counter" and event.kind=="enemy_hit")
		check(counter.size()==1 and str(counter[0].origin_source).begins_with("character:0205101:") if blocked == -1 else counter.size()==1 and str(counter[0].origin_source)=="card:0105203", "counter event retains card or passive charge origin after complete multi-hit action")
		var history: Array = director.recent_history
		var impacts: Array = history.filter(func(event): return event.kind=="player_hit")
		var response: Array = history.filter(func(event): return event.kind=="enemy_hit" and event.source_kind=="counter")
		check(response.size()==1 and response[0].scheduled>impacts.back().scheduled, "counter scheduled after final enemy segment")
		check(director.timelines.any(func(track): return track.key=="role:0205101" and track.kind=="attack") and not director.timelines.any(func(track): return track.key=="role:0202101" and track.kind=="attack"), "counter gesture follows Taki origin instead of last Anon card")
		check(host.numbers.any(func(number): return number.text=="反击"), "counter displays independent label")
		var dispatched: int = director.dispatched_count
		director.ingest(model,events)
		check(director.dispatched_count==dispatched, "same event batch cannot duplicate presentation")
		captures.append({"blocked":blocked,"events":events,"history":history})
		host.queue_free()
		await process_frame
	var model = Combat.new()
	model.setup(content,["0203101"],["0103101"],80,80,1,[],[],81108,[],[{"id":"0501101","max_hp":500,"mechanics_profile":"v05","content_rules_profile":"night_v1"}])
	model.hand = [model.make_card("0103101")]
	model.energy = 20
	var host := FeedbackHost.new()
	root.add_child(host)
	var director = Director.new()
	host.add_child(director)
	director.setup(host,host)
	director.baseline(model)
	var seq: int = model.presentation_seq
	model.play_card(0,0)
	var events: Array = model.presentation_events.filter(func(event): return int(event.seq)>seq)
	director.ingest(model,events)
	check(events.any(func(event): return event.source=="life_payment" and event.source_kind=="card"), "real life payment uses source with source_kind card")
	check(host.numbers.any(func(number): return str(number.text).begins_with("支付生命")), "payment clearly names its HP cost")
	check(not director.timelines.any(func(track): return track.kind=="hit" and str(track.key).begins_with("role:")), "payment never schedules enemy-style team recoil")
	host.queue_free()
	await process_frame
