@tool
class_name FoliageTerrainSampler
extends RefCounted

## Unified Terrain Height, Normal, Albedo & Biome Sampler + LUT Texture Baker.
## Bridges analytical world builders (Village3DWorldBuilder.sample_ground_y),
## standalone rolling-hill demo terrains, and custom editor-authored Texture2D maps.
##
## Baked LUTs (world XZ -> UV):
## - height_map         (RF, linear): exact world-space terrain elevation in meters for GPU grass placement
## - terrain_albedo_map (RGB8, sRGB): ground albedo for seamless blade-root blending
## - terrain_normal_map (RGB8, linear): encoded world terrain normal (N * 0.5 + 0.5)
## - biome_map          (RGBA8, linear):
##     R = grass density mask (0.0 on roads/water/buildings, 0..1 on grass/meadows)
##     G = height scale factor (0..1 -> shorter near core, lush in outer pastures)
##     B = blade width / lushness factor (0..1)
##     A = warm golden tint / wildflower bias (0..1)
## - canopy_ao_map      (R8, linear): macro forest canopy ground darkening for high-altitude flight

var world_min := Vector2(-162.0, -162.0)
var world_size := Vector2(324.0, 324.0)

var height_cb: Callable = Callable()
var albedo_cb: Callable = Callable()
var biome_cb: Callable = Callable()
var _bake_state: Dictionary = {}


func get_world_bounds_vec4() -> Vector4:
	return Vector4(
		world_min.x,
		world_min.y,
		1.0 / maxf(world_size.x, 0.001),
		1.0 / maxf(world_size.y, 0.001)
	)


func sample_height(x: float, z: float) -> float:
	if height_cb.is_valid():
		return float(height_cb.call(x, z))
	return 0.0


func sample_normal(x: float, z: float, eps: float = 0.55) -> Vector3:
	if not height_cb.is_valid():
		return Vector3.UP
	var hl := float(height_cb.call(x - eps, z))
	var hr := float(height_cb.call(x + eps, z))
	var hd := float(height_cb.call(x, z - eps))
	var hu := float(height_cb.call(x, z + eps))
	var n := Vector3(hl - hr, 2.0 * eps, hd - hu)
	return n.normalized() if n.length_squared() > 0.0001 else Vector3.UP


func sample_albedo(x: float, z: float) -> Color:
	if albedo_cb.is_valid():
		return albedo_cb.call(x, z)
	return Color(0.26, 0.36, 0.15)


func sample_biome(x: float, z: float) -> Color:
	if biome_cb.is_valid():
		return biome_cb.call(x, z)
	return Color(1.0, 0.5, 0.5, 0.5)


## Begins an incremental, time-budgeted LUT bake using a single cached height grid
## (eliminates 4x redundant sample_height() calls for normals and avoids Image.set_pixel overhead).
func begin_bake_terrain_maps(resolution: int = 160) -> void:
	var res := clampi(resolution, 32, 512)
	var heights := PackedFloat32Array()
	heights.resize(res * res)
	var buf_alb := PackedByteArray()
	buf_alb.resize(res * res * 3)
	var buf_nrm := PackedByteArray()
	buf_nrm.resize(res * res * 3)
	var buf_bio := PackedByteArray()
	buf_bio.resize(res * res * 4)
	_bake_state = {
		"stage": "heights",
		"res": res,
		"row": 0,
		"heights": heights,
		"buf_alb": buf_alb,
		"buf_nrm": buf_nrm,
		"buf_bio": buf_bio,
		"result": {},
	}


