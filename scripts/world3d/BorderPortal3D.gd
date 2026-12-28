class_name BorderPortal3D
extends Node3D

## Reusable Flemish stone-and-oak overworld travel landmark:
##   - portal_kind == "road": Heroic carved limestone Border Milestone Archway with
##     auto-triggered walk-through Area3D (armed after a 2.6s cooldown so spawns inside
##     a gate never bounce the player straight back out).
##   - portal_kind == "barge": River Barge Bell-Post & Mooring Landing activated manually
##     via [E] (is_player_near() + trigger_now()) so walking on docks is safe.

signal portal_triggered(target_region: String, target_spawn: String, banner_title: String, banner_sub: String)
signal seamless_crossing(target_region: String, banner_title: String, banner_sub: String)

var seamless_mode: bool = false
var portal_id: String = "portal"
var portal_kind: String = "road"
var portal_style: String = "rural_arch"
var target_region: String = ""
var target_spawn: String = "default"
var banner_title: String = ""
var banner_sub: String = ""
var sign_text: String = ""

var _arm_timer: float = 2.6
var _cooldown: float = 0.0
var _lantern_light: OmniLight3D = null
var _bell_pivot: Node3D = null
var _elapsed: float = 0.0
var _mat_cache: Dictionary = {}
var _tex_cache: Dictionary = {}


func setup(cfg: Dictionary) -> void:
	portal_id = str(cfg.get("portal_id", "portal"))
	portal_kind = str(cfg.get("portal_kind", "road"))
	portal_style = str(cfg.get("style", "rural_arch"))
	target_region = str(cfg.get("target_region", ""))
	target_spawn = str(cfg.get("target_spawn", "default"))
	banner_title = str(cfg.get("banner_title", "NEW REGION"))
	banner_sub = str(cfg.get("banner_sub", ""))
	sign_text = str(cfg.get("sign_text", ""))
	_arm_timer = float(cfg.get("arm_delay", 2.6))
	_cooldown = 0.0
	if cfg.has("seamless_mode"):
		seamless_mode = (cfg.get("seamless_mode") == true)

	name = "BorderPortal_" + portal_id

	for ch in get_children():
		ch.queue_free()
	_lantern_light = null
	_bell_pivot = null

	if portal_kind == "barge":
		_build_barge_bell_post()
	else:
		_build_road_milestone_archway()


func _process(delta: float) -> void:
	_elapsed += delta
	if _arm_timer > 0.0:
		_arm_timer = maxf(0.0, _arm_timer - delta)
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if _lantern_light != null and is_instance_valid(_lantern_light):
		_lantern_light.light_energy = 2.1 + sin(_elapsed * 5.8) * 0.24 + cos(_elapsed * 3.1) * 0.12
	if _bell_pivot != null and is_instance_valid(_bell_pivot):
		_bell_pivot.rotation.z = sin(_elapsed * 1.65) * 0.06


func is_player_near(ppos: Vector3, max_dist: float = 4.2) -> bool:
	return global_position.distance_to(ppos) <= max_dist


func trigger_now() -> void:
	if _cooldown > 0.0 or target_region.is_empty():
		return
	_cooldown = 3.0
	if seamless_mode and portal_kind == "road":
		seamless_crossing.emit(target_region, banner_title, banner_sub)
		return
	portal_triggered.emit(target_region, target_spawn, banner_title, banner_sub)


func _on_trigger_body_entered(body: Node3D) -> void:
	if portal_kind != "road":
		return
	if _arm_timer > 0.0 or _cooldown > 0.0:
		return
	if body == null or body.name != "PlayerBoy3D":
		return
	if target_region.is_empty():
		return
	_cooldown = 3.0
	if seamless_mode and portal_kind == "road":
		seamless_crossing.emit(target_region, banner_title, banner_sub)
		return
	portal_triggered.emit(target_region, target_spawn, banner_title, banner_sub)


