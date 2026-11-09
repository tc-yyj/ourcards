extends Control

const Art = preload("res://scripts/ui/art_assets.gd")
const MotionShader = preload("res://scripts/ui/motion_shader.gd")

class EnemyBody extends Control:
	var actor: Control
	func _draw() -> void:
		if is_instance_valid(actor): actor._draw_body(self)

var enemy_id := ""
var tint := Color("7184a3")
var art_region := Rect2()
var motion_state := {"offset": Vector2.ZERO, "scale": Vector2.ONE, "rotation": 0.0, "flash": 0.0, "flash_color": Color.WHITE, "opacity": 1.0, "idle_enabled": false}
var art_body: EnemyBody
var _motion_material: ShaderMaterial

func _ready() -> void:
	_ensure_body()
	_apply_motion()

func set_motion_state(state: Dictionary) -> void:
	for key in state:
		if motion_state.has(key): motion_state[key] = state[key]
	_ensure_body()
	_apply_motion()

func _ensure_body() -> void:
	if is_instance_valid(art_body): return
	art_body = EnemyBody.new()
	art_body.actor = self
	art_body.name = "EnemyMotionBody"
	art_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motion_material = MotionShader.create_material()
	art_body.material = _motion_material
	add_child(art_body)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_instance_valid(art_body):
		_apply_motion()
		art_body.queue_redraw()

func _apply_motion() -> void:
	if not is_instance_valid(art_body): return
	art_body.size = size
	art_body.pivot_offset = Vector2(size.x * .5, size.y - 3)
	art_body.position = Vector2(motion_state.offset)
	art_body.scale = Vector2(motion_state.scale)
	art_body.rotation = float(motion_state.rotation)
	MotionShader.update(_motion_material, motion_state)
	art_body.queue_redraw()

func configure(id: String) -> void:
	enemy_id = id
	custom_minimum_size = Vector2(160, 180)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var texture := Art.enemy_texture(enemy_id)
	if texture != null:
		art_region = Rect2(texture.get_image().get_used_rect())
	_ensure_body()
	_apply_motion()

