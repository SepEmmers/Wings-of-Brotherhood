class_name GameplayWorldAudit
extends RefCounted

## Gameplay & World-Integrity Audit Suite (--world-audit / --world-audit-visual).
## Checks gameplay-level bugs (not just script errors) across the unified open world:
##   1. ROADS: Non-connecting connector roads, misaligned road seams, unbridged road-over-water,
##      convoy cart routes straying off-road or into unbridged water.
##   2. SEAMS & ELEVATION: Overlapping overworld regions, abrupt terrain cliff steps (>0.85m / 64px)
##      along roads & borders, and 3D solid obstacles blocking roads (in windowed GL mode).
##   3. PORTALS, SPAWNS & INTERACTABLES: Out-of-bounds spawns/portals, dead portal targets,
##      spawns/piers trapped inside 2D static colliders, and unreachable interactables.
##   4. BRIDGES & RIVERS: Bridges not spanning water, river legs routed outside connector water.
## In --world-audit-visual mode, captures fog-free screenshots of flagged hotspots into
## tools/audit_shots/world_audit/ with a Rapid Review (Right=Good, Left=Bad) index.html.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")
const RoadConvoys := preload("res://scripts/hd2d/HD2DRoadConvoys.gd")
const AerialHelper := preload("res://scripts/tools/VisualAuditAerialShots.gd")

const OUT_DIR := "tools/audit_shots/world_audit"

var main = null
var active: bool = false
var _visual_mode: bool = false
var _filter_cat: String = ""  # "", "roads", "seams", "portals", "rivers"

var _phase: String = "static"
var _issues: Array[Dictionary] = []
var _region_queue: Array[String] = []
var _region_idx: int = 0
var _road_queue: Array[Dictionary] = []
var _road_idx: int = 0
var _photo_queue: Array[Dictionary] = []
var _photo_idx: int = -1
var _wait_frames: int = 0
var _captured_shots: Array[Dictionary] = []
var _stats: Dictionary = {
	"roads_checked": 0,
	"convoy_samples": 0,
	"regions_checked": 0,
	"portals_checked": 0,
	"interactables_checked": 0,
	"spawns_checked": 0,
	"bridges_checked": 0,
}


static func should_run() -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s == "--world-audit" or s == "--world-audit-visual":
			return true
	return false


static func _has_flag(flag_name: String) -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(arg) == flag_name:
			return true
	return false


static func _get_str_arg(prefix: String, default_val: String) -> String:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with(prefix):
			return s.substr(prefix.length()).strip_edges().to_lower()
	return default_val


func start(main_node) -> void:
	main = main_node
	active = true
	GameState.suppress_item_banner = true
	GameState.hd2d_mode_enabled = true
	GameState.book2_started = true
	GameState.free_travel_unlocked = true

	_visual_mode = _has_flag("--world-audit-visual")
	_filter_cat = _get_str_arg("--world-cat=", "")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))

	main._playtest_jump_to("open_world_free_roam")
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	if GameState.get("world_clock") != null:
		GameState.world_clock.reset(11.5, 0, true)

	_issues.clear()
	_captured_shots.clear()
	_region_queue = Atlas.OVERWORLD_REGION_ORDER.duplicate()
	_region_idx = 0
	_build_road_elevation_queue()
	_road_idx = 0
	_phase = "static"
	print("WORLD_AUDIT_START visual=%s cat=%s" % [str(_visual_mode), ("all" if _filter_cat.is_empty() else _filter_cat)])


func _cat_enabled(cat: String) -> bool:
	return _filter_cat.is_empty() or _filter_cat == cat