func _make_mat(key: String, col: Color, rough: float = 0.88, metal: float = 0.0, emit_col: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	_mat_cache[key] = m
	return m


func _load_tex(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	_tex_cache[res_path] = tex
	return tex


func _make_pbr_mat(mat_name: String, tex_base: String, tint: Color, uv_scale: float = 0.55, rough: float = 0.90, metal: float = 0.0) -> StandardMaterial3D:
	if _mat_cache.has(mat_name):
		return _mat_cache[mat_name] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = mat_name
	m.albedo_color = tint
	var alb_path := ""
	var nrm_path := ""
	if tex_base.begins_with("res://"):
		alb_path = tex_base + ".png"
		nrm_path = tex_base + "_n.png"
	else:
		alb_path = "res://assets/models/village_poc/textures/%s_albedo.png" % tex_base
		nrm_path = "res://assets/models/village_poc/textures/%s_normal.png" % tex_base
	var alb := _load_tex(alb_path)
	if alb != null:
		m.albedo_texture = alb
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var nrm := _load_tex(nrm_path)
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.95
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	m.roughness = maxf(rough, 0.85) if metal <= 0.01 else rough
	m.metallic = metal
	if metal <= 0.01:
		m.metallic_specular = 0.14
	_mat_cache[mat_name] = m
	return m


func _add_box(parent: Node3D, bname: String, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = bname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = bname + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_cyl(parent: Node3D, cname: String, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 10, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = cname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = cname + "_Mesh"
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(r_top, r_bot)
	sh.height = h
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _build_road_milestone_archway() -> void:
	var is_city_gate := portal_id.find("brabantpoort") != -1 or portal_style == "city_gate"

	# Weathered masonry, limestone ashlar, Flemish brick, dark oak, slate, wrought iron & aged burnished gold
	var mat_stone := _make_pbr_mat("PortalStone", "stone_masonry", Color(0.66, 0.62, 0.56), 0.52, 0.90, 0.0)
	var mat_stone_lt := _make_pbr_mat("PortalStoneTrim", "res://assets/hd2d/textures/tex_limestone_ashlar", Color(0.76, 0.72, 0.64), 0.48, 0.88, 0.0)
	var mat_stone_dk := _make_pbr_mat("PortalStoneBase", "stone_masonry", Color(0.42, 0.40, 0.37), 0.58, 0.93, 0.0)
	var mat_brick := _make_pbr_mat("PortalCityBrick", "brick_flemish", Color(0.76, 0.62, 0.56), 0.58, 0.90, 0.0)
	var mat_bluestone := _make_pbr_mat("PortalCityBluestone", "res://assets/hd2d/textures/tex_limestone_ashlar", Color(0.46, 0.48, 0.52), 0.52, 0.89, 0.0)
	var mat_oak := _make_pbr_mat("PortalOak", "oak_timber", Color(0.74, 0.58, 0.42), 0.68, 0.88, 0.0)
	var mat_iron := _make_pbr_mat("PortalIron", "res://assets/hd2d/textures/tex_wrought_iron", Color(0.24, 0.24, 0.26), 1.20, 0.50, 0.68)
	var mat_slate := _make_pbr_mat("PortalMilestoneSlate", "res://assets/hd2d/textures/tex_slate_roof", Color(0.18, 0.19, 0.21), 1.15, 0.88, 0.0)
	var mat_lantern := _make_mat("PortalLanternGlass", Color(1.0, 0.80, 0.40), 0.38, 0.0, Color(1.0, 0.74, 0.32), 2.4)
	var mat_gold := _make_mat("PortalGoldCrest", Color(0.70, 0.54, 0.22), 0.44, 0.62)

	var mat_pier: Material = mat_brick if is_city_gate else mat_stone
	var mat_trim: Material = mat_bluestone if is_city_gate else mat_stone_lt
	var mat_base: Material = mat_bluestone if is_city_gate else mat_stone_dk
	var mat_lintel: Material = mat_brick if is_city_gate else mat_oak

	var plinth_w := 1.28 if is_city_gate else 1.18
	var pier_w := 1.02 if is_city_gate else 0.96
	var band_w := 1.16 if is_city_gate else 1.08
	var cap_w := 1.22 if is_city_gate else 1.14

	# Left & right stepped piers at x = ±2.6m (strictly overlapping perpendicular seams — zero coplanar faces!)
	for side in [-1.0, 1.0]:
		var px: float = float(side) * 2.6
		var side_tag := "L" if side < 0.0 else "R"
		_add_box(self, "ArchPlinth_" + side_tag, Vector3(plinth_w, 0.46, plinth_w), Vector3(px, 0.23, 0.0), mat_base)
		_add_box(self, "ArchPier_" + side_tag, Vector3(pier_w, 3.38, pier_w), Vector3(px, 2.13, 0.0), mat_pier)
		_add_box(self, "ArchBand_" + side_tag, Vector3(band_w, 0.20, band_w), Vector3(px, 3.05, 0.0), mat_trim)
		_add_box(self, "ArchCap_" + side_tag, Vector3(cap_w, 0.34, cap_w), Vector3(px, 3.97, 0.0), mat_trim)
		if is_city_gate:
			# Authentic Flemish bluestone speklagen bands along city gate piers
			for qi in range(4):
				var qy: float = 0.88 + float(qi) * 0.62
				_add_box(self, "ArchSpekBand_%s_%d" % [side_tag, qi], Vector3(1.12, 0.16, 1.12), Vector3(px, qy, 0.0), mat_bluestone)
		# Tapered finial sitting solidly into lintel cornice
		_add_box(self, "ArchFinialBase_" + side_tag, Vector3(0.66, 0.34, 0.66), Vector3(px, 5.07, 0.0), mat_trim)
		_add_cyl(self, "ArchFinialCap_" + side_tag, 0.06, 0.28, 0.44, Vector3(px, 5.44, 0.0), mat_base, 4, Vector3(0.0, 45.0, 0.0))

	# Proud lintel beam spanning y = 4.12..4.92 (w = 6.4m)
	_add_box(self, "ArchLintelSoffit", Vector3(5.96, 0.16, 0.88), Vector3(0.0, 4.20, 0.0), mat_base)
	_add_box(self, "ArchLintelCore", Vector3(6.40, 0.50, 1.06), Vector3(0.0, 4.51, 0.0), mat_lintel)
	_add_box(self, "ArchLintelCornice", Vector3(6.64, 0.18, 1.20), Vector3(0.0, 4.83, 0.0), mat_trim)

	if is_city_gate:
		# Stepped Flemish crow-stepped gable crown distinguishing city gates from rural arches
		_add_box(self, "CityGableStep1", Vector3(3.56, 0.28, 0.92), Vector3(0.0, 5.04, 0.0), mat_brick)
		_add_box(self, "CityGableCap1", Vector3(3.72, 0.10, 1.02), Vector3(0.0, 5.21, 0.0), mat_bluestone)
		_add_box(self, "CityGableStep2", Vector3(2.44, 0.30, 0.86), Vector3(0.0, 5.39, 0.0), mat_brick)
		_add_box(self, "CityGableCap2", Vector3(2.60, 0.10, 0.96), Vector3(0.0, 5.57, 0.0), mat_bluestone)
		_add_box(self, "CityGableStep3", Vector3(1.36, 0.32, 0.80), Vector3(0.0, 5.76, 0.0), mat_brick)
		_add_box(self, "CityGableCap3", Vector3(1.52, 0.10, 0.90), Vector3(0.0, 5.95, 0.0), mat_bluestone)
		_add_box(self, "CityGableApex", Vector3(0.60, 0.36, 0.62), Vector3(0.0, 6.16, 0.0), mat_bluestone)
		_add_cyl(self, "CityGableSpire", 0.04, 0.12, 0.46, Vector3(0.0, 6.55, 0.0), mat_iron, 6)

	# Flared Flemish diagonal oak knee braces properly angled from pier face to lintel soffit
	# + forged iron strap brackets proud by 0.025m on both ends
	for side in [-1.0, 1.0]:
		var btag := "L" if side < 0.0 else "R"
		var b_rot := Vector3(0.0, 0.0, float(side) * 38.0)
		_add_box(self, "ArchBrace_" + btag, Vector3(0.24, 1.32, 0.26), Vector3(float(side) * 1.78, 3.68, 0.0), mat_oak, b_rot)
		_add_box(self, "ArchBraceStrapPier_" + btag, Vector3(0.29, 0.14, 0.31), Vector3(float(side) * 2.02, 3.36, 0.0), mat_iron, b_rot)
		_add_box(self, "ArchBraceStrapLintel_" + btag, Vector3(0.29, 0.14, 0.31), Vector3(float(side) * 1.50, 4.04, 0.0), mat_iron, b_rot)

	# Center Flemish sculpted tapered heater-shield heraldic crest (zero emission, strictly non-overlapping planes!)
	_add_box(self, "ArchKeystone", Vector3(0.84, 1.02, 1.18), Vector3(0.0, 4.52, 0.0), mat_trim)
	for side_z in [1.0, -1.0]:
		var ztag := "F" if side_z > 0.0 else "B"
		var sz := float(side_z)
		# Tapered 3-tier forged-iron heater shield escutcheon (disjoint Y bands, 20mm proud of keystone ±0.590)
		_add_box(self, "ArchCrestRimTop_" + ztag, Vector3(0.62, 0.40, 0.056), Vector3(0.0, 4.69, sz * 0.638), mat_iron)
		_add_box(self, "ArchCrestRimMid_" + ztag, Vector3(0.46, 0.20, 0.056), Vector3(0.0, 4.385, sz * 0.638), mat_iron)
		_add_box(self, "ArchCrestRimTip_" + ztag, Vector3(0.16, 0.16, 0.056), Vector3(0.0, 4.165, sz * 0.638), mat_iron, Vector3(0.0, 0.0, 45.0))
		# Aged antique-gold tapered inner heater field (disjoint Y bands, 20mm proud of rim ±0.666)
		_add_box(self, "ArchCrestFieldTop_" + ztag, Vector3(0.48, 0.34, 0.036), Vector3(0.0, 4.69, sz * 0.704), mat_gold)
		_add_box(self, "ArchCrestFieldMid_" + ztag, Vector3(0.32, 0.19, 0.036), Vector3(0.0, 4.42, sz * 0.704), mat_gold)
		_add_box(self, "ArchCrestFieldTip_" + ztag, Vector3(0.12, 0.12, 0.036), Vector3(0.0, 4.235, sz * 0.704), mat_gold, Vector3(0.0, 0.0, 45.0))
		# High-contrast dark-iron Flemish heraldic cross relief (disjoint arms, 18mm proud of field ±0.722)
		_add_box(self, "ArchCrestCrossV_" + ztag, Vector3(0.10, 0.54, 0.024), Vector3(0.0, 4.58, sz * 0.752), mat_iron)
		_add_box(self, "ArchCrestCrossHL_" + ztag, Vector3(0.16, 0.10, 0.024), Vector3(-0.14, 4.66, sz * 0.752), mat_iron)
		_add_box(self, "ArchCrestCrossHR_" + ztag, Vector3(0.16, 0.10, 0.024), Vector3(0.14, 4.66, sz * 0.752), mat_iron)

	# Wrought-iron hanging lantern beneath archway center
	_add_cyl(self, "LanternChain", 0.035, 0.035, 0.52, Vector3(0.0, 3.88, 0.0), mat_iron, 6)
	_add_box(self, "LanternRoof", Vector3(0.38, 0.10, 0.38), Vector3(0.0, 3.57, 0.0), mat_iron)
	_add_box(self, "LanternCore", Vector3(0.26, 0.32, 0.26), Vector3(0.0, 3.35, 0.0), mat_lantern)
	_add_box(self, "LanternFloor", Vector3(0.32, 0.07, 0.32), Vector3(0.0, 3.15, 0.0), mat_iron)
	_lantern_light = OmniLight3D.new()
	_lantern_light.light_color = Color(1.0, 0.74, 0.36)
	_lantern_light.light_energy = 2.1
	_lantern_light.omni_range = 10.5
	_lantern_light.omni_attenuation = 1.4
	_lantern_light.position = Vector3(0.0, 3.30, 0.0)
	add_child(_lantern_light)

	# Carved limestone Roadside Milestone Obelisk + iron-framed dark slate inscription plaque
	var ox := 4.18 if is_city_gate else 3.94
	_add_box(self, "MilestonePlinth", Vector3(0.96, 0.34, 0.80), Vector3(ox, 0.17, 0.0), mat_base)
	_add_box(self, "MilestoneShaft", Vector3(0.76, 1.60, 0.56), Vector3(ox, 1.12, 0.0), mat_stone)
	_add_box(self, "MilestoneCap", Vector3(0.86, 0.18, 0.68), Vector3(ox, 1.99, 0.0), mat_trim)
	_add_cyl(self, "MilestoneCrown", 0.05, 0.29, 0.36, Vector3(ox, 2.24, 0.0), mat_base, 4, Vector3(0.0, 45.0, 0.0))

	if not sign_text.is_empty():
		for side_z in [1.0, -1.0]:
			var ztag := "F" if side_z > 0.0 else "B"
			# Dark slate plaque seated 5mm into shaft face (±0.28) with outer face at ±0.325
			# Iron cleats proud by 0.023m (outer face ±0.348) so ZERO Z-fight with plaque face!
			_add_box(self, "MilestonePlaque_" + ztag, Vector3(1.44, 0.84, 0.05), Vector3(ox, 1.24, float(side_z) * 0.300), mat_slate)
			_add_box(self, "MilestoneCleatTop_" + ztag, Vector3(1.50, 0.05, 0.096), Vector3(ox, 1.695, float(side_z) * 0.300), mat_iron)
			_add_box(self, "MilestoneCleatBot_" + ztag, Vector3(1.50, 0.05, 0.096), Vector3(ox, 0.785, float(side_z) * 0.300), mat_iron)
			var lbl := Label3D.new()
			lbl.name = "MilestoneText_" + ztag
			lbl.text = sign_text
			lbl.position = Vector3(ox, 1.24, float(side_z) * 0.354)
			if side_z < 0.0:
				lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl.font_size = 42
			lbl.pixel_size = 0.0033
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.width = 415.0
			lbl.modulate = Color(0.96, 0.91, 0.78, 1.0)
			lbl.outline_size = 8
			lbl.outline_modulate = Color(0.08, 0.06, 0.04, 0.96)
			lbl.shaded = false
			lbl.double_sided = false
			lbl.no_depth_test = false
			lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			add_child(lbl)

	# Walk-through Area3D inside archway
	var area := Area3D.new()
	area.name = "PortalTriggerArea"
	area.position = Vector3(0.0, 1.8, 0.0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.2, 3.6, 2.2)
	cs.shape = bs
	area.add_child(cs)
	area.body_entered.connect(_on_trigger_body_entered)
	add_child(area)


func _build_barge_bell_post() -> void:
	var mat_oak := _make_pbr_mat("BargeOak", "oak_timber", Color(0.46, 0.33, 0.22), 0.72, 0.90, 0.0)
	var mat_oak_dk := _make_pbr_mat("BargeOakDark", "oak_timber", Color(0.30, 0.21, 0.14), 0.76, 0.92, 0.0)
	var mat_stone := _make_pbr_mat("BargePlinth", "stone_masonry", Color(0.56, 0.53, 0.48), 0.62, 0.90, 0.0)
	var mat_bronze := _make_mat("BargeBellBronze", Color(0.66, 0.50, 0.22), 0.38, 0.76)
	var mat_iron := _make_pbr_mat("BargeIron", "res://assets/hd2d/textures/tex_wrought_iron", Color(0.24, 0.24, 0.26), 1.20, 0.48, 0.70)
	var mat_board := _make_pbr_mat("BargeSignBoard", "res://assets/hd2d/textures/tex_slate_roof", Color(0.18, 0.19, 0.21), 1.15, 0.90, 0.0)
	var mat_lantern := _make_mat("BargeLanternGlass", Color(1.0, 0.80, 0.40), 0.38, 0.0, Color(1.0, 0.74, 0.32), 2.3)

	# Heavy stone & oak mooring bollard on dockside
	_add_cyl(self, "MooringPlinth", 0.36, 0.42, 0.22, Vector3(-0.95, 0.11, 0.35), mat_stone, 10)
	_add_cyl(self, "MooringBollard", 0.20, 0.24, 0.78, Vector3(-0.95, 0.62, 0.35), mat_oak_dk, 10)
	_add_cyl(self, "MooringCap", 0.25, 0.25, 0.12, Vector3(-0.95, 1.07, 0.35), mat_oak, 10)

	# Carved timber gallows post for the harbor signal bell
	_add_box(self, "PostBase", Vector3(0.56, 0.28, 0.56), Vector3(0.0, 0.14, 0.0), mat_stone)
	_add_box(self, "BellPost", Vector3(0.26, 3.20, 0.26), Vector3(0.0, 1.88, 0.0), mat_oak_dk)
	_add_box(self, "BellArm", Vector3(1.28, 0.18, 0.20), Vector3(0.48, 3.30, 0.0), mat_oak)
	_add_box(self, "BellBrace", Vector3(0.14, 0.74, 0.14), Vector3(0.32, 2.94, 0.0), mat_oak, Vector3(0.0, 0.0, -45.0))

	# Gently swaying bronze bell assembly (StaticBody3D wrapper so meshes are collision-backed)
	_bell_pivot = Node3D.new()
	_bell_pivot.name = "BellPivot"
	_bell_pivot.position = Vector3(0.86, 3.20, 0.0)
	add_child(_bell_pivot)
	_add_cyl(_bell_pivot, "BellStrap", 0.03, 0.03, 0.28, Vector3(0.0, -0.14, 0.0), mat_iron, 6)
	_add_cyl(_bell_pivot, "BellDome", 0.14, 0.24, 0.34, Vector3(0.0, -0.46, 0.0), mat_bronze, 12)
	_add_cyl(_bell_pivot, "BellLip", 0.25, 0.29, 0.10, Vector3(0.0, -0.68, 0.0), mat_bronze, 12)

	# Warm harbor lantern on opposite side of post
	_add_box(self, "LanternBracket", Vector3(0.48, 0.08, 0.08), Vector3(-0.32, 2.66, 0.0), mat_iron)
	_add_box(self, "PostLanternCore", Vector3(0.22, 0.28, 0.22), Vector3(-0.52, 2.42, 0.0), mat_lantern)
	_add_box(self, "PostLanternRoof", Vector3(0.30, 0.08, 0.30), Vector3(-0.52, 2.60, 0.0), mat_iron)
	_lantern_light = OmniLight3D.new()
	_lantern_light.light_color = Color(1.0, 0.74, 0.36)
	_lantern_light.light_energy = 2.0
	_lantern_light.omni_range = 9.5
	_lantern_light.omni_attenuation = 1.4
	_lantern_light.position = Vector3(-0.52, 2.40, 0.0)
	add_child(_lantern_light)

	# Carved wooden harbor signpost
	_add_box(self, "SignBoard", Vector3(1.56, 0.68, 0.10), Vector3(0.0, 1.98, 0.20), mat_board)
	_add_box(self, "SignTrimTop", Vector3(1.64, 0.07, 0.14), Vector3(0.0, 2.35, 0.20), mat_oak)
	_add_box(self, "SignTrimBot", Vector3(1.64, 0.07, 0.14), Vector3(0.0, 1.61, 0.20), mat_oak)

	if not sign_text.is_empty():
		var lbl := Label3D.new()
		lbl.name = "HarborSignText"
		lbl.text = sign_text
		lbl.position = Vector3(0.0, 1.98, 0.275)
		lbl.font_size = 38
		lbl.pixel_size = 0.0040
		lbl.modulate = Color(0.96, 0.91, 0.78, 1.0)
		lbl.outline_size = 7
		lbl.outline_modulate = Color(0.08, 0.06, 0.04, 0.96)
		lbl.shaded = false
		lbl.double_sided = false
		lbl.no_depth_test = false
		lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(lbl)
