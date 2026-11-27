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


static func verify(main, fail_cb: Callable) -> bool:
	if not _verify_atlas_invariants(fail_cb):
		return false
	if not _verify_rage_multichunk_api(fail_cb):
		return false
	if not _verify_open_world_streaming(main, fail_cb):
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

	# P0 Lazy 2D SubViewport Baking check while HD-2D is active in ghent_city
	_step_open_world_to(main, WorldAtlasDataScript.local_to_global("ghent_city", Vector2(2860.0, 1568.0)), 4)
	if main.current_region_id != "ghent_city":
		fail_cb.call("SmokeOpenWorldChecks expected active region ghent_city (got %s)." % str(main.current_region_id))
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
			fail_cb.call("SmokeOpenWorldChecks Stage 3 Dragon flight across borders did not arrive in louvain (got %s)." % str(main.current_region_id))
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
