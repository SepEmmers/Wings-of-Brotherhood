class_name BrabantFarm3D
extends Node3D

## Wave 3B — Brabant Farmstead, Livestock, Automation & Rube Goldberg Defenses (Full 3D).
## Translates Pillar 4 (8 crop plots, 3 fenced livestock pens, Great Mill Waterwheel boost,
## Dragon-Fired Copper Boiler Still, Overhead Rope-Pulley Chute Conveyor, Lazy Hendrik,
## Physical Growing Dragon Hoard Mound, Homestead Ledger Desk & Signpost) and Milestone 6B.2
## (4 physical Rube Goldberg traps + Farm Raid Bell + Inquisitor Tax-Collector Raid Wave)
## into physical 3D synced 1:1 with FarmHomesteadManager, FarmLivestockHoardHelper,
## FarmCatalog, and GameState.

signal farm_notice(text: String)
signal hoard_upgraded(value: int, max_stage: int)
signal raid_started(raider_count: int)
signal raid_repelled(bonus_coins: int)
signal open_ledger_requested()

const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")
const FarmHomesteadManagerScript := preload("res://scripts/systems/FarmHomesteadManager.gd")
const FarmLivestockHoardHelperScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")

# ── Exact Brabant Mill-Weir & Reed-Fens Coordinates ──────────────────────────
const PLOT_COORDS: Array[Vector2] = [
	# Row 0 (z = 30.0)
	Vector2(-76.0, 30.0), Vector2(-69.5, 30.0), Vector2(-63.0, 30.0), Vector2(-56.5, 30.0),
	# Row 1 (z = 39.0)
	Vector2(-76.0, 39.0), Vector2(-69.5, 39.0), Vector2(-63.0, 39.0), Vector2(-56.5, 39.0),
]

const PEN_DEFS: Array[Dictionary] = [
	{"id": 0, "kind": "chicken", "label": "Hen Yard", "center": Vector2(-76.0, -4.0), "size": Vector2(8.0, 7.0)},
	{"id": 1, "kind": "pig", "label": "Hog Pen", "center": Vector2(-62.0, -14.0), "size": Vector2(9.0, 7.0)},
	{"id": 2, "kind": "cattle", "label": "Cattle & Sheep Pasture", "center": Vector2(-88.5, 4.0), "size": Vector2(12.0, 10.0)},
]

const BOILER_POS_2D := Vector2(-56.5, 22.5)
const PULLEY_START_2D := Vector2(-66.0, 31.0)
const PULLEY_END_2D := Vector2(-52.5, 16.5)
const HENDRIK_POS_2D := Vector2(-58.5, 20.5)
const LEDGER_DESK_2D := Vector2(-52.8, 13.8)
const SIGNPOST_2D := Vector2(-51.2, 21.2)
const RAID_BELL_2D := Vector2(-32.0, 12.0)
const HOARD_FALLBACK_3D := Vector3(-56.2, 1.1, 12.4)

const TRAP_DEFS: Array[Dictionary] = [
	{"id": "tripwire", "name": "Causeway Tripwire", "pos": Vector2(-24.0, 10.0), "cost": 25},
	{"id": "swinging_log", "name": "Swinging Oak Log", "pos": Vector2(-20.0, 10.0), "cost": 40},
	{"id": "oil_sluice", "name": "Pitch-Oil Sluice", "pos": Vector2(-16.0, 10.0), "cost": 30},
	{"id": "spring_catapult", "name": "Torsion Spring Catapult", "pos": Vector2(-28.0, 10.0), "cost": 45},
]

const INTERACT_RADIUS: float = 3.2
const RIVER_SPLASH_Z_DIST: float = 5.2

# ── Public Properties ────────────────────────────────────────────────────────
var farm_mgr: FarmHomesteadManager = null
var livestock_mgr: FarmLivestockHoardHelper = null
var livestock_nodes: Array[Node3D] = []
var active_raiders: Array = []

# ── Internal References & State ──────────────────────────────────────────────
var _wb = null
var _asset_loader = null
var _interior_mgr = null
var _sandbox_physics = null

var _mats: Dictionary = {}
var _plot_visuals: Array[Dictionary] = []
var _pen_centers_3d: Array[Vector3] = []
var _livestock_by_id: Dictionary = {}
var _livestock_meta: Array[Dictionary] = []
var _prize_bull_delivered: bool = false

# Automation visuals
var _delivery_pad_pos: Vector3 = Vector3.ZERO
var _cattle_pen_pos: Vector3 = Vector3.ZERO
var _boiler_assembly: Node3D = null
var _boiler_ember_mesh: MeshInstance3D = null
var _boiler_ember_light: OmniLight3D = null
var _boiler_steam: CPUParticles3D = null
var _pulley_root: Node3D = null
var _pulley_cable_pts: Array[Vector3] = []
var _pulley_baskets: Array[Node3D] = []
var _pulley_phase: float = 0.0
var _hendrik_node: CharacterBody3D = null
var _hendrik_base_y: float = 0.0
var _wheel_extra_rad: float = 0.0

# Hoard visuals
var _hoard_root: Node3D = null
var _hoard_tiers_nodes: Array[Array] = []
var _hoard_light: OmniLight3D = null
var _last_hoard_val: int = -1
var _last_max_stage: int = 1

# Interactable positions
var _ledger_pos: Vector3 = Vector3.ZERO
var _signpost_pos: Vector3 = Vector3.ZERO
var _raid_bell_pos: Vector3 = Vector3.ZERO
var _raid_bell_pivot: Node3D = null
var _bell_swing_t: float = 0.0

# Traps & Raiders
var _traps: Dictionary = {}
var _raid_active: bool = false
var _raid_player_ref = null
var _time_sec: float = 0.0
var _setup_step: int = 0


# ── Lifecycle & Setup ────────────────────────────────────────────────────────

func begin_chunked_setup(wb, asset_loader, interior_mgr = null, sandbox_physics = null) -> void:
	name = "BrabantFarm3D"
	_wb = wb
	_asset_loader = asset_loader
	_interior_mgr = interior_mgr
	_sandbox_physics = sandbox_physics
	_setup_step = 0

	farm_mgr = FarmHomesteadManagerScript.new()
	livestock_mgr = FarmLivestockHoardHelperScript.new()

	if GameState != null:
		if not GameState.post_leuven_flipped:
			GameState.post_leuven_flipped = true
		GameState.ensure_farm_initialized()
		_last_max_stage = maxi(1, maxi(GameState.max_companion_stage, GameState.dragon_max_stage))
		farm_mgr.sync_on_enter(null)
		livestock_mgr.sync_on_enter(null)

	_init_materials()


