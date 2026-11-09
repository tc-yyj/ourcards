extends Control
## The five fixed points describe availability, never the number of deployed members.

const IDS = ["0201101", "0202101", "0203101", "0204101", "0205101"]
const DIRECTIONS = {"0201101":Vector2.ZERO, "0202101":Vector2.LEFT, "0203101":Vector2.DOWN, "0204101":Vector2.UP, "0205101":Vector2.RIGHT}
const SHORT_NAMES = {"0201101":"灯", "0202101":"爱音", "0203101":"素世", "0204101":"乐奈", "0205101":"立希"}
const TILT := 12.0 * PI / 180.0

var characters: Dictionary = {}
var content_rules_profile := ""
var character_passive_descriptions: Dictionary = {}
var bonds: Array = []
var party: Array = []
var trials: Array = []
var upgraded: Array = []
var flashes: Array = []
var flash_until := 0
var selected_bond := ""
var resource_budgets: Array = []
var hovered_role := ""
var hovered_bond := ""

func configure(content: Dictionary, members: Array, borrowed: Array, ascended: Array, pulse_names: Array = [], pulse_until: int = 0, budgets: Array = []) -> void:
	content_rules_profile = str(content.get("content_rules_profile", ""))
	character_passive_descriptions = content.get("character_passive_descriptions", {}).duplicate()
	characters.clear()
	for character in content.get("characters", []):
		characters[str(character.id)] = character
	bonds = content.get("bonds", [])
	party = members.duplicate()
	trials = borrowed.duplicate()
	upgraded = ascended.duplicate()
	flashes = pulse_names.duplicate()
	flash_until = pulse_until
	resource_budgets = budgets
	hovered_role = ""
	hovered_bond = ""
	custom_minimum_size = Vector2(340, 230)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("bond_constellations")
	mouse_default_cursor_shape = Control.CURSOR_HELP
	if not mouse_exited.is_connected(_clear_hover): mouse_exited.connect(_clear_hover)
	set_process(true)
	queue_redraw()

func _process(_delta: float) -> void:
	if flash_until > 0:
		if Time.get_ticks_msec() >= flash_until: flash_until = 0
		queue_redraw()

func _center() -> Vector2:
	return size * .5

func _radius() -> float:
	return maxf(24, minf(size.x * .36, (size.y - 36) * .44))

func _point(id: String) -> Vector2:
	return _center() + (Vector2(DIRECTIONS.get(id, Vector2.ZERO)) * _radius()).rotated(TILT)

func _curve(pair: Array) -> PackedVector2Array:
	var start := Vector2(DIRECTIONS.get(str(pair[0]), Vector2.ZERO)) * _radius()
	var finish := Vector2(DIRECTIONS.get(str(pair[1]), Vector2.ZERO)) * _radius()
	var control := (start + finish) * .5
	# Opposite pairs bend around Tomori, so a line never suggests a third owner.
	if "0202101" in pair and "0205101" in pair:
		control.y -= _radius() * 1.08
	elif "0203101" in pair and "0204101" in pair:
		control.x += _radius() * 1.08
	elif "0201101" not in pair:
		control += control.normalized() * 22
	var points := PackedVector2Array()
	for n in range(41):
		var t := n / 40.0
		var base := (1-t) * (1-t) * start + 2 * (1-t) * t * control + t*t*finish
		points.append(_center() + base.rotated(TILT))
	return points

func _role_color(id: String) -> Color:
	return Color(characters.get(id, {}).get("color", "#91a3b6"))

func _draw_gradient(points: PackedVector2Array, from: Color, to: Color, width: float, dashed: bool = false) -> void:
	for n in range(points.size() - 1):
		if dashed and n % 6 >= 3: continue
		var t := (float(n) + .5) / maxf(points.size() - 1, 1)
		draw_line(points[n], points[n + 1], from.lerp(to, t), width, true)

