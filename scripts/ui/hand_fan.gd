extends Control
## The hand keeps card UIDs and native drag behavior while arranging the visuals in an arc.

var cards: Array = []
var base_positions: Dictionary = {}
var base_rotations: Dictionary = {}
var hovered: Control
var tweens: Dictionary = {}
var pointer_in_viewport = Vector2(-10000,-10000)
var interaction_enabled := true
var reflow_poses: Dictionary = {}
var reflow_start := 0.0
const CARD_SIZE = Vector2(264, 326)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 408
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resized.connect(_arrange)
	add_to_group("hand_fans")
	set_process(true)
	_arrange.call_deferred()

func add_card(view: Control) -> void:
	view.fan_managed = true
	view.hover_started.connect(func(_data): _set_hover(view))
	view.hover_ended.connect(func(): _release_hover.call_deferred(view))
	add_child(view)
	cards.append(view)
	custom_minimum_size.x = 320 if cards.size() <= 10 else 360 + (cards.size() - 1) * 112
	_arrange.call_deferred()

func _arrange() -> void:
	if not is_inside_tree() or cards.is_empty(): return
	var count = cards.size()
	var spacing = minf(238.0, maxf(76.0, (size.x - 350.0) / maxi(1, count - 1)))
	if count > 10: spacing = 112.0
	var span = spacing * (count - 1)
	var start_x = maxf(48, (size.x - span - CARD_SIZE.x) * .5)
	for index in range(count):
		var card: Control = cards[index]
		if not is_instance_valid(card): continue
		var t = (float(index) / maxf(1, count - 1) - .5) * 2 if count > 1 else 0.0
		var bend = 22.0 * t * t if count <= 10 else 10.0 * t * t
		base_positions[card] = Vector2(start_x + spacing * index, 39.0 + bend)
		base_rotations[card] = deg_to_rad(t * (7.0 if count <= 10 else 3.0))
		card.size = CARD_SIZE
		card.pivot_offset = Vector2(CARD_SIZE.x * .5, CARD_SIZE.y * .9)
		_apply_pose(card, card == hovered, false)
	_apply_reflow()

func _apply_reflow() -> void:
	if reflow_poses.is_empty() or not is_inside_tree(): return
	var t:=clampf((Time.get_ticks_msec()*.001-reflow_start)/.23,0,1)
	var eased:=1-pow(1-t,3)
	for card in cards:
		if not is_instance_valid(card) or card==hovered or not base_positions.has(card): continue
		var uid:=int(card.card_data.get("instance_uid",-1))
		if not reflow_poses.has(uid): continue
		var pose: Dictionary=reflow_poses[uid]
		var old_center: Vector2=get_global_transform().affine_inverse()*Vector2(pose.center)
		# Keep the rotating card centered at its former screen location while the gap closes.
		var target_rotation:=float(base_rotations[card])
		card.rotation=lerpf(float(pose.rotation),target_rotation,eased)
		card.scale=Vector2(pose.scale).lerp(Vector2.ONE,eased)
		var offset: Vector2=card.pivot_offset+(card.size*.5-card.pivot_offset).rotated(card.rotation)*card.scale
		card.position=(old_center-offset).lerp(Vector2(base_positions[card]),eased)
	if t>=1: reflow_poses.clear()

func _apply_pose(card: Control, raised: bool, animate: bool) -> void:
	if not is_instance_valid(card) or not base_positions.has(card): return
	if tweens.has(card) and is_instance_valid(tweens[card]): tweens[card].kill()
	var target_position: Vector2 = base_positions[card] - Vector2(0, 33 if raised else 0)
	var target_rotation = 0.0 if raised else float(base_rotations[card])
	var target_scale = Vector2(1.055, 1.055) if raised else Vector2.ONE
	card.z_index = 100 if raised else cards.find(card)
	if not animate:
		card.position = target_position
		card.rotation = target_rotation
		card.scale = target_scale
		return
	var tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tweens[card] = tween
	tween.tween_property(card, "position", target_position, .12)
	tween.tween_property(card, "rotation", target_rotation, .12)
	tween.tween_property(card, "scale", target_scale, .12)

func _set_hover(card: Control) -> void:
	if not interaction_enabled: return
	if hovered == card: return
	var previous = hovered
	reflow_poses.erase(int(card.card_data.get("instance_uid",-1)))
	hovered = card
	if is_instance_valid(previous): _apply_pose(previous, false, true)
	_apply_pose(card, true, true)

func _release_hover(card: Control) -> void:
	if hovered != card or not is_instance_valid(card): return
	# Keep the card lifted while the cursor remains over its resting footprint.
	# This prevents the lift itself from repeatedly entering/exiting at the bottom edge.
	if _over_card_or_rest(card): return
	hovered = null
	_apply_pose(card, false, true)

func _over_card_or_rest(card: Control) -> bool:
	if not is_instance_valid(card) or not base_positions.has(card): return false
	var pointer = get_global_transform().affine_inverse() * pointer_in_viewport
	var rest_box = Rect2(Vector2(base_positions[card]) - Vector2(16, 8), CARD_SIZE + Vector2(32, 16))
	var card_pointer = card.get_global_transform().affine_inverse() * pointer_in_viewport
	return rest_box.has_point(pointer) or Rect2(Vector2.ZERO, card.size).has_point(card_pointer)

func _input(event: InputEvent) -> void:
	if not interaction_enabled: return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		pointer_in_viewport = event.position

func _process(_delta: float) -> void:
	if not interaction_enabled: return
	_apply_reflow()
	if is_instance_valid(hovered) and not _over_card_or_rest(hovered):
		var previous = hovered
		hovered = null
		_apply_pose(previous, false, true)

func set_interaction_enabled(enabled: bool) -> void:
	interaction_enabled = enabled
	set_process_input(enabled)
	if not enabled:
		hovered = null
		pointer_in_viewport = Vector2(-10000,-10000)
	for card in cards:
		if not is_instance_valid(card): continue
		card.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
		card.mouse_down = false
		card.dragged = false
		if not enabled: _apply_pose(card,false,false)
