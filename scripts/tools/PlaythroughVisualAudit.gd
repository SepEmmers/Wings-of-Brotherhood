class_name PlaythroughVisualAudit
extends RefCounted

## Automated Full-Playthrough & 3D Scene-Integrity Audit (--playthrough-audit / --playthrough-audit-visual).
## Walks the complete playable campaign & connected open-world stops (Port of Bruges, Willem's Cottage,
## Bruges City, Outskirts, Sanctuary, Frontier Wilds, Watchtower Hearth, Borderland Connectors C1..C9,
## Ghent Metropolis & Cutaway Interiors, Brabant Fens & Farmstead, Circular Louvain & Catacombs,
## Old Heverlee Woods & Golden Dragon Shrine, and Meuse Crossroads).
##
## Programmatic 3D + 2D Defect Detectors (real math on live HD-2D SceneTree geometry):
##   1. CLIPPING         : MultiMesh trees/rocks/fences, NPCs/actors, or distinct unbatched props/carts
##                         embedded inside solid building volumes or severely interpenetrating each other.
##   2. FLOATING_PROP /
##      SUNKEN_PROP      : Grounded props, trees, fences, and living actors hovering above terrain/floor
##                         without structural support beneath, or buried underground.
##   3. UNFINISHED_WALL /
##      UNTEXTURED_MESH /
##      UV_STRETCH       : Default white/placeholder untextured meshes, broken 1x1/null textures,
##                         paper-thin single-sided freestanding walls, uncapped hollow building shells,
##                         and unscaled BoxMesh UV stretching (triplanar=false, uv1_scale=(1,1,1)).
##   4. Z_FIGHTING       : Distinct coplanar horizontal slabs/quads within <=0.015m vertical separation
##                         and overlapping XZ footprints (>=0.25m^2).
##   5. BLOCKED_PATH     : Spawns, portals, interactables, connector road centerlines, or bridge decks
##                         blocked by 2D colliders or solid 3D structures / missing deck support.
##
## In --playthrough-audit-visual mode, captures crisp fog-free POV + elevated diorama shots at every
## stop PLUS auto-focused [DEFECT] closeup shots of the worst findings, and emits an interactive
## Rapid-Review HTML gallery at tools/audit_shots/playthrough_audit/gallery.html.

const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const TerrainHeight := preload("res://scripts/world/WorldTerrainHeight.gd")
const AerialHelper := preload("res://scripts/tools/VisualAuditAerialShots.gd")
const GalleryHtml := preload("res://scripts/tools/AuditGalleryHtml.gd")

const OUT_DIR := "tools/audit_shots/playthrough_audit"
const DEFAULT_AUDIT_RADIUS_M := 54.0
const DEFAULT_MAX_DEFECT_SHOTS_PER_STOP := 2
const MAX_TOTAL_DEFECT_SHOTS := 28

const PLAYTHROUGH_GALLERY_CATS: Array[String] = [
	"Clipping",
	"Floating / Sunken",
	"Unfinished Wall",
	"Bad Texture / UV",
	"Z-Fighting",
	"Lighting",
	"Blocked Path",
]

var main = null
var active: bool = false
var _visual_mode: bool = false
var _quick_mode: bool = false
var _filters: Array[String] = []
var _audit_radius_m: float = DEFAULT_AUDIT_RADIUS_M
var _max_defects_per_stop: int = DEFAULT_MAX_DEFECT_SHOTS_PER_STOP

var _stops: Array[Dictionary] = []
var _stop_idx: int = -1
var _phase: String = "next_stop"
var _wait_frames: int = 0
var _in_open_world: bool = false
var _total_defect_shots_queued: int = 0

var _stop_shots: Array[Dictionary] = []
var _shot_idx: int = -1

var _issues: Array[Dictionary] = []
var _stop_reports: Array[Dictionary] = []
var _captured_shots: Array[Dictionary] = []
var _dedup_keys: Dictionary = {}

var _stats: Dictionary = {
	"stops_completed": 0,
	"has_3d_scene": false,
	"meshes_scanned": 0,
	"multimesh_instances_scanned": 0,
	"sprites_scanned": 0,
	"occluders_scanned": 0,
	"portals_spawns_checked": 0,
	"road_bridge_samples_checked": 0,
}


static func should_run() -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s == "--playthrough-audit" or s == "--playthrough-audit-visual":
			return true
	return false


static func _has_flag(flag_name: String) -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(arg) == flag_name:
			return true
	return false


static func _get_str_arg(prefix: String, default_val: String = "") -> String:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		var s := str(arg)
		if s.begins_with(prefix):
			return s.substr(prefix.length()).strip_edges()
	return default_val


static func _get_int_arg(prefix: String, default_val: int) -> int:
	var raw := _get_str_arg(prefix, "")
	if raw.is_valid_int():
		return int(raw)
	return default_val


static func _get_float_arg(prefix: String, default_val: float) -> float:
	var raw := _get_str_arg(prefix, "")
	if raw.is_valid_float():
		return float(raw)
	return default_val


func start(main_node) -> void:
	main = main_node
	active = true
	GameState.suppress_item_banner = true
	GameState.hd2d_mode_enabled = true
	GameState.hd2d_cel_mode = "off"
	GameState.book2_started = true
	GameState.free_travel_unlocked = true

	_visual_mode = _has_flag("--playthrough-audit-visual")
	_quick_mode = _has_flag("--playthrough-quick")
	_audit_radius_m = clampf(_get_float_arg("--playthrough-radius=", DEFAULT_AUDIT_RADIUS_M), 18.0, 120.0)
	_max_defects_per_stop = clampi(_get_int_arg("--playthrough-max-defects=", DEFAULT_MAX_DEFECT_SHOTS_PER_STOP), 0, 6)

	_filters.clear()
	var raw_flt := _get_str_arg("--playthrough-filter=", "")
	if not raw_flt.is_empty():
		for part in raw_flt.split(",", false):
			var clean := part.strip_edges().to_lower()
			if not clean.is_empty():
				_filters.append(clean)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))

	_issues.clear()
	_stop_reports.clear()
	_captured_shots.clear()
	_dedup_keys.clear()
	_in_open_world = false
	_total_defect_shots_queued = 0

	var all_stops := _build_tour_stops()
	_stops.clear()
	for s in all_stops:
		if _quick_mode and not bool(s.get("quick", false)):
			continue
		if not _filters.is_empty():
			var hay := ("%s %s %s %s" % [
				str(s["id"]),
				str(s["rid"]),
				str(s["tier"]),
				str(s["label"]),
			]).to_lower()
			var matched := false
			for f in _filters:
				if hay.find(f) >= 0:
					matched = true
					break
			if not matched:
				continue
		_stops.append(s)

	if _stops.is_empty():
		print("PLAYTHROUGH_AUDIT_SKIP no matching stops")
		active = false
		main.get_tree().quit(0)
		return

	_stop_idx = -1
	_phase = "next_stop"
	print("PLAYTHROUGH_AUDIT_START visual=%s quick=%s stops=%d headless=%s radius=%.0fm" % [
		str(_visual_mode),
		str(_quick_mode),
		_stops.size(),
		str(DisplayServer.get_name() == "headless"),
		_audit_radius_m,
	])


func step(_delta: float) -> void:
	if not active or main == null:
		return

	if _phase == "next_stop":
		_stop_idx += 1
		if _stop_idx >= _stops.size():
			_finish_and_write_reports()
			return
		_prepare_stop(_stops[_stop_idx])
		_wait_frames = 4
		_phase = "settle_stop"
		return

	if _phase == "settle_stop":
		if _wait_frames > 0:
			_wait_frames -= 1
			if _wait_frames == 0:
				var stop_spec: Dictionary = _stops[_stop_idx]
				var stop_issues := _inspect_current_stop(stop_spec)
				if _visual_mode and DisplayServer.get_name() != "headless":
					_build_shots_for_stop(stop_spec, stop_issues)
					_shot_idx = -1
					_phase = "capture_shot"
					_advance_shot()
				else:
					_phase = "next_stop"
		return

	if _phase == "capture_shot":
		if _wait_frames > 0:
			_wait_frames -= 1
			if _wait_frames == 0:
				_capture_current_shot()
				_advance_shot()


