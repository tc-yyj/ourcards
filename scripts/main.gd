extends Control

const CardView = preload("res://scripts/ui/card_view.gd")
const HandFan = preload("res://scripts/ui/hand_fan.gd")
const EnemyView = preload("res://scripts/ui/enemy_view.gd")
const StageBackground = preload("res://scripts/ui/stage_background.gd")
const UIAudio = preload("res://scripts/ui/ui_audio.gd")
const BattleMotionDirector = preload("res://scripts/ui/battle_motion_director.gd")
const ActionProfile = preload("res://scripts/ui/battle_action_profile.gd")
const RoleEmblem = preload("res://scripts/ui/role_emblem.gd")
const RoleActor = preload("res://scripts/ui/role_actor.gd")
const BondConstellation = preload("res://scripts/ui/bond_constellation.gd")
const RouteMap = preload("res://scripts/ui/route_map.gd")
const CombatForecast = preload("res://scripts/ui/combat_forecast.gd")
const StatusRow = preload("res://scripts/ui/status_row.gd")
const RunScript = preload("res://scripts/run/run_controller.gd")
const ArtAssets = preload("res://scripts/ui/art_assets.gd")
const FlowWidgets = preload("res://scripts/ui/flow_widgets.gd")
const RecordDisc = preload("res://scripts/ui/record_disc.gd")
const BattlePresenter = preload("res://scripts/presentation/battle_presenter.gd")
const RewardChoicePanel = preload("res://scripts/ui/reward_choice_panel.gd")
const NightBattlePanel = preload("res://scripts/ui/night_battle_panel.gd")
const CatChoicePanel = preload("res://scripts/ui/cat_choice_panel.gd")

var run: RefCounted
var background: Control
var page: Control
var overlay: Control
var effects: Control
var audio: Node
var motion_director
var _hand_reflow_poses: Dictionary = {}
var _hand_reflow_start := 0.0
var selected_target := 0
var render_queued := false
var hand_scroll := 0
var recruit_review_scroll := 0
var last_screen := ""
var ui_role_selection := "0203101"
var ui_roster_query := ""
var ui_roster_school := "全部学校"
var ui_inventory_tab := 0
var toast_label: Label
var modal_open := false
var modal_kind := ""
var acquisition_expanded := false
var acquisition_signature := ""
var observed_bonds := 0
var flashing_bonds: Array = []
var bond_flash_until := 0
var combat_forecast := CombatForecast.new()
var _audio_model_id:=0
var _audio_model_ref: RefCounted
var _audio_model_callback: Callable
var _audio_epoch:=-1
var _audio_seq:=0
var _audio_consumed_count:=0
var _audio_baselines:=0
var _audio_gaps:=0
var _audio_battle_node_id:=""
var _audio_battle_seed:=0
var _audio_reward_ready:=false
var _audio_reward_seen: Dictionary={}
var _audio_reward_last_receipt:=""
var _audio_reward_last_screen:=""
var _audio_recent_events: Array=[]
var _presentation_sound_generation := 0

func _process(_delta: float) -> void:
	_consume_presentation_audio()

func _disconnect_audio_model() -> void:
	if _audio_model_ref!=null and _audio_model_callback.is_valid() and _audio_model_ref.changed.is_connected(_audio_model_callback):_audio_model_ref.changed.disconnect(_audio_model_callback)
	_audio_model_ref=null
	_audio_model_callback=Callable()

func _exit_tree() -> void:
	_disconnect_audio_model()
	if is_instance_valid(motion_director): motion_director.reset()

func _baseline_presentation_audio(candidate: RefCounted=null) -> void:
	if run==null:return
	var model=candidate if candidate!=null else run.model
	if model==null:return
	if not model.get("presentation_events") is Array:return
	if _audio_model_ref!=model:
		_disconnect_audio_model()
		_audio_model_ref=model
		_audio_model_callback=_on_presentation_model_changed.bind(model)
		model.changed.connect(_audio_model_callback)
	_audio_model_id=model.get_instance_id()
	_audio_epoch=int(model.presentation_epoch);_audio_seq=int(model.presentation_seq)
	_audio_battle_node_id=str(run.current_node.get("id",""));_audio_battle_seed=int(run.seed_value)
	_audio_baselines+=1
	_presentation_sound_generation+=1
	if is_instance_valid(motion_director): motion_director.baseline(model)
	_hand_reflow_poses.clear()
	if is_instance_valid(effects):
		for effect in effects.get_children():
			if effect.is_in_group("basic_battle_motion"): effect.queue_free()
	flashing_bonds.clear();bond_flash_until=0
	if audio!=null:audio.cancel_pending()
	if model.presentation_events.is_empty():_baseline_reward_audio()

func _consume_presentation_audio() -> void:
	if run==null or run.model==null or audio==null:return
	_consume_model_presentation_audio(run.model)

func _on_presentation_model_changed(model: RefCounted) -> void:
	if model!=_audio_model_ref:return
	_consume_model_presentation_audio(model)

func _consume_model_presentation_audio(model: RefCounted) -> void:
	if audio==null or run==null:return
	if not model.get("presentation_events") is Array:return
	if model.get_instance_id()!=_audio_model_id or int(model.presentation_epoch)!=_audio_epoch or int(model.presentation_seq)<_audio_seq:
		_baseline_presentation_audio(model)
		return
	var fresh: Array=model.presentation_events.filter(func(event):return int(event.get("epoch",-1))==_audio_epoch and int(event.get("seq",0))>_audio_seq)
	if fresh.is_empty():return
	if is_instance_valid(motion_director): motion_director.ingest(model,fresh)
	if int(fresh[0].seq)>_audio_seq+1:_audio_gaps+=int(fresh[0].seq)-_audio_seq-1
	var with_action:=fresh.any(func(event):return str(event.get("kind","")) in ["card_play","turn_end"])
	var offset:=0
	for event in fresh:
		var seq:=int(event.seq)
		if seq<=_audio_seq:continue
		_audio_seq=seq;_audio_consumed_count+=1
		_audio_recent_events.append(event.duplicate(true))
		if _audio_recent_events.size()>256:_audio_recent_events.pop_front()
		var kind:=str(event.get("kind",""))
		var context: Dictionary=event.duplicate(true)
		context["presentation"]=true;context["model_id"]=_audio_model_id
		context["delay_ms"]=mini(245,220+offset*2) if with_action and kind not in ["card_play","turn_end"] else 0
		if is_instance_valid(motion_director) and kind not in ["card_play","turn_end"]:
			context["delay_ms"]=roundi(motion_director.presentation_delay(seq)*1000.0)
		offset+=1
		match kind:
			"card_play":_presentation_sound("card_play",context)
			"turn_end":_presentation_sound("turn_end",context)
			"draw":
				if int(event.get("amount",0))>0:_presentation_sound("card_draw",context)
			"enemy_hit","player_hit":
				if int(event.get("absorbed",0))>0:_presentation_sound("block_absorb",context)
				if int(event.get("hp_loss",0))>0:_presentation_sound("attack_hit" if kind=="enemy_hit" else "player_hurt",context)
			"block_gain","heal","energy_gain":
				if int(event.get("amount",0))>0:_presentation_sound(kind,context)
			"bond":
				_presentation_sound("bond_link",context)
				var bond: Dictionary=run.get_bond(str(event.get("bond_id","")))
				var name:=str(bond.get("name",event.get("bond_id","")))
				if not name.is_empty() and not flashing_bonds.has(name):flashing_bonds.append(name)
				bond_flash_until=Time.get_ticks_msec()+1500
			"battle_win":
				if str(run.screen) in ["reward","victory"]:_audio_reward_seen[_reward_page_audio_key()]=true
				var receipt:=_reward_receipt_signature()
				if not receipt.is_empty():_audio_reward_seen["receipt:%d:%s"%[int(run.seed_value),receipt]]=true
				_request_reward_audio(_battle_reward_audio_key(),context)

func _presentation_sound(cue: String, context: Dictionary) -> void:
	var delay := maxf(0,float(context.get("delay_ms",0))*.001)
	var payload := context.duplicate(true)
	payload["delay_ms"]=0
	if delay<=.001:
		audio.play(cue,payload)
		return
	var generation := _presentation_sound_generation
	# Request each cue at the visual contact point so the audio voice debounce
	# works between real hits rather than suppressing a whole synchronous batch.
	get_tree().create_timer(delay).timeout.connect(func():
		if not is_inside_tree() or generation!=_presentation_sound_generation or not is_instance_valid(audio): return
		if run==null or run.model==null or run.model.get_instance_id()!=int(payload.get("model_id",0)): return
		if str(run.screen) not in ["battle","reward","victory","defeat"]: return
		audio.play(cue,payload)
	)

func _battle_reward_audio_key() -> String:
	return "battle:%d:%d"%[_audio_model_id,_audio_epoch]

func _reward_receipt_signature() -> String:
	return "" if run==null or run.pending_acquisition.is_empty() else JSON.stringify(run.pending_acquisition).sha256_text()

func _baseline_reward_audio() -> void:
	_audio_reward_ready=true
	_audio_reward_last_receipt=_reward_receipt_signature()
	_audio_reward_last_screen=str(run.screen)
	if not _audio_reward_last_receipt.is_empty():_audio_reward_seen["receipt:%d:%s"%[int(run.seed_value),_audio_reward_last_receipt]]=true
	if run.model!=null and str(run.model.result)=="win":_audio_reward_seen[_battle_reward_audio_key()]=true
	if str(run.screen) in ["reward","victory"]:_audio_reward_seen[_reward_page_audio_key()]=true

func _reward_page_audio_key() -> String:
	return "reward_page:%d:%s:%s"%[int(run.seed_value),str(run.current_node.get("id","")),JSON.stringify(run.options).sha256_text()]

func _request_reward_audio(key: String,context: Dictionary={}) -> void:
	if _audio_reward_seen.has(key):return
	_audio_reward_seen[key]=true
	if _audio_reward_seen.size()>512:_audio_reward_seen.erase(_audio_reward_seen.keys()[0])
	var details:=context.duplicate(true);details["reward_key"]=key
	audio.play("reward",details)

func _sync_reward_audio() -> void:
	if not _audio_reward_ready:_baseline_reward_audio();return
	var screen:=str(run.screen)
	var battle_reward: bool=_audio_model_ref!=null and str(_audio_model_ref.result)=="win" and int(run.seed_value)==_audio_battle_seed and (str(run.current_node.get("id",""))==_audio_battle_node_id or screen=="victory" or _audio_reward_last_screen=="reward")
	if screen in ["reward","victory"]:
		var key:=_battle_reward_audio_key() if battle_reward else _reward_page_audio_key()
		_request_reward_audio(key)
	var signature:=_reward_receipt_signature()
	if not signature.is_empty() and signature!=_audio_reward_last_receipt:
		var key:="receipt:%d:%s"%[int(run.seed_value),signature]
		if battle_reward and (screen in ["reward","victory"] or _audio_reward_last_screen=="reward"):
			_audio_reward_seen[key]=true
			_request_reward_audio(_battle_reward_audio_key())
		else:_request_reward_audio(key)
	_audio_reward_last_receipt=signature;_audio_reward_last_screen=screen

func _audio_cursor_snapshot() -> Dictionary:
	return {"model_id":_audio_model_id,"epoch":_audio_epoch,"seq":_audio_seq,"consumed":_audio_consumed_count,"baselines":_audio_baselines,"gaps":_audio_gaps,"reward_seen":_audio_reward_seen.duplicate(),"recent_events":_audio_recent_events.duplicate(true)}

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--smoke"):
		_package_smoke()
		return
	for child in get_children():
		child.queue_free()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Arial"])
	var ui_theme := UISkin.theme()
	ui_theme.default_font = font
	ui_theme.default_font_size = 24
	theme = ui_theme
	background = StageBackground.new()
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page = Control.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effects = Control.new()
	effects.theme = ui_theme
	var effects_layer := CanvasLayer.new()
	effects_layer.name = "BattleEffectsLayer"
	effects_layer.layer = 10
	add_child(effects_layer)
	effects_layer.add_child(effects)
	effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay = Control.new()
	overlay.theme = ui_theme
	var modal_layer := CanvasLayer.new()
	modal_layer.name = "ModalLayer"
	modal_layer.layer = 20
	add_child(modal_layer)
	modal_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	audio = UIAudio.new()
	add_child(audio)
	run = RunScript.new()
	run.changed.connect(_queue_render)
	motion_director = BattleMotionDirector.new()
	motion_director.name = "BattleMotionDirector"
	add_child(motion_director)
	motion_director.setup(self,effects)
	if OS.get_cmdline_user_args().has("--art-review"):
		_open_art_review()
	_render()

func _open_art_review() -> void:
	# This opt-in fixture is launched only by the separate visual-review shortcut.
	run.persistence_enabled = false
	run.start_new("0202101",290054)
	run.acknowledge_acquisition()
	for node in run.get_map_nodes():
		if bool(node.get("available",false)) and str(node.get("kind",node.get("type",""))) in ["battle","combat"]:
			run.choose_node(str(node.id))
			break
	if run.model == null: return
	run.party = ["0202101","0203101","0201101"]
	run.records = ["0701101","0705101"]
	run.model.setup(run.content,run.party,run.deck,72,90,1,run.relics,run.records,290054,[],["0501101","0502101","0501102"],1)
	run.model.hand = []
	var card_ids := ["0101101","0103201","0102101","0103101","0100201"]
	for index in range(card_ids.size()):
		run.model.hand.append({"uid":290000+index,"id":card_ids[index],"upgraded":false,"temporary":false})
	run.model.block = 8
	run.model.strength = {"0202101":2,"0203101":0,"0201101":1}
	for enemy in run.model.enemies: run.model._set_intent(enemy)
	DisplayServer.window_set_title("Our Cards · UI打磨预览 · 独立测试战斗")

func _package_smoke() -> void:
	var probe = RunScript.new()
	probe.persistence_enabled = false
	var cards_count: int = probe.content.get("cards", []).size()
	var chars_count: int = probe.content.get("characters", []).size()
	probe.start_new("0202101", 20261018)
	var nodes: Array = probe.get_map_nodes()
	for node in nodes:
		if bool(node.get("available",false)) and str(node.get("kind",node.get("type",""))) in ["battle","combat"]:
			probe.choose_node(str(node.get("id","")))
			break
	var hand_count: int = probe.model.hand.size() if probe.model != null else 0
	var expected_cards: int = probe.content.get("cards", []).filter(func(entry): return not entry.has("introduced_profile") or str(entry.introduced_profile) == probe.content_rules_profile).size()
	var indexed_cards: int = probe.model.card_defs.size() if probe.model != null else 0
	var passed: bool = expected_cards > 0 and indexed_cards == expected_cards and chars_count == 5 and str(probe.screen) == "battle" and hand_count > 0
	print("PACKAGE_SMOKE ", JSON.stringify({"cards":cards_count,"characters":chars_count,"screen":str(probe.screen),"hand":hand_count,"status":"ok" if passed else "failed"}))
	get_tree().quit(0 if passed else 1)

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if run == null:
		return
	if event.keycode == KEY_ESCAPE:
		if modal_open:
			_dismiss_modal()
		else:
			_show_settings()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_SPACE and str(run.screen) == "battle" and not modal_open:
		_end_turn()
		get_viewport().set_input_as_handled()
		return
	if str(run.screen) == "battle" and not modal_open and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		_play_card(int(event.keycode) - KEY_1)
		get_viewport().set_input_as_handled()

func _queue_render() -> void:
	_consume_presentation_audio()
	if not render_queued:
		render_queued = true
		call_deferred("_render")

func _render() -> void:
	render_queued = false
	_consume_presentation_audio()
	_sync_reward_audio()
	for child in page.get_children():
		child.queue_free()
	if last_screen != str(run.screen):
		hand_scroll = 0
		recruit_review_scroll = 0
		_close_modal()
		var finishing_battle := last_screen == "battle" and str(run.screen) in ["reward","victory","defeat"]
		if not finishing_battle:
			_presentation_sound_generation+=1
			_hand_reflow_poses.clear()
		if not str(run.screen) in ["battle","reward","victory","defeat"] and is_instance_valid(motion_director): motion_director.reset()
		for effect in effects.get_children():
			if not (finishing_battle and effect.is_in_group("basic_battle_motion")): effect.queue_free()
	last_screen = str(run.screen)
	background.battle = str(run.screen) in ["battle","reward"]
	var margin := MarginContainer.new()
	page.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var is_battle := str(run.screen) == "battle"
	margin.add_theme_constant_override("margin_left", 32 if is_battle else 42)
	margin.add_theme_constant_override("margin_right", 32 if is_battle else 42)
	margin.add_theme_constant_override("margin_top", 16 if is_battle else 24)
	margin.add_theme_constant_override("margin_bottom", 10 if is_battle else 22)
	var layout := UISkin.vbox(8 if is_battle else 18)
	margin.add_child(layout)
	_header(layout)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	layout.add_child(body)
	match str(run.screen):
		"title": _title(body)
		"choose": _choose(body)
		"map": _map(body)
		"battle": _battle(body)
		"reward": _reward_cards(body)
		"recruit": _recruit(body)
		"recruit_review": _recruit_review(body)
		"rest": _options(body, "幕间休整", "整理状态，让下一次出场更从容", "rest")
		"event": _options(body, "旅途片段", "每一次选择，都会成为共同的回忆", "event")
		"trial": _options(body, "回忆长廊", "试借队友卡牌，体验下一段连携的可能", "trial")
		"shop": _shop(body)
		"shop_remove": _options(body, "乐器店 · 精简谱面", "选择要移除的卡牌。确认后才扣金币；返回商店不会收费。", "shop_remove")
		"chest": _options(body, "演出器材箱", "开启器材箱，领取一件能影响后续构筑的遗物。", "chest")
		"ensemble": _options(body, "合奏排练", run.ensemble_description(), "ensemble")
		"ensemble_upgrade": _options(body, "合奏排练 · 打磨谱面", "选择一张卡牌升级；也可返回排练重新选择。", "ensemble_upgrade")
		"victory": _ending(body, true)
		"defeat": _ending(body, false)
		_: _options(body, "旅途继续", str(run.get("message")), "event")
	if str(run.screen) == "battle" and run.model != null and not run.model.pending_choice.is_empty():
		if not modal_open or modal_kind == "pending_choice":
			_show_pending_choice()
	elif str(run.screen) != "title" and not run.pending_acquisition.is_empty():
		if not modal_open or modal_kind == "acquisition":
			_show_acquisition()
	if str(run.screen) == "battle" and is_instance_valid(motion_director): motion_director.bind_stage.call_deferred()

