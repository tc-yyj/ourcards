extends "res://tools/run_study.gd"

const HealingCombat = preload("res://tools/healing_tracked_combat.gd")


func _initialize() -> void:
	report_path = "res://builds/qa/run_healing_study.json"
	super._initialize()


func _hashes() -> Dictionary:
	var result := super._hashes()
	for path in ["tools/run_healing_study.gd", "tools/healing_tracked_combat.gd"]:
		result[path] = FileAccess.get_sha256("res://" + path)
	return result


func play_battle(game) -> Dictionary:
	var tracked = HealingCombat.new()
	if not tracked.restore_state(game.content, game.model.save_state()):
		push_error("Healing instrumentation failed to restore the real battle")
		return super.play_battle(game)
	game.model = tracked
	tracked.changed.connect(game._on_combat_changed)
	var result := super.play_battle(game)
	result["healing_sources"] = tracked.healing_sources.duplicate(true)
	result["healing_attempts"] = tracked.healing_attempts.duplicate(true)
	return result


func write_report(complete: bool) -> void:
	super.write_report(complete)
	var file := FileAccess.open(report_path, FileAccess.READ)
	if file == null: return
	var report = JSON.parse_string(file.get_as_text())
	file.close()
	if not report is Dictionary: return
	report.parameters["instrumentation"] = "Production combat subclass observes completed heal operations; verify paired outcomes against the uninstrumented final study."
	file = FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t"))