# -------------------------------------------------------------------------
# 1. FULL PLAYTHROUGH TOUR DEFINITION (25 STOPS; 6 IN -Quick MODE)
# -------------------------------------------------------------------------
func _build_tour_stops() -> Array[Dictionary]:
	return [
		{
			"id": "01_port_bruges_harbor",
			"label": "Ch 1: Port of Bruges Harbor, 'De Zwaan' & Zwin Quays",
			"tier": "overworld",
			"rid": "bruges",
			"pos_2d": Vector2(1520.0, 3040.0),
			"pov_yaw": -12.0, "pov_pitch": 31.0, "pov_dist": 19.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 52.0,
			"quick": true,
		},
		{
			"id": "02_willem_cottage",
			"label": "Ch 1: Uncle Willem's Cottage (4-Room Cutaway Interior)",
			"tier": "interior",
			"rid": "house",
			"preset": "house_evening",
			"pos_2d": Vector2(495.0, 340.0),
			"pov_yaw": -8.0, "pov_pitch": 36.0, "pov_dist": 15.0,
			"diorama_yaw": 10.0, "diorama_pitch": 58.0, "diorama_dist": 25.0,
			"quick": false,
		},
		{
			"id": "03_bruges_city_markt",
			"label": "Ch 4: Walled Bruges — Grote Markt, Belfry & Reien Canals",
			"tier": "overworld",
			"rid": "bruges_city",
			"pos_2d": Vector2(1440.0, 1280.0),
			"pov_yaw": -14.0, "pov_pitch": 32.0, "pov_dist": 21.0,
			"diorama_yaw": 12.0, "diorama_pitch": 60.0, "diorama_dist": 62.0,
			"quick": true,
		},
		{
			"id": "04_connector_c1_moat",
			"label": "C1: Bruges South Moat Causeway & Gate Bridge",
			"tier": "connector",
			"connector_id": "C1",
			"rid": "bruges_city",
			"pos_2d": Vector2(1440.0, 2310.0),
			"pov_yaw": -16.0, "pov_pitch": 33.0, "pov_dist": 20.0,
			"diorama_yaw": 18.0, "diorama_pitch": 58.0, "diorama_dist": 48.0,
			"quick": false,
		},
		{
			"id": "05_bruges_outskirts",
			"label": "Ch 4: Bruges Coastal Outskirts, Causeway & Tollhouse",
			"tier": "overworld",
			"rid": "outskirts",
			"pos_2d": Vector2(4080.0, 1314.0),
			"pov_yaw": -10.0, "pov_pitch": 31.0, "pov_dist": 20.0,
			"diorama_yaw": 10.0, "diorama_pitch": 58.0, "diorama_dist": 56.0,
			"quick": false,
		},
		{
			"id": "06_sanctuary_aviary",
			"label": "Ch 2: Brotherhood Sanctuary Limestone Cliff Aviary",
			"tier": "overworld",
			"rid": "sanctuary",
			"pos_2d": Vector2(6180.0, 1314.0),
			"pov_yaw": -12.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 56.0,
			"quick": false,
		},
		{
			"id": "07_connector_c4_gorge",
			"label": "C4: Sanctuary–Pines Gorge Trail",
			"tier": "connector",
			"connector_id": "C4",
			"rid": "sanctuary",
			"pos_2d": Vector2(7500.0, 1264.0),
			"pov_yaw": -16.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 16.0, "diorama_pitch": 58.0, "diorama_dist": 48.0,
			"quick": false,
		},
		{
			"id": "08_frontier_wilds",
			"label": "Ch 3: Frontier Wilds — Whispering Pines & Obsidian Hollow",
			"tier": "overworld",
			"rid": "wilds",
			"pos_2d": Vector2(9360.0, 1080.0),
			"pov_yaw": -12.0, "pov_pitch": 32.0, "pov_dist": 21.0,
			"diorama_yaw": 12.0, "diorama_pitch": 58.0, "diorama_dist": 60.0,
			"quick": false,
		},
		{
			"id": "09_watchtower_hearth",
			"label": "Ch 3: Frontier Watchtower Hearth Interior",
			"tier": "interior",
			"rid": "hearth",
			"preset": "cutscene_hatching",
			"pos_2d": Vector2(640.0, 390.0),
			"pov_yaw": -10.0, "pov_pitch": 35.0, "pov_dist": 16.0,
			"diorama_yaw": 10.0, "diorama_pitch": 56.0, "diorama_dist": 26.0,
			"quick": false,
		},
		{
			"id": "10_connector_c2_towpath",
			"label": "C2: Bruges SE Moat Towpath, Post-Mill & Bridge",
			"tier": "connector",
			"connector_id": "C2",
			"rid": "outskirts",
			"pos_2d": Vector2(3160.0, 2450.0),
			"pov_yaw": -18.0, "pov_pitch": 32.0, "pov_dist": 21.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 52.0,
			"quick": false,
		},
		{
			"id": "11_connector_c3_causeway",
			"label": "C3: Bruges–Ghent Canal Causeway & Bridge",
			"tier": "connector",
			"connector_id": "C3",
			"rid": "ghent_city",
			"pos_2d": Vector2(3560.0, 4340.0),
			"pov_yaw": -14.0, "pov_pitch": 33.0, "pov_dist": 21.0,
			"diorama_yaw": 16.0, "diorama_pitch": 58.0, "diorama_dist": 54.0,
			"quick": false,
		},
		{
			"id": "12_ghent_korenlei",
			"label": "Ch 6: Ghent Metropolis — Korenlei Quays & Three Towers",
			"tier": "overworld",
			"rid": "ghent_city",
			"pos_2d": Vector2(7820.0, 4760.0),
			"pov_yaw": -14.0, "pov_pitch": 31.0, "pov_dist": 22.0,
			"diorama_yaw": 16.0, "diorama_pitch": 60.0, "diorama_dist": 68.0,
			"quick": true,
		},
		{
			"id": "13_ghent_gravensteen",
			"label": "Ch 6: Ghent Metropolis — Gravensteen Castle & Patershol",
			"tier": "overworld",
			"rid": "ghent_city",
			"pos_2d": Vector2(5820.0, 3840.0),
			"pov_yaw": -12.0, "pov_pitch": 33.0, "pov_dist": 22.0,
			"diorama_yaw": 14.0, "diorama_pitch": 60.0, "diorama_dist": 62.0,
			"quick": false,
		},
		{
			"id": "14_ghent_interior_tavern",
			"label": "Ch 6: Ghent Cutaway Interior — Tavern Wing",
			"tier": "interior",
			"rid": "ghent_interiors",
			"ghent_wing": "tavern",
			"pos_2d": Vector2(640.0, 480.0),
			"pov_yaw": -12.0, "pov_pitch": 36.0, "pov_dist": 16.5,
			"diorama_yaw": 10.0, "diorama_pitch": 58.0, "diorama_dist": 28.0,
			"quick": true,
		},
		{
			"id": "15_ghent_interior_cathedral",
			"label": "Ch 6: Ghent Cutaway Interior — St. Bavo Cathedral",
			"tier": "interior",
			"rid": "ghent_interiors",
			"ghent_wing": "st_bavo",
			"pos_2d": Vector2(1920.0, 480.0),
			"pov_yaw": 0.0, "pov_pitch": 35.0, "pov_dist": 18.0,
			"diorama_yaw": 12.0, "diorama_pitch": 58.0, "diorama_dist": 30.0,
			"quick": false,
		},
		{
			"id": "16_connector_c6_marsh",
			"label": "C6: Scheldt–Dijle Marsh Causeway & Bridge",
			"tier": "connector",
			"connector_id": "C6",
			"rid": "brabant_fens",
			"pos_2d": Vector2(11160.0, 4460.0),
			"pov_yaw": -14.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 48.0,
			"quick": false,
		},
		{
			"id": "17_brabant_farmstead",
			"label": "Ch 5–6: Brabant Reed-Fens & Water-Mill Farmstead",
			"tier": "overworld",
			"rid": "brabant_fens",
			"pos_2d": Vector2(12444.0, 4456.0),
			"pov_yaw": -10.0, "pov_pitch": 31.0, "pov_dist": 20.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 56.0,
			"quick": true,
		},
		{
			"id": "18_connector_c7_dijle",
			"label": "C7: Dijle Approach Dike Bridge",
			"tier": "connector",
			"connector_id": "C7",
			"rid": "louvain",
			"pos_2d": Vector2(14040.0, 4460.0),
			"pov_yaw": -14.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 48.0,
			"quick": false,
		},
		{
			"id": "19_louvain_grote_markt",
			"label": "Ch 5: Circular Louvain — Grote Markt & St. Peter's",
			"tier": "overworld",
			"rid": "louvain",
			"pos_2d": Vector2(15450.0, 4470.0),
			"pov_yaw": -12.0, "pov_pitch": 31.0, "pov_dist": 21.0,
			"diorama_yaw": 14.0, "diorama_pitch": 60.0, "diorama_dist": 60.0,
			"quick": true,
		},
		{
			"id": "20_louvain_catacombs",
			"label": "Ch 5: Louvain Cathedral Nave, Catacombs & Scriptorium",
			"tier": "interior",
			"rid": "louvain_catacombs",
			"preset": "book2_louvain_catacombs",
			"pos_2d": Vector2(480.0, 460.0),
			"pov_yaw": -10.0, "pov_pitch": 35.0, "pov_dist": 17.0,
			"diorama_yaw": 10.0, "diorama_pitch": 56.0, "diorama_dist": 30.0,
			"quick": false,
		},
		{
			"id": "21_connector_c8_oak_trail",
			"label": "C8: Naamsepoort Oak Trailhead",
			"tier": "connector",
			"connector_id": "C8",
			"rid": "old_heverlee",
			"pos_2d": Vector2(15450.0, 5700.0),
			"pov_yaw": -14.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 46.0,
			"quick": false,
		},
		{
			"id": "22_old_heverlee_woods",
			"label": "Ch 6: Haunted Old Heverlee Woods & Zoet Water Creek",
			"tier": "overworld",
			"rid": "old_heverlee",
			"pos_2d": Vector2(15450.0, 6630.0),
			"pov_yaw": -12.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 12.0, "diorama_pitch": 58.0, "diorama_dist": 56.0,
			"quick": false,
		},
		{
			"id": "23_old_heverlee_shrine",
			"label": "Ch 6: First Golden Dragon Shrine Subterranean Vault",
			"tier": "interior",
			"rid": "old_heverlee_shrine",
			"preset": "book2_old_heverlee_shrine",
			"pos_2d": Vector2(800.0, 520.0),
			"pov_yaw": 0.0, "pov_pitch": 35.0, "pov_dist": 17.0,
			"diorama_yaw": 10.0, "diorama_pitch": 58.0, "diorama_dist": 28.0,
			"quick": false,
		},
		{
			"id": "24_connector_c9_hesbaye",
			"label": "C9: Hesbaye Woodland Highroad",
			"tier": "connector",
			"connector_id": "C9",
			"rid": "meuse_crossroads",
			"pos_2d": Vector2(16910.0, 6964.0),
			"pov_yaw": -14.0, "pov_pitch": 32.0, "pov_dist": 20.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 48.0,
			"quick": false,
		},
		{
			"id": "25_meuse_crossroads",
			"label": "Ch 6: Meuse Crossroads — Gilded Boar Inn & Toll-Bridge",
			"tier": "overworld",
			"rid": "meuse_crossroads",
			"pos_2d": Vector2(18470.0, 7012.0),
			"pov_yaw": -12.0, "pov_pitch": 32.0, "pov_dist": 21.0,
			"diorama_yaw": 14.0, "diorama_pitch": 58.0, "diorama_dist": 58.0,
			"quick": false,
		},
	]


# -------------------------------------------------------------------------
# 2. STOP LOADING & STREAMING
# -------------------------------------------------------------------------
func _prepare_stop(stop: Dictionary) -> void:
	var tier := str(stop["tier"])
	var rid := str(stop["rid"])
	var pos_2d := Vector2(stop["pos_2d"])
	GameState.hd2d_mode_enabled = true

	if tier == "interior":
		_in_open_world = false
		if stop.has("ghent_wing"):
			main.load_region("ghent_interiors", {
				"wing_id": str(stop["ghent_wing"]),
				"entry_kind": "door",
				"hatched_state": true,
				"force_hd2d": true,
			})
		else:
			main._playtest_jump_to(str(stop["preset"]))
		if GameState.get("world_clock") != null:
			GameState.world_clock.reset(11.5, 0, true)
		if main.active_region != null and is_instance_valid(main.active_region):
			if main.player != null:
				# Use region's own spawn for interior if pos_2d was generic, keeping inside bounds
				stop["resolved_pos_2d"] = main.player.position
			else:
				stop["resolved_pos_2d"] = pos_2d
			main.active_region.step_region(0.05)
			var st = main.active_region.get("hd2d_stage")
			if st != null and is_instance_valid(st):
				st.step(0.05, 1.2)
				if st.has_method("snap_camera"):
					st.snap_camera()
	else:
		if not _in_open_world:
			main._playtest_jump_to("open_world_free_roam")
			_in_open_world = true
		if GameState.get("world_clock") != null:
			GameState.world_clock.reset(11.5, 0, true)
		var target_rid: String = Atlas.get_nearest_overworld_region(pos_2d)
		var loc_pos: Vector2 = Atlas.global_to_local(target_rid, pos_2d)
		var wsm = main.get("world_stream_manager")
		var wh = main.get("hd2d_world_host")
		if wsm != null:
			var mounted: Dictionary = wsm.mounted_regions
			if not mounted.has(target_rid) and wsm.has_method("teleport_to_region"):
				wsm.teleport_to_region(target_rid, loc_pos, {"skip_intro": true, "hatched_state": GameState.brabant_hatched})
		if main.player != null:
			main.player.position = pos_2d
			main.player.facing = Vector2.DOWN
			main.player.is_moving = false
			main.player.cutscene_hidden = false
			main.player.visible = true
		if main.companion != null:
			main.companion.global_position = pos_2d + Vector2(-28.0, 14.0)
			var fh = main.companion.get("flight_helper")
			if fh != null:
				fh.mounted = false
				fh.altitude_px = 0.0
				fh.target_altitude_px = 0.0
		for _i in range(4):
			if wsm != null:
				if wsm.has_method("step"):
					wsm.step(0.05)
				elif wsm.has_method("step_streaming"):
					wsm.step_streaming(0.05)
			if main.active_region != null and is_instance_valid(main.active_region):
				main.active_region.step_region(0.05)
			if wh != null and wh.has_method("step"):
				var mounted2: Dictionary = wsm.mounted_regions if wsm != null else {}
				wh.step(0.05, main.active_region, mounted2)
		stop["resolved_pos_2d"] = pos_2d

	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
		var hud_root = main.ui.get("hud_root")
		if hud_root is CanvasItem:
			(hud_root as CanvasItem).visible = false


# -------------------------------------------------------------------------
# 3. LIVE 3D + 2D SCENE INTEGRITY INSPECTION
# -------------------------------------------------------------------------
func _inspect_current_stop(stop: Dictionary) -> Array[Dictionary]:
	var stop_id := str(stop["id"])
	var tier := str(stop["tier"])
	var rid := str(stop["rid"])
	var focus_2d := Vector2(stop.get("resolved_pos_2d", stop["pos_2d"]))
	var is_interior := (tier == "interior")

	var ctx := _build_stop_context(stop, focus_2d, is_interior)
	var stop_issues: Array[Dictionary] = []

	var stop_stat := {
		"id": stop_id,
		"label": str(stop["label"]),
		"tier": tier,
		"rid": rid,
		"has_3d": bool(ctx["has_3d"]),
		"meshes": 0,
		"multimesh_instances": 0,
		"sprites": 0,
		"occluders": 0,
		"critical": 0,
		"warn": 0,
		"issue_counts": {},
	}

	if bool(ctx["has_3d"]):
		_stats["has_3d_scene"] = true
		var scene_data := _collect_scene_geometry(ctx)
		stop_stat["meshes"] = int(scene_data["meshes_scanned"])
		stop_stat["multimesh_instances"] = int(scene_data["mm_scanned"])
		stop_stat["sprites"] = int(scene_data["sprites_scanned"])
		stop_stat["occluders"] = int(scene_data["occluders"].size())

		_stats["meshes_scanned"] = int(_stats["meshes_scanned"]) + int(scene_data["meshes_scanned"])
		_stats["multimesh_instances_scanned"] = int(_stats["multimesh_instances_scanned"]) + int(scene_data["mm_scanned"])
		_stats["sprites_scanned"] = int(_stats["sprites_scanned"]) + int(scene_data["sprites_scanned"])
		_stats["occluders_scanned"] = int(_stats["occluders_scanned"]) + int(scene_data["occluders"].size())

		# Detector 1: Building / Prop / Tree / Actor Clipping
		_detect_clipping(ctx, scene_data, stop_issues)

		# Detector 2: Floating & Sunken Props / Trees / Actors
		_detect_floating_and_sunken(ctx, scene_data, stop_issues)

		# Detector 3: Unfinished / Paper-Thin / Uncapped Walls, Untextured Whiteblocks & UV Stretch
		_detect_unfinished_walls_and_materials(ctx, scene_data, stop_issues)

		# Detector 4: Z-Fighting / Coplanar Overlap
		_detect_z_fighting(ctx, scene_data, stop_issues)

		# Detector 5: Navigation / Portal / Road / Bridge Blockers (3D + 2D)
		_detect_blocked_paths(ctx, scene_data, stop_issues)
	else:
		# Headless fallback: still run 2D navigation/portal/spawn/road-bridge checks
		_detect_blocked_paths(ctx, {"occluders": [], "flat_slabs": [], "buildings": []}, stop_issues)

	for iss in stop_issues:
		var c := str(iss["code"])
		stop_stat["issue_counts"][c] = int(stop_stat["issue_counts"].get(c, 0)) + 1
		if str(iss["severity"]) == "CRITICAL":
			stop_stat["critical"] = int(stop_stat["critical"]) + 1
		else:
			stop_stat["warn"] = int(stop_stat["warn"]) + 1
		_issues.append(iss)

	_stop_reports.append(stop_stat)
	_stats["stops_completed"] = int(_stats["stops_completed"]) + 1

	print("PLAYTHROUGH_AUDIT_STOP id=%s 3d=%s meshes=%d mm=%d occ=%d crit=%d warn=%d" % [
		stop_id,
		str(stop_stat["has_3d"]),
		int(stop_stat["meshes"]),
		int(stop_stat["multimesh_instances"]),
		int(stop_stat["occluders"]),
		int(stop_stat["critical"]),
		int(stop_stat["warn"]),
	])
	return stop_issues


