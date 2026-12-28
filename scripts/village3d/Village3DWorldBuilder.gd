class_name Village3DWorldBuilder
extends RefCounted

## Builds the expanded 304m x 304m Medieval Flanders countryside valley ("Heverlee-aan-de-Dijle")
## plus seamless rolling Flanders hills out to r=420m. Keeps the intimate village core intact
## while spreading out Church Hill, West Farmstead, Windmill Ridge, South Lock, and SE Woodlot.
## Delegates district massing, existing GLB placement, and placeholder landmarks to Village3DSettlementLayout.

const SettlementLayoutScript := preload("res://scripts/village3d/Village3DSettlementLayout.gd")
const ProceduralTreesScript := preload("res://scripts/village3d/Village3DProceduralTrees.gd")
const FoliageSystemScript := preload("res://scripts/village3d/Village3DFoliageSystem.gd")
const GoldenHourEnvScript := preload("res://scripts/3d/golden_hour_environment.gd")
const TerrainSamplerScript := preload("res://scripts/foliage/FoliageTerrainSampler.gd")

var loader
var world_root: Node3D
var open_world_mode: bool = false
var settlement_layout
var tree_generator
var foliage_system
var golden_env
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var lantern_lights: Array[OmniLight3D] = []
var forge_light: OmniLight3D = null
var water_mesh: MeshInstance3D = null
var water_shader_mat: ShaderMaterial = null
var terrain_splat_mat: ShaderMaterial = null
var moored_boat: Node3D = null
var physics_props: Array[RigidBody3D] = []
var _prop_spawns: Array[Dictionary] = []
var current_mood: String = "afternoon"
var _chunk_done: bool = false
var _chunk_base_state: Dictionary = {}


static func get_required_glb_names() -> PackedStringArray:
	var seen: Dictionary = {}
	var out: PackedStringArray = PackedStringArray()
	for base_glb in [
		"stone_canal_bridge", "village_stone_well", "market_stall", "lantern_post",
		"physics_crate", "physics_barrel", "powder_keg", "wooden_rowboat", "wooden_horse_cart",
		"tavern_table_bench", "bunting_garland", "church_lychgate", "wayside_shrine",
		"nw_toll_gate", "post_windmill", "canal_watermill", "parish_church", "player_house_hero",
	]:
		seen[base_glb] = true
		out.append(base_glb)
	var lp := "res://data/village_poc_layout.json"
	if FileAccess.file_exists(lp):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(lp))
		if parsed is Dictionary:
			for b in (parsed as Dictionary).get("buildings", []):
				var glb := str(b.get("glb", ""))
				if not glb.is_empty() and not seen.has(glb):
					seen[glb] = true
					out.append(glb)
	return out


func begin_chunked_base(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()
	_chunk_done = false
	_chunk_base_state.clear()

	if not open_world_mode:
		_setup_lighting_and_sky()
	tree_generator = ProceduralTreesScript.new()
	foliage_system = FoliageSystemScript.new()

	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)
	terrain_splat_mat = _make_terrain_splatmap_material()

	_chunk_base_state = {
		"stage": "west_bank",
		"terrain": terrain,
		"bank_state": _begin_sculpted_bank_state("WestTerrainVisual", -162.0, 12.06, -162.0, 162.0, 72, 96),
	}


