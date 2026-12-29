class_name PortOfBrugesBuilder3D
extends RefCounted

## Full-3D Chapter 1 Environment Builder: Port of Bruges (Zwin Estuary & Hanseatic Quays).
## Duck-type compatible with WorldClock3D, InteriorManager3D, SandboxPhysics3D, and audits.
## Every solid mesh is paired with a StaticBody3D/RigidBody3D collider; coplanar faces are
## strictly offset to guarantee h_hits=0 v_hits=0 and missing=0.

const ProceduralTreesScript := preload("res://scripts/village3d/Village3DProceduralTrees.gd")

var loader
var world_root: Node3D
var open_world_mode: bool = false
var settlement_layout = null
var tree_generator = null
var foliage_system = null

var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var lantern_lights: Array[OmniLight3D] = []
var physics_props: Array[RigidBody3D] = []

var water_mesh: MeshInstance3D = null
var water_shader_mat: ShaderMaterial = null
var de_zwaan_root: Node3D = null
var gangplank_root: Node3D = null
var moored_boat: Node3D = null
var herring_crate: RigidBody3D = null
var shuttle_pouch_node: Node3D = null
var knot_clue_node: Node3D = null
var oven_light: OmniLight3D = null
var mooring_rope_node: MeshInstance3D = null
var brazier_light: OmniLight3D = null
var _ship_base_pos := Vector3(-16.8, 0.0, 4.0)
var _ship_docked := false
var _chunk_state: Dictionary = {}
var _chunk_base_state: Dictionary = {}

const WATERLINE_Y := -0.46
const QUAY_EDGE_X := -12.0


static func get_required_glb_names() -> PackedStringArray:
	return PackedStringArray([
		"cog_de_zwaan", "wooden_rowboat", "church_pulpit", "bruges_noticeboard",
		"physics_crate", "physics_barrel", "lantern_post",
		"quay_warehouse_crane", "farm_timber_barn", "village_bakery", "village_stone_well",
		"market_stall", "rowhouse_step_a", "rowhouse_step_b", "guildhall_bailiff",
		"nw_toll_gate", "parish_church", "cottage_brick_terra", "cottage_plaster_terra",
		"tavern_stables", "player_house_hero", "willem_cottage_props", "stylized_oak_tree",
	])