func _build_stop_context(stop: Dictionary, focus_2d: Vector2, is_interior: bool) -> Dictionary:
	var world_root: Node3D = null
	var host = null
	var focus_3d := Vector3.ZERO

	if is_interior:
		if main.active_region != null and is_instance_valid(main.active_region):
			var st = main.active_region.get("hd2d_stage")
			if st != null and is_instance_valid(st) and st.get("world_3d") is Node3D:
				host = st
				world_root = st.get("world_3d") as Node3D
				if st.has_method("_to_3d"):
					focus_3d = st._to_3d(focus_2d, st._ground_y_at(focus_2d))
	else:
		var wh = main.get("hd2d_world_host")
		if wh != null and is_instance_valid(wh) and wh.get("world_3d") is Node3D:
			host = wh
			world_root = wh.get("world_3d") as Node3D
			var gy := _sample_ground_y_overworld(wh, focus_2d)
			focus_3d = _overworld_2d_to_3d(focus_2d, gy)

	return {
		"stop": stop,
		"stop_id": str(stop["id"]),
		"rid": str(stop["rid"]),
		"tier": str(stop["tier"]),
		"is_interior": is_interior,
		"focus_2d": focus_2d,
		"focus_3d": focus_3d,
		"radius_m": 120.0 if is_interior else _audit_radius_m,
		"host": host,
		"world_root": world_root,
		"has_3d": world_root != null,
	}


func _overworld_2d_to_3d(p2d: Vector2, y_val: float) -> Vector3:
	return Vector3(
		(p2d.x - Atlas.GLOBAL_3D_ORIGIN_2D.x) / Atlas.CANONICAL_PX_PER_M,
		y_val,
		(p2d.y - Atlas.GLOBAL_3D_ORIGIN_2D.y) / Atlas.CANONICAL_PX_PER_M
	)


func _world3_to_2d(ctx: Dictionary, pos3: Vector3) -> Vector2:
	if bool(ctx["is_interior"]):
		var st = ctx["host"]
		if st != null and st.has_method("_from_3d_xz"):
			return Vector2(st._from_3d_xz(pos3))
		return Vector2(pos3.x * 48.0, pos3.z * 48.0)
	return Vector2(
		pos3.x * Atlas.CANONICAL_PX_PER_M + Atlas.GLOBAL_3D_ORIGIN_2D.x,
		pos3.z * Atlas.CANONICAL_PX_PER_M + Atlas.GLOBAL_3D_ORIGIN_2D.y
	)


func _sample_ground_y_overworld(wh, g2d: Vector2) -> float:
	if wh != null and wh.has_method("_ground_y_at"):
		return float(wh._ground_y_at(g2d))
	return TerrainHeight.sample_height(g2d)


func _sample_ground_y_3d(ctx: Dictionary, pos3: Vector3) -> float:
	if bool(ctx["is_interior"]):
		var st = ctx["host"]
		if st != null and st.has_method("_ground_y_at_3d"):
			return float(st._ground_y_at_3d(pos3))
		return 0.0
	var g2d := _world3_to_2d(ctx, pos3)
	return _sample_ground_y_overworld(ctx["host"], g2d)


# -------------------------------------------------------------------------
# 4. LIVE 3D SCENE GEOMETRY COLLECTOR
# -------------------------------------------------------------------------
func _collect_scene_geometry(ctx: Dictionary) -> Dictionary:
	var focus3: Vector3 = Vector3(ctx["focus_3d"])
	var rad: float = float(ctx["radius_m"])
	var rad2: float = rad * rad
	var is_interior: bool = bool(ctx["is_interior"])

	var occluders: Array[Dictionary] = []
	var buildings: Array[Dictionary] = []
	var unbatched_props: Array[Dictionary] = []
	var mm_props: Array[Dictionary] = []
	var actor_sprites: Array[Dictionary] = []
	var all_meshes: Array[Dictionary] = []
	var flat_slabs: Array[Dictionary] = []
	var roof_caps: Array[AABB] = []

	# A. Harvest exact pre-batch structural occluders from HD2DCameraRig (buildings/walls/roofs)
	_harvest_camera_occluders(ctx, focus3, rad, occluders)

	# Build consolidated building footprints & roof caps from occluders
	for occ in occluders:
		var waabb: AABB = occ["aabb"]
		var sz := waabb.size
		var max_h := maxf(sz.x, sz.z)
		var min_h := minf(sz.x, sz.z)
		# Roof / cap surface candidate
		if max_h >= 1.2 and waabb.end.y >= 1.8:
			roof_caps.append(waabb)
		# Solid building mass (skip huge terrain slabs >36m wide and thin fence walls <1.1m thick)
		if sz.y >= 1.85 and min_h >= 1.4 and max_h >= 1.8 and max_h <= 36.0:
			buildings.append({
				"aabb": waabb,
				"name": str(occ["name"]),
				"source": "occluder",
			})

	# B. Walk live 3D SceneTree (MeshInstance3D, MultiMeshInstance3D, Sprite3D)
	var counts := {"meshes": 0, "mm": 0, "sprites": 0}
	var root3d: Node3D = ctx["world_root"] as Node3D
	_walk_3d_tree(root3d, focus3, rad2, is_interior, counts, all_meshes, unbatched_props, mm_props, actor_sprites, flat_slabs, roof_caps)

	return {
		"occluders": occluders,
		"buildings": buildings,
		"unbatched_props": unbatched_props,
		"mm_props": mm_props,
		"actor_sprites": actor_sprites,
		"all_meshes": all_meshes,
		"flat_slabs": flat_slabs,
		"roof_caps": roof_caps,
		"meshes_scanned": int(counts["meshes"]),
		"mm_scanned": int(counts["mm"]),
		"sprites_scanned": int(counts["sprites"]),
	}


func _harvest_camera_occluders(ctx: Dictionary, focus3: Vector3, rad: float, out_occs: Array[Dictionary]) -> void:
	var host = ctx["host"]
	if host == null:
		return
	if bool(ctx["is_interior"]):
		var rig = host.get("_cam_rig")
		if rig != null and rig.get("_occluders") is Array:
			var arr: Array = rig.get("_occluders")
			for idx in range(arr.size()):
				var o: Dictionary = arr[idx]
				var rmin: Vector3 = Vector3(o["raw_min"])
				var rmax: Vector3 = Vector3(o["raw_max"])
				var waabb := AABB(rmin, rmax - rmin)
				if _aabb_within_xz(waabb, focus3, rad):
					var mnode = o.get("node")
					var mname := str(mnode.name) if (mnode != null and is_instance_valid(mnode)) else ("InteriorOcc_%d" % idx)
					out_occs.append({"aabb": waabb, "name": mname, "rid": str(ctx["rid"])})
	else:
		var reg_chunks = host.get("_registered_chunks")
		if reg_chunks is Dictionary:
			for crid in (reg_chunks as Dictionary).keys():
				var entry: Dictionary = reg_chunks[crid]
				var cr: Node3D = entry.get("chunk_root") as Node3D
				var rig = entry.get("cam_rig")
				if cr == null or not is_instance_valid(cr) or not cr.visible or rig == null:
					continue
				var p_node := cr.get_parent() as Node3D
				var xf := p_node.global_transform if p_node != null else Transform3D.IDENTITY
				var arr = rig.get("_occluders")
				if not (arr is Array):
					continue
				for idx in range((arr as Array).size()):
					var o: Dictionary = arr[idx]
					var mnode = o.get("node")
					var mnode_name := str(mnode.name) if (mnode != null and is_instance_valid(mnode)) else ""
					# Skip giant StaticChunk_* batch AABBs if a region rebuilt occluders after baking
					if mnode_name.begins_with("StaticChunk_") or mnode_name.begins_with("StaticBatched"):
						continue
					var rmin: Vector3 = Vector3(o["raw_min"])
					var rmax: Vector3 = Vector3(o["raw_max"])
					var loc_aabb := AABB(rmin, rmax - rmin)
					var waabb := _transform_aabb(loc_aabb, xf)
					if maxf(waabb.size.x, waabb.size.z) > 26.0 and waabb.size.y > 4.0:
						continue
					if _aabb_within_xz(waabb, focus3, rad):
						var mname := ("%s/%s" % [str(crid), mnode_name]) if not mnode_name.is_empty() else ("%s/BakedStruct_%d" % [str(crid), idx])
						out_occs.append({"aabb": waabb, "name": mname, "rid": str(crid)})


