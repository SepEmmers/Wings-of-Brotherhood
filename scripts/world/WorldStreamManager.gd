class_name WorldStreamManager
extends Node

## Seamless 3-Ring Open-World Streaming Manager for Wings of the Brotherhood.
## Mounts Tier-1 Overworld regions at their canonical WorldAtlasData global 2D offsets,
## manages velocity-lookahead Ring 0 / Ring 1 / Ring 2 hysteresis streaming (max 1 mount/frame
## during live traversal), keeps BorderlandConnectorLayer synced, and seamlessly switches
## active_region / ambience / lighting / map pin / companion.region with zero fade or dismount.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const ConnectorLayerScript := preload("res://scripts/world/BorderlandConnectorLayer.gd")

const PortOfBrugesScript := preload("res://scripts/regions/PortOfBrugesRegion.gd")
const BrugesCityScript := preload("res://scripts/regions/BrugesCityRegion.gd")
const BrugesOutskirtsScript := preload("res://scripts/regions/BrugesOutskirtsRegion.gd")
const SanctuaryScript := preload("res://scripts/regions/SanctuaryRegion.gd")
const FrontierWildsScript := preload("res://scripts/regions/FrontierWildsRegion.gd")
const GhentCityScript := preload("res://scripts/regions/GhentCityRegion.gd")
const BrabantFensScript := preload("res://scripts/regions/BrabantFensRegion.gd")
const LouvainCityScript := preload("res://scripts/regions/LouvainCityRegion.gd")
const OldHeverleeScript := preload("res://scripts/regions/OldHeverleeRegion.gd")
const MeuseCrossroadsScript := preload("res://scripts/regions/MeuseCrossroadsRegion.gd")

const R_ENTER_GROUND: float = 3600.0
const R_EXIT_GROUND: float = 4800.0
const R_ENTER_FLIGHT: float = 5400.0
const R_EXIT_FLIGHT: float = 6800.0
const RING0_RADIUS: float = 950.0
const RING1_COLLIDER_RADIUS: float = 1500.0
const TELEPORT_SYNC_NEIGHBOR_RADIUS: float = 1050.0
const LANDMARK_DISCOVER_RADIUS_GROUND: float = 250.0
const LANDMARK_DISCOVER_RADIUS_FLIGHT: float = 380.0
const MIN_DWELL_SEC: float = 3.0
const CUTSCENE_FLAGS: Array[String] = [
	"intro_active",
	"ship_intro_active",
	"ambush_cutscene_active",
	"title_bg_mode",
	"act4_intro_active",
	"arrival_active",
	"montage_active",
	"act4_escape_active",
	"hatch_anim_active",
]

var director: Node = null
var assets = null
var world_host: Node = null

var overworld_root: Node2D = null
var connector_layer: BorderlandConnectorLayer = null
var mounted_regions: Dictionary = {}  # rid -> RegionBase
var _dwell_times: Dictionary = {}  # rid -> float (seconds since mount)
var _collider_states: Dictionary = {}  # rid -> bool (last applied collider enabled state)
var _hd2d_lights_synced: Dictionary = {}  # rid -> bool (2D lights disabled once under HD-2D)
var _region_rects: Dictionary = {}  # rid -> Rect2 (cached from WorldAtlasData)
var _mount_queue: Array[String] = []
var _pending_hd2d_builds: Array[String] = []  # Stage-2 deferred HD-2D diorama builds
var _unload_buf: Array[String] = []
var _frame_counter: int = 0
var _overworld_active: bool = false
var _connectors_hd2d_built: bool = false
var _rage_open_world_initialized: bool = false
var _last_hd2d_vis: int = -1
var _last_scan_pos: Vector2 = Vector2.INF
var _last_landmark_scan_pos: Vector2 = Vector2.INF
var _landmark_chime_cd: float = 0.0
var _did_unmount_last_step: bool = false
var _last_mount_ms: float = 0.0
var _total_mounts: int = 0


