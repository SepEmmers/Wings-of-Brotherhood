class_name ProceduralMaterials3D
extends RefCounted

## Reusable PBR Material Library for procedural code-generated Flemish architecture,
## stepped gables, roofs, timber beams, cobblestones, and market awning/sail cloth.
##
## Uses existing tileable PBR textures in `assets/models/village_poc/textures/` when
## available, and generates clean procedural `NoiseTexture2D` normal & roughness maps
## at startup for materials without external textures (plaster, slate, terracotta,
## thatch, awning canvas, soil). All architectural materials use world-scale triplanar
## mapping so procedural BoxMesh/SurfaceTool walls and roofs never stretch.

var _loader = null
var _mat_cache: Dictionary = {}
var _noise_cache: Dictionary = {}


func _init(asset_loader = null) -> void:
	_loader = asset_loader


func get_material(mat_name: String) -> StandardMaterial3D:
	if _mat_cache.has(mat_name):
		return _mat_cache[mat_name] as StandardMaterial3D

	var mat: StandardMaterial3D
	match mat_name:
		"brick":
			mat = _build_textured_or_noise(
				"brick_flemish",
				Color(0.84, 0.72, 0.66),
				0.88,
				1.15,
				Vector3(0.45, 0.45, 0.45),
				101,
				0.045,
				FastNoiseLite.TYPE_CELLULAR,
				4.5
			)
		"timber":
			mat = _build_textured_or_noise(
				"oak_timber",
				Color(0.76, 0.66, 0.56),
				0.82,
				1.05,
				Vector3(0.55, 0.55, 0.55),
				202,
				0.03,
				FastNoiseLite.TYPE_SIMPLEX,
				3.0
			)
		"timber_dark":
			mat = _build_textured_or_noise(
				"oak_timber",
				Color(0.48, 0.40, 0.34),
				0.84,
				1.10,
				Vector3(0.55, 0.55, 0.55),
				203,
				0.03,
				FastNoiseLite.TYPE_SIMPLEX,
				3.2
			)
		"door":
			mat = _build_textured_or_noise(
				"oak_timber",
				Color(0.40, 0.30, 0.22),
				0.82,
				1.15,
				Vector3(0.70, 0.70, 0.70),
				204,
				0.035,
				FastNoiseLite.TYPE_SIMPLEX,
				3.4
			)
		"limestone":
			mat = _build_textured_or_noise(
				"stone_masonry",
				Color(0.88, 0.85, 0.79),
				0.86,
				0.95,
				Vector3(0.40, 0.40, 0.40),
				301,
				0.028,
				FastNoiseLite.TYPE_PERLIN,
				3.5
			)
		"limestone_trim":
			mat = _build_textured_or_noise(
				"stone_masonry",
				Color(0.76, 0.73, 0.67),
				0.84,
				1.05,
				Vector3(0.45, 0.45, 0.45),
				302,
				0.032,
				FastNoiseLite.TYPE_PERLIN,
				4.0
			)
		"cobble":
			mat = _build_textured_or_noise(
				"cobble_stone",
				Color(0.86, 0.83, 0.78),
				0.75,
				1.25,
				Vector3(0.42, 0.42, 0.42),
				401,
				0.06,
				FastNoiseLite.TYPE_CELLULAR,
				5.0
			)
			# Subtle cavity darkening via ambient occlusion detail
			mat.ao_enabled = true
			mat.ao_light_affect = 0.35
		"plaster":
			mat = _build_procedural_pbr(
				"plaster",
				Color(0.84, 0.79, 0.70),
				Color(0.74, 0.68, 0.58),
				0.90,
				0.55,
				Vector3(0.32, 0.32, 0.32),
				501,
				0.022,
				FastNoiseLite.TYPE_PERLIN,
				2.4
			)
		"slate":
			mat = _build_procedural_pbr(
				"slate",
				Color(0.24, 0.27, 0.33),
				Color(0.17, 0.20, 0.25),
				0.76,
				0.85,
				Vector3(0.65, 0.65, 0.65),
				601,
				0.055,
				FastNoiseLite.TYPE_CELLULAR,
				4.2
			)
		"terra":
			mat = _build_procedural_pbr(
				"terra",
				Color(0.63, 0.31, 0.20),
				Color(0.49, 0.22, 0.14),
				0.83,
				0.95,
				Vector3(0.60, 0.60, 0.60),
				701,
				0.05,
				FastNoiseLite.TYPE_CELLULAR,
				4.5
			)
		"thatch":
			mat = _build_procedural_pbr(
				"thatch",
				Color(0.66, 0.55, 0.31),
				Color(0.48, 0.39, 0.20),
				0.94,
				1.05,
				Vector3(0.75, 0.75, 0.75),
				801,
				0.08,
				FastNoiseLite.TYPE_SIMPLEX,
				5.2
			)
		"sail", "awning_cloth":
			mat = _build_procedural_pbr(
				"cloth_" + mat_name,
				Color(0.90, 0.85, 0.75) if mat_name == "sail" else Color(0.74, 0.24, 0.19),
				Color(0.80, 0.74, 0.64) if mat_name == "sail" else Color(0.58, 0.17, 0.13),
				0.92,
				0.48,
				Vector3(0.90, 0.90, 0.90),
				901,
				0.065,
				FastNoiseLite.TYPE_SIMPLEX,
				2.6
			)
			# Subsurface sunlight transmission so golden-hour light glows warmly through canvas
			mat.backlight_enabled = true
			mat.backlight = Color(0.92, 0.76, 0.56) if mat_name == "sail" else Color(0.96, 0.44, 0.28)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		"soil":
			mat = _build_textured_or_noise(
				"dirt_path",
				Color(0.52, 0.42, 0.32),
				0.95,
				0.90,
				Vector3(0.45, 0.45, 0.45),
				1001,
				0.045,
				FastNoiseLite.TYPE_PERLIN,
				3.8
			)
		"window":
			mat = StandardMaterial3D.new()
			mat.albedo_color = Color(0.86, 0.70, 0.42)
			mat.roughness = 0.28
			mat.metallic = 0.08
			mat.emission_enabled = true
			mat.emission = Color(0.96, 0.72, 0.34)
			mat.emission_energy_multiplier = 0.32
		_:
			mat = get_material("plaster")

	mat.resource_name = "pbr_" + mat_name
	_mat_cache[mat_name] = mat
	return mat


