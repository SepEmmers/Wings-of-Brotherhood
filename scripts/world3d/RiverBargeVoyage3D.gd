class_name RiverBargeVoyage3D
extends Node3D

## Real-Time Physical RDR-Style River Barge Voyage across the Flemish Waterways.
## Replaces instant barge teleports with a paid, scenic, real-time physical river voyage:
##   - Port of Bruges Zwin Wharf (-575, 18)
##     <-> Bruges-Ghent Vaart (Z ~ +164)
##     <-> Ghent River Leie & Korenlei Barge Basin (-209.5, 46.0)
##     <-> Ghent-Brabant Vaart (Z ~ +166..+207)
##     <-> Brabant Reed-Fens River & Smuggler's Quay (+278.5, +84.8)
##
## Features:
##   - Small authentic ferryman fare (6 Groats per leg, 10 Groats cross-kingdom; never softlocks if broke)
##   - Physical Flemish timber cargo barge (AnimatableBody3D deck, tarred strakes, stacked casks,
##     glowing bow lantern, rhythmic poling Ferryman, trailing hull wake ripples on the water shader!)
##   - Live district streaming as the barge travels across the seamless 1.6 km map
##   - Player can free-look, cycle 4 RDR Cinematic River Camera angles ([C]), Doze/Skip to Arrival ([X]),
##     or jump overboard mid-voyage ([Space]) to swim ashore anywhere!

signal voyage_started(from_id: String, to_id: String, fare: int)
signal voyage_arrived(to_id: String)
signal voyage_disembarked_early(world_pos: Vector3)
signal voyage_notice(text: String)

const WorldAtlas3DScript := preload("res://scripts/world3d/WorldAtlas3D.gd")

const WATER_Y := -0.48
const BASE_SPEED_MPS := 11.4
const CAMERA_MODE_LABELS := [
	"Passenger Free-Look",
	"Waterside Bank Cam",
	"Bow Quarter Cam",
	"Aerial Riverbank Glide",
]

# Continuous all-water waypoint legs strictly inside carved canals & rivers (Y = WATER_Y)
const LEG_BRUGES_TO_GHENT_JUNCTION: Array[Vector2] = [
	Vector2(-575.5, 18.0),
	Vector2(-576.0, 44.0),
	Vector2(-570.0, 96.0),
	Vector2(-548.0, 144.0),
	Vector2(-504.0, 162.0),
	Vector2(-428.0, 164.0),
	Vector2(-320.0, 164.0),
	Vector2(-200.0, 164.0),
]

const LEG_GHENT_JUNCTION_TO_BASIN: Array[Vector2] = [
	Vector2(-200.0, 164.0),
	Vector2(-200.0, 138.0),
	Vector2(-198.2, 92.0),
	Vector2(-202.2, 58.0),
	Vector2(-209.5, 46.0),
]

const LEG_GHENT_JUNCTION_TO_BRABANT: Array[Vector2] = [
	Vector2(-200.0, 164.0),
	Vector2(-68.0, 166.0),
	Vector2(35.0, 176.0),
	Vector2(138.0, 206.0),
	Vector2(235.0, 207.0),
	Vector2(235.5, 188.0),
	Vector2(251.5, 156.0),
	Vector2(267.5, 122.0),
	Vector2(276.8, 98.0),
	Vector2(278.5, 84.8),
]

const PORT_QUAY_LANDINGS := {
	"port_of_bruges": {"spawn": "barge_landing", "name": "Port of Bruges (Zwin Wharf)"},
	"ghent_city": {"spawn": "barge_landing", "name": "Ghent (Korenlei Quay)"},
	"brabant_fens": {"spawn": "smuggler", "name": "Brabant Fens (Smuggler's Reed Quay)"},
}

var _overworld = null
var _loader = null
var _barge_body: AnimatableBody3D = null
var _barge_col: CollisionShape3D = null
var _oar_pivot: Node3D = null
var _ferryman_node: Node3D = null
var _bow_lantern: OmniLight3D = null
var _wake_particles: CPUParticles3D = null
var _cinematic_cam: Camera3D = null
var _hud_layer: CanvasLayer = null
var _hud_label: Label = null
var _hud_progress: ProgressBar = null

var is_voyaging: bool = false
var from_district: String = ""
var to_district: String = ""
var _route_pts: Array[Vector2] = []
var _cum_dist: Array[float] = []
var _total_dist: float = 0.0
var _traveled_dist: float = 0.0
var _cur_speed: float = 0.0
var _cur_vel: Vector3 = Vector3.ZERO
var _voyage_time: float = 0.0
var _oar_phase: float = 0.0
var _camera_mode: int = 0
var _splash_cd: float = 0.0
var _drift_out_timer: float = 0.0
var _mat_cache: Dictionary = {}