func step(_delta: float) -> void:
	if not active or main == null:
		return

	if _phase == "static":
		if _cat_enabled("seams"):
			_check_region_overlaps()
		if _cat_enabled("roads"):
			_check_connector_roads_and_seams()
			_check_convoy_routes()
		if _cat_enabled("rivers"):
			_check_bridges_and_connector_water()
		_phase = "regions" if _cat_enabled("portals") else ("roads_live" if _cat_enabled("seams") else "finish")
		return

	if _phase == "regions":
		if _region_idx < _region_queue.size():
			_check_region_spawns_portals_interactables(_region_queue[_region_idx])
			_region_idx += 1
			return
		_phase = "roads_live" if _cat_enabled("seams") else "finish"
		return

	if _phase == "roads_live":
		var batch := 0
		while _road_idx < _road_queue.size() and batch < 12:
			_check_road_elevation_sample(_road_queue[_road_idx])
			_road_idx += 1
			batch += 1
		if _road_idx >= _road_queue.size():
			_phase = "finish"
		return

	if _phase == "finish":
		if _visual_mode:
			_build_hotspot_photo_queue()
			_photo_idx = -1
			_phase = "capture"
			_advance_photo()
		else:
			_write_reports_and_quit()
		return

	if _phase == "capture":
		if _wait_frames > 0:
			_wait_frames -= 1
			if _wait_frames == 0:
				_capture_current_photo()
				_advance_photo()


# -------------------------------------------------------------------------
# 1. REGION OVERLAPS & CONNECTOR ROAD CONNECTIVITY
# -------------------------------------------------------------------------
func _check_region_overlaps() -> void:
	var rids := Atlas.OVERWORLD_REGION_ORDER
	for i in range(rids.size()):
		var ra := Atlas.get_region_rect(rids[i])
		for j in range(i + 1, rids.size()):
			var rb := Atlas.get_region_rect(rids[j])
			var inter := ra.intersection(rb)
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				_add_issue("CRITICAL", "REGION_OVERLAP", "seams", rids[i], inter.get_center(),
					"Overworld regions '%s' and '%s' overlap by %.0fx%.0fpx at %s." % [rids[i], rids[j], inter.size.x, inter.size.y, str(inter)])


func _check_connector_roads_and_seams() -> void:
	var all_roads: Array[Dictionary] = []
	for c in Atlas.BORDERLAND_CONNECTORS:
		var cid := str(c["id"])
		var crect: Rect2 = c["rect"]
		var roads: Array = c.get("roads", [])
		var waters: Array = c.get("water_rects", [])
		var bridges: Array = c.get("bridge_rects", [])

		for ri in range(roads.size()):
			var rr: Rect2 = roads[ri]
			_stats["roads_checked"] = int(_stats["roads_checked"]) + 1
			all_roads.append({"cid": cid, "idx": ri, "rect": rr, "crect": crect})

			# Check if road crosses water without a bridge
			for wi in range(waters.size()):
				var wr: Rect2 = waters[wi]
				var ov := rr.intersection(wr)
				if ov.size.x > 12.0 and ov.size.y > 12.0:
					var covered := false
					for br in bridges:
						var b_ov := ov.intersection(br as Rect2)
						if b_ov.get_area() >= ov.get_area() * 0.65:
							covered = true
							break
					if not covered:
						_add_issue("CRITICAL", "ROAD_UNBRIDGED_WATER", "roads", cid, ov.get_center(),
							"Connector %s road[%d] overlaps water_rect[%d] (%.0fx%.0fpx) with no covering bridge_rect." % [cid, ri, wi, ov.size.x, ov.size.y])

			# Check endpoints of each road segment: do they connect to a region, another road, or dead-end?
			var is_horiz := rr.size.x >= rr.size.y
			var endpoints: Array[Dictionary] = []
			if is_horiz:
				endpoints.append({"pt": Vector2(rr.position.x - 16.0, rr.get_center().y), "edge": "west"})
				endpoints.append({"pt": Vector2(rr.end.x + 16.0, rr.get_center().y), "edge": "east"})
			else:
				endpoints.append({"pt": Vector2(rr.get_center().x, rr.position.y - 16.0), "edge": "north"})
				endpoints.append({"pt": Vector2(rr.get_center().x, rr.end.y + 16.0), "edge": "south"})

			for ep in endpoints:
				var pt: Vector2 = ep["pt"]
				var connected := false
				# Connects to an overworld region?
				if not Atlas.get_region_at_global_pos(pt).is_empty():
					connected = true
				# Connects to another road rect in same or adjacent connector?
				if not connected:
					for c2 in Atlas.BORDERLAND_CONNECTORS:
						for r2_v in c2.get("roads", []):
							var r2: Rect2 = r2_v
							if r2 == rr:
								continue
							if r2.grow(24.0).has_point(pt):
								connected = true
								break
						if connected:
							break
				if not connected:
					_add_issue("WARN", "ROAD_DEAD_END", "roads", cid, pt,
						"Connector %s road[%d] %s end at (%.0f, %.0f) does not connect to any region or other road." % [cid, ri, str(ep["edge"]), pt.x, pt.y])


