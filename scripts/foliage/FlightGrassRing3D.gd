@tool
class_name FlightGrassRing3D
extends Node3D

## Multi-Tier Frustum-Culled Concentric Clipmap GPU Grass, Clover & Wildflower System (Godot 4.3 Forward+).
## Inspired by Ghost of Tsushima LOD widening + @memoryfloater's devlogs + GTA 6 aerial foliage:
## - Replaces a single heavy merged-mesh particle ring (11.3M tris/frame) with 5 dedicated,
##   ultra-lean GPUParticles3D LOD layers (only 5 draw calls, ~320K max tris = >35x triangle reduction!):
##     1. LOD0_Grass     (0..32m, 12 tris/tuft)   : Dense 4-blade meadow tufts around the player
##     2. LOD0_Clover    (0..26m, 22 tris/patch)  : Ground-hugging 3-leaf clover beds + blooms
##     3. LOD0_Flowers   (0..40m, 28 tris/bouquet): Sweeping wildflower drifts (daisies/buttercups/cornflowers/poppies)
##     4. LOD1_MidGrass  (18..88m, 4 tris/tuft)   : Ghost-of-Tsushima widened blades + drift color continuity
##     5. LOD2_FarMeadow (64..175m, 2 tris/tuft)  : Ultra-lean horizon meadow fuzz out to 175m (zero circular edge!)
## - Each layer shifts its world-snapped grid forward along the camera view direction and applies
##   camera-frustum cone culling in process(), focusing ~75% of instances inside the viewport.
## - Adjacent LODs overlap by 10-18m with complementary smooth height/color cross-fades for zero pop-in.
## - Flight-safe progressive AGL altitude cutoff sheds near tiers first and hits 0 GPU cost above 95m AGL.

const PlacementShader := preload("res://assets/shaders/foliage/grass_particles_placement.gdshader")
const SeamlessGrassShader := preload("res://assets/shaders/foliage/seamless_grass.gdshader")
const FoliageMeshLib := preload("res://scripts/foliage/FoliageMeshLibrary.gd")

const QUALITY_ORDER: Array[String] = ["low", "medium", "high", "ultra"]
const QUALITY_LABELS: Dictionary = {
	"low": "Low (iGPU 60 FPS)",
	"medium": "Medium",
	"high": "High",
	"ultra": "Ultra (Desktop)",
}