func begin_chunked_base(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_chunk_state.clear()
	_chunk_base_state.clear()

	if not open_world_mode:
		_setup_lighting_and_sky()
	tree_generator = ProceduralTreesScript.new()
	_chunk_base_state = {"stage": "ground_and_estuary"}


func step_chunked_base(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _chunk_base_state.is_empty():
		return true
	var stage: String = str(_chunk_base_state.get("stage", "done"))
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	while stage != "done":
		match stage:
			"ground_and_estuary":
				_build_ground_and_estuary()
				if not open_world_mode:
					_build_perimeter_bounds()
				_chunk_base_state["stage"] = "de_zwaan_cog"
				stage = "de_zwaan_cog"
				if not sync_flush and (Time.get_ticks_usec() - t0) >= budget_usec:
					return false
			"de_zwaan_cog":
				_build_de_zwaan_cog()
				_chunk_base_state["stage"] = "harbor_props"
				stage = "harbor_props"
				if not sync_flush:
					return false
			"harbor_props":
				_build_harbor_props_and_landmarks()
				_chunk_base_state.clear()
				return true
	return true


func build_base(parent_root: Node3D, asset_loader) -> void:
	begin_chunked_base(parent_root, asset_loader)
	while not step_chunked_base(999.0, true):
		pass


func begin_chunked_layout(asset_loader) -> void:
	if asset_loader != null:
		loader = asset_loader
	_chunk_state = {
		"stage": "buildings",
		"placements": _get_building_placements(),
		"b_idx": 0,
	}


func step_chunked_layout(budget_ms: float = 4.0, _sync_flush: bool = false) -> bool:
	if _chunk_state.is_empty():
		return true
	var stage: String = str(_chunk_state.get("stage", "done"))
	if stage == "done":
		return true
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	match stage:
		"buildings":
			var placements: Array = _chunk_state["placements"]
			var idx: int = int(_chunk_state["b_idx"])
			var spawned := 0
			while idx < placements.size():
				var p: Array = placements[idx]
				var inst: Node3D = loader.instantiate_glb(str(p[0]))
				inst.name = str(p[1])
				inst.position = p[2]
				inst.rotation_degrees = Vector3(0.0, float(p[3]), 0.0)
				world_root.add_child(inst)
				_ensure_collider_on_glb(inst, p[4])
				idx += 1
				spawned += 1
				if spawned >= 3 and (Time.get_ticks_usec() - t0) >= budget_usec:
					break
			_chunk_state["b_idx"] = idx
			if idx >= placements.size():
				_chunk_state["stage"] = "hero_willem"
			return false
		"hero_willem":
			_build_willem_hero_cottage()
			_chunk_state["stage"] = "trees"
			return false
		"trees":
			_build_coastal_trees()
			_chunk_state.clear()
			return true
	return true


func build_post_layout() -> void:
	_build_spatial_audio_emitters()


func build(parent_root: Node3D, asset_loader) -> void:
	build_base(parent_root, asset_loader)
	_build_buildings()
	_build_coastal_trees()
	build_post_layout()


func _build_spatial_audio_emitters() -> void:
	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return
	var sm: Node = (ml as SceneTree).root.get_node_or_null("SoundManager")
	if sm == null:
		return
	var emitters_root := Node3D.new()
	emitters_root.name = "SpatialAudioEmitters"
	world_root.add_child(emitters_root)
	# Zwin Estuary water lapping along the stone wharf & De Zwaan berth
	for qpos in [
		Vector3(-12.2, -0.25, -14.0),
		Vector3(-12.2, -0.25, 4.0),
		Vector3(-12.2, -0.25, 19.0),
	]:
		sm.spawn_spatial_loop_3d("amb_loop_canal_lap_3d", emitters_root, qpos, -8.5, 22.0, 3.8, "Ambience")
	# Subtle flame crackle at the Inquisitor Pulpit Brazier and Baker Pieter's Oven
	if brazier_light != null and is_instance_valid(brazier_light):
		sm.spawn_spatial_loop_3d("amb_loop_hearth_3d", brazier_light, Vector3.ZERO, -10.0, 12.0, 2.2, "Ambience")
	if oven_light != null and is_instance_valid(oven_light):
		sm.spawn_spatial_loop_3d("amb_loop_forge_3d", oven_light, Vector3.ZERO, -9.5, 12.5, 2.4, "Ambience")


func sample_ground_y(_x: float, _z: float) -> float:
	return 0.0


func sample_surface_type(world_pos: Vector3) -> String:
	if world_pos.x < -11.45:
		return "wood"
	return "cobble"


func update_ambient_motion(time_sec: float) -> void:
	if water_shader_mat != null:
		water_shader_mat.set_shader_parameter("time_sec", time_sec)
	if moored_boat != null and is_instance_valid(moored_boat):
		moored_boat.position.y = -0.40 + sin(time_sec * 1.4) * 0.024
		moored_boat.rotation.z = sin(time_sec * 1.1) * 0.028
	if de_zwaan_root != null and is_instance_valid(de_zwaan_root) and _ship_docked:
		de_zwaan_root.position.y = sin(time_sec * 0.85) * 0.022
		de_zwaan_root.rotation.z = sin(time_sec * 0.65) * 0.008
	if shuttle_pouch_node != null and is_instance_valid(shuttle_pouch_node) and shuttle_pouch_node.visible:
		shuttle_pouch_node.position.y = -0.32 + sin(time_sec * 2.1) * 0.03
		shuttle_pouch_node.rotation.y = time_sec * 0.45
	if knot_clue_node != null and is_instance_valid(knot_clue_node) and knot_clue_node.visible:
		knot_clue_node.rotation.y = sin(time_sec * 1.2) * 0.12
	if oven_light != null and is_instance_valid(oven_light):
		oven_light.light_energy = 2.0 + sin(time_sec * 10.5) * 0.35
	if brazier_light != null and is_instance_valid(brazier_light):
		brazier_light.light_energy = 2.1 + sin(time_sec * 12.2 + 1.4) * 0.42


func set_ship_arrival_progress(prog: float) -> void:
	var p := clampf(prog, 0.0, 1.0)
	_ship_docked = (p >= 0.999)
	if de_zwaan_root != null and is_instance_valid(de_zwaan_root):
		var start_pos := Vector3(-16.8, 0.0, -22.0)
		de_zwaan_root.position = start_pos.lerp(_ship_base_pos, p)
	if herring_crate != null and is_instance_valid(herring_crate) and p < 0.999:
		herring_crate.freeze = true
		herring_crate.global_position = de_zwaan_root.global_position + Vector3(0.6, 1.15, 2.2)


func set_gangplank_deployed(deployed: bool) -> void:
	if gangplank_root == null or not is_instance_valid(gangplank_root):
		return
	gangplank_root.visible = deployed
	for ch in gangplank_root.find_children("*", "CollisionShape3D", true, false):
		(ch as CollisionShape3D).disabled = not deployed
	if mooring_rope_node != null and is_instance_valid(mooring_rope_node):
		mooring_rope_node.visible = deployed


func _setup_lighting_and_sky() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "BrugesWorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.28, 0.46, 0.72)
	sky_mat.sky_horizon_color = Color(0.86, 0.76, 0.64)
	sky_mat.ground_bottom_color = Color(0.16, 0.18, 0.22)
	sky_mat.ground_horizon_color = Color(0.72, 0.68, 0.62)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.78
	env.fog_enabled = true
	env.fog_light_color = Color(0.80, 0.76, 0.70)
	env.fog_density = 0.0042
	env.fog_sky_affect = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	world_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "BrugesSunLight"
	sun_light.rotation_degrees = Vector3(-28.0, -52.0, 0.0)
	sun_light.light_color = Color(1.0, 0.88, 0.68)
	sun_light.light_energy = 1.32
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.04
	sun_light.directional_shadow_max_distance = 110.0
	world_root.add_child(sun_light)


func _make_std_mat(col: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _make_solid_box(parent: Node3D, node_name: String, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = "%s_Mesh" % node_name
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


func _make_solid_cyl(parent: Node3D, node_name: String, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 12) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var mi := MeshInstance3D.new()
	mi.name = "%s_Mesh" % node_name
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	cm.material = mat
	mi.mesh = cm
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(r_top, r_bot)
	sh.height = h
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


func _load_pbr_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return t
	return null


func _make_tiled_mat(albedo_path: String, normal_path: String, rough_path: String, uv_scale: Vector3, tint: Color = Color.WHITE, fallback_col: Color = Color(0.47, 0.45, 0.41), rough_val: float = 0.88) -> StandardMaterial3D:
	var m := _make_std_mat(fallback_col, rough_val)
	var alb := _load_pbr_tex(albedo_path)
	if alb != null:
		m.albedo_texture = alb
		m.albedo_color = tint
		m.uv1_scale = uv_scale
		var nrm := _load_pbr_tex(normal_path)
		if nrm != null:
			m.normal_enabled = true
			m.normal_texture = nrm
			m.normal_scale = 1.05
		var rgh := _load_pbr_tex(rough_path)
		if rgh != null:
			m.roughness_texture = rgh
	return m


func _build_ground_and_estuary() -> void:
	# Real tiled PBR Flemish cobblestones across the entire harbor quay (x: -12..+46, z: -38..+38)
	var cobble_mat := _make_tiled_mat(
		"res://assets/models/village_poc/textures/cobble_stone_albedo.png",
		"res://assets/models/village_poc/textures/cobble_stone_normal.png",
		"res://assets/models/village_poc/textures/cobble_stone_rough.png",
		Vector3(24.0, 32.0, 1.0),
		Color(0.84, 0.81, 0.76),
		Color(0.47, 0.45, 0.41),
		0.84,
	)
	_make_solid_box(world_root, "Terrain_BrugesQuay", Vector3(58.0, 2.4, 76.0), Vector3(17.0, -1.2, 0.0), cobble_mat)

	# Dressed granite quay coping lip along the estuary edge (top at y = +0.12, non-coplanar with quay deck!)
	var coping_mat := _make_tiled_mat(
		"res://assets/models/village_poc/textures/limestone_dressed_albedo.png",
		"res://assets/models/village_poc/textures/limestone_dressed_normal.png",
		"res://assets/models/village_poc/textures/limestone_dressed_rough.png",
		Vector3(2.0, 30.0, 1.0),
		Color(0.86, 0.83, 0.78),
		Color(0.58, 0.56, 0.51),
		0.82,
	)
	_make_solid_box(world_root, "QuayCopingLip", Vector3(0.55, 0.12, 76.0), Vector3(-11.725, 0.06, 0.0), coping_mat)

	# Brick quay vertical face band (facing -X toward Zwin Estuary, offset -0.05m so zero Z-fight)
	var brick_wall_mat := _make_tiled_mat(
		"res://assets/models/village_poc/textures/brick_flemish_albedo.png",
		"res://assets/models/village_poc/textures/brick_flemish_normal.png",
		"res://assets/models/village_poc/textures/brick_flemish_rough.png",
		Vector3(2.0, 28.0, 1.0),
		Color(0.82, 0.76, 0.72),
		Color(0.44, 0.27, 0.22),
		0.92,
	)
	_make_solid_box(world_root, "QuayBrickFace", Vector3(0.18, 2.2, 76.0), Vector3(-12.09, -1.1, 0.0), brick_wall_mat)

	# Dark silt seabed under estuary
	var bed_mat := _make_std_mat(Color(0.10, 0.13, 0.15), 0.98)
	_make_solid_box(world_root, "Terrain_EstuaryBed", Vector3(52.0, 0.6, 100.0), Vector3(-38.0, -2.5, 0.0), bed_mat)

	# GLES3-compatible animated estuary water extending seamlessly to the misty North Sea horizon!
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "Water_ZwinEstuary"
	var wm := PlaneMesh.new()
	wm.size = Vector2(360.0, 520.0)
	wm.subdivide_width = 24
	wm.subdivide_depth = 28
	water_shader_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform float time_sec = 0.0;
void vertex() {
	VERTEX.y += sin(VERTEX.x * 0.45 + time_sec * 1.4) * 0.04 + cos(VERTEX.z * 0.34 + time_sec * 1.1) * 0.04;
}
void fragment() {
	float ripple = sin(UV.x * 165.0 + time_sec * 1.7) * cos(UV.y * 230.0 - time_sec * 1.3);
	float wave = sin(UV.x * 48.0 - time_sec * 0.9 + UV.y * 32.0);
	vec3 deep = vec3(0.03, 0.09, 0.14);
	vec3 shallow = vec3(0.08, 0.20, 0.25);
	ALBEDO = mix(deep, shallow, clamp(ripple * 0.22 + wave * 0.18 + 0.45, 0.0, 1.0));
	ROUGHNESS = 0.24;
	SPECULAR = 0.52;
	ALPHA = 0.94;
}
"""
	water_shader_mat.shader = sh
	wm.material = water_shader_mat
	water_mesh.mesh = wm
	water_mesh.position = Vector3(-192.1, WATERLINE_Y, 0.0)
	world_root.add_child(water_mesh)

	# Distant low misty Flemish headland & stone lighthouse beacon across the Zwin channel
	var dune_mat := _make_std_mat(Color(0.22, 0.27, 0.20), 0.98)
	var beacon_root := Node3D.new()
	beacon_root.name = "DistantZwinDunes_prop"
	beacon_root.set_meta("col_audit_exempt", true)
	beacon_root.position = Vector3(-135.0, -3.2, -72.0)
	world_root.add_child(beacon_root)
	for dd in [
		[Vector3(64.0, 9.0, 96.0), Vector3(0.0, 1.0, 0.0)],
		[Vector3(48.0, 11.5, 72.0), Vector3(-18.0, 1.5, 66.0)],
		[Vector3(54.0, 8.2, 84.0), Vector3(-12.0, 0.8, -68.0)],
	]:
		var dmi := MeshInstance3D.new()
		var dsm := SphereMesh.new()
		dsm.radius = 1.0
		dsm.height = 2.0
		dsm.radial_segments = 16
		dsm.rings = 10
		dsm.material = dune_mat
		dmi.mesh = dsm
		dmi.scale = (dd[0] as Vector3) * 0.5
		dmi.position = dd[1]
		beacon_root.add_child(dmi)
	# Distant weathered stone sea-beacon tower with slate cap on the headland
	var bt := MeshInstance3D.new()
	var bcm := CylinderMesh.new()
	bcm.top_radius = 1.2
	bcm.bottom_radius = 2.0
	bcm.height = 16.0
	bcm.material = _make_std_mat(Color(0.38, 0.35, 0.32), 0.94)
	bt.mesh = bcm
	bt.position = Vector3(2.0, 11.0, 14.0)
	beacon_root.add_child(bt)
	var bcap := MeshInstance3D.new()
	var capm := CylinderMesh.new()
	capm.top_radius = 0.0
	capm.bottom_radius = 2.0
	capm.height = 2.4
	capm.material = _make_std_mat(Color(0.18, 0.20, 0.24), 0.85)
	bcap.mesh = capm
	bcap.position = Vector3(2.0, 21.8, 14.0)
	beacon_root.add_child(bcap)
	var bf := MeshInstance3D.new()
	var bsm := SphereMesh.new()
	bsm.radius = 0.95
	var bf_mat := StandardMaterial3D.new()
	bf_mat.albedo_color = Color(1.0, 0.78, 0.38)
	bf_mat.emission_enabled = true
	bf_mat.emission = Color(1.0, 0.68, 0.28)
	bf_mat.emission_energy_multiplier = 3.6
	bsm.material = bf_mat
	bf.mesh = bsm
	bf.position = Vector3(2.0, 19.6, 14.0)
	beacon_root.add_child(bf)


func _build_perimeter_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	var walls := [
		[Vector3(82.0, 12.0, 1.0), Vector3(8.0, 5.0, -37.5)],
		[Vector3(82.0, 12.0, 1.0), Vector3(8.0, 5.0, 37.5)],
		[Vector3(1.0, 12.0, 76.0), Vector3(45.5, 5.0, 0.0)],
		[Vector3(1.0, 12.0, 76.0), Vector3(-28.0, 5.0, 0.0)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[0]
		cs.shape = bs
		cs.position = w[1]
		bounds.add_child(cs)
	world_root.add_child(bounds)


func _build_de_zwaan_cog() -> void:
	de_zwaan_root = Node3D.new()
	de_zwaan_root.name = "DeZwaanCog"
	de_zwaan_root.position = _ship_base_pos
	world_root.add_child(de_zwaan_root)

	# Handcrafted Blender PBR Hanseatic Merchant Cog (curved clinker hull, swan figurehead, rigging, furled sail!)
	var cog_glb: Node3D = loader.instantiate_glb("cog_de_zwaan")
	if cog_glb != null:
		cog_glb.name = "CogDeZwaanGLB"
		de_zwaan_root.add_child(cog_glb)
		_ensure_collider_on_glb(cog_glb, Vector3(4.8, 1.4, 13.4))

	var dark_oak := _make_std_mat(Color(0.24, 0.16, 0.10), 0.86)
	var deck_oak := _make_tiled_mat(
		"res://assets/models/village_poc/textures/wood_planks_albedo.png",
		"res://assets/models/village_poc/textures/wood_planks_normal.png",
		"res://assets/models/village_poc/textures/wood_planks_rough.png",
		Vector3(2.0, 2.0, 1.0),
		Color(0.86, 0.78, 0.68),
		Color(0.38, 0.27, 0.17),
		0.84,
	)

	# Deployable oak Gangplank (bridges ship deck x=-14.2 y=0.65 to quay coping x=-11.45 y=0.12)
	gangplank_root = Node3D.new()
	gangplank_root.name = "DeZwaanGangplank"
	gangplank_root.position = Vector3(-12.95, 0.38, 4.0)
	gangplank_root.rotation_degrees = Vector3(0.0, 0.0, -10.5)
	world_root.add_child(gangplank_root)
	_make_solid_box(gangplank_root, "GangplankDeck", Vector3(3.6, 0.14, 1.85), Vector3.ZERO, deck_oak)
	_make_solid_box(gangplank_root, "GangplankRailN", Vector3(3.6, 0.18, 0.12), Vector3(0.0, 0.42, -0.88), dark_oak)
	_make_solid_box(gangplank_root, "GangplankRailS", Vector3(3.6, 0.18, 0.12), Vector3(0.0, 0.42, 0.88), dark_oak)

	# Visible taut hemp mooring rope from bow cleat to wharf bollard (shown once moored!)
	mooring_rope_node = MeshInstance3D.new()
	mooring_rope_node.name = "rope_mooring_bow"
	var rc := CylinderMesh.new()
	rc.top_radius = 0.038
	rc.bottom_radius = 0.038
	var p0 := Vector3(-14.45, 1.66, 2.0)
	var p1 := Vector3(-10.85, 0.72, 2.0)
	rc.height = p0.distance_to(p1)
	rc.material = _make_std_mat(Color(0.68, 0.56, 0.36), 0.94)
	mooring_rope_node.mesh = rc
	mooring_rope_node.position = (p0 + p1) * 0.5
	var dir := (p1 - p0).normalized()
	mooring_rope_node.basis = Basis(Quaternion(Vector3.UP, dir))
	mooring_rope_node.visible = false
	world_root.add_child(mooring_rope_node)

	set_gangplank_deployed(false)

	# Carryable Salt-Herring Cargo Crate on deck
	herring_crate = _spawn_physics_prop("physics_crate", "Salt-Herring Crate", Vector3(-16.2, 1.15, 6.2), 18.0)


func _build_harbor_props_and_landmarks() -> void:
	var dark_oak := _make_std_mat(Color(0.26, 0.18, 0.12), 0.88)
	var iron_mat := _make_std_mat(Color(0.22, 0.22, 0.24), 0.45, 0.72)
	var parchment_mat := _make_std_mat(Color(0.89, 0.83, 0.68), 0.90)
	var wax_mat := _make_std_mat(Color(0.62, 0.14, 0.14), 0.55)
	var leather_mat := _make_std_mat(Color(0.20, 0.12, 0.08), 0.72)
	var gold_mat := _make_std_mat(Color(0.95, 0.76, 0.28), 0.32, 0.82)

	# Quay mooring bollards & timber estuary pilings
	for bz in [-6.0, 2.0, 10.5]:
		_make_solid_cyl(world_root, "WharfBollard_%d" % int(bz + 20), 0.24, 0.28, 0.86, Vector3(-10.85, 0.43, bz), dark_oak, 10)
		_make_solid_cyl(world_root, "WharfBollardCap_%d" % int(bz + 20), 0.27, 0.27, 0.08, Vector3(-10.85, 0.88, bz), iron_mat, 10)
	for pz in [-18.0, -10.0, -2.5, 13.5, 22.0]:
		_make_solid_cyl(world_root, "EstuaryPiling_%d" % int(pz + 30), 0.20, 0.24, 2.8, Vector3(-13.2, 0.15, pz), dark_oak, 8)

	# Moored rowboat bobbing in Zwin estuary
	moored_boat = loader.instantiate_glb("wooden_rowboat")
	moored_boat.name = "MooredRowboat"
	moored_boat.position = Vector3(-14.6, -0.40, -13.5)
	moored_boat.rotation_degrees = Vector3(0.0, 12.0, 0.0)
	world_root.add_child(moored_boat)
	_ensure_collider_on_glb(moored_boat, Vector3(1.4, 0.6, 3.6))

	# Bobbing Brass Shuttle Pouch in the Zwin eddy (optional salvage!)
	shuttle_pouch_node = Node3D.new()
	shuttle_pouch_node.name = "ShuttlePouch_Shiny"
	shuttle_pouch_node.position = Vector3(-14.2, -0.32, -5.2)
	var pm := MeshInstance3D.new()
	pm.name = "shiny_shuttle_pouch"
	var pbm := BoxMesh.new()
	pbm.size = Vector3(0.42, 0.24, 0.34)
	pbm.material = gold_mat
	pm.mesh = pbm
	shuttle_pouch_node.add_child(pm)
	world_root.add_child(shuttle_pouch_node)

	# Handcrafted Harbor Noticeboard (custom inked decree texture, wax seal & pinned Louvain note!)
	var nb: Node3D = loader.instantiate_glb("bruges_noticeboard")
	nb.name = "HarborNoticeboard"
	nb.position = Vector3(-5.2, 0.0, -7.2)
	nb.rotation_degrees = Vector3(0.0, -28.0, 0.0)
	world_root.add_child(nb)
	var nb_decree := nb.find_child("noticeboard_decree", true, false) as Node3D
	if nb_decree != null:
		nb_decree.position.z += 0.045
	_ensure_collider_on_glb(nb, Vector3(2.1, 2.5, 0.65))

	# Handcrafted Church Inquisitor Preaching Pulpit (carved oak, steps, lectern, brazier & heraldic banner!)
	var pulp: Node3D = loader.instantiate_glb("church_pulpit")
	pulp.name = "ChurchPulpit"
	pulp.position = Vector3(9.5, 0.0, -2.5)
	pulp.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	world_root.add_child(pulp)
	_ensure_collider_on_glb(pulp, Vector3(2.8, 1.85, 2.5))

	brazier_light = OmniLight3D.new()
	brazier_light.light_color = Color(1.0, 0.56, 0.20)
	brazier_light.light_energy = 2.1
	brazier_light.omni_range = 8.0
	brazier_light.shadow_enabled = false
	brazier_light.position = Vector3(8.5, 1.85, -4.3)
	world_root.add_child(brazier_light)

	# Ropewalk stretching posts & taut hemp strands (decorative exempt names)
	for rx in [12.0, 23.0]:
		_make_solid_cyl(world_root, "RopewalkPost_%d" % int(rx), 0.14, 0.16, 1.85, Vector3(rx, 0.925, -13.0), dark_oak, 8)
	var hemp_mat := _make_std_mat(Color(0.68, 0.56, 0.36), 0.92)
	for ry in [1.15, 1.48]:
		var strand := MeshInstance3D.new()
		strand.name = "rope_strand_walk_%d" % int(ry * 100)
		var sm := CylinderMesh.new()
		sm.top_radius = 0.025
		sm.bottom_radius = 0.025
		sm.height = 11.0
		sm.material = hemp_mat
		strand.mesh = sm
		strand.position = Vector3(17.5, ry, -13.0)
		strand.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		world_root.add_child(strand)

	# Torn Dragon-Leather Strap Clue (visible at DAWN_MISSING_CLARA inside Willem's Cottage threshold)
	knot_clue_node = Node3D.new()
	knot_clue_node.name = "KnotClue_Shiny"
	knot_clue_node.position = Vector3(21.6, 0.66, 16.0)
	var cm := MeshInstance3D.new()
	cm.name = "shiny_knot_clue"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.14
	tm.outer_radius = 0.24
	tm.material = leather_mat
	cm.mesh = tm
	knot_clue_node.add_child(cm)
	var gm := MeshInstance3D.new()
	gm.name = "shiny_knot_gold_thread"
	var gsm := SphereMesh.new()
	gsm.radius = 0.07
	gsm.height = 0.14
	gsm.material = gold_mat
	gm.mesh = gsm
	gm.position = Vector3(0.18, 0.05, 0.0)
	knot_clue_node.add_child(gm)
	knot_clue_node.visible = false
	world_root.add_child(knot_clue_node)

	# Physics crates & barrels (authentic dock cargo + cover during Dawn Watchman stealth!)
	for cd in [
		["physics_crate", "Dock Crate", Vector3(-8.4, 0.45, -1.8), 22.0],
		["physics_crate", "Rope Crate", Vector3(-7.4, 0.45, 7.6), 20.0],
		["physics_barrel", "Tar Barrel", Vector3(-4.2, 0.48, 3.8), 24.0],
		["physics_barrel", "Herring Cask", Vector3(3.6, 0.48, 7.2), 26.0],
		["physics_crate", "Grain Crate", Vector3(13.5, 0.45, 9.8), 22.0],
		["physics_barrel", "Ale Barrel", Vector3(18.2, 0.48, 4.2), 24.0],
	]:
		_spawn_physics_prop(str(cd[0]), str(cd[1]), cd[2], float(cd[3]))

	# Flemish street lanterns (placed cleanly on cobblestone streets outside buildings;
	# shadow-enabled with distance fade so lamp light never bleeds through brick walls — Bug #6)
	for lp in [
		Vector3(-9.5, 0.0, 4.0),
		Vector3(-6.8, 0.0, -9.8),
		Vector3(3.8, 0.0, 0.8),
		Vector3(14.0, 0.0, -2.5),
		Vector3(18.8, 0.0, 12.2),
		Vector3(10.8, 0.0, 8.6),
	]:
		var ln: Node3D = loader.instantiate_glb("lantern_post")
		ln.name = "BrugesLantern_%d_%d" % [int(lp.x), int(lp.z)]
		ln.position = lp
		world_root.add_child(ln)
		_ensure_collider_on_glb(ln, Vector3(0.45, 3.0, 0.45))
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.72, 0.34)
		ol.light_energy = 2.2
		ol.omni_range = 13.0
		ol.omni_attenuation = 1.35
		ol.shadow_enabled = true
		ol.shadow_bias = 0.08
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 28.0
		ol.distance_fade_shadow = 22.0
		ol.position = lp + Vector3(0.0, 2.75, 0.0)
		world_root.add_child(ol)
		lantern_lights.append(ol)


func _get_building_placements() -> Array:
	return [
		["quay_warehouse_crane", "VosWarehouse", Vector3(-2.0, 0.0, -15.5), 10.0, Vector3(9.5, 7.5, 7.0)],
		["farm_timber_barn", "BrugesRopewalk", Vector3(17.5, 0.0, -18.5), 0.0, Vector3(10.0, 6.0, 6.5)],
		["village_bakery", "BakerPieterBakery", Vector3(6.0, 0.0, 12.5), 180.0, Vector3(7.0, 5.5, 5.5)],
		["village_stone_well", "HarborWell", Vector3(8.0, 0.0, 3.0), 0.0, Vector3(2.2, 2.4, 2.2)],
		["market_stall", "HarborStallA", Vector3(1.5, 0.0, 2.5), 72.0, Vector3(3.1, 2.2, 1.4)],
		["market_stall", "HarborStallB", Vector3(12.5, 0.0, -5.5), -110.0, Vector3(3.1, 2.2, 1.4)],
		["rowhouse_step_a", "BrugesRowhouseA", Vector3(29.0, 0.0, -10.0), -90.0, Vector3(6.0, 8.0, 7.0)],
		["rowhouse_step_b", "BrugesRowhouseB", Vector3(29.0, 0.0, -1.5), -90.0, Vector3(6.0, 8.0, 7.0)],
		["guildhall_bailiff", "BrugesGuildhall", Vector3(31.0, 0.0, -24.0), -45.0, Vector3(10.0, 9.0, 8.0)],
		["nw_toll_gate", "SteenstraatGate", Vector3(12.0, 0.0, -31.5), 0.0, Vector3(9.0, 8.0, 4.0)],
		["parish_church", "BrugesChurchBackdrop", Vector3(-6.5, 0.0, -32.0), 0.0, Vector3(9.0, 12.0, 14.0)],
		["cottage_brick_terra", "HarborCottageEast", Vector3(26.5, 0.0, 26.5), -135.0, Vector3(6.5, 5.2, 5.5)],
		["cottage_plaster_terra", "HarborCottageSouth", Vector3(10.5, 0.0, 25.5), 180.0, Vector3(6.5, 5.2, 5.5)],
		["tavern_stables", "HarborShed", Vector3(-4.5, 0.0, 23.0), 90.0, Vector3(7.0, 4.5, 5.0)],
	]


func _build_buildings() -> void:
	for p in _get_building_placements():
		var inst: Node3D = loader.instantiate_glb(str(p[0]))
		inst.name = str(p[1])
		inst.position = p[2]
		inst.rotation_degrees = Vector3(0.0, float(p[3]), 0.0)
		world_root.add_child(inst)
		_ensure_collider_on_glb(inst, p[4])
	_build_willem_hero_cottage()


func _build_willem_hero_cottage() -> void:
	# Hero Landmark: Uncle Willem & Clara's Walk-In Cottage (reuses furnished player_house_hero.glb + Ch1 interior storytelling props!)
	var willem_house: Node3D = loader.instantiate_glb("player_house_hero")
	willem_house.name = "Hero_WillemCottage"
	willem_house.position = Vector3(24.0, 0.0, 16.0)
	willem_house.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	world_root.add_child(willem_house)
	var wc_props: Node3D = loader.instantiate_glb("willem_cottage_props")
	if wc_props != null:
		wc_props.name = "WillemCottageProps_prop"
		wc_props.position.y = 0.05
		# Bug #24: player_house_hero.glb already includes furnished quilt beds; strip duplicate
		# timber pallet beds from willem_cottage_props so beds never clip into each other!
		for ch in wc_props.find_children("*", "Node3D", true, false):
			var nm := ch.name.to_lower()
			if "bed" in nm or "pallet" in nm or "pillow" in nm or "blanket" in nm or "mattress" in nm:
				ch.visible = false
				ch.queue_free()
		willem_house.add_child(wc_props)
	_ensure_collider_on_glb(willem_house, Vector3(7.4, 5.5, 5.6))

	# Warm bakery oven glow (shadow-enabled with distance fade so it stays inside the bakery)
	oven_light = OmniLight3D.new()
	oven_light.light_color = Color(1.0, 0.56, 0.22)
	oven_light.light_energy = 2.0
	oven_light.omni_range = 7.5
	oven_light.shadow_enabled = true
	oven_light.shadow_bias = 0.08
	oven_light.distance_fade_enabled = true
	oven_light.distance_fade_begin = 22.0
	oven_light.distance_fade_shadow = 18.0
	oven_light.position = Vector3(6.0, 1.4, 9.2)
	world_root.add_child(oven_light)


func _build_coastal_trees() -> void:
	var spots := [
		Vector3(36.0, 0.0, 10.0),
		Vector3(37.0, 0.0, -2.0),
		Vector3(36.0, 0.0, 22.0),
		Vector3(18.0, 0.0, 29.0),
		Vector3(2.0, 0.0, 28.0),
		Vector3(-9.0, 0.0, 28.5),
		Vector3(-9.5, 0.0, -25.0),
		Vector3(24.0, 0.0, -29.0),
	]
	for i in range(spots.size()):
		var pos: Vector3 = spots[i]
		if open_world_mode and pos.x > 25.0 and pos.z >= 1.0 and pos.z <= 10.0:
			pos.z += 4.0 if pos.z >= 5.5 else -4.0
		var t_node: Node3D = loader.instantiate_glb("stylized_oak_tree")
		if t_node != null:
			var sc := 1.0 + (i % 3) * 0.14
			t_node.name = "BrugesOak_%d" % i
			t_node.position = pos
			t_node.rotation_degrees = Vector3(0.0, float((i * 53) % 360), 0.0)
			t_node.scale = Vector3.ONE * sc
			world_root.add_child(t_node)
			_ensure_collider_on_glb(t_node, Vector3(0.85, 5.0, 0.85))


func _spawn_physics_prop(glb_name: String, label: String, pos: Vector3, mass: float) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = "Prop_%s" % label.replace(" ", "_")
	rb.position = pos
	rb.mass = mass
	rb.set_meta("prop_kind", label)
	var mesh_root: Node3D = loader.instantiate_glb(glb_name)
	rb.add_child(mesh_root)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.86, 0.86, 0.86)
	cs.shape = sh
	cs.position = Vector3(0.0, 0.43, 0.0)
	rb.add_child(cs)
	world_root.add_child(rb)
	physics_props.append(rb)
	return rb


func _ensure_collider_on_glb(root: Node3D, fallback_size: Vector3) -> void:
	if root == null:
		return
	var found := root.find_children("*", "CollisionObject3D", true, false)
	if not found.is_empty():
		return
	var sb := StaticBody3D.new()
	sb.name = "%s_FallbackCol" % root.name
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = fallback_size
	cs.shape = bs
	cs.position = Vector3(0.0, fallback_size.y * 0.5, 0.0)
	sb.add_child(cs)
	root.add_child(sb)