func step_bake_terrain_maps(budget_ms: float = 4.0, sync_flush: bool = false) -> bool:
	if _bake_state.is_empty():
		return true
	var stage: String = str(_bake_state.get("stage", "done"))
	if stage == "done":
		return true
	var res: int = int(_bake_state["res"])
	var inv_res := 1.0 / float(res)
	var t0 := Time.get_ticks_usec()
	var budget_usec := int(budget_ms * 1000.0)

	while stage != "done":
		match stage:
			"heights":
				var heights: PackedFloat32Array = _bake_state["heights"]
				var row: int = int(_bake_state["row"])
				var has_h := height_cb.is_valid()
				while row < res:
					var vz := (float(row) + 0.5) * inv_res
					var wz := world_min.y + vz * world_size.y
					var base := row * res
					for ix in range(res):
						var wx := world_min.x + ((float(ix) + 0.5) * inv_res) * world_size.x
						heights[base + ix] = float(height_cb.call(wx, wz)) if has_h else 0.0
					row += 1
					if not sync_flush and (row & 3) == 0 and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				_bake_state["row"] = row
				if row >= res:
					_bake_state["stage"] = "pixels"
					_bake_state["row"] = 0
					stage = "pixels"
				if not sync_flush:
					return false
			"pixels":
				var heights: PackedFloat32Array = _bake_state["heights"]
				var buf_alb: PackedByteArray = _bake_state["buf_alb"]
				var buf_nrm: PackedByteArray = _bake_state["buf_nrm"]
				var buf_bio: PackedByteArray = _bake_state["buf_bio"]
				var row: int = int(_bake_state["row"])
				var step_x := world_size.x * inv_res
				var step_z := world_size.y * inv_res
				var has_alb := albedo_cb.is_valid()
				var has_bio := biome_cb.is_valid()
				while row < res:
					var vz := (float(row) + 0.5) * inv_res
					var wz := world_min.y + vz * world_size.y
					var base := row * res
					var row_u := maxi(row - 1, 0)
					var row_d := mini(row + 1, res - 1)
					var dz_span := float(row_d - row_u) * step_z
					for ix in range(res):
						var wx := world_min.x + ((float(ix) + 0.5) * inv_res) * world_size.x
						var idx := base + ix
						var ix_l := maxi(ix - 1, 0)
						var ix_r := mini(ix + 1, res - 1)
						var dx_span := float(ix_r - ix_l) * step_x
						var hl := heights[base + ix_l]
						var hr := heights[base + ix_r]
						var hd := heights[row_u * res + ix]
						var hu := heights[row_d * res + ix]
						var nx := (hl - hr) / maxf(dx_span, 0.001)
						var nz := (hd - hu) / maxf(dz_span, 0.001)
						var inv_len := 1.0 / sqrt(nx * nx + 1.0 + nz * nz)
						var p3 := idx * 3
						buf_nrm[p3] = clampi(int(((nx * inv_len) * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)
						buf_nrm[p3 + 1] = clampi(int(((inv_len) * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)
						buf_nrm[p3 + 2] = clampi(int(((nz * inv_len) * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)

						var alb: Color = albedo_cb.call(wx, wz) if has_alb else Color(0.26, 0.36, 0.15)
						buf_alb[p3] = clampi(int(alb.r * 255.0 + 0.5), 0, 255)
						buf_alb[p3 + 1] = clampi(int(alb.g * 255.0 + 0.5), 0, 255)
						buf_alb[p3 + 2] = clampi(int(alb.b * 255.0 + 0.5), 0, 255)

						var bio: Color = biome_cb.call(wx, wz) if has_bio else Color(1.0, 0.5, 0.5, 0.5)
						var p4 := idx * 4
						buf_bio[p4] = clampi(int(bio.r * 255.0 + 0.5), 0, 255)
						buf_bio[p4 + 1] = clampi(int(bio.g * 255.0 + 0.5), 0, 255)
						buf_bio[p4 + 2] = clampi(int(bio.b * 255.0 + 0.5), 0, 255)
						buf_bio[p4 + 3] = clampi(int(bio.a * 255.0 + 0.5), 0, 255)
					row += 1
					if not sync_flush and (row & 3) == 0 and (Time.get_ticks_usec() - t0) >= budget_usec:
						break
				_bake_state["row"] = row
				if row >= res:
					_bake_state["stage"] = "commit"
					stage = "commit"
				if not sync_flush:
					return false
			"commit":
				var heights: PackedFloat32Array = _bake_state["heights"]
				var img_h := Image.create_from_data(res, res, false, Image.FORMAT_RF, heights.to_byte_array())
				var img_alb := Image.create_from_data(res, res, false, Image.FORMAT_RGB8, _bake_state["buf_alb"] as PackedByteArray)
				var img_nrm := Image.create_from_data(res, res, false, Image.FORMAT_RGB8, _bake_state["buf_nrm"] as PackedByteArray)
				var img_bio := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, _bake_state["buf_bio"] as PackedByteArray)
				_bake_state["result"] = {
					"height_map": ImageTexture.create_from_image(img_h),
					"albedo_map": ImageTexture.create_from_image(img_alb),
					"normal_map": ImageTexture.create_from_image(img_nrm),
					"biome_map": ImageTexture.create_from_image(img_bio),
					"height_image": img_h,
					"albedo_image": img_alb,
					"normal_image": img_nrm,
					"biome_image": img_bio,
					"world_bounds": get_world_bounds_vec4(),
				}
				_bake_state["stage"] = "done"
				return true
	return true


func finish_bake_terrain_maps() -> Dictionary:
	var res: Dictionary = _bake_state.get("result", {})
	_bake_state.clear()
	return res


## Bakes the world-XZ LUT textures in one pass so both CPU chunk scatterers and GPU shaders
## (including GPUParticles3D grass rings) sample identical heights, hillside normals, colors, and biomes.
func bake_terrain_maps(resolution: int = 160) -> Dictionary:
	begin_bake_terrain_maps(resolution)
	step_bake_terrain_maps(999.0, true)
	return finish_bake_terrain_maps()


## Bakes a low-resolution Macro Canopy AO map (1.0 = open sky, 0.45 = dense woodland floor)
## from placed tree coordinates so forested areas stay grounded from 400m flight altitude
## even after real-time shadow proxies cull past ~150m.
static func bake_canopy_ao_map(
	tree_positions: Array,
	world_bounds_min: Vector2,
	world_bounds_size: Vector2,
	resolution: int = 128,
	default_canopy_radius: float = 4.6
) -> ImageTexture:
	var res := clampi(resolution, 32, 256)
	var ao_grid := PackedFloat32Array()
	ao_grid.resize(res * res)
	ao_grid.fill(1.0)

	var inv_sx := 1.0 / maxf(world_bounds_size.x, 0.001)
	var inv_sz := 1.0 / maxf(world_bounds_size.y, 0.001)
	var cell_m_x := world_bounds_size.x / float(res)
	var cell_m_z := world_bounds_size.y / float(res)

	for tp_v in tree_positions:
		var tx := 0.0
		var tz := 0.0
		var rad := default_canopy_radius
		if tp_v is Vector2:
			tx = (tp_v as Vector2).x
			tz = (tp_v as Vector2).y
		elif tp_v is Vector3:
			tx = (tp_v as Vector3).x
			tz = (tp_v as Vector3).z
			rad = maxf((tp_v as Vector3).y, 1.5)
		else:
			continue

		var u := (tx - world_bounds_min.x) * inv_sx
		var v := (tz - world_bounds_min.y) * inv_sz
		if u < -0.05 or u > 1.05 or v < -0.05 or v > 1.05:
			continue

		var cx := int(u * float(res))
		var cz := int(v * float(res))
		var rx := int(ceil(rad / maxf(cell_m_x, 0.1))) + 1
		var rz := int(ceil(rad / maxf(cell_m_z, 0.1))) + 1
		var r2_inv := 1.0 / maxf(rad * rad, 0.01)

		for dz in range(-rz, rz + 1):
			var py := cz + dz
			if py < 0 or py >= res:
				continue
			var wz := world_bounds_min.y + (float(py) + 0.5) * cell_m_z
			var d_z := wz - tz
			for dx in range(-rx, rx + 1):
				var px := cx + dx
				if px < 0 or px >= res:
					continue
				var wx := world_bounds_min.x + (float(px) + 0.5) * cell_m_x
				var d_x := wx - tx
				var d2_norm := (d_x * d_x + d_z * d_z) * r2_inv
				if d2_norm < 1.0:
					var falloff := (1.0 - d2_norm) * (1.0 - d2_norm)
					var idx := py * res + px
					ao_grid[idx] = maxf(0.46, ao_grid[idx] - falloff * 0.34)

	var img := Image.create(res, res, false, Image.FORMAT_R8)
	for py in range(res):
		for px in range(res):
			var val := ao_grid[py * res + px]
			img.set_pixel(px, py, Color(val, val, val, 1.0))
	return ImageTexture.create_from_image(img)


## Samples a baked biome Image at world XZ (fast O(1) lookup for CPU chunk population).
static func sample_image_world_xz(img: Image, world_bounds: Vector4, x: float, z: float) -> Color:
	if img == null or img.is_empty():
		return Color(1.0, 0.5, 0.5, 0.5)
	var u := clampf((x - world_bounds.x) * world_bounds.z, 0.0, 0.9999)
	var v := clampf((z - world_bounds.y) * world_bounds.w, 0.0, 0.9999)
	var px := clampi(int(u * float(img.get_width())), 0, img.get_width() - 1)
	var py := clampi(int(v * float(img.get_height())), 0, img.get_height() - 1)
	return img.get_pixel(px, py)


## Applies baked or user-supplied maps and world bounds to a seamless_grass ShaderMaterial.
static func apply_maps_to_material(mat: ShaderMaterial, maps: Dictionary) -> void:
	if mat == null or maps.is_empty():
		return
	if maps.has("world_bounds"):
		mat.set_shader_parameter("world_bounds", maps["world_bounds"])
	var alb: Texture2D = maps.get("albedo_map", null)
	if alb != null:
		mat.set_shader_parameter("terrain_albedo_map", alb)
		mat.set_shader_parameter("use_terrain_albedo_map", true)
	var nrm: Texture2D = maps.get("normal_map", null)
	if nrm != null:
		mat.set_shader_parameter("terrain_normal_map", nrm)
		mat.set_shader_parameter("use_terrain_normal_map", true)
	var bio: Texture2D = maps.get("biome_map", null)
	if bio != null:
		mat.set_shader_parameter("biome_map", bio)
		mat.set_shader_parameter("use_biome_map", true)


## Factory for the live Heverlee Flanders valley (or any custom region using Village3DWorldBuilder).
static func create_village_sampler(
	layout_owner,
	half_extent: float = 162.0,
	exclude_cb: Callable = Callable(),
	crop_gold_cb: Callable = Callable()
) -> FoliageTerrainSampler:
	var s := FoliageTerrainSampler.new()
	s.world_min = Vector2(-half_extent, -half_extent)
	s.world_size = Vector2(half_extent * 2.0, half_extent * 2.0)

	if layout_owner != null:
		if layout_owner.has_method("sample_ground_y"):
			s.height_cb = Callable(layout_owner, "sample_ground_y")
		elif layout_owner.has_method("_y"):
			s.height_cb = Callable(layout_owner, "_y")

	# Base meadow grass palette matched to grass_meadow_albedo.png + terrain splat macro variation
	var base_grass := Color(0.27, 0.35, 0.16)
	var lush_grass := Color(0.22, 0.33, 0.13)
	var sunlit_meadow := Color(0.35, 0.41, 0.18)
	var damp_moss := Color(0.18, 0.26, 0.12)
	var wheat_tint := Color(0.54, 0.45, 0.20)

	s.albedo_cb = func(x: float, z: float) -> Color:
		var macro_n := 0.5 + 0.5 * sin(x * 0.048 + 0.4) * cos(z * 0.044 - 0.3)
		var detail_n := 0.5 + 0.5 * sin(x * 0.11 - z * 0.09)
		var col := base_grass.lerp(sunlit_meadow, macro_n * 0.62)
		col = col.lerp(lush_grass, detail_n * 0.32)
		# Canal quay damp moss darkening near X=12.4 and X=19.6
		var quay_d := minf(absf(x - 12.4), absf(x - 19.6))
		if quay_d < 3.5:
			col = col.lerp(damp_moss, (1.0 - quay_d / 3.5) * 0.55)
		if crop_gold_cb.is_valid():
			var dg := float(crop_gold_cb.call(x, z))
			if dg < 3.5:
				col = col.lerp(wheat_tint, clampf(1.0 - dg / 3.5, 0.0, 1.0) * 0.45)
		return col

	s.biome_cb = func(x: float, z: float) -> Color:
		if exclude_cb.is_valid() and bool(exclude_cb.call(x, z)):
			return Color(0.0, 0.2, 0.2, 0.0)
		var dist_core := sqrt(x * x + z * z)
		var patch_n := 0.5 + 0.5 * sin(x * 0.075 + 0.6) * cos(z * 0.068 - 0.4)
		var macro_n := 0.5 + 0.5 * sin(x * 0.032 - z * 0.028)
		var core_h := clampf((dist_core - 14.0) / 36.0, 0.0, 1.0)
		var density := lerpf(0.62, 1.0, patch_n * 0.65 + core_h * 0.35)
		var height_f := clampf(lerpf(0.28, 0.88, core_h) * lerpf(0.72, 1.15, patch_n), 0.1, 1.0)
		var width_f := clampf(lerpf(0.35, 0.85, patch_n), 0.1, 1.0)
		var lush_f := clampf(macro_n * 0.72 + patch_n * 0.28, 0.0, 1.0)
		return Color(density, height_f, width_f, lush_f)

	return s


## Factory for the standalone FoliagePipelineTest rolling hillside showcase.
static func create_rolling_hills_sampler(half_extent: float = 96.0) -> FoliageTerrainSampler:
	var s := FoliageTerrainSampler.new()
	s.world_min = Vector2(-half_extent, -half_extent)
	s.world_size = Vector2(half_extent * 2.0, half_extent * 2.0)

	s.height_cb = func(x: float, z: float) -> float:
		var h1 := sin(x * 0.045 + 0.5) * cos(z * 0.042 - 0.3) * 4.8
		var h2 := sin(x * 0.11 - z * 0.085) * 1.35
		var ridge := exp(-pow((x - 28.0) / 34.0, 2.0) - pow((z + 24.0) / 30.0, 2.0)) * 7.5
		return h1 + h2 + ridge

	s.albedo_cb = func(x: float, z: float) -> Color:
		var m := 0.5 + 0.5 * sin(x * 0.055 + z * 0.04)
		var meadow := Color(0.24, 0.38, 0.14)
		var golden := Color(0.42, 0.46, 0.18)
		var shade := Color(0.18, 0.30, 0.13)
		var col := meadow.lerp(golden, m * 0.75)
		var slope_y := s.sample_normal(x, z, 0.6).y
		return col.lerp(shade, clampf((1.0 - slope_y) * 2.2, 0.0, 0.65))

	s.biome_cb = func(x: float, z: float) -> Color:
		# Winding dirt trail clearing through the meadow to showcase biome masking
		var trail_x := sin(z * 0.055) * 14.0
		if absf(x - trail_x) < 2.8:
			return Color(0.0, 0.2, 0.2, 0.0)
		var p := 0.5 + 0.5 * sin(x * 0.07 + 0.3) * cos(z * 0.065 - 0.5)
		var flower_zone := 0.5 + 0.5 * sin(x * 0.04 - z * 0.05)
		return Color(lerpf(0.65, 1.0, p), lerpf(0.32, 0.94, p), lerpf(0.40, 0.88, p), flower_zone)

	return s
