extends Node
## Presentation clock survives main.gd's page rebuilds. Model events are only read.
## Call baseline when adopting/restoring a model; ingest receives the audio consumer's fresh batch.

const MotionEffect = preload("res://scripts/ui/battle_motion_effect.gd")
const EnemyArt = preload("res://scripts/ui/enemy_emblem.gd")
const ActionProfile = preload("res://scripts/ui/battle_action_profile.gd")

var host: Control
var effects_layer: Control
var model_id := 0
var epoch := -1
var last_seq := 0
var consumed_count := 0
var dispatched_count := 0
var recent_history: Array = []
var actors: Dictionary = {}
var enemy_art: Dictionary = {}
var enemy_snapshots: Dictionary = {}
var enemy_views: Dictionary = {}
var formation_positions: Dictionary = {}
var formation_view_ids: Dictionary = {}
var formation_tracks: Dictionary = {}
var timelines: Array = []
var ghosts: Array = []
var spawned_effects: Array = []
var ghosted: Dictionary = {}
var active_model: RefCounted
var cat_assist_pulses: Array = []
var cat_assist_count := 0
var _last_caster_id := ""
var _last_departure_end := 0.0

func setup(view_host: Control, effect_host: Control) -> void:
	host = view_host
	effects_layer = effect_host
	set_process(true)

func baseline(model: RefCounted) -> void:
	reset()
	if model == null: return
	active_model = model
	model_id = model.get_instance_id()
	epoch = int(model.get("presentation_epoch"))
	last_seq = int(model.get("presentation_seq"))

func reset() -> void:
	for node in actors.values():
		if _live(node) and node.has_method("set_motion_state"): node.set_motion_state(_neutral())
	for node in enemy_art.values():
		if _live(node) and node.has_method("set_motion_state"): node.set_motion_state(_neutral())
	for index in enemy_views:
		if _live(enemy_views[index]) and formation_positions.has(index): enemy_views[index].global_position=formation_positions[index]
	for ghost in ghosts:
		if is_instance_valid(ghost.node): ghost.node.queue_free()
	for node in spawned_effects:
		if is_instance_valid(node): node.queue_free()
	actors.clear()
	enemy_art.clear()
	enemy_snapshots.clear()
	enemy_views.clear()
	formation_positions.clear()
	formation_view_ids.clear()
	formation_tracks.clear()
	timelines.clear()
	ghosts.clear()
	spawned_effects.clear()
	ghosted.clear()
	recent_history.clear()
	cat_assist_pulses.clear()
	cat_assist_count = 0
	consumed_count = 0
	dispatched_count = 0
	model_id = 0
	epoch = -1
	last_seq = 0
	active_model = null
	_last_caster_id = ""
	_last_departure_end = 0.0

func bind_stage() -> void:
	actors.clear()
	enemy_art.clear()
	enemy_views.clear()
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	for actor in host.get_tree().get_nodes_in_group("role_actors"):
		if _owned_live(actor): actors[str(actor.role_id)] = actor
	for view in host.get_tree().get_nodes_in_group("enemy_views"):
		if not _owned_live(view) or not _live(view.art_view): continue
		var index := int(view.index)
		var art: Control = view.art_view
		enemy_views[index] = view
		_bind_formation(index,view,_now())
		enemy_art[index] = art
		enemy_snapshots[index] = {"id":str(art.enemy_id), "tint":art.tint, "position":art.global_position, "size":art.size, "scale":art.get_global_transform().get_scale()}
	_apply_states(_now())