func setup(overworld_ref, asset_loader) -> void:
	name = "RiverBargeVoyage3D"
	for ch in get_children():
		ch.queue_free()
	_overworld = overworld_ref
	_loader = asset_loader
	is_voyaging = false
	_drift_out_timer = 0.0
	_build_barge_vessel()
	_build_voyage_hud()
	_barge_body.visible = false
	if _barge_col != null:
		_barge_col.disabled = true


func _make_mat(key: String, col: Color, rough: float = 0.86, metal: float = 0.0, emit_col: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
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


func _mark_exempt(node: Node) -> void:
	node.set_meta("col_audit_exempt", true)
	node.set_meta("zfight_ignore", true)
	for ch in node.get_children():
		_mark_exempt(ch)


func _add_part(parent: Node3D, pname: String, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = pname
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _build_barge_vessel() -> void:
	_barge_body = AnimatableBody3D.new()
	_barge_body.name = "FlemishRiverBarge"
	_barge_body.sync_to_physics = false
	add_child(_barge_body)

	var mat_hull := _make_mat("BargeHullTar", Color(0.24, 0.16, 0.10), 0.88)
	var mat_deck := _make_mat("BargeDeckOak", Color(0.46, 0.31, 0.18), 0.86)
	var mat_trim := _make_mat("BargeTrim", Color(0.32, 0.21, 0.13), 0.88)
	var mat_bale := _make_mat("BargeLinen", Color(0.60, 0.54, 0.42), 0.95)
	var mat_brass := _make_mat("BargeBrass", Color(0.74, 0.56, 0.22), 0.36, 0.78)
	var mat_lantern := _make_mat("BargeLantern", Color(1.0, 0.82, 0.42), 0.35, 0.0, Color(1.0, 0.72, 0.24), 2.1)

	# Solid walkable deck collider (disabled whenever barge is inactive so it NEVER leaves an invisible wall!)
	_barge_col = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.85, 0.36, 7.60)
	_barge_col.shape = sh
	_barge_col.position = Vector3(0.0, 0.14, 0.0)
	_barge_col.disabled = true
	_barge_body.add_child(_barge_col)

	# Flat-bottomed Flemish cargo hull (+Z = bow/forward, -Z = stern)
	var hull_m := BoxMesh.new()
	hull_m.size = Vector3(2.86, 0.72, 7.40)
	_add_part(_barge_body, "HullMain", hull_m, Vector3(0.0, 0.04, 0.0), mat_hull)
	var prow_m := PrismMesh.new()
	prow_m.size = Vector3(2.82, 0.68, 1.55)
	_add_part(_barge_body, "HullBow", prow_m, Vector3(0.0, 0.12, 4.35), mat_hull, Vector3(90.0, 0.0, 0.0))

	# Planked deck & gunwale coaming
	var deck_m := BoxMesh.new()
	deck_m.size = Vector3(2.60, 0.12, 7.10)
	_add_part(_barge_body, "DeckPlanks", deck_m, Vector3(0.0, 0.44, 0.0), mat_deck)
	var gun_m := BoxMesh.new()
	gun_m.size = Vector3(0.16, 0.42, 7.20)
	_add_part(_barge_body, "GunwaleL", gun_m, Vector3(-1.35, 0.62, 0.0), mat_trim)
	_add_part(_barge_body, "GunwaleR", gun_m, Vector3(1.35, 0.62, 0.0), mat_trim)
	var stern_m := BoxMesh.new()
	stern_m.size = Vector3(2.82, 0.46, 0.18)
	_add_part(_barge_body, "SternRail", stern_m, Vector3(0.0, 0.64, -3.55), mat_trim)

	# Side gunwale passenger bench along port side (keeps center deck clear so standing player NEVER clips bench!)
	var bench_m := BoxMesh.new()
	bench_m.size = Vector3(0.48, 0.14, 1.90)
	_add_part(_barge_body, "PassengerBench", bench_m, Vector3(-0.96, 0.82, -0.35), mat_deck)
	var bleg_m := BoxMesh.new()
	bleg_m.size = Vector3(0.44, 0.32, 0.12)
	_add_part(_barge_body, "BenchLegA", bleg_m, Vector3(-0.96, 0.62, -1.05), mat_trim)
	_add_part(_barge_body, "BenchLegB", bleg_m, Vector3(-0.96, 0.62, 0.35), mat_trim)
	var cask_m := CylinderMesh.new()
	cask_m.top_radius = 0.30
	cask_m.bottom_radius = 0.32
	cask_m.height = 0.82
	cask_m.radial_segments = 8
	_add_part(_barge_body, "CargoCaskA", cask_m, Vector3(-0.68, 0.90, 1.55), mat_deck)
	_add_part(_barge_body, "CargoCaskB", cask_m, Vector3(0.64, 0.90, 1.72), mat_trim)
	var bale_m := BoxMesh.new()
	bale_m.size = Vector3(1.12, 0.62, 1.18)
	_add_part(_barge_body, "LinenBale", bale_m, Vector3(0.02, 0.80, 2.38), mat_bale)

	# Bow lantern post & warm light
	var lpost_m := CylinderMesh.new()
	lpost_m.top_radius = 0.045
	lpost_m.bottom_radius = 0.06
	lpost_m.height = 1.65
	lpost_m.radial_segments = 6
	_add_part(_barge_body, "BowLanternPost", lpost_m, Vector3(0.0, 1.28, 3.35), mat_trim)
	var lcap_m := CylinderMesh.new()
	lcap_m.top_radius = 0.04
	lcap_m.bottom_radius = 0.16
	lcap_m.height = 0.16
	lcap_m.radial_segments = 6
	_add_part(_barge_body, "BowLanternCap", lcap_m, Vector3(0.0, 2.12, 3.35), mat_brass)
	var lglass_m := BoxMesh.new()
	lglass_m.size = Vector3(0.18, 0.26, 0.18)
	_add_part(_barge_body, "BowLanternGlass", lglass_m, Vector3(0.0, 1.94, 3.35), mat_lantern)
	_bow_lantern = OmniLight3D.new()
	_bow_lantern.light_color = Color(1.0, 0.78, 0.38)
	_bow_lantern.light_energy = 2.4
	_bow_lantern.omni_range = 14.0
	_bow_lantern.shadow_enabled = false
	_bow_lantern.position = Vector3(0.0, 1.94, 3.45)
	_barge_body.add_child(_bow_lantern)

	# Ferryman at the stern gripping & working the sweep oar (relaxed idle animation — zero A-pose!)
	if _loader != null and _loader.has_method("instantiate_glb"):
		_ferryman_node = _loader.instantiate_glb("char_dockhand_3d")
		if _ferryman_node != null:
			_ferryman_node.name = "BargeFerryman"
			_ferryman_node.position = Vector3(-0.28, 0.50, -2.55)
			_ferryman_node.rotation_degrees = Vector3(0.0, 22.0, 0.0)
			_barge_body.add_child(_ferryman_node)
			var fap: AnimationPlayer = _ferryman_node.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if fap != null:
				for a_name in fap.get_animation_list():
					if str(a_name).to_lower().find("idle") != -1:
						var anim := fap.get_animation(a_name)
						if anim != null:
							anim.loop_mode = Animation.LOOP_LINEAR
						fap.play(a_name)
						break

	_oar_pivot = Node3D.new()
	_oar_pivot.name = "SweepOarPivot"
	_oar_pivot.position = Vector3(0.16, 1.18, -2.95)
	_barge_body.add_child(_oar_pivot)
	var oar_m := CylinderMesh.new()
	oar_m.top_radius = 0.032
	oar_m.bottom_radius = 0.040
	oar_m.height = 3.85
	oar_m.radial_segments = 6
	_add_part(_oar_pivot, "SweepShaft", oar_m, Vector3(0.0, -0.30, -0.95), mat_deck, Vector3(72.0, 0.0, 0.0))
	var blade_m := BoxMesh.new()
	blade_m.size = Vector3(0.24, 0.05, 0.85)
	_add_part(_oar_pivot, "SweepBlade", blade_m, Vector3(0.0, -0.92, -2.72), mat_trim, Vector3(18.0, 0.0, 0.0))

	# Trailing bow foam wake spray
	_wake_particles = CPUParticles3D.new()
	_wake_particles.name = "BargeWakeFoam"
	_wake_particles.position = Vector3(0.0, 0.06, 3.85)
	_wake_particles.emitting = false
	_wake_particles.amount = 28
	_wake_particles.lifetime = 0.95
	_wake_particles.direction = Vector3(0.0, 0.22, -1.0)
	_wake_particles.spread = 36.0
	_wake_particles.initial_velocity_min = 1.4
	_wake_particles.initial_velocity_max = 3.0
	_wake_particles.gravity = Vector3(0.0, -3.2, 0.0)
	var pm := SphereMesh.new()
	pm.radius = 0.14
	pm.height = 0.12
	pm.radial_segments = 5
	pm.rings = 3
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.84, 0.86, 0.82, 0.72)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.roughness = 0.85
	pm.material = pmat
	_wake_particles.mesh = pm
	_barge_body.add_child(_wake_particles)

	_cinematic_cam = Camera3D.new()
	_cinematic_cam.name = "BargeCinematicCam"
	_cinematic_cam.fov = 52.0
	_cinematic_cam.far = 920.0
	add_child(_cinematic_cam)

	_mark_exempt(_barge_body)


