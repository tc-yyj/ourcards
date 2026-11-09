extends PanelContainer
## Quiet ticket details keep large shared surfaces from looking like default panels.

var accents_visible := true

func _ready() -> void:
	resized.connect(queue_redraw)

func _draw() -> void:
	if not accents_visible or size.x < 180 or size.y < 80:
		return
	var y := 1.5
	var start := 22.0
	var length := minf(84, size.x * .18)
	draw_line(Vector2(start, y), Vector2(start + length * .58, y), Color("fa4e99"), 3, true)
	draw_line(Vector2(start + length * .58 + 4, y), Vector2(start + length, y), Color("29bbe0"), 3, true)
	# A pair of small diagonal cuts resembles a concert wristband without adding copy.
	var right := size.x - 22
	for n in range(2):
		var offset := float(n) * 7
		draw_line(Vector2(right - offset - 6, 12), Vector2(right - offset, 6), Color(.16, .73, .88, .30), 2, true)
