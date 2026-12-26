class_name BorderPortal3D
extends Node3D

## Reusable Flemish stone-and-oak overworld travel landmark:
##   - portal_kind == "road": Heroic carved limestone Border Milestone Archway with
##     auto-triggered walk-through Area3D (armed after a 2.6s cooldown so spawns inside
##     a gate never bounce the player straight back out).
##   - portal_kind == "barge": River Barge Bell-Post & Mooring Landing activated manually
##     via [E] (is_player_near() + trigger_now()) so walking on docks is safe.

signal portal_triggered(target_region: String, target_spawn: String, banner_title: String, banner_sub: String)

var portal_id: String = "portal"
var portal_kind: String = "road"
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


func setup(cfg: Dictionary) -> void:
	portal_id = str(cfg.get("portal_id", "portal"))
	portal_kind = str(cfg.get("portal_kind", "road"))
	target_region = str(cfg.get("target_region", ""))
	target_spawn = str(cfg.get("target_spawn", "default"))
	banner_title = str(cfg.get("banner_title", "NEW REGION"))
	banner_sub = str(cfg.get("banner_sub", ""))
	sign_text = str(cfg.get("sign_text", ""))
	_arm_timer = float(cfg.get("arm_delay", 2.6))
	_cooldown = 0.0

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
	var mat_stone := _make_mat("PortalStone", Color(0.56, 0.53, 0.48), 0.90, 0.0)
	var mat_stone_lt := _make_mat("PortalStoneTrim", Color(0.68, 0.64, 0.57), 0.87, 0.0)
	var mat_stone_dk := _make_mat("PortalStoneBase", Color(0.42, 0.40, 0.37), 0.92, 0.0)
	var mat_oak := _make_mat("PortalOak", Color(0.32, 0.22, 0.14), 0.88, 0.0)
	var mat_iron := _make_mat("PortalIron", Color(0.18, 0.18, 0.20), 0.46, 0.72)
	var mat_lantern := _make_mat("PortalLanternGlass", Color(1.0, 0.80, 0.40), 0.38, 0.0, Color(1.0, 0.74, 0.32), 2.4)
	var mat_gold := _make_mat("PortalGoldCrest", Color(0.76, 0.58, 0.24), 0.38, 0.78)

	# Left & right stepped limestone piers at x = ±2.6m (strict Y separation — zero coplanar faces!)
	for side in [-1.0, 1.0]:
		var px: float = float(side) * 2.6
		var side_tag := "L" if side < 0.0 else "R"
		_add_box(self, "ArchPlinth_" + side_tag, Vector3(1.12, 0.46, 1.12), Vector3(px, 0.23, 0.0), mat_stone_dk)
		_add_box(self, "ArchPier_" + side_tag, Vector3(0.95, 3.30, 0.95), Vector3(px, 2.13, 0.0), mat_stone)
		_add_box(self, "ArchBand_" + side_tag, Vector3(1.04, 0.20, 1.04), Vector3(px, 3.05, 0.0), mat_stone_lt)
		_add_box(self, "ArchCap_" + side_tag, Vector3(1.09, 0.34, 1.09), Vector3(px, 3.97, 0.0), mat_stone_lt)
		# Small tapered finial sitting proud above cornice
		_add_box(self, "ArchFinialBase_" + side_tag, Vector3(0.62, 0.32, 0.62), Vector3(px, 5.10, 0.0), mat_stone_lt)
		_add_cyl(self, "ArchFinialCap_" + side_tag, 0.06, 0.26, 0.42, Vector3(px, 5.47, 0.0), mat_stone_dk, 4, Vector3(0.0, 45.0, 0.0))

	# Proud timber-and-stone lintel beam spanning y = 4.28..4.82 (w = 6.4m)
	_add_box(self, "ArchLintelCore", Vector3(6.40, 0.46, 1.06), Vector3(0.0, 4.55, 0.0), mat_oak)
	_add_box(self, "ArchLintelCornice", Vector3(6.62, 0.16, 1.18), Vector3(0.0, 4.86, 0.0), mat_stone_lt)
	_add_box(self, "ArchLintelSoffit", Vector3(5.96, 0.12, 0.88), Vector3(0.0, 4.22, 0.0), mat_stone_dk)

	# Flared Flemish diagonal knee braces tucked under corners
	for side in [-1.0, 1.0]:
		var btag := "L" if side < 0.0 else "R"
		_add_box(self, "ArchBrace_" + btag, Vector3(0.24, 1.15, 0.26), Vector3(float(side) * 1.92, 3.82, 0.0), mat_oak, Vector3(0.0, 0.0, float(side) * -42.0))

	# Center Flemish lion keystone crest
	_add_box(self, "ArchKeystone", Vector3(0.72, 0.88, 1.24), Vector3(0.0, 4.58, 0.0), mat_stone_lt)
	_add_box(self, "ArchCrestShield", Vector3(0.42, 0.50, 0.08), Vector3(0.0, 4.58, 0.66), mat_gold)
	_add_box(self, "ArchCrestShieldBack", Vector3(0.42, 0.50, 0.08), Vector3(0.0, 4.58, -0.66), mat_gold)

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

	# Carved limestone Roadside Milestone Obelisk at x = +3.65m
	var ox := 3.65
	_add_box(self, "MilestonePlinth", Vector3(0.92, 0.34, 0.78), Vector3(ox, 0.17, 0.0), mat_stone_dk)
	_add_box(self, "MilestoneShaft", Vector3(0.74, 1.56, 0.56), Vector3(ox, 1.13, 0.0), mat_stone)
	_add_box(self, "MilestoneCap", Vector3(0.84, 0.18, 0.66), Vector3(ox, 2.00, 0.0), mat_stone_lt)
	_add_cyl(self, "MilestoneCrown", 0.05, 0.28, 0.34, Vector3(ox, 2.27, 0.0), mat_stone_dk, 4, Vector3(0.0, 45.0, 0.0))

	if not sign_text.is_empty():
		for side_z in [1.0, -1.0]:
			var lbl := Label3D.new()
			lbl.name = "MilestoneText_" + ("F" if side_z > 0.0 else "B")
			lbl.text = sign_text
			lbl.position = Vector3(ox, 1.24, float(side_z) * 0.31)
			if side_z < 0.0:
				lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			lbl.font_size = 24
			lbl.pixel_size = 0.0052
			lbl.modulate = Color(0.16, 0.13, 0.09)
			lbl.outline_size = 2
			lbl.outline_modulate = Color(0.86, 0.81, 0.70, 0.65)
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
	var mat_oak := _make_mat("BargeOak", Color(0.30, 0.21, 0.14), 0.90, 0.0)
	var mat_oak_dk := _make_mat("BargeOakDark", Color(0.20, 0.14, 0.09), 0.92, 0.0)
	var mat_stone := _make_mat("BargePlinth", Color(0.50, 0.48, 0.44), 0.90, 0.0)
	var mat_bronze := _make_mat("BargeBellBronze", Color(0.66, 0.50, 0.22), 0.36, 0.80)
	var mat_iron := _make_mat("BargeIron", Color(0.19, 0.19, 0.21), 0.48, 0.70)
	var mat_board := _make_mat("BargeSignBoard", Color(0.26, 0.18, 0.12), 0.91, 0.0)
	var mat_lantern := _make_mat("BargeLanternGlass", Color(1.0, 0.80, 0.40), 0.38, 0.0, Color(1.0, 0.74, 0.32), 2.3)

	# Heavy stone & oak mooring bollard on dockside
	_add_cyl(self, "MooringPlinth", 0.36, 0.42, 0.22, Vector3(-0.95, 0.11, 0.35), mat_stone, 10)
	_add_cyl(self, "MooringBollard", 0.20, 0.24, 0.78, Vector3(-0.95, 0.62, 0.35), mat_oak_dk, 10)
	_add_cyl(self, "MooringCap", 0.25, 0.25, 0.12, Vector3(-0.95, 1.07, 0.35), mat_oak, 10)

	# Carved timber gallows post for the harbor signal bell
	_add_box(self, "PostBase", Vector3(0.56, 0.28, 0.56), Vector3(0.0, 0.14, 0.0), mat_stone)
	_add_box(self, "BellPost", Vector3(0.26, 3.20, 0.26), Vector3(0.0, 1.88, 0.0), mat_oak_dk)
	_add_box(self, "BellArm", Vector3(1.18, 0.18, 0.20), Vector3(0.46, 3.30, 0.0), mat_oak)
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
	_add_box(self, "SignBoard", Vector3(1.48, 0.62, 0.10), Vector3(0.0, 1.98, 0.20), mat_board)
	_add_box(self, "SignTrimTop", Vector3(1.56, 0.07, 0.14), Vector3(0.0, 2.33, 0.20), mat_oak)
	_add_box(self, "SignTrimBot", Vector3(1.56, 0.07, 0.14), Vector3(0.0, 1.63, 0.20), mat_oak)

	if not sign_text.is_empty():
		var lbl := Label3D.new()
		lbl.name = "HarborSignText"
		lbl.text = sign_text
		lbl.position = Vector3(0.0, 1.98, 0.27)
		lbl.font_size = 24
		lbl.pixel_size = 0.0052
		lbl.modulate = Color(0.95, 0.88, 0.72)
		lbl.outline_size = 3
		lbl.outline_modulate = Color(0.10, 0.07, 0.04, 0.90)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(lbl)