func _build_voyage_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "RiverBargeHUD"
	_hud_layer.layer = 16
	_hud_layer.visible = false
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 260.0
	panel.offset_right = -260.0
	panel.offset_top = -84.0
	panel.offset_bottom = -18.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.06, 0.76)
	sb.border_color = Color(0.72, 0.56, 0.28, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	_hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	_hud_label = Label.new()
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.add_theme_font_size_override("font_size", 14)
	_hud_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.76))
	vbox.add_child(_hud_label)

	_hud_progress = ProgressBar.new()
	_hud_progress.min_value = 0.0
	_hud_progress.max_value = 100.0
	_hud_progress.show_percentage = false
	_hud_progress.custom_minimum_size = Vector2(0.0, 8.0)
	vbox.add_child(_hud_progress)


func get_fare(from_id: String, to_id: String) -> int:
	if (from_id == "port_of_bruges" and to_id == "brabant_fens") or (from_id == "brabant_fens" and to_id == "port_of_bruges"):
		return 10
	return 6


func open_barge_menu(from_id: String, director = null) -> bool:
	if is_voyaging:
		return true
	if not PORT_QUAY_LANDINGS.has(from_id):
		return false

	var dest_order: Array[String] = []
	for pid in ["port_of_bruges", "ghent_city", "brabant_fens"]:
		if pid != from_id:
			dest_order.append(pid)

	if director != null and director.ui != null and director.ui.has_method("show_dialogue_with_choices"):
		var choices: Array = []
		var player_coins: int = int(GameState.player_coins) if GameState != null else 0
		for dst in dest_order:
			var fare := get_fare(from_id, dst)
			var dst_label: String = str((PORT_QUAY_LANDINGS[dst] as Dictionary)["name"])
			var cost_txt := "%d Groats" % fare if player_coins >= fare else ("All %d Groats" % player_coins if player_coins > 0 else "Ride on credit")
			var target_dst := dst
			var target_fare := fare
			choices.append({
				"label": "Sail to %s (%s)" % [dst_label, cost_txt],
				"callback": func():
					start_voyage(from_id, target_dst, target_fare)
			})
		choices.append({"label": "Stay on the quay", "callback": func(): pass})

		var greeting := "Cast off down the Vaart, lad? Six groats a leg, ten across Flanders — sit back and watch the mills go by."
		if player_coins < 6:
			greeting = "Light in the purse? Hop aboard anyway and lend a hand with the bow line if we snag."
		director.ui.show_dialogue_with_choices("River Ferryman", "portrait_uncle.png", greeting, choices)
		return true

	# Headless / fallback: sail straight to the first destination
	return start_voyage(from_id, dest_order[0], get_fare(from_id, dest_order[0]))


