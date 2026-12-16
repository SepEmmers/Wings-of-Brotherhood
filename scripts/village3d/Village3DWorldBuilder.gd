class_name Village3DWorldBuilder
extends RefCounted

## Builds the 64m x 64m Flemish Medieval Village diorama, canal brook, lighting moods,
## static GLB landmarks, dynamic RigidBody3D sandbox props, and NPC spawn metadata.

var loader
var world_root: Node3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var lantern_lights: Array[OmniLight3D] = []
var forge_light: OmniLight3D = null
var water_mesh: MeshInstance3D = null
var water_shader_mat: ShaderMaterial = null
var physics_props: Array[RigidBody3D] = []
var _prop_spawns: Array[Dictionary] = []
var current_mood: String = "afternoon"


func build(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()

	_setup_lighting_and_sky()
	_build_terrain_and_canal()
	_build_perimeter_bounds()
	_place_architecture_and_props()
	_spawn_physics_props()
	set_time_mood("afternoon")


func _setup_lighting_and_sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_density = 0.0042
	env.fog_sky_affect = 0.35

	world_env = WorldEnvironment.new()
	world_env.name = "VillageEnvironment"
	world_env.environment = env
	world_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 75.0
	sun_light.shadow_bias = 0.03
	world_root.add_child(sun_light)


func set_time_mood(mood: String) -> void:
	current_mood = mood
	var env := world_env.environment
	match mood:
		"sunset":
			sky_mat.sky_top_color = Color(0.24, 0.27, 0.45)
			sky_mat.sky_horizon_color = Color(0.95, 0.56, 0.28)
			sky_mat.ground_horizon_color = Color(0.45, 0.32, 0.20)
			sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.10)
			sky_mat.sun_angle_max = 18.0
			sun_light.rotation_degrees = Vector3(-18.0, 42.0, 0.0)
			sun_light.light_color = Color(1.0, 0.66, 0.38)
			sun_light.light_energy = 1.20
			env.ambient_light_energy = 0.36
			env.fog_light_color = Color(0.86, 0.55, 0.35)
			env.fog_density = 0.0065
			_set_lantern_energy(2.8)
		"night":
			sky_mat.sky_top_color = Color(0.03, 0.05, 0.12)
			sky_mat.sky_horizon_color = Color(0.10, 0.15, 0.28)
			sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
			sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.07)
			sun_light.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
			sun_light.light_color = Color(0.56, 0.68, 0.96)
			sun_light.light_energy = 0.42
			env.ambient_light_energy = 0.28
			env.fog_light_color = Color(0.08, 0.12, 0.22)
			env.fog_density = 0.0075
			_set_lantern_energy(4.4)
		_:
			current_mood = "afternoon"
			sky_mat.sky_top_color = Color(0.24, 0.48, 0.80)
			sky_mat.sky_horizon_color = Color(0.74, 0.85, 0.92)
			sky_mat.ground_horizon_color = Color(0.32, 0.40, 0.23)
			sky_mat.ground_bottom_color = Color(0.16, 0.24, 0.12)
			sun_light.rotation_degrees = Vector3(-44.0, 32.0, 0.0)
			sun_light.light_color = Color(1.0, 0.93, 0.80)
			sun_light.light_energy = 1.15
			env.ambient_light_energy = 0.38
			env.fog_light_color = Color(0.76, 0.83, 0.88)
			env.fog_density = 0.0038
			_set_lantern_energy(1.15)


func _set_lantern_energy(energy: float) -> void:
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