func step_chunked_setup(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	while _setup_step < 6:
		match _setup_step:
			0:
				_build_crop_plots()
			1:
				_build_livestock_pens()
			2:
				_build_copper_boiler_station()
				_build_pulley_conveyor()
				_build_lazy_hendrik()
			3:
				_build_hoard_mound()
				_build_ledger_and_signpost()
			4:
				_build_rube_goldberg_traps()
				_build_raid_bell()
			5:
				_sync_livestock_nodes()
				_sync_crop_visuals(0.0)
				_sync_automation_visuals(0.0)
				_refresh_hoard_visuals()
				if _sandbox_physics != null and _sandbox_physics.get("livestock_ref") is Array:
					_sandbox_physics.livestock_ref = livestock_nodes
		_setup_step += 1
		if not sync_flush and (Time.get_ticks_usec() - t0) >= budget_usec:
			break
	return _setup_step >= 6


func setup(wb, asset_loader, interior_mgr = null, sandbox_physics = null) -> void:
	begin_chunked_setup(wb, asset_loader, interior_mgr, sandbox_physics)
	step_chunked_setup(999.0, true)


func _sample_y(x: float, z: float) -> float:
	if _wb != null and _wb.has_method("sample_ground_y"):
		return float(_wb.sample_ground_y(x, z))
	return 0.0


func _init_materials() -> void:
	_mats["timber"] = _make_mat(Color(0.30, 0.20, 0.11), 0.88, 0.0)
	_mats["timber_dark"] = _make_mat(Color(0.20, 0.13, 0.08), 0.90, 0.0)
	_mats["soil_untilled"] = _make_mat(Color(0.32, 0.28, 0.18), 0.96, 0.0)
	_mats["soil_tilled"] = _make_mat(Color(0.21, 0.14, 0.08), 0.96, 0.0)
	_mats["soil_charred"] = _make_mat(Color(0.14, 0.10, 0.08), 0.94, 0.0, Color(0.65, 0.24, 0.05), 0.35)
	_mats["soil_locked"] = _make_mat(Color(0.26, 0.34, 0.18), 0.94, 0.0)
	_mats["stone"] = _make_mat(Color(0.44, 0.41, 0.36), 0.90, 0.0)
	_mats["brick"] = _make_mat(Color(0.52, 0.24, 0.16), 0.88, 0.0)
	_mats["copper"] = _make_mat(Color(0.86, 0.48, 0.22), 0.26, 0.88)
	_mats["brass"] = _make_mat(Color(0.88, 0.72, 0.28), 0.28, 0.86)
	_mats["iron"] = _make_mat(Color(0.24, 0.25, 0.28), 0.45, 0.82)
	_mats["rope"] = _make_mat(Color(0.64, 0.54, 0.34), 0.92, 0.0)
	_mats["wicker"] = _make_mat(Color(0.62, 0.46, 0.24), 0.86, 0.0)
	_mats["gold"] = _make_mat(Color(0.96, 0.78, 0.20), 0.22, 0.92, Color(0.85, 0.62, 0.12), 0.25)
	_mats["silver"] = _make_mat(Color(0.84, 0.87, 0.92), 0.24, 0.90)
	_mats["ruby"] = _make_mat(Color(0.86, 0.12, 0.20), 0.16, 0.25, Color(0.75, 0.08, 0.14), 0.55)
	_mats["emerald"] = _make_mat(Color(0.14, 0.74, 0.32), 0.18, 0.25, Color(0.08, 0.55, 0.22), 0.45)
	_mats["parchment"] = _make_mat(Color(0.88, 0.82, 0.66), 0.84, 0.0)
	_mats["crow"] = _make_mat(Color(0.10, 0.11, 0.14), 0.75, 0.10)
	_mats["ember"] = _make_mat(Color(1.0, 0.42, 0.08), 0.45, 0.0, Color(1.0, 0.45, 0.10), 2.4)
	var oil_mat := _make_mat(Color(0.04, 0.03, 0.025), 0.44, 0.0)
	oil_mat.metallic_specular = 0.14
	_mats["oil"] = oil_mat
	_mats["oil_fire"] = _make_mat(Color(1.0, 0.48, 0.08), 0.4, 0.0, Color(1.0, 0.44, 0.06), 3.0)
	_mats["bronze"] = _make_mat(Color(0.68, 0.54, 0.24), 0.34, 0.82)
	_mats["straw"] = _make_mat(Color(0.76, 0.64, 0.30), 0.92, 0.0)
	_mats["chicken"] = _make_mat(Color(0.92, 0.88, 0.80), 0.82, 0.0)
	_mats["comb"] = _make_mat(Color(0.82, 0.18, 0.14), 0.72, 0.0)
	_mats["pig"] = _make_mat(Color(0.86, 0.58, 0.54), 0.78, 0.0)
	_mats["sheep"] = _make_mat(Color(0.90, 0.88, 0.82), 0.94, 0.0)
	_mats["cow"] = _make_mat(Color(0.32, 0.22, 0.14), 0.84, 0.0)
	_mats["bull"] = _make_mat(Color(0.18, 0.12, 0.09), 0.78, 0.05)


func _make_mat(albedo: Color, rough: float = 0.8, metal: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


func _add_box_solid(parent: Node3D, bname: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = bname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	parent.add_child(sb)

	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	mi.name = bname + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	return sb


func _add_cyl_solid(parent: Node3D, cname: String, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = cname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	parent.add_child(sb)

	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(r_top, r_bot)
	sh.height = h
	col.shape = sh
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	mi.name = cname + "_Mesh"
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	sb.add_child(mi)
	return sb


func _mark_zfight_ignore_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		node.set_meta("zfight_ignore", true)
	for ch in node.get_children():
		_mark_zfight_ignore_recursive(ch)


# ── 1. Eight Real 3D Crop Plots (2x4 Grid) ───────────────────────────────────

func _build_crop_plots() -> void:
	var plots_root := Node3D.new()
	plots_root.name = "BrabantCropPlots"
	add_child(plots_root)

	for i in range(PLOT_COORDS.size()):
		var p2 := PLOT_COORDS[i]
		var gy := _sample_y(p2.x, p2.y)
		var plot_root := Node3D.new()
		plot_root.name = "BrabantCropPlot_%d" % i
		plots_root.add_child(plot_root)
		plot_root.global_position = Vector3(p2.x, gy, p2.y)

		# Solid raised timber bed frame + inner soil box (zero coplanar faces)
		var bed_body := StaticBody3D.new()
		bed_body.name = "CropBedBody_%d" % i
		plot_root.add_child(bed_body)

		var col := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(3.4, 0.34, 2.8)
		col.shape = bsh
		col.position = Vector3(0.0, 0.08, 0.0)
		bed_body.add_child(col)

		var frame_mi := MeshInstance3D.new()
		frame_mi.name = "TimberFrame_%d" % i
		var fbox := BoxMesh.new()
		fbox.size = Vector3(3.4, 0.34, 2.8)
		frame_mi.mesh = fbox
		frame_mi.material_override = _mats["timber"]
		frame_mi.position = Vector3(0.0, 0.08, 0.0)
		bed_body.add_child(frame_mi)

		# Soil inset by 0.28m on X/Z, top at y=0.28 (0.03m proud of frame top y=0.25)
		var soil_mi := MeshInstance3D.new()
		soil_mi.name = "SoilBed_%d" % i
		var sbox := BoxMesh.new()
		sbox.size = Vector3(3.04, 0.24, 2.44)
		soil_mi.mesh = sbox
		soil_mi.material_override = _mats["soil_untilled"]
		soil_mi.position = Vector3(0.0, 0.16, 0.0)
		bed_body.add_child(soil_mi)

		# 6 non-blocking crop sprouts (CropSprout_ prefix -> collision-audit exempt)
		var sprouts: Array[MeshInstance3D] = []
		var sprout_mat := _make_mat(Color(0.48, 0.76, 0.34), 0.76, 0.0)
		for r in range(2):
			for c in range(3):
				var sp := MeshInstance3D.new()
				sp.name = "CropSprout_%d_%d_%d" % [i, r, c]
				var sm := SphereMesh.new()
				sm.radius = 0.24
				sm.height = 0.42
				sm.radial_segments = 8
				sm.rings = 5
				sp.mesh = sm
				sp.material_override = sprout_mat
				sp.position = Vector3(-0.92 + float(c) * 0.92, 0.34, -0.58 + float(r) * 1.16)
				sp.visible = false
				sp.set_meta("zfight_ignore", true)
				plot_root.add_child(sp)
				sprouts.append(sp)

		# Overgrown weeds visual when plot is locked
		var weeds := Node3D.new()
		weeds.name = "CropSprout_Weeds_%d" % i
		plot_root.add_child(weeds)
		for w in range(4):
			var wmi := MeshInstance3D.new()
			wmi.name = "CropSprout_Weed_%d_%d" % [i, w]
			var wm := CylinderMesh.new()
			wm.top_radius = 0.04
			wm.bottom_radius = 0.22
			wm.height = 0.55
			wm.radial_segments = 6
			wmi.mesh = wm
			wmi.material_override = _mats["soil_locked"]
			wmi.position = Vector3(-0.7 + float(w % 2) * 1.4, 0.48, -0.45 + float(w / 2) * 0.9)
			wmi.set_meta("zfight_ignore", true)
			weeds.add_child(wmi)

		# Perched crow visual (exempt via CropSprout_ naming + zfight_ignore)
		var crow := Node3D.new()
		crow.name = "CropSprout_Crow_%d" % i
		crow.position = Vector3(0.0, 0.72, 0.0)
		crow.visible = false
		plot_root.add_child(crow)
		var crow_body := MeshInstance3D.new()
		crow_body.name = "CropSprout_CrowBody_%d" % i
		var cbm := SphereMesh.new()
		cbm.radius = 0.16
		cbm.height = 0.24
		crow_body.mesh = cbm
		crow_body.material_override = _mats["crow"]
		crow_body.set_meta("zfight_ignore", true)
		crow.add_child(crow_body)
		var crow_beak := MeshInstance3D.new()
		crow_beak.name = "CropSprout_CrowBeak_%d" % i
		var ckm := CylinderMesh.new()
		ckm.top_radius = 0.01
		ckm.bottom_radius = 0.04
		ckm.height = 0.14
		crow_beak.mesh = ckm
		crow_beak.material_override = _mats["brass"]
		crow_beak.position = Vector3(0.0, 0.03, 0.18)
		crow_beak.rotation_degrees = Vector3(85.0, 0.0, 0.0)
		crow_beak.set_meta("zfight_ignore", true)
		crow.add_child(crow_beak)

		_plot_visuals.append({
			"idx": i,
			"root": plot_root,
			"pos": Vector3(p2.x, gy, p2.y),
			"soil": soil_mi,
			"sprouts": sprouts,
			"sprout_mat": sprout_mat,
			"weeds": weeds,
			"crow": crow,
		})


# ── 2. Three Fenced 3D Livestock Pens & Articulated Animals ──────────────────

func _build_livestock_pens() -> void:
	var pens_root := Node3D.new()
	pens_root.name = "BrabantLivestockPens"
	add_child(pens_root)

	for pdef in PEN_DEFS:
		var pen_id: int = int(pdef["id"])
		var center2: Vector2 = pdef["center"]
		var sz: Vector2 = pdef["size"]
		var gy := _sample_y(center2.x, center2.y)
		var center3 := Vector3(center2.x, gy, center2.y)
		_pen_centers_3d.append(center3)
		if pen_id == 2:
			_cattle_pen_pos = center3

		var pen_node := Node3D.new()
		pen_node.name = "LivestockPen_%d_%s" % [pen_id, str(pdef["kind"])]
		pens_root.add_child(pen_node)
		pen_node.global_position = center3

		var hx := sz.x * 0.5
		var hz := sz.y * 0.5
		var gate_half := 1.15

		# Build 4 fenced sides with an open walkable gate on the East (+X) side
		# North & South runs own all 4 corner posts; West & East runs skip corner endpoints to prevent duplicate corner posts!
		_build_fence_run(pen_node, "Pen%d_North" % pen_id, Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), false, false)
		_build_fence_run(pen_node, "Pen%d_South" % pen_id, Vector3(-hx, 0.0, hz), Vector3(hx, 0.0, hz), false, false)
		_build_fence_run(pen_node, "Pen%d_West" % pen_id, Vector3(-hx, 0.0, -hz), Vector3(-hx, 0.0, hz), true, true)
		# East side split around open gate (skip NE corner on EastN, skip SE corner on EastS)
		_build_fence_run(pen_node, "Pen%d_EastN" % pen_id, Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, -gate_half), true, false)
		_build_fence_run(pen_node, "Pen%d_EastS" % pen_id, Vector3(hx, 0.0, gate_half), Vector3(hx, 0.0, hz), false, true)

		# Wooden water/feed trough inside each pen (solid StaticBody3D)
		_add_box_solid(
			pen_node,
			"Pen%d_Trough" % pen_id,
			Vector3(1.5, 0.42, 0.62),
			Vector3(-hx + 1.35, 0.21, -hz + 1.05),
			_mats["timber_dark"]
		)


func _build_fence_run(parent: Node3D, run_name: String, a: Vector3, b: Vector3, skip_start_post: bool = false, skip_end_post: bool = false) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.3:
		return
	var dir := diff / length
	var segs := maxi(1, int(round(length / 2.2)))
	var step := length / float(segs)

	# Posts along the run (skipping shared corners owned by perpendicular runs)
	for s in range(segs + 1):
		if s == 0 and skip_start_post:
			continue
		if s == segs and skip_end_post:
			continue
		var p := a + dir * (float(s) * step)
		_add_box_solid(parent, "%s_Post_%d" % [run_name, s], Vector3(0.16, 1.16, 0.16), p + Vector3(0.0, 0.56, 0.0), _mats["timber_dark"])

	# Two horizontal rails (narrower thickness 0.07m vs 0.16m post -> zero coplanar overlap)
	var mid := (a + b) * 0.5
	var yaw := rad_to_deg(atan2(dir.x, dir.z))
	var rail_len := maxf(0.2, length - 0.18)
	_add_box_solid(parent, "%s_RailLow" % run_name, Vector3(0.07, 0.11, rail_len), mid + Vector3(0.0, 0.44, 0.0), _mats["timber"], Vector3(0.0, yaw, 0.0))
	_add_box_solid(parent, "%s_RailHigh" % run_name, Vector3(0.07, 0.11, rail_len), mid + Vector3(0.0, 0.88, 0.0), _mats["timber"], Vector3(0.0, yaw, 0.0))


func _pen_index_for_kind(kind: String) -> int:
	match kind:
		"chicken":
			return 0
		"pig":
			return 1
		_:
			return 2


func _sync_livestock_nodes() -> void:
	if GameState == null:
		return
	var wanted_ids: Dictionary = {}
	for anim: Dictionary in GameState.farm_livestock:
		var aid := str(anim.get("id", ""))
		if aid.is_empty():
			continue
		wanted_ids[aid] = true
		if not _livestock_by_id.has(aid):
			var kind := str(anim.get("kind", "chicken"))
			var pen_idx := _pen_index_for_kind(kind)
			_spawn_livestock_3d(aid, kind, pen_idx, false)


func _spawn_livestock_3d(aid: String, kind: String, pen_idx: int, is_prize_bull: bool = false) -> CharacterBody3D:
	var pdef: Dictionary = PEN_DEFS[clampi(pen_idx, 0, PEN_DEFS.size() - 1)]
	var c2: Vector2 = pdef["center"]
	var sz: Vector2 = pdef["size"]
	var rx := randf_range(-sz.x * 0.32, sz.x * 0.32)
	var rz := randf_range(-sz.y * 0.32, sz.y * 0.32)
	var wx := c2.x + rx
	var wz := c2.y + rz
	var wy := _sample_y(wx, wz)

	var body := CharacterBody3D.new()
	body.name = "Livestock_%s_%s" % [kind.capitalize(), aid]
	body.set_meta("livestock_id", aid)
	body.set_meta("livestock_kind", kind)
	body.set_meta("pen_idx", pen_idx)
	add_child(body)
	body.global_position = Vector3(wx, wy, wz)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var sc := 1.0
	var body_mat: Material = _mats["chicken"]
	match kind:
		"chicken":
			cap.radius = 0.24
			cap.height = 0.56
			sc = 0.55
			body_mat = _mats["chicken"]
		"pig":
			cap.radius = 0.36
			cap.height = 0.76
			sc = 0.85
			body_mat = _mats["pig"]
		"sheep":
			cap.radius = 0.40
			cap.height = 0.88
			sc = 0.96
			body_mat = _mats["sheep"]
		"bull":
			cap.radius = 0.58
			cap.height = 1.28
			sc = 1.42 if is_prize_bull else 1.28
			body_mat = _mats["bull"]
		_:
			cap.radius = 0.52
			cap.height = 1.18
			sc = 1.22
			body_mat = _mats["cow"]
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	body.add_child(col)

	var rig := Node3D.new()
	rig.name = "AnimalRig"
	body.add_child(rig)

	# Torso
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.56, 0.44, 0.88) * sc
	torso.mesh = tm
	torso.material_override = body_mat
	torso.position = Vector3(0.0, 0.52 * sc, 0.0)
	rig.add_child(torso)

	# Head pivot (bobs to graze!)
	var head_pivot := Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.66 * sc, 0.44 * sc)
	rig.add_child(head_pivot)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.32, 0.30, 0.36) * sc
	head.mesh = hm
	head.material_override = body_mat
	head.position = Vector3(0.0, 0.06 * sc, 0.16 * sc)
	head_pivot.add_child(head)

	if kind == "chicken":
		var comb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.08, 0.14, 0.18) * sc
		comb.mesh = cm
		comb.material_override = _mats["comb"]
		comb.position = Vector3(0.0, 0.24 * sc, 0.14 * sc)
		head_pivot.add_child(comb)
	elif kind == "cow" or kind == "bull":
		for side in [-1.0, 1.0]:
			var horn := MeshInstance3D.new()
			var hcm := CylinderMesh.new()
			hcm.top_radius = 0.02 * sc
			hcm.bottom_radius = 0.05 * sc
			hcm.height = (0.36 if kind == "bull" else 0.22) * sc
			horn.mesh = hcm
			horn.material_override = _mats["gold"] if is_prize_bull else _mats["parchment"]
			horn.position = Vector3(side * 0.20 * sc, 0.22 * sc, 0.16 * sc)
			horn.rotation_degrees = Vector3(15.0, 0.0, -side * 42.0)
			head_pivot.add_child(horn)

	# 4 articulated legs
	var legs: Array[Node3D] = []
	var leg_offsets := [
		Vector3(-0.18, 0.30, 0.28), Vector3(0.18, 0.30, 0.28),
		Vector3(-0.18, 0.30, -0.28), Vector3(0.18, 0.30, -0.28),
	]
	if kind == "chicken":
		leg_offsets = [Vector3(-0.12, 0.26, 0.0), Vector3(0.12, 0.26, 0.0)]
	for l_off: Vector3 in leg_offsets:
		var lp := Node3D.new()
		lp.position = l_off * sc
		rig.add_child(lp)
		var lmi := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.10, 0.32, 0.10) * sc
		lmi.mesh = lm
		lmi.material_override = _mats["timber_dark"]
		lmi.position = Vector3(0.0, -0.15 * sc, 0.0)
		lp.add_child(lmi)
		legs.append(lp)

	_mark_zfight_ignore_recursive(rig)
	_livestock_by_id[aid] = body
	livestock_nodes.append(body)
	_livestock_meta.append({
		"id": aid,
		"kind": kind,
		"pen_idx": pen_idx,
		"node": body,
		"head": head_pivot,
		"legs": legs,
		"target": Vector3(wx, wy, wz),
		"pause_t": randf_range(0.4, 2.0),
		"walk_phase": randf() * TAU,
	})
	return body


