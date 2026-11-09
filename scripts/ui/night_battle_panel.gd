extends VBoxContainer
## A detached core snapshot is the only source of transformation/cat information.
const Art = preload("res://scripts/ui/art_assets.gd")
var model_id := 0
var epoch := -1
var cat_chips: Array[PanelContainer] = []

func configure(snapshot: Dictionary) -> void:
	name = "NightBattlePanel"
	add_to_group("night_battle_panels")
	model_id = int(snapshot.get("model_id", 0))
	epoch = int(snapshot.get("epoch", -1))
	cat_chips.clear()
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 7)
	for child in get_children(): child.queue_free()
	var night: Dictionary = snapshot.get("night", {})
	visible = not night.is_empty()
	if not visible: return
	var transform: Dictionary = night.get("transform", {})
	if bool(transform.get("active", false)):
		var badge := UISkin.panel(Color("fff3fa"), Color("f67eb9"), 12)
		badge.name = "SoyoTransformationBadge"
		var style := UISkin.box(Color("fff3fa"), Color("f67eb9"), 12, 2)
		style.set_content_margin_all(9)
		badge.add_theme_stylebox_override("panel", style)
		var text := UISkin.wrapped("✦ 变身中  " + str(transform.get("remaining_text", "")), 20, Color("953968"))
		badge.add_child(text)
		badge.tooltip_text = str(transform.get("hint", ""))
		add_child(badge)
	var cats: Array = night.get("cats", [])
	var has_raana := false
	for role in snapshot.get("roles", []):
		if str(role.get("id", "")) == "0204101": has_raana = true
	if cats.is_empty() and not has_raana: return
	var capacity := int(night.get("cat_capacity", 0))
	if capacity <= 0: return
	var row := UISkin.hbox(8)
	row.name = "CatSlots"
	add_child(row)
	for slot in range(capacity):
		var entry: Dictionary = {}
		for cat in cats:
			if int(cat.get("slot", -1)) == slot: entry = cat
		var chip := UISkin.panel(Color(1, 1, 1, .96), Color("a9d5bd") if not entry.is_empty() else UISkin.LINE, 11)
		chip.name = "CatSlot%d" % slot
		chip.custom_minimum_size = Vector2(184, 76)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var used := int(entry.get("used_this_turn", 0))
		var limit := int(entry.get("turn_limit", 0))
		var full := not entry.is_empty() and used >= limit
		var base_color := Color("d99853") if full else (Color("a9d5bd") if not entry.is_empty() else UISkin.LINE)
		chip.set_meta("cat_uid", int(entry.get("uid", -1)))
		chip.set_meta("base_border", base_color)
		chip.set_meta("assist_seq", -1)
		chip.set_meta("assist_active", false)
		cat_chips.append(chip)
		var skin := UISkin.box(Color(1, 1, 1, .96), base_color, 11, 2)
		skin.set_content_margin_all(8)
		chip.add_theme_stylebox_override("panel", skin)
		var text := UISkin.label("%d  %s" % [slot + 1, str(entry.get("name", "空猫槽"))], 18, Color("3b6d55") if not entry.is_empty() else UISkin.MUTED)
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var column := UISkin.vbox(1)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(text)
		if entry.has("used_this_turn") and entry.has("turn_limit"):
			var usage := UISkin.label("已用%s / 上限%s" % [entry.used_this_turn, entry.turn_limit], 15, Color("93602f") if full else UISkin.MUTED)
			usage.name = "CatUsage"
			column.add_child(usage)
			if full:
				var exhausted := UISkin.label("本回合已满", 14, Color("a86530"))
				exhausted.name = "CatQuotaFull"
				column.add_child(exhausted)
		var content := UISkin.hbox(6)
		var breed_id := str(entry.get("breed_id", entry.get("id", "")))
		var texture := Art.cat_texture(breed_id)
		if texture != null:
			var avatar := TextureRect.new()
			avatar.name = "CatBreedAvatar"
			avatar.texture = texture
			avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			avatar.custom_minimum_size = Vector2(48, 48)
			avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(avatar)
			var marker := TextureRect.new()
			marker.name = "CatFunctionMark"
			marker.texture = Art.cat_mark(breed_id)
			marker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			marker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			marker.position = Vector2(28, 27)
			marker.size = Vector2(24, 24)
			marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
			avatar.add_child(marker)
		content.add_child(column)
		chip.add_child(content)
		chip.tooltip_text = str(entry.get("name", "空猫槽")) + "\n" + str(entry.get("description", ""))
		row.add_child(chip)


func present_cat_assists(records: Array, now: float, current_model_id: int, current_epoch: int) -> void:
	for chip in cat_chips:
		if not is_instance_valid(chip) or chip.is_queued_for_deletion(): continue
		var amount := 0.0
		var sequence := -1
		if model_id == current_model_id and epoch == current_epoch:
			var uid := int(chip.get_meta("cat_uid", -1))
			for record in records:
				if uid <= 0 or int(record.cat_uid) != uid or now < float(record.start) or now >= float(record.end): continue
				var phase := (now - float(record.start)) / (float(record.end) - float(record.start))
				amount = maxf(amount, sin(PI * phase))
				sequence = maxi(sequence, int(record.seq))
		var style := chip.get_theme_stylebox("panel") as StyleBoxFlat
		style.border_color = Color(chip.get_meta("base_border")).lerp(Color("21c5e3"), amount)
		style.set_border_width_all(4 if amount > .01 else 2)
		chip.set_meta("assist_seq", sequence)
		chip.set_meta("assist_active", amount > .01)
