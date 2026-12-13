extends RefCounted

## Reusable Octopath-style HD-2D 3D diorama toolkit for Godot 4.3 (GL Compatibility).
## Provides headless-safe texture/normal loading, material caching, normal-mapped Sprite3Ds,
## triplanar PBR world geometry, shader water planes, and atmospheric GPU particles.

const PropFactory := preload("res://scripts/hd2d/HD2DPropFactory.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const CameraRig := preload("res://scripts/hd2d/HD2DCameraRig.gd")

static var _tex_cache: Dictionary = {}
static var _sprite_mat_cache: Dictionary = {}
static var _surface_mat_cache: Dictionary = {}
static var _color_mat_cache: Dictionary = {}
static var _plain_box_cache: Dictionary = {}
static var _contact_mesh_cache: Dictionary = {}
static var _contact_mat_cache: Dictionary = {}
static var _halo_mesh_cache: Dictionary = {}
static var _halo_mat_cache: Dictionary = {}
static var _bulb_mesh_cache: Dictionary = {}
static var _bulb_mat_cache: Dictionary = {}
static var _god_ray_mesh_cache: Dictionary = {}
static var _god_ray_mat_cache: Dictionary = {}
static var _water_shader: Shader = null
static var _water_mat_cache: Dictionary = {}
static var _particle_quad_cache: Dictionary = {}
static var _assets_rev_cache: Dictionary = {}
static var _soft_radial_tex: Texture2D = null
static var _god_ray_tex: Texture2D = null
static var _tex_bot_pad_cache: Dictionary = {}
static var _contact_shadow_tex: Texture2D = null
static var _empty_1x1_tex: Texture2D = null
static var _tiered_pine_canopy_mesh: ArrayMesh = null
static var _tiered_pine_trunk_mesh: ArrayMesh = null
static var _tiered_oak_canopy_mesh: ArrayMesh = null
static var _tiered_oak_trunk_mesh: ArrayMesh = null
static var _cliff_boulder_mesh: ArrayMesh = null
static var _foliage_sway_shader: Shader = null
static var _foliage_mat_cache: Dictionary = {}
static var _last_wind_sync_t: float = -10.0
static var _last_atmos_sync_t: float = -10.0
static var _last_sky_reflect: Color = Color(0.46, 0.62, 0.78)
static var _last_sun_tint: Color = Color(1.0, 0.94, 0.80)
static var _last_water_wetness: float = 0.0

const FOLIAGE_ATLAS_PATH := "res://assets/hd2d/textures/tex_foliage_cards_atlas.png"
const FOLIAGE_SWAY_SHADER_PATH := "res://assets/shaders/hd2d_foliage_sway.gdshader"
const LIGHT_POOL_SLOTS := 6
const MAX_CACHE_ENTRIES := 512


class _ShaderWarmupRig extends Node3D:
	var _frames_left: int = 2

	func _process(_delta: float) -> void:
		_frames_left -= 1
		if _frames_left <= 0:
			visible = false
			set_process(false)


static func _cap_cache(cache: Dictionary, limit: int = MAX_CACHE_ENTRIES) -> void:
	if cache.size() >= limit:
		cache.clear()


static func _qdim(v: float) -> float:
	return snappedf(v, 0.05) if absf(v) >= 0.25 else snappedf(v, 0.01)


static func _qcol(c: Color) -> String:
	return "%d_%d_%d_%d" % [
		int(roundf(clampf(c.r, 0.0, 1.0) * 20.0)),
		int(roundf(clampf(c.g, 0.0, 1.0) * 20.0)),
		int(roundf(clampf(c.b, 0.0, 1.0) * 20.0)),
		int(roundf(clampf(c.a, 0.0, 1.0) * 20.0)),
	]


static func _get_empty_1x1_tex() -> Texture2D:
	if _empty_1x1_tex != null:
		return _empty_1x1_tex
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color(0, 0, 0, 0))
	_empty_1x1_tex = ImageTexture.create_from_image(img)
	return _empty_1x1_tex


static func create_light_pool(parent: Node3D, slot_count: int = LIGHT_POOL_SLOTS) -> Array[OmniLight3D]:
	var pool: Array[OmniLight3D] = []
	if parent == null:
		return pool
	for i in range(maxi(0, slot_count)):
		var lgt := OmniLight3D.new()
		lgt.name = "PooledLight_%d" % i
		lgt.shadow_enabled = false
		lgt.light_specular = 0.52
		lgt.omni_range = 8.0
		lgt.omni_attenuation = 1.55
		lgt.light_energy = 2.0
		lgt.visible = false
		parent.add_child(lgt)
		pool.append(lgt)
	return pool


static func sync_light_pool(
	pool: Array[OmniLight3D],
	candidates: Array,
	focus_pos3: Vector3,
	cam: Camera3D,
	t_now: float,
	max_dist: float = 28.0,
	max_active: int = -1
) -> void:
	if pool.is_empty():
		return
	var max_dist_sq: float = max_dist * max_dist
	var has_cam: bool = cam != null and cam.is_inside_tree()
	var vp_size := Vector2(1280.0, 720.0)
	if has_cam and cam.get_viewport() != null:
		var rsz := cam.get_viewport().get_visible_rect().size
		if rsz.x > 16.0 and rsz.y > 16.0:
			vp_size = rsz
	var pad := 240.0

	var scored: Array = []
	for c in candidates:
		if not (c is Dictionary):
			continue
		var d: Dictionary = c
		var lpos: Vector3 = Vector3(d.get("pos", Vector3.ZERO))
		var dist_sq: float = lpos.distance_squared_to(focus_pos3)
		if dist_sq > max_dist_sq:
			continue
		if has_cam and dist_sq > 20.25:
			if cam.is_position_behind(lpos):
				continue
			var sp: Vector2 = cam.unproject_position(lpos)
			if sp.x < -pad or sp.y < -pad or sp.x > vp_size.x + pad or sp.y > vp_size.y + pad:
				continue
		var bias: float = float(d.get("priority_bias", 0.0))
		scored.append({"score": dist_sq - bias, "data": d})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	var active_cap: int = pool.size() if max_active < 0 else mini(pool.size(), max_active)
	for i in range(pool.size()):
		var lgt: OmniLight3D = pool[i]
		if lgt == null:
			continue
		if i < scored.size() and i < active_cap:
			var d: Dictionary = scored[i]["data"]
			var energy: float = float(d.get("energy", 2.0))
			var base_col: Color = Color(d.get("color", Color(1.0, 0.78, 0.42)))
			var ph: float = float(d.get("flicker_phase", -1.0))
			if ph >= 0.0:
				var amp: float = float(d.get("flicker_amp", 0.08))
				var wave: float = sin(t_now * 7.1 + ph) + 0.5 * cos(t_now * 13.4 + ph)
				energy *= 1.0 + amp * wave
				# Subtle warm ember color-temperature shift as flame breathes
				var temp_t: float = clampf(0.5 - wave * 0.28, 0.0, 1.0)
				base_col = base_col.lerp(Color(base_col.r, base_col.g * 0.86, base_col.b * 0.68), temp_t * 0.24)
			lgt.position = Vector3(d.get("pos", Vector3.ZERO))
			lgt.light_color = base_col
			lgt.light_energy = energy
			lgt.omni_range = float(d.get("range", 8.0))
			lgt.omni_attenuation = float(d.get("attenuation", 1.55))
			lgt.visible = true
		else:
			lgt.visible = false


static func load_png(res_path: String, gen_mipmaps: bool = false) -> Texture2D:
	var ckey: String = ("%s|mip" % res_path) if gen_mipmaps else res_path
	if _tex_cache.has(ckey):
		return _tex_cache[ckey]
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var img := Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return null
	if gen_mipmaps:
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[ckey] = tex
	return tex


static func resolve_tex_name(assets_ref, tex: Texture2D) -> String:
	if assets_ref == null or tex == null:
		return ""
	var aid: int = assets_ref.get_instance_id()
	if not _assets_rev_cache.has(aid):
		var rev: Dictionary = {}
		var tex_dict = assets_ref.get("tex")
		if tex_dict is Dictionary:
			for k in tex_dict.keys():
				var v = tex_dict[k]
				if v != null:
					rev[v] = str(k)
		_assets_rev_cache[aid] = rev
	var rev_map: Dictionary = _assets_rev_cache[aid]
	return str(rev_map.get(tex, ""))