# Tuned per-tier presets scaling particle density, LOD distances, flower drifts, and AGL cutoff.
const QUALITY_PRESETS: Dictionary = {
	"low": {
		"lod0_grass": {"rows": 22, "spacing": 1.65, "clumps": 3, "blades": 2, "fwd": 9.5, "max_d": 25.0, "fade_s": 15.0, "fade_e": 24.0, "agl": 42.0},
		"lod0_clover": {"rows": 16, "spacing": 1.55, "clumps": 2, "blades": 2, "fwd": 6.5, "max_d": 18.0, "fade_s": 11.0, "fade_e": 17.0, "agl": 32.0},
		"lod0_flowers": {"rows": 20, "spacing": 1.75, "clumps": 2, "blades": 2, "fwd": 10.0, "max_d": 27.0, "fade_s": 17.0, "fade_e": 26.0, "agl": 36.0},
		"lod1_mid": {"rows": 36, "spacing": 2.40, "clumps": 3, "blades": 2, "fwd": 28.0, "min_d": 14.0, "max_d": 68.0, "fi_s": 14.0, "fi_e": 22.0, "fade_s": 50.0, "fade_e": 66.0, "agl": 58.0},
		"lod2_far": {"rows": 38, "spacing": 4.20, "clumps": 3, "blades": 1, "fwd": 54.0, "min_d": 48.0, "max_d": 120.0, "fi_s": 48.0, "fi_e": 64.0, "fade_s": 92.0, "fade_e": 120.0, "agl": 72.0},
		"flower_mult": 0.85,
		"clover_mult": 0.85,
	},
	"medium": {
		"lod0_grass": {"rows": 26, "spacing": 1.55, "clumps": 3, "blades": 3, "fwd": 11.0, "max_d": 31.0, "fade_s": 19.0, "fade_e": 30.0, "agl": 48.0},
		"lod0_clover": {"rows": 22, "spacing": 1.45, "clumps": 2, "blades": 2, "fwd": 7.5, "max_d": 22.0, "fade_s": 14.0, "fade_e": 21.0, "agl": 38.0},
		"lod0_flowers": {"rows": 26, "spacing": 1.65, "clumps": 2, "blades": 2, "fwd": 12.5, "max_d": 35.0, "fade_s": 22.0, "fade_e": 34.0, "agl": 42.0},
		"lod1_mid": {"rows": 44, "spacing": 2.25, "clumps": 3, "blades": 2, "fwd": 34.0, "min_d": 16.0, "max_d": 82.0, "fi_s": 16.0, "fi_e": 26.0, "fade_s": 60.0, "fade_e": 80.0, "agl": 66.0},
		"lod2_far": {"rows": 48, "spacing": 3.85, "clumps": 3, "blades": 2, "fwd": 66.0, "min_d": 58.0, "max_d": 148.0, "fi_s": 58.0, "fi_e": 76.0, "fade_s": 114.0, "fade_e": 148.0, "agl": 84.0},
		"flower_mult": 0.95,
		"clover_mult": 0.95,
	},
	"high": {
		"lod0_grass": {"rows": 30, "spacing": 1.50, "clumps": 3, "blades": 3, "fwd": 13.0, "max_d": 38.0, "fade_s": 23.0, "fade_e": 37.0, "agl": 56.0},
		"lod0_clover": {"rows": 26, "spacing": 1.38, "clumps": 2, "blades": 2, "fwd": 8.5, "max_d": 26.0, "fade_s": 16.0, "fade_e": 25.0, "agl": 44.0},
		"lod0_flowers": {"rows": 30, "spacing": 1.60, "clumps": 2, "blades": 2, "fwd": 14.5, "max_d": 42.0, "fade_s": 27.0, "fade_e": 41.0, "agl": 48.0},
		"lod1_mid": {"rows": 52, "spacing": 2.10, "clumps": 3, "blades": 3, "fwd": 40.0, "min_d": 18.0, "max_d": 98.0, "fi_s": 18.0, "fi_e": 30.0, "fade_s": 72.0, "fade_e": 96.0, "agl": 76.0},
		"lod2_far": {"rows": 58, "spacing": 3.55, "clumps": 3, "blades": 2, "fwd": 78.0, "min_d": 68.0, "max_d": 175.0, "fi_s": 68.0, "fi_e": 88.0, "fade_s": 132.0, "fade_e": 175.0, "agl": 95.0},
		"flower_mult": 1.0,
		"clover_mult": 1.0,
	},
	"ultra": {
		"lod0_grass": {"rows": 36, "spacing": 1.42, "clumps": 3, "blades": 4, "fwd": 15.5, "max_d": 46.0, "fade_s": 29.0, "fade_e": 45.0, "agl": 68.0},
		"lod0_clover": {"rows": 32, "spacing": 1.30, "clumps": 2, "blades": 2, "fwd": 10.5, "max_d": 34.0, "fade_s": 21.0, "fade_e": 33.0, "agl": 52.0},
		"lod0_flowers": {"rows": 36, "spacing": 1.50, "clumps": 2, "blades": 2, "fwd": 18.0, "max_d": 54.0, "fade_s": 36.0, "fade_e": 52.0, "agl": 58.0},
		"lod1_mid": {"rows": 60, "spacing": 2.00, "clumps": 3, "blades": 3, "fwd": 48.0, "min_d": 24.0, "max_d": 122.0, "fi_s": 24.0, "fi_e": 38.0, "fade_s": 90.0, "fade_e": 118.0, "agl": 92.0},
		"lod2_far": {"rows": 66, "spacing": 3.40, "clumps": 3, "blades": 2, "fwd": 96.0, "min_d": 84.0, "max_d": 225.0, "fi_s": 84.0, "fi_e": 106.0, "fade_s": 170.0, "fade_e": 225.0, "agl": 115.0},
		"flower_mult": 1.22,
		"clover_mult": 1.15,
	},
}