func _add_static_box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _build_terrain_and_canal() -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var mat_grass_west: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(14.0, 18.0, 1.0), 0.92, 0.7)
	var mat_grass_east: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(5.0, 18.0, 1.0), 0.92, 0.7)
	var mat_cobble: StandardMaterial3D = loader.make_pbr_material("cobble_stone", Vector3(10.0, 10.0, 1.0), 0.78, 1.1)
	var mat_road: StandardMaterial3D = loader.make_pbr_material("cobble_stone", Vector3(3.0, 6.0, 1.0), 0.80, 1.0)
	var mat_brick: StandardMaterial3D = loader.make_pbr_material("brick_flemish", Vector3(14.0, 1.5, 1.0), 0.86, 1.0)
	var mat_bed: StandardMaterial3D = loader.make_pbr_material("cobble_stone", Vector3(3.0, 18.0, 1.0), 0.88, 0.9)
	mat_bed.albedo_color = Color(0.45, 0.50, 0.48)

	# Distant outer countryside meadow & canal extension so edges blend seamlessly to horizon
	var mat_far_grass := StandardMaterial3D.new()
	mat_far_grass.albedo_color = Color(0.22, 0.32, 0.15)
	mat_far_grass.roughness = 0.95
	var far_plane := MeshInstance3D.new()
	var fpm := PlaneMesh.new()
	fpm.size = Vector2(260.0, 260.0)
	far_plane.mesh = fpm
	far_plane.material_override = mat_far_grass
	far_plane.position = Vector3(0.0, -1.65, 0.0)
	terrain.add_child(far_plane)

	# West village bank: X [-32..12.6] -> width 44.6, center X = -9.7
	_add_static_box(terrain, "WestGround", Vector3(44.6, 1.0, 64.0), Vector3(-9.7, -0.5, 0.0), mat_grass_west)
	# East orchard bank: X [19.4..32] -> width 12.6, center X = 25.7
	_add_static_box(terrain, "EastGround", Vector3(12.6, 1.0, 64.0), Vector3(25.7, -0.5, 0.0), mat_grass_east)
	# Canal bed: X [12.6..19.4] -> width 6.8, top at Y = -1.45
	_add_static_box(terrain, "CanalBed", Vector3(7.2, 0.6, 64.0), Vector3(16.0, -1.75, 0.0), mat_bed)
	# Canal brick retaining walls (skip Z [-1.8..1.8] on top curb? No, bridge steps cleanly up from Y=0.02)
	_add_static_box(terrain, "CanalWallWest", Vector3(0.45, 1.55, 64.0), Vector3(12.5, -0.72, 0.0), mat_brick)
	_add_static_box(terrain, "CanalWallEast", Vector3(0.45, 1.55, 64.0), Vector3(19.5, -0.72, 0.0), mat_brick)

	# Central cobbled village square (Y top = 0.025, clean bevelled step)
	_add_static_box(terrain, "CobbleSquare", Vector3(23.5, 0.05, 22.5), Vector3(-1.8, 0.0, 0.0), mat_cobble)
	# Cobble road connecting square to bridgehead & across east orchard
	_add_static_box(terrain, "BridgeRoadWest", Vector3(6.8, 0.05, 4.4), Vector3(9.4, 0.0, 0.0), mat_road)
	_add_static_box(terrain, "BridgeRoadEast", Vector3(8.5, 0.05, 4.2), Vector3(23.5, 0.0, 0.0), mat_road)
	# West lane road
	_add_static_box(terrain, "WestLane", Vector3(10.0, 0.05, 4.2), Vector3(-17.0, 0.0, 0.0), mat_road)

	# Animated shimmering water plane across canal
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform vec3 deep_col : source_color = vec3(0.09, 0.22, 0.26);
uniform vec3 foam_col : source_color = vec3(0.38, 0.56, 0.58);
void fragment() {
	float t = TIME * 1.2;
	float w1 = sin(UV.x * 22.0 + t) * cos(UV.y * 55.0 - t * 1.3);
	float w2 = sin((UV.x + UV.y * 0.6) * 38.0 - t * 0.9);
	float ripple = clamp(0.5 + 0.5 * (w1 * 0.6 + w2 * 0.4), 0.0, 1.0);
	ALBEDO = mix(deep_col, foam_col, smoothstep(0.55, 0.95, ripple) * 0.55);
	ROUGHNESS = 0.14;
	METALLIC = 0.12;
	ALPHA = 0.84;
	NORMAL = normalize(vec3(w1 * 0.12, 1.0, w2 * 0.12));
}
"""
	water_shader_mat = ShaderMaterial.new()
	water_shader_mat.shader = shader
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "CanalWater"
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.8, 64.0)
	pm.subdivide_width = 16
	pm.subdivide_depth = 48
	water_mesh.mesh = pm
	water_mesh.material_override = water_shader_mat
	water_mesh.position = Vector3(16.0, -0.42, 0.0)
	terrain.add_child(water_mesh)


func _build_perimeter_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	world_root.add_child(bounds)
	var walls := [
		[Vector3(66.0, 6.0, 1.0), Vector3(0.0, 3.0, -31.5)],
		[Vector3(66.0, 6.0, 1.0), Vector3(0.0, 3.0, 31.5)],
		[Vector3(1.0, 6.0, 66.0), Vector3(-31.5, 3.0, 0.0)],
		[Vector3(1.0, 6.0, 66.0), Vector3(31.5, 3.0, 0.0)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = w[0]
		cs.shape = b
		cs.position = w[1]
		bounds.add_child(cs)


func _place_static(asset_name: String, pos: Vector3, yaw_deg: float, scale_uni: float = 1.0, fallback_col_size: Vector3 = Vector3.ZERO) -> Node3D:
	var node: Node3D = loader.instantiate_glb(asset_name)
	node.position = pos
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	node.scale = Vector3.ONE * scale_uni
	if fallback_col_size != Vector3.ZERO:
		loader.ensure_static_collider(node, fallback_col_size, Vector3(0.0, fallback_col_size.y * 0.5, 0.0))
	world_root.add_child(node)
	return node


func _place_lantern(pos: Vector3, yaw_deg: float) -> void:
	var post := _place_static("lantern_post", pos, yaw_deg, 1.0, Vector3(0.45, 3.2, 0.45))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.36)
	light.light_energy = 1.05
	light.omni_range = 10.5
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	# Lantern hangs at local -Z 0.66, Y 2.95
	light.position = Vector3(0.0, 2.90, -0.72)
	post.add_child(light)
	lantern_lights.append(light)


func _place_architecture_and_props() -> void:
	# Hero Centerpiece Well
	_place_static("village_stone_well", Vector3(0.0, 0.02, 0.0), 15.0, 1.0, Vector3(1.8, 2.8, 1.8))

	# "De Gouden Gans" Tavern (NW corner, +Z front facing SE into square)
	_place_static("village_tavern", Vector3(-11.2, 0.0, -10.8), 46.0, 1.0, Vector3(9.6, 5.8, 6.4))

	# Smithy Workshop (SW corner, +Z front facing NE into square)
	var smithy := _place_static("smithy_workshop", Vector3(-11.5, 0.0, 11.0), 134.0, 1.0, Vector3(6.6, 3.2, 5.0))
	forge_light = OmniLight3D.new()
	forge_light.light_color = Color(1.0, 0.42, 0.12)
	forge_light.light_energy = 2.4
	forge_light.omni_range = 8.0
	forge_light.position = Vector3(-1.5, 1.65, 0.9)
	smithy.add_child(forge_light)
	var embers := CPUParticles3D.new()
	embers.position = Vector3(-1.5, 1.55, 1.0)
	embers.amount = 18
	embers.lifetime = 1.4
	embers.direction = Vector3(0.0, 1.0, 0.0)
	embers.spread = 22.0
	embers.initial_velocity_min = 0.8
	embers.initial_velocity_max = 1.8
	embers.gravity = Vector3(0.0, 0.25, 0.0)
	embers.scale_amount_min = 0.04
	embers.scale_amount_max = 0.09
	var ep_mesh := BoxMesh.new()
	ep_mesh.size = Vector3(0.06, 0.06, 0.06)
	var ep_mat := StandardMaterial3D.new()
	ep_mat.albedo_color = Color(1.0, 0.55, 0.12)
	ep_mat.emission_enabled = true
	ep_mat.emission = Color(1.0, 0.45, 0.08)
	ep_mat.emission_energy_multiplier = 4.0
	ep_mesh.material = ep_mat
	embers.mesh = ep_mesh
	smithy.add_child(embers)

	# Flemish Cottages framing N, S, W, and East Orchard (+Z fronts facing square/lane)
	_place_static("flemish_cottage_a", Vector3(6.2, 0.0, -11.5), -28.0, 1.0, Vector3(6.2, 5.4, 5.2))
	_place_static("flemish_cottage_b", Vector3(5.8, 0.0, 11.2), -153.0, 1.0, Vector3(6.5, 5.6, 5.2))
	_place_static("flemish_cottage_b", Vector3(-20.5, 0.0, -3.8), 80.0, 0.96, Vector3(6.5, 5.6, 5.2))
	_place_static("flemish_cottage_a", Vector3(25.2, 0.0, -6.2), -76.0, 1.02, Vector3(6.2, 5.4, 5.2))

	# Arched Stone Canal Bridge spanning X [12.4 .. 19.6] at Z = 0
	_place_static("stone_canal_bridge", Vector3(16.0, 0.02, 0.0), 0.0, 1.0, Vector3(7.2, 1.2, 4.2))

	# Market Stalls & Horse Cart
	_place_static("market_stall", Vector3(-3.2, 0.02, 6.2), 162.0, 1.0, Vector3(3.2, 2.5, 1.2))
	_place_static("market_stall", Vector3(4.2, 0.02, -5.8), -32.0, 1.0, Vector3(3.2, 2.5, 1.2))
	_place_static("wooden_horse_cart", Vector3(6.2, 0.02, 3.6), 52.0, 1.0, Vector3(1.8, 1.6, 3.0))

	# 6 Lantern Posts
	_place_lantern(Vector3(-5.8, 0.02, -5.8), -135.0)
	_place_lantern(Vector3(3.6, 0.02, -2.5), 40.0)
	_place_lantern(Vector3(-5.8, 0.02, 5.4), -45.0)
	_place_lantern(Vector3(11.4, 0.02, -2.4), 90.0)
	_place_lantern(Vector3(20.6, 0.02, 2.4), -90.0)
	_place_lantern(Vector3(-14.2, 0.02, 1.8), 0.0)

	# Perimeter Timber Fences along canal banks & lanes
	for fz in [-15.0, -12.0, -9.0, -6.0, 6.0, 9.0, 12.0, 15.0]:
		_place_static("timber_fence_section", Vector3(11.8, 0.0, fz), 90.0, 1.0, Vector3(3.0, 1.2, 0.3))
	for fx in [-24.0, -21.0, -18.0, -6.0, -3.0, 0.0, 3.0, 6.0]:
		_place_static("timber_fence_section", Vector3(fx, 0.0, -21.0), 0.0, 1.0, Vector3(3.0, 1.2, 0.3))
		_place_static("timber_fence_section", Vector3(fx, 0.0, 21.0), 0.0, 1.0, Vector3(3.0, 1.2, 0.3))

	# Stylized Oak Trees framing the village skyline & eastern orchard
	var tree_spots := [
		[Vector3(-22.0, 0.0, -16.0), 18.0, 1.08],
		[Vector3(-19.0, 0.0, 16.5), 75.0, 1.02],
		[Vector3(-4.0, 0.0, -19.5), 130.0, 1.15],
		[Vector3(10.0, 0.0, -18.5), 45.0, 0.95],
		[Vector3(9.5, 0.0, 18.5), -60.0, 1.10],
		[Vector3(-25.5, 0.0, 6.5), 110.0, 1.12],
		[Vector3(24.5, 0.0, 7.5), -25.0, 1.05],
		[Vector3(27.0, 0.0, 15.5), 85.0, 1.18],
		[Vector3(26.5, 0.0, -16.0), -110.0, 0.98],
		[Vector3(21.5, 0.0, 11.5), 32.0, 0.90],
	]
	for ts in tree_spots:
		_place_static("stylized_oak_tree", ts[0], ts[1], ts[2], Vector3(1.1, 3.2, 1.1))


func _spawn_physics_props() -> void:
	_prop_spawns = [
		# Tavern porch & side alley
		{"kind": "barrel", "pos": Vector3(-7.4, 0.02, -7.2), "yaw": 12.0},
		{"kind": "barrel", "pos": Vector3(-8.2, 0.02, -7.8), "yaw": 48.0},
		{"kind": "crate", "pos": Vector3(-6.4, 0.02, -8.1), "yaw": 22.0},
		{"kind": "crate", "pos": Vector3(-6.4, 0.78, -8.1), "yaw": 35.0},
		{"kind": "keg", "pos": Vector3(-9.5, 0.02, -6.4), "yaw": 0.0},
		# Market square & stalls
		{"kind": "crate", "pos": Vector3(-1.4, 0.02, 5.4), "yaw": 15.0},
		{"kind": "barrel", "pos": Vector3(-5.0, 0.02, 5.6), "yaw": 80.0},
		{"kind": "crate", "pos": Vector3(2.4, 0.02, -4.8), "yaw": -18.0},
		{"kind": "barrel", "pos": Vector3(6.1, 0.02, -5.1), "yaw": 5.0},
		{"kind": "keg", "pos": Vector3(4.5, 0.02, 4.8), "yaw": 0.0},
		# Cart cargo cluster
		{"kind": "crate", "pos": Vector3(7.6, 0.02, 2.9), "yaw": 40.0},
		{"kind": "barrel", "pos": Vector3(7.8, 0.02, 4.1), "yaw": 10.0},
		# Smithy yard
		{"kind": "barrel", "pos": Vector3(-7.9, 0.02, 8.8), "yaw": 30.0},
		{"kind": "crate", "pos": Vector3(-8.8, 0.02, 7.8), "yaw": -25.0},
		{"kind": "keg", "pos": Vector3(-7.2, 0.02, 10.0), "yaw": 0.0},
		# Well & bridgehead
		{"kind": "barrel", "pos": Vector3(1.6, 0.02, -0.8), "yaw": 0.0},
		{"kind": "crate", "pos": Vector3(11.4, 0.02, 1.9), "yaw": 8.0},
		# East orchard
		{"kind": "crate", "pos": Vector3(22.2, 0.02, -3.2), "yaw": 24.0},
		{"kind": "barrel", "pos": Vector3(23.1, 0.02, -3.5), "yaw": 60.0},
		{"kind": "keg", "pos": Vector3(22.5, 0.02, 3.2), "yaw": 0.0},
	]
	reset_physics_props()


func reset_physics_props() -> void:
	for rb in physics_props:
		if is_instance_valid(rb):
			rb.queue_free()
	physics_props.clear()

	for spec in _prop_spawns:
		var kind: String = spec["kind"]
		var rb := RigidBody3D.new()
		rb.position = spec["pos"]
		rb.rotation_degrees = Vector3(0.0, spec["yaw"], 0.0)
		rb.linear_damp = 0.35
		rb.angular_damp = 0.65
		rb.set_meta("prop_kind", kind)
		rb.set_meta("flammable", true)
		rb.set_meta("explosive", kind == "keg")
		rb.set_meta("burning", false)

		var cs := CollisionShape3D.new()
		var asset_name := "physics_crate"
		if kind == "crate":
			rb.mass = 12.0
			var box := BoxShape3D.new()
			box.size = Vector3(0.74, 0.74, 0.74)
			cs.shape = box
			cs.position = Vector3(0.0, 0.37, 0.0)
		elif kind == "barrel":
			asset_name = "physics_barrel"
			rb.mass = 16.0
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.31
			cyl.height = 0.88
			cs.shape = cyl
			cs.position = Vector3(0.0, 0.44, 0.0)
		else:
			asset_name = "powder_keg"
			rb.mass = 10.0
			var cyl2 := CylinderShape3D.new()
			cyl2.radius = 0.27
			cyl2.height = 0.76
			cs.shape = cyl2
			cs.position = Vector3(0.0, 0.38, 0.0)

		rb.add_child(cs)
		var visual: Node3D = loader.instantiate_glb(asset_name)
		rb.add_child(visual)
		world_root.add_child(rb)
		physics_props.append(rb)