static func make_sprite_material(tex: Texture2D, tex_name: String, emissive_boost: float = 0.0, fixed_y_billboard: bool = true) -> StandardMaterial3D:
	var cache_key := "%s|%.2f|%d" % [tex_name if not tex_name.is_empty() else str(tex.get_rid().get_id() if tex != null else 0), emissive_boost, 1 if fixed_y_billboard else 0]
	if _sprite_mat_cache.has(cache_key):
		return _sprite_mat_cache[cache_key]

	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.albedo_texture = tex
	mat.roughness = 0.78
	mat.metallic = 0.02
	mat.backlight_enabled = true
	mat.backlight = Color(0.08, 0.07, 0.06)
	if fixed_y_billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.billboard_keep_scale = true

	if not tex_name.is_empty():
		var norm_path := "res://assets/hd2d/normals/%s_n.png" % tex_name.get_basename()
		var norm_tex := load_png(norm_path, false)
		if norm_tex != null:
			mat.normal_enabled = true
			mat.normal_texture = norm_tex
			mat.normal_scale = 1.15

	if emissive_boost > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.78, 0.38)
		mat.emission_energy_multiplier = emissive_boost

	_cap_cache(_sprite_mat_cache)
	_sprite_mat_cache[cache_key] = mat
	return mat


static func get_tex_bottom_pad(tex: Texture2D) -> int:
	if tex == null:
		return 0
	var key := tex.get_rid().get_id()
	if _tex_bot_pad_cache.has(key):
		return int(_tex_bot_pad_cache[key])
	var img := tex.get_image()
	if img == null or img.is_empty():
		_tex_bot_pad_cache[key] = 0
		return 0
	var w := img.get_width()
	var h := img.get_height()
	var bot_y := -1
	for y in range(h - 1, -1, -1):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.15:
				bot_y = y
				break
		if bot_y >= 0:
			break
	var pad := clampi((h - 1) - bot_y, 0, 6) if bot_y >= 0 else 0
	_tex_bot_pad_cache[key] = pad
	return pad


static func _get_contact_shadow_tex() -> Texture2D:
	if _contact_shadow_tex != null:
		return _contact_shadow_tex
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half := (float(s) - 1.0) * 0.5
	for y in range(s):
		for x in range(s):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var a := pow(maxf(0.0, 1.0 - r), 1.55)
			img.set_pixel(x, y, Color(0.03, 0.04, 0.08, a))
	_contact_shadow_tex = ImageTexture.create_from_image(img)
	return _contact_shadow_tex


static func make_contact_shadow(radius_x: float = 0.34, radius_z: float = 0.22, opacity: float = 0.52, y_lift: float = 0.034) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mkey := "%.3f|%.3f" % [radius_x, radius_z]
	var pm: PlaneMesh = _contact_mesh_cache.get(mkey)
	if pm == null:
		pm = PlaneMesh.new()
		pm.size = Vector2(radius_x * 2.0, radius_z * 2.0)
		_contact_mesh_cache[mkey] = pm
	mi.mesh = pm

	var mat_key := "%.2f" % opacity
	var mat: StandardMaterial3D = _contact_mat_cache.get(mat_key)
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = _get_contact_shadow_tex()
		mat.albedo_color = Color(1.0, 1.0, 1.0, opacity)
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority = 2
		_contact_mat_cache[mat_key] = mat
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "ContactShadow"
	mi.position = Vector3(0.0, y_lift, 0.0)
	return mi


static func apply_sprite3d_frame(spr: Sprite3D, tex: Texture2D, tex_name: String, emissive_boost: float = 0.0, fixed_y_billboard: bool = true) -> void:
	if spr == null:
		return
	if tex != null and spr.texture == tex and spr.material_override != null and not spr.has_meta("prop3d_sig"):
		return
	var use_2d_billboard: bool = tex_name.is_empty() or PropFactory.is_living_tex(tex_name) or PropFactory.is_flat_billboard_tex(tex_name)
	if not use_2d_billboard:
		var sig := "%s|%.2f|%.3f" % [tex_name, emissive_boost, spr.pixel_size]
		if str(spr.get_meta("prop3d_sig", "")) != sig:
			var old_mesh := spr.get_node_or_null("PropMesh3D")
			if old_mesh != null:
				old_mesh.queue_free()
			var mesh_root := PropFactory.build_prop_3d(tex_name, spr.pixel_size, emissive_boost)
			spr.add_child(mesh_root)
			spr.set_meta("prop3d_sig", sig)
		spr.texture = _get_empty_1x1_tex()
		spr.material_override = null
		spr.offset = Vector2.ZERO
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return

	var old_mesh2 := spr.get_node_or_null("PropMesh3D")
	if old_mesh2 != null:
		old_mesh2.queue_free()
		spr.set_meta("prop3d_sig", "")
	if tex == null:
		return
	if spr.texture != tex or spr.material_override == null:
		spr.texture = tex
		spr.material_override = make_sprite_material(tex, tex_name, emissive_boost, fixed_y_billboard)
		var pad_bot := get_tex_bottom_pad(tex)
		spr.offset = Vector2(0.0, float(tex.get_height()) * 0.5 - float(pad_bot))


static func make_sprite3d(
	tex: Texture2D,
	tex_name: String,
	pixel_size: float = 0.056,
	cast_shadow: bool = true,
	emissive_boost: float = 0.0,
	fixed_y_billboard: bool = true,
	add_contact_shadow: bool = false,
	shadow_rx: float = 0.34,
	shadow_rz: float = 0.22
) -> Sprite3D:
	var spr := Sprite3D.new()
	spr.pixel_size = pixel_size
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var is_2d: bool = tex_name.is_empty() or PropFactory.is_living_tex(tex_name) or PropFactory.is_flat_billboard_tex(tex_name)
	if not is_2d:
		apply_sprite3d_frame(spr, tex, tex_name, emissive_boost, fixed_y_billboard)
	elif tex != null:
		apply_sprite3d_frame(spr, tex, tex_name, emissive_boost, fixed_y_billboard)
	if add_contact_shadow and is_2d:
		spr.add_child(make_contact_shadow(shadow_rx, shadow_rz))
	return spr


static func make_surface_material(tex_path: String, uv_density: float = 0.55, rough: float = 0.88, tint: Color = Color.WHITE, triplanar: bool = true) -> StandardMaterial3D:
	var cache_key := "%s|%.2f|%.2f|%s" % [tex_path, uv_density, rough, tint.to_html()] if triplanar else "%s|uv|%.2f|%s" % [tex_path, rough, tint.to_html()]
	if _surface_mat_cache.has(cache_key):
		return _surface_mat_cache[cache_key]

	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = load_png(tex_path, false)
	mat.albedo_color = tint
	if triplanar:
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_scale = Vector3(uv_density, uv_density, uv_density)
	else:
		mat.uv1_triplanar = false
		mat.uv1_scale = Vector3.ONE

	var norm_path := tex_path.get_basename() + "_n.png"
	var norm_tex := load_png(norm_path, false)
	if norm_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = norm_tex
		mat.normal_scale = 1.12

	mat.roughness = rough
	mat.metallic = 0.04
	_cap_cache(_surface_mat_cache)
	_surface_mat_cache[cache_key] = mat
	return mat


static func setup_diorama_environment(
	parent: Node3D,
	sky_top: Color,
	sky_horizon: Color,
	fog_color: Color,
	sun_energy: float = 1.15,
	sun_color: Color = Color(0.86, 0.90, 1.0),
	fog_density: float = 0.0065
) -> Dictionary:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.sky_curve = 0.11
	sky_mat.sky_energy_multiplier = 1.06
	sky_mat.ground_bottom_color = Color(
		fog_color.r * 0.44,
		fog_color.g * 0.42,
		fog_color.b * 0.38
	)
	sky_mat.ground_horizon_color = sky_horizon.lerp(fog_color, 0.35)
	sky_mat.ground_curve = 0.04
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.09
	var sky := Sky.new()
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.78
	env.ambient_light_color = sky_top.lerp(Color(0.22, 0.34, 0.54), 0.48)
	env.ambient_light_energy = 0.44
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.94
	env.tonemap_white = 4.8
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.98
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.15
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.44
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.10
	env.glow_hdr_scale = 1.70
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.85)
	env.set_glow_level(2, 0.65)
	env.set_glow_level(3, 0.35)
	env.set_glow_level(4, 0.0)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	env.fog_enabled = true
	env.fog_light_color = fog_color
	env.fog_density = fog_density
	env.fog_aerial_perspective = 0.48
	env.fog_sun_scatter = 0.42
	env.fog_sky_affect = 0.32
	env.fog_height = -1.2
	env.fog_height_density = 0.06 if fog_density > 0.0001 else 0.0
	env_node.environment = env
	parent.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.light_specular = 0.56
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.34
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 36.0
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.38
	sun.shadow_blur = 1.05
	sun.rotation_degrees = Vector3(-44.0, -32.0, 0.0)
	parent.add_child(sun)

	var tilt_mat: ShaderMaterial = null
	var vp_parent: Node = parent.get_parent()
	if vp_parent is SubViewport:
		var cont: Node = vp_parent.get_parent()
		if cont is SubViewportContainer and (cont as SubViewportContainer).material is ShaderMaterial:
			tilt_mat = (cont as SubViewportContainer).material as ShaderMaterial

	return {"env_node": env_node, "env": env, "sky_mat": sky_mat, "sun": sun, "tilt_mat": tilt_mat}


