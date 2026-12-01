shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.45;
uniform float sway_amp : hint_range(0.0, 0.5) = 0.08;
uniform float sway_speed : hint_range(0.0, 6.0) = 1.6;
uniform float base_ao : hint_range(0.0, 1.0) = 0.62;

varying float v_crown;

void vertex() {
	// Support both 2-row 4x2 foliage atlas UVs (Row 0: [0,0.5], Row 1: [0.5,1.0])
	// and full-tile UVs: local_v = 0.0 at crown top, 1.0 at rooted base.
	float local_v = (UV.y < 0.5) ? (UV.y * 2.0) : ((UV.y - 0.5) * 2.0);
	float crown = clamp(1.0 - local_v, 0.0, 1.0);
	v_crown = crown;

	float t = mod(TIME, 3600.0) * sway_speed;
	vec2 world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float phase = world_xz.x * 0.42 + world_xz.y * 0.31;
	float gust = sin(t + phase) * 0.72 + sin(t * 2.13 + phase * 1.7) * 0.28;
	float flutter = cos(t * 1.47 + phase * 0.85) * 0.45;
	float bend = crown * crown * sway_amp;

	VERTEX.x += gust * bend;
	VERTEX.z += flutter * bend * 0.65;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	float base_lit = (base_ao < 0.45) ? (1.0 - base_ao) : base_ao;
	float ao_grad = mix(base_lit, 1.08, v_crown);
	ALBEDO = tex.rgb * COLOR.rgb * ao_grad;
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
}
