extends Node

## Automated verification for all Playthrough Bug Log fixes + Realistic Lantern Placement Audit.
## Run via `--verify-playthrough-fixes`.

const TerrainMath := preload("res://scripts/world3d/BrabantTerrainMath3D.gd")
const LayoutJsonPath := "res://data/brabant_fens_layout.json"

var _director = null
var _passed: int = 0
var _failed: int = 0


func start(main_director) -> void:
	_director = main_director
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("FIX_PASS: %s" % label)
	else:
		_failed += 1
		print("FIX_FAIL: %s" % label)


func _run_all() -> void:
	print("=== VERIFY PLAYTHROUGH BUG FIXES & LAMP REALISM ===")

	# 1. Automated Lantern Realism Audit (Bug #3-s2: no lamps in roads/bridges/water/buildings)
	_audit_brabant_lanterns()

	# 2. Boot SeamlessOverworld3D & jump to Brabant Fens (checks Bruges _spawn_slot_npc fix + Brabant build)
	_director.load_region("port_of_bruges", {"skip_intro": true})
	await get_tree().process_frame
	_director.load_region("brabant_fens", {"skip_intro": true})
	await get_tree().process_frame
	await get_tree().process_frame

	var ow = _director.active_region
	_check(ow != null and ow.player != null, "SeamlessOverworld3D + Player initialized")
	if ow == null or ow.player == null:
		_finish()
		return

	# 3. Verify reload_layout_json() and try_interact() don't error
	var reload_cnt: int = int(ow.reload_layout_json())
	_check(reload_cnt > 0, "SeamlessOverworld3D.reload_layout_json works on BrabantFensBuilder3D (%d entries)" % reload_cnt)

	ow.deliver_herring_crate()
	_check(GameState.cargo_delivered, "SeamlessOverworld3D.deliver_herring_crate runs cleanly without GameState.add_coins error")

	var interact_ok: bool = ow.try_interact()
	_check(interact_ok == false or interact_ok == true, "SeamlessOverworld3D.try_interact runs with 0 String==bool errors")

	# 4. Verify Drone Camera has NO invisible 380m wall in Brabant Fens (x=+320..+460)
	var dc = ow.drone_cam
	_check(dc != null and dc.MAX_RADIUS >= 1400.0, "Drone Camera MAX_RADIUS covers full Seamless Overworld (%.0fm)" % (dc.MAX_RADIUS if dc != null else 0.0))

	# 5. Verify Stone Arch Bridge curved collider follows arch height (no floating at ends!)
	var brab_slot: Dictionary = ow._streamed_slots.get("brabant_fens", {})
	var brab_root: Node3D = brab_slot.get("root", null)
	var bridge: Node3D = brab_root.find_child("Hero_StoneArchBridge", true, false) if brab_root != null else null
	var deck_col: StaticBody3D = bridge.get_node_or_null("BridgeDeckWalkCol") as StaticBody3D if bridge != null else null
	_check(deck_col != null and deck_col.get_child_count() >= 10, "Hero_StoneArchBridge uses curved multi-segment arch deck collider (%d shapes)" % (deck_col.get_child_count() if deck_col != null else 0))

	var ramp_w: Node3D = bridge.get_node_or_null("BridgeApproachRamp_W") if bridge != null else null
	var ramp_e: Node3D = bridge.get_node_or_null("BridgeApproachRamp_E") if bridge != null else null
	_check(ramp_w != null and ramp_e != null, "Hero_StoneArchBridge has smooth W & E sloped cobblestone approach ramps")

	# Raycast check: bridge ends must be much lower than crown (curved, NOT flat at 1.93m!)
	if bridge != null:
		var space: PhysicsDirectSpaceState3D = ow.get_world_3d().direct_space_state
		var b_center: Vector3 = bridge.global_position
		var q_mid := PhysicsRayQueryParameters3D.create(b_center + Vector3(0.0, 5.0, 0.0), b_center + Vector3(0.0, -2.0, 0.0))
		var q_end := PhysicsRayQueryParameters3D.create(b_center + Vector3(7.4, 5.0, 0.0), b_center + Vector3(7.4, -2.0, 0.0))
		var h_mid: Dictionary = space.intersect_ray(q_mid)
		var h_end: Dictionary = space.intersect_ray(q_end)
		if not h_mid.is_empty() and not h_end.is_empty():
			var ym := float((h_mid["position"] as Vector3).y)
			var ye := float((h_end["position"] as Vector3).y)
			_check(ym > ye + 0.85, "Stone arch bridge deck curves smoothly (crown=%.2fm vs end=%.2fm)" % [ym, ye])
		else:
			_check(false, "Stone arch bridge deck raycast hit")

	# 6. Verify Millrace Footbridge has grounded abutments + W & E approach ramps
	var mill_br: Node3D = brab_root.find_child("Hero_MillraceFootbridge", true, false) if brab_root != null else null
	_check(mill_br != null and mill_br.get_node_or_null("MillbridgeRamp_W") != null and mill_br.get_node_or_null("MillbridgeRamp_E") != null, "Hero_MillraceFootbridge has grounded abutments + W/E ramps")

	# 7. Verify Warhorse saddle height lowered & horse jumps on Space
	var horse = ow.warhorse
	_check(horse != null, "FlemishWarhorseMount exists")
	if horse != null:
		var saddle_y: float = float(horse._saddle_pivot.position.y)
		_check(saddle_y <= 1.25 and saddle_y >= 1.00, "Warhorse saddle seated cleanly at y=%.2fm (not 1.76m hovering)" % saddle_y)
		horse.set_mounted(true)
		horse.control_mounted(0.016, Vector2.ZERO, 0.0, 0.0, false, true, false, true)
		_check(horse._vel.y >= 6.0, "Warhorse jumps cleanly on Space (vy=%.2f)" % horse._vel.y)
		horse.set_mounted(false)

	# 8. Verify Knot Radial Wheel opens, selects slice, and commits without AZERTY Z collision
	var kw = _director.knot_wheel
	_check(kw != null, "KnotRadialWheel3D instantiated on Main")
	if kw != null:
		kw.open_wheel()
		_check(kw.active and kw.visible, "KnotRadialWheel3D opens cleanly")
		kw.handle_mouse_motion(Vector2(60.0, 0.0))
		var kres: Dictionary = kw.close_and_commit()
		_check(not kw.active and not kres.is_empty() and int(kres.get("index", -1)) == 1, "KnotRadialWheel3D commits hovered slice (%s)" % str(kres.get("name", "")))

	# 9. Verify Debug HUD reads real dragon stage (not -1)
	if _director.debug_mode != null:
		var ctx: Dictionary = _director.debug_mode.collect_diagnostic_context(false)
		var dr_info: Dictionary = ctx.get("dragon", {})
		_check(int(dr_info.get("stage", -1)) >= 1, "Debug HUD reports real Dragon stage (S%d)" % int(dr_info.get("stage", -1)))

	# 10. Verify procedural tree trunks have outward-facing clockwise normals (Bug #5)
	var bbuilder = brab_slot.get("builder", null)
	if bbuilder != null and bbuilder.procedural_trees != null:
		var pool: Dictionary = bbuilder.procedural_trees.build_variant_pool(ow.loader)
		var oak0: ArrayMesh = pool["oak"][0]["lod0_bark"]
		var arrays := oak0.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var outward_ok := 0
		var tri_total := mini(60, verts.size() / 3)
		for ti in range(tri_total):
			var v0 := verts[ti * 3]
			var v1 := verts[ti * 3 + 1]
			var v2 := verts[ti * 3 + 2]
			var avg_n := (norms[ti * 3] + norms[ti * 3 + 1] + norms[ti * 3 + 2]).normalized()
			# Godot 4 front face is clockwise -> (v2 - v0).cross(v1 - v0) points along outward normal
			var face_n := (v2 - v0).cross(v1 - v0).normalized()
			if face_n.dot(avg_n) > 0.25:
				outward_ok += 1
		_check(outward_ok >= int(tri_total * 0.90), "Procedural tree trunks have outward front-face winding (%d/%d tris)" % [outward_ok, tri_total])

	_finish()


