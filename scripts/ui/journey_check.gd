extends SceneTree

var main
var failures: Array[String] = []
var visited: Dictionary = {}
var actions := 0
var assertions := 0
var upgraded_once := false
var tested_record := false
var recruit_order: Array[String] = ["0203101", "0201101"]
var starter_id := "0202101"
var observed_cats := 0
var observed_counters := 0
var dual_choices := 0
var soak_seconds := 0.0
var soak_label := ""
var resource_samples: Array = []
var settled_effects: Array = []
var _last_resource_screen := ""
var _last_resource_actions := -15
var started_ms := 0
var fixed_seed := 20261018
var require_victory := false
var capture_battles := false
var captured_battles: Dictionary = {}

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--soak-seconds="):
			soak_seconds = clampf(argument.trim_prefix("--soak-seconds=").to_float(), 0, 5)
		elif argument.begins_with("--soak-label="):
			soak_label = argument.trim_prefix("--soak-label=").replace("/", "_").replace("\\", "_")
		elif argument.begins_with("--starter="):
			starter_id = argument.trim_prefix("--starter=")
		elif argument.begins_with("--seed="):
			fixed_seed = argument.trim_prefix("--seed=").to_int()
		elif argument == "--require-victory":
			require_victory = true
		elif argument == "--capture-battles":
			capture_battles = true
		elif argument.begins_with("--recruits="):
			recruit_order.clear()
			for id in argument.trim_prefix("--recruits=").split(",", false):
				recruit_order.append(str(id).strip_edges())
	started_ms = Time.get_ticks_msec()
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)
		push_error("UI_JOURNEY " + message)