func setup(director_ref: Node, assets_ref, world_host_ref: Node, world_root_2d: Node2D) -> void:
	director = director_ref
	assets = assets_ref
	world_host = world_host_ref

	overworld_root = Node2D.new()
	overworld_root.name = "OverworldRegionsRoot"
	overworld_root.y_sort_enabled = true
	overworld_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	world_root_2d.add_child(overworld_root)
	world_root_2d.move_child(overworld_root, 0)

	connector_layer = ConnectorLayerScript.new()
	connector_layer.name = "BorderlandConnectorLayer"
	overworld_root.add_child(connector_layer)
	connector_layer.setup_2d()
	if connector_layer.has_method("set_director"):
		connector_layer.set_director(director)

	_region_rects.clear()
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		_region_rects[rid] = Atlas.get_region_rect(rid)

	_ensure_connectors_hd2d_built()
	_sync_all_hlod_visibility()


func _get_region_rect(rid: String) -> Rect2:
	if _region_rects.has(rid):
		return _region_rects[rid]
	var r: Rect2 = Atlas.get_region_rect(rid)
	_region_rects[rid] = r
	return r


func get_perf_stats() -> Dictionary:
	return {
		"mounted_count": mounted_regions.size(),
		"queue_len": _mount_queue.size(),
		"pending_hd2d_len": _pending_hd2d_builds.size(),
		"last_mount_ms": _last_mount_ms,
		"total_mounts": _total_mounts,
	}


func _ensure_connectors_hd2d_built() -> void:
	if _connectors_hd2d_built or connector_layer == null or world_host == null:
		return
	var c_root = world_host.get("connectors_root")
	var h_root = world_host.get("hlod_root")
	if c_root is Node3D and h_root is Node3D:
		connector_layer.build_hd2d_connectors_and_skirts(c_root as Node3D, h_root as Node3D)
		_connectors_hd2d_built = true
		_sync_all_hlod_visibility()


func _sync_hlod_visibility_for_region(rid: String, is_mounted: bool) -> void:
	if connector_layer != null and connector_layer.has_method("set_hlod_region_visible"):
		connector_layer.call("set_hlod_region_visible", rid, not is_mounted)


func _sync_all_hlod_visibility() -> void:
	if connector_layer == null or not connector_layer.has_method("set_hlod_region_visible"):
		return
	for rid: String in Atlas.OVERWORLD_REGION_ORDER:
		var has_hd2d: bool = mounted_regions.has(rid) and not _pending_hd2d_builds.has(rid)
		connector_layer.call("set_hlod_region_visible", rid, not has_hd2d)


func _is_region_in_cutscene(reg: Node2D) -> bool:
	if director != null and director.player != null and director.player.get("cutscene_hidden") == true:
		return true
	if reg != null and is_instance_valid(reg):
		for flag: String in CUTSCENE_FLAGS:
			if reg.get(flag) == true:
				return true
	if director != null and director.ui != null and director.ui.get("cutscene_active") == true:
		return true
	return false


func _cancel_region_cutscenes(reg: Node2D) -> void:
	if reg == null or not is_instance_valid(reg):
		return
	for flag: String in CUTSCENE_FLAGS:
		if reg.get(flag) == true:
			reg.set(flag, false)


func _set_region_colliders_cached(rid: String, reg: Node2D, active: bool) -> void:
	if _collider_states.has(rid) and bool(_collider_states[rid]) == active:
		return
	_collider_states[rid] = active
	if reg.has_method("set_colliders_active"):
		reg.set_colliders_active(active)


func set_overworld_active(active: bool) -> void:
	_overworld_active = active
	_collider_states.clear()
	_last_hd2d_vis = -1
	if overworld_root != null:
		overworld_root.visible = active
	for rid: String in mounted_regions:
		var reg: Node2D = mounted_regions[rid]
		if reg != null and is_instance_valid(reg):
			_set_region_colliders_cached(rid, reg, active and rid == director.current_region_id)
	if world_host != null and world_host.has_method("set_overworld_visible"):
		world_host.set_overworld_visible(active)


func is_overworld_active() -> bool:
	return _overworld_active


