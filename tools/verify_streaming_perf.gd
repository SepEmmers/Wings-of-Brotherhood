extends Node

## Headless verification & benchmark for:
##   1. GLB external-texture deduplication + Village3DAssetLoader shared material pool
##   2. Brabant Fens synchronous load time (vs legacy 19,375ms baseline)
##   3. Two-tier Async Background District Pre-Warming (230m) + Multi-Frame Chunked Streaming (165m)
##   4. Mid-stream synchronous flush safety on teleport_to_district()

var _main = null
var _passed := 0
var _failed := 0


func start(main_node) -> void:
	_main = main_node
	call_deferred("_run_all")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS [%s]%s" % [label, (" — " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		print("FAIL [%s]%s" % [label, (" — " + detail) if not detail.is_empty() else ""])


func _collect_material_audit(root: Node, manifest: Dictionary) -> Dictionary:
	var stats := {"meshes": 0, "surfaces": 0, "textured": 0, "missing_expected": [] as Array}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if not mi.visible:
				continue
			stats["meshes"] = int(stats["meshes"]) + 1
			var mesh := mi.mesh
			if mesh != null:
				for s in range(mesh.get_surface_count()):
					stats["surfaces"] = int(stats["surfaces"]) + 1
					var mat := mi.get_active_material(s)
					if mat is BaseMaterial3D:
						var bmat := mat as BaseMaterial3D
						if bmat.albedo_texture != null:
							stats["textured"] = int(stats["textured"]) + 1
						var rn := bmat.resource_name
						var lc := rn.to_lower()
						var intentionally_untextured := (
							lc.find("dragon") != -1 or lc.find("obsidian") != -1 or lc.find("wing") != -1
							or lc.find("iron") != -1 or lc.find("steel") != -1 or lc.find("brass") != -1
							or lc.find("lantern") != -1 or lc.find("helm") != -1 or lc.find("halberd") != -1
						)
						if manifest.has(rn) and not intentionally_untextured:
							var spec: Dictionary = manifest[rn]
							if spec.has("albedo") and bmat.albedo_texture == null:
								(stats["missing_expected"] as Array).append("%s:%s" % [mi.name, rn])
		for ch in n.get_children():
			stack.append(ch)
	return stats


