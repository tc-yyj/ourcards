extends PanelContainer

const ArtAssets = preload("res://scripts/ui/art_assets.gd")
const CardIllustration = preload("res://scripts/ui/card_illustration.gd")

signal chosen(index: int)
signal hover_started(card_data: Dictionary)
signal hover_ended

var index := -1
var card_data: Dictionary = {}
var accent := Color("8fa4ba")
var playable := true
var compact := false
var hover_tween: Tween
var mouse_down := false
var dragged := false
var content_column: VBoxContainer
var title_label: Label
var body_label: Label
var type_line: Label
var art_label: Label
var art_holder: Control
var art_texture: TextureRect
var cost_label: Label
var fit_pending := false
var fan_managed := false
var footer_label: Label
var secondary_accent := Color("39c7eb")
var base_card_height := 304.0
var hovered := false
var frame_style: StyleBoxFlat
static var heavy_font: SystemFont

const ROLE_COLORS := {"0201101":Color("33b9df"), "0202101":Color("ff559d"), "0203101":Color("f4b12b"), "0204101":Color("7dc58b"), "0205101":Color("a98ddb")}

func configure(data: Dictionary, card_index: int, color: Color, can_play: bool = true, is_compact: bool = false) -> void:
	card_data = data
	index = card_index
	accent = color
	playable = can_play
	compact = is_compact
	_build()