func _run() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	_press("开始新的旅程")
	await _frames()
	_check(main.run.screen == "map" and main.run.party.is_empty(),"标题先显示地图入口补给")
	main.run.begin_journey(fixed_seed)
	await _frames()
	var initial_maps := get_nodes_in_group("route_maps").filter(func(node):return not node.is_queued_for_deletion())
	initial_maps[0].buttons["supply_1"].pressed.emit()
	await _frames()
	var starters := _buttons(main.page, "预览初始牌组")
	_check(starters.size() == 5, "五个角色启程按钮均存在")
	var selected_starter = null
	var starter_name: String = str(main.run.get_character(starter_id).get("name", ""))
	for button in starters:
		if _contains_label(button.get_parent(), starter_name):
			selected_starter = button
	_check(selected_starter != null, "指定初始角色有真实启程按钮")
	if selected_starter != null:
		selected_starter.pressed.emit()
	await _frames()
	var safety := 0
	while not str(main.run.screen) in ["victory", "defeat"] and safety < 2400:
		safety += 1
		visited[str(main.run.screen)] = true
		if main.modal_open:
			await _resolve_modal()
			continue
		match str(main.run.screen):
			"map":
				var choices: Array = main.run.get_map_nodes().filter(func(n): return n.available)
				_check(not choices.is_empty(), "地图存在可达节点")
				if choices.is_empty():
					break
				var chosen: Dictionary = choices[0]
				for node in choices:
					if str(node.type) == "rest" and (main.run.hp < main.run.max_hp * .88 or not upgraded_once):
						chosen = node
					elif str(node.type) == "event" and str(chosen.type) != "rest":
						chosen = node
				var maps := get_nodes_in_group("route_maps").filter(func(node): return not node.is_queued_for_deletion())
				var b: Button = maps[0].buttons.get(str(chosen.id)) if not maps.is_empty() else null
				_check(b != null and not b.disabled, "可达地图节点有真实按钮")
				if b != null and not b.disabled:
					var rect := b.get_global_rect()
					_check(rect.position.y >= 0 and rect.end.y <= main.size.y - 12, "当前地图节点已自动滚入可见区域")
					b.pressed.emit()
			"battle":
				var model = main.run.model
				var target := 0
				for i in range(model.enemies.size()):
					if int(model.enemies[i].hp) > 0:
						target = i
						break
				main.selected_target = target
				var best := -1
				var score := -100000.0
				for i in range(model.hand.size()):
					if model.can_play(i):
						var value := _score(model.get_card(model.hand[i]), model, i, target)
						if value > score:
							score = value
							best = i
				if best >= 0:
					main._play_card(best)
					actions += 1
				elif int(model.records_played) == 0 and model.records.size() > 0 and int(model.hp) < int(model.max_hp) - 8:
					var record_slot: Button = main.page.find_child("RecordSlot0",true,false)
					_check(record_slot != null and not record_slot.disabled,"当前唱片槽可真实使用")
					if record_slot != null: record_slot.pressed.emit()
					tested_record = true
				else:
					_press("结束回合  [空格]")
			"reward":
				var reward: Control = main.page.find_child("RewardCard0",true,false)
				_check(reward != null,"战后奖励展示真实可选择卡面")
				if reward != null: reward.chosen.emit(0)
			"recruit":
				var id: String = recruit_order.pop_front() if not recruit_order.is_empty() else "0205101"
				var name: String = str(main.run.get_character(id).get("name", ""))
				var recruit_buttons := _buttons(main.page, "预览招募补给")
				var selected = null
				for button in recruit_buttons:
					if _contains_label(button.get_parent(), name):
						selected = button
				_check(selected != null, "招募目标有可用邀请按钮")
				if selected != null:
					selected.pressed.emit()
			"trial":
				_press(str(main.run.options[0].title))
			"rest":
				if str(main.run.options[0].id).begins_with("upgrade:"):
					_press("升级这张牌")
					upgraded_once = true
				elif not upgraded_once and main.run.hp > main.run.max_hp * .75:
					_press("打磨这段旋律")
				else:
					_press("稍作休息")
			"event":
				_choose_event()
			_:
				_check(false, "未识别页面：" + str(main.run.screen))
				break
		await _frames()
	var ending_screen := str(main.run.screen)
	if main.modal_open and not main.run.pending_acquisition.is_empty():
		await _resolve_modal()
	_check(safety < 2400, "UI流程在有限操作内结束")
	_check(str(main.run.screen) in ["victory","defeat"], "真实UI旅程到达明确的结算页面")
	if require_victory:
		_check(str(main.run.screen)=="victory", "胜利验收流程完成三个位面")
	if str(main.run.screen) == "victory":
		_check(main.run.party.size() == 3 and int(main.run.stage) == 3, "队伍从一人扩充到三人")
	_check(not main.modal_open, "结算页没有遗留模态窗口")
	await _capture("journey_victory_1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await _frames()
	await _capture("journey_victory_1920")
	main._show_help()
	await _capture("journey_help_1920")
	main._close_modal()
	DisplayServer.window_set_size(Vector2i(960, 720))
	await _frames()
	await _capture("journey_victory_narrow")
	main._show_deck()
	await _capture("journey_deck_narrow")
	main._close_modal()
	_press("回到标题")
	await _frames()
	_check(str(main.run.screen) == "title", "结算页面按钮正确返回标题")
	var report := {"assertions":assertions,"failures":failures,"screens":visited.keys(),"card_actions":actions,"safety_steps":safety,"ending_screen":ending_screen,"final_screen":str(main.run.screen),"party":main.run.party,"hp":main.run.hp,"seed":main.run.seed_value,"upgraded_once":upgraded_once,"record_used":tested_record,"soak_seconds":soak_seconds,"soak_label":soak_label,"starter":starter_id,"observed_cats":observed_cats,"observed_counters":observed_counters,"dual_character_choices":dual_choices}
	await create_timer(1).timeout
	_sample_resources("before_release", true)
	main.queue_free()
	await process_frame
	await process_frame
	var after_release := _monitor_snapshot("after_release")
	report["resources"] = {"samples":resource_samples,"after_release":after_release,"settled_effect_counts":settled_effects,"elapsed_seconds":float(Time.get_ticks_msec() - started_ms) / 1000.0}
	var report_name := "journey_report.json" if soak_label.is_empty() else "journey_soak_%s_report.json" % soak_label
	var file := FileAccess.open("res://builds/ui_checks/" + report_name, FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	var summary := report.duplicate()
	summary["resources"] = {"samples":resource_samples.size(),"after_release":after_release,"max_settled_effects":settled_effects.max() if not settled_effects.is_empty() else 0,"elapsed_seconds":report.resources.elapsed_seconds}
	print("UI_JOURNEY ", JSON.stringify(summary))
	quit(0 if failures.is_empty() else 1)

func _choose_event() -> void:
	var chosen: Dictionary = {}
	var best := -100000.0
	for option in main.run.options:
		if bool(option.get("disabled",false)): continue
		var value := 20.0
		match str(option.get("action","")):
			"heal": value = 50 if main.run.hp < main.run.max_hp-5 else 10
			"max_hp": value = 18
			"role_card", "dual_card": value = 40
			"random_record": value = 30
			"borrow_role": value = 25
			"upgrade_role": value = 35 if main.run.hp > main.run.max_hp*.6 else 5
			"remove_neutral": value = 30 if main.run.hp > main.run.max_hp*.65 else 5
			"leave": value = 0
			"combat", "combat_roll", "alley_roll": value = -5
		if str(option.get("id","")) == "event_back": value = -100
		if str(option.get("id","")) == "event_leave": value = 50
		if value > best:
			best = value
			chosen = option
	_check(not chosen.is_empty(),"事件存在满足条件的真实选项")
	if chosen.is_empty(): return
	var title := str(chosen.get("title","选择"))
	if str(chosen.get("card_id","")) != "":
		title = "升级这张牌" if title.begins_with("升级") else ("移除这张牌" if title.begins_with("移除") else "选择这张牌")
	_press(title)

func _resolve_modal() -> void:
	var receipt: Button = main.overlay.find_child("AcquisitionContinue",true,false)
	var preview: Button = main.overlay.find_child("ConfirmCharacter",true,false)
	if receipt != null:
		_check(not main.run.pending_acquisition.is_empty(),"获得确认对应真实已领取清单")
		receipt.pressed.emit()
	elif preview != null:
		preview.pressed.emit()
	elif main.run.model != null and not main.run.model.pending_choice.is_empty():
		var request: Dictionary = main.run.model.pending_choice
		var amount := maxi(int(request.get("min", 1)), mini(1, int(request.get("max", 1))))
		var selects := _buttons(main.overlay, "选择")
		for i in range(mini(amount, selects.size())):
			selects[i].button_pressed = true
		var confirm = _prefix(main.overlay, "确认选择")
		_check(confirm != null and not confirm.disabled, "选牌确认按钮可用")
		if confirm != null and not confirm.disabled:
			confirm.pressed.emit()
	elif not _buttons(main.overlay, "播放").is_empty():
		_press("播放", true)
	else:
		var chosen = null
		for id in main.run.party:
			var name: String = str(main.run.get_character(str(id)).get("name", ""))
			var options := _buttons(main.overlay, name)
			if not options.is_empty():
				chosen = options[0]
				break
		_check(chosen != null, "双色牌可选择出牌角色")
		if chosen != null:
			dual_choices += 1
			chosen.pressed.emit()
	await _frames()

func _score(card: Dictionary, model, index: int, target: int) -> float:
	var score: float = float(model.damage_preview(index, target)) * 1.5
	var threat := 0.0
	for enemy in model.enemies:
		if int(enemy.hp) <= 0:
			continue
		var intent: Dictionary = enemy.get("intent", {})
		if str(intent.get("op", "")) in ["attack", "mimic"]:
			threat += float(intent.get("display_amount", intent.get("amount", 0))) * float(intent.get("hits", 1))
	for op in card.get("operations", []):
		var amount := float(op.get("amount", 0))
		match str(op.get("op", "")):
			"block": score += minf(amount, maxf(0, threat - model.block)) * 1.7
			"heal": score += minf(amount, model.max_hp - model.hp) * 2
			"draw": score += amount * (4 if model.energy > 0 else 1)
			"energy": score += amount * 9
			"exposed": score += amount * 4
			"power": score += 4
			"counter": score += amount * 3
			"amp", "flat", "strength": score += 4
	return score / maxf(.6, float(card.get("cost", 1)))

func _press(text: String, in_modal: bool = false) -> void:
	var options := _buttons(main.overlay if in_modal else main.page, text)
	_check(not options.is_empty(), "存在按钮：" + text)
	if not options.is_empty():
		options[0].pressed.emit()

func _buttons(node: Node, text: String) -> Array[Button]:
	var result: Array[Button] = []
	if node is Button and (node.text == text or node.text.ends_with("  " + text)) and not node.disabled and not node.is_queued_for_deletion():
		result.append(node)
	for child in node.get_children():
		if not child.is_queued_for_deletion():
			result.append_array(_buttons(child, text))
	return result

func _prefix(node: Node, text: String):
	if node is Button and node.text.begins_with(text) and not node.is_queued_for_deletion():
		return node
	for child in node.get_children():
		if not child.is_queued_for_deletion():
			var result = _prefix(child, text)
			if result != null:
				return result
	return null

func _contains_label(node: Node, text: String) -> bool:
	if node is Label and (node.text == text or node.text.ends_with("  " + text)):
		return true
	for child in node.get_children():
		if _contains_label(child, text):
			return true
	return false

func _frames() -> void:
	await process_frame
	await process_frame
	if soak_seconds > 0:
		await create_timer(soak_seconds).timeout
		if is_instance_valid(main):
			settled_effects.append(main.effects.get_child_count())
	if is_instance_valid(main) and str(main.run.screen) == "battle" and main.run.model != null:
		observed_cats = maxi(observed_cats, int(main.run.model.cat_count))
		observed_counters = maxi(observed_counters, int(main.run.model.counter_count))
		if capture_battles and DisplayServer.get_name() != "headless":
			var alive: int = main.run.model.enemies.filter(func(enemy):return int(enemy.hp)>0).size()
			var key := "stage%d_party%d_enemy%d" % [int(main.run.stage),main.run.party.size(),alive]
			if not captured_battles.has(key):
				captured_battles[key] = true
				await RenderingServer.frame_post_draw
				DirAccess.make_dir_recursive_absolute("res://builds/ui_checks")
				root.get_texture().get_image().save_png("res://builds/ui_checks/soak_%s_battle_%s.png" % [soak_label,key])
	_sample_resources("settled")

func _sample_resources(label: String, force: bool = false) -> void:
	if not is_instance_valid(main):
		return
	var screen := str(main.run.screen)
	if force or screen != _last_resource_screen or actions - _last_resource_actions >= 15:
		var sample := _monitor_snapshot(label)
		sample["screen"] = screen
		sample["stage"] = int(main.run.stage)
		sample["step"] = int(main.run.step)
		sample["card_actions"] = actions
		sample["effects"] = main.effects.get_child_count()
		sample["modal_open"] = main.modal_open
		resource_samples.append(sample)
		_last_resource_screen = screen
		_last_resource_actions = actions
		if soak_seconds > 0:
			print("UI_SOAK_SAMPLE ", JSON.stringify(sample))

func _monitor_snapshot(label: String) -> Dictionary:
	return {"label":label,"elapsed_seconds":float(Time.get_ticks_msec() - started_ms) / 1000.0,"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"static_memory_mb":Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,"render_objects":int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))}

func _capture(name: String) -> void:
	if DisplayServer.get_name()=="headless": return
	await _frames()
	await create_timer(.15).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://builds/ui_checks")
	var prefix := "" if soak_label.is_empty() else "soak_%s_" % soak_label
	root.get_texture().get_image().save_png("res://builds/ui_checks/" + prefix + name + ".png")
