extends Control
## Small, transparent action accents. No input, gameplay state, or random calls.

var kind := "impact"
var tint := Color("4fc2e0")
var secondary := Color("ff68ac")
var direction := Vector2.RIGHT
var span := Vector2.ZERO
var variation := 0
var duration := .4
var delay := 0.0
var radius := 42.0
var elapsed := 0.0

func configure(effect_kind: String, color: Color, at: Vector2, wait: float = 0.0, size_radius: float = 42.0, options: Dictionary = {}) -> void:
	kind = effect_kind
	tint = color
	position = at
	delay = maxf(0.0, wait)
	radius = clampf(size_radius, 6.0, 84.0)
	elapsed = 0.0
	direction = Vector2.RIGHT
	span = Vector2.ZERO
	variation = clampi(int(options.get("variant", 0)), 0, 1)
	duration = float({"shield":.38, "heal":.5, "bond":.38, "impact":.24, "slash":.28, "cast":.44, "power":.58, "link":.34,"soyo_wave":.32,"soyo_transform":.46,"soyo_kick_trail":.24,"soyo_impact":.22}.get(kind, .32))
	var incoming_direction = options.get("direction", Vector2.RIGHT)
	if incoming_direction is Vector2 and incoming_direction.length_squared() > .001:
		direction = incoming_direction.normalized()
	var incoming_secondary = options.get("secondary", Color("ff68ac") if tint.g > .6 else Color("52d4eb"))
	if incoming_secondary is Color:
		secondary = incoming_secondary
	var incoming_span = options.get("span", Vector2.ZERO)
	if incoming_span is Vector2:
		span = incoming_span.limit_length(520.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("basic_battle_motion")
	z_index = 8

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= delay + duration:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	if elapsed < delay: return
	var t := clampf((elapsed - delay) / duration, 0.0, 1.0)
	# The response is visible on the impact frame, then leaves the actor readable.
	var opacity := (1.0 - smoothstep(.08, 1.0, t)) * .92
	match kind:
		"soyo_wave": _draw_soyo_wave(t,opacity)
		"soyo_transform": _draw_soyo_transform(t,opacity)
		"soyo_kick_trail": _draw_soyo_trail(t,opacity)
		"soyo_impact": _draw_soyo_impact(t,opacity)
		"slash": _draw_slash(t, opacity)
		"cast": _draw_cast(t, opacity)
		"power": _draw_power(t, opacity)
		"link": _draw_link(t, opacity)
		"shield": _draw_shield(t, opacity)
		"heal": _draw_heal(t, opacity)
		"bond": _draw_bond(t, opacity)
		_: _draw_impact(t, opacity)

func _draw_soyo_wave(t: float, opacity: float) -> void:
	for ring in range(2):
		var r := radius*(.5+t*.5-ring*.16)
		_ellipse(Vector2(0,-8*t),Vector2(r,r*.28),_alpha(tint,opacity*.5),1.3)
	for index in range(3):
		var at := Vector2((index-1)*radius*.5,-radius*(.12+t*.5))
		draw_circle(at,2,_alpha(tint,opacity*.7))
		draw_line(at,at+Vector2(0,-9),_alpha(tint,opacity*.7),1.1,true)

func _draw_soyo_transform(t: float, opacity: float) -> void:
	var r := radius*(.64+.18*sin(t*PI))
	_ellipse(Vector2.ZERO,Vector2(r,r*.75),_alpha(tint,opacity*.65),1.5)
	for index in range(5):
		var angle := TAU*index/5.0-.5*PI+t*.28
		var center := Vector2(cos(angle)*r,sin(angle)*r*.75)
		for petal in range(5):
			var a := TAU*petal/5.0
			draw_circle(center+Vector2(cos(a),sin(a))*3.8,3.1,_alpha(secondary,opacity*.65))
		draw_circle(center,2.3,_alpha(tint,opacity*.8))

func _draw_soyo_trail(t: float, opacity: float) -> void:
	for index in range(3):
		var y := float(index-1)*7.0
		var start := Vector2(-radius*(.8-t*.3),y)
		var finish := Vector2(radius*(.35+t*.25),y*.3)
		draw_line(start,finish,_alpha(tint,opacity*(.65-.12*index)),2.0-index*.35,true)

func _draw_soyo_impact(t: float, opacity: float) -> void:
	var r:=radius*(.3+.7*t)
	for index in range(4):
		var angle:=TAU*index/4.0+.25
		var ray:=Vector2(cos(angle),sin(angle))
		draw_line(ray*r*.35,ray*r,_alpha(tint,opacity*.8),2.0,true)
	draw_circle(Vector2.ZERO,4*(1-t),Color(1,1,.9,opacity*.8))

func _draw_slash(t: float, opacity: float) -> void:
	var side := direction.orthogonal() * (-1.0 if variation == 1 else 1.0)
	var sweep := .72 + .28 * (1.0 - pow(1.0 - t, 3.0))
	for pass_index in range(2):
		var r := radius * (1.0 - .26 * pass_index)
		var offset := direction * (t * radius * .22 - pass_index * radius * .12)
		var a := -direction * r * .92 - side * r * .66 + offset
		var b := direction * r * 1.04 - side * r * .98 + offset
		var c := direction * r * .92 + side * r * .34 + offset
		var d := direction * r * .1 + side * r * .84 + offset
		var points := PackedVector2Array()
		for i in range(17):
			points.append(_bezier(a, b, c, d, float(i) / 16.0 * sweep))
		var line_color := tint if pass_index == 0 else secondary
		for i in range(1, points.size()):
			var f := float(i) / float(points.size() - 1)
			var width := (.65 + sin(f * PI) * 2.8) * (1.0 - t * .5)
			draw_line(points[i-1], points[i], Color(1,1,1,opacity*.8), width + 2.2, true)
			draw_line(points[i-1], points[i], _alpha(line_color, opacity), width, true)
	for i in range(3):
		var at := direction * radius * (.16 + .32 * i + t * .48) + side * radius * (.5 - .42 * i)
		_diamond(at, (3.8 - i * .55) * (1.0 - t*.68), _alpha(tint.lerp(secondary, float(i)*.5), opacity))

func _draw_cast(t: float, opacity: float) -> void:
	var lift := 1.0 - pow(1.0 - t, 2.0)
	_ellipse(Vector2(0, radius*.52), Vector2(radius*(.65+.2*t), radius*.18), _alpha(tint, opacity*.58), 2.0)
	for i in range(4):
		var phase := float(i) / 3.0
		var at := Vector2((phase-.5)*radius*1.28 + sin(i*2.2)*radius*.08, radius*(.2 - lift*(.76+.2*phase)))
		var note_color := tint.lerp(secondary, phase)
		var note_radius := 2.5 + float(i%2)*.6
		draw_circle(at, note_radius+1.1, Color(1,1,1,opacity*.75), true)
		draw_circle(at, note_radius, _alpha(note_color, opacity), true)
		var stem := at + Vector2(note_radius*.7, -radius*.23)
		draw_line(at + Vector2(note_radius*.7,0), stem, _alpha(note_color, opacity), 1.8, true)
		draw_line(stem, stem + Vector2(radius*.12,radius*.055), _alpha(note_color, opacity), 1.8, true)

func _draw_power(t: float, opacity: float) -> void:
	var rise := 1.0 - pow(1.0-t, 2.0)
	for i in range(2):
		var ring_color := tint if i == 0 else secondary
		var y := radius*(.48 - rise*(.8+i*.18))
		var ring_radius := Vector2(radius*(.62+.25*t-i*.08), radius*.19)
		_ellipse(Vector2(0,y), ring_radius, Color(1,1,1,opacity*.65), 3.6)
		_ellipse(Vector2(0,y), ring_radius, _alpha(ring_color, opacity*.78), 1.8)
	for i in range(5):
		var phase := float(i) / 4.0
		var x := (phase-.5)*radius*1.55
		var y := radius*(.36-rise*(.72+.22*sin(i*1.7)))
		var length := radius*(.15+.1*sin(i*1.8))*(1.0-t*.4)
		var color := tint.lerp(secondary, phase)
		draw_line(Vector2(x,y), Vector2(x,y-length), Color(1,1,1,opacity*.55), 4, true)
		draw_line(Vector2(x,y), Vector2(x,y-length), _alpha(color,opacity*.85), 1.8, true)

func _draw_link(t: float, opacity: float) -> void:
	var end := span if span.length_squared() > 1.0 else direction * radius * 2.0
	var arch := Vector2(0, -clampf(end.length()*.14, 12.0, 48.0))
	var control_a := end / 3.0 + arch
	var control_b := end * (2.0/3.0) + arch
	var last := Vector2.ZERO
	for i in range(1, 25):
		var f := float(i) / 24.0
		var at := _bezier(Vector2.ZERO, control_a, control_b, end, f)
		draw_line(last, at, Color(1,1,1,opacity*.58), 4.2, true)
		draw_line(last, at, _alpha(tint.lerp(secondary,f),opacity*.82), 1.8, true)
		last = at
	var progress := clampf(t*1.45, 0.0, 1.0)
	var pulse := _bezier(Vector2.ZERO,control_a,control_b,end,progress)
	draw_circle(pulse, 4.2*(1.0-t*.35), Color(1,1,1,opacity*.9), true)
	draw_circle(pulse, 2.7*(1.0-t*.35), _alpha(tint.lerp(secondary,progress),opacity), true)
	for i in range(2):
		var at := Vector2.ZERO if i == 0 else end
		var color := tint if i == 0 else secondary
		draw_arc(at, 4.2+t*3.0, 0, TAU, 16, _alpha(color,opacity*.7), 1.4, true)

func _draw_shield(t: float, opacity: float) -> void:
	var r := radius * (.9 + .1 * (1.0-pow(1.0-t, 3.0)))
	var points := PackedVector2Array([Vector2(-r*.65,-r*.72), Vector2(0,-r), Vector2(r*.65,-r*.72), Vector2(r*.57,r*.25), Vector2(0,r*.76), Vector2(-r*.57,r*.25)])
	draw_colored_polygon(points, _alpha(tint, opacity*.075))
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(1,1,1,opacity*.84), 4.2, true)
	draw_polyline(outline, _alpha(tint,opacity), 2.0, true)
	draw_line(Vector2(-r*.55,-r*.65),Vector2(0,-r*.88),Color(1,1,1,opacity*.88),2.8,true)
	for i in range(3):
		var angle := -.85 + i * 2.1
		var at := Vector2(cos(angle),sin(angle))*radius*(.92+t*.45)
		_diamond(at, 2.6*(1.0-t*.7), _alpha(tint,opacity*.7))