func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	custom_minimum_size = Vector2(264, 326) if not compact else Vector2(250, 326)
	base_card_height = custom_minimum_size.y
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var owners: Array = card_data.get("owner_ids", [])
	var is_link := bool(card_data.get("special_link", false)) or owners.size() > 1
	var is_negative := bool(card_data.get("battle_negative", false))
	secondary_accent = ROLE_COLORS.get(str(owners[1]), accent) if owners.size() > 1 else accent
	if heavy_font == null:
		heavy_font = SystemFont.new()
		heavy_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
		heavy_font.font_weight = 700
	var card_style := UISkin.box(Color("fffefe"), accent, 13, 3)
	frame_style = card_style
	card_style.content_margin_left = 11
	card_style.content_margin_right = 11
	card_style.content_margin_top = 7
	card_style.content_margin_bottom = 8
	card_style.shadow_color = Color(0.16, 0.30, 0.44, 0.19)
	card_style.shadow_size = 5
	card_style.shadow_offset = Vector2(0, 4)
	add_theme_stylebox_override("panel", card_style)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = str(card_data.get("name", "")) + "\n" + str(card_data.get("description", card_data.get("source_description", "")))
	if is_link:
		tooltip_text += "\n特殊连携卡 · 卡牌升级与角色升阶独立。"
	if is_negative:
		tooltip_text += "\n本场负面牌 · 战斗结束后清除，不进入永久牌组或奖励。"
	if not str(card_data.get("transformed_from", "")).is_empty():
		tooltip_text += "\n变身替换自：" + str(card_data.transformed_from)
	var display_tags: Array = card_data.get("display_tags", [])
	if not display_tags.is_empty():
		var tag_names: Array[String] = []
		for tag in display_tags: tag_names.append(str(tag))
		tooltip_text += "\n" + " · ".join(tag_names)
	for line in card_data.get("tooltip_lines", []):
		if not str(line).is_empty(): tooltip_text += "\n" + str(line)
	if bool(card_data.get("temporary", false)):
		tooltip_text += "\n战斗生成：仅在本场战斗内有效。" if bool(card_data.get("generated",false)) else "\n临时借用：招募对应角色可转正保留，升级状态一并保留；否则离开位面时归还。"
	var v := UISkin.vbox(5)
	content_column = v
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var head := UISkin.hbox(6)
	head.custom_minimum_size.y = 50 if not compact else 43
	v.add_child(head)
	var cost_ring := PanelContainer.new()
	cost_ring.name = "CostRing"
	cost_ring.custom_minimum_size = Vector2(50, 50) if not compact else Vector2(43, 43)
	cost_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ring_style := UISkin.box(Color.WHITE, Color("ff4c9a"), 23, 3)
	ring_style.shadow_color = Color("b9ecfa")
	ring_style.shadow_size = 1
	ring_style.shadow_offset = Vector2(-2,2)
	ring_style.content_margin_left = 0
	ring_style.content_margin_right = 0
	ring_style.content_margin_top = 0
	ring_style.content_margin_bottom = 0
	cost_ring.add_theme_stylebox_override("panel", ring_style)
	head.add_child(cost_ring)
	var cost_value = card_data.get("cost", 1)
	var no_play_cost := cost_value == null or (is_negative and not bool(card_data.get("playable", true)))
	var cost := UISkin.label("—" if no_play_cost else str(int(cost_value)), 29, UISkin.INK)
	cost_label = cost
	cost.add_theme_font_override("font", heavy_font)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_ring.add_child(cost)
	# Runtime definitions may encode the standard upgrade only in the + name.
	var upgraded_title := bool(card_data.get("upgraded", false)) or bool(card_data.get("preview_upgraded", false)) or str(card_data.get("name", "")).ends_with("+")
	var title := UISkin.wrapped(str(card_data.get("name", "卡牌")), 22 if not compact else 20, Color("218547") if upgraded_title else Color("263653"))
	title.add_theme_font_override("font",heavy_font)
	title_label = title
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	var type_name: String = {"attack":"攻击", "skill":"技能", "power":"能力"}.get(str(card_data.get("type", "skill")), "卡牌")
	if is_negative: type_name = "负面"
	art_holder=Control.new()
	art_holder.name="IllustrationWindow"
	art_holder.clip_contents=true
	art_holder.custom_minimum_size.y=132.0 if compact else 140.0
	art_holder.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	v.add_child(art_holder)
	var art_back := Panel.new()
	art_back.add_theme_stylebox_override("panel", UISkin.box(accent.lightened(.88), accent.lightened(.68), 8, 1))
	art_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_holder.add_child(art_back)
	art_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var temporary_art := CardIllustration.new()
	temporary_art.name="MotherArtComposition"
	temporary_art.configure(owners,accent,secondary_accent,str(card_data.get("type","skill")))
	art_holder.add_child(temporary_art)
	temporary_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_texture=TextureRect.new()
	art_texture.name="IllustrationTexture"
	art_texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art_texture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_texture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art_holder.add_child(art_texture)
	art_texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_texture.texture = ArtAssets.card_texture(card_data)
	if art_texture.texture != null and (str(art_texture.texture.resource_path).begins_with("res://assets/art_night005/") or str(art_texture.texture.resource_path).begins_with("res://assets/art_soyo_20261108/") or str(art_texture.texture.resource_path).begins_with("res://assets/art_soyo_card_ref_20261108_v02/") or str(art_texture.texture.resource_path).begins_with("res://assets/art_other_card_ref_20261109_v04/")):
		# Preserve all delivered face/hand/focal bounds, including the parfait glass
		# at the lower image edge. Letterbox rather than silently crop delivered framing.
		art_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	temporary_art.visible = art_texture.texture == null
	if art_texture.texture != null and art_texture.texture.get_height() > art_texture.texture.get_width():
		# Character mother art remains intact until authored card illustrations exist.
		art_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var emblem := UISkin.label("♪", 54, accent.lightened(.3))
	art_label = emblem
	emblem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emblem.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	emblem.visible=false
	art_holder.add_child(emblem)
	emblem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := UISkin.wrapped(str(card_data.get("description", card_data.get("source_description", ""))), 18 if compact else 20, Color("293b58"))
	body_label = body
	# Keep rotated illustration clipping from drawing through the rules text.
	var rules_back := UISkin.box(Color("fffefe"), Color.TRANSPARENT, 0, 0)
	rules_back.set_content_margin_all(0)
	body.add_theme_stylebox_override("normal", rules_back)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var foot_row := UISkin.hbox(4)
	foot_row.custom_minimum_size.y=23
	v.add_child(foot_row)
	var type_color: Color = {"攻击":Color("f34291"),"技能":Color("0ca7cf"),"能力":Color("9773d1")}.get(type_name,accent)
	var kind_prefix := "连携 · " if is_link else ("本场 · " if is_negative else "")
	var type_label := UISkin.label("◆ " + kind_prefix + str(type_name), 13, type_color.darkened(.08))
	type_label.add_theme_font_override("font",heavy_font)
	var type_badge := UISkin.box(type_color.lightened(.89),Color.TRANSPARENT,8,0)
	type_badge.set_content_margin_all(0)
	type_badge.content_margin_left=7
	type_badge.content_margin_right=7
	type_label.add_theme_stylebox_override("normal",type_badge)
	type_line = type_label
	type_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_row.add_child(type_label)
	var temporary_label := "战斗生成" if bool(card_data.get("generated",false)) else "临时借用"
	var footer_text := "已升级" if card_data.get("upgraded", false) else (temporary_label if card_data.get("temporary", false) else "")
	if card_data.get("preview_upgraded", false):
		footer_text = "升级后预览"
	if bool(card_data.get("temporary", false)):
		if bool(card_data.get("preview_upgraded", false)):
			footer_text = "临时 · 升级预览"
		elif bool(card_data.get("upgraded", false)):
			footer_text = temporary_label + " · 已升级"
	if not compact and index >= 0 and index < 9:
		footer_text = "[%d]  " % (index + 1) + footer_text
	if not str(card_data.get("transformed_from", "")).is_empty():
		footer_text = "变身替换"
	if is_negative:
		footer_text = "战后清除"
	var foot := UISkin.label(footer_text, 11, accent.darkened(.36))
	foot.add_theme_font_override("font",heavy_font)
	footer_label = foot
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot_row.add_child(foot)
	modulate = Color.WHITE
	if not playable:
		modulate = Color(.72, .76, .84, 1)
	if not mouse_entered.is_connected(_hover.bind(true)): mouse_entered.connect(_hover.bind(true))
	if not mouse_exited.is_connected(_hover.bind(false)): mouse_exited.connect(_hover.bind(false))
	if not gui_input.is_connected(_on_input): gui_input.connect(_on_input)
	_set_ignore(v)
	if not resized.is_connected(_schedule_fit): resized.connect(_schedule_fit)
	queue_redraw()
	_schedule_fit()