func _walk_3d_tree(
	node: Node,
	focus3: Vector3,
	rad2: float,
	is_interior: bool,
	counts: Dictionary,
	all_meshes: Array[Dictionary],
	unbatched_props: Array[Dictionary],
	mm_props: Array[Dictionary],
	actor_sprites: Array[Dictionary],
	flat_slabs: Array[Dictionary],
	roof_caps: Array[AABB]
) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if node is Node3D and not (node as Node3D).visible:
		return

	var nlow := node.name.to_lower()
	# Skip atmospheric FX, clouds, horizon rings, shader warmup, and far HLOD proxies
	if (
		nlow == "hlodroot"
		or nlow.contains("shaderwarmup")
		or nlow.contains("horizon")
		or nlow.contains("weather")
		or nlow.contains("atmosphere")
		or nlow.contains("wildlife")
		or nlow.contains("particles")
		or nlow.contains("contactshadow")
	):
		return

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var local_aabb := mi.mesh.get_aabb()
			if local_aabb.size.length_squared() > 0.0001:
				var xf := mi.global_transform
				var waabb := _transform_aabb(local_aabb, xf)
				if _aabb_within_xz(waabb, focus3, sqrt(rad2)):
					counts["meshes"] = int(counts["meshes"]) + 1
					var path_short := _short_node_path(mi)
					var is_batched := path_short.contains("StaticBatchedChunks") or nlow.begins_with("staticchunk_")
					var is_water := _is_water_mesh(mi)
					var is_fx := _is_fx_or_decal_mesh(mi, waabb)
					all_meshes.append({
						"mi": mi,
						"aabb": waabb,
						"local_aabb": local_aabb,
						"xform": xf,
						"name": path_short,
						"is_batched": is_batched,
						"is_water": is_water,
						"is_fx": is_fx,
					})
					if not is_fx and not is_water and not is_batched:
						# Collect flat horizontal slabs for Z-fighting check
						if _is_flat_slab_mesh(mi, waabb):
							flat_slabs.append({
								"aabb": waabb,
								"top_y": waabb.end.y,
								"name": path_short,
								"mat_key": _material_signature(mi, 0),
								"parent_id": mi.get_parent().get_instance_id() if mi.get_parent() != null else 0,
								"is_water": false,
							})
						# Track unbatched grounded props/carts/stalls
						if _is_auditable_prop_mesh(mi, waabb, path_short):
							unbatched_props.append({
								"mi": mi,
								"aabb": waabb,
								"name": path_short,
								"group_id": _logical_group_id(mi),
							})
						# Track roof cap candidates from unbatched roofs
						if waabb.end.y >= 1.8 and maxf(waabb.size.x, waabb.size.z) >= 1.2:
							roof_caps.append(waabb)
					elif is_water and not is_batched:
						if mi.mesh is ArrayMesh:
							_extract_batched_horizontal_slabs(mi, xf, path_short, focus3, sqrt(rad2), flat_slabs, true)
						else:
							flat_slabs.append({
								"aabb": waabb,
								"top_y": waabb.end.y,
								"name": path_short,
								"mat_key": _material_signature(mi, 0),
								"parent_id": mi.get_parent().get_instance_id() if mi.get_parent() != null else 0,
								"is_water": true,
							})
					elif is_batched and mi.mesh is ArrayMesh:
						# Extract large flat horizontal quads from StaticChunk_* for Z-fighting & cap checks
						_extract_batched_horizontal_slabs(mi, xf, path_short, focus3, sqrt(rad2), flat_slabs, false)

	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm != null and mm.mesh != null and mm.instance_count > 0:
			var kind := _classify_multimesh(mmi)
			if kind != "ignore":
				var base_aabb := mm.mesh.get_aabb()
				var mxf := mmi.global_transform
				var mpath := _short_node_path(mmi)
				var vis_n: int = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
				vis_n = mini(vis_n, mm.instance_count)
				var step_i: int = 1 if vis_n <= 800 else maxi(1, int(vis_n / 600))
				var idx := 0
				while idx < vis_n:
					var ixf := mxf * mm.get_instance_transform(idx)
					var io := ixf.origin
					var dx := io.x - focus3.x
					var dz := io.z - focus3.z
					if dx * dx + dz * dz <= rad2:
						counts["mm"] = int(counts["mm"]) + 1
						var waabb := _transform_aabb(base_aabb, ixf)
						mm_props.append({
							"kind": kind,
							"aabb": waabb,
							"origin": io,
							"name": "%s[%d]" % [mpath, idx],
						})
					idx += step_i

	elif node is Sprite3D:
		var spr := node as Sprite3D
		if spr.texture != null and not nlow.contains("shadow") and not nlow.contains("halo") and not nlow.contains("flare") and not nlow.contains("icon") and not nlow.contains("bubble"):
			var pos3 := spr.global_position
			var dx := pos3.x - focus3.x
			var dz := pos3.z - focus3.z
			if dx * dx + dz * dz <= rad2:
				var tex_h := float(spr.texture.get_height()) * spr.pixel_size * absf(spr.global_transform.basis.get_scale().y)
				var tex_w := float(spr.texture.get_width()) * spr.pixel_size * absf(spr.global_transform.basis.get_scale().x)
				if tex_h >= 0.45 and tex_h <= 6.5 and not spr.has_meta("prop3d_sig"):
					counts["sprites"] = int(counts["sprites"]) + 1
					var base_y := pos3.y if not spr.centered else (pos3.y - tex_h * 0.5)
					actor_sprites.append({
						"spr": spr,
						"pos3": pos3,
						"base_y": base_y,
						"height": tex_h,
						"width": tex_w,
						"name": _short_node_path(spr),
						"is_living": _is_living_sprite(spr),
					})

	for ch in node.get_children():
		_walk_3d_tree(ch, focus3, rad2, is_interior, counts, all_meshes, unbatched_props, mm_props, actor_sprites, flat_slabs, roof_caps)


# -------------------------------------------------------------------------
# DETECTOR 1: BUILDING / PROP / TREE / NPC CLIPPING
# -------------------------------------------------------------------------
func _detect_clipping(ctx: Dictionary, data: Dictionary, out_issues: Array[Dictionary]) -> void:
	var buildings: Array = data["buildings"]
	var mm_props: Array = data["mm_props"]
	var actor_sprites: Array = data["actor_sprites"]
	var unbatched_props: Array = data["unbatched_props"]
	var is_interior: bool = bool(ctx["is_interior"])

	# 1A. MultiMesh tree trunks / boulders / fences / signposts embedded inside solid buildings
	if not is_interior:
		for mp in mm_props:
			var kind := str(mp["kind"])
			if kind == "grass" or kind == "foliage_card" or kind == "tree_canopy" or kind == "cliff_fringe":
				continue
			var paabb: AABB = mp["aabb"]
			var ctr := paabb.get_center()
			for b in buildings:
				var baabb: AABB = b["aabb"]
				# Require the prop/tree trunk center to lie solidly INSIDE the building footprint (inset 0.40m)
				if (
					ctr.x > baabb.position.x + 0.40 and ctr.x < baabb.end.x - 0.40
					and ctr.z > baabb.position.z + 0.40 and ctr.z < baabb.end.z - 0.40
				):
					var ov_y := minf(paabb.end.y, baabb.end.y) - maxf(paabb.position.y, baabb.position.y)
					if ov_y >= 0.70:
						var pen_x := minf(ctr.x - baabb.position.x, baabb.end.x - ctr.x)
						var pen_z := minf(ctr.z - baabb.position.z, baabb.end.z - ctr.z)
						var pen := minf(pen_x, pen_z)
						var sev := "CRITICAL" if pen >= 0.85 else "WARN"
						_record_issue(ctx, out_issues, sev, "CLIPPING", ctr,
							"%s (%s) embedded %.2fm inside building '%s' (ov_y=%.2fm)." % [
								str(mp["name"]), kind, pen, str(b["name"]), ov_y
							])
						break

	# 1B. Living NPCs / animals (Sprite3D) embedded inside solid building footprints
	for sp in actor_sprites:
		if not bool(sp["is_living"]):
			continue
		var p3: Vector3 = sp["pos3"]
		var by: float = float(sp["base_y"])
		var th: float = float(sp["height"])
		# Skip player/dragon in flight or perched high above buildings
		if str(sp["name"]).to_lower().contains("dragon") or str(sp["name"]).to_lower().contains("gull") or str(sp["name"]).to_lower().contains("bird"):
			continue
		for b in buildings:
			var baabb: AABB = b["aabb"]
			if (
				p3.x > baabb.position.x + 0.35 and p3.x < baabb.end.x - 0.35
				and p3.z > baabb.position.z + 0.35 and p3.z < baabb.end.z - 0.35
				and by >= baabb.position.y - 0.25 and by + th * 0.5 <= baabb.end.y - 0.25
			):
				_record_issue(ctx, out_issues, "CRITICAL", "CLIPPING", Vector3(p3.x, by + th * 0.5, p3.z),
					"Actor Sprite3D '%s' embedded inside solid structure '%s'." % [str(sp["name"]), str(b["name"])])
				break

	# 1C. Distinct unbatched props / stalls / carts clipping into buildings or each other
	for i in range(unbatched_props.size()):
		var pa: Dictionary = unbatched_props[i]
		var aa: AABB = pa["aabb"]
		var ga: int = int(pa["group_id"])
		var na: String = str(pa["name"])
		if aa.size.x * aa.size.y * aa.size.z < 0.08:
			continue

		# Check against consolidated buildings
		var actr := aa.get_center()
		for b in buildings:
			var baabb: AABB = b["aabb"]
			var inter := aa.intersection(baabb)
			if inter.size.x >= 0.42 and inter.size.z >= 0.42 and inter.size.y >= 0.45:
				var bname := str(b["name"])
				# Ignore self-match when unbatched node is itself the occluder
				if bname == na or bname.ends_with("/" + (pa["mi"] as Node).name):
					continue
				# Ignore when completely contained in a giant enclosing room/hull
				if baabb.encloses(aa) and maxf(baabb.size.x, baabb.size.z) > 10.0:
					continue
				var vol := inter.size.x * inter.size.y * inter.size.z
				if vol >= 0.25:
					_record_issue(ctx, out_issues, "CRITICAL" if vol >= 0.80 else "WARN", "CLIPPING", inter.get_center(),
						"Prop '%s' clips into '%s' (overlap %.2fx%.2fx%.2fm, vol=%.2fm^3)." % [
							na, bname, inter.size.x, inter.size.y, inter.size.z, vol
						])
					break

		# Pairwise check against other distinct unbatched props (different logical parent group)
		for j in range(i + 1, mini(unbatched_props.size(), i + 120)):
			var pb: Dictionary = unbatched_props[j]
			if ga == int(pb["group_id"]):
				continue
			var ab: AABB = pb["aabb"]
			var inter := aa.intersection(ab)
			if inter.size.x >= 0.40 and inter.size.z >= 0.40 and inter.size.y >= 0.40:
				var vol := inter.size.x * inter.size.y * inter.size.z
				if vol >= 0.30:
					_record_issue(ctx, out_issues, "WARN", "CLIPPING", inter.get_center(),
						"Unbatched props '%s' and '%s' interpenetrate (%.2fx%.2fx%.2fm)." % [
							na, str(pb["name"]), inter.size.x, inter.size.y, inter.size.z
						])


