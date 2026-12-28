class_name Main3DSmokeRunner
extends Node

## Automated headless smoke verifier (`--smoke-3d-main`) and visual capture runner (`--capture-main-3d`)
## for the native Full-3D Main Game (`scenes/Main.tscn`), covering BOTH Chapter 1 (`port_of_bruges`)
## and the Heverlee Valley 3D sandbox (`heverlee_valley`).

const ZFightAuditScript := preload("res://scripts/village3d/Village3DZFightAudit.gd")
const CollisionAuditScript := preload("res://scripts/village3d/Village3DCollisionAudit.gd")
const AnimAuditScript := preload("res://scripts/village3d/Village3DAnimAudit.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")
const SaveManager3DScript := preload("res://scripts/systems/SaveManager3D.gd")
const NavMeshBuilderScript := preload("res://scripts/world3d/NavMeshBuilder3D.gd")

var main_dir = null
var _smoke: bool = false
var _capture: bool = false
var _frame: int = 0
var _done: bool = false
var _phase: int = 0
var _fails: Array[String] = []
var _initial_world_id: int = 0
var _initial_player_id: int = 0
var _cap_cam: Camera3D = null
var _cap_shots: Array[Dictionary] = []
var _cap_idx: int = 0


func _slot_origin(region) -> Vector3:
	if region != null and str(region.name) == "SeamlessOverworld3D":
		return region.world_origin
	return Vector3.ZERO


func start(director, run_smoke: bool, run_capture: bool) -> void:
	main_dir = director
	_smoke = run_smoke
	_capture = run_capture
	if _capture:
		_setup_capture_shots()


func _physics_process(_delta: float) -> void:
	if _done or main_dir == null:
		return
	_frame += 1

	if _capture:
		_step_capture()
		return

	if _smoke:
		if _phase == 0 and _frame >= 18:
			_run_bruges_smoke()
			main_dir.transition_to_region("brabant_fens", "default")
			_phase = 1
			_frame = 0
		elif _phase == 1 and _frame >= 18:
			_run_brabant_smoke()
			main_dir.transition_to_region("ghent_city", "brabant_gate")
			_phase = 2
			_frame = 0
		elif _phase == 2 and _frame >= 18:
			_run_ghent_smoke()
			main_dir.transition_to_region("heverlee_valley", "west_gate")
			_phase = 3
			_frame = 0
		elif _phase == 3 and _frame >= 18:
			_run_heverlee_smoke()
			_done = true
			if _fails.is_empty():
				print("MAIN3D_SMOKE_PASS regions=port_of_bruges,brabant_fens,ghent_city,heverlee_valley")
			else:
				for f in _fails:
					print("MAIN3D_SMOKE_FAIL ", f)
			if main_dir != null and main_dir.active_region != null and is_instance_valid(main_dir.active_region):
				main_dir.active_region.queue_free()
				main_dir.active_region = null
			call_deferred("_finish_quit", 0 if _fails.is_empty() else 1)


