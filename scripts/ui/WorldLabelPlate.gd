extends RefCounted

## A camera-facing backplate in the same world units as its Label3D.
## The shared shader rounds the corners without extra textures or viewports.
static var shader: Shader

static func attach(label: Label3D, dimensions: Vector2) -> ShaderMaterial:
	if not shader:
		shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;
uniform vec2 extent;
uniform vec4 edge : source_color = vec4(0.37, 0.68, 0.61, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = abs(UV - 0.5) * extent - extent * 0.5 + 0.12;
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.12;
	ALBEDO = mix(vec3(0.028, 0.14, 0.17), edge.rgb, smoothstep(-0.042, -0.015, d));
	ALPHA = 0.92 * (1.0 - smoothstep(-0.015, 0.0, d));
}
"""
	var plate := MeshInstance3D.new()
	plate.name = "Nameplate"
	var quad := QuadMesh.new()
	quad.size = dimensions
	plate.mesh = quad
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 8
	material.set_shader_parameter("extent", dimensions)
	plate.material_override = material
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.render_priority = 10
	label.outline_render_priority = 9
	label.add_child(plate)
	return material
