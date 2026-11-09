extends SceneTree
const Battle = preload("res://scripts/combat/combat_model.gd")
var failures = []
var assertions = 0

func check(value, label):
	assertions += 1
	if not value: failures.append(label)

func _initialize():
	var content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for n in [1, 4, 5, 7, 8, 14, 15, 21]:
		var b = Battle.new()
		b.setup(content, ["0202101"], ["0100101", "0100201"], 90, 90, 1, [], [], 1, [], ["0501101"], n)
		check(b.enemies[0].max_hp == int(floor(30 * (1 + .075 * (n - 1) + .25 * floor(float(n-1)/7)) + .5)), "HP n=%d" % n)
		var damage = 7 + int(floor(float(n - 1) / 4)) + 2 * int(floor(float(n-1)/7))
		check(b.enemies[0].intent.display_amount == damage, "intent n=%d" % n)
		b.end_turn()
		check(b.hp == 90 - damage, "actual damage equals intent n=%d" % n)
		var save = b.save_state()
		var restored = Battle.new()
		check(restored.restore_state(content, save) and restored.progress == n, "save progress n=%d" % n)
		b.end_turn()
		restored.end_turn()
		check(restored.hp == b.hp and restored.enemies[0].hp == b.enemies[0].hp and restored.enemies[0].intent.op == b.enemies[0].intent.op and int(restored.enemies[0].intent.display_amount) == int(b.enemies[0].intent.display_amount), "deterministic restored action n=%d" % n)
	var group = Battle.new()
	group.setup(content, ["0205101"], ["0105201", "0105102"], 90, 90, 1, [], [], 7, [], [{"id":"0501101", "hp_share":.58, "attack_share":.6}, {"id":"0501102", "hp_share":.58, "attack_share":.6, "action_offset":2}], 5)
	check(group.enemies.size() == 2, "two enemies")
	check(group.enemies[0].max_hp == 23 and group.enemies[1].max_hp == 29, "formation HP shares")
	var incoming = int(group.enemies[0].intent.display_amount) + int(group.enemies[1].intent.display_amount)
	group.block = 4
	group._counter_charges = [6]
	group.counter_count = 1
	group.enemies[0].exposed = 3
	group.enemies[1].exposed = 2
	group.end_turn()
	check(group.hp == 90 - maxi(0, incoming - 4), "multi enemy damage and shared block")
	check(group.enemies[0].hp == 17 and group.enemies[1].hp == 29, "counter hits first attacker once")
	check(group.enemies[0].exposed == 2 and group.enemies[1].exposed == 1, "look decays once after whole phase")
	check(group.counter_count == 0, "counter expires")
	var multi = Battle.new()
	multi.setup(content, ["0202101"], ["0102101"], 90, 90, 1, [], [], 9, [], [{"id":"0501101", "hp":1, "max_hp":30}, "0501101"], 1)
	multi.play_card(0, 0)
	check(multi.enemies[0].hp == 0 and multi.enemies[1].hp == 30, "multi-hit locks target and stops after kill")
	print("COMBAT_PROGRESS " + JSON.stringify({"assertions":assertions,"failures":failures,"passed":failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
