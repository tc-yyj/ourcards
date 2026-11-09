extends HBoxContainer
## The row displays structured values only. Descriptions are never parsed for rules.
const ArtAssets = preload("res://scripts/ui/art_assets.gd")
signal details_requested(entries: Array, title: String)
var entries: Array = []
var capacity := 4
var owner_label := "状态"

func configure(items: Array, limit: int, title: String) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	entries=items.duplicate(true)
	capacity=maxi(1,limit)
	owner_label=title
	entries.sort_custom(func(a,b):return int(a.get("priority",99))<int(b.get("priority",99)) if int(a.get("priority",99))!=int(b.get("priority",99)) else str(a.get("id",""))<str(b.get("id","")))
	add_theme_constant_override("separation",5)
	custom_minimum_size.y=30
	var shown:=mini(entries.size(),capacity if entries.size()<=capacity else capacity-1)
	for index in range(shown):
		var entry: Dictionary=entries[index]
		var chip:=Button.new()
		chip.name="State_"+str(entry.get("id",str(index))).validate_node_name()
		chip.custom_minimum_size=Vector2(28,28)
		var tint: Color = _entry_color(entry)
		chip.add_theme_stylebox_override("normal",UISkin.box(Color.WHITE,tint.lightened(.20),6,1))
		chip.add_theme_stylebox_override("hover",UISkin.box(tint.lightened(.92),tint,6,2))
		chip.add_theme_stylebox_override("pressed",UISkin.box(tint.lightened(.80),tint,6,2))
		chip.add_theme_stylebox_override("focus",UISkin.box(Color.TRANSPARENT,tint,6,2))
		for style_name in ["normal","hover","pressed","focus"]:
			var style=chip.get_theme_stylebox(style_name).duplicate()
			style.content_margin_left=0;style.content_margin_right=0;style.content_margin_top=0;style.content_margin_bottom=0
			chip.add_theme_stylebox_override(style_name,style)
		var icon_key: String = _icon_key(str(entry.get("id", "")))
		var texture: Texture2D = ArtAssets.icon(icon_key) if icon_key != "" else null
		if texture != null:
			var glyph := TextureRect.new()
			glyph.name = "StateIcon"
			glyph.texture = texture
			glyph.modulate = tint
			glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.add_child(glyph)
			glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			glyph.offset_left = 4
			glyph.offset_top = 4
			glyph.offset_right = -4
			glyph.offset_bottom = -4
		else:
			chip.text=str(entry.get("name","状")).substr(0,1)
		chip.add_theme_font_size_override("font_size",16)
		chip.add_theme_color_override("font_color",tint)
		chip.add_theme_color_override("font_hover_color",tint)
		chip.add_theme_color_override("font_pressed_color",tint.darkened(.1))
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if entry.get("active") == false:
			chip.modulate = Color(.74,.78,.84,1)
		chip.tooltip_text=describe(entry)
		chip.pressed.connect(func():details_requested.emit(entries,owner_label))
		add_child(chip)
		var value=entry.get("charges_remaining")
		if value==null:value=entry.get("stacks")
		if value==null:value=entry.get("value")
		if value!=null and (value is int or value is float):
			var badge_back := PanelContainer.new()
			badge_back.name = "StateValueBadge"
			badge_back.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			badge_back.grow_vertical = Control.GROW_DIRECTION_BEGIN
			var badge_style := UISkin.box(tint, Color.WHITE, 5, 1)
			badge_style.content_margin_left = 3
			badge_style.content_margin_right = 3
			badge_style.content_margin_top = 0
			badge_style.content_margin_bottom = 0
			badge_back.add_theme_stylebox_override("panel", badge_style)
			badge_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.add_child(badge_back)
			badge_back.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			badge_back.offset_left = -14
			badge_back.offset_top = -12
			badge_back.offset_right = 3
			badge_back.offset_bottom = 3
			var badge:=UISkin.label(str(int(value)),11,Color.WHITE)
			badge.name="StateValue"
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
			badge_back.add_child(badge)
	if entries.size()>capacity:
		var more:=UISkin.button("+%d"%(entries.size()-shown),Color("a0aecd"),28)
		more.name="StateOverflow"
		more.custom_minimum_size=Vector2(28,28)
		more.add_theme_font_size_override("font_size",12)
		for style_name in ["normal","hover","pressed","focus"]:
			var style=more.get_theme_stylebox(style_name).duplicate()
			style.content_margin_left=0;style.content_margin_right=0;style.content_margin_top=0;style.content_margin_bottom=0
			more.add_theme_stylebox_override(style_name,style)
		more.tooltip_text="还有%d项 · 点击查看完整状态"%(entries.size()-shown)
		more.pressed.connect(func():details_requested.emit(entries,owner_label))
		add_child(more)

