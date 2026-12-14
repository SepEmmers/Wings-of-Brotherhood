class_name HD2DWorldHost
extends Node

## Persistent single Open-World HD-2D 3D Host owned by Main.gd.
## Owns the ONE CanvasLayer(layer=1), SubViewportContainer, SubViewport(own_world_3d=true),
## world_3d, chunks_root, connectors_root, hlod_root, Camera3D, WorldEnvironment,
## DirectionalLight3D, 6-slot OmniLight3D pool, PromptOverlay, and ONE shared set of
## PlayerBoy / DragonRig / CombatRopeFX / RageHD2DRenderer 3D rigs across all streamed regions.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const DragonRig := preload("res://scripts/hd2d/HD2DDragonRig.gd")
const CombatRopeFX := preload("res://scripts/hd2d/HD2DCombatRopeFX.gd")
const RageHD2DRenderer := preload("res://scripts/hd2d/RageHD2DRenderer.gd")
const LivingAtmos := preload("res://scripts/hd2d/HD2DLivingAtmosphere.gd")
const RoadConvoys := preload("res://scripts/hd2d/HD2DRoadConvoys.gd")
const WaterWildlife := preload("res://scripts/hd2d/HD2DWaterWildlife.gd")
const WeatherArch := preload("res://scripts/hd2d/HD2DWeatherArchitecture.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")
const RiverBarge3D := preload("res://scripts/hd2d/HD2DRiverBarge.gd")
const CameraRig := preload("res://scripts/hd2d/HD2DCameraRig.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const SettingsConfigScript := preload("res://scripts/data/SettingsConfig.gd")
const RegionHostScript := preload("res://scripts/hd2d/HD2DRegionHost.gd")
const WorldAtlasDataScript := preload("res://scripts/world/WorldAtlasData.gd")

const CANONICAL_PX_PER_M: float = 36.0
const GLOBAL_3D_ORIGIN_2D: Vector2 = Vector2(9835.0, 3906.0)
const MAX_POOLED_LIGHTS := 6

var director: Node = null
var assets = null
var region = null  # Active primary RegionBase (mirrors active_region for RageHD2DRenderer / prompt parity)
var active_region_id: String = ""

var wide_vista: bool = false
var over_shoulder_active: bool = false
var camera_collision_enabled: bool = true
var _overworld_visible: bool = true
var _force_mode: int = 0  # 0 = follow GameState.hd2d_mode_enabled, 1 = force HD-2D, -1 = force 2D

var default_yaw_deg: float = 0.0
var default_pitch_deg: float = 31.0
var default_dist: float = 21.5
var default_fov_deg: float = 38.0
var vista_pitch_deg: float = 36.0
var vista_dist: float = 42.0
var vista_fov_deg: float = 42.0
var min_pitch_deg: float = 8.0
var max_pitch_deg: float = 74.0
var min_dist: float = 7.5
var max_dist: float = 56.0
var px_per_m: float = CANONICAL_PX_PER_M
var boy_base_pixel_size: float = 0.048

var canvas_layer: CanvasLayer
var viewport_container: SubViewportContainer
var subviewport: SubViewport
var world_3d: Node3D
var chunks_root: Node3D
var connectors_root: Node3D
var hlod_root: Node3D
var cam_3d: Camera3D
var tilt_mat: ShaderMaterial
var prompt_overlay: _WorldPromptOverlay

var _env_pack: Dictionary = {}
var _pooled_lights: Array[OmniLight3D] = []
var _registered_chunks: Dictionary = {}  # region_id -> cached chunk metadata dict
var _active_chunk_entry: Dictionary = {}
var _terrain_height_script = null
var _terrain_height_checked: bool = false

var _cb_to_3d: Callable
var _cb_ground_y_at: Callable
var _cb_ground_y_at_3d: Callable
var _cb_to_3d_active_local: Callable
var _cb_ground_y_active_local: Callable
var _boy_contact_shadow: Node3D = null

var _chunk_step_counter: int = 0
var _chunk_accum_dt: Dictionary = {}
var _light_candidates_buf: Array = []
var _last_bulbs_on: int = -1
var _lights_any_visible: bool = false
var _mood_applied_sky_top: Color = Color(-1.0, -1.0, -1.0)
var _mood_applied_sky_hor: Color = Color(-1.0, -1.0, -1.0)
var _mood_applied_fog_col: Color = Color(-1.0, -1.0, -1.0)
var _mood_applied_sun_col: Color = Color(-1.0, -1.0, -1.0)
var _mood_applied_sun_rot: Vector3 = Vector3.INF
var _mood_applied_sun_energy: float = -1.0
var _mood_applied_fog_density: float = -1.0
var _mood_applied_ambient: float = -1.0
var _mood_applied_fog_off: int = -1
var _sky_updates_applied: int = 0
var _sky_updates_skipped: int = 0
var _prompt_had_dynamic: bool = true
var _last_prompt_vp_size: Vector2i = Vector2i.ZERO

var _boy_spr: Sprite3D
var _boy_carry_spr: Sprite3D
var _boy_sling_spr: Sprite3D
var _boy_held_spr: Sprite3D
var _combat_fx_rig: Dictionary = {}
var _rope_fx_rig: Dictionary = {}
var _sandbox_fx_rig: Dictionary = {}
var _rage_fx_rig: Dictionary = {}
var _dragon_rig: Dictionary = {}
var _living_atmos_rig: Dictionary = {}
var _road_convoys_rig: Dictionary = {}
var _water_wildlife_rig: Dictionary = {}
var _weather_arch_rig: Dictionary = {}
var _river_barge_rig: Dictionary = {}
var _comp_spr: Sprite3D

var _cam_rig: CameraRig = CameraRig.new()
var _cam_snapped: bool = false
var _cam_focus: Vector3 = Vector3.ZERO
var _cam_yaw: float = 0.0
var _cam_yaw_cur: float = 0.0
var _cam_pitch: float = deg_to_rad(31.0)
var _cam_pitch_cur: float = deg_to_rad(31.0)
var _cam_dist: float = 21.5
var _cam_dist_cur: float = 21.5
var disable_fog_override: bool = false
var aerial_camera_override: Dictionary = {}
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
var _saved_diorama_dist: float = 21.5
var _saved_diorama_pitch: float = deg_to_rad(31.0)
var _shoulder_manual_active: bool = false
var _last_shoulder_mode_flag: bool = false
var _cb_sweep_world_chunks: Callable

# Smooth 1.5s sky/fog/sun mood blending between regions
var _mood_cur: Dictionary = {
	"sky_top": Color(0.22, 0.36, 0.58),
	"sky_horizon": Color(0.60, 0.66, 0.75),
	"fog_color": Color(0.50, 0.52, 0.54),
	"sun_energy": 1.18,
	"sun_color": Color(1.0, 0.92, 0.78),
	"fog_density": 0.0020,
	"ambient_energy": 0.34,
	"sun_rot_deg": Vector3(-48.0, -34.0, 0.0),
}
var _mood_target: Dictionary = {}


class _WorldPromptOverlay extends Node2D:
	var host = null

	func _draw() -> void:
		if host == null or not host.is_stage_visible():
			return
		host.draw_projected_prompts(self)


func setup(director_ref: Node, assets_ref) -> void:
	director = director_ref
	assets = assets_ref
	_cb_to_3d = Callable(self, "_to_3d")
	_cb_ground_y_at = Callable(self, "_ground_y_at")
	_cb_ground_y_at_3d = Callable(self, "_ground_y_at_3d")
	_cb_to_3d_active_local = Callable(self, "_to_3d_active_local")
	_cb_ground_y_active_local = Callable(self, "_ground_y_active_local")
	_cb_sweep_world_chunks = Callable(self, "_sweep_world_chunks_spring_arm")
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
	_mood_target = _mood_cur.duplicate()
	if DisplayServer.get_name() == "headless":
		return

	canvas_layer = CanvasLayer.new()
	canvas_layer.name = "HD2DWorldLayer"
	canvas_layer.layer = 1
	canvas_layer.visible = false
	add_child(canvas_layer)

	viewport_container = SubViewportContainer.new()
	viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tilt_mat = ShaderMaterial.new()
	tilt_mat.shader = load("res://assets/shaders/hd2d_tilt_shift.gdshader")
	tilt_mat.set_shader_parameter("focus_band", 0.22)
	tilt_mat.set_shader_parameter("blur_strength", 2.35)
	tilt_mat.set_shader_parameter("warmth", 0.055)
	tilt_mat.set_shader_parameter("bloom_lift", 0.14)
	tilt_mat.set_shader_parameter("vignette_strength", 0.30)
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
	world_3d.name = "OpenWorld3D"
	subviewport.add_child(world_3d)

	chunks_root = Node3D.new()
	chunks_root.name = "ChunksRoot"
	world_3d.add_child(chunks_root)

	connectors_root = Node3D.new()
	connectors_root.name = "ConnectorsRoot"
	world_3d.add_child(connectors_root)

	hlod_root = Node3D.new()
	hlod_root.name = "HLODRoot"
	world_3d.add_child(hlod_root)

	cam_3d = Camera3D.new()
	cam_3d.fov = default_fov_deg
	cam_3d.near = 0.15
	cam_3d.far = 360.0
	cam_3d.current = true
	world_3d.add_child(cam_3d)

	_env_pack = HD2DLib.setup_diorama_environment(
		world_3d,
		Color(_mood_cur["sky_top"]),
		Color(_mood_cur["sky_horizon"]),
		Color(_mood_cur["fog_color"]),
		float(_mood_cur["sun_energy"]),
		Color(_mood_cur["sun_color"]),
		float(_mood_cur["fog_density"])
	)
	_pooled_lights = HD2DLib.create_light_pool(world_3d, MAX_POOLED_LIGHTS)
	_create_shared_actors()
	_cam_rig.reset_state(default_dist)
	_sync_render_settings(true)
	if not GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.connect(_on_settings_changed)

	prompt_overlay = _WorldPromptOverlay.new()
	prompt_overlay.host = self
	canvas_layer.add_child(prompt_overlay)
	_last_synced_vis = -1
	_sync_visibility()


func _exit_tree() -> void:
	if GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.disconnect(_on_settings_changed)
	_set_arrow_keys_captured(false)
	if subviewport != null and is_instance_valid(subviewport):
		subviewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		subviewport.size = Vector2i(2, 2)


func _create_shared_actors() -> void:
	var init_tex_name := "boy17_down_0.png" if GameState.boy_age >= 17 else "boy_down_0.png"
	_boy_spr = HD2DLib.make_sprite3d(assets.get_tex(init_tex_name, "boy_down_0.png"), init_tex_name, boy_base_pixel_size, true, 0.0, true, true, 0.36, 0.24)
	_boy_contact_shadow = _boy_spr.get_node_or_null("ContactShadow") as Node3D
	world_3d.add_child(_boy_spr)

	_boy_carry_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_crate.png"), "prop_crate.png", 0.046, false)
	_boy_carry_spr.visible = false
	world_3d.add_child(_boy_carry_spr)

	_boy_sling_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_hatchling_sling_down.png", "prop_crate.png"), "prop_hatchling_sling_down.png", 0.046, false)
	_boy_sling_spr.visible = false
	world_3d.add_child(_boy_sling_spr)

	_boy_held_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_dragon_egg_held.png"), "prop_dragon_egg_held.png", 0.044, false, 0.25)
	_boy_held_spr.visible = false
	world_3d.add_child(_boy_held_spr)

	_combat_fx_rig = CombatRopeFX.build_slash_and_dodge_rig(world_3d)
	_rope_fx_rig = CombatRopeFX.build_rope_rig(world_3d)
	_sandbox_fx_rig = CombatRopeFX.build_sandbox_rig(world_3d)
	_rage_fx_rig = RageHD2DRenderer.build_rig(world_3d, assets)
	_dragon_rig = DragonRig.build_rig(world_3d, assets)
	_comp_spr = _dragon_rig["spr"]
	_living_atmos_rig = LivingAtmos.create_rig(world_3d, assets)
	_road_convoys_rig = RoadConvoys.create_rig(world_3d, assets)
	_water_wildlife_rig = WaterWildlife.create_rig(world_3d)
	_weather_arch_rig = WeatherArch.create_rig(world_3d)
	_river_barge_rig = RiverBarge3D.create_rig(world_3d, assets)


func register_chunk(rid: String, region_node: Node2D, host_chunk: Node) -> void:
	var cr = host_chunk.get("chunk_root_3d") if host_chunk != null else null
	var w_off: Vector2 = region_node.world_offset if (region_node != null and region_node.get("world_offset") is Vector2) else Vector2.ZERO
	var c_scale: float = maxf(0.01, float(host_chunk.get("_chunk_scale"))) if (host_chunk != null and host_chunk.get("_chunk_scale") != null) else 1.0
	var entry: Dictionary = {
		"rid": rid,
		"region": region_node,
		"host": host_chunk,
		"rect": WorldAtlasDataScript.get_region_rect(rid),
		"roof_rect": WorldAtlasDataScript.get_region_rect(rid).grow(96.0),
		"world_offset": w_off,
		"chunk_root": cr if cr is Node3D else null,
		"has_ground_y": host_chunk != null and host_chunk.has_method("get_chunk_ground_y"),
		"has_step": host_chunk != null and host_chunk.has_method("step"),
		"has_lanterns": host_chunk != null and host_chunk.has_method("get_chunk_lantern_specs_global"),
		"has_particles": host_chunk != null and host_chunk.has_method("set_chunk_particles_enabled"),
		"has_shadows": host_chunk != null and host_chunk.has_method("set_chunk_shadows_enabled"),
		"cam_rig": host_chunk.get("_cam_rig") if host_chunk != null else null,
		"chunk_scale": c_scale,
		"is_bruges": rid == "bruges",
	}
	_registered_chunks[rid] = entry
	_chunk_accum_dt[rid] = 0.0
	_last_bulbs_on = -1
	if rid == active_region_id:
		_active_chunk_entry = entry
	RiverTravel.ensure_pier_registered(region_node, rid)
	if host_chunk != null and GameState.hd2d_cel_mode != "off":
		var cel_idx := _cel_mode_index(GameState.hd2d_cel_mode)
		if host_chunk.has_method("_apply_cel_3d_materials"):
			host_chunk.call("_apply_cel_3d_materials", cel_idx)


func unregister_chunk(rid: String) -> void:
	if _registered_chunks.has(rid):
		var entry: Dictionary = _registered_chunks[rid]
		var hc = entry.get("host")
		_registered_chunks.erase(rid)
		if hc != null and is_instance_valid(hc) and hc.has_method("teardown"):
			hc.teardown()
	_chunk_accum_dt.erase(rid)
	if rid == active_region_id:
		_active_chunk_entry = {}


func on_chunk_torn_down(rid: String, torn_root) -> void:
	if not _registered_chunks.has(rid):
		return
	var entry: Dictionary = _registered_chunks[rid]
	var cur_root = entry.get("chunk_root")
	if cur_root == torn_root or not is_instance_valid(cur_root):
		_registered_chunks.erase(rid)
		_chunk_accum_dt.erase(rid)
		if rid == active_region_id:
			_active_chunk_entry = {}


func set_active_region(rid: String, region_node: Node2D) -> void:
	# Allow seamless open-world region streaming during real-time river voyages!
	active_region_id = rid
	region = region_node
	_active_chunk_entry = _registered_chunks.get(rid, {})
	_mood_target = _get_biome_mood(rid)


func set_overworld_visible(vis: bool) -> void:
	if not vis and RiverTravel.is_voyage_active():
		RiverTravel.cancel_voyage(director)
	_overworld_visible = vis
	if vis:
		_cam_snapped = false
		_capture_grace_frames = 2
		if _cam_rig != null:
			_cam_rig.clear_interior_room_bounds()
	_last_synced_vis = -1
	_sync_visibility()


func is_hd2d_active() -> bool:
	if _force_mode > 0:
		return true
	if _force_mode < 0:
		return false
	return GameState.hd2d_mode_enabled


func is_stage_visible() -> bool:
	return _overworld_visible and is_hd2d_active() and canvas_layer != null


func get_camera_yaw_rad() -> float:
	return _cam_yaw_cur


func apply_aa_settings() -> void:
	_sync_render_settings(true)


func cycle_cel_mode() -> void:
	var order: Array[String] = SettingsConfigScript.HD2D_CEL_ORDER
	var idx := order.find(GameState.hd2d_cel_mode)
	GameState.hd2d_cel_mode = order[(idx + 1) % order.size()]
	GameState.apply_and_save_settings()
	_sync_render_settings(true)
	if prompt_overlay != null:
		prompt_overlay.queue_redraw()


func toggle_vista() -> void:
	wide_vista = not wide_vista
	_shoulder_manual_active = false
	_cam_yaw = deg_to_rad(default_yaw_deg)
	_cam_pitch = deg_to_rad(vista_pitch_deg if wide_vista else default_pitch_deg)
	_cam_dist = vista_dist if wide_vista else default_dist
	_saved_diorama_dist = _cam_dist
	_saved_diorama_pitch = _cam_pitch
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	_cam_snapped = false
	if prompt_overlay != null:
		prompt_overlay.queue_redraw()


func set_wide_vista(wide: bool) -> void:
	wide_vista = wide
	_shoulder_manual_active = false
	_cam_yaw = deg_to_rad(default_yaw_deg)
	_cam_pitch = deg_to_rad(vista_pitch_deg if wide else default_pitch_deg)
	_cam_dist = vista_dist if wide else default_dist
	_saved_diorama_dist = _cam_dist
	_saved_diorama_pitch = _cam_pitch
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	_cam_snapped = false
	if prompt_overlay != null:
		prompt_overlay.queue_redraw()


func set_orbit(yaw_deg: float, pitch_deg: float, dist: float) -> void:
	_cam_yaw = deg_to_rad(yaw_deg)
	_cam_pitch = clampf(deg_to_rad(pitch_deg), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_cam_dist = clampf(dist, _get_effective_min_dist(), max_dist)
	wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
	_shoulder_manual_active = _cam_dist <= CameraRig.SHOULDER_ENTER_DIST and deg_to_rad(pitch_deg) < deg_to_rad(25.0)
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	snap_camera()


func toggle_over_shoulder() -> void:
	var in_shoulder: bool = _shoulder_manual_active or _cam_dist < CameraRig.SHOULDER_ENTER_DIST
	if not in_shoulder:
		_saved_diorama_dist = maxf(_cam_dist, CameraRig.SHOULDER_ENTER_DIST + 1.0)
		_saved_diorama_pitch = maxf(_cam_pitch, deg_to_rad(26.0))
		wide_vista = false
		_shoulder_manual_active = true
		_cam_dist = clampf(CameraRig.SHOULDER_DEFAULT_DIST, _get_effective_min_dist(), max_dist)
		_cam_pitch = clampf(deg_to_rad(CameraRig.SHOULDER_DEFAULT_PITCH_DEG), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	else:
		_shoulder_manual_active = false
		_cam_dist = clampf(_saved_diorama_dist, CameraRig.SHOULDER_ENTER_DIST + 1.0, max_dist)
		_cam_pitch = clampf(_saved_diorama_pitch, deg_to_rad(24.0), deg_to_rad(max_pitch_deg))
		wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
	over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
	if prompt_overlay != null:
		prompt_overlay.queue_redraw()


func _get_effective_min_dist() -> float:
	return minf(min_dist, CameraRig.SHOULDER_MIN_DIST)


func set_hd2d_enabled(enabled: bool, persist: bool = false) -> void:
	if persist:
		_force_mode = 0
		GameState.hd2d_mode_enabled = enabled
		GameState.apply_and_save_settings()
	else:
		_force_mode = 1 if enabled else -1
	_sync_visibility()


func snap_camera() -> void:
	if not RiverTravel.is_internal_transition() and RiverTravel.is_voyage_active():
		RiverTravel.cancel_voyage(director)
	if not is_finite(_cam_yaw):
		_cam_yaw = deg_to_rad(default_yaw_deg)
	if not is_finite(_cam_pitch):
		_cam_pitch = deg_to_rad(default_pitch_deg)
	if not is_finite(_cam_dist) or _cam_dist <= 0.1:
		_cam_dist = default_dist
	_cam_yaw_cur = _cam_yaw
	_cam_pitch_cur = _cam_pitch
	_cam_dist_cur = _cam_dist
	if _cam_rig != null:
		var p = director.get("player") if director != null else null
		var ppos3 := _to_3d(p.position) if (p != null and p.position.is_finite()) else Vector3.ZERO
		if not ppos3.is_finite():
			ppos3 = Vector3.ZERO
		_cam_focus = ppos3
		_cam_rig.reset_state(_cam_dist, ppos3)
		if not bool(aerial_camera_override.get("active", false)):
			over_shoulder_active = _cam_rig.get_shoulder_blend() >= 0.45
	if cam_3d != null:
		cam_3d.current = true
	_cam_snapped = false
	_update_camera(1.0)


func _get_active_chunk_host():
	if not _active_chunk_entry.is_empty():
		var hc = _active_chunk_entry.get("host")
		if hc != null and is_instance_valid(hc):
			return hc
	if not active_region_id.is_empty() and _registered_chunks.has(active_region_id):
		var act_e: Dictionary = _registered_chunks[active_region_id]
		_active_chunk_entry = act_e
		var hc = act_e.get("host")
		if hc != null and is_instance_valid(hc):
			return hc
	return null


func _sample_chunk_ground_y_entry(entry: Dictionary, global_p2d: Vector2) -> float:
	if entry.is_empty() or not bool(entry["has_ground_y"]):
		return NAN
	var r_rect: Rect2 = entry["rect"]
	var in_chunk: bool = r_rect.has_point(global_p2d)
	var w_off: Vector2 = entry["world_offset"]
	if not in_chunk and bool(entry["is_bruges"]):
		var loc_b: Vector2 = global_p2d - w_off
		in_chunk = loc_b.x >= -60.0 and loc_b.x <= 1600.0 and loc_b.y >= -140.0 and loc_b.y <= 1040.0
	if not in_chunk:
		return NAN
	var host_n = entry["host"]
	if host_n == null or not is_instance_valid(host_n):
		return NAN
	var base_y: float = 0.0
	var cr_raw = entry.get("chunk_root")
	if is_instance_valid(cr_raw) and cr_raw is Node3D:
		base_y = (cr_raw as Node3D).position.y
	return base_y + float(host_n.get_chunk_ground_y(global_p2d - w_off))


func _sample_chunk_ground_y(rid: String, global_p2d: Vector2) -> float:
	if not _registered_chunks.has(rid):
		return NAN
	return _sample_chunk_ground_y_entry(_registered_chunks[rid], global_p2d)


func _sample_overworld_terrain_height(global_p2d: Vector2) -> float:
	if not _terrain_height_checked:
		_terrain_height_checked = true
		if ResourceLoader.exists("res://scripts/world/WorldTerrainHeight.gd"):
			_terrain_height_script = load("res://scripts/world/WorldTerrainHeight.gd")
	if _terrain_height_script != null and _terrain_height_script.has_method("sample_height"):
		return float(_terrain_height_script.call("sample_height", global_p2d))
	return 0.0


func _ground_y_at(global_p2d: Vector2) -> float:
	if not _active_chunk_entry.is_empty():
		var act_y: float = _sample_chunk_ground_y_entry(_active_chunk_entry, global_p2d)
		if not is_nan(act_y):
			return act_y
	for rid: String in _registered_chunks:
		if rid == active_region_id:
			continue
		var cy: float = _sample_chunk_ground_y_entry(_registered_chunks[rid], global_p2d)
		if not is_nan(cy):
			return cy
	return _sample_overworld_terrain_height(global_p2d)


func sample_building_roof_y(global_p2d: Vector2, radius_m: float = 0.85) -> float:
	var best_y: float = -999.0
	var g3: Vector3 = _to_3d(global_p2d, 0.0)
	for rid: String in _registered_chunks:
		var entry: Dictionary = _registered_chunks[rid]
		var r_rect: Rect2 = entry["roof_rect"]
		if not r_rect.has_point(global_p2d):
			continue
		var cr_raw = entry.get("chunk_root")
		var crig = entry.get("cam_rig")
		if is_instance_valid(cr_raw) and cr_raw is Node3D and is_instance_valid(crig):
			var cr: Node3D = cr_raw as Node3D
			var c_scale: float = float(entry["chunk_scale"])
			var loc3: Vector3 = cr.transform.affine_inverse() * g3
			var loc_top: float = float(crig.sample_obstacle_top_y(Vector2(loc3.x, loc3.z), radius_m / c_scale))
			if loc_top > -900.0:
				var world_top: float = cr.position.y + loc_top * c_scale
				if world_top > best_y:
					best_y = world_top
	return best_y


func _to_3d(global_p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(global_p2d) if is_nan(y_val) else y_val
	return Vector3(
		(global_p2d.x - GLOBAL_3D_ORIGIN_2D.x) / CANONICAL_PX_PER_M,
		y,
		(global_p2d.y - GLOBAL_3D_ORIGIN_2D.y) / CANONICAL_PX_PER_M
	)


func _to_3d_active_local(local_p2d: Vector2, y_val: float = NAN) -> Vector3:
	var w_off: Vector2 = region.world_offset if (region != null and region.get("world_offset") is Vector2) else Vector2.ZERO
	return _to_3d(local_p2d + w_off, y_val)


func _ground_y_active_local(local_p2d: Vector2) -> float:
	var w_off: Vector2 = region.world_offset if (region != null and region.get("world_offset") is Vector2) else Vector2.ZERO
	return _ground_y_at(local_p2d + w_off)


func _ground_y_at_3d(pos3: Vector3) -> float:
	var gp2d := Vector2(pos3.x * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.x, pos3.z * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.y)
	return _ground_y_at(gp2d)


func _on_settings_changed() -> void:
	_sync_render_settings(false)


func _cel_mode_index(mode_id: String) -> int:
	match mode_id:
		"storybook": return 1
		"woodcut": return 2
		"ghibli_warm": return 3
		_: return 0


func _apply_cel_to_subtree(root_n: Node, cel_idx: int) -> void:
	if root_n == null:
		return
	var queue: Array[Node] = [root_n]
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


func _is_cel_eligible_mat(smat: StandardMaterial3D) -> bool:
	return smat != null and smat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and smat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and smat.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and smat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED


func _get_or_make_cel_mat(smat: StandardMaterial3D, cel_idx: int) -> ShaderMaterial:
	var key := "%d|%d" % [smat.get_instance_id(), cel_idx]
	if RegionHostScript._cel_mat_cache.has(key):
		return RegionHostScript._cel_mat_cache[key]
	var cm := ShaderMaterial.new()
	cm.shader = RegionHostScript.CEL_SURFACE_SHADER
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
	RegionHostScript._cel_mat_cache[key] = cm
	return cm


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
		_apply_cel_to_subtree(world_3d, cel_idx)
		_last_pill_txt = ""
		_pill_text_w = -1.0


func _sync_visibility() -> void:
	var vis := is_stage_visible()
	var vis_i := 1 if vis else 0
	if _last_synced_vis == vis_i:
		return
	_last_synced_vis = vis_i
	if canvas_layer != null:
		canvas_layer.visible = vis
	if viewport_container != null and vis:
		viewport_container.visible = true
	if subviewport != null:
		if vis and (subviewport.size.x < 16 or subviewport.size.y < 16):
			var vp_rect := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280, 720)
			subviewport.size = Vector2i(maxi(320, int(vp_rect.x)), maxi(180, int(vp_rect.y)))
		subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if vis else SubViewport.UPDATE_DISABLED
	if cam_3d != null and vis:
		cam_3d.current = true
	for entry_v in _registered_chunks.values():
		var reg_n = (entry_v as Dictionary).get("region")
		if reg_n != null and is_instance_valid(reg_n) and reg_n.has_method("sync_2d_canvas_for_hd2d"):
			reg_n.sync_2d_canvas_for_hd2d(vis)
	_set_arrow_keys_captured(vis)
	_sync_mouse_capture()
	if not vis and director != null and director.get("player") != null:
		var p = director.get("player")
		if p.has_method("set_camera_yaw"):
			p.set_camera_yaw(0.0)
		else:
			p.set("camera_yaw_rad", 0.0)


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _wants_mouse_look_capture() -> bool:
	if DisplayServer.get_name() == "headless" or not is_stage_visible() or director == null:
		return false
	var ui = director.get("ui")
	if ui != null and ui.is_blocking_gameplay():
		return false
	var sr = director.get("_smoke_runner")
	if sr != null and bool(sr.get("active")):
		return false
	var va = director.get("_visual_audit")
	if va != null and bool(va.get("active")):
		return false
	if not DisplayServer.window_is_focused() or Input.is_key_pressed(KEY_ALT):
		return false
	return true


func _sync_mouse_capture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _wants_mouse_look_capture():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_capture_grace_frames = 2
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func handle_input(event: InputEvent) -> bool:
	if canvas_layer == null or cam_3d == null or not _overworld_visible:
		return false
	var ui = director.get("ui") if director != null else null
	if ui != null and ui.is_blocking_gameplay():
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
			toggle_vista()
			SoundManager.play_ui_click()
			return true
		if kev.keycode == KEY_P and is_hd2d_active():
			toggle_over_shoulder()
			SoundManager.play_ui_click()
			return true
		if kev.keycode == KEY_G and is_hd2d_active():
			cycle_cel_mode()
			SoundManager.play_ui_click()
			return true

	if not is_stage_visible():
		_sync_mouse_capture()
		return false

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			var eff_min := _get_effective_min_dist()
			var prev_dist := _cam_dist
			var zoom_step := 0.85 if _cam_dist <= CameraRig.SHOULDER_ENTER_DIST + 1.2 else 1.55
			_cam_dist = clampf(_cam_dist - zoom_step, eff_min, max_dist)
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
			var prev_dist := _cam_dist
			var zoom_step := 0.90 if _cam_dist < CameraRig.SHOULDER_ENTER_DIST else 1.55
			_cam_dist = clampf(_cam_dist + zoom_step, eff_min, max_dist)
			if prev_dist <= CameraRig.SHOULDER_ENTER_DIST and _cam_dist > CameraRig.SHOULDER_ENTER_DIST:
				_shoulder_manual_active = false
				var want_p := maxf(_cam_pitch, deg_to_rad(default_pitch_deg * 0.95))
				_cam_pitch = clampf(want_p, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
			wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
			over_shoulder_active = CameraRig.compute_shoulder_blend(_cam_dist) >= 0.45
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			wide_vista = false
			_shoulder_manual_active = false
			_cam_yaw = deg_to_rad(default_yaw_deg)
			_cam_pitch = deg_to_rad(default_pitch_deg)
			_cam_dist = default_dist
			_saved_diorama_dist = default_dist
			_saved_diorama_pitch = _cam_pitch
			over_shoulder_active = false
			SoundManager.play_ui_click()
			return true

	if event is InputEventMouseMotion:
		if _capture_grace_frames > 0:
			_capture_grace_frames -= 1
			return true
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or (not Input.is_key_pressed(KEY_ALT) and DisplayServer.window_is_focused()):
			var rel := (event as InputEventMouseMotion).relative
			if rel.length() > 140.0:
				rel = rel.normalized() * 140.0
			_cam_yaw -= rel.x * 0.0042
			_cam_pitch = clampf(_cam_pitch + rel.y * 0.0036, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
			return true

	return false


static func _dist_to_rect_px(p: Vector2, r: Rect2) -> float:
	var cx: float = clampf(p.x, r.position.x, r.end.x)
	var cy: float = clampf(p.y, r.position.y, r.end.y)
	return p.distance_to(Vector2(cx, cy))


static func _color_diff_exceeds(a: Color, b: Color, eps: float) -> bool:
	return absf(a.r - b.r) >= eps or absf(a.g - b.g) >= eps or absf(a.b - b.b) >= eps


func _has_dynamic_prompts() -> bool:
	if region == null:
		return false
	if not region.nearest_interactable.is_empty():
		return true
	var comp = director.get("companion") if director != null else null
	if comp != null and comp.has_method("is_mounted") and comp.is_mounted():
		return true
	var oc = region.get("organic_crime")
	if oc != null and oc.agents is Array:
		for ag in oc.agents:
			if ag is Dictionary and float(ag.get("bark_t", 0.0)) > 0.0:
				return true
	return false


func get_perf_stats() -> Dictionary:
	return {
		"registered_chunks": _registered_chunks.size(),
		"active_region_id": active_region_id,
		"lights_any_visible": _lights_any_visible,
		"sky_updates_applied": _sky_updates_applied,
		"sky_updates_skipped": _sky_updates_skipped,
	}


func step(delta: float, active_region: Node2D, mounted_regions: Dictionary) -> void:
	RiverTravel.step_voyage(delta)
	if canvas_layer == null or cam_3d == null:
		return
	if active_region != null:
		region = active_region
	_sync_visibility()
	_sync_mouse_capture()
	if not is_stage_visible():
		return

	_chunk_step_counter += 1
	var t_now: float = Time.get_ticks_msec() * 0.001
	_sync_render_settings(false)
	_update_camera(delta)
	var cam_2d := Vector2(
		_cam_focus.x * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.x,
		_cam_focus.z * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.y
	)
	_sync_environment_and_lights(delta, t_now, mounted_regions, cam_2d)
	_sync_player_3d()
	_sync_companion_3d(t_now)
	var boy_p3 := _boy_spr.position if _boy_spr != null else Vector3.INF
	var boy_vis := _boy_spr != null and _boy_spr.visible
	var drg_p3 := _comp_spr.position if _comp_spr != null else Vector3.INF
	var drg_vis := _comp_spr != null and _comp_spr.visible
	LivingAtmos.sync_rig(_living_atmos_rig, delta, t_now, active_region_id, _cam_focus, boy_p3, boy_vis, drg_p3, drg_vis, _cb_ground_y_at_3d, assets, _env_pack)
	RoadConvoys.sync_rig(_road_convoys_rig, delta, t_now, _cam_focus, boy_p3, boy_vis, drg_p3, drg_vis, _cb_ground_y_at_3d, assets)
	var rope_active := false
	var rope_tip_3d := Vector3.INF
	if director != null:
		var pl = director.get("player")
		if pl != null and is_instance_valid(pl):
			var rt = pl.get("rope_timer")
			if rt != null and float(rt) > 0.0:
				rope_active = true
				var rtip = pl.get("rope_tip_pos")
				if rtip is Vector2:
					rope_tip_3d = _to_3d(rtip as Vector2)
				else:
					rope_tip_3d = boy_p3
	WaterWildlife.sync_rig(_water_wildlife_rig, delta, t_now, _cam_focus, boy_p3, boy_vis, rope_active, rope_tip_3d, mounted_regions)
	WeatherArch.sync_rig(_weather_arch_rig, delta, t_now, _cam_focus, get_tree())
	MeshBatcher.sync_weather_shutter_multimeshes(get_tree(), float(_weather_arch_rig.get("shutter_blend", 0.0)))
	RiverBarge3D.sync_rig(_river_barge_rig, delta, t_now, _cam_focus)

	# Distance-tiered chunk updates, Ring-1 shadow pruning & GPU particle culling:
	# Primary or <=56m: 60Hz | 56-115m: 15Hz staggered | >115m: 6Hz staggered
	var force_full: bool = delta >= 0.045 or _chunk_step_counter <= 2
	var comp_sh = director.get("companion") if director != null else null
	var shadow_extended: bool = wide_vista or bool(aerial_camera_override.get("active", false)) or (comp_sh != null and comp_sh.has_method("is_mounted") and bool(comp_sh.is_mounted()))
	var shadow_cutoff_m: float = 82.0 if shadow_extended else 52.0
	var chunk_idx: int = 0
	for rid: String in mounted_regions:
		var entry = _registered_chunks.get(rid)
		if entry is Dictionary:
			var ed: Dictionary = entry as Dictionary
			var hc = ed["host"]
			if hc != null and is_instance_valid(hc):
				var is_prim: bool = (rid == active_region_id)
				var dist_m: float = 0.0 if is_prim else (_dist_to_rect_px(cam_2d, ed["rect"]) / CANONICAL_PX_PER_M)
				if bool(ed["has_shadows"]):
					hc.set_chunk_shadows_enabled(is_prim or dist_m <= shadow_cutoff_m)
				if bool(ed["has_particles"]):
					hc.set_chunk_particles_enabled(is_prim or dist_m <= 75.0)
				if bool(ed["has_step"]):
					var acc: float = float(_chunk_accum_dt.get(rid, 0.0)) + delta
					var stride: int = 1 if (force_full or is_prim or dist_m <= 56.0) else (4 if dist_m <= 115.0 else 10)
					if stride == 1 or ((_chunk_step_counter + chunk_idx) % stride == 0):
						_chunk_accum_dt[rid] = 0.0
						hc.step(acc, t_now)
					else:
						_chunk_accum_dt[rid] = acc
		chunk_idx += 1

	if region != null:
		CombatRopeFX.sync_sandbox_fx(_sandbox_fx_rig, region, _cb_to_3d_active_local, _cb_ground_y_active_local, CANONICAL_PX_PER_M, t_now)
		RageHD2DRenderer.sync_rig(_rage_fx_rig, self, _cb_to_3d, _cb_ground_y_at, CANONICAL_PX_PER_M, t_now)

	if prompt_overlay != null:
		var ui = director.get("ui") if director != null else null
		var blk: bool = ui != null and ui.is_blocking_gameplay()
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


func _get_biome_mood(rid: String) -> Dictionary:
	match rid:
		"brabant_fens":
			return {"sky_top": Color(0.11, 0.15, 0.27), "sky_horizon": Color(0.28, 0.34, 0.48), "fog_color": Color(0.16, 0.21, 0.31), "sun_energy": 1.12, "sun_color": Color(0.92, 0.92, 0.98), "fog_density": 0.0038, "ambient_energy": 0.36, "sun_rot_deg": Vector3(-46.0, -34.0, 0.0)}
		"wilds", "old_heverlee":
			return {"sky_top": Color(0.16, 0.26, 0.38), "sky_horizon": Color(0.46, 0.56, 0.58), "fog_color": Color(0.36, 0.42, 0.44), "sun_energy": 1.12, "sun_color": Color(1.0, 0.91, 0.76), "fog_density": 0.0028, "ambient_energy": 0.34, "sun_rot_deg": Vector3(-48.0, -34.0, 0.0)}
		"louvain", "meuse_crossroads":
			return {"sky_top": Color(0.24, 0.36, 0.58), "sky_horizon": Color(0.62, 0.66, 0.74), "fog_color": Color(0.50, 0.52, 0.54), "sun_energy": 1.18, "sun_color": Color(1.0, 0.92, 0.78), "fog_density": 0.0020, "ambient_energy": 0.35, "sun_rot_deg": Vector3(-48.0, -34.0, 0.0)}
		_:
			return {"sky_top": Color(0.22, 0.36, 0.58), "sky_horizon": Color(0.60, 0.66, 0.75), "fog_color": Color(0.50, 0.52, 0.54), "sun_energy": 1.18, "sun_color": Color(1.0, 0.92, 0.78), "fog_density": 0.0020, "ambient_energy": 0.34, "sun_rot_deg": Vector3(-48.0, -34.0, 0.0)}


func _sync_environment_and_lights(delta: float, t_now: float, mounted_regions: Dictionary, cam_2d: Vector2) -> void:
	var tgt_sky_top: Color
	var tgt_sky_hor: Color
	var tgt_fog_col: Color
	var tgt_sun_col: Color
	var tgt_sun_e: float
	var tgt_fog_d: float
	var tgt_amb_e: float
	var tgt_sun_rot: Vector3
	var lgain: float = 0.55

	var ui = director.get("ui") if director != null else null
	var wc = GameState.world_clock
	if wc != null and bool(wc.enabled) and (ui == null or str(ui.lighting_mode) == "auto"):
		var prof: Dictionary = wc.get_environment_profile()
		tgt_sky_top = Color(prof["sky_top"])
		tgt_sky_hor = Color(prof["sky_horizon"])
		tgt_fog_col = Color(prof["fog_color"])
		tgt_sun_col = Color(prof["sun_color"])
		tgt_sun_e = float(prof["sun_energy"])
		tgt_fog_d = float(prof["fog_density"])
		tgt_amb_e = float(prof["ambient_energy"])
		tgt_sun_rot = Vector3(prof["sun_rot_deg"])
		lgain = float(prof.get("lantern_gain", 0.55))
	else:
		var src: Dictionary = _mood_target if not _mood_target.is_empty() else _mood_cur
		tgt_sky_top = Color(src["sky_top"])
		tgt_sky_hor = Color(src["sky_horizon"])
		tgt_fog_col = Color(src["fog_color"])
		tgt_sun_col = Color(src["sun_color"])
		tgt_sun_e = float(src["sun_energy"])
		tgt_fog_d = float(src["fog_density"])
		tgt_amb_e = float(src["ambient_energy"])
		tgt_sun_rot = Vector3(src["sun_rot_deg"])

	var a := clampf(delta / 1.5, 0.0, 1.0) if delta > 0.0 else 1.0
	var cur_sky_top: Color = Color(_mood_cur["sky_top"]).lerp(tgt_sky_top, a)
	var cur_sky_hor: Color = Color(_mood_cur["sky_horizon"]).lerp(tgt_sky_hor, a)
	var cur_fog_col: Color = Color(_mood_cur["fog_color"]).lerp(tgt_fog_col, a)
	var cur_sun_col: Color = Color(_mood_cur["sun_color"]).lerp(tgt_sun_col, a)
	var cur_sun_e: float = lerpf(float(_mood_cur["sun_energy"]), tgt_sun_e, a)
	var cur_fog_d: float = lerpf(float(_mood_cur["fog_density"]), tgt_fog_d, a)
	var cur_amb_e: float = lerpf(float(_mood_cur["ambient_energy"]), tgt_amb_e, a)
	var cur_sun_rot: Vector3 = Vector3(_mood_cur["sun_rot_deg"]).lerp(tgt_sun_rot, a)

	_mood_cur["sky_top"] = cur_sky_top
	_mood_cur["sky_horizon"] = cur_sky_hor
	_mood_cur["fog_color"] = cur_fog_col
	_mood_cur["sun_color"] = cur_sun_col
	_mood_cur["sun_energy"] = cur_sun_e
	_mood_cur["fog_density"] = cur_fog_d
	_mood_cur["ambient_energy"] = cur_amb_e
	_mood_cur["sun_rot_deg"] = cur_sun_rot

	if not _env_pack.is_empty():
		var eff_fog_density: float = 0.0 if disable_fog_override else cur_fog_d
		var fog_off_i: int = 1 if disable_fog_override else 0
		# Deadband sky/fog updates so Godot GL Compatibility does not rebake ProceduralSky radiance every frame
		var env_dirty: bool = (
			_mood_applied_fog_off != fog_off_i
			or _color_diff_exceeds(_mood_applied_sky_top, cur_sky_top, 0.003)
			or _color_diff_exceeds(_mood_applied_sky_hor, cur_sky_hor, 0.003)
			or _color_diff_exceeds(_mood_applied_fog_col, cur_fog_col, 0.003)
			or _color_diff_exceeds(_mood_applied_sun_col, cur_sun_col, 0.003)
			or absf(_mood_applied_sun_energy - cur_sun_e) >= 0.004
			or absf(_mood_applied_fog_density - eff_fog_density) >= 0.00015
			or absf(_mood_applied_ambient - cur_amb_e) >= 0.004
			or not _mood_applied_sun_rot.is_finite()
			or (_mood_applied_sun_rot - cur_sun_rot).length_squared() >= 0.0225
		)
		if env_dirty:
			_mood_applied_fog_off = fog_off_i
			_mood_applied_sky_top = cur_sky_top
			_mood_applied_sky_hor = cur_sky_hor
			_mood_applied_fog_col = cur_fog_col
			_mood_applied_sun_col = cur_sun_col
			_mood_applied_sun_rot = cur_sun_rot
			_mood_applied_sun_energy = cur_sun_e
			_mood_applied_fog_density = eff_fog_density
			_mood_applied_ambient = cur_amb_e
			_sky_updates_applied += 1
			HD2DLib.apply_environment_mood(
				_env_pack,
				cur_sky_top,
				cur_sky_hor,
				cur_fog_col,
				cur_sun_e,
				cur_sun_col,
				cur_sun_rot,
				eff_fog_density,
				cur_amb_e
			)
			var env: Environment = _env_pack.get("env")
			if env != null:
				env.fog_enabled = not disable_fog_override
				if disable_fog_override:
					env.fog_density = 0.0
					env.volumetric_fog_enabled = false
		else:
			_sky_updates_skipped += 1

		var sun: DirectionalLight3D = _env_pack.get("sun")
		if sun != null:
			var comp = director.get("companion") if director != null else null
			var flying: bool = comp != null and comp.has_method("is_mounted") and bool(comp.is_mounted())
			var aerial_on: bool = bool(aerial_camera_override.get("active", false))
			var want_sd: float = 240.0 if aerial_on else (88.0 if (flying or wide_vista) else 40.0)
			if not is_equal_approx(sun.directional_shadow_max_distance, want_sd):
				sun.directional_shadow_max_distance = want_sd

	var bulbs_on: bool = lgain > 0.10
	var bulbs_i: int = 1 if bulbs_on else 0
	var bulbs_dirty: bool = (_last_bulbs_on != bulbs_i)
	var gather_lights: bool = lgain > 0.08
	if bulbs_dirty or gather_lights:
		_last_bulbs_on = bulbs_i
		_light_candidates_buf.clear()
		var light_chunk_max_px: float = 58.0 * CANONICAL_PX_PER_M
		for rid: String in mounted_regions:
			var entry = _registered_chunks.get(rid)
			if not (entry is Dictionary):
				continue
			var ed: Dictionary = entry as Dictionary
			if not bool(ed["has_lanterns"]):
				continue
			var near_chunk: bool = (rid == active_region_id) or (_dist_to_rect_px(cam_2d, ed["rect"]) <= light_chunk_max_px)
			if not bulbs_dirty and not near_chunk:
				continue
			var hc = ed["host"]
			if hc == null or not is_instance_valid(hc):
				continue
			var lspecs: Array = hc.get_chunk_lantern_specs_global()
			for ld_v in lspecs:
				var ld: Dictionary = ld_v
				if bulbs_dirty:
					var bulb = ld.get("bulb")
					if bulb is GeometryInstance3D and is_instance_valid(bulb):
						(bulb as GeometryInstance3D).visible = bulbs_on
				if gather_lights and near_chunk:
					ld["energy"] = float(ld.get("base_energy", ld.get("energy", 2.0))) * lgain
					_light_candidates_buf.append(ld)
		if gather_lights:
			HD2DLib.sync_light_pool(_pooled_lights, _light_candidates_buf, _cam_focus, cam_3d, t_now, 46.0, MAX_POOLED_LIGHTS)
			_lights_any_visible = not _light_candidates_buf.is_empty()
		elif _lights_any_visible:
			for lgt: OmniLight3D in _pooled_lights:
				if lgt != null:
					lgt.visible = false
			_lights_any_visible = false
	elif _lights_any_visible:
		for lgt: OmniLight3D in _pooled_lights:
			if lgt != null:
				lgt.visible = false
		_lights_any_visible = false


func set_fog_disabled(disabled: bool) -> void:
	disable_fog_override = disabled
	if not _env_pack.is_empty():
		var env: Environment = _env_pack.get("env")
		if env != null:
			env.fog_enabled = not disabled
			if disabled:
				env.fog_density = 0.0
				env.volumetric_fog_enabled = false


func set_aerial_camera_override(opts: Dictionary) -> void:
	aerial_camera_override = opts.duplicate()
	if cam_3d != null:
		if bool(aerial_camera_override.get("active", false)):
			cam_3d.far = maxf(360.0, float(aerial_camera_override.get("far", 700.0)))
		else:
			cam_3d.far = 360.0


func _sweep_world_chunks_spring_arm(pivot: Vector3, dir_unit: Vector3, max_d: float, shoulder_blend: float) -> Dictionary:
	var best_dist := max_d
	var best_center := max_d
	var total_blocked := 0
	var piv_2d := Vector2(pivot.x * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.x, pivot.z * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.y)
	var end_p := pivot + dir_unit * max_d
	var end_2d := Vector2(end_p.x * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.x, end_p.z * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.y)
	var seg_min2 := Vector2(minf(piv_2d.x, end_2d.x), minf(piv_2d.y, end_2d.y))
	var seg_max2 := Vector2(maxf(piv_2d.x, end_2d.x), maxf(piv_2d.y, end_2d.y))
	var seg_rect := Rect2(seg_min2, seg_max2 - seg_min2).grow(220.0)

	for rid: String in _registered_chunks:
		var entry: Dictionary = _registered_chunks[rid]
		var r_rect: Rect2 = entry["roof_rect"]
		if not r_rect.intersects(seg_rect):
			continue
		var cr_raw = entry.get("chunk_root")
		var crig = entry.get("cam_rig")
		if not is_instance_valid(cr_raw) or not (cr_raw is Node3D) or not is_instance_valid(crig):
			continue
		var cr: Node3D = cr_raw as Node3D
		if not cr.visible:
			continue
		var inv_xf := cr.global_transform.affine_inverse() if cr.is_inside_tree() else cr.transform.affine_inverse()
		var c_scale := maxf(0.01, float(entry["chunk_scale"]))
		var loc_piv := inv_xf * pivot
		var loc_dir := (inv_xf.basis * dir_unit).normalized()
		var loc_max := max_d / c_scale
		var res: Dictionary = crig.sweep_spring_arm_detailed(loc_piv, loc_dir, loc_max, shoulder_blend)
		var d_w := float(res["dist"]) * c_scale
		var c_w := float(res["center_dist"]) * c_scale
		if d_w < best_dist:
			best_dist = d_w
		if c_w < best_center:
			best_center = c_w
		total_blocked += int(res["blocked_rays"])

	return {"dist": best_dist, "center_dist": best_center, "blocked_rays": total_blocked}


func _update_camera(delta: float) -> void:
	if cam_3d == null or director == null or director.get("player") == null:
		return
	if not is_finite(_cam_yaw):
		_cam_yaw = deg_to_rad(default_yaw_deg)
	if not is_finite(_cam_yaw_cur):
		_cam_yaw_cur = _cam_yaw
	if not is_finite(_cam_pitch):
		_cam_pitch = deg_to_rad(default_pitch_deg)
	if not is_finite(_cam_pitch_cur):
		_cam_pitch_cur = _cam_pitch
	if not is_finite(_cam_dist) or _cam_dist <= 0.1:
		_cam_dist = default_dist
	if not is_finite(_cam_dist_cur) or _cam_dist_cur <= 0.1:
		_cam_dist_cur = _cam_dist
	if not _cam_focus.is_finite():
		_cam_focus = Vector3.ZERO
		_cam_snapped = false
	if bool(aerial_camera_override.get("active", false)):
		var p_a: CharacterBody2D = director.get("player")
		var focus2_a: Vector2 = Vector2(aerial_camera_override.get("focus_2d", p_a.position))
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
		cam_3d.far = maxf(360.0, float(aerial_camera_override.get("far", 700.0)))
		cam_3d.position = _cam_focus + Vector3(sin(yaw_rad) * horiz_a, vert_a, cos(yaw_rad) * horiz_a)
		cam_3d.fov = fov_deg
		cam_3d.look_at(_cam_focus, Vector3.UP)
		_cam_snapped = true
		if tilt_mat != null:
			_last_blur_strength = 0.0
			tilt_mat.set_shader_parameter("blur_strength", 0.0)
		return
	var act_hc = _get_active_chunk_host()
	if act_hc != null and act_hc.has_method("get_cutscene_camera_override"):
		var ovr: Dictionary = act_hc.get_cutscene_camera_override()
		if bool(ovr.get("active", false)):
			var cr_raw = act_hc.get("chunk_root_3d") if is_instance_valid(act_hc) else null
			var local_pos: Vector3 = Vector3(ovr.get("pos", Vector3(0.0, 12.0, 18.0)))
			var local_look: Vector3 = Vector3(ovr.get("look_at", Vector3.ZERO))
			var g_pos: Vector3 = local_pos
			var g_look: Vector3 = local_look
			if is_instance_valid(cr_raw) and cr_raw is Node3D:
				var cr: Node3D = cr_raw as Node3D
				g_pos = cr.to_global(local_pos) if cr.is_inside_tree() else (cr.transform * local_pos)
				g_look = cr.to_global(local_look) if cr.is_inside_tree() else (cr.transform * local_look)
			var ovr_fov: float = float(ovr.get("fov", default_fov_deg))
			var ovr_snap: bool = (not _cam_snapped or delta >= 0.95)
			var ovr_a: float = 1.0 if ovr_snap else clampf(delta * 7.5, 0.0, 1.0)
			_cam_focus = g_look if ovr_a >= 0.99 else _cam_focus.lerp(g_look, ovr_a)
			cam_3d.position = g_pos if ovr_a >= 0.99 else cam_3d.position.lerp(g_pos, ovr_a)
			cam_3d.fov = ovr_fov if ovr_snap else lerpf(cam_3d.fov, ovr_fov, ovr_a)
			if cam_3d.position.distance_squared_to(_cam_focus) > 0.001:
				cam_3d.look_at(_cam_focus, Vector3.UP)
			_cam_snapped = true
			return

	var p: CharacterBody2D = director.get("player")
	var ui = director.get("ui")
	var comp = director.get("companion")
	var focus2: Vector2 = p.position
	var focus_y: float = _ground_y_at(focus2) + 0.85
	var dist_mult := 1.0
	if RiverTravel.is_voyage_active():
		var vf3 := RiverBarge3D.get_voyage_focus_3d()
		if vf3.is_finite():
			focus2 = Vector2(RiverTravel.voyage["cur_global_2d"])
			focus_y = vf3.y
			dist_mult = 1.12
	var is_dlg: bool = ui != null and ui.dialogue_active and not ui.cutscene_active

	var perch_fov_boost := 0.0
	if comp != null and comp.has_method("is_mounted") and bool(comp.is_mounted()):
		var fh = comp.get("flight_helper")
		var alt_m: float = float(comp.get_altitude_px()) / CANONICAL_PX_PER_M
		var p_blend: float = float(fh.get("perch_blend")) if fh != null else 0.0
		if fh != null and fh.get("world_altitude_m") != null and bool(fh.get("has_world_altitude")):
			focus_y = float(fh.world_altitude_m) + 0.95 + p_blend * 0.65
		else:
			focus_y = _ground_y_at(focus2) + alt_m + 0.95 + p_blend * 0.65
		var base_mult: float = 1.22 if GameState.active_companion_stage == 3 else 1.34
		dist_mult = base_mult + clampf(alt_m * 0.028, 0.0, 0.48) + p_blend * 0.45
		perch_fov_boost = p_blend * 4.0
	elif is_dlg and region != null and region.last_interacted_pos is Vector2:
		var ipos: Vector2 = region.to_world_2d(region.last_interacted_pos)
		if ipos.is_finite() and ipos.distance_to(focus2) <= 190.0:
			focus2 = focus2.lerp(ipos, 0.45)

	var blocked: bool = ui != null and ui.is_blocking_gameplay()
	if not blocked and (ui == null or not ui.cutscene_active) and delta < 0.95:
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

	var is_dragon_mounted: bool = comp != null and comp.has_method("is_mounted") and bool(comp.is_mounted())
	var rage_b = region.get("rage_bridge") if region != null else null
	var is_rage_riding: bool = rage_b != null and rage_b.has_method("is_driving") and bool(rage_b.is_driving())
	var rage_spd_px: float = 0.0
	if is_rage_riding and rage_b.has_method("get_driven_vehicle_telemetry"):
		var tel: Dictionary = rage_b.get_driven_vehicle_telemetry()
		rage_spd_px = float(tel.get("speed", 0.0))

	var k_t = p.get("knife_timer")
	var d_t = p.get("dodge_timer")
	var is_combat: bool = (k_t != null and float(k_t) > 0.0) or (d_t != null and float(d_t) > 0.0)
	var is_sprinting: bool = Input.is_action_pressed("sprint") and not bool(GameState.carrying_crate) and not is_rage_riding and not is_dragon_mounted

	var base_dist := clampf(_cam_dist, _get_effective_min_dist(), max_dist)
	var ctx_dist_mult := dist_mult
	var ctx_fov_boost := perch_fov_boost
	if is_rage_riding and not is_dragon_mounted:
		var gallop_t := clampf(rage_spd_px / 240.0, 0.0, 1.0)
		ctx_dist_mult *= (1.12 + gallop_t * 0.16)
		ctx_fov_boost += 3.5 + gallop_t * 5.0
	elif is_dragon_mounted:
		var alt_px_d: float = float(comp.get_altitude_px()) if comp.has_method("get_altitude_px") else 0.0
		ctx_fov_boost += 4.0 + clampf(alt_px_d / 180.0, 0.0, 5.0)
	elif is_sprinting:
		ctx_dist_mult *= 1.04
		ctx_fov_boost += 1.8
	elif is_combat:
		ctx_dist_mult *= 0.96
		ctx_fov_boost += 1.2

	var target_dist := clampf(base_dist * (0.68 if is_dlg else ctx_dist_mult), _get_effective_min_dist(), max_dist * (1.65 if is_dragon_mounted else 1.20))

	var want_shoulder := 0.0 if (is_dlg or is_dragon_mounted) else CameraRig.compute_shoulder_blend(base_dist)
	var is_snap: bool = (not _cam_snapped or delta >= 0.95)
	var shoulder_blend: float = _cam_rig.smooth_shoulder_blend(want_shoulder, delta, is_snap)
	over_shoulder_active = shoulder_blend >= 0.45
	if over_shoulder_active != _last_shoulder_mode_flag:
		_last_shoulder_mode_flag = over_shoulder_active
		if prompt_overlay != null:
			prompt_overlay.queue_redraw()

	var base_diorama_fov := minf(default_fov_deg - 2.0, 34.0) if is_dlg else (vista_fov_deg if wide_vista else default_fov_deg)
	var target_fov := clampf(lerpf(base_diorama_fov, CameraRig.SHOULDER_FOV_OUTDOOR_DEG, shoulder_blend) + ctx_fov_boost, 28.0, 64.0)

	var p3_raw := _to_3d(focus2, focus_y)
	var allow_lead := (not is_dlg) and (not blocked)
	var lead_cap := 0.92 if is_rage_riding else (1.15 if is_dragon_mounted else -1.0)
	var lead_v := _cam_rig.compute_velocity_lead(p3_raw, delta, allow_lead, lead_cap)
	var smooth_y := _cam_rig.smooth_pivot_y(focus_y, delta, is_snap)
	var target_focus := Vector3(p3_raw.x, smooth_y + shoulder_blend * 0.28, p3_raw.z) + lead_v

	var focus_rate := lerpf(CameraRig.FOCUS_SMOOTH_RATE, CameraRig.FOCUS_SHOULDER_RATE, shoulder_blend)
	var focus_alpha := 1.0 if is_snap else CameraRig.exp_alpha(focus_rate, delta)
	var ang_alpha := 1.0 if is_snap else CameraRig.exp_alpha(CameraRig.ANGLE_SMOOTH_RATE, delta)

	_cam_focus = target_focus if focus_alpha >= 0.999 else _cam_focus.lerp(target_focus, focus_alpha)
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
			"skip_collision": (not camera_collision_enabled) or is_dragon_mounted or RiverTravel.is_voyage_active(),
			"allow_crane": (not is_dragon_mounted) and (not RiverTravel.is_voyage_active()),
			"sweep_fn": _cb_sweep_world_chunks,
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

	if p.has_method("set_camera_yaw"):
		p.set_camera_yaw(_cam_yaw_cur)
	else:
		p.set("camera_yaw_rad", _cam_yaw_cur)

	if tilt_mat != null:
		var base_blur: float = 1.45 if wide_vista else (2.75 if is_dlg else 2.35)
		var base_band: float = 0.28 if wide_vista else (0.19 if is_dlg else 0.22)
		var want_blur: float = lerpf(base_blur, 0.35, shoulder_blend)
		var want_band: float = lerpf(base_band, 0.42, shoulder_blend)
		if not is_equal_approx(_last_blur_strength, want_blur):
			_last_blur_strength = want_blur
			tilt_mat.set_shader_parameter("blur_strength", want_blur)
		if not is_equal_approx(_last_focus_band, want_band):
			_last_focus_band = want_band
			tilt_mat.set_shader_parameter("focus_band", want_band)


func _sync_player_3d() -> void:
	if director == null or director.get("player") == null or _boy_spr == null:
		return
	var p: CharacterBody2D = director.get("player")
	var act_hc = _get_active_chunk_host()
	var chunk_hides_p: bool = act_hc != null and act_hc.has_method("is_player_hidden_for_cutscene") and bool(act_hc.is_player_hidden_for_cutscene())
	var show_p: bool = p.visible and not bool(p.get("cutscene_hidden")) and not chunk_hides_p
	_boy_spr.visible = show_p
	var gy: float = _ground_y_at(p.position)
	if RiverTravel.is_voyage_active():
		var vb_p3 := RiverBarge3D.get_voyage_boy_pos_3d(Time.get_ticks_msec() * 0.001)
		_boy_spr.position = vb_p3 if vb_p3.is_finite() else _to_3d(p.position, gy)
	else:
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
		_boy_carry_spr.position = _boy_spr.position + right_xz * (off2.x / CANONICAL_PX_PER_M) + Vector3(0.0, maxf(0.12, -off2.y / CANONICAL_PX_PER_M - 0.08), 0.0) + fwd_xz * z_off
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
		_boy_sling_spr.position = _boy_spr.position + right_xz * (soff2.x / CANONICAL_PX_PER_M) + Vector3(0.0, maxf(0.18, -soff2.y / CANONICAL_PX_PER_M - 0.12), 0.0) + fwd_xz * sz_off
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

	CombatRopeFX.sync_player_combat_fx(_combat_fx_rig, p, _boy_spr, gy, _cb_to_3d, CANONICAL_PX_PER_M, _cam_yaw_cur)
	CombatRopeFX.sync_rope_fx(_rope_fx_rig, p, _boy_spr, gy, _cb_to_3d, _cb_ground_y_at, CANONICAL_PX_PER_M)


func _sync_companion_3d(t_now: float) -> void:
	if _dragon_rig.is_empty() or director == null:
		return
	var comp = director.get("companion")
	DragonRig.sync_rig(_dragon_rig, region, assets, comp, _boy_spr, _cb_to_3d, _cb_ground_y_at, CANONICAL_PX_PER_M, _cam_yaw_cur, t_now)


func _project_world_pt(global_p2d: Vector2, extra_y: float = 1.65) -> Variant:
	if cam_3d == null or subviewport == null or not cam_3d.is_inside_tree():
		return null
	if subviewport.size.x < 4 or subviewport.size.y < 4:
		return null
	var w3 := _to_3d(global_p2d, _ground_y_at(global_p2d) + extra_y)
	if cam_3d.is_position_behind(w3):
		return null
	var sp: Vector2 = cam_3d.unproject_position(w3)
	if sp.x < -80.0 or sp.y < -80.0 or sp.x > float(subviewport.size.x) + 80.0 or sp.y > float(subviewport.size.y) + 80.0:
		return null
	return sp


func draw_projected_prompts(canvas: Node2D) -> void:
	if director == null or assets == null or director.get("player") == null:
		return
	var ui = director.get("ui")
	var font: Font = assets.get_ui_font()
	var blocked: bool = ui != null and ui.is_blocking_gameplay()
	var p: CharacterBody2D = director.get("player")

	if not blocked and p.visible and region != null:
		if not region.nearest_interactable.is_empty():
			var npos: Vector2 = region.to_world_2d(Vector2(region.nearest_interactable["pos"]))
			var sp = _project_world_pt(npos, 1.85)
			if sp is Vector2:
				assets.draw_interact_bubble(canvas, sp, "[E] " + str(region.nearest_interactable["name"]), font)
		_draw_projected_barks(canvas, font)

	if not blocked and (ui == null or not ui.cutscene_active):
		var vp_h := float(subviewport.size.y) if subviewport != null and subviewport.size.y > 0 else 720.0
		var vp_w := float(subviewport.size.x) if subviewport != null and subviewport.size.x > 0 else 1280.0
		var comp_m = director.get("companion") if director != null else null
		if comp_m != null and comp_m.has_method("is_mounted") and comp_m.is_mounted():
			var cargo_s := ("  •  Carrying: %s" % str(comp_m.flight_helper.airlift_label)) if not str(comp_m.flight_helper.airlift_label).is_empty() else ""
			var f_txt := "[WASD/ZQSD] Move • [A/Q] Up • [E] Down • [Shift] Boost • [F/RMB] Claw • [R] Flame • [V/LMB] Gust • [U/Space] Land%s" % cargo_s
			var fw := font.get_string_size(f_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var fbox := Rect2(vp_w * 0.5 - (fw + 22.0) * 0.5, vp_h - 70.0, fw + 22.0, 24.0)
			canvas.draw_rect(Rect2(fbox.position + Vector2(1, 2), fbox.size), Color(0.02, 0.02, 0.04, 0.58))
			canvas.draw_rect(fbox, Color(0.11, 0.08, 0.13, 0.90))
			canvas.draw_rect(fbox, Color(0.94, 0.78, 0.34, 0.90), false, 1.4)
			assets.draw_label_shadowed(canvas, Vector2(fbox.position.x + 11.0, fbox.position.y + 16.0), f_txt, font, 11, Color(1.0, 0.92, 0.68), false)
		var cel_lbl: String = SettingsConfigScript.HD2D_CEL_LABELS.get(GameState.hd2d_cel_mode, "Off (PBR)")
		var cam_mode_lbl := "3D SHOULDER" if over_shoulder_active else "HD-2D OPEN WORLD"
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
	if region == null or director == null or director.get("player") == null or assets == null:
		return
	var ppos: Vector2 = (director.get("player") as CharacterBody2D).position
	var shown := 0
	var oc = region.get("organic_crime")
	if oc != null:
		for ag in oc.agents:
			if shown >= 3:
				break
			if not (ag is Dictionary):
				continue
			var bt := float(ag.get("bark_t", 0.0))
			var btxt := str(ag.get("bark", ""))
			if bt <= 0.0 or btxt.is_empty():
				continue
			var apos_loc := Vector2(ag.get("pos", Vector2.ZERO))
			var apos: Vector2 = region.to_world_2d(apos_loc) if region.has_method("to_world_2d") else apos_loc
			if ppos.distance_to(apos) > 290.0:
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