func ingest(model: RefCounted, events: Array) -> void:
	if model == null or events.is_empty(): return
	if model.get_instance_id() != model_id or int(model.get("presentation_epoch")) != epoch:
		baseline(model)
		return
	active_model = model
	bind_stage()
	var now := _now()
	var action_delay := 0.0
	var action_kind := ""
	var action_target := -1
	var enemy_order: Array = []
	var card_segments: Dictionary = {}
	var enemy_segments: Dictionary = {}
	var enemy_starts: Dictionary = {}
	var enemy_action_end := now
	var death_times: Dictionary = {}
	for item in events:
		if not item is Dictionary: continue
		var event: Dictionary = item
		var seq := int(event.get("seq",0))
		if int(event.get("epoch",epoch)) != epoch or seq <= last_seq: continue
		last_seq = seq
		consumed_count += 1
		var kind := str(event.get("kind",""))
		var scheduled := now + action_delay
		match kind:
			"card_play":
				_last_caster_id = _caster(event)
				var card := _card(str(event.get("card_id","")))
				var profile := ActionProfile.for_card(card,str(model.content_rules_profile)=="night_v1")
				action_kind = str(profile.kind)
				action_target = int(event.get("target_index",-1))
				action_delay = float(profile.impact)
				card_segments.clear()
				var owners: Array = card.get("owner_ids",[])
				if owners.is_empty(): owners = [_last_caster_id]
				# A new gesture replaces the previous gesture for this role, while hits and bond feedback remain.
				for i in range(owners.size()):
					var owner_id := str(owners[i])
					var gesture_delay := .045*i if action_kind == "dual" else 0.0
					_gesture("role:"+owner_id,action_kind,now+gesture_delay,float(profile.duration),_role_color(owner_id))
					if action_kind == "soyo_magical_kick":
						_effect("soyo_kick_trail",_friendly_position(owner_id)+Vector2(80,0),Color("e5c77a"),float(profile.release),38)
					elif action_kind.begins_with("soyo_normal_"):
						_effect("soyo_wave",_friendly_position(owner_id),Color("c4a253"),float(profile.release),30)
					elif action_kind in ["skill","power"] and not (str(model.content_rules_profile)=="night_v1" and str(card.get("id",""))=="0103302"):
						_effect("power" if action_kind=="power" else "cast",_friendly_position(owner_id),_role_color(owner_id),float(profile.release),44 if action_kind=="power" else 33)
				if action_kind == "dual" and owners.size() > 1:
					var first := _friendly_position(str(owners[0]))
					var second := _friendly_position(str(owners[1]))
					_effect("link",first,_role_color(str(owners[0])),.10,30,{"span":_local_delta(second-first),"secondary":_role_color(str(owners[1]))})
				scheduled = now
			"enemy_hit":
				var index := int(event.get("target_index",-1))
				var is_counter := str(event.get("source_kind", "")) == "counter"
				var source_owner := _counter_owner(event) if is_counter else _last_caster_id
				var ordinal := 0 if is_counter else maxi(int(event.get("segment",0)),int(card_segments.get(index,0)))
				if is_counter:
					var counter_start := maxf(scheduled, enemy_action_end)
					scheduled = counter_start + .12
					action_kind = "counter"
					if not source_owner.is_empty(): _gesture("role:"+source_owner,"attack",counter_start,.36,_role_color(source_owner))
					_effect("shield",_friendly_position(source_owner),Color("e2b45b"),counter_start-now,32)
					_number("反击",_friendly_position(source_owner)+Vector2(0,-38),Color("e2b45b"),30,counter_start-now,seq,"counter")
					enemy_action_end = scheduled + .08
				else:
					card_segments[index] = ordinal+1
					scheduled += minf(ordinal*.09,.63)
				var point := _enemy_position(index)
				var loss := int(event.get("hp_loss",0))
				var absorbed := int(event.get("absorbed",0))
				if loss > 0:
					_queue("enemy:%d"%index,"hit",scheduled,.28,Color.WHITE)
					var source_at := _friendly_position(source_owner)
					if not is_counter and _is_soyo_source(event):
						_effect("soyo_impact",point,Color("e5c77a"),scheduled-now,25,{"direction":(point-source_at).normalized()})
					else:
						_effect("slash",point,_role_color(source_owner) if not source_owner.is_empty() else Color("e2b45b") if is_counter else Color("f37daa"),scheduled-now,36,{"direction":(point-source_at).normalized(),"secondary":Color("e2b45b") if is_counter else Color("ff6fa7"),"variant":ordinal%2})
					_number("-%d"%loss,point+Vector2(0,-18),Color("f76b9b"),48,scheduled-now,seq,"enemy_hp_loss")
				if absorbed > 0:
					_effect("shield",point,Color("62bbeb"),scheduled-now,34)
					_number("挡 %d"%absorbed,point+Vector2(22,21),Color("48bce6"),30,scheduled-now,seq,"enemy_absorbed")
				if index >= 0 and index < model.enemies.size() and int(model.enemies[index].get("hp",1)) <= 0:
					death_times[index] = maxf(float(death_times.get(index,0.0)),scheduled+.045)
			"player_hit":
				var index := int(event.get("enemy_index",-1))
				var life_payment := str(event.get("source", "")) == "life_payment"
				var enemy_source: bool = str(event.get("source_kind","")) == "enemy" and index >= 0 and index < model.enemies.size()
				var segment := 0
				if enemy_source:
					if not enemy_order.has(index):
						enemy_order.append(index)
						enemy_starts[index] = maxf(now+float(enemy_order.size()-1)*.17, enemy_action_end)
						_gesture("enemy:%d"%index,"attack",float(enemy_starts[index]),.48,Color.WHITE)
					segment = int(enemy_segments.get(index,0))
					enemy_segments[index] = segment+1
					scheduled = float(enemy_starts[index]) + .22 + minf(segment*.09,.63)
					action_delay = scheduled-now+.06
					enemy_action_end = scheduled + .06
				var point := _team_position()
				var loss := int(event.get("hp_loss",0))
				var absorbed := int(event.get("absorbed",0))
				if loss>0:
					if not life_payment:
						for i in range(model.party.size()):
							_queue("role:"+str(model.party[i]),"hit",scheduled+i*.012,.28,Color.WHITE,.58)
					if enemy_source:
						_effect("slash",point,Color("f486a8"),scheduled-now,37,{"direction":(point-_enemy_position(index)).normalized(),"variant":segment%2})
					_number("支付生命 -%d"%loss if life_payment else "-%d"%loss,point+Vector2(0,-26),Color("b797d8") if life_payment else Color("f06c96"),34 if life_payment else 49,scheduled-now,seq,"life_payment" if life_payment else "player_hp_loss")
				if absorbed>0:
					_effect("shield",point,Color("54bee7"),scheduled-now,46)
					_number("挡 %d"%absorbed,point+Vector2(20,16),Color("47b9e0"),32,scheduled-now,seq,"player_absorbed")
			"transform":
				if str(model.content_rules_profile)=="night_v1" and str(event.get("role_id",""))=="0203101" and bool(event.get("active",false)):
					_queue("role:0203101","soyo_transform",now,.46,Color("b99add"))
					_effect("soyo_transform",_friendly_position("0203101"),Color("b99add"),0,61,{"secondary":Color("e8ce80")})
			"cat_assist":
				var cat_uid := int(event.get("cat_uid", -1))
				if cat_uid > 0:
					var start := now + action_delay
					for pulse in cat_assist_pulses:
						if int(pulse.cat_uid) == cat_uid: start = maxf(start, float(pulse.end) + .04)
					cat_assist_pulses.append({"cat_uid":cat_uid,"seq":seq,"start":start,"end":start+.34})
					cat_assist_count += 1
					scheduled = start
			"block_gain":
				var amount := int(event.get("amount",0))
				if amount>0:
					var point := _friendly_position(_owner(event))
					_effect("shield",point,Color("c4a253") if _is_soyo_source(event) else Color("43bae3"),scheduled-now,24 if str(event.get("power_id",""))=="soyo_every_card_block_v1" else 44)
					_number("+%d"%amount,point+Vector2(0,-20),Color("39b9df"),40,scheduled-now,seq,"block_gain")
			"heal":
				var amount := int(event.get("amount",0))
				if amount>0:
					for i in range(model.party.size()):
						var role_id := str(model.party[i])
						_queue("role:"+role_id,"heal",scheduled+i*.035,.4,Color("84e0bb"),.5)
						_effect("heal",_friendly_position(role_id),Color("50cda3"),scheduled-now+i*.035,45)
					_number("+%d"%amount,_friendly_position(_owner(event))+Vector2(0,-39),Color("3fc691"),43,scheduled-now,seq,"heal")
					if _is_soyo_source(event): _effect("soyo_wave",_friendly_position("0203101"),Color("c4a253"),scheduled-now,28)
			"energy_gain":
				if _is_soyo_source(event) and int(event.get("amount",0))>0:
					_number("能量 +%d"%int(event.amount),_friendly_position("0203101")+Vector2(0,-55),Color("b09243"),28,scheduled-now,seq,"energy_gain")
			"bond":
				var bond := _bond(str(event.get("bond_id","")))
				var owners: Array = bond.get("owner_ids",[])
				if owners.size()>1:
					var first := _friendly_position(str(owners[0]))
					var second := _friendly_position(str(owners[1]))
					_effect("link",first,_role_color(str(owners[0])),action_delay,31,{"span":_local_delta(second-first),"secondary":_role_color(str(owners[1]))})
				for i in range(owners.size()):
					var id := str(owners[i])
					var delay := action_delay+i*.075
					_queue("role:"+id,"bond",now+delay,.38,_role_color(id))
					_effect("bond",_friendly_position(id),_role_color(id),delay,34)
					_bond_point_pulse(id,delay)
			"turn_end":
				_last_caster_id = ""
				action_kind = ""
				action_delay = 0.0
				card_segments.clear()
		recent_history.append({"seq":seq,"kind":kind,"time":now,"scheduled":scheduled,"delay":maxf(0.0,scheduled-now),"action_kind":action_kind,"target_index":action_target,"source":str(event.get("source", "")),"source_kind":str(event.get("source_kind", "")),"origin_source":str(event.get("origin_source", ""))})
		if recent_history.size()>128: recent_history.pop_front()
	for index in death_times: _death_ghost(int(index),float(death_times[index]))
	_apply_states(now)
	_apply_cat_assists(now)

