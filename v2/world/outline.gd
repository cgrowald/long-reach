extends RefCounted
## Face-lift F1: put the outline post-process (outline.gdshader) on a camera. One call per camera.

const LAYER := 1 << 18
const SHADER := preload("res://v2/world/outline.gdshader")


static func attach(cam: Camera3D, strength := 0.85) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1, 1)
	q.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("strength", strength)
	m.render_priority = 10          # after the garage dither pass, which repaints the screen
	q.material_override = m
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0, 0, -0.2)
	q.name = "Outline"
	q.layers = LAYER                     # its own layer: other cameras in the same world don't run the pass
	cam.cull_mask |= LAYER
	cam.add_child(q)
	return q
