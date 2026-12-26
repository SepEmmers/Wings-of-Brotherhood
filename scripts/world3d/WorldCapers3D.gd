class_name WorldCapers3D
extends Node3D

## Canonical Full-3D Open-World Capers Director for Brabant Mill-Weir & Reed-Fens.
## Translates ALL 3 canonical WorldCaperDirector capers into vertical, multi-approach 3D:
##   1. Main Story: The Copper Boiler & Blood-Barge Heist (Sluice Winch / Stage-1 Culvert / Keg Chaos)
##   2. Side Caper #1: Lord Van Dalen's Prize Bull (Rope-Tow / Coax Lure / Stage 3-4 Dragon Airlift)
##   3. Side Caper #2: Fen-Moonshine Smuggler Run (Carry / Throw / Airlift to Smuggler's River Barge)

signal caper_notice(text: String)
signal caper_completed(caper_id: String, title: String)
signal parchment_letter_ready(title: String, body: String)

const WorldCaperDirectorScript := preload("res://scripts/systems/WorldCaperDirector.gd")

# Shared Brabant Coordinate Contract
const BLOOD_BARGE_XZ := Vector2(23.5, -84.0)
const BLOOD_QUAY_XZ := Vector2(38.0, -84.0)
const WEIR_WINCH_XZ := Vector2(36.0, -76.0)
const CULVERT_ENTRY_XZ := Vector2(42.0, -96.0)
const CULVERT_EXIT_XZ := Vector2(56.0, -86.0)
const PRIZE_BULL_XZ := Vector2(-90.0, -82.0)
const MOONSHINE_CRATE_XZ := Vector2(-59.5, 24.5)
const SMUGGLER_BARGE_XZ := Vector2(-34.0, 88.0)
const DEFAULT_STILL_PAD_XZ := Vector2(-44.0, 24.0)
const DEFAULT_CATTLE_PEN_XZ := Vector2(-84.0, 8.0)

var world_builder = null
var farm_mgr = null
var sandbox_physics = null
var dragon_ref = null
var asset_loader = null

# Caper 1: Copper Boiler & Blood-Barge Heist
var copper_still_body: RigidBody3D = null
var blood_reliquary_body: RigidBody3D = null
var powder_kegs: Array[RigidBody3D] = []
var sluice_winch_wheel: Node3D = null
var sluice_gate_slab: Node3D = null
var sluice_pulled: bool = false
var culvert_unbolted: bool = false
var _sluice_anim_t: float = 0.0
var _reliquary_claimed: bool = false
var _caper1_started_logged: bool = false

# Caper 2: Lord Van Dalen's Prize Bull
var prize_bull_node: Node3D = null
var _bull_legs: Array[Node3D] = []
var _bull_head: Node3D = null
var _bull_tail: Node3D = null
var _bull_home_pos: Vector3 = Vector3.ZERO
var _bull_vel: Vector3 = Vector3.ZERO
var _bull_anim_t: float = 0.0
var _bull_wander_t: float = 0.0
var _bull_coaxed: bool = false

# Caper 3: Fen-Moonshine Smuggler Run
var moonshine_crates: Array[RigidBody3D] = []


func setup(wb, farm, p_sandbox_physics, dragon, p_asset_loader = null) -> void:
	name = "WorldCapers3D"
	world_builder = wb
	farm_mgr = farm
	sandbox_physics = p_sandbox_physics
	dragon_ref = dragon
	asset_loader = p_asset_loader

	_build_caper1_copper_boiler()
	_build_caper2_prize_bull()
	_build_caper3_moonshine_run()


func _sample_y(x: float, z: float, fallback: float = 0.0) -> float:
	if world_builder != null and world_builder.has_method("sample_ground_y"):
		return float(world_builder.sample_ground_y(x, z))
	return fallback


