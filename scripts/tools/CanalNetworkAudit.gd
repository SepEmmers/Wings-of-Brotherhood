class_name CanalNetworkAudit
extends RefCounted

## Comprehensive Boat Canal Network Audit (--canal-audit / --canal-audit-visual).
## 1. Programmatically verifies the entire 5-leg RiverTravelSystem canal network:
##    - Pier & polyline continuity, dock alignment, and 2D pier walkability.
##    - Continuous 3D swept-volume triangle-vs-box geometry scanning along every leg:
##        * HULL_CLIP (solid wall/building/prop intersecting barge hull)
##        * TERRAIN_CLIP (ground/cliff poking above water inside barge footprint)
##        * OVERHEAD_CLIP (low bridge/arch intersecting mast or passenger clearance)
##        * NO_WATER_UNDER_BARGE (missing water plane directly beneath barge)
##        * WATER_Y_MISMATCH (barge water_y differs from actual rendered water surface)
##        * WATER_Y_JUMP (abrupt elevation snap between consecutive samples)
##        * BANK_SCRAPE (canal bank / wall within tight lateral clearance of hull)
##    - End-to-end live voyage simulation (Port of Bruges -> Meuse Crossroads).
## 2. In --canal-audit-visual mode, captures fog-free chase & aerial screenshots
##    across all piers, corners, regular intervals, and flagged hotspots into
##    tools/audit_shots/canal_audit/ and generates an interactive index.html gallery.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")
const AerialHelper := preload("res://scripts/tools/VisualAuditAerialShots.gd")

const OUT_DIR := "tools/audit_shots/canal_audit"

# Barge clearance envelope (meters, in barge-local frame relative to water_y)
const HULL_HALF_W := 0.66
const HULL_HALF_L := 1.40
const HULL_Y_MIN := 0.16
const HULL_Y_MAX := 0.72
const MAST_HALF_W := 0.52
const MAST_HALF_L := 1.05
const MAST_Y_MAX := 1.92
const BANK_HALF_W := 1.08

var main = null
var active: bool = false
var _visual_mode: bool = false
var _filter_leg: int = -1
var _step_px: float = 96.0
var _photo_spacing_px: float = 700.0
var _aerial_spacing_px: float = 1800.0

# State machine: "scan" -> "voyage_sim" -> "capture" -> "done"
var _phase: String = "scan"
var _issues: Array[Dictionary] = []
var _samples: Array[Dictionary] = []
var _scan_queue: Array[Dictionary] = []
var _scan_idx: int = 0
var _photo_queue: Array[Dictionary] = []
var _photo_idx: int = -1
var _wait_frames: int = 0
var _captured_shots: Array[Dictionary] = []
var _voyage_report: Dictionary = {}

# Cached 3D scene mesh triangles binned into a 6m XZ spatial hash along the canal corridor
const GRID_CELL_M := 6.0
var _canal_segs_xz: Array[Array] = []  # [[Vector2(ax,az), Vector2(bx,bz)], ...]
var _cached_mount_key: String = ""
var _solid_grid: Dictionary = {}  # Vector2i -> Array[Array] where entry = [a, b, c, mname]
var _water_grid: Dictionary = {}  # Vector2i -> Array[Array] where entry = [a, b, c, mname]
var _indexed_mesh_ids: Dictionary = {}


static func should_run() -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s == "--canal-audit" or s == "--canal-audit-visual":
			return true
	return false


static func _has_flag(flag_name: String) -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(arg) == flag_name:
			return true
	return false


static func _get_float_arg(prefix: String, default_val: float) -> float:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with(prefix):
			var raw := s.substr(prefix.length()).strip_edges()
			if raw.is_valid_float():
				return float(raw)
	return default_val


static func _get_int_arg(prefix: String, default_val: int) -> int:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with(prefix):
			var raw := s.substr(prefix.length()).strip_edges()
			if raw.is_valid_int():
				return int(raw)
	return default_val


func start(main_node) -> void:
	main = main_node
	active = true
	GameState.suppress_item_banner = true
	GameState.hd2d_mode_enabled = true
	GameState.book2_started = true
	GameState.free_travel_unlocked = true

	_visual_mode = _has_flag("--canal-audit-visual")
	_filter_leg = _get_int_arg("--canal-leg=", -1)
	_step_px = maxf(36.0, _get_float_arg("--canal-step-px=", 96.0))
	_photo_spacing_px = maxf(200.0, _get_float_arg("--canal-photo-spacing=", 700.0))
	_aerial_spacing_px = maxf(600.0, _get_float_arg("--canal-aerial-spacing=", 1800.0))

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))

	# Boot into open-world free roam with midday clear lighting
	main._playtest_jump_to("open_world_free_roam")
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	if GameState.get("world_clock") != null:
		GameState.world_clock.reset(11.5, 0, true)

	_issues.clear()
	_samples.clear()
	_scan_queue.clear()
	_photo_queue.clear()
	_captured_shots.clear()

	_check_topology_and_piers()
	_build_canal_segments_xz()
	_build_scan_queue()
	_scan_idx = 0
	_phase = "scan"
	print("CANAL_AUDIT_START visual=%s legs=%s samples=%d step_px=%.0f" % [
		str(_visual_mode),
		("all" if _filter_leg < 0 else str(_filter_leg)),
		_scan_queue.size(),
		_step_px,
	])


func step(_delta: float) -> void:
	if not active or main == null:
		return

	if _phase == "scan":
		# Process up to 8 samples per frame so the window stays responsive and fast
		var batch := 0
		while _scan_idx < _scan_queue.size() and batch < 8:
			_run_sample_check(_scan_queue[_scan_idx])
			_scan_idx += 1
			batch += 1
		if _scan_idx >= _scan_queue.size():
			_phase = "voyage_sim"
		return

	if _phase == "voyage_sim":
		_run_live_voyage_simulation()
		if _visual_mode:
			_build_photo_queue()
			_photo_idx = -1
			_phase = "capture"
			_advance_photo()
		else:
			_finish_and_write_reports()
		return

	if _phase == "capture":
		if _wait_frames > 0:
			# Keep parked barge locked at the shot point during warmup frames
			_keep_barge_parked_for_current_photo()
			_wait_frames -= 1
			if _wait_frames == 0:
				_capture_current_photo()
				_advance_photo()
		return


# -------------------------------------------------------------------------
# 1. TOPOLOGY & PIER CHECKS
# -------------------------------------------------------------------------
func _check_topology_and_piers() -> void:
	for i in range(RiverTravel.PIERS.size()):
		var p: Dictionary = RiverTravel.PIERS[i]
		var rid := String(p["rid"])
		var off: Vector2 = Atlas.get_region_offset(rid)
		var pier_g: Vector2 = off + Vector2(p["pier_local"])
		var dock_g: Vector2 = off + Vector2(p["dock_local"])
		var hop_dist: float = pier_g.distance_to(dock_g)
		if hop_dist < 36.0 or hop_dist > 220.0:
			_add_issue("WARN", "PIER_HOP_DIST", -1, rid, pier_g, "Pier-to-dock hop distance is %.1fpx (expected 36..220px)." % hop_dist)

		if i < RiverTravel.RIVER_LEGS.size():
			var leg_start: Vector2 = Vector2(RiverTravel.RIVER_LEGS[i][0])
			var d_start: float = dock_g.distance_to(leg_start)
			if d_start > 24.0:
				_add_issue("WARN", "PIER_DOCK_MISMATCH", i, rid, dock_g, "Pier %d (%s) dock %s is %.1fpx from Leg %d start %s." % [i, rid, str(dock_g), d_start, i, str(leg_start)])
		if i > 0 and i - 1 < RiverTravel.RIVER_LEGS.size():
			var prev_leg: Array = RiverTravel.RIVER_LEGS[i - 1]
			var leg_end: Vector2 = Vector2(prev_leg[prev_leg.size() - 1])
			var d_end: float = dock_g.distance_to(leg_end)
			if d_end > 24.0:
				_add_issue("WARN", "PIER_DOCK_MISMATCH", i - 1, rid, dock_g, "Pier %d (%s) dock %s is %.1fpx from Leg %d end %s." % [i, rid, str(dock_g), d_end, i - 1, str(leg_end)])

	for k in range(RiverTravel.RIVER_LEGS.size() - 1):
		var a_leg: Array = RiverTravel.RIVER_LEGS[k]
		var b_leg: Array = RiverTravel.RIVER_LEGS[k + 1]
		var end_a: Vector2 = Vector2(a_leg[a_leg.size() - 1])
		var start_b: Vector2 = Vector2(b_leg[0])
		var gap: float = end_a.distance_to(start_b)
		if gap > 8.0:
			_add_issue("CRITICAL", "LEG_DISCONTINUITY", k, Atlas.get_nearest_overworld_region(end_a), end_a, "Gap of %.1fpx between Leg %d end %s and Leg %d start %s." % [gap, k, str(end_a), k + 1, str(start_b)])


