extends SceneTree

const Fan = preload("res://scripts/ui/hand_fan.gd")
const Card = preload("res://scripts/ui/card_view.gd")
class DropTarget extends PanelContainer:
	var received = []
	func _can_drop_data(_position, data): return data is Dictionary and data.has("instance_uid")
	func _drop_data(_position, data): received.append(data)

var scene: Control
var scroll: ScrollContainer
var fan: Control
var target: Control
var picked = []
var failures = []
var checks = 0
var content = {}

func _initialize():
	call_deferred("_run")
	create_timer(50).timeout.connect(func(): printerr("HAND_FAN_TIMEOUT"); quit(2))

func _check(condition, description):
	checks += 1
	if not condition:
		failures.append(description)
		printerr("HAND_FAN_FAIL: " + description)

func _frames(count = 5):
	for i in range(count): await process_frame

func _run():
	content = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/content.json"))
	for resolution in [Vector2i(1280,720), Vector2i(1024,768)]:
		root.size = resolution
		scene = Control.new()
		root.add_child(scene)
		scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var font = SystemFont.new()
		font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei"])
		var ui_theme = Theme.new()
		ui_theme.default_font = font
		scene.theme = ui_theme
		var background = ColorRect.new()
		background.color = Color("d5e0ed")
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scene.add_child(background)
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		target = DropTarget.new()
		target.position = Vector2(1450,300)
		target.size = Vector2(220,180)
		target.add_child(UISkin.label("拖到这里",28))
		scene.add_child(target)
		scroll = ScrollContainer.new()
		scroll.position = Vector2(270,650)
		scroll.size = Vector2(1380,420)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scene.add_child(scroll)
		_build(5)
		await _frames(12)
		var tag = "%dx%d" % [resolution.x,resolution.y]
		_check(fan.cards.size() == 5,tag+" five hand views")
		_check(fan.cards[0].rotation < 0 and fan.cards[-1].rotation > 0, tag+" cards fan in opposite directions")
		_check(fan.cards[1].position.x - fan.cards[0].position.x < fan.cards[0].size.x,tag+" hand overlaps rather than button columns")
		_check(scroll.get_h_scroll_bar().max_value <= scroll.size.x,tag+" ordinary hand needs no horizontal scroll")
		var first = fan.cards[0]
		var point = first.get_global_transform() * Vector2(45,140)
		_move(point)
		await create_timer(.18).timeout
		_check(fan.hovered == first and is_zero_approx(first.rotation),tag+" actual pointer lifts and straightens first card")
		_check(first.z_index == 100 and first.scale.x > 1,tag+" hovered card appears over neighbors")
		await _capture("hand_fan_"+tag+"_hover")
		point = first.get_global_transform() * (first.size*.5)
		await _click(point)
		_check(not picked.is_empty() and picked.back() == 7000,tag+" actual click keeps first instance UID")
		var last = fan.cards[-1]
		var from = last.get_global_transform() * Vector2(145,140)
		_move(from)
		await create_timer(.18).timeout
		from = last.get_global_transform() * (last.size*.5)
		var destination = target.get_global_rect().get_center()
		_button(from,true)
		await process_frame
		for step in range(1,14):
			_move(from.lerp(destination,step/13.0),true,(destination-from)/13.0)
			await process_frame
		_button(destination,false)
		await _frames(8)
		_check(target.received.size() == 1 and int(target.received[0].instance_uid) == 7004,tag+" actual drag keeps last UID")
		_check(not picked.has(7004),tag+" drag does not also click-play")
		_build(20)
		await _frames(14)
		_check(fan.cards.size() == 20 and scroll.get_h_scroll_bar().max_value > scroll.size.x,tag+" unlimited hand enables scroll")
		scroll.scroll_horizontal = int(scroll.get_h_scroll_bar().max_value)
		await _frames(8)
		last = fan.cards[-1]
		point = last.get_global_transform() * (last.size*.5)
		_check(scroll.get_global_rect().has_point(point),tag+" twentieth card reaches viewport")
		_move(point)
		await create_timer(.18).timeout
		point = last.get_global_transform() * (last.size*.5)
		await _click(point)
		_check(not picked.is_empty() and picked.back() == 7019,tag+" twentieth card click preserves UID")
		await _capture("hand_fan_"+tag+"_long")
		scene.queue_free()
		await _frames(6)
	print("HAND_FAN_CHECKS ", checks, " failures ", failures.size())
	var file = FileAccess.open("res://builds/qa/hand_fan_report.json",FileAccess.WRITE)
	if file: file.store_string(JSON.stringify({"checks":checks,"failures":failures,"display":DisplayServer.get_name()},"  "))
	quit(0 if failures.is_empty() else 1)

func _build(count):
	if is_instance_valid(fan):
		scroll.remove_child(fan)
		fan.queue_free()
	fan = Fan.new()
	scroll.add_child(fan)
	for index in range(count):
		var data = content.cards.filter(func(entry): return str(entry.id) == "0102101")[0].duplicate(true)
		data.instance_uid = 7000+index
		var card = Card.new()
		card.configure(data,index,Color("ef7bae"),true)
		card.chosen.connect(func(i): picked.append(7000+i))
		fan.add_card(card)

func _move(point, down=false, relative=Vector2.ZERO):
	var event = InputEventMouseMotion.new()
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	event.relative = root.get_final_transform().basis_xform(relative)
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event,false)

func _button(point, pressed):
	var event = InputEventMouseButton.new()
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	root.push_input(event,false)

func _click(point):
	_move(point)
	await _frames(3)
	_button(point,true)
	await process_frame
	_button(point,false)
	await _frames(5)

func _capture(name):
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://builds/qa/"+name+".png")