func _make_mat(col: Color, rough: float = 0.80, metallic: float = 0.0, emission: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_e
	return m


func _register_prop(body: RigidBody3D) -> void:
	if world_builder != null and "physics_props" in world_builder:
		world_builder.physics_props.append(body)


# ==============================================================================
# CAPER 1 (MAIN STORY): THE COPPER BOILER & BLOOD-BARGE HEIST
# ==============================================================================

func _build_caper1_copper_boiler() -> void:
	var already_done := GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER)
	var barge_y := maxf(_sample_y(BLOOD_BARGE_XZ.x, BLOOD_BARGE_XZ.y, 0.25), 0.35)
	var quay_y := _sample_y(BLOOD_QUAY_XZ.x, BLOOD_QUAY_XZ.y, 0.6)

	var copper_mat := _make_mat(Color(0.88, 0.48, 0.20), 0.24, 0.88, Color(0.92, 0.46, 0.14), 0.18)
	var gold_mat := _make_mat(Color(0.96, 0.78, 0.22), 0.22, 0.92, Color(0.96, 0.72, 0.18), 0.35)
	var crimson_mat := _make_mat(Color(0.62, 0.08, 0.10), 0.55, 0.12, Color(0.75, 0.10, 0.12), 0.28)
	var oak_mat := _make_mat(Color(0.32, 0.20, 0.12), 0.88)
	var iron_mat := _make_mat(Color(0.20, 0.21, 0.24), 0.42, 0.82)
	var keg_mat := _make_mat(Color(0.58, 0.14, 0.12), 0.70)

	# 1. CopperMoonshineStill_Objective (carryable / rope-towable / airliftable RigidBody3D)
	copper_still_body = RigidBody3D.new()
	copper_still_body.name = "CopperMoonshineStill_Objective"
	copper_still_body.mass = 2.4
	add_child(copper_still_body)
	copper_still_body.global_position = Vector3(BLOOD_BARGE_XZ.x + 1.2, barge_y + 0.82, BLOOD_BARGE_XZ.y + 0.4)

	var scol := CollisionShape3D.new()
	var scyl := CylinderShape3D.new()
	scyl.radius = 0.56
	scyl.height = 1.48
	scol.shape = scyl
	copper_still_body.add_child(scol)

	var boiler := MeshInstance3D.new()
	var bsph := SphereMesh.new()
	bsph.radius = 0.56
	bsph.height = 1.08
	boiler.mesh = bsph
	boiler.material_override = copper_mat
	copper_still_body.add_child(boiler)

	var neck := MeshInstance3D.new()
	var ncm := CylinderMesh.new()
	ncm.top_radius = 0.14
	ncm.bottom_radius = 0.24
	ncm.height = 0.76
	neck.mesh = ncm
	neck.material_override = copper_mat
	neck.position = Vector3(0.0, 0.68, 0.0)
	copper_still_body.add_child(neck)

	var band := MeshInstance3D.new()
	var bm := TorusMesh.new()
	bm.inner_radius = 0.48
	bm.outer_radius = 0.58
	band.mesh = bm
	band.material_override = gold_mat
	band.position = Vector3(0.0, 0.06, 0.0)
	copper_still_body.add_child(band)

	if already_done:
		copper_still_body.visible = false
		copper_still_body.freeze = true
	else:
		_register_prop(copper_still_body)

	# 2. SacredBloodReliquary (gleaming crimson-gold chest on the Blood-Barge!)
	blood_reliquary_body = RigidBody3D.new()
	blood_reliquary_body.name = "SacredBloodReliquary"
	blood_reliquary_body.mass = 1.8
	add_child(blood_reliquary_body)
	blood_reliquary_body.global_position = Vector3(BLOOD_BARGE_XZ.x - 1.1, barge_y + 0.55, BLOOD_BARGE_XZ.y - 0.6)

	var rcol := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(0.92, 0.56, 0.62)
	rcol.shape = rbox
	blood_reliquary_body.add_child(rcol)

	var r_base := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.90, 0.50, 0.60)
	r_base.mesh = rbm
	r_base.material_override = crimson_mat
	blood_reliquary_body.add_child(r_base)

	var r_trim := MeshInstance3D.new()
	var rtm := BoxMesh.new()
	rtm.size = Vector3(0.94, 0.12, 0.64)
	r_trim.mesh = rtm
	r_trim.material_override = gold_mat
	r_trim.position = Vector3(0.0, 0.16, 0.0)
	blood_reliquary_body.add_child(r_trim)

	var r_gem := MeshInstance3D.new()
	var rgm := SphereMesh.new()
	rgm.radius = 0.11
	rgm.height = 0.22
	r_gem.mesh = rgm
	r_gem.material_override = _make_mat(Color(0.96, 0.12, 0.16), 0.18, 0.2, Color(1.0, 0.18, 0.20), 1.35)
	r_gem.position = Vector3(0.0, 0.30, 0.0)
	blood_reliquary_body.add_child(r_gem)

	if already_done:
		blood_reliquary_body.visible = false
		blood_reliquary_body.freeze = true
		_reliquary_claimed = true
	else:
		_register_prop(blood_reliquary_body)

	# 3. 3 Explosive Powder Kegs on the Blood-Barge & Weir Quay
	var keg_positions: Array[Vector3] = [
		Vector3(BLOOD_BARGE_XZ.x + 2.6, barge_y + 0.52, BLOOD_BARGE_XZ.y - 1.1),
		Vector3(BLOOD_QUAY_XZ.x - 1.8, quay_y + 0.50, BLOOD_QUAY_XZ.y + 1.4),
		Vector3(BLOOD_QUAY_XZ.x + 1.6, quay_y + 0.50, BLOOD_QUAY_XZ.y - 2.2),
	]
	for ki in range(keg_positions.size()):
		var keg := RigidBody3D.new()
		keg.name = "BastionPowderKeg_%d" % ki
		keg.mass = 1.6
		keg.set_meta("explosive", true)
		add_child(keg)
		keg.global_position = keg_positions[ki]

		var kcol := CollisionShape3D.new()
		var kcyl := CylinderShape3D.new()
		kcyl.radius = 0.36
		kcyl.height = 0.88
		kcol.shape = kcyl
		keg.add_child(kcol)

		var kmi := MeshInstance3D.new()
		var km := CylinderMesh.new()
		km.top_radius = 0.34
		km.bottom_radius = 0.34
		km.height = 0.86
		km.radial_segments = 12
		kmi.mesh = km
		kmi.material_override = keg_mat
		keg.add_child(kmi)

		var hoop := MeshInstance3D.new()
		var hm := TorusMesh.new()
		hm.inner_radius = 0.32
		hm.outer_radius = 0.37
		hoop.mesh = hm
		hoop.material_override = iron_mat
		keg.add_child(hoop)

		powder_kegs.append(keg)
		_register_prop(keg)

	# 4. Weir Sluice Rope-Winch at (+36.0, -76.0)
	var winch_y := _sample_y(WEIR_WINCH_XZ.x, WEIR_WINCH_XZ.y, 0.8)
	var winch_pos := Vector3(WEIR_WINCH_XZ.x, winch_y + 1.0, WEIR_WINCH_XZ.y)
	var winch_root := StaticBody3D.new()
	winch_root.name = "WeirSluiceRopeWinch"
	add_child(winch_root)
	winch_root.global_position = Vector3(WEIR_WINCH_XZ.x, winch_y, WEIR_WINCH_XZ.y)

	var wcol := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(1.2, 1.8, 1.2)
	wcol.shape = wbox
	wcol.position = Vector3(0.0, 0.9, 0.0)
	winch_root.add_child(wcol)

	for sx in [-0.46, 0.46]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.18, 1.65, 0.18)
		post.mesh = pm
		post.material_override = oak_mat
		post.position = Vector3(sx, 0.82, 0.0)
		winch_root.add_child(post)

	sluice_winch_wheel = Node3D.new()
	sluice_winch_wheel.position = Vector3(0.0, 1.25, 0.0)
	winch_root.add_child(sluice_winch_wheel)

	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.22
	dm.bottom_radius = 0.22
	dm.height = 0.98
	drum.mesh = dm
	drum.material_override = oak_mat
	drum.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	sluice_winch_wheel.add_child(drum)

	var wheel := MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 0.36
	wm.outer_radius = 0.44
	wheel.mesh = wm
	wheel.material_override = gold_mat
	wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	wheel.position = Vector3(0.56, 0.0, 0.0)
	sluice_winch_wheel.add_child(wheel)

	sluice_gate_slab = MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(3.2, 2.2, 0.24)
	(sluice_gate_slab as MeshInstance3D).mesh = sm
	(sluice_gate_slab as MeshInstance3D).material_override = iron_mat
	sluice_gate_slab.position = Vector3(-3.0, 0.6, -2.4)
	winch_root.add_child(sluice_gate_slab)

	if sandbox_physics != null and "winches_ref" in sandbox_physics:
		sandbox_physics.winches_ref.append({
			"id": "weir_sluice_winch",
			"pos": winch_pos,
			"triggered": false,
			"on_pull": Callable(self, "_on_sluice_winch_pulled"),
		})

	# 5. Stage-1 Barred Drainage Culvert: entry (+42.0, -96.0) -> exit (+56.0, -86.0)
	var c_entry_y := _sample_y(CULVERT_ENTRY_XZ.x, CULVERT_ENTRY_XZ.y, 0.4)
	var c_exit_y := _sample_y(CULVERT_EXIT_XZ.x, CULVERT_EXIT_XZ.y, 2.2)
	var c_entry := Vector3(CULVERT_ENTRY_XZ.x, c_entry_y + 0.35, CULVERT_ENTRY_XZ.y)
	var c_exit := Vector3(CULVERT_EXIT_XZ.x, c_exit_y + 0.35, CULVERT_EXIT_XZ.y)

	_build_culvert_arch("BastionCulvertEntry", Vector3(CULVERT_ENTRY_XZ.x, c_entry_y, CULVERT_ENTRY_XZ.y), iron_mat)
	_build_culvert_arch("BastionCulvertExit", Vector3(CULVERT_EXIT_XZ.x, c_exit_y, CULVERT_EXIT_XZ.y), iron_mat)

	if dragon_ref != null and "culverts_ref" in dragon_ref:
		dragon_ref.culverts_ref.append({
			"id": "bastion_drainage_culvert",
			"entry": c_entry,
			"exit": c_exit,
			"unbolted": false,
			"on_unbolt": Callable(self, "_on_culvert_unbolted"),
		})


