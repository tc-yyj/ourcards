extends VBoxContainer
const EnemyEmblem = preload("res://scripts/ui/enemy_emblem.gd")
const StatusRow = preload("res://scripts/ui/status_row.gd")
const Art = preload("res://scripts/ui/art_assets.gd")
signal selected(index: int)
signal card_dropped(hand_index: int, enemy_index: int, expected_uid: Variant)
signal state_details_requested(entries: Array, title: String)
var index := 0
var accent := Color("e77a9a")
var active_target := false
var art_view: Control
func configure(enemy: Dictionary, enemy_index: int, active: bool, structured_states: Array = [], action_damage_budget: bool = false) -> void:
	index = enemy_index
	active_target = active
	custom_minimum_size = Vector2(170, 278)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 4)
	var v := UISkin.vbox(4)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(v)
	var intent: Dictionary = enemy.get("intent", {})
	var intent_text := str(intent.get("name", "准备行动"))
	var op := str(intent.get("op", ""))
	var amount := int(intent.get("display_amount", intent.get("amount", 0)))
	var damage_vector: Array=intent.get("damage_vector",[])
	if op in ["attack", "mimic"]:
		if not damage_vector.is_empty():
			var parts: Array[String]=[]
			for damage in damage_vector:parts.append(str(int(damage)))
			var all_equal:=damage_vector.all(func(value):return int(value)==int(damage_vector[0]))
			var expression:=str(int(damage_vector[0]))+("×%d"%damage_vector.size() if damage_vector.size()>1 else "") if all_equal else "+".join(parts)
			intent_text=expression
		else:
			var hits := maxi(1,int(intent.get("hits",1)))
			var first := maxi(0,amount-int(enemy.get("weaken",0)))
			intent_text="%d"%first
			if hits > 1:
				intent_text += ("×%d" % hits) if first==amount else ("+%d" % amount + ("×%d" % (hits-1) if hits>2 else ""))
	elif amount > 0:
		intent_text = "%d" % amount if op == "block" else intent_text + "  %d" % amount
	if op == "seal":
		intent_text = "封锁%s · %d回合" % [{"skill":"技能", "attack":"攻击", "power":"能力"}.get(str(intent.get("card_type", "skill")), "卡牌"), int(intent.get("duration", 1))]
	if not str(intent.get("display_text", "")).is_empty():
		intent_text = str(intent.display_text)
	var intent_color := Color("ee5597") if op in ["attack", "mimic"] else Color("40b0d3")
	var badge := UISkin.panel(Color.WHITE, intent_color.lightened(.35), 16)
	badge.name="EnemyIntentBadge"
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var badge_style:=UISkin.box(Color.WHITE,intent_color.lightened(.35),16,2)
	badge_style.content_margin_left=8;badge_style.content_margin_right=8
	badge_style.content_margin_top=4;badge_style.content_margin_bottom=4
	badge_style.shadow_color=Color(.30,.30,.38,.07)
	badge_style.shadow_size=3
	badge_style.shadow_offset=Vector2(0,2)
	badge.add_theme_stylebox_override("panel",badge_style)
	var intent_column:=UISkin.hbox(5)
	badge.add_child(intent_column)
	var intent_glyph := TextureRect.new()
	intent_glyph.texture = Art.icon("battle" if op in ["attack", "mimic"] else ("shield" if op == "block" else "music"))
	intent_glyph.modulate = intent_color
	intent_glyph.custom_minimum_size = Vector2(18,22)
	intent_glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	intent_glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	intent_column.add_child(intent_glyph)
	var short_text := ("攻击 " if op in ["attack", "mimic"] else ("护盾 " if op == "block" else "")) + intent_text
	# Only split the authoritative display string for layout; never infer a target.
	var detail_text := ""
	if short_text.contains("→"):
		var lines := short_text.split("→", true, 1)
		short_text = str(lines[0]).strip_edges()
		detail_text = "→ " + str(lines[1]).strip_edges()
	var values := UISkin.vbox(2)
	values.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intent_column.add_child(values)
	var il := UISkin.label(short_text, 19, intent_color.darkened(.12))
	il.name="EnemyIntentValue"
	il.clip_text = true
	il.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	il.custom_minimum_size.x = 118
	il.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	values.add_child(il)
	if not detail_text.is_empty():
		var detail := UISkin.label(detail_text, 17, intent_color.darkened(.16))
		detail.name = "EnemyIntentDetail"
		detail.clip_text = true
		detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		detail.custom_minimum_size.x = 118
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		values.add_child(detail)
	badge.tooltip_text = str(intent.get("name", "行动")) + "\n" + ("攻击我方共享生命，先由共享格挡抵挡。" if op in ["attack","mimic"] else ("为自己获得格挡。" if op == "block" else "该效果将在敌方阶段结算。"))
	if not str(intent.get("description", "")).is_empty():
		badge.tooltip_text += "\n" + str(intent.description)
	if not str(intent.get("display_text", "")).is_empty():
		badge.tooltip_text += "\n" + str(intent.display_text)
	if int(intent.get("pressure_start",0))>0:
		var action_budget:=action_damage_budget or not damage_vector.is_empty() or structured_states.any(func(state):return str(state.get("unit",""))=="damage_per_action")
		badge.tooltip_text += ("\n演出升温：第%d回合起，整次攻击加伤预算每回合+%d；当前+%d。\n预算按整次攻击分配；当前意图已计入。" if action_budget else "\n演出升温：第%d回合起，每回合升温%d层；当前%d层。\n升温提高攻击强度，意图已包含升温与阵容修正。") % [int(intent.pressure_start),int(intent.get("pressure_per_turn",1)),int(intent.get("pressure",0))]
	if int(enemy.get("weaken",0))>0:
		badge.tooltip_text += "\n下次攻击的首段减伤%d，%s后续段伤害不变。" % [int(enemy.weaken),"意图已计入；" if op in ["attack","mimic"] else "将在下次攻击时生效；"]
	if not damage_vector.is_empty():badge.tooltip_text+="\n逐段伤害已包含首段减伤；总伤害%d。"%int(intent.get("total_damage",0))
	if intent.has("phase_name"):
		badge.tooltip_text += "\n当前阶段："+str(intent.phase_name)
		if not bool(intent.get("phase_active",false)):
			badge.tooltip_text += "\n生命降至%d%%及以下，于下个玩家回合开始切换阶段；当前已展示的意图保持不变。" % roundi(float(intent.get("phase_threshold",.5))*100)
	tooltip_text = str(enemy.get("name","对手"))+"\n"+badge.tooltip_text
	v.add_child(badge)
	var silhouette := EnemyEmblem.new()
	art_view=silhouette
	silhouette.configure(str(enemy.get("id", "")))
	silhouette.custom_minimum_size = Vector2(160, 180)
	v.add_child(silhouette)
	silhouette.resized.connect(queue_redraw)
	v.sort_children.connect(queue_redraw)
	var enemy_name := UISkin.label(str(enemy.get("short_name", enemy.get("name", "对手"))), 20, Color("34445e"))
	enemy_name.name = "EnemyName"
	enemy_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_name.clip_text = true
	enemy_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	enemy_name.tooltip_text = str(enemy.get("name", "对手"))
	var name_style := UISkin.box(Color(1,1,1,.94), accent.lightened(.6), 8, 1)
	name_style.content_margin_left = 5
	name_style.content_margin_right = 5
	name_style.content_margin_top = 1
	name_style.content_margin_bottom = 1
	enemy_name.add_theme_stylebox_override("normal", name_style)
	v.add_child(enemy_name)
	var health:=UISkin.progress(float(enemy.get("hp", 0)), float(enemy.get("max_hp", 1)), Color("ef5c9c"), 22)
	health.name="EnemyHealthBar"
	var health_back := UISkin.box(Color("ffebf3"),Color.WHITE,11,2)
	health_back.set_content_margin_all(0)
	var health_fill := UISkin.box(Color("ef5c9c"),Color.TRANSPARENT,11,0)
	health_fill.set_content_margin_all(0)
	health.add_theme_stylebox_override("background",health_back)
	health.add_theme_stylebox_override("fill",health_fill)
	v.add_child(health)
	var status := UISkin.label("%s / %s" % [enemy.get("hp", 0), enemy.get("max_hp", 1)], 15, Color.WHITE)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_shadow_color",Color("b13b76"))
	status.add_theme_constant_override("shadow_offset_y",1)
	status.name="EnemyHealthValue"
	health.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var statuses: Array[String] = []
	if int(enemy.get("block", 0)) > 0:
		statuses.append("格挡 %d" % int(enemy.get("block", 0)))
	if int(enemy.get("exposed", 0)) > 0:
		statuses.append("看破 %d · +%d%%" % [int(enemy.get("exposed", 0)), int(enemy.get("exposed", 0)) * 20])
	if int(enemy.get("weaken", 0)) > 0:
		statuses.append("首段减伤 %d" % int(enemy.get("weaken", 0)))
	var status_line:=UISkin.wrapped("  ".join(statuses),14,Color("60779c"))
	status_line.name="EnemyStatusLine"
	status_line.visible=not statuses.is_empty() and structured_states.is_empty()
	status_line.max_lines_visible=2
	status_line.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	status_line.clip_text=true
	v.add_child(status_line)
	if not structured_states.is_empty():
		var state_row:=StatusRow.new()
		state_row.name="EnemyStatusRow"
		state_row.configure(structured_states,4,str(enemy.get("name","敌人"))+" · 状态")
		state_row.alignment = BoxContainer.ALIGNMENT_CENTER
		state_row.details_requested.connect(func(items,title):state_details_requested.emit(items,title))
		v.add_child(state_row)
	if not statuses.is_empty():tooltip_text+="\n当前状态："+"；".join(statuses)
	_set_ignore(v)
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	gui_input.connect(_input_enemy)
	queue_redraw()