func _header(layout: VBoxContainer) -> void:
	if str(run.screen) == "title":
		var row := UISkin.hbox(16)
		layout.add_child(row)
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
		var settings := UISkin.button("设置  ⚙",Color("9aacc3"),44)
		settings.pressed.connect(_show_settings)
		row.add_child(settings)
		return
	_run_header(layout)

func _run_header(layout: VBoxContainer) -> void:
	if str(run.screen) == "battle" and run.model != null:
		_stage_hud(layout)
		return
	var hud := UISkin.vbox(8)
	hud.name = "RunHUD"
	layout.add_child(hud)
	var panel := UISkin.panel(Color(.97,.985,1,.95),Color("c5d4e4"),12)
	hud.add_child(panel)
	var row := UISkin.hbox(17)
	panel.add_child(row)
	row.add_child(UISkin.label("♪", 37, UISkin.BLUE))
	var version := UISkin.label(_rules_version_text(),17,Color("8b7ca1"))
	version.name = "HUDRulesVersion"
	version.tooltip_text = "卡牌内容与旅程机制分别随存档保留；旧存档继续原规则。地图长度另按存档保存。"
	version.visible = false
	row.add_child(version)
	var battle := str(run.screen)=="battle" and run.model!=null
	var hp := int(run.model.hp) if battle else int(run.hp)
	var hp_label := UISkin.label("♥ %d / %d" % [hp,int(run.max_hp)],24,Color("bd6484"))
	hp_label.name = "HUDHealth"
	row.add_child(hp_label)
	var gold_label := UISkin.label("◉ %d" % int(run.get("gold") if run.get("gold")!=null else 0),23,Color("99742e"))
	gold_label.name = "HUDGold"
	gold_label.tooltip_text = "金币用于乐器店购买卡牌、遗物、唱片或精简谱面。"
	row.add_child(gold_label)
	var record_ids: Array = run.model.records if battle else run.records
	for index in range(3):
		var occupied := index < record_ids.size()
		var slot := RecordDisc.new()
		slot.configure([UISkin.PINK, UISkin.BLUE, Color("a68bcd")][index], occupied)
		slot.name = "RecordSlot%d" % index
		slot.custom_minimum_size.x = 46
		slot.add_theme_font_size_override("font_size",24)
		if occupied:
			var record: Dictionary = run.get_record(str(record_ids[index]))
			slot.tooltip_text = "唱片《%s》\n%s\n%s" % [str(record.get("name","")),str(record.get("description",record.get("source_description",""))),"点击播放 · 0能量 · 每回合限1张" if battle else "随身唱片 · 进入战斗后可播放"]
			slot.disabled = battle and int(run.model.records_played)>=1
			slot.pressed.connect(_confirm_record.bind(index) if battle else _show_inventory)
		else:
			slot.disabled = true
			slot.tooltip_text = "空唱片槽 · 最多携带3张"
		row.add_child(slot)
	var progress := maxi(0,int(run.global_node_index())-(0 if battle else 1))
	if str(run.screen) == "victory": progress = int(run.total_node_count())
	var progress_label := UISkin.label("第%d位面  ·  路程 %d" % [int(run.stage),progress],22,UISkin.MUTED)
	progress_label.name = "HUDProgress"
	if str(run.screen) == "victory": progress_label.text += " / %d · 已完成" % int(run.total_node_count())
	if battle: progress_label.text += "  ·  回合%d" % int(run.model.turn)
	progress_label.tooltip_text = "路程按推进的战斗、事件、休整等节点累计；补给点不增加路程。"
	row.add_child(progress_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var map_button := UISkin.button("⌁ 地图",UISkin.BLUE,42)
	map_button.name = "HUDMap"
	map_button.tooltip_text = "查看当前位面的完整路线"
	map_button.pressed.connect(_show_route_overview)
	_flatten_hud_action(map_button)
	row.add_child(map_button)
	var deck := UISkin.button("▱ %d" % run.deck.size(),UISkin.BLUE,42)
	deck.name = "HUDDeck"
	deck.tooltip_text = "查看本局牌组"
	deck.pressed.connect(_show_deck)
	_flatten_hud_action(deck)
	row.add_child(deck)
	if battle:
		var log_button := UISkin.button("记录",Color("a391bd"),42)
		log_button.pressed.connect(_show_battle_log)
		_flatten_hud_action(log_button)
		row.add_child(log_button)
	var inventory := UISkin.button("物品", UISkin.BLUE, 42)
	inventory.name = "HUDInventory"
	inventory.custom_minimum_size.x = 132
	inventory.icon = ArtAssets.ink_icon("bag")
	inventory.expand_icon = true
	inventory.add_theme_constant_override("icon_max_width", 22)
	inventory.pressed.connect(_show_inventory)
	row.add_child(inventory)
	var settings := UISkin.button("⚙",Color("9aacc3"),42)
	settings.name = "HUDSettings"
	settings.tooltip_text = "设置与保存"
	settings.pressed.connect(_show_settings)
	_flatten_hud_action(settings)
	row.add_child(settings)
	_relic_strip(hud)

func _flatten_hud_action(button: Button) -> void:
	# Local to secondary top-HUD entries; inventory and primary actions keep their shells.
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if style == null: continue
		style.shadow_size = 0
		style.shadow_color = Color.TRANSPARENT
		style.set_corner_radius_all(8)
		style.set_border_width_all(2 if state == "focus" else 0)
		style.bg_color = Color("edf2f7") if state == "hover" else Color("dce6ef") if state == "pressed" else Color.TRANSPARENT
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_pressed_color", UISkin.INK)

func _stage_hud(layout: VBoxContainer) -> void:
	var model = run.model
	var hud := UISkin.vbox(5)
	hud.name = "RunHUD"
	layout.add_child(hud)
	var panel := UISkin.panel(Color(1,1,1,.96), Color("d2edf7"), 18)
	var skin := UISkin.box(Color(1,1,1,.96), Color("c9eaf6"), 18, 2)
	skin.content_margin_left = 16
	skin.content_margin_right = 16
	skin.content_margin_top = 8
	skin.content_margin_bottom = 8
	skin.shadow_color = Color(.18,.50,.64,.08)
	skin.shadow_size = 5
	panel.add_theme_stylebox_override("panel", skin)
	hud.add_child(panel)
	var row := UISkin.hbox(12)
	panel.add_child(row)
	var record_ids: Array = model.records
	for index in range(3):
		var occupied := index < record_ids.size()
		var slot := RecordDisc.new()
		slot.configure([UISkin.PINK, UISkin.BLUE, Color("a68bcd")][index], occupied)
		slot.name = "RecordSlot%d" % index
		slot.custom_minimum_size = Vector2(44,44)
		if occupied:
			var record: Dictionary = run.get_record(str(record_ids[index]))
			slot.tooltip_text = "唱片《%s》\n%s\n点击播放 · 0能量 · 每回合限1张" % [str(record.get("name","")),str(record.get("description",record.get("source_description","")))]
			slot.disabled = int(model.records_played) >= 1
			slot.pressed.connect(_confirm_record.bind(index))
		else:
			slot.disabled = true
			slot.tooltip_text = "空唱片槽 · 最多携带3张"
		row.add_child(slot)
	var health := UISkin.vbox(3)
	health.name = "SharedTeamHealth"
	health.custom_minimum_size.x = 235
	row.add_child(health)
	var hp_row := UISkin.hbox(10)
	health.add_child(hp_row)
	var hp := UISkin.label("共享生命  %d / %d" % [int(model.hp),int(model.max_hp)],18,UISkin.INK)
	hp.name = "HUDHealth"
	hp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(hp)
	var block := UISkin.label("格挡 %d" % int(model.block),20,UISkin.BLUE.darkened(.22))
	block.name = "HUDBlock"
	block.tooltip_text = "共享格挡：先于生命承受攻击，回合规则依当前战斗结算。"
	hp_row.add_child(block)
	health.add_child(UISkin.progress(float(model.hp),float(model.max_hp),UISkin.PINK,11))
	var gold := UISkin.label("◉ %d" % int(run.gold),21,Color("b37a19"))
	gold.name = "HUDGold"
	gold.tooltip_text = "金币"
	row.add_child(gold)
	var left_space := Control.new()
	left_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left_space)
	var progress := UISkin.label("第 %d 回合" % int(model.turn),26,UISkin.INK)
	progress.name = "HUDProgress"
	progress.tooltip_text = "第%d位面 · 路程%d" % [int(run.stage),int(run.global_node_index())]
	row.add_child(progress)
	var right_space := Control.new()
	right_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right_space)
	var map_button := UISkin.icon_button("map","路线总览",44)
	map_button.name = "HUDMap"
	map_button.pressed.connect(_show_route_overview)
	_flatten_hud_action(map_button)
	row.add_child(map_button)
	var deck := UISkin.button("%d" % run.deck.size(),UISkin.BLUE,44)
	deck.name = "HUDDeck"
	deck.icon = ArtAssets.ink_icon("cards")
	deck.add_theme_constant_override("icon_max_width",22)
	deck.tooltip_text = "查看本局牌组"
	deck.pressed.connect(_show_deck)
	_flatten_hud_action(deck)
	row.add_child(deck)
	var log_button := UISkin.icon_button("music","战斗记录",44)
	log_button.pressed.connect(_show_battle_log)
	_flatten_hud_action(log_button)
	row.add_child(log_button)
	var inventory := UISkin.button("物品",UISkin.BLUE,44)
	inventory.name = "HUDInventory"
	inventory.custom_minimum_size.x = 132
	inventory.icon = ArtAssets.ink_icon("bag")
	inventory.add_theme_constant_override("icon_max_width",22)
	inventory.pressed.connect(_show_inventory)
	row.add_child(inventory)
	var settings := UISkin.icon_button("settings","设置与保存",44)
	settings.name = "HUDSettings"
	settings.pressed.connect(_show_settings)
	_flatten_hud_action(settings)
	row.add_child(settings)
	var version := UISkin.label(_rules_version_text(),14)
	version.name = "HUDRulesVersion"
	version.visible = false
	row.add_child(version)
	_relic_strip(hud)

func _battle_header(layout: VBoxContainer) -> void:
	_run_header(layout)

func _relic_strip(parent: VBoxContainer) -> void:
	var row := UISkin.hbox(10)
	row.name = "BattleInventory"
	parent.add_child(row)
	row.add_child(UISkin.label("遗物",17,UISkin.MUTED))
	var scroll := ScrollContainer.new()
	scroll.name = "RelicScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(scroll)
	var icons := UISkin.hbox(7)
	scroll.add_child(icons)
	for index in range(run.relics.size()):
		var id := str(run.relics[index])
		var relic: Dictionary = run.get_relic(id)
		var symbol: String = {"0402101":"♧","0402102":"♬"}.get(id,["✦","◇","♧","♪","★","◈"][index%6])
		var icon := UISkin.icon_button("chest", "", 36)
		icon.name = "RelicIcon_" + id
		icon.custom_minimum_size.x = 36
		icon.add_theme_font_size_override("font_size",25)
		icon.icon = ArtAssets.relic_texture(id)
		if icon.icon == null: icon.icon = ArtAssets.ink_icon("chest")
		if icon.icon != null:
			icon.text = ""
			icon.expand_icon = true
			icon.add_theme_constant_override("icon_max_width", 25)
		icon.tooltip_text = "遗物 · %s\n%s" % [str(relic.get("name","")),str(relic.get("description",relic.get("source_description","")))]
		icon.pressed.connect(_show_inventory)
		icons.add_child(icon)
	if run.relics.is_empty(): icons.add_child(UISkin.label("尚未获得",17,UISkin.MUTED))