func _append_pts(dst: Array[Vector2], src: Array[Vector2], reverse_order: bool) -> void:
	if reverse_order:
		for i in range(src.size() - 1, -1, -1):
			var p: Vector2 = src[i]
			if dst.is_empty() or dst[dst.size() - 1].distance_squared_to(p) > 0.25:
				dst.append(p)
	else:
		for i in range(src.size()):
			var p: Vector2 = src[i]
			if dst.is_empty() or dst[dst.size() - 1].distance_squared_to(p) > 0.25:
				dst.append(p)


func build_route_points(from_id: String, to_id: String) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	if from_id == "port_of_bruges" and to_id == "ghent_city":
		_append_pts(pts, LEG_BRUGES_TO_GHENT_JUNCTION, false)
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BASIN, false)
	elif from_id == "ghent_city" and to_id == "port_of_bruges":
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BASIN, true)
		_append_pts(pts, LEG_BRUGES_TO_GHENT_JUNCTION, true)
	elif from_id == "ghent_city" and to_id == "brabant_fens":
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BASIN, true)
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BRABANT, false)
	elif from_id == "brabant_fens" and to_id == "ghent_city":
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BRABANT, true)
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BASIN, false)
	elif from_id == "port_of_bruges" and to_id == "brabant_fens":
		_append_pts(pts, LEG_BRUGES_TO_GHENT_JUNCTION, false)
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BRABANT, false)
	elif from_id == "brabant_fens" and to_id == "port_of_bruges":
		_append_pts(pts, LEG_GHENT_JUNCTION_TO_BRABANT, true)
		_append_pts(pts, LEG_BRUGES_TO_GHENT_JUNCTION, true)
	return pts


