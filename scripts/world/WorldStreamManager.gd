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
const MIN_DWELL_SEC: float = 3.0

var director: Node = null
var assets = null
var world_host: Node = null

var overworld_root: Node2D = null
var connector_layer: BorderlandConnectorLayer = null
var mounted_regions: Dictionary = {}  # rid -> RegionBase
var _dwell_times: Dictionary = {}  # rid -> float (seconds since mount)
var _mount_queue: Array[String] = []
var _frame_counter: int = 0
var _overworld_active: bool = false
var _connectors_hd2d_built: bool = false
var _rage_open_world_initialized: bool = false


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

	_ensure_connectors_hd2d_built()
	_sync_all_hlod_visibility()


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
		connector_layer.call("set_hlod_region_visible", rid, not mounted_regions.has(rid))


func _is_region_in_cutscene(reg: Node2D) -> bool:
	if director != null and director.player != null and director.player.get("cutscene_hidden") == true:
		return true
	if reg != null and is_instance_valid(reg):
		for flag: String in ["intro_active", "ship_intro_active", "ambush_cutscene_active", "title_bg_mode", "act4_intro_active", "arrival_active", "montage_active", "act4_escape_active", "hatch_anim_active"]:
			if reg.get(flag) == true:
				return true
	if director != null and director.ui != null and director.ui.get("cutscene_active") == true:
		return true
	return false


func _cancel_region_cutscenes(reg: Node2D) -> void:
	if reg == null or not is_instance_valid(reg):
		return
	for flag: String in ["intro_active", "ship_intro_active", "ambush_cutscene_active", "title_bg_mode", "act4_intro_active", "arrival_active", "montage_active", "act4_escape_active", "hatch_anim_active"]:
		if reg.get(flag) == true:
			reg.set(flag, false)


func set_overworld_active(active: bool) -> void:
	_overworld_active = active
	if overworld_root != null:
		overworld_root.visible = active
	for rid: String in mounted_regions.keys():
		var reg: Node2D = mounted_regions[rid]
		if reg != null and is_instance_valid(reg) and reg.has_method("set_colliders_active"):
			reg.set_colliders_active(active and rid == director.current_region_id)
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


