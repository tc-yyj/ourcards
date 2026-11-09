extends Button
## A name-free record slot. The owner sets the real record tooltip and action.

var tint := Color("f45191")
var occupied := true

func configure(color: Color, filled: bool = true) -> void:
	tint = color
	occupied = filled
	custom_minimum_size = Vector2(56, 56)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxEmpty.new()
		add_theme_stylebox_override(state, style)
	resized.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func _draw() -> void:
	var center := size * .5
	var radius := minf(size.x, size.y) * .43
	var faded := .48 if disabled and occupied else 1.0
	if not occupied:
		draw_arc(center, radius, 0, TAU, 48, Color("cbdde7"), 2, true)
		draw_line(center - Vector2(8, 0), center + Vector2(8, 0), Color("cbdde7"), 2, true)
		return
	draw_circle(center + Vector2(0, 2), radius + 1, Color(.19, .28, .39, .09))
	draw_circle(center, radius, Color(.18, .22, .30, faded))
	for factor in [.56, .69, .81, .91]:
		draw_arc(center, radius * factor, 0, TAU, 48, Color(.55, .61, .69, .26 * faded), 1, true)
	draw_circle(center, radius * .36, Color(tint, faded))
	draw_circle(center, radius * .075, Color.WHITE)
	if is_hovered() or has_focus():
		draw_arc(center, radius + 3, 0, TAU, 48, Color("24b5da"), 2, true)