func start_voyage(from_id: String, to_id: String, fare: int = 6) -> bool:
	if is_voyaging:
		return false
	var pts := build_route_points(from_id, to_id)
	if pts.size() < 2 or _overworld == null:
		return false

	# Safely dismount dragon or warhorse before boarding so mount state never conflicts
	var p_pre = _overworld.player
	if p_pre != null and is_instance_valid(p_pre) and p_pre.has_method("dismount_mount"):
		var ms: int = int(p_pre.get("move_state"))
		if ms == 4 or ms == 5: # MOUNTING or RIDING (dragon OR warhorse)
			p_pre.dismount_mount()
	var d_ref = _overworld.dragon
	if d_ref != null and is_instance_valid(d_ref) and bool(d_ref.get("is_mounted")):
		if d_ref.has_method("set_mounted"):
			d_ref.set_mounted(false)
		else:
			d_ref.is_mounted = false

	# Collect modest ferryman fare (never blocks penniless players)
	var paid := 0
	if GameState != null and fare > 0:
		paid = mini(fare, maxi(0, int(GameState.player_coins)))
		GameState.player_coins -= paid
		GameState.emit_signal("state_updated")

	from_district = from_id
	to_district = to_id
	_route_pts = pts
	_cum_dist.clear()
	_cum_dist.append(0.0)
	_total_dist = 0.0
	for i in range(1, _route_pts.size()):
		_total_dist += _route_pts[i - 1].distance_to(_route_pts[i])
		_cum_dist.append(_total_dist)

	_traveled_dist = 0.0
	_cur_speed = 2.0
	_cur_vel = Vector3.ZERO
	_voyage_time = 0.0
	_oar_phase = 0.0
	_camera_mode = 0
	_drift_out_timer = 0.0
	is_voyaging = true

	_barge_body.visible = true
	if _barge_col != null:
		_barge_col.disabled = false
	_wake_particles.emitting = true
	_place_barge_at_distance(0.0, 0.0)

	var p = _overworld.player
	if p != null and is_instance_valid(p):
		if "driving_boat" in p:
			p.driving_boat = true
		p.input_enabled = false
		p.velocity = Vector3.ZERO
		if p.has_method("reset_to_idle_pose"):
			p.reset_to_idle_pose()
		p.global_position = _barge_body.to_global(Vector3(0.22, 0.52, -0.25))

	if _hud_layer != null:
		_hud_layer.visible = (DisplayServer.get_name() != "headless")
		_update_hud_text()

	if SoundManager != null:
		if paid > 0 and SoundManager.has_method("play_sfx_3d"):
			SoundManager.play_sfx_3d("sfx_coins", _barge_body.global_position, self, -3.0, 18.0)
		if SoundManager.has_method("play_sfx_3d"):
			SoundManager.play_sfx_3d("sfx_bell_ring", _barge_body.global_position, self, -4.0, 26.0)

	var dst_name := WorldAtlas3DScript.get_region_name(to_id)
	voyage_started.emit(from_id, to_id, paid)
	if paid > 0:
		voyage_notice.emit("Paid %d Groats — Sailing along the Flemish waterways to %s." % [paid, dst_name])
	else:
		voyage_notice.emit("Casting off along the Flemish waterways to %s." % dst_name)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_voyaging or get_tree().paused:
		return
	if _overworld != null and _overworld.director != null and _overworld.director.ui != null:
		if _overworld.director.ui.has_method("is_modal_open") and _overworld.director.ui.is_modal_open():
			return
	if event is InputEventMouseMotion and _camera_mode == 0:
		var mm := event as InputEventMouseMotion
		var p = _overworld.player if _overworld != null else null
		if p != null and is_instance_valid(p) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			p._cam_yaw -= mm.relative.x * 0.0032
			p._cam_pitch = clampf(p._cam_pitch - mm.relative.y * 0.0028, -0.85, 0.35)
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc := (event as InputEventKey).physical_keycode
		if kc == KEY_C:
			cycle_camera_mode()
			get_viewport().set_input_as_handled()
		elif kc == KEY_X:
			skip_to_arrival()
			get_viewport().set_input_as_handled()
		elif kc == KEY_SPACE:
			disembark_overboard()
			get_viewport().set_input_as_handled()