static func apply_environment_mood(
	env_pack: Dictionary,
	sky_top: Color,
	sky_horizon: Color,
	fog_col: Color,
	sun_energy: float,
	sun_col: Color,
	sun_rot_deg: Vector3 = Vector3.INF,
	fog_density: float = -1.0,
	ambient_energy: float = -1.0
) -> void:
	var sky_mat: ProceduralSkyMaterial = env_pack.get("sky_mat")
	var sun: DirectionalLight3D = env_pack.get("sun")
	var env: Environment = env_pack.get("env")

	# Octopath warm-sun vs cool-indigo shadow separation: gently enrich sunlit warmth
	# in clear daytime while rolling back peak noon highlight blowout on roofs & cream trim.
	var day_w: float = clampf((sun_energy - 0.55) / 0.65, 0.0, 1.0)
	var warm_bias: float = clampf((sun_col.r - sun_col.b) * 1.8 + day_w * 0.36, 0.0, 1.0)
	var rich_sun_col: Color = sun_col.lerp(Color(1.0, 0.91, 0.74), day_w * 0.26)
	var rich_sun_energy: float = sun_energy * (1.0 - day_w * 0.09)
	var cool_shadow_amb: Color = sky_top.lerp(Color(0.18, 0.29, 0.48), 0.48)
	var rich_fog_col: Color = fog_col.lerp(sky_horizon, 0.22).lerp(Color(0.76, 0.72, 0.62), day_w * 0.16)

	if sky_mat != null:
		if not sky_mat.sky_top_color.is_equal_approx(sky_top):
			sky_mat.sky_top_color = sky_top
		if not sky_mat.sky_horizon_color.is_equal_approx(sky_horizon):
			sky_mat.sky_horizon_color = sky_horizon
		var gh_col: Color = sky_horizon.lerp(rich_fog_col, 0.35)
		if not sky_mat.ground_horizon_color.is_equal_approx(gh_col):
			sky_mat.ground_horizon_color = gh_col
		var gb_col := Color(fog_col.r * 0.44, fog_col.g * 0.42, fog_col.b * 0.38)
		if not sky_mat.ground_bottom_color.is_equal_approx(gb_col):
			sky_mat.ground_bottom_color = gb_col

	var fog_off: bool = (fog_density >= 0.0 and fog_density <= 0.0001)
	if env != null:
		if not env.fog_light_color.is_equal_approx(rich_fog_col):
			env.fog_light_color = rich_fog_col
		if fog_density >= 0.0 and not is_equal_approx(env.fog_density, fog_density):
			env.fog_density = fog_density
		var want_scatter: float = 0.0 if fog_off else clampf(0.16 + warm_bias * 0.44, 0.14, 0.62)
		if absf(env.fog_sun_scatter - want_scatter) > 0.02:
			env.fog_sun_scatter = want_scatter
		var want_hd: float = 0.0 if fog_off else clampf(0.045 + (1.0 - day_w) * 0.045 + (maxf(0.0, fog_density) * 3.5), 0.035, 0.11)
		if absf(env.fog_height_density - want_hd) > 0.01:
			env.fog_height_density = want_hd
		if not env.ambient_light_color.is_equal_approx(cool_shadow_amb):
			env.ambient_light_color = cool_shadow_amb
		if ambient_energy >= 0.0:
			var eff_amb: float = ambient_energy * (1.0 - day_w * 0.12)
			if not is_equal_approx(env.ambient_light_energy, eff_amb):
				env.ambient_light_energy = eff_amb
		# Gentle diurnal exposure & bloom-threshold balance: keeps terracotta roofs and
		# limestone/plaster trim rich at noon while letting dusk/night lanterns & windows glow.
		var want_exp: float = lerpf(1.03, 0.89, day_w)
		if absf(env.tonemap_exposure - want_exp) > 0.004:
			env.tonemap_exposure = want_exp
		var want_hdr_thr: float = lerpf(0.94, 1.16, day_w)
		if absf(env.glow_hdr_threshold - want_hdr_thr) > 0.006:
			env.glow_hdr_threshold = want_hdr_thr

	if sun != null:
		if not is_equal_approx(sun.light_energy, rich_sun_energy):
			sun.light_energy = rich_sun_energy
		if not sun.light_color.is_equal_approx(rich_sun_col):
			sun.light_color = rich_sun_col
		if sun_rot_deg.is_finite() and not sun.rotation_degrees.is_equal_approx(sun_rot_deg):
			sun.rotation_degrees = sun_rot_deg

	_last_sky_reflect = sky_horizon.lerp(sky_top, 0.35)
	_last_sun_tint = rich_sun_col

	# Sync cohesive Octopath post-process color warmth, bloom lift & crisp tilt-shift bounds
	var tilt_mat: ShaderMaterial = env_pack.get("tilt_mat") as ShaderMaterial
	if tilt_mat != null:
		var grade: Dictionary = CameraRig.compute_diorama_grade(rich_sun_col, rich_sun_energy, _last_water_wetness, fog_off)
		var cur_w_v = tilt_mat.get_shader_parameter("warmth")
		var want_w: float = float(grade["warmth"])
		if cur_w_v == null or absf(float(cur_w_v) - want_w) > 0.004:
			tilt_mat.set_shader_parameter("warmth", want_w)
		var cur_bl_v = tilt_mat.get_shader_parameter("bloom_lift")
		var want_bl: float = float(grade["bloom_lift"])
		if cur_bl_v == null or absf(float(cur_bl_v) - want_bl) > 0.006:
			tilt_mat.set_shader_parameter("bloom_lift", want_bl)
		var cur_vig_v = tilt_mat.get_shader_parameter("vignette_strength")
		var want_vig: float = float(grade["vignette_strength"])
		if cur_vig_v == null or absf(float(cur_vig_v) - want_vig) > 0.008:
			tilt_mat.set_shader_parameter("vignette_strength", want_vig)
		var cur_blur_v = tilt_mat.get_shader_parameter("blur_strength")
		var blur_cap: float = float(grade["blur_cap"])
		if cur_blur_v != null and float(cur_blur_v) > blur_cap + 0.08 and blur_cap > 0.05:
			tilt_mat.set_shader_parameter("blur_strength", blur_cap)
		var cur_band_v = tilt_mat.get_shader_parameter("focus_band")
		var want_band: float = float(grade["focus_band"])
		if not fog_off and (cur_band_v == null or float(cur_band_v) < want_band - 0.01):
			tilt_mat.set_shader_parameter("focus_band", want_band)


