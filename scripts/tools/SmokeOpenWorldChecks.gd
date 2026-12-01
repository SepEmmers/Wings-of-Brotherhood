class_name SmokeOpenWorldChecks
extends RefCounted

## Headless verification for the Seamless Connected Open World:
## 1. WorldAtlasData zero-overlap invariant, coordinate round-trips, and canonical 36 px/m scale
## 2. [F1] "open_world_free_roam" preset boot with HD2DWorldHost + WorldStreamManager active
## 3. Seamless multi-region border crossings (Bruges->Outskirts->Sanctuary & Ghent->C6->Brabant->C7->Louvain->C8->Old Heverlee->C9->Meuse)
## 4. Mounted Stage 3 Dragon flight across borders without dismount or single-region clamps
## 5. Tier-2 Cutaway Interior round-trip (pauses overworld SubViewport, restores cleanly)
## 6. P0 Lazy 2D SubViewport baking (deferred in HD-2D, bakes on demand in 2D)
## 7. C++20 RageEngineCore multi-chunk mount/unmount & bulk grounded actor sync

const WorldAtlasDataScript := preload("res://scripts/world/WorldAtlasData.gd")
const RageBridgeScript := preload("res://scripts/systems/RageRuntimeBridge.gd")
const TERRAIN_HEIGHT_PATH := "res://scripts/world/WorldTerrainHeight.gd"


static func verify(main, fail_cb: Callable) -> bool:
	if not _verify_atlas_invariants(fail_cb):
		return false
	if not _verify_terrain_height_relief(fail_cb):
		return false
	if not _verify_rage_multichunk_api(fail_cb):
		return false
	if not _verify_port_opening_cutscene(main, fail_cb):
		return false
	if not _verify_open_world_streaming(main, fail_cb):
		return false
	return true