func _draw_heal(t: float, opacity: float) -> void:
	for i in range(5):
		var phase := float(i) / 4.0
		var at := Vector2((phase-.5)*radius*1.45, radius*.32 - (1.0-pow(1.0-t,2.0))*radius*(.8+.18*sin(i*2.1)))
		var fade := opacity*(.7+.3*sin(phase*PI))
		var r := 2.8 + float(i%2)*.6
		if i%2 == 0:
			_cross(at, r+1.2, Color(1,1,1,fade*.75), 3.6)
			_cross(at, r, _alpha(tint,fade), 1.8)
		else:
			draw_circle(at,r+1.1,Color(1,1,1,fade*.7),true)
			draw_circle(at,r,_alpha(tint,fade),true)
	_ellipse(Vector2(0,radius*.4),Vector2(radius*(.52+.3*t),radius*.16),_alpha(tint,opacity*.4),1.6)

func _draw_bond(t: float, opacity: float) -> void:
	var r := radius * (.4 + (1.0-pow(1.0-t,2.0))*.65)
	draw_circle(Vector2.ZERO, radius*.15*(1.0-t), _alpha(tint, opacity*.42), true)
	draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color(1,1,1,opacity*.65), 3.4*(1.0-t)+1.0, true)
	draw_arc(Vector2.ZERO, r, 0, TAU, 32, _alpha(tint,opacity*.82), 1.7, true)

