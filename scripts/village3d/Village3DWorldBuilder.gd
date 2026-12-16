class_name Village3DWorldBuilder
extends RefCounted

## Builds the polished 64m x 64m Flemish Medieval Village diorama + rolling Flanders horizon,
## continuous splatmap terrain shader (blue-slate Belgian cobblestones, trodden dirt lanes,
## Flanders olive-meadow grass), dressed stone canal quays, reflective canal water with
## moored bobbing rowboat, MultiMeshInstance3D wind-swaying grass tufts/reeds/stones,
## atmospheric lighting moods, chimney smoke, and dynamic RigidBody3D sandbox props.

var loader
var world_root: Node3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var lantern_lights: Array[OmniLight3D] = []
var forge_light: OmniLight3D = null
var water_mesh: MeshInstance3D = null
var water_shader_mat: ShaderMaterial = null
var moored_boat: Node3D = null
var physics_props: Array[RigidBody3D] = []
var _prop_spawns: Array[Dictionary] = []
var current_mood: String = "afternoon"


func build(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()

	_setup_lighting_and_sky()
	_build_terrain_and_canal()
	_build_distant_flanders_horizon()
	_build_perimeter_bounds()
	_place_architecture_and_props()
	_scatter_ground_foliage_and_rocks()
	_spawn_physics_props()
	set_time_mood("afternoon")


func update_ambient_motion(time_sec: float) -> void:
	if forge_light != null:
		forge_light.light_energy = 2.15 + sin(time_sec * 12.5) * 0.42 + cos(time_sec * 7.3) * 0.18
	if moored_boat != null and is_instance_valid(moored_boat):
		moored_boat.position.y = -0.50 + sin(time_sec * 1.45) * 0.032
		moored_boat.rotation.z = sin(time_sec * 1.15) * 0.032
		moored_boat.rotation.x = cos(time_sec * 0.92) * 0.016


func _setup_lighting_and_sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.tonemap_white = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.34
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.75
	env.fog_enabled = true
	env.fog_density = 0.0052
	env.fog_sky_affect = 0.42
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.06

	world_env = WorldEnvironment.new()
	world_env.name = "VillageEnvironment"
	world_env.environment = env
	world_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 56.0
	sun_light.directional_shadow_fade_start = 0.82
	sun_light.shadow_bias = 0.025
	sun_light.shadow_normal_bias = 1.2
	sun_light.shadow_blur = 1.6
	world_root.add_child(sun_light)


func set_time_mood(mood: String) -> void:
	current_mood = mood
	var env := world_env.environment
	match mood:
		"sunset":
			sky_mat.sky_top_color = Color(0.22, 0.28, 0.48)
			sky_mat.sky_horizon_color = Color(0.94, 0.58, 0.30)
			sky_mat.ground_horizon_color = Color(0.46, 0.34, 0.22)
			sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.10)
			sky_mat.sun_angle_max = 18.0
			sun_light.rotation_degrees = Vector3(-16.0, 44.0, 0.0)
			sun_light.light_color = Color(1.0, 0.68, 0.40)
			sun_light.light_energy = 1.40
			env.ambient_light_energy = 0.38
			env.fog_light_color = Color(0.86, 0.58, 0.38)
			env.fog_density = 0.0068
			_set_lantern_energy(2.8)
		"night":
			sky_mat.sky_top_color = Color(0.03, 0.05, 0.13)
			sky_mat.sky_horizon_color = Color(0.11, 0.16, 0.29)
			sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
			sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.07)
			sun_light.rotation_degrees = Vector3(-44.0, -35.0, 0.0)
			sun_light.light_color = Color(0.56, 0.70, 0.98)
			sun_light.light_energy = 0.46
			env.ambient_light_energy = 0.30
			env.fog_light_color = Color(0.08, 0.12, 0.22)
			env.fog_density = 0.0076
			_set_lantern_energy(4.6)
		_:
			# Golden medieval Flanders afternoon matching ref_village_square.jpg!
			current_mood = "afternoon"
			sky_mat.sky_top_color = Color(0.32, 0.55, 0.80)
			sky_mat.sky_horizon_color = Color(0.92, 0.85, 0.70)
			sky_mat.ground_horizon_color = Color(0.45, 0.48, 0.32)
			sky_mat.ground_bottom_color = Color(0.18, 0.24, 0.13)
			sky_mat.sun_angle_max = 14.0
			sun_light.rotation_degrees = Vector3(-27.0, 38.0, 0.0)
			sun_light.light_color = Color(1.0, 0.89, 0.72)
			sun_light.light_energy = 1.42
			env.ambient_light_energy = 0.44
			env.fog_light_color = Color(0.88, 0.81, 0.67)
			env.fog_density = 0.0048
			_set_lantern_energy(1.35)


func _set_lantern_energy(energy: float) -> void:
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