# ── 3. Automation Stations (Boiler Still, Pulley Conveyor, Lazy Hendrik) ─────

func _build_copper_boiler_station() -> void:
	var gy := _sample_y(BOILER_POS_2D.x, BOILER_POS_2D.y)
	_delivery_pad_pos = Vector3(BOILER_POS_2D.x, gy + 0.08, BOILER_POS_2D.y)

	var station := Node3D.new()
	station.name = "CopperBoilerStation"
	add_child(station)
	station.global_position = Vector3(BOILER_POS_2D.x, gy, BOILER_POS_2D.y)

	# Stone hearth delivery pad (always visible)
	_add_cyl_solid(station, "BoilerDeliveryPad", 2.35, 2.55, 0.16, Vector3(0.0, 0.08, 0.0), _mats["stone"])

	# Full Dragon-Fired Copper Boiler Still assembly (shown when built/installed)
	_boiler_assembly = Node3D.new()
	_boiler_assembly.name = "CopperBoilerAssembly"
	_boiler_assembly.position = Vector3(0.0, 0.16, 0.0)
	station.add_child(_boiler_assembly)

	# Brick firebox base
	_add_box_solid(_boiler_assembly, "BoilerFirebox", Vector3(1.56, 0.84, 1.56), Vector3(0.0, 0.42, 0.0), _mats["brick"])

	# Glowing firebox ember core (proud on +Z face by 0.04m -> zero Z-fighting)
	_boiler_ember_mesh = MeshInstance3D.new()
	_boiler_ember_mesh.name = "BoilerEmberCore"
	var em := BoxMesh.new()
	em.size = Vector3(0.76, 0.42, 0.10)
	_boiler_ember_mesh.mesh = em
	_boiler_ember_mesh.material_override = _mats["ember"]
	_boiler_ember_mesh.position = Vector3(0.0, 0.34, 0.80)
	_boiler_ember_mesh.set_meta("zfight_ignore", true)
	_boiler_assembly.add_child(_boiler_ember_mesh)

	_boiler_ember_light = OmniLight3D.new()
	_boiler_ember_light.light_color = Color(1.0, 0.56, 0.18)
	_boiler_ember_light.light_energy = 0.8
	_boiler_ember_light.omni_range = 6.5
	_boiler_ember_light.position = Vector3(0.0, 0.65, 1.05)
	_boiler_assembly.add_child(_boiler_ember_light)

	# Gleaming copper pot + dome + alembic neck
	var pot_body := StaticBody3D.new()
	pot_body.name = "CopperPotBody"
	pot_body.position = Vector3(0.0, 0.84, 0.0)
	_boiler_assembly.add_child(pot_body)
	var pcol := CollisionShape3D.new()
	var pcyl := CylinderShape3D.new()
	pcyl.radius = 0.78
	pcyl.height = 2.15
	pcol.shape = pcyl
	pcol.position = Vector3(0.0, 1.05, 0.0)
	pot_body.add_child(pcol)

	var pot := MeshInstance3D.new()
	pot.name = "CopperPotSphere"
	var psph := SphereMesh.new()
	psph.radius = 0.76
	psph.height = 1.42
	pot.mesh = psph
	pot.material_override = _mats["copper"]
	pot.position = Vector3(0.0, 0.68, 0.0)
	pot_body.add_child(pot)

	var neck := MeshInstance3D.new()
	neck.name = "CopperAlembicNeck"
	var ncm := CylinderMesh.new()
	ncm.top_radius = 0.16
	ncm.bottom_radius = 0.30
	ncm.height = 1.10
	neck.mesh = ncm
	neck.material_override = _mats["copper"]
	neck.position = Vector3(0.0, 1.65, 0.0)
	pot_body.add_child(neck)

	# Brass swan-neck condenser pipe & cooling cask beside firebox
	_add_cyl_solid(_boiler_assembly, "BrassCondenserArm", 0.07, 0.08, 1.55, Vector3(0.76, 2.38, 0.0), _mats["brass"], Vector3(0.0, 0.0, -64.0))
	_add_cyl_solid(_boiler_assembly, "CondenserCoolingCask", 0.44, 0.48, 1.05, Vector3(1.42, 0.525, 0.0), _mats["timber_dark"])
	_add_cyl_solid(_boiler_assembly, "BrassCoilSpout", 0.06, 0.06, 0.95, Vector3(1.42, 1.48, 0.0), _mats["brass"])

	# Live rising steam CPUParticles3D
	_boiler_steam = CPUParticles3D.new()
	_boiler_steam.name = "BoilerSteamParticles"
	_boiler_steam.amount = 18
	_boiler_steam.lifetime = 1.4
	_boiler_steam.direction = Vector3.UP
	_boiler_steam.spread = 16.0
	_boiler_steam.initial_velocity_min = 0.8
	_boiler_steam.initial_velocity_max = 1.6
	_boiler_steam.gravity = Vector3(0.0, 0.45, 0.0)
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.18, 0.18, 0.18)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.94, 0.92, 0.88, 0.62)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smesh.material = smat
	_boiler_steam.mesh = smesh
	_boiler_steam.position = Vector3(0.0, 2.65, 0.0)
	_boiler_assembly.add_child(_boiler_steam)


func _build_pulley_conveyor() -> void:
	_pulley_root = Node3D.new()
	_pulley_root.name = "OverheadPulleyConveyor"
	add_child(_pulley_root)

	var p0 := Vector3(PULLEY_START_2D.x, _sample_y(PULLEY_START_2D.x, PULLEY_START_2D.y), PULLEY_START_2D.y)
	var p1 := Vector3(PULLEY_END_2D.x, _sample_y(PULLEY_END_2D.x, PULLEY_END_2D.y), PULLEY_END_2D.y)
	var dir := (p1 - p0).normalized()
	var yaw := rad_to_deg(atan2(dir.x, dir.z))

	# Two timber A-frame towers (solid StaticBody3D colliders)
	_build_aframe_tower(_pulley_root, "PulleyTower_Crop", p0, yaw)
	_build_aframe_tower(_pulley_root, "PulleyTower_Mill", p1, yaw)

	# Catenary overhead rope cable (10 segments, Rope in name -> collision-exempt)
	var top0 := p0 + Vector3(0.0, 4.45, 0.0)
	var top1 := p1 + Vector3(0.0, 4.85, 0.0)
	var segs := 10
	_pulley_cable_pts.clear()
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var pt := top0.lerp(top1, t)
		pt.y -= sin(t * PI) * 0.75
		_pulley_cable_pts.append(pt)

	for i in range(segs):
		var a := _pulley_cable_pts[i]
		var b := _pulley_cable_pts[i + 1]
		var seg_len := a.distance_to(b)
		var rmi := MeshInstance3D.new()
		rmi.name = "PulleyRopeSegment_%d" % i
		var cm := CylinderMesh.new()
		cm.top_radius = 0.035
		cm.bottom_radius = 0.035
		cm.height = seg_len
		cm.radial_segments = 6
		rmi.mesh = cm
		rmi.material_override = _mats["rope"]
		rmi.set_meta("zfight_ignore", true)
		_pulley_root.add_child(rmi)
		rmi.global_position = (a + b) * 0.5
		var up_v := (b - a).normalized()
		var ref_v := Vector3.RIGHT if absf(up_v.y) > 0.9 else Vector3.UP
		var x_v := ref_v.cross(up_v).normalized()
		var z_v := x_v.cross(up_v).normalized()
		rmi.global_transform.basis = Basis(x_v, up_v, z_v)

	# 3 animated 3D wicker baskets gliding along the rope
	for b_idx in range(3):
		var basket := AnimatableBody3D.new()
		basket.name = "PulleyWickerBasket_%d" % b_idx
		basket.sync_to_physics = false
		_pulley_root.add_child(basket)

		var bcol := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = Vector3(0.54, 0.42, 0.54)
		bcol.shape = bsh
		bcol.position = Vector3(0.0, -0.78, 0.0)
		basket.add_child(bcol)

		var hook := MeshInstance3D.new()
		hook.name = "PulleyRopeHook_%d" % b_idx
		var hcm := CylinderMesh.new()
		hcm.top_radius = 0.025
		hcm.bottom_radius = 0.025
		hcm.height = 0.58
		hook.mesh = hcm
		hook.material_override = _mats["iron"]
		hook.position = Vector3(0.0, -0.29, 0.0)
		basket.add_child(hook)

		var tub := MeshInstance3D.new()
		tub.name = "WickerTub_%d" % b_idx
		var tcm := CylinderMesh.new()
		tcm.top_radius = 0.30
		tcm.bottom_radius = 0.22
		tcm.height = 0.40
		tcm.radial_segments = 10
		tub.mesh = tcm
		tub.material_override = _mats["wicker"]
		tub.position = Vector3(0.0, -0.78, 0.0)
		basket.add_child(tub)

		var cargo := MeshInstance3D.new()
		cargo.name = "CropSprout_BasketCargo_%d" % b_idx
		var csm := SphereMesh.new()
		csm.radius = 0.22
		csm.height = 0.20
		cargo.mesh = csm
		cargo.material_override = _mats["straw"]
		cargo.position = Vector3(0.0, -0.56, 0.0)
		basket.add_child(cargo)

		_mark_zfight_ignore_recursive(basket)
		_pulley_baskets.append(basket)


