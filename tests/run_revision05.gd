extends SceneTree

const Run = preload("res://scripts/run/run_controller.gd")
const ROLES := ["0201101", "0202101", "0203101", "0204101", "0205101"]
const QA := "res://builds/qa/revision05/isolated/"
var checks: int = 0
var failures: Array = []
var ordered: int = 0
var commits: int = 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)


func new_run(role_id: String = "0202101", seed_value: int = 950001):
	var run := Run.new()
	run.persistence_enabled = false
	run.start_new(role_id, seed_value)
	run.acknowledge_acquisition()
	return run


func add_trial(run, role_id: String, upgrade_first: bool = true) -> Array:
	var ids: Array = []
	for card in run.preview_trial_cards(role_id):
		run._add_card(str(card.id), true)
		ids.append(run._uid)
	if upgrade_first and not ids.is_empty():
		for entry in run.deck:
			if int(entry.uid) == int(ids[0]): entry["upgraded"] = true
	run.acknowledge_acquisition()
	return ids


func next_recruit(run, role_id: String) -> void:
	run._advance_stage()
	run.choose_node("supply_%d" % run.stage)
	check(run.screen == "recruit", "幕首招募页")
	run.recruit(role_id)
	check(run.screen == "recruit_review", "原子招募草稿")


func decide(run, reuse: bool = true) -> void:
	for offer in run.recruit_plan.offers.duplicate(true):
		if not offer.existing.is_empty() and reuse:
			check(run.set_recruit_offer(str(offer.offer_id), "reuse", int(offer.existing[0].uid)), "同ID沿用选择")
		else:
			check(run.set_recruit_offer(str(offer.offer_id), "add"), "新增副本选择")


