extends Control
## The same persisted edges drive visible paths and actual node availability.

const ArtAssets = preload("res://scripts/ui/art_assets.gd")
const CYAN := Color("24b5da")
const PINK := Color("f45191")
const DONE := Color("9bc9d9")
const LOCKED := Color("acb8c2")

# This overlay is decoration only; the original Button remains the input target.
class NodeState extends Control:
	var diameter := 72.0
	var complete := false
	var available := false
	var current := false

	func _draw() -> void:
		var at := Vector2.ONE * diameter * .5
		var radius := diameter * .5
		if current:
			draw_arc(at, radius + 6, 0, TAU, 64, Color("fbd4e4"), 5, true)
			var dot := at + Vector2(0, radius)
			draw_circle(dot, 7, Color.WHITE)
			draw_circle(dot, 4.5, Color("f45191"))
		elif available:
			for part in range(16):
				var angle := TAU * part / 16.0
				draw_arc(at, radius + 3, angle, angle + TAU / 28.0, 5, Color("24b5da"), 1.6, true)
		elif not complete:
			var badge := at + Vector2(radius * .71, radius * .71)
			draw_circle(badge, 11, Color.WHITE)
			draw_circle(badge, 9, Color("e6edf1"))
			draw_arc(badge + Vector2(0, -2), 3, PI, TAU, 12, Color("9cabb7"), 1.5, true)
			draw_rect(Rect2(badge + Vector2(-4, -2), Vector2(8, 7)), Color("9cabb7"))

signal node_selected(id: String)
var nodes: Array = []
var edges: Array = []
var buttons: Dictionary = {}
var labels: Dictionary = {}
var entries: Dictionary = {}
var points: Dictionary = {}
var row_counts: Dictionary = {}
var row_columns: Dictionary = {}
var rows := 0
var first_step := 0
var active_control: Control
var current_node_id := ""
var column_min := 0
var column_max := 0