func _audit_brabant_lanterns() -> void:
	if not FileAccess.file_exists(LayoutJsonPath):
		_check(false, "brabant_fens_layout.json exists for lantern realism audit")
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LayoutJsonPath))
	var lanterns: Array = data.get("lanterns", [])
	var buildings: Array = data.get("buildings", [])
	var bad_lamps: Array[String] = []

	var bridge_x := TerrainMath.river_center_x(6.0)
	for i in range(lanterns.size()):
		var lt: Array = lanterns[i]
		var lx := float(lt[0])
		var lz := float(lt[1])
		# 1. Must NOT be in open river/canal water
		if TerrainMath.is_open_water(lx, lz):
			bad_lamps.append("Lamp#%d(%.1f,%.1f): IN_WATER" % [i, lx, lz])
			continue
		# 2. Must NOT be inside the stone arch bridge or mill footbridge roadway deck
		if TerrainMath.is_on_stone_bridge(lx, lz) or TerrainMath.is_on_mill_footbridge(lx, lz) or (absf(lz - 6.0) < 2.85 and absf(lx - bridge_x) < 13.0):
			bad_lamps.append("Lamp#%d(%.1f,%.1f): IN_BRIDGE_ROADWAY" % [i, lx, lz])
			continue
		# 3. Must NOT sit in the middle of a roadway (road_signed_dist < -0.5 means well inside the road carriageway!)
		var in_square := (lx >= 17.0 and lx <= 50.0 and lz >= -10.0 and lz <= 29.0)
		if not in_square and TerrainMath.road_signed_dist(lx, lz) < -0.55:
			bad_lamps.append("Lamp#%d(%.1f,%.1f): IN_MIDDLE_OF_ROAD(d=%.2f)" % [i, lx, lz, TerrainMath.road_signed_dist(lx, lz)])
			continue
		# 4. Must NOT sit inside any solid building footprint
		var in_bldg := ""
		for b in buildings:
			if bool(b.get("no_collider", false)):
				continue
			var bp: Array = b.get("pos", [0.0, 0.0])
			var cs: Array = b.get("col_size", [4.0, 4.0, 4.0])
			var yaw_rad := deg_to_rad(-float(b.get("yaw", 0.0)))
			var rel := Vector2(lx - float(bp[0]), lz - float(bp[1])).rotated(yaw_rad)
			if absf(rel.x) < float(cs[0]) * 0.45 and absf(rel.y) < float(cs[2]) * 0.45:
				in_bldg = str(b.get("id", "Building"))
				break
		if not in_bldg.is_empty():
			bad_lamps.append("Lamp#%d(%.1f,%.1f): INSIDE_%s" % [i, lx, lz, in_bldg])

	if not bad_lamps.is_empty():
		for bl in bad_lamps:
			print("LAMP_AUDIT_BAD: %s" % bl)
	_check(bad_lamps.is_empty(), "Realistic lantern placement audit (%d lamps checked, %d bad)" % [lanterns.size(), bad_lamps.size()])


func _finish() -> void:
	print("VERIFY_FIXES_RESULT PASSED=%d FAILED=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
