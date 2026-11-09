extends SceneTree

var main

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.run.persistence_enabled = false
	await _frames()
	main.run.start_new("0202101", 123)
	main.run.acknowledge_acquisition()
	main.run.choose_node(str(main.run.get_map_nodes().filter(func(node): return node.available)[0].id))
	main.run.model.hand = [{"uid":99901,"id":"0100101","upgraded":false,"temporary":false},{"uid":99902,"id":"0100201","upgraded":false,"temporary":false}]
	main.run.model.energy = 4
	main.run.model.changed.emit()
	await _frames()
	var card = get_nodes_in_group("hand_views")[0]
	var enemy = get_nodes_in_group("enemy_views")[0]
	var from: Vector2 = card.get_global_transform() * (card.size * .5)
	var destination: Vector2 = enemy.get_global_transform() * (enemy.size * .5)
	var old_hp := int(main.run.model.enemies[0].hp)
	_motion(from, Vector2.ZERO, false)
	_button(from, true)
	await process_frame
	for i in range(1, 9):
		var next := from.lerp(destination, i / 8.0)
		_motion(next, (destination - from) / 8.0, true)
		await process_frame
	_button(destination, false)
	await _frames()
	var dragged_ok: bool = main.run.model.hand.size() == 1 and int(main.run.model.enemies[0].hp) < old_hp
	print("UI_POINTER_DRAG ", "PASS" if dragged_ok else "FAIL", " hand=", main.run.model.hand.size())
	if not dragged_ok:
		push_error("实际视口鼠标拖放未正确出牌")
	# Then click the remaining defence card through the viewport, not signal injection.
	card = get_nodes_in_group("hand_views")[0]
	from = card.get_global_transform() * (card.size * .5)
	_motion(from, Vector2.ZERO, false)
	_button(from, true)
	await process_frame
	_button(from, false)
	await _frames()
	var clicked_ok: bool = main.run.model.hand.is_empty() and int(main.run.model.block) >= 5
	print("UI_POINTER_CLICK ", "PASS" if clicked_ok else "FAIL")
	await create_timer(.8).timeout
	main.queue_free()
	await process_frame
	quit(0 if dragged_ok and clicked_ok else 1)

func _frames() -> void:
	await process_frame
	await process_frame

func _button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	root.push_input(event, true)

func _motion(point: Vector2, relative: Vector2, down: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)
