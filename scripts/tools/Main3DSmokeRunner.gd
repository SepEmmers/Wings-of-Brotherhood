class_name Main3DSmokeRunner
extends Node

## Automated headless smoke verifier (`--smoke-3d-main`) and visual capture runner (`--capture-main-3d`)
## for the native Full-3D Main Game (`scenes/Main.tscn`).

const ZFightAuditScript := preload("res://scripts/village3d/Village3DZFightAudit.gd")
const CollisionAuditScript := preload("res://scripts/village3d/Village3DCollisionAudit.gd")
const AnimAuditScript := preload("res://scripts/village3d/Village3DAnimAudit.gd")
const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")

var main_dir = null
var _smoke: bool = false
var _capture: bool = false
var _frame: int = 0
var _done: bool = false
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

	if _smoke and _frame >= 18:
		_run_smoke_suite()
		_done = true


func _run_smoke_suite() -> void:
	var region = main_dir.active_region
	var fails: Array[String] = []

	# 1. Core architecture & WorldAtlas3D placement
	if region == null:
		fails.append("active_region is null")
	elif region.region_id != "heverlee_valley":
		fails.append("unexpected region_id=%s" % region.region_id)
	if not WorldAtlas3DScript.is_playable("heverlee_valley"):
		fails.append("WorldAtlas3D heverlee_valley not playable")
	if region.world_origin.distance_to(Vector3(1340.0, 0.0, 820.0)) > 0.1:
		fails.append("unexpected world_origin=%s" % str(region.world_origin))

	# 2. Title screen -> Embark flow
	if main_dir.ui == null or not main_dir.ui.is_title_visible():
		fails.append("Title screen did not boot visible")
	main_dir.embark_from_title("Bram")
	if main_dir.ui.is_title_visible():
		fails.append("Title screen still visible after embark")
	if GameState.player_name != "Bram":
		fails.append("GameState.player_name mismatch: %s" % GameState.player_name)

	# 3. Core 3D actors & lazy PixelAssets
	if region.player == null or region.dragon == null:
		fails.append("player or dragon missing")
	var heart_tex = main_dir.assets.get_tex("icon_heart_full.png")
	if heart_tex == null:
		fails.append("Lazy PixelAssets failed to load icon_heart_full.png")

	# 4. Z-fighting audit
	if region.world_builder != null:
		region.world_builder.update_ambient_motion(0.0)
	var zf = ZFightAuditScript.run_audit(region)
	var zf_h: int = int(zf.get("h_hits", 0))
	var zf_v: int = int(zf.get("v_hits", 0))
	print("MAIN3D_ZFIGHT_SUMMARY h_hits=%d v_hits=%d checked_meshes=%d checked_tris=%d" % [
		zf_h,
		zf_v,
		int(zf.get("checked_meshes", 0)),
		int(zf.get("checked_tris", 0)),
	])
	if zf_h > 0 or zf_v > 0:
		for h in zf.get("clusters", []):
			print("  ZFIGHT_HIT ", h)
		fails.append("Z-fighting detected h=%d v=%d" % [zf_h, zf_v])

	# 5. Solid collision audit
	var col_res = CollisionAuditScript.run_audit(region, region.world_builder.settlement_layout)
	print("MAIN3D_COLLISION_SUMMARY solid_meshes=%d covered=%d missing=%d" % [
		int(col_res.get("solid_meshes", 0)),
		int(col_res.get("covered", 0)),
		int(col_res.get("missing", 0)),
	])
	if int(col_res.get("missing", 0)) > 0:
		fails.append("Missing collisions: %d" % int(col_res.get("missing", 0)))

	# 6. Animation / FootIK audit
	var anim_res = AnimAuditScript.run_static_clip_audit(region.player, region.dragon)
	if not bool(anim_res.get("ok", false)):
		fails.append("AnimAudit failed: %s" % str(anim_res.get("errors", [])))
	else:
		print("MAIN3D_ANIM_AUDIT_PASS clips=%d dragon_clips=%d rage3d_native=%d" % [
			int(anim_res.get("player_clip_count", 0)),
			int(anim_res.get("dragon_clip_count", 0)),
			1 if (region.rage_bridge != null and region.rage_bridge.is_native) else 0,
		])

	# 7. Hooked milestone subsystem checks (when installed)
	if region.interior_mgr != null and region.interior_mgr.has_method("run_smoke_check"):
		var i_res: Dictionary = region.interior_mgr.run_smoke_check(region.player)
		if not bool(i_res.get("ok", false)):
			fails.append("Interior/PushDoor smoke failed: %s" % str(i_res.get("reason", "")))
		else:
			print("MAIN3D_INTERIOR_PASS doors=%d interiors=%d" % [int(i_res.get("doors", 0)), int(i_res.get("interiors", 0))])

	if region.sandbox_physics != null and region.sandbox_physics.has_method("run_smoke_check"):
		var s_res: Dictionary = region.sandbox_physics.run_smoke_check()
		if not bool(s_res.get("ok", false)):
			fails.append("SandboxPhysics3D smoke failed: %s" % str(s_res.get("reason", "")))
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
			fails.append("WorldClock3D smoke failed: %s" % str(wc_res.get("reason", "")))
		else:
			print("MAIN3D_CLOCK_PASS hour=%.2f rain=%d" % [float(wc_res.get("hour", 0.0)), 1 if wc_res.get("rain_ok", false) else 0])

	if region.farm_hoard != null and region.farm_hoard.has_method("run_smoke_check"):
		var f_res: Dictionary = region.farm_hoard.run_smoke_check()
		if not bool(f_res.get("ok", false)):
			fails.append("FarmAndHoard3D smoke failed: %s" % str(f_res.get("reason", "")))
		else:
			print("MAIN3D_FARM_PASS crops=%d hoard=%d" % [int(f_res.get("crops", 0)), int(f_res.get("hoard_value", 0))])

	if region.tithe_caper != null and region.tithe_caper.has_method("run_smoke_check"):
		var c_res: Dictionary = region.tithe_caper.run_smoke_check()
		if not bool(c_res.get("ok", false)):
			fails.append("TitheCaper3D smoke failed: %s" % str(c_res.get("reason", "")))
		else:
			print("MAIN3D_CAPER_PASS completed=%d" % [1 if c_res.get("completed", false) else 0])

	# 8. Foliage summary if present
	if region.world_builder != null and region.world_builder.foliage_system != null:
		var stats: Dictionary = region.world_builder.foliage_system.get_stats()
		print("MAIN3D_FOLIAGE_SUMMARY grass=%d sedge=%d wheat=%d reeds=%d flowers=%d ferns=%d batches=%d" % [
			int(stats.get("grass", 0)), int(stats.get("sedge", 0)), int(stats.get("wheat", 0)),
			int(stats.get("reeds", 0)), int(stats.get("flowers", 0)), int(stats.get("ferns", 0)),
			int(stats.get("batches", 0)),
		])

	if fails.is_empty():
		print("MAIN3D_SMOKE_PASS region=%s origin=%s" % [region.region_id, str(region.world_origin)])
	else:
		for f in fails:
			print("MAIN3D_SMOKE_FAIL ", f)

	get_tree().quit(0 if fails.is_empty() else 1)