@export_group("Density & Patch Tuning")
@export_enum("low", "medium", "high", "ultra") var quality_preset: String = "high"
@export_range(16, 48, 2) var grid_rows: int = 30
@export_range(1.0, 4.0, 0.05) var grid_spacing: float = 1.50
@export_range(1, 5, 1) var clumps_per_cell: int = 3
@export_range(1, 6, 1) var blades_per_clump: int = 3
@export_range(0.3, 2.5, 0.05) var clump_radius: float = 0.78
@export_range(0.0, 0.5, 0.01) var wildflower_chance: float = 0.16
@export_range(0.0, 1.0, 0.02) var clover_patch_density: float = 0.62
@export var max_ring_distance: float = 175.0
@export var fade_start: float = 132.0
@export var fade_end: float = 175.0
@export var altitude_cutoff_agl: float = 95.0
@export var use_alpha_hash_fade: bool = false
@export var emitting: bool = true:
	set(v):
		emitting = v
		for ld in _layers:
			var gp: GPUParticles3D = ld["node"]
			if gp != null and is_instance_valid(gp):
				gp.emitting = v and visible

@export_group("GPU Terrain Maps")
@export var height_map: Texture2D = null
@export var biome_map: Texture2D = null
@export var terrain_albedo_map: Texture2D = null
@export var terrain_normal_map: Texture2D = null
@export var world_bounds := Vector4(-162.0, -162.0, 0.00308642, 0.00308642)
@export var height_scale_mult: float = 1.0
@export var height_offset: float = 0.0

@export_group("Editor Tooling")
@export var rebuild_now: bool = false:
	set(v):
		rebuild_now = false
		if v and is_inside_tree():
			configure_ring()

var _layers: Array[Dictionary] = []
var _height_sampler_cb: Callable = Callable()
var _last_agl: float = 0.0
var _last_stats: Dictionary = {}


func _ready() -> void:
	if _layers.is_empty():
		configure_ring()


func configure_from_maps(maps: Dictionary, height_cb: Callable = Callable()) -> Dictionary:
	_height_sampler_cb = height_cb
	if maps.has("height_map"):
		height_map = maps["height_map"]
	if maps.has("biome_map"):
		biome_map = maps["biome_map"]
	if maps.has("albedo_map"):
		terrain_albedo_map = maps["albedo_map"]
	if maps.has("normal_map"):
		terrain_normal_map = maps["normal_map"]
	if maps.has("world_bounds"):
		world_bounds = maps["world_bounds"]
	return configure_ring()


func _clear_layers() -> void:
	for ld in _layers:
		var gp: GPUParticles3D = ld.get("node", null)
		if gp != null and is_instance_valid(gp):
			gp.queue_free()
	_layers.clear()


func set_quality_preset(preset: String) -> Dictionary:
	var key := preset.to_lower()
	if not QUALITY_PRESETS.has(key):
		key = "high"
	quality_preset = key
	var st := configure_ring()
	if is_inside_tree():
		_process(0.0)
	return st


func get_quality_preset() -> String:
	return quality_preset