func step_chunked_base(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _chunk_base_state.is_empty():
		return true
	var stage: String = str(_chunk_base_state.get("stage", "done"))
	var terrain: Node3D = _chunk_base_state["terrain"]
	while stage != "done":
		match stage:
			"west_bank":
				var done_w: bool = _step_sculpted_bank_state(_chunk_base_state["bank_state"], terrain, terrain_splat_mat, budget_ms, sync_flush)
				if not done_w:
					return false
				_chunk_base_state["bank_state"] = _begin_sculpted_bank_state("EastTerrainVisual", 19.94, 162.0, -162.0, 162.0, 60, 96)
				_chunk_base_state["stage"] = "east_bank"
				stage = "east_bank"
				if not sync_flush:
					return false
			"east_bank":
				var done_e: bool = _step_sculpted_bank_state(_chunk_base_state["bank_state"], terrain, terrain_splat_mat, budget_ms, sync_flush)
				if not done_e:
					return false
				_chunk_base_state.erase("bank_state")
				_chunk_base_state["stage"] = "canal_and_water"
				stage = "canal_and_water"
				if not sync_flush:
					return false
			"canal_and_water":
				_build_canal_and_water_on_terrain(terrain)
				if not open_world_mode:
					_build_distant_flanders_horizon()
					_build_perimeter_bounds()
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
	settlement_layout = SettlementLayoutScript.new()
	settlement_layout.defer_outer_districts = true
	settlement_layout.chunk_cached_outer = true
	settlement_layout.build_settlement(self, world_root, loader)
	_chunk_done = (settlement_layout.get_pending_deferred_count() == 0)


func step_chunked_layout(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _chunk_done or settlement_layout == null:
		return true
	if sync_flush:
		settlement_layout.step_deferred_loads(999, true)
		_chunk_done = true
		return true
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	var spawned := 0
	while settlement_layout.get_pending_deferred_count() > 0:
		var n: int = int(settlement_layout.step_deferred_loads(1, false))
		if n <= 0:
			break
		spawned += n
		if spawned >= 3 and (Time.get_ticks_usec() - t0) >= budget_usec:
			break
	if settlement_layout.get_pending_deferred_count() == 0:
		_chunk_done = true
		return true
	return false


func build_post_layout() -> void:
	_build_spatial_audio_emitters()
	_spawn_physics_props()
	set_time_mood("afternoon")


func build(parent_root: Node3D, asset_loader, defer_outer_districts: bool = false) -> void:
	var t0 := Time.get_ticks_msec()
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()

	if not open_world_mode:
		_setup_lighting_and_sky()
	var t_env := Time.get_ticks_msec()
	tree_generator = ProceduralTreesScript.new()
	foliage_system = FoliageSystemScript.new()
	_build_terrain_and_canal()
	var t_terr := Time.get_ticks_msec()
	if not open_world_mode:
		_build_distant_flanders_horizon()
	var t_hor := Time.get_ticks_msec()
	if not open_world_mode:
		_build_perimeter_bounds()

	settlement_layout = SettlementLayoutScript.new()
	settlement_layout.defer_outer_districts = defer_outer_districts
	settlement_layout.build_settlement(self, world_root, loader)
	var t_set := Time.get_ticks_msec()

	_build_spatial_audio_emitters()
	_spawn_physics_props()
	set_time_mood("afternoon")
	var t_end := Time.get_ticks_msec()
	print("VILLAGE3D_WORLD_TIMING: env=%dms terrain=%dms horizon=%dms settlement=%dms props=%dms total=%dms deferred=%d" % [
		t_env - t0, t_terr - t_env, t_hor - t_terr, t_set - t_hor, t_end - t_set, t_end - t0,
		settlement_layout.get_pending_deferred_count()
	])


func step_deferred_loads(max_per_frame: int = 1) -> int:
	if settlement_layout == null:
		return 0
	return settlement_layout.step_deferred_loads(max_per_frame)


func update_foliage_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float, downdraft: Dictionary = {}) -> void:
	if foliage_system != null:
		foliage_system.update_actors(player_pos, dragon_pos, dragon_scale, downdraft)


func set_foliage_quality(preset: String) -> Dictionary:
	if foliage_system != null and foliage_system.has_method("set_foliage_quality"):
		return foliage_system.set_foliage_quality(preset)
	return {}


func get_foliage_quality() -> String:
	if foliage_system != null and foliage_system.has_method("get_foliage_quality"):
		return foliage_system.get_foliage_quality()
	return "high"


func apply_macro_canopy_ao(tree_positions: Array, world_min := Vector2(-162.0, -162.0), world_size := Vector2(324.0, 324.0)) -> void:
	if terrain_splat_mat == null or tree_positions.is_empty():
		return
	var ao_tex := TerrainSamplerScript.bake_canopy_ao_map(tree_positions, world_min, world_size, 128, 4.8)
	terrain_splat_mat.set_shader_parameter("tex_canopy_ao", ao_tex)
	terrain_splat_mat.set_shader_parameter("canopy_ao_bounds", Vector4(
		world_min.x, world_min.y, 1.0 / maxf(world_size.x, 0.001), 1.0 / maxf(world_size.y, 0.001)
	))
	terrain_splat_mat.set_shader_parameter("use_canopy_ao", true)


func reload_settlement_layout() -> int:
	if settlement_layout == null:
		return 0
	return settlement_layout.reload_from_json()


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
	# Subtle canal lapping near Stone Canal Bridge, Timber Footbridge, and North Quay Mooring
	for cpos in [
		Vector3(16.0, -0.25, 0.0),
		Vector3(16.0, -0.25, 23.5),
		Vector3(13.8, -0.25, -14.5),
	]:
		sm.spawn_spatial_loop_3d("amb_loop_canal_lap_3d", emitters_root, cpos, -9.0, 19.0, 3.5, "Ambience")


func sample_ground_y(x: float, z: float) -> float:
	# Core flat Market Square, Tavern, Smithy & Stone Bridge basin (r < 22m)
	var dist_core := sqrt(x * x + z * z)
	var core_mask := smoothstep(22.0, 32.0, dist_core)
	# Keep canal bank flat along X in [10..22]
	var canal_mask := smoothstep(0.8, 6.0, maxf(0.0, absf(x - 16.0) - 5.2))

	# 1. North Village Green (Lindeplein) gentle swell at (-2, -46) -> +0.45m
	var d_green := Vector2(x + 2.0, z + 46.0).length()
	var green_h := (1.0 - smoothstep(7.0, 18.0, d_green)) * 0.45

	# 2. St. Martin's Church Hill & Walled Graveyard (Kerkberg) at (-16, -112) -> +6.50m
	var d_church := Vector2(x + 16.0, z + 112.0).length()
	var church_h := (1.0 - smoothstep(20.0, 46.0, d_church)) * 6.50

	# 3. Distant Eastern Windmill Ridge (Molenberg) at (+112, -24) -> +8.50m
	var d_mill := Vector2(x - 112.0, z + 24.0).length()
	var mill_h := (1.0 - smoothstep(12.0, 44.0, d_mill)) * 8.50

	# 4. West/SW Valley Farmstead Knoll at (-100, +24) -> +1.85m
	var d_farm := Vector2(x + 100.0, z - 24.0).length()
	var farm_h := (1.0 - smoothstep(22.0, 50.0, d_farm)) * 1.85

	# 5. SE Oak Woodlot Rise at (+86, +78) -> +3.20m
	var d_wood := Vector2(x - 86.0, z - 78.0).length()
	var wood_h := (1.0 - smoothstep(14.0, 40.0, d_wood)) * 3.20

	# 6. NW Steenweg Approach Rise at (-86, -92) -> +2.20m
	var d_nw := Vector2(x + 86.0, z + 92.0).length()
	var nw_h := (1.0 - smoothstep(12.0, 36.0, d_nw)) * 2.20

	# 7. Gentle rolling countryside meadow undulation outside the village core
	var wave := (sin(x * 0.042 + 0.5) * cos(z * 0.038 - 0.3) * 0.5 + 0.5) * 0.75
	var meadow_h := wave * smoothstep(34.0, 60.0, dist_core)

	return maxf(0.0, (green_h + church_h + mill_h + farm_h + wood_h + nw_h + meadow_h) * core_mask * canal_mask)


static func _sd_round_box_2d(p: Vector2, b: Vector2, r: float) -> float:
	var q := Vector2(absf(p.x), absf(p.y)) - b + Vector2(r, r)
	return minf(maxf(q.x, q.y), 0.0) + Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() - r


static func _sd_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var denom := ba.dot(ba)
	var h := clampf(pa.dot(ba) / maxf(denom, 0.0001), 0.0, 1.0)
	return (pa - ba * h).length()


## Analytical match to _make_terrain_splatmap_material() so footsteps accurately distinguish
## cobblestones, packed dirt lanes, and meadow grass across the sculpted terrain banks.
func sample_surface_type(world_pos: Vector3) -> String:
	var wp := Vector2(world_pos.x, world_pos.z)

	# 1. Cobblestones: Marktplein, Kerkstraat, North Village Green, NW Steenweg, Bridge approaches, West Quay towpath
	var d_sq := _sd_round_box_2d(wp - Vector2(-1.8, 0.0), Vector2(12.2, 11.4), 2.4)
	var d_kerkstraat := _sd_round_box_2d(wp - Vector2(-2.0, -24.0), Vector2(3.1, 14.5), 0.8)
	var d_north_green := _sd_round_box_2d(wp - Vector2(-2.0, -44.0), Vector2(5.2, 4.4), 1.8)
	var d_steenweg_near := _sd_segment_2d(wp, Vector2(-11.0, -10.0), Vector2(-42.0, -46.0)) - 2.3
	var d_bridge_w := _sd_round_box_2d(wp - Vector2(9.8, 0.0), Vector2(3.6, 2.3), 0.8)
	var d_bridge_e := _sd_round_box_2d(wp - Vector2(25.5, 0.0), Vector2(6.6, 2.2), 0.8)
	var d_canal_quay := _sd_round_box_2d(wp - Vector2(11.1, 4.0), Vector2(1.6, 30.0), 0.5)
	var d_cobble := minf(
		minf(minf(d_sq, d_kerkstraat), minf(d_north_green, d_steenweg_near)),
		minf(minf(d_bridge_w, d_bridge_e), d_canal_quay)
	)
	if d_cobble <= 0.45:
		return "cobble"

	# 2. Village lanes & winding dirt country roads
	var d_artisan := _sd_segment_2d(wp, Vector2(-20.5, -15.0), Vector2(-20.5, 29.0)) - 2.3
	var d_south_lane := _sd_segment_2d(wp, Vector2(-3.0, 11.0), Vector2(-3.0, 46.0)) - 2.2
	var d_footbridge := _sd_segment_2d(wp, Vector2(-3.0, 23.5), Vector2(24.0, 23.5)) - 1.9
	var d_core_lanes := minf(minf(d_artisan, d_south_lane), d_footbridge)

	var d_church_net := minf(
		minf(
			minf(_sd_segment_2d(wp, Vector2(-2.0, -46.0), Vector2(-6.0, -68.0)) - 2.1,
				_sd_segment_2d(wp, Vector2(-6.0, -68.0), Vector2(-14.0, -88.0)) - 2.0),
			minf(_sd_segment_2d(wp, Vector2(-14.0, -88.0), Vector2(-16.0, -98.0)) - 2.1,
				_sd_segment_2d(wp, Vector2(-14.0, -88.0), Vector2(-40.0, -90.0)) - 1.7)
		),
		minf(_sd_segment_2d(wp, Vector2(-10.0, -80.0), Vector2(1.0, -84.0)) - 1.7,
			_sd_segment_2d(wp, Vector2(-16.0, -97.0), Vector2(-16.0, -113.0)) - 1.4)
	)
	var d_farm_net := minf(
		minf(_sd_segment_2d(wp, Vector2(-20.5, 8.0), Vector2(-48.0, 10.0)) - 2.1,
			_sd_segment_2d(wp, Vector2(-48.0, 10.0), Vector2(-74.0, 18.0)) - 2.1),
		minf(_sd_segment_2d(wp, Vector2(-74.0, 18.0), Vector2(-96.0, 24.0)) - 2.2,
			_sd_round_box_2d(wp - Vector2(-98.0, 24.0), Vector2(12.0, 7.5), 2.5))
	)
	var d_mill_net := minf(
		minf(_sd_segment_2d(wp, Vector2(29.0, 0.0), Vector2(54.0, -4.0)) - 2.1,
			_sd_segment_2d(wp, Vector2(54.0, -4.0), Vector2(78.0, -12.0)) - 2.0),
		_sd_segment_2d(wp, Vector2(78.0, -12.0), Vector2(106.0, -23.0)) - 2.1
	)
	var d_nw_net := minf(
		_sd_segment_2d(wp, Vector2(-42.0, -46.0), Vector2(-82.0, -88.0)) - 2.3,
		_sd_segment_2d(wp, Vector2(-82.0, -88.0), Vector2(-124.0, -126.0)) - 2.2
	)
	var d_south_net := minf(
		minf(_sd_segment_2d(wp, Vector2(11.0, 32.0), Vector2(11.0, 112.0)) - 1.7,
			_sd_segment_2d(wp, Vector2(24.5, 33.0), Vector2(25.5, 92.0)) - 1.8),
		minf(_sd_segment_2d(wp, Vector2(25.5, 92.0), Vector2(25.5, 110.0)) - 1.7,
			minf(_sd_segment_2d(wp, Vector2(25.0, 36.0), Vector2(54.0, 56.0)) - 1.8,
				_sd_segment_2d(wp, Vector2(54.0, 56.0), Vector2(82.0, 76.0)) - 1.8))
	)
	var d_dirt := minf(minf(d_core_lanes, d_church_net), minf(minf(d_farm_net, d_mill_net), minf(d_nw_net, d_south_net)))
	if d_dirt <= 0.65 or d_cobble <= 2.2:
		return "dirt"

	return "grass"


func update_physics_machinery(time_sec: float) -> void:
	if settlement_layout != null:
		if settlement_layout.windmill_sails_pivot != null and is_instance_valid(settlement_layout.windmill_sails_pivot):
			settlement_layout.windmill_sails_pivot.rotation.z = time_sec * 0.38
		if settlement_layout.watermill_wheel_pivot != null and is_instance_valid(settlement_layout.watermill_wheel_pivot):
			settlement_layout.watermill_wheel_pivot.rotation.z = -time_sec * 0.85


func update_ambient_motion(time_sec: float) -> void:
	if forge_light != null and is_instance_valid(forge_light):
		forge_light.light_energy = 2.15 + sin(time_sec * 12.5) * 0.42 + cos(time_sec * 7.3) * 0.18
	if moored_boat != null and is_instance_valid(moored_boat):
		moored_boat.position.y = -0.42 + sin(time_sec * 1.45) * 0.025
		moored_boat.rotation.z = sin(time_sec * 1.15) * 0.032
		moored_boat.rotation.x = cos(time_sec * 0.92) * 0.016
	if settlement_layout != null:
		if settlement_layout.moored_boat_north != null and is_instance_valid(settlement_layout.moored_boat_north):
			var bn: Node3D = settlement_layout.moored_boat_north
			bn.position.y = -0.39 + cos(time_sec * 1.32) * 0.020
			bn.rotation.z = cos(time_sec * 1.05) * 0.022
		if settlement_layout.moored_boat_south != null and is_instance_valid(settlement_layout.moored_boat_south):
			var bs: Node3D = settlement_layout.moored_boat_south
			bs.position.y = -0.39 + sin(time_sec * 1.18 + 1.1) * 0.020
			bs.rotation.z = sin(time_sec * 0.96 + 0.7) * 0.022


func update_water_swimmer(pos: Vector3, vel: Vector3, in_water: bool, splash_pulse: float = 0.0) -> void:
	if water_shader_mat == null:
		return
	water_shader_mat.set_shader_parameter("swimmer_pos", pos)
	water_shader_mat.set_shader_parameter("swimmer_vel", Vector2(vel.x, vel.z))
	water_shader_mat.set_shader_parameter("swimmer_in_water", 1.0 if in_water else 0.0)
	water_shader_mat.set_shader_parameter("swimmer_splash_t", clampf(splash_pulse, 0.0, 1.0))


func _setup_lighting_and_sky() -> void:
	golden_env = GoldenHourEnvScript.new()
	golden_env.build(world_root)
	world_env = golden_env.world_env
	sky_mat = golden_env.sky_mat
	sun_light = golden_env.sun_light


func set_time_mood(mood: String) -> void:
	current_mood = mood
	if golden_env != null:
		golden_env.apply_mood(mood)
		current_mood = golden_env.current_mood
	match current_mood:
		"sunset":
			_set_lantern_energy(2.9)
		"night":
			_set_lantern_energy(4.6)
		_:
			_set_lantern_energy(2.20)


func _set_lantern_energy(energy: float) -> void:
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


func _add_static_box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material, cast_sh: bool = false) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _make_terrain_splatmap_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D tex_cobble_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cobble_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_canopy_ao : filter_linear, repeat_disable;
uniform bool use_canopy_ao = false;
uniform vec4 canopy_ao_bounds = vec4(-162.0, -162.0, 0.00308642, 0.00308642);
uniform float canopy_ao_strength = 0.85;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.30 + vnoise(p * 4.47 + 19.3) * 0.15;
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float n_macro = fbm(wp * 0.065);
	float n_edge = (fbm(wp * 0.28) - 0.5) * 2.2;

	// Cobblestones: Marktplein, Kerkstraat, North Village Green cross, NW Steenweg, West Quay towpath, East Bridge road
	float d_sq = sd_round_box(wp - vec2(-1.8, 0.0), vec2(12.2, 11.4), 2.4);
	float d_kerkstraat = sd_round_box(wp - vec2(-2.0, -24.0), vec2(3.1, 14.5), 0.8);
	float d_north_green = sd_round_box(wp - vec2(-2.0, -44.0), vec2(5.2, 4.4), 1.8);
	float d_steenweg_near = sd_segment(wp, vec2(-11.0, -10.0), vec2(-42.0, -46.0)) - 2.3;
	float d_bridge_w = sd_round_box(wp - vec2(9.8, 0.0), vec2(3.6, 2.3), 0.8);
	float d_bridge_e = sd_round_box(wp - vec2(25.5, 0.0), vec2(6.6, 2.2), 0.8);
	float d_canal_quay = sd_round_box(wp - vec2(11.1, 4.0), vec2(1.6, 30.0), 0.5);
	float d_cobble = min(min(min(d_sq, d_kerkstraat), min(d_north_green, d_steenweg_near)), min(min(d_bridge_w, d_bridge_e), d_canal_quay)) + n_edge * 0.70;

	// Village lanes & winding country roads out to Church Hill, West Farmstead, Windmill Ridge, NW Toll-Gate, South Lock & SE Woodlot
	float d_artisan = sd_segment(wp, vec2(-20.5, -15.0), vec2(-20.5, 29.0)) - 2.3;
	float d_south_lane = sd_segment(wp, vec2(-3.0, 11.0), vec2(-3.0, 46.0)) - 2.2;
	float d_footbridge = sd_segment(wp, vec2(-3.0, 23.5), vec2(24.0, 23.5)) - 1.9;

	// Church Hill Pilgrimage Lane (Kerkpad) + Parsonage/Tithe branches + graveyard walkway
	float d_kerkpad1 = sd_segment(wp, vec2(-2.0, -46.0), vec2(-6.0, -68.0)) - 2.1;
	float d_kerkpad2 = sd_segment(wp, vec2(-6.0, -68.0), vec2(-14.0, -88.0)) - 2.0;
	float d_kerkpad3 = sd_segment(wp, vec2(-14.0, -88.0), vec2(-16.0, -98.0)) - 2.1;
	float d_parson_rd = sd_segment(wp, vec2(-14.0, -88.0), vec2(-40.0, -90.0)) - 1.7;
	float d_tithe_rd = sd_segment(wp, vec2(-10.0, -80.0), vec2(1.0, -84.0)) - 1.7;
	float d_gy_path = sd_segment(wp, vec2(-16.0, -97.0), vec2(-16.0, -113.0)) - 1.4;
	float d_church_net = min(min(min(d_kerkpad1, d_kerkpad2), min(d_kerkpad3, d_parson_rd)), min(d_tithe_rd, d_gy_path));

	// West Valley Farmstead road & yard apron
	float d_farm1 = sd_segment(wp, vec2(-20.5, 8.0), vec2(-48.0, 10.0)) - 2.1;
	float d_farm2 = sd_segment(wp, vec2(-48.0, 10.0), vec2(-74.0, 18.0)) - 2.1;
	float d_farm3 = sd_segment(wp, vec2(-74.0, 18.0), vec2(-96.0, 24.0)) - 2.2;
	float d_farm_yard = sd_round_box(wp - vec2(-98.0, 24.0), vec2(12.0, 7.5), 2.5);
	float d_farm_net = min(min(d_farm1, d_farm2), min(d_farm3, d_farm_yard));

	// Windmill Ridge cart track
	float d_mill1 = sd_segment(wp, vec2(29.0, 0.0), vec2(54.0, -4.0)) - 2.1;
	float d_mill2 = sd_segment(wp, vec2(54.0, -4.0), vec2(78.0, -12.0)) - 2.0;
	float d_mill3 = sd_segment(wp, vec2(78.0, -12.0), vec2(106.0, -23.0)) - 2.1;
	float d_mill_net = min(min(d_mill1, d_mill2), d_mill3);

	// NW Steenweg outer trade road
	float d_nw1 = sd_segment(wp, vec2(-42.0, -46.0), vec2(-82.0, -88.0)) - 2.3;
	float d_nw2 = sd_segment(wp, vec2(-82.0, -88.0), vec2(-124.0, -126.0)) - 2.2;
	float d_nw_net = min(d_nw1, d_nw2);

	// South Canal towpaths & Lock approach + SE Woodcutter's track
	float d_tow_w = sd_segment(wp, vec2(11.0, 32.0), vec2(11.0, 112.0)) - 1.7;
	float d_tow_e1 = sd_segment(wp, vec2(24.5, 33.0), vec2(25.5, 92.0)) - 1.8;
	float d_tow_e2 = sd_segment(wp, vec2(25.5, 92.0), vec2(25.5, 110.0)) - 1.7;
	float d_wood1 = sd_segment(wp, vec2(25.0, 36.0), vec2(54.0, 56.0)) - 1.8;
	float d_wood2 = sd_segment(wp, vec2(54.0, 56.0), vec2(82.0, 76.0)) - 1.8;
	float d_south_net = min(min(min(d_tow_w, d_tow_e1), d_tow_e2), min(d_wood1, d_wood2));

	float d_core_lanes = min(min(d_artisan, d_south_lane), d_footbridge);
	float d_dirt_roads = min(min(d_core_lanes, d_church_net), min(min(d_farm_net, d_mill_net), min(d_nw_net, d_south_net))) + n_edge * 0.85;

	float cobble_w = 1.0 - smoothstep(-0.70, 0.85, d_cobble);
	float dirt_road_w = (1.0 - smoothstep(-0.65, 1.15, d_dirt_roads)) * (1.0 - cobble_w * 0.88);
	float dirt_shoulder = (1.0 - smoothstep(-0.35, 2.8, d_cobble)) * (1.0 - cobble_w * 0.86);
	float dirt_w = clamp(max(dirt_road_w, dirt_shoulder), 0.0, 1.0);

	float c_final = clamp(cobble_w * (1.0 - dirt_w * 0.45), 0.0, 1.0);
	float d_final = clamp(dirt_w, 0.0, 1.0);
	float g_final = clamp(1.0 - c_final - d_final, 0.0, 1.0);
	float w_sum = max(c_final + d_final + g_final, 0.001);
	c_final /= w_sum;
	d_final /= w_sum;
	g_final /= w_sum;

	vec2 uv_c = wp * 0.21;
	vec2 uv_d = wp * 0.25;
	vec2 uv_g = wp * 0.20;

	vec3 c_alb = texture(tex_cobble_alb, uv_c).rgb;
	vec3 d_alb = texture(tex_dirt_alb, uv_d).rgb;
	vec3 g_alb = texture(tex_grass_alb, uv_g).rgb;

	vec3 c_nrm = texture(tex_cobble_nrm, uv_c).rgb;
	vec3 d_nrm = texture(tex_dirt_nrm, uv_d).rgb;
	vec3 g_nrm = texture(tex_grass_nrm, uv_g).rgb;

	// Multi-toned Flanders sandstone, muted terracotta & cool slate-grey pavers with soft mortar
	float cobble_luma = dot(c_alb, vec3(0.299, 0.587, 0.114));
	float cobble_cavity = smoothstep(0.15, 0.48, cobble_luma);
	float cobble_warmth = fbm(wp * 0.36 + 3.7);
	float stone_var = hash21(floor(wp * 1.85));
	vec3 stone_base = mix(vec3(cobble_luma), c_alb, 0.45);
	vec3 warm_tint = mix(vec3(1.26, 1.15, 1.04), vec3(1.64, 1.44, 1.20), cobble_warmth);
	// Mix subtle cool slate-grey stones alongside warm sandstone & terracotta pavers (matches reference!)
	warm_tint *= mix(vec3(0.86, 0.88, 0.94), vec3(1.14, 0.98, 0.86), stone_var);
	c_alb = stone_base * warm_tint;
	c_alb *= mix(0.66, 1.14, cobble_cavity);

	vec3 alb = c_alb * c_final + d_alb * d_final + g_alb * g_final;
	alb *= (0.93 + n_macro * 0.14);

	// Harvest gold grain fields & tilled loam patches around West Farmstead & Windmill Ridge (zero extra geometry!)
	float d_crop1 = sd_round_box(wp - vec2(-118.0, -4.0), vec2(15.0, 11.0), 2.2);
	float d_crop2 = sd_round_box(wp - vec2(-76.0, 48.0), vec2(16.0, 10.0), 2.2);
	float d_crop3 = sd_round_box(wp - vec2(-114.0, 52.0), vec2(14.0, 10.0), 2.0);
	float d_crop4 = sd_round_box(wp - vec2(92.0, -52.0), vec2(16.0, 11.0), 2.2);
	float d_crop5 = sd_round_box(wp - vec2(104.0, 12.0), vec2(15.0, 11.0), 2.2);
	float gold_mask = (1.0 - smoothstep(-1.0, 1.4, min(min(d_crop1, d_crop2), min(d_crop4, d_crop5)))) * g_final;
	float loam_mask = (1.0 - smoothstep(-1.0, 1.4, d_crop3)) * g_final;
	float furrow = 0.5 + 0.5 * sin(wp.x * 2.1 + wp.y * 0.4);
	vec3 wheat_col = mix(vec3(0.58, 0.49, 0.22), vec3(0.74, 0.62, 0.28), furrow * 0.75 + n_macro * 0.25);
	vec3 loam_col = mix(vec3(0.28, 0.21, 0.14), vec3(0.38, 0.29, 0.19), furrow);
	alb = mix(alb, wheat_col, gold_mask * 0.88);
	alb = mix(alb, loam_col, loam_mask * 0.86);

	// Ground-contact damp moss darkening right alongside canal quay edges
	float quay_dist = min(abs(wp.x - 12.4), abs(wp.x - 19.6));
	float quay_damp = 1.0 - smoothstep(0.0, 1.5, quay_dist);
	alb = mix(alb, alb * vec3(0.72, 0.78, 0.66), quay_damp * 0.45);

	// Seamless Distant Meadow, Clover & Wildflower-Drift Horizon Continuity:
	// Uses the exact same botanical patch coordinates as grass_particles_placement.gdshader so
	// distant hills carry sunlit pasture luminance & soft wildflower drift pools with ZERO circular edge!
	float cam_dist = distance(INV_VIEW_MATRIX[3].xyz, v_world_pos);
	float meadow_mask = g_final * (1.0 - gold_mask) * (1.0 - loam_mask) * (1.0 - quay_damp * 0.7);
	float dist_meadow_t = smoothstep(18.0, 62.0, cam_dist) * meadow_mask;
	if (dist_meadow_t > 0.001) {
		float clov_n = vnoise(wp * 0.088 + vec2(4.2, 11.7));
		float flw_n = vnoise(wp * 0.078 + vec2(19.4, -7.3));
		float sp_n = vnoise(wp * 0.052 + vec2(-12.1, 8.6));
		float grain = vnoise(wp * 2.65);
		float aerial_soften = 1.0 - smoothstep(95.0, 185.0, cam_dist) * 0.45;
		// Lift sunlit pasture tone slightly to harmonize with average grass blade tip luminance
		vec3 sunlit_grass = alb * vec3(1.12, 1.15, 0.96);
		// Rich emerald clover bed mottling
		float clov_w = smoothstep(0.46, 0.74, clov_n) * 0.26;
		sunlit_grass = mix(sunlit_grass, alb * vec3(0.84, 1.22, 0.76), clov_w);
		// Subtle painterly wildflower drift pools (daisy cream, buttercup gold, cornflower blue, poppy red)
		float flw_w = smoothstep(0.52, 0.80, flw_n) * smoothstep(0.35, 0.88, grain) * 0.16 * aerial_soften;
		vec3 f_col = vec3(0.95, 0.93, 0.82);
		if (sp_n >= 0.34 && sp_n < 0.64) {
			f_col = vec3(0.94, 0.78, 0.20);
		} else if (sp_n >= 0.64 && sp_n < 0.83) {
			f_col = vec3(0.54, 0.62, 0.90);
		} else if (sp_n >= 0.83) {
			f_col = vec3(0.84, 0.24, 0.16);
		}
		sunlit_grass = mix(sunlit_grass, f_col, flw_w);
		alb = mix(alb, sunlit_grass, dist_meadow_t);
	}

	// Macro canopy AO keeps forested slopes grounded from high-altitude flight past shadow cutoff
	if (use_canopy_ao) {
		vec2 ao_uv = clamp((wp - canopy_ao_bounds.xy) * canopy_ao_bounds.zw, vec2(0.001), vec2(0.999));
		float canopy_ao = texture(tex_canopy_ao, ao_uv).r;
		alb *= mix(1.0, canopy_ao, canopy_ao_strength * (0.45 + 0.55 * g_final));
	}

	ALBEDO = alb;
	NORMAL_MAP = normalize(c_nrm * c_final + d_nrm * d_final + g_nrm * g_final);
	NORMAL_MAP_DEPTH = mix(0.85, 1.25, c_final);
	// Worn stone tops catch gentle golden-hour grazing glaze (0.48) while mortar stays dead matte (0.92)
	ROUGHNESS = c_final * mix(0.92, 0.48, cobble_cavity) + d_final * 0.94 + g_final * 0.92;
	SPECULAR = mix(0.14, 0.42, c_final * cobble_cavity);
	METALLIC = 0.0;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	var t_ca: Texture2D = loader.load_texture("cobble_stone_albedo.png")
	var t_cn: Texture2D = loader.load_texture("cobble_stone_normal.png")
	var t_da: Texture2D = loader.load_texture("dirt_path_albedo.png")
	var t_dn: Texture2D = loader.load_texture("dirt_path_normal.png")
	var t_ga: Texture2D = loader.load_texture("grass_meadow_albedo.png")
	var t_gn: Texture2D = loader.load_texture("grass_meadow_normal.png")
	if t_ca: smat.set_shader_parameter("tex_cobble_alb", t_ca)
	if t_cn: smat.set_shader_parameter("tex_cobble_nrm", t_cn)
	if t_da: smat.set_shader_parameter("tex_dirt_alb", t_da)
	if t_dn: smat.set_shader_parameter("tex_dirt_nrm", t_dn)
	if t_ga: smat.set_shader_parameter("tex_grass_alb", t_ga)
	if t_gn: smat.set_shader_parameter("tex_grass_nrm", t_gn)
	return smat