func presentation_delay(seq: int) -> float:
	for i in range(recent_history.size()-1,-1,-1):
		if int(recent_history[i].seq)==seq: return maxf(0.0,float(recent_history[i].get("delay",0.0)))
	return 0.0

func _process(_delta: float) -> void:
	var now := _now()
	timelines = timelines.filter(func(item):return now < float(item.start)+float(item.duration))
	cat_assist_pulses = cat_assist_pulses.filter(func(pulse): return now < float(pulse.end))
	_apply_cat_assists(now)
	_apply_formations(now)
	_apply_states(now)
	for i in range(ghosts.size()-1,-1,-1):
		var ghost: Dictionary = ghosts[i]
		if not is_instance_valid(ghost.node):
			ghosts.remove_at(i)
			continue
		if now<float(ghost.start):
			if ghost.node.has_method("set_motion_state"):
				var waiting_state := _state("enemy:%d"%int(ghost.index),now,-1.0)
				waiting_state.idle_enabled=false
				ghost.node.set_motion_state(waiting_state)
			continue
		var age := maxf(0.0,now-float(ghost.start))
		var t := clampf(age/.35,0,1)
		if t>=1:
			ghost.node.queue_free()
			ghosts.remove_at(i)
			continue
		if ghost.node.has_method("set_motion_state"):
			ghost.node.set_motion_state({"offset":Vector2(7*t,-7*t),"scale":Vector2.ONE*(1-.09*t),"rotation":.025*t,"flash":maxf(0,1-age/.09)*.7,"flash_color":Color.WHITE,"opacity":1-t,"idle_enabled":false})
	spawned_effects = spawned_effects.filter(func(node):return is_instance_valid(node))