func _add_invisible_collider(parent: Node3D, col_name: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = col_name
	sb.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_static_box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material, cast_sh: bool = false) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _make_terrain_splatmap_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D tex_cobble_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cobble_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.30 + vnoise(p * 4.47 + 19.3) * 0.15;
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float n_macro = fbm(wp * 0.09);
	float n_edge = (fbm(wp * 0.34) - 0.5) * 2.4;

	// Organic cobblestone plaza + bridge road + west lane + east orchard lane
	float d_sq = sd_round_box(wp - vec2(-1.8, 0.0), vec2(12.2, 11.4), 2.4);
	float d_bridge_w = sd_round_box(wp - vec2(9.8, 0.0), vec2(3.6, 2.3), 0.8);
	float d_bridge_e = sd_round_box(wp - vec2(23.5, 0.0), vec2(4.6, 2.2), 0.8);
	float d_lane_w = sd_round_box(wp - vec2(-17.8, -0.4), vec2(5.4, 2.3), 0.9);
	float d_canal_quay = sd_round_box(wp - vec2(11.1, 0.0), vec2(1.5, 19.5), 0.5);
	float d_cobble = min(min(min(d_sq, d_bridge_w), min(d_bridge_e, d_lane_w)), d_canal_quay) + n_edge * 0.85;

	// Soft trodden dirt shoulder ringing the cobblestones & curving into lanes
	float cobble_w = 1.0 - smoothstep(-0.75, 0.85, d_cobble);
	float dirt_band = (1.0 - smoothstep(-0.4, 3.2, d_cobble)) * (1.0 - cobble_w * 0.82);
	// Subtle warm wheel-rut dirt worn across square plaza toward bridge
	float rut_path = 1.0 - smoothstep(0.0, 2.4, abs(wp.y + sin(wp.x * 0.14) * 1.35));
	float dirt_w = clamp(dirt_band + rut_path * 0.30 * cobble_w * smoothstep(0.32, 0.72, fbm(wp * 0.25)), 0.0, 1.0);
	// Reduce cobble where dirt wears through slightly
	float c_final = clamp(cobble_w * (1.0 - dirt_w * 0.65), 0.0, 1.0);
	float d_final = clamp(dirt_w, 0.0, 1.0);
	float g_final = clamp(1.0 - c_final - d_final, 0.0, 1.0);
	float w_sum = max(c_final + d_final + g_final, 0.001);
	c_final /= w_sum;
	d_final /= w_sum;
	g_final /= w_sum;

	// Crisp real-world UV scaling (~2.3m per Belgian cobble sheet -> realistic small setts!)
	vec2 uv_c = wp * 0.42;
	vec2 uv_d = wp * 0.26;
	vec2 uv_g = wp * 0.22;

	vec3 c_alb = texture(tex_cobble_alb, uv_c).rgb;
	vec3 d_alb = texture(tex_dirt_alb, uv_d).rgb;
	vec3 g_alb = texture(tex_grass_alb, uv_g).rgb;

	vec3 c_nrm = texture(tex_cobble_nrm, uv_c).rgb;
	vec3 d_nrm = texture(tex_dirt_nrm, uv_d).rgb;
	vec3 g_nrm = texture(tex_grass_nrm, uv_g).rgb;

	vec3 alb = c_alb * c_final + d_alb * d_final + g_alb * g_final;
	// Macro variation breaks up tiling completely across the entire 64m village!
	alb *= (0.86 + n_macro * 0.28);

	// Ground-contact damp moss darkening right alongside canal quay edges
	float quay_dist = min(abs(wp.x - 12.4), abs(wp.x - 19.6));
	float quay_damp = 1.0 - smoothstep(0.0, 1.4, quay_dist);
	alb = mix(alb, alb * vec3(0.72, 0.78, 0.66), quay_damp * 0.45);

	ALBEDO = alb;
	NORMAL_MAP = normalize(c_nrm * c_final + d_nrm * d_final + g_nrm * g_final);
	NORMAL_MAP_DEPTH = mix(0.85, 1.35, c_final);
	ROUGHNESS = c_final * 0.78 + d_final * 0.92 + g_final * 0.90;
	METALLIC = 0.0;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	var t_ca: Texture2D = loader.load_texture("cobble_stone_albedo.png")
	var t_cn: Texture2D = loader.load_texture("cobble_stone_normal.png")
	var t_da: Texture2D = loader.load_texture("dirt_path_albedo.png")
	var t_dn: Texture2D = loader.load_texture("dirt_path_normal.png")
	var t_ga: Texture2D = loader.load_texture("grass_meadow_albedo.png")
	var t_gn: Texture2D = loader.load_texture("grass_meadow_normal.png")
	if t_ca: smat.set_shader_parameter("tex_cobble_alb", t_ca)
	if t_cn: smat.set_shader_parameter("tex_cobble_nrm", t_cn)
	if t_da: smat.set_shader_parameter("tex_dirt_alb", t_da)
	if t_dn: smat.set_shader_parameter("tex_dirt_nrm", t_dn)
	if t_ga: smat.set_shader_parameter("tex_grass_alb", t_ga)
	if t_gn: smat.set_shader_parameter("tex_grass_nrm", t_gn)
	return smat