func _begin_sculpted_bank_state(bname: String, x0: float, x1: float, z0: float, z1: float, nx: int, nz: int) -> Dictionary:
	var vcount := (nx + 1) * (nz + 1)
	var heights := PackedFloat32Array()
	heights.resize(vcount)
	return {
		"stage": "heights",
		"name": bname,
		"x0": x0, "x1": x1, "z0": z0, "z1": z1,
		"nx": nx, "nz": nz,
		"row": 0,
		"heights": heights,
	}


func _step_sculpted_bank_state(bs: Dictionary, parent: Node3D, mat: Material, budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	var nx: int = int(bs["nx"])
	var nz: int = int(bs["nz"])
	var stride := nx + 1
	var x0: float = float(bs["x0"])
	var x1: float = float(bs["x1"])
	var z0: float = float(bs["z0"])
	var z1: float = float(bs["z1"])
	var step_x := (x1 - x0) / float(nx)
	var step_z := (z1 - z0) / float(nz)
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)
	var stage: String = str(bs["stage"])

	while stage != "done":
		match stage:
			"heights":
				var heights: PackedFloat32Array = bs["heights"]
				var row: int = int(bs["row"])
				while row <= nz:
					var z := lerpf(z0, z1, float(row) / float(nz))
					var base := row * stride
					for ix in range(stride):
						var x := lerpf(x0, x1, float(ix) / float(nx))
						heights[base + ix] = sample_ground_y(x, z)
					row += 1
					if not sync_flush and (row & 7) == 0 and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				bs["row"] = row
				if row > nz:
					bs["stage"] = "commit"
					stage = "commit"
				if not sync_flush:
					return false
			"commit":
				var heights: PackedFloat32Array = bs["heights"]
				var vcount := stride * (nz + 1)
				var verts := PackedVector3Array()
				verts.resize(vcount)
				var normals := PackedVector3Array()
				normals.resize(vcount)
				var tangents := PackedFloat32Array()
				tangents.resize(vcount * 4)
				var uvs := PackedVector2Array()
				uvs.resize(vcount)

				for iz in range(nz + 1):
					var tz := float(iz) / float(nz)
					var z := lerpf(z0, z1, tz)
					var base := iz * stride
					var r_u := maxi(iz - 1, 0)
					var r_d := mini(iz + 1, nz)
					var dz_span := float(r_d - r_u) * step_z
					for ix in range(stride):
						var tx := float(ix) / float(nx)
						var x := lerpf(x0, x1, tx)
						var idx := base + ix
						var y := heights[idx]
						var ix_l := maxi(ix - 1, 0)
						var ix_r := mini(ix + 1, nx)
						var dx_span := float(ix_r - ix_l) * step_x
						var hl := heights[base + ix_l]
						var hr := heights[base + ix_r]
						var hd := heights[r_u * stride + ix]
						var hu := heights[r_d * stride + ix]
						var nrm := Vector3((hl - hr) / dx_span, 1.0, (hd - hu) / dz_span).normalized()
						var t_vec := Vector3(dx_span, hr - hl, 0.0).normalized()
						var b_vec := Vector3(0.0, hu - hd, dz_span)
						var t_sign := -1.0 if nrm.cross(t_vec).dot(b_vec) < 0.0 else 1.0
						verts[idx] = Vector3(x, y, z)
						normals[idx] = nrm
						uvs[idx] = Vector2(tx, tz)
						var t4 := idx * 4
						tangents[t4] = t_vec.x
						tangents[t4 + 1] = t_vec.y
						tangents[t4 + 2] = t_vec.z
						tangents[t4 + 3] = t_sign

				var indices := PackedInt32Array()
				indices.resize(nx * nz * 6)
				var k := 0
				for iz in range(nz):
					var r0 := iz * stride
					var r1 := r0 + stride
					for ix in range(nx):
						var a := r0 + ix
						var b := a + 1
						var c := r1 + ix + 1
						var d := r1 + ix
						indices[k] = a
						indices[k + 1] = b
						indices[k + 2] = c
						indices[k + 3] = a
						indices[k + 4] = c
						indices[k + 5] = d
						k += 6

				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = verts
				arrays[Mesh.ARRAY_NORMAL] = normals
				arrays[Mesh.ARRAY_TANGENT] = tangents
				arrays[Mesh.ARRAY_TEX_UV] = uvs
				arrays[Mesh.ARRAY_INDEX] = indices

				var amesh := ArrayMesh.new()
				amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				var mi := MeshInstance3D.new()
				mi.name = str(bs["name"])
				mi.mesh = amesh
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(mi)
				mi.create_trimesh_collision()
				bs["stage"] = "done"
				bs.erase("heights")
				return true
	return true


