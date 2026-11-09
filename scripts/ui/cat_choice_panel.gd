extends VBoxContainer
## The panel emits an intent. Only the core can replace or discard a cat.
const Art = preload("res://scripts/ui/art_assets.gd")

signal action_requested(request: Dictionary)

var view_state: Dictionary = {}
var choice: Dictionary = {}
var submitted := false
var buttons: Array[Button] = []

func configure(snapshot: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	buttons.clear()
	submitted = false
	view_state = snapshot.duplicate(true)
	choice = snapshot.get("night", {}).get("pending_cat", {})
	if choice.is_empty(): choice = snapshot.get("pending_choice", {})
	name = "CatReplacementPanel"
	add_theme_constant_override("separation", 18)
	var incoming: Dictionary = choice.get("incoming", {})
	add_child(UISkin.label(str(choice.get("title", "选择猫咪")), 30, Color("3b6d55")))
	if not incoming.is_empty():
		add_child(UISkin.wrapped(str(incoming.get("name", "")) + "  " + str(incoming.get("description", "")), 23))
	add_child(UISkin.wrapped(str(choice.get("prompt", "")), 23, UISkin.MUTED))
	var source: Dictionary = snapshot.get("pending_card", {})
	var source_lines: Array = source.get("tooltip_lines", [])
	if not source_lines.is_empty():
		var hint := UISkin.wrapped("\n".join(source_lines), 21, UISkin.INK)
		hint.name = "PendingSourceCardHint"
		hint.tooltip_text = "\n".join(source_lines)
		add_child(hint)
	var row := UISkin.hbox(18)
	add_child(row)
	for option in choice.get("options", []):
		if not option is Dictionary: continue
		var slot := int(option.get("slot", -2))
		if slot < 0: continue
		var cat: Dictionary = {}
		if str(choice.get("mode", "replace")) != "breed":
			for current in snapshot.get("night", {}).get("cats", []):
				if int(current.get("slot", -1)) == slot: cat = current
		var title := str(option.get("label", "第%d槽 · %s" % [slot + 1, str(cat.get("name", "猫咪"))]))
		var button := UISkin.button(title, Color("6eb893"), 110)
		button.name = "ReplaceCatSlot%d" % slot
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.x = 220
		var breed_id := str(option.get("breed_id", cat.get("breed_id", cat.get("id", ""))))
		button.icon = Art.cat_texture(breed_id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 48)
		button.tooltip_text = str(option.get("description", cat.get("description", "")))
		if cat.has("used_this_turn") and cat.has("turn_limit"):
			button.tooltip_text += "\n本槽本回合已用%s / 上限%s" % [cat.used_this_turn, cat.turn_limit]
		button.pressed.connect(_choose.bind(slot))
		buttons.append(button)
		row.add_child(button)
	if bool(choice.get("allow_decline", false)):
		var skip := UISkin.button(str(choice.get("decline_label", "放弃新猫，本牌其他效果照常结算。")), UISkin.BLUE, 62)
		skip.name = "DeclineIncomingCat"
		skip.pressed.connect(_choose.bind(-1))
		buttons.append(skip)
		add_child(skip)
	if bool(choice.get("allow_cancel", false)):
		var cancel := UISkin.button(str(choice.get("cancel_label", "取消出牌，不支付费用。")), UISkin.BLUE, 62)
		cancel.name = "CancelCatChoice"
		cancel.pressed.connect(_submit.bind("cancel_choice", -1))
		buttons.append(cancel)
		add_child(cancel)

func _choose(slot: int) -> void:
	_submit("choose_cat", slot)

func _submit(action: String, slot: int) -> void:
	if submitted: return
	var request := {"action":action, "slot":slot, "choice_id":str(choice.get("choice_id", ""))}
	for token in ["model_id", "epoch", "turn", "sequence"]:
		request[token] = view_state.get(token, -1)
	submitted = true
	for button in buttons: button.disabled = true
	action_requested.emit(request)

func show_response(response: Dictionary) -> void:
	if bool(response.get("accepted", false)): return
	# Refresh from the returned authoritative state before permitting another
	# attempt. Never replay stale tokens or decide the pending choice locally.
	var refreshed: Dictionary = response.get("state", {})
	if not refreshed.is_empty(): configure(refreshed)
	var reason := UISkin.wrapped(str(response.get("reason", "画面已更新，请重新选择。")), 22, Color("b34873"))
	reason.name = "CatChoiceResponse"
	add_child(reason)