func _instantiate_overworld_region(rid: String) -> Node2D:
	match rid:
		"bruges": return PortOfBrugesScript.new()
		"bruges_city": return BrugesCityScript.new()
		"outskirts": return BrugesOutskirtsScript.new()
		"sanctuary": return SanctuaryScript.new()
		"wilds": return FrontierWildsScript.new()
		"ghent_city": return GhentCityScript.new()
		"brabant_fens": return BrabantFensScript.new()
		"louvain": return LouvainCityScript.new()
		"old_heverlee": return OldHeverleeScript.new()
		"meuse_crossroads": return MeuseCrossroadsScript.new()
		_:
			push_warning("WorldStreamManager: unknown overworld region '%s'" % rid)
			return null


func _tag_overworld_walk_portals(reg: Node2D) -> void:
	if reg == null or not (reg.get("walk_portals") is Array):
		return
	for wp in reg.walk_portals:
		if not (wp is Dictionary):
			continue
		var pid: String = str(wp.get("id", "")).to_lower()
		var is_interior := (
			"int_" in pid
			or "catacomb" in pid
			or "shrine" in pid
			or "house" in pid
			or "hearth" in pid
			or "door" in pid
			or "culvert" in pid
			or "breach" in pid
		)
		if not is_interior:
			wp["is_open_world_portal"] = true