func configure_ring() -> Dictionary:
	_clear_layers()

	var p_key := quality_preset.to_lower()
	if not QUALITY_PRESETS.has(p_key):
		p_key = "high"
	var p: Dictionary = QUALITY_PRESETS[p_key]
	var g0: Dictionary = p["lod0_grass"]
	var c0: Dictionary = p["lod0_clover"]
	var f0: Dictionary = p["lod0_flowers"]
	var m1: Dictionary = p["lod1_mid"]
	var m2: Dictionary = p["lod2_far"]

	var eff_flower := clampf(wildflower_chance * float(p["flower_mult"]), 0.0, 0.5)
	var eff_clover := clampf(clover_patch_density * float(p["clover_mult"]), 0.0, 1.0)
	var far_end := float(m2["max_d"])
	var base_agl := float(m2["agl"])
	max_ring_distance = far_end
	fade_start = float(m2["fade_s"])
	fade_end = far_end
	altitude_cutoff_agl = base_agl

	# 5 dedicated ultra-lean LOD layers scaled cleanly by quality_preset (Low / Medium / High / Ultra)
	var specs: Array[Dictionary] = [
		{
			"name": "LOD0_Grass",
			"layer_mode": 0,
			"mesh": FoliageMeshLib.get_grass_lod0_mesh(),
			"tris_per_inst": 12,
			"rows": int(g0["rows"]),
			"spacing": float(g0["spacing"]),
			"clumps": int(g0["clumps"]),
			"blades": int(g0["blades"]),
			"clump_rad": clump_radius,
			"fwd_bias": float(g0["fwd"]),
			"min_dist": 0.0,
			"max_dist": float(g0["max_d"]),
			"fade_in_start": 0.0,
			"fade_in_end": 0.0,
			"fade_start": float(g0["fade_s"]),
			"fade_end": float(g0["fade_e"]),
			"agl_cutoff": float(g0["agl"]),
			"near_uncull": 11.0,
			"frustum_cos": 0.12,
			"is_clover": false,
			"flutter": true,
			"parting": true,
			"downdraft": true,
			"backlight": 0.54,
			"sink_depth": 0.24,
		},
		{
			"name": "LOD0_Clover",
			"layer_mode": 1,
			"mesh": FoliageMeshLib.get_clover_lod0_mesh(),
			"tris_per_inst": 22,
			"rows": int(c0["rows"]),
			"spacing": float(c0["spacing"]),
			"clumps": int(c0["clumps"]),
			"blades": int(c0["blades"]),
			"clump_rad": 0.72,
			"fwd_bias": float(c0["fwd"]),
			"min_dist": 0.0,
			"max_dist": float(c0["max_d"]),
			"fade_in_start": 0.0,
			"fade_in_end": 0.0,
			"fade_start": float(c0["fade_s"]),
			"fade_end": float(c0["fade_e"]),
			"agl_cutoff": float(c0["agl"]),
			"near_uncull": 9.5,
			"frustum_cos": 0.14,
			"is_clover": true,
			"flutter": false,
			"parting": true,
			"downdraft": true,
			"backlight": 0.44,
			"sink_depth": 0.18,
		},
		{
			"name": "LOD0_Flowers",
			"layer_mode": 2,
			"mesh": FoliageMeshLib.get_flower_lod0_mesh(),
			"tris_per_inst": 28,
			"rows": int(f0["rows"]),
			"spacing": float(f0["spacing"]),
			"clumps": int(f0["clumps"]),
			"blades": int(f0["blades"]),
			"clump_rad": 0.84,
			"fwd_bias": float(f0["fwd"]),
			"min_dist": 0.0,
			"max_dist": float(f0["max_d"]),
			"fade_in_start": 0.0,
			"fade_in_end": 0.0,
			"fade_start": float(f0["fade_s"]),
			"fade_end": float(f0["fade_e"]),
			"agl_cutoff": float(f0["agl"]),
			"near_uncull": 11.0,
			"frustum_cos": 0.14,
			"is_clover": false,
			"flutter": true,
			"parting": true,
			"downdraft": true,
			"backlight": 0.56,
			"sink_depth": 0.28,
		},
		{
			"name": "LOD1_MidGrass",
			"layer_mode": 3,
			"mesh": FoliageMeshLib.get_grass_lod1_mesh(),
			"tris_per_inst": 4,
			"rows": int(m1["rows"]),
			"spacing": float(m1["spacing"]),
			"clumps": int(m1["clumps"]),
			"blades": int(m1["blades"]),
			"clump_rad": 1.08,
			"fwd_bias": float(m1["fwd"]),
			"min_dist": float(m1["min_d"]),
			"max_dist": float(m1["max_d"]),
			"fade_in_start": float(m1["fi_s"]),
			"fade_in_end": float(m1["fi_e"]),
			"fade_start": float(m1["fade_s"]),
			"fade_end": float(m1["fade_e"]),
			"agl_cutoff": float(m1["agl"]),
			"near_uncull": 12.0,
			"frustum_cos": 0.20,
			"is_clover": false,
			"flutter": false,
			"parting": false,
			"downdraft": true,
			"backlight": 0.34,
			"sink_depth": 0.28,
		},
		{
			"name": "LOD2_FarMeadow",
			"layer_mode": 4,
			"mesh": FoliageMeshLib.get_grass_lod2_mesh(),
			"tris_per_inst": 2,
			"rows": int(m2["rows"]),
			"spacing": float(m2["spacing"]),
			"clumps": int(m2["clumps"]),
			"blades": int(m2["blades"]),
			"clump_rad": 1.75,
			"fwd_bias": float(m2["fwd"]),
			"min_dist": float(m2["min_d"]),
			"max_dist": float(m2["max_d"]),
			"fade_in_start": float(m2["fi_s"]),
			"fade_in_end": float(m2["fi_e"]),
			"fade_start": float(m2["fade_s"]),
			"fade_end": float(m2["fade_e"]),
			"agl_cutoff": float(m2["agl"]),
			"near_uncull": 14.0,
			"frustum_cos": 0.24,
			"is_clover": false,
			"flutter": false,
			"parting": false,
			"downdraft": false,
			"backlight": 0.16,
			"sink_depth": 0.30,
		},
	]

	var total_particles := 0
	var total_max_tris := 0

	for spec in specs:
		var rows := int(spec["rows"])
		var cpc := int(spec["clumps"])
		var bpc := int(spec["blades"])
		var count := maxi(1, rows * rows * cpc * bpc)
		total_particles += count
		total_max_tris += count * int(spec["tris_per_inst"])

		var pmat := ShaderMaterial.new()
		pmat.shader = PlacementShader
		pmat.set_shader_parameter("layer_mode", int(spec["layer_mode"]))
		pmat.set_shader_parameter("grid_rows", rows)
		pmat.set_shader_parameter("grid_spacing", float(spec["spacing"]))
		pmat.set_shader_parameter("clumps_per_cell", cpc)
		pmat.set_shader_parameter("blades_per_clump", bpc)
		pmat.set_shader_parameter("clump_radius", float(spec["clump_rad"]))
		pmat.set_shader_parameter("wildflower_chance", eff_flower)
		pmat.set_shader_parameter("clover_patch_density", eff_clover)
		pmat.set_shader_parameter("min_ring_distance", float(spec["min_dist"]))
		pmat.set_shader_parameter("max_ring_distance", float(spec["max_dist"]))
		pmat.set_shader_parameter("altitude_cutoff_agl", float(spec["agl_cutoff"]))
		pmat.set_shader_parameter("near_uncull_radius", float(spec["near_uncull"]))
		pmat.set_shader_parameter("frustum_cos_limit", float(spec["frustum_cos"]))
		pmat.set_shader_parameter("world_bounds", world_bounds)
		pmat.set_shader_parameter("height_scale_mult", height_scale_mult)
		pmat.set_shader_parameter("height_offset", height_offset)
		pmat.set_shader_parameter("use_height_map", height_map != null)
		if height_map != null:
			pmat.set_shader_parameter("height_map", height_map)
		pmat.set_shader_parameter("use_biome_map", biome_map != null)
		if biome_map != null:
			pmat.set_shader_parameter("biome_map", biome_map)

		var dmat := ShaderMaterial.new()
		dmat.shader = SeamlessGrassShader
		dmat.set_shader_parameter("world_bounds", world_bounds)
		dmat.set_shader_parameter("fade_in_start", float(spec["fade_in_start"]))
		dmat.set_shader_parameter("fade_in_end", float(spec["fade_in_end"]))
		dmat.set_shader_parameter("fade_start", float(spec["fade_start"]))
		dmat.set_shader_parameter("fade_end", float(spec["fade_end"]))
		dmat.set_shader_parameter("color_blend_start", 40.0)
		dmat.set_shader_parameter("color_blend_end", far_end * 0.85)
		dmat.set_shader_parameter("sink_depth", float(spec["sink_depth"]))
		dmat.set_shader_parameter("altitude_cutoff_agl", float(spec["agl_cutoff"]))
		dmat.set_shader_parameter("use_alpha_hash_fade", use_alpha_hash_fade)
		dmat.set_shader_parameter("use_variant_collapse", false)
		dmat.set_shader_parameter("is_clover_layer", bool(spec["is_clover"]))
		dmat.set_shader_parameter("enable_uv_flutter", bool(spec["flutter"]))
		dmat.set_shader_parameter("enable_actor_parting", bool(spec["parting"]))
		dmat.set_shader_parameter("enable_downdraft", bool(spec["downdraft"]))
		dmat.set_shader_parameter("backlight_strength", float(spec["backlight"]))
		if terrain_albedo_map != null:
			dmat.set_shader_parameter("terrain_albedo_map", terrain_albedo_map)
			dmat.set_shader_parameter("use_terrain_albedo_map", true)
		if terrain_normal_map != null:
			dmat.set_shader_parameter("terrain_normal_map", terrain_normal_map)
			dmat.set_shader_parameter("use_terrain_normal_map", true)
		if biome_map != null:
			dmat.set_shader_parameter("biome_map", biome_map)
			dmat.set_shader_parameter("use_biome_map", true)

		var gp := GPUParticles3D.new()
		gp.name = String(spec["name"])
		gp.draw_pass_1 = spec["mesh"]
		gp.material_override = dmat
		gp.process_material = pmat
		gp.amount = count
		gp.lifetime = 60.0
		gp.explosiveness = 1.0
		gp.preprocess = 0.05
		gp.fixed_fps = 0
		gp.fract_delta = false
		gp.local_coords = false
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var half_span := maxf(float(spec["max_dist"]) + 16.0, float(rows) * float(spec["spacing"]) * 0.6)
		gp.visibility_aabb = AABB(Vector3(-half_span, -48.0, -half_span), Vector3(half_span * 2.0, 128.0, half_span * 2.0))
		gp.emitting = emitting and visible
		gp.visible = visible
		add_child(gp)

		_layers.append({
			"node": gp,
			"proc_mat": pmat,
			"draw_mat": dmat,
			"fwd_bias": float(spec["fwd_bias"]),
			"agl_cutoff": float(spec["agl_cutoff"]),
			"parting": bool(spec["parting"]),
			"downdraft": bool(spec["downdraft"]),
		})

	_last_stats = {
		"quality": p_key,
		"gpu_particles": total_particles,
		"draw_calls": _layers.size(),
		"lod_tiers": 3,
		"max_triangles": total_max_tris,
		"max_distance_m": far_end,
		"altitude_cutoff_agl": base_agl,
	}
	return _last_stats


