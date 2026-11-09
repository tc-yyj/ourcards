extends RefCounted
## Manual body landmarks, independent of alpha bounds. Existing standing masters are never changed.
const Art = preload("res://scripts/ui/art_assets.gd")
const Proportions = preload("res://scripts/ui/role_proportions.gd")
const ROOT := "res://assets/art_soyo_20261108/poses/"
const MAGICAL_REFERENCE := {"head":316.949,"pelvis":Vector2(314,700)}
const POSES := {
	"magical_prep":{"file":"SOYO-MAG-PREP-v02.png","head":440.729,"pelvis":Vector2(525,1085)},
	"magical_takeoff":{"file":"SOYO-MAG-TAKEOFF-v01.png","head":436.0,"pelvis":Vector2(521,967)},
	"magical_recoil":{"file":"SOYO-MAG-RECOIL-v01.png","head":438.0,"pelvis":Vector2(482,1004)},
	"magical_kick":{"file":"SOYO-MAG-KICK-v02.png","head":409.684,"pelvis":Vector2(775,695)},
	"magical_land":{"file":"SOYO-MAG-LAND-v02.png","head":483.198,"pelvis":Vector2(515,1115)},
	"normal_reach":{"file":"SOYO-NORMAL-REACH-v01.png","top":65.0,"chin":721.0,"pelvis":Vector2(431,1124),"foot":1498.0},
	"normal_support":{"file":"SOYO-NORMAL-SUPPORT-v01.png","top":61.0,"chin":735.0,"pelvis":Vector2(505,1134),"foot":1504.0},
	"normal_cover":{"file":"SOYO-NORMAL-COVER-v01.png","top":73.0,"chin":733.0,"pelvis":Vector2(515,1134),"foot":1501.0},
	"normal_question":{"file":"SOYO-NORMAL-QUESTION-v01.png","top":64.0,"chin":736.0,"pelvis":Vector2(520,1125),"foot":1510.0},
	"normal_climax":{"file":"SOYO-NORMAL-CLIMAX-v01.png","top":66.0,"chin":736.0,"pelvis":Vector2(520,1125),"foot":1505.0},
	"normal_kneel":{"file":"SOYO-NORMAL-KNEEL-v02.png","head":620.0,"pelvis":Vector2(570,1150),"ground":Vector2(555,1338)},
}
static var _textures: Dictionary = {}
static var _meshes: Dictionary = {}

static func texture(key: String) -> Texture2D:
	if not POSES.has(key): return null
	if not _textures.has(key): _textures[key] = load(ROOT + str(POSES[key].file)) as Texture2D
	return _textures[key]

static func draw_body(canvas: CanvasItem, actor: Control) -> void:
	var state: Dictionary = actor.motion_state
	var magical := bool(actor.presentation_form.get("active",false)) and actor.form_texture != null
	var transition := clampf(float(state.get("form_blend",1.0)),0,1) if magical else 0.0
	if magical and transition < .999:
		# A real transform event shows the brief embarrassed pose, then establishes
		# the existing magical standing master. Loading a transformed save skips it.
		var cover := clampf(float(state.get("form_cover",1.0)),0,1)
		_draw_standing(canvas,actor,false,(1-transition)*(1-cover))
		_draw_pose(canvas,actor,"normal_cover",(1-transition)*cover)
		_draw_pair(canvas,actor,true,transition)
	else:
		_draw_pair(canvas,actor,magical,1.0)

static func _draw_pair(canvas: CanvasItem, actor: Control, magical: bool, opacity: float) -> void:
	var state: Dictionary = actor.motion_state
	var from_key := str(state.get("pose_from",""))
	var to_key := str(state.get("pose_to",""))
	var prefix := "magical_" if magical else "normal_"
	if not from_key.begins_with(prefix): from_key = ""
	if not to_key.begins_with(prefix): to_key = ""
	var blend := clampf(float(state.get("pose_mix",0.0)),0,1)
	if from_key == to_key:
		_draw_one(canvas,actor,from_key,magical,opacity)
	else:
		_draw_one(canvas,actor,from_key,magical,opacity*(1-blend))
		_draw_one(canvas,actor,to_key,magical,opacity*blend)

static func _draw_one(canvas: CanvasItem, actor: Control, key: String, magical: bool, opacity: float) -> void:
	if key.is_empty(): _draw_standing(canvas,actor,magical,opacity)
	else: _draw_pose(canvas,actor,key,opacity)

static func _magical_geometry(actor: Control) -> Dictionary:
	var bounds := Vector2(maxf(actor.size.x-6,1),maxf(actor.size.y-35,1))
	var bbox: Array = actor.form_profile.get("alpha_bbox_xyxy",[27,121,544,944])
	var foot: Array = actor.form_profile.get("foot_anchor_px",[320,944])
	var factor := minf(bounds.x/maxf(1,float(bbox[2])-float(bbox[0])),bounds.y/maxf(1,float(foot[1])-float(bbox[1])))
	return {"factor":factor,"origin":Vector2(actor.size.x*.5-float(foot[0])*factor,bounds.y-float(foot[1])*factor)}