# -------------------------------------------------------------------------
# DETECTOR 2: FLOATING & SUNKEN PROPS / TREES / ACTORS
# -------------------------------------------------------------------------
func _detect_floating_and_sunken(ctx: Dictionary, data: Dictionary, out_issues: Array[Dictionary]) -> void:
	var mm_props: Array = data["mm_props"]
	var unbatched_props: Array = data["unbatched_props"]
	var actor_sprites: Array = data["actor_sprites"]
	var occluders: Array = data["occluders"]
	var flat_slabs: Array = data["flat_slabs"]
	var is_interior: bool = bool(ctx["is_interior"])

	# 2A. MultiMesh trees (trunks only) / bushes / boulders / fences / signposts
	if not is_interior:
		for mp in mm_props:
			var kind := str(mp["kind"])
			if kind == "grass" or kind == "foliage_card" or kind == "cliff_fringe" or kind == "tree_canopy":
				continue
			var paabb: AABB = mp["aabb"]
			var ctr := paabb.get_center()
			var gy := _sample_ground_y_3d(ctx, ctr)
			var base_y := paabb.position.y
			var top_y := paabb.end.y
			var h := maxf(0.1, paabb.size.y)

			# Floating check: base > 0.55m above terrain AND no supporting roof/bridge/slab directly below
			if base_y - gy > 0.55:
				if not _has_solid_support_under(ctr.x, ctr.z, base_y, occluders, flat_slabs):
					_record_issue(ctx, out_issues, "WARN", "FLOATING_PROP", Vector3(ctr.x, base_y, ctr.z),
						"%s (%s) floats %.2fm above terrain (base_y=%.2fm, ground_y=%.2fm)." % [
							str(mp["name"]), kind, base_y - gy, base_y, gy
						])
			# Sunken check: object top barely pokes above ground or buried >65% underground (skip boulders/rocks & bushes on sloped edges)
			elif kind != "rock" and (top_y < gy + 0.08 or (gy - base_y) > maxf(1.05, h * 0.72)):
				_record_issue(ctx, out_issues, "WARN", "SUNKEN_PROP", Vector3(ctr.x, gy + 0.3, ctr.z),
					"%s (%s) sunk %.2fm below ground (base_y=%.2fm, top_y=%.2fm, ground_y=%.2fm)." % [
						str(mp["name"]), kind, gy - base_y, base_y, top_y, gy
					])

	# 2B. Unbatched grounded props (crates, barrels, carts, stalls, shrines, wells)
	# Pre-compute compound group min_y + collect animated rig roots so attached sub-parts aren't flagged solo
	var group_min_y: Dictionary = {}
	for p_item in unbatched_props:
		var gid := int(p_item["group_id"])
		var py: float = (p_item["aabb"] as AABB).position.y
		if not group_min_y.has(gid) or py < float(group_min_y[gid]):
			group_min_y[gid] = py
	var rig_exempt_ids: Dictionary = _collect_elevated_rig_node_ids(ctx)

	for p in unbatched_props:
		var mi: MeshInstance3D = p["mi"]
		var paabb: AABB = p["aabb"]
		var pname := str(p["name"])
		var anc_info := _inspect_ancestors(mi, 5)
		var plow := (pname + "/" + str(anc_info["path"])).to_lower()
		if bool(anc_info["is_weather_attach"]) or _is_node_in_id_set(mi, rig_exempt_ids, 5):
			continue
		# Skip intentionally elevated architectural attachments, vessels, bridges, and canal lock structures
		if (
			plow.contains("lantern") or plow.contains("lamp") or plow.contains("torch")
			or plow.contains("banner") or plow.contains("flag") or plow.contains("awning")
			or plow.contains("sign") or plow.contains("roof") or plow.contains("chimney")
			or plow.contains("window") or plow.contains("shutter") or plow.contains("sail")
			or plow.contains("mast") or plow.contains("crane") or plow.contains("bridge")
			or plow.contains("arch") or plow.contains("beam") or plow.contains("rafter")
			or plow.contains("canopy") or plow.contains("gargoyle") or plow.contains("bell")
			or plow.contains("ship") or plow.contains("boat") or plow.contains("barge")
			or plow.contains("cog") or plow.contains("zwaan") or plow.contains("hull")
			or plow.contains("figurehead") or plow.contains("canalbasin") or plow.contains("sluice")
			or plow.contains("stair") or plow.contains("tower") or plow.contains("cottage")
			or plow.contains("house") or plow.contains("cathedral") or plow.contains("belfry")
			or plow.contains("waterwheel") or plow.contains("portcullis") or plow.contains("lever")
			or plow.contains("roadconvoy") or plow.contains("riverbarge") or plow.contains("wanted_poster")
			or plow.contains("windlass") or plow.contains("pulley") or plow.contains("clockwork")
		):
			continue
		var ctr := paabb.get_center()
		var gy := _sample_ground_y_3d(ctx, ctr)
		var gid := int(p["group_id"])
		var base_y := paabb.position.y
		var eff_base_y: float = minf(base_y, float(group_min_y.get(gid, base_y)))
		var top_y := paabb.end.y
		var h := maxf(0.1, paabb.size.y)

		if eff_base_y - gy > 0.60:
			if not _has_solid_support_under(ctr.x, ctr.z, eff_base_y, occluders, flat_slabs) and not _is_attached_to_structure(paabb, occluders):
				_record_issue(ctx, out_issues, "WARN", "FLOATING_PROP", Vector3(ctr.x, base_y, ctr.z),
					"Prop '%s' floats %.2fm above ground (base_y=%.2fm, ground_y=%.2fm)." % [
						pname, base_y - gy, base_y, gy
					])
		elif top_y < gy + 0.04 and h >= 0.40 and not plow.contains("basin") and not plow.contains("trench") and not plow.contains("canal") and not plow.contains("foundation"):
			_record_issue(ctx, out_issues, "WARN", "SUNKEN_PROP", Vector3(ctr.x, gy + 0.25, ctr.z),
				"Prop '%s' completely buried under ground (top_y=%.2fm < ground_y=%.2fm)." % [
					pname, top_y, gy
				])

	# 2C. Living NPCs / Animals (Sprite3D)
	for sp in actor_sprites:
		if not bool(sp["is_living"]):
			continue
		var sname := str(sp["name"])
		var slow := sname.to_lower()
		if slow.contains("dragon") or slow.contains("gull") or slow.contains("bird") or slow.contains("crow") or slow.contains("bat"):
			continue
		var p3: Vector3 = sp["pos3"]
		var by: float = float(sp["base_y"])
		var gy := _sample_ground_y_3d(ctx, p3)
		if by - gy > 0.50:
			if not _has_solid_support_under(p3.x, p3.z, by, occluders, flat_slabs):
				_record_issue(ctx, out_issues, "WARN", "FLOATING_PROP", Vector3(p3.x, by, p3.z),
					"Actor '%s' hovers %.2fm above ground (base_y=%.2fm, ground_y=%.2fm)." % [
						sname, by - gy, by, gy
					])
		elif gy - by > 0.55:
			_record_issue(ctx, out_issues, "WARN", "SUNKEN_PROP", Vector3(p3.x, gy + 0.4, p3.z),
				"Actor '%s' sunk %.2fm below ground (base_y=%.2fm, ground_y=%.2fm)." % [
					sname, gy - by, by, gy
				])


# -------------------------------------------------------------------------
# DETECTOR 3: UNFINISHED WALLS, UNTEXTURED WHITEBLOCKS & UV STRETCH
# -------------------------------------------------------------------------
func _detect_unfinished_walls_and_materials(ctx: Dictionary, data: Dictionary, out_issues: Array[Dictionary]) -> void:
	var all_meshes: Array = data["all_meshes"]
	var buildings: Array = data["buildings"]
	var roof_caps: Array = data["roof_caps"]
	var is_interior: bool = bool(ctx["is_interior"])

	for item in all_meshes:
		if bool(item["is_fx"]) or bool(item["is_water"]):
			continue
		var mi: MeshInstance3D = item["mi"]
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var waabb: AABB = item["aabb"]
		var sz := waabb.size
		var ctr := waabb.get_center()
		var mname := str(item["name"])
		var is_batched := bool(item["is_batched"])

		# 3A. Inspect material(s) on every surface
		var scount := mi.mesh.get_surface_count()
		for s in range(scount):
			var mat := _get_effective_material(mi, s)
			if mat == null:
				if sz.length() >= 0.85:
					_record_issue(ctx, out_issues, "CRITICAL", "UNTEXTURED_MESH", ctr,
						"Mesh '%s' surface %d has NULL material (default white placeholder, size=%.1fx%.1fx%.1fm)." % [
							mname, s, sz.x, sz.y, sz.z
						])
				continue
			if mat is ShaderMaterial:
				if (mat as ShaderMaterial).shader == null:
					_record_issue(ctx, out_issues, "CRITICAL", "UNTEXTURED_MESH", ctr,
						"Mesh '%s' surface %d has ShaderMaterial with NULL shader." % [mname, s])
				continue
			if mat is StandardMaterial3D:
				var smat := mat as StandardMaterial3D
				if smat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or smat.emission_enabled:
					continue
				# Broken / 1x1 fallback texture check
				if smat.albedo_texture != null:
					var tw := smat.albedo_texture.get_width()
					var th := smat.albedo_texture.get_height()
					if (tw <= 2 or th <= 2) and sz.length() >= 1.2:
						_record_issue(ctx, out_issues, "CRITICAL", "UNTEXTURED_MESH", ctr,
							"Mesh '%s' surface %d uses broken/tiny %dx%d albedo texture." % [mname, s, tw, th])
					# Classic stretched BoxMesh UV check (unbatched BoxMesh with triplanar=false and uv1_scale=(1,1,1))
					if not is_batched and mi.mesh is BoxMesh and not smat.uv1_triplanar and smat.uv1_scale.is_equal_approx(Vector3.ONE):
						var max_d := maxf(sz.x, maxf(sz.y, sz.z))
						var min_d := maxf(0.05, minf(sz.x, minf(sz.y, sz.z)))
						var aspect := max_d / min_d
						if max_d >= 3.2 and aspect >= 3.2:
							_record_issue(ctx, out_issues, "WARN", "UV_STRETCH", ctr,
								"BoxMesh '%s' (%.1fx%.1fx%.1fm, aspect %.1f:1) has textured material with uv1_triplanar=false and uv1_scale=(1,1,1)." % [
									mname, sz.x, sz.y, sz.z, aspect
								])
				else:
					# Untextured bright-white placeholder surface (ignoring intentional vertex-colored or tinted trim)
					var col := smat.albedo_color
					var is_white := (col.r > 0.92 and col.g > 0.92 and col.b > 0.92)
					if is_white and not smat.vertex_color_use_as_albedo and not is_batched and sz.length() >= 1.4:
						_record_issue(ctx, out_issues, "WARN", "UNTEXTURED_MESH", ctr,
							"Mesh '%s' surface %d has untextured bright-white material (size=%.1fx%.1fx%.1fm)." % [
								mname, s, sz.x, sz.y, sz.z
							])

		# 3B. Paper-thin single-sided vertical wall / degenerate zero-thickness mesh
		if not is_batched:
			var sc := (item["xform"] as Transform3D).basis.get_scale().abs()
			if minf(sc.x, minf(sc.y, sc.z)) < 0.005:
				_record_issue(ctx, out_issues, "CRITICAL", "UNFINISHED_WALL", ctr,
					"Degenerate near-zero scale %s on mesh '%s'." % [str(sc), mname])
			else:
				var min_horiz := minf(sz.x, sz.z)
				var max_horiz := maxf(sz.x, sz.z)
				if sz.y >= 1.6 and max_horiz >= 2.2 and min_horiz < 0.035:
					var mat0 := _get_effective_material(mi, 0)
					var is_double_sided := (mat0 is BaseMaterial3D and (mat0 as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED)
					if not is_double_sided and not mname.to_lower().contains("glass") and not mname.to_lower().contains("window") and not mname.to_lower().contains("banner") and not mname.to_lower().contains("curtain"):
						_record_issue(ctx, out_issues, "WARN", "UNFINISHED_WALL", ctr,
							"Paper-thin single-sided vertical wall '%s' (thickness=%.3fm, %.1fx%.1fm) will disappear from reverse camera orbit." % [
								mname, min_horiz, max_horiz, sz.y
							])

	# 3C. Uncapped / open-top exterior building boxes (overworld only; interiors are intentionally cutaway)
	if not is_interior:
		for b in buildings:
			var baabb: AABB = b["aabb"]
			var sz := baabb.size
			# Tall wide building shell (>=3.0m tall, >=3.2m x 3.2m footprint)
			if sz.y >= 3.0 and sz.x >= 3.2 and sz.z >= 3.2 and maxf(sz.x, sz.z) <= 22.0:
				var bname := str(b["name"]).to_lower()
				if bname.contains("wall") or bname.contains("gate") or bname.contains("bridge") or bname.contains("quay") or bname.contains("cliff"):
					continue
				# Verify a roof/turret/cap sits at or above top of wall mass
				var has_roof := false
				var bctr := baabb.get_center()
				for rc in roof_caps:
					if rc.position.is_equal_approx(baabb.position) and rc.size.is_equal_approx(baabb.size):
						continue
					if rc.end.y >= baabb.end.y + 0.12 and rc.position.y <= baabb.end.y + 0.55:
						if bctr.x >= rc.position.x - 0.8 and bctr.x <= rc.end.x + 0.8 and bctr.z >= rc.position.z - 0.8 and bctr.z <= rc.end.z + 0.8:
							has_roof = true
							break
				# Only flag if the occluder itself looks like an open-wall shell (flat top with nothing capping it and tall narrow footprint)
				# Note: closed BoxMeshes have a top face, so we check whether roof_caps overlap or if a non-roof tall box has zero overhanging cap
				if not has_roof and sz.y >= 4.2 and sz.x >= 4.0 and sz.z >= 4.0:
					# Check if this occluder is already sloped/peaked (height > width) — likely a roof/spire itself
					if sz.y <= maxf(sz.x, sz.z) * 1.15:
						# Check if another occluder directly underneath shares the exact footprint (meaning THIS occluder IS the roof!)
						var is_upper_tier := false
						for b2 in buildings:
							var b2a: AABB = b2["aabb"]
							if b2a.end.y <= baabb.position.y + 0.45 and b2a.end.y >= baabb.position.y - 0.65:
								if bctr.x >= b2a.position.x and bctr.x <= b2a.end.x and bctr.z >= b2a.position.z and bctr.z <= b2a.end.z:
									is_upper_tier = true
									break
						if not is_upper_tier:
							_record_issue(ctx, out_issues, "WARN", "UNFINISHED_WALL", Vector3(bctr.x, baabb.end.y, bctr.z),
								"Tall building mass '%s' (%.1fx%.1fx%.1fm) has no roof/cap mesh above y=%.2fm." % [
									str(b["name"]), sz.x, sz.y, sz.z, baabb.end.y
								])


# -------------------------------------------------------------------------
# DETECTOR 4: Z-FIGHTING / COPLANAR OVERLAP
# -------------------------------------------------------------------------
func _detect_z_fighting(ctx: Dictionary, data: Dictionary, out_issues: Array[Dictionary]) -> void:
	var slabs: Array = data["flat_slabs"]
	var n := slabs.size()
	if n < 2:
		return

	# Sort slabs by top_y so we only compare near-coplanar neighbors (O(N log N) instead of O(N^2)!)
	slabs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["top_y"]) < float(b["top_y"]))

	for i in range(n):
		var sa: Dictionary = slabs[i]
		var ya: float = float(sa["top_y"])
		var aa: AABB = sa["aabb"]
		var ma: String = str(sa["mat_key"])
		var pa: int = int(sa["parent_id"])
		var na: String = str(sa["name"])

		var j := i + 1
		while j < n:
			var sb: Dictionary = slabs[j]
			var yb: float = float(sb["top_y"])
			var dy := yb - ya
			if dy > 0.015:
				break
			j += 1

			# Skip identical sibling water quads from the same container or same static chunk surface
			if pa != 0 and pa == int(sb["parent_id"]) and ma == str(sb["mat_key"]):
				continue
			if na == str(sb["name"]) and ma == str(sb["mat_key"]):
				continue

			var ab: AABB = sb["aabb"]
			var ox := minf(aa.end.x, ab.end.x) - maxf(aa.position.x, ab.position.x)
			if ox < 0.40:
				continue
			var oz := minf(aa.end.z, ab.end.z) - maxf(aa.position.z, ab.position.z)
			if oz < 0.40:
				continue
			var area := ox * oz
			if area < 0.25:
				continue

			var cx := (maxf(aa.position.x, ab.position.x) + minf(aa.end.x, ab.end.x)) * 0.5
			var cz := (maxf(aa.position.z, ab.position.z) + minf(aa.end.z, ab.end.z)) * 0.5
			var sev := "CRITICAL" if (dy <= 0.006 and area >= 1.5) else "WARN"
			_record_issue(ctx, out_issues, sev, "Z_FIGHTING", Vector3(cx, (ya + yb) * 0.5, cz),
				"Coplanar slabs '%s' & '%s' separated by %.4fm over %.2fm^2 (y=%.3f vs %.3f)." % [
					na, str(sb["name"]), dy, area, ya, yb
				])


