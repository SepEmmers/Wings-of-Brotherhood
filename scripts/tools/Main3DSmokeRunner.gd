class_name Main3DSmokeRunner
extends Node

## Automated headless smoke verifier (`--smoke-3d-main`) and visual capture runner (`--capture-main-3d`)
## for the native Full-3D Main Game (`scenes/Main.tscn`), covering BOTH Chapter 1 (`port_of_bruges`)
## and the Heverlee Valley 3D sandbox (`heverlee_valley`).

const ZFightAuditScript := preload("res://scripts/village3d/Village3DZFightAudit.gd")
const CollisionAuditScript := preload("res://scripts/village3d/Village3DCollisionAudit.gd")
const AnimAuditScript := preload("res://scripts/village3d/Village3DAnimAudit.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")

var main_dir = null
var _smoke: bool = false
var _capture: bool = false
var _frame: int = 0
var _done: bool = false
var _phase: int = 0
var _fails: Array[String] = []
var _cap_cam: Camera3D = null
var _cap_shots: Array[Dictionary] = []
var _cap_idx: int = 0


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
			# Switch region cleanly to verify zero shutdown crash & zero Heverlee regressions!
			main_dir.load_region("heverlee_valley")
			_phase = 1
			_frame = 0
		elif _phase == 1 and _frame >= 18:
			_run_heverlee_smoke()
			_done = true
			if _fails.is_empty():
				print("MAIN3D_SMOKE_PASS regions=port_of_bruges,heverlee_valley")
			else:
				for f in _fails:
					print("MAIN3D_SMOKE_FAIL ", f)
			get_tree().quit(0 if _fails.is_empty() else 1)


func _run_bruges_smoke() -> void:
	var region = main_dir.active_region
	if region == null or region.region_id != "port_of_bruges":
		_fails.append("expected default active_region=port_of_bruges, got %s" % (region.region_id if region != null else "null"))
		return
	if not WorldAtlas3DScript.is_playable("port_of_bruges"):
		_fails.append("WorldAtlas3D port_of_bruges not playable")

	# 1. Title screen -> Embark flow
	if main_dir.ui == null or not main_dir.ui.is_title_visible():
		_fails.append("Title screen did not boot visible")
	main_dir.embark_from_title("Bram")
	if main_dir.ui.is_title_visible():
		_fails.append("Title screen still visible after embark")
	if GameState.player_name != "Bram":
		_fails.append("GameState.player_name mismatch: %s" % GameState.player_name)

	# 2. Camera mouse-look verification via real Main._input() routing
	var p = region.player
	var yaw0: float = p._cam_yaw
	var pitch0: float = p._cam_pitch
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(40.0, -25.0)
	main_dir._input(mm)
	if absf(p._cam_yaw - yaw0) < 0.05 or absf(p._cam_pitch - pitch0) < 0.03:
		_fails.append("Camera mouse look failed via Main._input: dyaw=%.4f dpitch=%.4f" % [p._cam_yaw - yaw0, p._cam_pitch - pitch0])
	else:
		print("MAIN3D_CAM_LOOK_PASS dyaw=%.3f dpitch=%.3f" % [p._cam_yaw - yaw0, p._cam_pitch - pitch0])

	# 3. No-speaker-name dialogue & floating bark verification
	main_dir.ui.show_dialogue([
		{"speaker": "Guard", "portrait": "portrait_watchman.png", "text": "Guard: Move along, lad."}
	])
	var dbox = main_dir.ui.dialogue_panel
	if dbox.speaker_label.visible or not dbox.speaker_label.text.is_empty():
		_fails.append("DialogueBox still shows speaker label: '%s' vis=%s" % [dbox.speaker_label.text, str(dbox.speaker_label.visible)])
	if dbox.dialogue_full_text.begins_with("Guard:") or dbox.dialogue_full_text.begins_with("Watchman:"):
		_fails.append("DialogueBox did not strip speaker prefix: '%s'" % dbox.dialogue_full_text)
	main_dir.ui.advance_dialogue()
	main_dir.ui.advance_dialogue()
	if main_dir.ui.dialogue_active:
		_fails.append("DialogueBox did not close after advancing")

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
	_cap_cam.far = 1200.0
	add_child(_cap_cam)
	_cap_shots = [
		{"name": "ch1_title_harbor.png", "region": "port_of_bruges", "mode": "title"},
		{"name": "ch1_de_zwaan_wharf.png", "region": "port_of_bruges", "mode": "bruges_wharf"},
		{"name": "ch1_dialogue_clean.png", "region": "port_of_bruges", "mode": "bruges_dialogue"},
		{"name": "ch1_willem_cottage_interior.png", "region": "port_of_bruges", "mode": "bruges_cottage_interior"},
		{"name": "ch1_dawn_patrol_quay.png", "region": "port_of_bruges", "mode": "bruges_dawn"},
		{"name": "ch1_ambush_virelai.png", "region": "port_of_bruges", "mode": "bruges_ambush"},
		{"name": "main3d_cottage_interior.png", "region": "heverlee_valley", "mode": "heverlee_cottage_interior"},
	]
	_cap_idx = 0
	_frame = 0


func _step_capture() -> void:
	if _cap_idx >= _cap_shots.size():
		_done = true
		get_tree().quit(0)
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
			_cap_cam.current = true
			if m == "bruges_wharf":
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