func cycle_camera_mode() -> void:
	var prev_mode := _camera_mode
	_camera_mode = (_camera_mode + 1) % CAMERA_MODE_LABELS.size()
	if _camera_mode == 0:
		_restore_player_camera()
	elif _cinematic_cam != null and is_instance_valid(_cinematic_cam):
		if prev_mode == 0:
			# Snap cinematic camera immediately to the barge so it never swoops in from world (0,0,0)!
			_update_cinematic_camera(1.0, true)
		_cinematic_cam.current = true
	_update_hud_text()


func skip_to_arrival() -> void:
	if not is_voyaging:
		return
	# RDR-style "Doze to Arrival": jump to final mooring approach (~14m from destination quay)
	if _overworld != null and _overworld.has_method("ensure_district_streamed"):
		_overworld.ensure_district_streamed(to_district)
	_traveled_dist = maxf(_traveled_dist, _total_dist - 14.0)
	_cur_speed = 6.5
	_cur_vel = Vector3.ZERO
	_place_barge_at_distance(_traveled_dist, 0.0)
	if _camera_mode != 0:
		_update_cinematic_camera(1.0, true)
	voyage_notice.emit("Approaching %s quay..." % WorldAtlas3DScript.get_region_name(to_district))


func disembark_overboard() -> void:
	if not is_voyaging:
		return
	var p = _overworld.player if _overworld != null else null
	var jump_pos := _barge_body.to_global(Vector3(2.2, 1.15, -0.2))
	var safe_vel := _cur_vel.limit_length(14.0)
	_end_voyage_state(true)
	if p != null and is_instance_valid(p):
		p.global_position = jump_pos
		p.velocity = safe_vel * 0.35 + Vector3(0.0, 4.2, 0.0)
	voyage_disembarked_early.emit(jump_pos)
	voyage_notice.emit("Jumped overboard into the canal!")


func _sample_spline_pos_dir(dist_m: float) -> Dictionary:
	var d := clampf(dist_m, 0.0, _total_dist)
	var seg_idx := 0
	for i in range(1, _cum_dist.size()):
		if d <= _cum_dist[i]:
			seg_idx = i - 1
			break
		seg_idx = i - 1
	var d0: float = _cum_dist[seg_idx]
	var d1: float = _cum_dist[mini(seg_idx + 1, _cum_dist.size() - 1)]
	var t := clampf((d - d0) / maxf(d1 - d0, 0.001), 0.0, 1.0)

	# Catmull-Rom smooth interpolation across waterway bends
	var p0: Vector2 = _route_pts[maxi(seg_idx - 1, 0)]
	var p1: Vector2 = _route_pts[seg_idx]
	var p2: Vector2 = _route_pts[mini(seg_idx + 1, _route_pts.size() - 1)]
	var p3: Vector2 = _route_pts[mini(seg_idx + 2, _route_pts.size() - 1)]
	var t2 := t * t
	var t3 := t2 * t
	var pos2 := 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
	var tang2 := 0.5 * (
		(-p0 + p2)
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * (2.0 * t)
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * (3.0 * t2)
	)
	if tang2.length_squared() < 0.0001:
		tang2 = (p2 - p1).normalized()
	else:
		tang2 = tang2.normalized()
	return {"pos": pos2, "dir": tang2}


func _place_barge_at_distance(dist_m: float, delta: float) -> void:
	var prev_p := _barge_body.global_position
	var sample := _sample_spline_pos_dir(dist_m)
	var p2: Vector2 = sample["pos"]
	var d2: Vector2 = sample["dir"]
	var bob_y := sin(_voyage_time * 1.65) * 0.036
	var roll := sin(_voyage_time * 1.15) * 0.032
	var pitch := cos(_voyage_time * 1.35) * 0.018
	var yaw := atan2(d2.x, d2.y)
	var new_p := Vector3(p2.x, WATER_Y + 0.06 + bob_y, p2.y)
	_barge_body.global_position = new_p
	_barge_body.rotation = Vector3(pitch, yaw, roll)
	if delta > 0.0001:
		_cur_vel = (new_p - prev_p) / delta