func _build_terrain_and_canal() -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var splat_mat := _make_terrain_splatmap_material()
	var mat_stone_quay: StandardMaterial3D = loader.make_pbr_material("stone_masonry", Vector3(0.45, 0.45, 0.45), 0.84, 1.25)
	mat_stone_quay.uv1_triplanar = true
	var mat_capstone: StandardMaterial3D = loader.make_pbr_material("stone_masonry", Vector3(0.42, 0.42, 0.42), 0.78, 1.0)
	mat_capstone.uv1_triplanar = true
	mat_capstone.albedo_color = Color(0.84, 0.86, 0.88)
	var mat_bed: StandardMaterial3D = loader.make_pbr_material("cobble_stone", Vector3(4.0, 26.0, 1.0), 0.92, 0.8)
	mat_bed.albedo_color = Color(0.24, 0.30, 0.28)

	# Continuous smooth splatmap ground planes for West Bank (X -34..12.4) & East Bank (X 19.6..34)
	var west_mesh := MeshInstance3D.new()
	west_mesh.name = "WestTerrainVisual"
	var wpm := PlaneMesh.new()
	wpm.size = Vector2(46.4, 68.0)
	wpm.subdivide_width = 24
	wpm.subdivide_depth = 32
	west_mesh.mesh = wpm
	west_mesh.material_override = splat_mat
	west_mesh.position = Vector3(-10.8, 0.0, 0.0)
	west_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(west_mesh)
	_add_invisible_collider(terrain, "WestGroundCol", Vector3(46.4, 1.0, 68.0), Vector3(-10.8, -0.5, 0.0))

	var east_mesh := MeshInstance3D.new()
	east_mesh.name = "EastTerrainVisual"
	var epm := PlaneMesh.new()
	epm.size = Vector2(14.4, 68.0)
	epm.subdivide_width = 10
	epm.subdivide_depth = 32
	east_mesh.mesh = epm
	east_mesh.material_override = splat_mat
	east_mesh.position = Vector3(26.8, 0.0, 0.0)
	east_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(east_mesh)
	_add_invisible_collider(terrain, "EastGroundCol", Vector3(14.4, 1.0, 68.0), Vector3(26.8, -0.5, 0.0))

	# Canal bed & dressed mossy stone masonry quay walls + bevelled coping stones
	_add_static_box(terrain, "CanalBed", Vector3(7.6, 0.6, 130.0), Vector3(16.0, -1.75, 0.0), mat_bed)
	_add_static_box(terrain, "CanalWallWest", Vector3(0.58, 1.68, 120.0), Vector3(12.35, -0.78, 0.0), mat_stone_quay, true)
	_add_static_box(terrain, "CanalWallEast", Vector3(0.58, 1.68, 120.0), Vector3(19.65, -0.78, 0.0), mat_stone_quay, true)
	# Raised bevelled stone coping kerbs along the canal (leaving bridge entrance Z [-2.3..2.3] flush!)
	for side_x in [12.35, 19.65]:
		_add_static_box(terrain, "QuayCapN", Vector3(0.76, 0.24, 54.0), Vector3(side_x, 0.08, -29.4), mat_capstone, true)
		_add_static_box(terrain, "QuayCapS", Vector3(0.76, 0.24, 54.0), Vector3(side_x, 0.08, 29.4), mat_capstone, true)

	# Wooden canal mooring bollards along the quay walls
	var mat_oak: StandardMaterial3D = loader.make_pbr_material("oak_timber", Vector3(1.5, 1.5, 1.0), 0.78, 0.95)
	for bz in [-14.0, -7.2, 6.4, 13.5]:
		for bx in [12.05, 19.95]:
			var post := MeshInstance3D.new()
			var pcyl := CylinderMesh.new()
			pcyl.top_radius = 0.12
			pcyl.bottom_radius = 0.14
			pcyl.height = 0.72
			pcyl.radial_segments = 10
			post.mesh = pcyl
			post.material_override = mat_oak
			post.position = Vector3(bx, 0.36, bz)
			terrain.add_child(post)

	# Stylized reflective olive-teal Flanders canal water with organic multi-angle wave ripples & shoreline foam
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform vec3 deep_col : source_color = vec3(0.09, 0.19, 0.19);
uniform vec3 shallow_col : source_color = vec3(0.17, 0.28, 0.24);
uniform vec3 sky_refl : source_color = vec3(0.76, 0.82, 0.76);
uniform vec3 foam_col : source_color = vec3(0.74, 0.79, 0.74);

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * 0.72;
	vec2 p = v_wp.xz;
	// 4 non-axis-aligned wave directions -> organic canal shimmer, ZERO polka-dot grid!
	float w1 = sin(dot(p, vec2(1.45, 0.62)) + t * 1.1);
	float w2 = sin(dot(p, vec2(-0.88, 1.72)) - t * 1.35 + w1 * 0.45);
	float w3 = sin(dot(p, vec2(2.35, -1.85)) + t * 0.95);
	float w4 = sin(dot(p, vec2(-2.90, -2.40)) - t * 1.65 + w2 * 0.35);
	float wave_h = w1 * 0.34 + w2 * 0.30 + w3 * 0.20 + w4 * 0.16;

	// Shoreline foam hugging both stone quay edges cleanly
	float edge_d = min(UV.x, 1.0 - UV.x);
	float shore_foam = (1.0 - smoothstep(0.008, 0.068, edge_d)) * smoothstep(-0.20, 0.60, wave_h + 0.30);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.8);
	vec3 water_col = mix(deep_col, shallow_col, smoothstep(0.18, 0.0, edge_d) * 0.65 + clamp(wave_h * 0.18 + 0.22, 0.0, 0.45));
	water_col = mix(water_col, sky_refl, fresnel * 0.62);
	water_col = mix(water_col, foam_col, shore_foam * 0.46);

	ALBEDO = water_col;
	ROUGHNESS = mix(0.11, 0.44, shore_foam);
	METALLIC = 0.06;
	ALPHA = 0.90;
	float nx = (w1 * 0.045 - w2 * 0.035 + w3 * 0.035 - w4 * 0.025);
	float nz = (w1 * 0.020 + w2 * 0.050 - w3 * 0.030 - w4 * 0.025);
	NORMAL = normalize(vec3(nx, 1.0, nz));
}
"""
	water_shader_mat = ShaderMaterial.new()
	water_shader_mat.shader = shader
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "CanalWater"
	var pm := PlaneMesh.new()
	pm.size = Vector2(7.0, 140.0)
	pm.subdivide_width = 16
	pm.subdivide_depth = 64
	water_mesh.mesh = pm
	water_mesh.material_override = water_shader_mat
	water_mesh.position = Vector3(16.0, -0.46, 0.0)
	terrain.add_child(water_mesh)


func _sample_flanders_hill_y(x: float, z: float, r_inner: float, r_outer: float) -> float:
	var rad := sqrt(x * x + z * z)
	# Exact inverse of rad = lerpf(r_inner, r_outer, rt * rt * 0.42 + rt * 0.58)
	var u := clampf((rad - r_inner) / maxf(r_outer - r_inner, 0.001), 0.0, 1.0)
	var rt := (-0.58 + sqrt(0.58 * 0.58 + 4.0 * 0.42 * u)) / (2.0 * 0.42)
	var ang := atan2(z, x)
	var canal_dip := 1.0 - exp(-pow((x - 16.0) / 14.0, 2.0)) * 0.76
	var hill := (
		sin(x * 0.028 + 0.7) * cos(z * 0.024 - 0.4) * 7.8
		+ sin(x * 0.062 - z * 0.052) * 3.6
		+ cos(ang * 3.0 + 0.5) * 3.0
	)
	var edge_blend := smoothstep(0.0, 0.24, rt)
	return lerpf(-0.08, (7.4 + hill) * canal_dip, edge_blend)


func _build_distant_flanders_horizon() -> void:
	var horizon := Node3D.new()
	horizon.name = "FlandersHorizon"
	world_root.add_child(horizon)

	# Sculpted rolling Flanders hills ring surrounding the 64x64m village (radius 29..190m)
	# Uses exact analytical smooth normals from the continuous heightfield + modular wrap so there is ZERO seam at ang = 0 / TAU!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var segs := 72
	var r_inner := 29.0
	var r_outer := 190.0
	var eps := 0.45

	var pts: Array = []
	for ri in range(rings + 1):
		var rt := float(ri) / float(rings)
		var rad := lerpf(r_inner, r_outer, rt * rt * 0.42 + rt * 0.58)
		var row: Array = []
		for si in range(segs):
			var ang := (float(si) / float(segs)) * TAU
			var x := cos(ang) * rad
			var z := sin(ang) * rad
			var y := _sample_flanders_hill_y(x, z, r_inner, r_outer)
			# Analytical central-difference smooth normal -> 100% continuous across full 360 degrees!
			var h_l := _sample_flanders_hill_y(x - eps, z, r_inner, r_outer)
			var h_r := _sample_flanders_hill_y(x + eps, z, r_inner, r_outer)
			var h_d := _sample_flanders_hill_y(x, z - eps, r_inner, r_outer)
			var h_u := _sample_flanders_hill_y(x, z + eps, r_inner, r_outer)
			var nrm := Vector3(h_l - h_r, 2.0 * eps, h_d - h_u).normalized()
			# Bright warm sunlit olive pastures & golden Flanders wheat patches (multiplied by grass texture!)
			var patch := 0.5 + 0.5 * sin(x * 0.042 + z * 0.032)
			var col := Color(0.84, 0.90, 0.72).lerp(Color(1.06, 1.00, 0.76), patch)
			row.append([Vector3(x, y, z), Vector2(x * 0.09, z * 0.09), col, nrm])
		pts.append(row)

	# Counter-clockwise winding viewed from +Y so faces point UP (+Y) into the sun, with exact modular wrap (si + 1) % segs!
	for ri in range(rings):
		for si in range(segs):
			var si_next := (si + 1) % segs
			var a = pts[ri][si]
			var b = pts[ri][si_next]
			var c = pts[ri + 1][si_next]
			var d = pts[ri + 1][si]
			for tri_v in [a, c, b, a, d, c]:
				st.set_normal(tri_v[3])
				st.set_color(tri_v[2])
				st.set_uv(tri_v[1])
				st.add_vertex(tri_v[0])

	var hills_mesh := MeshInstance3D.new()
	hills_mesh.name = "RollingFlandersHills"
	hills_mesh.mesh = st.commit()
	var hills_mat: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(1.0, 1.0, 1.0), 0.94, 0.40)
	hills_mat.vertex_color_use_as_albedo = true
	hills_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hills_mesh.material_override = hills_mat
	hills_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.add_child(hills_mesh)

	# Distant medieval Flanders church spire landmark on the NE rise (iconic focal silhouette!)
	var spire: Node3D = loader.instantiate_glb("distant_church_spire")
	spire.position = Vector3(26.0, 4.2, -74.0)
	spire.rotation_degrees = Vector3(0.0, -28.0, 0.0)
	spire.scale = Vector3.ONE * 1.15
	horizon.add_child(spire)

	# Distant background hamlet silhouettes along the far canal & hills
	var far_cottages := [
		["flemish_cottage_a", Vector3(36.0, 1.4, -46.0), -65.0, 0.95],
		["flemish_cottage_b", Vector3(6.0, 1.6, -50.0), 18.0, 0.92],
		["flemish_cottage_a", Vector3(-28.0, 1.8, -45.0), 42.0, 0.95],
		["flemish_cottage_b", Vector3(44.0, 1.5, -24.0), -110.0, 0.90],
	]
	for fc in far_cottages:
		var node: Node3D = loader.instantiate_glb(fc[0])
		node.position = fc[1]
		node.rotation_degrees = Vector3(0.0, fc[2], 0.0)
		node.scale = Vector3.ONE * fc[3]
		horizon.add_child(node)

	# Distant horizon oak tree-line clusters ringing the outer ridge (breaks up the entire skyline!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90421
	for i in range(34):
		var ang := (float(i) / 34.0) * TAU + rng.randf_range(-0.07, 0.07)
		var rad := rng.randf_range(38.0, 66.0)
		var tx := cos(ang) * rad
		var tz := sin(ang) * rad
		if absf(tx - 16.0) < 6.5:
			continue
		var ty := clampf((rad - 32.0) * 0.08, 0.0, 3.8)
		var tree: Node3D = loader.instantiate_glb("stylized_oak_tree")
		tree.position = Vector3(tx, ty, tz)
		tree.rotation_degrees = Vector3(0.0, rng.randf_range(0.0, 360.0), 0.0)
		tree.scale = Vector3.ONE * rng.randf_range(1.15, 1.65)
		horizon.add_child(tree)


func _build_perimeter_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	world_root.add_child(bounds)
	var walls := [
		[Vector3(66.0, 6.0, 1.0), Vector3(0.0, 3.0, -31.5)],
		[Vector3(66.0, 6.0, 1.0), Vector3(0.0, 3.0, 31.5)],
		[Vector3(1.0, 6.0, 66.0), Vector3(-31.5, 3.0, 0.0)],
		[Vector3(1.0, 6.0, 66.0), Vector3(31.5, 3.0, 0.0)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = w[0]
		cs.shape = b
		cs.position = w[1]
		bounds.add_child(cs)


func _place_static(asset_name: String, pos: Vector3, yaw_deg: float, scale_uni: float = 1.0, fallback_col_size: Vector3 = Vector3.ZERO) -> Node3D:
	var node: Node3D = loader.instantiate_glb(asset_name)
	node.position = pos
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	node.scale = Vector3.ONE * scale_uni
	if fallback_col_size != Vector3.ZERO:
		loader.ensure_static_collider(node, fallback_col_size, Vector3(0.0, fallback_col_size.y * 0.5, 0.0))
	world_root.add_child(node)
	return node


func _place_lantern(pos: Vector3, yaw_deg: float) -> void:
	var post := _place_static("lantern_post", pos, yaw_deg, 1.0, Vector3(0.45, 3.2, 0.45))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.36)
	light.light_energy = 1.25
	light.omni_range = 10.5
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(0.0, 2.90, -0.72)
	post.add_child(light)
	lantern_lights.append(light)


func _add_chimney_smoke(parent: Node3D, local_pos: Vector3) -> void:
	var smoke := CPUParticles3D.new()
	smoke.position = local_pos
	smoke.amount = 16
	smoke.lifetime = 3.8
	smoke.direction = Vector3(0.22, 1.0, -0.14).normalized()
	smoke.spread = 16.0
	smoke.initial_velocity_min = 0.55
	smoke.initial_velocity_max = 1.05
	smoke.gravity = Vector3(0.18, 0.14, -0.08)
	smoke.scale_amount_min = 0.28
	smoke.scale_amount_max = 0.95
	var sm_mesh := SphereMesh.new()
	sm_mesh.radius = 0.35
	sm_mesh.height = 0.70
	sm_mesh.radial_segments = 8
	sm_mesh.rings = 4
	var sm_mat := StandardMaterial3D.new()
	sm_mat.albedo_color = Color(0.84, 0.82, 0.78, 0.24)
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.roughness = 1.0
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mesh.material = sm_mat
	smoke.mesh = sm_mesh
	parent.add_child(smoke)


func _place_architecture_and_props() -> void:
	# Hero Centerpiece Well
	_place_static("village_stone_well", Vector3(0.0, 0.0, 0.0), 15.0, 1.0, Vector3(1.8, 2.8, 1.8))

	# "De Gouden Gans" Tavern (NW corner, +Z front facing SE into square)
	var tavern := _place_static("village_tavern", Vector3(-11.2, 0.0, -10.8), 46.0, 1.0, Vector3(9.6, 5.8, 6.4))
	_add_chimney_smoke(tavern, Vector3(2.8, 6.8, -0.5))

	# Outdoor Tavern Trestle Table & Benches beside the tavern porch
	_place_static("tavern_table_bench", Vector3(-5.8, 0.0, -9.2), 46.0, 0.95, Vector3(2.0, 0.9, 1.7))

	# Smithy Workshop (SW corner, +Z front facing NE into square)
	var smithy := _place_static("smithy_workshop", Vector3(-11.5, 0.0, 11.0), 134.0, 1.0, Vector3(6.6, 3.2, 5.0))
	forge_light = OmniLight3D.new()
	forge_light.light_color = Color(1.0, 0.44, 0.14)
	forge_light.light_energy = 2.4
	forge_light.omni_range = 8.5
	forge_light.position = Vector3(-1.5, 1.65, 0.9)
	smithy.add_child(forge_light)
	_add_chimney_smoke(smithy, Vector3(-1.5, 4.4, -0.8))

	var embers := CPUParticles3D.new()
	embers.position = Vector3(-1.5, 1.55, 1.0)
	embers.amount = 18
	embers.lifetime = 1.4
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 22.0
	embers.initial_velocity_min = 0.8
	embers.initial_velocity_max = 1.8
	embers.gravity = Vector3(0.0, 0.25, 0.0)
	embers.scale_amount_min = 0.04
	embers.scale_amount_max = 0.09
	var ep_mesh := BoxMesh.new()
	ep_mesh.size = Vector3(0.06, 0.06, 0.06)
	var ep_mat := StandardMaterial3D.new()
	ep_mat.albedo_color = Color(1.0, 0.55, 0.12)
	ep_mat.emission_enabled = true
	ep_mat.emission = Color(1.0, 0.45, 0.08)
	ep_mat.emission_energy_multiplier = 3.5
	ep_mesh.material = ep_mat
	embers.mesh = ep_mesh
	smithy.add_child(embers)

	# Flemish Cottages framing N, S, W, and East Orchard (+Z fronts facing square/lane)
	var cot_n := _place_static("flemish_cottage_a", Vector3(6.2, 0.0, -11.5), -28.0, 1.0, Vector3(6.2, 5.4, 5.2))
	_add_chimney_smoke(cot_n, Vector3(1.6, 6.2, -0.4))
	_place_static("flemish_cottage_b", Vector3(5.8, 0.0, 11.2), -153.0, 1.0, Vector3(6.5, 5.6, 5.2))
	var cot_w := _place_static("flemish_cottage_b", Vector3(-20.5, 0.0, -3.8), 80.0, 0.96, Vector3(6.5, 5.6, 5.2))
	_add_chimney_smoke(cot_w, Vector3(-1.4, 6.2, 0.4))
	_place_static("flemish_cottage_a", Vector3(25.2, 0.0, -6.2), -76.0, 1.02, Vector3(6.2, 5.4, 5.2))

	# Arched Stone Canal Bridge spanning X [12.4 .. 19.6] at Z = 0
	_place_static("stone_canal_bridge", Vector3(16.0, 0.0, 0.0), 0.0, 1.0, Vector3(7.2, 1.2, 4.2))

	# Moored Wooden Flemish Rowboat bobbing on the canal south of the bridge!
	moored_boat = _place_static("wooden_rowboat", Vector3(14.3, -0.50, 7.6), 14.0, 1.08)

	# Hanging Medieval Festival Bunting Garlands strung across lanes
	_place_static("bunting_garland", Vector3(-2.6, 4.65, -10.8), 4.0, 1.05)
	_place_static("bunting_garland", Vector3(-16.2, 4.45, -7.2), -56.0, 0.95)

	# Market Stalls & Horse Cart
	_place_static("market_stall", Vector3(-3.2, 0.0, 6.2), 162.0, 1.0, Vector3(3.2, 2.5, 1.2))
	_place_static("market_stall", Vector3(4.2, 0.0, -5.8), -32.0, 1.0, Vector3(3.2, 2.5, 1.2))
	_place_static("wooden_horse_cart", Vector3(6.2, 0.0, 3.6), 52.0, 1.0, Vector3(1.8, 1.6, 3.0))

	# 6 Lantern Posts
	_place_lantern(Vector3(-5.8, 0.0, -5.8), -135.0)
	_place_lantern(Vector3(3.6, 0.0, -2.5), 40.0)
	_place_lantern(Vector3(-5.8, 0.0, 5.4), -45.0)
	_place_lantern(Vector3(11.4, 0.0, -2.4), 90.0)
	_place_lantern(Vector3(20.6, 0.0, 2.4), -90.0)
	_place_lantern(Vector3(-14.2, 0.0, 1.8), 0.0)

	# Perimeter Timber Fences along outer lanes (canal now has stone parapet coping!)
	for fx in [-24.0, -21.0, -18.0, -6.0, -3.0, 0.0, 3.0, 6.0]:
		_place_static("timber_fence_section", Vector3(fx, 0.0, -21.0), 0.0, 1.0, Vector3(3.0, 1.2, 0.3))
		_place_static("timber_fence_section", Vector3(fx, 0.0, 21.0), 0.0, 1.0, Vector3(3.0, 1.2, 0.3))

	# Stylized Lush Alpha-Leaf-Card Oak Trees framing the village skyline & eastern orchard
	var tree_spots := [
		[Vector3(-22.0, 0.0, -16.0), 18.0, 1.12],
		[Vector3(-19.0, 0.0, 16.5), 75.0, 1.06],
		[Vector3(-3.0, 0.0, -18.5), 130.0, 1.20],
		[Vector3(9.8, 0.0, -18.2), 45.0, 1.02],
		[Vector3(9.5, 0.0, 18.5), -60.0, 1.14],
		[Vector3(-25.5, 0.0, 6.5), 110.0, 1.15],
		[Vector3(24.5, 0.0, 7.5), -25.0, 1.08],
		[Vector3(27.0, 0.0, 15.5), 85.0, 1.22],
		[Vector3(26.5, 0.0, -16.0), -110.0, 1.05],
		[Vector3(21.8, 0.0, 11.8), 32.0, 0.96],
		[Vector3(-16.0, 0.0, -17.5), 165.0, 1.08],
	]
	for ts in tree_spots:
		_place_static("stylized_oak_tree", ts[0], ts[1], ts[2], Vector3(1.1, 3.2, 1.1))

	# Lush Stylized Bushes tucked naturally around walls, fences, canal banks & tree roots
	var bush_spots := [
		[Vector3(-16.2, 0.0, -9.8), 20.0, 0.85],
		[Vector3(-16.8, 0.0, -1.2), 110.0, 0.78],
		[Vector3(-15.5, 0.0, 13.5), 45.0, 0.92],
		[Vector3(-6.2, 0.0, -15.6), 80.0, 0.88],
		[Vector3(1.2, 0.0, -14.8), 15.0, 0.82],
		[Vector3(10.6, 0.0, -13.2), 140.0, 0.76],
		[Vector3(10.8, 0.0, 8.8), 65.0, 0.80],
		[Vector3(10.5, 0.0, 14.2), 195.0, 0.90],
		[Vector3(21.2, 0.0, -9.5), 35.0, 0.86],
		[Vector3(21.4, 0.0, 4.8), 125.0, 0.78],
		[Vector3(22.8, 0.0, 13.8), 260.0, 0.95],
		[Vector3(-23.0, 0.0, 2.8), 90.0, 0.88],
		[Vector3(-1.5, 0.0, 14.5), 175.0, 0.85],
		[Vector3(2.8, 0.0, 14.8), 210.0, 0.74],
	]
	for bs in bush_spots:
		_place_static("stylized_bush", bs[0], bs[1], bs[2])


func _build_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 7 gracefully splayed, arching meadow grass blades fanning outward (ZERO spiky vertical needles!)
	var count := 7
	for idx in range(count):
		var ang := (float(idx) / float(count)) * TAU + float(idx % 2) * 0.22
		var dir_x := cos(ang)
		var dir_z := sin(ang)
		var perp_x := -dir_z
		var perp_z := dir_x
		var h := 0.22 + float(idx % 3) * 0.065
		var splay := 0.16 + float(idx % 2) * 0.07
		var w := 0.055
		var ox := dir_x * 0.04
		var oz := dir_z * 0.04
		var p0 := Vector3(ox - perp_x * w, 0.0, oz - perp_z * w)
		var p1 := Vector3(ox + perp_x * w, 0.0, oz + perp_z * w)
		var p2 := Vector3(ox + perp_x * w * 0.55 + dir_x * splay * 0.52, h * 0.62, oz + perp_z * w * 0.55 + dir_z * splay * 0.52)
		var p3 := Vector3(ox - perp_x * w * 0.55 + dir_x * splay * 0.52, h * 0.62, oz - perp_z * w * 0.55 + dir_z * splay * 0.52)
		var tip := Vector3(ox + dir_x * splay, h, oz + dir_z * splay)
		var c_base := Color(0.18, 0.26, 0.11)
		var c_mid := Color(0.32, 0.44, 0.17)
		var c_tip := Color(0.54, 0.60, 0.24)
		var n := Vector3(0.0, 1.0, 0.0)
		for tri in [
			[p0, c_base, Vector2(0, 0)], [p1, c_base, Vector2(1, 0)], [p2, c_mid, Vector2(1, 0.55)],
			[p0, c_base, Vector2(0, 0)], [p2, c_mid, Vector2(1, 0.55)], [p3, c_mid, Vector2(0, 0.55)],
			[p3, c_mid, Vector2(0, 0.55)], [p2, c_mid, Vector2(1, 0.55)], [tip, c_tip, Vector2(0.5, 1.0)],
		]:
			st.set_normal(n)
			st.set_color(tri[1])
			st.set_uv(tri[2])
			st.add_vertex(tri[0])
	return st.commit()


func _scatter_ground_foliage_and_rocks() -> void:
	var dressing := Node3D.new()
	dressing.name = "GroundDressing"
	world_root.add_child(dressing)

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	# 1. Wind-swaying instanced grass clumps strictly on grassy verges, wall plinths & canal edges (NEVER in cobbles!)
	var tuft_positions: Array[Transform3D] = []
	var tuft_colors: Array[Color] = []
	for _i in range(740):
		var x := rng.randf_range(-29.0, 29.5)
		var z := rng.randf_range(-28.0, 28.0)
		if x > 11.2 and x < 20.8:
			continue
		var in_sq := absf(x + 1.8) < 12.6 and absf(z) < 11.8
		var in_road := absf(z) < 3.0 and (x > -24.0 and x < 28.5)
		if in_sq or in_road:
			continue
		var s := rng.randf_range(0.80, 1.55)
		var yaw := rng.randf_range(0.0, TAU)
		var t := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.85, 1.2), s)), Vector3(x, -0.01, z))
		tuft_positions.append(t)
		var tint := rng.randf_range(0.86, 1.15)
		tuft_colors.append(Color(tint, tint * rng.randf_range(0.96, 1.05), tint * 0.90))

	# Lush grass clumps hugging the grassy outer side of the canal quay capstones
	for _j in range(85):
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := 11.45 if side < 0.0 else 20.55
		x += rng.randf_range(-0.35, 0.35)
		var z := rng.randf_range(-24.0, 24.0)
		if absf(z) < 12.2 and side < 0.0:
			continue
		if absf(z) < 3.4:
			continue
		var s := rng.randf_range(0.85, 1.35)
		tuft_positions.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s)), Vector3(x, -0.01, z)))
		tuft_colors.append(Color(0.95, 1.05, 0.88))

	var grass_sh := Shader.new()
	grass_sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.9 + wp.x * 0.65 + wp.z * 0.45) * 0.08 * clamp(VERTEX.y * 2.2, 0.0, 1.0);
	VERTEX.x += sway;
	VERTEX.z += sway * 0.55;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
}
"""
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = grass_sh

	var mm_grass := MultiMesh.new()
	mm_grass.transform_format = MultiMesh.TRANSFORM_3D
	mm_grass.use_colors = true
	mm_grass.mesh = _build_grass_tuft_mesh()
	mm_grass.instance_count = tuft_positions.size()
	for k in range(tuft_positions.size()):
		mm_grass.set_instance_transform(k, tuft_positions[k])
		mm_grass.set_instance_color(k, tuft_colors[k])

	var mmi_grass := MultiMeshInstance3D.new()
	mmi_grass.name = "InstancedGrassTufts"
	mmi_grass.multimesh = mm_grass
	mmi_grass.material_override = grass_mat
	mmi_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dressing.add_child(mmi_grass)

	# 2. Canal water lily pads & shoreline reeds along the stone quay waterlines
	var mm_lily := MultiMesh.new()
	mm_lily.transform_format = MultiMesh.TRANSFORM_3D
	var lily_mesh := CylinderMesh.new()
	lily_mesh.top_radius = 0.24
	lily_mesh.bottom_radius = 0.24
	lily_mesh.height = 0.02
	lily_mesh.radial_segments = 9
	var lily_mat := StandardMaterial3D.new()
	lily_mat.albedo_color = Color(0.18, 0.30, 0.13)
	lily_mat.roughness = 0.72
	lily_mesh.material = lily_mat
	mm_lily.mesh = lily_mesh
	var lily_tfs: Array[Transform3D] = []
	for _l in range(42):
		var lz := rng.randf_range(-24.0, 24.0)
		if absf(lz) < 3.5:
			continue
		var lx := rng.randf_range(12.85, 13.75) if rng.randf() < 0.5 else rng.randf_range(18.25, 19.15)
		var ls := rng.randf_range(0.65, 1.35)
		lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, -0.44, lz)))
	mm_lily.instance_count = lily_tfs.size()
	for k in range(lily_tfs.size()):
		mm_lily.set_instance_transform(k, lily_tfs[k])
	var mmi_lily := MultiMeshInstance3D.new()
	mmi_lily.name = "CanalLilyPads"
	mmi_lily.multimesh = mm_lily
	mmi_lily.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dressing.add_child(mmi_lily)

	# 3. Scattered mossy fieldstones along tree roots, fences & verges
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.26
	rock_mesh.height = 0.32
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var rock_mat: StandardMaterial3D = loader.make_pbr_material("stone_masonry", Vector3(1.5, 1.5, 1.0), 0.88, 1.0)
	rock_mesh.material = rock_mat
	var mm_rock := MultiMesh.new()
	mm_rock.transform_format = MultiMesh.TRANSFORM_3D
	mm_rock.mesh = rock_mesh
	var rock_tfs: Array[Transform3D] = []
	for _r in range(46):
		var rx := rng.randf_range(-27.0, 28.0)
		var rz := rng.randf_range(-24.0, 24.0)
		if (rx > 11.4 and rx < 20.6) or (absf(rx + 1.8) < 11.2 and absf(rz) < 10.4) or absf(rz) < 2.8:
			continue
		var rs := Vector3(rng.randf_range(0.7, 1.5), rng.randf_range(0.5, 1.0), rng.randf_range(0.7, 1.4))
		rock_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(rs), Vector3(rx, 0.04, rz)))
	mm_rock.instance_count = rock_tfs.size()
	for k in range(rock_tfs.size()):
		mm_rock.set_instance_transform(k, rock_tfs[k])
	var mmi_rock := MultiMeshInstance3D.new()
	mmi_rock.name = "FieldstoneRocks"
	mmi_rock.multimesh = mm_rock
	dressing.add_child(mmi_rock)