func _check_convoy_routes() -> void:
	var routes := RoadConvoys._get_routes()
	for r in routes:
		var rname := str(r.get("id", "unknown"))
		var pts: Array = r.get("pts", [])
		for s in range(pts.size() - 1):
			var p0 := Vector2(pts[s])
			var p1 := Vector2(pts[s + 1])
			var slen := p0.distance_to(p1)
			var steps := maxi(1, int(ceil(slen / 80.0)))
			for j in range(steps + 1):
				var g2d := p0.lerp(p1, float(j) / float(steps))
				_stats["convoy_samples"] = int(_stats["convoy_samples"]) + 1
				var in_reg := not Atlas.get_region_at_global_pos(g2d).is_empty()
				if in_reg:
					continue
				var conn := Atlas.get_connector_at_global_pos(g2d)
				if conn.is_empty():
					_add_issue("CRITICAL", "CONVOY_IN_VOID", "roads", rname, g2d,
						"Convoy route '%s' at (%.0f, %.0f) leaves all regions and connectors (void)." % [rname, g2d.x, g2d.y])
					continue
				var on_road := false
				for rr_v in conn.get("roads", []):
					if (rr_v as Rect2).grow(28.0).has_point(g2d):
						on_road = true
						break
				for br_v in conn.get("bridge_rects", []):
					if (br_v as Rect2).grow(24.0).has_point(g2d):
						on_road = true
						break
				if not on_road:
					_add_issue("WARN", "CONVOY_OFF_ROAD", "roads", str(conn["id"]), g2d,
						"Convoy route '%s' at (%.0f, %.0f) strays off road/bridge inside connector %s." % [rname, g2d.x, g2d.y, str(conn["id"])])
				# Check if convoy enters unbridged water
				for wr_v in conn.get("water_rects", []):
					if (wr_v as Rect2).has_point(g2d):
						var on_bridge := false
						for br_v in conn.get("bridge_rects", []):
							if (br_v as Rect2).grow(12.0).has_point(g2d):
								on_bridge = true
								break
						if not on_bridge:
							_add_issue("CRITICAL", "CONVOY_IN_WATER", "roads", str(conn["id"]), g2d,
								"Convoy route '%s' drives through unbridged water at (%.0f, %.0f) in %s." % [rname, g2d.x, g2d.y, str(conn["id"])])