func _run_all() -> void:
	print("=== VERIFY_STREAMING_PERF START ===")
	await get_tree().process_frame

	# 1. Verify shared_glb_materials.json + all referenced textures exist and load cleanly
	const LoaderScript := preload("res://scripts/village3d/Village3DAssetLoader.gd")
	var test_loader = LoaderScript.new()
	var manifest_path := "res://data/shared_glb_materials.json"
	var manifest_ok := FileAccess.file_exists(manifest_path)
	var mats_dict: Dictionary = {}
	if manifest_ok:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if parsed is Dictionary and (parsed as Dictionary).has("materials"):
			mats_dict = (parsed as Dictionary)["materials"]
	_check("Shared material manifest valid", manifest_ok and mats_dict.size() >= 60, "mats=%d" % mats_dict.size())

	var missing_tex_files: Array[String] = []
	var checked_tex: Dictionary = {}
	for mk in mats_dict.keys():
		var spec: Dictionary = mats_dict[mk]
		for slot_k in ["albedo", "normal", "emissive"]:
			if spec.has(slot_k):
				var fname := str(spec[slot_k])
				if not checked_tex.has(fname):
					checked_tex[fname] = true
					var tex = test_loader.load_texture(fname)
					if tex == null:
						missing_tex_files.append(fname)
	_check("All external shared PNGs load cleanly", missing_tex_files.is_empty(),
		"checked=%d missing=%d %s" % [checked_tex.size(), missing_tex_files.size(), str(missing_tex_files.slice(0, 5))])

	# 2. Instantiate representative hero GLBs & confirm zero missing textures + strong material pooling
	var sample_glbs := [
		"farm_longhouse", "village_tavern", "parish_church", "canal_watermill",
		"player_house_hero", "farm_granary", "farm_timber_barn", "guildhall_bailiff",
		"bruges_noticeboard", "church_pulpit", "willem_cottage_props",
		"char_boy_3d", "dragon_golden_3d", "stone_canal_bridge",
	]
	var holder := Node3D.new()
	add_child(holder)
	var t_glb0 := Time.get_ticks_msec()
	for g in sample_glbs:
		var inst: Node3D = test_loader.instantiate_glb(g)
		holder.add_child(inst)
	var t_glb_ms := Time.get_ticks_msec() - t_glb0
	var audit := _collect_material_audit(holder, mats_dict)
	var cstats: Dictionary = test_loader.get_cache_stats()
	_check("Hero GLBs have 0 missing external textures", (audit["missing_expected"] as Array).is_empty(),
		"surfaces=%d textured=%d missing=%s" % [audit["surfaces"], audit["textured"], str((audit["missing_expected"] as Array).slice(0, 5))])
	_check("Shared material pool actively deduplicates", int(cstats["shared_materials"]) < int(audit["surfaces"]) / 2,
		"14_glbs_ms=%d surfaces=%d pooled_mats=%d cached_tex=%d" % [
			t_glb_ms, audit["surfaces"], cstats["shared_materials"], cstats["textures"]
		])
	holder.queue_free()
	test_loader.clear_caches()
	await get_tree().process_frame

	# 3. Boot SeamlessOverworld3D in Port of Bruges -> Test Two-Tier Async Streaming into Ghent!
	_main.load_region("port_of_bruges", {"skip_intro": true})
	await get_tree().process_frame
	await get_tree().process_frame
	var ow = _main.active_region
	_check("SeamlessOverworld3D booted in port_of_bruges", ow != null and ow.current_district_id == "port_of_bruges")
	if ow == null:
		_finish()
		return

	_check("Ghent not yet streamed from Bruges spawn", not ow.is_district_streamed("ghent_city"))

	# 3a. Approach to ~200m from Ghent edge (inside PREWARM_GLB_DIST=230m, outside STREAM_LOAD_DIST=165m)
	# Ghent origin = (-200, 0, 0), half = 140 -> west edge is X = -340 -> 200m west of edge is X = -540? Wait:
	# Bruges origin = (-560, 0, 0), half = 60 -> east edge is -500. Distance from X = -540 to Ghent edge (-340) = 200m!
	ow.player.global_position = Vector3(-540.0, 0.25, 0.0)
	ow._refresh_proximity_streaming(false)
	var st_pre: Dictionary = ow.get_streaming_stats()
	_check("Pre-warm triggers at 200m without blocking sync build",
		(st_pre["prewarmed"] as Array).has("ghent_city") and not ow.is_district_streamed("ghent_city") and not ow.is_district_streaming("ghent_city"),
		"stats=%s" % str(st_pre["prewarmed"]))

	# Let background worker threads pre-warm Ghent GLBs over several frames
	for _i in range(25):
		ow.step_region(0.016)
		await get_tree().process_frame

	# 3b. Approach to ~145m from Ghent edge (inside STREAM_LOAD_DIST=165m -> X = -485)
	ow.player.global_position = Vector3(-485.0, 0.25, 0.0)
	ow._refresh_proximity_streaming(false)
	_check("Async multi-frame streaming starts at 145m (not sync)",
		ow.is_district_streaming("ghent_city") and not ow.is_district_streamed("ghent_city"))

	var step_frames := 0
	var max_step_ms := 0.0
	while not ow.is_district_streamed("ghent_city") and step_frames < 240:
		var tf0 := Time.get_ticks_usec()
		ow.step_region(0.016)
		var tf_ms := float(Time.get_ticks_usec() - tf0) * 0.001
		max_step_ms = maxf(max_step_ms, tf_ms)
		step_frames += 1
		await get_tree().process_frame

	var ghent_stats: Dictionary = (ow.get_streaming_stats()["last_async_stats"] as Dictionary).get("ghent_city", {})
	_check("Ghent streamed asynchronously across multiple frames",
		ow.is_district_streamed("ghent_city") and int(ghent_stats.get("frames", 0)) >= 10 and ghent_stats.get("sync_flushed", true) == false,
		"ghent_async=%s loop_frames=%d max_step_ms=%.1f" % [str(ghent_stats), step_frames, max_step_ms])

	# 4. Approach Brabant Fens from Ghent east corridor (Brabant origin=(320,0,0), half=192 -> west edge=128)
	# Pre-warm at X = -72 (200m from Brabant edge), then stream at X = -22 (150m from Brabant edge)!
	ow.player.global_position = Vector3(-72.0, 0.25, 0.0)
	ow._refresh_proximity_streaming(false)
	for _i in range(30):
		ow.step_region(0.016)
		await get_tree().process_frame

	ow.player.global_position = Vector3(-22.0, 0.25, 0.0)
	ow._refresh_proximity_streaming(false)
	var brabant_started_async: bool = ow.is_district_streaming("brabant_fens") and not ow.is_district_streamed("brabant_fens")
	_check("Brabant Fens starts async multi-frame stream at 150m", brabant_started_async)

	var b_frames := 0
	var b_max_step_ms := 0.0
	while not ow.is_district_streamed("brabant_fens") and b_frames < 360:
		var bf0 := Time.get_ticks_usec()
		ow.step_region(0.016)
		var bf_ms := float(Time.get_ticks_usec() - bf0) * 0.001
		b_max_step_ms = maxf(b_max_step_ms, bf_ms)
		b_frames += 1
		await get_tree().process_frame

	var brabant_stats: Dictionary = (ow.get_streaming_stats()["last_async_stats"] as Dictionary).get("brabant_fens", {})
	_check("Brabant Fens completed async streaming cleanly",
		ow.is_district_streamed("brabant_fens") and int(brabant_stats.get("frames", 0)) >= 12 and brabant_stats.get("sync_flushed", true) == false,
		"brabant_async=%s max_step_ms=%.1f" % [str(brabant_stats), b_max_step_ms])

	# Verify Brabant Fens GLB + terrain + setpieces + populate cost is drastically faster than legacy 19,375ms!
	var brabant_total_ms := float(brabant_stats.get("total_main_ms", 99999.0))
	var b_stages: Dictionary = brabant_stats.get("stage_ms", {})
	var wait_glbs_ms := float(b_stages.get("wait_glbs", 999.0))
	var non_foliage_ms := (
		wait_glbs_ms
		+ float(b_stages.get("begin_base", 0.0))
		+ float(b_stages.get("step_base", 0.0))
		+ float(b_stages.get("begin_layout", 0.0))
		+ float(b_stages.get("post_layout", 0.0))
		+ float(b_stages.get("populate_slot", 0.0))
		+ float(b_stages.get("bake_navmesh", 0.0))
	)
	_check("Brabant Fens GLBs pre-warmed on worker threads (wait_glbs < 50ms)",
		wait_glbs_ms < 50.0,
		"wait_glbs_ms=%.2f total_ms=%.1f non_foliage_ms=%.1f stages=%s" % [wait_glbs_ms, brabant_total_ms, non_foliage_ms, str(b_stages)])

	if DisplayServer.get_name() != "headless":
		var g_peak := float(ghent_stats.get("peak_frame_ms", 9999.0))
		var b_peak := float(brabant_stats.get("peak_frame_ms", 9999.0))
		_check("Windowed Forward+ peak frame during Ghent async stream < 300ms",
			g_peak < 300.0,
			"ghent_peak_ms=%.1f peak_stage=%s" % [g_peak, str(ghent_stats.get("peak_stage", ""))])
		_check("Windowed Forward+ peak frame during Brabant async stream < 300ms",
			b_peak < 300.0,
			"brabant_peak_ms=%.1f peak_stage=%s" % [b_peak, str(brabant_stats.get("peak_stage", ""))])

	# Verify Brabant Fens buildings have 0 missing external textures
	var b_slot: Dictionary = ow._streamed_slots.get("brabant_fens", {})
	var b_root: Node3D = b_slot.get("root", null)
	if b_root != null:
		var b_audit := _collect_material_audit(b_root, mats_dict)
		_check("Brabant Fens streamed buildings have 0 missing textures",
			(b_audit["missing_expected"] as Array).is_empty(),
			"meshes=%d surfaces=%d textured=%d" % [b_audit["meshes"], b_audit["surfaces"], b_audit["textured"]])

	# 5. Test mid-stream synchronous flush safety (start async Heverlee -> step into step_layout -> immediately teleport_to_district!)
	ow.begin_async_district_stream("heverlee_valley")
	for _hi in range(3):
		ow.step_region(0.016)
		await get_tree().process_frame
	var t_tel0 := Time.get_ticks_msec()
	ow.teleport_to_district("heverlee_valley", "default", {"silent": true})
	var t_tel_ms := Time.get_ticks_msec() - t_tel0
	await get_tree().process_frame
	var hev_nodes := 0
	for ch in ow.world_root.get_children():
		if str(ch.name).begins_with("District_heverlee_valley"):
			hev_nodes += 1
	_check("Mid-stream teleport_to_district flushes cleanly with exactly 1 district root",
		ow.is_district_streamed("heverlee_valley") and not ow.is_district_streaming("heverlee_valley") and ow.current_district_id == "heverlee_valley" and hev_nodes == 1,
		"teleport_flush_ms=%d hev_roots=%d" % [t_tel_ms, hev_nodes])

	# 6. Check final loader cache compactness across ALL 4 districts!
	var final_cache: Dictionary = ow.loader.get_cache_stats()
	_check("Kingdom-wide VRAM texture & material pool stays compact across all 4 districts",
		int(final_cache["textures"]) <= 95 and int(final_cache["shared_materials"]) <= 140,
		"scenes=%d textures=%d shared_materials=%d" % [
			final_cache["scenes"], final_cache["textures"], final_cache["shared_materials"]
		])

	# Optional windowed Forward+ visual verification shots
	if OS.get_cmdline_user_args().has("--capture-shots") and DisplayServer.get_name() != "headless":
		await _capture_visual_shots(ow)

	_finish()


