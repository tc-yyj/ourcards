extends Control
## Lightweight, replaceable stage actors; all combat ownership stays in the model.

const Art = preload("res://scripts/ui/art_assets.gd")
const Proportions = preload("res://scripts/ui/role_proportions.gd")
const MotionShader = preload("res://scripts/ui/motion_shader.gd")
const SoyoPoses = preload("res://scripts/ui/soyo_pose_catalog.gd")

class ActorBody extends Control:
	var actor: Control
	func _draw() -> void:
		if is_instance_valid(actor): actor._draw_body(self)

var character: Dictionary = {}
var strength := 0
var role_id := ""
var tint := Color("78b7e8")
var motion_state := {"offset": Vector2.ZERO, "scale": Vector2.ONE, "rotation": 0.0, "flash": 0.0, "flash_color": Color.WHITE, "opacity": 1.0, "idle_enabled": true,"pose_from":"","pose_to":"","pose_mix":0.0,"form_blend":1.0,"form_cover":1.0}
var art_body: ActorBody
var _motion_material: ShaderMaterial
var presentation_form: Dictionary = {}
var form_texture: Texture2D
var form_profile: Dictionary = {}

func configure_presentation(form: Dictionary) -> void:
	presentation_form = form.duplicate(true)
	form_profile = Art.night_catalog().get("forms", {}).get(role_id, {})
	form_texture = null
	var texture_path := str(form.get("texture_path", Art.form_path(role_id)))
	if bool(form.get("active", false)) and texture_path.begins_with("res://assets/art") and ResourceLoader.exists(texture_path):
		form_texture = load(texture_path) as Texture2D
	if bool(form.get("active", false)):
		tooltip_text += "\n变身中 · " + str(form.get("remaining_text", "")) + "\n" + str(form.get("hint", ""))
		if form_texture == null: tooltip_text += "\n变身立绘待接入，当前保留可辨角色后备图。"
	queue_redraw()
	if is_instance_valid(art_body): art_body.queue_redraw()

func _ready() -> void:
	_ensure_body()
	set_process(true)

func set_motion_state(state: Dictionary) -> void:
	for key in state:
		if motion_state.has(key): motion_state[key] = state[key]
	_ensure_body()
	_apply_motion()

func _ensure_body() -> void:
	if is_instance_valid(art_body): return
	art_body = ActorBody.new()
	art_body.actor = self
	art_body.name = "ActorMotionBody"
	art_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_body.show_behind_parent = true
	_motion_material = MotionShader.create_material()
	art_body.material = _motion_material
	add_child(art_body)

func _process(_delta: float) -> void:
	_apply_motion()
	art_body.queue_redraw()

func _apply_motion() -> void:
	if not is_instance_valid(art_body): return
	art_body.size = size
	art_body.pivot_offset = Vector2(size.x * .5, size.y - 35)
	var idle := Vector2.ZERO
	if bool(motion_state.idle_enabled):
		# An absolute clock keeps breathing continuous when a combat render rebuilds us.
		var phase := float(posmod(role_id.hash(), 997)) / 997.0 * TAU
		var seconds := float(Time.get_ticks_msec()) * .001
		idle = Vector2(sin(seconds * 1.7 + phase) * .7, -(sin(seconds * 2.05 + phase) * .5 + .5) * 1.4)
	art_body.position = Vector2(motion_state.offset) + idle
	art_body.scale = Vector2(motion_state.scale)
	art_body.rotation = float(motion_state.rotation)
	MotionShader.update(_motion_material, motion_state)

func configure(data: Dictionary, current_strength: int) -> void:
	character = data
	role_id = str(data.get("id", ""))
	tint = Color(data.get("color", "#78b7e8"))
	strength = current_strength
	custom_minimum_size = Vector2(155, 265)
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = str(data.get("name", "")) + "\n个人力量 %d\n" % strength + str(data.get("description", data.get("source_description", "")))
	add_to_group("role_actors")
	_ensure_body()
	queue_redraw()
	art_body.queue_redraw()

func _draw() -> void:
	var floor_y := size.y - 35
	_ellipse(Vector2(size.x * .5, floor_y - 1), Vector2(minf(size.x * .31, 46), 7), Color(.28, .24, .35, .14))
	_ellipse(Vector2(size.x * .5, floor_y - 2), Vector2(minf(size.x * .20, 30), 4), Color(.28, .24, .35, .08))
	_draw_name_chip()

func _draw_body(canvas: Control) -> void:
	if role_id == "0203101" and (not str(motion_state.get("pose_from","")).is_empty() or not str(motion_state.get("pose_to","")).is_empty() or float(motion_state.get("form_blend",1.0)) < .999):
		SoyoPoses.draw_body(canvas,self)
		return
	_draw_default_body(canvas)