func _build_sculpted_bank(parent: Node3D, bname: String, x0: float, x1: float, z0: float, z1: float, nx: int, nz: int, mat: Material) -> void:
	var bs := _begin_sculpted_bank_state(bname, x0, x1, z0, z1, nx, nz)
	_step_sculpted_bank_state(bs, parent, mat, 999.0, true)


func _build_terrain_and_canal() -> void:
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	world_root.add_child(terrain)

	var splat_mat := _make_terrain_splatmap_material()
	terrain_splat_mat = splat_mat
	# Sculpted settlement terrain banks matching sample_ground_y(x, z) 1:1 across 324m x 324m
	_build_sculpted_bank(terrain, "WestTerrainVisual", -162.0, 12.06, -162.0, 162.0, 72, 96, splat_mat)
	_build_sculpted_bank(terrain, "EastTerrainVisual", 19.94, 162.0, -162.0, 162.0, 60, 96, splat_mat)
	_build_canal_and_water_on_terrain(terrain)


func _build_canal_and_water_on_terrain(terrain: Node3D) -> void:
	# Shared world-space horizontal-ashlar Flanders sandstone shader (100% identical to stone_canal_bridge!)
	var mat_stone_quay: Material = loader.get_canal_stone_material()
	var mat_capstone: Material = mat_stone_quay
	var mat_bed: StandardMaterial3D = loader.make_pbr_material("cobble_stone", Vector3(4.0, 32.0, 1.0), 0.92, 0.8)
	mat_bed.albedo_color = Color(0.24, 0.30, 0.28)

	# Canal bed & stone quay walls (deepened to -2.15m top so treading legs hang freely without touching bottom!)
	_add_static_box(terrain, "CanalBed", Vector3(7.6, 0.6, 330.0), Vector3(16.0, -2.45, 0.0), mat_bed)
	_add_static_box(terrain, "CanalWallWest", Vector3(0.58, 2.42, 328.0), Vector3(12.35, -1.19, 0.0), mat_stone_quay, true)
	_add_static_box(terrain, "CanalWallEast", Vector3(0.58, 2.42, 328.0), Vector3(19.65, -1.19, 0.0), mat_stone_quay, true)

	# Coping kerbs with openings at Stone Bridge (Z=0), Timber Footbridge (Z=23.5) & South Lock Bridge (Z=90)
	var kerb_spans := [
		[-162.0, -2.35],
		[2.35, 22.05],
		[24.95, 87.5],
		[92.5, 162.0],
	]
	for side_x in [12.35, 19.65]:
		for sp in kerb_spans:
			var z0: float = sp[0]
			var z1: float = sp[1]
			var len_z := z1 - z0
			var cz := (z0 + z1) * 0.5
			_add_static_box(terrain, "QuayCap", Vector3(0.76, 0.24, len_z), Vector3(side_x, 0.14, cz), mat_capstone, true)

	# Wooden mooring bollards along the quay towpath down to the South Lock (with real collision!)
	var mat_oak: StandardMaterial3D = loader.make_pbr_material("oak_timber", Vector3(1.5, 1.5, 1.0), 0.78, 0.95)
	for bz in [-26.0, -14.0, -7.2, 6.4, 13.5, 29.0, 42.0, 58.0, 74.0, 84.5, 96.0, 108.0]:
		for bx in [11.82, 20.18]:
			var sb_post := StaticBody3D.new()
			sb_post.name = "MooringBollard"
			sb_post.position = Vector3(bx, 0.36, bz)
			var post := MeshInstance3D.new()
			var pcyl := CylinderMesh.new()
			pcyl.top_radius = 0.12
			pcyl.bottom_radius = 0.14
			pcyl.height = 0.72
			pcyl.radial_segments = 10
			post.mesh = pcyl
			post.material_override = mat_oak
			sb_post.add_child(post)
			var cs_post := CollisionShape3D.new()
			var sh_post := CylinderShape3D.new()
			sh_post.radius = 0.14
			sh_post.height = 0.72
			cs_post.shape = sh_post
			sb_post.add_child(cs_post)
			terrain.add_child(sb_post)

	# Stylized painterly Flanders canal water (anisotropic 6:1 canal-flow painterly brushstrokes,
	# smooth elongated golden wave-crest ribbons, interactive swimmer ripples/V-wake,
	# deep vault-occluded bridge shadows & dark grounded stone waterlines!)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, ambient_light_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