func debug_state() -> Dictionary:
	return {"processed_event_count":consumed_count, "dispatched_count":dispatched_count, "last_seq":last_seq, "epoch":epoch, "model_id":model_id, "pending":timelines.size(), "ghosts":ghosts.size(), "effects":spawned_effects.size(), "actors":actors.size(), "enemies":enemy_art.size(), "formations":formation_tracks.duplicate(true), "active_tracks":timelines.duplicate(true), "history":recent_history.duplicate(true), "cat_assist_count":cat_assist_count, "cat_assist_pulses":cat_assist_pulses.duplicate(true)}

func _bind_formation(index: int, view: Control, now: float) -> void:
	var same_view := int(formation_view_ids.get(index,0))==view.get_instance_id()
	if same_view:
		# A Director position update must never become the next layout target.
		if formation_tracks.has(index): view.global_position=_formation_position(index,now)
		else: formation_positions[index]=view.global_position
		return
	var target := view.global_position
	var from: Vector2=_formation_position(index,now) if formation_positions.has(index) else target
	var previous_target: Vector2=formation_positions.get(index,target)
	formation_view_ids[index]=view.get_instance_id()
	formation_positions[index]=target
	if previous_target.distance_to(target)<.75:
		if formation_tracks.has(index):
			formation_tracks[index].to=target
			view.global_position=_formation_position(index,now)
		return
	# Resize/layout changes are immediate. Only a departure makes surviving opponents regroup.
	var departure_recent := _last_departure_end>0 and now<_last_departure_end+.3
	if departure_recent or formation_tracks.has(index):
		formation_tracks[index]={"from":from,"to":target,"start":maxf(now,_last_departure_end),"duration":.20}
		view.global_position=from
	else:
		formation_tracks.erase(index)