func step_voyage(delta: float) -> void:
	if not is_voyaging:
		if _drift_out_timer > 0.0 and _barge_body != null and is_instance_valid(_barge_body):
			_drift_out_timer -= delta
			_barge_body.global_position += _cur_vel * 0.35 * delta
			if _drift_out_timer <= 0.0:
				_barge_body.visible = false
		return
	if _overworld == null:
		return
	_voyage_time += delta

	# Factor river current into barge cruising speed (faster downstream, steadier upstream!)
	var cur_vec := Vector3.ZERO
	if _overworld.has_method("sample_water_current"):
		cur_vec = _overworld.sample_water_current(_barge_body.global_position)
	var sample := _sample_spline_pos_dir(_traveled_dist)
	var fwd2: Vector2 = sample["dir"]
	var cur_along := fwd2.x * cur_vec.x + fwd2.y * cur_vec.z
	var remaining := maxf(0.0, _total_dist - _traveled_dist)

	var target_spd := clampf(BASE_SPEED_MPS + cur_along * 1.35, 9.2, 13.8)
	# Smooth departure ramp-up & gentle mooring deceleration at the destination quay
	if _traveled_dist < 14.0:
		target_spd = lerpf(3.2, target_spd, _traveled_dist / 14.0)
	if remaining < 24.0:
		target_spd = lerpf(2.2, target_spd, remaining / 24.0)

	_cur_speed = lerpf(_cur_speed, target_spd, minf(1.0, delta * 2.4))
	_traveled_dist += _cur_speed * delta
	_place_barge_at_distance(_traveled_dist, delta)

	# Animate Ferryman sweep oar & lantern flicker
	var effort := 1.15 if cur_along < -0.2 else 0.85
	_oar_phase += delta * (1.85 + _cur_speed * 0.14) * effort
	if _oar_pivot != null and is_instance_valid(_oar_pivot):
		_oar_pivot.rotation.y = sin(_oar_phase) * 0.42
		_oar_pivot.rotation.x = cos(_oar_phase) * 0.14
	if _bow_lantern != null and is_instance_valid(_bow_lantern):
		_bow_lantern.light_energy = 2.3 + sin(_voyage_time * 6.5) * 0.25

	# Periodic gentle oar-splash audio
	_splash_cd -= delta
	if _splash_cd <= 0.0:
		_splash_cd = 1.95
		if SoundManager != null and SoundManager.has_method("play_swim_stroke"):
			SoundManager.play_swim_stroke(false)

	# Keep player standing cleanly on the clear starboard deck beside the gunwale bench
	var p = _overworld.player
	if p != null and is_instance_valid(p):
		p.global_position = _barge_body.to_global(Vector3(0.22, 0.52, -0.25))
		p.velocity = Vector3.ZERO
		if "visual_root" in p and p.visual_root != null:
			p.visual_root.rotation.y = lerp_angle(p.visual_root.rotation.y, _barge_body.rotation.y, minf(1.0, delta * 3.5))

	# Awakened Golden Dragon glides faithfully alongside the barge above the reeds
	var d = _overworld.dragon
	if d != null and is_instance_valid(d) and d.visible and not bool(d.get("is_mounted")):
		var wing_off := Vector3(5.2 * cos(_voyage_time * 0.45), 4.6 + sin(_voyage_time * 1.4) * 0.75, -2.5)
		var d_target := _barge_body.to_global(wing_off)
		d.global_position = d.global_position.lerp(d_target, minf(1.0, delta * 3.2))

	# Push live barge hull wake into corridor & district water shaders!
	if _overworld.corridors != null and _overworld.corridors.has_method("update_water_wake"):
		_overworld.corridors.update_water_wake(_barge_body.global_position, _cur_vel, true, 0.0)
	if _overworld.world_builder != null and _overworld.world_builder.has_method("update_water_swimmer"):
		var orig: Vector3 = _overworld.world_origin
		_overworld.world_builder.update_water_swimmer(_barge_body.global_position - orig, _cur_vel, true, 0.0)

	# Update RDR Cinematic Camera if active
	_update_cinematic_camera(delta)
	_update_hud_text()

	# Check arrival at destination quay
	if _traveled_dist >= _total_dist - 0.8:
		_complete_arrival()