func _draw_impact(t: float, opacity: float) -> void:
	var spread := radius * (.55 + (1.0-pow(1.0-t,2.0))*.6)
	for i in range(5):
		var angle := i*TAU/5.0+.18
		var ray := Vector2(cos(angle),sin(angle))
		var a := ray*spread*.63
		var b := ray*spread
		draw_line(a,b,Color(1,1,1,opacity*.8),3.9*(1.0-t*.4),true)
		draw_line(a,b,_alpha(tint,opacity),1.8,true)
	_diamond(direction*radius*.1, 4.6*(1.0-t), Color(1,1,1,opacity*.82))

func _ellipse(at: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in range(33):
		var angle := float(i)*TAU/32.0
		points.append(at+Vector2(cos(angle)*radii.x,sin(angle)*radii.y))
	draw_polyline(points,color,width,true)

func _diamond(at: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array([at+Vector2(0,-r),at+Vector2(r*.65,0),at+Vector2(0,r),at+Vector2(-r*.65,0)])
	draw_colored_polygon(points,color)

func _cross(at: Vector2, r: float, color: Color, width: float) -> void:
	draw_line(at-Vector2(r,0),at+Vector2(r,0),color,width,true)
	draw_line(at-Vector2(0,r),at+Vector2(0,r),color,width,true)

func _bezier(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var u := 1.0-t
	return a*u*u*u + b*3.0*u*u*t + c*3.0*u*t*t + d*t*t*t

func _alpha(color: Color, opacity: float) -> Color:
	return Color(color, color.a*clampf(opacity,0.0,1.0))