# -------------------------------------------------------------------------
# DETECTOR 5: NAVIGATION / PORTAL / ROAD / BRIDGE BLOCKERS
# -------------------------------------------------------------------------
func _detect_blocked_paths(ctx: Dictionary, data: Dictionary, out_issues: Array[Dictionary]) -> void:
	var reg = main.active_region
	var occluders: Array = data["occluders"]
	var is_interior: bool = bool(ctx["is_interior"])
	var focus_2d: Vector2 = Vector2(ctx["focus_2d"])
	var stop: Dictionary = ctx["stop"]

	# 5A. Check active region's default spawn, walk_portals, and interactables
	if reg != null and is_instance_valid(reg):
		var space_state = reg.get_world_2d().direct_space_state if reg.get_world_2d() != null else null
		var w_off: Vector2 = reg.world_offset if (reg.get("world_offset") is Vector2) else Vector2.ZERO

		# Check stop's focus / player standing point
		_stats["portals_spawns_checked"] = int(_stats["portals_spawns_checked"]) + 1
		if space_state != null and _is_point_in_2d_solid_collider(space_state, focus_2d):
			var p3 := _2d_to_3d_in_ctx(ctx, focus_2d)
			_record_issue(ctx, out_issues, "WARN", "BLOCKED_PATH", p3,
				"Stop focus point (%.0f, %.0f) overlaps a 2D StaticBody2D collider." % [focus_2d.x, focus_2d.y])

		# Check walk_portals
		var portals = reg.get("walk_portals")
		if portals is Array:
			for p in (portals as Array):
				if not (p is Dictionary):
					continue
				var pd: Dictionary = p
				var prect: Rect2 = Rect2(pd.get("rect", Rect2()))
				if prect.size.length_squared() < 1.0:
					continue
				var is_ow_portal: bool = bool(pd.get("is_open_world_portal", false))
				var move_dir: Vector2 = Vector2(pd.get("dir", Vector2.ZERO))
				var probe_local: Vector2 = prect.get_center()
				var probe_radius_m: float = 0.35
				if not is_ow_portal and move_dir.length_squared() > 0.01:
					# Building doorway portals straddle the facade wall line; sample the walkable threshold 14px in front of the door.
					var dn := move_dir.normalized()
					var half_extent := absf(dn.x) * prect.size.x * 0.5 + absf(dn.y) * prect.size.y * 0.5
					probe_local = prect.get_center() - dn * (half_extent + 14.0)
					probe_radius_m = 0.25
				var pcenter_g := probe_local + w_off
				_stats["portals_spawns_checked"] = int(_stats["portals_spawns_checked"]) + 1
				if bool(ctx["has_3d"]):
					var p3 := _2d_to_3d_in_ctx(ctx, pcenter_g)
					var blocker := _find_3d_blocker_at(p3, occluders, probe_radius_m)
					if not blocker.is_empty():
						_record_issue(ctx, out_issues, "CRITICAL", "BLOCKED_PATH", p3,
							"Walk portal '%s' blocked by solid 3D structure '%s'." % [str(pd.get("label", pd.get("target", "portal"))), blocker])

	# 5B. Connector Road Centerlines & Bridge Decks (Overworld / Connector stops)
	if not is_interior:
		var target_cid := str(stop.get("connector_id", ""))
		for c in Atlas.BORDERLAND_CONNECTORS:
			var cid := str(c["id"])
			var crect: Rect2 = c["rect"]
			if not target_cid.is_empty():
				if cid != target_cid:
					continue
			else:
				if crect.grow(360.0).has_point(focus_2d) == false:
					continue

			var roads: Array = c.get("roads", [])
			var bridges: Array = c.get("bridge_rects", [])
			for ri in range(roads.size()):
				var rr: Rect2 = roads[ri]
				var horiz := rr.size.x >= rr.size.y
				var length_px := rr.size.x if horiz else rr.size.y
				var steps := clampi(int(ceil(length_px / 180.0)), 2, 16)
				for si in range(steps + 1):
					var t := float(si) / float(steps)
					var pt2 := Vector2(
						lerpf(rr.position.x + 24.0, rr.end.x - 24.0, t) if horiz else rr.get_center().x,
						rr.get_center().y if horiz else lerpf(rr.position.y + 24.0, rr.end.y - 24.0, t)
					)
					_stats["road_bridge_samples_checked"] = int(_stats["road_bridge_samples_checked"]) + 1
					if bool(ctx["has_3d"]):
						var pt3 := _2d_to_3d_in_ctx(ctx, pt2)
						if Vector2(pt3.x - Vector3(ctx["focus_3d"]).x, pt3.z - Vector3(ctx["focus_3d"]).z).length() <= float(ctx["radius_m"]):
							var blk := _find_3d_blocker_at(pt3, occluders, 0.50)
							if not blk.is_empty():
								_record_issue(ctx, out_issues, "CRITICAL", "BLOCKED_PATH", pt3,
									"Connector %s road[%d] centerline blocked by 3D mesh '%s' at (%.0f, %.0f)." % [
										cid, ri, blk, pt2.x, pt2.y
									])

			# Bridge deck approach step check
			for bi in range(bridges.size()):
				var br: Rect2 = bridges[bi]
				var bctr := br.get_center()
				_stats["road_bridge_samples_checked"] = int(_stats["road_bridge_samples_checked"]) + 1
				var h_mid := _sample_ground_y_overworld(ctx["host"], bctr)
				var h_edge_a := _sample_ground_y_overworld(ctx["host"], Vector2(br.position.x - 36.0, bctr.y))
				var h_edge_b := _sample_ground_y_overworld(ctx["host"], Vector2(br.end.x + 36.0, bctr.y))
				var h_edge_c := _sample_ground_y_overworld(ctx["host"], Vector2(bctr.x, br.position.y - 36.0))
				var h_edge_d := _sample_ground_y_overworld(ctx["host"], Vector2(bctr.x, br.end.y + 36.0))
				var best_approach := minf(
					minf(absf(h_mid - h_edge_a), absf(h_mid - h_edge_b)),
					minf(absf(h_mid - h_edge_c), absf(h_mid - h_edge_d))
				)
				if best_approach > 0.95:
					_record_issue(ctx, out_issues, "WARN", "BLOCKED_PATH", _overworld_2d_to_3d(bctr, h_mid),
						"Connector %s bridge[%d] deck elevation (%.2fm) has %.2fm vertical step to approach road." % [
							cid, bi, h_mid, best_approach
						])


# -------------------------------------------------------------------------
# 5. GEOMETRY & CLASSIFICATION HELPERS
# -------------------------------------------------------------------------
func _2d_to_3d_in_ctx(ctx: Dictionary, p2d: Vector2) -> Vector3:
	if bool(ctx["is_interior"]):
		var st = ctx["host"]
		if st != null and st.has_method("_to_3d"):
			return st._to_3d(p2d, st._ground_y_at(p2d))
		return Vector3(p2d.x / 48.0, 0.0, p2d.y / 48.0)
	return _overworld_2d_to_3d(p2d, _sample_ground_y_overworld(ctx["host"], p2d))


func _transform_aabb(aabb: AABB, xf: Transform3D) -> AABB:
	var p := aabb.position
	var s := aabb.size
	var c0 := xf * p
	var out := AABB(c0, Vector3.ZERO)
	out = out.expand(xf * (p + Vector3(s.x, 0.0, 0.0)))
	out = out.expand(xf * (p + Vector3(0.0, s.y, 0.0)))
	out = out.expand(xf * (p + Vector3(0.0, 0.0, s.z)))
	out = out.expand(xf * (p + Vector3(s.x, s.y, 0.0)))
	out = out.expand(xf * (p + Vector3(s.x, 0.0, s.z)))
	out = out.expand(xf * (p + Vector3(0.0, s.y, s.z)))
	out = out.expand(xf * (p + s))
	return out


func _aabb_within_xz(aabb: AABB, focus3: Vector3, rad: float) -> bool:
	return (
		aabb.end.x >= focus3.x - rad and aabb.position.x <= focus3.x + rad
		and aabb.end.z >= focus3.z - rad and aabb.position.z <= focus3.z + rad
	)


func _short_node_path(node: Node) -> String:
	var parts: Array[String] = []
	var cur: Node = node
	var depth := 0
	while cur != null and depth < 3:
		parts.push_front(cur.name)
		cur = cur.get_parent()
		depth += 1
	return "/".join(parts)


func _logical_group_id(node: Node) -> int:
	var cur: Node = node.get_parent()
	if cur != null and cur.name == "PropMesh3D" and cur.get_parent() != null:
		return cur.get_parent().get_instance_id()
	return cur.get_instance_id() if cur != null else node.get_instance_id()


func _get_effective_material(mi: MeshInstance3D, surf_idx: int) -> Material:
	if mi.material_override != null:
		return mi.material_override
	var ov := mi.get_surface_override_material(surf_idx)
	if ov != null:
		return ov
	if mi.mesh != null and surf_idx < mi.mesh.get_surface_count():
		return mi.mesh.surface_get_material(surf_idx)
	return null


func _material_signature(mi: MeshInstance3D, surf_idx: int) -> String:
	var mat := _get_effective_material(mi, surf_idx)
	if mat == null:
		return "null"
	return str(mat.get_instance_id())


func _is_water_mesh(mi: MeshInstance3D) -> bool:
	var nlow := mi.name.to_lower()
	if nlow.contains("water") or nlow.contains("canal_surf") or nlow.contains("river"):
		return true
	var mat := _get_effective_material(mi, 0)
	if mat is ShaderMaterial:
		var sh: Shader = (mat as ShaderMaterial).shader
		if sh != null and sh.resource_path.to_lower().contains("water"):
			return true
	return false


func _is_fx_or_decal_mesh(mi: MeshInstance3D, waabb: AABB) -> bool:
	var nlow := mi.name.to_lower()
	if (
		nlow.contains("shadow") or nlow.contains("halo") or nlow.contains("bulb")
		or nlow.contains("glow") or nlow.contains("ray") or nlow.contains("beam")
		or nlow.contains("cone") or nlow.contains("ring") or nlow.contains("ripple")
		or nlow.contains("wake") or nlow.contains("steam") or nlow.contains("smoke")
		or nlow.contains("flame") or nlow.contains("ember") or nlow.contains("puddle")
		or nlow.contains("footprint") or nlow.contains("decal")
	):
		return true
	if mi.mesh is SphereMesh and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and waabb.size.length() < 0.8:
		return true
	var mat := _get_effective_material(mi, 0)
	if mat is BaseMaterial3D:
		var bmat := mat as BaseMaterial3D
		if bmat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and bmat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return true
	return false


func _is_flat_slab_mesh(mi: MeshInstance3D, waabb: AABB) -> bool:
	var sz := waabb.size
	if maxf(sz.x, sz.z) < 0.85:
		return false
	if mi.mesh is PlaneMesh or mi.mesh is QuadMesh:
		return sz.y <= 0.15
	return sz.y <= 0.55 and minf(sz.x, sz.z) >= 0.75


