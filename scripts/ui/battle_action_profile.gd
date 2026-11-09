extends RefCounted
## Shared presentation timings. Reading a card never changes resolution or input timing.

static func for_card(card: Dictionary, soyo_actions: bool = false) -> Dictionary:
	var owners: Array = card.get("owner_ids", [])
	var kind := "dual" if owners.size() > 1 else str(card.get("type", "skill"))
	if kind not in ["attack", "power", "dual"]: kind = "skill"
	if soyo_actions and owners == ["0203101"]:
		var id := str(card.get("id",""))
		if id == "0103199": kind = "soyo_magical_kick"
		elif id == "0103101": kind = "soyo_normal_climax"
		elif id == "0103205": kind = "soyo_normal_question"
		elif id == "0103301": kind = "soyo_normal_kneel"
		elif id == "0103302": pass # The real transform event establishes the form once.
		elif kind == "attack": kind = "soyo_normal_reach"
		else: kind = "soyo_normal_support"
	return {"kind":kind, "impact":.22, "release":.10, "duration":_duration(kind)}

static func _duration(kind: String) -> float:
	if kind == "soyo_magical_kick" or kind == "soyo_normal_reach" or kind == "soyo_normal_climax": return .48
	if kind.begins_with("soyo_normal_"): return .46
	return {"attack":.48, "skill":.46, "cast":.46, "power":.58, "dual":.54}.get(kind, .48)

static func sample(kind: String, t: float, direction: float) -> Dictionary:
	if kind == "soyo_magical_kick": return _magical_kick(t,direction)
	if kind.begins_with("soyo_normal_"):
		var state := sample("attack" if kind == "soyo_normal_reach" else "skill",t,direction)
		var seconds := clampf(t,0,1)*_duration(kind)
		state["pose_from"]=""
		state["pose_to"]=kind.trim_prefix("soyo_").trim_suffix("_attack")
		state["pose_mix"]=_ease(clampf(seconds/.08,0,1))*(1-_ease(clampf((seconds-(_duration(kind)-.10))/.10,0,1)))
		if kind == "soyo_normal_climax":
			if seconds < .10:state.pose_to="normal_question"
			elif seconds < .16:state.pose_from="normal_question";state.pose_to="normal_climax";state.pose_mix=_ease((seconds-.10)/.06)
			elif seconds < .31:state.pose_from="normal_climax";state.pose_to=state.pose_from;state.pose_mix=0
			elif seconds < .37:state.pose_from="normal_climax";state.pose_to="normal_question";state.pose_mix=_ease((seconds-.31)/.06)
			else:state.pose_from="normal_question";state.pose_to="";state.pose_mix=_ease(clampf((seconds-.37)/.11,0,1))
		state.offset *= .45
		state.rotation *= .5
		if kind == "soyo_normal_kneel":state.offset=Vector2.ZERO;state.scale=Vector2.ONE;state.rotation=0
		return state
	var seconds := clampf(t, 0.0, 1.0) * _duration(kind)
	var anticipate := _ease(clampf(seconds/.10, 0.0, 1.0))
	var release := 1.0 - pow(1.0-clampf((seconds-.10)/.12,0.0,1.0), 3.0)
	var recover := _ease(clampf((seconds-.255)/(_duration(kind)-.255),0.0,1.0))
	var anticipation := anticipate * (1.0-release)
	var follow := release * (1.0-recover)
	var state := {"offset":Vector2.ZERO,"scale":Vector2.ONE,"rotation":0.0,"flash":0.0}
	match kind:
		"attack", "dual":
			var reach := 24.0 if kind == "attack" else 19.0
			state.offset = Vector2(direction*(-6.0*anticipation+reach*follow),2.6*anticipation-6.0*follow)
			state.scale += Vector2(.028,-.038)*anticipation + Vector2(-.012,.028)*follow
			state.rotation = direction*(-.027*anticipation+.043*follow)
		"power":
			state.offset = Vector2(direction*(-2.5*anticipation+2.0*follow),3.0*anticipation-10.0*follow)
			state.scale += Vector2(.032,-.04)*anticipation+Vector2(.025,.04)*follow
			state.rotation = direction*(-.014*anticipation+.009*follow)
			state.flash = follow*.18
		_:
			state.offset = Vector2(direction*(-2.5*anticipation+5.0*follow),2.0*anticipation-7.0*follow)
			state.scale += Vector2(.02,-.025)*anticipation+Vector2(.012,.025)*follow
			state.rotation = direction*(-.016*anticipation+.018*follow)
			state.flash = follow*.075
	return state

static func _magical_kick(t: float, direction: float) -> Dictionary:
	var seconds:=clampf(t,0,1)*.48
	# Body roots follow a continuous, shared anatomical track. Landmarks stay
	# independent of source alpha bounds; 220ms impact and 480ms release stay fixed.
	var times: Array[float]=[0.0,.06,.14,.22,.275,.33,.48]
	var points: Array[Vector2]=[Vector2.ZERO,Vector2(0,12),Vector2(8,-8),Vector2(22,-10),Vector2(15,-3),Vector2(8,14),Vector2.ZERO]
	var offset:=Vector2.ZERO
	for index in range(times.size()-1):
		if seconds <= times[index+1]:
			offset=points[index].lerp(points[index+1],_ease(clampf((seconds-times[index])/(times[index+1]-times[index]),0,1)))
			break
	offset.x *= direction
	var from_key:=""
	var to_key:="magical_prep"
	var blend:=_ease(clampf(seconds/.06,0,1))
	if seconds >= .08 and seconds < .14:from_key="magical_prep";to_key="magical_takeoff";blend=_ease((seconds-.08)/.06)
	elif seconds >= .14 and seconds < .16:from_key="magical_takeoff";to_key=from_key;blend=0
	elif seconds >= .16 and seconds < .20:from_key="magical_takeoff";to_key="magical_kick";blend=_ease((seconds-.16)/.04)
	elif seconds >= .20 and seconds < .24:from_key="magical_kick";to_key=from_key;blend=0
	elif seconds >= .24 and seconds < .275:from_key="magical_kick";to_key="magical_recoil";blend=_ease((seconds-.24)/.035)
	elif seconds >= .275 and seconds < .29:from_key="magical_recoil";to_key=from_key;blend=0
	elif seconds >= .29 and seconds < .33:from_key="magical_recoil";to_key="magical_land";blend=_ease((seconds-.29)/.04)
	elif seconds >= .33 and seconds < .40:from_key="magical_land";to_key=from_key;blend=0
	elif seconds >= .40:from_key="magical_land";to_key="";blend=_ease(clampf((seconds-.40)/.08,0,1))
	return {"offset":offset,"scale":Vector2.ONE,"rotation":0.0,"flash":0.0,"pose_from":from_key,"pose_to":to_key,"pose_mix":blend}

static func _ease(t: float) -> float:
	return t*t*(3.0-2.0*t)