func _build_textured_or_noise(
	tex_prefix: String,
	tint: Color,
	rough_val: float,
	normal_scale: float,
	uv_scale: Vector3,
	seed_val: int,
	freq: float,
	noise_type: int,
	bump_strength: float
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = rough_val
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var has_external := false
	if _loader != null:
		var alb: Texture2D = _loader.load_texture(tex_prefix + "_albedo.png")
		var nrm: Texture2D = _loader.load_texture(tex_prefix + "_normal.png")
		var rgh: Texture2D = _loader.load_texture(tex_prefix + "_rough.png")
		if alb != null:
			mat.albedo_texture = alb
			has_external = true
		if nrm != null:
			mat.normal_enabled = true
			mat.normal_texture = nrm
			mat.normal_scale = normal_scale
		if rgh != null:
			mat.roughness_texture = rgh
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

	if not has_external:
		mat.albedo_texture = _make_noise_albedo(tex_prefix, seed_val, freq, noise_type, tint, tint.darkened(0.16))
	if not mat.normal_enabled:
		mat.normal_enabled = true
		mat.normal_texture = _make_noise_normal(tex_prefix, seed_val, freq, noise_type, bump_strength)
		mat.normal_scale = normal_scale
	if mat.roughness_texture == null:
		mat.roughness_texture = _make_noise_roughness(tex_prefix, seed_val + 17, freq * 1.15, noise_type)
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

	return mat


func _build_procedural_pbr(
	key: String,
	col_hi: Color,
	col_lo: Color,
	rough_val: float,
	normal_scale: float,
	uv_scale: Vector3,
	seed_val: int,
	freq: float,
	noise_type: int,
	bump_strength: float
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = _make_noise_albedo(key, seed_val, freq, noise_type, col_hi, col_lo)
	mat.normal_enabled = true
	mat.normal_texture = _make_noise_normal(key, seed_val, freq, noise_type, bump_strength)
	mat.normal_scale = normal_scale
	mat.roughness = rough_val
	mat.roughness_texture = _make_noise_roughness(key, seed_val + 23, freq * 1.1, noise_type)
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


func _make_noise(seed_val: int, freq: float, noise_type: int) -> FastNoiseLite:
	var fn := FastNoiseLite.new()
	fn.seed = seed_val
	fn.frequency = freq
	fn.noise_type = noise_type
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 4
	fn.fractal_lacunarity = 2.1
	fn.fractal_gain = 0.5
	return fn


func _make_noise_albedo(key: String, seed_val: int, freq: float, noise_type: int, col_hi: Color, col_lo: Color) -> NoiseTexture2D:
	var ck := "alb_" + key
	if _noise_cache.has(ck):
		return _noise_cache[ck] as NoiseTexture2D
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = _make_noise(seed_val, freq, noise_type)
	var grad := Gradient.new()
	grad.set_color(0, col_lo)
	grad.set_color(1, col_hi)
	nt.color_ramp = grad
	_noise_cache[ck] = nt
	return nt


func _make_noise_normal(key: String, seed_val: int, freq: float, noise_type: int, bump_strength: float) -> NoiseTexture2D:
	var ck := "nrm_" + key
	if _noise_cache.has(ck):
		return _noise_cache[ck] as NoiseTexture2D
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = bump_strength
	nt.generate_mipmaps = true
	nt.noise = _make_noise(seed_val, freq, noise_type)
	_noise_cache[ck] = nt
	return nt


func _make_noise_roughness(key: String, seed_val: int, freq: float, noise_type: int) -> NoiseTexture2D:
	var ck := "rgh_" + key
	if _noise_cache.has(ck):
		return _noise_cache[ck] as NoiseTexture2D
	var nt := NoiseTexture2D.new()
	nt.width = 128
	nt.height = 128
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = _make_noise(seed_val, freq, noise_type)
	var grad := Gradient.new()
	# Keep roughness modulation subtle (0.82 .. 1.00 multiplier of base roughness)
	grad.set_color(0, Color(0.82, 0.82, 0.82))
	grad.set_color(1, Color(1.0, 1.0, 1.0))
	nt.color_ramp = grad
	_noise_cache[ck] = nt
	return nt