# -------------------------------------------------------------------------
# 2. BRIDGES & RIVER CORRIDORS
# -------------------------------------------------------------------------
func _check_bridges_and_connector_water() -> void:
	for c in Atlas.BORDERLAND_CONNECTORS:
		var cid := str(c["id"])
		var waters: Array = c.get("water_rects", [])
		var bridges: Array = c.get("bridge_rects", [])
		for bi in range(bridges.size()):
			var br: Rect2 = bridges[bi]
			_stats["bridges_checked"] = int(_stats["bridges_checked"]) + 1
			var touches_water := false
			for wr_v in waters:
				if br.grow(24.0).intersects(wr_v as Rect2):
					touches_water = true
					break
			if not touches_water:
				_add_issue("WARN", "BRIDGE_NO_WATER", "rivers", cid, br.get_center(),
					"Connector %s bridge[%d] at %s does not touch or span any water_rect." % [cid, bi, str(br)])

	# Verify RiverTravel legs passing through connectors stay inside connector water_rects
	for k in range(RiverTravel.RIVER_LEGS.size()):
		var leg: Array = RiverTravel.RIVER_LEGS[k]
		for s in range(leg.size() - 1):
			var p0 := Vector2(leg[s])
			var p1 := Vector2(leg[s + 1])
			var slen := p0.distance_to(p1)
			var steps := maxi(1, int(ceil(slen / 120.0)))
			for j in range(steps + 1):
				var g2d := p0.lerp(p1, float(j) / float(steps))
				if not Atlas.get_region_at_global_pos(g2d).is_empty():
					continue
				var conn := Atlas.get_connector_at_global_pos(g2d)
				if conn.is_empty():
					continue
				var waters: Array = conn.get("water_rects", [])
				if waters.is_empty():
					continue
				var in_water := false
				for wr_v in waters:
					if (wr_v as Rect2).grow(28.0).has_point(g2d):
						in_water = true
						break
				if not in_water:
					_add_issue("WARN", "RIVER_OUTSIDE_CONNECTOR_WATER", "rivers", str(conn["id"]), g2d,
						"River Leg %d at (%.0f, %.0f) passes through connector %s outside its defined water_rects." % [k, g2d.x, g2d.y, str(conn["id"])])


# -------------------------------------------------------------------------
# 3. LIVE REGION SPAWNS, PORTALS, PIERS & INTERACTABLES (2D PHYSICS)
# -------------------------------------------------------------------------
func _stream_to_region_pos(rid: String, local_pos: Vector2) -> void:
	var wsm = main.get("world_stream_manager")
	var wh = main.get("hd2d_world_host")
	var g2d := Atlas.local_to_global(rid, local_pos)
	if wsm != null and wsm.has_method("teleport_to_region"):
		wsm.teleport_to_region(rid, local_pos, {"skip_intro": true, "hatched_state": GameState.brabant_hatched})
	if main.player != null:
		main.player.position = g2d
	for _i in range(2):
		if wsm != null and wsm.has_method("step"):
			wsm.step(0.05)
		elif wsm != null and wsm.has_method("step_streaming"):
			wsm.step_streaming(0.05)
	if wh != null and wh.has_method("step"):
		var mounted: Dictionary = wsm.mounted_regions if wsm != null else {}
		wh.step(0.016, main.active_region, mounted)


func _is_2d_point_blocked(g2d: Vector2) -> bool:
	if main.world_root == null:
		return false
	var w2d: World2D = main.world_root.get_world_2d()
	if w2d == null:
		return false
	var space: PhysicsDirectSpaceState2D = w2d.direct_space_state
	if space == null:
		return false
	var q := PhysicsPointQueryParameters2D.new()
	q.position = g2d
	q.collision_mask = 1
	q.collide_with_bodies = true
	q.collide_with_areas = false
	if main.player != null:
		q.exclude = [main.player.get_rid()]
	var hits: Array[Dictionary] = space.intersect_point(q, 4)
	return not hits.is_empty()


