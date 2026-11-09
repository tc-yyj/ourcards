extends "res://scripts/combat/combat_model.gd"

# Research-only counters. The production combat state and every operation are
# unchanged; only completed heal operations are observed after normal resolution.
var healing_sources: Dictionary = {}
var healing_attempts: Dictionary = {}


func _apply(operation, ctx):
	if str(operation.get("op", "")) != "heal":
		super._apply(operation, ctx)
		return
	var before: int = int(stats.get("healing", 0))
	var source := str(ctx.get("source", "effect"))
	var role := str(ctx.get("trigger_owner", ""))
	var label := source + (":" + role if role != "" else "")
	if source == "passive" and role == "0203101": label = "soyo_end_turn_passive"
	super._apply(operation, ctx)
	var actual: int = int(stats.get("healing", 0)) - before
	healing_sources[label] = int(healing_sources.get(label, 0)) + actual
	healing_attempts[label] = int(healing_attempts.get(label, 0)) + int(operation.get("amount", 0))