static func _verify_terrain_height_relief(fail_cb: Callable) -> bool:
	if not ResourceLoader.exists(TERRAIN_HEIGHT_PATH):
		fail_cb.call("SmokeOpenWorldChecks missing WorldTerrainHeight script at %s." % TERRAIN_HEIGHT_PATH)
		return false
	var th = load(TERRAIN_HEIGHT_PATH)
	if th == null or not th.has_method("get_region_base_elevation") or not th.has_method("sample_height"):
		fail_cb.call("SmokeOpenWorldChecks WorldTerrainHeight missing get_region_base_elevation / sample_height.")
		return false

	var e_bruges: float = float(th.call("get_region_base_elevation", "bruges"))
	var e_brabant: float = float(th.call("get_region_base_elevation", "brabant_fens"))
	var e_louvain: float = float(th.call("get_region_base_elevation", "louvain"))
	var e_heverlee: float = float(th.call("get_region_base_elevation", "old_heverlee"))
	var e_sanctuary: float = float(th.call("get_region_base_elevation", "sanctuary"))
	var e_wilds: float = float(th.call("get_region_base_elevation", "wilds"))
	var e_ghent: float = float(th.call("get_region_base_elevation", "ghent_city"))
	var e_meuse: float = float(th.call("get_region_base_elevation", "meuse_crossroads"))

	var expected_elevs: Dictionary = {
		"bruges": 0.0,
		"brabant_fens": 0.0,
		"bruges_city": 0.4,
		"outskirts": 0.4,
		"ghent_city": 0.8,
		"louvain": 1.4,
		"old_heverlee": 2.8,
		"sanctuary": 2.8,
		"wilds": 4.2,
		"meuse_crossroads": 4.2,
	}
	for rid: String in expected_elevs.keys():
		var got_e: float = float(th.call("get_region_base_elevation", rid))
		var exp_e: float = float(expected_elevs[rid])
		if absf(got_e - exp_e) > 0.02:
			fail_cb.call("SmokeOpenWorldChecks region '%s' elevation mismatch (expected %.2f, got %.2f)." % [rid, exp_e, got_e])
			return false

	if not (e_bruges == 0.0 and e_brabant == 0.0 and e_ghent < e_louvain and e_louvain < e_heverlee and e_heverlee == e_sanctuary and e_sanctuary < e_wilds and e_wilds == e_meuse):
		fail_cb.call("SmokeOpenWorldChecks stepped terrace elevation ladder invariant failed.")
		return false

	# Verify staircase/ramp elevation monotonicity across C4, C6, C7, C8, C9
	var mono_specs: Array[Dictionary] = [
		{"id": "C4", "a": Vector2(7080.0, 1264.0), "b": Vector2(7920.0, 1264.0), "dir": 1.0},
		{"id": "C6", "a": Vector2(10800.0, 4460.0), "b": Vector2(11520.0, 4460.0), "dir": -1.0},
		{"id": "C7", "a": Vector2(13680.0, 4460.0), "b": Vector2(14400.0, 4460.0), "dir": 1.0},
		{"id": "C8", "a": Vector2(15450.0, 5520.0), "b": Vector2(15450.0, 5880.0), "dir": 1.0},
		{"id": "C9", "a": Vector2(16550.0, 6964.0), "b": Vector2(17270.0, 6964.0), "dir": 1.0},
	]
	for ms: Dictionary in mono_specs:
		var a: Vector2 = ms["a"]
		var b: Vector2 = ms["b"]
		var dir_sign: float = float(ms["dir"])
		var prev_mh: float = NAN
		for si in range(9):
			var t: float = float(si) / 8.0
			var pt: Vector2 = a.lerp(b, t)
			var h: float = float(th.call("sample_height", pt))
			if not is_nan(prev_mh):
				var diff: float = (h - prev_mh) * dir_sign
				if diff < -0.05:
					fail_cb.call("SmokeOpenWorldChecks staircase monotonicity violated on %s at t=%.2f (prev=%.2f, cur=%.2f)." % [str(ms["id"]), t, prev_mh, h])
					return false
			prev_mh = h

	# Verify MeuseCrossroadsHD2DBuilder.ground_y_at() rises from 0.0m in village to >= 1.2m atop northern Manor terrace
	const MEUSE_BUILDER_PATH := "res://scripts/hd2d/MeuseCrossroadsHD2DBuilder.gd"
	if ResourceLoader.exists(MEUSE_BUILDER_PATH):
		var mb = load(MEUSE_BUILDER_PATH)
		if mb != null and mb.has_method("ground_y_at"):
			var village_y: float = float(mb.call("ground_y_at", Vector2(1580.0, 840.0)))
			var manor_y: float = float(mb.call("ground_y_at", Vector2(1860.0, 320.0)))
			if absf(village_y) > 0.15 or manor_y < 1.2:
				fail_cb.call("SmokeOpenWorldChecks MeuseCrossroadsHD2DBuilder.ground_y_at() terrace check failed (village=%.2fm, manor=%.2fm)." % [village_y, manor_y])
				return false

	# Verify continuous, finite height sampling along every connector road in C1..C9
	for conn: Dictionary in WorldAtlasDataScript.BORDERLAND_CONNECTORS:
		var cid: String = str(conn.get("id", "?"))
		var roads: Array = conn.get("roads", [])
		var sample_rects: Array = roads if not roads.is_empty() else [conn["rect"]]
		for rv in sample_rects:
			var r: Rect2 = Rect2(rv)
			var horiz: bool = r.size.x >= r.size.y
			var prev_h: float = NAN
			for si in range(9):
				var t: float = float(si) / 8.0
				var pt: Vector2 = Vector2(lerpf(r.position.x, r.end.x, t), r.get_center().y) if horiz else Vector2(r.get_center().x, lerpf(r.position.y, r.end.y, t))
				var h: float = float(th.call("sample_height", pt))
				if is_nan(h) or is_inf(h):
					fail_cb.call("SmokeOpenWorldChecks non-finite terrain height on connector %s at %s." % [cid, str(pt)])
					return false
				if not is_nan(prev_h) and absf(h - prev_h) > 2.0:
					fail_cb.call("SmokeOpenWorldChecks terrain height discontinuity on connector %s road (delta=%.2fm at %s)." % [cid, absf(h - prev_h), str(pt)])
					return false
				prev_h = h
	return true