func _build_culvert_arch(node_name: String, pos: Vector3, iron_mat: StandardMaterial3D) -> void:
	var root := StaticBody3D.new()
	root.name = node_name
	add_child(root)
	root.global_position = pos
	var ccol := CollisionShape3D.new()
	var cbs := BoxShape3D.new()
	cbs.size = Vector3(1.55, 1.20, 0.65)
	ccol.shape = cbs
	ccol.position = Vector3(0.0, 0.60, 0.0)
	root.add_child(ccol)

	var stone_mat := _make_mat(Color(0.38, 0.36, 0.34), 0.92)
	var arch := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(1.5, 1.15, 0.55)
	arch.mesh = am
	arch.material_override = stone_mat
	arch.position = Vector3(0.0, 0.58, 0.0)
	root.add_child(arch)

	for bi in range(-2, 3):
		var bar := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.035
		bm.bottom_radius = 0.035
		bm.height = 0.96
		bar.mesh = bm
		bar.material_override = iron_mat
		bar.position = Vector3(float(bi) * 0.24, 0.52, 0.28)
		root.add_child(bar)


func _on_sluice_winch_pulled() -> void:
	if sluice_pulled:
		return
	sluice_pulled = true
	_sluice_anim_t = 1.0
	GameState.set_caper_flag(WorldCaperDirectorScript.CAPER_COPPER_BOILER, "approach", "sluice")
	if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < WorldCaperDirectorScript.STAGE_UNBOLTED:
		GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER, WorldCaperDirectorScript.STAGE_UNBOLTED)
	_open_bastion_gate()
	if SoundManager != null and SoundManager.has_method("play_splash"):
		SoundManager.play_splash()
	caper_notice.emit("Weir sluice cranked open! Barge grounded & lock sprung — haul the Copper Still to the Water-Mill!")