static func _draw_standing(canvas: CanvasItem, actor: Control, magical: bool, opacity: float) -> void:
	if opacity <= .001: return
	var color := Color(1,1,1,opacity)
	if magical and actor.form_texture != null:
		var geometry := _magical_geometry(actor)
		canvas.draw_texture_rect(actor.form_texture,Rect2(geometry.origin,actor.form_texture.get_size()*float(geometry.factor)),false,color)
	else:
		var image := Art.role_texture("0203101")
		if image == null: return
		var area := Rect2(3,0,maxf(actor.size.x-6,1),maxf(actor.size.y-35,1))
		var factor := minf(area.size.x/Proportions.CANVAS_SIZE.x,area.size.y/Proportions.CANVAS_SIZE.y)
		var transform := Transform2D.IDENTITY.scaled(Vector2.ONE*factor)
		transform.origin=Vector2(area.get_center().x,area.end.y)
		canvas.draw_mesh(Proportions.mesh_for("0203101",image.get_size()),image,transform,color)

static func _draw_pose(canvas: CanvasItem, actor: Control, key: String, opacity: float) -> void:
	if opacity <= .001 or not POSES.has(key): return
	var image := texture(key)
	if image == null: return
	var data: Dictionary = POSES[key]
	if key.begins_with("magical_"):
		var geometry := _magical_geometry(actor)
		var root := Vector2(geometry.origin)+Vector2(MAGICAL_REFERENCE.pelvis)*float(geometry.factor)
		var factor := float(geometry.factor)*float(MAGICAL_REFERENCE.head)/float(data.head)
		canvas.draw_texture_rect(image,Rect2(root-Vector2(data.pelvis)*factor,image.get_size()*factor),false,Color(1,1,1,opacity))
	elif key == "normal_kneel":
		# The knees contact the same stage floor. A hand-authored anatomical
		# ground marker lets the pelvis lower naturally, with no alpha-bound fit.
		var area := Rect2(3,0,maxf(actor.size.x-6,1),maxf(actor.size.y-35,1))
		var reference_factor := minf(area.size.x/Proportions.CANVAS_SIZE.x,area.size.y/Proportions.CANVAS_SIZE.y)
		var factor := reference_factor*Proportions.HEAD_HEIGHT/float(data.head)
		canvas.draw_texture_rect(image,Rect2(Vector2(area.get_center().x,area.end.y)-Vector2(data.ground)*factor,image.get_size()*factor),false,Color(1,1,1,opacity))
	else:
		var area := Rect2(3,0,maxf(actor.size.x-6,1),maxf(actor.size.y-35,1))
		var factor := minf(area.size.x/Proportions.CANVAS_SIZE.x,area.size.y/Proportions.CANVAS_SIZE.y)
		var transform := Transform2D.IDENTITY.scaled(Vector2.ONE*factor)
		transform.origin=Vector2(area.get_center().x,area.end.y)
		canvas.draw_mesh(_normal_mesh(key,image.get_size()),image,transform,Color(1,1,1,opacity))

static func _normal_mesh(key: String, image_size: Vector2) -> ArrayMesh:
	if _meshes.has(key): return _meshes[key]
	var data: Dictionary = POSES[key]
	var reference: Dictionary = Proportions.SOURCE["0203101"]
	var pelvis_y := Proportions._map_y(720.0,reference)
	var head_scale := Proportions.HEAD_HEIGHT/(float(data.chin)-float(data.top))
	var torso_height := pelvis_y-(-float(reference.height)+Proportions.HEAD_HEIGHT)
	var leg_height := -pelvis_y
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var rows: Array[float] = [0.0,float(data.top),float(data.chin),float(data.pelvis.y),float(data.foot),image_size.y]
	for y in range(8,int(image_size.y),8): rows.append(float(y))
	rows.sort()
	for y in rows:
		var mapped_y: float
		if y <= float(data.chin): mapped_y = -float(reference.height)+(y-float(data.top))*head_scale
		elif y <= float(data.pelvis.y): mapped_y=pelvis_y+(y-float(data.pelvis.y))*torso_height/(float(data.pelvis.y)-float(data.chin))
		else: mapped_y=(y-float(data.foot))*leg_height/(float(data.foot)-float(data.pelvis.y))
		var body_scale := (float(reference.height)-Proportions.HEAD_HEIGHT)/(float(data.foot)-float(data.chin))
		var t := clampf((y-float(data.chin))/((float(data.foot)-float(data.chin))*.36),0,1)
		var width_scale := lerpf(head_scale,lerpf(head_scale,body_scale,.45),t*t*(3-2*t))
		for x in [0.0,image_size.x]:
			vertices.append(Vector3((x-float(data.pelvis.x))*width_scale,mapped_y,0))
			uv.append(Vector2(x/image_size.x,y/image_size.y))
	for row in range(rows.size()-1):
		var a:=row*2
		indices.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_meshes[key]=mesh
	return mesh