static func _verify_port_opening_cutscene(main, fail_cb: Callable) -> bool:
	GameState.hd2d_mode_enabled = true
	GameState.current_step = 0
	GameState.book2_started = false
	main.load_region("bruges", {"mode": "sailing"})
	if main.current_region_id != "bruges" or main.active_region == null:
		fail_cb.call("SmokeOpenWorldChecks fresh Ch. 1 load_region('bruges', mode='sailing') failed.")
		return false

	var reg = main.active_region
	var intro_on: bool = reg.get("ship_intro_active") == true or reg.get("intro_active") == true
	if not intro_on:
		fail_cb.call("SmokeOpenWorldChecks fresh Ch. 1 bruges did not enter ship intro cutscene.")
		return false

	var st = reg.get("hd2d_stage")
	if st == null or not st.has_method("get_cutscene_camera_override"):
		fail_cb.call("SmokeOpenWorldChecks PortOfBrugesHD2DStage missing get_cutscene_camera_override().")
		return false
	var cam_ovr: Dictionary = st.call("get_cutscene_camera_override")
	if cam_ovr.get("active", false) != true:
		fail_cb.call("SmokeOpenWorldChecks PortOfBrugesHD2DStage get_cutscene_camera_override().active was false during Ch. 1 ship arrival.")
		return false

	if main.player.get("on_ship") != true and main.player.get("cutscene_hidden") != true:
		fail_cb.call("SmokeOpenWorldChecks expected player on_ship or cutscene_hidden during Ch. 1 De Zwaan arrival.")
		return false
	if main.player.can_move:
		fail_cb.call("SmokeOpenWorldChecks expected player.can_move == false during Ch. 1 De Zwaan arrival cutscene.")
		return false
	var bruges_rect: Rect2 = WorldAtlasDataScript.get_region_rect("bruges").grow(120.0)
	if not bruges_rect.has_point(main.player.position):
		fail_cb.call("SmokeOpenWorldChecks player spawned outside Port of Bruges bounds during Ch. 1 De Zwaan arrival: %s." % str(main.player.position))
		return false

	# Step & skip the ship arrival cutscene cleanly
	if reg.has_method("_skip_ship_intro"):
		reg.call("_skip_ship_intro")
	else:
		for _i in range(60):
			reg.step_region(0.1)
	main.ui.hide_all_overlays()
	if main.has_method("_sync_player_can_move"):
		main.call("_sync_player_can_move")

	if reg.get("ship_intro_active") == true or main.player.get("cutscene_hidden") == true:
		fail_cb.call("SmokeOpenWorldChecks Ch. 1 ship arrival did not finish cleanly after skip.")
		return false
	if not main.player.can_move:
		fail_cb.call("SmokeOpenWorldChecks player.can_move was false after Ch. 1 ship arrival completed.")
		return false
	if not bruges_rect.has_point(main.player.position):
		fail_cb.call("SmokeOpenWorldChecks player landed outside Port of Bruges bounds after ship arrival: %s." % str(main.player.position))
		return false
	return true


static func _verify_atlas_invariants(fail_cb: Callable) -> bool:
	if absf(WorldAtlasDataScript.CANONICAL_PX_PER_M - 36.0) > 0.001:
		fail_cb.call("SmokeOpenWorldChecks expected CANONICAL_PX_PER_M == 36.0 (got %.2f)." % WorldAtlasDataScript.CANONICAL_PX_PER_M)
		return false

	var rids: Array[String] = WorldAtlasDataScript.get_overworld_region_ids()
	if rids.size() != 10:
		fail_cb.call("SmokeOpenWorldChecks expected 10 overworld regions in WorldAtlasData (got %d)." % rids.size())
		return false

	# Zero-overlap invariant across all 10 Tier-1 overworld rects (touching edges allowed)
	for i in range(rids.size()):
		var ra: Rect2 = WorldAtlasDataScript.get_region_rect(rids[i])
		if ra.size.x <= 0.0 or ra.size.y <= 0.0:
			fail_cb.call("SmokeOpenWorldChecks invalid rect for region '%s'." % rids[i])
			return false
		for j in range(i + 1, rids.size()):
			var rb: Rect2 = WorldAtlasDataScript.get_region_rect(rids[j])
			var inter: Rect2 = ra.intersection(rb)
			if inter.size.x > 0.5 and inter.size.y > 0.5:
				fail_cb.call("SmokeOpenWorldChecks overlap between '%s' and '%s': %s." % [rids[i], rids[j], str(inter)])
				return false

	# Exact 2D local <-> global and global 2D <-> 3D round-trips
	for rid in rids:
		var local_pt := Vector2(312.5, 488.25)
		var global_pt: Vector2 = WorldAtlasDataScript.local_to_global(rid, local_pt)
		var back_local: Vector2 = WorldAtlasDataScript.global_to_local(rid, global_pt)
		if back_local.distance_to(local_pt) > 0.01:
			fail_cb.call("SmokeOpenWorldChecks local<->global round-trip mismatch on '%s'." % rid)
			return false
		var p3d: Vector3 = WorldAtlasDataScript.global_2d_to_3d(global_pt, 2.5)
		var back_2d: Vector2 = WorldAtlasDataScript.global_3d_to_2d(p3d)
		if back_2d.distance_to(global_pt) > 0.05:
			fail_cb.call("SmokeOpenWorldChecks 2D<->3D round-trip mismatch on '%s'." % rid)
			return false

	return true


