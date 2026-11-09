extends SceneTree

const Model = preload("res://scripts/combat/combat_model.gd")
const ANON = "0202101"
const SOYO = "0203101"
var content = {}
var failures = []
var checks = 0

func _init():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	_test_opening_and_reset()
	_test_effect_sources()
	_test_legacy()
	for failure in failures: printerr("ENERGY_FEEDBACK_FAIL: " + failure)
	if failures.is_empty(): print("ENERGY_FEEDBACK_OK: %d assertions" % checks)
	quit(0 if failures.is_empty() else 1)

func _check(condition, message):
	checks += 1
	if not condition: failures.append(message)

func _model(party = [ANON], relics = [], records = []):
	var model = Model.new()
	model.setup(content, party, ["0100201","0100201","0100201","0100201","0100201"], 500, 500, 1, relics, records, 20261018, [], [{"id":"0501101","hp":1000,"max_hp":1000}])
	return model

func _test_opening_and_reset():
	var model = _model([ANON], ["0402102"])
	var before = model.save_state()
	var info = model.get_energy_breakdown()
	_check(info.current == 3 and info.base == 2, "opening energy correctly exceeds the per-turn recovery")
	_check(info.gained == 1 and info.spent == 0 and info.complete, "opening relic is accounted once")
	_check(info.sources.size() == 1 and info.sources[0].name.contains("山吹的三刀流鼓棒"), "opening source uses actual relic name")
	_check(before == model.save_state(), "read-only breakdown does not mutate battle or RNG")
	_check(model.play_card(0), "normal one-cost card can be played")
	info = model.get_energy_breakdown()
	_check(info.current == info.base + info.gained - info.spent and info.spent == 1, "card cost reconciles remaining energy")
	var restored = Model.new()
	_check(restored.restore_state(content, JSON.parse_string(JSON.stringify(model.save_state()))), "ledger survives JSON save")
	_check(restored.get_energy_breakdown() == info, "restored source names and totals match")
	model.end_turn()
	info = model.get_energy_breakdown()
	_check(info.current == 2 and info.gained == 0 and info.spent == 0 and info.sources.is_empty(), "next turn resets to base and clears old gains")
	_check(model.log.any(func(line): return str(line).contains("山吹的三刀流鼓棒：") or str(line).contains("山吹的三刀流鼓棒」：")), "combat log identifies gain source")

func _test_effect_sources():
	var model = _model([ANON, SOYO], [], ["0701101"])
	var card = model.get_card({"id":"0103201"})
	model._apply({"op":"energy","amount":2}, {"source":"card","card":card})
	model._apply({"op":"energy","amount":1}, {"source":"bond","energy_origin":"bond:0302101"})
	model._apply({"op":"energy","amount":1,"when":"next_turn_start"}, {"source":"card","card":card})
	var info = model.get_energy_breakdown()
	_check(info.sources.size() == 2 and info.gained == 3, "card and bond energy are separate sources")
	_check(info.sources[0].name.contains(card.name) and info.sources[1].name.begins_with("羁绊"), "card and bond source labels are retained")
	_check(info.current == info.base + info.gained - info.spent, "effect gains reconcile")
	model.end_turn()
	info = model.get_energy_breakdown()
	_check(info.gained == 1 and info.sources[0].name.contains(card.name), "scheduled energy retains original card source")
	var record = {"name":"测试唱片"}
	model._apply({"op":"energy","amount":2}, {"source":"record","record":record})
	_check(model.get_energy_breakdown().sources.back().name.contains("测试唱片"), "record energy source is explicit")
	var trial = _model([ANON])
	var existing = trial.energy
	trial._apply({"op":"energy","amount":2,"condition":"target_exposed"}, {"source":"card","card":card})
	_check(trial.energy == existing and trial.get_energy_breakdown().gained == 0, "unmet conditional effects do not create phantom gains")

func _test_legacy():
	var model = _model([ANON], ["0402102"])
	model.play_card(0)
	var legacy = model.save_state()
	legacy.erase("_energy_events")
	legacy.erase("_energy_trace_complete")
	var restored = Model.new()
	_check(restored.restore_state(content, legacy), "old battle snapshots remain loadable")
	_check(restored.energy == model.energy and not restored.get_energy_breakdown().complete, "old snapshots preserve energy without invented history")
	restored.end_turn()
	_check(restored.get_energy_breakdown().complete and restored.energy == restored.base_energy, "old snapshot gains complete ledger on next turn")
