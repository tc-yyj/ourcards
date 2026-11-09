extends RefCounted
## Reusable presentation-only helpers; all transactions remain in RunController.

const ArtAssets = preload("res://scripts/ui/art_assets.gd")
const RoleSprite = preload("res://scripts/ui/role_sprite.gd")

static func role_sprite(role_id: String, minimum: Vector2) -> Control:
	var sprite := RoleSprite.new()
	sprite.configure(role_id)
	sprite.custom_minimum_size = minimum
	return sprite

static func texture(texture_value: Texture2D, minimum: Vector2, mode: int = TextureRect.STRETCH_KEEP_ASPECT_CENTERED) -> TextureRect:
	var view := TextureRect.new()
	view.texture = texture_value
	view.custom_minimum_size = minimum
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = mode
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view

static func eyebrow(text: String) -> Label:
	var label := UISkin.label(text, 17, UISkin.BLUE)
	label.add_theme_constant_override("outline_size", 0)
	return label

static func section(parent: VBoxContainer, title: String) -> void:
	var row := UISkin.hbox(10)
	parent.add_child(row)
	var mark := ColorRect.new()
	mark.color = UISkin.PINK
	mark.custom_minimum_size = Vector2(4, 24)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	row.add_child(UISkin.label(title, 25))

static func scene_panel(title: String, subtitle: String = "") -> PanelContainer:
	var panel := UISkin.panel(Color.WHITE, Color("dfe9f1"), 22)
	panel.custom_minimum_size.x = 620
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var layout := UISkin.vbox(16)
	panel.add_child(layout)
	var scene := texture(ArtAssets.background_texture(), Vector2(0, 350), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	scene.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var crop := Control.new()
	crop.clip_contents = true
	crop.custom_minimum_size = Vector2(0, 350)
	crop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(crop)
	crop.add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_child(eyebrow("A LITTLE BREAK  /  旅程片段"))
	layout.add_child(UISkin.wrapped(title, 30))
	if not subtitle.is_empty(): layout.add_child(UISkin.wrapped(subtitle, 21, UISkin.MUTED))
	return panel