func _build_scan_queue() -> void:
	for k in range(RiverTravel.RIVER_LEGS.size()):
		if _filter_leg >= 0 and k != _filter_leg:
			continue
		var leg: Array = RiverTravel.RIVER_LEGS[k]
		var cum_d := 0.0
		var prev_wy := NAN
		for s in range(leg.size() - 1):
			var p0 := Vector2(leg[s])
			var p1 := Vector2(leg[s + 1])
			var seg_len := p0.distance_to(p1)
			if seg_len < 1.0:
				continue
			var dir2 := (p1 - p0) / seg_len
			var steps := maxi(1, int(ceil(seg_len / _step_px)))
			for j in range(steps + (1 if s == leg.size() - 2 else 0)):
				var frac := clampf(float(j) / float(steps), 0.0, 1.0)
				var g2d := p0.lerp(p1, frac)
				var is_corner := (j == 0 and s > 0)
				var wy := RiverTravel._water_y_for_global_2d(g2d)
				_scan_queue.append({
					"leg": k,
					"seg": s,
					"dist_px": cum_d + seg_len * frac,
					"g2d": g2d,
					"dir2": dir2,
					"water_y": wy,
					"prev_water_y": prev_wy,
					"is_corner": is_corner,
				})
				prev_wy = wy
			cum_d += seg_len


# -------------------------------------------------------------------------
# 2. 3D STREAMING & SWEPT-VOLUME GEOMETRY SCANNER
# -------------------------------------------------------------------------
func _stream_to_global_2d(g2d: Vector2) -> void:
	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	var target_rid: String = Atlas.get_nearest_overworld_region(g2d)
	var loc_pos: Vector2 = Atlas.global_to_local(target_rid, g2d)
	if wsm != null:
		var mounted: Dictionary = wsm.mounted_regions
		if not mounted.has(target_rid):
			if wsm.has_method("teleport_to_region"):
				wsm.teleport_to_region(target_rid, loc_pos, {"skip_intro": true, "hatched_state": GameState.brabant_hatched})
		if main.player != null:
			main.player.position = g2d
		for _i in range(2):
			if wsm.has_method("step"):
				wsm.step(0.05)
			elif wsm.has_method("step_streaming"):
				wsm.step_streaming(0.05)
	if wh != null and wh.has_method("step"):
		var mounted2: Dictionary = wsm.mounted_regions if wsm != null else {}
		wh.step(0.016, main.active_region, mounted2)


func _build_canal_segments_xz() -> void:
	_canal_segs_xz.clear()
	for k in range(RiverTravel.RIVER_LEGS.size()):
		if _filter_leg >= 0 and k != _filter_leg:
			continue
		var leg: Array = RiverTravel.RIVER_LEGS[k]
		for s in range(leg.size() - 1):
			var a3 := _global_2d_to_3d(Vector2(leg[s]), 0.0)
			var b3 := _global_2d_to_3d(Vector2(leg[s + 1]), 0.0)
			_canal_segs_xz.append([Vector2(a3.x, a3.z), Vector2(b3.x, b3.z)])


func _aabb_near_canal(aabb: AABB, pad: float) -> bool:
	var rx0 := aabb.position.x - pad
	var rx1 := aabb.end.x + pad
	var rz0 := aabb.position.z - pad
	var rz1 := aabb.end.z + pad
	for seg in _canal_segs_xz:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var sx0 := minf(a.x, b.x)
		var sx1 := maxf(a.x, b.x)
		var sz0 := minf(a.y, b.y)
		var sz1 := maxf(a.y, b.y)
		if sx1 >= rx0 and sx0 <= rx1 and sz1 >= rz0 and sz0 <= rz1:
			return true
	return false


func _pt_near_canal_xz(x: float, z: float, pad: float) -> bool:
	var p := Vector2(x, z)
	var pad2 := pad * pad
	for seg in _canal_segs_xz:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var len2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(0.0001, len2), 0.0, 1.0)
		var closest := a + ab * t
		if p.distance_squared_to(closest) <= pad2:
			return true
	return false


func _ensure_mesh_index_fresh() -> void:
	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	if wh == null or wh.get("world_3d") == null:
		return
	var keys: Array = wsm.mounted_regions.keys() if wsm != null else []
	keys.sort()
	var mount_key := ",".join(keys)
	if mount_key == _cached_mount_key and not _indexed_mesh_ids.is_empty():
		return
	_cached_mount_key = mount_key
	_solid_grid.clear()
	_water_grid.clear()
	_indexed_mesh_ids.clear()
	var w3: Node3D = wh.get("world_3d") as Node3D
	_collect_meshes_recursive(w3, false, false)


