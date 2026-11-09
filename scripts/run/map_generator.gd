extends RefCounted

const VERSION := "ensemble36_v1"
const LENGTHS := [10, 13, 13]
const MAX_ATTEMPTS := 32

var last_report: Dictionary = {}


func generate(seed_value: int, act: int) -> Array:
	for attempt in range(MAX_ATTEMPTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value + act * 100003 + attempt * 7919
		var rows := _roads(act, rng)
		_rooms(rows, act, rng, false)
		var report := validate(rows, act)
		if bool(report.valid):
			last_report = report
			last_report.merge({"attempts": attempt + 1, "fallback": false, "generator_version": VERSION})
			return rows
	# A deterministic, checked fallback is independent of the caller's RNG.
	var fallback_rng := RandomNumberGenerator.new()
	fallback_rng.seed = 904036 + act
	var fallback := _roads(act, fallback_rng, true)
	_rooms(fallback, act, fallback_rng, true)
	last_report = validate(fallback, act)
	last_report.merge({"attempts": MAX_ATTEMPTS, "fallback": true, "generator_version": VERSION})
	assert(bool(last_report.valid), "保底地图必须通过路线检查")
	return fallback


func _roads(act: int, rng: RandomNumberGenerator, fallback: bool = false) -> Array:
	var length: int = LENGTHS[act - 1]
	var paths: Array = []
	for lane in [1, 2, 3]:
		var path: Array = []
		for row in range(length):
			path.append(2 if row == length - 1 else lane)
		paths.append(path)
	var fourth: Array = [2]
	for row in range(1, length):
		var column := 2 if row == length - 1 else clampi(int(fourth.back()) + (1 if row % 2 == 0 else -1), 1, 3)
		if not fallback and row < length - 2:
			column = clampi(int(fourth.back()) + rng.randi_range(-1, 1), 0, 4)
		if row == length - 2:
			column = clampi(column, 1, 3)
		if row == 5 and int(fourth.back()) <= 1:
			column = mini(column, 1)
		fourth.append(column)
	paths.append(fourth)
	var rows: Array = []
	for row in range(length):
		var columns: Array = []
		for path in paths:
			if not columns.has(path[row]): columns.append(path[row])
		columns.sort()
		var nodes: Array = []
		for column in columns:
			nodes.append({"id": "stage%d_step%d_%d" % [act, row, column], "step": row, "column": column, "visited": false, "next_ids": []})
		rows.append(nodes)
	for path in paths:
		for row in range(length - 1):
			_link(rows, row, int(path[row]), int(path[row + 1]))
	# Adjacent diagonals provide readable, non-crossing opportunities to change lane.
	for row in range(length - 2):
		if row % 2 == 0 and row != 4:
			_link(rows, row, 1, 2)
			_link(rows, row, 2, 3)
		else:
			_link(rows, row, 3, 2)
			_link(rows, row, 2, 1)
	return rows


func _link(rows: Array, row: int, column: int, target_column: int) -> void:
	for other in rows[row]:
		for exit_id in other.next_ids:
			for destination in rows[row + 1]:
				if str(destination.id) == str(exit_id) and (int(other.column) - column) * (int(destination.column) - target_column) < 0:
					return
	for node in rows[row]:
		if int(node.column) != column: continue
		for target in rows[row + 1]:
			if int(target.column) == target_column and not node.next_ids.has(str(target.id)):
				node.next_ids.append(str(target.id))


func _rooms(rows: Array, act: int, rng: RandomNumberGenerator, fallback: bool) -> void:
	var length := rows.size()
	for row in range(length):
		for node in rows[row]:
			var lane := int(node.column)
			var floor_number := row + 1
			var kind := "event"
			if floor_number in [1, 3]: kind = "battle"
			elif floor_number == 4: kind = "ensemble" if act == 3 else "trial"
			elif floor_number == 7: kind = "chest"
			elif floor_number == length - 1: kind = "rest"
			elif floor_number == length: kind = "boss"
			elif floor_number == 2:
				kind = "battle" if lane <= 1 else "event"
			elif floor_number == 5:
				kind = "shop" if lane == 2 else ("event" if lane <= 1 else "battle")
			elif floor_number == 6:
				kind = "elite" if lane >= 3 else ("battle" if lane == 2 else "rest")
			elif floor_number == 8 and act == 1:
				kind = "elite" if lane >= 3 else ("battle" if lane == 2 else "event")
			elif floor_number in [9, 11] and act > 1:
				kind = "elite" if lane >= 3 else ("battle" if lane == 2 else "event")
			else:
				# Non-combat buffers prevent four consecutive forced battles.
				var picks := ["event", "event", "shop", "rest"]
				kind = "event" if fallback else str(picks[rng.randi_range(0, picks.size() - 1)])
				if floor_number == length - 2 and kind == "rest": kind = "event"
				if row > 0 and kind in ["shop", "rest"]:
					for prior in rows[row - 1]:
						if prior.next_ids.has(str(node.id)) and str(prior.type) == kind: kind = "event"
			node["type"] = kind


func validate(rows: Array, act: int) -> Dictionary:
	var errors: Array = []
	var states: Dictionary = {}
	var meaningful := 0
	var safe := false
	var challenge := false
	var preparation := false
	if rows.size() != LENGTHS[act - 1]:
		return {"valid": false, "errors": ["length"]}
	for row_index in range(rows.size()):
		for node in rows[row_index]:
			var incoming: Array = []
			if row_index == 0:
				incoming = [{"elite": 0, "battles": 0, "streak": 0, "last": "", "shop": false, "extra_rest": false}]
			else:
				for prior in rows[row_index - 1]:
					if prior.next_ids.has(str(node.id)):
						incoming.append_array(states.get(str(prior.id), []))
			if incoming.is_empty(): errors.append("unreachable:" + str(node.id))
			if row_index < rows.size() - 1 and node.next_ids.is_empty(): errors.append("dead_end:" + str(node.id))
			var unique: Dictionary = {}
			for prior in incoming:
				var kind := str(node.type)
				var forced := kind in ["battle", "elite", "boss"]
				var state := {"elite": int(prior.elite) + (1 if kind == "elite" else 0), "battles": int(prior.battles) + (1 if kind == "battle" and row_index < 5 else 0), "streak": int(prior.streak) + 1 if forced else 0, "last": kind, "shop": bool(prior.shop) or kind == "shop", "extra_rest": bool(prior.extra_rest) or (kind == "rest" and row_index != rows.size() - 2)}
				if kind == "elite" and row_index < 5: errors.append("early_elite")
				if kind in ["shop", "rest"] and row_index < 3: errors.append("early_preparation")
				if kind in ["elite", "shop", "rest"] and str(prior.last) == kind: errors.append("adjacent_special")
				if int(state.elite) > 3: errors.append("elite_cap")
				if int(state.streak) > 3: errors.append("battle_streak")
				if row_index == 4 and int(state.battles) < 2: errors.append("early_battles")
				unique[JSON.stringify(state)] = state
			states[str(node.id)] = unique.values()
			if node.next_ids.size() > 1 and row_index < rows.size() - 2:
				var signatures: Array = []
				for target in rows[row_index + 1]:
					if not node.next_ids.has(str(target.id)): continue
					var next_kinds: Array = []
					for next in rows[row_index + 2]:
						if target.next_ids.has(str(next.id)): next_kinds.append(str(next.type))
					next_kinds.sort()
					var signature := str(target.type) + "/" + ",".join(next_kinds)
					if not signatures.has(signature): signatures.append(signature)
				if signatures.size() > 1: meaningful += 1
	for node in rows.back():
		for state in states.get(str(node.id), []):
			safe = safe or int(state.elite) <= 1
			challenge = challenge or int(state.elite) in [2, 3]
			preparation = preparation or (bool(state.shop) and bool(state.extra_rest))
	if not safe: errors.append("no_safe_route")
	if not challenge: errors.append("no_challenge_route")
	if not preparation: errors.append("no_preparation_route")
	if meaningful < 3: errors.append("few_meaningful_branches")
	return {"valid": errors.is_empty(), "errors": errors, "safe_route": safe, "challenge_route": challenge, "preparation_route": preparation, "meaningful_branches": meaningful, "rows": rows.size()}