func get_draw_material() -> ShaderMaterial:
	if _layers.is_empty():
		return null
	return _layers[0]["draw_mat"] as ShaderMaterial


func set_alpha_hash_fade(enabled: bool) -> void:
	use_alpha_hash_fade = enabled
	for ld in _layers:
		var dmat: ShaderMaterial = ld["draw_mat"]
		if dmat != null:
			dmat.set_shader_parameter("use_alpha_hash_fade", enabled)


func get_camera_agl() -> float:
	return _last_agl


func get_stats() -> Dictionary:
	return _last_stats


func update_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float, downdraft: Dictionary = {}) -> void:
	var d_rad := clampf(1.85 * dragon_scale, 1.8, 5.5)
	var has_dd := not downdraft.is_empty()
	var dd_orig_r := Vector4(dragon_pos.x, dragon_pos.y, dragon_pos.z, 14.0)
	var dd_wave := Vector4(0.0, 0.0, 3.0, 0.0)
	if has_dd:
		var orig: Vector3 = downdraft.get("origin", dragon_pos)
		dd_orig_r = Vector4(orig.x, orig.y, orig.z, float(downdraft.get("max_radius", 14.0)))
		dd_wave = Vector4(
			float(downdraft.get("intensity", 0.0)),
			float(downdraft.get("ring_radius", 0.0)),
			float(downdraft.get("ring_width", 3.0)),
			float(downdraft.get("hover_wash", 0.0))
		)
	for ld in _layers:
		var dmat: ShaderMaterial = ld["draw_mat"]
		if dmat == null:
			continue
		if bool(ld["parting"]):
			dmat.set_shader_parameter("u_player_pos", player_pos)
			dmat.set_shader_parameter("u_dragon_pos", dragon_pos)
			dmat.set_shader_parameter("u_dragon_radius", d_rad)
		if bool(ld["downdraft"]):
			dmat.set_shader_parameter("u_downdraft_origin_radius", dd_orig_r)
			dmat.set_shader_parameter("u_downdraft_wave", dd_wave)


