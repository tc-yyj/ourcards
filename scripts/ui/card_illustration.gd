extends Control
## Temporary native compositions reuse approved character masters; authored card
## illustrations remain separate assets and take precedence in CardView.

const Art = preload("res://scripts/ui/art_assets.gd")
const Proportions = preload("res://scripts/ui/role_proportions.gd")
var owners: Array = []
var accent := Color("25bde0")
var secondary := Color("ff599f")
var card_type := "skill"

func configure(ids: Array, color: Color, second: Color, type: String) -> void:
	owners = ids
	accent = color
	secondary = second
	card_type = type
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	queue_redraw()

func _draw() -> void:
	if size.x < 2 or size.y < 2: return
	draw_rect(Rect2(Vector2.ZERO,size),accent.lightened(.87))
	# The practice-room setting is shared scenery, not a claimed per-card scene.
	var room := Art.background_texture()
	if room != null:
		var ratio := maxf(size.x / room.get_width(),size.y / room.get_height())
		var dimensions := room.get_size()*ratio
		draw_texture_rect(room,Rect2((size-dimensions)*.5,dimensions),false,Color(1,1,1,.26))
	var slant := PackedVector2Array([Vector2(size.x*.52,0),Vector2(size.x*.8,0),Vector2(size.x*.45,size.y),Vector2(size.x*.17,size.y)])
	draw_colored_polygon(slant,Color(1,1,1,.32))
	for i in range(5):
		var x := size.x*.09 + i*size.x*.21
		draw_line(Vector2(x,0),Vector2(x-size.y*.35,size.y),Color(1,1,1,.17),2,true)
	var known: Array = []
	for id in owners:
		var texture := Art.role_texture(str(id))
		if texture != null: known.append({"id":str(id),"texture":texture})
	if not known.is_empty():
		var count := mini(known.size(),2)
		for i in range(count):
			var texture: Texture2D = known[i].texture
			var center_x := size.x*(.5 if count==1 else (.31 if i==0 else .72))
			Proportions.draw_bust(self,str(known[i].id),texture,center_x,size.y*.025,size.y*.76)
	else:
		_draw_equipment()
	# Clean graphic highlights keep the placeholder compositions from feeling blank.
	_spark(Vector2(size.x*.09,size.y*.26),7,Color.WHITE)
	_spark(Vector2(size.x*.89,size.y*.72),9,accent.lightened(.25))
	_spark(Vector2(size.x*.82,size.y*.14),4,secondary.lightened(.35))
	draw_line(Vector2(0,size.y-2),Vector2(size.x,size.y-2),accent.lightened(.25),4,true)

func _spark(p: Vector2,r: float,tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2(0,-r),p+Vector2(r*.28,-r*.28),p+Vector2(r,0),p+Vector2(r*.28,r*.28),p+Vector2(0,r),p+Vector2(-r*.28,r*.28),p+Vector2(-r,0),p+Vector2(-r*.28,-r*.28)]),tint)

func _draw_equipment() -> void:
	# Neutral cards use a single reusable rehearsal-equipment motif.
	var h := size.y*.72
	var w := h*.58
	var x := size.x*.5-w*.5
	var y := size.y*.13
	var panel := StyleBoxFlat.new()
	panel.bg_color=Color("344158")
	panel.border_color=Color.WHITE
	panel.set_border_width_all(3)
	panel.set_corner_radius_all(5)
	draw_style_box(panel,Rect2(x,y,w,h))
	for cy in [.30,.72]:
		var p := Vector2(x+w*.5,y+h*cy)
		var r := w*.30
		draw_circle(p,r,Color("19283c"))
		draw_arc(p,r,0,TAU,40,accent,2,true)
		draw_circle(p,r*.39,Color("63748c"))
	_spark(Vector2(size.x*.22,size.y*.63),11,accent)
	_spark(Vector2(size.x*.77,size.y*.30),8,secondary)
