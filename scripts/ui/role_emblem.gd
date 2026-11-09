extends Control

const Art = preload("res://scripts/ui/art_assets.gd")

var role_id := ""
var tint := Color("78b7e8")

func configure(character: Dictionary, dimension: int) -> void:
	role_id = str(character.get("id", ""))
	tint = Color(character.get("color", "#78b7e8"))
	custom_minimum_size = Vector2(dimension, dimension)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = str(character.get("name", "")) + "\n" + str(character.get("description", character.get("source_description", "")))

func _draw() -> void:
	var d := minf(size.x, size.y)
	var s := d / 100.0
	var center := size * .5
	draw_circle(center, d * .48, tint.lightened(.82))
	draw_arc(center, d * .47, 0, TAU, 64, tint.lightened(.2), maxf(1, s))
	var portrait := Art.portrait_texture(role_id)
	if portrait != null:
		var portrait_size := Vector2.ONE * d * .92
		draw_texture_rect(portrait, Rect2(center - portrait_size * .5, portrait_size), false)
		return
	var ink := tint.darkened(.29)
	var origin := center - Vector2(50, 50) * s
	if role_id == "0201101":
		draw_style_box(_box(ink, 11), Rect2(origin + Vector2(37, 17) * s, Vector2(26, 40) * s))
		draw_arc(origin + Vector2(50, 44) * s, 21 * s, 0, PI, 24, ink, 4 * s)
		draw_line(origin + Vector2(50, 64) * s, origin + Vector2(50, 80) * s, ink, 4 * s)
		draw_line(origin + Vector2(36, 81) * s, origin + Vector2(64, 81) * s, ink, 4 * s)
		for i in range(3):
			draw_line(origin + Vector2(41, 26 + i * 8) * s, origin + Vector2(59, 26 + i * 8) * s, tint.lightened(.5), 2 * s)
	elif role_id == "0204101":
		draw_colored_polygon(PackedVector2Array([origin + Vector2(24, 47) * s, origin + Vector2(24, 19) * s, origin + Vector2(44, 32) * s, origin + Vector2(57, 32) * s, origin + Vector2(77, 19) * s, origin + Vector2(76, 50) * s]), ink)
		draw_circle(origin + Vector2(50, 54) * s, 28 * s, ink)
		draw_circle(origin + Vector2(40, 50) * s, 3 * s, tint.lightened(.8))
		draw_circle(origin + Vector2(61, 50) * s, 3 * s, tint.lightened(.8))
		draw_colored_polygon(PackedVector2Array([origin + Vector2(47, 60) * s, origin + Vector2(53, 60) * s, origin + Vector2(50, 64) * s]), tint.lightened(.8))
		for side in [-1, 1]:
			draw_line(origin + Vector2(50 + 14 * side, 61) * s, origin + Vector2(50 + 35 * side, 57) * s, ink, 2 * s)
			draw_line(origin + Vector2(50 + 14 * side, 66) * s, origin + Vector2(50 + 35 * side, 69) * s, ink, 2 * s)
	elif role_id == "0205101":
		draw_circle(origin + Vector2(50, 58) * s, 24 * s, ink)
		draw_circle(origin + Vector2(50, 58) * s, 19 * s, tint.lightened(.7))
		draw_arc(origin + Vector2(50, 58) * s, 15 * s, 0, TAU, 32, ink, 2 * s)
		draw_line(origin + Vector2(28, 20) * s, origin + Vector2(61, 49) * s, ink, 4 * s)
		draw_line(origin + Vector2(73, 20) * s, origin + Vector2(39, 49) * s, ink, 4 * s)
		draw_line(origin + Vector2(26, 75) * s, origin + Vector2(22, 83) * s, ink, 3 * s)
		draw_line(origin + Vector2(75, 75) * s, origin + Vector2(79, 83) * s, ink, 3 * s)
	else:
		# Two differently shaped guitar / bass silhouettes.
		var neck_length := 42 if role_id == "0203101" else 34
		var body := origin + Vector2(40, 65) * s
		draw_circle(body, 18 * s, ink)
		draw_circle(origin + Vector2(48, 52) * s, 13 * s, ink)
		draw_line(origin + Vector2(49, 48) * s, origin + Vector2(49 + neck_length * .66, 48 - neck_length * .8) * s, ink, 9 * s)
		draw_circle(origin + Vector2(42, 62) * s, 5 * s, tint.lightened(.8))
		draw_line(origin + Vector2(31, 72) * s, origin + Vector2(73, 21) * s, tint.lightened(.6), 2 * s)

func _box(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	return style