func _spawn_physics_props() -> void:
	_prop_spawns = [
		# Tavern porch & side alley (kept clear of the 3-step stone entrance staircase!)
		{"kind": "barrel", "pos": Vector3(-11.4, 0.02, -6.2), "yaw": 12.0},
		{"kind": "barrel", "pos": Vector3(-12.2, 0.02, -6.8), "yaw": 48.0},
		{"kind": "crate", "pos": Vector3(-6.4, 0.02, -8.1), "yaw": 22.0},
		{"kind": "crate", "pos": Vector3(-6.4, 0.78, -8.1), "yaw": 35.0},
		{"kind": "keg", "pos": Vector3(-9.5, 0.02, -6.4), "yaw": 0.0},
		# Market square & stalls
		{"kind": "crate", "pos": Vector3(-1.4, 0.02, 5.4), "yaw": 15.0},
		{"kind": "barrel", "pos": Vector3(-5.0, 0.02, 5.6), "yaw": 80.0},
		{"kind": "crate", "pos": Vector3(2.4, 0.02, -4.8), "yaw": -18.0},
		{"kind": "barrel", "pos": Vector3(6.1, 0.02, -5.1), "yaw": 5.0},
		{"kind": "keg", "pos": Vector3(4.5, 0.02, 4.8), "yaw": 0.0},
		# Cart cargo cluster
		{"kind": "crate", "pos": Vector3(7.6, 0.02, 2.9), "yaw": 40.0},
		{"kind": "barrel", "pos": Vector3(7.8, 0.02, 4.1), "yaw": 10.0},
		# Smithy yard
		{"kind": "barrel", "pos": Vector3(-7.9, 0.02, 8.8), "yaw": 30.0},
		{"kind": "crate", "pos": Vector3(-8.8, 0.02, 7.8), "yaw": -25.0},
		{"kind": "keg", "pos": Vector3(-7.2, 0.02, 10.0), "yaw": 0.0},
		# Well & bridgehead
		{"kind": "barrel", "pos": Vector3(1.6, 0.02, -0.8), "yaw": 0.0},
		{"kind": "crate", "pos": Vector3(11.0, 0.02, 2.1), "yaw": 8.0},
		# East orchard
		{"kind": "crate", "pos": Vector3(22.2, 0.02, -3.2), "yaw": 24.0},
		{"kind": "barrel", "pos": Vector3(23.1, 0.02, -3.5), "yaw": 60.0},
		{"kind": "keg", "pos": Vector3(22.5, 0.02, 3.2), "yaw": 0.0},
	]
	reset_physics_props()