static func make_textured_box(size_vec: Vector3, tex_path: String, uv_density: float = 0.55, rough: float = 0.88, tint: Color = Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshBatcher.make_uv_box_mesh(size_vec, uv_density)
	mi.material_override = make_surface_material(tex_path, uv_density, rough, tint, false)
	return mi


static func make_textured_cylinder(radius_top: float, radius_bot: float, height: float, tex_path: String, uv_density: float = 0.60, rough: float = 0.88, tint: Color = Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshBatcher.make_uv_cylinder_mesh(radius_top, radius_bot, height, uv_density, 14)
	mi.material_override = make_surface_material(tex_path, uv_density, rough, tint, false)
	return mi


static func make_color_box(size_vec: Vector3, albedo: Color, rough: float = 0.78, emissive: Color = Color.BLACK, emit_energy: float = 0.0, metallic: float = 0.08) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qx := _qdim(size_vec.x)
	var qy := _qdim(size_vec.y)
	var qz := _qdim(size_vec.z)
	var bkey := "%.2f|%.2f|%.2f" % [qx, qy, qz]
	var bm: BoxMesh = _plain_box_cache.get(bkey)
	if bm == null:
		_cap_cache(_plain_box_cache)
		bm = BoxMesh.new()
		bm.size = Vector3(qx, qy, qz)
		_plain_box_cache[bkey] = bm
	mi.mesh = bm

	var q_rough := snappedf(rough, 0.05)
	var q_emit := snappedf(emit_energy, 0.1)
	var q_met := snappedf(metallic, 0.05)
	var mkey := "%s|%.2f|%s|%.1f|%.2f" % [_qcol(albedo), q_rough, _qcol(emissive), q_emit, q_met]
	var mat: StandardMaterial3D = _color_mat_cache.get(mkey)
	if mat == null:
		_cap_cache(_color_mat_cache)
		mat = StandardMaterial3D.new()
		mat.albedo_color = albedo
		mat.roughness = q_rough
		mat.metallic = q_met
		if emit_energy > 0.0:
			mat.emission_enabled = true
			mat.emission = emissive
			mat.emission_energy_multiplier = emit_energy
		_color_mat_cache[mkey] = mat
	mi.material_override = mat
	return mi


static func _get_water_shader() -> Shader:
	if _water_shader != null:
		return _water_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode specular_schlick_ggx, cull_back;

uniform vec3 deep_color : source_color = vec3(0.05, 0.14, 0.22);
uniform vec3 crest_color : source_color = vec3(0.11, 0.26, 0.36);
uniform vec3 foam_color : source_color = vec3(0.62, 0.78, 0.85);
uniform vec3 sky_reflect_color : source_color = vec3(0.46, 0.62, 0.78);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.80);
uniform float wave_speed : hint_range(0.1, 4.0) = 0.95;
uniform float wave_height : hint_range(0.01, 1.0) = 0.05;
uniform float foam_threshold : hint_range(0.1, 1.0) = 0.76;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ripple_fn(vec2 p, float t) {
	float a = sin(p.x * 0.88 + t * 1.10) * cos(p.y * 0.76 - t * 0.90);
	float b = sin((p.x * 1.55 - p.y * 1.35) + t * 1.75) * 0.45;
	float c = cos(p.x * 2.85 + p.y * 2.40 - t * 2.25) * 0.25;
	return (a + b + c) * 0.34 + 0.5;
}

void vertex() {
	vec3 wp3 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 wp = wp3.xz;
	float safe_t = mod(TIME, 3600.0);
	float t = safe_t * wave_speed;
	float a = wp.x * 0.52 + t * 1.15;
	float b = wp.y * 0.40 - t * 0.82;
	float c = (wp.x + wp.y) * 0.85 - t * 1.50;
	float sa = sin(a);
	float ca = cos(a);
	float sb = sin(b);
	float cb = cos(b);
	float sc = sin(c);
	float cc = cos(c);
	float h = (sa * cb + sc * 0.38) * 0.52;
	VERTEX.y += h * wave_height;
	v_world_pos = wp3 + vec3(0.0, h * wave_height, 0.0);

	float dh_dx = (0.52 * ca * cb + 0.32 * cc) * 0.22 * wave_height;
	float dh_dz = (-0.40 * sa * sb + 0.32 * cc) * 0.22 * wave_height;
	NORMAL = normalize(vec3(-dh_dx, 1.0, -dh_dz));
}

void fragment() {
	float safe_t = mod(TIME, 3600.0);
	float wt = safe_t * wave_speed;

	// World-space pixel-quantized Octopath water ripples (seamless across adjacent slabs)
	vec2 flow_p = v_world_pos.xz + vec2(wt * 0.14, wt * 0.24);
	vec2 q_xz = floor(flow_p * 9.0) / 9.0;
	vec2 q_fine = floor((v_world_pos.xz - vec2(wt * 0.11, -wt * 0.19)) * 11.0) / 11.0;

	float r1 = ripple_fn(q_xz, wt);
	float r2 = ripple_fn(q_fine * 1.65 + vec2(4.7, 9.1), wt * 1.18);
	float caustic = clamp(r1 * 0.60 + r2 * 0.40, 0.0, 1.0);
	float q_band = floor(caustic * 6.0) / 6.0;

	// Rich medieval Flemish Zwin/canal emerald-indigo depth (prevents midday baby-blue washout)
	vec3 rich_deep = deep_color * vec3(0.54, 0.68, 0.78);
	vec3 rich_crest = crest_color * vec3(0.66, 0.80, 0.88);
	vec3 water_col = mix(rich_deep, rich_crest, q_band);

	// Subtle dark current ribbons for underwater depth illusion
	float depth_ribbon = smoothstep(0.24, 0.76, sin(v_world_pos.x * 0.26 + v_world_pos.z * 0.20 + wt * 0.28) * 0.5 + 0.5);
	water_col *= mix(0.80, 1.08, depth_ribbon);

	// Subtle crisp horizontal wave-crest shimmer bands
	float wave_streak = smoothstep(0.64, 0.82, r1) * smoothstep(0.50, 0.76, r2);
	water_col = mix(water_col, mix(rich_crest, foam_color, 0.45), wave_streak * 0.36);

	// Controlled Schlick Fresnel sky reflection (preserves deep water clarity)
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.6);
	water_col = mix(water_col, sky_reflect_color * 0.74, fresnel * 0.28);

	// Crisp Octopath pixel-art foam lace & tiny sunlit diamond sparkles (zero blobby specular glare)
	float foam_mask = smoothstep(foam_threshold, foam_threshold + 0.11, r1) * smoothstep(0.56, 0.75, r2);
	float sparkle_cell = hash21(floor(v_world_pos.xz * 7.5));
	float sparkle_twinkle = sin(safe_t * 3.8 + sparkle_cell * 6.28318) * 0.5 + 0.5;
	float glint = step(0.82, caustic) * step(0.76, sparkle_twinkle) * (0.40 + 0.60 * fresnel);

	// Rain-drop concentric dimples on water when raining
	float rain_ring = 0.0;
	if (rain_wetness > 0.15) {
		vec2 rcell = floor(v_world_pos.xz * 1.45);
		vec2 rloc = fract(v_world_pos.xz * 1.45) - vec2(0.5);
		float rseed = hash21(rcell);
		float rphase = fract(safe_t * (1.25 + rseed * 0.65) + rseed * 3.7);
		float rdist = length(rloc);
		rain_ring = smoothstep(0.06, 0.0, abs(rdist - rphase * 0.46)) * (1.0 - rphase) * rain_wetness;
	}

	vec3 albedo = mix(water_col, foam_color, clamp(foam_mask * 0.48 + rain_ring * 0.36, 0.0, 0.82));

	// Pixel-quantized ripple normal perturbation breaks up smooth specular blobs into crisp shimmer
	vec3 n_mod = normalize(NORMAL + vec3((r1 - 0.5) * 0.28, 0.0, (r2 - 0.5) * 0.28));
	NORMAL = n_mod;
	ALBEDO = albedo;
	EMISSION = sun_tint * (glint * 0.42 + rain_ring * 0.08);
	ROUGHNESS = mix(0.42, 0.82, clamp(foam_mask + rain_ring * 0.4, 0.0, 1.0));
	SPECULAR = 0.24;
	METALLIC = 0.04;
}
"""
	_water_shader = sh
	return _water_shader


static func make_water_plane(size_vec: Vector2, deep: Color, crest: Color, foam: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size_vec
	pm.subdivide_width = clampi(int(ceil(size_vec.x * 0.4)), 4, 16)
	pm.subdivide_depth = clampi(int(ceil(size_vec.y * 0.4)), 4, 16)
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := _get_water_shader()
	var wkey := "%s|%s|%s" % [_qcol(deep), _qcol(crest), _qcol(foam)]
	var mat: ShaderMaterial = _water_mat_cache.get(wkey)
	if mat == null:
		_cap_cache(_water_mat_cache)
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("deep_color", deep)
		mat.set_shader_parameter("crest_color", crest)
		mat.set_shader_parameter("foam_color", foam)
		mat.set_shader_parameter("sky_reflect_color", _last_sky_reflect)
		mat.set_shader_parameter("sun_tint", _last_sun_tint)
		mat.set_shader_parameter("rain_wetness", _last_water_wetness)
		_water_mat_cache[wkey] = mat
	mi.material_override = mat
	return mi


static func make_glow_bulb(pos: Vector3, radius: float = 0.14, col: Color = Color(1.0, 0.82, 0.42), energy: float = 2.6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qr := _qdim(radius)
	var skey := "%.2f" % qr
	var sm: SphereMesh = _bulb_mesh_cache.get(skey)
	if sm == null:
		_cap_cache(_bulb_mesh_cache)
		sm = SphereMesh.new()
		sm.radius = qr
		sm.height = qr * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		_bulb_mesh_cache[skey] = sm
	mi.mesh = sm

	var qe := snappedf(energy, 0.1)
	var mkey := "%s|%.1f" % [_qcol(col), qe]
	var mat: StandardMaterial3D = _bulb_mat_cache.get(mkey)
	if mat == null:
		_cap_cache(_bulb_mat_cache)
		mat = StandardMaterial3D.new()
		mat.albedo_color = col.lightened(0.25)
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = qe
		_bulb_mat_cache[mkey] = mat
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	return mi


static func make_soft_glow_halo(pos: Vector3, size: float = 0.44, col: Color = Color(1.0, 0.76, 0.32), alpha: float = 0.26) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qs := _qdim(size)
	var qkey := "%.2f" % qs
	var qm: QuadMesh = _halo_mesh_cache.get(qkey)
	if qm == null:
		_cap_cache(_halo_mesh_cache)
		qm = QuadMesh.new()
		qm.size = Vector2(qs, qs)
		_halo_mesh_cache[qkey] = qm
	mi.mesh = qm

	var qa := snappedf(alpha, 0.05)
	var mkey := "%s|%.2f" % [_qcol(col), qa]
	var mat: StandardMaterial3D = _halo_mat_cache.get(mkey)
	if mat == null:
		_cap_cache(_halo_mat_cache)
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = _get_soft_radial_tex()
		mat.albedo_color = Color(col.r, col.g, col.b, qa)
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_halo_mat_cache[mkey] = mat
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	return mi


static func _get_soft_radial_tex() -> Texture2D:
	if _soft_radial_tex != null:
		return _soft_radial_tex
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half := (float(s) - 1.0) * 0.5
	for y in range(s):
		for x in range(s):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var core := pow(maxf(0.0, 1.0 - r), 4.6) * 0.62
			var corona := pow(maxf(0.0, 1.0 - r), 1.65) * 0.56
			var a := clampf(core + corona, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_soft_radial_tex = ImageTexture.create_from_image(img)
	return _soft_radial_tex


static func _make_particle_base(amount: int, lifetime: float, box_extents: Vector3, col: Color, qsize: Vector2, soft_circle: bool = false) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = lifetime
	gp.emitting = true
	gp.visibility_aabb = AABB(-box_extents * 1.5 - Vector3(1.0, 1.0, 1.0), box_extents * 3.0 + Vector3(2.0, 4.5, 2.0))
	if maxf(box_extents.x, box_extents.z) <= 1.5:
		gp.visibility_range_end = 42.0

	var pkey := "%.3f|%.3f|%s|%d" % [qsize.x, qsize.y, col.to_html(true), 1 if soft_circle else 0]
	var qm: QuadMesh = _particle_quad_cache.get(pkey)
	if qm == null:
		qm = QuadMesh.new()
		qm.size = qsize
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_color = col
		if soft_circle:
			mat.albedo_texture = _get_soft_radial_tex()
		qm.material = mat
		_particle_quad_cache[pkey] = qm
	gp.draw_pass_1 = qm
	return gp


static func make_ember_particles(box_extents: Vector3, amount: int = 32) -> GPUParticles3D:
	var gp := _make_particle_base(amount, 2.2, box_extents, Color(1.0, 0.72, 0.28, 0.90), Vector2(0.07, 0.07))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box_extents
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 24.0
	pm.initial_velocity_min = 0.45
	pm.initial_velocity_max = 1.05
	pm.gravity = Vector3(0.08, 0.35, 0.0)
	gp.process_material = pm
	return gp


static func make_smoke_particles(box_extents: Vector3, amount: int = 24) -> GPUParticles3D:
	var gp := _make_particle_base(amount, 3.8, box_extents, Color(0.82, 0.86, 0.92, 0.34), Vector2(0.38, 0.38), true)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box_extents
	pm.direction = Vector3(0.18, 1.0, -0.08)
	pm.spread = 15.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.72
	pm.gravity = Vector3(0.08, 0.20, 0.0)
	gp.process_material = pm
	return gp


static func make_firefly_particles(box_extents: Vector3, amount: int = 56) -> GPUParticles3D:
	var gp := _make_particle_base(amount, 4.4, box_extents, Color(0.95, 0.88, 0.45, 0.85), Vector2(0.11, 0.11), true)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box_extents
	pm.direction = Vector3(0.1, 0.25, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3(0.0, 0.04, 0.0)
	gp.process_material = pm
	return gp


static func make_mist_particles(box_extents: Vector3, amount: int = 38) -> GPUParticles3D:
	var gp := _make_particle_base(amount, 6.0, box_extents, Color(0.76, 0.84, 0.94, 0.18), Vector2(2.1, 0.85), true)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box_extents
	pm.direction = Vector3(1.0, 0.04, 0.15)
	pm.spread = 18.0
	pm.initial_velocity_min = 0.18
	pm.initial_velocity_max = 0.42
	pm.gravity = Vector3.ZERO
	gp.process_material = pm
	return gp


static func make_sea_spray_particles(box_extents: Vector3, amount: int = 24) -> GPUParticles3D:
	var gp := _make_particle_base(amount, 2.6, box_extents, Color(0.84, 0.92, 0.98, 0.28), Vector2(0.45, 0.28), true)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box_extents
	pm.direction = Vector3(0.45, 0.55, 0.10)
	pm.spread = 32.0
	pm.initial_velocity_min = 0.45
	pm.initial_velocity_max = 1.15
	pm.gravity = Vector3(0.0, -0.45, 0.0)
	gp.process_material = pm
	return gp


static func _get_god_ray_tex() -> Texture2D:
	if _god_ray_tex != null:
		return _god_ray_tex
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)
		var vert_fade := pow(sin(v * PI), 1.35) * (1.0 - v * 0.32)
		for x in range(w):
			var u := (float(x) / float(w - 1)) * 2.0 - 1.0
			var horiz_fade := pow(maxf(0.0, 1.0 - absf(u)), 1.65)
			# Painterly 3-shaft volumetric beam striations
			var stria := 0.72 + 0.28 * sin(u * 5.2 + v * 1.4) * cos(u * 2.4 - 0.5)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(vert_fade * horiz_fade * stria, 0.0, 1.0)))
	_god_ray_tex = ImageTexture.create_from_image(img)
	return _god_ray_tex


static func make_god_ray_beam(pos: Vector3, length: float = 3.4, width: float = 0.95, col: Color = Color(1.0, 0.92, 0.68, 0.22), rot_deg: Vector3 = Vector3(-34.0, -22.0, 0.0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qw := _qdim(width * 1.35)
	var ql := _qdim(length)
	var qkey := "%.2f|%.2f" % [qw, ql]
	var qm: QuadMesh = _god_ray_mesh_cache.get(qkey)
	if qm == null:
		_cap_cache(_god_ray_mesh_cache)
		qm = QuadMesh.new()
		qm.size = Vector2(qw, ql)
		_god_ray_mesh_cache[qkey] = qm
	mi.mesh = qm

	var qa := snappedf(clampf(col.a * 2.1, 0.14, 0.36), 0.02)
	var mkey := "%s|%.2f" % [_qcol(col), qa]
	var mat: StandardMaterial3D = _god_ray_mat_cache.get(mkey)
	if mat == null:
		_cap_cache(_god_ray_mat_cache)
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.albedo_texture = _get_god_ray_tex()
		mat.albedo_color = Color(col.r, col.g, col.b, qa)
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_god_ray_mat_cache[mkey] = mat
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation_degrees = rot_deg
	return mi


static func add_landmark_turrets_and_buttresses(
	parent: Node3D,
	size_3d: Vector3,
	wall_tex: String,
	roof_tex: String,
	turret_count: int = 4,
	add_fleche_spire: bool = false
) -> void:
	if parent == null:
		return
	var w: float = size_3d.x
	var h: float = size_3d.y
	var d: float = size_3d.z
	var corners: Array[Vector2] = [
		Vector2(-w * 0.48, d * 0.48),
		Vector2(w * 0.48, d * 0.48),
		Vector2(-w * 0.48, -d * 0.48),
		Vector2(w * 0.48, -d * 0.48),
	]
	for ti in range(mini(turret_count, corners.size())):
		var c: Vector2 = corners[ti]
		var shaft := make_textured_cylinder(0.28, 0.32, h + 1.05, wall_tex, 0.75, 0.88)
		shaft.position = Vector3(c.x, (h + 1.05) * 0.5, c.y)
		parent.add_child(shaft)
		var cone := make_textured_cylinder(0.03, 0.40, 0.92, roof_tex, 0.80, 0.84)
		cone.position = Vector3(c.x, h + 1.05 + 0.46, c.y)
		parent.add_child(cone)

	# Side & front stone buttresses + roof dormer accents
	var but_count := clampi(int(round(w / 1.9)), 2, 4)
	for bi in range(but_count):
		var bx := -w * 0.34 + (w * 0.68) * (float(bi) / maxf(1.0, float(but_count - 1)))
		for bz_s: float in [-1.0, 1.0]:
			var pier := make_textured_box(Vector3(0.24, h * 0.78, 0.28), wall_tex, 0.82, 0.90)
			pier.position = Vector3(bx, h * 0.39, bz_s * (d * 0.5 + 0.12))
			parent.add_child(pier)
		if bi % 2 == 0:
			var dorm := make_textured_box(Vector3(0.54, 0.52, 0.52), wall_tex, 0.80, 0.88)
			dorm.position = Vector3(bx, h + 0.48, d * 0.28)
			parent.add_child(dorm)
			var dcap := make_textured_box(Vector3(0.62, 0.24, 0.60), roof_tex, 0.82, 0.84)
			dcap.position = Vector3(bx, h + 0.84, d * 0.28)
			parent.add_child(dcap)

	if add_fleche_spire:
		var base_f := make_textured_box(Vector3(0.62, 1.25, 0.62), wall_tex, 0.78, 0.88)
		base_f.position = Vector3(0.0, h + 1.75, 0.0)
		parent.add_child(base_f)
		var fleche := make_textured_cylinder(0.04, 0.42, 1.85, roof_tex, 0.80, 0.82)
		fleche.position = Vector3(0.0, h + 3.25, 0.0)
		parent.add_child(fleche)


static func _append_tapered_frustum(
	st: SurfaceTool,
	y_bot: float,
	y_top: float,
	r_bot: float,
	r_top: float,
	segs: int,
	uv_u_scale: float,
	uv_v_scale: float,
	wobble_seed: float = 0.0,
	wobble_amp: float = 0.0,
	center_off: Vector3 = Vector3.ZERO,
	close_bottom: bool = false
) -> void:
	var h: float = maxf(0.05, y_top - y_bot)
	var slope_y: float = (r_bot - r_top) / maxf(0.1, h)
	var bot_pts: Array[Vector3] = []
	var top_pts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	for i in range(segs + 1):
		var frac: float = float(i) / float(segs)
		var ang: float = frac * TAU
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		var wob: float = 1.0 + wobble_amp * sin(ang * 3.0 + wobble_seed) * cos(ang * 2.0 - wobble_seed * 0.7)
		var rb: float = r_bot * wob
		var rt: float = r_top * (1.0 + wobble_amp * 0.45 * cos(ang * 3.0 - wobble_seed))
		bot_pts.append(center_off + Vector3(ca * rb, y_bot, sa * rb))
		top_pts.append(center_off + Vector3(ca * rt, y_top, sa * rt))
		norms.append(Vector3(ca, slope_y, sa).normalized())

	for i in range(segs):
		var u0: float = (float(i) / float(segs)) * uv_u_scale
		var u1: float = (float(i + 1) / float(segs)) * uv_u_scale
		var v_bot: float = h * uv_v_scale
		var v_top: float = 0.0
		var b0: Vector3 = bot_pts[i]
		var b1: Vector3 = bot_pts[i + 1]
		var t0: Vector3 = top_pts[i]
		var t1: Vector3 = top_pts[i + 1]
		var n0: Vector3 = norms[i]
		var n1: Vector3 = norms[i + 1]

		# Triangle 1 (Godot CW front-face winding facing outward)
		st.set_normal(n0)
		st.set_uv(Vector2(u0, v_bot))
		st.add_vertex(b0)
		st.set_normal(n1)
		st.set_uv(Vector2(u1, v_bot))
		st.add_vertex(b1)
		st.set_normal(n0)
		st.set_uv(Vector2(u0, v_top))
		st.add_vertex(t0)

		# Triangle 2
		st.set_normal(n1)
		st.set_uv(Vector2(u1, v_bot))
		st.add_vertex(b1)
		st.set_normal(n1)
		st.set_uv(Vector2(u1, v_top))
		st.add_vertex(t1)
		st.set_normal(n0)
		st.set_uv(Vector2(u0, v_top))
		st.add_vertex(t0)

	if close_bottom and r_bot > 0.05:
		var ctr := center_off + Vector3(0.0, y_bot, 0.0)
		var dn := Vector3(0.0, -1.0, 0.0)
		for i in range(segs):
			st.set_normal(dn)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(ctr)
			st.set_normal(dn)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(bot_pts[i + 1])
			st.set_normal(dn)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(bot_pts[i])


static func make_tiered_pine_canopy_mesh() -> ArrayMesh:
	if _tiered_pine_canopy_mesh != null:
		return _tiered_pine_canopy_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 3 overlapping flared bough tiers with organic branch silhouette
	_append_tapered_frustum(st, 1.15, 2.75, 1.65, 0.58, 8, 3.2, 0.65, 0.4, 0.14, Vector3.ZERO, true)
	_append_tapered_frustum(st, 2.20, 3.80, 1.30, 0.38, 8, 2.8, 0.65, 1.9, 0.13, Vector3(0.04, 0.0, -0.03), true)
	_append_tapered_frustum(st, 3.25, 4.95, 0.88, 0.05, 7, 2.2, 0.65, 3.5, 0.11, Vector3(-0.02, 0.0, 0.02), true)
	st.index()
	_tiered_pine_canopy_mesh = st.commit()
	return _tiered_pine_canopy_mesh


static func make_tiered_pine_trunk_mesh() -> ArrayMesh:
	if _tiered_pine_trunk_mesh != null:
		return _tiered_pine_trunk_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Extends -0.45m below origin so hillside placement never floats
	_append_tapered_frustum(st, -0.45, 2.10, 0.30, 0.14, 7, 1.4, 0.75, 0.7, 0.08, Vector3.ZERO, false)
	st.index()
	_tiered_pine_trunk_mesh = st.commit()
	return _tiered_pine_trunk_mesh


static func _append_faceted_crown_lobe(st: SurfaceTool, center: Vector3, rx: float, ry: float, rz: float, seed_v: float) -> void:
	# 3-ring organic faceted leaf dome (low-poly painterly pixel-art silhouette)
	var segs: int = 8
	var rings: Array[Dictionary] = [
		{"y": -ry * 0.55, "r": 0.62},
		{"y": -ry * 0.05, "r": 1.00},
		{"y": ry * 0.52, "r": 0.76},
		{"y": ry * 0.96, "r": 0.12},
	]
	for ri in range(rings.size() - 1):
		var y0: float = center.y + float(rings[ri]["y"])
		var y1: float = center.y + float(rings[ri + 1]["y"])
		var r0: float = float(rings[ri]["r"])
		var r1: float = float(rings[ri + 1]["r"])
		for i in range(segs):
			var a0: float = (float(i) / float(segs)) * TAU
			var a1: float = (float(i + 1) / float(segs)) * TAU
			var w0: float = 1.0 + 0.10 * sin(a0 * 3.0 + seed_v + float(ri))
			var w1: float = 1.0 + 0.10 * sin(a1 * 3.0 + seed_v + float(ri))
			var p00 := Vector3(center.x + cos(a0) * rx * r0 * w0, y0, center.z + sin(a0) * rz * r0 * w0)
			var p10 := Vector3(center.x + cos(a1) * rx * r0 * w1, y0, center.z + sin(a1) * rz * r0 * w1)
			var p01 := Vector3(center.x + cos(a0) * rx * r1 * w0, y1, center.z + sin(a0) * rz * r1 * w0)
			var p11 := Vector3(center.x + cos(a1) * rx * r1 * w1, y1, center.z + sin(a1) * rz * r1 * w1)
			var n00: Vector3 = (p00 - center).normalized()
			var n10: Vector3 = (p10 - center).normalized()
			var n01: Vector3 = (p01 - center).normalized()
			var n11: Vector3 = (p11 - center).normalized()
			var u0: float = (float(i) / float(segs)) * 2.4
			var u1: float = (float(i + 1) / float(segs)) * 2.4
			var v0: float = float(ri) * 0.55
			var v1: float = float(ri + 1) * 0.55

			# Godot CW front-face winding facing outward
			st.set_normal(n00)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_normal(n10)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_normal(n01)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)

			st.set_normal(n10)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p10)
			st.set_normal(n11)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_normal(n01)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p01)


static func make_tiered_oak_canopy_mesh() -> ArrayMesh:
	if _tiered_oak_canopy_mesh != null:
		return _tiered_oak_canopy_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Layered medieval oak crown: main upper dome + 3 offset side bough clusters
	_append_faceted_crown_lobe(st, Vector3(0.0, 3.65, 0.0), 1.55, 1.35, 1.50, 0.5)
	_append_faceted_crown_lobe(st, Vector3(-1.05, 2.95, 0.45), 1.15, 0.95, 1.10, 1.7)
	_append_faceted_crown_lobe(st, Vector3(1.02, 3.05, 0.35), 1.18, 0.98, 1.08, 3.1)
	_append_faceted_crown_lobe(st, Vector3(0.10, 2.90, -0.95), 1.12, 0.92, 1.05, 4.4)
	st.index()
	_tiered_oak_canopy_mesh = st.commit()
	return _tiered_oak_canopy_mesh


static func make_tiered_oak_trunk_mesh() -> ArrayMesh:
	if _tiered_oak_trunk_mesh != null:
		return _tiered_oak_trunk_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sturdy flared oak trunk embedded -0.45m for slope anchoring
	_append_tapered_frustum(st, -0.45, 0.45, 0.48, 0.32, 7, 1.6, 0.70, 0.3, 0.12, Vector3.ZERO, false)
	_append_tapered_frustum(st, 0.40, 2.55, 0.32, 0.21, 7, 1.5, 0.75, 1.1, 0.08, Vector3.ZERO, false)
	st.index()
	_tiered_oak_trunk_mesh = st.commit()
	return _tiered_oak_trunk_mesh


static func make_cliff_boulder_mesh() -> ArrayMesh:
	if _cliff_boulder_mesh != null:
		return _cliff_boulder_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_faceted_crown_lobe(st, Vector3(0.0, 0.35, 0.0), 1.25, 0.85, 1.05, 2.3)
	_append_faceted_crown_lobe(st, Vector3(0.65, 0.18, 0.42), 0.78, 0.56, 0.72, 5.1)
	st.index()
	_cliff_boulder_mesh = st.commit()
	return _cliff_boulder_mesh


static func build_horizon_treeline_3d(root: Node3D, rx: float, rz: float, col: Color = Color(0.11, 0.17, 0.16)) -> void:
	if root == null:
		return
	if bool(root.get_meta("open_world_chunk", false)):
		return
	var parent_n := root.get_parent()
	if parent_n != null and bool(parent_n.get_meta("open_world_chunk", false)):
		return

	var ridge_mat := make_surface_material("res://assets/hd2d/textures/tex_leaf_canopy.png", 0.32, 0.94, col.darkened(0.08), false)
	var bough_mat := make_surface_material("res://assets/hd2d/textures/tex_conifer_boughs.png", 0.42, 0.90, Color.WHITE, false)
	if not bough_mat.vertex_color_use_as_albedo:
		bough_mat = bough_mat.duplicate() as StandardMaterial3D
		bough_mat.vertex_color_use_as_albedo = true
		bough_mat.vertex_color_is_srgb = true
	var bark_mat := make_surface_material("res://assets/hd2d/textures/tex_tree_bark.png", 0.55, 0.92, Color(0.86, 0.82, 0.76), false)

	var mound_m := MeshBatcher.make_uv_cylinder_mesh(1.15, 3.6, 2.8, 0.32, 8)
	var pine_canopy_m := make_tiered_pine_canopy_mesh()
	var pine_trunk_m := make_tiered_pine_trunk_mesh()

	var front_col: Color = col.lightened(0.42)
	var back_col: Color = col.lightened(0.24)
	var mound_xforms: Array[Transform3D] = []
	var pine_xforms: Array[Transform3D] = []
	var pine_colors: Array[Color] = []

	var _place_perimeter := func(p_vec: Vector3, seed_v: float, dir_out: Vector3) -> void:
		var m_sc := 0.85 + 0.35 * absf(sin(seed_v * 0.53))
		var m_pos := p_vec + dir_out * 2.1 + Vector3(0.0, 1.25 * m_sc, 0.0)
		mound_xforms.append(Transform3D(Basis.from_scale(Vector3(1.28, m_sc, 1.28)), m_pos))

		var h_sc := 0.85 + 0.45 * absf(sin(seed_v * 0.37))
		var w_sc := 0.90 + 0.25 * absf(cos(seed_v * 0.61))
		var rot_y := fmod(absf(seed_v) * 1.73, TAU)
		var jitter := sin(seed_v * 1.13) * 0.85
		var t_pos := p_vec + dir_out * (0.4 + absf(jitter) * 0.6)
		pine_xforms.append(Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3(w_sc, h_sc, w_sc)), t_pos))
		pine_colors.append(front_col)

		var b_sc := 0.95 + 0.42 * absf(cos(seed_v * 0.43))
		var b_pos := p_vec + dir_out * 2.5 + Vector3(jitter * 0.9, 0.0, jitter * 0.9)
		pine_xforms.append(Transform3D(Basis(Vector3.UP, rot_y + 1.1).scaled(Vector3(w_sc * 1.10, b_sc, w_sc * 1.10)), b_pos))
		pine_colors.append(back_col)

	var step := 4.4
	var x := -rx
	while x <= rx:
		_place_perimeter.call(Vector3(x, 0.0, -rz), x, Vector3(0.0, 0.0, -1.0))
		_place_perimeter.call(Vector3(x, 0.0, rz), x + 19.3, Vector3(0.0, 0.0, 1.0))
		x += step
	var z := -rz + step
	while z <= rz - step:
		_place_perimeter.call(Vector3(-rx, 0.0, z), z + 7.1, Vector3(-1.0, 0.0, 0.0))
		_place_perimeter.call(Vector3(rx, 0.0, z), z + 31.7, Vector3(1.0, 0.0, 0.0))
		z += step

	if not mound_xforms.is_empty():
		var mm_mound := MultiMesh.new()
		mm_mound.transform_format = MultiMesh.TRANSFORM_3D
		mm_mound.mesh = mound_m
		mm_mound.instance_count = mound_xforms.size()
		for i in range(mound_xforms.size()):
			mm_mound.set_instance_transform(i, mound_xforms[i])
		var mmi_mound := MultiMeshInstance3D.new()
		mmi_mound.name = "HorizonMoundsMM"
		mmi_mound.multimesh = mm_mound
		mmi_mound.material_override = ridge_mat
		mmi_mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi_mound)

	if not pine_xforms.is_empty():
		var mm_trunk := MultiMesh.new()
		mm_trunk.transform_format = MultiMesh.TRANSFORM_3D
		mm_trunk.mesh = pine_trunk_m
		mm_trunk.instance_count = pine_xforms.size()
		for i in range(pine_xforms.size()):
			mm_trunk.set_instance_transform(i, pine_xforms[i])
		var mmi_trunk := MultiMeshInstance3D.new()
		mmi_trunk.name = "HorizonPineTrunksMM"
		mmi_trunk.multimesh = mm_trunk
		mmi_trunk.material_override = bark_mat
		mmi_trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi_trunk)

		var mm_pine := MultiMesh.new()
		mm_pine.transform_format = MultiMesh.TRANSFORM_3D
		mm_pine.use_colors = true
		mm_pine.mesh = pine_canopy_m
		mm_pine.instance_count = pine_xforms.size()
		for i in range(pine_xforms.size()):
			mm_pine.set_instance_transform(i, pine_xforms[i])
			mm_pine.set_instance_color(i, pine_colors[i])
		var mmi_pine := MultiMeshInstance3D.new()
		mmi_pine.name = "HorizonPinesMM"
		mmi_pine.multimesh = mm_pine
		mmi_pine.material_override = bough_mat
		mmi_pine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi_pine)


static func build_shader_warmup_rig(parent: Node3D) -> Node3D:
	if parent == null:
		return null
	var existing := parent.get_node_or_null("ShaderWarmupRig") as Node3D
	if existing != null:
		return existing

	var rig := _ShaderWarmupRig.new()
	rig.name = "ShaderWarmupRig"
	rig.position = Vector3(0.0, -40.0, 0.0)

	var qm := QuadMesh.new()
	qm.size = Vector2(0.02, 0.02)

	var mats: Array[Material] = []
	mats.append(make_surface_material("res://assets/hd2d/textures/tex_flemish_cobble.png", 0.55, 0.88, Color.WHITE, false))
	mats.append(MeshBatcher._get_vcol_material(false))
	mats.append(MeshBatcher._get_vcol_material(true))
	mats.append(make_sprite_material(_get_contact_shadow_tex(), "", 0.0, true))

	var w_sh := _get_water_shader()
	if w_sh != null:
		var wmat := ShaderMaterial.new()
		wmat.shader = w_sh
		mats.append(wmat)

	var cel_shader := load("res://assets/shaders/hd2d_cel_surface.gdshader") as Shader
	if cel_shader != null:
		var cmat := ShaderMaterial.new()
		cmat.shader = cel_shader
		mats.append(cmat)

	var sway_shader := load_foliage_sway_shader()
	if sway_shader != null:
		mats.append(make_foliage_sway_material())

	for i in range(mats.size()):
		var mat: Material = mats[i]
		if mat == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "WarmupQuad_%d" % i
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 1000.0
		mi.position = Vector3(float(i) * 0.04, 0.0, 0.0)
		rig.add_child(mi)

	parent.add_child(rig)
	return rig


static func tag_cutaway_wall(node: Node3D, side_dir: Vector2) -> Node3D:
	if node != null:
		node.set_meta("cutaway_dir", side_dir.normalized())
		node.set_meta("cutaway_base_y", node.position.y)
		node.set_meta("cutaway_base_sy", node.scale.y)
	return node


static func load_foliage_atlas_tex() -> Texture2D:
	return load_png(FOLIAGE_ATLAS_PATH, false)


static func load_foliage_sway_shader() -> Shader:
	if _foliage_sway_shader != null:
		return _foliage_sway_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.45;
uniform float sway_amp : hint_range(0.0, 0.5) = 0.08;
uniform float sway_speed : hint_range(0.0, 6.0) = 1.6;
uniform float base_ao : hint_range(0.0, 1.0) = 0.62;
uniform vec2 wind_dir = vec2(0.86, 0.51);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.93, 0.76);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying float v_crown;
varying vec2 v_world_xz;

void vertex() {
	// Support both 2-row 4x2 foliage atlas UVs (Row 0: [0,0.5], Row 1: [0.5,1.0])
	// and full-tile UVs: local_v = 0.0 at crown top, 1.0 at rooted base.
	float local_v = (UV.y < 0.5) ? (UV.y * 2.0) : ((UV.y - 0.5) * 2.0);
	float crown = clamp(1.0 - local_v, 0.0, 1.0);
	v_crown = crown;

	float t = mod(TIME, 3600.0) * sway_speed;
	vec2 world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	v_world_xz = world_xz;

	// Travelling macro wind-wave across meadows + fine leaf-tip flutter
	float wave_coord = dot(world_xz, wind_dir) * 0.24 - t * 1.05;
	float phase = world_xz.x * 0.42 + world_xz.y * 0.31;
	float gust = sin(wave_coord) * 0.65 + sin(t * 1.95 + phase * 1.45) * 0.35;
	float flutter = cos(t * 1.47 + phase * 0.85) * 0.42;
	float bend = crown * crown * sway_amp;

	VERTEX.x += (gust * wind_dir.x + flutter * 0.35) * bend;
	VERTEX.z += (gust * wind_dir.y + flutter * 0.45) * bend;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	// Rich Octopath cool-moss root AO to sunlit warm-gold crown gradient
	float base_lit = (base_ao < 0.45) ? (1.0 - base_ao) : base_ao;
	vec3 root_tint = vec3(base_lit * 0.80, base_lit * 0.90, base_lit * 1.02);
	vec3 tip_tint = vec3(1.10, 1.07, 0.92);
	vec3 ao_col = mix(root_tint, tip_tint, pow(v_crown, 0.88));

	// Subtle world-space botanical hue variation so groves never read flat
	float macro_var = sin(v_world_xz.x * 0.14 + v_world_xz.y * 0.11) * 0.5 + 0.5;
	vec3 grove_shift = mix(vec3(0.92, 0.99, 0.98), vec3(1.06, 1.02, 0.90), macro_var);

	// Wet rain darkening + glossy rain-leaf sheen
	float wet_dark = mix(1.0, 0.82, wetness);
	vec3 col = tex.rgb * COLOR.rgb * ao_col * grove_shift * wet_dark;

	ALBEDO = col;
	BACKLIGHT = col * sun_tint * (0.14 + 0.28 * v_crown) * (1.0 - wetness * 0.35);
	ROUGHNESS = mix(0.88, 0.50, wetness);
	METALLIC = 0.0;
}
"""
	_foliage_sway_shader = sh
	return _foliage_sway_shader


