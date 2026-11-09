extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const Combat = preload("res://scripts/combat/combat_model.gd")
const Profiles = preload("res://scripts/content_profiles.gd")
var checks := 0
var failures: Array = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)

func _initialize() -> void:
	var run = Run.new()
	run.persistence_enabled = false
	var baseline: Dictionary = run.content.duplicate(true)
	var candidate: Dictionary = baseline.duplicate(true)
	for category in ["cards","characters","bonds","relics","records","enemies"]:
		for entry in candidate.get(category,[]):
			entry["v054_definition"] = Profiles.definition(entry,"v054")
	# A deliberately different test definition proves old saves do not read today's top-level data.
	var card_id: String = str(candidate.cards[0].id)
	var old_cost: int = int(candidate.cards[0].cost)
	candidate.cards[0].cost = old_cost + 7
	var new_card: Dictionary = candidate.cards[0].duplicate(true)
	new_card.id = "test_night_only"
	new_card.introduced_profile = "night_v1"
	candidate.cards.append(new_card)
	for profile in ["legacy_v04","v05","v052","v054"]:
		for category in ["cards","characters","bonds","relics","records","enemies"]:
			for i in range(baseline[category].size()):
				check(Profiles.definition(baseline[category][i],profile) == Profiles.definition(candidate[category][i],profile),profile+" preserves "+str(baseline[category][i].id))
		check(not Profiles.enabled(new_card,profile),profile+" excludes introduced content")
	for profile in ["v054","night_v1"]:
		var model = Combat.new()
		model.setup(candidate,["0203101"],[card_id,card_id,card_id],50,80,1,[],[],123,[],[{"id":"0501101","mechanics_profile":"v05","content_rules_profile":profile}])
		check(model.card_defs.has("test_night_only") == (profile == "night_v1"),profile+" indexes only its own content")
		check(int(model.get_card(model.hand[0]).cost) == old_cost + (7 if profile == "night_v1" else 0),profile+" resolves correct frozen cost")
		var restored = Combat.new()
		check(bool(restored.restore_state(candidate,model.save_state())),profile+" battle restores")
		check(int(restored.get_card(restored.hand[0]).cost) == int(model.get_card(model.hand[0]).cost),profile+" restore retains own definitions")
	run.content = candidate
	for profile in ["v054","night_v1"]:
		run.content_rules_profile = profile
		run.run_rules_profile = "v05"
		var expected_count: int = baseline.cards.filter(func(entry):return Profiles.enabled(entry,profile)).size()
		check(run._content_entries("cards").size() == expected_count + (1 if profile == "night_v1" else 0),profile+" reward pool excludes later content")
	print("NIGHT_PROFILE_COMPAT " + JSON.stringify({"checks":checks,"failures":failures,"passed":failures.is_empty(),"note":"Synthetic test-only changes never written to live content."}))
	quit(0 if failures.is_empty() else 1)