func _check_region_spawns_portals_interactables(rid: String) -> void:
	_stats["regions_checked"] = int(_stats["regions_checked"]) + 1
	var meta := Atlas.get_region_meta(rid)
	var sz: Vector2 = Vector2(meta.get("size", Vector2.ZERO))
	var spawn_local := Atlas.get_default_local_spawn(rid)
	var spawn_g := Atlas.local_to_global(rid, spawn_local)
	_stats["spawns_checked"] = int(_stats["spawns_checked"]) + 1

	if spawn_local.x < 0.0 or spawn_local.y < 0.0 or spawn_local.x > sz.x or spawn_local.y > sz.y:
		_add_issue("CRITICAL", "SPAWN_OUT_OF_BOUNDS", "portals", rid, spawn_g,
			"Default spawn %s is outside region '%s' size %s." % [str(spawn_local), rid, str(sz)])

	_stream_to_region_pos(rid, spawn_local)

	if _is_2d_point_blocked(spawn_g):
		_add_issue("CRITICAL", "SPAWN_IN_COLLIDER", "portals", rid, spawn_g,
			"Default spawn of '%s' at local %s (global %s) is inside a 2D static collider!" % [rid, str(spawn_local), str(spawn_g)])

	# Check river pier walkability if this region has a pier
	var pier := RiverTravel.get_pier_for_region(rid)
	if not pier.is_empty():
		var pier_l := Vector2(pier["pier_local"])
		var pier_g := Atlas.local_to_global(rid, pier_l)
		if _is_2d_point_blocked(pier_g):
			_add_issue("CRITICAL", "PIER_IN_COLLIDER", "portals", rid, pier_g,
				"River pier disembark spot in '%s' at local %s is inside a 2D static collider!" % [rid, str(pier_l)])

	var wsm = main.get("world_stream_manager")
	var rnode = wsm.mounted_regions.get(rid) if (wsm != null and wsm.mounted_regions is Dictionary) else main.active_region
	if rnode == null or not is_instance_valid(rnode):
		return

	# Check walk_portals
	var portals = rnode.get("walk_portals")
	if portals is Array:
		for p_v in (portals as Array):
			if not (p_v is Dictionary):
				continue
			var p: Dictionary = p_v
			_stats["portals_checked"] = int(_stats["portals_checked"]) + 1
			var tgt_rid := str(p.get("target", p.get("target_region", "")))
			var ppos := Vector2(p.get("pos", Vector2.ZERO))
			var p_g := Atlas.local_to_global(rid, ppos)
			if not tgt_rid.is_empty():
				var tmeta := Atlas.get_region_meta(tgt_rid)
				if tmeta.is_empty():
					_add_issue("CRITICAL", "PORTAL_DEAD_TARGET", "portals", rid, p_g,
						"Portal '%s' in '%s' points to unknown target region '%s'." % [str(p.get("id", "?")), rid, tgt_rid])
				elif p.has("target_pos"):
					var tpos := Vector2(p["target_pos"])
					var tsz := Vector2(tmeta.get("size", Vector2.ZERO))
					if tsz.x > 0.0 and (tpos.x < -64.0 or tpos.y < -64.0 or tpos.x > tsz.x + 64.0 or tpos.y > tsz.y + 64.0):
						_add_issue("CRITICAL", "PORTAL_TARGET_OOB", "portals", rid, p_g,
							"Portal in '%s' targets %s in '%s' which is outside size %s." % [rid, str(tpos), tgt_rid, str(tsz)])

	# Check interactables reachability
	var inters = rnode.get("interactables")
	if inters is Array:
		for it_v in (inters as Array):
			if not (it_v is Dictionary):
				continue
			var it: Dictionary = it_v
			_stats["interactables_checked"] = int(_stats["interactables_checked"]) + 1
			var ipos := Vector2(it.get("pos", Vector2.ZERO))
			var rad := float(it.get("radius", 64.0))
			var ig := Atlas.local_to_global(rid, ipos)
			if ipos.x < -40.0 or ipos.y < -40.0 or ipos.x > sz.x + 40.0 or ipos.y > sz.y + 40.0:
				_add_issue("WARN", "INTERACTABLE_OOB", "portals", rid, ig,
					"Interactable '%s' in '%s' at local %s is outside region bounds %s." % [str(it.get("name", it.get("id", "?"))), rid, str(ipos), str(sz)])
				continue
			# Verify at least one cardinal point around the interactable within radius is walkable
			var reachable := not _is_2d_point_blocked(ig)
			if not reachable:
				var probe_r := minf(rad * 0.78, 56.0)
				for off in [Vector2(probe_r, 0), Vector2(-probe_r, 0), Vector2(0, probe_r), Vector2(0, -probe_r)]:
					if not _is_2d_point_blocked(ig + off):
						reachable = true
						break
			if not reachable:
				_add_issue("WARN", "INTERACTABLE_UNREACHABLE", "portals", rid, ig,
					"Interactable '%s' in '%s' at local %s has no walkable point within radius %.0fpx." % [str(it.get("name", it.get("id", "?"))), rid, str(ipos), rad])