static func make_foliage_sway_material(
	sway_amp: float = 0.08,
	sway_speed: float = 1.6,
	alpha_scissor: float = 0.45,
	base_ao: float = 0.62,
	tex_override: Texture2D = null
) -> Material:
	var tex: Texture2D = tex_override if tex_override != null else load_foliage_atlas_tex()
	var sh: Shader = load_foliage_sway_shader()
	var tex_id: int = tex.get_rid().get_id() if tex != null else 0
	var has_sh: int = 1 if (sh != null and tex != null) else 0
	var key := "%d|%d|%.3f|%.2f|%.2f|%.2f" % [has_sh, tex_id, sway_amp, sway_speed, alpha_scissor, base_ao]
	if _foliage_mat_cache.has(key):
		return _foliage_mat_cache[key]

	var mat: Material = null
	if has_sh == 1:
		var smat := ShaderMaterial.new()
		smat.shader = sh
		smat.set_shader_parameter("albedo_tex", tex)
		smat.set_shader_parameter("alpha_scissor", alpha_scissor)
		smat.set_shader_parameter("sway_amp", sway_amp)
		smat.set_shader_parameter("sway_speed", sway_speed)
		smat.set_shader_parameter("base_ao", base_ao)
		smat.set_shader_parameter("sun_tint", _last_sun_tint)
		smat.set_shader_parameter("wetness", _last_water_wetness)
		smat.set_meta("base_sway_amp", sway_amp)
		smat.set_meta("base_sway_speed", sway_speed)
		mat = smat
	else:
		var fallback := StandardMaterial3D.new()
		fallback.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		fallback.alpha_scissor_threshold = alpha_scissor
		fallback.cull_mode = BaseMaterial3D.CULL_DISABLED
		fallback.vertex_color_use_as_albedo = true
		fallback.vertex_color_is_srgb = true
		fallback.roughness = 0.86
		fallback.metallic = 0.02
		if tex != null:
			fallback.albedo_texture = tex
		else:
			fallback.albedo_color = Color(0.28, 0.46, 0.24, 1.0)
		mat = fallback

	_cap_cache(_foliage_mat_cache)
	_foliage_mat_cache[key] = mat
	return mat