func _draw() -> void:
	if size.x < 20 or size.y < 30: return
	# Two ticket edges carry both owners without an ownership banner over the art.
	draw_rect(Rect2(4,11,size.x-8,41),accent.lightened(.96))
	draw_line(Vector2(4, 28), Vector2(4, size.y - 27), accent, 4.0, true)
	draw_line(Vector2(size.x - 4, 28), Vector2(size.x - 4, size.y - 27), secondary_accent, 4.0, true)
	for y in range(63,int(size.y-43),7):
		draw_line(Vector2(3,y),Vector2(7,y),Color(1,1,1,.82),2,true)
	# A perforated stub and tiny concert ticks are part of the approved ticket frame.
	for x in range(14,int(size.x-12),7):
		draw_line(Vector2(x,size.y-33),Vector2(x+3,size.y-33),accent.lightened(.57),1,true)
	for i in range(3):
		draw_circle(Vector2(size.x-13-i*6,13),1.4,secondary_accent.lightened(.14))
	for side in [0.0, size.x]:
		draw_circle(Vector2(side, size.y - 34), 5.0, Color("f5fbff"))
		draw_arc(Vector2(side, size.y - 34), 5.0, -PI * .5 if side == 0.0 else PI * .5, PI * .5 if side == 0.0 else PI * 1.5, 12, accent if side == 0.0 else secondary_accent, 1.0, true)
	if bool(card_data.get("special_link", false)) or card_data.get("owner_ids", []).size() > 1:
		# A paired corner mark distinguishes special links without restoring the
		# ownership/portrait row removed by the user's approved card structure.
		draw_line(Vector2(size.x - 28, 7), Vector2(size.x - 14, 7), accent, 3, true)
		draw_line(Vector2(size.x - 14, 7), Vector2(size.x - 4, 7), secondary_accent, 3, true)
	if bool(card_data.get("battle_negative", false)):
		for x in range(12, int(size.x - 12), 12):
			draw_line(Vector2(x, size.y - 5), Vector2(x + 6, size.y - 5), Color("85739e"), 2, true)
	if hovered and playable:
		draw_style_box(_hover_frame(),Rect2(Vector2(-2,-2),size+Vector2(4,4)))

func _hover_frame() -> StyleBoxFlat:
	var frame:=UISkin.box(Color.TRANSPARENT,Color("ff78b6"),15,2)
	frame.shadow_color=Color(1,.35,.65,.16)
	frame.shadow_size=9
	frame.set_content_margin_all(0)
	return frame

func _schedule_fit() -> void:
	queue_redraw()
	if fit_pending: return
	fit_pending = true
	_fit_to_height.call_deferred()

