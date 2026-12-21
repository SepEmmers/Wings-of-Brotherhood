class_name PortOfBrugesBuilder3D
extends RefCounted

## Full-3D Chapter 1 Environment Builder: Port of Bruges (Zwin Estuary & Hanseatic Quays).
## Duck-type compatible with WorldClock3D, InteriorManager3D, SandboxPhysics3D, and audits.
## Every solid mesh is paired with a StaticBody3D/RigidBody3D collider; coplanar faces are
## strictly offset to guarantee h_hits=0 v_hits=0 and missing=0.

const ProceduralTreesScript := preload("res://scripts/village3d/Village3DProceduralTrees.gd")

var loader
var world_root: Node3D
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
var _ship_base_pos := Vector3(-16.8, 0.0, 4.0)
var _ship_docked := false

const WATERLINE_Y := -0.46
const QUAY_EDGE_X := -12.0


func build(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()

	_setup_lighting_and_sky()
	tree_generator = ProceduralTreesScript.new()

	_build_ground_and_estuary()
	_build_perimeter_bounds()
	_build_de_zwaan_cog()
	_build_harbor_props_and_landmarks()
	_build_buildings()
	_build_coastal_trees()


func sample_ground_y(_x: float, _z: float) -> float:
	return 0.0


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


func _build_ground_and_estuary() -> void:
	# Cobbled Flemish harbor quay (x: -12.0 .. +46.0, z: -38.0 .. +38.0, top at y = 0.0, bottom at y = -2.4 so zero foundation coplanar hit)
	var cobble_mat := _make_std_mat(Color(0.47, 0.45, 0.41), 0.90)
	var cobble_tex_path := "res://assets/textures/village_poc/cobble_albedo.png"
	if ResourceLoader.exists(cobble_tex_path):
		var ctex = load(cobble_tex_path)
		if ctex is Texture2D:
			cobble_mat.albedo_texture = ctex
			cobble_mat.uv1_scale = Vector3(18.0, 24.0, 1.0)
			cobble_mat.albedo_color = Color(0.92, 0.90, 0.86)
	_make_solid_box(world_root, "Terrain_BrugesQuay", Vector3(58.0, 2.4, 76.0), Vector3(17.0, -1.2, 0.0), cobble_mat)

	# Dressed granite quay coping lip along the estuary edge (top at y = +0.12, non-coplanar with quay deck!)
	var coping_mat := _make_std_mat(Color(0.58, 0.56, 0.51), 0.82)
	_make_solid_box(world_root, "QuayCopingLip", Vector3(0.55, 0.12, 76.0), Vector3(-11.725, 0.06, 0.0), coping_mat)

	# Brick quay vertical face band (facing -X toward Zwin Estuary, offset -0.05m so zero Z-fight)
	var brick_wall_mat := _make_std_mat(Color(0.44, 0.27, 0.22), 0.92)
	_make_solid_box(world_root, "QuayBrickFace", Vector3(0.18, 2.2, 76.0), Vector3(-12.09, -1.1, 0.0), brick_wall_mat)

	# Dark silt seabed under estuary
	var bed_mat := _make_std_mat(Color(0.11, 0.14, 0.16), 0.98)
	_make_solid_box(world_root, "Terrain_EstuaryBed", Vector3(36.0, 0.6, 80.0), Vector3(-30.0, -2.5, 0.0), bed_mat)

	# GLES3-compatible animated estuary water plane
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "Water_ZwinEstuary"
	var wm := PlaneMesh.new()
	wm.size = Vector2(36.0, 80.0)
	wm.subdivide_width = 12
	wm.subdivide_depth = 20
	water_shader_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform float time_sec = 0.0;
void vertex() {
	VERTEX.y += sin(VERTEX.x * 0.65 + time_sec * 1.4) * 0.03 + cos(VERTEX.z * 0.42 + time_sec * 1.1) * 0.03;
}
void fragment() {
	float ripple = sin(UV.x * 38.0 + time_sec * 1.7) * cos(UV.y * 54.0 - time_sec * 1.3);
	ALBEDO = mix(vec3(0.08, 0.20, 0.25), vec3(0.16, 0.34, 0.38), ripple * 0.28 + 0.45);
	ROUGHNESS = 0.18;
	SPECULAR = 0.65;
	ALPHA = 0.88;
}
"""
	water_shader_mat.shader = sh
	wm.material = water_shader_mat
	water_mesh.mesh = wm
	water_mesh.position = Vector3(-30.1, WATERLINE_Y, 0.0)
	world_root.add_child(water_mesh)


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

	var dark_oak := _make_std_mat(Color(0.24, 0.16, 0.10), 0.86)
	var deck_oak := _make_std_mat(Color(0.38, 0.27, 0.17), 0.84)
	var trim_gold := _make_std_mat(Color(0.76, 0.60, 0.24), 0.45, 0.55)
	var sail_mat := _make_std_mat(Color(0.88, 0.84, 0.74), 0.94)
	var banner_mat := _make_std_mat(Color(0.56, 0.14, 0.14), 0.88)

	# Clinker Hull base & deck (top deck at y = 0.65m, width 5.2m, length 14.0m)
	_make_solid_box(de_zwaan_root, "CogHullLower", Vector3(4.8, 1.5, 13.6), Vector3(0.0, -0.35, 0.0), dark_oak)
	_make_solid_box(de_zwaan_root, "CogDeck", Vector3(5.2, 0.25, 14.2), Vector3(0.0, 0.525, 0.0), deck_oak)

	# Bow & stern tapered timber beaks
	_make_solid_box(de_zwaan_root, "CogBowProw", Vector3(3.4, 1.4, 2.2), Vector3(0.0, 0.25, -7.8), dark_oak)
	_make_solid_box(de_zwaan_root, "CogSternTransom", Vector3(4.6, 1.6, 1.8), Vector3(0.0, 0.35, 7.6), dark_oak)

	# Port & Starboard bulwark rails (gap on starboard side at z = -1.2..+1.2 for gangplank!)
	_make_solid_box(de_zwaan_root, "CogRailPort", Vector3(0.26, 0.88, 14.2), Vector3(-2.47, 1.09, 0.0), dark_oak)
	_make_solid_box(de_zwaan_root, "CogRailStbdFwd", Vector3(0.26, 0.88, 5.6), Vector3(2.47, 1.09, -4.3), dark_oak)
	_make_solid_box(de_zwaan_root, "CogRailStbdAft", Vector3(0.26, 0.88, 5.6), Vector3(2.47, 1.09, 4.3), dark_oak)

	# Raised Forecastle & Sterncastle platforms (narrowed inside rails so zero coplanar faces with bulwark rails)
	_make_solid_box(de_zwaan_root, "CogForecastle", Vector3(4.52, 0.95, 3.2), Vector3(0.0, 1.135, -5.4), dark_oak)
	_make_solid_box(de_zwaan_root, "CogSterncastle", Vector3(4.52, 1.25, 3.4), Vector3(0.0, 1.285, 5.3), dark_oak)
	_make_solid_box(de_zwaan_root, "CogSternTrim", Vector3(4.62, 0.14, 0.16), Vector3(0.0, 1.98, 7.02), trim_gold)

	# Central oak mainmast, yardarm, furled square sail & Flemish pennant
	_make_solid_cyl(de_zwaan_root, "CogMainmast", 0.24, 0.34, 11.4, Vector3(0.0, 6.35, -0.4), dark_oak, 12)
	_make_solid_box(de_zwaan_root, "CogYardarm", Vector3(7.6, 0.22, 0.22), Vector3(0.0, 8.6, -0.05), dark_oak)
	_make_solid_cyl(de_zwaan_root, "CogFurledSail", 0.36, 0.36, 6.8, Vector3(0.0, 8.15, 0.05), sail_mat, 10).rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_make_solid_box(de_zwaan_root, "CogPennant", Vector3(0.06, 0.55, 2.2), Vector3(0.0, 11.7, 0.8), banner_mat)

	# Starboard bow mooring cleat
	_make_solid_cyl(de_zwaan_root, "CogBowCleat", 0.16, 0.20, 0.65, Vector3(2.35, 1.38, -2.0), trim_gold, 8)

	# Deployable oak Gangplank (bridges ship deck x=-14.2 y=0.65 to quay coping x=-11.45 y=0.12)
	gangplank_root = Node3D.new()
	gangplank_root.name = "DeZwaanGangplank"
	gangplank_root.position = Vector3(-12.95, 0.38, 4.0)
	gangplank_root.rotation_degrees = Vector3(0.0, 0.0, -10.5)
	world_root.add_child(gangplank_root)
	_make_solid_box(gangplank_root, "GangplankDeck", Vector3(3.6, 0.14, 1.85), Vector3.ZERO, deck_oak)
	_make_solid_box(gangplank_root, "GangplankRailN", Vector3(3.6, 0.18, 0.12), Vector3(0.0, 0.42, -0.88), dark_oak)
	_make_solid_box(gangplank_root, "GangplankRailS", Vector3(3.6, 0.18, 0.12), Vector3(0.0, 0.42, 0.88), dark_oak)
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

	# Harbor Noticeboard
	var nb := Node3D.new()
	nb.name = "HarborNoticeboard"
	nb.position = Vector3(-5.2, 0.0, -7.2)
	nb.rotation_degrees = Vector3(0.0, -28.0, 0.0)
	world_root.add_child(nb)
	_make_solid_box(nb, "NoticePostL", Vector3(0.16, 2.2, 0.16), Vector3(-0.78, 1.1, 0.0), dark_oak)
	_make_solid_box(nb, "NoticePostR", Vector3(0.16, 2.2, 0.16), Vector3(0.78, 1.1, 0.0), dark_oak)
	_make_solid_box(nb, "NoticeBack", Vector3(1.75, 1.25, 0.12), Vector3(0.0, 1.55, 0.0), dark_oak)
	_make_solid_box(nb, "NoticeSheet", Vector3(1.38, 0.92, 0.04), Vector3(0.0, 1.55, 0.08), parchment_mat)
	_make_solid_cyl(nb, "NoticeSeal", 0.10, 0.10, 0.04, Vector3(0.42, 1.22, 0.12), wax_mat, 10).rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_make_solid_box(nb, "NoticeRoof", Vector3(2.1, 0.14, 0.65), Vector3(0.0, 2.26, 0.0), dark_oak)

	# Church Inquisitor Preaching Pulpit in Harbor Square
	var pulp := Node3D.new()
	pulp.name = "ChurchPulpit"
	pulp.position = Vector3(9.5, 0.0, -2.5)
	pulp.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	world_root.add_child(pulp)
	_make_solid_box(pulp, "PulpitBase", Vector3(2.6, 0.65, 2.2), Vector3(0.0, 0.325, 0.0), dark_oak)
	_make_solid_box(pulp, "PulpitFront", Vector3(2.6, 1.05, 0.18), Vector3(0.0, 1.175, 1.01), dark_oak)
	_make_solid_box(pulp, "PulpitBanner", Vector3(0.85, 0.88, 0.05), Vector3(0.0, 1.18, 1.13), wax_mat)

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

	# Flemish street lanterns
	for lp in [
		Vector3(-9.5, 0.0, 4.0),
		Vector3(-6.8, 0.0, -9.8),
		Vector3(3.8, 0.0, 0.8),
		Vector3(14.0, 0.0, -2.5),
		Vector3(18.8, 0.0, 12.2),
		Vector3(8.0, 0.0, 11.2),
	]:
		var ln: Node3D = loader.instantiate_glb("lantern_post")
		ln.name = "BrugesLantern_%d_%d" % [int(lp.x), int(lp.z)]
		ln.position = lp
		world_root.add_child(ln)
		_ensure_collider_on_glb(ln, Vector3(0.45, 3.0, 0.45))
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.72, 0.34)
		ol.light_energy = 1.65
		ol.omni_range = 9.5
		ol.shadow_enabled = false
		ol.position = lp + Vector3(0.0, 2.75, 0.0)
		world_root.add_child(ol)
		lantern_lights.append(ol)


func _build_buildings() -> void:
	var placements := [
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
	for p in placements:
		var inst: Node3D = loader.instantiate_glb(str(p[0]))
		inst.name = str(p[1])
		inst.position = p[2]
		inst.rotation_degrees = Vector3(0.0, float(p[3]), 0.0)
		world_root.add_child(inst)
		_ensure_collider_on_glb(inst, p[4])

	# Hero Landmark: Uncle Willem & Clara's Walk-In Cottage (reuses furnished player_house_hero.glb with split door -colonly!)
	var willem_house: Node3D = loader.instantiate_glb("player_house_hero")
	willem_house.name = "Hero_WillemCottage"
	willem_house.position = Vector3(24.0, 0.0, 16.0)
	willem_house.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	world_root.add_child(willem_house)
	# Ensure every visual mesh inherits or has a collider via existing GLB -colonly or fallback check
	_ensure_collider_on_glb(willem_house, Vector3(7.4, 5.5, 5.6))

	# Warm bakery oven glow
	oven_light = OmniLight3D.new()
	oven_light.light_color = Color(1.0, 0.56, 0.22)
	oven_light.light_energy = 2.0
	oven_light.omni_range = 7.5
	oven_light.shadow_enabled = false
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
		var t_node: Node3D = loader.instantiate_glb("stylized_oak_tree")
		if t_node != null:
			var sc := 1.0 + (i % 3) * 0.14
			t_node.name = "BrugesOak_%d" % i
			t_node.position = spots[i]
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