static func update_foliage_wind(t_now: float, wind_strength: float, wind_dir: Vector2 = Vector2(0.86, 0.51), wetness: float = -1.0) -> void:
	if _foliage_mat_cache.is_empty():
		return
	if absf(t_now - _last_wind_sync_t) < 0.10:
		return
	_last_wind_sync_t = t_now
	var amp_mul := clampf(wind_strength, 0.55, 2.75)
	var spd_mul := clampf(0.75 + (wind_strength - 0.85) * 0.45, 0.72, 1.85)
	var w_dir := wind_dir.normalized() if wind_dir.length_squared() > 0.001 else Vector2(0.86, 0.51)
	var eff_wet := clampf(wetness, 0.0, 1.0) if wetness >= 0.0 else _last_water_wetness
	for mat_v in _foliage_mat_cache.values():
		if mat_v is ShaderMaterial:
			var smat := mat_v as ShaderMaterial
			var b_amp := float(smat.get_meta("base_sway_amp", 0.08))
			var b_spd := float(smat.get_meta("base_sway_speed", 1.6))
			smat.set_shader_parameter("sway_amp", minf(0.45, b_amp * amp_mul))
			smat.set_shader_parameter("sway_speed", minf(5.5, b_spd * spd_mul))
			smat.set_shader_parameter("wind_dir", w_dir)
			smat.set_shader_parameter("sun_tint", _last_sun_tint)
			smat.set_shader_parameter("wetness", eff_wet)


static func update_atmosphere_shaders(t_now: float, wetness: float) -> void:
	_last_water_wetness = clampf(wetness, 0.0, 1.0)
	if absf(t_now - _last_atmos_sync_t) < 0.15:
		return
	_last_atmos_sync_t = t_now
	for wmat_v in _water_mat_cache.values():
		if wmat_v is ShaderMaterial:
			var wmat := wmat_v as ShaderMaterial
			wmat.set_shader_parameter("sky_reflect_color", _last_sky_reflect)
			wmat.set_shader_parameter("sun_tint", _last_sun_tint)
			wmat.set_shader_parameter("rain_wetness", _last_water_wetness)