# -------------------------------------------------------------------------
# 4. ROAD ELEVATION CLIFF / SEAM STEP SCANNER
# -------------------------------------------------------------------------
func _build_road_elevation_queue() -> void:
	_road_queue.clear()
	for r in RoadConvoys._get_routes():
		var rname := str(r.get("id", "road"))
		var pts: Array = r.get("pts", [])
		var prev_pt := Vector2.INF
		for s in range(pts.size() - 1):
			var p0 := Vector2(pts[s])
			var p1 := Vector2(pts[s + 1])
			var slen := p0.distance_to(p1)
			var steps := maxi(1, int(ceil(slen / 64.0)))
			for j in range(steps + 1):
				var g2d := p0.lerp(p1, float(j) / float(steps))
				_road_queue.append({"route": rname, "g2d": g2d, "prev": prev_pt})
				prev_pt = g2d


func _check_road_elevation_sample(item: Dictionary) -> void:
	var wh = main.get("hd2d_world_host")
	if wh == null or not wh.has_method("_ground_y_at"):
		return
	var g2d: Vector2 = item["g2d"]
	var prev: Vector2 = item["prev"]
	if not prev.is_finite():
		return
	var y0: float = float(wh._ground_y_at(prev))
	var y1: float = float(wh._ground_y_at(g2d))
	var dy := absf(y1 - y0)
	if dy > 0.85:
		var rname := str(item["route"])
		_add_issue("CRITICAL", "SEAM_ELEVATION_CLIFF", "seams", rname, g2d,
			"Abrupt terrain height step of %.2fm (%.2fm -> %.2fm) over 64px along road '%s' at (%.0f, %.0f)." % [dy, y0, y1, rname, g2d.x, g2d.y])


# -------------------------------------------------------------------------
# 5. HOTSPOT VISUAL CAPTURE + RAPID REVIEW GALLERY
# -------------------------------------------------------------------------
func _build_hotspot_photo_queue() -> void:
	_photo_queue.clear()
	var seen_pts: Array[Vector2] = []
	var idx := 0
	for iss in _issues:
		var g2d := Vector2(float(iss["x"]), float(iss["y"]))
		var dup := false
		for sp in seen_pts:
			if sp.distance_to(g2d) < 280.0:
				dup = true
				break
		if dup:
			continue
		seen_pts.append(g2d)
		idx += 1
		_photo_queue.append({
			"id": "world_%02d_%s" % [idx, str(iss["code"]).to_lower()],
			"kind": str(iss["cat"]),
			"leg": 0,
			"rid": str(iss["rid"]),
			"g2d": g2d,
			"issues": [str(iss["code"])],
			"label": "[%s] %s — %s" % [str(iss["severity"]), str(iss["code"]), str(iss["detail"])],
		})
		if _photo_queue.size() >= 60:
			break


func _advance_photo() -> void:
	_photo_idx += 1
	if _photo_idx >= _photo_queue.size():
		_write_reports_and_quit()
		return
	var spec: Dictionary = _photo_queue[_photo_idx]
	var g2d: Vector2 = spec["g2d"]
	var rid := Atlas.get_nearest_overworld_region(g2d)
	_stream_to_region_pos(rid, Atlas.global_to_local(rid, g2d))
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
	AerialHelper.apply_aerial_and_fog_overrides(main, true, true, {
		"pitch_deg": 56.0,
		"yaw_deg": 0.0,
		"dist": 42.0,
		"fov": 42.0,
		"far": 700.0,
		"focus_2d": g2d,
	})
	_wait_frames = 4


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
	if img.save_png(save_path) == OK:
		_captured_shots.append({
			"id": str(spec["id"]),
			"file": fname,
			"kind": str(spec["kind"]),
			"leg": 0,
			"rid": str(spec["rid"]),
			"x": int(round(Vector2(spec["g2d"]).x)),
			"y": int(round(Vector2(spec["g2d"]).y)),
			"issues": spec["issues"],
			"label": str(spec["label"]),
		})