func _collect_meshes_recursive(node: Node, under_barge_root: bool, under_ignore: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	var nlow := node.name.to_lower()
	if under_ignore:
		return
	if nlow.contains("wildlife") or nlow.contains("atmosphere") or nlow.contains("weather") or nlow.contains("convoy") or nlow == "hlodroot":
		return
	var is_barge_root := under_barge_root or (node.name == "HD2DRiverBarges")
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			var kind := _classify_mesh(mi, is_barge_root)
			if kind != "ignore":
				var local_aabb := mi.mesh.get_aabb()
				var xf := mi.global_transform
				var world_aabb := _transform_aabb(local_aabb, xf)
				if _aabb_near_canal(world_aabb, 4.0):
					_index_mesh_triangles(mi, xf, kind)
	for ch in node.get_children():
		_collect_meshes_recursive(ch, is_barge_root, false)


func _index_mesh_triangles(mi: MeshInstance3D, xf: Transform3D, kind: String) -> void:
	_indexed_mesh_ids[mi.get_instance_id()] = true
	var faces: PackedVector3Array = mi.mesh.get_faces()
	var mname := _short_node_path(mi)
	var grid: Dictionary = _water_grid if kind == "water" else _solid_grid
	var i := 0
	while i + 2 < faces.size():
		var wa := xf * faces[i]
		var wb := xf * faces[i + 1]
		var wc := xf * faces[i + 2]
		i += 3
		var max_y := maxf(wa.y, maxf(wb.y, wc.y))
		var min_y := minf(wa.y, minf(wb.y, wc.y))
		if max_y < -3.0 or min_y > 8.5:
			continue
		var min_x := minf(wa.x, minf(wb.x, wc.x))
		var max_x := maxf(wa.x, maxf(wb.x, wc.x))
		var min_z := minf(wa.z, minf(wb.z, wc.z))
		var max_z := maxf(wa.z, maxf(wb.z, wc.z))
		# For huge water/ground quads, check AABB overlap with canal; for normal tris, check centroid near canal
		var span := maxf(max_x - min_x, max_z - min_z)
		if span <= 8.0:
			var cx := (wa.x + wb.x + wc.x) / 3.0
			var cz := (wa.z + wb.z + wc.z) / 3.0
			if not _pt_near_canal_xz(cx, cz, 4.5 + span * 0.5):
				continue
		var gx0 := int(floor(min_x / GRID_CELL_M))
		var gx1 := int(floor(max_x / GRID_CELL_M))
		var gz0 := int(floor(min_z / GRID_CELL_M))
		var gz1 := int(floor(max_z / GRID_CELL_M))
		var tri := [wa, wb, wc, mname]
		for gx in range(gx0, gx1 + 1):
			for gz in range(gz0, gz1 + 1):
				# Skip cells far from the canal even for giant water planes
				if span > 8.0 and not _pt_near_canal_xz((float(gx) + 0.5) * GRID_CELL_M, (float(gz) + 0.5) * GRID_CELL_M, GRID_CELL_M + 3.5):
					continue
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(tri)


func _classify_mesh(mi: MeshInstance3D, under_barge_root: bool) -> String:
	var mat = mi.material_override
	if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	if mat is ShaderMaterial:
		var sh: Shader = (mat as ShaderMaterial).shader
		if sh != null and sh.resource_path.to_lower().contains("water"):
			return "water"
	if mi.mesh is PlaneMesh and mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and sm.albedo_color.b > sm.albedo_color.r + 0.08:
			return "water"
	if mi.name.to_lower().contains("water"):
		return "water"
	if under_barge_root:
		# Non-water nodes under HD2DRiverBarges are the barge hulls/masts/bell-posts themselves
		return "ignore"
	if mi.mesh is SphereMesh and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		var smesh := mi.mesh as SphereMesh
		if smesh.radius <= 0.35:
			return "ignore"
	return "solid"


func _short_node_path(mi: MeshInstance3D) -> String:
	var parts: Array[String] = []
	var cur: Node = mi
	var depth := 0
	while cur != null and depth < 3:
		parts.push_front(cur.name)
		cur = cur.get_parent()
		depth += 1
	return "/".join(parts)


func _transform_aabb(aabb: AABB, xf: Transform3D) -> AABB:
	var p := aabb.position
	var s := aabb.size
	var corners := [
		p,
		p + Vector3(s.x, 0, 0),
		p + Vector3(0, s.y, 0),
		p + Vector3(0, 0, s.z),
		p + Vector3(s.x, s.y, 0),
		p + Vector3(s.x, 0, s.z),
		p + Vector3(0, s.y, s.z),
		p + s,
	]
	var out := AABB(xf * corners[0], Vector3.ZERO)
	for i in range(1, 8):
		out = out.expand(xf * corners[i])
	return out


func _global_2d_to_3d(p2d: Vector2, y_val: float) -> Vector3:
	return Vector3(
		(p2d.x - Atlas.GLOBAL_3D_ORIGIN_2D.x) / Atlas.CANONICAL_PX_PER_M,
		y_val,
		(p2d.y - Atlas.GLOBAL_3D_ORIGIN_2D.y) / Atlas.CANONICAL_PX_PER_M
	)


func _run_sample_check(item: Dictionary) -> void:
	var leg: int = int(item["leg"])
	var g2d: Vector2 = Vector2(item["g2d"])
	var dir2: Vector2 = Vector2(item["dir2"])
	var wy: float = float(item["water_y"])
	var prev_wy: float = float(item["prev_water_y"])
	var rid: String = Atlas.get_nearest_overworld_region(g2d)

	_stream_to_global_2d(g2d)
	_ensure_mesh_index_fresh()

	var sample_issues: Array[String] = []
	var pos3 := _global_2d_to_3d(g2d, wy)

	# Check A: Abrupt water elevation jump
	if not is_nan(prev_wy) and absf(wy - prev_wy) > 0.25:
		sample_issues.append("WATER_Y_JUMP")
		_add_issue("WARN", "WATER_Y_JUMP", leg, rid, g2d, "Barge water_y jumped from %.2fm to %.2fm (delta %.2fm)." % [prev_wy, wy, wy - prev_wy])

	# Check B: Water surface beneath barge
	var water_hit := _sample_water_y_at(pos3.x, pos3.z, wy)
	if not bool(water_hit["found"]):
		sample_issues.append("NO_WATER")
		_add_issue("CRITICAL", "NO_WATER", leg, rid, g2d, "No 3D water plane found beneath barge at (%.0f, %.0f) [expected wy=%.2fm]." % [g2d.x, g2d.y, wy])
	else:
		var actual_wy: float = float(water_hit["y"])
		var dy: float = absf(actual_wy - wy)
		if dy > 0.35:
			sample_issues.append("WATER_Y_MISMATCH")
			_add_issue("CRITICAL", "WATER_Y_MISMATCH", leg, rid, g2d, "Barge wy=%.2fm vs rendered water plane y=%.2fm (delta %.2fm, mesh=%s)." % [wy, actual_wy, dy, str(water_hit["mesh"])])

	# Check C: 3D Solid Triangle-vs-Box Clipping Scan (hull, terrain, overhead, bank)
	var geom := _scan_barge_clearance(pos3, dir2, wy)
	if bool(geom["hull_clip"]):
		sample_issues.append("HULL_CLIP")
		_add_issue("CRITICAL", "HULL_CLIP", leg, rid, g2d, "Solid mesh intersects barge hull (max_y=%.2fm above wy, mesh=%s)." % [float(geom["hull_max_ly"]), str(geom["hull_mesh"])])
	if bool(geom["terrain_clip"]):
		sample_issues.append("TERRAIN_CLIP")
		_add_issue("CRITICAL", "TERRAIN_CLIP", leg, rid, g2d, "Flat terrain/ground pokes above water inside barge hull (max_y=%.2fm above wy, mesh=%s)." % [float(geom["terrain_max_ly"]), str(geom["terrain_mesh"])])
	if bool(geom["overhead_clip"]):
		sample_issues.append("OVERHEAD_CLIP")
		_add_issue("CRITICAL", "OVERHEAD_CLIP", leg, rid, g2d, "Overhead structure/bridge clips barge mast/boy clearance (min_y=%.2fm above wy, mesh=%s)." % [float(geom["overhead_min_ly"]), str(geom["overhead_mesh"])])
	if bool(geom["bank_scrape"]) and not bool(geom["hull_clip"]):
		sample_issues.append("BANK_SCRAPE")
		_add_issue("WARN", "BANK_SCRAPE", leg, rid, g2d, "Canal bank/wall within tight lateral margin of hull (mesh=%s)." % str(geom["bank_mesh"]))

	_samples.append({
		"leg": leg,
		"dist_px": float(item["dist_px"]),
		"g2d": g2d,
		"dir2": dir2,
		"water_y": wy,
		"rid": rid,
		"is_corner": bool(item["is_corner"]),
		"issues": sample_issues,
	})


func _sample_water_y_at(wx: float, wz: float, expected_wy: float) -> Dictionary:
	var found := false
	var best_y := 0.0
	var best_err := INF
	var best_mesh := ""
	var gx := int(floor(wx / GRID_CELL_M))
	var gz := int(floor(wz / GRID_CELL_M))
	var tris = _water_grid.get(Vector2i(gx, gz))
	if tris is Array:
		for tri in (tris as Array):
			var hit_y := _tri_sample_y_xz(tri[0], tri[1], tri[2], wx, wz)
			if not is_nan(hit_y):
				var err := absf(hit_y - expected_wy)
				if err < best_err:
					best_err = err
					best_y = hit_y
					best_mesh = str(tri[3])
					found = true
	return {"found": found, "y": best_y, "mesh": best_mesh}


func _tri_sample_y_xz(a: Vector3, b: Vector3, c: Vector3, px: float, pz: float) -> float:
	var min_x := minf(a.x, minf(b.x, c.x))
	var max_x := maxf(a.x, maxf(b.x, c.x))
	if px < min_x - 0.01 or px > max_x + 0.01:
		return NAN
	var min_z := minf(a.z, minf(b.z, c.z))
	var max_z := maxf(a.z, maxf(b.z, c.z))
	if pz < min_z - 0.01 or pz > max_z + 0.01:
		return NAN
	var v0x := c.x - a.x
	var v0z := c.z - a.z
	var v1x := b.x - a.x
	var v1z := b.z - a.z
	var v2x := px - a.x
	var v2z := pz - a.z
	var dot00 := v0x * v0x + v0z * v0z
	var dot01 := v0x * v1x + v0z * v1z
	var dot02 := v0x * v2x + v0z * v2z
	var dot11 := v1x * v1x + v1z * v1z
	var dot12 := v1x * v2x + v1z * v2z
	var denom := dot00 * dot11 - dot01 * dot01
	if absf(denom) < 0.000001:
		return NAN
	var inv := 1.0 / denom
	var u := (dot11 * dot02 - dot01 * dot12) * inv
	var v := (dot00 * dot12 - dot01 * dot02) * inv
	if u >= -0.01 and v >= -0.01 and (u + v) <= 1.01:
		return a.y + u * (c.y - a.y) + v * (b.y - a.y)
	return NAN


func _scan_barge_clearance(pos3: Vector3, dir2: Vector2, wy: float) -> Dictionary:
	var fwd := Vector3(dir2.x, 0.0, dir2.y).normalized()
	if fwd.length_squared() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var hull_clip := false
	var hull_max_ly := 0.0
	var hull_mesh := ""
	var terrain_clip := false
	var terrain_max_ly := 0.0
	var terrain_mesh := ""
	var overhead_clip := false
	var overhead_min_ly := 99.0
	var overhead_mesh := ""
	var bank_scrape := false
	var bank_mesh := ""

	var gx0 := int(floor((pos3.x - 2.3) / GRID_CELL_M))
	var gx1 := int(floor((pos3.x + 2.3) / GRID_CELL_M))
	var gz0 := int(floor((pos3.z - 2.3) / GRID_CELL_M))
	var gz1 := int(floor((pos3.z + 2.3) / GRID_CELL_M))

	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var tris = _solid_grid.get(Vector2i(gx, gz))
			if not (tris is Array):
				continue
			for tri in (tris as Array):
				var wa: Vector3 = tri[0]
				var wb: Vector3 = tri[1]
				var wc: Vector3 = tri[2]
				var mname: String = str(tri[3])

				# Quick world Y reject
				var tri_max_y := maxf(wa.y, maxf(wb.y, wc.y))
				var tri_min_y := minf(wa.y, minf(wb.y, wc.y))
				if tri_max_y < wy + HULL_Y_MIN or tri_min_y > wy + MAST_Y_MAX:
					continue

				# Transform triangle vertices to barge-local space (lx=right, ly=y-wy, lz=fwd)
				var da := wa - pos3
				var db := wb - pos3
				var dc := wc - pos3
				var la := Vector3(da.dot(right), wa.y - wy, da.dot(fwd))
				var lb := Vector3(db.dot(right), wb.y - wy, db.dot(fwd))
				var lc := Vector3(dc.dot(right), wc.y - wy, dc.dot(fwd))

				var min_lx := minf(la.x, minf(lb.x, lc.x))
				var max_lx := maxf(la.x, maxf(lb.x, lc.x))
				if max_lx < -BANK_HALF_W or min_lx > BANK_HALF_W:
					continue
				var min_lz := minf(la.z, minf(lb.z, lc.z))
				var max_lz := maxf(la.z, maxf(lb.z, lc.z))
				if max_lz < -HULL_HALF_L or min_lz > HULL_HALF_L:
					continue

				var n := (lb - la).cross(lc - la)
				var nlen := n.length()
				var is_flat_top := (nlen > 0.0001 and absf(n.y / nlen) > 0.88)

				# Exact 3D triangle-vs-AABB checks for each clearance zone
				if _tri_intersects_aabb(la, lb, lc, Vector3(-HULL_HALF_W, HULL_Y_MIN, -HULL_HALF_L), Vector3(HULL_HALF_W, HULL_Y_MAX, HULL_HALF_L)):
					var peak_ly := minf(HULL_Y_MAX, maxf(la.y, maxf(lb.y, lc.y)))
					if is_flat_top and peak_ly <= 0.55:
						terrain_clip = true
						if peak_ly > terrain_max_ly:
							terrain_max_ly = peak_ly
							terrain_mesh = mname
					else:
						hull_clip = true
						if peak_ly > hull_max_ly:
							hull_max_ly = peak_ly
							hull_mesh = mname
				elif _tri_intersects_aabb(la, lb, lc, Vector3(-MAST_HALF_W, HULL_Y_MAX, -MAST_HALF_L), Vector3(MAST_HALF_W, MAST_Y_MAX, MAST_HALF_L)):
					overhead_clip = true
					var low_ly := maxf(HULL_Y_MAX, minf(la.y, minf(lb.y, lc.y)))
					if low_ly < overhead_min_ly:
						overhead_min_ly = low_ly
						overhead_mesh = mname
				elif not bank_scrape and _tri_intersects_aabb(la, lb, lc, Vector3(-BANK_HALF_W, HULL_Y_MIN, -HULL_HALF_L), Vector3(BANK_HALF_W, HULL_Y_MAX, HULL_HALF_L)):
					bank_scrape = true
					bank_mesh = mname

	return {
		"hull_clip": hull_clip,
		"hull_max_ly": hull_max_ly,
		"hull_mesh": hull_mesh,
		"terrain_clip": terrain_clip,
		"terrain_max_ly": terrain_max_ly,
		"terrain_mesh": terrain_mesh,
		"overhead_clip": overhead_clip,
		"overhead_min_ly": overhead_min_ly,
		"overhead_mesh": overhead_mesh,
		"bank_scrape": bank_scrape,
		"bank_mesh": bank_mesh,
	}


func _tri_intersects_aabb(a: Vector3, b: Vector3, c: Vector3, bmin: Vector3, bmax: Vector3) -> bool:
	# 1. Triangle AABB vs box AABB
	if maxf(a.x, maxf(b.x, c.x)) < bmin.x or minf(a.x, minf(b.x, c.x)) > bmax.x:
		return false
	if maxf(a.y, maxf(b.y, c.y)) < bmin.y or minf(a.y, minf(b.y, c.y)) > bmax.y:
		return false
	if maxf(a.z, maxf(b.z, c.z)) < bmin.z or minf(a.z, minf(b.z, c.z)) > bmax.z:
		return false
	# 2. Any vertex inside box
	if _pt_in_box(a, bmin, bmax) or _pt_in_box(b, bmin, bmax) or _pt_in_box(c, bmin, bmax):
		return true
	# 3. Any triangle edge intersects box (slab test)
	if _seg_intersects_box(a, b, bmin, bmax) or _seg_intersects_box(b, c, bmin, bmax) or _seg_intersects_box(c, a, bmin, bmax):
		return true
	# 4. Box center vertical/diagonal rays through triangle (handles huge slabs whose edges lie outside the box!)
	var cx := (bmin.x + bmax.x) * 0.5
	var cz := (bmin.z + bmax.z) * 0.5
	var hy := _tri_sample_y_xz(a, b, c, cx, cz)
	if not is_nan(hy) and hy >= bmin.y and hy <= bmax.y:
		return true
	# Also test 4 box corners in XZ for large sloped/flat terrain quads
	for sx in [bmin.x, bmax.x]:
		for sz in [bmin.z, bmax.z]:
			var cy := _tri_sample_y_xz(a, b, c, sx, sz)
			if not is_nan(cy) and cy >= bmin.y and cy <= bmax.y:
				return true
	return false


func _pt_in_box(p: Vector3, bmin: Vector3, bmax: Vector3) -> bool:
	return p.x >= bmin.x and p.x <= bmax.x and p.y >= bmin.y and p.y <= bmax.y and p.z >= bmin.z and p.z <= bmax.z


func _seg_intersects_box(p0: Vector3, p1: Vector3, bmin: Vector3, bmax: Vector3) -> bool:
	var d := p1 - p0
	var tmin := 0.0
	var tmax := 1.0
	for axis in range(3):
		var o: float = p0[axis]
		var dir: float = d[axis]
		var mn: float = bmin[axis]
		var mx: float = bmax[axis]
		if absf(dir) < 0.000001:
			if o < mn or o > mx:
				return false
		else:
			var inv := 1.0 / dir
			var t1 := (mn - o) * inv
			var t2 := (mx - o) * inv
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return false
	return true


# -------------------------------------------------------------------------
# 3. LIVE END-TO-END VOYAGE SIMULATION
# -------------------------------------------------------------------------
func _run_live_voyage_simulation() -> void:
	var start_rid := "bruges"
	var end_rid := "meuse_crossroads"
	if _filter_leg >= 0 and _filter_leg < RiverTravel.PIERS.size() - 1:
		start_rid = String(RiverTravel.PIERS[_filter_leg]["rid"])
		end_rid = String(RiverTravel.PIERS[_filter_leg + 1]["rid"])

	var start_pier := RiverTravel.get_pier_for_region(start_rid)
	var start_g := Atlas.get_region_offset(start_rid) + Vector2(start_pier["pier_local"])
	_stream_to_global_2d(start_g)
	if main.player != null:
		main.player.position = start_g

	RiverTravel.start_voyage(main, start_rid, end_rid)
	var saw_board := false
	var saw_sail := false
	var saw_disembark := false
	var ticks := 0
	var nan_err := false
	var wsm = main.get("world_stream_manager")
	while RiverTravel.is_voyage_active() and ticks < 1200:
		var ph := int(RiverTravel.voyage.get("phase", -1))
		if ph == RiverTravel.PHASE_BOARD_HOP:
			saw_board = true
		elif ph == RiverTravel.PHASE_SAILING:
			saw_sail = true
		elif ph == RiverTravel.PHASE_DISEMBARK_HOP:
			saw_disembark = true
		RiverTravel.step_voyage(0.20)
		if main.player != null and (not is_finite(main.player.position.x) or not is_finite(main.player.position.y)):
			nan_err = true
			break
		if wsm != null and ticks % 8 == 0:
			if wsm.has_method("step"):
				wsm.step(0.05)
			elif wsm.has_method("step_streaming"):
				wsm.step_streaming(0.05)
		ticks += 1

	var completed := not RiverTravel.is_voyage_active() and not nan_err
	var dest_pier := RiverTravel.get_pier_for_region(end_rid)
	var dest_g := Atlas.get_region_offset(end_rid) + Vector2(dest_pier["pier_local"])
	var end_err_px: float = float(main.player.position.distance_to(dest_g)) if main.player != null else 9999.0
	if not completed or not saw_board or not saw_sail or not saw_disembark or end_err_px > 40.0:
		_add_issue("CRITICAL", "VOYAGE_SIM_FAIL", _filter_leg, end_rid, dest_g, "Live voyage %s->%s failed (completed=%s board=%s sail=%s disembark=%s end_err=%.1fpx ticks=%d)." % [
			start_rid, end_rid, str(completed), str(saw_board), str(saw_sail), str(saw_disembark), end_err_px, ticks
		])
	_voyage_report = {
		"origin": start_rid,
		"dest": end_rid,
		"completed": completed,
		"saw_board": saw_board,
		"saw_sail": saw_sail,
		"saw_disembark": saw_disembark,
		"end_err_px": snappedf(end_err_px, 0.1),
		"ticks": ticks,
	}
	RiverTravel.cancel_voyage(main)


# -------------------------------------------------------------------------
# 4. VISUAL CAPTURE GALLERY BUILDER (FOG-FREE CHASE + AERIAL)
# -------------------------------------------------------------------------
func _build_photo_queue() -> void:
	_photo_queue.clear()
	# A. All 6 Piers (or piers bounding the filtered leg)
	for i in range(RiverTravel.PIERS.size()):
		if _filter_leg >= 0 and i != _filter_leg and i != _filter_leg + 1:
			continue
		var p: Dictionary = RiverTravel.PIERS[i]
		var rid := String(p["rid"])
		var dock_g := Atlas.get_region_offset(rid) + Vector2(p["dock_local"])
		var ddir := Vector2(p["depart_dir"])
		var wy := RiverTravel._water_y_for_global_2d(dock_g)
		_photo_queue.append({
			"id": "pier_%d_%s" % [i, rid],
			"kind": "pier",
			"leg": i,
			"rid": rid,
			"g2d": dock_g,
			"dir2": ddir,
			"water_y": wy,
			"pitch": 42.0,
			"dist": 22.0,
			"yaw": -18.0,
			"fov": 40.0,
			"park_barge": false,
			"issues": [],
			"label": "Pier %d: %s" % [i, String(p["name"])],
		})

	# B. Canal chase shots (regular intervals + corners + ALL flagged hotspots) & aerial overviews
	var last_chase_d: Dictionary = {}
	var last_aerial_d: Dictionary = {}
	var last_hotspot_pos: Array[Vector2] = []
	var leg_counters: Dictionary = {}

	for samp in _samples:
		var leg: int = int(samp["leg"])
		var d_px: float = float(samp["dist_px"])
		var g2d: Vector2 = Vector2(samp["g2d"])
		var dir2: Vector2 = Vector2(samp["dir2"])
		var wy: float = float(samp["water_y"])
		var rid: String = str(samp["rid"])
		var iss: Array = samp["issues"]
		var is_corner: bool = bool(samp["is_corner"])
		var has_issue := not iss.is_empty()

		var want_chase := false
		var reason := "interval"
		if is_corner:
			want_chase = true
			reason = "corner"
		elif has_issue:
			var too_close := false
			for hp in last_hotspot_pos:
				if hp.distance_to(g2d) < 260.0:
					too_close = true
					break
			if not too_close:
				want_chase = true
				reason = "issue"
				last_hotspot_pos.append(g2d)
		elif (not last_chase_d.has(leg)) or (d_px - float(last_chase_d[leg]) >= _photo_spacing_px):
			want_chase = true
			reason = "interval"

		if want_chase:
			last_chase_d[leg] = d_px
			var idx := int(leg_counters.get(leg, 0)) + 1
			leg_counters[leg] = idx
			# Angle camera slightly behind and to the quarter of the barge heading
			var barge_yaw_deg := rad_to_deg(atan2(-dir2.x, -dir2.y)) + 28.0
			_photo_queue.append({
				"id": "leg%d_%02d_chase_%s" % [leg, idx, reason],
				"kind": "chase",
				"leg": leg,
				"rid": rid,
				"g2d": g2d,
				"dir2": dir2,
				"water_y": wy,
				"pitch": 36.0,
				"dist": 18.0,
				"yaw": barge_yaw_deg,
				"fov": 42.0,
				"park_barge": true,
				"issues": iss.duplicate(),
				"label": "Leg %d #%02d (%s) — %s @ (%.0f, %.0f)" % [leg, idx, reason, rid, g2d.x, g2d.y],
			})

		if (not last_aerial_d.has(leg)) or (d_px - float(last_aerial_d[leg]) >= _aerial_spacing_px):
			last_aerial_d[leg] = d_px
			var aidx := int(leg_counters.get("a_%d" % leg, 0)) + 1
			leg_counters["a_%d" % leg] = aidx
			_photo_queue.append({
				"id": "leg%d_aerial_%02d" % [leg, aidx],
				"kind": "aerial",
				"leg": leg,
				"rid": rid,
				"g2d": g2d,
				"dir2": dir2,
				"water_y": wy,
				"pitch": 68.0,
				"dist": 78.0,
				"yaw": 0.0,
				"fov": 44.0,
				"park_barge": true,
				"issues": iss.duplicate(),
				"label": "Leg %d Aerial #%02d — %s @ (%.0f, %.0f)" % [leg, aidx, rid, g2d.x, g2d.y],
			})


func _advance_photo() -> void:
	_photo_idx += 1
	if _photo_idx >= _photo_queue.size():
		RiverTravel.cancel_voyage(main)
		_finish_and_write_reports()
		return
	var spec: Dictionary = _photo_queue[_photo_idx]
	var g2d: Vector2 = Vector2(spec["g2d"])
	_stream_to_global_2d(g2d)
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	_keep_barge_parked_for_current_photo()
	AerialHelper.apply_aerial_and_fog_overrides(main, true, true, {
		"pitch_deg": float(spec["pitch"]),
		"yaw_deg": float(spec["yaw"]),
		"dist": float(spec["dist"]),
		"fov": float(spec["fov"]),
		"far": 700.0,
		"focus_2d": g2d,
	})
	_wait_frames = 4


func _keep_barge_parked_for_current_photo() -> void:
	if _photo_idx < 0 or _photo_idx >= _photo_queue.size():
		return
	var spec: Dictionary = _photo_queue[_photo_idx]
	var g2d: Vector2 = Vector2(spec["g2d"])
	if bool(spec.get("park_barge", false)):
		var dir2: Vector2 = Vector2(spec["dir2"])
		var wy: float = float(spec["water_y"])
		RiverTravel.voyage = {
			"active": true,
			"phase": RiverTravel.PHASE_SAILING,
			"t": 0.0,
			"origin_rid": "",
			"dest_rid": "",
			"origin_pier_2d": g2d,
			"dest_pier_2d": g2d + dir2 * 100000.0,
			"path": [g2d, g2d + dir2 * 100000.0],
			"cum_len": [0.0, 100000.0],
			"total_len": 100000.0,
			"dist": 0.0,
			"cur_global_2d": g2d,
			"boy_global_2d": g2d,
			"hop_height_m": 0.0,
			"dir_2d": dir2,
			"water_y": wy,
			"director": main,
		}
		if main.player != null:
			main.player.position = g2d
			main.player.visible = true
			main.player.cutscene_hidden = false
	else:
		RiverTravel.cancel_voyage(main)


func _capture_current_photo() -> void:
	var spec: Dictionary = _photo_queue[_photo_idx]
	var tex: ViewportTexture = main.get_viewport().get_texture()
	if tex == null:
		return
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return
	var fname := "%s.png" % str(spec["id"])
	var save_path := ProjectSettings.globalize_path("res://%s/%s" % [OUT_DIR, fname])
	var err := img.save_png(save_path)
	if err == OK:
		_captured_shots.append({
			"id": str(spec["id"]),
			"file": fname,
			"kind": str(spec["kind"]),
			"leg": int(spec["leg"]),
			"rid": str(spec["rid"]),
			"x": int(round(Vector2(spec["g2d"]).x)),
			"y": int(round(Vector2(spec["g2d"]).y)),
			"issues": spec["issues"],
			"label": str(spec["label"]),
		})


# -------------------------------------------------------------------------
# 5. REPORTING & INTERACTIVE HTML GALLERY
# -------------------------------------------------------------------------
func _add_issue(severity: String, code: String, leg: int, rid: String, g2d: Vector2, detail: String) -> void:
	_issues.append({
		"severity": severity,
		"code": code,
		"leg": leg,
		"rid": rid,
		"x": int(round(g2d.x)),
		"y": int(round(g2d.y)),
		"detail": detail,
	})


func _finish_and_write_reports() -> void:
	var counts: Dictionary = {}
	var crit_count := 0
	var warn_count := 0
	for iss in _issues:
		var c := str(iss["code"])
		counts[c] = int(counts.get(c, 0)) + 1
		if str(iss["severity"]) == "CRITICAL":
			crit_count += 1
		else:
			warn_count += 1

	var report := {
		"samples_checked": _samples.size(),
		"shots_captured": _captured_shots.size(),
		"critical_count": crit_count,
		"warn_count": warn_count,
		"issue_counts_by_code": counts,
		"voyage_simulation": _voyage_report,
		"issues": _issues,
		"shots": _captured_shots,
	}

	var json_path := ProjectSettings.globalize_path("res://%s/canal_audit_report.json" % OUT_DIR)
	var jf := FileAccess.open(json_path, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(report, "\t"))
		jf.close()

	var txt_lines: Array[String] = [
		"=== BOAT CANAL NETWORK AUDIT REPORT ===",
		"Samples checked : %d (step=%.0fpx)" % [_samples.size(), _step_px],
		"Shots captured  : %d" % _captured_shots.size(),
		"CRITICAL issues : %d" % crit_count,
		"WARN issues     : %d" % warn_count,
		"Live voyage sim : %s" % JSON.stringify(_voyage_report),
		"",
		"--- Issue Breakdown ---",
	]
	for k in counts.keys():
		txt_lines.append("  %-20s : %d" % [str(k), int(counts[k])])
	txt_lines.append("")
	txt_lines.append("--- Detailed Findings ---")
	for iss in _issues:
		txt_lines.append("[%s] %-18s leg=%d region=%-16s pos=(%d,%d) %s" % [
			str(iss["severity"]), str(iss["code"]), int(iss["leg"]), str(iss["rid"]),
			int(iss["x"]), int(iss["y"]), str(iss["detail"])
		])

	var txt_path := ProjectSettings.globalize_path("res://%s/canal_audit_report.txt" % OUT_DIR)
	var tf := FileAccess.open(txt_path, FileAccess.WRITE)
	if tf != null:
		tf.store_string("\n".join(txt_lines))
		tf.close()

	if _visual_mode:
		_write_html_gallery(report)

	print("CANAL_AUDIT_SUMMARY samples=%d shots=%d critical=%d warn=%d counts=%s" % [
		_samples.size(), _captured_shots.size(), crit_count, warn_count, JSON.stringify(counts)
	])
	print("CANAL_AUDIT_VOYAGE %s" % JSON.stringify(_voyage_report))
	print("CANAL_AUDIT_REPORT %s" % txt_path)
	if _visual_mode:
		print("CANAL_AUDIT_GALLERY %s" % ProjectSettings.globalize_path("res://%s/index.html" % OUT_DIR))
	active = false
	main.get_tree().quit(0)


func _write_html_gallery(report: Dictionary) -> void:
	var data_json := JSON.stringify(report)
	var html := """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>Boat Canal Network Audit — Rapid Review</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #111419; color: #e6edf3; height: 100vh; display: flex; flex-direction: column; overflow: hidden; }
  header { background: #1a1f26; border-bottom: 1px solid #30363d; padding: 10px 16px; display: flex; flex-wrap: wrap; gap: 8px; align-items: center; justify-content: space-between; flex-shrink: 0; }
  .stats { font-size: 12px; color: #9da7b3; margin-top: 2px; }
  .stats b { color: #e6edf3; }
  .stats .g { color: #56d364; }
  .stats .r { color: #ff7b72; }
  .controls { display: flex; flex-wrap: wrap; gap: 5px; align-items: center; }
  button { background: #262c34; color: #e6edf3; border: 1px solid #444c56; border-radius: 6px; padding: 5px 9px; cursor: pointer; font-size: 12px; }
  button:hover { background: #323942; }
  button.active { background: #1f6feb; border-color: #388bfd; }
  button.copy-btn { background: #238636; border-color: #2ea043; font-weight: 600; }
  button.mode-btn { background: #3b2e5a; border-color: #8957e5; font-weight: 600; }
  button.danger-btn { background: #3d1d20; border-color: #f85149; color: #ffb4ae; }

  #review-wrap { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: space-between; padding: 12px 18px 16px; overflow: hidden; }
  .prog-bar { width: 100%; max-width: 1180px; height: 6px; background: #21262d; border-radius: 99px; overflow: hidden; margin-bottom: 8px; flex-shrink: 0; }
  .prog-fill { height: 100%; background: #388bfd; width: 0%; transition: width 0.15s ease; }
  .review-meta { width: 100%; max-width: 1180px; display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 8px; flex-shrink: 0; }
  .shot-id { font-family: ui-monospace, monospace; font-size: 14px; color: #79c0ff; font-weight: 700; }
  .lbl { font-size: 13px; color: #adbac7; }
  .badges { display: flex; flex-wrap: wrap; gap: 5px; align-items: center; }
  .badge { font-size: 11px; padding: 2px 7px; border-radius: 4px; font-weight: 700; }
  .b-ok { background: #1b4721; color: #56d364; }
  .b-err { background: #5a1e1e; color: #ff7b72; }
  .b-warn { background: #523b12; color: #e3b341; }
  .b-good { background: #14532d; color: #4ade80; border: 1px solid #22c55e; }
  .b-bad { background: #7f1d1d; color: #fca5a5; border: 1px solid #ef4444; }

  .stage { flex: 1; min-height: 0; width: 100%; max-width: 1180px; display: flex; align-items: center; justify-content: center; position: relative; border-radius: 10px; background: #0a0d12; border: 2px solid #262c34; overflow: hidden; transition: border-color 0.12s ease, box-shadow 0.12s ease; }
  .stage.flash-good { border-color: #2ea043; box-shadow: 0 0 28px rgba(46,160,67,0.45); }
  .stage.flash-bad { border-color: #f85149; box-shadow: 0 0 28px rgba(248,81,73,0.45); }
  .stage img { max-width: 100%; max-height: 100%; object-fit: contain; display: block; }
  .empty-state { text-align: center; padding: 30px; color: #adbac7; }
  .empty-state h2 { margin: 0 0 10px; color: #e6edf3; }

  .action-bar { width: 100%; max-width: 1180px; display: flex; align-items: center; justify-content: center; gap: 12px; margin-top: 12px; flex-shrink: 0; }
  .act-bad { background: #7f1d1d; border: 1px solid #ef4444; color: #fff; font-size: 15px; font-weight: 700; padding: 10px 26px; border-radius: 8px; }
  .act-bad:hover { background: #991b1b; }
  .act-good { background: #14532d; border: 1px solid #22c55e; color: #fff; font-size: 15px; font-weight: 700; padding: 10px 26px; border-radius: 8px; }
  .act-good:hover { background: #166534; }
  .act-nav { padding: 10px 14px; font-size: 13px; border-radius: 8px; }
  .hint { font-size: 12px; color: #768390; margin-top: 6px; text-align: center; flex-shrink: 0; }

  #grid-wrap { flex: 1; overflow-y: auto; display: none; padding: 14px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(320px, 1fr)); gap: 12px; }
  .card { background: #1a1f26; border: 2px solid #30363d; border-radius: 8px; overflow: hidden; cursor: pointer; display: flex; flex-direction: column; }
  .card.v-bad { border-color: #f85149; }
  .card.v-good { border-color: #2ea043; }
  .card img { width: 100%; height: 185px; object-fit: cover; display: block; background: #0d1117; }
  .card .meta { padding: 8px 10px; display: flex; flex-direction: column; gap: 5px; }
  .card .row { display: flex; justify-content: space-between; align-items: center; gap: 6px; }
</style>
</head>
<body>
<header>
  <div>
    <strong>Boat Canal Audit</strong>
    <div class="stats" id="stats"></div>
  </div>
  <div class="controls">
    <button data-f="all" class="active">All</button>
    <button data-f="unreviewed">Unreviewed</button>
    <button data-f="bad">Bad Only</button>
    <button data-f="issues">Auto-Flagged</button>
    <button data-f="pier">Piers</button>
    <button data-f="chase">Chase</button>
    <button data-f="aerial">Aerial</button>
    <button data-f="leg0">Leg 0</button>
    <button data-f="leg1">Leg 1</button>
    <button data-f="leg2">Leg 2</button>
    <button data-f="leg3">Leg 3</button>
    <button data-f="leg4">Leg 4</button>
    <button class="mode-btn" id="modeBtn">Grid View</button>
    <button class="copy-btn" id="copyBtn">Copy Bad (0)</button>
    <button class="danger-btn" id="resetBtn" title="Clear saved Good/Bad marks">Reset</button>
  </div>
</header>

<div id="review-wrap">
  <div class="prog-bar"><div class="prog-fill" id="progFill"></div></div>
  <div class="review-meta">
    <div>
      <span class="shot-id" id="rId"></span>
      <span class="lbl" id="rLbl" style="margin-left:8px;"></span>
    </div>
    <div class="badges" id="rBadges"></div>
  </div>
  <div class="stage" id="stage">
    <img id="rImg" src="" alt="" />
    <div class="empty-state" id="rEmpty" style="display:none;"></div>
  </div>
  <div class="action-bar">
    <button class="act-bad" id="btnBad">&larr; Bad [Left]</button>
    <button class="act-nav" id="btnPrev">Undo / Prev [Backspace]</button>
    <button class="act-nav" id="btnSkip">Skip [Down]</button>
    <button class="act-good" id="btnGood">Good [Right] &rarr;</button>
  </div>
  <div class="hint">Keys: <b>&larr; Left</b> = Bad &amp; Next &nbsp;|&nbsp; <b>&rarr; Right</b> = Good &amp; Next &nbsp;|&nbsp; <b>Backspace / Z</b> = Prev &nbsp;|&nbsp; <b>&darr; Down</b> = Skip &nbsp;|&nbsp; <b>G</b> = Toggle Grid</div>
</div>

<div id="grid-wrap"><div class="grid" id="grid"></div></div>

<script>
const REPORT = __REPORT_JSON__;
const STORE_KEY = 'canal_audit_verdicts_v1';
let verdicts = {};
try { verdicts = JSON.parse(localStorage.getItem(STORE_KEY) || '{}') || {}; } catch (e) { verdicts = {}; }

let curFilter = 'all';
let viewMode = 'review'; // 'review' | 'grid'
let filtered = [];
let curIdx = 0;

function saveVerdicts() {
  try { localStorage.setItem(STORE_KEY, JSON.stringify(verdicts)); } catch (e) {}
}

function getFilteredShots() {
  return REPORT.shots.filter(s => {
    const hasIss = s.issues && s.issues.length > 0;
    const v = verdicts[s.id] || '';
    if (curFilter === 'unreviewed') return !v;
    if (curFilter === 'bad') return v === 'bad';
    if (curFilter === 'issues') return hasIss;
    if (['pier','chase','aerial'].includes(curFilter)) return s.kind === curFilter;
    if (curFilter.startsWith('leg')) return s.leg === parseInt(curFilter.slice(3));
    return true;
  });
}

function updateStats() {
  let goodN = 0, badN = 0;
  for (const s of REPORT.shots) {
    if (verdicts[s.id] === 'good') goodN++;
    else if (verdicts[s.id] === 'bad') badN++;
  }
  const posStr = filtered.length > 0 ? `${Math.min(curIdx + 1, filtered.length)} / ${filtered.length}` : '0 / 0';
  document.getElementById('stats').innerHTML =
    `Showing: <b>${posStr}</b> &nbsp;|&nbsp; Good: <b class="g">${goodN}</b> &nbsp;|&nbsp; Bad: <b class="r">${badN}</b> &nbsp;|&nbsp; Total: <b>${REPORT.shots.length}</b>`;
  document.getElementById('copyBtn').textContent = `Copy Bad (${badN})`;
}

function renderReview() {
  updateStats();
  const img = document.getElementById('rImg');
  const empty = document.getElementById('rEmpty');
  const fill = document.getElementById('progFill');

  if (filtered.length === 0 || curIdx >= filtered.length) {
    img.style.display = 'none';
    empty.style.display = 'block';
    document.getElementById('rId').textContent = 'Done';
    document.getElementById('rLbl').textContent = '';
    document.getElementById('rBadges').innerHTML = '';
    fill.style.width = '100%';
    const badIds = REPORT.shots.filter(s => verdicts[s.id] === 'bad').map(s => s.id);
    empty.innerHTML = `<h2>All photos in this filter reviewed!</h2>
      <p>Marked <b>${badIds.length}</b> bad shot(s). Click <b>Copy Bad (${badIds.length})</b> above to copy the IDs, or switch filter / press Backspace to revisit.</p>`;
    return;
  }

  img.style.display = 'block';
  empty.style.display = 'none';
  const s = filtered[curIdx];
  const hasIss = s.issues && s.issues.length > 0;
  const v = verdicts[s.id] || '';
  img.src = s.file;
  document.getElementById('rId').textContent = s.id;
  document.getElementById('rLbl').textContent = s.label;
  let bHtml = '';
  if (v === 'good') bHtml += '<span class="badge b-good">MARKED GOOD</span>';
  else if (v === 'bad') bHtml += '<span class="badge b-bad">MARKED BAD</span>';
  bHtml += hasIss
    ? s.issues.map(c => `<span class="badge ${c === 'BANK_SCRAPE' || c === 'WATER_Y_JUMP' ? 'b-warn' : 'b-err'}">${c}</span>`).join('')
    : '<span class="badge b-ok">AUTO CLEAN</span>';
  document.getElementById('rBadges').innerHTML = bHtml;
  fill.style.width = `${((curIdx + 1) / filtered.length) * 100}%`;

  // Preload next image for instant transitions
  if (curIdx + 1 < filtered.length) {
    const pre = new Image();
    pre.src = filtered[curIdx + 1].file;
  }
}

function renderGrid() {
  updateStats();
  const grid = document.getElementById('grid');
  grid.innerHTML = '';
  filtered.forEach((s, idx) => {
    const hasIss = s.issues && s.issues.length > 0;
    const v = verdicts[s.id] || '';
    const card = document.createElement('div');
    card.className = 'card' + (v === 'bad' ? ' v-bad' : (v === 'good' ? ' v-good' : ''));
    let badges = '';
    if (v === 'good') badges += '<span class="badge b-good">GOOD</span>';
    else if (v === 'bad') badges += '<span class="badge b-bad">BAD</span>';
    badges += hasIss
      ? s.issues.map(c => `<span class="badge ${c === 'BANK_SCRAPE' || c === 'WATER_Y_JUMP' ? 'b-warn' : 'b-err'}">${c}</span>`).join('')
      : '<span class="badge b-ok">CLEAN</span>';
    card.innerHTML = `
      <img src="${s.file}" loading="lazy" alt="${s.id}" />
      <div class="meta">
        <div class="row"><span class="shot-id">${s.id}</span></div>
        <div class="badges">${badges}</div>
        <div class="lbl">${s.label}</div>
      </div>`;
    card.onclick = () => {
      curIdx = idx;
      setMode('review');
    };
    grid.appendChild(card);
  });
}

function refresh(resetIndex) {
  filtered = getFilteredShots();
  if (resetIndex) curIdx = 0;
  if (curIdx > filtered.length) curIdx = filtered.length;
  if (viewMode === 'review') renderReview();
  else renderGrid();
}

function setMode(m) {
  viewMode = m;
  document.getElementById('review-wrap').style.display = (m === 'review') ? 'flex' : 'none';
  document.getElementById('grid-wrap').style.display = (m === 'grid') ? 'block' : 'none';
  document.getElementById('modeBtn').textContent = (m === 'review') ? 'Grid View' : 'Rapid Review';
  refresh(false);
}

function markCurrent(val) {
  if (viewMode !== 'review' || filtered.length === 0 || curIdx >= filtered.length) return;
  const s = filtered[curIdx];
  verdicts[s.id] = val;
  saveVerdicts();
  const stage = document.getElementById('stage');
  stage.classList.remove('flash-good', 'flash-bad');
  void stage.offsetWidth;
  stage.classList.add(val === 'good' ? 'flash-good' : 'flash-bad');
  setTimeout(() => stage.classList.remove('flash-good', 'flash-bad'), 140);
  if (curFilter === 'unreviewed' || curFilter === 'bad') {
    filtered = getFilteredShots();
    if (curIdx >= filtered.length) curIdx = filtered.length;
  } else {
    curIdx++;
  }
  renderReview();
}

function goPrev() {
  if (viewMode !== 'review') return;
  if (curIdx > 0) {
    curIdx--;
    renderReview();
  }
}

function skipNext() {
  if (viewMode !== 'review') return;
  if (curIdx < filtered.length) {
    curIdx++;
    renderReview();
  }
}

document.getElementById('btnBad').onclick = () => markCurrent('bad');
document.getElementById('btnGood').onclick = () => markCurrent('good');
document.getElementById('btnPrev').onclick = () => goPrev();
document.getElementById('btnSkip').onclick = () => skipNext();
document.getElementById('modeBtn').onclick = () => setMode(viewMode === 'review' ? 'grid' : 'review');

document.getElementById('resetBtn').onclick = () => {
  if (!confirm('Clear all saved Good/Bad marks?')) return;
  verdicts = {};
  saveVerdicts();
  refresh(true);
};

document.querySelectorAll('button[data-f]').forEach(btn => {
  btn.onclick = () => {
    document.querySelectorAll('button[data-f]').forEach(b => b.classList.remove('active'));
    btn.classList.add('active');
    curFilter = btn.dataset.f;
    refresh(true);
  };
});

document.getElementById('copyBtn').onclick = () => {
  const badIds = REPORT.shots.filter(s => verdicts[s.id] === 'bad').map(s => s.id);
  navigator.clipboard.writeText(badIds.join(', ')).then(() => {
    const b = document.getElementById('copyBtn');
    b.textContent = `Copied ${badIds.length}!`;
    setTimeout(() => updateStats(), 1300);
  });
};

document.addEventListener('keydown', (e) => {
  if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) return;
  if (e.key === 'ArrowRight') { e.preventDefault(); markCurrent('good'); }
  else if (e.key === 'ArrowLeft') { e.preventDefault(); markCurrent('bad'); }
  else if (e.key === 'Backspace' || e.key === 'z' || e.key === 'Z' || e.key === 'ArrowUp') { e.preventDefault(); goPrev(); }
  else if (e.key === 'ArrowDown') { e.preventDefault(); skipNext(); }
  else if (e.key === 'g' || e.key === 'G') { e.preventDefault(); setMode(viewMode === 'review' ? 'grid' : 'review'); }
});

refresh(true);
</script>
</body>
</html>
""".replace("__REPORT_JSON__", data_json)

	var html_path := ProjectSettings.globalize_path("res://%s/index.html" % OUT_DIR)
	var hf := FileAccess.open(html_path, FileAccess.WRITE)
	if hf != null:
		hf.store_string(html)
		hf.close()
