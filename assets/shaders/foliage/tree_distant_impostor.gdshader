shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// GTA 6-Style Hemispherical Octahedral Tree Impostor Shader (LOD2, >150m, Godot 4.3 Forward+)
// Features:
// - Designed for tightly trimmed 8-vertex silhouette hull meshes (slashes aerial transparent overdraw)
// - Hemispherical octahedral atlas UV + optional normal map & depth parallax hooks
//   (directly compatible with Godot 4 Octahedral Impostor LOD baked sheets when octa_grid_size > 1x1)
// - Overhead flyover pitch blend (side silhouette -> top-down crown) when using 1x1 procedural fallback
// - Coverage-preserving mipmap alpha boost so distant forests stay thick and lush from 400m+ altitude

group_uniforms impostor_textures;
uniform sampler2D tex_impostor : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_top_crown : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_impostor_normal : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_impostor_depth : filter_linear_mipmap, repeat_disable;
uniform bool use_normal_map = false;
uniform bool use_depth_parallax = false;
uniform float depth_parallax_strength : hint_range(0.0, 0.15) = 0.04;
// Set vec2(8.0, 8.0) or vec2(12.0, 12.0) when supplying a baked Hemispherical Octahedral atlas
uniform vec2 octa_grid_size = vec2(1.0, 1.0);

group_uniforms coverage_and_shading;
uniform float alpha_scissor_threshold : hint_range(0.05, 0.95) = 0.40;
uniform float mip_alpha_boost : hint_range(0.0, 0.95) = 0.44;
uniform vec3 tint_color : source_color = vec3(0.76, 0.82, 0.64);
uniform float backlight_strength : hint_range(0.0, 1.5) = 0.24;
uniform vec3 backlight_tint : source_color = vec3(0.90, 0.98, 0.46);

varying vec2 v_atlas_uv;
varying vec3 v_inst_col;
varying float v_overhead_blend;
varying vec2 v_view_parallax;
varying vec3 v_world_up_n;

// Upper-hemisphere octahedral mapping (sides + top-down views for aerial flight)
vec2 hemi_octa_encode(vec3 dir) {
	dir.y = max(dir.y, 0.0);
	dir /= (abs(dir.x) + abs(dir.y) + abs(dir.z) + 0.0001);
	vec2 oct = vec2(dir.x + dir.z, dir.z - dir.x);
	return clamp(oct * 0.5 + 0.5, vec2(0.0), vec2(0.999));
}

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float scale_x = length(MODEL_MATRIX[0].xyz);
	float scale_y = length(MODEL_MATRIX[1].xyz);

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = cam_pos - world_origin;
	float cam_dist = max(length(to_cam), 0.001);
	vec3 view_dir_ws = to_cam / cam_dist;

	// Pitch factor: 0.0 at horizon, 1.0 when flying directly overhead
	float pitch = clamp(view_dir_ws.y, 0.0, 1.0);
	v_overhead_blend = smoothstep(0.45, 0.82, pitch);

	// Blend cylindrical upright billboard smoothly toward spherical billboard during overhead flight
	// so trees never flatten to thin horizontal slivers when viewed from 400m above!
	vec3 cam_right = vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z);
	if (dot(cam_right, cam_right) < 0.0001) {
		cam_right = vec3(1.0, 0.0, 0.0);
	} else {
		cam_right = normalize(cam_right);
	}
	vec3 spherical_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 billboard_up = normalize(mix(vec3(0.0, 1.0, 0.0), spherical_up, v_overhead_blend * 0.78));

	vec3 billboard_ws = world_origin
		+ cam_right * (VERTEX.x * scale_x)
		+ billboard_up * (VERTEX.y * scale_y);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(billboard_ws, 1.0)).xyz;

	// Hemispherical octahedral atlas lookup (when baked sheet is assigned)
	if (octa_grid_size.x > 1.5 || octa_grid_size.y > 1.5) {
		vec3 view_dir_local = normalize(inverse(mat3(MODEL_MATRIX)) * view_dir_ws);
		vec2 cell_f = floor(hemi_octa_encode(view_dir_local) * octa_grid_size);
		v_atlas_uv = (cell_f + UV) / octa_grid_size;
		v_overhead_blend = 0.0; // Atlas already contains native top-down cells!
	} else {
		v_atlas_uv = UV;
	}

	v_view_parallax = vec2(dot(view_dir_ws, cam_right), dot(view_dir_ws, billboard_up));
	v_inst_col = COLOR.rgb;
	// Fluffy crown normal tilted gently toward zenith + camera for volumetric aerial shading
	v_world_up_n = normalize(vec3((UV.x - 0.5) * 0.6, 0.82, (0.5 - UV.y) * 0.4));
}

void fragment() {
	vec2 sample_uv = v_atlas_uv;
	if (use_depth_parallax) {
		float d = texture(tex_impostor_depth, sample_uv).r - 0.5;
		sample_uv = clamp(sample_uv + v_view_parallax * d * depth_parallax_strength, vec2(0.001), vec2(0.999));
	}

	vec4 tex_side = texture(tex_impostor, sample_uv);
	vec4 tex_top = texture(tex_top_crown, UV);
	vec4 tex = mix(tex_side, tex_top, v_overhead_blend);

	// Coverage-preserving mipmap alpha boost prevents forests looking sparse/bald from high altitude
	vec2 tex_sz = vec2(textureSize(tex_impostor, 0));
	vec2 dx_v = dFdx(sample_uv * tex_sz);
	vec2 dy_v = dFdy(sample_uv * tex_sz);
	float mip_est = max(0.0, 0.5 * log2(max(dot(dx_v, dx_v), dot(dy_v, dy_v)) + 0.0001));
	float cov_alpha = clamp(tex.a * (1.0 + mip_est * mip_alpha_boost), 0.0, 1.0);

	ALPHA = cov_alpha;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;

	if (use_normal_map) {
		NORMAL_MAP = texture(tex_impostor_normal, sample_uv).rgb;
		NORMAL_MAP_DEPTH = 1.0;
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(v_world_up_n, 0.0)).xyz);
	}

	vec3 inst_lin = OUTPUT_IS_SRGB ? v_inst_col : pow(max(v_inst_col, vec3(0.0)), vec3(2.2));
	vec3 col = tex.rgb * tint_color * inst_lin;
	ALBEDO = col;
	ROUGHNESS = 0.88;
	SPECULAR = 0.08;
	METALLIC = 0.0;
	BACKLIGHT = col * backlight_tint * backlight_strength * clamp(1.0 - UV.y, 0.0, 1.0);
}
