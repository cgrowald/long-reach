// Face-lift F1 (docs/FACELIFT.md): crisp dark outlines round every shape, the "diorama" look.
// A full-screen quad in front of the camera; it finds edges in the depth and normal buffers and inks them.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.02, 0.025, 0.03);
uniform float strength = 0.85;
uniform float thickness = 1.0;
uniform float depth_k = 0.06;     // relative depth jump that counts as an edge
uniform float normal_k = 0.5;     // normal change that counts as an edge

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 px = thickness / VIEWPORT_SIZE;
	float c = lin_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 n = texture(normal_tex, SCREEN_UV).xyz * 2.0 - 1.0;
	float e = 0.0;
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		vec2 uv = SCREEN_UV + offs[i];
		float d = lin_depth(uv, INV_PROJECTION_MATRIX);
		if (c - d > c * depth_k) {          // only the nearer side gets the line
			e = 1.0;
		}
		vec3 m = texture(normal_tex, uv).xyz * 2.0 - 1.0;
		if (d < c * (1.0 + depth_k) && dot(n, m) < 1.0 - normal_k) {
			e = max(e, 0.6);
		}
	}
	float far_fade = 1.0 - smoothstep(60.0, 120.0, c);
	ALBEDO = ink;
	ALPHA = e * strength * far_fade;
}
