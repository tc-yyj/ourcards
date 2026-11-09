extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const ANON = "0202101"
var checked = 0
var failures = []
var nodes = 0
var battles = 0

func _init():
	_full_route()
	_bonus_reward_resume()
	_rest_upgrade_preview_contract()
	for problem in failures: printerr("RUN_AUDIT_FAIL "+problem)
	print("RUN_AUDIT "+JSON.stringify({"passed":failures.is_empty(),"checks":checked,"nodes":nodes,"battles":battles,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _check(actual,expected,label):
	checked += 1
	if actual!=expected:failures.append("%s: expected %s got %s" % [label,str(expected),str(actual)])

func _fresh():
	var run = Run.new()
	run.defaults["map_profile"] = "legacy7"
	run.defaults["run_rules_profile"] = "legacy_v04"
	run.persistence_enabled = false
	run.start_new(ANON,2026101801)
	return run

func _win(run):
	if run.model==null:
		failures.append("Battle screen has no model")
		return
	run.model.interactive_choices = false
	while not run.model.pending_choice.is_empty():
		var request = run.model.pending_choice
		if request.get("allow_cancel",true):run.model.cancel_choice()
		else:
			var chosen = []
			for i in range(int(request.min)):chosen.append(request.candidates[i].uid)
			run.model.choose_cards(chosen)
	run.model.energy = 99
	var combat = run.model
	for enemy in run.model.enemies:
		enemy.hp = 1
		enemy.block = 0
	for index in range(combat.enemies.size()):
		if run.screen != "battle": break
		combat.hand.append(combat.make_card("0100101"))
		combat.play_card(combat.hand.size()-1, index)
	battles+=1
	_check(run.screen != "battle",true,"Win advances out of combat exactly once")
	var count = run.battles_won
	var relic_count = run.relics.size()
	var record_count = run.records.size()
	combat.changed.emit()
	_check(run.battles_won,count,"Repeated combat signal cannot count victory twice")
	_check(run.relics.size(),relic_count,"Repeated combat signal cannot award relic twice")
	_check(run.records.size(),record_count,"Repeated combat signal cannot award record twice")

func _full_route():
	var run = _fresh()
	var node_ids = []
	var borrowed_stages = []
	var recruitment = 0
	var supplies = 0
	var safety = 0
	while run.screen!="victory" and safety<120:
		safety+=1
		match run.screen:
			"map":
				var row = run.get_map_nodes().filter(func(n): return n.available)
				var choice = row[0]
				for entry in row:
					if entry.type in ["event","rest","trial"]:choice=entry
				_check(node_ids.has(choice.id),false,"No node may be visited twice")
				node_ids.append(choice.id)
				var before_progress = run.global_node_index()
				run.choose_node(choice.id)
				if choice.type == "supply":
					supplies += 1
					_check(run.screen,"recruit","Map supply opens recruitment")
					_check(run.global_node_index(),before_progress,"Supply is outside encounter progress")
					_check(run.party.size(),run.stage-1,"Supply does not recruit automatically")
				else:
					nodes+=1
			"battle":_win(run)
			"reward":
				var before = run.deck.size()
				var permanent_before = run.deck.filter(func(card): return not card.temporary).size()
				var old_destination = run._reward_destination
				var old_stage = run.stage
				run.choose_reward(0)
				if old_destination!="advance":_check(run.deck.size(),before+1,"Exactly one selected reward enters deck")
				elif old_stage==3:_check(run.deck.size(),permanent_before+1,"Final reward enters deck and all final-stage trial cards return")
				var after = run.deck.size()
				run.choose_reward(0)
				_check(run.deck.size(),after,"Old reward button cannot grant another card")
				if old_destination=="advance" and old_stage<3:_check(run.deck.any(func(card):return card.temporary),false,"Leaving stage removes every trial card")
			"recruit":
				var role_id = ""
				for c in run.content.characters:
					if c.id not in run.party:role_id=c.id;break
				run.recruit(role_id)
				recruitment+=1
				_check(run.party.size(),run.stage,"Recruitment reaches exact stage party size")
				run.recruit(role_id)
				_check(run.party.size(),run.stage,"Double recruit click cannot add a fourth role")
			"trial":
				var before = run.deck.size()
				var choice_id = str(run.options[0].id)
				run.resolve_node(choice_id)
				_check(run.deck.size(),before+2,"Trial adds exactly two temporary cards")
				_check(run.deck.filter(func(card):return card.temporary).size(),2,"One trial per stage")
				borrowed_stages.append(run.stage)
				var after = run.deck.size()
				run.resolve_node(choice_id)
				_check(run.deck.size(),after,"Double trial click cannot borrow twice")
			"ensemble":
				run.resolve_node("ensemble_leave")
			"rest":
				run.resolve_node("upgrade")
				var selected = str(run.options[0].id)
				var before_step = run.step
				run.resolve_node(selected)
				_check(run.step,before_step+1,"Rest upgrade completes exactly one node")
				run.resolve_node(selected)
				_check(run.step,before_step+1,"Old upgrade button cannot advance twice")
			"event":
				var before_step = run.step
				var choice = run.options[0]
				for option in run.options:
					if not bool(option.get("disabled", false)) and (str(option.get("action", "")) in ["heal", "leave", "role_card"] or str(option.id) == "event_leave"):
						choice = option
						break
				var previous_id = str(choice.id)
				run.resolve_node(previous_id)
				run.resolve_node(previous_id)
				_check(run.step<=before_step+1,true,"Event repeat click cannot advance twice")
			_:
				failures.append("Unexpected route state "+run.screen)
				break
	_check(run.screen,"victory","Three-stage route reaches victory without softlock")
	_check(nodes,21,"Full game contains 21 traversed nodes")
	_check(recruitment,2,"Exactly two recruitment transitions")
	_check(supplies,2,"Exactly two later-stage supplies outside 21 nodes")
	_check(borrowed_stages,[1,2],"First two stages include trial; final stage uses ensemble")
	_check(run.records.size()<=3,true,"Rewards respect record capacity")
	_check(run.upgraded_roles.size(),3,"Three bosses grant one new signature each")

func _bonus_reward_resume():
	var path = "res://tests/run_audit_save.json"
	var run = _fresh()
	run.persistence_enabled = true
	run.save_path = path
	run.relics.append("0403103")
	run.stage = 2
	run.step = 0
	run.route = run._make_route()
	run.screen = "map"
	run.supply_completed = false
	run.current_node = {}
	run.choose_node("supply_2")
	_check(run.screen,"recruit","Recruit relic is accessed through supply")
	run.recruit("0203101")
	_check(run.screen,"reward","Recruit relic opens bonus reward")
	var candidate_ids = run.options.map(func(option):return option.card_id)
	var resumed = Run.new()
	resumed.defaults["map_profile"] = "legacy7"
	resumed.defaults["run_rules_profile"] = "legacy_v04"
	resumed.save_path = path
	_check(resumed.continue_game(),true,"Recruit bonus reward save resumes")
	_check(resumed.options.map(func(option):return option.card_id),candidate_ids,"Recruit bonus reward candidates remain unchanged")
	var before = resumed.deck.size()
	resumed.choose_reward(0)
	_check(resumed.deck.size(),before+1,"Resumed recruit reward grants exactly one extra card")
	_check(resumed.screen,"map","Resumed recruit reward returns to map")
	_check(resumed.step,0,"Recruit reward never skips first node")
	resumed.choose_reward(0)
	_check(resumed.deck.size(),before+1,"Resumed bonus reward cannot be collected twice")
	if FileAccess.file_exists(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _rest_upgrade_preview_contract():
	var run = _fresh()
	run.screen = "rest"
	run.current_node = run.route[0][0]
	run.resolve_node("upgrade")
	var option = run.options[0]
	_check(option.has("description"),true,"Upgrade choice exposes upgraded description")
	_check(option.description!=run.get_card(str(option.card_id)).get("description",""),true,"Upgrade description differs from base-card rendering")