func _formation_position(index: int, now: float) -> Vector2:
	if not formation_tracks.has(index): return Vector2(formation_positions.get(index,Vector2.ZERO))
	var track: Dictionary=formation_tracks[index]
	var t:=clampf((now-float(track.start))/float(track.duration),0.0,1.0)
	t=t*t*(3-2*t)
	return Vector2(track.from).lerp(Vector2(track.to),t)

func _apply_formations(now: float) -> void:
	for index in formation_tracks.keys():
		var track: Dictionary=formation_tracks[index]
		if enemy_views.has(index) and _live(enemy_views[index]): enemy_views[index].global_position=_formation_position(int(index),now)
		if now>=float(track.start)+float(track.duration): formation_tracks.erase(index)

func _queue(key: String, kind: String, start: float, duration: float, color: Color, amount: float = 1.0) -> void:
	if key == "role:": return
	timelines.append({"key":key,"kind":kind,"start":start,"duration":duration,"color":color,"amount":amount})
	# Bursts are short and bounded, even for recursive or many-hit cards.
	if timelines.size()>96: timelines.pop_front()
	dispatched_count += 1

func _apply_states(now: float) -> void:
	for role_id in actors:
		var actor = actors[role_id]
		if _live(actor) and actor.has_method("set_motion_state"): actor.set_motion_state(_state("role:"+str(role_id),now,1.0))
	for index in enemy_art:
		var art = enemy_art[index]
		if _live(art) and art.has_method("set_motion_state"): art.set_motion_state(_state("enemy:%d"%int(index),now,-1.0))

func _state(key: String, now: float, direction: float) -> Dictionary:
	var state := _neutral()
	for action in timelines:
		if str(action.key)!=key: continue
		var age := now-float(action.start)
		if age<0 or age>=float(action.duration): continue
		var t := age/float(action.duration)
		var pulse := sin(PI*t)
		var amount := float(action.amount)
		state.idle_enabled = false
		match str(action.kind):
			"attack", "skill", "cast", "power", "dual", "soyo_magical_kick", "soyo_normal_reach", "soyo_normal_support", "soyo_normal_question", "soyo_normal_climax", "soyo_normal_kneel":
				var pose := ActionProfile.sample(str(action.kind),t,direction)
				state.offset += Vector2(pose.offset)*amount
				state.scale += (Vector2(pose.scale)-Vector2.ONE)*amount
				state.rotation += float(pose.rotation)*amount
				if pose.has("pose_from"):
					state.pose_from=str(pose.pose_from);state.pose_to=str(pose.pose_to);state.pose_mix=float(pose.pose_mix)
				if float(pose.flash)>float(state.flash):
					state.flash=float(pose.flash)
					state.flash_color=action.color
			"soyo_transform":
				state.form_cover = smoothstep(0,.06,age)
				state.form_blend = smoothstep(.12,.38,age)
			"hit":
				state.offset += Vector2(-9*direction*sin(t*PI*2.2)*(1-t),2*pulse)*amount
				state.rotation -= .025*direction*pulse*amount
				state.scale += Vector2(.025,-.025)*pulse*amount
				if (1-t)>.0:
					state.flash = maxf(float(state.flash), maxf(0,1-age/.12)*.9)
					state.flash_color = Color.WHITE
			"heal", "bond":
				state.scale += Vector2(.025,.025)*pulse*amount
				state.offset.y -= 3*pulse*amount
				var flash := pulse*(.19 if str(action.kind)=="heal" else .29)
				if flash>float(state.flash):
					state.flash=flash
					state.flash_color=action.color
	state.offset.x=clampf(state.offset.x,-28,28)
	state.offset.y=clampf(state.offset.y,-13,8)
	state.scale=Vector2(state.scale).clamp(Vector2(.93,.93),Vector2(1.075,1.075))
	state.rotation=clampf(state.rotation,-.06,.06)
	return state