func _complete_hd2d_chunk_mount(rid: String, reg: Node2D) -> void:
	_pending_hd2d_builds.erase(rid)
	if reg == null or not is_instance_valid(reg):
		return
	var w_off: Vector2 = Atlas.get_region_offset(rid)
	var st = reg.get("hd2d_stage")
	if st != null and world_host != null:
		var c_pos3: Vector3 = Atlas.get_chunk_root_3d_pos(rid)
		if not bool(st.get("is_world_chunk")):
			if st.has_method("on_region_exit"):
				st.on_region_exit()
			var old_cl = st.get("canvas_layer")
			if old_cl is Node and is_instance_valid(old_cl):
				var old_sv = st.get("subviewport")
				if old_sv is SubViewport and is_instance_valid(old_sv):
					(old_sv as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
					(old_sv as SubViewport).size = Vector2i(2, 2)
				(old_cl as Node).queue_free()
				st.set("canvas_layer", null)
				st.set("subviewport", null)
			var meta: Dictionary = Atlas.get_region_meta(rid)
			var b_px: float = float(meta.get("px_per_m", Atlas.CANONICAL_PX_PER_M))
			var b_orig: Vector2 = Vector2(meta.get("local_origin_2d", Vector2.ZERO))
			var c_scale: float = Atlas.get_chunk_scale_factor(rid)
			st.configure_as_world_chunk(world_host, rid, w_off, b_px, b_orig, c_pos3, c_scale)
			st.setup(reg, assets)
		else:
			st.set("chunk_pos_3d", c_pos3)
			var cr = st.get("chunk_root_3d")
			if cr is Node3D and is_instance_valid(cr):
				(cr as Node3D).position = c_pos3
		world_host.register_chunk(rid, reg, st)
	if reg.has_method("sync_2d_canvas_for_hd2d") and world_host != null:
		reg.sync_2d_canvas_for_hd2d(world_host.is_stage_visible())
	_sync_hlod_visibility_for_region(rid, true)


func mount_region(rid: String, opts: Dictionary = {}, is_primary: bool = false, defer_hd2d: bool = false) -> Node2D:
	if mounted_regions.has(rid):
		var existing: Node2D = mounted_regions[rid]
		if is_instance_valid(existing):
			if not defer_hd2d and _pending_hd2d_builds.has(rid):
				_complete_hd2d_chunk_mount(rid, existing)
			elif not _pending_hd2d_builds.has(rid):
				_sync_hlod_visibility_for_region(rid, true)
			return existing
		mounted_regions.erase(rid)
		_pending_hd2d_builds.erase(rid)

	var t0_usec: int = Time.get_ticks_usec()
	var reg := _instantiate_overworld_region(rid)
	if reg == null:
		return null

	var w_off: Vector2 = Atlas.get_region_offset(rid)
	reg.name = "OW_%s" % rid
	reg.world_offset = w_off
	reg.position = w_off
	reg.open_world_mounted = true
	reg.set_meta("open_world_region_id", rid)
	reg.initialize_region(director, assets, director.player, director.ui)
	overworld_root.add_child(reg)

	_tag_overworld_walk_portals(reg)

	var use_deferred_hd2d: bool = defer_hd2d and not is_primary and DisplayServer.get_name() != "headless"
	if not use_deferred_hd2d:
		_complete_hd2d_chunk_mount(rid, reg)
	elif not _pending_hd2d_builds.has(rid):
		_pending_hd2d_builds.append(rid)

	_mount_rage_chunk(rid, reg, w_off)

	if not is_primary:
		# Initialize standby region's NPCs/boats/sandbox safely without clobbering player/camera/cutscene/story state
		var p = director.player
		var saved_ppos: Vector2 = p.position if p != null else Vector2.ZERO
		var saved_pfacing: Vector2 = p.facing if p != null else Vector2.DOWN
		var saved_pvis: bool = p.visible if p != null else true
		var saved_pcan_move: bool = p.can_move if p != null else true
		var saved_pcut_hidden: bool = p != null and p.get("cutscene_hidden") == true
		var saved_pon_ship: bool = p != null and p.get("on_ship") == true
		var saved_cam_pos: Vector2 = director.camera.position if director.camera != null else Vector2.ZERO
		var was_cutscene: bool = _is_region_in_cutscene(director.active_region)
		var saved_ui_cutscene: bool = director.ui != null and director.ui.get("cutscene_active") == true
		var saved_brabant_hatched: bool = GameState.brabant_hatched
		var saved_post_leuven: bool = GameState.post_leuven_flipped
		var saved_book2: bool = GameState.book2_started
		var saved_step: int = GameState.current_step
		var saved_comp_stage: int = GameState.active_companion_stage
		reg.enter_region({"skip_intro": true, "hatched_state": GameState.brabant_hatched, "preserve_player_pos": true})
		_cancel_region_cutscenes(reg)
		GameState.brabant_hatched = saved_brabant_hatched
		GameState.post_leuven_flipped = saved_post_leuven
		GameState.book2_started = saved_book2
		GameState.current_step = saved_step
		GameState.active_companion_stage = saved_comp_stage
		if p != null:
			p.position = saved_ppos
			p.facing = saved_pfacing
			p.visible = saved_pvis
			p.can_move = saved_pcan_move
			p.set("cutscene_hidden", saved_pcut_hidden)
			p.set("on_ship", saved_pon_ship)
		if director.camera != null and was_cutscene:
			director.camera.position = saved_cam_pos
		if director.ui != null:
			if saved_ui_cutscene:
				director.ui.set("cutscene_active", true)
			elif director.ui.get("cutscene_active") == true:
				if director.ui.has_method("set_cinematic_mode"):
					director.ui.set_cinematic_mode(false)
				else:
					director.ui.set("cutscene_active", false)
		_apply_overworld_camera_bounds()
		if reg.get("sandbox_physics") != null:
			reg.sandbox_physics.setup_for_region(reg, rid)
		if reg.get("organic_crime") != null:
			reg.organic_crime.setup_for_region(reg, rid)
		if reg.has_method("sync_2d_canvas_for_hd2d") and world_host != null:
			reg.sync_2d_canvas_for_hd2d(world_host.is_stage_visible())

	mounted_regions[rid] = reg
	_dwell_times[rid] = 0.0
	_collider_states.erase(rid)
	_hd2d_lights_synced.erase(rid)
	if not use_deferred_hd2d:
		_sync_hlod_visibility_for_region(rid, true)
	_last_mount_ms = float(Time.get_ticks_usec() - t0_usec) * 0.001
	_total_mounts += 1
	return reg


func _mount_rage_chunk(rid: String, reg: Node2D, w_off: Vector2) -> void:
	var rb = reg.get("rage_bridge")
	if rb == null or not rb.has_method("mount_region_chunk"):
		return
	if not _rage_open_world_initialized and rb.has_method("setup_open_world"):
		rb.setup_open_world()
		_rage_open_world_initialized = true
	var cols: Array = []
	var sc = reg.get("static_colliders")
	if sc is Array:
		cols = sc
	elif reg.get("solid_rects") is Array:
		cols = reg.get("solid_rects")
	var waters: Array = []
	if reg.has_method("get_water_rects"):
		waters = reg.call("get_water_rects")
	var bridges: Array = []
	if reg.has_method("get_bridge_rects"):
		bridges = reg.call("get_bridge_rects")
	rb.mount_region_chunk(rid, w_off, cols, waters, bridges, reg)


func unmount_region(rid: String) -> void:
	_pending_hd2d_builds.erase(rid)
	_collider_states.erase(rid)
	_hd2d_lights_synced.erase(rid)
	if not mounted_regions.has(rid):
		return
	var reg: Node2D = mounted_regions[rid]
	mounted_regions.erase(rid)
	_dwell_times.erase(rid)
	_sync_hlod_visibility_for_region(rid, false)
	if world_host != null and world_host.has_method("unregister_chunk"):
		world_host.unregister_chunk(rid)
	if reg != null and is_instance_valid(reg):
		var rb = reg.get("rage_bridge")
		if rb != null and rb.has_method("unmount_region_chunk"):
			rb.unmount_region_chunk(rid)
		if reg.has_method("release_static_ground_chunks"):
			reg.release_static_ground_chunks()
		reg.exit_region()
		if reg.get_parent() != null:
			reg.get_parent().remove_child(reg)
		reg.queue_free()


func teleport_to_region(rid: String, local_spawn: Vector2, opts: Dictionary = {}) -> Node2D:
	_ensure_connectors_hd2d_built()
	_mount_queue.clear()
	_last_scan_pos = Vector2.INF
	_last_landmark_scan_pos = Vector2.INF
	_did_unmount_last_step = false

	# Cancel any lingering cutscenes and unmount distant stale regions BEFORE entering the target region.
	# On hard teleports, prune regions beyond R_ENTER_GROUND so distant cities don't linger in RAM/draw calls.
	var approx_ppos: Vector2 = Atlas.local_to_global(rid, local_spawn) if local_spawn != Vector2.INF else Atlas.get_region_center_global(rid)
	var stale_rids: Array[String] = []
	for prev_rid: String in mounted_regions:
		if prev_rid != rid:
			_cancel_region_cutscenes(mounted_regions[prev_rid])
			if _dist_to_region_rect(approx_ppos, _get_region_rect(prev_rid)) > R_ENTER_GROUND:
				stale_rids.append(prev_rid)
	for srid: String in stale_rids:
		unmount_region(srid)

	var reg := mount_region(rid, opts, true, false)
	if reg == null:
		return null

	director.active_region = reg
	director.current_region_id = rid
	reg.portal_cooldown = 0.85

	var enter_opts: Dictionary = opts.duplicate()
	if local_spawn != Vector2.INF and not enter_opts.has("spawn"):
		enter_opts["spawn"] = local_spawn
	reg.enter_region(enter_opts)

	# Respect cutscene placement & hidden flags written by enter_region(opts)!
	# All Tier-1 overworld regions call set_player_local_pos() (already global 2D coords),
	# so never double-add world_offset or clobber cutscene_hidden / ship placement.
	var in_cutscene: bool = _is_region_in_cutscene(reg)
	var on_ship: bool = director.player != null and director.player.get("on_ship") == true
	if director.player != null and not in_cutscene and not on_ship:
		if local_spawn != Vector2.INF and not bool(enter_opts.get("preserve_player_pos", false)):
			director.player.position = Atlas.local_to_global(rid, local_spawn)
		if director.camera != null:
			director.camera.position = director.player.position
			director.camera.offset = Vector2.ZERO
			director.camera.reset_smoothing()

	_apply_overworld_camera_bounds()
	reg.init_sandbox_systems(rid)
	_tag_overworld_walk_portals(reg)
	var rb_act = reg.get("rage_bridge")
	if rb_act != null and rb_act.has_method("set_active_open_world_region"):
		rb_act.set_active_open_world_region(reg, rid)

	if world_host != null:
		world_host.set_active_region(rid, reg)
	set_overworld_active(true)
	if world_host != null:
		if reg.has_method("sync_2d_canvas_for_hd2d"):
			reg.sync_2d_canvas_for_hd2d(world_host.is_stage_visible())
		world_host.snap_camera()

	if connector_layer != null:
		connector_layer.sync_story_gates()

	# Synchronously pre-mount immediate border-adjacent neighbors (<= 1050px) so seams are seamless,
	# and queue farther Ring-1 neighbors to stream smoothly at 1 stage/frame without teleport hitches.
	var ppos: Vector2 = director.player.position if director.player != null else Atlas.get_region_center_global(rid)
	for nrid: String in Atlas.get_regions_in_radius(ppos, R_ENTER_GROUND):
		if nrid != rid and not mounted_regions.has(nrid):
			if _dist_to_region_rect(ppos, _get_region_rect(nrid)) <= TELEPORT_SYNC_NEIGHBOR_RADIUS:
				mount_region(nrid, {}, false, false)
			elif not _mount_queue.has(nrid):
				_mount_queue.append(nrid)
	_sync_all_hlod_visibility()

	return reg


func _apply_overworld_camera_bounds() -> void:
	if director == null or director.camera == null:
		return
	var fb: Rect2 = Atlas.OVERWORLD_FLIGHT_BOUNDS
	director.camera.limit_left = int(fb.position.x)
	director.camera.limit_top = int(fb.position.y)
	director.camera.limit_right = int(fb.end.x)
	director.camera.limit_bottom = int(fb.end.y)


func _dist_to_region_rect(p: Vector2, r: Rect2) -> float:
	var cx := clampf(p.x, r.position.x, r.end.x)
	var cy := clampf(p.y, r.position.y, r.end.y)
	return p.distance_to(Vector2(cx, cy))


func step(delta: float) -> void:
	if not _overworld_active or director == null or director.player == null:
		return
	_frame_counter += 1
	if connector_layer != null and (_frame_counter % 30 == 0):
		connector_layer.sync_story_gates()

	var p: CharacterBody2D = director.player
	var ppos: Vector2 = p.position
	var comp = director.companion
	var is_flying: bool = comp != null and comp.has_method("is_mounted") and bool(comp.is_mounted())
	var is_driving: bool = director.active_region != null and director.active_region.has_method("is_rage_driving") and bool(director.active_region.is_rage_driving())

	var lookahead_s: float = 2.0 if is_flying else (1.2 if is_driving else 0.4)
	var stream_focus: Vector2 = ppos + (p.velocity * lookahead_s).limit_length(1600.0)
	var r_enter: float = R_ENTER_FLIGHT if is_flying else R_ENTER_GROUND
	var r_exit: float = R_EXIT_FLIGHT if is_flying else R_EXIT_GROUND

	var direct_rid: String = Atlas.get_region_at_global_pos(ppos)

	# 1. Queue newly entered regions (throttled when idle, immediate on movement > 32px)
	if not _last_scan_pos.is_finite() or ppos.distance_squared_to(_last_scan_pos) > 1024.0 or (_frame_counter & 3) == 0:
		_last_scan_pos = ppos
		for rid: String in Atlas.get_regions_in_radius(stream_focus, r_enter):
			if not mounted_regions.has(rid) and not _mount_queue.has(rid):
				_mount_queue.append(rid)

	# Flush Stage-2 HD-2D build immediately if player is already inside that region
	var did_stream_work: bool = false
	if not direct_rid.is_empty() and _pending_hd2d_builds.has(direct_rid) and mounted_regions.has(direct_rid):
		_complete_hd2d_chunk_mount(direct_rid, mounted_regions[direct_rid])
		did_stream_work = true

	# Time-sliced streaming budget: max 1 Stage-2 HD-2D build OR 1 Stage-1 mount per frame,
	# and avoid stacking a background mount immediately after a frame that unloaded regions.
	if not did_stream_work and not _pending_hd2d_builds.is_empty() and not _did_unmount_last_step:
		var best_p_idx: int = 0
		var best_p_dist: float = INF
		for pi in range(_pending_hd2d_builds.size()):
			var prid: String = _pending_hd2d_builds[pi]
			var pd: float = _dist_to_region_rect(stream_focus, _get_region_rect(prid))
			if pd < best_p_dist:
				best_p_dist = pd
				best_p_idx = pi
		var next_prid: String = _pending_hd2d_builds[best_p_idx]
		if mounted_regions.has(next_prid):
			_complete_hd2d_chunk_mount(next_prid, mounted_regions[next_prid])
			did_stream_work = true
		else:
			_pending_hd2d_builds.remove_at(best_p_idx)

	if not did_stream_work and not _mount_queue.is_empty():
		var best_idx: int = 0
		var best_dist: float = INF
		var urgent_direct: bool = false
		for qi in range(_mount_queue.size()):
			var qrid: String = _mount_queue[qi]
			if qrid == direct_rid:
				best_idx = qi
				urgent_direct = true
				break
			var qd: float = _dist_to_region_rect(stream_focus, _get_region_rect(qrid))
			if qd < best_dist:
				best_dist = qd
				best_idx = qi
		if urgent_direct or not _did_unmount_last_step:
			var next_rid: String = _mount_queue[best_idx]
			_mount_queue.remove_at(best_idx)
			if not mounted_regions.has(next_rid):
				var dist_n := _dist_to_region_rect(stream_focus, _get_region_rect(next_rid))
				if urgent_direct or dist_n <= r_exit:
					# Urgent direct region mounts synchronously; distant lookahead splits HD-2D build to next frame
					var defer_3d: bool = not urgent_direct and dist_n > RING0_RADIUS
					mount_region(next_rid, {}, false, defer_3d)

	# 2. Seamless active region crossing check (zero fade, zero reload, zero dismount!)
	# Suppress automatic crossings/banners while active_region is running a cutscene.
	if not _is_region_in_cutscene(director.active_region):
		if not direct_rid.is_empty() and direct_rid != director.current_region_id and mounted_regions.has(direct_rid):
			_on_seamless_region_crossed(direct_rid)
		_step_borderland_landmark_discovery(delta, ppos, is_flying)

	if connector_layer != null and connector_layer.has_method("step_wayside_stops"):
		connector_layer.step_wayside_stops(delta, director)

	# 3. Ring 0 / Ring 1 / Ring 2 simulation & hysteresis unload
	var hd2d_vis: bool = world_host != null and world_host.is_stage_visible()
	var hd2d_vis_i: int = 1 if hd2d_vis else 0
	if _last_hd2d_vis != hd2d_vis_i:
		_last_hd2d_vis = hd2d_vis_i
		_hd2d_lights_synced.clear()

	_unload_buf.clear()
	var idx := 0
	for rid: String in mounted_regions:
		var reg: Node2D = mounted_regions[rid]
		if reg == null or not is_instance_valid(reg):
			_unload_buf.append(rid)
			continue
		_dwell_times[rid] = float(_dwell_times.get(rid, 0.0)) + delta
		var r_rect: Rect2 = _get_region_rect(rid)
		var dist_p: float = _dist_to_region_rect(ppos, r_rect)
		var dist_f: float = _dist_to_region_rect(stream_focus, r_rect)
		var is_primary: bool = (rid == director.current_region_id)

		if not is_primary and dist_f > r_exit and dist_p > r_exit and float(_dwell_times[rid]) >= MIN_DWELL_SEC:
			_unload_buf.append(rid)
			continue

		if is_primary or dist_p <= RING0_RADIUS:
			# Ring 0: Full 60Hz simulation & active colliders
			_set_region_colliders_cached(rid, reg, true)
			if reg.uses_standard_player_movement():
				reg.sandbox_physics.step(delta, reg)
				reg.organic_crime.step(delta, reg)
				if is_primary and reg.rage_bridge != null:
					reg.rage_bridge.step(delta, mounted_regions)
			reg.step_region(delta)
			if is_primary and reg.uses_standard_player_movement():
				reg.sync_npc_colliders()
				SoundManager.current_surface = reg.get_surface_at(reg.get_player_local_pos())
				reg.update_nearest_interactable(reg.get_player_local_pos())
				reg.step_walk_portals(delta)
			if not hd2d_vis or not bool(_hd2d_lights_synced.get(rid, false)):
				reg.update_region_lights(assets.time_elapsed)
				if hd2d_vis:
					_hd2d_lights_synced[rid] = true
		else:
			# Ring 1: Throttled 10Hz staggered simulation, colliders active within 1500px
			_set_region_colliders_cached(rid, reg, dist_p <= RING1_COLLIDER_RADIUS)
			if (_frame_counter + idx) % 6 == 0:
				reg.step_region(delta * 6.0)
				if not hd2d_vis or not bool(_hd2d_lights_synced.get(rid, false)):
					reg.update_region_lights(assets.time_elapsed)
					if hd2d_vis:
						_hd2d_lights_synced[rid] = true
		idx += 1

	_did_unmount_last_step = not _unload_buf.is_empty()
	if _did_unmount_last_step:
		for urid: String in _unload_buf:
			unmount_region(urid)
		_unload_buf.clear()

	# Keep camera smoothly tracking player in global 2D space
	if director.camera != null and director.active_region != null and director.active_region.uses_standard_player_movement():
		if not director.ui.dialogue_active and not director.ui.is_item_banner_visible():
			director.camera.position = p.position


func _step_borderland_landmark_discovery(delta: float, ppos: Vector2, is_flying: bool) -> void:
	_landmark_chime_cd = maxf(0.0, _landmark_chime_cd - delta)
	if _last_landmark_scan_pos.is_finite() and ppos.distance_squared_to(_last_landmark_scan_pos) < 576.0 and (_frame_counter & 7) != 0:
		return
	_last_landmark_scan_pos = ppos
	var rad: float = LANDMARK_DISCOVER_RADIUS_FLIGHT if is_flying else LANDMARK_DISCOVER_RADIUS_GROUND
	var rad_sq: float = rad * rad
	var newly_found: bool = false
	for lm: Dictionary in Atlas.BORDERLAND_LANDMARKS:
		var lid: String = str(lm.get("id", ""))
		if lid.is_empty() or GameState.is_landmark_discovered(lid):
			continue
		var lp: Vector2 = Vector2(lm["pos"])
		if ppos.distance_squared_to(lp) <= rad_sq:
			if GameState.discover_landmark(lid):
				newly_found = true
	if newly_found:
		# Purely diegetic audio cue (parchment scratch + soft distant bell/chime) — zero non-diegetic text toast!
		if _landmark_chime_cd <= 0.0:
			SoundManager.play_journal()
			SoundManager.play_chime()
			_landmark_chime_cd = 1.6
		if director != null and director.ui != null and director.ui.map_panel != null and director.ui.map_panel.visible:
			director.ui.map_panel.refresh()


func _on_seamless_region_crossed(new_rid: String) -> void:
	var new_reg: Node2D = mounted_regions.get(new_rid)
	if new_reg == null or not is_instance_valid(new_reg):
		return
	if _pending_hd2d_builds.has(new_rid):
		_complete_hd2d_chunk_mount(new_rid, new_reg)
	director.current_region_id = new_rid
	director.active_region = new_reg
	if director.companion != null:
		director.companion.region = new_reg
	if world_host != null and world_host.has_method("set_active_region"):
		world_host.set_active_region(new_rid, new_reg)
	var rb_new = new_reg.get("rage_bridge")
	if rb_new != null and rb_new.has_method("set_active_open_world_region"):
		rb_new.set_active_open_world_region(new_reg, new_rid)
	GameState.unlock_realm_node(new_rid)
	var meta: Dictionary = Atlas.get_region_meta(new_rid)
	var title: String = str(meta.get("display_name", new_rid)).to_upper()
	var sub: String = str(meta.get("banner_sub", ""))
	if director.ui != null:
		if not _is_region_in_cutscene(new_reg) and director.ui.has_method("play_border_transition"):
			director.ui.play_border_transition(title, sub)
		if director.ui.map_panel != null and director.ui.map_panel.has_method("set_player_global_location"):
			director.ui.map_panel.set_player_global_location(director.player.position, new_rid)
		else:
			director.ui.update_world_map_state(new_rid, new_reg.get_player_local_pos())