func _draw() -> void:
	_draw_paper()
	_draw_compass()
	var pulse := .5 + .5 * sin(Time.get_ticks_msec() * .016)
	for bond in bonds:
		var pair: Array = bond.get("owner_ids", [])
		if pair.size() != 2: continue
		var formal: bool = pair.all(func(id): return id in party)
		var available: bool = pair.all(func(id): return id in party or id in trials)
		var upgraded_pair: bool = formal and pair.all(func(id): return id in upgraded)
		var points := _curve(pair)
		var from := _role_color(str(pair[0]))
		var to := _role_color(str(pair[1]))
		if not available:
			draw_polyline(points, Color(Color("8eafc3"), .27), 1.0, true)
			continue
		# Thin role-colour paths carry the relationship; the compass is only a quiet backing.
		draw_polyline(points, Color(1,1,1,.95), 4.7, true)
		if str(bond.get("id", "")) == hovered_bond:
			draw_polyline(points, Color(.14,.71,.85,.13), 8, true)
		var flashing: bool = available and str(bond.get("name", "")) in flashes and Time.get_ticks_msec() < flash_until
		if flashing:
			draw_polyline(points, Color(1,.65,.79,.10 + pulse*.13), 6 + pulse*4, true)
			from = from.lightened(.18 * pulse)
			to = to.lightened(.18 * pulse)
		_draw_gradient(points, from, to, 2.5 if formal else 2.0, not formal)
		if upgraded_pair:
			# Double ascension is a small double tick, never a permanent text label.
			var middle := points.size() / 2
			var tangent := (points[middle + 1] - points[middle - 1]).normalized()
			var normal := tangent.orthogonal()
			for offset in [-3.0, 3.0]:
				var at: Vector2 = points[middle] + tangent * offset
				draw_line(at - normal*3.5, at + normal*3.5, Color("d9ad58"), 1.6, true)
	for id in IDS:
		var at := _point(id)
		var formal: bool = id in party
		var trial: bool = id in trials and not formal
		var role_color := _role_color(id)
		var tint := role_color if formal or trial else Color("a9bdca")
		var node_pulse := _node_pulse(id)
		if node_pulse > 0.0:
			draw_circle(at,20.0+node_pulse*6.0,Color(tint,node_pulse*.18))
			draw_arc(at,15.0+node_pulse*5.0,0,TAU,40,Color(tint,node_pulse*.65),1.8,true)
		draw_circle(at + Vector2(0, 2), 12, Color(.13, .41, .56, .09))
		draw_circle(at, 12, Color.WHITE)
		if formal:
			draw_circle(at, 17, Color(tint, .11))
		elif trial:
			for part in range(8):
				var angle := TAU * part / 8.0
				draw_arc(at, 15, angle, angle + TAU/12.0, 8, Color(tint,.6), 1.3, true)
		if id == hovered_role:
			draw_arc(at, 19, 0, TAU, 40, Color(tint,.65), 1.7, true)
		if formal or trial:
			draw_circle(at, 9.5+node_pulse*1.5, tint.lightened(node_pulse*.22))
		else:
			draw_arc(at, 9.5, 0, TAU, 32, tint, 1.9, true)
		if id in upgraded: draw_arc(at, 13, 0, TAU, 40, Color("d9ad58"), 1.8, true)

func _node_pulse(role_id: String) -> float:
	if flash_until <= Time.get_ticks_msec(): return 0.0
	var elapsed := float(Time.get_ticks_msec()-(flash_until-1500))*.001
	var strongest := 0.0
	for bond in bonds:
		if not str(bond.get("name","")) in flashes: continue
		var pair: Array = bond.get("owner_ids",[])
		var index := pair.find(role_id)
		if index < 0: continue
		var t := (elapsed-float(index)*.14)/.46
		if t >= 0.0 and t <= 1.0: strongest = maxf(strongest,sin(t*PI))
	return strongest

func _draw_paper() -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(1, 1, 1, .84)
	plate.border_color = Color(.45, .76, .86, .44)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(18)
	plate.shadow_size = 4
	plate.shadow_color = Color(.15, .37, .50, .08)
	plate.shadow_offset = Vector2(0, 3)
	plate.draw(get_canvas_item(), Rect2(Vector2(4, 4), size - Vector2(8, 8)))
	# The small cyan/pink stitch makes the compass belong to the concert-ticket HUD.
	draw_line(Vector2(23, 5), Vector2(58, 5), Color("29bbe0"), 2, true)
	draw_line(Vector2(62, 5), Vector2(80, 5), Color("fa4e99"), 2, true)

func _draw_compass() -> void:
	var center := _center()
	var radius := _radius()
	var blue := Color("24a7ce")
	# Original vector facets echo the MyGO compass without using a browser screenshot as an asset.
	draw_circle(center, radius * .84, Color(1,1,1,.52))
	draw_arc(center, radius * .88, 0, TAU, 96, Color(blue,.34), 1.6, true)
	draw_arc(center, radius * .71, 0, TAU, 80, Color(blue,.16), 2.2, true)
	for n in range(4):
		var direction := Vector2.UP.rotated(n * PI * .5 + TILT)
		var side := direction.orthogonal()
		var tip := center + direction * radius * 1.04
		var shoulder := center + direction * radius * .29
		draw_colored_polygon(PackedVector2Array([center, tip, shoulder + side * radius * .24]), Color(blue,.19))
		draw_colored_polygon(PackedVector2Array([center, tip, shoulder - side * radius * .24]), Color(blue,.08))
		draw_polyline(PackedVector2Array([shoulder - side * radius * .24, tip, shoulder + side * radius * .24]), Color(blue,.24), 1.1, true)

