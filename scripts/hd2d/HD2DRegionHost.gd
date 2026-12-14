extends Node

## Shared runtime host for Dual-Mode HD-2D dioramas & Over-Shoulder 3D cameras.
## Manages the CanvasLayer 1 SubViewport + tilt-shift post-process, persistent &
## override 2D/HD-2D toggle state ([H] / Settings), smooth dual-mode spherical
## camera (Diorama <-> RDR2/GTA Over-Shoulder 3D via zoom or [P], [O] Vista,
## Mouse/Arrows orbit, MMB Reset), PlayerBoy 3D mirroring, projected prompt bubbles,
## and a 6-slot OmniLight3D pooler compliant with Godot 4.3 GL Compatibility.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const DragonRig := preload("res://scripts/hd2d/HD2DDragonRig.gd")
const CombatRopeFX := preload("res://scripts/hd2d/HD2DCombatRopeFX.gd")
const RageHD2DRenderer := preload("res://scripts/hd2d/RageHD2DRenderer.gd")
const LivingAtmos := preload("res://scripts/hd2d/HD2DLivingAtmosphere.gd")
const WeatherArch := preload("res://scripts/hd2d/HD2DWeatherArchitecture.gd")
const CameraRig := preload("res://scripts/hd2d/HD2DCameraRig.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const TerrainSplat := preload("res://scripts/hd2d/HD2DTerrainSplat.gd")
const SettingsConfigScript := preload("res://scripts/data/SettingsConfig.gd")
const CEL_SURFACE_SHADER := preload("res://assets/shaders/hd2d_cel_surface.gdshader")
const MAX_POOLED_LIGHTS := 6

static var _cel_mat_cache: Dictionary = {}

var region = null
var assets = null
var wide_vista: bool = false
var _region_active: bool = false
var _force_mode: int = 0  # 0 = follow GameState.hd2d_mode_enabled, 1 = force HD-2D, -1 = force 2D

# Open-World Chunk Mode state (when mounted inside persistent HD2DWorldHost)
var world_host: Node = null
var is_world_chunk: bool = false
var chunk_region_id: String = ""
var chunk_root_3d: Node3D = null
var chunk_world_offset: Vector2 = Vector2.ZERO
var chunk_px_per_m: float = 36.0
var chunk_origin_2d: Vector2 = Vector2.ZERO
var _chunk_pos_3d: Vector3 = Vector3.ZERO
var _chunk_scale: float = 1.0
var _last_splat_chunk_pos: Vector3 = Vector3.INF

var default_yaw_deg: float = 0.0
var default_pitch_deg: float = 34.5
var default_dist: float = 15.2
var default_fov_deg: float = 34.0
var vista_pitch_deg: float = 38.0
var vista_dist: float = 27.5
var vista_fov_deg: float = 36.0
var min_pitch_deg: float = 8.0
var max_pitch_deg: float = 74.0
var min_dist: float = 4.5
var max_dist: float = 32.0
var px_per_m: float = 48.0
var boy_base_pixel_size: float = 0.056
var camera_collision_enabled: bool = true
var over_shoulder_active: bool = false

var canvas_layer: CanvasLayer
var viewport_container: SubViewportContainer
var subviewport: SubViewport
var world_3d: Node3D
var cam_3d: Camera3D
var tilt_mat: ShaderMaterial
var prompt_overlay: _PromptOverlay

var _handles: Dictionary = {}
var _boy_spr: Sprite3D
var _boy_carry_spr: Sprite3D
var _boy_sling_spr: Sprite3D
var _boy_held_spr: Sprite3D
var _combat_fx_rig: Dictionary = {}
var _rope_fx_rig: Dictionary = {}
var _sandbox_fx_rig: Dictionary = {}
var _rage_fx_rig: Dictionary = {}
var _comp_spr: Sprite3D
var _dragon_rig: Dictionary = {}
var _living_atmos_rig: Dictionary = {}
var _weather_arch_rig: Dictionary = {}
var _pooled_lights: Array[OmniLight3D] = []
var _cutaway_walls: Array[Node3D] = []
var _cutaway_entries: Array[Dictionary] = []
var _fg_occluded_nodes: Dictionary = {}
var _chunk_particles: Array[GPUParticles3D] = []
var _chunk_particles_enabled: bool = true
var _chunk_shadow_casters: Array[Dictionary] = []
var _chunk_shadows_enabled: bool = true
var _cached_global_lanterns: Array[Dictionary] = []
var _cached_lanterns_pos: Vector3 = Vector3.INF
var _cached_lanterns_src_len: int = -1
var _boy_contact_shadow: Node3D = null
var _cb_to_3d: Callable
var _cb_ground_y_at: Callable
var _cb_ground_y_at_3d: Callable
var _wc_last_sky_top: Color = Color(-1.0, -1.0, -1.0)
var _wc_last_sky_hor: Color = Color(-1.0, -1.0, -1.0)
var _wc_last_fog_col: Color = Color(-1.0, -1.0, -1.0)
var _wc_last_sun_col: Color = Color(-1.0, -1.0, -1.0)
var _wc_last_sun_rot: Vector3 = Vector3.INF
var _wc_last_sun_energy: float = -1.0
var _wc_last_fog_density: float = -1.0
var _wc_last_ambient: float = -1.0
var _wc_last_fog_off: int = -1
var _wc_light_candidates: Array = []
var _prompt_had_dynamic: bool = true
var _last_prompt_vp_size: Vector2i = Vector2i.ZERO

var _cam_rig: CameraRig = CameraRig.new()
var _cam_snapped: bool = false
var _cam_focus: Vector3 = Vector3.ZERO
var _cam_yaw: float = 0.0
var _cam_yaw_cur: float = 0.0
var _cam_pitch: float = deg_to_rad(34.5)
var _cam_pitch_cur: float = deg_to_rad(34.5)
var _cam_dist: float = 15.2
var _cam_dist_cur: float = 15.2
var disable_fog_override: bool = false
var aerial_camera_override: Dictionary = {}
var _mouse_dragging: bool = false
var _drag_button: int = 0
var _drag_total_px: float = 0.0
var _capture_grace_frames: int = 0
var _saved_arrow_events: Dictionary = {}
var _arrows_captured: bool = false
var _last_blur_strength: float = -1.0
var _last_focus_band: float = -1.0
var _last_synced_vis: int = -1
var _last_aa_mode: String = ""
var _last_cel_mode: String = ""
var _pill_text_w: float = -1.0
var _last_pill_txt: String = ""
var _saved_diorama_dist: float = 15.2
var _saved_diorama_pitch: float = deg_to_rad(34.5)
var _shoulder_manual_active: bool = false
var _last_shoulder_mode_flag: bool = false


class _PromptOverlay extends Node2D:
	var stage = null

	func _draw() -> void:
		if stage == null or not stage.is_stage_visible():
			return
		stage.draw_projected_prompts(self)


func configure_as_world_chunk(host: Node, rid: String, w_offset: Vector2, p_px_per_m: float, p_origin_2d: Vector2, chunk_pos_3d: Vector3, chunk_scale: float = 1.0) -> void:
	world_host = host
	is_world_chunk = true
	chunk_region_id = rid
	chunk_world_offset = w_offset
	chunk_px_per_m = p_px_per_m
	chunk_origin_2d = p_origin_2d
	_chunk_pos_3d = chunk_pos_3d
	_chunk_scale = chunk_scale


func setup(region_ref, assets_ref) -> void:
	region = region_ref
	assets = assets_ref
	_cb_to_3d = Callable(self, "_to_3d")
	_cb_ground_y_at = Callable(self, "_ground_y_at")
	_cb_ground_y_at_3d = Callable(self, "_ground_y_at_3d")
	_cam_yaw = deg_to_rad(default_yaw_deg)
	_cam_yaw_cur = _cam_yaw
	_cam_pitch = deg_to_rad(default_pitch_deg)
	_cam_pitch_cur = _cam_pitch
	_cam_dist = default_dist
	_cam_dist_cur = _cam_dist
	_saved_diorama_dist = default_dist
	_saved_diorama_pitch = _cam_pitch
	_shoulder_manual_active = false
	over_shoulder_active = false
	_last_shoulder_mode_flag = false
	if DisplayServer.get_name() == "headless":
		return

	if is_world_chunk:
		chunk_root_3d = Node3D.new()
		chunk_root_3d.name = "Chunk_%s" % chunk_region_id
		chunk_root_3d.position = _chunk_pos_3d
		chunk_root_3d.scale = Vector3.ONE * _chunk_scale
		chunk_root_3d.set_meta("open_world_chunk", true)
		chunk_root_3d.set_meta("chunk_region_id", chunk_region_id)
		if world_host != null and world_host.get("chunks_root") != null:
			(world_host.get("chunks_root") as Node3D).add_child(chunk_root_3d)
		world_3d = chunk_root_3d
		cam_3d = world_host.get("cam_3d") as Camera3D if world_host != null else null
		_handles = _on_build_diorama()
		# Remove any per-region WorldEnvironment/DirectionalLight3D created by legacy builders
		var ep = _handles.get("env_pack")
		if ep is Dictionary:
			var env_n = (ep as Dictionary).get("env_node")
			if env_n is Node and is_instance_valid(env_n):
				(env_n as Node).queue_free()
			var sun_n = (ep as Dictionary).get("sun")
			if sun_n is Node and is_instance_valid(sun_n):
				(sun_n as Node).queue_free()
			_handles.erase("env_pack")
		rebuild_camera_occluders()
		var bake_chunk_sz: float = 82.0 if (chunk_region_id == "ghent_city" or chunk_root_3d.name == "GhentCityDiorama3D") else 44.0
		MeshBatcher.bake_static_diorama_meshes(chunk_root_3d, _handles, bake_chunk_sz)
		if _cam_rig != null:
			_cam_rig.mark_queued_free_as_static_baked()
		TerrainSplat.apply_chunk_transform(chunk_root_3d, chunk_root_3d.position, _chunk_scale)
		_last_splat_chunk_pos = chunk_root_3d.position
		_on_create_dynamic_actors()
		_collect_chunk_particles()
		_collect_chunk_shadow_casters()
		_cached_lanterns_pos = Vector3.INF
		_cached_lanterns_src_len = -1
		var cel_idx := _cel_mode_index(GameState.hd2d_cel_mode)
		if cel_idx > 0:
			_apply_cel_3d_materials(cel_idx)
		return

	canvas_layer = CanvasLayer.new()
	canvas_layer.name = "HD2DLayer"
	canvas_layer.layer = 1
	canvas_layer.visible = false
	add_child(canvas_layer)

	viewport_container = SubViewportContainer.new()
	viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tilt_mat = ShaderMaterial.new()
	tilt_mat.shader = load("res://assets/shaders/hd2d_tilt_shift.gdshader")
	viewport_container.material = tilt_mat
	canvas_layer.add_child(viewport_container)

	subviewport = SubViewport.new()
	subviewport.own_world_3d = true
	subviewport.size = Vector2i(1280, 720)
	subviewport.msaa_3d = Viewport.MSAA_2X
	subviewport.positional_shadow_atlas_size = 0
	subviewport.handle_input_locally = false
	subviewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport_container.add_child(subviewport)

	world_3d = Node3D.new()
	world_3d.name = "DioramaWorld3D"
	subviewport.add_child(world_3d)

	cam_3d = Camera3D.new()
	cam_3d.fov = default_fov_deg
	cam_3d.near = 0.15
	cam_3d.far = 280.0
	cam_3d.current = true
	world_3d.add_child(cam_3d)

	_handles = _on_build_diorama()
	rebuild_camera_occluders()
	var bake_chunk_sz_s: float = 82.0 if world_3d.name == "GhentCityDiorama3D" else 44.0
	MeshBatcher.bake_static_diorama_meshes(world_3d, _handles, bake_chunk_sz_s)
	_cam_rig.mark_queued_free_as_static_baked()
	_cam_rig.reset_state(default_dist)
	_init_light_pool()
	_create_boy_3d_actors()
	_on_create_dynamic_actors()
	_sync_render_settings(true)
	if not GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.connect(_on_settings_changed)

	prompt_overlay = _PromptOverlay.new()
	prompt_overlay.stage = self
	canvas_layer.add_child(prompt_overlay)
	_last_synced_vis = -1
	_sync_visibility()


func teardown() -> void:
	var old_root := chunk_root_3d
	if is_world_chunk and world_host != null and is_instance_valid(world_host) and world_host.has_method("on_chunk_torn_down"):
		world_host.call("on_chunk_torn_down", chunk_region_id, old_root)
	_chunk_particles.clear()
	_chunk_shadow_casters.clear()
	_cached_global_lanterns.clear()
	_cached_lanterns_pos = Vector3.INF
	_cached_lanterns_src_len = -1
	_cutaway_walls.clear()
	_cutaway_entries.clear()
	_fg_occluded_nodes.clear()
	if chunk_root_3d != null and is_instance_valid(chunk_root_3d):
		chunk_root_3d.queue_free()
	chunk_root_3d = null
	if is_world_chunk:
		world_3d = null


func _collect_chunk_particles() -> void:
	_chunk_particles.clear()
	_chunk_particles_enabled = true
	if chunk_root_3d == null or not is_instance_valid(chunk_root_3d):
		return
	var stack: Array[Node] = [chunk_root_3d]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or cur.is_queued_for_deletion():
			continue
		if cur is GPUParticles3D:
			_chunk_particles.append(cur as GPUParticles3D)
		for ch in cur.get_children():
			stack.append(ch)


func set_chunk_particles_enabled(enabled: bool) -> void:
	if _chunk_particles_enabled == enabled:
		return
	_chunk_particles_enabled = enabled
	for gp_v in _chunk_particles:
		if is_instance_valid(gp_v):
			var gp := gp_v as GPUParticles3D
			gp.emitting = enabled
			gp.visible = enabled


func _collect_chunk_shadow_casters() -> void:
	_chunk_shadow_casters.clear()
	_chunk_shadows_enabled = true
	if chunk_root_3d == null or not is_instance_valid(chunk_root_3d):
		return
	var stack: Array[Node] = [chunk_root_3d]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or cur.is_queued_for_deletion():
			continue
		if cur is GeometryInstance3D:
			var gi := cur as GeometryInstance3D
			if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_chunk_shadow_casters.append({"gi": gi, "orig": int(gi.cast_shadow)})
		for ch in cur.get_children():
			stack.append(ch)


func set_chunk_shadows_enabled(enabled: bool) -> void:
	if _chunk_shadows_enabled == enabled:
		return
	_chunk_shadows_enabled = enabled
	for entry: Dictionary in _chunk_shadow_casters:
		var gi_v = entry["gi"]
		if is_instance_valid(gi_v):
			(gi_v as GeometryInstance3D).cast_shadow = int(entry["orig"]) if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func get_chunk_ground_y(local_p2d: Vector2) -> float:
	return _ground_y_at(local_p2d) * _chunk_scale


func get_cutscene_camera_override() -> Dictionary:
	return {"active": false}


func is_player_hidden_for_cutscene() -> bool:
	return region != null and region.player != null and bool(region.player.get("cutscene_hidden"))


func get_chunk_lantern_specs_global() -> Array[Dictionary]:
	if chunk_root_3d == null or not is_instance_valid(chunk_root_3d):
		_cached_global_lanterns.clear()
		return _cached_global_lanterns
	var lspecs = _handles.get("lantern_specs", [])
	if not (lspecs is Array):
		_cached_global_lanterns.clear()
		return _cached_global_lanterns
	var src_arr: Array = lspecs as Array
	var cur_pos: Vector3 = chunk_root_3d.position
	if _cached_lanterns_src_len == src_arr.size() and _cached_lanterns_pos.is_equal_approx(cur_pos):
		return _cached_global_lanterns
	_cached_global_lanterns.clear()
	_cached_lanterns_pos = cur_pos
	_cached_lanterns_src_len = src_arr.size()
	var xf: Transform3D = chunk_root_3d.global_transform if chunk_root_3d.is_inside_tree() else chunk_root_3d.transform
	for spec_v in src_arr:
		if not (spec_v is Dictionary):
			continue
		var d: Dictionary = (spec_v as Dictionary).duplicate()
		var local_p: Vector3 = Vector3(d.get("pos", Vector3.ZERO))
		d["pos"] = xf * local_p
		d["base_energy"] = float(d.get("energy", 2.0))
		_cached_global_lanterns.append(d)
	return _cached_global_lanterns


func _exit_tree() -> void:
	if GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.disconnect(_on_settings_changed)
	_set_arrow_keys_captured(false)
	if is_world_chunk:
		teardown()
	elif subviewport != null and is_instance_valid(subviewport):
		subviewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		subviewport.size = Vector2i(2, 2)


func _on_build_diorama() -> Dictionary:
	return {}


func _on_create_dynamic_actors() -> void:
	pass


func _on_sync_stage(_delta: float, _t_now: float) -> void:
	pass


func _should_hide_stage() -> bool:
	return false


func _ground_y_at(_p2d: Vector2) -> float:
	return 0.0


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return Vector3(p2d.x / px_per_m, y, p2d.y / px_per_m)


func _from_3d_xz(pos3: Vector3) -> Vector2:
	var origin3 := _to_3d(Vector2.ZERO, 0.0)
	return Vector2((pos3.x - origin3.x) * px_per_m, (pos3.z - origin3.z) * px_per_m)


func _ground_y_at_3d(pos3: Vector3) -> float:
	return _ground_y_at(_from_3d_xz(pos3))


func rebuild_camera_occluders() -> void:
	if _cam_rig != null and world_3d != null:
		_cam_rig.rebuild_occluders(world_3d)


func sample_building_roof_y(p2d: Vector2, radius_m: float = 0.85) -> float:
	if _cam_rig == null:
		return -999.0
	var p3: Vector3 = _to_3d(p2d, 0.0)
	if is_world_chunk and chunk_root_3d != null and is_instance_valid(chunk_root_3d):
		var loc3 := chunk_root_3d.transform.affine_inverse() * p3
		var loc_top: float = _cam_rig.sample_obstacle_top_y(Vector2(loc3.x, loc3.z), radius_m / maxf(0.01, _chunk_scale))
		if loc_top <= -900.0:
			return -999.0
		return chunk_root_3d.position.y + loc_top * _chunk_scale
	return _cam_rig.sample_obstacle_top_y(Vector2(p3.x, p3.z), radius_m)


func _get_boy_carry_fallback_tex() -> String:
	return "prop_dragon_egg_held.png"


func _compute_camera_focus() -> Dictionary:
	var ppos: Vector2 = region.player.position if (region != null and region.player != null) else Vector2.ZERO
	var focus2: Vector2 = ppos
	var focus_y: float = _ground_y_at(ppos) + 0.85
	var dist_mult := 1.0
	var is_dlg: bool = region != null and region.ui != null and region.ui.dialogue_active and not region.ui.cutscene_active
	var comp = region.director.companion if (region != null and region.director != null) else null
	if comp != null and comp.has_method("is_mounted") and comp.is_mounted():
		var fh = comp.get("flight_helper")
		var alt_m: float = float(comp.get_altitude_px()) / px_per_m
		var p_blend: float = float(fh.get("perch_blend")) if fh != null else 0.0
		focus_y = _ground_y_at(ppos) + alt_m + 0.95 + p_blend * 0.65
		var base_mult: float = 1.22 if GameState.active_companion_stage == 3 else 1.34
		dist_mult = base_mult + clampf(alt_m * 0.028, 0.0, 0.42) + p_blend * 0.45
		return {"pos2": focus2, "focus_y": focus_y, "is_dlg": false, "dist_mult": dist_mult}
	if is_dlg and region.last_interacted_pos is Vector2:
		var ipos: Vector2 = region.last_interacted_pos
		if ipos.is_finite() and ipos.distance_to(ppos) <= 190.0:
			focus2 = ppos.lerp(ipos, 0.45)
	elif not is_dlg and comp != null and comp.is_companion_enabled() and GameState.active_perspective != "anna":
		if comp._cmd_phase != "":
			var cpos: Vector2 = comp.global_position
			var c_tgt: Vector2 = comp._cmd_target_pos
			var cmd_mid: Vector2 = cpos.lerp(c_tgt, 0.55)
			focus2 = ppos.lerp(cmd_mid, 0.42)
			dist_mult = 0.94
		elif comp._eat_active:
			var epos: Vector2 = comp.global_position
			focus2 = ppos.lerp(epos, 0.38)
			dist_mult = 0.88
	return {"pos2": focus2, "focus_y": focus_y, "is_dlg": is_dlg, "dist_mult": dist_mult}


func _on_draw_extra_prompts(_canvas: Node2D, _font: Font, _blocked: bool) -> void:
	pass


func _init_light_pool() -> void:
	_pooled_lights = HD2DLib.create_light_pool(world_3d, MAX_POOLED_LIGHTS)


func hide_pooled_lights() -> void:
	for lgt: OmniLight3D in _pooled_lights:
		if lgt != null:
			lgt.visible = false


func sync_pooled_lights(candidates: Array, focus_pos3: Vector3, t_now: float, max_dist: float = 28.0, max_active: int = -1) -> void:
	HD2DLib.sync_light_pool(_pooled_lights, candidates, focus_pos3, cam_3d, t_now, max_dist, max_active)


func make_vision_cone_instance() -> Dictionary:
	var cone_mesh := ArrayMesh.new()
	var cone_mi := MeshInstance3D.new()
	cone_mi.mesh = cone_mesh
	cone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone_mi.visible = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = Color.WHITE
	mat.render_priority = 4
	cone_mi.material_override = mat
	if world_3d != null:
		world_3d.add_child(cone_mi)
	return {"mi": cone_mi, "mesh": cone_mesh}


func build_vision_cone_mesh(
	cone_mesh: ArrayMesh,
	origin2: Vector2,
	facing: Vector2,
	max_dist: float,
	half_fov: float,
	blockers: Array[Rect2],
	col: Color,
	y_height: float = 0.085,
	segs: int = 18
) -> void:
	if cone_mesh == null or region == null:
		return
	cone_mesh.clear_surfaces()
	var dir_n := facing.normalized() if facing.length_squared() > 0.001 else Vector2.DOWN
	var base_ang := dir_n.angle()
	var edge_col := Color(col.r, col.g, col.b, col.a * 0.45)
	var origin3 := _to_3d(origin2, y_height)
	var cone_box := Rect2(origin2 - Vector2(max_dist, max_dist), Vector2(max_dist * 2.0, max_dist * 2.0))
	var local_blockers: Array[Rect2] = []
	for r: Rect2 in blockers:
		if cone_box.intersects(r):
			local_blockers.append(r)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var prev3 := origin3
	for k in range(segs + 1):
		var a := base_ang - half_fov + (half_fov * 2.0) * (float(k) / float(segs))
		var rdir := Vector2.from_angle(a)
		var hit2: Vector2 = region.cast_vision_ray(origin2, rdir, max_dist, local_blockers)
		var cur3 := _to_3d(hit2, y_height)
		if k > 0:
			verts.append(origin3)
			verts.append(prev3)
			verts.append(cur3)
			cols.append(col)
			cols.append(edge_col)
			cols.append(edge_col)
		prev3 = cur3
	if verts.size() >= 3:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		cone_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _create_boy_3d_actors() -> void:
	var init_tex_name := "boy17_down_0.png" if GameState.boy_age >= 17 else "boy_down_0.png"
	_boy_spr = HD2DLib.make_sprite3d(assets.get_tex(init_tex_name, "boy_down_0.png"), init_tex_name, boy_base_pixel_size, true, 0.0, true, true, 0.36, 0.24)
	_boy_contact_shadow = _boy_spr.get_node_or_null("ContactShadow") as Node3D
	world_3d.add_child(_boy_spr)

	var carry_fb := _get_boy_carry_fallback_tex()
	_boy_carry_spr = HD2DLib.make_sprite3d(assets.get_tex(carry_fb), carry_fb, 0.048, false)
	_boy_carry_spr.visible = false
	world_3d.add_child(_boy_carry_spr)

	_boy_sling_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_hatchling_sling_down.png", carry_fb), "prop_hatchling_sling_down.png", 0.048, false)
	_boy_sling_spr.visible = false
	world_3d.add_child(_boy_sling_spr)

	_boy_held_spr = HD2DLib.make_sprite3d(assets.get_tex(carry_fb), carry_fb, 0.044, false, 0.25)
	_boy_held_spr.visible = false
	world_3d.add_child(_boy_held_spr)

	_combat_fx_rig = CombatRopeFX.build_slash_and_dodge_rig(world_3d)
	_rope_fx_rig = CombatRopeFX.build_rope_rig(world_3d)
	_sandbox_fx_rig = CombatRopeFX.build_sandbox_rig(world_3d)
	_rage_fx_rig = RageHD2DRenderer.build_rig(world_3d, assets)

	_dragon_rig = DragonRig.build_rig(world_3d, assets)
	_comp_spr = _dragon_rig["spr"]
	_living_atmos_rig = LivingAtmos.create_rig(world_3d, assets)
	_weather_arch_rig = WeatherArch.create_rig(world_3d)


func is_hd2d_active() -> bool:
	if _force_mode > 0:
		return true
	if _force_mode < 0:
		return false
	return GameState.hd2d_mode_enabled


func is_stage_visible() -> bool:
	if is_world_chunk:
		if world_host == null or chunk_root_3d == null or not is_instance_valid(chunk_root_3d):
			return false
		return bool(world_host.call("is_stage_visible")) and chunk_root_3d.visible
	if not _region_active or not is_hd2d_active() or canvas_layer == null:
		return false
	if _should_hide_stage():
		return false
	return true


func on_region_enter(opts: Dictionary = {}) -> void:
	_region_active = true
	if is_world_chunk:
		_collect_cutaway_walls()
		return
	if bool(opts.get("force_2d", false)):
		_force_mode = -1
	elif bool(opts.get("force_hd2d", false)):
		_force_mode = 1
	else:
		_force_mode = 0
	_mouse_dragging = false
	_collect_cutaway_walls()
	set_wide_vista(bool(opts.get("wide_vista", false)))
	_last_synced_vis = -1
	_sync_render_settings(false)
	_sync_visibility()
	step(0.0, Time.get_ticks_msec() * 0.001)
	snap_camera()


func _on_settings_changed() -> void:
	_sync_render_settings(false)


func _cel_mode_index(mode_id: String) -> int:
	match mode_id:
		"storybook": return 1
		"woodcut": return 2
		"ghibli_warm": return 3
		_: return 0


func _is_cel_eligible_mat(smat: StandardMaterial3D) -> bool:
	if smat == null:
		return false
	if smat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return false
	if smat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	if smat.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return false
	if smat.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return false
	return true


func _get_or_make_cel_mat(smat: StandardMaterial3D, cel_idx: int) -> ShaderMaterial:
	var key := "%d|%d" % [smat.get_instance_id(), cel_idx]
	if _cel_mat_cache.has(key):
		return _cel_mat_cache[key]
	var cm := ShaderMaterial.new()
	cm.shader = CEL_SURFACE_SHADER
	cm.set_shader_parameter("cel_mode", cel_idx)
	cm.set_shader_parameter("has_albedo_tex", smat.albedo_texture != null)
	if smat.albedo_texture != null:
		cm.set_shader_parameter("albedo_tex", smat.albedo_texture)
	cm.set_shader_parameter("albedo_tint", smat.albedo_color)
	cm.set_shader_parameter("use_vertex_color", smat.vertex_color_use_as_albedo)
	cm.set_shader_parameter("vertex_color_is_srgb", smat.vertex_color_is_srgb)
	cm.set_shader_parameter("use_triplanar", smat.uv1_triplanar)
	cm.set_shader_parameter("uv1_scale", smat.uv1_scale)
	cm.set_shader_parameter("roughness_val", smat.roughness)
	cm.set_shader_parameter("metallic_val", smat.metallic)
	if smat.emission_enabled:
		cm.set_shader_parameter("emission_color", Vector3(smat.emission.r, smat.emission.g, smat.emission.b))
		cm.set_shader_parameter("emission_energy", smat.emission_energy_multiplier)
	else:
		cm.set_shader_parameter("emission_energy", 0.0)
	_cel_mat_cache[key] = cm
	return cm


func _apply_cel_3d_materials(cel_idx: int) -> void:
	if world_3d == null:
		return
	var queue: Array[Node] = [world_3d]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		if n == null or n.is_queued_for_deletion():
			continue
		for ch in n.get_children():
			queue.append(ch)
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if not mmi.has_meta("_hd2d_cel_captured"):
				mmi.set_meta("_hd2d_orig_override", mmi.material_override)
				mmi.set_meta("_hd2d_cel_captured", true)
			var orig_m = mmi.get_meta("_hd2d_orig_override", null)
			if cel_idx <= 0:
				mmi.material_override = orig_m
			elif orig_m is StandardMaterial3D and _is_cel_eligible_mat(orig_m as StandardMaterial3D):
				mmi.material_override = _get_or_make_cel_mat(orig_m as StandardMaterial3D, cel_idx)
			continue
		if not (n is MeshInstance3D) or (n is Sprite3D) or n.name == "ContactShadow":
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var surf_count := mi.mesh.get_surface_count()
		if surf_count <= 0:
			continue
		if not mi.has_meta("_hd2d_cel_captured"):
			mi.set_meta("_hd2d_had_override", mi.material_override != null)
			mi.set_meta("_hd2d_orig_override", mi.material_override)
			var surf_origs: Array = []
			for s in range(surf_count):
				surf_origs.append(mi.get_surface_override_material(s))
			mi.set_meta("_hd2d_orig_surfs", surf_origs)
			mi.set_meta("_hd2d_cel_captured", true)

		var had_ovr := bool(mi.get_meta("_hd2d_had_override", false))
		var orig_ovr: Variant = mi.get_meta("_hd2d_orig_override", null)
		var orig_surfs: Array = mi.get_meta("_hd2d_orig_surfs", [])
		if cel_idx <= 0:
			mi.material_override = orig_ovr if had_ovr else null
			for s in range(mini(surf_count, orig_surfs.size())):
				mi.set_surface_override_material(s, orig_surfs[s])
		elif had_ovr:
			if orig_ovr is StandardMaterial3D and _is_cel_eligible_mat(orig_ovr as StandardMaterial3D):
				mi.material_override = _get_or_make_cel_mat(orig_ovr as StandardMaterial3D, cel_idx)
		else:
			for s in range(surf_count):
				var base_mat: Material = orig_surfs[s] if s < orig_surfs.size() and orig_surfs[s] != null else mi.mesh.surface_get_material(s)
				if base_mat is StandardMaterial3D and _is_cel_eligible_mat(base_mat as StandardMaterial3D):
					mi.set_surface_override_material(s, _get_or_make_cel_mat(base_mat as StandardMaterial3D, cel_idx))


func _sync_render_settings(force: bool = false) -> void:
	if subviewport == null or tilt_mat == null:
		return
	var aa_m: String = GameState.hd2d_aa_mode
	if force or aa_m != _last_aa_mode:
		_last_aa_mode = aa_m
		var aa_str := 0.85
		match aa_m:
			"off":
				subviewport.msaa_3d = Viewport.MSAA_DISABLED
				subviewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				aa_str = 0.0
			"msaa2x":
				subviewport.msaa_3d = Viewport.MSAA_2X
				subviewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				aa_str = 0.35
			"msaa4x":
				subviewport.msaa_3d = Viewport.MSAA_4X
				subviewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				aa_str = 0.45
			_:
				subviewport.msaa_3d = Viewport.MSAA_4X
				subviewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
				aa_str = 0.85
		tilt_mat.set_shader_parameter("aa_strength", aa_str)

	var cel_m: String = GameState.hd2d_cel_mode
	if force or cel_m != _last_cel_mode:
		_last_cel_mode = cel_m
		var cel_idx := _cel_mode_index(cel_m)
		tilt_mat.set_shader_parameter("cel_mode", cel_idx)
		_apply_cel_3d_materials(cel_idx)
		_last_pill_txt = ""
		_pill_text_w = -1.0


func on_region_exit() -> void:
	_region_active = false
	if is_world_chunk:
		return
	if _cam_rig != null:
		_cam_rig.clear_interior_room_bounds()
	_force_mode = 0
	_mouse_dragging = false
	_last_synced_vis = -1
	_sync_visibility()
	_sync_mouse_capture()


func set_hd2d_enabled(enabled: bool, persist: bool = false) -> void:
	_mouse_dragging = false
	if persist:
		_force_mode = 0
		GameState.hd2d_mode_enabled = enabled
		GameState.apply_and_save_settings()
	else:
		_force_mode = 1 if enabled else -1
	_sync_visibility()
	if is_stage_visible():
		step(0.0, Time.get_ticks_msec() * 0.001)


func clear_hd2d_override() -> void:
	_force_mode = 0
	_sync_visibility()


func set_wide_vista(wide: bool) -> void:
	wide_vista = wide
	_shoulder_manual_active = false
	_cam_yaw = deg_to_rad(default_yaw_deg)
	_cam_pitch = deg_to_rad(vista_pitch_deg if wide else default_pitch_deg)
	_cam_dist = minf(vista_dist, _get_effective_max_dist()) if wide else minf(default_dist, _get_effective_max_dist())
	_saved_diorama_dist = _cam_dist
	_saved_diorama_pitch = _cam_pitch
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	_cam_snapped = false


func set_orbit(yaw_deg: float, pitch_deg: float, dist: float) -> void:
	_cam_yaw = deg_to_rad(yaw_deg)
	_cam_pitch = clampf(deg_to_rad(pitch_deg), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_cam_dist = clampf(dist, _get_effective_min_dist(), _get_effective_max_dist())
	wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
	_shoulder_manual_active = _cam_dist <= CameraRig.SHOULDER_ENTER_DIST and deg_to_rad(pitch_deg) < deg_to_rad(25.0)
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	snap_camera()


func set_interior_room_bounds(room_xz: Rect2) -> void:
	if _cam_rig == null:
		return
	var changed: bool = _cam_rig.set_interior_room_bounds(room_xz)
	var eff_max: float = _get_effective_max_dist()
	if _cam_dist > eff_max:
		_cam_dist = eff_max
		_cam_dist_cur = minf(_cam_dist_cur, eff_max)
	if changed:
		_cam_snapped = false
		var ppos3 := _to_3d(region.player.position) if (region != null and region.player != null) else Vector3.ZERO
		_cam_rig.reset_state(_cam_dist, ppos3)
		_update_camera(1.0)


func clear_interior_room_bounds() -> void:
	if _cam_rig != null:
		_cam_rig.clear_interior_room_bounds()


func toggle_over_shoulder() -> void:
	var in_shoulder: bool = _shoulder_manual_active or _cam_dist < CameraRig.SHOULDER_ENTER_DIST
	if not in_shoulder:
		_saved_diorama_dist = maxf(_cam_dist, CameraRig.SHOULDER_ENTER_DIST + 1.0)
		_saved_diorama_pitch = maxf(_cam_pitch, deg_to_rad(26.0))
		wide_vista = false
		_shoulder_manual_active = true
		_cam_dist = clampf(CameraRig.SHOULDER_DEFAULT_DIST, _get_effective_min_dist(), _get_effective_max_dist())
		_cam_pitch = clampf(deg_to_rad(CameraRig.SHOULDER_DEFAULT_PITCH_DEG), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	else:
		_shoulder_manual_active = false
		_cam_dist = clampf(_saved_diorama_dist, CameraRig.SHOULDER_ENTER_DIST + 1.0, _get_effective_max_dist())
		_cam_pitch = clampf(_saved_diorama_pitch, deg_to_rad(24.0), deg_to_rad(max_pitch_deg))
		wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	if prompt_overlay != null:
		prompt_overlay.queue_redraw()


func _get_effective_min_dist() -> float:
	return minf(min_dist, CameraRig.SHOULDER_MIN_DIST)


func _get_effective_max_dist() -> float:
	if _cam_rig != null and _cam_rig.has_interior_room_bounds():
		return _cam_rig.get_room_max_dist(max_dist)
	return max_dist


func _sync_visibility() -> void:
	var vis := is_stage_visible()
	var vis_i := 1 if vis else 0
	if _last_synced_vis == vis_i:
		return
	_last_synced_vis = vis_i
	if canvas_layer != null:
		canvas_layer.visible = vis
	if subviewport != null:
		subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if vis else SubViewport.UPDATE_DISABLED
	if region != null and region.has_method("sync_2d_canvas_for_hd2d"):
		region.sync_2d_canvas_for_hd2d(vis)
	_set_arrow_keys_captured(vis)
	_sync_mouse_capture()
	if not vis and region != null and region.player != null:
		if region.player.has_method("set_camera_yaw"):
			region.player.set_camera_yaw(0.0)
		else:
			region.player.set("camera_yaw_rad", 0.0)


func _set_arrow_keys_captured(capture: bool) -> void:
	if capture:
		if _arrows_captured or DisplayServer.get_name() == "headless":
			return
		_saved_arrow_events.clear()
		for action_name: String in ["move_up", "move_down", "move_left", "move_right"]:
			if not InputMap.has_action(action_name):
				continue
			var saved: Array[InputEvent] = []
			for ev: InputEvent in InputMap.action_get_events(action_name):
				if ev is InputEventKey:
					var kev := ev as InputEventKey
					var kc := kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode
					if kc in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
						saved.append(ev)
			for ev in saved:
				InputMap.action_erase_event(action_name, ev)
			if not saved.is_empty():
				_saved_arrow_events[action_name] = saved
		_arrows_captured = true
	else:
		if not _arrows_captured:
			return
		for action_name: String in _saved_arrow_events.keys():
			if not InputMap.has_action(action_name):
				continue
			var existing := InputMap.action_get_events(action_name)
			for ev: InputEvent in _saved_arrow_events[action_name]:
				if not existing.has(ev):
					InputMap.action_add_event(action_name, ev)
		_saved_arrow_events.clear()
		_arrows_captured = false


func _ensure_setup_valid() -> bool:
	return canvas_layer != null and cam_3d != null


func snap_camera() -> void:
	_cam_yaw_cur = _cam_yaw
	_cam_pitch_cur = _cam_pitch
	_cam_dist_cur = _cam_dist
	if _cam_rig != null:
		var ppos3 := _to_3d(region.player.position) if (region != null and region.player != null) else Vector3.ZERO
		var ovr_blk := _cam_rig.has_interior_room_bounds() or bool(aerial_camera_override.get("active", false))
		_cam_rig.reset_state(_cam_dist, ppos3)
		if not ovr_blk:
			over_shoulder_active = _cam_rig.get_shoulder_blend() >= 0.45
	_cam_snapped = false
	_update_camera(1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _wants_mouse_look_capture() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if not _region_active or not is_stage_visible() or region == null:
		return false
	if region.ui != null and region.ui.is_blocking_gameplay():
		return false
	var main_node = region.director
	if main_node != null:
		var sr = main_node.get("_smoke_runner")
		if sr != null and bool(sr.get("active")):
			return false
		var va = main_node.get("_visual_audit")
		if va != null and bool(va.get("active")):
			return false
	if not DisplayServer.window_is_focused():
		return false
	if Input.is_key_pressed(KEY_ALT):
		return false
	return true


func _sync_mouse_capture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _wants_mouse_look_capture():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_capture_grace_frames = 2
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (is_inside_tree() or not _region_active):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func handle_input(event: InputEvent) -> bool:
	if is_world_chunk:
		return false
	if not _ensure_setup_valid() or not _region_active:
		_sync_mouse_capture()
		return false
	if region != null and region.ui != null and region.ui.is_blocking_gameplay():
		_mouse_dragging = false
		_sync_mouse_capture()
		return false
	if _should_hide_stage():
		_mouse_dragging = false
		_sync_mouse_capture()
		return false

	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_H:
			set_hd2d_enabled(not is_hd2d_active(), true)
			SoundManager.play_ui_click()
			if prompt_overlay != null:
				prompt_overlay.queue_redraw()
			return true
		if kev.keycode == KEY_O and is_hd2d_active():
			set_wide_vista(not wide_vista)
			SoundManager.play_ui_click()
			if prompt_overlay != null:
				prompt_overlay.queue_redraw()
			return true
		if kev.keycode == KEY_P and is_hd2d_active():
			toggle_over_shoulder()
			SoundManager.play_ui_click()
			return true
		if kev.keycode == KEY_G and is_hd2d_active():
			var order: Array[String] = SettingsConfigScript.HD2D_CEL_ORDER
			var idx := order.find(GameState.hd2d_cel_mode)
			GameState.hd2d_cel_mode = order[(idx + 1) % order.size()]
			GameState.apply_and_save_settings()
			_sync_render_settings(true)
			SoundManager.play_ui_click()
			if prompt_overlay != null:
				prompt_overlay.queue_redraw()
			return true

	if not is_stage_visible():
		_sync_mouse_capture()
		return false

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			var eff_min := _get_effective_min_dist()
			var eff_max := _get_effective_max_dist()
			var prev_dist := _cam_dist
			var zoom_step := 0.85 if _cam_dist <= CameraRig.SHOULDER_ENTER_DIST + 1.2 else 1.45
			_cam_dist = clampf(_cam_dist - zoom_step, eff_min, eff_max)
			if prev_dist > CameraRig.SHOULDER_ENTER_DIST and _cam_dist <= CameraRig.SHOULDER_ENTER_DIST:
				_saved_diorama_dist = prev_dist
				_saved_diorama_pitch = _cam_pitch
			if _cam_dist < CameraRig.SHOULDER_ENTER_DIST:
				var sb := CameraRig.compute_shoulder_blend(_cam_dist)
				var max_shoulder_pitch := lerpf(_cam_pitch, deg_to_rad(23.0), sb)
				if _cam_pitch > max_shoulder_pitch:
					_cam_pitch = maxf(deg_to_rad(min_pitch_deg), max_shoulder_pitch)
			wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
			over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			var eff_min := _get_effective_min_dist()
			var eff_max := _get_effective_max_dist()
			var prev_dist := _cam_dist
			var zoom_step := 0.90 if _cam_dist < CameraRig.SHOULDER_ENTER_DIST else 1.45
			_cam_dist = clampf(_cam_dist + zoom_step, eff_min, eff_max)
			if prev_dist <= CameraRig.SHOULDER_ENTER_DIST and _cam_dist > CameraRig.SHOULDER_ENTER_DIST:
				_shoulder_manual_active = false
				var want_p := maxf(_cam_pitch, deg_to_rad(default_pitch_deg * 0.92))
				_cam_pitch = clampf(want_p, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
			wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
			over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			wide_vista = false
			_shoulder_manual_active = false
			_cam_yaw = deg_to_rad(default_yaw_deg)
			_cam_pitch = deg_to_rad(default_pitch_deg)
			_cam_dist = minf(default_dist, _get_effective_max_dist())
			_saved_diorama_dist = _cam_dist
			_saved_diorama_pitch = _cam_pitch
			over_shoulder_active = false
			SoundManager.play_ui_click()
			return true

	if event is InputEventMouseMotion:
		if _capture_grace_frames > 0:
			_capture_grace_frames -= 1
			return true
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or (not Input.is_key_pressed(KEY_ALT) and DisplayServer.window_is_focused()):
			var mm := event as InputEventMouseMotion
			var rel := mm.relative
			if rel.length() > 140.0:
				rel = rel.normalized() * 140.0
			_cam_yaw -= rel.x * 0.0042
			_cam_pitch = clampf(_cam_pitch + rel.y * 0.0036, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
			return true

	return false


func step(delta: float, t_now: float) -> void:
	if is_world_chunk:
		if chunk_root_3d == null or not is_instance_valid(chunk_root_3d) or not chunk_root_3d.visible:
			return
		if not _last_splat_chunk_pos.is_equal_approx(chunk_root_3d.position):
			TerrainSplat.apply_chunk_transform(chunk_root_3d, chunk_root_3d.position, _chunk_scale)
			_last_splat_chunk_pos = chunk_root_3d.position
		if world_host != null:
			var wf: Vector3 = world_host.get("_cam_focus")
			_cam_focus = chunk_root_3d.to_local(wf) if chunk_root_3d.is_inside_tree() else (wf - chunk_root_3d.position)
			_cam_yaw_cur = float(world_host.get("_cam_yaw_cur"))
			wide_vista = bool(world_host.get("wide_vista"))
			cam_3d = world_host.get("cam_3d") as Camera3D
		_on_sync_stage(delta, t_now)
		_update_cutaway_walls(delta)
		return
	if not _ensure_setup_valid():
		return
	if not is_inside_tree() or not _region_active:
		return
	_sync_visibility()
	_sync_mouse_capture()
	if not is_stage_visible():
		return

	_sync_render_settings(false)
	_on_sync_stage(delta, t_now)
	_sync_world_clock_environment(t_now)
	_update_camera(delta)
	_sync_dynamic_shadow_distance()
	sync_player_3d()
	sync_companion_3d(t_now)
	var rid_now: String = str(region.director.current_region_id) if (region != null and region.director != null) else ""
	var ep_v = _handles.get("env_pack")
	var ep_dict: Dictionary = ep_v if ep_v is Dictionary else {}
	var boy_p3 := _boy_spr.position if _boy_spr != null else Vector3.INF
	var boy_vis := _boy_spr != null and _boy_spr.visible
	var drg_p3 := _comp_spr.position if _comp_spr != null else Vector3.INF
	var drg_vis := _comp_spr != null and _comp_spr.visible
	LivingAtmos.sync_rig(_living_atmos_rig, delta, t_now, rid_now, _cam_focus, boy_p3, boy_vis, drg_p3, drg_vis, _cb_ground_y_at_3d, assets, ep_dict)
	if LivingAtmos.is_exterior_region(rid_now):
		WeatherArch.sync_rig(_weather_arch_rig, delta, t_now, _cam_focus, get_tree())
		MeshBatcher.sync_weather_shutter_multimeshes(get_tree(), float(_weather_arch_rig.get("shutter_blend", 0.0)))
	CombatRopeFX.sync_sandbox_fx(_sandbox_fx_rig, region, _cb_to_3d, _cb_ground_y_at, px_per_m, t_now)
	RageHD2DRenderer.sync_rig(_rage_fx_rig, self, _cb_to_3d, _cb_ground_y_at, px_per_m, t_now)
	if prompt_overlay != null:
		var blk: bool = region != null and region.ui != null and region.ui.is_blocking_gameplay()
		var want_vis: bool = not blk
		var vis_changed: bool = prompt_overlay.visible != want_vis
		prompt_overlay.visible = want_vis
		if want_vis:
			var has_dyn: bool = _has_dynamic_prompts()
			var vp_sz: Vector2i = subviewport.size if subviewport != null else Vector2i.ZERO
			if vis_changed or has_dyn or _prompt_had_dynamic or vp_sz != _last_prompt_vp_size or _last_pill_txt.is_empty():
				_last_prompt_vp_size = vp_sz
				_prompt_had_dynamic = has_dyn
				prompt_overlay.queue_redraw()


func _sync_dynamic_shadow_distance() -> void:
	var env_pack = _handles.get("env_pack")
	if not (env_pack is Dictionary):
		return
	var sun: DirectionalLight3D = (env_pack as Dictionary).get("sun")
	if sun == null:
		return
	var comp = region.director.companion if (region != null and region.director != null) else null
	var flying: bool = comp != null and comp.has_method("is_mounted") and bool(comp.is_mounted())
	var tgt_dist: float = 85.0 if (flying or wide_vista) else 40.0
	if not is_equal_approx(sun.directional_shadow_max_distance, tgt_dist):
		sun.directional_shadow_max_distance = tgt_dist


func _uses_world_clock_lighting() -> bool:
	if region == null or region.director == null:
		return false
	var rid: String = str(region.director.current_region_id)
	return rid in ["meuse_crossroads", "louvain", "bruges_city", "bruges", "outskirts", "sanctuary", "old_heverlee", "wilds", "ghent_city", "brabant_fens"]


static func _color_diff_exceeds(a: Color, b: Color, eps: float) -> bool:
	return absf(a.r - b.r) >= eps or absf(a.g - b.g) >= eps or absf(a.b - b.b) >= eps


func _has_dynamic_prompts() -> bool:
	if region == null:
		return false
	if not region.nearest_interactable.is_empty():
		return true
	var comp = region.director.companion if region.director != null else null
	if comp != null and comp.has_method("is_mounted") and comp.is_mounted():
		return true
	var oc = region.get("organic_crime")
	if oc != null and oc.agents is Array:
		for ag in oc.agents:
			if ag is Dictionary and float(ag.get("bark_t", 0.0)) > 0.0:
				return true
	return false


func _sync_world_clock_environment(t_now: float) -> void:
	if not _uses_world_clock_lighting():
		return
	var wc = GameState.world_clock
	if wc == null or not bool(wc.enabled):
		return
	if region != null and region.ui != null and str(region.ui.lighting_mode) != "auto":
		return
	var env_pack = _handles.get("env_pack")
	if not (env_pack is Dictionary) or (env_pack as Dictionary).is_empty():
		return
	var prof: Dictionary = wc.get_environment_profile()
	var sky_top: Color = Color(prof["sky_top"])
	var sky_hor: Color = Color(prof["sky_horizon"])
	var fog_col: Color = Color(prof["fog_color"])
	var sun_col: Color = Color(prof["sun_color"])
	var sun_rot: Vector3 = Vector3(prof["sun_rot_deg"])
	var sun_e: float = float(prof["sun_energy"])
	var eff_fog_density: float = 0.0 if disable_fog_override else float(prof["fog_density"])
	var amb_e: float = float(prof["ambient_energy"])
	var fog_off_i: int = 1 if disable_fog_override else 0

	# Deadband env updates so ProceduralSkyMaterial radiance cubemap is not rebaked every single frame
	var env_dirty: bool = (
		_wc_last_fog_off != fog_off_i
		or _color_diff_exceeds(_wc_last_sky_top, sky_top, 0.003)
		or _color_diff_exceeds(_wc_last_sky_hor, sky_hor, 0.003)
		or _color_diff_exceeds(_wc_last_fog_col, fog_col, 0.003)
		or _color_diff_exceeds(_wc_last_sun_col, sun_col, 0.003)
		or absf(_wc_last_sun_energy - sun_e) >= 0.004
		or absf(_wc_last_fog_density - eff_fog_density) >= 0.00015
		or absf(_wc_last_ambient - amb_e) >= 0.004
		or not _wc_last_sun_rot.is_finite()
		or (_wc_last_sun_rot - sun_rot).length_squared() >= 0.0225
	)
	if env_dirty:
		_wc_last_fog_off = fog_off_i
		_wc_last_sky_top = sky_top
		_wc_last_sky_hor = sky_hor
		_wc_last_fog_col = fog_col
		_wc_last_sun_col = sun_col
		_wc_last_sun_rot = sun_rot
		_wc_last_sun_energy = sun_e
		_wc_last_fog_density = eff_fog_density
		_wc_last_ambient = amb_e
		HD2DLib.apply_environment_mood(
			env_pack,
			sky_top,
			sky_hor,
			fog_col,
			sun_e,
			sun_col,
			sun_rot,
			eff_fog_density,
			amb_e
		)
		var env_node_res: Environment = env_pack.get("env")
		if env_node_res != null:
			env_node_res.fog_enabled = not disable_fog_override
			if disable_fog_override:
				env_node_res.fog_density = 0.0
				env_node_res.volumetric_fog_enabled = false

	var lgain: float = float(prof.get("lantern_gain", 0.0))
	var lspecs = _handles.get("lantern_specs")
	if lspecs is Array and not (lspecs as Array).is_empty() and lgain >= 0.35:
		_wc_light_candidates.clear()
		for spec in (lspecs as Array):
			if not (spec is Dictionary):
				continue
			var sdict: Dictionary = spec as Dictionary
			var bulb = sdict.get("bulb")
			if bulb != null and not bulb.visible:
				bulb.visible = true
			if not sdict.has("base_energy"):
				sdict["base_energy"] = float(sdict.get("energy", 2.0))
			sdict["energy"] = float(sdict["base_energy"]) * lgain
			_wc_light_candidates.append(sdict)
		sync_pooled_lights(_wc_light_candidates, _cam_focus, t_now, 46.0, MAX_POOLED_LIGHTS)


func sync_player_3d() -> void:
	if region == null or region.player == null or _boy_spr == null:
		return
	var p: CharacterBody2D = region.player
	var show_p: bool = p.visible and not bool(p.get("cutscene_hidden"))
	_boy_spr.visible = show_p
	var gy: float = _ground_y_at(p.position)
	_boy_spr.position = _to_3d(p.position, gy)
	var is_mounted_dragon: bool = bool(p.get("mounted_on_dragon")) if p.get("mounted_on_dragon") != null else false
	if not is_mounted_dragon:
		_boy_spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _boy_contact_shadow != null and is_instance_valid(_boy_contact_shadow):
		_boy_contact_shadow.visible = show_p and not is_mounted_dragon
	var p_spr: Sprite2D = p.get("sprite")
	if p_spr != null and p_spr.texture != null:
		var fname := HD2DLib.resolve_tex_name(assets, p_spr.texture)
		HD2DLib.apply_sprite3d_frame(_boy_spr, p_spr.texture, fname)
		_boy_spr.flip_h = p_spr.flip_h
		_boy_spr.modulate = p_spr.modulate
		_boy_spr.pixel_size = boy_base_pixel_size * (1.07 if GameState.boy_age >= 17 else 1.0)

	var right_xz := Vector3(cos(_cam_yaw_cur), 0.0, -sin(_cam_yaw_cur))
	var fwd_xz := Vector3(sin(_cam_yaw_cur), 0.0, cos(_cam_yaw_cur))

	var carry_spr: Sprite2D = p.get("carry_prop_sprite")
	if carry_spr != null and carry_spr.visible and carry_spr.texture != null and show_p:
		_boy_carry_spr.visible = true
		var cname := HD2DLib.resolve_tex_name(assets, carry_spr.texture)
		HD2DLib.apply_sprite3d_frame(_boy_carry_spr, carry_spr.texture, cname)
		_boy_carry_spr.flip_h = carry_spr.flip_h
		var off2: Vector2 = carry_spr.position
		var z_off: float = 0.12 if carry_spr.z_index >= 2 else -0.10
		_boy_carry_spr.position = _boy_spr.position + right_xz * (off2.x / px_per_m) + Vector3(0.0, maxf(0.12, -off2.y / px_per_m - 0.08), 0.0) + fwd_xz * z_off
	else:
		_boy_carry_spr.visible = false

	var sling_spr: Sprite2D = p.get("sling_sprite")
	if sling_spr != null and sling_spr.visible and sling_spr.texture != null and show_p:
		_boy_sling_spr.visible = true
		var sname := HD2DLib.resolve_tex_name(assets, sling_spr.texture)
		HD2DLib.apply_sprite3d_frame(_boy_sling_spr, sling_spr.texture, sname)
		_boy_sling_spr.flip_h = sling_spr.flip_h
		var soff2: Vector2 = sling_spr.position
		var sz_off: float = 0.08 if sling_spr.z_index >= 2 else -0.08
		_boy_sling_spr.position = _boy_spr.position + right_xz * (soff2.x / px_per_m) + Vector3(0.0, maxf(0.18, -soff2.y / px_per_m - 0.12), 0.0) + fwd_xz * sz_off
	else:
		_boy_sling_spr.visible = false

	var held_t: float = float(p.get("held_item_timer")) if p.get("held_item_timer") != null else 0.0
	var held_tex = p.get("held_item_tex")
	if show_p and held_t > 0.0 and held_tex is Texture2D:
		_boy_held_spr.visible = true
		var hname := HD2DLib.resolve_tex_name(assets, held_tex)
		HD2DLib.apply_sprite3d_frame(_boy_held_spr, held_tex, hname, 0.35)
		_boy_held_spr.position = _boy_spr.position + Vector3(0.0, 1.85, 0.0)
	else:
		_boy_held_spr.visible = false

	CombatRopeFX.sync_player_combat_fx(_combat_fx_rig, p, _boy_spr, gy, _cb_to_3d, px_per_m, _cam_yaw_cur)
	CombatRopeFX.sync_rope_fx(_rope_fx_rig, p, _boy_spr, gy, _cb_to_3d, _cb_ground_y_at, px_per_m)


func sync_companion_3d(t_now: float) -> void:
	if _dragon_rig.is_empty():
		return
	var comp = region.director.companion if (region != null and region.director != null) else null
	DragonRig.sync_rig(_dragon_rig, region, assets, comp, _boy_spr, _cb_to_3d, _cb_ground_y_at, px_per_m, _cam_yaw_cur, t_now)


func set_fog_disabled(disabled: bool) -> void:
	disable_fog_override = disabled
	var env_pack = _handles.get("env_pack")
	if env_pack is Dictionary:
		var env: Environment = (env_pack as Dictionary).get("env")
		if env != null:
			env.fog_enabled = not disabled
			if disabled:
				env.fog_density = 0.0
				env.volumetric_fog_enabled = false
		var sun: DirectionalLight3D = (env_pack as Dictionary).get("sun")
		if sun != null and bool(aerial_camera_override.get("active", false)):
			sun.directional_shadow_max_distance = 240.0


func set_aerial_camera_override(opts: Dictionary) -> void:
	aerial_camera_override = opts.duplicate()
	if cam_3d != null:
		if bool(aerial_camera_override.get("active", false)):
			cam_3d.far = maxf(280.0, float(aerial_camera_override.get("far", 700.0)))
		else:
			cam_3d.far = 280.0


func _update_camera(delta: float) -> void:
	if cam_3d == null or region == null or region.player == null:
		return
	if bool(aerial_camera_override.get("active", false)):
		var focus2_a: Vector2 = Vector2(aerial_camera_override.get("focus_2d", region.player.position))
		var focus_y_a: float = _ground_y_at(focus2_a) + float(aerial_camera_override.get("focus_offset_y", 0.5))
		_cam_focus = _to_3d(focus2_a, focus_y_a)
		var pitch_rad: float = deg_to_rad(clampf(float(aerial_camera_override.get("pitch_deg", 66.0)), 15.0, 86.0))
		var yaw_rad: float = deg_to_rad(float(aerial_camera_override.get("yaw_deg", 0.0)))
		var dist_m: float = maxf(12.0, float(aerial_camera_override.get("dist", 85.0)))
		var fov_deg: float = clampf(float(aerial_camera_override.get("fov", 42.0)), 20.0, 75.0)
		_cam_yaw = yaw_rad
		_cam_yaw_cur = yaw_rad
		_cam_pitch = pitch_rad
		_cam_pitch_cur = pitch_rad
		_cam_dist = dist_m
		_cam_dist_cur = dist_m
		var horiz_a := cos(pitch_rad) * dist_m
		var vert_a := sin(pitch_rad) * dist_m
		cam_3d.far = maxf(280.0, float(aerial_camera_override.get("far", 700.0)))
		cam_3d.position = _cam_focus + Vector3(sin(yaw_rad) * horiz_a, vert_a, cos(yaw_rad) * horiz_a)
		cam_3d.fov = fov_deg
		cam_3d.look_at(_cam_focus, Vector3.UP)
		_cam_snapped = true
		if tilt_mat != null:
			_last_blur_strength = 0.0
			tilt_mat.set_shader_parameter("blur_strength", 0.0)
		return
	var focus_pack: Dictionary = _compute_camera_focus()
	var focus2: Vector2 = Vector2(focus_pack.get("pos2", region.player.position))
	var focus_y: float = float(focus_pack.get("focus_y", _ground_y_at(focus2) + 0.85))
	var is_dlg: bool = bool(focus_pack.get("is_dlg", false))
	var dist_mult: float = float(focus_pack.get("dist_mult", 1.0))

	var comp_now = region.director.companion if (region != null and region.director != null) else null
	var is_dragon_mounted: bool = comp_now != null and comp_now.has_method("is_mounted") and bool(comp_now.is_mounted())
	var rage_b = region.get("rage_bridge")
	var is_rage_riding: bool = rage_b != null and rage_b.has_method("is_driving") and bool(rage_b.is_driving())
	var rage_spd_px: float = 0.0
	if is_rage_riding and rage_b.has_method("get_driven_vehicle_telemetry"):
		var tel: Dictionary = rage_b.get_driven_vehicle_telemetry()
		rage_spd_px = float(tel.get("speed", 0.0))

	var is_sprinting: bool = false
	var is_combat: bool = false
	if region.player != null:
		var k_t = region.player.get("knife_timer")
		var d_t = region.player.get("dodge_timer")
		is_combat = (k_t != null and float(k_t) > 0.0) or (d_t != null and float(d_t) > 0.0)
		is_sprinting = Input.is_action_pressed("sprint") and not bool(GameState.carrying_crate) and not is_rage_riding and not is_dragon_mounted

	var blocked: bool = region.ui != null and region.ui.is_blocking_gameplay()
	if not blocked and (region.ui == null or not region.ui.cutscene_active) and delta < 0.95:
		var yaw_in := (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)
		var pitch_in := (1.0 if Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0)
		if GameState.invert_cam_x_arrows:
			yaw_in = -yaw_in
		if GameState.invert_cam_y_arrows:
			pitch_in = -pitch_in
		if absf(yaw_in) > 0.01:
			_cam_yaw += yaw_in * delta * 1.85
		if absf(pitch_in) > 0.01:
			_cam_pitch = clampf(_cam_pitch + pitch_in * delta * 1.15, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	var eff_max_dist := _get_effective_max_dist()
	var base_dist := clampf(_cam_dist, _get_effective_min_dist(), eff_max_dist)

	# Dynamic contextual framing: horse/cart gallop pullback + wider FOV, dragon flight, sprint breathing
	var ctx_dist_mult := dist_mult
	var ctx_fov_boost := 0.0
	if is_rage_riding and not is_dragon_mounted:
		var gallop_t := clampf(rage_spd_px / 240.0, 0.0, 1.0)
		ctx_dist_mult *= (1.10 + gallop_t * 0.14)
		ctx_fov_boost += 3.0 + gallop_t * 4.5
	elif is_dragon_mounted:
		var alt_px_d: float = float(comp_now.get_altitude_px()) if comp_now.has_method("get_altitude_px") else 0.0
		ctx_fov_boost += 3.5 + clampf(alt_px_d / 180.0, 0.0, 4.5)
	elif is_sprinting:
		ctx_dist_mult *= 1.04
		ctx_fov_boost += 1.8
	elif is_combat:
		ctx_dist_mult *= 0.96
		ctx_fov_boost += 1.2

	var target_dist := clampf(base_dist * (0.68 if is_dlg else ctx_dist_mult), _get_effective_min_dist(), eff_max_dist * (1.55 if is_dragon_mounted else 1.15))

	# Dual-Mode blend (0 = Tilted Diorama, 1 = Over-Shoulder 3D)
	var want_shoulder := 0.0 if (is_dlg or is_dragon_mounted) else CameraRig.compute_shoulder_blend(base_dist)
	var is_snap: bool = (not _cam_snapped or delta >= 0.95)
	var shoulder_blend: float = _cam_rig.smooth_shoulder_blend(want_shoulder, delta, is_snap)
	over_shoulder_active = shoulder_blend >= 0.45
	if over_shoulder_active != _last_shoulder_mode_flag:
		_last_shoulder_mode_flag = over_shoulder_active
		if prompt_overlay != null:
			prompt_overlay.queue_redraw()

	var is_interior_locked := _cam_rig.has_interior_room_bounds()
	var shoulder_fov := CameraRig.SHOULDER_FOV_INDOOR_DEG if is_interior_locked else CameraRig.SHOULDER_FOV_OUTDOOR_DEG
	var base_diorama_fov := minf(default_fov_deg - 2.0, 34.0) if is_dlg else (vista_fov_deg if wide_vista else default_fov_deg)
	var target_fov := clampf(lerpf(base_diorama_fov, shoulder_fov, shoulder_blend) + ctx_fov_boost, 28.0, 62.0)

	# Smooth pivot Y & velocity look-ahead (zero micro-jitter when turning or stopping)
	var p3_raw := _to_3d(focus2, focus_y)
	var allow_lead := (not is_dlg) and (not blocked)
	var lead_cap := 0.85 if is_rage_riding else (0.35 if is_interior_locked else -1.0)
	var lead_v := _cam_rig.compute_velocity_lead(p3_raw, delta, allow_lead, lead_cap)
	var smooth_y := _cam_rig.smooth_pivot_y(focus_y, delta, is_snap)
	var target_focus := Vector3(p3_raw.x, smooth_y + shoulder_blend * 0.28, p3_raw.z) + lead_v
	if is_interior_locked:
		target_focus = _cam_rig.clamp_interior_focus(target_focus, shoulder_blend)

	var focus_rate := lerpf(CameraRig.FOCUS_SMOOTH_RATE, CameraRig.FOCUS_SHOULDER_RATE, shoulder_blend)
	var focus_alpha := 1.0 if is_snap else CameraRig.exp_alpha(focus_rate, delta)
	var ang_alpha := 1.0 if is_snap else CameraRig.exp_alpha(CameraRig.ANGLE_SMOOTH_RATE, delta)

	_cam_focus = target_focus if focus_alpha >= 0.999 else _cam_focus.lerp(target_focus, focus_alpha)
	if is_interior_locked:
		_cam_focus = _cam_rig.clamp_interior_focus(_cam_focus, shoulder_blend)
	_cam_yaw_cur = lerp_angle(_cam_yaw_cur, _cam_yaw, ang_alpha)
	_cam_pitch_cur = lerpf(_cam_pitch_cur, _cam_pitch, ang_alpha)

	var right_offset := CameraRig.SHOULDER_RIGHT_OFFSET_M * shoulder_blend
	var place: Dictionary = _cam_rig.resolve_camera_placement(
		_cam_focus,
		_cam_yaw_cur,
		_cam_pitch_cur,
		target_dist,
		deg_to_rad(max_pitch_deg),
		delta,
		is_snap,
		_cb_ground_y_at_3d,
		{
			"shoulder_blend": shoulder_blend,
			"right_offset_m": right_offset,
			"skip_collision": is_interior_locked or (not camera_collision_enabled) or is_dragon_mounted,
			"allow_crane": (not is_interior_locked) and (not is_dragon_mounted),
		}
	)
	_cam_dist_cur = float(place["arm_dist"])
	cam_3d.position = Vector3(place["cam_pos"])
	cam_3d.fov = target_fov if is_snap else lerpf(cam_3d.fov, target_fov, focus_alpha)

	var right_xz := Vector3(cos(_cam_yaw_cur), 0.0, -sin(_cam_yaw_cur))
	var fwd_cam_dir := Vector3(-sin(_cam_yaw_cur), 0.0, -cos(_cam_yaw_cur))
	var s_right_cur := float(place.get("shoulder_right", right_offset))
	var look_target := _cam_focus + right_xz * s_right_cur + Vector3(0.0, lerpf(0.20, CameraRig.SHOULDER_LOOK_UP_M, shoulder_blend), 0.0) + fwd_cam_dir * (CameraRig.SHOULDER_LOOK_AHEAD_M * shoulder_blend)
	if cam_3d.position.distance_squared_to(look_target) > 0.002:
		cam_3d.look_at(look_target, Vector3.UP)
	_cam_snapped = true

	if region.player.has_method("set_camera_yaw"):
		region.player.set_camera_yaw(_cam_yaw_cur)
	else:
		region.player.set("camera_yaw_rad", _cam_yaw_cur)

	if tilt_mat != null:
		var base_blur: float = 0.90 if wide_vista else (1.75 if is_dlg else 1.25)
		var base_band: float = 0.30 if wide_vista else (0.24 if is_dlg else 0.27)
		var want_blur: float = lerpf(base_blur, 0.22, shoulder_blend)
		var want_band: float = lerpf(base_band, 0.42, shoulder_blend)
		if not is_equal_approx(_last_blur_strength, want_blur):
			_last_blur_strength = want_blur
			tilt_mat.set_shader_parameter("blur_strength", want_blur)
		if not is_equal_approx(_last_focus_band, want_band):
			_last_focus_band = want_band
			tilt_mat.set_shader_parameter("focus_band", want_band)

	_update_cutaway_walls(delta)
	_update_foreground_occlusion_fade(delta, shoulder_blend)


func _collect_cutaway_walls() -> void:
	_cutaway_walls.clear()
	_cutaway_entries.clear()
	_fg_occluded_nodes.clear()
	if world_3d == null:
		return
	var queue: Array[Node] = [world_3d]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		if n is Node3D and not n.is_queued_for_deletion() and n.has_meta("cutaway_dir"):
			var w3 := n as Node3D
			_cutaway_walls.append(w3)
			_cutaway_entries.append({
				"node": w3,
				"dir": Vector2(w3.get_meta("cutaway_dir", Vector2.ZERO)),
				"base_y": float(w3.get_meta("cutaway_base_y", w3.position.y)),
				"base_sy": float(w3.get_meta("cutaway_base_sy", 1.0)),
			})
		for c in n.get_children():
			queue.append(c)


func _update_cutaway_walls(delta: float) -> void:
	if _cutaway_entries.is_empty():
		return
	var cam_dir_2d := Vector2(sin(_cam_yaw_cur), cos(_cam_yaw_cur)).normalized()
	var step_w := 1.0 if delta >= 0.95 else CameraRig.exp_alpha(11.0, delta)
	var is_locked := _cam_rig != null and _cam_rig.has_interior_room_bounds()
	var room_r: Rect2 = _cam_rig.get_interior_room_bounds() if is_locked else Rect2()
	var room_ctr_2d := room_r.get_center()
	var room_span := maxf(room_r.size.x, room_r.size.y) * 0.65 + 4.0
	for entry: Dictionary in _cutaway_entries:
		var w_v = entry["node"]
		if not is_instance_valid(w_v):
			continue
		var w := w_v as Node3D
		if w.is_queued_for_deletion():
			continue
		var wdir: Vector2 = entry["dir"]
		var is_active_room := true
		if is_locked:
			var wp3 := w.global_position if w.is_inside_tree() else w.position
			if Vector2(wp3.x, wp3.z).distance_to(room_ctr_2d) > room_span:
				is_active_room = false
		var blocked := is_active_room and (wdir.dot(cam_dir_2d) > 0.26)
		var base_y: float = float(entry["base_y"])
		var base_sy: float = float(entry["base_sy"])
		var factor := 0.14 if blocked else 1.0
		var tgt_sy := base_sy * factor
		var tgt_y := base_y * factor
		if absf(w.scale.y - tgt_sy) > 0.0005:
			w.scale.y = lerpf(w.scale.y, tgt_sy, step_w)
		if absf(w.position.y - tgt_y) > 0.0005:
			w.position.y = lerpf(w.position.y, tgt_y, step_w)


func _update_foreground_occlusion_fade(delta: float, shoulder_blend: float) -> void:
	if _cam_rig == null or cam_3d == null:
		return
	var next_set: Dictionary = {}
	var is_locked := _cam_rig.has_interior_room_bounds()
	if not is_locked and shoulder_blend < 0.60 and not bool(aerial_camera_override.get("active", false)):
		var hits: Array[MeshInstance3D] = _cam_rig.get_foreground_occluded_meshes(_cam_focus, cam_3d.position, shoulder_blend)
		for mi: MeshInstance3D in hits:
			if mi != null and is_instance_valid(mi):
				next_set[mi.get_instance_id()] = mi
	var step_f := 1.0 if delta >= 0.95 else CameraRig.exp_alpha(12.0, delta)
	var to_erase: Array[int] = []
	for mid_v in _fg_occluded_nodes.keys():
		var mid: int = int(mid_v)
		var entry: Dictionary = _fg_occluded_nodes[mid]
		var mi: MeshInstance3D = entry.get("node") as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.is_queued_for_deletion():
			to_erase.append(mid)
			continue
		var tgt_t := 0.28 if next_set.has(mid) else 1.0
		var cur_t := lerpf(float(entry.get("cur_t", 1.0)), tgt_t, step_f)
		entry["cur_t"] = cur_t
		if not next_set.has(mid) and cur_t >= 0.985:
			_restore_foreground_mesh(mi, entry)
			to_erase.append(mid)
		else:
			_apply_foreground_mesh_scale(mi, entry, cur_t)
	for mid in to_erase:
		_fg_occluded_nodes.erase(mid)
	for mid_v in next_set.keys():
		var mid: int = int(mid_v)
		if _fg_occluded_nodes.has(mid):
			continue
		var mi: MeshInstance3D = next_set[mid]
		var entry := {
			"node": mi,
			"base_sy": mi.scale.y,
			"base_y": mi.position.y,
			"aabb_h": mi.mesh.get_aabb().size.y if mi.mesh != null else 2.0,
			"cur_t": 1.0,
		}
		_fg_occluded_nodes[mid] = entry


func _apply_foreground_mesh_scale(mi: MeshInstance3D, entry: Dictionary, factor: float) -> void:
	var base_sy: float = float(entry["base_sy"])
	var base_y: float = float(entry["base_y"])
	var h: float = float(entry["aabb_h"]) * base_sy
	var new_sy := base_sy * clampf(factor, 0.25, 1.0)
	mi.scale.y = new_sy
	mi.position.y = base_y - (h * 0.5) * (1.0 - clampf(factor, 0.25, 1.0))


func _restore_foreground_mesh(mi: MeshInstance3D, entry: Dictionary) -> void:
	mi.scale.y = float(entry["base_sy"])
	mi.position.y = float(entry["base_y"])


func _project_world_pt(p2d: Vector2, extra_y: float = 1.65) -> Variant:
	if cam_3d == null or subviewport == null or not cam_3d.is_inside_tree():
		return null
	if subviewport.size.x < 4 or subviewport.size.y < 4:
		return null
	var w3 := _to_3d(p2d, _ground_y_at(p2d) + extra_y)
	if cam_3d.is_position_behind(w3):
		return null
	var sp: Vector2 = cam_3d.unproject_position(w3)
	if sp.x < -80.0 or sp.y < -80.0 or sp.x > float(subviewport.size.x) + 80.0 or sp.y > float(subviewport.size.y) + 80.0:
		return null
	return sp


func draw_projected_prompts(canvas: Node2D) -> void:
	if region == null or assets == null or region.player == null:
		return
	var ui = region.ui
	var font: Font = assets.get_ui_font()
	var blocked: bool = ui != null and ui.is_blocking_gameplay()

	if not blocked and region.player.visible:
		if not region.nearest_interactable.is_empty():
			var npos: Vector2 = region.nearest_interactable["pos"]
			var sp = _project_world_pt(npos, 1.85)
			if sp is Vector2:
				assets.draw_interact_bubble(canvas, sp, "[E] " + str(region.nearest_interactable["name"]), font)
		_draw_projected_barks(canvas, font)
		_on_draw_extra_prompts(canvas, font, blocked)

	if not blocked and (ui == null or not ui.cutscene_active):
		var vp_h := float(subviewport.size.y) if subviewport != null and subviewport.size.y > 0 else 720.0
		var vp_w := float(subviewport.size.x) if subviewport != null and subviewport.size.x > 0 else 1280.0
		var comp_m = region.director.companion if (region != null and region.director != null) else null
		if comp_m != null and comp_m.has_method("is_mounted") and comp_m.is_mounted():
			var cargo_s := ("  •  Carrying: %s" % str(comp_m.flight_helper.airlift_label)) if not str(comp_m.flight_helper.airlift_label).is_empty() else ""
			var f_txt := "[WASD/ZQSD] Fly • [Q] Climb • [E] Dive • [Shift] Boost • [Hold R] Flame • [X] Dive-Slam • [V/LMB] Gust • [F/RMB] Claw • [U/Space] Land%s" % cargo_s
			var fw := font.get_string_size(f_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var fbox := Rect2(vp_w * 0.5 - (fw + 22.0) * 0.5, vp_h - 70.0, fw + 22.0, 24.0)
			canvas.draw_rect(Rect2(fbox.position + Vector2(1, 2), fbox.size), Color(0.02, 0.02, 0.04, 0.58))
			canvas.draw_rect(fbox, Color(0.11, 0.08, 0.13, 0.90))
			canvas.draw_rect(fbox, Color(0.94, 0.78, 0.34, 0.90), false, 1.4)
			assets.draw_label_shadowed(canvas, Vector2(fbox.position.x + 11.0, fbox.position.y + 16.0), f_txt, font, 11, Color(1.0, 0.92, 0.68), false)
		var cel_lbl: String = SettingsConfigScript.HD2D_CEL_LABELS.get(GameState.hd2d_cel_mode, "Off (PBR)")
		var cam_mode_lbl := "3D Shoulder" if over_shoulder_active else "HD-2D"
		var mode_tag := cam_mode_lbl if GameState.hd2d_cel_mode == "off" else "%s • %s" % [cam_mode_lbl, cel_lbl]
		var pill_txt := "%s  •  Mouse: Look  •  Scroll/[P]: 3D/Diorama  •  MMB: Reset  •  [Alt]: Cursor  •  [O] Vista  •  [G] Cel  •  [H] 2D" % mode_tag
		if _last_pill_txt != pill_txt or _pill_text_w < 0.0:
			_last_pill_txt = pill_txt
			_pill_text_w = font.get_string_size(pill_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var pill_x := 82.0 if GameState.show_fps else 14.0
		var box := Rect2(pill_x, vp_h - 38.0, _pill_text_w + 20.0, 24.0)
		canvas.draw_rect(Rect2(box.position + Vector2(1, 2), box.size), Color(0.02, 0.02, 0.04, 0.55))
		canvas.draw_rect(box, Color(0.09, 0.08, 0.12, 0.88))
		canvas.draw_rect(box, Color(0.76, 0.60, 0.30, 0.85), false, 1.4)
		assets.draw_label_shadowed(canvas, Vector2(box.position.x + 10.0, box.position.y + 16.0), pill_txt, font, 11, Color(0.95, 0.90, 0.74), false)


func _draw_projected_barks(canvas: Node2D, font: Font) -> void:
	if region == null or region.player == null or assets == null:
		return
	var oc = region.get("organic_crime")
	if oc == null:
		return
	var ppos: Vector2 = region.player.position
	var shown := 0
	for ag in oc.agents:
		if shown >= 3:
			break
		if not (ag is Dictionary):
			continue
		var bt := float(ag.get("bark_t", 0.0))
		var btxt := str(ag.get("bark", ""))
		if bt <= 0.0 or btxt.is_empty():
			continue
		var apos := Vector2(ag.get("pos", Vector2.ZERO))
		if ppos.distance_to(apos) > 270.0:
			continue
		var sp = _project_world_pt(apos, 2.25)
		if not (sp is Vector2):
			continue
		var sv := Vector2(sp)
		var tw := font.get_string_size(btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var rect := Rect2(sv.x - (tw + 16.0) * 0.5, sv.y - 24.0, tw + 16.0, 22.0)
		canvas.draw_rect(Rect2(rect.position + Vector2(1, 2), rect.size), Color(0.02, 0.02, 0.04, 0.50))
		canvas.draw_rect(rect, Color(0.96, 0.92, 0.80, 0.94))
		canvas.draw_rect(rect, Color(0.46, 0.34, 0.18, 0.92), false, 1.3)
		canvas.draw_string(font, Vector2(rect.position.x + 8.0, rect.position.y + 15.0), btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.16, 0.12, 0.08))
		shown += 1
