@tool
class_name FlightGrassRing3D
extends GPUParticles3D

## Flight-Safe Camera-Following GPU Grass & Wildflower Ring (@tool editor & runtime).
## Designed for high-speed dragon flight and aerial drone cameras with zero CPU streaming stutter:
## - Uses grass_particles_placement.gdshader to snap a 3-clump-per-cell grid around the camera XZ
##   directly on the GPU, sampling height_map & biome_map in O(1) with tiny VRAM overhead.
## - Renders all 4 merged-mesh variants (5-vert blade, 7-vert tall sedge, 3-blade tuft, 3D flower)
##   in a single draw call via INSTANCE_CUSTOM + seamless_grass.gdshader (cast_shadow = OFF).
## - Automatically disables/hides the emitter above altitude_cutoff_agl (~80m AGL) so zero GPU
##   time is wasted rendering sub-pixel grass from high altitude.

const PlacementShader := preload("res://assets/shaders/foliage/grass_particles_placement.gdshader")
const SeamlessGrassShader := preload("res://assets/shaders/foliage/seamless_grass.gdshader")
const FoliageMeshLib := preload("res://scripts/foliage/FoliageMeshLibrary.gd")

@export_group("Grid & Flight Ring")
@export_range(16, 96, 2) var grid_rows: int = 64
@export_range(1.0, 8.0, 0.05) var grid_spacing: float = 1.55
@export_range(1, 6, 1) var clumps_per_cell: int = 3
@export_range(1, 8, 1) var blades_per_clump: int = 5
@export_range(0.3, 2.5, 0.05) var clump_radius: float = 0.78
@export_range(0.0, 0.5, 0.01) var wildflower_chance: float = 0.14
@export_range(0.0, 1.0, 0.02) var clover_patch_density: float = 0.58
@export var max_ring_distance: float = 72.0
@export var fade_start: float = 54.0
@export var fade_end: float = 70.0
@export var altitude_cutoff_agl: float = 80.0
@export var use_alpha_hash_fade: bool = false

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

var _proc_mat: ShaderMaterial = null
var _draw_mat: ShaderMaterial = null
var _height_sampler_cb: Callable = Callable()
var _last_agl: float = 0.0


func _ready() -> void:
	if _proc_mat == null:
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


func configure_ring() -> Dictionary:
	var total_particles := maxi(1, grid_rows * grid_rows * clumps_per_cell * blades_per_clump)

	_proc_mat = ShaderMaterial.new()
	_proc_mat.shader = PlacementShader
	_proc_mat.set_shader_parameter("grid_rows", grid_rows)
	_proc_mat.set_shader_parameter("grid_spacing", grid_spacing)
	_proc_mat.set_shader_parameter("clumps_per_cell", clumps_per_cell)
	_proc_mat.set_shader_parameter("blades_per_clump", blades_per_clump)
	_proc_mat.set_shader_parameter("clump_radius", clump_radius)
	_proc_mat.set_shader_parameter("wildflower_chance", wildflower_chance)
	_proc_mat.set_shader_parameter("clover_patch_density", clover_patch_density)
	_proc_mat.set_shader_parameter("max_ring_distance", max_ring_distance)
	_proc_mat.set_shader_parameter("altitude_cutoff_agl", altitude_cutoff_agl)
	_proc_mat.set_shader_parameter("world_bounds", world_bounds)
	_proc_mat.set_shader_parameter("height_scale_mult", height_scale_mult)
	_proc_mat.set_shader_parameter("height_offset", height_offset)
	if height_map != null:
		_proc_mat.set_shader_parameter("height_map", height_map)
		_proc_mat.set_shader_parameter("use_height_map", true)
	else:
		_proc_mat.set_shader_parameter("use_height_map", false)
	if biome_map != null:
		_proc_mat.set_shader_parameter("biome_map", biome_map)
		_proc_mat.set_shader_parameter("use_biome_map", true)
	else:
		_proc_mat.set_shader_parameter("use_biome_map", false)

	_draw_mat = ShaderMaterial.new()
	_draw_mat.shader = SeamlessGrassShader
	_draw_mat.set_shader_parameter("world_bounds", world_bounds)
	_draw_mat.set_shader_parameter("fade_start", fade_start)
	_draw_mat.set_shader_parameter("fade_end", fade_end)
	_draw_mat.set_shader_parameter("altitude_cutoff_agl", altitude_cutoff_agl)
	_draw_mat.set_shader_parameter("use_alpha_hash_fade", use_alpha_hash_fade)
	_draw_mat.set_shader_parameter("use_variant_collapse", true)
	if terrain_albedo_map != null:
		_draw_mat.set_shader_parameter("terrain_albedo_map", terrain_albedo_map)
		_draw_mat.set_shader_parameter("use_terrain_albedo_map", true)
	if terrain_normal_map != null:
		_draw_mat.set_shader_parameter("terrain_normal_map", terrain_normal_map)
		_draw_mat.set_shader_parameter("use_terrain_normal_map", true)
	if biome_map != null:
		_draw_mat.set_shader_parameter("biome_map", biome_map)
		_draw_mat.set_shader_parameter("use_biome_map", true)

	var mesh := FoliageMeshLib.get_merged_grass_flower_mesh()
	draw_pass_1 = mesh
	material_override = _draw_mat
	process_material = _proc_mat
	amount = total_particles
	lifetime = 60.0
	explosiveness = 1.0
	preprocess = 0.05
	fixed_fps = 0
	fract_delta = false
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half_span := maxf(max_ring_distance + 16.0, float(grid_rows) * grid_spacing * 0.55)
	visibility_aabb = AABB(Vector3(-half_span, -48.0, -half_span), Vector3(half_span * 2.0, 128.0, half_span * 2.0))
	emitting = true
	visible = true

	return {
		"gpu_particles": total_particles,
		"draw_calls": 1,
		"altitude_cutoff_agl": altitude_cutoff_agl,
	}


func get_draw_material() -> ShaderMaterial:
	return _draw_mat


func get_camera_agl() -> float:
	return _last_agl


func update_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float) -> void:
	if _draw_mat == null:
		return
	var d_rad := clampf(1.85 * dragon_scale, 1.8, 5.5)
	_draw_mat.set_shader_parameter("u_player_pos", player_pos)
	_draw_mat.set_shader_parameter("u_dragon_pos", dragon_pos)
	_draw_mat.set_shader_parameter("u_dragon_radius", d_rad)


func _process(_delta: float) -> void:
	if _proc_mat == null or _draw_mat == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return

	var cam_pos := cam.global_position
	var ground_y := 0.0
	if _height_sampler_cb.is_valid():
		ground_y = float(_height_sampler_cb.call(cam_pos.x, cam_pos.z))
	_last_agl = maxf(0.0, cam_pos.y - ground_y)

	# Hard altitude cutoff: zero GPU draw calls or particle cost when flying high above the valley
	var active := _last_agl < altitude_cutoff_agl
	if visible != active:
		visible = active
		emitting = active
	if not active:
		return

	# Keep GPUParticles3D AABB centered on the camera XZ so frustum culling stays rock-solid
	global_position = Vector3(cam_pos.x, ground_y, cam_pos.z)
	_proc_mat.set_shader_parameter("camera_pos", cam_pos)
	_proc_mat.set_shader_parameter("camera_agl", _last_agl)
	_draw_mat.set_shader_parameter("camera_agl", _last_agl)