static func _icon_key(ident: String) -> String:
	var base := ident.split(":")[0]
	if base == "strength": return "status_strength"
	if base == "exposed": return "status_exposed"
	if base == "weaken": return "status_weaken"
	if base == "pressure": return "status_pressure"
	if base == "seal" or base == "sealed": return "status_sealed"
	if base == "counter_charges" or base == "first_counter_bonus": return "status_counter"
	if base == "cats" or base == "cat_bonus" or base == "cat_exposed": return "status_cats"
	return ""

static func _entry_color(entry: Dictionary) -> Color:
	var role_colors := {"0201101":Color("269fce"), "0202101":Color("ed5598"), "0203101":Color("ca9a35"), "0204101":Color("4eac86"), "0205101":Color("8a70b9")}
	if str(entry.get("owner_type", "team")) == "role":
		return role_colors.get(str(entry.get("owner_id", "")), Color("4788ae"))
	if str(entry.get("owner_type", "team")) == "enemy":
		return Color("dc648f") if str(entry.get("id", "")).begins_with("pressure") else Color("8c6cba")
	return Color("448da9")

static func describe(entry: Dictionary) -> String:
	var lines: Array[String]=[str(entry.get("name","状态")),str(entry.get("description",""))]
	var owner_type:=str(entry.get("owner_type","team"))
	var owner:=str(entry.get("owner_id","team"))
	var roles: Dictionary={"0201101":"灯","0202101":"爱音","0203101":"素世","0204101":"乐奈","0205101":"立希"}
	lines.append("作用对象："+(str(roles.get(owner,owner)) if owner_type=="role" else ("敌人%d"%(owner.to_int()+1) if owner_type=="enemy" else "全队")))
	for field in ["value","stacks","charges_remaining","turns_remaining"]:
		if entry.get(field)!=null:
			lines.append("%s：%s"%[{"value":"实际值","stacks":"层数","charges_remaining":"剩余次数","turns_remaining":"剩余回合"}[field],str(entry[field])])
	if entry.has("unit"):lines.append("单位："+str({"damage_per_action":"每次完整攻击的加伤预算","damage":"伤害点数","strength":"力量点数","healing":"回复生命"}.get(str(entry.unit),str(entry.unit))))
	if entry.has("expiry"):lines.append("到期："+expiry_text(str(entry.expiry)))
	if entry.has("counter_damage_queue"):lines.append("各次反击伤害："+str(entry.counter_damage_queue))
	for source in entry.get("sources",[]):
		if source is Dictionary:
			var source_text: String="来源：%s · %s"%[str(source.get("name",source.get("id","效果"))),expiry_text(str(source.get("expiry","")))]
			if source.get("value",source.get("amount"))!=null:source_text+=" · 数值%s"%str(source.get("value",source.get("amount")))
			if source.get("turns_remaining")!=null:source_text+=" · 剩余%s回合"%str(source.turns_remaining)
			lines.append(source_text)
		else:lines.append("来源："+str(source))
	return "\n".join(lines)

static func expiry_text(expiry: String) -> String:
	return str({"battle_end":"本场战斗结束","player_turn_end":"本玩家回合结束","enemy_phase_end":"本轮敌方行动全部结束后","after_enemy_phase":"本轮敌方行动全部结束后","decay_after_enemy_phase":"本轮敌方行动后衰减","after_next_enemy_phase":"下回合敌方行动结束后","next_player_turn_start":"下个玩家回合开始","next_attack":"下次攻击","next_attack_first_hit":"下次攻击首段","charges":"用尽次数后","passive":"持续生效","mixed":"按各来源分别到期"}.get(expiry,expiry))