func _death_ghost(index: int, start: float) -> void:
	if ghosted.has(index) or not enemy_snapshots.has(index) or not is_instance_valid(effects_layer): return
	ghosted[index]=true
	var snapshot: Dictionary=enemy_snapshots[index]
	var ghost := EnemyArt.new()
	ghost.name="EnemyDeparture_%d"%index
	ghost.configure(str(snapshot.id))
	ghost.tint=snapshot.tint
	ghost.custom_minimum_size=Vector2.ZERO
	ghost.size=snapshot.size
	ghost.position=effects_layer.get_global_transform().affine_inverse()*Vector2(snapshot.position)
	ghost.scale=Vector2(snapshot.get("scale",Vector2.ONE))/effects_layer.get_global_transform().get_scale()
	ghost.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ghost.add_to_group("basic_battle_motion")
	ghost.z_index=7
	effects_layer.add_child(ghost)
	if ghost.has_method("set_motion_state"): ghost.set_motion_state({"idle_enabled":false})
	ghosts.append({"node":ghost,"start":start,"index":index})
	_last_departure_end=maxf(_last_departure_end,start+.35)

func _effect(kind: String, at: Vector2, color: Color, delay: float, radius: float, options: Dictionary = {}) -> void:
	if not is_instance_valid(effects_layer): return
	var local := effects_layer.get_global_transform().affine_inverse()*at
	var effect := MotionEffect.new()
	effect.configure(kind,color,local,delay,radius,options)
	effects_layer.add_child(effect)
	spawned_effects.append(effect)

func _local_delta(delta: Vector2) -> Vector2:
	if not is_instance_valid(effects_layer): return delta
	return effects_layer.get_global_transform().affine_inverse().basis_xform(delta)

func _number(text: String, at: Vector2, color: Color, font_size: int, delay: float, seq: int, feedback_kind: String) -> void:
	if not is_instance_valid(host) or not host.has_method("_floating_number"): return
	var node = host.call("_floating_number",text,at,color,font_size,delay)
	if is_instance_valid(node):
		node.set_meta("presentation_seq",seq)
		node.set_meta("feedback_kind",feedback_kind)

func _gesture(key: String, kind: String, start: float, duration: float, color: Color) -> void:
	# Rapid accepted cards never accumulate two full lunges on the same body.
	timelines = timelines.filter(func(item):return str(item.key)!=key or (str(item.kind) not in ["attack","skill","cast","power","dual","soyo_magical_kick","soyo_transform"] and not str(item.kind).begins_with("soyo_normal_")))
	_queue(key,kind,start,duration,color)

func _bond_point_pulse(role_id: String, delay: float) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	for constellation in host.get_tree().get_nodes_in_group("bond_constellations"):
		if _owned_live(constellation) and constellation.has_method("_point"):
			var point: Vector2=constellation.call("_point",role_id)
			_effect("bond",constellation.get_global_transform()*point,_role_color(role_id),delay,15)

func _caster(event: Dictionary) -> String:
	var explicit_id:=str(event.get("caster_id",""))
	if not explicit_id.is_empty(): return explicit_id
	var owners: Array=_card(str(event.get("card_id",""))).get("owner_ids",[])
	if not owners.is_empty(): return str(owners[0])
	return str(active_model.party[0]) if active_model!=null and not active_model.party.is_empty() else ""

func _owner(event: Dictionary) -> String:
	var source:=str(event.get("source",""))
	if source=="power" and str(event.get("power_id",""))=="soyo_every_card_block_v1": return "0203101"
	if source.begins_with("card:"):
		var owners: Array=_card(source.trim_prefix("card:")).get("owner_ids",[])
		if owners.has(_last_caster_id): return _last_caster_id
		if not owners.is_empty(): return str(owners[0])
	return ""