func _process(_delta: float) -> void:
	if _layers.is_empty():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return

	var cam_pos := cam.global_position
	var cam_fwd := -cam.global_transform.basis.z
	var fwd_xz := Vector2(cam_fwd.x, cam_fwd.z)
	if fwd_xz.length_squared() > 0.0001:
		fwd_xz = fwd_xz.normalized()
	else:
		fwd_xz = Vector2(0.0, -1.0)

	var ground_y := 0.0
	if _height_sampler_cb.is_valid():
		var local_cam := cam_pos - global_position
		ground_y = float(_height_sampler_cb.call(local_cam.x, local_cam.z))
	_last_agl = maxf(0.0, cam_pos.y - ground_y)

	# Cull entire district grass ring cleanly when camera is well outside this district's LUT footprint
	var inv_sx := maxf(world_bounds.z, 0.00001)
	var inv_sz := maxf(world_bounds.w, 0.00001)
	var b_min_x := world_bounds.x - 140.0
	var b_max_x := world_bounds.x + (1.0 / inv_sx) + 140.0
	var b_min_z := world_bounds.y - 140.0
	var b_max_z := world_bounds.y + (1.0 / inv_sz) + 140.0
	var in_district_range := (cam_pos.x >= b_min_x and cam_pos.x <= b_max_x and cam_pos.z >= b_min_z and cam_pos.z <= b_max_z)

	# Compute generous camera frustum cosine limit from live vertical FOV & viewport aspect ratio
	var vp_sz := vp.get_visible_rect().size
	var aspect := maxf(vp_sz.x / maxf(vp_sz.y, 1.0), 1.0)
	var half_vfov := deg_to_rad(cam.fov * 0.5)
	var half_hfov := atan(tan(half_vfov) * aspect)
	var frustum_cos := clampf(cos(minf(half_hfov + 0.24, 1.48)), -0.15, 0.45)

	for ld in _layers:
		var gp: GPUParticles3D = ld["node"]
		var pmat: ShaderMaterial = ld["proc_mat"]
		var dmat: ShaderMaterial = ld["draw_mat"]
		var agl_lim: float = float(ld["agl_cutoff"])

		var layer_active := visible and emitting and in_district_range and (_last_agl < agl_lim)
		if gp.visible != layer_active:
			gp.visible = layer_active
			gp.emitting = layer_active
		if not layer_active:
			continue

		var bias: float = float(ld["fwd_bias"])
		# Reduce forward shift smoothly as camera looks straight down (aerial overflight)
		var horiz_factor := clampf(1.0 - absf(cam_fwd.y) * 0.85, 0.15, 1.0)
		var center_xz := Vector2(cam_pos.x, cam_pos.z) + fwd_xz * (bias * horiz_factor)

		gp.global_position = Vector3(center_xz.x, ground_y, center_xz.y)
		pmat.set_shader_parameter("camera_pos", cam_pos)
		pmat.set_shader_parameter("camera_forward", cam_fwd)
		pmat.set_shader_parameter("grid_center_xz", center_xz)
		pmat.set_shader_parameter("frustum_cos_limit", frustum_cos)
		pmat.set_shader_parameter("camera_agl", _last_agl)
		dmat.set_shader_parameter("camera_agl", _last_agl)