func _is_auditable_prop_mesh(mi: MeshInstance3D, waabb: AABB, path_short: String) -> bool:
	var sz := waabb.size
	if sz.length() < 0.35 or maxf(sz.x, sz.z) > 10.0:
		return false
	if sz.y < 0.25:
		return false
	# Skip emissive / transparent architectural trim & TerrainSplat ShaderMaterial ground slabs
	var mat := _get_effective_material(mi, 0)
	if mat is ShaderMaterial:
		return false
	if mat is StandardMaterial3D:
		var smat := mat as StandardMaterial3D
		if smat.emission_enabled or smat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return false
	var plow := path_short.to_lower()
	if (
		plow.contains("ground") or plow.contains("terrain") or plow.contains("splat")
		or plow.contains("seabed") or plow.contains("road") or plow.contains("cobble")
		or plow.contains("meadow") or plow.contains("slab") or plow.contains("floor")
		or plow.contains("wall") or plow.contains("cutaway") or plow.contains("bridge")
		or plow.contains("stair")
	):
		return false
	return true


func _classify_multimesh(mmi: MultiMeshInstance3D) -> String:
	var nlow := _short_node_path(mmi).to_lower()
	if nlow.contains("grass") or nlow.contains("flower") or nlow.contains("fern") or nlow.contains("reed") or nlow.contains("tuft"):
		return "grass"
	if nlow.contains("fringe"):
		return "cliff_fringe"
	if nlow.contains("canop"):
		return "tree_canopy"
	if nlow.contains("pine") or nlow.contains("oak") or nlow.contains("tree") or nlow.contains("trunk"):
		return "tree"
	if nlow.contains("bush") or nlow.contains("hedge") or nlow.contains("shrub"):
		return "bush"
	if nlow.contains("rock") or nlow.contains("boulder") or nlow.contains("stone"):
		return "rock"
	if nlow.contains("fence") or nlow.contains("post") or nlow.contains("sign") or nlow.contains("log") or nlow.contains("barrel") or nlow.contains("crate"):
		return "prop"
	if nlow.contains("leaf") or nlow.contains("cloud") or nlow.contains("bird") or nlow.contains("firefly") or nlow.contains("particle"):
		return "ignore"
	# Fallback based on mesh height
	var aabb := mmi.multimesh.mesh.get_aabb()
	if aabb.size.y >= 1.8:
		return "tree"
	if aabb.size.y >= 0.5:
		return "prop"
	return "foliage_card"


func _is_living_sprite(spr: Sprite3D) -> bool:
	if spr.texture == null:
		return false
	var rpath := spr.texture.resource_path.get_file().to_lower()
	var nlow := spr.name.to_lower()
	return (
		nlow.contains("npc") or nlow.contains("boy") or nlow.contains("villager")
		or nlow.contains("guard") or nlow.contains("merchant") or nlow.contains("animal")
		or nlow.contains("cow") or nlow.contains("sheep") or nlow.contains("pig") or nlow.contains("hen")
		or rpath.begins_with("npc_") or rpath.begins_with("boy") or rpath.begins_with("animal_")
	)


func _extract_batched_horizontal_slabs(mi: MeshInstance3D, xf: Transform3D, path_short: String, focus3: Vector3, rad: float, out_slabs: Array[Dictionary], is_water_mesh: bool = false) -> void:
	# Extract individual local horizontal upward-facing triangles per surface using 4m spatial cells
	# so disjoint structures or multi-reach water channels never inflate into false-positive giant AABBs.
	var am := mi.mesh as ArrayMesh
	if am == null:
		return
	var scount := am.get_surface_count()
	for s in range(scount):
		var arrays := am.surface_get_arrays(s)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts = arrays[Mesh.ARRAY_VERTEX]
		if not (verts is PackedVector3Array) or (verts as PackedVector3Array).size() < 3:
			continue
		var v_arr: PackedVector3Array = verts
		var norms = arrays[Mesh.ARRAY_NORMAL] if arrays.size() > Mesh.ARRAY_NORMAL else null
		var has_norms: bool = (norms is PackedVector3Array) and (norms as PackedVector3Array).size() == v_arr.size()
		var n_arr: PackedVector3Array = norms if has_norms else PackedVector3Array()
		var indices = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX else null
		var mat_sig := _material_signature(mi, s)
		# Bucket by (cell_x, cell_z, yq) so only genuinely adjacent triangles merge
		var cell_buckets: Dictionary = {}
		var tri_count: int = (indices as PackedInt32Array).size() / 3 if (indices is PackedInt32Array and (indices as PackedInt32Array).size() >= 3) else (v_arr.size() / 3)
		var step_t: int = 1 if tri_count <= 450 else maxi(1, int(tri_count / 350))
		var n_mat: Basis = xf.basis.inverse().transposed()
		var t := 0
		while t < tri_count:
			var i0: int
			var i1: int
			var i2: int
			if indices is PackedInt32Array and (indices as PackedInt32Array).size() >= 3:
				var idx_arr: PackedInt32Array = indices
				i0 = idx_arr[t * 3]
				i1 = idx_arr[t * 3 + 1]
				i2 = idx_arr[t * 3 + 2]
			else:
				i0 = t * 3
				i1 = t * 3 + 1
				i2 = t * 3 + 2
			t += step_t
			if i0 >= v_arr.size() or i1 >= v_arr.size() or i2 >= v_arr.size():
				continue
			var wa := xf * v_arr[i0]
			var wb := xf * v_arr[i1]
			var wc := xf * v_arr[i2]
			if absf(wa.y - wb.y) > 0.008 or absf(wa.y - wc.y) > 0.008:
				continue
			# Godot BoxMesh front faces use CW winding, so (wc - wa) x (wb - wa) points outward;
			# prefer ARRAY_NORMAL when present so upward (+Y) faces are never confused with buried bottom faces.
			var geo_nrm := (wc - wa).cross(wb - wa)
			var tri_area2 := geo_nrm.length()
			if tri_area2 < 0.70:  # Skip small trim triangles (<0.35m^2)
				continue
			var up_dot: float = (n_mat * n_arr[i0]).normalized().y if has_norms else (geo_nrm.y / tri_area2)
			if up_dot < 0.97:  # Upward-facing horizontal surfaces only
				continue
			var cx := (wa.x + wb.x + wc.x) / 3.0
			var cz := (wa.z + wb.z + wc.z) / 3.0
			if absf(cx - focus3.x) > rad or absf(cz - focus3.z) > rad:
				continue
			var yq := int(round(wa.y * 200.0))  # 5mm quantization
			var gx := int(floor(cx / 4.0))
			var gz := int(floor(cz / 4.0))
			var ckey := Vector3i(gx, yq, gz)
			var taabb := AABB(wa, Vector3.ZERO).expand(wb).expand(wc)
			if not cell_buckets.has(ckey):
				cell_buckets[ckey] = taabb
			else:
				var prev_a: AABB = cell_buckets[ckey]
				var merged := prev_a.merge(taabb)
				# Cap merged cell AABB to avoid spanning empty gaps between separate props
				if merged.size.x <= 6.0 and merged.size.z <= 6.0:
					cell_buckets[ckey] = merged
		for ckey in cell_buckets.keys():
			var ba: AABB = cell_buckets[ckey]
			if ba.size.x >= 0.75 and ba.size.z >= 0.75:
				out_slabs.append({
					"aabb": ba,
					"top_y": ba.end.y,
					"name": "%s[s%d]" % [path_short, s],
					"mat_key": mat_sig,
					"parent_id": mi.get_instance_id(),
					"is_water": is_water_mesh,
				})


func _inspect_ancestors(node: Node, max_depth: int = 5) -> Dictionary:
	var parts: Array[String] = []
	var is_weather_attach := false
	var cur: Node = node
	var depth := 0
	while cur != null and depth < max_depth:
		parts.push_front(cur.name)
		if (
			cur.is_in_group("hd2d_weather_awning")
			or cur.is_in_group("hd2d_weather_shutter")
			or cur.is_in_group("hd2d_hearth_ember")
		):
			is_weather_attach = true
		if cur.has_meta("prop3d_sig") and str(cur.get_meta("prop3d_sig")).to_lower().contains("wanted_poster"):
			is_weather_attach = true
		cur = cur.get_parent()
		depth += 1
	return {"path": "/".join(parts), "is_weather_attach": is_weather_attach}


func _is_node_in_id_set(node: Node, id_set: Dictionary, max_depth: int = 5) -> bool:
	if id_set.is_empty():
		return false
	var cur: Node = node
	var depth := 0
	while cur != null and depth < max_depth:
		if id_set.has(cur.get_instance_id()):
			return true
		cur = cur.get_parent()
		depth += 1
	return false


func _add_rig_nodes_to_set(val, out_ids: Dictionary) -> void:
	if val is Node:
		out_ids[(val as Node).get_instance_id()] = true
	elif val is Array:
		for item in (val as Array):
			_add_rig_nodes_to_set(item, out_ids)


func _collect_elevated_rig_node_ids(ctx: Dictionary) -> Dictionary:
	const RIG_KEYS := [
		"belfry_gears",
		"belfry_bell_pivot",
		"waterwheel",
		"portcullis",
		"lever_arm",
		"st_peters_hoist_crane",
		"st_peters_crowned_spire",
		"gravensteen_drawbridge_pivot",
		"crane_jib_pivot",
		"ship",
		"scheldt_cog",
		"tax_wagon_node",
		"barge_nodes",
		"ferry_skiffs",
		"c3_toll_3d",
	]
	var out_ids: Dictionary = {}
	var host = ctx.get("host")
	if host == null:
		return out_ids
	if bool(ctx["is_interior"]):
		var h = host.get("_handles")
		if h is Dictionary:
			for k in RIG_KEYS:
				if (h as Dictionary).has(k):
					_add_rig_nodes_to_set((h as Dictionary)[k], out_ids)
	else:
		var reg_chunks = host.get("_registered_chunks")
		if reg_chunks is Dictionary:
			for entry in (reg_chunks as Dictionary).values():
				var ch_host = (entry as Dictionary).get("host")
				if ch_host == null:
					continue
				var h = ch_host.get("_handles")
				if h is Dictionary:
					for k in RIG_KEYS:
						if (h as Dictionary).has(k):
							_add_rig_nodes_to_set((h as Dictionary)[k], out_ids)
	return out_ids


func _is_attached_to_structure(paabb: AABB, occluders: Array) -> bool:
	var exp := paabb.grow(0.45)
	for occ in occluders:
		var a: AABB = occ["aabb"]
		if exp.intersects(a):
			return true
	return false


func _has_solid_support_under(wx: float, wz: float, base_y: float, occluders: Array, flat_slabs: Array) -> bool:
	for occ in occluders:
		var a: AABB = occ["aabb"]
		if wx >= a.position.x - 0.35 and wx <= a.end.x + 0.35 and wz >= a.position.z - 0.35 and wz <= a.end.z + 0.35:
			if a.end.y <= base_y + 0.35 and a.end.y >= base_y - 0.55:
				return true
	for sl in flat_slabs:
		var a: AABB = sl["aabb"]
		var ty: float = float(sl["top_y"])
		if wx >= a.position.x - 0.35 and wx <= a.end.x + 0.35 and wz >= a.position.z - 0.35 and wz <= a.end.z + 0.35:
			if ty <= base_y + 0.35 and ty >= base_y - 0.55:
				return true
	return false


func _find_3d_blocker_at(pos3: Vector3, occluders: Array, radius_m: float) -> String:
	var body_min_y := pos3.y + 0.30
	var body_max_y := pos3.y + 1.55
	for occ in occluders:
		var a: AABB = occ["aabb"]
		# Ignore ground slabs / low curbs / high arches above head
		if a.end.y < body_min_y or a.position.y > body_max_y:
			continue
		if maxf(a.size.x, a.size.z) > 34.0 and a.size.y < 1.8:
			continue
		if (
			pos3.x + radius_m >= a.position.x and pos3.x - radius_m <= a.end.x
			and pos3.z + radius_m >= a.position.z and pos3.z - radius_m <= a.end.z
		):
			return str(occ["name"])
	return ""


func _is_point_in_2d_solid_collider(space_state: PhysicsDirectSpaceState2D, p2d: Vector2) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = p2d
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var hits := space_state.intersect_point(q, 8)
	for h in hits:
		var col = h.get("collider")
		if col is StaticBody2D:
			return true
	return false