uniform vec3 shallow_col : source_color = vec3(0.048, 0.120, 0.102);
uniform vec3 mid_col : source_color = vec3(0.022, 0.076, 0.082);
uniform vec3 deep_col : source_color = vec3(0.010, 0.042, 0.056);
uniform vec3 facet_hi_col : source_color = vec3(0.088, 0.158, 0.146);
uniform vec3 sky_warm_col : source_color = vec3(0.32, 0.26, 0.19);
uniform vec3 foam_col : source_color = vec3(0.62, 0.58, 0.48);
uniform vec3 gold_glint_col : source_color = vec3(0.96, 0.62, 0.18);

// Live interactive swimmer coupling (concentric ripples, plunge ring & trailing V-wake)
uniform vec3 swimmer_pos = vec3(0.0, -99.0, 0.0);
uniform vec2 swimmer_vel = vec2(0.0, 0.0);
uniform float swimmer_in_water = 0.0;
uniform float swimmer_splash_t = 0.0;

varying vec3 v_wp;
varying float v_crest_ribbon;
varying float v_foam;
varying float v_vault_ao;
varying float v_wake_foam;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float snoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

// Strongly flow-aligned (6:1 anisotropic along canal Z, +/-11 deg non-axis-aligned) painterly strokes
float painterly_wave(vec2 p, float t) {
	vec2 r1 = mat2(vec2(0.98, -0.19), vec2(0.19, 0.98)) * p;
	vec2 r2 = mat2(vec2(0.98, 0.21), vec2(-0.21, 0.98)) * p;
	float w1 = snoise(r1 * vec2(2.40, 0.40) + vec2(t * 0.05, -t * 0.28));
	float w2 = snoise(r2 * vec2(3.80, 0.66) + vec2(-t * 0.07, -t * 0.22) + 17.3);
	float w3 = snoise(r1 * vec2(6.20, 1.10) + vec2(t * 0.10, -t * 0.34) + 41.9);
	return w1 * 0.48 + w2 * 0.34 + w3 * 0.18;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * 0.58;
	vec2 p = v_wp.xz;

	// 1. Godot 4.3 Forward+ Reverse-Z scene depth reconstruction (quay walls, bridge piers & rowboat!)
	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= max(view_pos.w, 0.0001);
	float ray_depth = max(VERTEX.z - view_pos.z, 0.0);

	vec4 world_behind = INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0);
	float vert_depth = max(v_wp.y - world_behind.y, 0.0);
	float edge_d = min(UV.x, 1.0 - UV.x);
	float wall_m = edge_d * 6.72;
	float obstacle_depth = min(ray_depth * 0.62, vert_depth * 1.10);
	float water_depth = min(obstacle_depth, wall_m * 0.96);

	// 2. Anisotropic canal-flow painterly ripple height & calm surface normal
	float eps = 0.11;
	float h0 = painterly_wave(p, t);
	float hx = painterly_wave(p + vec2(eps, 0.0), t);
	float hz = painterly_wave(p + vec2(0.0, eps), t);

	float nx = (h0 - hx) * 0.48;
	float nz = (h0 - hz) * 0.30;

	// 2b. Interactive swimmer concentric ripples, plunge splash ring & trailing Kelvin V-wake
	v_wake_foam = 0.0;
	if (swimmer_in_water > 0.01) {
		vec2 d_sw = p - swimmer_pos.xz;
		float r_sw = length(d_sw);
		if (r_sw < 5.2) {
			vec2 r_dir = d_sw / max(r_sw, 0.001);
			float sw_spd = length(swimmer_vel);
			float ring_env = exp(-r_sw * 0.95) * smoothstep(0.10, 0.32, r_sw);
			float ring_wave = sin(r_sw * 9.0 - TIME * 5.8) * ring_env * swimmer_in_water;
			float ripple_amp = mix(0.28, 0.56, clamp(sw_spd / 4.2, 0.0, 1.0));
			nx += r_dir.x * ring_wave * ripple_amp;
			nz += r_dir.y * ring_wave * ripple_amp;

			// Soft stylized collar foam hugging the swimmer's torso & shoulders
			float collar = smoothstep(0.72, 0.24, r_sw) * (0.45 + 0.55 * sin(r_sw * 11.0 - TIME * 4.8) * 0.5 + 0.25);
			v_wake_foam = max(v_wake_foam, collar * 0.52 * swimmer_in_water);

			// Expanding plunge-in splash ring when diving/jumping into the canal
			if (swimmer_splash_t > 0.01) {
				float splash_age = 1.0 - swimmer_splash_t;
				float splash_rad = 0.28 + splash_age * 2.85;
				float ring_band = exp(-pow((r_sw - splash_rad) / 0.24, 2.0)) * swimmer_splash_t;
				nx += r_dir.x * ring_band * 0.85;
				nz += r_dir.y * ring_band * 0.85;
				v_wake_foam = max(v_wake_foam, ring_band * 0.88);
			}

			// Trailing V-wake foam ribbons behind moving swimmer
			if (sw_spd > 0.45) {
				vec2 fwd = swimmer_vel / sw_spd;
				vec2 side = vec2(-fwd.y, fwd.x);
				float back_d = dot(d_sw, -fwd);
				float side_d = abs(dot(d_sw, side));
				if (back_d > 0.12 && back_d < 4.5) {
					float wake_arm = abs(side_d - (0.24 + back_d * 0.34));
					float arm_mask = smoothstep(0.30, 0.04, wake_arm);
					float trail_fade = smoothstep(4.4, 0.45, back_d) * smoothstep(0.12, 0.55, back_d);
					float wake_rip = 0.55 + 0.45 * sin(back_d * 7.5 - TIME * 7.0);
					float wake_v = arm_mask * trail_fade * clamp(sw_spd / 3.8, 0.0, 1.0) * wake_rip * swimmer_in_water;
					v_wake_foam = max(v_wake_foam, wake_v * 0.72);
					nx += side.x * sign(dot(d_sw, side)) * wake_v * 0.42;
					nz += side.y * sign(dot(d_sw, side)) * wake_v * 0.42;
				}
			}
		}
	}

	vec3 view_n = normalize(NORMAL + TANGENT * nx + BINORMAL * nz);

	// 3. Base depth color (dark, quiet — used for shadowed water emission so bright ripples NEVER glow in shadow!)
	float depth_t = clamp((water_depth + (h0 - 0.5) * 0.24) / 1.45, 0.0, 1.0);
	float band_1 = smoothstep(0.16, 0.28, depth_t);
	float band_2 = smoothstep(0.48, 0.64, depth_t);
	vec3 depth_col = mix(shallow_col, mid_col, band_1);
	depth_col = mix(depth_col, deep_col, band_2);

	// Grounded dark wet-stone ambient-occlusion rim right along stone quay walls & bridge piers
	float wall_ao = mix(0.38, 1.0, smoothstep(0.0, 0.32, water_depth));
	// Natural sky-dome occlusion beneath the enclosed Stone Canal Bridge vault (Z=0, half-width ~2.12m)
	// and Timber Footbridge (Z=23.5, half-width ~1.2m) so bridge vaults anchor deeply into the canal!
	float stone_bridge_ao = mix(0.38, 1.0, smoothstep(1.35, 2.95, abs(p.y)));
	float timber_bridge_ao = mix(0.55, 1.0, smoothstep(0.75, 1.85, abs(p.y - 23.5)));
	v_vault_ao = min(stone_bridge_ao, timber_bridge_ao);

	// Lit painterly water surface: crisp elongated flow-aligned brushstrokes + subtle warm grazing sky tint
	float facet_step_1 = smoothstep(0.50, 0.57, h0) * 0.42;
	float facet_step_2 = smoothstep(0.65, 0.72, h0) * 0.54;
	vec3 lit_col = mix(depth_col, facet_hi_col, clamp(facet_step_1 + facet_step_2, 0.0, 0.76) * mix(0.88, 0.56, band_2));
	lit_col *= wall_ao;

	float fresnel = pow(1.0 - clamp(dot(view_n, normalize(VIEW)), 0.0, 1.0), 4.6);
	lit_col = mix(lit_col, sky_warm_col, fresnel * 0.14 * wall_ao * v_vault_ao);

	// 4. Sparse, organic sunlit lap wisps along masonry edges ONLY
	vec2 fp1 = mat2(vec2(0.96, -0.28), vec2(0.28, 0.96)) * p;
	vec2 fp2 = mat2(vec2(0.95, 0.31), vec2(-0.31, 0.95)) * p;
	float fn1 = snoise(fp1 * vec2(2.6, 0.70) + vec2(0.0, -t * 0.42));
	float fn2 = snoise(fp2 * vec2(4.6, 1.05) + vec2(t * 0.16, -t * 0.46) + 9.4);
	float wisp_noise = fn1 * 0.58 + fn2 * 0.42;
	float near_shore = 1.0 - smoothstep(0.01, 0.14, water_depth);
	v_foam = near_shore * smoothstep(0.64, 0.78, wisp_noise);

	// 5. Soft open painterly wave-crest golden highlight ribbons (anisotropic wave PEAKS, zero closed contour loops & zero confetti!)
	vec2 rp1 = mat2(vec2(0.97, -0.24), vec2(0.24, 0.97)) * p;
	vec2 rp2 = mat2(vec2(0.97, 0.22), vec2(-0.22, 0.97)) * p;
	float crest_a = snoise(rp1 * vec2(2.65, 0.52) + vec2(t * 0.05, -t * 0.28) + 3.1);
	float crest_b = snoise(rp2 * vec2(3.40, 0.68) + vec2(-t * 0.06, -t * 0.22) + 19.7);
	float swell_mask = snoise(p * vec2(0.75, 0.22) + vec2(0.0, -t * 0.14) + 7.4);
	// Highlight only the smooth elongated local maxima (open tapered strokes, never closed topographic rings!)
	float ribbon_primary = smoothstep(0.68, 0.88, crest_a) * smoothstep(0.38, 0.72, swell_mask);
	float ribbon_secondary = smoothstep(0.72, 0.90, crest_b) * smoothstep(0.46, 0.78, 1.0 - swell_mask);
	float center_mask = smoothstep(0.08, 0.58, water_depth);
	float cam_dist = length(CAMERA_POSITION_WORLD - v_wp);
	float dist_soften = mix(1.0, 0.58, smoothstep(14.0, 62.0, cam_dist));
	v_crest_ribbon = clamp((ribbon_primary * 0.78 + ribbon_secondary * 0.45) * wall_ao * center_mask * dist_soften, 0.0, 1.0);

	// Shadow base uses dark depth_col * wall_ao * vault_ao plus subtle cool-tinted swimmer wake rings so swim ripples read clearly in shadow too!
	vec3 wake_shadow_tint = vec3(0.22, 0.34, 0.32) * v_wake_foam * 0.42;
	EMISSION = depth_col * wall_ao * v_vault_ao * vec3(0.11, 0.16, 0.21) + wake_shadow_tint;
	ALBEDO = lit_col;
	ROUGHNESS = 0.28;
	SPECULAR = 0.18;
	METALLIC = 0.0;
	NORMAL = view_n;
	ALPHA = clamp(mix(0.94, 0.99, smoothstep(0.0, 0.20, water_depth)), 0.0, 1.0);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// Crisp directional shadow contrast matching the sharp grounded shadows on the cobblestones!
	float shadow_att = LIGHT_IS_DIRECTIONAL ? smoothstep(0.20, 0.50, ATTENUATION) : ATTENUATION;
	bool is_key_sun = LIGHT_IS_DIRECTIONAL && length(LIGHT_COLOR) >= 1.35;
	float fill_scale = is_key_sun ? 1.0 : (LIGHT_IS_DIRECTIONAL ? 0.12 : 0.85);

	float total_foam = clamp(v_foam * (is_key_sun ? shadow_att * 0.58 : 0.0) + v_wake_foam * (is_key_sun ? mix(0.28, 0.85, shadow_att) : 0.12), 0.0, 0.92);
	vec3 lit_albedo = mix(ALBEDO, foam_col, total_foam);
	DIFFUSE_LIGHT += lit_albedo * LIGHT_COLOR * ndl * shadow_att * fill_scale * 1.24;

	// Soft elongated golden wave-crest ribbons strictly gated by cast shadows + vault AO!
	if (is_key_sun) {
		vec3 half_vec = normalize(LIGHT + VIEW);
		float ndh = clamp(dot(NORMAL, half_vec), 0.0, 1.0);
		float strict_lit = step(0.50, ATTENUATION) * shadow_att * smoothstep(0.55, 0.90, v_vault_ao);
		float crest_lobe = smoothstep(0.66, 0.94, ndh);
		float ribbon_glow = v_crest_ribbon * crest_lobe * strict_lit;
		SPECULAR_LIGHT += gold_glint_col * min(ribbon_glow * 0.16, 0.16);
	}
}
"""
	water_shader_mat = ShaderMaterial.new()
	water_shader_mat.shader = shader
	water_mesh = MeshInstance3D.new()
	water_mesh.name = "CanalWater"
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.72, 330.0)
	pm.subdivide_width = 16
	pm.subdivide_depth = 140
	water_mesh.mesh = pm
	water_mesh.material_override = water_shader_mat
	# Critical: disable self shadow-casting so flat water receives bridge shadows cleanly with ZERO diagonal shadow-acne stripes!
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_mesh.position = Vector3(16.0, -0.46, 0.0)
	terrain.add_child(water_mesh)


func _sample_flanders_hill_y(x: float, z: float, r_inner: float, r_outer: float) -> float:
	var rad := sqrt(x * x + z * z)
	var u := clampf((rad - r_inner) / maxf(r_outer - r_inner, 0.001), 0.0, 1.0)
	var rt := (-0.58 + sqrt(0.58 * 0.58 + 4.0 * 0.42 * u)) / (2.0 * 0.42)
	var ang := atan2(z, x)
	var canal_dip := 1.0 - exp(-pow((x - 16.0) / 18.0, 2.0)) * 0.78
	var hill := (
		sin(x * 0.014 + 0.7) * cos(z * 0.013 - 0.4) * 14.0
		+ sin(x * 0.032 - z * 0.028) * 5.8
		+ cos(ang * 3.0 + 0.5) * 4.6
	)
	var edge_blend := smoothstep(0.0, 0.30, rt)
	return lerpf(-0.35, (14.5 + hill) * canal_dip, edge_blend)


func _build_distant_flanders_horizon() -> void:
	var horizon := Node3D.new()
	horizon.name = "FlandersHorizon"
	world_root.add_child(horizon)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var segs := 80
	var r_inner := 156.0
	var r_outer := 420.0
	var eps := 1.0

	var pts: Array = []
	for ri in range(rings + 1):
		var rt := float(ri) / float(rings)
		var rad := lerpf(r_inner, r_outer, rt * rt * 0.42 + rt * 0.58)
		var row: Array = []
		for si in range(segs):
			var ang := (float(si) / float(segs)) * TAU
			var x := cos(ang) * rad
			var z := sin(ang) * rad
			var y := _sample_flanders_hill_y(x, z, r_inner, r_outer)
			var hl := _sample_flanders_hill_y(x - eps, z, r_inner, r_outer)
			var hr := _sample_flanders_hill_y(x + eps, z, r_inner, r_outer)
			var hd := _sample_flanders_hill_y(x, z - eps, r_inner, r_outer)
			var hu := _sample_flanders_hill_y(x, z + eps, r_inner, r_outer)
			var nrm := Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()
			var patch := 0.5 + 0.5 * sin(x * 0.025 + z * 0.020)
			var col := Color(0.56, 0.68, 0.44).lerp(Color(0.76, 0.76, 0.50), patch)
			row.append([Vector3(x, y, z), Vector2(x * 0.05, z * 0.05), col, nrm])
		pts.append(row)

	for ri in range(rings):
		for si in range(segs):
			var si_next := (si + 1) % segs
			var a = pts[ri][si]
			var b = pts[ri][si_next]
			var c = pts[ri + 1][si_next]
			var d = pts[ri + 1][si]
			for tri_v in [a, c, b, a, d, c]:
				st.set_normal(tri_v[3])
				st.set_color(tri_v[2])
				st.set_uv(tri_v[1])
				st.add_vertex(tri_v[0])

	st.generate_tangents()
	var hills_mesh := MeshInstance3D.new()
	hills_mesh.name = "RollingFlandersHills"
	hills_mesh.mesh = st.commit()
	var hills_mat: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(1.0, 1.0, 1.0), 0.94, 0.40)
	hills_mat.vertex_color_use_as_albedo = true
	hills_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hills_mesh.material_override = hills_mat
	hills_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.add_child(hills_mesh)

	# Distant procedural Flanders treeline groves (oaks, poplars, birches batched into LOD1 MultiMesh!)
	tree_generator.spawn_horizon_forest(horizon, self, r_inner, r_outer)


func _build_perimeter_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "WorldBounds"
	world_root.add_child(bounds)
	var walls := [
		[Vector3(308.0, 14.0, 1.5), Vector3(0.0, 7.0, -152.0)],
		[Vector3(308.0, 14.0, 1.5), Vector3(0.0, 7.0, 152.0)],
		[Vector3(1.5, 14.0, 308.0), Vector3(-152.0, 7.0, 0.0)],
		[Vector3(1.5, 14.0, 308.0), Vector3(152.0, 7.0, 0.0)],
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
	light.light_energy = 1.25
	light.omni_range = 10.5
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(0.0, 2.90, -0.72)
	post.add_child(light)
	lantern_lights.append(light)


func _add_chimney_smoke(parent: Node3D, local_pos: Vector3) -> void:
	var smoke := CPUParticles3D.new()
	smoke.name = "ChimneySmoke"
	smoke.position = local_pos
	smoke.amount = 14
	smoke.lifetime = 3.8
	smoke.direction = Vector3(0.22, 1.0, -0.14).normalized()
	smoke.spread = 16.0
	smoke.initial_velocity_min = 0.55
	smoke.initial_velocity_max = 1.05
	smoke.gravity = Vector3(0.18, 0.14, -0.08)
	smoke.scale_amount_min = 0.45
	smoke.scale_amount_max = 0.85
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.45))
	scale_curve.add_point(Vector2(0.35, 1.0))
	scale_curve.add_point(Vector2(1.0, 1.85))
	smoke.scale_amount_curve = scale_curve
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	fade.colors = PackedColorArray([
		Color(0.76, 0.75, 0.72, 0.0),
		Color(0.76, 0.75, 0.72, 0.30),
		Color(0.78, 0.77, 0.74, 0.14),
		Color(0.80, 0.79, 0.76, 0.0),
	])
	smoke.color_ramp = fade
	var sm_mesh := SphereMesh.new()
	sm_mesh.radius = 0.34
	sm_mesh.height = 0.62
	sm_mesh.radial_segments = 8
	sm_mesh.rings = 4
	var sm_mat := StandardMaterial3D.new()
	sm_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	sm_mat.vertex_color_use_as_albedo = true
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.roughness = 1.0
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sm_mesh.material = sm_mat
	smoke.mesh = sm_mesh
	parent.add_child(smoke)


func _build_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 7
	for idx in range(count):
		var ang := (float(idx) / float(count)) * TAU + float(idx % 2) * 0.22
		var dir_x := cos(ang)
		var dir_z := sin(ang)
		var perp_x := -dir_z
		var perp_z := dir_x
		var h := 0.22 + float(idx % 3) * 0.065
		var splay := 0.16 + float(idx % 2) * 0.07
		var w := 0.055
		var ox := dir_x * 0.04
		var oz := dir_z * 0.04
		var p0 := Vector3(ox - perp_x * w, 0.0, oz - perp_z * w)
		var p1 := Vector3(ox + perp_x * w, 0.0, oz + perp_z * w)
		var p2 := Vector3(ox + perp_x * w * 0.55 + dir_x * splay * 0.52, h * 0.62, oz + perp_z * w * 0.55 + dir_z * splay * 0.52)
		var p3 := Vector3(ox - perp_x * w * 0.55 + dir_x * splay * 0.52, h * 0.62, oz - perp_z * w * 0.55 + dir_z * splay * 0.52)
		var tip := Vector3(ox + dir_x * splay, h, oz + dir_z * splay)
		var c_base := Color(0.18, 0.26, 0.11)
		var c_mid := Color(0.32, 0.44, 0.17)
		var c_tip := Color(0.54, 0.60, 0.24)
		var n := Vector3(0.0, 1.0, 0.0)
		for tri in [
			[p0, c_base, Vector2(0, 0)], [p1, c_base, Vector2(1, 0)], [p2, c_mid, Vector2(1, 0.55)],
			[p0, c_base, Vector2(0, 0)], [p2, c_mid, Vector2(1, 0.55)], [p3, c_mid, Vector2(0, 0.55)],
			[p3, c_mid, Vector2(0, 0.55)], [p2, c_mid, Vector2(1, 0.55)], [tip, c_tip, Vector2(0.5, 1.0)],
		]:
			st.set_normal(n)
			st.set_color(tri[1])
			st.set_uv(tri[2])
			st.add_vertex(tri[0])
	return st.commit()


func _spawn_physics_props() -> void:
	var raw := [
		# Tavern porch & square (first crate in open flat cobbles for dynamic climb smoke check)
		["crate", -1.4, 5.4, 15.0, 0.02],
		["barrel", -10.2, -4.6, 12.0, 0.02],
		["barrel", -11.3, -4.9, 48.0, 0.02],
		["crate", -5.8, -7.2, 22.0, 0.02],
		["crate", -5.8, -7.2, 35.0, 0.78],
		["keg", -8.4, -5.2, 0.0, 0.02],
		["barrel", -5.0, 5.6, 80.0, 0.02],
		["crate", 2.4, -4.8, -18.0, 0.02],
		["barrel", 6.1, -5.1, 5.0, 0.02],
		["keg", 4.5, 4.8, 0.0, 0.02],
		# Cart cargo & Smithy
		["crate", 7.6, 2.9, 40.0, 0.02],
		["barrel", 7.8, 4.1, 10.0, 0.02],
		["barrel", -7.9, 8.8, 30.0, 0.02],
		["crate", -8.8, 7.8, -25.0, 0.02],
		["keg", -7.2, 10.0, 0.0, 0.02],
		# Well & bridgehead
		["barrel", 1.6, -0.8, 0.0, 0.02],
		["crate", 11.0, 2.1, 8.0, 0.02],
		# Quay Warehouse dock cargo (kept clear of warehouse DoorStep, cart & plinth!)
		["crate", 11.4, 15.2, 12.0, 0.02],
		["crate", 11.4, 15.2, 26.0, 0.78],
		["barrel", 11.4, 25.8, 40.0, 0.02],
		["keg", 11.3, 27.4, 0.0, 0.02],
		# East Hamlet & Windmill track
		["crate", 22.4, -3.2, 24.0, 0.02],
		["barrel", 23.2, -3.6, 60.0, 0.02],
		["keg", 22.6, 3.2, 0.0, 0.02],
		# Church Hill lychgate
		["barrel", -12.5, -96.5, 18.0, 0.02],
		["crate", -19.5, -96.5, -14.0, 0.02],
		# West Valley Farmstead yard
		["barrel", -94.0, 21.5, 35.0, 0.02],
		["crate", -92.8, 22.4, 8.0, 0.02],
		# South Canal Lock wharf
		["barrel", 10.6, 93.5, 22.0, 0.02],
		["crate", 23.2, 93.2, -16.0, 0.02],
		# Windmill Miller's Cottage
		["barrel", 77.5, -13.5, 44.0, 0.02],
		["crate", 78.6, -12.8, 12.0, 0.02],
	]
	_prop_spawns.clear()
	for r in raw:
		var gy := sample_ground_y(float(r[1]), float(r[2]))
		_prop_spawns.append({
			"kind": r[0],
			"pos": Vector3(float(r[1]), gy + float(r[4]), float(r[2])),
			"yaw": float(r[3]),
		})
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