func _on_culvert_unbolted() -> void:
	if culvert_unbolted:
		return
	culvert_unbolted = true
	GameState.set_caper_flag(WorldCaperDirectorScript.CAPER_COPPER_BOILER, "approach", "culvert")
	if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < WorldCaperDirectorScript.STAGE_UNBOLTED:
		GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER, WorldCaperDirectorScript.STAGE_UNBOLTED)
	_open_bastion_gate()
	caper_notice.emit("Stage-1 Dragon slipped through the culvert and unbolted the Bastion portcullis!")


func _open_bastion_gate() -> void:
	if world_builder == null:
		return
	if "bastion_gate_node" in world_builder:
		var gate = world_builder.get("bastion_gate_node")
		if gate != null and is_instance_valid(gate) and gate is Node3D:
			var g3d := gate as Node3D
			if not g3d.has_meta("gate_opened"):
				g3d.set_meta("gate_opened", true)
				g3d.position.y += 3.6


func complete_copper_boiler_caper() -> void:
	if GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		return
	if copper_still_body != null and is_instance_valid(copper_still_body):
		copper_still_body.visible = false
		copper_still_body.freeze = true
		if dragon_ref != null and is_instance_valid(dragon_ref) and dragon_ref.airlift_target == copper_still_body:
			dragon_ref.toggle_airlift_grab()
	if blood_reliquary_body != null and is_instance_valid(blood_reliquary_body):
		blood_reliquary_body.visible = false
		blood_reliquary_body.freeze = true
	if farm_mgr != null and farm_mgr.has_method("install_copper_still"):
		farm_mgr.install_copper_still()

	GameState.player_coins += 140
	GameState.dragon_hoard_value += 85
	GameState.add_item("Church Copper Boiler Still")
	GameState.add_item("Inquisitor's Sacred Blood Reliquary")
	GameState.complete_caper(WorldCaperDirectorScript.CAPER_COPPER_BOILER)
	GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER, WorldCaperDirectorScript.STAGE_COMPLETE)

	if SoundManager != null and SoundManager.has_method("play_stinger"):
		SoundManager.play_stinger("caper_complete")

	caper_notice.emit("Copper Boiler installed at the Water-Mill! (+140 coins, +85 hoard)")
	caper_completed.emit(WorldCaperDirectorScript.CAPER_COPPER_BOILER, "The Copper Boiler & Blood-Barge Heist")

	var dispatch: Dictionary = WorldCaperDirectorScript.get_anna_copper_boiler_dispatch(true)
	var letter_title := str(dispatch.get("title", "Kestrel Dispatch — Captain Anna"))
	var letter_body := str(dispatch.get("body", "")) + "\n\n— " + str(dispatch.get("seal", "Captain Anna"))
	parchment_letter_ready.emit(letter_title, letter_body)


# ==============================================================================
# CAPER 2 (SIDE CAPER #1): LORD VAN DALEN'S PRIZE BULL
# ==============================================================================