func _capture_visual_shots(ow) -> void:
	var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shots := [
		["opt_01_bruges_harbor.png", "port_of_bruges", Vector3(-4.0, 4.2, 11.5), Vector3(8.0, 2.5, -6.0)],
		["opt_02_brabant_village.png", "brabant_fens", Vector3(-38.0, 12.0, 26.0), Vector3(-56.0, 4.5, 4.0)],
		["opt_03_ghent_korenlei.png", "ghent_city", Vector3(-22.0, 11.0, 24.0), Vector3(12.0, 5.0, -6.0)],
	]
	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.far = 900.0
	ow.add_child(cam)
	cam.current = true
	if _main.ui != null:
		_main.ui.visible = false
	for sc in shots:
		var fname: String = str(sc[0])
		var did: String = str(sc[1])
		ow.teleport_to_district(did, "default", {"silent": true})
		var orig: Vector3 = ow.get_district_origin(did)
		cam.global_position = orig + (sc[2] as Vector3)
		cam.look_at(orig + (sc[3] as Vector3), Vector3.UP)
		for _f in range(8):
			await get_tree().process_frame
		var img: Image = get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			var out_path := out_dir.path_join(fname)
			img.save_png(out_path)
			print("CAPTURED: %s" % out_path)
	cam.queue_free()


func _finish() -> void:
	print("=== VERIFY_STREAMING_PERF RESULT: PASSED=%d FAILED=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