# -------------------------------------------------------------------------
# 6. ISSUE RECORDING & SPATIAL DEDUPLICATION
# -------------------------------------------------------------------------
func _record_issue(ctx: Dictionary, stop_issues: Array[Dictionary], severity: String, code: String, pos3: Vector3, detail: String) -> void:
	# Enforce exact radius around stop focus so neighboring far-off regions don't bleed into this stop's findings
	var f3 := Vector3(ctx["focus_3d"])
	var dx := pos3.x - f3.x
	var dz := pos3.z - f3.z
	var max_r := float(ctx["radius_m"])
	if dx * dx + dz * dz > max_r * max_r:
		return

	var cell_x := int(floor(pos3.x / 3.5))
	var cell_z := int(floor(pos3.z / 3.5))
	var scope := str(ctx["stop_id"]) if bool(ctx["is_interior"]) else "overworld"
	var dkey := "%s|%s|%d|%d" % [scope, code, cell_x, cell_z]
	if _dedup_keys.has(dkey):
		return
	_dedup_keys[dkey] = true

	var p2d := _world3_to_2d(ctx, pos3)
	stop_issues.append({
		"severity": severity,
		"code": code,
		"stop_id": str(ctx["stop_id"]),
		"rid": str(ctx["rid"]),
		"tier": str(ctx["tier"]),
		"x": int(round(p2d.x)),
		"y": int(round(p2d.y)),
		"pos2d": p2d,
		"pos3": [snappedf(pos3.x, 0.01), snappedf(pos3.y, 0.01), snappedf(pos3.z, 0.01)],
		"detail": detail,
	})


# -------------------------------------------------------------------------
# 7. VISUAL SHOT QUEUE & CAPTURE (POV + DIORAMA + AUTO-FOCUSED [DEFECT])
# -------------------------------------------------------------------------
func _build_shots_for_stop(stop: Dictionary, stop_issues: Array[Dictionary]) -> void:
	_stop_shots.clear()
	var stop_id := str(stop["id"])
	var tier := str(stop["tier"])
	var rid := str(stop["rid"])
	var focus_2d := Vector2(stop.get("resolved_pos_2d", stop["pos_2d"]))

	# Aggregate unique issue codes on this stop for summary badges on POV/Diorama
	var unique_codes: Array[String] = []
	for iss in stop_issues:
		var c := str(iss["code"])
		if not unique_codes.has(c):
			unique_codes.append(c)

	# Shot 1: Player-level POV
	_stop_shots.append({
		"id": "%s_pov" % stop_id,
		"kind": "pov",
		"tier": tier,
		"stop_id": stop_id,
		"rid": rid,
		"focus_2d": focus_2d,
		"focus_offset_y": 0.6,
		"pitch": float(stop.get("pov_pitch", 32.0)),
		"yaw": float(stop.get("pov_yaw", -12.0)),
		"dist": float(stop.get("pov_dist", 20.0)),
		"fov": 40.0,
		"issues": unique_codes.duplicate(),
		"label": "%s [POV]" % str(stop["label"]),
		"detail": "" if unique_codes.is_empty() else ("%d auto finding(s) at this stop" % stop_issues.size()),
	})

	# Shot 2: Elevated Diorama Sweep
	_stop_shots.append({
		"id": "%s_diorama" % stop_id,
		"kind": "diorama",
		"tier": tier,
		"stop_id": stop_id,
		"rid": rid,
		"focus_2d": focus_2d,
		"focus_offset_y": 0.5,
		"pitch": float(stop.get("diorama_pitch", 58.0)),
		"yaw": float(stop.get("diorama_yaw", 14.0)),
		"dist": float(stop.get("diorama_dist", 56.0)),
		"fov": 44.0,
		"issues": unique_codes.duplicate(),
		"label": "%s [Diorama Sweep]" % str(stop["label"]),
		"detail": "",
	})

	# Shot 3+: Auto-focused [DEFECT] closeups for highest-severity distinct defects
	if _max_defects_per_stop > 0 and _total_defect_shots_queued < MAX_TOTAL_DEFECT_SHOTS and not stop_issues.is_empty():
		var ranked := stop_issues.duplicate()
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa := 0 if str(a["severity"]) == "CRITICAL" else 1
			var sb := 0 if str(b["severity"]) == "CRITICAL" else 1
			return sa < sb
		)
		var used_pts: Array[Vector2] = []
		var added := 0
		for iss in ranked:
			if added >= _max_defects_per_stop or _total_defect_shots_queued >= MAX_TOTAL_DEFECT_SHOTS:
				break
			var p2d := Vector2(iss["pos2d"])
			var too_close := false
			for up in used_pts:
				if up.distance_to(p2d) < 160.0:
					too_close = true
					break
			if too_close:
				continue
			used_pts.append(p2d)
			added += 1
			_total_defect_shots_queued += 1
			var code := str(iss["code"])
			_stop_shots.append({
				"id": "%s_defect_%02d_%s" % [stop_id, added, code.to_lower()],
				"kind": "defect",
				"tier": tier,
				"stop_id": stop_id,
				"rid": rid,
				"focus_2d": p2d,
				"focus_offset_y": 0.8,
				"pitch": 34.0,
				"yaw": -20.0 if (added % 2 == 1) else 22.0,
				"dist": 14.5,
				"fov": 38.0,
				"issues": [code],
				"label": "[DEFECT %s] %s — %s" % [str(iss["severity"]), str(stop["label"]), code],
				"detail": str(iss["detail"]),
			})


func _advance_shot() -> void:
	_shot_idx += 1
	if _shot_idx >= _stop_shots.size():
		_phase = "next_stop"
		return
	var spec: Dictionary = _stop_shots[_shot_idx]
	if main.ui != null:
		main.ui.hide_all_overlays()
		main.ui.set_cinematic_mode(false)
		var hud_root = main.ui.get("hud_root")
		if hud_root is CanvasItem:
			(hud_root as CanvasItem).visible = false

	AerialHelper.apply_aerial_and_fog_overrides(main, true, true, {
		"pitch_deg": float(spec["pitch"]),
		"yaw_deg": float(spec["yaw"]),
		"dist": float(spec["dist"]),
		"fov": float(spec["fov"]),
		"far": 700.0,
		"focus_2d": Vector2(spec["focus_2d"]),
		"focus_offset_y": float(spec.get("focus_offset_y", 0.5)),
	})
	_wait_frames = 3


func _capture_current_shot() -> void:
	var spec: Dictionary = _stop_shots[_shot_idx]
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
		var f2d := Vector2(spec["focus_2d"])
		_captured_shots.append({
			"id": str(spec["id"]),
			"file": fname,
			"kind": str(spec["kind"]),
			"tier": str(spec["tier"]),
			"stop_id": str(spec["stop_id"]),
			"rid": str(spec["rid"]),
			"x": int(round(f2d.x)),
			"y": int(round(f2d.y)),
			"issues": spec["issues"],
			"label": str(spec["label"]),
			"detail": str(spec.get("detail", "")),
		})
		print("PLAYTHROUGH_AUDIT_SHOT id=%s kind=%s path=%s" % [str(spec["id"]), str(spec["kind"]), save_path])


# -------------------------------------------------------------------------
# 8. REPORTING (JSON + TXT + INTERACTIVE RAPID-REVIEW HTML GALLERY)
# -------------------------------------------------------------------------
func _finish_and_write_reports() -> void:
	var counts: Dictionary = {}
	var crit_count := 0
	var warn_count := 0
	var serial_issues: Array[Dictionary] = []

	for iss in _issues:
		var c := str(iss["code"])
		counts[c] = int(counts.get(c, 0)) + 1
		if str(iss["severity"]) == "CRITICAL":
			crit_count += 1
		else:
			warn_count += 1
		serial_issues.append({
			"severity": str(iss["severity"]),
			"code": c,
			"stop_id": str(iss["stop_id"]),
			"rid": str(iss["rid"]),
			"tier": str(iss["tier"]),
			"x": int(iss["x"]),
			"y": int(iss["y"]),
			"pos3": iss["pos3"],
			"detail": str(iss["detail"]),
		})

	var report := {
		"visual_mode": _visual_mode,
		"quick_mode": _quick_mode,
		"stats": _stats,
		"critical_count": crit_count,
		"warn_count": warn_count,
		"issue_counts_by_code": counts,
		"stops": _stop_reports,
		"issues": serial_issues,
		"shots": _captured_shots,
	}

	var json_path := ProjectSettings.globalize_path("res://%s/playthrough_audit_report.json" % OUT_DIR)
	var jf := FileAccess.open(json_path, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(report, "\t"))
		jf.close()

	var txt_lines: Array[String] = [
		"=== AUTOMATED FULL-PLAYTHROUGH & 3D GEOMETRY INTEGRITY AUDIT ===",
		"Mode              : %s%s" % [("Visual + 3D Scan" if _visual_mode else "Programmatic Scan"), (" (Quick 6-Stop)" if _quick_mode else " (Full Tour)")],
		"3D Scene Active   : %s" % str(_stats["has_3d_scene"]),
		"Stops Inspected   : %d" % int(_stats["stops_completed"]),
		"Meshes Scanned    : %d (MultiMesh instances: %d, Sprites: %d, Occluders: %d)" % [
			int(_stats["meshes_scanned"]),
			int(_stats["multimesh_instances_scanned"]),
			int(_stats["sprites_scanned"]),
			int(_stats["occluders_scanned"]),
		],
		"Paths/Portals Chk : %d spawns/portals, %d road/bridge samples" % [
			int(_stats["portals_spawns_checked"]),
			int(_stats["road_bridge_samples_checked"]),
		],
		"Shots Captured    : %d" % _captured_shots.size(),
		"CRITICAL Issues   : %d" % crit_count,
		"WARN Issues       : %d" % warn_count,
		"",
		"--- Issue Breakdown By Code ---",
	]
	if counts.is_empty():
		txt_lines.append("  (none - 0 defects detected)")
	else:
		var ckeys := counts.keys()
		ckeys.sort()
		for k in ckeys:
			txt_lines.append("  %-20s : %d" % [str(k), int(counts[k])])

	txt_lines.append("")
	txt_lines.append("--- Per-Stop Summary ---")
	for sr in _stop_reports:
		txt_lines.append("  %-28s | %-9s | meshes=%-4d mm=%-4d occ=%-4d | crit=%-2d warn=%-2d" % [
			str(sr["id"]),
			str(sr["tier"]),
			int(sr["meshes"]),
			int(sr["multimesh_instances"]),
			int(sr["occluders"]),
			int(sr["critical"]),
			int(sr["warn"]),
		])

	txt_lines.append("")
	txt_lines.append("--- Detailed Findings ---")
	for iss in serial_issues:
		txt_lines.append("[%s] %-16s stop=%-26s rid=%-16s pos=(%d,%d) %s" % [
			str(iss["severity"]),
			str(iss["code"]),
			str(iss["stop_id"]),
			str(iss["rid"]),
			int(iss["x"]),
			int(iss["y"]),
			str(iss["detail"]),
		])

	var txt_path := ProjectSettings.globalize_path("res://%s/playthrough_audit_report.txt" % OUT_DIR)
	var tf := FileAccess.open(txt_path, FileAccess.WRITE)
	if tf != null:
		tf.store_string("\n".join(txt_lines))
		tf.close()

	if _visual_mode:
		_write_html_gallery(report)

	print("PLAYTHROUGH_AUDIT_SUMMARY stops=%d shots=%d critical=%d warn=%d counts=%s" % [
		int(_stats["stops_completed"]),
		_captured_shots.size(),
		crit_count,
		warn_count,
		JSON.stringify(counts),
	])
	print("PLAYTHROUGH_AUDIT_REPORT %s" % txt_path)
	if _visual_mode:
		print("PLAYTHROUGH_AUDIT_GALLERY %s" % ProjectSettings.globalize_path("res://%s/gallery.html" % OUT_DIR))

	active = false
	main.get_tree().quit(0)


func _write_html_gallery(report: Dictionary) -> void:
	var html_path := ProjectSettings.globalize_path("res://%s/gallery.html" % OUT_DIR)
	var filters: Array[Array] = [
		["all", "All"],
		["unreviewed", "Unreviewed"],
		["bad", "Bad Only"],
		["issues", "Auto-Flagged"],
		["defect", "[DEFECT]"],
		["pov", "POV"],
		["diorama", "Diorama"],
		["overworld", "Overworld"],
		["connector", "Connectors"],
		["interior", "Interiors"],
		["code:CLIPPING", "Clipping"],
		["code:FLOATING_PROP,SUNKEN_PROP", "Floating/Sunk"],
		["code:UNFINISHED_WALL,UNTEXTURED_MESH,UV_STRETCH", "Walls/UV"],
		["code:Z_FIGHTING", "Z-Fighting"],
		["code:BLOCKED_PATH", "Blocked"],
	]
	GalleryHtml.write_gallery(
		html_path,
		"Full Playthrough & 3D Geometry Audit",
		"playthrough_audit_verdicts_v1",
		filters,
		report,
		PLAYTHROUGH_GALLERY_CATS
	)