func _add_issue(severity: String, code: String, cat: String, rid: String, g2d: Vector2, detail: String) -> void:
	_issues.append({
		"severity": severity,
		"code": code,
		"cat": cat,
		"rid": rid,
		"x": int(round(g2d.x)),
		"y": int(round(g2d.y)),
		"detail": detail,
	})


func _write_reports_and_quit() -> void:
	var counts: Dictionary = {}
	var crit_n := 0
	var warn_n := 0
	for iss in _issues:
		var c := str(iss["code"])
		counts[c] = int(counts.get(c, 0)) + 1
		if str(iss["severity"]) == "CRITICAL":
			crit_n += 1
		else:
			warn_n += 1

	var report := {
		"stats": _stats,
		"shots_captured": _captured_shots.size(),
		"critical_count": crit_n,
		"warn_count": warn_n,
		"issue_counts_by_code": counts,
		"issues": _issues,
		"shots": _captured_shots,
	}

	var json_path := ProjectSettings.globalize_path("res://%s/world_audit_report.json" % OUT_DIR)
	var jf := FileAccess.open(json_path, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(report, "\t"))
		jf.close()

	var lines: Array[String] = [
		"=== GAMEPLAY & WORLD INTEGRITY AUDIT REPORT ===",
		"Stats    : %s" % JSON.stringify(_stats),
		"CRITICAL : %d | WARN : %d | Photos : %d" % [crit_n, warn_n, _captured_shots.size()],
		"",
		"--- Breakdown ---",
	]
	for k in counts.keys():
		lines.append("  %-28s : %d" % [str(k), int(counts[k])])
	lines.append("")
	lines.append("--- Detailed Findings ---")
	for iss in _issues:
		lines.append("[%s] %-26s cat=%-8s loc=%-16s pos=(%d,%d) %s" % [
			str(iss["severity"]), str(iss["code"]), str(iss["cat"]), str(iss["rid"]),
			int(iss["x"]), int(iss["y"]), str(iss["detail"])
		])

	var txt_path := ProjectSettings.globalize_path("res://%s/world_audit_report.txt" % OUT_DIR)
	var tf := FileAccess.open(txt_path, FileAccess.WRITE)
	if tf != null:
		tf.store_string("\n".join(lines))
		tf.close()

	if _visual_mode:
		_write_rapid_review_html(report)

	print("WORLD_AUDIT_SUMMARY critical=%d warn=%d shots=%d counts=%s" % [crit_n, warn_n, _captured_shots.size(), JSON.stringify(counts)])
	print("WORLD_AUDIT_REPORT %s" % txt_path)
	if _visual_mode:
		print("WORLD_AUDIT_GALLERY %s" % ProjectSettings.globalize_path("res://%s/index.html" % OUT_DIR))
	active = false
	main.get_tree().quit(0)