func _build_caper2_prize_bull() -> void:
	var already_done := GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL)
	var by := _sample_y(PRIZE_BULL_XZ.x, PRIZE_BULL_XZ.y, 1.4)
	_bull_home_pos = Vector3(PRIZE_BULL_XZ.x, by, PRIZE_BULL_XZ.y)

	prize_bull_node = CharacterBody3D.new()
	prize_bull_node.name = "LordVanDalen_PrizeBull"
	add_child(prize_bull_node)
	prize_bull_node.global_position = _bull_home_pos
	var bull_col := CollisionShape3D.new()
	var bull_bs := BoxShape3D.new()
	bull_bs.size = Vector3(1.18, 1.55, 2.25)
	bull_col.shape = bull_bs
	bull_col.position = Vector3(0.0, 0.85, 0.05)
	prize_bull_node.add_child(bull_col)

	var coat_mat := _make_mat(Color(0.24, 0.14, 0.09), 0.86)
	var patch_mat := _make_mat(Color(0.88, 0.84, 0.76), 0.88)
	var horn_mat := _make_mat(Color(0.92, 0.86, 0.72), 0.45)
	var brass_mat := _make_mat(Color(0.94, 0.74, 0.22), 0.25, 0.88)
	var ribbon_mat := _make_mat(Color(0.96, 0.78, 0.18), 0.35, 0.4, Color(0.96, 0.74, 0.14), 0.22)

	# Muscular Flemish Bull body
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(1.12, 0.96, 1.95)
	torso.mesh = tm
	torso.material_override = coat_mat
	torso.position = Vector3(0.0, 1.12, 0.0)
	torso.set_meta("zfight_ignore", true)
	prize_bull_node.add_child(torso)

	var hump := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.06, 0.42, 0.82)
	hump.mesh = hm
	hump.material_override = coat_mat
	hump.position = Vector3(0.0, 1.62, 0.42)
	hump.set_meta("zfight_ignore", true)
	prize_bull_node.add_child(hump)

	var saddle_patch := MeshInstance3D.new()
	var spm := BoxMesh.new()
	spm.size = Vector3(1.16, 0.72, 0.72)
	saddle_patch.mesh = spm
	saddle_patch.material_override = patch_mat
	saddle_patch.position = Vector3(0.0, 1.15, -0.10)
	saddle_patch.set_meta("zfight_ignore", true)
	prize_bull_node.add_child(saddle_patch)

	# Golden Champion Ribbon collar
	var ribbon := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(1.20, 0.22, 0.24)
	ribbon.mesh = rm
	ribbon.material_override = ribbon_mat
	ribbon.position = Vector3(0.0, 1.24, 0.86)
	ribbon.set_meta("zfight_ignore", true)
	prize_bull_node.add_child(ribbon)

	# Articulated Head + Curved Ivory Horns + Brass Nose-Ring
	_bull_head = Node3D.new()
	_bull_head.position = Vector3(0.0, 1.32, 1.06)
	prize_bull_node.add_child(_bull_head)

	var skull := MeshInstance3D.new()
	var skm := BoxMesh.new()
	skm.size = Vector3(0.64, 0.58, 0.74)
	skull.mesh = skm
	skull.material_override = coat_mat
	skull.position = Vector3(0.0, 0.0, 0.26)
	skull.set_meta("zfight_ignore", true)
	_bull_head.add_child(skull)

	for sx in [-1.0, 1.0]:
		var horn := MeshInstance3D.new()
		var hcm := CylinderMesh.new()
		hcm.top_radius = 0.025
		hcm.bottom_radius = 0.075
		hcm.height = 0.52
		horn.mesh = hcm
		horn.material_override = horn_mat
		horn.position = Vector3(sx * 0.36, 0.28, 0.22)
		horn.rotation_degrees = Vector3(18.0, 0.0, -sx * 48.0)
		horn.set_meta("zfight_ignore", true)
		_bull_head.add_child(horn)

	var nose_ring := MeshInstance3D.new()
	var nrm := TorusMesh.new()
	nrm.inner_radius = 0.06
	nrm.outer_radius = 0.095
	nose_ring.mesh = nrm
	nose_ring.material_override = brass_mat
	nose_ring.position = Vector3(0.0, -0.16, 0.65)
	nose_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	nose_ring.set_meta("zfight_ignore", true)
	_bull_head.add_child(nose_ring)

	# 4 Articulated Legs
	_bull_legs.clear()
	var leg_offsets: Array[Vector3] = [
		Vector3(-0.38, 0.68, 0.66),
		Vector3(0.38, 0.68, 0.66),
		Vector3(-0.38, 0.68, -0.68),
		Vector3(0.38, 0.68, -0.68),
	]
	for lo in leg_offsets:
		var pivot := Node3D.new()
		pivot.position = lo
		prize_bull_node.add_child(pivot)
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.24, 0.72, 0.24)
		leg.mesh = lm
		leg.material_override = coat_mat
		leg.position = Vector3(0.0, -0.34, 0.0)
		leg.set_meta("zfight_ignore", true)
		pivot.add_child(leg)
		_bull_legs.append(pivot)

	# Swaying Tail
	_bull_tail = Node3D.new()
	_bull_tail.position = Vector3(0.0, 1.32, -0.98)
	prize_bull_node.add_child(_bull_tail)
	var tail_m := MeshInstance3D.new()
	var tcm := CylinderMesh.new()
	tcm.top_radius = 0.04
	tcm.bottom_radius = 0.025
	tcm.height = 0.72
	tail_m.mesh = tcm
	tail_m.material_override = coat_mat
	tail_m.position = Vector3(0.0, -0.34, -0.06)
	tail_m.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	_bull_tail.add_child(tail_m)

	if already_done:
		prize_bull_node.visible = false
	else:
		if dragon_ref != null and "livestock_ref" in dragon_ref:
			dragon_ref.livestock_ref.append(prize_bull_node)
		if sandbox_physics != null and "livestock_ref" in sandbox_physics:
			sandbox_physics.livestock_ref.append(prize_bull_node)


