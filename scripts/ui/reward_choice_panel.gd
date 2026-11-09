extends VBoxContainer
## A single shared selection budget: the core owns and commits the reward.
const CardView = preload("res://scripts/ui/card_view.gd")

signal chosen(index: int, option_id: String)
signal skipped

var submitted := false
var views: Array[Control] = []
var skip_button: Button

func configure(entries: Array) -> void:
	name = "RewardChoicePanel"
	add_theme_constant_override("separation", 20)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var special: Array = entries.filter(func(entry): return str(entry.option.get("kind", "")) == "special_combo")
	var regular: Array = entries.filter(func(entry): return str(entry.option.get("kind", "")) != "special_combo")
	add_child(UISkin.wrapped("所有选项共选一张，或全部跳过。" if not special.is_empty() else "选择一张卡牌加入牌组，也可以跳过。", 22, UISkin.MUTED))
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(center)
	var sections := UISkin.hbox(32)
	center.add_child(sections)
	var ordinary := UISkin.vbox(14)
	ordinary.name = "RegularRewardSection"
	ordinary.add_child(UISkin.label("常规选牌", 25))
	var row := UISkin.hbox(18)
	row.name = "RewardCards"
	ordinary.add_child(row)
	sections.add_child(ordinary)
	for entry in regular: _add_card(row, entry, special.is_empty())
	if not special.is_empty():
		var paper := UISkin.panel(Color("fff7fb"), Color("f58fbf"), 18)
		paper.name = "SpecialComboRewardSection"
		sections.add_child(paper)
		var column := UISkin.vbox(14)
		paper.add_child(column)
		column.add_child(UISkin.label("✦ 特殊连携", 26, Color("ae3d75")))
		column.add_child(UISkin.wrapped("与常规卡共用本次选择", 18, UISkin.MUTED))
		for entry in special:
			var display_entry: Dictionary = entry.duplicate(true)
			display_entry.card["special_link"] = true
			_add_card(column, display_entry, false)
	skip_button = UISkin.button("全部跳过" if not special.is_empty() else "跳过选牌", UISkin.BLUE, 58)
	skip_button.name = "SkipRewardButton"
	skip_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	skip_button.custom_minimum_size.x = 260
	skip_button.pressed.connect(_skip)
	add_child(skip_button)

func _add_card(parent: Control, entry: Dictionary, wide: bool) -> void:
	var view := CardView.new()
	view.name = "RewardCard%d" % int(entry.index)
	view.configure(entry.card, int(entry.index), entry.get("accent", UISkin.BLUE), true, true)
	view.custom_minimum_size = Vector2(320, 450) if wide else Vector2(280, 390)
	var option_id := str(entry.option.get("option_id", entry.option.get("id", "")))
	view.chosen.connect(_choose.bind(option_id))
	views.append(view)
	parent.add_child(view)

func _lock() -> void:
	submitted = true
	for view in views: view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(skip_button): skip_button.disabled = true

func _choose(index: int, option_id: String) -> void:
	if submitted: return
	_lock()
	chosen.emit(index, option_id)

func _skip() -> void:
	if submitted: return
	_lock()
	skipped.emit()