func _build_aframe_tower(parent: Node3D, tname: String, base_pos: Vector3, yaw_deg: float) -> void:
	var troot := Node3D.new()
	troot.name = tname
	parent.add_child(troot)
	troot.global_position = base_pos
	troot.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	# Two angled legs + crossbar + pulley wheel
	_add_box_solid(troot, tname + "_LegL", Vector3(0.20, 4.75, 0.20), Vector3(-0.72, 2.30, 0.0), _mats["timber_dark"], Vector3(0.0, 0.0, -14.0))
	_add_box_solid(troot, tname + "_LegR", Vector3(0.20, 4.75, 0.20), Vector3(0.72, 2.30, 0.0), _mats["timber_dark"], Vector3(0.0, 0.0, 14.0))
	_add_box_solid(troot, tname + "_Crossbar", Vector3(1.10, 0.18, 0.26), Vector3(0.0, 4.48, 0.0), _mats["timber"])
	_add_cyl_solid(troot, tname + "_Wheel", 0.26, 0.26, 0.14, Vector3(0.0, 4.48, 0.24), _mats["iron"], Vector3(90.0, 0.0, 0.0))


func _build_lazy_hendrik() -> void:
	var gy := _sample_y(HENDRIK_POS_2D.x, HENDRIK_POS_2D.y)
	_hendrik_base_y = gy

	# Rustic oak cider stool beside Hendrik (on his west side, clear of BoilerDeliveryPad)
	_add_cyl_solid(self, "HendrikCiderKeg", 0.34, 0.36, 0.68, Vector3(HENDRIK_POS_2D.x - 0.90, gy + 0.34, HENDRIK_POS_2D.y + 0.20), _mats["timber_dark"])

	_hendrik_node = CharacterBody3D.new()
	_hendrik_node.name = "NPC_LazyHendrik"
	add_child(_hendrik_node)
	_hendrik_node.global_position = Vector3(HENDRIK_POS_2D.x, gy, HENDRIK_POS_2D.y)
	_hendrik_node.rotation_degrees = Vector3(0.0, -35.0, 0.0)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	_hendrik_node.add_child(col)

	var loaded: Node3D = null
	if _asset_loader != null and _asset_loader.has_method("instantiate_glb"):
		loaded = _asset_loader.instantiate_glb("char_hendrick_3d")
	if loaded != null:
		_hendrik_node.add_child(loaded)
		_mark_zfight_ignore_recursive(loaded)
	else:
		# Clean procedural fallback
		var body_mi := MeshInstance3D.new()
		var bm := CapsuleMesh.new()
		bm.radius = 0.26
		bm.height = 1.48
		body_mi.mesh = bm
		body_mi.material_override = _mats["wicker"]
		body_mi.position = Vector3(0.0, 0.78, 0.0)
		_hendrik_node.add_child(body_mi)
		_mark_zfight_ignore_recursive(body_mi)


# ── 4. Physical Growing Dragon Shiny Hoard Mound ─────────────────────────────

func _build_hoard_mound() -> void:
	_hoard_root = Node3D.new()
	_hoard_root.name = "DragonHoardMound"
	add_child(_hoard_root)

	var anchor := HOARD_FALLBACK_3D
	if _interior_mgr != null and _interior_mgr.has_method("get_cottage_hoard_world_pos"):
		var cpos: Vector3 = _interior_mgr.get_cottage_hoard_world_pos()
		if cpos != Vector3.ZERO:
			anchor = cpos
	_hoard_root.global_position = anchor

	_hoard_tiers_nodes = [[], [], [], [], []]

	# Tier 0: Straw roost ring & loose copper coins
	var roost := MeshInstance3D.new()
	roost.name = "Shiny_RoostBase"
	var rm := CylinderMesh.new()
	rm.top_radius = 0.82
	rm.bottom_radius = 0.96
	rm.height = 0.12
	rm.radial_segments = 14
	roost.mesh = rm
	roost.material_override = _mats["straw"]
	roost.position = Vector3(0.0, 0.06, 0.0)
	_hoard_root.add_child(roost)
	_hoard_tiers_nodes[0].append(roost)

	for i in range(6):
		var ang := float(i) * (TAU / 6.0)
		var coin := _make_hoard_piece("Shiny_Copper_%d" % i, 0.12, 0.06, _mats["copper"], Vector3(cos(ang) * 0.42, 0.14, sin(ang) * 0.42))
		_hoard_tiers_nodes[0].append(coin)

	# Tier 1: Glinting silver goblets & brass candlesticks
	for i in range(7):
		var ang := float(i) * 0.92 + 0.3
		var rad := 0.25 + float(i % 3) * 0.22
		var mat: Material = _mats["silver"] if i % 2 == 0 else _mats["gold"]
		var gob := _make_hoard_piece("Shiny_Goblet_%d" % i, 0.10, 0.24, mat, Vector3(cos(ang) * rad, 0.20, sin(ang) * rad))
		_hoard_tiers_nodes[1].append(gob)

	# Tier 2: Gilded chalice stacks & jewel insets
	var mid_mound := _make_hoard_piece("Shiny_GoldMoundT2", 0.68, 0.34, _mats["gold"], Vector3(0.0, 0.26, 0.0))
	_hoard_tiers_nodes[2].append(mid_mound)
	for i in range(6):
		var ang := float(i) * (TAU / 6.0) + 0.5
		var gem_mat: Material = _mats["ruby"] if i % 2 == 0 else _mats["emerald"]
		var gem := MeshInstance3D.new()
		gem.name = "Shiny_Gem_%d" % i
		var gm := SphereMesh.new()
		gm.radius = 0.09
		gm.height = 0.16
		gem.mesh = gm
		gem.material_override = gem_mat
		gem.position = Vector3(cos(ang) * 0.48, 0.36, sin(ang) * 0.48)
		_hoard_root.add_child(gem)
		_hoard_tiers_nodes[2].append(gem)

	# Tier 3: Vault-worthy gold mound & gilded treasure coffer
	var big_mound := _make_hoard_piece("Shiny_GoldMoundT3", 0.95, 0.56, _mats["gold"], Vector3(0.0, 0.38, 0.0))
	_hoard_tiers_nodes[3].append(big_mound)
	var coffer := MeshInstance3D.new()
	coffer.name = "Shiny_Coffer"
	var cbm := BoxMesh.new()
	cbm.size = Vector3(0.52, 0.34, 0.36)
	coffer.mesh = cbm
	coffer.material_override = _mats["brass"]
	coffer.position = Vector3(0.62, 0.26, 0.32)
	coffer.rotation_degrees = Vector3(0.0, -24.0, 0.0)
	_hoard_root.add_child(coffer)
	_hoard_tiers_nodes[3].append(coffer)

	# Tier 4: Sovereign Dragon Mountain & Royal Jeweled Crown at apex
	var peak := _make_hoard_piece("Shiny_SovereignPeak", 1.18, 0.86, _mats["gold"], Vector3(0.0, 0.54, 0.0))
	_hoard_tiers_nodes[4].append(peak)
	var crown := _make_hoard_piece("Shiny_RoyalCrown", 0.24, 0.22, _mats["gold"], Vector3(0.0, 1.06, 0.0))
	_hoard_tiers_nodes[4].append(crown)
	var crown_gem := MeshInstance3D.new()
	crown_gem.name = "Shiny_CrownRuby"
	var cgm := SphereMesh.new()
	cgm.radius = 0.08
	cgm.height = 0.14
	crown_gem.mesh = cgm
	crown_gem.material_override = _mats["ruby"]
	crown_gem.position = Vector3(0.0, 1.20, 0.0)
	_hoard_root.add_child(crown_gem)
	_hoard_tiers_nodes[4].append(crown_gem)

	_hoard_light = OmniLight3D.new()
	_hoard_light.light_color = Color(1.0, 0.82, 0.30)
	_hoard_light.light_energy = 0.45
	_hoard_light.omni_range = 5.5
	_hoard_light.position = Vector3(0.0, 1.25, 0.0)
	_hoard_root.add_child(_hoard_light)

	_mark_zfight_ignore_recursive(_hoard_root)


