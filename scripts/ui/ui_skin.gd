extends RefCounted
class_name UISkin

const INK = Color("30364f")
const MUTED = Color("7c829b")
const PINK = Color("fa4e99")
const BLUE = Color("29bbe0")
const BG = Color("fbfcff")
const PAPER = Color("fffdf7")
const LINE = Color("d5eaf2")
const Art = preload("res://scripts/ui/art_assets.gd")
const PaperPanel = preload("res://scripts/ui/ui_paper_panel.gd")
static var _bold_font: SystemFont

static func bold_font() -> Font:
	if _bold_font == null:
		_bold_font = SystemFont.new()
		_bold_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Arial"])
		_bold_font.font_weight = 700
	return _bold_font

static func box(color: Color = Color.WHITE, border: Color = LINE, radius: int = 18, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	if width > 0 and radius >= 12 and color.a > .85:
		s.shadow_color = Color(.20, .35, .46, .08)
		s.shadow_size = 5
		s.shadow_offset = Vector2(0, 3)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 15
	s.content_margin_bottom = 15
	return s

static func label(text: String, size: int = 24, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if size >= 28:
		l.add_theme_font_override("font", bold_font())
	return l

static func wrapped(text: String, size: int = 23, color: Color = INK) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func _button_styles(accent: Color, primary: bool = false) -> Dictionary:
	var normal := box(accent if primary else Color.WHITE, accent.darkened(.08) if primary else accent.lightened(.62), 12, 1)
	normal.border_width_bottom = 3
	normal.shadow_color = Color(accent, .14 if primary else .08)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0, 2)
	var hover := box(accent.lightened(.07) if primary else accent.lightened(.90), accent, 12, 2)
	hover.border_width_bottom = 3
	var pressed := box(accent.darkened(.10), accent.darkened(.10), 12, 2)
	pressed.shadow_size = 0
	var disabled := box(Color("f1f2f7"), Color("e2e6ee"), 12, 1)
	disabled.shadow_size = 0
	var focus := box(Color.TRANSPARENT, BLUE.darkened(.05), 12, 2)
	focus.set_expand_margin_all(3)
	return {"normal": normal, "hover": hover, "pressed": pressed, "disabled": disabled, "focus": focus}

static func _style_button(b: Button, accent: Color, primary: bool = false) -> void:
	var styles := _button_styles(accent, primary)
	for key in styles:
		b.add_theme_stylebox_override(key, styles[key])
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_font_override("font", bold_font())
	b.add_theme_color_override("font_color", Color.WHITE if primary else INK)
	b.add_theme_color_override("font_hover_color", Color.WHITE if primary else accent.darkened(.18))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("99a5b4"))
	b.add_theme_color_override("font_focus_color", Color.WHITE if primary else INK)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func button(text: String, accent: Color = BLUE, height: float = 58) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = height
	_style_button(b, accent, accent.is_equal_approx(PINK))
	return b

static func primary_button(text: String, accent: Color = PINK, height: float = 58) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = height
	_style_button(b, accent, true)
	return b

static func icon_button(key: String, tooltip: String = "", dimension: float = 48) -> Button:
	var b := button("", BLUE, dimension)
	b.custom_minimum_size.x = dimension
	b.icon = Art.ink_icon(key)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", int(dimension * .48))
	b.tooltip_text = tooltip
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.set_content_margin_all(10)
		b.add_theme_stylebox_override(state, style)
	return b

static func panel(color: Color = Color.WHITE, border: Color = LINE, radius: int = 18) -> PanelContainer:
	var p := PaperPanel.new()
	p.accents_visible = radius >= 14 and color.a > .8
	p.add_theme_stylebox_override("panel", box(color, border, radius))
	return p

static func vbox(gap: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v

static func hbox(gap: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h

static func progress(value: float, maximum: float, tint: Color, height: float = 16) -> ProgressBar:
	var p := ProgressBar.new()
	p.custom_minimum_size.y = height
	p.max_value = maxf(maximum, 1)
	p.value = value
	p.show_percentage = false
	var background := box(Color("eaf1f7"), Color("eaf1f7"), 8, 0)
	var fill := box(tint, tint, 8, 0)
	for style in [background, fill]:
		style.set_content_margin_all(0)
	p.add_theme_stylebox_override("background", background)
	p.add_theme_stylebox_override("fill", fill)
	return p

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 24
	for type in ["Label", "RichTextLabel", "CheckButton", "CheckBox", "LineEdit", "OptionButton"]:
		t.set_color("font_color", type, INK)
		t.set_color("font_disabled_color", type, Color("99a5b4"))
		t.set_font_size("font_size", type, 24)
	for type in ["CheckButton", "CheckBox", "OptionButton"]:
		for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(state, type, INK)
	for key in _button_styles(BLUE):
		t.set_stylebox(key, "Button", _button_styles(BLUE)[key])
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", BLUE.darkened(.18))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("99a5b4"))
	t.set_font("font", "Button", bold_font())
	t.set_stylebox("panel", "PanelContainer", box())
	var tooltip := box(PAPER, BLUE.lightened(.48), 12)
	tooltip.shadow_color = Color(.16, .24, .34, .12)
	tooltip.shadow_size = 7
	t.set_stylebox("panel", "TooltipPanel", tooltip)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font_size("font_size", "TooltipLabel", 21)
	t.set_stylebox("normal", "LineEdit", box(Color.WHITE, LINE, 12))
	t.set_stylebox("focus", "LineEdit", box(Color("f5fdff"), BLUE, 12, 2))
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", PINK)
	t.set_color("selection_color", "LineEdit", Color("d4f1fa"))
	var slider_track := box(Color("e2edf3"), Color.TRANSPARENT, 4, 0)
	slider_track.set_content_margin_all(3)
	var slider_fill := box(PINK, Color.TRANSPARENT, 4, 0)
	slider_fill.set_content_margin_all(3)
	t.set_stylebox("slider", "HSlider", slider_track)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)
	var knob_image := Image.new()
	knob_image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22"><circle cx="11" cy="11" r="9" fill="#f45191" stroke="white" stroke-width="3"/></svg>')
	var knob := ImageTexture.create_from_image(knob_image)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	var scroll := box(Color("edf2f6"), Color.TRANSPARENT, 5, 0)
	scroll.set_content_margin_all(3)
	var grabber := box(Color("bddce7"), Color.TRANSPARENT, 5, 0)
	grabber.set_content_margin_all(5)
	var grabber_hover := box(BLUE.lightened(.28), Color.TRANSPARENT, 5, 0)
	grabber_hover.set_content_margin_all(5)
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, scroll)
		t.set_stylebox("grabber", type, grabber)
		t.set_stylebox("grabber_highlight", type, grabber_hover)
		t.set_stylebox("grabber_pressed", type, grabber_hover)
	t.set_stylebox("panel", "TabContainer", box(Color.WHITE, LINE, 14))
	var selected_tab := box(Color("fff1f7"), PINK.lightened(.42), 10, 1)
	selected_tab.border_width_top = 3
	t.set_stylebox("tab_selected", "TabContainer", selected_tab)
	t.set_stylebox("tab_unselected", "TabContainer", box(Color("f0f9fc"), LINE, 10))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color("e4f7fd"), BLUE.lightened(.5), 10))
	t.set_font("font", "TabContainer", bold_font())
	t.set_color("font_selected_color", "TabContainer", PINK.darkened(.13))
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	return t