func configure(map_nodes: Array, map_edges: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	buttons.clear()
	labels.clear()
	entries.clear()
	points.clear()
	row_counts.clear()
	row_columns.clear()
	rows = 0
	first_step = 0
	column_min = 0
	column_max = 0
	active_control = null
	current_node_id = ""
	nodes = map_nodes
	edges = map_edges
	var needs_supply := false
	var latest_completed_step := -2
	for entry in nodes:
		var step := int(entry.get("step", 0))
		first_step = mini(first_step, step)
		column_min = mini(column_min,int(entry.get("column",0)))
		column_max = maxi(column_max,int(entry.get("column",0)))
		row_counts[step] = int(row_counts.get(step, 0)) + 1
		if not row_columns.has(step): row_columns[step] = []
		if not row_columns[step].has(int(entry.get("column",0))): row_columns[step].append(int(entry.get("column",0)))
		rows = maxi(rows, step+1)
		if str(entry.get("type","")) == "supply" and not bool(entry.get("completed",false)): needs_supply = true
		if bool(entry.get("completed",false)) and step > latest_completed_step:
			latest_completed_step = step
			current_node_id = str(entry.id)
	for columns in row_columns.values(): columns.sort()
	custom_minimum_size = Vector2(1040, (rows - first_step) * 140 + 35)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not resized.is_connected(_arrange): resized.connect(_arrange)
	add_to_group("route_maps")
	for entry in nodes:
		var id := str(entry.id)
		entries[id] = entry
		var kind := str(entry.get("type", "battle"))
		var available := bool(entry.get("available", false))
		var complete := bool(entry.get("completed", false))
		if kind == "supply" and available: current_node_id = id
		var current := id == current_node_id
		var accent: Color = PINK if current else (DONE if complete else (CYAN if available else LOCKED))
		var icon: String = {"battle":"⚔","elite":"✦","boss":"◆","rest":"☕","event":"?","trial":"♫","supply":"补给","shop":"◉","chest":"▣","ensemble":"✧"}.get(kind,"◇")
		var diameter := 104 if kind == "supply" else 72
		var radius := diameter / 2
		var button := UISkin.button("✓" if complete else icon, accent, diameter)
		var icon_key: String = {"trial":"music", "supply":"recruit", "ensemble":"music"}.get(kind, kind)
		var texture: Texture2D = ArtAssets.icon(icon_key)
		if texture != null and not complete:
			button.text = ""
			button.icon = texture
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.add_theme_constant_override("icon_max_width", 38 if kind == "supply" else 30)
			for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_disabled_color"]:
				button.add_theme_color_override(state, accent)
		button.custom_minimum_size = Vector2(diameter,diameter)
		button.add_theme_font_size_override("font_size", 27 if kind == "supply" and not complete else 32)
		var fill := Color("fff1f7") if current else (Color("eaf5f9") if complete else (Color.WHITE if available else Color("f5f7f9")))
		var border := accent if complete or available or current else Color("dde6eb")
		button.add_theme_stylebox_override("normal", _node_box(fill, border, radius, 2))
		button.add_theme_stylebox_override("disabled", _node_box(fill, border, radius, 2))
		button.add_theme_stylebox_override("hover", _node_box(Color("edfbff"), CYAN, radius, 3))
		button.add_theme_stylebox_override("pressed", _node_box(Color("dff6fc"), CYAN, radius, 3))
		button.add_theme_stylebox_override("focus", _node_box(Color(0,0,0,0), PINK, radius, 3))
		button.add_theme_color_override("font_color",accent)
		button.add_theme_color_override("font_pressed_color",CYAN)
		button.add_theme_color_override("font_disabled_color",accent)
		button.disabled = not available
		button.tooltip_text = str(entry.get("title", "")) + "\n" + str(entry.get("description", ""))
		if kind == "supply":
			button.tooltip_text += "\n角色选择补给点 · 不计入地图进度。" + ("\n本位面角色已选择，沿连线继续旅程。" if complete else "\n先选择角色，再进入上方路线。")
		else:
			button.tooltip_text += "\n地图进度 %d" % int(entry.get("progress", int(entry.get("step",0))+1))
			if needs_supply and not complete: button.tooltip_text += "\n请先前往最下方的补给点选择角色。"
		button.pressed.connect(_select.bind(id))
		add_child(button)
		var state_marker := NodeState.new()
		state_marker.diameter = diameter
		state_marker.complete = complete
		state_marker.available = available
		state_marker.current = current
		state_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(state_marker)
		buttons[id] = button
		if available and active_control == null: active_control = button
		var caption_text := str({"battle":"战斗","elite":"精英","boss":"位面首领","rest":"休整","event":"事件","trial":"回忆长廊","supply":"角色选择 · 补给","shop":"乐器店","chest":"器材箱","ensemble":"合奏排练"}.get(kind,"节点"))
		if kind == "supply" and complete: caption_text = "角色补给 · 已完成"
		var caption := UISkin.label(caption_text,18,accent.darkened(.12) if complete or available else Color("9aa9b6"))
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.custom_minimum_size = Vector2(185,27)
		add_child(caption)
		labels[id] = caption
	call_deferred("_arrange")

func _node_box(fill: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var style := UISkin.box(fill, border, radius, width)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _select(id: String) -> void:
	node_selected.emit(id)

func _arrange() -> void:
	for entry in nodes:
		var id := str(entry.id)
		var step := int(entry.get("step",0))
		var column := int(entry.get("column",0))
		# Preserve the generator's columns so two legal edges never cross because of UI redistribution.
		var x := size.x*.5 if column_max==column_min else lerpf(size.x*.13,size.x*.87,float(column-column_min)/maxi(1,column_max-column_min))
		if str(entry.get("type",""))=="supply":x=size.x*.5
		var y := custom_minimum_size.y - 90 - (step - first_step)*140
		var point := Vector2(x,y)
		points[id] = point
		var diameter := 104 if str(entry.get("type","")) == "supply" else 72
		buttons[id].position = point - Vector2.ONE * diameter * .5
		buttons[id].size = Vector2.ONE * diameter
		labels[id].position = point + Vector2(-92.5,diameter * .5 + 5)
		labels[id].size = Vector2(185,27)
	queue_redraw()

func _draw() -> void:
	# A quiet paper grid belongs to the route surface, never to the route graph.
	for x in range(60, int(size.x), 30):
		for y in range(20, int(size.y), 30):
			draw_circle(Vector2(x, y), .8, Color("dcebf2"))
	for edge in edges:
		var from := str(edge.get("from",""))
		var to := str(edge.get("to",""))
		if not points.has(from) or not points.has(to): continue
		var start: Vector2 = points[from]
		var finish: Vector2 = points[to]
		var direction := (finish-start).normalized()
		start += direction * (59 if str(entries[from].get("type","")) == "supply" else 43)
		finish -= direction * (59 if str(entries[to].get("type","")) == "supply" else 43)
		var visited := bool(entries[from].get("completed",false)) and bool(entries[to].get("completed",false))
		var next_path := bool(entries[from].get("completed",false)) and bool(entries[to].get("available",false))
		if visited:
			draw_line(start,finish,Color("a8d0df"),3,true)
		elif next_path:
			var length := start.distance_to(finish)
			var segments := maxi(1, int(ceil(length / 12.0)))
			for segment in range(segments):
				var t := float(segment) / segments
				var end_t := minf(t + 7.0 / maxf(length, 1), 1.0)
				draw_line(start.lerp(finish, t), start.lerp(finish, end_t), CYAN.lerp(PINK, t * .55), 2.7, true)
		else:
			draw_dashed_line(start,finish,Color("dce5eb"),2,5,true,true)
	if points.has(current_node_id):
		var at: Vector2 = points[current_node_id]
		var radius := 52 if str(entries[current_node_id].get("type","")) == "supply" else 36
		var arrow := at - Vector2(0,radius + 17)
		var shape := PackedVector2Array([arrow,arrow+Vector2(-10,-19),arrow+Vector2(10,-19)])
		draw_colored_polygon(shape,PINK)
		shape.append(shape[0])
		draw_polyline(shape,Color("df4c86"),1.2,true)
	var font := get_theme_default_font()
	for step in range(first_step,rows):
		var y := custom_minimum_size.y - 84 - (step - first_step) * 140
		draw_string(font,Vector2(12,y),"起点" if step < 0 else "%02d" % (step+1),HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color("a3b5c3"))