func _draw_default_body(canvas: Control) -> void:
	if form_texture != null and bool(presentation_form.get("active", false)):
		var bounds := Vector2(maxf(size.x - 6, 1), maxf(size.y - 35, 1))
		var bbox: Array = form_profile.get("alpha_bbox_xyxy", [])
		var foot: Array = form_profile.get("foot_anchor_px", [])
		if bbox.size() == 4 and foot.size() == 2:
			var factor := minf(bounds.x / maxf(1, float(bbox[2]) - float(bbox[0])), bounds.y / maxf(1, float(foot[1]) - float(bbox[1])))
			var origin := Vector2(size.x * .5 - float(foot[0]) * factor, bounds.y - float(foot[1]) * factor)
			canvas.draw_texture_rect(form_texture, Rect2(origin, form_texture.get_size() * factor), false)
			return
		var fitted := form_texture.get_size() * minf(bounds.x / form_texture.get_width(), bounds.y / form_texture.get_height())
		canvas.draw_texture_rect(form_texture, Rect2(Vector2((size.x - fitted.x) * .5, bounds.y - fitted.y), fitted), false)
		return
	var texture := Art.role_texture(role_id)
	if texture != null:
		var floor_y := size.y - 35
		Proportions.draw_in_rect(canvas, role_id, texture, Rect2(3, 0, maxf(size.x - 6, 1), floor_y))
		return
	var s := minf(size.x / 155, size.y / 275)
	var center := Vector2(size.x * .5, size.y * .5)
	var p := center - Vector2(77.5, 137.5) * s
	var ink := Color("54647c")
	var skin := Color("f9e9e0")
	var hair := tint.darkened(.32)
	if role_id == "0204101": hair = Color("dad6cf")
	if role_id == "0203101": hair = Color("ac9276")
	if role_id == "0205101": hair = Color("514d64")
	canvas.draw_set_transform(p, 0, Vector2(s, s))
	if role_id in ["0203101","0205101"]:
		canvas.draw_style_box(_shape(hair, 24), Rect2(43,44,69,120))
	canvas.draw_line(Vector2(62,185),Vector2(57,228),ink,10,true)
	canvas.draw_line(Vector2(90,185),Vector2(98,228),ink,10,true)
	canvas.draw_line(Vector2(49,230),Vector2(64,230),ink.darkened(.25),10,true)
	canvas.draw_line(Vector2(93,230),Vector2(109,230),ink.darkened(.25),10,true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(52,134),Vector2(99,134),Vector2(114,190),Vector2(42,190)]),Color("697c99"))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(52,97),Vector2(100,97),Vector2(106,146),Vector2(47,146)]),Color("f6f8fc"))
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(59,98),Vector2(76,120),Vector2(95,98)]),tint.darkened(.15))
	canvas.draw_line(Vector2(74,118),Vector2(80,145),tint,8,true)
	canvas.draw_line(Vector2(53,110),Vector2(36,148),Color("eef3fb"),14,true)
	canvas.draw_line(Vector2(98,111),Vector2(117,147),Color("eef3fb"),14,true)
	canvas.draw_circle(Vector2(36,148),7,skin)
	canvas.draw_circle(Vector2(117,147),7,skin)
	canvas.draw_circle(Vector2(77,63),34,hair)
	canvas.draw_circle(Vector2(77,69),26,skin)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(46,58),Vector2(49,32),Vector2(82,26),Vector2(107,43),Vector2(105,67),Vector2(91,51),Vector2(81,62),Vector2(69,48),Vector2(56,68)]),hair)
	canvas.draw_line(Vector2(64,71),Vector2(66,72),ink,3,true)
	canvas.draw_line(Vector2(88,71),Vector2(90,72),ink,3,true)
	if role_id == "0201101":
		canvas.draw_line(Vector2(113,148),Vector2(115,99),ink,3,true)
		canvas.draw_circle(Vector2(116,94),7,ink)
		canvas.draw_line(Vector2(113,157),Vector2(109,231),ink,3,true)
	elif role_id == "0205101":
		_ellipse(Vector2(77,160),Vector2(48,20),tint.darkened(.25),canvas)
		canvas.draw_line(Vector2(32,126),Vector2(76,154),Color("c2a88c"),4,true)
		canvas.draw_line(Vector2(123,121),Vector2(83,155),Color("c2a88c"),4,true)
	else:
		var guitar := tint.darkened(.12)
		canvas.draw_circle(Vector2(63,148),22,guitar)
		canvas.draw_circle(Vector2(81,132),17,guitar)
		canvas.draw_line(Vector2(82,129),Vector2(122,87),Color("b9a88f"),9,true)
		canvas.draw_circle(Vector2(68,142),6,ink.darkened(.25))
		canvas.draw_line(Vector2(51,158),Vector2(127,83),Color("f3e8dd"),1.4,true)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_name_chip() -> void:
	var font := get_theme_default_font()
	var text := str(character.get("name", ""))
	var font_size := 20
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width := minf(size.x - 6, maxf(88, text_width + 32))
	var chip := Rect2(Vector2((size.x - width) * .5, size.y - 31), Vector2(width, 29))
	var shadow := _shape(Color(.25,.25,.35,.13), 14)
	draw_style_box(shadow, Rect2(chip.position + Vector2(0, 3), chip.size))
	var chip_color := tint.darkened(.18 if role_id == "0203101" else .04)
	var style := _shape(chip_color, 14)
	style.border_color = Color.WHITE
	style.set_border_width_all(2)
	draw_style_box(style, chip)
	draw_string(font, Vector2((size.x - text_width) * .5, chip.position.y + 21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	if bool(presentation_form.get("active", false)):
		draw_circle(Vector2(size.x - 13, chip.position.y + 14), 7, Color("fff1a1"))

func _ellipse(at: Vector2, radius: Vector2, color: Color, canvas: CanvasItem = null) -> void:
	if canvas == null: canvas = self
	var points := PackedVector2Array()
	for n in range(40):
		var angle := n * TAU / 40
		points.append(at + Vector2(cos(angle)*radius.x,sin(angle)*radius.y))
	canvas.draw_colored_polygon(points,color)

func _shape(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	return style