func try_coax_prize_bull(player_pos: Vector3) -> bool:
	if GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		return false
	if prize_bull_node == null or not is_instance_valid(prize_bull_node) or not prize_bull_node.visible:
		return false
	if player_pos.distance_to(prize_bull_node.global_position) > 3.8:
		return false
	_bull_coaxed = not _bull_coaxed
	if _bull_coaxed:
		if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < WorldCaperDirectorScript.STAGE_UNBOLTED:
			GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL, WorldCaperDirectorScript.STAGE_UNBOLTED)
		caper_notice.emit("Prize Bull coaxed! Lead him south to your Water-Mill Cattle Pen.")
	else:
		caper_notice.emit("Prize Bull paused to graze.")
	if SoundManager != null and SoundManager.has_method("play_blip"):
		SoundManager.play_blip(0.95)
	return true


func complete_prize_bull_caper() -> void:
	if GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		return
	if prize_bull_node != null and is_instance_valid(prize_bull_node):
		if dragon_ref != null and is_instance_valid(dragon_ref) and dragon_ref.airlift_target == prize_bull_node:
			dragon_ref.toggle_airlift_grab()
		prize_bull_node.visible = false
	if farm_mgr != null and farm_mgr.has_method("deliver_prize_bull"):
		farm_mgr.deliver_prize_bull()

	GameState.player_coins += 110
	GameState.dragon_hoard_value += 60
	GameState.add_item("Van Dalen's Brass Cowbell")
	GameState.complete_caper(WorldCaperDirectorScript.CAPER_PRIZE_BULL)
	GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL, WorldCaperDirectorScript.STAGE_COMPLETE)

	if SoundManager != null and SoundManager.has_method("play_stinger"):
		SoundManager.play_stinger("caper_complete")

	caper_notice.emit("Lord Van Dalen's Prize Bull delivered to the Cattle Pen! (+110 coins, +60 hoard)")
	caper_completed.emit(WorldCaperDirectorScript.CAPER_PRIZE_BULL, "Lord Van Dalen's Prize Bull")


# ==============================================================================
# CAPER 3 (SIDE CAPER #2): FEN-MOONSHINE SMUGGLER RUN
# ==============================================================================

func _build_caper3_moonshine_run() -> void:
	var already_done := GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE)
	var oak_mat := _make_mat(Color(0.42, 0.28, 0.16), 0.85)
	var wax_mat := _make_mat(Color(0.76, 0.14, 0.14), 0.45)
	var copper_mat := _make_mat(Color(0.84, 0.48, 0.22), 0.30, 0.82)

	var offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(1.35, 0.65),
	]
	moonshine_crates.clear()
	for ci in range(offsets.size()):
		var cx := MOONSHINE_CRATE_XZ.x + offsets[ci].x
		var cz := MOONSHINE_CRATE_XZ.y + offsets[ci].y
		var cy := _sample_y(cx, cz, 0.5)

		var crate := RigidBody3D.new()
		crate.name = "MoonshineCrate_Smuggle_%d" % ci
		crate.mass = 1.5
		add_child(crate)
		crate.global_position = Vector3(cx, cy + 0.48, cz)

		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(0.82, 0.72, 0.82)
		col.shape = bshape
		crate.add_child(col)

		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.80, 0.70, 0.80)
		box.mesh = bm
		box.material_override = oak_mat
		crate.add_child(box)

		var band := MeshInstance3D.new()
		var bnd := BoxMesh.new()
		bnd.size = Vector3(0.83, 0.12, 0.83)
		band.mesh = bnd
		band.material_override = copper_mat
		crate.add_child(band)

		var seal := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.09
		sm.bottom_radius = 0.09
		sm.height = 0.04
		seal.mesh = sm
		seal.material_override = wax_mat
		seal.position = Vector3(0.0, 0.36, 0.0)
		crate.add_child(seal)

		moonshine_crates.append(crate)
		if already_done:
			crate.visible = false
			crate.freeze = true
		else:
			_register_prop(crate)


func complete_moonshine_run_caper() -> void:
	if GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE):
		return
	for crate in moonshine_crates:
		if is_instance_valid(crate):
			if dragon_ref != null and is_instance_valid(dragon_ref) and dragon_ref.airlift_target == crate:
				dragon_ref.toggle_airlift_grab()
			crate.visible = false
			crate.freeze = true

	GameState.player_coins += 95
	GameState.dragon_hoard_value += 45
	GameState.add_item("Bruges Smuggler's Wax Pass")
	GameState.set_caper_flag(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE, "passive_smuggle_unlocked", true)
	GameState.complete_caper(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE)
	GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE, WorldCaperDirectorScript.STAGE_COMPLETE)

	if SoundManager != null and SoundManager.has_method("play_stinger"):
		SoundManager.play_stinger("caper_complete")

	caper_notice.emit("Fen-Moonshine loaded onto the Smuggler's Barge! (+95 coins, +45 hoard, passive smuggling unlocked)")
	caper_completed.emit(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE, "Fen-Moonshine Smuggler Run")


