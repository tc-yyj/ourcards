extends Control

const Art = preload("res://scripts/ui/art_assets.gd")
var battle := false
var tick := 0.0
var room_material: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	resized.connect(_update_canvas_size)
	var room_shader := Shader.new()
	room_shader.code = "shader_type canvas_item; uniform float vivid = 0.0; uniform float canvas_height = 1080.0; varying float local_y; void vertex() { local_y = VERTEX.y; } void fragment() { vec4 source = texture(TEXTURE, UV) * COLOR; float value = dot(source.rgb, vec3(0.2126, 0.7152, 0.0722)); source.rgb = mix(vec3(value), source.rgb, 1.0 + vivid * 0.28); source.rgb = clamp(source.rgb * (1.0 + vivid * 0.045), vec3(0.0), vec3(1.0)); float wash = smoothstep(canvas_height * 0.62, canvas_height, local_y) * 0.88 * vivid; source.rgb = mix(source.rgb, vec3(1.0, 0.995, 0.99), wash); COLOR = source; }"
	room_material = ShaderMaterial.new()
	room_material.shader = room_shader
	material = room_material
	_update_canvas_size()
	set_process(true)

func _update_canvas_size() -> void:
	if room_material != null:
		room_material.set_shader_parameter("canvas_height", maxf(size.y, 1.0))
	queue_redraw()

func _process(delta: float) -> void:
	tick += delta
	# Redraw when changing mode; this backdrop has no moving distractions.
	if battle != bool(get_meta("last_battle", not battle)):
		set_meta("last_battle", battle)
		room_material.set_shader_parameter("vivid", 1.0 if battle else 0.0)
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("fbfcff"))
	if battle:
		var art := Art.background_texture()
		if art != null:
			var scale_factor := maxf(size.x / art.get_width(), size.y / art.get_height())
			var fitted := art.get_size() * scale_factor
			draw_texture_rect(art, Rect2((size - fitted) * .5, fitted), false)
			# Keep the room colourful; the hand gets a separate, soft paper wash.
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, .08))
			_draw_ribbon(Vector2(size.x - 132, size.y - 44), .14)
			return
	# Shared bright paper backdrop for map, roster, rooms and modal screens.
	draw_colored_polygon(PackedVector2Array([
		Vector2(size.x * .69, 0), Vector2(size.x, 0), Vector2(size.x, size.y * .54)
	]), Color("e8f9fe"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, size.y * .77), Vector2(size.x * .38, size.y), Vector2(0, size.y)
	]), Color("fff0f7"))
	for x in range(24, int(size.x), 40):
		for y in range(24, int(size.y), 40):
			draw_circle(Vector2(x, y), 1.0, Color(.45, .66, .77, .14))
	_draw_ribbon(Vector2(size.x - 110, 54), .35)
	_draw_note(Vector2(34, 224), Color(.16, .73, .88, .25), .9)
	_draw_note(Vector2(size.x - 37, size.y * .58), Color(.98, .31, .60, .25), 1.15)
	draw_line(Vector2(0, size.y - 5), Vector2(size.x * .25, size.y - 5), Color("fa4e99"), 3)
	draw_line(Vector2(size.x * .25 + 5, size.y - 5), Vector2(size.x * .53, size.y - 5), Color("29bbe0"), 3)

func _draw_ribbon(at: Vector2, alpha: float) -> void:
	for n in range(7):
		var from := at + Vector2(n * 15 - 48, -24)
		var tint := Color("29bbe0") if n % 3 != 1 else Color("fa4e99")
		tint.a = alpha
		draw_line(from, from + Vector2(-40, 40), tint, 7, true)

func _draw_note(at: Vector2, tint: Color, scale_factor: float) -> void:
	draw_set_transform(at, -.18, Vector2.ONE * scale_factor)
	draw_line(Vector2(5, 8), Vector2(5, -13), tint, 2.6, true)
	draw_line(Vector2(5, -13), Vector2(15, -9), tint, 3, true)
	draw_circle(Vector2.ZERO + Vector2(1, 9), 5, tint)
	draw_set_transform(Vector2.ZERO)