func _draw_body(canvas: Control) -> void:
	var texture := Art.enemy_texture(enemy_id)
	if texture != null:
		var source := art_region if art_region.has_area() else Rect2(Vector2.ZERO, texture.get_size())
		var available := size - Vector2(12, 4)
		var fitted := source.size * minf(available.x / source.size.x, available.y / source.size.y)
		# Fit the visible cutout, so its transparent master canvas cannot shrink it.
		canvas.draw_texture_rect_region(texture, Rect2(Vector2((size.x-fitted.x)*.5,size.y-fitted.y-3), fitted), source)
		return
	var s := minf(size.x / 180.0, size.y / 190.0)
	var p := Vector2((size.x - 220*s)*.5,size.y-154*s)
	var dark := tint.darkened(.35)
	var pale := Color("e2ebf5")
	if enemy_id == "0502101":
		var case_color := Color("34394b")
		var pink := Color("e975ac")
		canvas.draw_style_box(_style(Color("202637"), 10), Rect2(p + Vector2(61, 3) * s, Vector2(100, 144) * s))
		canvas.draw_style_box(_style(case_color, 6), Rect2(p + Vector2(68, 10) * s, Vector2(86, 130) * s))
		canvas.draw_line(p+Vector2(74,10)*s,p+Vector2(147,10)*s,Color("758092"),2*s,true)
		for pos in [Vector2(110, 48), Vector2(110, 105)]:
			canvas.draw_circle(p + pos * s, 24 * s, Color("212634"))
			canvas.draw_circle(p + pos * s, 19 * s, Color("44495c"))
			canvas.draw_arc(p + pos * s, 18 * s, 0, TAU, 40, pink, 3 * s,true)
			canvas.draw_circle(p + pos * s, 10 * s, Color("202637"))
			canvas.draw_arc(p + pos * s, 9 * s, 0, TAU, 32, Color("8994b5"), 1.5 * s,true)
			canvas.draw_arc(p + (pos+Vector2(-3,-4)) * s, 3 * s, PI, TAU, 12, Color("f8dbea"), 1.5*s,true)
		for screw in [Vector2(75,17),Vector2(146,17),Vector2(75,133),Vector2(146,133)]:
			canvas.draw_circle(p+screw*s,1.5*s,Color("b7c1d6"))
		for side in [-1,1]:
			canvas.draw_line(p+Vector2(110+side*30,148)*s,p+Vector2(110+side*30,151)*s,Color("242937"),5*s,true)
		for side in [-1, 1]:
			canvas.draw_arc(p+Vector2(110+side*59,77)*s,15*s, -PI*.34 if side>0 else PI*.66, PI*.34 if side>0 else PI*1.34,12,pink,2*s,true)
	else:
		# Full-body silhouettes keep the remaining prototypes grounded on stage.
		for side in [-1,1]:
			canvas.draw_line(p+Vector2(110+side*17,128)*s,p+Vector2(110+side*22,150)*s,dark,13*s,true)
			canvas.draw_line(p+Vector2(110+side*23,150)*s,p+Vector2(110+side*34,151)*s,dark.darkened(.18),9*s,true)
			canvas.draw_line(p+Vector2(110+side*35,94)*s,p+Vector2(110+side*47,124)*s,dark,14*s,true)
		canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(62, 137) * s, p + Vector2(74, 88) * s, p + Vector2(111, 76) * s, p + Vector2(148, 88) * s, p + Vector2(160, 137) * s]), dark)
		canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(91, 89) * s, p + Vector2(110, 124) * s, p + Vector2(129, 89) * s]), pale)
		canvas.draw_circle(p + Vector2(110, 56) * s, 29 * s, tint)
		if enemy_id == "0501101":
			canvas.draw_style_box(_style(pale, 10), Rect2(p + Vector2(79, 43) * s, Vector2(62, 25) * s))
			for x in [96, 124]:
				canvas.draw_circle(p + Vector2(x, 54) * s, 4 * s, dark)
			canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(96, 86) * s, p + Vector2(110, 94) * s, p + Vector2(96, 101) * s]), Color("e89bb9"))
			canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(124, 86) * s, p + Vector2(110, 94) * s, p + Vector2(124, 101) * s]), Color("e89bb9"))
		elif enemy_id == "0501102":
			canvas.draw_circle(p+Vector2(110,56)*s,34*s,Color("3b3d59"))
			canvas.draw_circle(p+Vector2(110,56)*s,29*s,Color("a8bad9"))
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(85,43)*s,p+Vector2(109,29)*s,p+Vector2(135,61)*s,p+Vector2(116,82)*s]),Color("d1dff1"))
			canvas.draw_arc(p + Vector2(110, 56) * s, 34 * s, 0, TAU, 48, Color("bda9d8"), 3 * s,true)
			canvas.draw_line(p + Vector2(82, 36) * s, p + Vector2(136, 76) * s, Color("f1f8ff"), 3 * s,true)
			canvas.draw_line(p + Vector2(114, 27) * s, p + Vector2(90, 81) * s, Color("edf6ff"), 2 * s,true)
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(98,89)*s,p+Vector2(110,96)*s,p+Vector2(98,102)*s]),Color("aa85bd"))
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(122,89)*s,p+Vector2(110,96)*s,p+Vector2(122,102)*s]),Color("aa85bd"))
			canvas.draw_line(p+Vector2(105,100)*s,p+Vector2(96,132)*s,Color("cbd6e6"),2*s,true)
			canvas.draw_line(p+Vector2(115,100)*s,p+Vector2(123,132)*s,Color("cbd6e6"),2*s,true)
			canvas.draw_circle(p+Vector2(110,119)*s,2*s,Color("dce6f2"))
		elif enemy_id == "0503101":
			canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(81, 31) * s, p + Vector2(88, 8) * s, p + Vector2(111, 22) * s, p + Vector2(132, 8) * s, p + Vector2(140, 31) * s]), Color("dc8fab"))
			canvas.draw_line(p + Vector2(153, 91) * s, p + Vector2(171, 63) * s, dark, 6 * s)
			canvas.draw_circle(p + Vector2(174, 58) * s, 9 * s, Color("dc8fab"))
		elif enemy_id == "0503102":
			canvas.draw_line(p + Vector2(146, 105) * s, p + Vector2(175, 47) * s, dark, 4 * s)
			canvas.draw_line(p + Vector2(176, 46) * s, p + Vector2(189, 19) * s, Color("b3a4d4"), 3 * s)
			canvas.draw_line(p + Vector2(91, 55) * s, p + Vector2(128, 55) * s, pale, 4 * s)
		else:
			canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(75, 34) * s, p + Vector2(84, 13) * s, p + Vector2(137, 13) * s, p + Vector2(146, 34) * s]), pale)
			canvas.draw_line(p + Vector2(78, 36) * s, p + Vector2(141, 36) * s, dark, 6 * s)
			canvas.draw_circle(p + Vector2(111, 25) * s, 5 * s, Color("d2b776"))
			canvas.draw_arc(p + Vector2(175, 86) * s, 20 * s, 0, TAU, 32, tint, 4 * s)
			canvas.draw_line(p + Vector2(156, 86) * s, p + Vector2(194, 86) * s, tint, 3 * s)
			canvas.draw_line(p + Vector2(175, 67) * s, p + Vector2(175, 105) * s, tint, 3 * s)

func _style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style