# ==============================================================================
# PER-FRAME STEPPING
# ==============================================================================

func _get_still_pad_pos() -> Vector3:
	if farm_mgr != null and farm_mgr.has_method("get_delivery_pad_world_pos"):
		return farm_mgr.get_delivery_pad_world_pos()
	return Vector3(DEFAULT_STILL_PAD_XZ.x, _sample_y(DEFAULT_STILL_PAD_XZ.x, DEFAULT_STILL_PAD_XZ.y, 0.6), DEFAULT_STILL_PAD_XZ.y)


func _get_cattle_pen_pos() -> Vector3:
	if farm_mgr != null and farm_mgr.has_method("get_cattle_pen_world_pos"):
		return farm_mgr.get_cattle_pen_world_pos()
	return Vector3(DEFAULT_CATTLE_PEN_XZ.x, _sample_y(DEFAULT_CATTLE_PEN_XZ.x, DEFAULT_CATTLE_PEN_XZ.y, 0.6), DEFAULT_CATTLE_PEN_XZ.y)


func step_capers(delta: float, player, dragon) -> void:
	# Animate sluice winch crank & gate lowering
	if _sluice_anim_t > 0.0:
		_sluice_anim_t = maxf(0.0, _sluice_anim_t - delta * 0.55)
		if sluice_winch_wheel != null and is_instance_valid(sluice_winch_wheel):
			sluice_winch_wheel.rotation.x += delta * 6.0
		if sluice_gate_slab != null and is_instance_valid(sluice_gate_slab):
			sluice_gate_slab.position.y = lerpf(-0.9, 0.6, _sluice_anim_t)

	# --- Caper 1: Copper Boiler & Blood-Barge Heist ---
	if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		if player != null and is_instance_valid(player) and not _caper1_started_logged:
			var d_bastion := Vector2(player.global_position.x - BLOOD_QUAY_XZ.x, player.global_position.z - BLOOD_QUAY_XZ.y).length()
			if d_bastion < 28.0:
				_caper1_started_logged = true
				if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < WorldCaperDirectorScript.STAGE_STARTED:
					GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER, WorldCaperDirectorScript.STAGE_STARTED)

		if copper_still_body != null and is_instance_valid(copper_still_body) and copper_still_body.visible:
			var pad_pos := _get_still_pad_pos()
			var flat_d := Vector2(copper_still_body.global_position.x - pad_pos.x, copper_still_body.global_position.z - pad_pos.z).length()
			if flat_d <= 7.0:
				complete_copper_boiler_caper()
			elif Vector2(copper_still_body.global_position.x - BLOOD_BARGE_XZ.x, copper_still_body.global_position.z - BLOOD_BARGE_XZ.y).length() > 14.0:
				if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER) < WorldCaperDirectorScript.STAGE_HAULING:
					GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_COPPER_BOILER, WorldCaperDirectorScript.STAGE_HAULING)

		# Optional early bonus claim on SacredBloodReliquary if touched directly
		if not _reliquary_claimed and blood_reliquary_body != null and is_instance_valid(blood_reliquary_body) and blood_reliquary_body.visible:
			if player != null and is_instance_valid(player):
				if player.global_position.distance_to(blood_reliquary_body.global_position) <= 2.1:
					_reliquary_claimed = true
					blood_reliquary_body.visible = false
					blood_reliquary_body.freeze = true
					GameState.dragon_hoard_value += 50
					GameState.add_item("Inquisitor's Sacred Blood Reliquary")
					if SoundManager != null and SoundManager.has_method("play_coins"):
						SoundManager.play_coins()
					caper_notice.emit("Pocketed the Sacred Blood Reliquary! (+50 hoard)")

	# --- Caper 2: Lord Van Dalen's Prize Bull ---
	if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		_step_prize_bull(delta, player)

	# --- Caper 3: Fen-Moonshine Smuggler Run ---
	if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE):
		var barge_pos := Vector3(SMUGGLER_BARGE_XZ.x, _sample_y(SMUGGLER_BARGE_XZ.x, SMUGGLER_BARGE_XZ.y, 0.2), SMUGGLER_BARGE_XZ.y)
		for crate in moonshine_crates:
			if not is_instance_valid(crate) or not crate.visible:
				continue
			var d_smug := Vector2(crate.global_position.x - barge_pos.x, crate.global_position.z - barge_pos.z).length()
			if d_smug <= 9.0:
				complete_moonshine_run_caper()
				break


