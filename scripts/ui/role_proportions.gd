extends RefCounted
class_name RoleProportions
## Display landmarks keep the approved masters intact while matching their scale.

const HEAD_HEIGHT := 86.0
const CANVAS_SIZE := Vector2(160,232)
const SOURCE := {
	"0201101": {"top":33.0,"chin":400.0,"bottom":943.0,"center_x":322.0,"height":222.0},
	"0202101": {"top":34.0,"chin":394.0,"bottom":942.0,"center_x":320.0,"height":224.0},
	"0203101": {"top":38.0,"chin":450.0,"bottom":942.0,"center_x":328.0,"height":226.0},
	"0204101": {"top":34.0,"chin":410.0,"bottom":943.0,"center_x":320.0,"height":218.0},
	"0205101": {"top":65.0,"chin":427.0,"bottom":942.0,"center_x":320.0,"height":222.0},
}
static var _meshes: Dictionary = {}

static func metrics(role_id: String) -> Dictionary:
	if not SOURCE.has(role_id): return {}
	var p: Dictionary = SOURCE[role_id]
	return {"source_top":float(p.top),"source_chin":float(p.chin),"source_bottom":float(p.bottom),"source_center_x":float(p.center_x),"head_height":HEAD_HEIGHT,"total_height":float(p.height),"source_head_height":float(p.chin)-float(p.top)}

static func _map_y(y: float, p: Dictionary) -> float:
	var head_scale := HEAD_HEIGHT / (float(p.chin)-float(p.top))
	var chin_y := -float(p.height) + HEAD_HEIGHT
	if y <= float(p.chin): return -float(p.height) + (y-float(p.top))*head_scale
	var source_body := float(p.bottom)-float(p.chin)
	var target_body := float(p.height)-HEAD_HEIGHT
	var t := (y-float(p.chin))/source_body
	if t >= 1.0: return (t-1.0)*target_body
	# Match the head's slope at the neck, then distribute extra length gradually.
	var a := head_scale*source_body/target_body-1.0
	var mapped := t+a*t*(1.0-t)*(1.0-t)
	return chin_y+target_body*mapped

static func _map_x(x: float, y: float, p: Dictionary) -> float:
	var head_scale := HEAD_HEIGHT / (float(p.chin)-float(p.top))
	var body_scale := (float(p.height)-HEAD_HEIGHT)/(float(p.bottom)-float(p.chin))
	# A gentle widening keeps Soyo's sleeves and hands from becoming long and thin.
	var t := clampf((y-float(p.chin))/((float(p.bottom)-float(p.chin))*.36),0.0,1.0)
	var eased := t*t*(3.0-2.0*t)
	var scale_x := lerpf(head_scale,lerpf(head_scale,body_scale,.45),eased)
	return (x-float(p.center_x))*scale_x

static func mesh_for(role_id: String, texture_size: Vector2) -> ArrayMesh:
	if not SOURCE.has(role_id): return null
	var key := role_id+":"+str(texture_size)
	if _meshes.has(key): return _meshes[key]
	var p: Dictionary = SOURCE[role_id]
	var rows: Array[float] = [0.0,float(p.top),float(p.chin),float(p.bottom),texture_size.y]
	for y in range(12,int(texture_size.y),12): rows.append(float(y))
	rows.sort()
	var unique: Array[float] = []
	for y in rows:
		if unique.is_empty() or not is_equal_approx(y,unique[-1]): unique.append(y)
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for y in unique:
		for x in [0.0,texture_size.x]:
			vertices.append(Vector3(_map_x(x,y,p),_map_y(y,p),0))
			uv.append(Vector2(x/texture_size.x,y/texture_size.y))
	for row in range(unique.size()-1):
		var a := row*2
		indices.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_meshes[key] = mesh
	return mesh

static func draw_in_rect(canvas: CanvasItem, role_id: String, texture: Texture2D, area: Rect2) -> void:
	var mesh := mesh_for(role_id,texture.get_size())
	if mesh == null:
		var fitted := texture.get_size()*minf(area.size.x/texture.get_width(),area.size.y/texture.get_height())
		canvas.draw_texture_rect(texture,Rect2(Vector2(area.get_center().x-fitted.x*.5,area.end.y-fitted.y),fitted),false)
		return
	var scale_factor := minf(area.size.x/CANVAS_SIZE.x,area.size.y/CANVAS_SIZE.y)
	var transform := Transform2D.IDENTITY.scaled(Vector2.ONE*scale_factor)
	transform.origin = Vector2(area.get_center().x,area.end.y)
	canvas.draw_mesh(mesh,texture,transform)

static func draw_bust(canvas: CanvasItem, role_id: String, texture: Texture2D, center_x: float, top_y: float, head_height: float) -> void:
	var mesh := mesh_for(role_id,texture.get_size())
	if mesh == null: return
	var scale_factor := head_height/HEAD_HEIGHT
	var transform := Transform2D.IDENTITY.scaled(Vector2.ONE*scale_factor)
	transform.origin = Vector2(center_x,top_y+float(SOURCE[role_id].height)*scale_factor)
	canvas.draw_mesh(mesh,texture,transform)

static func portrait_region(role_id: String) -> Rect2:
	if not SOURCE.has(role_id): return Rect2(40,12,560,560)
	var p: Dictionary = SOURCE[role_id]
	var head := float(p.chin)-float(p.top)
	var edge := head*1.32
	var head_center := float(p.center_x)-17.0
	return Rect2(clampf(head_center-edge*.5,0.0,640.0-edge),float(p.top)-head*.04,edge,edge)