func reset_physics_props() -> void:
	for rb in physics_props:
		if is_instance_valid(rb):
			rb.queue_free()
	physics_props.clear()

	for spec in _prop_spawns:
		var kind: String = spec["kind"]
		var rb := RigidBody3D.new()
		rb.position = spec["pos"]
		rb.rotation_degrees = Vector3(0.0, spec["yaw"], 0.0)
		rb.linear_damp = 0.35
		rb.angular_damp = 0.65
		rb.set_meta("prop_kind", kind)
		rb.set_meta("flammable", true)
		rb.set_meta("explosive", kind == "keg")
		rb.set_meta("burning", false)

		var cs := CollisionShape3D.new()
		var asset_name := "physics_crate"
		if kind == "crate":
			rb.mass = 12.0
			var box := BoxShape3D.new()
			box.size = Vector3(0.74, 0.74, 0.74)
			cs.shape = box
			cs.position = Vector3(0.0, 0.37, 0.0)
		elif kind == "barrel":
			asset_name = "physics_barrel"
			rb.mass = 16.0
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.31
			cyl.height = 0.88
			cs.shape = cyl
			cs.position = Vector3(0.0, 0.44, 0.0)
		else:
			asset_name = "powder_keg"
			rb.mass = 10.0
			var cyl2 := CylinderShape3D.new()
			cyl2.radius = 0.27
			cyl2.height = 0.76
			cs.shape = cyl2
			cs.position = Vector3(0.0, 0.38, 0.0)

		rb.add_child(cs)
		var visual: Node3D = loader.instantiate_glb(asset_name)
		rb.add_child(visual)
		world_root.add_child(rb)
		physics_props.append(rb)