func _role_at(at_position: Vector2) -> String:
	for id in IDS:
		var at := _point(id)
		if at_position.distance_to(at) < 19: return id
	return ""

func _bond_at(at_position: Vector2) -> Dictionary:
	var closest: Dictionary = {}
	var best := 7.0
	for bond in bonds:
		var pair: Array = bond.get("owner_ids", [])
		if pair.size() != 2: continue
		var points := _curve(pair)
		for n in range(points.size()-1):
			var distance := Geometry2D.get_closest_point_to_segment(at_position, points[n], points[n+1]).distance_to(at_position)
			if distance < best:
				best = distance
				closest = bond
	return closest

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hovered_role = _role_at(event.position)
		var bond := _bond_at(event.position) if hovered_role.is_empty() else {}
		hovered_bond = str(bond.get("id", ""))
		queue_redraw()

func _clear_hover() -> void:
	hovered_role = ""
	hovered_bond = ""
	queue_redraw()

func _get_tooltip(at_position: Vector2) -> String:
	var role_id := _role_at(at_position)
	for id in IDS:
		if id == role_id:
			var c: Dictionary = characters.get(id, {})
			var state := "正式成员" if id in party else ("回忆试用 · 不获得正式入队被动" if id in trials else "尚未入队")
			var rules := str(c.get("description", c.get("source_description", "")))
			if id == "0202101": rules = "每打出1张爱音角色牌，本张结算后，爱音本回合力量+1。"
			if id == "0204101":
				rules = str(character_passive_descriptions.get(id, rules)) if content_rules_profile == "night_v1" else "每打出1张乐奈攻击牌，白猫协同攻击；白猫默认造成2点直接伤害。"
			if id == "0205101": rules = "每次获得格挡，获得1次反击；反击默认造成3点直接伤害。"
			return str(c.get("name", "")) + " · " + state + (" · 已升阶" if id in upgraded else "") + "\n" + rules
	var bond := _bond_at(at_position)
	if not bond.is_empty(): return _bond_tooltip(bond)
	return "MyGO!!!!! · 羁绊罗盘\n实心点：已加入或正在试用　空心点：尚未入队\n实线：正式羁绊　虚线：试用连携\n金色外环：角色已升阶　双短线：双方均已升阶\n将鼠标停在圆点或连线上查看详情。"

func _bond_tooltip(bond: Dictionary) -> String:
	var pair: Array = bond.get("owner_ids", [])
	var formal: bool = pair.all(func(id): return id in party)
	var available: bool = pair.all(func(id): return id in party or id in trials)
	var ascended: bool = formal and pair.all(func(id): return id in upgraded)
	var state := "正式羁绊 · 已升阶" if ascended else ("正式羁绊已点亮" if formal else ("试用连携 · 虚线" if available else "等待两位角色入队"))
	var result := str(bond.get("name", "羁绊")) + " · " + state
	result += "\n连携：" + str(bond.get("source_upgraded_description", "")) if ascended else "\n连携：" + str(bond.get("description", bond.get("source_description", "")))
	if formal:
		var team_text := str(bond.get("source_team_description", "")).strip_edges()
		var battle_text := str(bond.get("source_battle_description", "")).strip_edges()
		if not team_text.is_empty(): result += "\n同队被动：" + team_text
		if not battle_text.is_empty(): result += "\n战斗被动：" + battle_text
	elif available:
		result += "\n可触发上述连携；试用不激活正式同队与局内被动。"
	for budget in resource_budgets:
		if str(budget.get("id",""))!=str(bond.get("id","")): continue
		for resource in budget.get("resources",[]):
			var kind := "回能" if str(resource.get("kind",""))=="energy" else "抽牌"
			result += "\n本回合%s触发：%d / %d次。" % [kind,int(resource.get("used",0)),int(resource.get("limit",0))]
	return result

func _make_custom_tooltip(for_text: String) -> Object:
	var panel := UISkin.panel(Color.WHITE, Color("9eddec"), 14)
	panel.custom_minimum_size.x = 580
	var rules := UISkin.wrapped(for_text,22,UISkin.INK)
	rules.custom_minimum_size.x = 540
	rules.size.x = 540
	panel.add_child(rules)
	return panel
