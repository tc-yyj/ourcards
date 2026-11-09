extends "res://tools/run_healing_study.gd"

var soyo_end_turn_heal := 3


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--soyo-heal="):
			soyo_end_turn_heal = maxi(0, str(argument).trim_prefix("--soyo-heal=").to_int())
	super._initialize()
	if report_path == "res://builds/qa/run_healing_study.json":
		report_path = "res://builds/qa/run_soyo_candidate.json"


func _hashes() -> Dictionary:
	var result := super._hashes()
	result["tools/run_soyo_candidate.gd"] = FileAccess.get_sha256("res://tools/run_soyo_candidate.gd")
	return result


func configure_game(game) -> void:
	super.configure_game(game)
	for character in game.content.characters:
		if str(character.id) != "0203101": continue
		for trigger in character.get("triggers", []):
			if str(trigger.get("event", "")) != "player_turn_end": continue
			for operation in trigger.get("operations", []):
				if str(operation.get("op", "")) == "heal": operation.amount = soyo_end_turn_heal


func write_report(complete: bool) -> void:
	super.write_report(complete)
	var file := FileAccess.open(report_path, FileAccess.READ)
	if file == null: return
	var report = JSON.parse_string(file.get_as_text())
	file.close()
	if not report is Dictionary: return
	report.parameters["soyo_end_turn_heal_memory_override"] = soyo_end_turn_heal
	file = FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(report, "\t"))