func _fit_to_height() -> void:
	if not is_inside_tree():
		fit_pending = false
		return
	await get_tree().process_frame
	# Rules use real CJK metrics. Normal cards retain a large picture; longer rules
	# yield some art height before the card itself is allowed to grow.
	var full_art_height: float = 132.0 if compact else 140.0
	for art_height in [full_art_height,112.0,96.0,80.0,64.0,54.0]:
		if not is_inside_tree() or is_queued_for_deletion():fit_pending=false;return
		if content_column.get_combined_minimum_size().y+24<=base_card_height+1:break
		art_holder.custom_minimum_size.y=float(art_height)
		await get_tree().process_frame
	for pass_index in range(3):
		if not is_inside_tree() or is_queued_for_deletion():
			fit_pending = false
			return
		if content_column.get_combined_minimum_size().y + 24 <= base_card_height + 1:
			break
		title_label.add_theme_font_size_override("font_size", 19-pass_index)
		body_label.add_theme_font_size_override("font_size", 17-pass_index)
		content_column.add_theme_constant_override("separation",4 if pass_index==0 else 3)
		await get_tree().process_frame
	if content_column.get_combined_minimum_size().y+24>base_card_height+1:
		# Overlong authored text keeps its full content. Gallery containers can scroll;
		# hand/tooltips retain the complete description instead of cutting conditions.
		custom_minimum_size.y=content_column.get_combined_minimum_size().y+24
	# A freely positioned fan does not receive a Container's automatic shrink after
	# the text settles. Return the card to its intended size once fitting completes.
	if fan_managed and is_inside_tree() and not is_queued_for_deletion():
		size = custom_minimum_size
	fit_pending = false

func _set_ignore(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_ignore(child)

func _hover(active: bool) -> void:
	if not is_inside_tree():
		return
	hovered = active
	queue_redraw()
	if fan_managed:
		if active: hover_started.emit(card_data)
		else: hover_ended.emit()
		return
	if hover_tween:
		hover_tween.kill()
	pivot_offset = size * .5
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "scale", Vector2(1.035, 1.035) if active else Vector2.ONE, .12)
	z_index = 8 if active else 0
	if active:
		hover_started.emit(card_data)

func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			mouse_down = true
			dragged = false
		elif mouse_down:
			mouse_down = false
			if not dragged:
				chosen.emit(index)
		accept_event()

func _get_drag_data(_at_position: Vector2) -> Variant:
	if not playable or compact:
		return null
	dragged = true
	var preview := UISkin.panel(Color.WHITE, accent)
	preview.custom_minimum_size = Vector2(190, 85)
	preview.add_child(UISkin.wrapped(str(card_data.get("name", "卡牌")), 23))
	set_drag_preview(preview)
	return {"hand_index": index, "instance_uid":card_data.get("instance_uid", -1)}

func _make_custom_tooltip(for_text: String) -> Object:
	var panel := UISkin.panel(Color("f8fbff"), accent, 16)
	panel.custom_minimum_size.x = 460
	var v := UISkin.vbox(12)
	panel.add_child(v)
	var parts := for_text.split("\n", true, 1)
	v.add_child(UISkin.label(parts[0], 28, accent.darkened(.3)))
	var sections: Array = card_data.get("tooltip_sections", [])
	if not sections.is_empty():
		for section in sections:
			if not section is Dictionary: continue
			var group := UISkin.vbox(5)
			var heading := UISkin.label(str(section.get("title", "效果")), 23, UISkin.BLUE.darkened(.2))
			group.add_child(heading)
			var explanation := UISkin.wrapped(str(section.get("text", "")), 22)
			explanation.custom_minimum_size.x = 420
			explanation.size.x = 420
			group.add_child(explanation)
			v.add_child(group)
		if parts.size() > 1:
			var description := str(card_data.get("description", card_data.get("source_description", "")))
			var extra := str(parts[1]).trim_prefix(description).strip_edges()
			if not extra.is_empty():
				var notes := UISkin.wrapped(extra, 21, UISkin.MUTED)
				notes.custom_minimum_size.x = 420
				v.add_child(notes)
		return panel
	if parts.size() > 1:
		var rules := UISkin.wrapped(parts[1], 23)
		rules.custom_minimum_size.x = 420
		rules.size.x = 420
		v.add_child(rules)
	return panel