func _step_prize_bull(delta: float, player) -> void:
	if prize_bull_node == null or not is_instance_valid(prize_bull_node) or not prize_bull_node.visible:
		return

	var is_airlifted := bool(prize_bull_node.get_meta("airlifted", false))
	var is_tethered := prize_bull_node.has_meta("tethered_to")
	var move_speed := 0.0

	if not is_airlifted:
		var pos := prize_bull_node.global_position
		if is_tethered:
			if GameState.get_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL) < WorldCaperDirectorScript.STAGE_UNBOLTED:
				GameState.set_caper_stage(WorldCaperDirectorScript.CAPER_PRIZE_BULL, WorldCaperDirectorScript.STAGE_UNBOLTED)
			# SandboxPhysics3D pulls tethered livestock; keep bull grounded & facing travel dir
			var prev := pos
			var target_y := _sample_y(pos.x, pos.z, pos.y)
			pos.y = lerpf(pos.y, target_y, clampf(delta * 10.0, 0.0, 1.0))
			prize_bull_node.global_position = pos
			if player != null and is_instance_valid(player):
				var to_p := Vector2(player.global_position.x - pos.x, player.global_position.z - pos.z)
				if to_p.length() > 1.5:
					prize_bull_node.rotation.y = lerp_angle(prize_bull_node.rotation.y, atan2(to_p.x, to_p.y), delta * 4.5)
					move_speed = 2.4
		elif _bull_coaxed and player != null and is_instance_valid(player):
			var p3d := player as Node3D
			var to_p: Vector3 = (p3d.global_position - pos) if p3d != null else Vector3.ZERO
			to_p.y = 0.0
			var dist: float = to_p.length()
			if dist > 2.8 and dist < 24.0:
				var dir: Vector3 = to_p / maxf(dist, 0.001)
				move_speed = clampf((dist - 2.2) * 1.15, 1.4, 3.6)
				pos += dir * move_speed * delta
				pos.y = _sample_y(pos.x, pos.z, pos.y)
				prize_bull_node.global_position = pos
				prize_bull_node.rotation.y = lerp_angle(prize_bull_node.rotation.y, atan2(dir.x, dir.z), delta * 5.0)
			elif dist >= 24.0:
				_bull_coaxed = false
		else:
			# Gentle grazing figure-8 around NW Noble Pasture
			_bull_wander_t += delta * 0.28
			var target_x := _bull_home_pos.x + sin(_bull_wander_t) * 4.2
			var target_z := _bull_home_pos.z + sin(_bull_wander_t * 2.0) * 2.4
			var delta_xz := Vector2(target_x - pos.x, target_z - pos.z)
			if delta_xz.length() > 0.15:
				var step_dir := delta_xz.normalized()
				move_speed = 0.95
				pos.x += step_dir.x * move_speed * delta
				pos.z += step_dir.y * move_speed * delta
				pos.y = _sample_y(pos.x, pos.z, pos.y)
				prize_bull_node.global_position = pos
				prize_bull_node.rotation.y = lerp_angle(prize_bull_node.rotation.y, atan2(step_dir.x, step_dir.y), delta * 2.8)

	# Articulated leg/head/tail animation
	_bull_anim_t += delta * (1.2 + move_speed * 2.4)
	for li in range(_bull_legs.size()):
		if is_instance_valid(_bull_legs[li]):
			var phase := _bull_anim_t + (PI if (li == 1 or li == 2) else 0.0)
			_bull_legs[li].rotation.x = sin(phase) * clampf(move_speed * 0.18, 0.0, 0.45)
	if _bull_head != null and is_instance_valid(_bull_head):
		var graze_pitch := 0.35 + sin(_bull_anim_t * 0.6) * 0.12 if move_speed < 0.2 else 0.05
		_bull_head.rotation.x = lerpf(_bull_head.rotation.x, graze_pitch, delta * 4.0)
	if _bull_tail != null and is_instance_valid(_bull_tail):
		_bull_tail.rotation.z = sin(_bull_anim_t * 1.6) * 0.26

	# Check delivery to Water-Mill Cattle Pen (<9.5m)
	var pen_pos := _get_cattle_pen_pos()
	var pen_dist := Vector2(prize_bull_node.global_position.x - pen_pos.x, prize_bull_node.global_position.z - pen_pos.z).length()
	if pen_dist <= 9.5:
		complete_prize_bull_caper()


func get_active_caper_summary() -> String:
	var parts: Array[String] = []
	if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_COPPER_BOILER):
		parts.append("Copper Boiler Heist")
	if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_PRIZE_BULL):
		parts.append("Prize Bull")
	if not GameState.is_caper_complete(WorldCaperDirectorScript.CAPER_BRUGES_MOONSHINE):
		parts.append("Moonshine Run")
	if parts.is_empty():
		return "All Brabant Capers Complete!"
	return "Capers: " + " • ".join(parts)


func run_smoke_check() -> Dictionary:
	return {
		"ok": (
			copper_still_body != null and is_instance_valid(copper_still_body)
			and blood_reliquary_body != null and is_instance_valid(blood_reliquary_body)
			and powder_kegs.size() == 3
			and prize_bull_node != null and is_instance_valid(prize_bull_node)
			and moonshine_crates.size() == 2
		),
		"sluice_pulled": sluice_pulled,
		"culvert_unbolted": culvert_unbolted,
		"summary": get_active_caper_summary(),
	}