func _finish_quit(code: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(code)


func _run_brabant_smoke() -> void:
	var region = main_dir.active_region
	if region == null or region.region_id != "brabant_fens":
		_fails.append("expected active_region=brabant_fens, got %s" % (region.region_id if region != null else "null"))
		return
	if not WorldAtlas3DScript.is_playable("brabant_fens"):
		_fails.append("WorldAtlas3D brabant_fens not playable")

	# 1. Camera mouse-look verification via real Main._input() routing
	var p = region.player
	var yaw0: float = p._cam_yaw
	var pitch0: float = p._cam_pitch
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(40.0, -25.0)
	main_dir._input(mm)
	if absf(p._cam_yaw - yaw0) < 0.05 or absf(p._cam_pitch - pitch0) < 0.03:
		_fails.append("Brabant camera mouse look failed: dyaw=%.4f dpitch=%.4f" % [p._cam_yaw - yaw0, p._cam_pitch - pitch0])
	else:
		print("MAIN3D_CAM_LOOK_PASS dyaw=%.3f dpitch=%.3f" % [p._cam_yaw - yaw0, p._cam_pitch - pitch0])

	# 2. Clean dialogue & floating bark verification
	main_dir.ui.show_dialogue([
		{"speaker": "Guard", "portrait": "portrait_watchman.png", "text": "Guard: Move along, lad."}
	])
	var dbox = main_dir.ui.dialogue_panel
	if dbox.speaker_label.visible or not dbox.speaker_label.text.is_empty():
		_fails.append("DialogueBox still shows speaker label")
	if dbox.dialogue_full_text.begins_with("Guard:"):
		_fails.append("DialogueBox did not strip speaker prefix")
	main_dir.ui.advance_dialogue()
	main_dir.ui.advance_dialogue()
	if main_dir.ui.dialogue_active:
		_fails.append("DialogueBox did not close after advancing")

	# 3. Z-fighting & solid collision audit on the Brabant 3D map
	if region.world_builder != null:
		region.world_builder.step_environment(0.0, p.global_position, region.dragon.global_position, 1.0)
	var zf = ZFightAuditScript.run_audit(region)
	var zf_h: int = int(zf.get("h_hits", 0))
	var zf_v: int = int(zf.get("v_hits", 0))
	print("BRABANT_ZFIGHT_SUMMARY h_hits=%d v_hits=%d checked_meshes=%d checked_tris=%d" % [
		zf_h, zf_v, int(zf.get("checked_meshes", 0)), int(zf.get("checked_tris", 0))
	])
	if zf_h > 0 or zf_v > 0:
		for h in zf.get("clusters", []):
			print("  BRABANT_ZFIGHT_HIT ", h)
		_fails.append("Brabant Z-fighting detected h=%d v=%d" % [zf_h, zf_v])

	var col_res = CollisionAuditScript.run_audit(region, region.world_builder)
	print("BRABANT_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d" % [
		int(col_res.get("solid_meshes", 0)), int(col_res.get("covered", 0)), int(col_res.get("missing", 0))
	])
	if int(col_res.get("missing", 0)) > 0:
		for mn in col_res.get("missing_names", []):
			print("  BRABANT_MISSING_COL ", mn)
		_fails.append("Brabant missing collisions: %d" % int(col_res.get("missing", 0)))

	# 4. NavMesh, Diegetic Prompts & Overworld Border Portals check
	var b_orig: Vector3 = _slot_origin(region)
	if _initial_world_id != 0 and (region.get_instance_id() != _initial_world_id or p.get_instance_id() != _initial_player_id):
		_fails.append("Seamless open-world broken in Brabant: world/player instance changed!")
	var nav_sum: Dictionary = NavMeshBuilderScript.get_nav_summary(region.nav_region) if region.nav_region != null else {}
	var nav_polys: int = int(nav_sum.get("polygons", 0))
	var bridge_from := b_orig + Vector3(24.0, region.world_builder.sample_ground_y(24.0, 8.0) + 0.2, 8.0)
	var bridge_to := b_orig + Vector3(-28.0, region.world_builder.sample_ground_y(-28.0, 10.0) + 0.2, 10.0)
	var nav_path: PackedVector3Array = NavMeshBuilderScript.query_path(region.nav_region, bridge_from, bridge_to) if region.nav_region != null else PackedVector3Array()
	var dp_reg: int = region.diegetic_prompts.get_registered_count() if region.diegetic_prompts != null else 0
	var dp_vis: int = 0
	if region.diegetic_prompts != null:
		var camp_p := Vector3(18.0, region.world_builder.sample_ground_y(18.0, 30.0) + 0.2, 30.0)
		region.diegetic_prompts.step_prompts(0.5, camp_p, false)
		dp_vis = region.diegetic_prompts.get_visible_count()
	if nav_polys <= 0 or nav_path.size() < 2 or dp_reg <= 0 or dp_vis <= 0:
		_fails.append("Brabant polish check failed nav_polys=%d path=%d dp_reg=%d dp_vis=%d" % [nav_polys, nav_path.size(), dp_reg, dp_vis])
	else:
		print("BRABANT_POLISH_PASS nav_polys=%d nav_links=%d bridge_path_pts=%d diegetic_reg=%d diegetic_vis=%d" % [
			nav_polys, int(nav_sum.get("links", 0)), nav_path.size(), dp_reg, dp_vis
		])

	# 5. All Translated 3D Gameplay Systems Verification
	var i_res: Dictionary = region.interior_mgr.run_smoke_check(p) if region.interior_mgr != null else {}
	if not bool(i_res.get("ok", false)) or int(i_res.get("doors", 0)) < 3:
		_fails.append("Brabant interiors failed: %s" % str(i_res))

	var s_res: Dictionary = region.sandbox_physics.run_smoke_check() if region.sandbox_physics != null else {}
	if not bool(s_res.get("ok", false)):
		_fails.append("Brabant SandboxPhysics3D failed: %s" % str(s_res))
	var kinfo: Dictionary = region.sandbox_physics.cycle_knot_mode()
	if str(kinfo.get("id", "")).is_empty():
		_fails.append("Brabant knot cycle failed")

	var f_res: Dictionary = region.farm_mgr_3d.run_smoke_check() if region.farm_mgr_3d != null else {}
	if not bool(f_res.get("ok", false)):
		_fails.append("BrabantFarm3D failed: %s" % str(f_res))

	var c_res: Dictionary = region.capers_3d.run_smoke_check() if region.capers_3d != null else {}
	if not bool(c_res.get("ok", false)):
		_fails.append("WorldCapers3D failed: %s" % str(c_res))

	# Combat, Dragon tactical commands, Organic Crime, Living World & Save/Load roundtrip
	var atk_ok: bool = p.trigger_knife_attack()
	var gs_cmd: String = region.dragon.trigger_tactical_command()
	var crime_ok: bool = region.crime_mgr != null and region.crime_mgr.drop_resonance_chime(p.global_position) and region.crime_mgr.throw_smoke_pellet(p.global_position)
	var enc_res: Dictionary = region.living_world.trigger_random_encounter("tax_shakedown") if region.living_world != null else {}
	var enc_ok: bool = not str(enc_res.get("id", "")).is_empty()
	var sv_res: Dictionary = SaveManager3DScript.save_game("brabant_fens", p.global_position)
	var ld_res: Dictionary = SaveManager3DScript.load_game()
	var save_ok: bool = bool(sv_res.get("ok", false)) and bool(ld_res.get("ok", false))
	SaveManager3DScript.delete_save()

	if not atk_ok or gs_cmd.is_empty() or not crime_ok or not enc_ok or not save_ok:
		_fails.append("Brabant systems failed atk=%s dragon=%s crime=%s enc=%s save=%s" % [str(atk_ok), gs_cmd, str(crime_ok), str(enc_ok), str(save_ok)])
	else:
		print("BRABANT_SYSTEMS_PASS interiors=%d plots=%d pens=%d traps=%d capers=3 atk=1 dragon=%s crime=1 enc=%s save=1" % [
			int(i_res.get("doors", 0)), int(f_res.get("plots", 0)), int(f_res.get("pens", 0)), int(f_res.get("traps", 0)), gs_cmd, str(enc_res.get("id", ""))
		])


func _run_ghent_smoke() -> void:
	var region = main_dir.active_region
	if region == null or region.region_id != "ghent_city":
		_fails.append("failed to switch to ghent_city, got %s" % (region.region_id if region != null else "null"))
		return
	if not WorldAtlas3DScript.is_playable("ghent_city"):
		_fails.append("WorldAtlas3D ghent_city not playable")

	var p = region.player
	if p == null or region.dragon == null:
		_fails.append("Ghent player or dragon missing")
		return
	var g_orig: Vector3 = _slot_origin(region)
	if _initial_world_id != 0 and (region.get_instance_id() != _initial_world_id or p.get_instance_id() != _initial_player_id):
		_fails.append("Seamless open-world broken in Ghent: world/player instance changed!")
	# Verify brabant_gate spawn landed near East Gate (world-offset aware!)
	var expected_gate := g_orig + Vector3(98.0, p.global_position.y, 4.0)
	if p.global_position.distance_to(expected_gate) > 8.0:
		_fails.append("Ghent brabant_gate spawn mismatch: %s vs %s" % [str(p.global_position), str(expected_gate)])
	else:
		print("PORTAL_TRANSITION_PASS target=ghent_city spawn=brabant_gate pos=(%.1f,%.1f)" % [p.global_position.x, p.global_position.z])

	if region.world_builder != null and region.world_builder.has_method("step_environment"):
		region.world_builder.step_environment(0.0, p.global_position - g_orig, region.dragon.global_position - g_orig, 1.0)

	var zf = ZFightAuditScript.run_audit(region)
	var zf_h: int = int(zf.get("h_hits", 0))
	var zf_v: int = int(zf.get("v_hits", 0))
	print("GHENT_ZFIGHT_SUMMARY h_hits=%d v_hits=%d checked_meshes=%d checked_tris=%d" % [
		zf_h, zf_v, int(zf.get("checked_meshes", 0)), int(zf.get("checked_tris", 0))
	])
	if zf_h > 0 or zf_v > 0:
		for h in zf.get("clusters", []):
			print("  GHENT_ZFIGHT_HIT ", h)
		_fails.append("Ghent Z-fighting detected h=%d v=%d" % [zf_h, zf_v])

	var col_res = CollisionAuditScript.run_audit(region, region.world_builder)
	print("GHENT_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d" % [
		int(col_res.get("solid_meshes", 0)), int(col_res.get("covered", 0)), int(col_res.get("missing", 0))
	])
	if int(col_res.get("missing", 0)) > 0:
		for mn in col_res.get("missing_names", []):
			print("  GHENT_MISSING_COL ", mn)
		_fails.append("Ghent missing collisions: %d" % int(col_res.get("missing", 0)))

	var i_res: Dictionary = region.interior_mgr.run_smoke_check(p) if region.interior_mgr != null else {}
	if not bool(i_res.get("ok", false)) or int(i_res.get("doors", 0)) < 2:
		_fails.append("Ghent interiors failed: %s" % str(i_res))

	var nav_sum: Dictionary = NavMeshBuilderScript.get_nav_summary(region.nav_region) if region.nav_region != null else {}
	var nav_polys: int = int(nav_sum.get("polygons", 0))
	var bridge_from := g_orig + Vector3(-18.0, region.world_builder.sample_ground_y(-18.0, 2.0) + 0.2, 2.0)
	var bridge_to := g_orig + Vector3(18.0, region.world_builder.sample_ground_y(18.0, 2.0) + 0.2, 2.0)
	var nav_path: PackedVector3Array = NavMeshBuilderScript.query_path(region.nav_region, bridge_from, bridge_to) if region.nav_region != null else PackedVector3Array()
	var dp_reg: int = region.diegetic_prompts.get_registered_count() if region.diegetic_prompts != null else 0
	var dp_vis: int = 0
	if region.diegetic_prompts != null:
		region.diegetic_prompts.step_prompts(0.5, Vector3(13.5, 1.0, -34.0), false)
		dp_vis = region.diegetic_prompts.get_visible_count()

	if nav_polys <= 0 or nav_path.size() < 2 or dp_reg <= 0 or dp_vis <= 0 or region.npcs.size() < 10:
		_fails.append("Ghent systems failed nav_polys=%d path=%d dp_reg=%d dp_vis=%d npcs=%d" % [nav_polys, nav_path.size(), dp_reg, dp_vis, region.npcs.size()])
	else:
		print("GHENT_SYSTEMS_PASS interiors=%d npcs=%d nav_polys=%d nav_links=%d bridge_path_pts=%d diegetic_reg=%d diegetic_vis=%d" % [
			int(i_res.get("doors", 0)), region.npcs.size(), nav_polys, int(nav_sum.get("links", 0)), nav_path.size(), dp_reg, dp_vis
		])


func _run_bruges_smoke() -> void:
	var region = main_dir.active_region
	if region == null or region.region_id != "port_of_bruges":
		_fails.append("expected default active_region=port_of_bruges (Chapter 1), got %s" % (region.region_id if region != null else "null"))
		return
	if not WorldAtlas3DScript.is_playable("port_of_bruges"):
		_fails.append("WorldAtlas3D port_of_bruges not playable")

	# 1. Title screen -> Embark flow in Chapter 1 + record persistent SeamlessOverworld IDs
	if str(region.name) == "SeamlessOverworld3D":
		_initial_world_id = region.get_instance_id()
		_initial_player_id = region.player.get_instance_id()
		var c1_y: float = region.sample_ground_y(-430.0, 4.0)
		var c2_y: float = region.sample_ground_y(35.0, 9.0)
		var c3_y: float = region.sample_ground_y(590.0, 10.0)
		if absf(c1_y) > 8.0 or absf(c2_y) > 8.0 or absf(c3_y) > 8.0:
			_fails.append("Overworld corridor heights invalid: %.2f, %.2f, %.2f" % [c1_y, c2_y, c3_y])
		else:
			print("SEAMLESS_OPEN_WORLD_PASS host=SeamlessOverworld3D corridors_y=(%.2f,%.2f,%.2f)" % [c1_y, c2_y, c3_y])
	if main_dir.ui == null or not main_dir.ui.is_title_visible():
		_fails.append("Title screen did not boot visible in Chapter 1")
	main_dir.embark_from_title("Bram")
	if main_dir.ui.is_title_visible():
		_fails.append("Title screen still visible after embark")
	if GameState.player_name != "Bram":
		_fails.append("GameState.player_name mismatch: %s" % GameState.player_name)

	if not region.npcs.is_empty():
		var test_npc = region.npcs[0]
		test_npc.say("Halt there!")
		if test_npc.speech_label.text.find(":") != -1:
			_fails.append("NPC Label3D bark contains speaker prefix: '%s'" % test_npc.speech_label.text)
		else:
			print("MAIN3D_DIALOGUE_CLEAN_PASS speaker_hidden=1 bark='%s'" % test_npc.speech_label.text)
		test_npc.speech_label.visible = false

	# 4. Chapter 1 progression smoke (moor -> deliver -> dawn -> clue -> ambush)
	region.apply_beat("ch1_ship_arrival", true)
	region.complete_mooring()
	if not GameState.ship_moored or not region.world_builder.gangplank_root.visible:
		_fails.append("Ch1 mooring failed to deploy gangplank")
	region.deliver_herring_crate()
	if not GameState.cargo_delivered:
		_fails.append("Ch1 herring crate delivery failed")
	main_dir.ui.hide_all_overlays()
	main_dir.ui.set_hud_visible(true)
	region.apply_beat("ch1_dawn_missing_clara", true)
	if not region.world_builder.knot_clue_node.visible:
		_fails.append("Ch1 dawn knot clue did not appear")
	region.inspect_knot_clue()
	main_dir.ui.hide_all_overlays()
	main_dir.ui.set_hud_visible(true)
	if not region.dawn_watchmen[0].visible:
		_fails.append("Ch1 dawn watchmen did not activate after clue")
	region.apply_beat("ch1_brotherhood_ambush", true)
	if region.virelai_node == null or not region.virelai_node.visible:
		_fails.append("Ch1 Virelai did not appear during ambush")
	print("MAIN3D_CH1_PASS moor=1 cargo=1 dawn=1 ambush=1")

	# 5. Bruges Z-fighting & solid collision audit
	if region.world_builder != null:
		region.world_builder.update_ambient_motion(0.0)
	var zf = ZFightAuditScript.run_audit(region)
	var zf_h: int = int(zf.get("h_hits", 0))
	var zf_v: int = int(zf.get("v_hits", 0))
	print("BRUGES_ZFIGHT_SUMMARY h_hits=%d v_hits=%d checked_meshes=%d checked_tris=%d" % [
		zf_h, zf_v, int(zf.get("checked_meshes", 0)), int(zf.get("checked_tris", 0))
	])
	if zf_h > 0 or zf_v > 0:
		for h in zf.get("clusters", []):
			print("  BRUGES_ZFIGHT_HIT ", h)
		_fails.append("Bruges Z-fighting detected h=%d v=%d" % [zf_h, zf_v])

	var col_res = CollisionAuditScript.run_audit(region, null)
	print("BRUGES_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d" % [
		int(col_res.get("solid_meshes", 0)), int(col_res.get("covered", 0)), int(col_res.get("missing", 0))
	])
	if int(col_res.get("missing", 0)) > 0:
		for mn in col_res.get("missing_names", []):
			print("  BRUGES_MISSING_COL ", mn)
		_fails.append("Bruges missing collisions: %d" % int(col_res.get("missing", 0)))


func _run_heverlee_smoke() -> void:
	var region = main_dir.active_region
	if region == null or region.region_id != "heverlee_valley":
		_fails.append("failed to switch to heverlee_valley")
		return
	if region.player == null or region.dragon == null:
		_fails.append("heverlee player or dragon missing")
		return

	var heart_tex = main_dir.assets.get_tex("icon_heart_full.png")
	if heart_tex == null:
		_fails.append("Lazy PixelAssets failed to load icon_heart_full.png")

	if region.world_builder != null:
		region.world_builder.update_ambient_motion(0.0)
	var zf = ZFightAuditScript.run_audit(region)
	var zf_h: int = int(zf.get("h_hits", 0))
	var zf_v: int = int(zf.get("v_hits", 0))
	print("MAIN3D_ZFIGHT_SUMMARY h_hits=%d v_hits=%d checked_meshes=%d checked_tris=%d" % [
		zf_h, zf_v, int(zf.get("checked_meshes", 0)), int(zf.get("checked_tris", 0))
	])
	if zf_h > 0 or zf_v > 0:
		for h in zf.get("clusters", []):
			print("  ZFIGHT_HIT ", h)
		_fails.append("Heverlee Z-fighting detected h=%d v=%d" % [zf_h, zf_v])

	var col_res = CollisionAuditScript.run_audit(region, region.world_builder.settlement_layout)
	print("MAIN3D_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d" % [
		int(col_res.get("solid_meshes", 0)), int(col_res.get("covered", 0)), int(col_res.get("missing", 0))
	])
	if int(col_res.get("missing", 0)) > 0:
		_fails.append("Heverlee missing collisions: %d" % int(col_res.get("missing", 0)))

	var anim_res = AnimAuditScript.run_static_clip_audit(region.player, region.dragon)
	if not bool(anim_res.get("ok", false)):
		_fails.append("AnimAudit failed: %s" % str(anim_res.get("errors", [])))
	else:
		print("MAIN3D_ANIM_AUDIT_PASS clips=%d dragon_clips=%d rage3d_native=%d" % [
			int(anim_res.get("player_clip_count", 0)),
			int(anim_res.get("dragon_clip_count", 0)),
			1 if (region.rage_bridge != null and region.rage_bridge.is_native) else 0,
		])

	if region.interior_mgr != null and region.interior_mgr.has_method("run_smoke_check"):
		var i_res: Dictionary = region.interior_mgr.run_smoke_check(region.player)
		if not bool(i_res.get("ok", false)):
			_fails.append("Interior/PushDoor smoke failed: %s" % str(i_res.get("reason", "")))
		else:
			print("MAIN3D_INTERIOR_PASS doors=%d interiors=%d" % [int(i_res.get("doors", 0)), int(i_res.get("interiors", 0))])

	if region.sandbox_physics != null and region.sandbox_physics.has_method("run_smoke_check"):
		var s_res: Dictionary = region.sandbox_physics.run_smoke_check()
		if not bool(s_res.get("ok", false)):
			_fails.append("SandboxPhysics3D smoke failed: %s" % str(s_res.get("reason", "")))
		else:
			print("MAIN3D_SANDBOX_PASS rope=%d fire=%d keg=%d douse=%d" % [
				1 if s_res.get("rope_ok", false) else 0,
				1 if s_res.get("fire_ok", false) else 0,
				1 if s_res.get("keg_ok", false) else 0,
				1 if s_res.get("douse_ok", false) else 0,
			])

	if region.world_clock != null and region.world_clock.has_method("run_smoke_check"):
		var wc_res: Dictionary = region.world_clock.run_smoke_check()
		if not bool(wc_res.get("ok", false)):
			_fails.append("WorldClock3D smoke failed: %s" % str(wc_res.get("reason", "")))
		else:
			print("MAIN3D_CLOCK_PASS hour=%.2f rain=%d" % [float(wc_res.get("hour", 0.0)), 1 if wc_res.get("rain_ok", false) else 0])

	if region.farm_hoard != null and region.farm_hoard.has_method("run_smoke_check"):
		var f_res: Dictionary = region.farm_hoard.run_smoke_check()
		if not bool(f_res.get("ok", false)):
			_fails.append("FarmAndHoard3D smoke failed: %s" % str(f_res.get("reason", "")))
		else:
			print("MAIN3D_FARM_PASS crops=%d hoard=%d" % [int(f_res.get("crops", 0)), int(f_res.get("hoard_value", 0))])

	if region.tithe_caper != null and region.tithe_caper.has_method("run_smoke_check"):
		var c_res: Dictionary = region.tithe_caper.run_smoke_check()
		if not bool(c_res.get("ok", false)):
			_fails.append("TitheCaper3D smoke failed: %s" % str(c_res.get("reason", "")))
		else:
			print("MAIN3D_CAPER_PASS completed=%d" % [1 if c_res.get("completed", false) else 0])


func _setup_capture_shots() -> void:
	_cap_cam = Camera3D.new()
	_cap_cam.fov = 50.0
	_cap_cam.far = 1400.0
	add_child(_cap_cam)
	_cap_shots = [
		{"name": "overworld_03_bruges_pulpit.png", "region": "port_of_bruges", "mode": "bruges_pulpit"},
		{"name": "overworld_01_bruges_ghent_corridor.png", "region": "port_of_bruges", "mode": "corridor_bruges_ghent"},
		{"name": "ghent_03_vrijdagmarkt_toll.png", "region": "ghent_city", "mode": "ghent_toll"},
		{"name": "ghent_04_brabantpoort_portal.png", "region": "ghent_city", "mode": "ghent_portal"},
		{"name": "overworld_02_ghent_brabant_corridor.png", "region": "ghent_city", "mode": "corridor_ghent_brabant"},
		{"name": "brabant_09_east_border_arch.png", "region": "brabant_fens", "mode": "brabant_east_arch"},
	]
	_cap_idx = 0
	_frame = 0


func _step_capture() -> void:
	if _cap_idx >= _cap_shots.size():
		_done = true
		if main_dir != null and main_dir.active_region != null and is_instance_valid(main_dir.active_region):
			main_dir.active_region.queue_free()
			main_dir.active_region = null
		call_deferred("_finish_quit", 0)
		return
	var shot: Dictionary = _cap_shots[_cap_idx]
	var step_f := _frame % 26
	if step_f == 1:
		var want_reg := str(shot.get("region", "port_of_bruges"))
		if main_dir.current_region_id != want_reg:
			main_dir.load_region(want_reg, {"skip_intro": true})
		var region = main_dir.active_region
		var m := str(shot.get("mode", "title"))
		if m == "title":
			main_dir.ui.show_title_screen()
		else:
			if main_dir.ui.is_title_visible():
				main_dir.embark_from_title("Bram")
			main_dir.ui.hide_all_overlays()
			main_dir.ui.set_hud_visible(true)
			if main_dir != null and "_reticle" in main_dir and main_dir._reticle != null:
				main_dir._reticle.visible = false
			_cap_cam.current = true
			var orig: Vector3 = _slot_origin(region)
			if m == "bruges_pulpit":
				region.apply_beat("ch1_harbor_errands", true)
				_cap_cam.global_position = orig + Vector3(3.2, 3.0, 4.8)
				_cap_cam.look_at(orig + Vector3(9.5, 1.5, -2.5), Vector3.UP)
			elif m == "corridor_bruges_ghent":
				if region.world_clock != null:
					region.world_clock.set_time_and_weather(16.6, false)
				if region.has_method("ensure_district_streamed"):
					region.ensure_district_streamed("ghent_city")
				var cy: float = region.sample_ground_y(-455.0, 4.0) if region.has_method("sample_ground_y") else 0.5
				_cap_cam.global_position = Vector3(-465.0, cy + 5.8, 13.0)
				_cap_cam.look_at(Vector3(-390.0, cy + 2.2, 3.0), Vector3.UP)
			elif m == "corridor_ghent_brabant":
				if region.world_clock != null:
					region.world_clock.set_time_and_weather(16.6, false)
				if region.has_method("ensure_district_streamed"):
					region.ensure_district_streamed("brabant_fens")
				var cy2: float = region.sample_ground_y(18.0, 8.5) if region.has_method("sample_ground_y") else 0.5
				_cap_cam.global_position = Vector3(-18.0, cy2 + 6.2, 17.0)
				_cap_cam.look_at(Vector3(65.0, cy2 + 2.5, 10.0), Vector3.UP)
			elif m == "brabant_crossroads":
				if region.world_clock != null:
					region.world_clock.set_time_and_weather(16.8, false)
				_cap_cam.global_position = orig + Vector3(17.5, 7.2, 16.5)
				_cap_cam.look_at(orig + Vector3(36.0, 2.5, -4.0), Vector3.UP)
			elif m == "brabant_farmstead":
				if region.farm_mgr_3d != null:
					region.farm_mgr_3d.install_copper_still()
				_cap_cam.global_position = orig + Vector3(-34.0, 14.0, 52.0)
				_cap_cam.look_at(orig + Vector3(-62.0, 2.4, 16.0), Vector3.UP)
			elif m == "brabant_watermill_interior" and region.interior_mgr != null:
				var c: Vector3 = region.interior_mgr.get_interior_zone_floor_pos("watermill_hall")
				var d = region.interior_mgr.get_door_by_id("watermill_hall")
				var fwd: Vector3 = d.global_transform.basis.z if d != null else Vector3.RIGHT
				var right: Vector3 = d.global_transform.basis.x if d != null else Vector3.BACK
				if region.player != null:
					region.player.global_position = c + Vector3(0.0, 0.1, 0.0)
				_cap_cam.global_position = c + fwd * 1.9 - right * 2.1 + Vector3(0.0, 1.6, 0.0)
				_cap_cam.look_at(c - fwd * 1.1 + right * 0.6 + Vector3(0.0, 0.9, 0.0), Vector3.UP)
			elif m == "brabant_bastion":
				_cap_cam.global_position = orig + Vector3(14.0, 13.5, -52.0)
				_cap_cam.look_at(orig + Vector3(52.0, 4.2, -84.0), Vector3.UP)
			elif m == "brabant_ridge":
				if region.dragon != null:
					GameState.set_dragon_max_stage(4)
					region.dragon.set_stage(4)
					var ry: float = region.world_builder.sample_ground_y(88.0, 72.0)
					region.dragon.global_position = orig + Vector3(88.0, ry + 0.1, 72.0)
				_cap_cam.global_position = orig + Vector3(122.0, 24.0, 114.0)
				_cap_cam.look_at(orig + Vector3(28.0, 3.0, 16.0), Vector3.UP)
			elif m == "brabant_traps_dragon":
				if region.farm_mgr_3d != null:
					region.farm_mgr_3d.build_all_defenses_demo()
				if region.dragon != null:
					GameState.set_dragon_max_stage(3)
					region.dragon.set_stage(3)
					var dy: float = region.world_builder.sample_ground_y(-30.0, 14.0)
					region.dragon.global_position = orig + Vector3(-30.0, dy + 0.1, 14.0)
				_cap_cam.global_position = orig + Vector3(-8.0, 7.2, 24.5)
				_cap_cam.look_at(orig + Vector3(-24.0, 2.2, 10.0), Vector3.UP)
			elif m == "ghent_korenlei":
				if region.world_clock != null:
					region.world_clock.set_time_and_weather(16.8, false)
				_cap_cam.global_position = orig + Vector3(-16.0, 10.5, 34.0)
				_cap_cam.look_at(orig + Vector3(4.0, 3.2, -16.0), Vector3.UP)
			elif m == "ghent_gravensteen":
				if region.world_clock != null:
					region.world_clock.set_time_and_weather(16.6, false)
				if region.player != null:
					region.player.global_position = orig + Vector3(-42.0, region.world_builder.sample_ground_y(-42.0, -44.0) + 0.15, -44.0)
				_cap_cam.global_position = orig + Vector3(-19.5, 14.0, -64.0)
				_cap_cam.look_at(orig + Vector3(-56.0, 9.0, -54.0), Vector3.UP)
			elif m == "ghent_toll":
				if region.player != null:
					region.player.global_position = orig + Vector3(13.8, region.world_builder.sample_ground_y(13.8, -31.5) + 0.15, -31.5)
				if region.diegetic_prompts != null:
					region.diegetic_prompts.step_prompts(1.0, Vector3(13.8, 1.0, -31.5), false)
				_cap_cam.global_position = orig + Vector3(1.5, 6.2, -18.5)
				_cap_cam.look_at(orig + Vector3(5.5, 1.8, -36.5), Vector3.UP)
			elif m == "ghent_portal":
				if region.player != null:
					region.player.global_position = orig + Vector3(101.0, region.world_builder.sample_ground_y(101.0, 4.0) + 0.15, 4.0)
				if region.diegetic_prompts != null:
					region.diegetic_prompts.step_prompts(1.0, Vector3(101.0, 1.0, 4.0), false)
				_cap_cam.global_position = orig + Vector3(95.0, 4.6, 13.5)
				_cap_cam.look_at(orig + Vector3(108.5, 2.8, 4.0), Vector3.UP)
			elif m == "brabant_diegetic":
				if region.world_clock != null:
					region.world_clock.set_time_and_weather(16.8, false)
				if region.player != null:
					region.player.global_position = orig + Vector3(15.5, region.world_builder.sample_ground_y(15.5, 26.5) + 0.15, 26.5)
				if region.diegetic_prompts != null:
					region.diegetic_prompts.step_prompts(1.0, Vector3(15.5, 1.0, 26.5), false)
				_cap_cam.global_position = orig + Vector3(9.0, 4.0, 34.5)
				_cap_cam.look_at(orig + Vector3(16.0, 1.8, 26.5), Vector3.UP)
			elif m == "brabant_east_arch":
				if region.player != null:
					region.player.global_position = orig + Vector3(114.0, region.world_builder.sample_ground_y(114.0, 10.0) + 0.15, 10.0)
				if region.diegetic_prompts != null:
					region.diegetic_prompts.step_prompts(1.0, Vector3(114.0, 1.0, 10.0), false)
				_cap_cam.global_position = orig + Vector3(107.0, 4.6, 18.5)
				_cap_cam.look_at(orig + Vector3(122.0, 2.8, 10.0), Vector3.UP)
			elif m == "bruges_wharf":
				region.apply_beat("ch1_harbor_errands", true)
				_cap_cam.global_position = Vector3(-4.0, 5.4, 15.5)
				_cap_cam.look_at(Vector3(-12.5, 2.2, 1.0), Vector3.UP)
			elif m == "bruges_dialogue":
				region.apply_beat("ch1_harbor_errands", true)
				_cap_cam.global_position = Vector3(-6.2, 2.3, 6.2)
				_cap_cam.look_at(Vector3(-10.5, 1.5, 2.0), Vector3.UP)
				main_dir.ui.show_dialogue([
					{"speaker": "Church Watchman", "portrait": "portrait_watchman.png", "text": "Keep clear of the Steenstraat gate after curfew, lad."}
				])
				if main_dir.ui.dialogue_panel != null:
					main_dir.ui.dialogue_panel.advance()
			elif m == "bruges_cottage_interior":
				region.apply_beat("ch1_willem_cottage", true)
				var c: Vector3 = region.interior_mgr.get_interior_zone_floor_pos("willem_cottage")
				var d = region.interior_mgr.get_door_by_id("willem_cottage")
				var fwd: Vector3 = d.global_transform.basis.z if d != null else Vector3.LEFT
				var right: Vector3 = d.global_transform.basis.x if d != null else Vector3.BACK
				if region.player != null:
					region.player.global_position = c + Vector3(0.0, 0.1, 0.0)
				_cap_cam.global_position = c + fwd * 1.55 - right * 1.85 + Vector3(0.0, 1.45, 0.0)
				_cap_cam.look_at(c - fwd * 1.1 + right * 0.8 + Vector3(0.0, 0.85, 0.0), Vector3.UP)
			elif m == "bruges_dawn":
				region.apply_beat("ch1_dawn_missing_clara", true)
				region.inspect_knot_clue()
				main_dir.ui.hide_all_overlays()
				main_dir.ui.set_hud_visible(true)
				_cap_cam.global_position = Vector3(-6.5, 4.4, 15.0)
				_cap_cam.look_at(Vector3(6.5, 1.4, -1.0), Vector3.UP)
			elif m == "bruges_ambush":
				region.apply_beat("ch1_brotherhood_ambush", true)
				_cap_cam.global_position = Vector3(1.5, 3.2, 8.8)
				_cap_cam.look_at(Vector3(8.5, 3.2, -3.5), Vector3.UP)
			elif m == "heverlee_cottage_interior" and region.interior_mgr != null:
				var c: Vector3 = region.interior_mgr.get_interior_zone_floor_pos("boys_cottage")
				var d = region.interior_mgr.get_door_by_id("boys_cottage")
				var fwd: Vector3 = d.global_transform.basis.z if d != null else Vector3.BACK
				var right: Vector3 = d.global_transform.basis.x if d != null else Vector3.RIGHT
				if region.player != null:
					region.player.global_position = c + Vector3(0.0, 0.1, 0.0)
				_cap_cam.global_position = c + fwd * 1.55 - right * 1.85 + Vector3(0.0, 1.45, 0.0)
				_cap_cam.look_at(c - fwd * 1.1 + right * 0.8 + Vector3(0.0, 0.85, 0.0), Vector3.UP)
	elif step_f == 20:
		var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots")
		DirAccess.make_dir_recursive_absolute(out_dir)
		var out_path := out_dir.path_join(str(shot["name"]))
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(out_path)
			print("CAPTURED: %s" % out_path)
		_cap_idx += 1