func _is_soyo_source(event: Dictionary) -> bool:
	if active_model==null or str(active_model.content_rules_profile)!="night_v1": return false
	var source:=str(event.get("source",""))
	if source=="power" and str(event.get("power_id",""))=="soyo_every_card_block_v1": return true
	if source.begins_with("character:0203101"): return true
	if source.begins_with("card:"):
		var card:=_card(source.trim_prefix("card:"))
		return card.get("owner_ids",[])==["0203101"] and not bool(card.get("dual",false)) and str(card.get("category",""))!="special_combo"
	return false

func _counter_owner(event: Dictionary) -> String:
	# Counter charges retain their own origin. Old snapshots without provenance
	# use team feedback instead of assigning the last played card's character.
	var source := str(event.get("origin_source", ""))
	if source.begins_with("character:"):
		var parts := source.split(":")
		if parts.size() > 1 and active_model != null and active_model.character_defs.has(str(parts[1])): return str(parts[1])
	if source.begins_with("card:"):
		var owners: Array = _card(source.trim_prefix("card:")).get("owner_ids", [])
		if owners.size() == 1: return str(owners[0])
	return ""

func _card(id: String) -> Dictionary:
	if active_model!=null and active_model.card_defs.has(id): return active_model.card_defs[id]
	if is_instance_valid(host) and host.get("run")!=null: return host.run.get_card(id)
	return {}

func _bond(id: String) -> Dictionary:
	if active_model!=null and active_model.bond_defs.has(id): return active_model.bond_defs[id]
	if is_instance_valid(host) and host.get("run")!=null: return host.run.get_bond(id)
	return {}

func _role_color(id: String) -> Color:
	if active_model!=null and active_model.character_defs.has(id): return Color(active_model.character_defs[id].get("color","#86bce2"))
	return Color("86bce2")

func _friendly_position(role_id: String) -> Vector2:
	if actors.has(role_id) and _live(actors[role_id]):
		var actor=actors[role_id]
		return actor.get_global_transform()*(actor.size*Vector2(.5,.43))
	return _team_position()

func _enemy_position(index: int) -> Vector2:
	if enemy_snapshots.has(index):
		var snapshot: Dictionary=enemy_snapshots[index]
		return Vector2(snapshot.position)+Vector2(snapshot.size)*Vector2(snapshot.get("scale",Vector2.ONE))*Vector2(.5,.45)
	return host.size*Vector2(.76,.4) if is_instance_valid(host) else Vector2.ZERO

func _team_position() -> Vector2:
	var total := Vector2.ZERO
	var count := 0
	for role_id in actors:
		var actor=actors[role_id]
		if not _live(actor): continue
		total += actor.get_global_transform()*(actor.size*Vector2(.5,.43))
		count += 1
	if count>0: return total/float(count)
	if is_instance_valid(host):
		var health:=host.find_child("SharedTeamHealth",true,false)
		if _live(health) and health is Control: return health.global_position+health.size*Vector2(.5,.2)
		return host.size*Vector2(.25,.55)
	return Vector2.ZERO

func _owned_live(node) -> bool:
	return _live(node) and is_instance_valid(host) and host.is_ancestor_of(node)

func _live(node) -> bool:
	if not is_instance_valid(node) or not node is Node or not node.is_inside_tree(): return false
	var cursor: Node=node
	while cursor!=null:
		if cursor.is_queued_for_deletion(): return false
		cursor=cursor.get_parent()
	return true

func _neutral() -> Dictionary:
	return {"offset":Vector2.ZERO,"scale":Vector2.ONE,"rotation":0.0,"flash":0.0,"flash_color":Color.WHITE,"opacity":1.0,"idle_enabled":true,"pose_from":"","pose_to":"","pose_mix":0.0,"form_blend":1.0,"form_cover":1.0}

func _now() -> float:
	return Time.get_ticks_msec()*.001

func _apply_cat_assists(now: float) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	for panel in host.get_tree().get_nodes_in_group("night_battle_panels"):
		if _owned_live(panel) and panel.has_method("present_cat_assists"):
			panel.present_cat_assists(cat_assist_pulses, now, model_id, epoch)