func _setup_capture_shots() -> void:
	_cap_cam = Camera3D.new()
	_cap_cam.fov = 50.0
	_cap_cam.far = 1200.0
	add_child(_cap_cam)
	_cap_shots = [
		{"name": "main3d_title_screen.png", "mode": "title"},
		{"name": "main3d_square_hud.png", "mode": "play", "pos": Vector3(0.0, 2.8, 12.0), "look": Vector3(-1.5, 1.8, -4.0)},
		{"name": "main3d_cottage_door.png", "mode": "cottage_door"},
		{"name": "main3d_cottage_interior.png", "mode": "cottage_interior"},
		{"name": "main3d_tavern_interior.png", "mode": "tavern_interior"},
		{"name": "main3d_farm_still.png", "mode": "farm_still"},
		{"name": "main3d_tithe_camp.png", "mode": "play", "pos": Vector3(23.0, 3.6, 54.0), "look": Vector3(28.5, 1.2, 62.2)},
		{"name": "main3d_stage4_dragon.png", "mode": "stage4_dragon"},
	]
	_cap_idx = 0
	_frame = 0


func _step_capture() -> void:
	var region = main_dir.active_region
	if _cap_idx >= _cap_shots.size():
		_done = true
		get_tree().quit(0)
		return
	var shot: Dictionary = _cap_shots[_cap_idx]
	var step_f := _frame % 22
	if step_f == 1:
		var m := str(shot.get("mode", "play"))
		if m == "title":
			main_dir.ui.show_title_screen()
		else:
			if main_dir.ui.is_title_visible():
				main_dir.embark_from_title("Bram")
			_cap_cam.current = true
			if m == "play":
				_cap_cam.global_position = shot["pos"]
				_cap_cam.look_at(shot["look"], Vector3.UP)
			elif m == "cottage_door" and region.interior_mgr != null:
				var d = region.interior_mgr.get_door_by_id("boys_cottage")
				if d != null:
					d.apply_blast_impulse(d.global_position + Vector3(0.0, 1.0, 1.2), 12.0)
					var fwd: Vector3 = d.global_transform.basis.z
					_cap_cam.global_position = d.global_position + fwd * 4.4 + Vector3(0.6, 1.8, 0.0)
					_cap_cam.look_at(d.global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP)
			elif m == "cottage_interior" and region.interior_mgr != null:
				var c: Vector3 = region.interior_mgr.get_interior_zone_floor_pos("boys_cottage")
				var d = region.interior_mgr.get_door_by_id("boys_cottage")
				var fwd: Vector3 = d.global_transform.basis.z if d != null else Vector3.BACK
				var right: Vector3 = d.global_transform.basis.x if d != null else Vector3.RIGHT
				_cap_cam.global_position = c + fwd * 1.55 - right * 1.85 + Vector3(0.0, 1.45, 0.0)
				_cap_cam.look_at(c - fwd * 1.1 + right * 0.8 + Vector3(0.0, 0.85, 0.0), Vector3.UP)
			elif m == "tavern_interior" and region.interior_mgr != null:
				var c: Vector3 = region.interior_mgr.get_interior_zone_floor_pos("golden_goose_tavern")
				var d = region.interior_mgr.get_door_by_id("golden_goose_tavern")
				var fwd: Vector3 = d.global_transform.basis.z if d != null else Vector3.BACK
				var right: Vector3 = d.global_transform.basis.x if d != null else Vector3.RIGHT
				_cap_cam.global_position = c + fwd * 1.75 - right * 2.1 + Vector3(0.0, 1.55, 0.0)
				_cap_cam.look_at(c - fwd * 1.2 + right * 0.6 + Vector3(0.0, 0.90, 0.0), Vector3.UP)
			elif m == "farm_still" and region.farm_hoard != null:
				region.farm_hoard.install_copper_still()
				var pad: Vector3 = region.farm_hoard.get_delivery_pad_world_pos()
				_cap_cam.global_position = pad + Vector3(7.5, 4.2, 6.8)
				_cap_cam.look_at(pad + Vector3(1.5, 1.0, 1.5), Vector3.UP)
			elif m == "stage4_dragon" and region.dragon != null:
				region.dragon.set_stage(4)
				region.dragon.global_position = Vector3(68.0, 9.5, -18.0)
				region.dragon.rotation.y = deg_to_rad(-115.0)
				_cap_cam.global_position = Vector3(57.5, 11.2, -10.5)
				_cap_cam.look_at(region.dragon.global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	elif step_f == 16:
		var out_dir := ProjectSettings.globalize_path("res://tools/audit_shots")
		DirAccess.make_dir_recursive_absolute(out_dir)
		var out_path := out_dir.path_join(str(shot["name"]))
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(out_path)
			print("CAPTURED: %s" % out_path)
		_cap_idx += 1