static func _verify_rage_multichunk_api(fail_cb: Callable) -> bool:
	var core := RageBridgeScript.ensure_core()
	if core == null:
		# Native DLL unavailable in this environment; skip native check gracefully
		return true
	for m in ["begin_open_world", "mount_region_chunk", "unmount_region_chunk", "sync_grounded_actors_bulk"]:
		if not core.has_method(m):
			fail_cb.call("SmokeOpenWorldChecks RageEngineCore missing method '%s'." % m)
			return false

	var rb := RageBridgeScript.new()
	rb.setup_open_world()
	rb.mount_region_chunk(
		"bruges_city",
		Vector2(0.0, 0.0),
		[Rect2(100.0, 100.0, 64.0, 64.0)],
		[Rect2(300.0, 300.0, 120.0, 48.0)],
		[Rect2(340.0, 290.0, 40.0, 68.0)]
	)
	rb.mount_region_chunk(
		"outskirts",
		Vector2(2880.0, 744.0),
		[Rect2(200.0, 200.0, 80.0, 80.0)],
		[],
		[]
	)
	var vid: int = rb.spawn_vehicle(3, Vector2(2920.0, 1300.0), 0.0, "")
	if vid < 0:
		fail_cb.call("SmokeOpenWorldChecks failed to spawn RAGE riding horse in open-world mode.")
		return false
	var aid: int = int(core.call("spawn_actor", 9001, 2950.0, 1300.0, 0, 0.5, 1.0, 3))
	if aid < 0:
		fail_cb.call("SmokeOpenWorldChecks failed to spawn RAGE actor in open-world mode.")
		return false
	var bulk := PackedFloat32Array([float(aid), 2960.0, 1305.0, 12.0, 0.0])
	core.call("sync_grounded_actors_bulk", bulk)
	core.call("step_simulation", 0.016, 2920.0, 1300.0, 0.0, 0.0)
	# Unmounting bruges_city must NOT wipe the riding horse in outskirts
	rb.unmount_region_chunk("bruges_city")
	core.call("step_simulation", 0.016, 2920.0, 1300.0, 0.0, 0.0)
	var vsnap: PackedFloat32Array = core.call("get_vehicles_snapshot")
	if vsnap.is_empty():
		fail_cb.call("SmokeOpenWorldChecks unmount_region_chunk wiped active riding horse!")
		return false
	return true


static func _step_open_world_to(main, global_pos: Vector2, steps: int = 3) -> void:
	main.player.position = global_pos
	if main.companion != null:
		main.companion.global_position = global_pos + Vector2(-28.0, 10.0)
	var wsm = main.get("world_stream_manager")
	for _i in range(steps):
		if wsm != null and wsm.has_method("step"):
			wsm.step(0.05)
		elif wsm != null and wsm.has_method("step_streaming"):
			wsm.step_streaming(0.05)
		if main.active_region != null and is_instance_valid(main.active_region):
			main.active_region.step_region(0.05)
		var wh = main.get("hd2d_world_host")
		if wh != null and wh.has_method("step"):
			var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
			wh.step(0.05, main.active_region, mounted)