func _update_cinematic_camera(delta: float, snap_now: bool = false) -> void:
	if _camera_mode == 0 or _cinematic_cam == null or not is_instance_valid(_cinematic_cam):
		return
	var target_pos := Vector3.ZERO
	var look_pos := _barge_body.to_global(Vector3(0.0, 1.45, 2.2))
	match _camera_mode:
		1:
			# Low waterside riverbank tracking shot
			target_pos = _barge_body.to_global(Vector3(8.5, 2.2, 4.5))
		2:
			# Bow-quarter scenic passenger view looking forward along the canal
			target_pos = _barge_body.to_global(Vector3(-4.2, 3.1, -5.2))
			look_pos = _barge_body.to_global(Vector3(0.0, 1.3, 10.0))
		3:
			# Sweeping high aerial riverbank glide
			target_pos = _barge_body.to_global(Vector3(14.0 * cos(_voyage_time * 0.14), 11.5, -10.0))
			look_pos = _barge_body.to_global(Vector3(0.0, 1.2, 3.0))
	if snap_now:
		_cinematic_cam.global_position = target_pos
	else:
		_cinematic_cam.global_position = _cinematic_cam.global_position.lerp(target_pos, minf(1.0, delta * 3.8))
	if _cinematic_cam.global_position.distance_squared_to(look_pos) > 0.05:
		_cinematic_cam.look_at(look_pos, Vector3.UP)


func _update_hud_text() -> void:
	if _hud_label == null or _hud_progress == null:
		return
	var pct := clampf((_traveled_dist / maxf(_total_dist, 1.0)) * 100.0, 0.0, 100.0)
	_hud_progress.value = pct
	var rem_m := int(maxf(0.0, _total_dist - _traveled_dist))
	var dst_name := WorldAtlas3DScript.get_region_name(to_district)
	var cam_lbl: String = CAMERA_MODE_LABELS[_camera_mode]
	_hud_label.text = "River Barge -> %s  (%d m)  |  [C] %s  |  [X] Doze to Arrival  |  [Space] Jump Overboard" % [dst_name, rem_m, cam_lbl]


func _restore_player_camera() -> void:
	var p = _overworld.player if _overworld != null else null
	if p != null and is_instance_valid(p) and "camera" in p and p.camera != null and is_instance_valid(p.camera):
		p.camera.current = true


func _end_voyage_state(keep_drifting: bool = false) -> void:
	is_voyaging = false
	_wake_particles.emitting = false
	if _barge_col != null:
		_barge_col.disabled = true
	if keep_drifting:
		_drift_out_timer = 2.2
	else:
		_drift_out_timer = 0.0
		_barge_body.visible = false
	_camera_mode = 0
	_restore_player_camera()
	if _hud_layer != null:
		_hud_layer.visible = false
	var p = _overworld.player if _overworld != null else null
	if p != null and is_instance_valid(p):
		if "driving_boat" in p:
			p.driving_boat = false
		p.input_enabled = true
	if _overworld != null:
		if _overworld.corridors != null and _overworld.corridors.has_method("update_water_wake"):
			_overworld.corridors.update_water_wake(Vector3(0.0, -99.0, 0.0), Vector3.ZERO, false, 0.0)
		if _overworld.world_builder != null and _overworld.world_builder.has_method("update_water_swimmer"):
			_overworld.world_builder.update_water_swimmer(Vector3(0.0, -99.0, 0.0), Vector3.ZERO, false, 0.0)


func _complete_arrival() -> void:
	var dest_id := to_district
	var spawn_id: String = str((PORT_QUAY_LANDINGS.get(dest_id, {}) as Dictionary).get("spawn", "barge_landing"))
	_end_voyage_state()

	if _overworld != null:
		if _overworld.has_method("ensure_district_streamed"):
			_overworld.ensure_district_streamed(dest_id)
		var landing: Vector3 = _overworld._resolve_spawn_world(dest_id, spawn_id)
		var p = _overworld.player
		if p != null and is_instance_valid(p):
			p.global_position = landing
			p.velocity = Vector3.ZERO
		var d = _overworld.dragon
		if d != null and is_instance_valid(d) and not bool(d.get("is_mounted")):
			d.global_position = landing + Vector3(-2.4, 0.0, 1.8)
		var meta: Dictionary = WorldAtlas3DScript.get_region(dest_id)
		_overworld._crossing_banner_cd = 0.0
		_overworld._announce_district_crossing(dest_id, str(meta.get("name", dest_id)).to_upper(), str(meta.get("subtitle", "")))

	if SoundManager != null and SoundManager.has_method("play_sfx_3d") and _overworld != null and _overworld.player != null:
		SoundManager.play_sfx_3d("sfx_bell_ring", _overworld.player.global_position, self, -3.5, 26.0)

	voyage_arrived.emit(dest_id)
	voyage_notice.emit("Moored at %s!" % WorldAtlas3DScript.get_region_name(dest_id))
