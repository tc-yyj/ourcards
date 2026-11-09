extends RefCounted
## One canvas shader, separate materials: body feedback never recolors the HUD.

static var _shader: Shader

static func create_material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type canvas_item;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform float motion_opacity : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 source = COLOR;
	source.rgb = mix(source.rgb, flash_color.rgb, flash_amount);
	source.a *= motion_opacity;
	COLOR = source;
}
"""
	var material := ShaderMaterial.new()
	material.shader = _shader
	return material

static func update(material: ShaderMaterial, state: Dictionary) -> void:
	material.set_shader_parameter("flash_amount", clampf(float(state.get("flash", 0.0)), 0.0, 1.0))
	material.set_shader_parameter("flash_color", state.get("flash_color", Color.WHITE))
	material.set_shader_parameter("motion_opacity", clampf(float(state.get("opacity", 1.0)), 0.0, 1.0))