func _show_route_overview() -> void:
	var panel := _modal("当前位面 · 路线总览",Vector2(1450,900))
	panel.add_child(UISkin.wrapped("路线中的战斗、事件与休整会推进路程；补给点负责选择角色。请完成当前节点后继续移动。",21,UISkin.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var route := RouteMap.new()
	route.configure(run.get_map_nodes(),run.get_map_edges())
	scroll.add_child(route)
	# The overview is read-only; the map page owns actual route movement.
	for button in route.buttons.values(): button.disabled = true
	var anchor: Control = route.active_control
	if not run.current_node.is_empty() and route.buttons.has(str(run.current_node.get("id",""))):
		route.current_node_id=str(run.current_node.id)
		anchor=route.buttons[str(run.current_node.id)]
	elif anchor==null and route.buttons.has(route.current_node_id):
		anchor=route.buttons[route.current_node_id]
	if anchor!=null: _scroll_to_node.call_deferred(scroll,anchor)

func _title(body: VBoxContainer) -> void:
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(stage)
	var logo := UISkin.label("OUR CARDS",108,Color("365575"))
	stage.add_child(logo)
	_set_rect(logo,Vector2(.08,.16),Vector2(.8,.32))
	var subtitle := UISkin.label("把每一次出牌，变成彼此的回应。",35,Color("7b96b2"))
	stage.add_child(subtitle)
	_set_rect(subtitle,Vector2(.085,.32),Vector2(.9,.4))
	var menu := UISkin.vbox(16)
	stage.add_child(menu)
	_set_rect(menu,Vector2(.09,.51),Vector2(.31,.91))
	var start := UISkin.button("开始新的旅程",UISkin.PINK,66)
	start.pressed.connect(_new_game)
	menu.add_child(start)
	var cont := UISkin.button("继续旅程",UISkin.BLUE,60)
	cont.disabled = not run.has_save()
	cont.pressed.connect(func():
		audio.play()
		if not run.continue_game(): _toast("存档未能读取，请开始新旅程。")
		else:_baseline_presentation_audio();_baseline_reward_audio()
	)
	menu.add_child(cont)
	var guide := UISkin.button("玩法说明",Color("9a89c9"),58)
	guide.pressed.connect(_show_help)
	menu.add_child(guide)
	var exit_button := UISkin.button("退出游戏",Color("acb8c9"),58)
	exit_button.pressed.connect(func(): get_tree().quit())
	menu.add_child(exit_button)
	var journey := UISkin.wrapped("从一个人的起步，\n到三个人的合奏。",35,Color("8fa4ba"))
	stage.add_child(journey)
	_set_rect(journey,Vector2(.56,.64),Vector2(.91,.85))
	body.add_child(UISkin.label("Our Cards 1.1  ·  三位面冒险  ·  五位角色  ·  共享牌组  ·  羁绊连携  ·  最低窗口960×540，画面保持16:9",18,UISkin.MUTED))

func _new_game() -> void:
	audio.play()
	_audio_reward_seen.clear();_audio_reward_last_receipt="";_audio_reward_ready=true
	_disconnect_audio_model();_audio_model_id=0;_audio_epoch=-1;_audio_seq=0
	run.begin_journey()

func _heading(body: VBoxContainer, title: String, subtitle: String) -> void:
	body.add_child(UISkin.label(title, 40))
	body.add_child(UISkin.wrapped(subtitle, 23, UISkin.MUTED))

func _choose(body: VBoxContainer) -> void:
	_character_library(body, false)

func _character_library(body: VBoxContainer, recruiting: bool) -> void:
	_heading(body, "下一位，想和谁同行？" if recruiting else "第一声，由谁开始？", "了解伙伴，预览她带来的谱面与补给。" if recruiting else "选择一位成员，带上她的谱面与随身物品。")
	var candidates: Array = []
	for raw in run.content.get("characters", []):
		var candidate: Dictionary = run.get_character(str(raw.get("id", "")))
		if not recruiting or not str(candidate.get("id", "")) in run.party: candidates.append(candidate)
	if candidates.is_empty():
		body.add_child(UISkin.label("当前没有可选择的成员。", 28, UISkin.MUTED))
		return
	if not candidates.any(func(c): return str(c.get("id", "")) == ui_role_selection): ui_role_selection = str(candidates[0].get("id", ""))
	var selected: Dictionary = run.get_character(ui_role_selection)
	var row := UISkin.hbox(24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var library := UISkin.panel()
	library.custom_minimum_size.x = 570
	row.add_child(library)
	var left := UISkin.vbox(16)
	library.add_child(left)
	FlowWidgets.section(left, "招募候选" if recruiting else "成员档案")
	var search := LineEdit.new()
	search.name = "RoleSearch"
	search.placeholder_text = "查找成员、学校或定位"
	search.text = ui_roster_query
	search.custom_minimum_size.y = 54
	left.add_child(search)
	var schools: Array[String] = ["全部学校"]
	for c in candidates:
		var school := _role_school(c)
		if not school in schools: schools.append(school)
	if not ui_roster_school in schools: ui_roster_school = "全部学校"
	var school_filter := OptionButton.new()
	school_filter.name = "RoleSchoolFilter"
	school_filter.custom_minimum_size.y = 48
	for school in schools: school_filter.add_item(school)
	school_filter.select(maxi(0, schools.find(ui_roster_school)))
	left.add_child(school_filter)
	var scroll := ScrollContainer.new()
	scroll.name = "RoleLibraryScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "RoleLibraryGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	var tiles: Array = []
	for c in candidates:
		var id := str(c.get("id", ""))
		var tint := Color(c.get("color", "#24b5da"))
		var tile := UISkin.button(str(c.get("name", "")) + "\n" + str(c.get("role", "")), tint, 138)
		tile.name = "RoleSelect_" + id
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size.x = 247
		tile.add_theme_font_size_override("font_size", 20)
		tile.icon = ArtAssets.portrait_texture(id)
		tile.expand_icon = true
		tile.add_theme_constant_override("icon_max_width", 78)
		tile.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if id == ui_role_selection: tile.add_theme_stylebox_override("normal", UISkin.box(tint.lightened(.90), tint, 16, 2))
		tile.pressed.connect(func(): ui_role_selection = id; _queue_render())
		grid.add_child(tile)
		tiles.append({"button":tile,"search":str(c.get("name", ""))+str(c.get("role", ""))+_role_school(c),"school":_role_school(c)})
	var count := UISkin.label("", 18, UISkin.MUTED)
	left.add_child(count)
	var apply_filter := func():
		var visible_count := 0
		for entry in tiles:
			entry.button.visible = (ui_roster_query.is_empty() or str(entry.search).contains(ui_roster_query)) and (ui_roster_school == "全部学校" or str(entry.school) == ui_roster_school)
			if entry.button.visible: visible_count += 1
		count.text = "%d 位可查看  /  共 %d 位成员" % [visible_count, candidates.size()]
	search.text_changed.connect(func(value): ui_roster_query = value; apply_filter.call())
	school_filter.item_selected.connect(func(index): ui_roster_school = schools[index]; apply_filter.call())
	apply_filter.call()
	var detail := UISkin.panel(Color.WHITE, Color(selected.get("color", "#24b5da")).lightened(.5), 24)
	detail.name = "SelectedCharacterDetail"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(detail)
	var profile := UISkin.hbox(24)
	detail.add_child(profile)
	var art: Control
	if ArtAssets.role_texture(ui_role_selection) != null:
		art = FlowWidgets.role_sprite(ui_role_selection, Vector2(360, 450))
	else:
		art = _avatar(selected, 320)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile.add_child(art)
	var info := UISkin.vbox(22)
	info.custom_minimum_size.x = 440
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile.add_child(info)
	info.add_child(FlowWidgets.eyebrow("A NEW VOICE JOINS" if recruiting else "YOUR FIRST NOTE"))
	info.add_child(UISkin.label(str(selected.get("name", "")), 49))
	info.add_child(UISkin.wrapped(_role_school(selected)+"  ·  "+str(selected.get("role", "")), 23, Color(selected.get("color", "#24b5da")).darkened(.35)))
	info.add_child(HSeparator.new())
	info.add_child(UISkin.label("成员特性", 21, UISkin.MUTED))
	info.add_child(UISkin.wrapped(_character_description(selected), 25))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(spacer)
	info.add_child(UISkin.wrapped("新成员加入后，每回合恢复能量 +1。" if recruiting else "8 张初始牌  ＋  2 件遗物  ＋  1 张唱片", 22, UISkin.MUTED))
	var preview := UISkin.button("预览招募补给" if recruiting else "预览初始牌组", UISkin.PINK, 64)
	preview.name = "PreviewSelectedCharacter"
	preview.pressed.connect(_preview_character.bind(ui_role_selection, not recruiting))
	info.add_child(preview)
	var back := UISkin.button("返回地图", UISkin.BLUE, 52)
	back.name = "CharacterLibraryBack"
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func(): run.screen = "map"; run.changed.emit())
	body.add_child(back)

func _role_school(character: Dictionary) -> String:
	if not str(character.get("school", "")).is_empty(): return str(character.school)
	return str({"0201101":"羽丘女子学园","0202101":"羽丘女子学园","0203101":"月之森女子学园","0204101":"花咲川女子学园","0205101":"花咲川女子学园"}.get(str(character.get("id", "")), "其他成员"))

func _avatar(c: Dictionary, size_value: int = 62) -> Control:
	var emblem := RoleEmblem.new()
	var data := c.duplicate()
	data["description"] = _character_description(c)
	emblem.configure(data, size_value)
	return emblem

func _character_description(c: Dictionary) -> String:
	var id := str(c.get("id", ""))
	if id == "0203101" and _ui_profile_is_v05():
		return "本回合打出素世个人牌，或触发正式队员的羁绊后，回合末全队回复%d生命，每回合至多触发1次。" % _character_turn_end_heal(run.get_character(id,_ui_content_profile()))
	if id == "0202101":
		return "每打出1张爱音角色牌，本张结算后，爱音本回合力量+1。"
	if id == "0205101":
		return "每次获得格挡，获得1次反击。每次反击默认造成3点伤害。"
	return str(c.get("description", c.get("source_description", "")))

func _character_turn_end_heal(character: Dictionary) -> int:
	var amount:=0
	for trigger in character.get("triggers",[]):
		if str(trigger.get("event",""))!="player_turn_end":continue
		for operation in trigger.get("operations",[]):
			if str(operation.get("op",""))=="heal":amount+=int(operation.get("amount",0))
	return amount

func _start_character(id: String) -> void:
	audio.play()
	selected_target = 0
	_close_modal()
	run.choose_initial_role(id)

func _preview_character(role_id: String, initial: bool) -> void:
	audio.play()
	var character: Dictionary = run.get_character(role_id)
	var entries: Array = run.preview_initial_cards(role_id) if initial else run.preview_recruit_cards(role_id)
	entries = entries.duplicate(true)
	if initial:
		for id in run.defaults.get("initial_relics", []):
			entries.append({"kind":"relic","id":str(id),"display_label":"启程自带遗物","source":"启程补给 · 初始配置"})
		for id in run.defaults.get("initial_records", []):
			entries.append({"kind":"record","id":str(id),"display_label":"启程自带唱片","source":"启程补给 · 初始配置"})
		if str(run.get("map_profile"))!="legacy7":
			var gold := int(run.defaults.get("initial_gold",70))
			entries.append({"kind":"gold","id":"gold","name":"%d金币"%gold,"description":"用于乐器店购买成长物或精简谱面。","display_label":"启程金币","source":"启程补给 · 初始配置"})
	var name_text := str(character.get("name","伙伴"))
	var panel := _modal(("启程补给预览 · " if initial else "招募补给预览 · ") + name_text, Vector2(1510,900), "preview")
	panel.name = "CharacterPreview"
	var initial_tip := "确认后获得8张初始牌、2件遗物与1张唱片"+("，以及%d金币"%int(run.defaults.get("initial_gold",70)) if str(run.get("map_profile"))!="legacy7" else "")+"。卡面中的数字是能量费用。"
	var recruit_tip := "候选为2张角色牌与1张可用双色牌；试演转正保留UID与升级。下一步可为同ID卡牌选择加入新副本，或保留现有、不新增；最后统一确认。" if _uses_recruit_review() else "新增3张角色牌与1张可用的双色牌；下方标为「试演转正」的借牌会保留原升级状态。"
	if _ui_content_profile() == "night_v1": recruit_tip = run.recruit_supply_description(role_id) + "同ID候选可加入新副本，或保留现有不新增；统一确认前可返回。"
	panel.add_child(UISkin.wrapped(initial_tip if initial else recruit_tip,22,UISkin.MUTED))
	_acquisition_grid(panel,entries)
	var actions := UISkin.hbox(18)
	panel.add_child(actions)
	var cancel := UISkin.button("返回选择",Color("9aacc3"),60)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_dismiss_modal)
	actions.add_child(cancel)
	var confirm := UISkin.button("确认启程" if initial else ("进入入队整合" if _uses_recruit_review() else "确认招募 · 每回合恢复能量 +1"),UISkin.PINK,60)
	confirm.name = "ConfirmCharacter"
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm.pressed.connect(func():
		_close_modal()
		if initial:
			_start_character(role_id)
		else:
			audio.play()
			run.recruit(role_id)
	)
	actions.add_child(confirm)

func _show_acquisition() -> void:
	if run.pending_acquisition.is_empty(): return
	var entries: Array = run.pending_acquisition.duplicate(true)
	var cards: Array = entries.filter(func(item):return str(item.get("kind","card"))=="card")
	var signature := JSON.stringify(entries)
	if signature != acquisition_signature:
		acquisition_signature = signature
		acquisition_expanded = cards.size()<=4
	var title := str(run.acquisition_title)
	if title.is_empty(): title = "本次获得"
	var only_few_cards := cards.size()==entries.size() and cards.size()<=3
	var receipt_size := Vector2(maxf(790,cards.size()*350+70),760) if only_few_cards else Vector2(1510,840)
	var panel := _modal(title,receipt_size,"acquisition")
	panel.name = "AcquisitionReceipt"
	var reused := entries.any(func(entry):return str(entry.get("disposition",""))=="reused")
	panel.add_child(UISkin.wrapped("入队整合已提交。沿用项不增加副本；请核对UID、升级和试演转正，再继续旅程。" if reused else "以下内容已领取。查看效果与获得来源，再继续旅程。",22,UISkin.MUTED))
	var scroll := ScrollContainer.new()
	scroll.name = "AcquisitionScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := UISkin.vbox(17)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for entry in entries:
		if str(entry.get("kind","card")) != "card":
			_acquisition_item_row(list,entry)
	if not cards.is_empty():
		var show_cards := UISkin.button(("收起" if acquisition_expanded else "查看")+"本次%d张卡牌的卡面" % cards.size(),UISkin.BLUE,50)
		show_cards.name = "ExpandAcquiredCards"
		list.add_child(show_cards)
		var card_section := UISkin.vbox(10)
		card_section.visible = acquisition_expanded
		list.add_child(card_section)
		_acquisition_grid(card_section,cards,false)
		show_cards.pressed.connect(func():
			acquisition_expanded = not acquisition_expanded
			card_section.visible = acquisition_expanded
			show_cards.text = ("收起" if acquisition_expanded else "查看")+"本次%d张卡牌的卡面" % cards.size()
		)
	var next := UISkin.button("已了解，继续旅程",UISkin.PINK,64)
	next.name = "AcquisitionContinue"
	next.pressed.connect(func():
		audio.play()
		_close_modal()
		run.acknowledge_acquisition()
	)
	panel.add_child(next)

func _preview_trial(role_id: String) -> void:
	if not run.has_method("preview_trial_cards"):return
	var character: Dictionary=run.get_character(role_id)
	var entries: Array=run.preview_trial_cards(role_id).duplicate(true)
	for entry in entries:entry["source"]="回忆长廊 · 确认后借用"
	var panel:=_modal("试演组合 · "+str(character.get("name","伙伴")),Vector2(1020,820),"trial_preview")
	panel.name="TrialPreview"
	panel.add_child(UISkin.wrapped("先查看两张牌如何配合。借牌不增加队伍基础能量，也不获得角色入队被动；下一位面招募同角色后，可保留这组牌与升级状态。",22,UISkin.MUTED))
	_acquisition_grid(panel,entries)
	var row:=UISkin.hbox(18)
	panel.add_child(row)
	var back:=UISkin.button("返回选择",UISkin.BLUE,58)
	back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	back.pressed.connect(_dismiss_modal)
	row.add_child(back)
	var confirm:=UISkin.button("借用这组谱面",UISkin.PINK,58)
	confirm.name="ConfirmTrial"
	confirm.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	confirm.pressed.connect(func():_close_modal();audio.play();run.resolve_node(role_id))
	row.add_child(confirm)

func _acquisition_item_row(parent: VBoxContainer, entry: Dictionary) -> void:
	var kind := str(entry.get("kind","relic"))
	var accent := Color("b99d68") if kind in ["relic","gold"] else (Color("9e88bf") if kind=="record" else UISkin.PINK)
	var item := UISkin.panel(Color(1,1,1,.86),accent.lightened(.3),12)
	item.name = "AcquiredItem_"+kind+"_"+str(entry.get("id",""))
	parent.add_child(item)
	var row := UISkin.hbox(20)
	item.add_child(row)
	var icon := UISkin.label({"relic":"◆","record":"◎","role_upgrade":"✦","gold":"◉","card_remove":"−"}.get(kind,"◇"),39,accent)
	icon.custom_minimum_size.x = 58
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(icon)
	var details := UISkin.vbox(6)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var label := str(entry.get("display_label","本次获得"))
	var title := str(entry.get("name","获得内容"))
	details.add_child(UISkin.wrapped(label+" · "+title,25,accent.darkened(.24)))
	details.add_child(UISkin.wrapped(str(entry.get("description","")),22,Color("4c6481")))
	details.add_child(UISkin.wrapped("来源："+str(entry.get("source","本次旅程")),19,UISkin.MUTED))

func _acquisition_grid(parent: VBoxContainer, entries: Array, scrollable: bool = true) -> void:
	var holder: Control = parent
	if scrollable:
		var scroll := ScrollContainer.new()
		scroll.name = "AcquisitionScroll"
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		parent.add_child(scroll)
		holder = scroll
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",18)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL if scrollable else Control.SIZE_SHRINK_CENTER
	holder.add_child(grid)
	for raw in entries:
		var entry: Dictionary = raw if raw is Dictionary else {"id":str(raw)}
		var kind := str(entry.get("kind","card"))
		var column := UISkin.vbox(10)
		column.custom_minimum_size.x = 330
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(column)
		var label_text := str(entry.get("display_label","新增卡牌" if kind=="card" else "本次获得"))
		var disposition := str(entry.get("disposition",entry.get("acquisition_kind","added")))
		var label_color := Color("a4865d") if disposition == "borrowed" else (Color("659c82") if disposition in ["retained","reused"] else UISkin.BLUE)
		var caption := UISkin.wrapped(label_text,22,label_color)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		if kind == "card":
			var card_entry: Dictionary = entry.get("entry",entry)
			var data: Dictionary = run.get_card(card_entry).duplicate(true)
			data["temporary"] = bool(card_entry.get("temporary",false))
			data["upgraded"] = bool(card_entry.get("upgraded",false))
			var card := CardView.new()
			card.name = "AcquiredCard_" + str(entry.get("id",card_entry.get("id","")))
			card.configure(data,-1,_card_color(data),true,true)
			column.add_child(card)
			if int(card_entry.get("uid",entry.get("uid",0)))>0:
				column.add_child(UISkin.wrapped("UID #%d · %s" % [int(card_entry.get("uid",entry.get("uid",0))),"已升级" if bool(card_entry.get("upgraded",false)) else "未升级"],18,UISkin.MUTED))
		else:
			var data: Dictionary = {}
			if kind == "relic": data = run.get_relic(str(entry.get("id","")))
			elif kind == "record": data = run.get_record(str(entry.get("id","")))
			elif kind == "role_upgrade": data = run.get_character(str(entry.get("id","")))
			var accent := Color("c3a770") if kind in ["relic","gold"] else (Color("a494c5") if kind == "record" else UISkin.PINK)
			var item := UISkin.panel(Color.WHITE,accent,18)
			item.name = "AcquiredItem_" + kind
			item.custom_minimum_size = Vector2(310,326)
			column.add_child(item)
			var content := UISkin.vbox(14)
			item.add_child(content)
			var icon := UISkin.label({"relic":"◆","record":"◎","role_upgrade":"✦","gold":"◉"}.get(kind,"◇"),49,accent)
			icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			content.add_child(icon)
			var item_name := str(entry.get("name",data.get("name","获得内容")))
			content.add_child(UISkin.wrapped(item_name,25))
			var description := str(entry.get("description",data.get("description",data.get("source_description",""))))
			if kind == "role_upgrade" and not entry.has("description"):
				description = "专武已升阶。角色能力及对应羁绊按升阶规则生效。"
			content.add_child(UISkin.wrapped(description,21,UISkin.MUTED))
		var source := str(entry.get("source","确认后加入本局牌组"))
		if not source.is_empty():
			column.add_child(UISkin.wrapped("来源：" + source,19,UISkin.MUTED))

func _energy_explanation(breakdown: Dictionary) -> String:
	var lines: Array[String] = ["当前剩余能量：%d" % int(breakdown.get("current",0)), "每回合开始恢复到 %d 点，不是能量上限。" % int(breakdown.get("base",0)), "本回合未使用的能量不会保留；下回合重新恢复。"]
	if not bool(breakdown.get("complete",true)):
		lines.append("此战斗来自旧存档，本回合的来源记录不完整；下回合开始正常记录。")
	if int(breakdown.get("gained",0)) > 0:
		lines.append("本回合额外获得：+%d" % int(breakdown.get("gained",0)))
		for source in breakdown.get("sources",[]):
			if source is Dictionary:
				lines.append("  %s：+%d" % [str(source.get("name","额外效果")),int(source.get("amount",0))])
	if int(breakdown.get("spent",0)) > 0:
		lines.append("本回合已消耗：%d" % int(breakdown.get("spent",0)))
	return "\n".join(lines)

func _party_summary(parent: VBoxContainer) -> void:
	for char_id in run.party:
		var c: Dictionary = run.get_character(str(char_id))
		var row := UISkin.hbox(12)
		parent.add_child(row)
		row.add_child(_avatar(c, 56))
		var v := UISkin.vbox(3)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		v.add_child(UISkin.label(str(c.get("name", "")), 24))
		v.add_child(UISkin.label(str(c.get("role", "")), 18, UISkin.MUTED))
		if str(char_id) in run.upgraded_roles:
			v.add_child(UISkin.label("专武已升阶", 17, UISkin.PINK))

func _map(body: VBoxContainer) -> void:
	_heading(body, "第 %d 位面 · 选择下一站" % int(run.stage), str(run.message) if str(run.message) != "" else "沿着连线选择成长、整备或挑战。补给点位于地图最下方。")
	var row := UISkin.hbox(24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var side := UISkin.panel(Color(1, 1, 1, .94), Color("d8e3f1"), 22)
	side.custom_minimum_size.x = 355
	row.add_child(side)
	var side_scroll := ScrollContainer.new()
	side_scroll.name = "MapPartyScroll"
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(side_scroll)
	var info := UISkin.vbox(18)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(info)
	info.add_child(UISkin.label("当前成员", 28))
	if run.party.is_empty():
		info.add_child(UISkin.wrapped("尚未选择成员。
请先前往地图最下方的启程补给点。", 23, UISkin.MUTED))
	_party_summary(info)
	info.add_child(UISkin.progress(float(run.hp), float(run.max_hp), UISkin.PINK, 20))
	info.add_child(UISkin.label("共享生命 %d / %d" % [int(run.hp), int(run.max_hp)], 23, Color("b65c7f")))
	if not run.party.is_empty():
		info.add_child(UISkin.label("每回合恢复能量  %d" % (run.party.size() + 1), 23, UISkin.BLUE))
	if run.has_method("get_boss_preview"):
		var boss: Dictionary = run.get_boss_preview()
		info.add_child(UISkin.label("本幕首领预告",23,Color("a05c7d")))
		info.add_child(UISkin.wrapped(str(boss.get("name","未知首领")),24,Color("a05c7d")))
		info.add_child(UISkin.wrapped(str(boss.get("description","")),18,UISkin.MUTED))
	var legacy := str(run.get("map_profile")) == "legacy7"
	var flow_tip := "从最下方的补给点出发。\n战斗奖励金币与选牌，精英提供遗物。\n" + ("回忆长廊试演，招募对应角色保留借牌。" if int(run.stage)<3 else ("本幕长廊借牌在通关时归还。" if legacy else "合奏排练强化正式队伍，不再借牌。"))
	if not legacy: flow_tip += "\n器材箱提供遗物；乐器店可购买或删牌。\n幕末休整选择恢复或升级。"
	info.add_child(UISkin.wrapped(flow_tip, 21, UISkin.MUTED))
	var save := UISkin.button("保存并返回标题", Color("9aacc3"), 52)
	save.pressed.connect(_save_and_title)
	info.add_child(save)
	var route_panel := UISkin.panel(Color(1, 1, 1, .72), Color("dce5f1"), 24)
	route_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(route_panel)
	var route_column := UISkin.vbox(12)
	route_panel.add_child(route_column)
	var legend := UISkin.hbox(18)
	legend.alignment = BoxContainer.ALIGNMENT_END
	legend.name = "MapLegend"
	route_column.add_child(legend)
	for text in ["◇ 补给","⚔ 战斗","✦ 精英","◆ 首领","☕ 休整","? 事件","♫ 回忆","◉ 乐器店","▣ 器材箱","✧ 排练"]:
		legend.add_child(UISkin.label(text,17,Color("687b95")))
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	route_column.add_child(scroll)
	var route := RouteMap.new()
	route.configure(run.get_map_nodes(), run.get_map_edges() if run.has_method("get_map_edges") else [])
	route.node_selected.connect(_select_node)
	scroll.add_child(route)
	if route.active_control != null:
		_scroll_to_node.call_deferred(scroll, route.active_control)

func _scroll_to_node(scroll: ScrollContainer, active_row: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(scroll) and is_instance_valid(active_row):
		# Keep both the circular marker and its caption visible, with future paths above it.
		scroll.scroll_vertical = maxi(0, int(active_row.position.y - scroll.size.y * .52))

func _node_color(kind: String) -> Color:
	return {"battle":UISkin.BLUE, "combat":UISkin.BLUE, "elite":Color("bc83a4"), "boss":Color("b06c8a"), "rest":Color("7eb7a6"), "event":Color("a292c5"), "trial":Color("d4ad6b"), "memory":Color("d4ad6b")}.get(kind, UISkin.BLUE)

func _node_icon(kind: String) -> String:
	return {"battle":"◇", "combat":"◇", "elite":"✦", "boss":"◆", "rest":"☕", "event":"?", "trial":"♫", "memory":"♫"}.get(kind, "◇")

func _select_node(id: String) -> void:
	audio.play()
	selected_target = 0
	run.choose_node(id)

func _battle(body: VBoxContainer) -> void:
	var model = run.model
	if model == null:
		body.add_child(UISkin.label("正在准备演出…",30))
		return
	var alive: Array[int] = []
	for i in range(model.enemies.size()):
		if int(model.enemies[i].get("hp",0)) > 0: alive.append(i)
	if not alive.has(selected_target) and not alive.is_empty(): selected_target = alive[0]
	var arena := Control.new()
	arena.name = "Battlefield"
	arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(arena)
	var presentation_state := _battle_view_state()
	var budgets: Array = model.get_bond_resource_budgets() if model.has_method("get_bond_resource_budgets") else []
	var structured_states: Array = model.get_status_summary()
	var constellation := BondConstellation.new()
	constellation.configure(_display_content(),model.party,model.trial_owner_ids,model.upgraded_roles,flashing_bonds,bond_flash_until,budgets)
	arena.add_child(constellation)
	_set_rect(constellation,Vector2(.335,.025),Vector2(.52,.29))
	var bond_title := UISkin.label("MYGO!!!!!",14,Color("459dc2"))
	bond_title.name = "BondMapTitle"
	bond_title.tooltip_text = "羁绊 · 悬停圆点与连线查看详情"
	arena.add_child(bond_title)
	_set_rect(bond_title,Vector2(.36,.005),Vector2(.49,.03))
	_battle_rule_indicators(arena,budgets)
	var actors := Control.new()
	actors.name = "FriendlyStage"
	actors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(actors)
	_set_rect(actors,Vector2.ZERO,Vector2.ONE)
	# Five visual slots stay available without changing the three-member combat rules.
	var ally_slots: Array[Vector2] = [Vector2(.13,.222),Vector2(.255,.137),Vector2(.38,.237),Vector2(.17,.39),Vector2(.30,.405)]
	if model.party.size() == 1:
		ally_slots = [Vector2(.25,.237)]
	elif model.party.size() == 2:
		ally_slots = [Vector2(.17,.237),Vector2(.345,.152)]
	if model.party.size() > 3:
		ally_slots = [Vector2(.08,.30),Vector2(.22,.25),Vector2(.36,.31),Vector2(.15,.08),Vector2(.29,.085)]
	for index in range(model.party.size()):
		var role_id = model.party[index]
		var actor := RoleActor.new()
		var actor_data: Dictionary = run.get_character(str(role_id)).duplicate(true)
		actor_data["description"] = _character_description(actor_data)
		actor.configure(actor_data,int(model.strength.get(str(role_id),0)))
		var form: Dictionary = presentation_state.get("night", {}).get("transform", {})
		if bool(form.get("active", false)) and str(form.get("role_id", "")) == str(role_id):
			actor.configure_presentation(form)
		actors.add_child(actor)
		var at := ally_slots[mini(index,4)]
		actor.anchor_left = at.x
		actor.anchor_right = at.x
		actor.anchor_top = at.y
		actor.anchor_bottom = at.y
		actor.offset_left = -77.5 if model.party.size() > 3 else -95
		actor.offset_right = 77.5 if model.party.size() > 3 else 95
		actor.offset_bottom = 265 if model.party.size() > 3 else 305
		actor.z_index = int(at.y * 100)
		if model.party.size() > 3: actor.scale = Vector2.ONE * .74
		var role_states := structured_states.filter(func(state): return str(state.get("owner_type","")) == "role" and str(state.get("owner_id","")) == str(role_id))
		if not role_states.is_empty():
			var states := StatusRow.new()
			states.configure(role_states,4,str(actor_data.get("name","角色"))+" · 状态")
			states.name = "RoleStatusRow_" + str(role_id)
			states.position = Vector2(0,270 if model.party.size() > 3 else 310)
			states.z_index = 2
			states.details_requested.connect(_show_state_details)
			actor.add_child(states)
	var enemies := Control.new()
	enemies.name = "EnemyStage"
	enemies.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(enemies)
	_set_rect(enemies,Vector2.ZERO,Vector2.ONE)
	var enemy_slots: Array[Vector2] = [Vector2(.59,.25),Vector2(.735,.17),Vector2(.88,.28),Vector2(.66,.39),Vector2(.805,.405)]
	if model.enemies.size() == 1:
		enemy_slots = [Vector2(.75,.25)]
	elif model.enemies.size() == 2:
		enemy_slots = [Vector2(.65,.25),Vector2(.85,.17)]
	if model.enemies.size() > 3:
		enemy_slots = [Vector2(.58,.30),Vector2(.74,.25),Vector2(.90,.31),Vector2(.66,.08),Vector2(.82,.085)]
	for i in range(model.enemies.size()):
		if int(model.enemies[i].get("hp",0)) <= 0: continue
		var view := EnemyView.new()
		view.add_to_group("enemy_views")
		view.configure(model.enemies[i],i,i == selected_target,structured_states.filter(func(state): return str(state.get("owner_type","")) == "enemy" and str(state.get("owner_id","")) == str(i)),str(model.get("mechanics_profile")) == "v05" and bool(model.mechanics_options.get("action_budget",true)))
		view.state_details_requested.connect(_show_state_details)
		view.selected.connect(_set_target)
		view.card_dropped.connect(_play_card_on)
		enemies.add_child(view)
		var at := enemy_slots[mini(alive.find(i),4)]
		view.anchor_left = at.x
		view.anchor_right = at.x
		view.anchor_top = at.y
		view.anchor_bottom = at.y
		view.offset_left = -85
		view.offset_right = 85
		view.offset_bottom = 300
		view.z_index = int(at.y * 100)
		if model.enemies.size() > 3: view.scale = Vector2.ONE * .76
	var team_status := UISkin.vbox(5)
	team_status.name = "TeamStates"
	arena.add_child(team_status)
	_set_rect(team_status,Vector2(.012,.54),Vector2(.13,.625))
	var team_states := structured_states.filter(func(state): return str(state.get("owner_type","")) == "team")
	if not team_states.is_empty():
		var states := StatusRow.new()
		states.name = "TeamStatusRow"
		states.configure(team_states,5,"全队状态")
		states.details_requested.connect(_show_state_details)
		team_status.add_child(states)
	var statuses := UISkin.button("战斗状态  ›",UISkin.BLUE,32)
	statuses.add_theme_font_size_override("font_size",16)
	statuses.pressed.connect(_show_statuses)
	team_status.add_child(statuses)
	_build_battle_hand(arena)
	var energy := UISkin.panel(Color("effbff"),UISkin.BLUE,65)
	energy.name = "EnergyOrb"
	arena.add_child(energy)
	_set_rect(energy,Vector2(.025,.715),Vector2(.12,.895))
	var energy_v := UISkin.vbox(0)
	energy.add_child(energy_v)
	var breakdown: Dictionary = model.get_energy_breakdown() if model.has_method("get_energy_breakdown") else {"current":model.energy,"base":model.base_energy,"gained":0,"sources":[],"complete":false}
	var value := UISkin.label(str(int(breakdown.get("current",model.energy))),48,UISkin.BLUE.darkened(.15))
	value.name = "RemainingEnergy"
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	energy_v.add_child(value)
	var energy_label := UISkin.label("能量",18,UISkin.BLUE.darkened(.18))
	energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	energy_v.add_child(energy_label)
	var recovery := UISkin.label("每回合恢复 %d" % int(breakdown.get("base",model.base_energy)),14,UISkin.MUTED)
	recovery.name = "EnergyRecovery"
	recovery.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	energy_v.add_child(recovery)
	var gained := int(breakdown.get("gained",0))
	if gained > 0:
		var bonus := UISkin.label("额外 +%d" % gained,14,Color("b77d54"))
		bonus.name = "EnergyBonus"
		bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		energy_v.add_child(bonus)
	energy.tooltip_text = _energy_explanation(breakdown)
	energy.mouse_filter = Control.MOUSE_FILTER_STOP
	var draw_button := UISkin.button("抽牌堆  %d" % model.draw_pile.size(),UISkin.BLUE,58)
	draw_button.name = "DrawPileButton"
	draw_button.add_theme_font_size_override("font_size",19)
	draw_button.icon = ArtAssets.ink_icon("cards")
	draw_button.add_theme_constant_override("icon_max_width",24)
	draw_button.tooltip_text = "点击查看抽牌堆；展示顺序不代表抽取顺序。"
	draw_button.pressed.connect(_show_combat_piles.bind(0))
	arena.add_child(draw_button)
	_set_rect(draw_button,Vector2(.005,.92),Vector2(.13,.995))
	var discard_button := UISkin.button("弃牌堆  %d" % model.discard_pile.size(),UISkin.BLUE,58)
	discard_button.name = "DiscardPileButton"
	discard_button.add_theme_font_size_override("font_size",19)
	discard_button.icon = ArtAssets.ink_icon("cards")
	discard_button.add_theme_constant_override("icon_max_width",24)
	discard_button.pressed.connect(_show_combat_piles.bind(1))
	arena.add_child(discard_button)
	_set_rect(discard_button,Vector2(.865,.92),Vector2(.995,.995))
	var end := UISkin.primary_button("结束回合  ›",UISkin.PINK,64)
	end.name = "EndTurnButton"
	end.tooltip_text = "结束本回合 [空格]"
	end.pressed.connect(_end_turn.bind(int(model.turn)))
	arena.add_child(end)
	_set_rect(end,Vector2(.855,.79),Vector2(.995,.875))
	var exhaust := UISkin.label("消耗 %d  ·  能力 %d" % [model.exhaust_pile.size(),model.power_pile.size()],14,UISkin.MUTED)
	arena.add_child(exhaust)
	_set_rect(exhaust,Vector2(.867,.882),Vector2(.995,.912))
	var night_panel := NightBattlePanel.new()
	night_panel.configure(presentation_state)
	arena.add_child(night_panel)
	_set_rect(night_panel,Vector2(.012,.018),Vector2(.31,.17))

func _battle_rule_indicators(arena: Control, budgets: Array) -> void:
	if not budgets.is_empty():
		var list := UISkin.vbox(3)
		list.name = "BondResourceBudgets"
		arena.add_child(list)
		_set_rect(list,Vector2(.34,.295),Vector2(.52,.335))
		for budget in budgets:
			var parts: Array[String] = []
			for resource in budget.get("resources",[]):
				parts.append("%s %d/%d" % ["回能" if str(resource.get("kind","")) == "energy" else "抽牌",int(resource.get("used",0)),int(resource.get("limit",0))])
			var label := UISkin.label("  ".join(parts),14,Color("55869d"))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.tooltip_text = str(budget.get("name","羁绊")) + "\n本回合已触发次数 / 可触发次数，每回合重置。\n额度用尽后，只暂停该项资源收益；羁绊其他效果照常结算。"
			list.add_child(label)
	var pressure_rules: Array[String] = []
	var phase_labels: Array[String] = []
	var highest_pressure := 0
	for enemy in run.model.enemies:
		if int(enemy.get("hp",0)) <= 0: continue
		var intent: Dictionary = enemy.get("intent",{})
		if intent.has("phase_name"):
			var phase_text := "当前阶段：" + str(intent.phase_name)
			if not bool(intent.get("phase_active",false)):
				phase_text += " · 降至%d%%生命或以下，下个玩家回合切换" % roundi(float(intent.get("phase_threshold",.5)) * 100)
			phase_labels.append(phase_text)
		var start := int(intent.get("pressure_start",0))
		if start <= 0: continue
		highest_pressure = maxi(highest_pressure,int(intent.get("pressure",0)))
		var action_budget: bool = str(run.model.get("mechanics_profile")) == "v05" and bool(run.model.mechanics_options.get("action_budget",true))
		var text := ("第%d回合起，整次攻击预算每回合+%d · 当前+%d" if action_budget else "第%d回合起，每回合升温%d层 · 当前%d层") % [start,int(intent.get("pressure_per_turn",1)),int(intent.get("pressure",0))]
		if not text in pressure_rules: pressure_rules.append(text)
	if not pressure_rules.is_empty():
		var label := UISkin.label("演出升温  +%d  ⓘ" % highest_pressure,17,Color("bf6a84"))
		label.name = "EnemyPressureIndicator"
		label.tooltip_text = "\n".join(pressure_rules) + "\n悬停各敌人的意图查看当前伤害与升温时点。"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		arena.add_child(label)
		_set_rect(label,Vector2(.78,.015),Vector2(.99,.055))
	if not phase_labels.is_empty():
		var phase_label := UISkin.label("首领阶段  ⓘ",17,Color("9b6f91"))
		phase_label.name = "EnemyPhaseIndicator"
		phase_label.tooltip_text = "\n".join(phase_labels)
		phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		arena.add_child(phase_label)
		_set_rect(phase_label,Vector2(.78,.06),Vector2(.99,.10))

func _set_rect(control: Control, start: Vector2, finish: Vector2) -> void:
	control.anchor_left = start.x
	control.anchor_top = start.y
	control.anchor_right = finish.x
	control.anchor_bottom = finish.y
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0

func _build_battle_hand(arena: Control) -> void:
	var model = run.model
	combat_forecast.prepare(model)
	var presentation_state := _battle_view_state()
	var hand_scroller := ScrollContainer.new()
	hand_scroller.name = "HandScroll"
	hand_scroller.z_index = 60
	hand_scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	hand_scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	arena.add_child(hand_scroller)
	_set_rect(hand_scroller, Vector2(.14, .56), Vector2(.85, 1))
	var fan := HandFan.new()
	fan.name = "HandCards"
	if Time.get_ticks_msec()*.001<_hand_reflow_start+.23:
		fan.reflow_poses=_hand_reflow_poses.duplicate(true)
		fan.reflow_start=_hand_reflow_start
	fan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hand_scroller.add_child(fan)
	for i in range(model.hand.size()):
		var card: Dictionary = presentation_state.hand[i].card.duplicate(true)
		card["temporary"] = model.hand[i].get("temporary", false)
		card["upgraded"] = model.hand[i].get("upgraded", false)
		card["instance_uid"] = model.hand[i].get("uid", -1)
		var view := CardView.new()
		view.add_to_group("hand_views")
		view.configure(card, i, _card_color(card), model.can_play(i))
		if str(model.content_rules_profile) == "night_v1":
			var row: Dictionary = presentation_state.hand[i]
			if row.get("target_required",false): view.tooltip_text += "\n固定目标："+str(row.get("target_name","请先选择敌人"))+"。即时猫协同共用此目标，退场后不改选。"
			if not str(row.get("unavailable_reason","")).is_empty(): view.tooltip_text += "\n"+str(row.unavailable_reason)
		if not model.can_play(i):
			view.tooltip_text += "\n当前无法打出，请检查能量与封印状态。"
		if str(card.get("type", "")) == "attack":
			view.tooltip_text += "\n主攻击预计伤害：%d（当前目标）\n白猫与连携追加伤害另行结算。" % int(model.damage_preview(i, selected_target, ""))
			view.set_meta("base_tooltip",view.tooltip_text)
			view.hover_started.connect(_hover_card_forecast.bind(view))
		view.chosen.connect(_play_card_instance.bind(card["instance_uid"]))
		fan.add_card(view)
	hand_scroller.get_h_scroll_bar().value_changed.connect(func(value): hand_scroll = int(value))
	hand_scroller.set_deferred("scroll_horizontal", hand_scroll)
	hand_scroller.gui_input.connect(func(event):
		if modal_open: return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				hand_scroller.scroll_horizontal += 250
				hand_scroller.accept_event()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				hand_scroller.scroll_horizontal -= 250
				hand_scroller.accept_event()
	)
	fan.set_interaction_enabled(not modal_open)

func _hover_card_forecast(_card_data: Dictionary, view: Control) -> void:
	if modal_open or str(run.screen)!="battle" or run.model==null or view.is_queued_for_deletion(): return
	var extra := combat_forecast.tooltip(int(view.index),selected_target)
	var base := str(view.get_meta("base_tooltip",view.tooltip_text))
	if not extra.is_empty(): base = base.replace("\n白猫与连携追加伤害另行结算。","")
	view.tooltip_text = base + ("\n\n"+extra if not extra.is_empty() else "")

func _observe_bond_pulses() -> void:
	var count := int(run.model.stats.get("bonds", 0))
	if count > observed_bonds:
		flashing_bonds.clear()
		var needed := count - observed_bonds
		var logs: Array = run.model.log
		for i in range(logs.size()-1, -1, -1):
			var text := str(logs[i])
			if text.begins_with("连携「"):
				for bond in run.content.get("bonds", []):
					if str(bond.get("name", "")) in text:
						flashing_bonds.append(str(bond.name))
				needed -= 1
				if needed <= 0: break
		bond_flash_until = Time.get_ticks_msec() + 1500
	elif count < observed_bonds:
		flashing_bonds.clear()
		bond_flash_until = 0
	observed_bonds = count

func _show_battle_log() -> void:
	if run.model == null: return
	var panel := _modal("战斗记录", Vector2(1100, 790))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var lines := UISkin.vbox(14)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lines)
	for i in range(run.model.log.size()-1, -1, -1):
		lines.add_child(UISkin.wrapped(str(run.model.log[i]), 23, UISkin.MUTED))

func _card_color(card: Dictionary) -> Color:
	var owners: Array = card.get("owner_ids", [])
	if owners.is_empty():
		return {"attack":UISkin.PINK,"skill":UISkin.BLUE,"power":Color("a78bdd")}.get(str(card.get("type","skill")),UISkin.BLUE)
	return Color(run.get_character(str(owners[0])).get("color", "#8fa4ba"))

func _battle_view_state() -> Dictionary:
	return BattlePresenter.snapshot(run, selected_target, modal_open)

func _request_battle_action(request: Dictionary) -> Dictionary:
	if run == null or str(run.screen) != "battle" or run.model == null:
		return {"accepted":false,"reason":"当前不在战斗中。"}
	var model = run.model
	for token in ["model_id","epoch","turn","sequence"]:
		var actual: int = {"model_id":model.get_instance_id(),"epoch":int(model.presentation_epoch),"turn":int(model.turn),"sequence":int(model.presentation_seq)}[token]
		if not request.has(token) or int(request[token]) != actual:
			return {"accepted":false,"reason":"画面已更新，请重新操作。","state":_battle_view_state()}
	var action := str(request.get("action",""))
	var before_sequence := int(model.presentation_seq)
	var accepted := false
	var reason := "该操作当前不可用。"
	if modal_open and action not in ["choose_cards","cancel_choice","choose_cat"]:
		return {"accepted":false,"reason":"请先完成当前选择。","state":_battle_view_state()}
	match action:
		"select_target":
			var target := int(request.get("target",-1))
			accepted = target >= 0 and target < model.enemies.size() and int(model.enemies[target].get("hp",0)) > 0
			if accepted: _set_target(target)
		"play_card":
			var index := int(request.get("index",-1))
			var target := int(request.get("target",selected_target))
			accepted = index >= 0 and index < model.hand.size() and int(model.hand[index].get("uid",-1)) == int(request.get("uid",-2)) and bool(model.can_play(index))
			if accepted:
				var card: Dictionary = model.get_card(model.hand[index])
				accepted = not _card_targets_enemy(card) or (target >= 0 and target < model.enemies.size() and int(model.enemies[target].get("hp",0)) > 0)
			if accepted and str(model.content_rules_profile) == "night_v1" and request.has("target_uid"):
				accepted = target >= 0 and target < model.enemies.size() and int(model.enemies[target].get("enemy_uid",target+1)) == int(request.target_uid)
			if accepted: _play_card_on(index,target,request.uid)
		"end_turn":
			accepted = bool(model.player_turn) and str(model.result).is_empty() and model.pending_choice.is_empty() and not bool(model.get("_resolving"))
			if accepted: _end_turn(int(request.turn))
		"use_record":
			var index := int(request.get("index",-1))
			accepted = index >= 0 and index < model.records.size() and str(model.records[index]) == str(request.get("record_id","")) and model.records_played < 1 and model.pending_choice.is_empty()
			if accepted: _confirm_record(index)
		"choose_cards":
			if request.get("uids") is Array: accepted = bool(model.choose_cards(request.uids))
			if accepted: _close_modal()
		"cancel_choice":
			accepted = not model.pending_choice.is_empty() and bool(model.pending_choice.get("allow_cancel",true))
			if accepted:
				model.cancel_choice()
				_close_modal()
		"choose_cat":
			if model.has_method("choose_cat_slot"):
				var pending: Dictionary = model._pending_action.duplicate(true)
				var original_request: Dictionary = pending.get("action",{})
				var index: int = int(original_request.get("index",-1))
				var snapshot: Dictionary = {}
				if index >= 0 and index < model.hand.size() and int(model.hand[index].uid) == int(pending.get("uid",-1)):
					snapshot = _capture_card_motion(model,index,int(original_request.get("target",-1)),str(original_request.get("caster","")))
				var played_before: int = int(model.stats.cards_played)
				accepted = bool(model.choose_cat_slot(int(request.get("slot",-1)),str(request.get("choice_id",""))))
				if accepted and int(model.stats.cards_played) == played_before + 1:
					_complete_card_motion(snapshot,model)
			if accepted: _close_modal()
	if accepted: reason = ""
	return {"accepted":accepted,"reason":reason,"choice_required":modal_open or not model.pending_choice.is_empty(),"feedback":BattlePresenter.feedback(model,int(request.epoch),before_sequence),"state":_battle_view_state()}

func _show_cat_replacement() -> void:
	var container := _modal(str(run.model.pending_choice.get("title","选择猫咪")), Vector2(1120, 630), "pending_choice")
	var panel := CatChoicePanel.new()
	panel.configure(_battle_view_state())
	container.add_child(panel)
	panel.action_requested.connect(func(request):
		var response := _request_battle_action(request)
		if not bool(response.get("accepted", false)): panel.show_response(response)
	)
func _set_target(index: int) -> void:
	if run.model==null or index<0 or index>=run.model.enemies.size() or int(run.model.enemies[index].get("hp",0))<=0: return
	selected_target = index
	audio.play()
	_queue_render()

func _play_card(index: int) -> void:
	_play_card_on(index, selected_target)

func _play_card_instance(index: int, expected_uid: Variant) -> void:
	_play_card_on(index, selected_target, expected_uid)

func _play_card_on(index: int, target: int, expected_uid: Variant = -1) -> void:
	if str(run.screen) != "battle" or run.model == null:
		return
	if index < 0 or index >= run.model.hand.size():
		return
	if expected_uid != -1 and run.model.hand[index].get("uid", -1) != expected_uid:
		return
	if not run.model.can_play(index):
		audio.play("error")
		_toast("暂时无法出牌，请检查能量与封锁状态。")
		return
	selected_target = target
	var card: Dictionary = run.model.get_card(run.model.hand[index])
	if _card_targets_enemy(card) and (target<0 or target>=run.model.enemies.size() or int(run.model.enemies[target].get("hp",0))<=0):
		_toast("该目标已退场，请选择仍在场的敌人。")
		return
	var original_uid: Variant = run.model.hand[index].get("uid", -1)
	var owners: Array = card.get("owner_ids", [])
	if bool(card.get("dual", false)) and owners.size() > 1 and not (str(run.model.content_rules_profile) == "night_v1" and card.get("category","") == "special_combo"):
		var p := _modal("选择这张牌的出牌角色", Vector2(850, 420))
		p.add_child(UISkin.wrapped("双色牌的力量读取所选角色。角色专属牌自动读取所属角色力量。", 23, UISkin.MUTED))
		for owner in owners:
			var c: Dictionary = run.get_character(str(owner))
			var b := UISkin.button(str(c.get("name", "")), Color(c.get("color", "#8fa4ba")), 60)
			b.pressed.connect(func():
				if str(run.screen) != "battle" or run.model == null or index >= run.model.hand.size() or run.model.hand[index].get("uid", -1) != original_uid:
					return
				_close_modal()
				_execute_card(index, target, str(owner))
			)
			p.add_child(b)
	else:
		_execute_card(index, target, "")

func _capture_card_motion(model, index: int, target: int, caster: String) -> Dictionary:
	if index < 0 or index >= model.hand.size(): return {}
	var card_data: Dictionary = model.get_card(model.hand[index])
	var instance_uid := int(model.hand[index].get("uid",-1))
	var from := Vector2(size.x * .45, size.y * .8)
	var source_pose: Dictionary = {}
	var source_view = null
	var destination := Vector2(size.x * .52, size.y * .32)
	var previous_hand: Dictionary = {}
	for view in get_tree().get_nodes_in_group("hand_views"):
		if view.is_queued_for_deletion() or not view.is_inside_tree(): continue
		previous_hand[int(view.card_data.get("instance_uid",-1))]={"center":view.get_global_transform()*(view.size*.5),"rotation":view.rotation,"scale":view.scale}
		if int(view.card_data.get("instance_uid",-2))==instance_uid:
			from = view.get_global_transform() * (view.size * .5)
			source_pose={"scale":view.scale,"rotation":view.rotation}
			source_view=view
	for view in get_tree().get_nodes_in_group("enemy_views"):
		if view.index == target and not view.is_queued_for_deletion():
			if is_instance_valid(view.art_view):
				destination = view.art_view.get_global_transform() * (view.art_view.size * Vector2(.5,.45))
	if not _card_targets_enemy(card_data):
		var effect_owner := caster
		if effect_owner == "" and card_data.get("owner_ids", []).size() == 1:
			effect_owner = str(card_data.owner_ids[0])
		destination = _friendly_effect_position(effect_owner)
	var strength_before: Dictionary = model.strength.duplicate(true)
	return {"card":card_data,"from":from,"destination":destination,"source_pose":source_pose,"source_view":source_view,"previous_hand":previous_hand,"strength_before":strength_before}

func _complete_card_motion(snapshot: Dictionary, model) -> void:
	if snapshot.is_empty(): return
	var card_data: Dictionary = snapshot.card
	var previous_hand: Dictionary = snapshot.previous_hand
	var strength_before: Dictionary = snapshot.strength_before
	var from: Vector2 = snapshot.from
	var destination: Vector2 = snapshot.destination
	var source_pose: Dictionary = snapshot.source_pose
	var source_view = snapshot.source_view
	_hand_reflow_poses=previous_hand
	_hand_reflow_start=Time.get_ticks_msec()*.001
	_card_flight(card_data, from, destination,source_pose,source_view)
	for role_id in model.party:
		var gained := int(model.strength.get(role_id,0))-int(strength_before.get(role_id,0))
		if gained>0:
			_floating_number("力量 +%d" % gained, _friendly_effect_position(str(role_id)), Color(run.get_character(str(role_id)).get("color","#879bb9")).darkened(.15), 27, float(ActionProfile.for_card(card_data).impact))

func _execute_card(index: int, target: int, caster: String) -> void:
	var model = run.model
	var snapshot: Dictionary = _capture_card_motion(model,index,target,caster)
	if snapshot.is_empty(): return
	if model.play_card(index, target, caster):
		_complete_card_motion(snapshot,model)
	elif model.pending_choice.is_empty():
		audio.play("error")
		_toast("暂时无法出牌，请检查能量、封印状态与目标。")

func _card_targets_enemy(card: Dictionary) -> bool:
	if run.model != null and str(run.model.content_rules_profile) == "night_v1": return bool(run.model.card_needs_target(card))
	if str(card.get("type", "")) == "attack":
		return true
	for operation in card.get("operations", []):
		if str(operation.get("target", "")) == "enemy":
			return true
	return false

func _shared_health_position() -> Vector2:
	var health := page.find_child("SharedTeamHealth",true,false)
	if health is Control and not health.is_queued_for_deletion():
		return health.global_position+Vector2(health.size.x*.5,12)
	return Vector2(size.x*.25,size.y*.65)

func _friendly_effect_position(role_id: String = "") -> Vector2:
	var total := Vector2.ZERO
	var count := 0
	for actor in get_tree().get_nodes_in_group("role_actors"):
		if actor.is_queued_for_deletion() or not actor.is_inside_tree(): continue
		var center: Vector2 = actor.get_global_transform() * (actor.size*Vector2(.5,.42))
		if str(actor.role_id) == role_id: return center
		total += center
		count += 1
	return total/float(count) if count > 0 else _shared_health_position()

func _end_turn(expected_turn: int = -1) -> void:
	if str(run.screen) != "battle" or run.model == null:
		return
	if expected_turn >= 0 and int(run.model.turn) != expected_turn:
		return
	var model = run.model
	var turn_before := int(model.turn)
	var enemy_hp: Array[int] = []
	var enemy_positions: Dictionary = {}
	var enemy_actions: Array = []
	for enemy in model.enemies:
		enemy_hp.append(int(enemy.get("hp", 0)))
		if int(enemy.get("hp", 0)) > 0:
			enemy_actions.append({"index":enemy_hp.size()-1,"name":str(enemy.get("name","对手")),"intent":enemy.get("intent",{}).duplicate(true)})
	for view in get_tree().get_nodes_in_group("enemy_views"):
		if not view.is_queued_for_deletion():
			enemy_positions[view.index] = view.global_position + view.size * .5
	if str(model.content_rules_profile) == "night_v1": model.night_state.highlight_target = selected_target
	model.end_turn()
	_enemy_action_feedback(enemy_actions, enemy_positions)
	if str(run.screen) == "battle" and int(model.turn) > turn_before:
		_turn_banner(int(model.turn), .2 + enemy_actions.size() * .16)

func _enemy_action_feedback(actions: Array, positions: Dictionary) -> void:
	# These are visual snapshots. The deterministic model still resolves its phase synchronously.
	for i in range(actions.size()):
		var action: Dictionary = actions[i]
		var intent: Dictionary = action.intent
		var from: Vector2 = positions.get(int(action.index),Vector2(size.x*.75,size.y*.43))
		var op := str(intent.get("op",""))
		var attack := op in ["attack","mimic"]
		var tint := Color("cf628c") if attack else Color("6687b0")
		var text := str(intent.get("name","行动"))
		var amount := int(intent.get("display_amount",intent.get("amount",0)))
		if op == "block": text = "格挡 +%d" % amount
		var label := UISkin.label(text,23,tint)
		label.position = from + Vector2(-70,-76)
		label.modulate.a = 0
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_to_group("basic_battle_motion")
		effects.add_child(label)
		var tween := label.create_tween()
		tween.tween_interval(i*.16)
		tween.tween_property(label,"modulate:a",1.0,.09)
		tween.tween_property(label,"position:y",label.position.y-28,.32)
		tween.tween_property(label,"modulate:a",0.0,.15)
		tween.tween_callback(label.queue_free)

func _confirm_record(index: int) -> void:
	if run.model == null or index >= run.model.records.size():
		return
	var record: Dictionary = run.get_record(str(run.model.records[index]))
	var p := _modal("播放唱片 · " + str(record.get("name", "")), Vector2(920, 530))
	p.add_child(UISkin.wrapped(str(record.get("description", record.get("source_description", ""))), 25))
	var record_hint := "不消耗能量，每回合最多使用1张。"
	if _operations_have_target(record.get("operations", []), "enemy"):
		record_hint += "对敌效果作用于当前选中的敌人。"
	p.add_child(UISkin.wrapped(record_hint, 21, UISkin.MUTED))
	var options: OptionButton = null
	if _operations_have_target(record.get("operations", []), "chosen_character"):
		options = OptionButton.new()
		options.custom_minimum_size.y = 60
		options.add_theme_font_size_override("font_size", 23)
		for id in run.party:
			options.add_item(str(run.get_character(str(id)).get("name", "")))
		p.add_child(UISkin.label("角色强化效果的受益角色", 21, UISkin.MUTED))
		p.add_child(options)
	var use := UISkin.button("播放", Color("aa91c6"), 65)
	use.name = "PlayRecord"
	use.pressed.connect(func():
		var caster := ""
		if options != null and options.selected >= 0 and options.selected < run.party.size():
			caster = str(run.party[options.selected])
		_close_modal()
		if run.model.use_record(index, selected_target, caster):
			audio.play()
			_card_flash("唱片 · " + str(record.get("name", "")))
		elif run.model.pending_choice.is_empty():
			_toast("本回合已使用唱片，或当前不能播放。")
	)
	p.add_child(use)

func _operations_have_target(operations: Array, target: String) -> bool:
	for operation in operations:
		if str(operation.get("target", "")) == target:
			return true
		if _operations_have_target(operation.get("operations", []), target):
			return true
	return false

func _show_pending_choice() -> void:
	var request: Dictionary = run.model.pending_choice
	if str(request.get("kind", "")) == "cat_replace":
		_show_cat_replacement()
		return
	var p := _modal(str(request.get("title", "选择卡牌")), Vector2(1540, 790), "pending_choice")
	if _ui_content_profile() == "night_v1" and str(request.get("kind","")) == "retain":
		var source: Dictionary = _battle_view_state().get("pending_card",{})
		if str(source.get("card",{}).get("id","")) == "0100210" and not source.get("tooltip_lines",[]).is_empty():
			var hint := UISkin.wrapped("\n".join(source.tooltip_lines),20,UISkin.MUTED)
			hint.name = "PendingSourceCardHint"
			p.add_child(hint)
	var minimum := int(request.get("min", 1))
	var maximum := int(request.get("max", 1))
	p.add_child(UISkin.label("选择 %d 至 %d 张卡牌后确认" % [minimum, maximum], 24, UISkin.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_child(scroll)
	var row := UISkin.hbox(16)
	scroll.add_child(row)
	var selected_uids: Array = []
	var candidates: Array = request.get("candidates", [])
	var confirm := UISkin.button("确认选择  0 / %d" % maximum, UISkin.PINK, 64)
	confirm.disabled = minimum > 0
	for entry in candidates:
		var column := UISkin.vbox(10)
		row.add_child(column)
		var data: Dictionary = run.model.get_card(entry)
		var card := CardView.new()
		card.configure(data, -1, _card_color(data), true, true)
		column.add_child(card)
		var select := UISkin.button("选择", _card_color(data), 54)
		select.toggle_mode = true
		column.add_child(select)
		var uid = entry.get("uid", -1)
		select.toggled.connect(func(active):
			if active and not selected_uids.has(uid):
				if selected_uids.size() >= maximum:
					select.set_pressed_no_signal(false)
					return
				selected_uids.append(uid)
			elif not active:
				selected_uids.erase(uid)
			select.text = "✓ 已选择" if active else "选择"
			card.modulate = Color(1, .88, .95) if active else Color.WHITE
			confirm.text = "确认选择  %d / %d" % [selected_uids.size(), maximum]
			confirm.disabled = selected_uids.size() < minimum or selected_uids.size() > maximum
		)
		card.chosen.connect(func(_index): select.button_pressed = not select.button_pressed)
	var actions := UISkin.hbox(18)
	p.add_child(actions)
	actions.add_child(confirm)
	confirm.pressed.connect(func():
		_close_modal()
		run.model.choose_cards(selected_uids)
	)
	if bool(request.get("allow_cancel", true)):
		var cancel := UISkin.button("取消出牌", Color("9aacc3"), 64)
		actions.add_child(cancel)
		cancel.pressed.connect(_dismiss_modal)
	else:
		actions.add_child(UISkin.label("请完成此项选择后继续战斗。", 22, UISkin.MUTED))


func _reward_cards(body: VBoxContainer) -> void:
	_heading(body, "挑一段新的旋律", "常规卡与特殊连携共用一次选择。")
	var panel := UISkin.panel(Color.WHITE, Color("dfe9f1"), 24)
	panel.name = "RewardStage"
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var choices := RewardChoicePanel.new()
	var entries: Array = []
	for index in range(run.options.size()):
		var option: Dictionary = run.options[index]
		var data: Dictionary = run.get_card(str(option.get("card_id", ""))).duplicate(true)
		entries.append({"index":index,"option":option.duplicate(true),"card":data,"accent":_card_color(data)})
	choices.configure(entries)
	choices.chosen.connect(func(index, option_id): _resolve_option(index, option_id, "reward"))
	choices.skipped.connect(func(): audio.play(); run.skip_reward())
	panel.add_child(choices)

func _options(body: VBoxContainer, title: String, subtitle: String, kind: String) -> void:
	var page_title := title
	var page_description := str(run.message) if str(run.message) != "" else subtitle
	if kind == "event" and page_description.contains("\n"):
		var pieces := page_description.split("\n",true,1)
		page_title = pieces[0]
		page_description = pieces[1]
	elif kind == "event":
		page_title = str({"card:upgrade":"打磨这段旋律","card:remove":"精简牌组","record_choice":"选择唱片","record_replace":"为新的唱片腾出位置","targeted_role":"选择伙伴的旋律","borrow_role":"借来的谱面","encore_offer":"安可，继续还是谢幕？"}.get(str(run.event_state.get("phase","")),title))
	if kind == "event" and not run.options.any(func(option): return str(option.get("card_id",""))!=""):
		_event_story(body,page_title,page_description)
		return
	if kind in ["rest", "trial", "chest", "ensemble"] and not run.options.any(func(option): return str(option.get("card_id", "")) != ""):
		_room_choices(body, page_title, page_description, kind)
		return
	_heading(body, page_title, page_description)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = clampi(run.options.size(), 1, 4)
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 20)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for i in range(run.options.size()):
		var option: Dictionary = run.options[i]
		var choice := UISkin.panel(Color(1, 1, 1, .96), Color("d6e1ef"), 22)
		choice.custom_minimum_size = Vector2(380, 0)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(choice)
		var v := UISkin.vbox(14)
		choice.add_child(v)
		var card_id := str(option.get("card_id", ""))
		var upgrade_preview := (kind in ["rest","ensemble_upgrade"] and str(option.get("id", "")).begins_with("upgrade:")) or str(option.get("title", "")).begins_with("升级 · ")
		if card_id != "":
			var option_entry := {"id":card_id,"upgraded":bool(option.get("upgraded",false))}
			if kind=="shop_remove" and str(option.get("id","")).begins_with("remove:"):
				var removal_uid := str(option.id).trim_prefix("remove:").to_int()
				for entry in run.deck:
					if int(entry.get("uid",0))==removal_uid:option_entry=entry;break
			var data: Dictionary = run.get_card({"id":card_id,"upgraded":true}) if upgrade_preview else run.get_card(option_entry)
			data["temporary"] = bool(option.get("temporary", false))
			if upgrade_preview:
				data["preview_upgraded"] = true
			if not data.is_empty():
				var card := CardView.new()
				card.configure(data, -1, _card_color(data), true, true)
				v.add_child(card)
		else:
			v.add_child(UISkin.wrapped(str(option.get("title", "选择")), 29, UISkin.INK))
			v.add_child(UISkin.wrapped(str(option.get("description", "")), 24, UISkin.MUTED))
		var select_text := str(option.get("title", "选择")) if card_id == "" else ("升级这张牌" if upgrade_preview else ("移除这张牌" if str(option.get("title", "")).begins_with("移除") else "选择这张牌"))
		if kind=="trial":select_text="预览试演组合"
		var select := UISkin.button(select_text, UISkin.PINK, 60)
		select.name = "NodeOption_"+str(option.get("id",str(i))).replace(":","_")
		select.disabled = bool(option.get("disabled", false))
		if select.disabled:
			var reason := _option_disabled_reason(option)
			select.tooltip_text = reason
			v.add_child(UISkin.wrapped(reason, 19, Color("b07789")))
		if bool(option.get("temporary", false)):
			v.add_child(UISkin.wrapped("试演借牌 · 招募对应角色可保留" if int(run.stage)<3 else "试演借牌 · 本位面结束归还", 18, Color("b39164")))
		if kind=="trial":select.pressed.connect(_preview_trial.bind(str(option.get("id",""))))
		else:select.pressed.connect(_resolve_option.bind(i, str(option.get("id", "")), kind))
		v.add_child(select)
	var footer := UISkin.hbox(20)
	body.add_child(footer)
	if kind == "reward":
		var skip := UISkin.button("跳过选牌", Color("9aacc3"), 58)
		skip.pressed.connect(func():
			audio.play()
			run.skip_reward()
		)
		footer.add_child(skip)
	if run.options.is_empty():
		var next := UISkin.button("继续旅程", UISkin.BLUE, 65)
		next.pressed.connect(func(): run.proceed())
		footer.add_child(next)

func _event_story(body: VBoxContainer, title: String, description: String) -> void:
	_room_choices(body, title, description, "event")

func _room_choices(body: VBoxContainer, title: String, description: String, kind: String) -> void:
	_heading(body, title, description)
	var row := UISkin.hbox(26)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var scene := FlowWidgets.scene_panel("先把呼吸，调到同一个拍子。" if kind == "rest" else title, "整理一下，再一起走向下一站。")
	scene.custom_minimum_size.x = 850
	row.add_child(scene)
	var choice_panel := UISkin.panel()
	choice_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(choice_panel)
	var list := UISkin.vbox(18)
	choice_panel.add_child(list)
	FlowWidgets.section(list, "此刻，想做些什么？")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(scroll)
	var options := UISkin.vbox(18)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(options)
	for index in range(run.options.size()):
		var option: Dictionary = run.options[index]
		var button := UISkin.button(str(option.get("title", "选择")), UISkin.BLUE, 66)
		button.name = ("EventOption%d" % index) if kind == "event" else "NodeOption_"+str(option.get("id", str(index))).replace(":", "_")
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = bool(option.get("disabled", false))
		button.pressed.connect(_preview_trial.bind(str(option.get("id", ""))) if kind == "trial" else _resolve_option.bind(index, str(option.get("id", "")), kind))
		options.add_child(button)
		var detail := str(option.get("description", ""))
		if button.disabled:
			button.tooltip_text = _option_disabled_reason(option)
			detail += "\n" + button.tooltip_text
		if not detail.is_empty(): options.add_child(UISkin.wrapped(detail, 22, UISkin.MUTED))
	if run.options.is_empty():
		var next := UISkin.button("继续旅程", UISkin.PINK, 62)
		next.pressed.connect(func(): run.proceed())
		list.add_child(next)

func _option_disabled_reason(option: Dictionary) -> String:
	if bool(option.get("sold",false)): return "本件已售罄。"
	if not str(option.get("disabled_reason","")).is_empty(): return str(option.disabled_reason)
	if int(option.get("price",0)) > int(run.get("gold") if run.get("gold")!=null else 0): return "金币不足：需要%d金币。" % int(option.price)
	var cost := int(option.get("cost_hp", 0))
	if cost > 0 and int(run.hp) <= cost:
		return "生命不足：支付%d点生命后必须存活。" % cost
	match str(option.get("action", "")):
		"remove_neutral": return "牌组中没有可移除的无色牌。"
		"upgrade_role": return "没有尚未升级的角色牌。"
		"trade_record": return "需要至少携带1张唱片。"
	return "当前不满足此选项的条件。"

func _shop(body: VBoxContainer) -> void:
	_heading(body,"乐器店 · 整理下一场演出", "金币 %d · 可多次购买；售罄的商品不会补货。每家店可付费移除1张牌，确认前可返回。" % int(run.gold))
	var scroll := ScrollContainer.new()
	scroll.name = "ShopScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "ShopStock"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",20)
	grid.add_theme_constant_override("v_separation",18)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for index in range(run.options.size()):
		var option: Dictionary = run.options[index]
		var id := str(option.get("id",""))
		if id == "shop_leave": continue
		var choice := UISkin.panel(Color(1,1,1,.96),Color("dfe9f1"),18)
		choice.name = "ShopItem_"+id.replace(":","_")
		choice.custom_minimum_size.x = 430
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(choice)
		var column := UISkin.vbox(12)
		choice.add_child(column)
		if str(option.get("kind", "")) != "card": column.add_child(UISkin.wrapped("唱片" if str(option.get("kind", "")) == "record" else str(option.get("title","商品")),27,UISkin.INK))
		choice.tooltip_text = str(option.get("title", "商品")) + "\n" + str(option.get("description", ""))
		var card_id := str(option.get("card_id",option.get("content_id","") if str(option.get("kind",""))=="card" else ""))
		if card_id != "":
			var data: Dictionary = run.get_card(card_id).duplicate(true)
			var card := CardView.new()
			card.configure(data,-1,_card_color(data),true,true)
			column.add_child(card)
		if str(option.get("kind", "")) == "relic":
			var relic_art := ArtAssets.relic_texture(str(option.get("content_id", "")))
			column.add_child(FlowWidgets.texture(relic_art if relic_art != null else ArtAssets.ink_icon("chest"), Vector2(180, 180)))
		elif str(option.get("kind", "")) == "record":
			var disc := RecordDisc.new()
			disc.configure(UISkin.PINK)
			disc.custom_minimum_size = Vector2(150, 150)
			disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			column.add_child(disc)
		var description := str(option.get("description",""))
		if description.is_empty() and str(option.get("kind","")) in ["relic","record"]:
			var data: Dictionary=run.get_relic(str(option.get("content_id",""))) if str(option.kind)=="relic" else run.get_record(str(option.get("content_id","")))
			description=str(data.get("description",data.get("source_description","")))
		if str(option.get("kind", "")) not in ["record","card"]: column.add_child(UISkin.wrapped(description,22,UISkin.MUTED))
		var price := int(option.get("price",0))
		var sold := bool(option.get("sold",false))
		var disabled := bool(option.get("disabled",false)) or sold or price>int(run.gold)
		var button := UISkin.button("已售罄" if sold else ("选择移除 · %d金币" % price if str(option.get("kind",""))=="remove" else "购买 · %d金币" % price),UISkin.PINK,58)
		button.name = "ShopBuy_"+id.replace(":","_")
		button.disabled = disabled
		button.pressed.connect(_resolve_option.bind(index,id,"shop"))
		column.add_child(button)
		if disabled:
			var reason := _option_disabled_reason(option)
			button.tooltip_text = reason
			column.add_child(UISkin.wrapped(reason,19,Color("a07983")))
	var leave := UISkin.button("离开乐器店",UISkin.BLUE,62)
	leave.name = "ShopLeave"
	leave.pressed.connect(func():audio.play();run.resolve_node("shop_leave"))
	body.add_child(leave)

func _resolve_option(index: int, id: String, kind: String) -> void:
	audio.play()
	if kind == "reward":
		run.choose_reward(index,id)
	else:
		run.resolve_node(id)

func _recruit(body: VBoxContainer) -> void:
	_character_library(body, true)

func _uses_recruit_review() -> bool:
	return run.has_method("_uses_recruit_draft") and bool(run.call("_uses_recruit_draft"))

func _rules_version_text() -> String:
	if _ui_content_profile()=="night_v1":return "1.0规则"
	if not _ui_profile_is_v05():return "旧版规则"
	var versions: Dictionary={"night_v1":"今晚机制候选","v054":"v0.5.4内容","v052":"v0.5.2内容","v05":"v0.5内容"}
	return str(versions.get(_ui_content_profile(),"旧版内容"))+" · v0.5机制"

func _ui_content_profile() -> String:
	if str(run.screen)=="title" and run.party.is_empty():return str(run.defaults.get("content_rules_profile","v054"))
	var profile: Variant=run.get("content_rules_profile")
	if profile!=null and not str(profile).is_empty():return str(profile)
	return "v05" if _ui_profile_is_v05() else "legacy_v04"

func _ui_profile_is_v05() -> bool:
	if str(run.screen)=="title" and run.party.is_empty():return str(run.defaults.get("run_rules_profile","v05"))=="v05"
	return str(run.get("run_rules_profile"))=="v05"

func _display_content() -> Dictionary:
	var data: Dictionary=run.content.duplicate()
	data["content_rules_profile"] = _ui_content_profile()
	data["character_passive_descriptions"] = {}
	data["characters"]=run.content.get("characters",[]).map(func(character):return run.get_character(str(character.get("id",""))))
	data["bonds"]=run.content.get("bonds",[]).map(func(bond):return run.get_bond(str(bond.get("id",""))))
	if data.content_rules_profile == "night_v1":
		var copy_by_id: Dictionary = {}
		for row in run.content.get("rules",{}).get("night_v1",{}).get("ui_text",[]):
			copy_by_id[str(row.get("id",""))] = str(row.get("text",""))
		var lines: Array = []
		for id in ["UI-CAT-PASSIVE","UI-CAT-WHITE","UI-CAT-CALICO","UI-CAT-TABBY","UI-CAT-RESET"]:
			var prefix: String = {"UI-CAT-WHITE":"白猫：","UI-CAT-CALICO":"三花：","UI-CAT-TABBY":"狸花："}.get(id,"")
			if not str(copy_by_id.get(id,"")).is_empty(): lines.append(prefix + str(copy_by_id[id]))
		data.character_passive_descriptions["0204101"] = "\n".join(lines)
	return data


func _recruit_review(body: VBoxContainer) -> void:
	var plan: Dictionary=run.recruit_plan
	var diff: Dictionary=run.get_recruit_diff()
	var character: Dictionary=run.get_character(str(plan.get("role_id","")))
	var txn:=str(plan.get("txn_id",""))
	_heading(body,"入队整合 · "+str(character.get("name","伙伴")),"为同ID牌选择加入新副本，或保留现有、不新增。确认后统一提交；返回选择保留原队伍与牌组。")
	var tradeoff:=UISkin.wrapped("加入副本提高该成员牌频率；保留现有维持牌组规模。请按当前组合选择。",20,UISkin.MUTED)
	tradeoff.name="RecruitCopyTradeoff"
	body.add_child(tradeoff)
	var summary:=UISkin.label("牌组 %d → %s张 · 新增%d · 试演转正%d · 沿用%d · 每回合能量%d→%d" % [int(diff.get("before_count",0)),str(diff.get("after_count",0)) if bool(diff.get("ready",false)) else "%d～%d"%[int(diff.get("after_count",0)),int(diff.get("maximum_after_count",0))],diff.get("added",[]).size(),diff.get("retained",[]).size(),diff.get("reused",[]).size(),int(diff.get("base_energy_before",0)),int(diff.get("base_energy_after",0))],25,Color("6c80a5"))
	summary.name="RecruitDeckDiff"
	body.add_child(summary)
	var scroll:=ScrollContainer.new()
	scroll.name="RecruitReviewScroll"
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content:=UISkin.vbox(18)
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var retained: Array=diff.get("retained",[])
	if not retained.is_empty():
		var p:=UISkin.panel(Color("f2faf5"),Color("9cc7ad"),14)
		content.add_child(p)
		var list:=UISkin.vbox(7)
		p.add_child(list)
		list.add_child(UISkin.label("试演转正 · 实例与升级保留",23,Color("58836c")))
		for entry in retained:
			list.add_child(UISkin.wrapped("%s · UID #%d · %s"%[str(run.get_card(entry).get("name",entry.id)),int(entry.uid),"已升级，继续保留" if bool(entry.get("upgraded",false)) else "未升级"],21,Color("58836c")))
	var grid:=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",20)
	grid.add_theme_constant_override("v_separation",18)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_child(grid)
	for offer in plan.get("offers",[]):
		var state:=str(offer.get("action","undecided"))
		var id:=str(offer.get("offer_id",""))
		var accent:=Color("c790a9") if state=="undecided" else Color("90b7ac")
		var panel:=UISkin.panel(Color.WHITE,accent,18)
		panel.custom_minimum_size.x=430
		panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		grid.add_child(panel)
		var column:=UISkin.vbox(12)
		panel.add_child(column)
		var state_label:=UISkin.label({"add":"已选：加入新副本","reuse":"已选：保留现有，不新增","undecided":"同ID重复 · 请选择"}.get(state,"待选择"),23,Color("a36583") if state=="undecided" else Color("608d7c"))
		state_label.name="RecruitOfferState_"+id
		column.add_child(state_label)
		var data: Dictionary=run.get_card(str(offer.get("card_id",""))).duplicate(true)
		var card:=CardView.new()
		card.configure(data,-1,_card_color(data),true,true)
		column.add_child(card)
		var add:=UISkin.button("加入新副本",UISkin.PINK,54)
		add.name="RecruitOffer_"+id+"_add"
		add.tooltip_text="新增1张未升级的永久实例；已有同ID牌及其升级保持原状。"
		add.pressed.connect(_recruit_review_action.bind("recruit_offer:"+id+":add",txn))
		column.add_child(add)
		var existing: Array=offer.get("existing",[])
		if existing.is_empty():
			column.add_child(UISkin.wrapped("没有同ID牌，默认新增1张；确认前不会发牌。",19,UISkin.MUTED))
		else:
			column.add_child(UISkin.wrapped("同ID现有%d张。选择沿用会保留全部现有实例，不额外发牌或升级。"%existing.size(),19,UISkin.MUTED))
			for entry in existing:
				var chosen:=state=="reuse" and int(offer.get("target_uid",-1))==int(entry.uid)
				column.add_child(UISkin.wrapped(("✓ " if chosen else "")+"%s · UID #%d · %s%s"%[str(run.get_card(entry).get("name",entry.id)),int(entry.uid),"已升级" if bool(entry.get("upgraded",false)) else "未升级"," · 本次试演转正" if bool(entry.get("temporary",false)) else ""],19,Color("638f7c") if chosen else UISkin.MUTED))
				var reuse:=UISkin.button("保留现有，不新增",Color("85b29b"),52)
				reuse.name="RecruitOffer_"+id+"_reuse_"+str(int(entry.uid))
				reuse.pressed.connect(_recruit_review_action.bind("recruit_offer:"+id+":reuse:"+str(int(entry.uid)),txn))
				column.add_child(reuse)
	scroll.get_v_scroll_bar().value_changed.connect(func(value):recruit_review_scroll=int(value))
	scroll.set_deferred("scroll_vertical",recruit_review_scroll)
	var footer:=UISkin.hbox(18)
	body.add_child(footer)
	var cancel:=UISkin.button("返回角色选择",UISkin.BLUE,62)
	cancel.name="RecruitReviewCancel"
	cancel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_recruit_review_action.bind("recruit_cancel",txn))
	footer.add_child(cancel)
	var confirm:=UISkin.button("确认入队与牌组变更",UISkin.PINK,62)
	confirm.name="RecruitReviewConfirm"
	confirm.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	confirm.disabled=not bool(diff.get("ready",false))
	confirm.tooltip_text="还有%d项同ID选择尚未确定。"%int(diff.get("undecided_count",0)) if confirm.disabled else "一次提交本页变更；原有UID与升级保持不变。"
	confirm.pressed.connect(_recruit_review_action.bind("recruit_confirm",txn))
	footer.add_child(confirm)

func _recruit_review_action(action: String, txn: String) -> void:
	if str(run.screen)!="recruit_review" or str(run.recruit_plan.get("txn_id",""))!=txn:return
	audio.play()
	run.resolve_node(action)

func _ending(body: VBoxContainer, won: bool) -> void:
	var panel := UISkin.panel(Color.WHITE, UISkin.PINK if won else Color("b6c5d6"), 26)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	var row := UISkin.hbox(38)
	panel.add_child(row)
	var left := UISkin.vbox(18)
	left.custom_minimum_size.x = 850
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(FlowWidgets.eyebrow("ENCORE!" if won else "TO BE CONTINUED"))
	left.add_child(UISkin.label("合奏，传到了。" if won else "暂时，停在这里。", 50, UISkin.INK))
	left.add_child(UISkin.wrapped("这一程的回响，留在彼此身边。" if won else "带着这一程的经验，再次出发。", 25, UISkin.MUTED))
	var members := UISkin.hbox(12)
	members.alignment = BoxContainer.ALIGNMENT_CENTER
	members.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(members)
	for id in run.party:
		var member := UISkin.vbox(8)
		member.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		members.add_child(member)
		var art := FlowWidgets.role_sprite(str(id), Vector2(210, 380))
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
		member.add_child(art)
		var name_label := UISkin.label(str(run.get_character(str(id)).get("name", "伙伴")), 23, Color(run.get_character(str(id)).get("color", "#24b5da")).darkened(.35))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		member.add_child(name_label)
	var right := UISkin.vbox(22)
	right.custom_minimum_size.x = 720
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	FlowWidgets.section(right, "这一程的足迹")
	var metrics := GridContainer.new()
	metrics.columns = 2
	metrics.add_theme_constant_override("h_separation", 40)
	metrics.add_theme_constant_override("v_separation", 26)
	right.add_child(metrics)
	for metric in [["抵达幕次", "第 %d 位面" % int(run.stage)], ["战斗胜利", "%d 场" % int(run.battles_won)], ["牌组卡牌", "%d 张" % run.deck.size()], ["随行遗物", "%d 件" % run.relics.size()]]:
		var group := UISkin.vbox(7)
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.add_child(group)
		group.add_child(UISkin.label(str(metric[0]), 22, UISkin.MUTED))
		group.add_child(UISkin.label(str(metric[1]), 35))
	right.add_child(UISkin.wrapped("共享生命 %d / %d  ·  剩余金币 %d  ·  种子 %s" % [int(run.hp), int(run.max_hp), int(run.gold), str(run.seed_value)], 20, UISkin.MUTED))
	var views := UISkin.hbox(14)
	right.add_child(views)
	for entry in [{"text":"查看最终牌组", "action":_show_deck}, {"text":"查看遗物与羁绊", "action":_show_inventory}]:
		var view := UISkin.button(str(entry.text), UISkin.BLUE, 54)
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		view.pressed.connect(entry.action)
		views.add_child(view)
	var history_scroll := ScrollContainer.new()
	history_scroll.name = "EndingHistory"
	history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(history_scroll)
	var history_column := UISkin.vbox(8)
	history_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history_scroll.add_child(history_column)
	history_column.add_child(UISkin.label("本局关键记录", 23, UISkin.MUTED))
	for index in range(run.history.size() - 1, -1, -1): history_column.add_child(UISkin.wrapped("· " + str(run.history[index]), 20, UISkin.MUTED))
	var again := UISkin.button("开启新旅程", UISkin.PINK, 64)
	again.pressed.connect(_new_game)
	right.add_child(again)
	var title := UISkin.button("回到标题", UISkin.BLUE, 54)
	title.pressed.connect(func(): run.screen = "title"; run.changed.emit())
	right.add_child(title)

func _modal(title: String, minimum: Vector2 = Vector2(1500, 840), kind: String = "normal") -> VBoxContainer:
	_close_modal()
	modal_open = true
	modal_kind = kind
	_set_hand_interaction(false)
	var shade := ColorRect.new()
	shade.color = Color(.12, .20, .32, .52)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := UISkin.panel(Color("f7faff"), Color("d6e2f0"), 24)
	panel.custom_minimum_size = Vector2(minf(minimum.x, size.x - 70), minf(minimum.y, size.y - 70))
	center.add_child(panel)
	var v := UISkin.vbox(20)
	panel.add_child(v)
	var header := UISkin.hbox(20)
	v.add_child(header)
	var label := UISkin.label(title, 31)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	var close := UISkin.button("关闭  [Esc]", Color("9aacc3"), 46)
	if kind == "acquisition":
		close.text = "已领取 · 请查看后继续"
		close.disabled = true
	if str(run.screen) == "battle" and run.model != null and not run.model.pending_choice.is_empty() and not bool(run.model.pending_choice.get("allow_cancel", true)):
		close.disabled = true
		close.text = "请先完成选择"
	close.pressed.connect(_dismiss_modal)
	header.add_child(close)
	return v

func _close_modal() -> void:
	modal_open = false
	modal_kind = ""
	_set_hand_interaction(true)
	if not is_instance_valid(overlay):
		return
	for child in overlay.get_children():
		child.queue_free()

func _set_hand_interaction(enabled: bool) -> void:
	if not is_inside_tree(): return
	for fan in get_tree().get_nodes_in_group("hand_fans"):
		if is_instance_valid(fan) and not fan.is_queued_for_deletion():
			fan.set_interaction_enabled(enabled)
	if not enabled and get_viewport().has_method("gui_cancel_drag"):
		get_viewport().call("gui_cancel_drag")

func _dismiss_modal() -> void:
	if modal_kind == "acquisition":
		return
	if str(run.screen) == "battle" and run.model != null and not run.model.pending_choice.is_empty():
		if not bool(run.model.pending_choice.get("allow_cancel", true)):
			return
		run.model.cancel_choice()
		if not run.model.pending_choice.is_empty():
			_queue_render()
			return
	_close_modal()
	if str(run.screen) != "title" and not run.pending_acquisition.is_empty():
		_queue_render()

func _show_statuses() -> void:
	if run.model == null:
		return
	_show_state_details(run.model.get_status_summary(),"当前战斗状态")

func _show_state_details(entries: Array, title: String) -> void:
	var p := _modal(title, Vector2(1120, 780))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_child(scroll)
	var list := UISkin.vbox(15)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var statuses: Array=entries.duplicate(true)
	statuses.sort_custom(func(a,b):return int(a.get("priority",99))<int(b.get("priority",99)) if int(a.get("priority",99))!=int(b.get("priority",99)) else str(a.get("id",""))<str(b.get("id","")))
	if statuses.is_empty():
		list.add_child(UISkin.label("当前没有额外战斗状态。", 25, UISkin.MUTED))
	for status in statuses:
		var panel := UISkin.panel(Color.WHITE, Color("d9e3f1"), 15)
		list.add_child(panel)
		var v := UISkin.vbox(8)
		panel.add_child(v)
		v.add_child(UISkin.label(str(status.get("name", "")), 26, Color("7c6c9a")))
		v.add_child(UISkin.wrapped(StatusRow.describe(status) if status.has("owner_type") else str(status.get("description", "")),23))

func _show_deck() -> void:
	audio.play()
	var v := _modal("当前牌组 · %d 张" % run.deck.size())
	v.add_child(UISkin.wrapped("角色专属牌与无色牌混合抽取。" + ("招募对应角色可保留其试演牌与升级状态，否则离开位面时归还。" if int(run.stage)<3 else "本位面结束归还试演借牌。"), 21, UISkin.MUTED))
	_card_grid(v, run.deck)

func _card_grid(parent: VBoxContainer, entries: Array) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	scroll.add_child(grid)
	for entry in entries:
		var data: Dictionary = run.get_card(entry).duplicate(true)
		if entry is Dictionary:
			data["temporary"] = entry.get("temporary", false)
			data["upgraded"] = entry.get("upgraded", false)
		var card := CardView.new()
		card.configure(data, -1, _card_color(data), true, true)
		grid.add_child(card)

func _show_combat_piles(selected_tab: int = 0) -> void:
	if run.model == null:
		return
	var v := _modal("战斗牌堆")
	v.add_child(UISkin.label("抽牌堆按卡牌名称排列，不代表接下来的抽取顺序。", 21, UISkin.MUTED))
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 24)
	v.add_child(tabs)
	for field in ["draw_pile", "discard_pile", "exhaust_pile", "power_pile"]:
		var data = run.model.get(field)
		if data is Array:
			var title: String = {"draw_pile":"抽牌堆", "discard_pile":"弃牌堆", "exhaust_pile":"消耗堆", "power_pile":"能力区"}[field]
			var tab := UISkin.vbox(12)
			tab.name = "%s %d" % [title, data.size()]
			tabs.add_child(tab)
			var entries: Array = data.duplicate()
			if field == "draw_pile":
				entries.sort_custom(func(a, b): return str(run.get_card(a).get("name", "")) < str(run.get_card(b).get("name", "")))
			_card_grid(tab, entries)

	tabs.current_tab = clampi(selected_tab, 0, 3)

func _show_inventory() -> void:
	audio.play()
	var v := _modal("随身物品", Vector2(1500, 850))
	var tabs := TabContainer.new()
	tabs.name = "InventoryTabs"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 25)
	v.add_child(tabs)
	for kind in ["relic", "record", "bond"]:
		var tab := UISkin.vbox(20)
		tab.name = {"relic":"遗物与专武", "record":"唱片", "bond":"羁绊"}[kind]
		tabs.add_child(tab)
		if kind == "bond":
			var note := UISkin.wrapped("停留在圆点或连线上，查看成员与羁绊。", 22, UISkin.MUTED)
			tab.add_child(note)
			var diagram := BondConstellation.new()
			var trial_ids: Array = []
			var budgets: Array = []
			if run.model != null and str(run.screen) == "battle":
				trial_ids = run.model.trial_owner_ids
				if run.model.has_method("get_bond_resource_budgets"): budgets = run.model.get_bond_resource_budgets()
			else:
				for entry in run.deck:
					if bool(entry.get("temporary", false)):
						for owner in run.get_card(entry).get("owner_ids", []):
							if not owner in trial_ids: trial_ids.append(owner)
			diagram.configure(_display_content(), run.party, trial_ids, run.upgraded_roles, [], 0, budgets)
			diagram.custom_minimum_size = Vector2(800, 560)
			diagram.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			diagram.size_flags_vertical = Control.SIZE_EXPAND_FILL
			tab.add_child(diagram)
			continue
		var ids: Array = run.relics if kind == "relic" else (run.model.records if str(run.screen) == "battle" and run.model != null else run.records)
		tab.add_child(UISkin.wrapped("遗物效果会在旅程和战斗中自动生效。" if kind == "relic" else "最多携带3张。战斗中每回合可以播放1张唱片；停留查看名称与效果。", 22, UISkin.MUTED))
		if ids.is_empty(): tab.add_child(UISkin.label("还没有随行收藏。", 26, UISkin.MUTED))
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tab.add_child(scroll)
		var grid := GridContainer.new()
		grid.columns = 4 if kind == "relic" else 3
		grid.add_theme_constant_override("h_separation", 24)
		grid.add_theme_constant_override("v_separation", 24)
		scroll.add_child(grid)
		for index in range(ids.size()):
			var id := str(ids[index])
			var item: Dictionary = run.get_relic(id) if kind == "relic" else run.get_record(id)
			var item_name := str(item.get("name", "收藏"))
			var description := str(item.get("description", item.get("source_description", "")))
			var button
			if kind == "record":
				button = RecordDisc.new()
				button.configure([UISkin.PINK, UISkin.BLUE, Color("a68bcd")][index % 3])
				button.custom_minimum_size = Vector2(210, 210)
			else:
				button = UISkin.button(item_name, Color("d2af5e"), 180)
				button.custom_minimum_size.x = 300
				button.icon = ArtAssets.relic_texture(id)
				if button.icon == null: button.icon = ArtAssets.ink_icon("chest")
				button.expand_icon = true
				button.add_theme_constant_override("icon_max_width", 94)
				button.add_theme_font_size_override("font_size", 22)
			button.name = "InventoryItem_" + id
			button.tooltip_text = item_name + "\n" + description
			button.pressed.connect(_inventory_details.bind(kind, id))
			grid.add_child(button)
	tabs.current_tab = clampi(ui_inventory_tab, 0, 2)
	tabs.tab_changed.connect(func(index): ui_inventory_tab = index)

func _inventory_details(kind: String, id: String) -> void:
	var item: Dictionary = run.get_relic(id) if kind == "relic" else run.get_record(id)
	var v := _modal(str(item.get("name", "随行收藏")), Vector2(900, 620))
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(center)
	if kind == "record":
		var disc := RecordDisc.new()
		disc.configure(UISkin.PINK)
		disc.custom_minimum_size = Vector2(180, 180)
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(disc)
	else:
		center.add_child(FlowWidgets.texture(ArtAssets.relic_texture(id) if ArtAssets.relic_texture(id) != null else ArtAssets.ink_icon("chest"), Vector2(200, 200)))
	v.add_child(UISkin.wrapped(str(item.get("description", item.get("source_description", ""))), 28))
	var back := UISkin.button("返回随身物品", UISkin.BLUE, 58)
	back.pressed.connect(_show_inventory)
	v.add_child(back)

func _show_settings() -> void:
	audio.play()
	var v := _modal("设置", Vector2(1050, 790))
	var row := UISkin.hbox(24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	var sound := UISkin.panel()
	sound.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sound)
	var left := UISkin.vbox(22)
	sound.add_child(left)
	FlowWidgets.section(left, "声音")
	var volume_label := UISkin.label("音效音量  %d%%" % roundi(audio.volume * 100), 24)
	left.add_child(volume_label)
	var slider := HSlider.new()
	slider.name = "SoundVolumeSlider"
	slider.min_value = 0
	slider.max_value = 1
	slider.step = .05
	slider.value = audio.volume
	slider.custom_minimum_size.y = 50
	slider.value_changed.connect(func(value): audio.set_volume(value); volume_label.text = "音效音量  %d%%" % roundi(value * 100))
	left.add_child(slider)
	var mute := CheckButton.new()
	mute.name = "MuteSFX"
	mute.text = "静音音效"
	mute.button_pressed = audio.muted
	mute.toggled.connect(func(value): audio.set_muted(value))
	left.add_child(mute)
	var guide := UISkin.panel()
	guide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(guide)
	var right := UISkin.vbox(20)
	guide.add_child(right)
	FlowWidgets.section(right, "游戏说明")
	var help := UISkin.button("查看玩法说明", UISkin.BLUE, 58)
	help.pressed.connect(_show_help)
	right.add_child(help)
	var glossary := UISkin.button("词条说明", UISkin.BLUE, 58)
	glossary.pressed.connect(_show_glossary)
	right.add_child(glossary)
	var version := UISkin.wrapped("本局 · " + _rules_version_text() + "\n内容与机制版本随旅程保留。", 20, UISkin.MUTED)
	version.name = "SettingsRulesVersion"
	right.add_child(version)
	var actions := UISkin.hbox(16)
	v.add_child(actions)
	if not str(run.screen) in ["title", "choose", "victory", "defeat"]:
		var save := UISkin.button("保存并返回标题", UISkin.BLUE, 58)
		save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		save.pressed.connect(_save_and_title)
		actions.add_child(save)
	var quit := UISkin.button("退出游戏", Color("a4b2c4"), 58)
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit.pressed.connect(func():
		if not str(run.screen) in ["title", "choose", "victory", "defeat"]: run.save_game()
		get_tree().quit()
	)
	actions.add_child(quit)
	v.add_child(UISkin.wrapped("空格结束回合  ·  Esc返回或打开设置  ·  画面保持16:9", 20, UISkin.MUTED))
	var resume := UISkin.button("返回旅程" if str(run.screen) != "title" else "返回", UISkin.PINK, 62)
	resume.pressed.connect(_dismiss_modal)
	v.add_child(resume)

func _save_and_title() -> void:
	run.save_game()
	_close_modal()
	run.screen = "title"
	run.changed.emit()

func _show_help() -> void:
	if _ui_content_profile() == "night_v1":
		_show_night_rules()
		return
	var v := _modal("玩法说明", Vector2(1210, 810))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var list := UISkin.vbox(17)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var tips: Array[String] = [
		"每个位面先进入地图最下方的补给点：第一位面选择首位角色，获得8张初始卡牌；第二、三位面招募新成员，最多三人。第三位面击败首领即完成旅程。",
		"每回合重置到队伍基础能量，抽5张牌，手牌数量没有上限。能量区的大数字是当前剩余能量；遗物、卡牌等额外提供的能量会单列来源，未使用的能量不保留到下一回合。点击手牌出牌，点击敌人更换目标。",
		"全队共享生命、格挡、能量与牌组；力量由各角色独立持有。角色伤害牌读取自身力量，无色牌不读取。",
		"看破每层使受到的攻击牌伤害增加20%，最多3层。敌人行动与反击结算后统一减少1层，出牌不消耗层数。",
		"交替打出具有羁绊的角色牌可触发连携。连携、被动与遗物会显示在战斗记录中。悬停星点与连线查看规则。",
		"前两幕回忆长廊提供能运作的试演牌组合。下一位面招募对应角色可转正保留（含升级），否则归还。第三幕长廊采用合奏排练，" + run.ensemble_description() + "已经存在的借牌按保存状态恢复。",
		("本局保留每幕7节点的旧地图；全程21个正式节点。" if str(run.get("map_profile"))=="legacy7" else "本局共有10／13／13个正式节点，全程36站。")+"补给点不计数。每幕先看首领预告，再规划路线；事件和休整也计入路程。存档中的地图方案与规则版本分别保留。",
		"普通战提供金币与选牌；精英奖励遗物，器材箱也可获得遗物。乐器店可购买卡牌、遗物、唱片，每家店能付费移除1张牌；确认移除前返回不扣金币。休整恢复与升级只能选一项。所有获得内容都有来源回执。",
		"能力牌打出后进入能力区，本场不再洗回。消耗牌打出后进入消耗堆，本场通常不再抽到。‘哈！’读取爱音力量，不会继续生成‘哈！’。",
		"唱片不消耗能量，每回合最多使用1张，不算作出牌。按1–9出前九张手牌，空格结束回合，也可拖牌到敌人。"
	]
	tips.push_front("本局使用"+_rules_version_text()+"。旧旅程保留其卡牌、角色与羁绊规则；新旅程采用新规则。")
	if _ui_content_profile() in ["v052","v054"]:tips.push_front("本局包含v0.5.2卡牌修复：‘Anon酱’与‘吃完就跑’的基础和升级版本均在效果结算后消耗；旧内容旅程保留原卡牌规则。")
	if _ui_profile_is_v05():
		tips.append(("入队整合提供%d张个人配套候选，不额外赠送双色牌。" % int(run.defaults.get("recruit_role_cards_v05", 2)) if _ui_content_profile() == "night_v1" else "入队整合提供2张角色候选与1张可用双色候选。") + "同ID牌须明确选择‘加入新副本’或‘保留现有，不新增’；保留现有不删旧牌、不赠升级。试演转正保留UID和升级，其他角色借牌归还；最终增减以整合清单为准，统一确认前可返回。")
		tips.append("正式素世：本回合打出含素世归属的角色牌，或触发正式队员的任意羁绊后，回合末回复%d生命1次。纯无色、唱片或空过不能启用；借用素世不获得该被动。" % _character_turn_end_heal(run.get_character("0203101",_ui_content_profile())))
		tips.append("爱音×素世每回合首次该羁绊额外获得1能量；双升阶后前2次独立额外抽1牌。其他连携效果继续结算。爱音×立希正式同队每回合首次反击，使爱音下回合临时力量+1。")
	var rules: Dictionary = run.content.get("rules",{})
	var pressure: Dictionary = rules.get("enemy_pressure",{})
	if not pressure.is_empty():
		tips.append("演出升温会逐步提高敌人攻击强度。普通战、精英与首领的起始回合和每回合层数不同，请查看敌人意图中的本场规则；已展示的攻击数值包含升温。")
	for id in rules.get("bond_resource_limits",{}):
		if _ui_profile_is_v05():continue
		var limits: Dictionary = rules.bond_resource_limits[id]
		var pair_name := "羁绊"
		for bond in run.content.get("bonds",[]):
			if str(bond.get("id",""))==str(id): pair_name = str(bond.get("name","羁绊"))
		var limits_text: Array[String] = []
		if limits.has("energy"): limits_text.append("回能最多触发%d次" % int(limits.energy))
		if limits.has("draw"): limits_text.append("双升阶后的抽牌最多触发%d次" % int(limits.draw))
		tips.append("‘%s’每回合%s；羁绊其他效果照常结算。实时次数显示在星座旁。" % [pair_name,"，".join(limits_text)])
	if run.content.get("enemies",[]).any(func(enemy):return not enemy.get("phase_two",{}).is_empty()):
		tips.append("部分首领有两个阶段。到达血线后，于下个玩家回合开始切换；当前已经展示的敌人意图保持不变。")
	for i in range(tips.size()):
		list.add_child(UISkin.wrapped("%02d  %s" % [i+1,tips[i]],24))
	var glossary := UISkin.button("词条说明", Color("9c89c6"), 58)
	glossary.pressed.connect(_show_glossary)
	v.add_child(glossary)

func _show_glossary() -> void:
	if _ui_content_profile() == "night_v1":
		_show_night_rules()
		return
	var entries: Array = _glossary_entries()
	var p := _modal("词条说明", Vector2(1460, 840))
	p.add_child(UISkin.label("%d 个常用词条 · 向下滚动查看" % entries.size(), 22, UISkin.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(scroll)
	var list := UISkin.vbox(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var previous_group := ""
	for entry in entries:
		var group := str(entry.get("category", "")) + " · " + str(entry.get("subcategory", ""))
		if group != previous_group:
			list.add_child(UISkin.label(group, 27, Color("5f7eaa")))
			previous_group = group
		var panel := UISkin.panel(Color.WHITE, Color("dce5f1"), 13)
		list.add_child(panel)
		var row := UISkin.hbox(22)
		panel.add_child(row)
		var name_label := UISkin.label(str(entry.get("name", "")), 25)
		name_label.custom_minimum_size.x = 185
		row.add_child(name_label)
		row.add_child(UISkin.wrapped(str(entry.get("description", "")), 23, UISkin.MUTED))

func _glossary_entries() -> Array:
	var entries: Array = []
	for term in run.content.get("terms", []):
		var definition := str(term.get("source_description", "")).strip_edges()
		if definition.is_empty():
			continue
		match str(term.get("id", "")):
			"stat_strength":
				definition = "每点使所属角色伤害牌每段基础伤害+1；无色牌不读取，哈！读取爱音。"
			"status_exposed":
				definition = "受到的攻击牌伤害每层+20%，最多3层；敌人行动与反击全部结束后减1层。"
			"summon_white_cat":
				definition = "乐奈打出攻击牌后，白猫协同造成基础2点伤害；卡牌与羁绊也可额外发动协同。"
		entries.append({"name":str(term.get("name", "")),"category":str(term.get("category", "")),"subcategory":str(term.get("subcategory", "")),"description":definition})
	return entries

func _card_flash(text: String) -> void:
	var label := UISkin.label(text, 34, Color("4f739b"))
	label.position = Vector2(size.x * .48, size.y * .43)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.add_child(label)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 75, .6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, .6)
	tween.chain().tween_callback(label.queue_free)

func _card_flight(card: Dictionary, from: Vector2, destination: Vector2, source_pose: Dictionary = {}, source_view = null) -> void:
	var profile: Dictionary = ActionProfile.for_card(card)
	var style := str(profile.kind)
	var release := float(profile.release)
	var impact := float(profile.impact)
	var local_from := effects.get_global_transform().affine_inverse()*from
	var local_to := effects.get_global_transform().affine_inverse()*destination
	var initial_scale: Vector2=source_pose.get("scale",Vector2.ONE)
	var initial_rotation:=float(source_pose.get("rotation",0.0))
	# Carry the fitted card itself across the page rebuild. Constructing a fresh
	# ticket would briefly expand its CJK text before its asynchronous fit completes.
	var ghost = source_view if is_instance_valid(source_view) else CardView.new()
	var ticket_size: Vector2=ghost.size if is_instance_valid(source_view) else HandFan.CARD_SIZE
	if is_instance_valid(source_view):
		var fan=ghost.get_parent()
		if fan is HandFan:
			fan.cards.erase(ghost)
			fan.base_positions.erase(ghost)
			fan.base_rotations.erase(ghost)
			if fan.tweens.has(ghost) and is_instance_valid(fan.tweens[ghost]): fan.tweens[ghost].kill()
			fan.tweens.erase(ghost)
			if fan.hovered==ghost: fan.hovered=null
		ghost.remove_from_group("hand_views")
		ghost.reparent(effects,false)
	else:
		ghost.configure(card,-1,_card_color(card),true)
		effects.add_child(ghost)
	ghost.name = "PlayedCardFlight"
	ghost.fan_managed = true
	ghost.index = -1
	ghost.hovered = false
	ghost.mouse_down = false
	ghost.dragged = false
	ghost.tooltip_text = ""
	ghost.size = ticket_size
	ghost.pivot_offset = ghost.size*.5
	ghost.position = local_from-ghost.pivot_offset
	ghost.scale = initial_scale
	ghost.rotation = initial_rotation
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.add_to_group("basic_battle_motion")
	ghost.set_meta("action_kind",style)
	ghost.set_meta("impact_delay",impact)
	ghost.z_index = 9
	# The face lifts out of the hand first; the commit accelerates into a curved,
	# dissolving ticket. The same profile clock drives actor, impact, numbers and sound.
	var lifted := local_from+Vector2(0,-38 if style!="power" else -52)
	var bend := lifted.lerp(local_to,.48)+Vector2(0,-62 if style in ["attack","dual"] else -98)
	var tween: Tween = ghost.create_tween()
	tween.tween_method(func(age: float):
		var center := local_from
		if age<release:
			var u := clampf(age/release,0,1)
			u = 1-pow(1-u,3)
			center=local_from.lerp(lifted,u)
			ghost.scale=initial_scale.lerp(Vector2.ONE*1.04,u)
			ghost.rotation=lerpf(initial_rotation,0,u)
			ghost.set_meta("flight_phase","lift")
		else:
			var u := clampf((age-release)/(impact-release),0,1)
			var travel := u*u
			center = lifted.bezier_interpolate(bend,bend.lerp(local_to,.55),local_to,travel)
			ghost.scale=Vector2.ONE*lerpf(1.04,.12,pow(u,.75))
			ghost.rotation=(.19 if style in ["attack","dual"] else -.11)*u
			ghost.modulate.a=1-smoothstep(.55,1.0,u)
			ghost.set_meta("flight_phase","commit")
		ghost.position=center-ghost.pivot_offset
	,0.0,impact,impact)
	tween.tween_callback(ghost.queue_free)

func _floating_number(text: String, at: Vector2, tint: Color, font_size: int = 49, delay: float = 0.0) -> Label:
	var label := UISkin.label(text, font_size, tint)
	var nearby := 0
	for child in effects.get_children():
		if child is Label and child.has_meta("float_origin") and not child.is_queued_for_deletion():
			if Vector2(child.get_meta("float_origin")).distance_to(at)<65: nearby += 1
	var spread := Vector2(0,0) if nearby==0 else Vector2(34 if nearby%2==1 else -34,12*mini(nearby,3))
	label.position = at - Vector2(25, 20) + spread
	label.position.y = clampf(label.position.y,125,size.y-100)
	label.modulate.a = 0.0 if delay > 0.0 else 1.0
	label.add_theme_color_override("font_outline_color",Color(1,1,1,.94))
	label.add_theme_constant_override("outline_size",5)
	label.reset_size()
	label.pivot_offset=label.size*.5
	label.scale=Vector2(.68,.68)
	label.add_to_group("basic_battle_motion")
	label.set_meta("float_origin",at)
	label.set_meta("float_due",Time.get_ticks_msec()*.001+delay)
	label.name="CombatNumber"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index=10
	effects.add_child(label)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label,"modulate:a",1.0,.015).set_delay(delay)
	tween.tween_property(label,"scale",Vector2(1.13,1.13),.065).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label,"scale",Vector2.ONE,.11).set_delay(delay+.065).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", label.position.y - 76, .65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(delay)
	tween.tween_property(label, "modulate:a", 0.0, .27).set_delay(delay+.38)
	tween.chain().tween_callback(label.queue_free)
	return label

func _turn_banner(turn: int, delay: float = 0.0) -> void:
	var panel := UISkin.panel(Color(1, 1, 1, .96), Color("8cb9de"), 18)
	panel.size = Vector2(330, 80)
	panel.position = Vector2((size.x - 330) * .5, 145)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := UISkin.label("第 %d 回合" % turn, 35, Color("527aa4"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(text)
	panel.modulate.a = 0
	effects.add_child(panel)
	var tween := panel.create_tween()
	if delay > 0: tween.tween_interval(delay)
	tween.tween_property(panel, "modulate:a", 1.0, .08)
	tween.tween_interval(.48)
	tween.tween_property(panel, "modulate:a", 0.0, .22)
	tween.tween_callback(panel.queue_free)

func _toast(text: String) -> void:
	if is_instance_valid(toast_label):
		toast_label.queue_free()
	toast_label = UISkin.label(text, 25, Color("8d4f70"))
	toast_label.position = Vector2(size.x * .3, 135)
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.add_child(toast_label)
	var ref := toast_label
	var tween := ref.create_tween()
	tween.tween_interval(2.2)
	tween.tween_property(ref, "modulate:a", 0.0, .3)
	tween.tween_callback(ref.queue_free)


func _show_night_rules() -> void:
	var panel := _modal("规则与状态",Vector2(1450,820))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var list := UISkin.vbox(16)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.add_child(UISkin.wrapped("全队共享生命、格挡、能量和牌堆；角色力量分别结算。正式队员最多3名；试演不增加每回合基础能量。",23))
	for entry in run.content.get("rules",{}).get("night_v1",{}).get("ui_text",[]):
		list.add_child(UISkin.label(str(entry.get("context","规则")),25,UISkin.BLUE))
		list.add_child(UISkin.wrapped(str(entry.get("text","")),22))
