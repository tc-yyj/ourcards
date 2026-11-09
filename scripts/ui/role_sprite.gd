extends Control
## The same normalized full-body rendering is used outside battle.
const Art = preload("res://scripts/ui/art_assets.gd")
const Proportions = preload("res://scripts/ui/role_proportions.gd")
var role_id := ""

func configure(id: String) -> void:
	role_id = id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not resized.is_connected(queue_redraw): resized.connect(queue_redraw)
	queue_redraw()

func _draw() -> void:
	var texture := Art.role_texture(role_id)
	if texture != null: Proportions.draw_in_rect(self,role_id,texture,Rect2(Vector2.ZERO,size))