func persist_load(run, suffix: String):
	run.persistence_enabled = true
	run.save_path = QA + suffix + ".json"
	run.save_game()
	var restored := Run.new()
	restored.save_path = run.save_path
	check(restored.continue_game(), "隔离存档恢复" + suffix)
	restored.persistence_enabled = false
	run.persistence_enabled = false
	return restored


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(QA))
	for first in ROLES:
		for second in ROLES:
			for third in ROLES:
				if first == second or first == third or second == third: continue
				ordered += 1
				var run = new_run(first, 950000 + ordered)
				check(run.run_rules_profile == "v05" and run.route.size() == 10, "新局v05规则与地图")
				for target in [second, third]:
					var original_party: Array = run.party.duplicate()
					var borrowed := add_trial(run, str(target))
					next_recruit(run, str(target))
					var before_uid: int = run._uid
					var before_deck: int = run.deck.size()
					var pending_json: String = JSON.stringify(run.pending_trial_cards)
					check(run.recruit_plan.offers.size() == 3 and run.recruit_plan.retained.size() == 2, "招募2角色1双色与2试演")
					var offered_roles: Array = run.recruit_plan.offers.filter(func(offer): return run.get_card(str(offer.card_id)).get("owner_ids", []).size() == 1).map(func(offer): return str(offer.card_id))
					check(offered_roles == run.defaults.trial_packages[str(target)], "特色配套固定")
					check(not run.confirm_recruit(), "未决冲突不能提交")
					check(run.party == original_party and run._uid == before_uid and run.deck.size() == before_deck, "草稿未改变实际队伍牌组")
					decide(run)
					check(run.get_recruit_diff().after_count == before_deck + 3, "沿用后仅转正2和新增双色1")
					var txn: String = str(run.recruit_plan.txn_id)
					run = persist_load(run, "ordered_%d_stage%d" % [ordered, run.stage])
					check(JSON.stringify(run.pending_trial_cards) == pending_json and run._uid == before_uid, "存读未提前转正或分配UID")
					check(run.confirm_recruit(txn), "确认原子提交")
					commits += 1
					check(run.party.size() == original_party.size() + 1 and run.deck.size() == before_deck + 3 and run._uid == before_uid + 1, "入队及牌量UID精确增量")
					check(run.pending_trial_cards.is_empty() and run.supply_completed, "确认后清退与补给完成")
					for uid in borrowed:
						var matches: Array = run.deck.filter(func(entry): return int(entry.uid) == int(uid))
						check(matches.size() == 1 and not bool(matches[0].temporary), "试演原UID仅保留一次")
					check(run.deck.any(func(entry): return int(entry.uid) == int(borrowed[0]) and bool(entry.upgraded)), "试演升级不降级")
					var after_json: String = JSON.stringify(run.deck)
					check(not run.confirm_recruit(txn) and JSON.stringify(run.deck) == after_json, "重复确认无副作用")
					run.acknowledge_acquisition()
					run.upgraded_roles = run.party.duplicate()
				# Third role must get its real battle window rather than final loot.
				run.upgraded_roles = [first, second]
				run.current_node = run.route[1].filter(func(node): return str(node.type) == "event")[0]
				run.step = 1
				run._open_event("event_08")
				run.resolve_node("score_borrow")
				check(not run.upgraded_roles.has(third), "事件排练不提前发第三专武")
				run.step = 3
				run.current_node = run.route[3][0]
				run._open_ensemble()
				check(run.upgraded_roles.has(third) and str(run.current_node.get("signature_awarded", "")) == third, "固定排练授予第三专武")
				var receipts: int = run.pending_acquisition.size()
				run._open_ensemble()
				check(run.pending_acquisition.size() == receipts, "重复进入不重复专武回执")
				run = persist_load(run, "signature_%d" % ordered)
				run._open_ensemble()
				check(run.upgraded_roles.size() == 3 and run.pending_acquisition.size() == receipts, "专武窗口存读幂等")
				run.step = 4
				run.current_node = run.route[4].filter(func(node): return str(node.type) == "battle")[0]
				run._begin_battle("battle")
				check(run.model.mechanics_profile == "v05" and run.model.balance_profile == "v04" and run.model.upgraded_roles.has(third), "下一场实战读取规则与专武")
				var new_links: Array = run.get_party_bonds().filter(func(bond): return bond.get("owner_ids", []).has(third))
				for bond in new_links:
					run.model._activate_bond(str(bond.id), {"target": 0, "owner_ids": bond.owner_ids.duplicate(), "source": "test"})
				check(new_links.size() == 2 and run.model.log.filter(func(line): return str(line).contains(" · 升阶")).size() == 2, "第三成员两条升阶连携实际发动")
	# Explicit duplicate/add/cancel/stale/invalid target cases.
	var cases = new_run()
	var retained_uids := add_trial(cases, "0205101")
	cases._add_card("0105203", false)
	cases._add_card("0105203", false)
	var permanent_same: Array = cases.deck.filter(func(entry): return str(entry.id) == "0105203" and not bool(entry.temporary)).map(func(entry): return int(entry.uid))
	next_recruit(cases, "0205101")
	var invariant: String = cases._recruit_revision()
	var uid_before: int = cases._uid
	cases.resolve_node("recruit_cancel")
	check(cases.screen == "recruit" and cases._recruit_revision() == invariant and cases._uid == uid_before, "取消无损返回")
	cases.recruit("0205101")
	var duplicate_offer: Dictionary = cases.recruit_plan.offers.filter(func(offer): return str(offer.card_id) == "0105203")[0]
	check(duplicate_offer.existing.size() == 3, "全部多同ID永久和借牌可见")
	check(not cases.set_recruit_offer(str(duplicate_offer.offer_id), "reuse", 999999), "拒绝无效UID")
	var other_uid: int = int(cases.deck[0].uid)
	check(not cases.set_recruit_offer(str(duplicate_offer.offer_id), "reuse", other_uid), "拒绝异ID实例")
	decide(cases, false)
	var expected: int = cases.deck.size() + cases.recruit_plan.retained.size() + 3
	check(cases.confirm_recruit() and cases.deck.size() == expected, "同ID可新增副本且原实例不变")
	for uid in permanent_same + retained_uids:
		check(cases.deck.any(func(entry): return int(entry.uid) == int(uid)), "新增副本保留全部原实例")
	var stale = new_run()
	add_trial(stale, "0201101")
	next_recruit(stale, "0201101")
	decide(stale)
	stale.deck[0]["upgraded"] = true
	check(not stale.confirm_recruit() and stale.party.size() == 1, "过期牌组快照不代选提交")
	var stale_loaded = persist_load(stale, "stale_review")
	check(stale_loaded.screen == "recruit" and stale_loaded.party.size() == 1 and bool(stale_loaded.deck[0].upgraded), "过期草稿读档回预览不提交不丢牌")
	# Recruitment and signature switches remain independent of mechanics profile.
	var switch_run = new_run()
	switch_run.experimental_rules["recruitment"] = "legacy"
	switch_run._advance_stage()
	switch_run.choose_node("supply_2")
	var old_count: int = switch_run.deck.size()
	switch_run.recruit("0201101")
	check(switch_run.screen == "map" and switch_run.deck.size() == old_count + 4 and switch_run.run_rules_profile == "v05", "旧招募实验单独可用")
	switch_run.stage = 3
	switch_run.party = ["0202101", "0201101", "0205101"]
	switch_run.upgraded_roles = ["0202101", "0201101"]
	switch_run.experimental_rules["signature"] = "legacy"
	switch_run.route = switch_run._make_route()
	switch_run.step = 3
	switch_run.current_node = switch_run.route[3][0]
	switch_run._open_ensemble()
	check(not switch_run.upgraded_roles.has("0205101"), "第三专武旧窗口可单独实验")
	switch_run.step = 12
	switch_run.current_node = switch_run.route[12][0]
	switch_run._prepare_reward()
	check(switch_run.upgraded_roles.has("0205101"), "旧窗口实验最终胜利仍授予")
	# Genuine old saves: missing rule fields must override new defaults.
	for map_kind in ["legacy7", "ensemble36_v1"]:
		var old := Run.new()
		old.defaults["run_rules_profile"] = "legacy_v04"
		old.defaults["map_profile"] = map_kind
		old.save_path = QA + "old_" + map_kind + ".json"
		old.start_new("0202101", 950900)
		old._advance_stage()
		old.choose_node("supply_2")
		var saved = JSON.parse_string(FileAccess.get_file_as_string(old.save_path))
		for key in ["run_rules_profile", "experimental_rules", "recruit_plan", "last_recruit_summary", "last_recruit_txn"]: saved.erase(key)
		var file := FileAccess.open(old.save_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(saved))
		file.close()
		var loaded := Run.new()
		loaded.save_path = old.save_path
		check(loaded.continue_game() and loaded.run_rules_profile == "legacy_v04" and loaded.map_profile == map_kind, "无字段旧存档规则隔离" + map_kind)
		loaded.persistence_enabled = false
		var cards_before: int = loaded.deck.size()
		loaded.recruit("0201101")
		check(loaded.screen == "map" and loaded.deck.size() == cards_before + 4, "旧局仍3角色1双色" + map_kind)
	var definitions = new_run()
	definitions._cards["0100101"]["legacy_definition"] = {"description": "legacy card sentinel", "cost": 7}
	definitions._characters["0202101"]["legacy_definition"] = {"name": "legacy role sentinel"}
	check(definitions.get_card("0100101").description != "legacy card sentinel", "v05读取新卡定义")
	definitions.run_rules_profile = "legacy_v04"
	check(definitions.get_card("0100101").description == "legacy card sentinel" and definitions.get_character("0202101").name == "legacy role sentinel", "旧局读取冻结定义")
	var relic_run = new_run()
	relic_run.stage = 3
	relic_run.party = ["0202101", "0201101", "0203101"]
	var invalid_cat := false
	for roll in range(1000):
		if relic_run._random_relic() == "0403102": invalid_cat = true
	check(not invalid_cat, "v05第三幕无乐奈不投猫耳")
	for act in [1, 2, 3]:
		relic_run.stage = act
		relic_run.party = ["0202101", "0201101", "0204101"] if act == 3 else ["0202101"]
		var cat_appeared := false
		for roll in range(1000):
			if relic_run._random_relic() == "0403102": cat_appeared = true
		check(cat_appeared, "猫耳当前或未来兑现窗口%d" % act)
	relic_run.stage = 3
	relic_run.party = ["0202101", "0201101", "0203101"]
	relic_run.run_rules_profile = "legacy_v04"
	var legacy_cat := false
	for roll in range(1000):
		if relic_run._random_relic() == "0403102": legacy_cat = true
	check(legacy_cat, "旧规则猫耳资格不变")
	var report := {"checks": checks, "failures": failures, "success": failures.is_empty(), "ordered_triples": ordered, "atomic_recruit_commits": commits, "real_player_save_accessed": false}
	var out := FileAccess.open("res://builds/qa/revision05/run_revision05_report.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(report, "\t"))
	out.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