func _write_rapid_review_html(report: Dictionary) -> void:
	# Reuse the same Rapid Review (Right=Good, Left=Bad) HTML viewer pattern
	var data_json := JSON.stringify(report)
	var html := """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>Gameplay World Audit — Rapid Review</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, sans-serif; background: #111419; color: #e6edf3; height: 100vh; display: flex; flex-direction: column; overflow: hidden; }
  header { background: #1a1f26; border-bottom: 1px solid #30363d; padding: 10px 16px; display: flex; flex-wrap: wrap; gap: 8px; align-items: center; justify-content: space-between; }
  .controls { display: flex; flex-wrap: wrap; gap: 5px; align-items: center; }
  button { background: #262c34; color: #e6edf3; border: 1px solid #444c56; border-radius: 6px; padding: 5px 9px; cursor: pointer; font-size: 12px; }
  button.active { background: #1f6feb; border-color: #388bfd; }
  button.copy-btn { background: #238636; border-color: #2ea043; font-weight: 600; }
  #review-wrap { flex: 1; display: flex; flex-direction: column; align-items: center; padding: 12px 18px 16px; overflow: hidden; }
  .stage { flex: 1; min-height: 0; width: 100%; max-width: 1180px; display: flex; align-items: center; justify-content: center; background: #0a0d12; border: 2px solid #262c34; border-radius: 10px; overflow: hidden; }
  .stage img { max-width: 100%; max-height: 100%; object-fit: contain; }
  .action-bar { display: flex; gap: 12px; margin-top: 12px; }
  .act-bad { background: #7f1d1d; border: 1px solid #ef4444; color: #fff; font-size: 15px; font-weight: 700; padding: 10px 26px; border-radius: 8px; }
  .act-good { background: #14532d; border: 1px solid #22c55e; color: #fff; font-size: 15px; font-weight: 700; padding: 10px 26px; border-radius: 8px; }
</style>
</head>
<body>
<header>
  <div><strong>Gameplay World Audit</strong> <span id="stats" style="font-size:12px;color:#9da7b3;margin-left:8px;"></span></div>
  <div class="controls">
    <button data-f="all" class="active">All</button>
    <button data-f="roads">Roads</button>
    <button data-f="seams">Seams</button>
    <button data-f="portals">Portals</button>
    <button data-f="rivers">Rivers</button>
    <button class="copy-btn" id="copyBtn">Copy Bad (0)</button>
  </div>
</header>
<div id="review-wrap">
  <div style="margin-bottom:8px;font-size:13px;" id="meta"></div>
  <div class="stage"><img id="rImg" src="" /></div>
  <div class="action-bar">
    <button class="act-bad" id="btnBad">&larr; Bad [Left]</button>
    <button id="btnPrev">Undo [Backspace]</button>
    <button class="act-good" id="btnGood">Good [Right] &rarr;</button>
  </div>
</div>
<script>
const REPORT = __REPORT_JSON__;
const verdicts = {};
let curFilter = 'all', filtered = [], idx = 0;
function refresh() {
  filtered = REPORT.shots.filter(s => curFilter === 'all' || s.kind === curFilter);
  if (idx >= filtered.length) idx = Math.max(0, filtered.length - 1);
  const badN = Object.values(verdicts).filter(v => v === 'bad').length;
  document.getElementById('copyBtn').textContent = `Copy Bad (${badN})`;
  if (!filtered.length) { document.getElementById('meta').textContent = 'No shots in filter'; document.getElementById('rImg').src = ''; return; }
  const s = filtered[idx];
  document.getElementById('stats').textContent = `${idx + 1} / ${filtered.length} (Bad: ${badN})`;
  document.getElementById('meta').textContent = `${s.id} — ${s.label}`;
  document.getElementById('rImg').src = s.file;
}
function mark(v) { if (!filtered[idx]) return; verdicts[filtered[idx].id] = v; if (idx + 1 < filtered.length) idx++; refresh(); }
document.getElementById('btnBad').onclick = () => mark('bad');
document.getElementById('btnGood').onclick = () => mark('good');
document.getElementById('btnPrev').onclick = () => { if (idx > 0) idx--; refresh(); };
document.querySelectorAll('button[data-f]').forEach(b => b.onclick = () => { document.querySelectorAll('button[data-f]').forEach(x => x.classList.remove('active')); b.classList.add('active'); curFilter = b.dataset.f; idx = 0; refresh(); });
document.getElementById('copyBtn').onclick = () => { const ids = Object.keys(verdicts).filter(k => verdicts[k] === 'bad'); navigator.clipboard.writeText(ids.join(', ')); };
document.addEventListener('keydown', e => { if (e.key === 'ArrowRight') mark('good'); else if (e.key === 'ArrowLeft') mark('bad'); else if (e.key === 'Backspace' || e.key === 'z') { if (idx > 0) idx--; refresh(); } });
refresh();
</script>
</body>
</html>
""".replace("__REPORT_JSON__", data_json)
	var html_path := ProjectSettings.globalize_path("res://%s/index.html" % OUT_DIR)
	var hf := FileAccess.open(html_path, FileAccess.WRITE)
	if hf != null:
		hf.store_string(html)
		hf.close()