func _draw() -> void:
	var foot:=Vector2(size.x*.5,216)
	if is_instance_valid(art_view) and art_view.size.y>0:
		foot=get_global_transform().affine_inverse()*(art_view.get_global_transform()*Vector2(art_view.size.x*.5,art_view.size.y-8))
	draw_ellipse(foot,45,7,Color(.25,.25,.35,.13),true)
	if active_target:
		draw_ellipse(foot,55,10,Color(1,.37,.64,.10),true)
		var ring := PackedVector2Array()
		for step in range(49):
			var angle := TAU * step / 48
			ring.append(foot + Vector2(cos(angle)*55, sin(angle)*10))
		draw_polyline(ring,Color("f45c9d"),2.0,true)
		draw_circle(foot + Vector2(-55,0),3,Color.WHITE)
		draw_circle(foot + Vector2(55,0),3,Color.WHITE)
func _set_ignore(node: Node) -> void:
	for child in node.get_children():
		if child.get_script()==StatusRow:continue
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_ignore(child)
func _input_enemy(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		selected.emit(index)
		accept_event()
func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("hand_index")
func _drop_data(_position: Vector2, data: Variant) -> void:
	card_dropped.emit(int(data.get("hand_index", 0)), index, data.get("instance_uid", -1))
func _make_custom_tooltip(for_text: String) -> Object:
	var panel := UISkin.panel(Color("f8fbff"),Color("abbdd4"),14)
	panel.custom_minimum_size.x = 580
	var rules := UISkin.wrapped(for_text,22)
	rules.custom_minimum_size.x = 540
	rules.size.x = 540
	panel.add_child(rules)
	return panel