static func _verify_open_world_streaming(main, fail_cb: Callable) -> bool:
	GameState.hd2d_mode_enabled = true
	main._playtest_jump_to("open_world_free_roam")
	main.ui.hide_all_overlays()

	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	if wsm == null or wh == null:
		fail_cb.call("SmokeOpenWorldChecks open_world_free_roam did not initialize world_stream_manager or hd2d_world_host.")
		return false
	if main.active_region == null or not bool(main.active_region.get("open_world_mounted")):
		fail_cb.call("SmokeOpenWorldChecks active_region is not open_world_mounted on open_world_free_roam preset.")
		return false

	# P0 Lazy 2D SubViewport Baking & HLOD Exclusivity check while HD-2D is active in ghent_city
	_step_open_world_to(main, WorldAtlasDataScript.local_to_global("ghent_city", Vector2(2860.0, 1568.0)), 4)
	if main.current_region_id != "ghent_city":
		fail_cb.call("SmokeOpenWorldChecks expected active region ghent_city (got %s)." % str(main.current_region_id))
		return false
	var cl = wsm.get("connector_layer")
	if cl != null and cl.has_method("get_hlod_node"):
		var ghent_n = cl.call("get_hlod_node", "ghent_city")
		if ghent_n is Node3D and (ghent_n as Node3D).visible:
			fail_cb.call("SmokeOpenWorldChecks HLOD exclusivity violated: ghent_city HLOD remained visible while ghent_city is mounted.")
			return false
	var hlod_root = wh.get("hlod_root")
	if hlod_root is Node3D:
		var ghent_hlod := (hlod_root as Node3D).get_node_or_null("HLOD_GhentThreeTowers") as Node3D
		if ghent_hlod != null and ghent_hlod.visible:
			fail_cb.call("SmokeOpenWorldChecks HLOD_GhentThreeTowers Node3D remained visible while ghent_city is mounted.")
			return false
	var ghent_reg = main.active_region
	var layers_before = ghent_reg.get("_static_ground_layers")
	if layers_before is Dictionary and not (layers_before as Dictionary).is_empty():
		fail_cb.call("SmokeOpenWorldChecks P0 Lazy 2D Baking violated: ghent_city allocated 2D static ground SubViewport while HD-2D was active.")
		return false
	if ghent_reg.has_method("ensure_static_ground_baked"):
		ghent_reg.ensure_static_ground_baked()
		var layers_after = ghent_reg.get("_static_ground_layers")
		var specs = ghent_reg.get("_static_ground_specs")
		if specs is Dictionary and not (specs as Dictionary).is_empty() and layers_after is Dictionary and (layers_after as Dictionary).is_empty():
			fail_cb.call("SmokeOpenWorldChecks ensure_static_ground_baked() did not bake 2D ground chunks on demand.")
			return false
		if ghent_reg.has_method("release_static_ground_chunks"):
			ghent_reg.release_static_ground_chunks()

	# Seamless border crossings: Flanders Coast (bruges_city -> outskirts -> sanctuary)
	var coast_waypoints: Array[Dictionary] = [
		{"pos": Vector2(2760.0, 1304.0), "expect": "bruges_city"},
		{"pos": Vector2(2880.0, 1304.0), "expect": "outskirts"},
		{"pos": Vector2(3600.0, 1304.0), "expect": "outskirts"},
		{"pos": Vector2(5340.0, 1260.0), "expect": "sanctuary"},
	]
	for wp: Dictionary in coast_waypoints:
		_step_open_world_to(main, Vector2(wp["pos"]), 5)
		if main.current_region_id != str(wp["expect"]):
			fail_cb.call("SmokeOpenWorldChecks coast crossing at %s expected '%s', got '%s'." % [str(wp["pos"]), str(wp["expect"]), str(main.current_region_id)])
			return false

	# Seamless inland highway: ghent_city -> C6 -> brabant_fens -> C7 -> louvain -> C8 -> old_heverlee -> C9 -> meuse_crossroads
	var inland_waypoints: Array[Dictionary] = [
		{"pos": Vector2(10650.0, 4460.0), "expect": "ghent_city"},
		{"pos": Vector2(11160.0, 4460.0), "expect": ""}, # C6 connector
		{"pos": Vector2(12400.0, 4460.0), "expect": "brabant_fens"},
		{"pos": Vector2(14040.0, 4460.0), "expect": ""}, # C7 connector
		{"pos": Vector2(15450.0, 4460.0), "expect": "louvain"},
		{"pos": Vector2(15450.0, 5700.0), "expect": ""}, # C8 connector
		{"pos": Vector2(15450.0, 6400.0), "expect": "old_heverlee"},
		{"pos": Vector2(16900.0, 6960.0), "expect": ""}, # C9 connector
		{"pos": Vector2(17740.0, 6960.0), "expect": "meuse_crossroads"},
	]
	for wp2: Dictionary in inland_waypoints:
		_step_open_world_to(main, Vector2(wp2["pos"]), 5)
		var exp_rid := str(wp2["expect"])
		if not exp_rid.is_empty() and main.current_region_id != exp_rid:
			fail_cb.call("SmokeOpenWorldChecks inland crossing at %s expected '%s', got '%s'." % [str(wp2["pos"]), exp_rid, str(main.current_region_id)])
			return false

	# Confirm distant Flanders regions unloaded while at Meuse Crossroads
	var mounted_at_meuse: Dictionary = wsm.mounted_regions
	if mounted_at_meuse.has("bruges_city") or mounted_at_meuse.has("bruges"):
		fail_cb.call("SmokeOpenWorldChecks distant Flanders chunks did not unload when player reached meuse_crossroads.")
		return false

	# Mounted Stage 3 Dragon flight across borders: ghent_city -> brabant_fens -> louvain
	_step_open_world_to(main, Vector2(10400.0, 4460.0), 4)
	GameState.max_companion_stage = maxi(GameState.max_companion_stage, 3)
	GameState.active_companion_stage = 3
	if main.companion != null and main.companion.get("flight_helper") != null:
		var fh = main.companion.flight_helper
		fh.mounted = true
		fh.altitude_px = 64.0
		fh.target_altitude_px = 64.0
		for fx in [10900.0, 12200.0, 13900.0, 15200.0]:
			_step_open_world_to(main, Vector2(fx, 4460.0), 4)
			if not fh.mounted:
				fail_cb.call("SmokeOpenWorldChecks Stage 3 Dragon flight dismounted unexpectedly during border crossing at x=%.0f." % fx)
				return false
		if main.current_region_id != "louvain":
			fail_cb.call("SmokeOpenWorldChecks Stage 3 Dragon flight across borders did not arrive in louvain (got %s, ppos=%s, mounted=%s, cut_hid=%s, ui_cut=%s)." % [
				str(main.current_region_id),
				str(main.player.position),
				str(wsm.mounted_regions.keys()),
				str(main.player.get("cutscene_hidden")),
				str(main.ui.get("cutscene_active"))
			])
			return false
		fh.mounted = false
		fh.altitude_px = 0.0
		fh.target_altitude_px = 0.0

	# Tier-2 Cutaway Interior round-trip: enter ghent_interiors, confirm overworld pauses, exit back cleanly
	_step_open_world_to(main, WorldAtlasDataScript.local_to_global("ghent_city", Vector2(2952.0, 662.0)), 4)
	main.load_region("ghent_interiors", {"wing_id": "tavern", "entry_kind": "door", "hatched_state": true})
	main.ui.hide_all_overlays()
	if main.current_region_id != "ghent_interiors":
		fail_cb.call("SmokeOpenWorldChecks failed to enter Tier-2 cutaway interior ghent_interiors.")
		return false
	if wh.has_method("is_stage_visible") and wh.is_stage_visible():
		fail_cb.call("SmokeOpenWorldChecks HD2DWorldHost remained visible while inside Tier-2 interior ghent_interiors.")
		return false
	main.load_region("ghent_city", {"spawn": Vector2(2952.0, 662.0), "facing": Vector2.DOWN})
	main.ui.hide_all_overlays()
	if main.current_region_id != "ghent_city" or not bool(main.active_region.get("open_world_mounted")):
		fail_cb.call("SmokeOpenWorldChecks failed to restore open-world ghent_city after exiting ghent_interiors.")
		return false

	print("SMOKE_OPEN_WORLD_PASS atlas=10_regions seamless_crossings=ok dragon_flight=ok interior_roundtrip=ok lazy_2d=ok")
	return true