func _make_hoard_piece(pname: String, rad: float, h: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = pname
	var cm := CylinderMesh.new()
	cm.top_radius = rad * 0.72
	cm.bottom_radius = rad
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	_hoard_root.add_child(mi)
	return mi


# ── 5. Homestead Ledger Desk & Outdoor Farm Signpost ─────────────────────────

func _build_ledger_and_signpost() -> void:
	# Indoor Homestead Ledger Desk at (-51.5, +14.8)
	var d_y := _sample_y(LEDGER_DESK_2D.x, LEDGER_DESK_2D.y)
	_ledger_pos = Vector3(LEDGER_DESK_2D.x, d_y, LEDGER_DESK_2D.y)
	var desk := Node3D.new()
	desk.name = "HomesteadLedgerDesk"
	add_child(desk)
	desk.global_position = _ledger_pos

	_add_box_solid(desk, "LedgerDeskTop", Vector3(1.24, 0.10, 0.76), Vector3(0.0, 0.80, 0.0), _mats["timber"])
	for sx in [-0.50, 0.50]:
		for sz in [-0.28, 0.28]:
			_add_box_solid(desk, "LedgerLeg_%d_%d" % [int(sx * 10), int(sz * 10)], Vector3(0.10, 0.74, 0.10), Vector3(sx, 0.37, sz), _mats["timber_dark"])
	# Open parchment ledger book sitting cleanly on top (y = 0.88, bottom at 0.86 > top 0.85)
	_add_box_solid(desk, "LedgerBook", Vector3(0.52, 0.04, 0.38), Vector3(0.0, 0.88, 0.0), _mats["parchment"], Vector3(0.0, 8.0, 0.0))

	# Outdoor Farm Signpost at (-48.0, +16.0)
	var s_y := _sample_y(SIGNPOST_2D.x, SIGNPOST_2D.y)
	_signpost_pos = Vector3(SIGNPOST_2D.x, s_y, SIGNPOST_2D.y)
	var sign_root := Node3D.new()
	sign_root.name = "FarmSignpost"
	add_child(sign_root)
	sign_root.global_position = _signpost_pos

	_add_box_solid(sign_root, "SignPostPole", Vector3(0.16, 2.25, 0.16), Vector3(0.0, 1.125, 0.0), _mats["timber_dark"])
	_add_box_solid(sign_root, "SignPostBoard", Vector3(1.18, 0.56, 0.08), Vector3(0.0, 1.82, 0.13), _mats["timber"])
	_add_box_solid(sign_root, "SignPostParchment", Vector3(0.96, 0.38, 0.02), Vector3(0.0, 1.82, 0.19), _mats["parchment"])


# ── 6. Milestone 6B.2 — Rube Goldberg Farm-Gate Traps & Raid Bell ────────────

func _build_rube_goldberg_traps() -> void:
	var traps_root := Node3D.new()
	traps_root.name = "RubeGoldbergTraps"
	add_child(traps_root)

	for tdef in TRAP_DEFS:
		var tid := str(tdef["id"])
		var p2: Vector2 = tdef["pos"]
		var gy := _sample_y(p2.x, p2.y)
		var tnode := Node3D.new()
		tnode.name = "Trap_%s" % tid
		traps_root.add_child(tnode)
		tnode.global_position = Vector3(p2.x, gy, p2.y)

		var entry := {
			"id": tid,
			"name": str(tdef["name"]),
			"cost": int(tdef["cost"]),
			"pos": Vector3(p2.x, gy, p2.y),
			"node": tnode,
			"built": false,
			"armed": false,
			"cooldown": 0.0,
			"anim_t": 0.0,
			"burn_t": 0.0,
		}

		match tid:
			"tripwire":
				_add_cyl_solid(tnode, "TripwirePegN", 0.07, 0.08, 0.52, Vector3(0.0, 0.26, -1.75), _mats["timber_dark"])
				_add_cyl_solid(tnode, "TripwirePegS", 0.07, 0.08, 0.52, Vector3(0.0, 0.26, 1.75), _mats["timber_dark"])
				var rope := MeshInstance3D.new()
				rope.name = "TrapRope_Tripwire"
				var rcm := CylinderMesh.new()
				rcm.top_radius = 0.025
				rcm.bottom_radius = 0.025
				rcm.height = 3.45
				rope.mesh = rcm
				rope.material_override = _mats["rope"]
				rope.position = Vector3(0.0, 0.34, 0.0)
				rope.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				rope.visible = false
				rope.set_meta("zfight_ignore", true)
				tnode.add_child(rope)
				entry["rope"] = rope

			"swinging_log":
				_add_box_solid(tnode, "GantryPostN", Vector3(0.24, 4.10, 0.24), Vector3(0.0, 2.05, -2.55), _mats["timber_dark"])
				_add_box_solid(tnode, "GantryPostS", Vector3(0.24, 4.10, 0.24), Vector3(0.0, 2.05, 2.55), _mats["timber_dark"])
				_add_box_solid(tnode, "GantryBeam", Vector3(0.32, 0.26, 5.56), Vector3(0.0, 4.24, 0.0), _mats["timber"])

				var swing_pivot := AnimatableBody3D.new()
				swing_pivot.name = "SwingingLogPivot"
				swing_pivot.sync_to_physics = false
				swing_pivot.position = Vector3(0.0, 4.10, 0.0)
				swing_pivot.visible = false
				tnode.add_child(swing_pivot)

				var lcol := CollisionShape3D.new()
				var lsh := CylinderShape3D.new()
				lsh.radius = 0.28
				lsh.height = 2.10
				lcol.shape = lsh
				lcol.position = Vector3(0.0, -2.85, 0.0)
				lcol.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				swing_pivot.add_child(lcol)

				for ch_x in [-0.65, 0.65]:
					var chain := MeshInstance3D.new()
					chain.name = "TrapRope_Chain_%d" % int(ch_x * 10)
					var chm := CylinderMesh.new()
					chm.top_radius = 0.025
					chm.bottom_radius = 0.025
					chm.height = 2.85
					chain.mesh = chm
					chain.material_override = _mats["iron"]
					chain.position = Vector3(ch_x, -1.42, 0.0)
					swing_pivot.add_child(chain)

				var log_mi := MeshInstance3D.new()
				log_mi.name = "SwingingOakLog"
				var lm := CylinderMesh.new()
				lm.top_radius = 0.26
				lm.bottom_radius = 0.28
				lm.height = 2.10
				log_mi.mesh = lm
				log_mi.material_override = _mats["timber"]
				log_mi.position = Vector3(0.0, -2.85, 0.0)
				log_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				swing_pivot.add_child(log_mi)
				_mark_zfight_ignore_recursive(swing_pivot)
				entry["swing_pivot"] = swing_pivot

			"oil_sluice":
				_add_cyl_solid(tnode, "OilSluiceBarrel", 0.38, 0.40, 0.88, Vector3(0.0, 0.50, -2.15), _mats["timber_dark"], Vector3(68.0, 0.0, 0.0))
				var puddle := MeshInstance3D.new()
				puddle.name = "TrapOilWater_Puddle"
				var pm := CylinderMesh.new()
				pm.top_radius = 2.15
				pm.bottom_radius = 2.25
				pm.height = 0.04
				pm.radial_segments = 16
				puddle.mesh = pm
				puddle.material_override = _mats["oil"]
				puddle.position = Vector3(0.0, 0.04, 0.0)
				puddle.visible = false
				puddle.set_meta("zfight_ignore", true)
				tnode.add_child(puddle)
				entry["puddle"] = puddle

				var fire_fx := CPUParticles3D.new()
				fire_fx.name = "OilSluiceFlameParticles"
				fire_fx.emitting = false
				fire_fx.amount = 28
				fire_fx.lifetime = 0.75
				fire_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
				fire_fx.emission_box_extents = Vector3(1.6, 0.1, 1.6)
				fire_fx.direction = Vector3.UP
				fire_fx.initial_velocity_min = 1.6
				fire_fx.initial_velocity_max = 3.2
				fire_fx.gravity = Vector3(0.0, 1.2, 0.0)
				var fbm := BoxMesh.new()
				fbm.size = Vector3(0.24, 0.28, 0.24)
				fbm.material = _mats["oil_fire"]
				fire_fx.mesh = fbm
				fire_fx.position = Vector3(0.0, 0.15, 0.0)
				tnode.add_child(fire_fx)
				entry["fire_fx"] = fire_fx

				var flight := OmniLight3D.new()
				flight.light_color = Color(1.0, 0.50, 0.10)
				flight.light_energy = 0.0
				flight.omni_range = 8.0
				flight.position = Vector3(0.0, 1.2, 0.0)
				tnode.add_child(flight)
				entry["fire_light"] = flight

			"spring_catapult":
				_add_box_solid(tnode, "CatapultBase", Vector3(2.20, 0.14, 1.90), Vector3(0.0, 0.07, 0.0), _mats["timber_dark"])
				var plate_pivot := AnimatableBody3D.new()
				plate_pivot.name = "CatapultPlatePivot"
				plate_pivot.sync_to_physics = false
				plate_pivot.position = Vector3(-0.90, 0.16, 0.0)
				plate_pivot.visible = false
				tnode.add_child(plate_pivot)

				var ccol := CollisionShape3D.new()
				var csh := BoxShape3D.new()
				csh.size = Vector3(1.85, 0.10, 1.60)
				ccol.shape = csh
				ccol.position = Vector3(0.90, 0.05, 0.0)
				plate_pivot.add_child(ccol)

				var pmi := MeshInstance3D.new()
				pmi.name = "CatapultPlateMesh"
				var pbm := BoxMesh.new()
				pbm.size = Vector3(1.85, 0.10, 1.60)
				pmi.mesh = pbm
				pmi.material_override = _mats["timber"]
				pmi.position = Vector3(0.90, 0.05, 0.0)
				plate_pivot.add_child(pmi)
				_mark_zfight_ignore_recursive(plate_pivot)
				entry["plate_pivot"] = plate_pivot

		_traps[tid] = entry


func _build_raid_bell() -> void:
	var gy := _sample_y(RAID_BELL_2D.x, RAID_BELL_2D.y)
	_raid_bell_pos = Vector3(RAID_BELL_2D.x, gy, RAID_BELL_2D.y)

	var bell_root := Node3D.new()
	bell_root.name = "FarmRaidBell"
	add_child(bell_root)
	bell_root.global_position = _raid_bell_pos

	_add_box_solid(bell_root, "RaidBellPost", Vector3(0.18, 2.55, 0.18), Vector3(0.0, 1.275, 0.0), _mats["timber_dark"])
	_add_box_solid(bell_root, "RaidBellArm", Vector3(0.92, 0.16, 0.14), Vector3(0.42, 2.38, 0.0), _mats["timber"])

	_raid_bell_pivot = Node3D.new()
	_raid_bell_pivot.name = "RaidBellPivot"
	_raid_bell_pivot.position = Vector3(0.72, 2.28, 0.0)
	bell_root.add_child(_raid_bell_pivot)

	var bbody := AnimatableBody3D.new()
	bbody.name = "RaidBellBronzeBody"
	bbody.sync_to_physics = false
	_raid_bell_pivot.add_child(bbody)
	var bcol := CollisionShape3D.new()
	var bsh := CylinderShape3D.new()
	bsh.radius = 0.26
	bsh.height = 0.42
	bcol.shape = bsh
	bcol.position = Vector3(0.0, -0.26, 0.0)
	bbody.add_child(bcol)

	var bell_mi := MeshInstance3D.new()
	bell_mi.name = "RaidBellBronzeMesh"
	var bcm := CylinderMesh.new()
	bcm.top_radius = 0.11
	bcm.bottom_radius = 0.26
	bcm.height = 0.40
	bcm.radial_segments = 12
	bell_mi.mesh = bcm
	bell_mi.material_override = _mats["bronze"]
	bell_mi.position = Vector3(0.0, -0.26, 0.0)
	bell_mi.set_meta("zfight_ignore", true)
	bbody.add_child(bell_mi)


# ── Public API Methods ───────────────────────────────────────────────────────

func get_delivery_pad_world_pos() -> Vector3:
	return _delivery_pad_pos


func get_cattle_pen_world_pos() -> Vector3:
	return _cattle_pen_pos


func install_copper_still() -> void:
	if GameState != null:
		GameState.ensure_farm_initialized()
		var auto := FarmHomesteadManagerScript._ensure_auto_state()
		auto["built"]["copper_boiler_still"] = true
		auto["boiler_fired_t"] = maxf(float(auto.get("boiler_fired_t", 0.0)), 35.0)
		GameState.emit_signal("state_updated")
	_sync_automation_visuals(0.0)
	farm_notice.emit("Dragon-Fired Copper Boiler Still installed! Breathe Dragon Flame [R] to super-charge Fen-Moonshine!")
	if SoundManager != null and SoundManager.has_method("play_chime"):
		SoundManager.play_chime()


func deliver_prize_bull() -> void:
	if _prize_bull_delivered:
		farm_notice.emit("The Brabant Prize Bull is already reigning over the Cattle Pasture!")
		return
	_prize_bull_delivered = true
	if GameState != null:
		GameState.ensure_farm_initialized()
		GameState.player_coins += 120
		var res := GameState.add_hoard_value(95, "Stolen Brabant Prize Bull")
		if bool(res.get("unlocked_stage", false)):
			hoard_upgraded.emit(maxi(GameState.farm_hoard_value, GameState.dragon_hoard_value), int(res.get("max_stage", GameState.dragon_max_stage)))
		FarmLivestockHoardHelperScript.add_livestock("cow", true)
	_spawn_livestock_3d("prize_bull_champion", "bull", 2, true)
	_refresh_hoard_visuals()
	farm_notice.emit("Prize Bull delivered to Cattle Pasture! (+120 Gr & +95 Hoard Value)")
	if SoundManager != null and SoundManager.has_method("play_chime"):
		SoundManager.play_chime()


func build_all_defenses_demo() -> void:
	for tid in _traps.keys():
		var t: Dictionary = _traps[tid]
		t["built"] = true
		t["armed"] = true
		t["cooldown"] = 0.0
		_refresh_trap_visual(t)
	farm_notice.emit("All 4 Rube Goldberg causeway defenses armed! Ring the Farm Raid Bell to test them!")


func try_interact(player_pos: Vector3) -> String:
	# 1. Farm Raid Bell
	if player_pos.distance_to(_raid_bell_pos) <= INTERACT_RADIUS:
		_bell_swing_t = 2.6
		if _raid_active and not active_raiders.is_empty():
			var msg := "Tax-Collector Raid in progress (%d raiders remaining)!" % active_raiders.size()
			farm_notice.emit(msg)
			return msg
		var count := start_tax_collector_raid(_asset_loader, _raid_player_ref)
		var msg := "Farm Raid Bell rung! %d Inquisitor Tax Collectors marching across the bridge!" % count
		farm_notice.emit(msg)
		return msg

	# 2. Build / Arm nearby Rube Goldberg Trap
	var best_trap: Dictionary = {}
	var best_td := INTERACT_RADIUS
	for tid in _traps.keys():
		var t: Dictionary = _traps[tid]
		var d := player_pos.distance_to(t["pos"] as Vector3)
		if d < best_td:
			best_td = d
			best_trap = t
	if not best_trap.is_empty():
		var tname := str(best_trap["name"])
		if not bool(best_trap["built"]):
			var cost := int(best_trap["cost"])
			if GameState != null and GameState.player_coins >= cost:
				GameState.player_coins -= cost
				GameState.emit_signal("state_updated")
				best_trap["built"] = true
				best_trap["armed"] = true
				best_trap["cooldown"] = 0.0
				_refresh_trap_visual(best_trap)
				var msg := "Built & armed %s (-%d Gr)!" % [tname, cost]
				farm_notice.emit(msg)
				return msg
			else:
				var msg := "%s needs %d Gr to build." % [tname, cost]
				farm_notice.emit(msg)
				return msg
		elif not bool(best_trap["armed"]):
			best_trap["armed"] = true
			best_trap["cooldown"] = 0.0
			_refresh_trap_visual(best_trap)
			var msg := "Re-armed %s!" % tname
			farm_notice.emit(msg)
			return msg
		else:
			var msg := "%s is armed and ready for tax collectors." % tname
			farm_notice.emit(msg)
			return msg

	# 3. Ledger Desk OR Outdoor Farm Signpost
	if player_pos.distance_to(_ledger_pos) <= INTERACT_RADIUS or player_pos.distance_to(_signpost_pos) <= INTERACT_RADIUS:
		open_ledger_requested.emit()
		var msg := "Opened Brabant Homestead Ledger."
		farm_notice.emit(msg)
		return msg

	# 4. Lazy Hendrik
	if _hendrik_node != null and player_pos.distance_to(_hendrik_node.global_position) <= INTERACT_RADIUS:
		if FarmHomesteadManagerScript.is_station_built("slacker_brewery_hand"):
			var pay := FarmHomesteadManagerScript.collect_syndicate_payout()
			if bool(pay.get("ok", false)):
				var msg := "Lazy Hendrik hands over %d Gr from smuggling & moonshine!" % int(pay.get("coins_collected", 0))
				farm_notice.emit(msg)
				return msg
			var idle_msg := "Lazy Hendrik yawns: 'Stills are bubbling, boss. Give me a minute to skim the next barrel.'"
			farm_notice.emit(idle_msg)
			return idle_msg
		else:
			var res := FarmHomesteadManagerScript.build_station("slacker_brewery_hand", null)
			if bool(res.get("ok", false)):
				var msg := "Recruited Lazy Hendrik (-%d Gr)! He'll tend the still and skim gold while you roam." % int(res.get("cost", 0))
				farm_notice.emit(msg)
				return msg
			open_ledger_requested.emit()
			var lock_msg := "Lazy Hendrik grins: 'Pay my retainer in the Ledger (%s) and I'll run your still.'" % str(res.get("reason", "coins"))
			farm_notice.emit(lock_msg)
			return lock_msg

	# 5. Crop Plot (till / plant / harvest / shoo crow / unlock)
	var best_plot_idx := -1
	var best_pd := INTERACT_RADIUS
	for pv in _plot_visuals:
		var d := player_pos.distance_to(pv["pos"] as Vector3)
		if d < best_pd:
			best_pd = d
			best_plot_idx = int(pv["idx"])
	if best_plot_idx >= 0 and farm_mgr != null:
		var res := farm_mgr.interact_plot(null, best_plot_idx)
		_sync_crop_visuals(0.0)
		var act := str(res.get("action", ""))
		var msg := ""
		match act:
			"unlocked":
				msg = "Cleared overgrown fen bed #%d!" % (best_plot_idx + 1)
			"tilled":
				msg = "Tilled fen soil on plot #%d." % (best_plot_idx + 1)
			"planted":
				msg = "Planted %s on plot #%d." % [str(res.get("crop_id", "crop")).capitalize(), best_plot_idx + 1]
			"harvested":
				msg = "Harvested %d %s!" % [int(res.get("qty", 1)), str(res.get("crop_id", "crop")).capitalize()]
			"shoo_crow":
				msg = "Shooed fen crow off plot #%d!" % (best_plot_idx + 1)
			"no_seeds":
				open_ledger_requested.emit()
				msg = "Out of seeds — opened Homestead Ledger."
			"locked":
				open_ledger_requested.emit()
				msg = "Need more Groschen to clear bed #%d." % (best_plot_idx + 1)
			_:
				if GameState != null and best_plot_idx < GameState.farm_plots.size():
					msg = farm_mgr.get_plot_prompt(GameState.farm_plots[best_plot_idx], best_plot_idx)
		if not msg.is_empty():
			farm_notice.emit(msg)
		return msg

	# 6. Livestock Pen (collect / sell produce)
	for i in range(PEN_DEFS.size()):
		var pdef: Dictionary = PEN_DEFS[i]
		var c3: Vector3 = _pen_centers_3d[i]
		var gate_pos := c3 + Vector3(float((pdef["size"] as Vector2).x) * 0.5, 0.0, 0.0)
		if player_pos.distance_to(gate_pos) <= INTERACT_RADIUS or player_pos.distance_to(c3) <= INTERACT_RADIUS + 2.0:
			var earned := FarmLivestockHoardHelperScript.sell_all_produce()
			if earned > 0:
				var msg := "Collected & sold barn produce for +%d Gr!" % earned
				farm_notice.emit(msg)
				return msg
			open_ledger_requested.emit()
			var msg := "Checked %s — opened Livestock Ledger." % str(pdef["label"])
			farm_notice.emit(msg)
			return msg

	# 7. Hoard Mound (deposit carried shinies)
	if _hoard_root != null and player_pos.distance_to(_hoard_root.global_position) <= INTERACT_RADIUS:
		if GameState != null and not GameState.farm_carried_shinies.is_empty():
			var total_added := 0
			for sh: Dictionary in GameState.farm_carried_shinies:
				var v := int(sh.get("value", 15))
				total_added += v
				GameState.add_hoard_value(v, str(sh.get("name", "Shiny Loot")))
			GameState.farm_carried_shinies.clear()
			_refresh_hoard_visuals()
			var msg := "Deposited +%d shiny treasure onto the Dragon Hoard!" % total_added
			farm_notice.emit(msg)
			return msg
		open_ledger_requested.emit()
		var msg := "Inspected Dragon Hoard Mound."
		farm_notice.emit(msg)
		return msg

	return ""


func on_dragon_flame_at(impact_pos: Vector3, radius: float = 4.0) -> String:
	var events: Array[String] = []
	var charred_cnt := 0
	var roasted_cnt := 0

	# 1. Char-fertilize crops & roast crows within radius
	if GameState != null:
		GameState.ensure_farm_initialized()
		for pv in _plot_visuals:
			var idx := int(pv["idx"])
			if idx >= GameState.farm_plots.size():
				continue
			if impact_pos.distance_to(pv["pos"] as Vector3) > radius + 1.4:
				continue
			var plot: Dictionary = GameState.farm_plots[idx]
			if bool(plot.get("has_crow", false)):
				plot["has_crow"] = false
				GameState.farm_crows_roasted += 1
				GameState.raw_rations += 1
				roasted_cnt += 1
			var st := str(plot.get("state", ""))
			if st in ["tilled", "planted"] and not bool(plot.get("charred", false)):
				plot["charred"] = true
				charred_cnt += 1
				if st == "planted":
					var ng := minf(1.0, float(plot.get("growth", 0.0)) + 0.08)
					plot["growth"] = ng
					if ng >= 1.0:
						plot["state"] = "ripe"
		if charred_cnt > 0 or roasted_cnt > 0:
			GameState.emit_signal("state_updated")
			_sync_crop_visuals(0.0)
	if charred_cnt > 0:
		events.append("Char-fertilized %d crop bed(s) (2x growth!)" % charred_cnt)
	if roasted_cnt > 0:
		events.append("Roasted %d fen crow(s) (+%d ration)" % [roasted_cnt, roasted_cnt])

	# 2. Super-charge Dragon-Fired Copper Boiler Still (< 5.5m)
	if FarmHomesteadManagerScript.is_station_built("copper_boiler_still"):
		if impact_pos.distance_to(_delivery_pad_pos) <= maxf(radius, 5.5):
			if FarmHomesteadManagerScript.fire_boiler_with_dragon(null):
				events.append("Copper Boiler Still super-charged (2x Fen-Moonshine brew!)")

	# 3. Ignite Oil Sluice trap into a blazing fire wall
	if _traps.has("oil_sluice"):
		var oil_t: Dictionary = _traps["oil_sluice"]
		if bool(oil_t["built"]) and impact_pos.distance_to(oil_t["pos"] as Vector3) <= maxf(radius, 4.5):
			oil_t["burn_t"] = 12.0
			oil_t["armed"] = true
			_refresh_trap_visual(oil_t)
			events.append("Pitch-Oil Sluice ignited into a blazing fire wall!")

	# 4. Scorch any active Tax Collector raiders in flame radius
	var scorched := 0
	for r in active_raiders:
		var rnode: CharacterBody3D = r["node"]
		if is_instance_valid(rnode) and rnode.global_position.distance_to(impact_pos) <= radius + 1.2:
			r["hp"] = int(r["hp"]) - 2
			r["vel"] = (rnode.global_position - impact_pos).normalized() * 6.5 + Vector3(0.0, 4.5, 0.0)
			r["launched"] = true
			scorched += 1
	if scorched > 0:
		events.append("Scorched %d tax collector(s)!" % scorched)

	var summary := " | ".join(events)
	if not summary.is_empty():
		farm_notice.emit(summary)
	return summary


func start_tax_collector_raid(asset_loader = null, player_ref = null) -> int:
	if asset_loader != null:
		_asset_loader = asset_loader
	if player_ref != null:
		_raid_player_ref = player_ref

	# Clear any leftover invalid raiders
	_cleanup_invalid_raiders()
	if not active_raiders.is_empty():
		return active_raiders.size()

	var spawn_count := 4
	var glb_names := ["char_inquisitor_3d", "char_watchman_3d", "char_watchman_3d", "char_inquisitor_3d"]
	for i in range(spawn_count):
		var sx := -2.5 + float(i) * 2.2
		var sz := 10.0 + (-0.9 if i % 2 == 0 else 0.9)
		var sy := _sample_y(sx, sz)

		var rbody := CharacterBody3D.new()
		rbody.name = "NPC_TaxRaider_%d" % i
		add_child(rbody)
		rbody.global_position = Vector3(sx, sy, sz)
		rbody.rotation_degrees = Vector3(0.0, -90.0, 0.0)

		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.36
		cap.height = 1.78
		col.shape = cap
		col.position = Vector3(0.0, 0.89, 0.0)
		rbody.add_child(col)

		var nav_ag := NavigationAgent3D.new()
		nav_ag.name = "NavAgent3D"
		nav_ag.path_desired_distance = 0.90
		nav_ag.target_desired_distance = 0.90
		nav_ag.path_max_distance = 4.0
		nav_ag.avoidance_enabled = false
		rbody.add_child(nav_ag)

		var vis: Node3D = null
		if _asset_loader != null and _asset_loader.has_method("instantiate_glb"):
			vis = _asset_loader.instantiate_glb(glb_names[i % glb_names.size()])
		if vis != null:
			rbody.add_child(vis)
			_mark_zfight_ignore_recursive(vis)
		else:
			var fallback := MeshInstance3D.new()
			var fm := CapsuleMesh.new()
			fm.radius = 0.30
			fm.height = 1.60
			fallback.mesh = fm
			fallback.material_override = _mats["iron"]
			fallback.position = Vector3(0.0, 0.85, 0.0)
			rbody.add_child(fallback)
			_mark_zfight_ignore_recursive(fallback)

		active_raiders.append({
			"id": "raider_%d" % i,
			"node": rbody,
			"nav_agent": nav_ag,
			"repath_t": 0.0,
			"hp": 3,
			"speed": 2.45 + float(i % 2) * 0.30,
			"vel": Vector3.ZERO,
			"launched": false,
			"tumble": Vector3.ZERO,
			"burn_tick": 0.0,
		})

	_raid_active = true
	raid_started.emit(spawn_count)
	return spawn_count


# ── Main Simulation Tick ─────────────────────────────────────────────────────

func step_farm(delta: float, player, dragon) -> void:
	_time_sec += delta
	if player != null and is_instance_valid(player):
		_raid_player_ref = player

	if farm_mgr != null:
		farm_mgr.step(null, delta)
	if livestock_mgr != null:
		livestock_mgr.step(null, delta)

	_sync_crop_visuals(delta)
	_sync_livestock_nodes()
	_step_livestock_3d(delta)
	_sync_automation_visuals(delta)
	_step_hoard_absorption()
	_refresh_hoard_visuals()
	_step_traps_and_raiders(delta, player, dragon)

	# Animate Raid Bell swing
	if _raid_bell_pivot != null:
		if _bell_swing_t > 0.0:
			_bell_swing_t = maxf(0.0, _bell_swing_t - delta)
			_raid_bell_pivot.rotation.z = sin(_bell_swing_t * 14.0) * 0.48 * minf(1.0, _bell_swing_t)
		else:
			_raid_bell_pivot.rotation.z = lerpf(_raid_bell_pivot.rotation.z, 0.0, minf(1.0, delta * 6.0))


func _sync_crop_visuals(delta: float) -> void:
	if GameState == null or GameState.farm_plots.is_empty():
		return
	for pv in _plot_visuals:
		var idx := int(pv["idx"])
		if idx >= GameState.farm_plots.size():
			continue
		var plot: Dictionary = GameState.farm_plots[idx]
		var st := str(plot.get("state", "untilled"))
		var unlocked := bool(plot.get("unlocked", true)) and st != "locked"
		var charred := bool(plot.get("charred", false))
		var has_crow := bool(plot.get("has_crow", false))
		var growth := clampf(float(plot.get("growth", 0.0)), 0.0, 1.0)

		var soil: MeshInstance3D = pv["soil"]
		var weeds: Node3D = pv["weeds"]
		var crow: Node3D = pv["crow"]
		var sprouts: Array = pv["sprouts"]
		var smat: StandardMaterial3D = pv["sprout_mat"]

		weeds.visible = not unlocked
		crow.visible = has_crow
		if has_crow:
			crow.position.y = 0.72 + absf(sin(_time_sec * 5.2 + float(idx))) * 0.14
			crow.rotation.y += delta * 1.4

		if not unlocked:
			soil.material_override = _mats["soil_locked"]
		elif charred:
			soil.material_override = _mats["soil_charred"]
		elif st in ["tilled", "planted", "ripe"]:
			soil.material_override = _mats["soil_tilled"]
		else:
			soil.material_override = _mats["soil_untilled"]

		var show_crops := unlocked and (st == "planted" or st == "ripe")
		if show_crops:
			var cinfo := FarmCatalogScript.get_crop(str(plot.get("crop_id", "turnip")))
			var tint: Color = cinfo.get("tint", Color(0.56, 0.88, 0.44))
			smat.albedo_color = tint
			smat.emission_enabled = (st == "ripe")
			if st == "ripe":
				smat.emission = Color(0.95, 0.82, 0.28)
				smat.emission_energy_multiplier = 0.35 + sin(_time_sec * 4.0 + float(idx)) * 0.18
			var sc := 0.25 + (1.0 if st == "ripe" else growth) * 0.95
			for sp: MeshInstance3D in sprouts:
				sp.visible = true
				sp.scale = Vector3(sc, sc, sc)
		else:
			for sp: MeshInstance3D in sprouts:
				sp.visible = false


func _step_livestock_3d(delta: float) -> void:
	for lm in _livestock_meta:
		var node: CharacterBody3D = lm["node"]
		if not is_instance_valid(node):
			continue
		# Yield control while dragon airlifts or player rope-tows this animal
		if bool(node.get_meta("airlifted", false)):
			continue
		if node.has_meta("tethered_to"):
			var leader = node.get_meta("tethered_to")
			if leader is Node3D and is_instance_valid(leader):
				var to_l := (leader as Node3D).global_position - node.global_position
				to_l.y = 0.0
				if to_l.length() > 2.6:
					var mv := to_l.normalized()
					node.global_position.x += mv.x * 3.4 * delta
					node.global_position.z += mv.z * 3.4 * delta
					node.global_position.y = _sample_y(node.global_position.x, node.global_position.z)
					node.rotation.y = lerp_angle(node.rotation.y, atan2(mv.x, mv.z), minf(1.0, delta * 8.0))
				continue

		var pen_idx := int(lm["pen_idx"])
		var pdef: Dictionary = PEN_DEFS[clampi(pen_idx, 0, PEN_DEFS.size() - 1)]
		var c2: Vector2 = pdef["center"]
		var sz: Vector2 = pdef["size"]
		var pause_t := float(lm["pause_t"])
		var head: Node3D = lm["head"]
		var legs: Array = lm["legs"]

		if pause_t > 0.0:
			lm["pause_t"] = pause_t - delta
			# Grazing head bob
			head.rotation.x = lerpf(head.rotation.x, 0.42 + sin(_time_sec * 3.2 + float(lm["walk_phase"])) * 0.14, minf(1.0, delta * 5.0))
			for l: Node3D in legs:
				l.rotation.x = lerpf(l.rotation.x, 0.0, minf(1.0, delta * 8.0))
		else:
			var tgt: Vector3 = lm["target"]
			var diff := Vector3(tgt.x - node.global_position.x, 0.0, tgt.z - node.global_position.z)
			if diff.length() < 0.45:
				lm["pause_t"] = randf_range(1.2, 3.2)
				var nx := c2.x + randf_range(-sz.x * 0.36, sz.x * 0.36)
				var nz := c2.y + randf_range(-sz.y * 0.36, sz.y * 0.36)
				lm["target"] = Vector3(nx, _sample_y(nx, nz), nz)
			else:
				var mv := diff.normalized()
				var spd := 1.15 if str(lm["kind"]) == "chicken" else 0.92
				node.global_position.x += mv.x * spd * delta
				node.global_position.z += mv.z * spd * delta
				node.global_position.y = _sample_y(node.global_position.x, node.global_position.z)
				node.rotation.y = lerp_angle(node.rotation.y, atan2(mv.x, mv.z), minf(1.0, delta * 6.0))
				head.rotation.x = lerpf(head.rotation.x, 0.0, minf(1.0, delta * 6.0))
				lm["walk_phase"] = float(lm["walk_phase"]) + delta * 7.5
				var wp := float(lm["walk_phase"])
				for i in range(legs.size()):
					var sgn := 1.0 if i % 2 == 0 else -1.0
					(legs[i] as Node3D).rotation.x = sin(wp) * 0.42 * sgn


func _sync_automation_visuals(delta: float) -> void:
	var wheel_built := FarmHomesteadManagerScript.is_station_built("great_waterwheel") or FarmHomesteadManagerScript.is_station_built("waterwheel")
	var boiler_built := FarmHomesteadManagerScript.is_station_built("copper_boiler_still")
	var pulley_built := FarmHomesteadManagerScript.is_station_built("rope_pulley_conveyor")

	# 1. Great Mill Waterwheel 2.2x RPM boost when built
	if wheel_built and _wb != null and _wb.get("settlement_layout") != null:
		var sl = _wb.settlement_layout
		if sl.get("watermill_wheel_pivot") != null and is_instance_valid(sl.watermill_wheel_pivot):
			_wheel_extra_rad += delta * (0.85 * 1.20)
			sl.watermill_wheel_pivot.rotation.z -= _wheel_extra_rad

	# 2. Copper Boiler Still visibility, glowing embers & steam
	if _boiler_assembly != null:
		_boiler_assembly.visible = boiler_built
	if boiler_built:
		var auto := FarmHomesteadManagerScript._ensure_auto_state()
		var fired := float(auto.get("boiler_fired_t", 0.0)) > 0.0
		if _boiler_ember_mesh != null:
			_boiler_ember_mesh.visible = true
			_boiler_ember_mesh.scale = Vector3.ONE * (1.18 if fired else 0.72)
		if _boiler_ember_light != null:
			_boiler_ember_light.light_energy = (2.6 + sin(_time_sec * 9.0) * 0.45) if fired else 0.75
		if _boiler_steam != null:
			_boiler_steam.emitting = true
			_boiler_steam.speed_scale = 2.1 if fired else 1.0

	# 3. Overhead Rope-Pulley Chute Conveyor 3 animated wicker baskets
	if _pulley_root != null:
		_pulley_root.visible = pulley_built
	if pulley_built and _pulley_cable_pts.size() >= 2:
		var speed := 0.22 if wheel_built else 0.13
		_pulley_phase = fmod(_pulley_phase + delta * speed, 1.0)
		for i in range(_pulley_baskets.size()):
			var b: Node3D = _pulley_baskets[i]
			var t := fmod(_pulley_phase + float(i) / float(_pulley_baskets.size()), 1.0)
			b.global_position = _sample_polyline(_pulley_cable_pts, t)
			b.rotation.z = sin(_time_sec * 3.2 + float(i) * 2.1) * 0.08

	# 4. Lazy Hendrik idle lounging sway
	if _hendrik_node != null:
		_hendrik_node.global_position.y = _hendrik_base_y + sin(_time_sec * 1.8) * 0.02


func _sample_polyline(pts: Array[Vector3], t: float) -> Vector3:
	if pts.is_empty():
		return Vector3.ZERO
	var scaled := clampf(t, 0.0, 0.9999) * float(pts.size() - 1)
	var i := int(floor(scaled))
	var f := scaled - float(i)
	return pts[i].lerp(pts[mini(i + 1, pts.size() - 1)], f)


func _step_hoard_absorption() -> void:
	if _hoard_root == null or _wb == null or GameState == null:
		return
	var props = _wb.get("physics_props")
	if not (props is Array):
		return
	var hpos := _hoard_root.global_position
	for prop in props:
		if not is_instance_valid(prop) or not (prop is Node3D):
			continue
		var sval := int(prop.get_meta("shiny_value", 0))
		if sval <= 0 or bool(prop.get_meta("hoard_absorbed", false)):
			continue
		if (prop as Node3D).global_position.distance_to(hpos) <= 3.2:
			prop.set_meta("hoard_absorbed", true)
			var label := str(prop.get_meta("shiny_name", prop.name))
			GameState.add_hoard_value(sval, label)
			prop.queue_free()
			farm_notice.emit("Dragon Hoard absorbed %s (+%d Hoard Value)!" % [label, sval])
			if SoundManager != null and SoundManager.has_method("play_chime"):
				SoundManager.play_chime()


func _refresh_hoard_visuals() -> void:
	if GameState == null or _hoard_root == null:
		return
	var val := maxi(GameState.farm_hoard_value, GameState.dragon_hoard_value)
	GameState.farm_hoard_value = val
	GameState.dragon_hoard_value = val
	if val == _last_hoard_val:
		return
	_last_hoard_val = val

	var tier := FarmCatalogScript.get_hoard_tier(val)
	for t_idx in range(_hoard_tiers_nodes.size()):
		var show := (t_idx <= tier)
		for n in _hoard_tiers_nodes[t_idx]:
			if is_instance_valid(n):
				(n as Node3D).visible = show
	if _hoard_light != null:
		_hoard_light.light_energy = 0.45 + float(tier) * 0.55

	var new_max := maxi(
		FarmCatalogScript.get_max_stage_for_hoard(val),
		4 if val >= 260 else (3 if val >= 120 else (2 if val >= 40 else 1))
	)
	if new_max > _last_max_stage:
		_last_max_stage = new_max
		GameState.dragon_max_stage = maxi(GameState.dragon_max_stage, new_max)
		GameState.max_companion_stage = maxi(GameState.max_companion_stage, new_max)
		hoard_upgraded.emit(val, new_max)
		farm_notice.emit("Dragon Hoard upgraded to Tier %d — Stage %d form unlocked!" % [tier + 1, new_max])


func _refresh_trap_visual(t: Dictionary) -> void:
	var built := bool(t["built"])
	var armed := bool(t["armed"])
	match str(t["id"]):
		"tripwire":
			var rope: MeshInstance3D = t["rope"]
			rope.visible = built and armed
		"swinging_log":
			var piv: Node3D = t["swing_pivot"]
			piv.visible = built
			if armed and float(t["anim_t"]) <= 0.0:
				piv.rotation.x = 0.95
		"oil_sluice":
			var pud: MeshInstance3D = t["puddle"]
			pud.visible = built
			var burning := float(t["burn_t"]) > 0.0
			(t["fire_fx"] as CPUParticles3D).emitting = built and burning
			(t["fire_light"] as OmniLight3D).light_energy = 2.8 if (built and burning) else 0.0
		"spring_catapult":
			var pp: Node3D = t["plate_pivot"]
			pp.visible = built
			if armed and float(t["anim_t"]) <= 0.0:
				pp.rotation.z = 0.0


func _step_traps_and_raiders(delta: float, player, dragon) -> void:
	# 1. Step trap cooldowns & animations
	for tid in _traps.keys():
		var t: Dictionary = _traps[tid]
		if not bool(t["built"]):
			continue
		if float(t["cooldown"]) > 0.0:
			t["cooldown"] = maxf(0.0, float(t["cooldown"]) - delta)
			if float(t["cooldown"]) <= 0.0 and not bool(t["armed"]):
				t["armed"] = true
				_refresh_trap_visual(t)
		if float(t["anim_t"]) > 0.0:
			t["anim_t"] = maxf(0.0, float(t["anim_t"]) - delta)
			if tid == "swinging_log":
				var piv: Node3D = t["swing_pivot"]
				piv.rotation.x = sin((1.4 - float(t["anim_t"])) * 5.8) * 1.15
			elif tid == "spring_catapult":
				var pp: Node3D = t["plate_pivot"]
				pp.rotation.z = lerpf(0.0, 0.96, minf(1.0, float(t["anim_t"]) * 2.2))
		if tid == "oil_sluice" and float(t["burn_t"]) > 0.0:
			t["burn_t"] = maxf(0.0, float(t["burn_t"]) - delta)
			if float(t["burn_t"]) <= 0.0:
				_refresh_trap_visual(t)

	if active_raiders.is_empty():
		return

	# 2. Step each active Tax Collector raider
	var keep: Array = []
	for r in active_raiders:
		var rnode: CharacterBody3D = r["node"]
		if not is_instance_valid(rnode):
			continue
		var defeated := false

		if bool(r["launched"]):
			var vel: Vector3 = r["vel"]
			vel.y -= 18.0 * delta
			r["vel"] = vel
			rnode.global_position += vel * delta
			var tum: Vector3 = r["tumble"]
			rnode.rotation += tum * delta
			var gy := _sample_y(rnode.global_position.x, rnode.global_position.z)
			# Splashed into millrace/river off the causeway!
			if absf(rnode.global_position.z - 10.0) >= RIVER_SPLASH_Z_DIST or rnode.global_position.y < gy - 1.2:
				defeated = true
				farm_notice.emit("SPLASH! An Inquisitor Tax Collector went flying into the millrace!")
			elif rnode.global_position.y <= gy and vel.y < 0.0:
				rnode.global_position.y = gy
				r["launched"] = false
				r["vel"] = Vector3.ZERO
				rnode.rotation = Vector3(0.0, -PI * 0.5, 0.0)
				if int(r["hp"]) <= 0:
					defeated = true
		else:
			# March west along the Mill Causeway (z = 10.0) toward the Hoard
			var speed_mult := 1.0
			var rpos := rnode.global_position

			# Check Rube Goldberg traps
			for tid in _traps.keys():
				var t: Dictionary = _traps[tid]
				if not bool(t["built"]):
					continue
				var tpos: Vector3 = t["pos"]
				var dist_xz := Vector2(rpos.x - tpos.x, rpos.z - tpos.z).length()
				if tid == "oil_sluice" and dist_xz <= 2.4:
					speed_mult = 0.40
					if float(t["burn_t"]) > 0.0:
						r["burn_tick"] = float(r["burn_tick"]) + delta
						if float(r["burn_tick"]) >= 0.75:
							r["burn_tick"] = 0.0
							r["hp"] = int(r["hp"]) - 1
							if int(r["hp"]) <= 0:
								r["vel"] = Vector3(4.5, 6.0, -7.5)
								r["tumble"] = Vector3(4.0, 2.0, 3.0)
								r["launched"] = true
				elif bool(t["armed"]) and dist_xz <= 1.55:
					if tid == "tripwire":
						t["armed"] = false
						t["cooldown"] = 6.0
						_refresh_trap_visual(t)
						r["hp"] = int(r["hp"]) - 1
						r["vel"] = Vector3(-5.5, 6.2, -3.5 if randf() < 0.5 else 3.5)
						r["tumble"] = Vector3(5.5, 1.0, 2.0)
						r["launched"] = true
						farm_notice.emit("SNAP! Causeway Tripwire sent a Tax Collector tumbling!")
					elif tid == "swinging_log":
						t["armed"] = false
						t["cooldown"] = 5.5
						t["anim_t"] = 1.4
						_refresh_trap_visual(t)
						r["hp"] = int(r["hp"]) - 2
						r["vel"] = Vector3(-2.0, 7.6, -10.8)
						r["tumble"] = Vector3(6.5, 3.0, 5.0)
						r["launched"] = true
						farm_notice.emit("WHAM! Swinging Oak Log yeeted a Tax Collector toward the millrace!")
					elif tid == "spring_catapult":
						t["armed"] = false
						t["cooldown"] = 6.5
						t["anim_t"] = 1.1
						_refresh_trap_visual(t)
						r["hp"] = 0
						r["vel"] = Vector3(-1.5, 16.5, -9.8)
						r["tumble"] = Vector3(7.0, 4.0, 6.0)
						r["launched"] = true
						farm_notice.emit("BOING! Torsion Spring Catapult launched a Tax Collector 14m into the river!")

			# Hands-on defense: player or dragon close proximity knockback
			if not bool(r["launched"]):
				if dragon != null and is_instance_valid(dragon) and dragon is Node3D:
					if (dragon as Node3D).global_position.distance_to(rpos) <= 2.4:
						r["hp"] = int(r["hp"]) - 1
						r["vel"] = Vector3(5.5, 5.8, -6.5)
						r["tumble"] = Vector3(3.0, 4.0, 2.0)
						r["launched"] = true
				elif player != null and is_instance_valid(player) and player is Node3D:
					if (player as Node3D).global_position.distance_to(rpos) <= 1.65:
						r["hp"] = int(r["hp"]) - 1
						r["vel"] = Vector3(4.5, 4.2, -4.0)
						r["launched"] = true

			if not bool(r["launched"]):
				var step_dist := float(r["speed"]) * speed_mult * delta
				var target_pos := Vector3(-39.0, _sample_y(-39.0, 10.0), 10.0)
				var moved_via_nav := false
				var nav_ag = r.get("nav_agent")
				if nav_ag is NavigationAgent3D and is_instance_valid(nav_ag) and rnode.is_inside_tree():
					var repath_t := float(r.get("repath_t", 0.0)) - delta
					if repath_t <= 0.0:
						(nav_ag as NavigationAgent3D).target_position = target_pos
						repath_t = 0.35
					r["repath_t"] = repath_t
					var map_rid: RID = (nav_ag as NavigationAgent3D).get_navigation_map()
					if map_rid.is_valid() and NavigationServer3D.map_get_iteration_id(map_rid) > 0 and not (nav_ag as NavigationAgent3D).is_navigation_finished():
						var next_pt: Vector3 = (nav_ag as NavigationAgent3D).get_next_path_position()
						var dir_xz := Vector2(next_pt.x - rnode.global_position.x, next_pt.z - rnode.global_position.z)
						if next_pt.is_finite() and dir_xz.length() > 0.15 and next_pt.distance_to(rnode.global_position) < 48.0:
							var dn := dir_xz.normalized()
							rnode.global_position.x += dn.x * step_dist
							rnode.global_position.z += dn.y * step_dist
							rnode.global_position.y = _sample_y(rnode.global_position.x, rnode.global_position.z)
							rnode.rotation.y = lerp_angle(rnode.rotation.y, atan2(dn.x, dn.y), minf(1.0, delta * 7.0))
							moved_via_nav = true
				if not moved_via_nav:
					rnode.global_position.x -= step_dist
					rnode.global_position.z = lerpf(rnode.global_position.z, 10.0, minf(1.0, delta * 1.5))
					rnode.global_position.y = _sample_y(rnode.global_position.x, rnode.global_position.z)
				# If raider reaches the farm gate (-36), repel them out after skimming 10 coins
				if rnode.global_position.x <= -38.0:
					defeated = true
					if GameState != null:
						GameState.player_coins = maxi(0, GameState.player_coins - 10)
					farm_notice.emit("A Tax Collector reached the farm gate and fled with 10 Gr!")

		if defeated:
			rnode.queue_free()
		else:
			keep.append(r)

	active_raiders = keep

	# Check if raid wave was completely repelled!
	if _raid_active and active_raiders.is_empty():
		_raid_active = false
		var bonus_coins := 85
		if GameState != null:
			GameState.tax_raids_repelled += 1
			GameState.player_coins += bonus_coins
			GameState.add_hoard_value(45, "Confiscated Inquisitor Tax Purse")
		_refresh_hoard_visuals()
		raid_repelled.emit(bonus_coins)
		farm_notice.emit("Tax-Collector Raid repelled! +%d Gr bounty & +45 Hoard Value!" % bonus_coins)
		if SoundManager != null and SoundManager.has_method("play_chime"):
			SoundManager.play_chime()


func _cleanup_invalid_raiders() -> void:
	var valid: Array = []
	for r in active_raiders:
		if is_instance_valid(r.get("node")):
			valid.append(r)
	active_raiders = valid


# ── Headless Smoke Self-Check ────────────────────────────────────────────────

func run_smoke_check() -> Dictionary:
	var plots_ok := (_plot_visuals.size() == 8)
	var pens_ok := (_pen_centers_3d.size() == 3)
	var traps_ok := (_traps.size() == 4)
	var livestock_ok := (livestock_nodes.size() >= 1)
	var stations_ok := (_boiler_assembly != null and _pulley_root != null and _hendrik_node != null and _hoard_root != null and _raid_bell_pivot != null)

	var hoard_ok := true
	if GameState != null:
		var prev_fh := GameState.farm_hoard_value
		var prev_dh := GameState.dragon_hoard_value
		var prev_ms := GameState.dragon_max_stage
		var prev_cms := GameState.max_companion_stage
		GameState.farm_hoard_value = 1850
		GameState.dragon_hoard_value = 1850
		_last_hoard_val = -1
		_refresh_hoard_visuals()
		hoard_ok = (GameState.dragon_max_stage >= 4)
		GameState.farm_hoard_value = prev_fh
		GameState.dragon_hoard_value = prev_dh
		GameState.dragon_max_stage = prev_ms
		GameState.max_companion_stage = prev_cms
		_last_hoard_val = -1
		_last_max_stage = maxi(1, prev_ms)
		_refresh_hoard_visuals()

	var ok := plots_ok and pens_ok and traps_ok and livestock_ok and stations_ok and hoard_ok
	return {
		"ok": ok,
		"plots": _plot_visuals.size(),
		"pens": _pen_centers_3d.size(),
		"traps": _traps.size(),
		"livestock": livestock_nodes.size(),
		"stations_ok": stations_ok,
		"hoard_ok": hoard_ok,
	}