func mount_region(rid: String, opts: Dictionary = {}, is_primary: bool = false) -> Node2D:
	if mounted_regions.has(rid):
		var existing: Node2D = mounted_regions[rid]
		if is_instance_valid(existing):
			_sync_hlod_visibility_for_region(rid, true)
			return existing
		mounted_regions.erase(rid)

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

	# Register HD-2D stage in Chunk Mode under persistent HD2DWorldHost with real 3D elevation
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
	_sync_hlod_visibility_for_region(rid, true)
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
	set_overworld_active(true)
	_mount_queue.clear()

	# Cancel any lingering cutscenes and unmount distant stale regions BEFORE entering the target region
	var approx_ppos: Vector2 = Atlas.local_to_global(rid, local_spawn) if local_spawn != Vector2.INF else Atlas.get_region_center_global(rid)
	var stale_rids: Array[String] = []
	for prev_rid: String in mounted_regions.keys():
		if prev_rid != rid:
			_cancel_region_cutscenes(mounted_regions[prev_rid])
			if _dist_to_region_rect(approx_ppos, Atlas.get_region_rect(prev_rid)) > R_EXIT_GROUND:
				stale_rids.append(prev_rid)
	for srid: String in stale_rids:
		unmount_region(srid)

	var reg := mount_region(rid, opts, true)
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

	_apply_overworld_camera_bounds()
	reg.init_sandbox_systems(rid)
	_tag_overworld_walk_portals(reg)
	var rb_act = reg.get("rage_bridge")
	if rb_act != null and rb_act.has_method("set_active_open_world_region"):
		rb_act.set_active_open_world_region(reg, rid)

	if world_host != null:
		world_host.set_active_region(rid, reg)
		if reg.has_method("sync_2d_canvas_for_hd2d"):
			reg.sync_2d_canvas_for_hd2d(world_host.is_stage_visible())
		world_host.snap_camera()

	if connector_layer != null:
		connector_layer.sync_story_gates()

	# Synchronously pre-mount immediate neighbor regions within enter radius
	var ppos: Vector2 = director.player.position if director.player != null else Atlas.get_region_center_global(rid)
	for nrid: String in Atlas.get_regions_in_radius(ppos, R_ENTER_GROUND):
		if nrid != rid and not mounted_regions.has(nrid):
			mount_region(nrid, {}, false)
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

	# 1. Queue newly entered regions (max 1 mounted per frame during live traversal, closest-first)
	for rid: String in Atlas.get_regions_in_radius(stream_focus, r_enter):
		if not mounted_regions.has(rid) and not _mount_queue.has(rid):
			_mount_queue.append(rid)

	if not _mount_queue.is_empty():
		var best_idx: int = 0
		var best_dist: float = INF
		var direct_rid: String = Atlas.get_region_at_global_pos(ppos)
		for qi in range(_mount_queue.size()):
			var qrid: String = _mount_queue[qi]
			if qrid == direct_rid:
				best_idx = qi
				break
			var qd: float = _dist_to_region_rect(stream_focus, Atlas.get_region_rect(qrid))
			if qd < best_dist:
				best_dist = qd
				best_idx = qi
		var next_rid: String = _mount_queue[best_idx]
		_mount_queue.remove_at(best_idx)
		if not mounted_regions.has(next_rid):
			var dist_n := _dist_to_region_rect(stream_focus, Atlas.get_region_rect(next_rid))
			if dist_n <= r_exit:
				mount_region(next_rid, {}, false)

	# 2. Seamless active region crossing check (zero fade, zero reload, zero dismount!)
	# Suppress automatic crossings/banners while active_region is running a cutscene.
	if not _is_region_in_cutscene(director.active_region):
		var containing_rid: String = Atlas.get_region_at_global_pos(ppos)
		if not containing_rid.is_empty() and containing_rid != director.current_region_id and mounted_regions.has(containing_rid):
			_on_seamless_region_crossed(containing_rid)

	# 3. Ring 0 / Ring 1 / Ring 2 simulation & hysteresis unload
	var to_unload: Array[String] = []
	var idx := 0
	for rid: String in mounted_regions.keys():
		var reg: Node2D = mounted_regions[rid]
		if reg == null or not is_instance_valid(reg):
			to_unload.append(rid)
			continue
		_dwell_times[rid] = float(_dwell_times.get(rid, 0.0)) + delta
		var dist_p: float = _dist_to_region_rect(ppos, Atlas.get_region_rect(rid))
		var dist_f: float = _dist_to_region_rect(stream_focus, Atlas.get_region_rect(rid))
		var is_primary: bool = (rid == director.current_region_id)

		if not is_primary and dist_f > r_exit and dist_p > r_exit and float(_dwell_times[rid]) >= MIN_DWELL_SEC:
			to_unload.append(rid)
			continue

		if is_primary or dist_p <= RING0_RADIUS:
			# Ring 0: Full 60Hz simulation & active colliders
			reg.set_colliders_active(true)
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
			reg.update_region_lights(assets.time_elapsed)
		else:
			# Ring 1: Throttled 10Hz staggered simulation, colliders active within 1500px
			reg.set_colliders_active(dist_p <= RING1_COLLIDER_RADIUS)
			if (_frame_counter + idx) % 6 == 0:
				reg.step_region(delta * 6.0)
				reg.update_region_lights(assets.time_elapsed)
		idx += 1

	for urid: String in to_unload:
		unmount_region(urid)

	# Keep camera smoothly tracking player in global 2D space
	if director.camera != null and director.active_region != null and director.active_region.uses_standard_player_movement():
		if not director.ui.dialogue_active and not director.ui.is_item_banner_visible():
			director.camera.position = p.position


func _on_seamless_region_crossed(new_rid: String) -> void:
	var new_reg: Node2D = mounted_regions.get(new_rid)
	if new_reg == null or not is_instance_valid(new_reg):
		return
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
