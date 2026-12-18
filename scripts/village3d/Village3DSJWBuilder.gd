class_name Village3DSJWBuilder
extends RefCounted

## Builds real-world current-day Sint-Joris-Weert (Oud-Heverlee, Belgium) from
## cached OpenStreetMap geometry + official Flanders 1m LiDAR DTM elevation
## (res://data/sint_joris_weert_3d.json), reusing and subtly tint-varying our
## existing polished 3D GLB assets (zero new assets created):
##   - 180x180 continuous LiDAR terrain ArrayMesh + HeightMapShape3D collider
##   - Distant Flanders horizon apron (hides the 900x900m map edge cleanly)
##   - Stone main roads & dirt/gravel smaller roads draped with sloped skirts
##   - Railway ballast & rails along the Sint-Joris-Weert rail line
##   - Sint-Joriskerk: dressed-stone OSM plinth + distant_church_spire.glb
##   - Core village (<=125m): polished Flemish cottages, tavern, smithy GLBs with
##     material palette variations & hillside stone plinths + chimney smoke
##   - Outer village (>125m): fast batched extruded OSM walls + pitched roofs
##   - All 1,046 trees: MultiMeshInstance3D from stylized_oak_tree.glb (3 foliage
##     tints) + ~220 stylized_bush.glb bushes
##   - Sint-Jorisplein dressing: stone well, market stalls, benches, horse carts,
##     lantern posts, fences, bunting garlands, bobbing rowboats, & GLB physics props

const DATA_PATH := "res://data/sint_joris_weert_3d.json"
## Optional full map exported from tools/sjw_map_builder.html (same schema + props[]).
const EDITS_PATH := "res://data/sint_joris_weert_edits.json"
const MAP_PROP_GLBS := ["village_stone_well", "market_stall", "tavern_table_bench", "wooden_horse_cart", "timber_fence_section", "bunting_garland", "wooden_rowboat", "stone_canal_bridge", "stylized_bush", "stylized_oak_tree"]
var _map_props: Variant = null
const CORE_GLB_RADIUS := 125.0

var loader
var world_root: Node3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var lantern_lights: Array[OmniLight3D] = []
var physics_props: Array[RigidBody3D] = []
var _prop_spawns: Array[Dictionary] = []
var _bobbing_boats: Array[Dictionary] = []
var current_mood: String = "afternoon"

var _meta: Dictionary = {}
var _grid_w: int = 0
var _grid_h: int = 0
var _width_m: float = 900.0
var _height_m: float = 900.0
var _half_m: float = 450.0
var _min_elev_m: float = 0.0
var _heights: PackedFloat32Array = PackedFloat32Array()
var _biome_grid: String = ""
var _npc_routes_raw: Array = []
var _church_info: Dictionary = {}
var _spawn_xz: Vector2 = Vector2(8.0, 19.5)

var _mat_variants: Dictionary = {}
var _glb_bldg_count: int = 0


func build(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()
	_bobbing_boats.clear()
	_mat_variants.clear()
	_glb_bldg_count = 0

	var data := _load_map_data()
	if data.is_empty():
		push_error("Village3DSJWBuilder: Failed to load %s" % DATA_PATH)
		return

	_setup_lighting_and_sky()
	_build_terrain(data)
	_build_horizon_apron()
	_build_perimeter_bounds()
	_build_roads(data.get("roads", []))
	_build_railways(data.get("railways", []))
	_build_water(data.get("water_polys", []), data.get("waterways", []))
	var core_bldg_boxes: Array = _build_buildings(data.get("buildings", []))
	_build_trees(data.get("trees", []))
	_scatter_core_bushes(data.get("trees", []), core_bldg_boxes)
	if _map_props is Array:
		_place_map_props(_map_props as Array)
	else:
		_place_plaza_dressing()
		_spawn_physics_props()
	set_time_mood("afternoon")


func _load_map_data() -> Dictionary:
	var path := EDITS_PATH if FileAccess.file_exists(EDITS_PATH) else DATA_PATH
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return {}
	var data := parsed as Dictionary
	_meta = data.get("meta", {})
	_width_m = float(_meta.get("width_m", 900.0))
	_height_m = float(_meta.get("height_m", 900.0))
	_half_m = float(_meta.get("half_m", 450.0))
	_min_elev_m = float(_meta.get("min_elev_m", 0.0))
	_church_info = _meta.get("church", {})
	var sp = _meta.get("player_spawn_xz", [8.0, 19.5])
	if sp is Array and sp.size() >= 2:
		_spawn_xz = Vector2(float(sp[0]), float(sp[1]))

	var elev: Dictionary = data.get("elevation", {})
	_grid_w = int(elev.get("grid_w", 0))
	_grid_h = int(elev.get("grid_h", 0))
	var h_arr: Array = elev.get("heights", [])
	_heights.resize(h_arr.size())
	for i in range(h_arr.size()):
		_heights[i] = float(h_arr[i])
	_biome_grid = str(data.get("biome_grid", ""))
	_npc_routes_raw = data.get("npc_routes", [])
	_map_props = data.get("props", null)
	return data


func sample_ground_height(x: float, z: float) -> float:
	if _grid_w < 2 or _grid_h < 2 or _heights.is_empty():
		return 0.0
	var fx := clampf((x + _half_m) / _width_m, 0.0, 1.0) * float(_grid_w - 1)
	var fz := clampf((z + _half_m) / _height_m, 0.0, 1.0) * float(_grid_h - 1)
	var c0 := mini(_grid_w - 2, int(floor(fx)))
	var r0 := mini(_grid_h - 2, int(floor(fz)))
	var tc := fx - float(c0)
	var tr := fz - float(r0)
	var i00 := r0 * _grid_w + c0
	var h00 := _heights[i00]
	var h10 := _heights[i00 + 1]
	var h01 := _heights[i00 + _grid_w]
	var h11 := _heights[i00 + _grid_w + 1]
	var h0 := h00 + (h10 - h00) * tc
	var h1 := h01 + (h11 - h01) * tc
	return h0 + (h1 - h0) * tr


func get_asl_elevation(x: float, z: float) -> float:
	return _min_elev_m + sample_ground_height(x, z)


func get_player_spawn() -> Vector3:
	return Vector3(_spawn_xz.x, sample_ground_height(_spawn_xz.x, _spawn_xz.y) + 0.22, _spawn_xz.y)


func get_church_center() -> Vector3:
	var cx := float(_church_info.get("cx", 4.6))
	var cz := float(_church_info.get("cz", -3.8))
	return Vector3(cx, sample_ground_height(cx, cz), cz)


func get_glb_building_count() -> int:
	return _glb_bldg_count


func get_npc_routes() -> Array:
	var out: Array = []
	for raw_r in _npc_routes_raw:
		if not (raw_r is Dictionary):
			continue
		var rdict := raw_r as Dictionary
		var pts_raw: Array = rdict.get("pts", [])
		var route: Array[Vector3] = []
		for p in pts_raw:
			if p is Array and p.size() >= 2:
				var px := float(p[0])
				var pz := float(p[1])
				route.append(Vector3(px, sample_ground_height(px, pz) + 0.16, pz))
		if route.is_empty():
			continue
		var t_arr: Array = rdict.get("tint", [1.0, 1.0, 1.0])
		var tint := Color(float(t_arr[0]), float(t_arr[1]), float(t_arr[2])) if t_arr.size() >= 3 else Color.WHITE
		out.append({
			"role": str(rdict.get("role", "Villager")),
			"watch": bool(rdict.get("watch", false)),
			"tint": tint,
			"route": route,
		})
	return out


func get_stats() -> Dictionary:
	var s := _meta.duplicate()
	s["glb_buildings_count"] = _glb_bldg_count
	return s


func update_ambient_motion(time_sec: float) -> void:
	for entry in _bobbing_boats:
		var node: Node3D = entry["node"]
		if is_instance_valid(node):
			var base_y: float = entry["base_y"]
			var phase: float = entry["phase"]
			node.position.y = base_y + sin(time_sec * 1.45 + phase) * 0.04
			node.rotation.z = sin(time_sec * 1.1 + phase) * 0.032
			node.rotation.x = cos(time_sec * 0.9 + phase) * 0.016


func _setup_lighting_and_sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.46
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.tonemap_white = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.24
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.85
	env.fog_enabled = true
	env.fog_density = 0.00085
	env.fog_sky_affect = 0.34
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.06

	world_env = WorldEnvironment.new()
	world_env.name = "SJWEnvironment"
	world_env.environment = env
	world_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 165.0
	sun_light.directional_shadow_fade_start = 0.80
	sun_light.shadow_bias = 0.035
	sun_light.shadow_normal_bias = 1.4
	sun_light.shadow_blur = 1.3
	world_root.add_child(sun_light)


func set_time_mood(mood: String) -> void:
	current_mood = mood
	var env := world_env.environment
	match mood:
		"sunset":
			sky_mat.sky_top_color = Color(0.22, 0.28, 0.48)
			sky_mat.sky_horizon_color = Color(0.94, 0.58, 0.30)
			sky_mat.ground_horizon_color = Color(0.46, 0.34, 0.22)
			sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.10)
			sun_light.rotation_degrees = Vector3(-16.0, 44.0, 0.0)
			sun_light.light_color = Color(1.0, 0.68, 0.40)
			sun_light.light_energy = 1.42
			env.ambient_light_energy = 0.40
			env.fog_light_color = Color(0.86, 0.58, 0.38)
			env.fog_density = 0.00125
			_set_lantern_energy(2.8)
		"night":
			sky_mat.sky_top_color = Color(0.03, 0.05, 0.13)
			sky_mat.sky_horizon_color = Color(0.11, 0.16, 0.29)
			sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.12)
			sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.07)
			sun_light.rotation_degrees = Vector3(-44.0, -35.0, 0.0)
			sun_light.light_color = Color(0.56, 0.70, 0.98)
			sun_light.light_energy = 0.48
			env.ambient_light_energy = 0.30
			env.fog_light_color = Color(0.08, 0.12, 0.22)
			env.fog_density = 0.00175
			_set_lantern_energy(4.6)
		_:
			current_mood = "afternoon"
			sky_mat.sky_top_color = Color(0.32, 0.55, 0.80)
			sky_mat.sky_horizon_color = Color(0.90, 0.86, 0.76)
			sky_mat.ground_horizon_color = Color(0.45, 0.48, 0.34)
			sky_mat.ground_bottom_color = Color(0.18, 0.24, 0.13)
			sun_light.rotation_degrees = Vector3(-30.0, 42.0, 0.0)
			sun_light.light_color = Color(1.0, 0.91, 0.76)
			sun_light.light_energy = 1.40
			env.ambient_light_energy = 0.46
			env.fog_light_color = Color(0.84, 0.82, 0.72)
			env.fog_density = 0.00080
			_set_lantern_energy(1.05)


func _set_lantern_energy(energy: float) -> void:
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


# --- GLB helper utilities ---
func _strip_colliders(node: Node) -> void:
	for child in node.get_children():
		var cname := child.name.to_lower()
		if child is StaticBody3D or cname.find("-colonly") != -1 or cname.find("proxy") != -1:
			node.remove_child(child)
			child.queue_free()
		else:
			_strip_colliders(child)


func _extract_visual_meshes(asset_name: String) -> Array[Dictionary]:
	var root: Node3D = loader.instantiate_glb(asset_name)
	var out: Array[Dictionary] = []
	_collect_visual_meshes(root, Transform3D.IDENTITY, out)
	root.queue_free()
	return out


func _collect_visual_meshes(node: Node, parent_xf: Transform3D, out: Array[Dictionary]) -> void:
	var cur_xf := parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	var nname := node.name.to_lower()
	if node is StaticBody3D or nname.find("-colonly") != -1 or nname.find("proxy") != -1:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var mats: Array[Material] = []
			for s in range(mi.mesh.get_surface_count()):
				mats.append(mi.get_active_material(s))
			out.append({
				"name": mi.name,
				"mesh": mi.mesh,
				"transform": cur_xf,
				"materials": mats,
			})
	for child in node.get_children():
		_collect_visual_meshes(child, cur_xf, out)


func _get_material_variant(base_mat: Material, key: String, tint: Color) -> Material:
	var full_key := "%s_%d_%d_%d" % [key, int(tint.r * 100.0), int(tint.g * 100.0), int(tint.b * 100.0)]
	if _mat_variants.has(full_key):
		return _mat_variants[full_key] as Material
	if base_mat is StandardMaterial3D:
		var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		dup.albedo_color = dup.albedo_color * tint
		dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mat_variants[full_key] = dup
		return dup
	return base_mat


func _apply_building_palette_variant(root: Node, variant_idx: int) -> void:
	var plaster_pal := [
		Color(1.00, 0.96, 0.88),
		Color(0.95, 0.83, 0.65),
		Color(0.94, 0.82, 0.76),
		Color(0.88, 0.89, 0.84),
	]
	var brick_pal := [
		Color(1.00, 0.92, 0.86),
		Color(0.76, 0.63, 0.56),
		Color(1.04, 0.85, 0.72),
		Color(0.86, 0.72, 0.66),
	]
	var terra_pal := [
		Color(1.02, 0.88, 0.80),
		Color(0.82, 0.74, 0.62),
		Color(0.78, 0.52, 0.44),
		Color(0.96, 0.76, 0.60),
	]
	var slate_pal := [
		Color(0.92, 0.96, 1.04),
		Color(0.68, 0.72, 0.76),
		Color(0.84, 0.82, 0.78),
		Color(0.76, 0.82, 0.90),
	]
	var shutter_pal := [
		Color(0.88, 1.00, 0.88),
		Color(1.16, 0.52, 0.46),
		Color(0.58, 0.74, 0.96),
		Color(0.86, 0.70, 0.52),
	]
	var vi := absi(variant_idx)
	_apply_variant_recursive(root, vi, plaster_pal, brick_pal, terra_pal, slate_pal, shutter_pal)


func _apply_variant_recursive(node: Node, vi: int, plaster_pal: Array, brick_pal: Array, terra_pal: Array, slate_pal: Array, shutter_pal: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat == null:
					continue
				var mn := mat.resource_name.to_lower()
				if mn.find("flemish_plaster") != -1:
					mi.set_surface_override_material(s, _get_material_variant(mat, "plaster", plaster_pal[vi % plaster_pal.size()]))
				elif mn.find("flemish_brick") != -1:
					mi.set_surface_override_material(s, _get_material_variant(mat, "brick", brick_pal[(vi + 1) % brick_pal.size()]))
				elif mn.find("terracotta_roof") != -1:
					mi.set_surface_override_material(s, _get_material_variant(mat, "terra", terra_pal[(vi + 2) % terra_pal.size()]))
				elif mn.find("slate_roof") != -1:
					mi.set_surface_override_material(s, _get_material_variant(mat, "slate", slate_pal[vi % slate_pal.size()]))
				elif mn.find("shutter_green") != -1:
					mi.set_surface_override_material(s, _get_material_variant(mat, "shutter", shutter_pal[(vi + 3) % shutter_pal.size()]))
	for c in node.get_children():
		_apply_variant_recursive(c, vi, plaster_pal, brick_pal, terra_pal, slate_pal, shutter_pal)


func _add_chimney_smoke(parent: Node3D, local_pos: Vector3) -> void:
	var smoke := CPUParticles3D.new()
	smoke.position = local_pos
	smoke.amount = 14
	smoke.lifetime = 3.8
	smoke.direction = Vector3(0.22, 1.0, -0.14).normalized()
	smoke.spread = 16.0
	smoke.initial_velocity_min = 0.55
	smoke.initial_velocity_max = 1.05
	smoke.gravity = Vector3(0.18, 0.14, -0.08)
	smoke.scale_amount_min = 0.28
	smoke.scale_amount_max = 0.92
	var sm_mesh := SphereMesh.new()
	sm_mesh.radius = 0.35
	sm_mesh.height = 0.70
	sm_mesh.radial_segments = 7
	sm_mesh.rings = 4
	var sm_mat := StandardMaterial3D.new()
	sm_mat.albedo_color = Color(0.84, 0.82, 0.78, 0.24)
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.roughness = 1.0
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mesh.material = sm_mat
	smoke.mesh = sm_mesh
	parent.add_child(smoke)


# --- Winding-safe triangle accumulator (Godot 4 front-face = CW => (c-a).cross(b-a)) ---
func _new_buf() -> Dictionary:
	return {
		"v": PackedVector3Array(),
		"n": PackedVector3Array(),
		"uv": PackedVector2Array(),
		"c": PackedColorArray(),
	}


func _add_tri(
	buf: Dictionary,
	a: Vector3, b: Vector3, c: Vector3,
	desired_n: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	col: Color
) -> void:
	var fn := (c - a).cross(b - a)
	if fn.length_squared() < 1e-10:
		return
	var v: PackedVector3Array = buf["v"]
	var n: PackedVector3Array = buf["n"]
	var uv: PackedVector2Array = buf["uv"]
	var cc: PackedColorArray = buf["c"]
	var dn := desired_n.normalized() if desired_n.length_squared() > 1e-8 else fn.normalized()
	if fn.dot(dn) < 0.0:
		v.append(a); v.append(c); v.append(b)
		n.append(dn); n.append(dn); n.append(dn)
		uv.append(uva); uv.append(uvc); uv.append(uvb)
	else:
		v.append(a); v.append(b); v.append(c)
		n.append(dn); n.append(dn); n.append(dn)
		uv.append(uva); uv.append(uvb); uv.append(uvc)
	cc.append(col); cc.append(col); cc.append(col)


func _add_tri_smooth(
	buf: Dictionary,
	a: Vector3, b: Vector3, c: Vector3,
	na: Vector3, nb: Vector3, nc: Vector3,
	uva: Vector2, uvb: Vector2, uvc: Vector2,
	ca: Color, cb: Color, cc_col: Color
) -> void:
	var fn := (c - a).cross(b - a)
	var avg_n := (na + nb + nc)
	var v: PackedVector3Array = buf["v"]
	var n: PackedVector3Array = buf["n"]
	var uv: PackedVector2Array = buf["uv"]
	var cc: PackedColorArray = buf["c"]
	if fn.dot(avg_n) < 0.0:
		v.append(a); v.append(c); v.append(b)
		n.append(na); n.append(nc); n.append(nb)
		uv.append(uva); uv.append(uvc); uv.append(uvb)
		cc.append(ca); cc.append(cc_col); cc.append(cb)
	else:
		v.append(a); v.append(b); v.append(c)
		n.append(na); n.append(nb); n.append(nc)
		uv.append(uva); uv.append(uvb); uv.append(uvc)
		cc.append(ca); cc.append(cb); cc.append(cc_col)


func _commit_buf(buf: Dictionary, node_name: String, mat: Material, cast_sh: bool = true) -> MeshInstance3D:
	var verts: PackedVector3Array = buf["v"]
	if verts.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = buf["n"]
	arrays[Mesh.ARRAY_TEX_UV] = buf["uv"]
	arrays[Mesh.ARRAY_COLOR] = buf["c"]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(mi)
	return mi


func _biome_color(idx: int, slope_ny: float) -> Color:
	var ch := _biome_grid.substr(idx, 1) if idx >= 0 and idx < _biome_grid.length() else "0"
	var base := Color(0.68, 0.78, 0.50)
	match ch:
		"1": base = Color(0.42, 0.52, 0.34)
		"2": base = Color(0.70, 0.74, 0.56)
		"3": base = Color(0.78, 0.74, 0.46)
		"4": base = Color(0.56, 0.68, 0.44)
	var steep := clampf((0.96 - slope_ny) * 3.8, 0.0, 0.45)
	return base.lerp(Color(0.54, 0.48, 0.36), steep)


func _build_terrain(_data: Dictionary) -> void:
	if _grid_w < 2 or _grid_h < 2:
		return
	var step_x := _width_m / float(_grid_w - 1)
	var step_z := _height_m / float(_grid_h - 1)

	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var total := _grid_w * _grid_h
	pos.resize(total)
	nrm.resize(total)
	col.resize(total)

	for r in range(_grid_h):
		var wz := -_half_m + float(r) * step_z
		for c in range(_grid_w):
			var wx := -_half_m + float(c) * step_x
			var i := r * _grid_w + c
			pos[i] = Vector3(wx, _heights[i], wz)
			var cl := maxi(0, c - 1)
			var cr := mini(_grid_w - 1, c + 1)
			var ru := maxi(0, r - 1)
			var rd := mini(_grid_h - 1, r + 1)
			var hl := _heights[r * _grid_w + cl]
			var hr := _heights[r * _grid_w + cr]
			var hu := _heights[ru * _grid_w + c]
			var hd := _heights[rd * _grid_w + c]
			var dx := float(cr - cl) * step_x
			var dz := float(rd - ru) * step_z
			var nv := Vector3((hl - hr) / dx, 1.0, (hu - hd) / dz).normalized()
			nrm[i] = nv
			col[i] = _biome_color(i, nv.y)

	var buf := _new_buf()
	for r in range(_grid_h - 1):
		for c in range(_grid_w - 1):
			var i00 := r * _grid_w + c
			var i10 := i00 + 1
			var i01 := i00 + _grid_w
			var i11 := i01 + 1
			var uv00 := Vector2(pos[i00].x / 8.0, pos[i00].z / 8.0)
			var uv10 := Vector2(pos[i10].x / 8.0, pos[i10].z / 8.0)
			var uv01 := Vector2(pos[i01].x / 8.0, pos[i01].z / 8.0)
			var uv11 := Vector2(pos[i11].x / 8.0, pos[i11].z / 8.0)
			_add_tri_smooth(buf, pos[i00], pos[i10], pos[i11], nrm[i00], nrm[i10], nrm[i11], uv00, uv10, uv11, col[i00], col[i10], col[i11])
			_add_tri_smooth(buf, pos[i00], pos[i11], pos[i01], nrm[i00], nrm[i11], nrm[i01], uv00, uv11, uv01, col[i00], col[i11], col[i01])

	var terrain_mat: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(1, 1, 1), 0.94, 0.72)
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.vertex_color_is_srgb = true
	_commit_buf(buf, "SJW_Terrain", terrain_mat, false)

	var sb := StaticBody3D.new()
	sb.name = "SJW_TerrainCollider"
	var cs := CollisionShape3D.new()
	var hshape := HeightMapShape3D.new()
	hshape.map_width = _grid_w
	hshape.map_depth = _grid_h
	hshape.map_data = _heights
	cs.shape = hshape
	cs.scale = Vector3(step_x, 1.0, step_z)
	sb.add_child(cs)
	world_root.add_child(sb)


func _build_horizon_apron() -> void:
	# Soft outer rolling Flanders hills ring wrapping the 900x900m map edge (hides dark void cutoff in aerials)
	var buf := _new_buf()
	var segs := 64
	var rings := 4
	var r_inner := _half_m - 6.0
	var r_outer := 1250.0
	var pts: Array = []
	for ri in range(rings + 1):
		var rt := float(ri) / float(rings)
		var rad := lerpf(r_inner, r_outer, rt * rt * 0.5 + rt * 0.5)
		var row: Array = []
		for si in range(segs):
			var ang := (float(si) / float(segs)) * TAU
			var dir_x := cos(ang)
			var dir_z := sin(ang)
			# Project inner ring snugly onto the square map border
			var sq_scale := 1.0 / maxf(absf(dir_x), absf(dir_z))
			var ex := dir_x * r_inner * sq_scale
			var ez := dir_z * r_inner * sq_scale
			var edge_y := sample_ground_height(ex, ez) - 0.12
			var wx := lerpf(ex, dir_x * r_outer, rt)
			var wz := lerpf(ez, dir_z * r_outer, rt)
			var far_hill := sin(wx * 0.0055 + 0.6) * cos(wz * 0.0048 - 0.3) * 14.0 + 4.0
			var wy := lerpf(edge_y, edge_y * 0.65 + far_hill, smoothstep(0.0, 0.85, rt))
			var col := Color(0.62, 0.72, 0.46).lerp(Color(0.70, 0.76, 0.54), rt * 0.65)
			row.append([Vector3(wx, wy, wz), Vector2(wx / 24.0, wz / 24.0), col])
		pts.append(row)

	for ri in range(rings):
		for si in range(segs):
			var sn := (si + 1) % segs
			var a = pts[ri][si]
			var b = pts[ri][sn]
			var c = pts[ri + 1][sn]
			var d = pts[ri + 1][si]
			_add_tri(buf, a[0], b[0], c[0], Vector3.UP, a[1], b[1], c[1], a[2])
			_add_tri(buf, a[0], c[0], d[0], Vector3.UP, a[1], c[1], d[1], a[2])

	var mat: StandardMaterial3D = loader.make_pbr_material("grass_meadow", Vector3(1, 1, 1), 0.96, 0.35)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_buf(buf, "SJW_HorizonApron", mat, false)


func _build_perimeter_bounds() -> void:
	var b := _half_m - 6.0
	var walls := [
		[Vector3(0, 40, -b), Vector3(_width_m, 140, 2.0)],
		[Vector3(0, 40, b), Vector3(_width_m, 140, 2.0)],
		[Vector3(-b, 40, 0), Vector3(2.0, 140, _height_m)],
		[Vector3(b, 40, 0), Vector3(2.0, 140, _height_m)],
	]
	for w in walls:
		var sb := StaticBody3D.new()
		sb.position = w[0]
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[1]
		cs.shape = box
		sb.add_child(cs)
		world_root.add_child(sb)


func _build_roads(roads: Array) -> void:
	var stone_buf := _new_buf()
	var dirt_buf := _new_buf()

	for r_raw in roads:
		if not (r_raw is Dictionary):
			continue
		var rdict := r_raw as Dictionary
		var pts_raw: Array = rdict.get("pts", [])
		if pts_raw.size() < 2:
			continue
		var is_stone := str(rdict.get("surface", "dirt")) == "stone"
		var width_m := float(rdict.get("width", 4.0))
		var half_w := width_m * 0.5
		var lift := 0.16 if is_stone else 0.10
		var col := Color(0.94, 0.92, 0.88) if is_stone else Color(0.92, 0.85, 0.72)
		var buf := stone_buf if is_stone else dirt_buf
		var uv_tile := 3.2 if is_stone else 3.8

		var pts: Array[Vector2] = []
		for p in pts_raw:
			pts.append(Vector2(float(p[0]), float(p[1])))
		if pts.size() >= 2:
			var d0 := (pts[0] - pts[1]).normalized()
			pts[0] = pts[0] + d0 * 0.45
			var dn := (pts[-1] - pts[-2]).normalized()
			pts[-1] = pts[-1] + dn * 0.45

		var acc_len := 0.0
		var prev_ls := Vector3.ZERO
		var prev_le := Vector3.ZERO
		var prev_re := Vector3.ZERO
		var prev_rs := Vector3.ZERO
		var prev_v := 0.0

		for i in range(pts.size()):
			var p := pts[i]
			var tangent := Vector2.ZERO
			if i == 0:
				tangent = pts[1] - pts[0]
			elif i == pts.size() - 1:
				tangent = pts[i] - pts[i - 1]
			else:
				tangent = (pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()
			if tangent.length_squared() < 1e-6:
				tangent = Vector2(1.0, 0.0)
			else:
				tangent = tangent.normalized()
			var right := Vector2(-tangent.y, tangent.x)

			if i > 0:
				acc_len += p.distance_to(pts[i - 1])
			var v_coord := acc_len / uv_tile

			var l2 := p - right * half_w
			var r2 := p + right * half_w
			var ls2 := p - right * (half_w + 0.45)
			var rs2 := p + right * (half_w + 0.45)

			var yc := sample_ground_height(p.x, p.y)
			var yl := maxf(sample_ground_height(l2.x, l2.y), yc - 0.14) + lift
			var yr := maxf(sample_ground_height(r2.x, r2.y), yc - 0.14) + lift
			var yls := sample_ground_height(ls2.x, ls2.y) - 0.55
			var yrs := sample_ground_height(rs2.x, rs2.y) - 0.55

			var cur_ls := Vector3(ls2.x, yls, ls2.y)
			var cur_le := Vector3(l2.x, yl, l2.y)
			var cur_re := Vector3(r2.x, yr, r2.y)
			var cur_rs := Vector3(rs2.x, yrs, rs2.y)

			if i > 0:
				var u_w := width_m / uv_tile
				var road_n := (cur_re - cur_le).cross(prev_le - cur_le)
				if road_n.y < 0.0:
					road_n = -road_n
				if road_n.length_squared() < 1e-6:
					road_n = Vector3.UP
				_add_tri(buf, prev_le, prev_re, cur_re, road_n, Vector2(0, prev_v), Vector2(u_w, prev_v), Vector2(u_w, v_coord), col)
				_add_tri(buf, prev_le, cur_re, cur_le, road_n, Vector2(0, prev_v), Vector2(u_w, v_coord), Vector2(0, v_coord), col)
				var ln := Vector3(-right.x, 0.35, -right.y)
				var skirt_col := col * 0.72
				_add_tri(buf, prev_ls, prev_le, cur_le, ln, Vector2(-0.2, prev_v), Vector2(0, prev_v), Vector2(0, v_coord), skirt_col)
				_add_tri(buf, prev_ls, cur_le, cur_ls, ln, Vector2(-0.2, prev_v), Vector2(0, v_coord), Vector2(-0.2, v_coord), skirt_col)
				var rn := Vector3(right.x, 0.35, right.y)
				_add_tri(buf, prev_re, prev_rs, cur_rs, rn, Vector2(u_w, prev_v), Vector2(u_w + 0.2, prev_v), Vector2(u_w + 0.2, v_coord), skirt_col)
				_add_tri(buf, prev_re, cur_rs, cur_re, rn, Vector2(u_w, prev_v), Vector2(u_w + 0.2, v_coord), Vector2(u_w, v_coord), skirt_col)

			prev_ls = cur_ls; prev_le = cur_le; prev_re = cur_re; prev_rs = cur_rs; prev_v = v_coord

	var stone_mat: StandardMaterial3D = loader.make_pbr_material("cobble_stone", Vector3(1, 1, 1), 0.84, 1.0)
	stone_mat.vertex_color_use_as_albedo = true
	stone_mat.vertex_color_is_srgb = true
	_commit_buf(stone_buf, "SJW_Roads_Stone", stone_mat, false)

	var dirt_mat: StandardMaterial3D = loader.make_pbr_material("dirt_path", Vector3(1, 1, 1), 0.94, 0.88)
	dirt_mat.vertex_color_use_as_albedo = true
	dirt_mat.vertex_color_is_srgb = true
	_commit_buf(dirt_buf, "SJW_Roads_Dirt", dirt_mat, false)


func _build_railways(railways: Array) -> void:
	if railways.is_empty():
		return
	var ballast_buf := _new_buf()
	var rail_buf := _new_buf()
	for r_raw in railways:
		if not (r_raw is Dictionary):
			continue
		var pts_raw: Array = (r_raw as Dictionary).get("pts", [])
		if pts_raw.size() < 2:
			continue
		var prev_bl := Vector3.ZERO; var prev_br := Vector3.ZERO
		var prev_l1 := Vector3.ZERO; var prev_l2 := Vector3.ZERO
		var prev_r1 := Vector3.ZERO; var prev_r2 := Vector3.ZERO
		for i in range(pts_raw.size()):
			var p := Vector2(float(pts_raw[i][0]), float(pts_raw[i][1]))
			var tang := Vector2.ZERO
			if i == 0:
				tang = Vector2(float(pts_raw[1][0]), float(pts_raw[1][1])) - p
			else:
				tang = p - Vector2(float(pts_raw[i - 1][0]), float(pts_raw[i - 1][1]))
			tang = tang.normalized() if tang.length_squared() > 1e-6 else Vector2(1, 0)
			var right := Vector2(-tang.y, tang.x)
			var yc := sample_ground_height(p.x, p.y)
			var bl := Vector3(p.x - right.x * 1.8, yc + 0.14, p.y - right.y * 1.8)
			var br := Vector3(p.x + right.x * 1.8, yc + 0.14, p.y + right.y * 1.8)
			var l1 := Vector3(p.x - right.x * 0.80, yc + 0.28, p.y - right.y * 0.80)
			var l2 := Vector3(p.x - right.x * 0.64, yc + 0.28, p.y - right.y * 0.64)
			var r1 := Vector3(p.x + right.x * 0.64, yc + 0.28, p.y + right.y * 0.64)
			var r2 := Vector3(p.x + right.x * 0.80, yc + 0.28, p.y + right.y * 0.80)
			if i > 0:
				_add_tri(ballast_buf, prev_bl, prev_br, br, Vector3.UP, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Color(0.36, 0.34, 0.32))
				_add_tri(ballast_buf, prev_bl, br, bl, Vector3.UP, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Color(0.36, 0.34, 0.32))
				_add_tri(rail_buf, prev_l1, prev_l2, l2, Vector3.UP, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Color(0.24, 0.23, 0.26))
				_add_tri(rail_buf, prev_l1, l2, l1, Vector3.UP, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Color(0.24, 0.23, 0.26))
				_add_tri(rail_buf, prev_r1, prev_r2, r2, Vector3.UP, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Color(0.24, 0.23, 0.26))
				_add_tri(rail_buf, prev_r1, r2, r1, Vector3.UP, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1), Color(0.24, 0.23, 0.26))
			prev_bl = bl; prev_br = br; prev_l1 = l1; prev_l2 = l2; prev_r1 = r1; prev_r2 = r2

	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true; bmat.vertex_color_is_srgb = true; bmat.roughness = 0.96
	_commit_buf(ballast_buf, "SJW_Railway_Ballast", bmat, false)

	var rmat := StandardMaterial3D.new()
	rmat.vertex_color_use_as_albedo = true; rmat.vertex_color_is_srgb = true; rmat.metallic = 0.72; rmat.roughness = 0.38
	_commit_buf(rail_buf, "SJW_Railway_Rails", rmat, false)


func _build_water(water_polys: Array, _waterways: Array) -> void:
	if water_polys.is_empty():
		return
	var buf := _new_buf()
	for wp_raw in water_polys:
		if not (wp_raw is Dictionary):
			continue
		var pts_raw: Array = (wp_raw as Dictionary).get("pts", [])
		if pts_raw.size() < 3:
			continue
		var pts2 := PackedVector2Array()
		var min_y := 9999.0
		for p in pts_raw:
			var px := float(p[0]); var pz := float(p[1])
			pts2.append(Vector2(px, pz))
			min_y = minf(min_y, sample_ground_height(px, pz))
		var wy := min_y + 0.14
		var tris := Geometry2D.triangulate_polygon(pts2)
		var col := Color(0.16, 0.34, 0.38)
		for k in range(0, tris.size(), 3):
			var p0 := pts2[tris[k]]; var p1 := pts2[tris[k + 1]]; var p2 := pts2[tris[k + 2]]
			_add_tri(buf, Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y), Vector3(p2.x, wy, p2.y), Vector3.UP, Vector2(p0.x * 0.1, p0.y * 0.1), Vector2(p1.x * 0.1, p1.y * 0.1), Vector2(p2.x * 0.1, p2.y * 0.1), col)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.14, 0.30, 0.34, 0.88)
	wmat.roughness = 0.12
	wmat.metallic = 0.28
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_commit_buf(buf, "SJW_Water", wmat, false)


func _building_colors(kind: String, bid: int) -> Dictionary:
	var h := absi(bid) % 5
	match kind:
		"public":
			return {"wall": Color(0.84, 0.78, 0.68), "roof": Color(0.28, 0.31, 0.36)}
		"station":
			return {"wall": Color(0.76, 0.48, 0.38), "roof": Color(0.26, 0.28, 0.32)}
		"apartments":
			return {"wall": Color(0.78, 0.72, 0.64), "roof": Color(0.30, 0.30, 0.33)}
		"farm":
			return {"wall": Color(0.68, 0.48, 0.38), "roof": Color(0.50, 0.26, 0.18)}
		"outbuilding":
			return {"wall": Color(0.62, 0.58, 0.52), "roof": Color(0.34, 0.35, 0.36)}
		_:
			var wall_pal := [
				Color(0.88, 0.80, 0.68),
				Color(0.78, 0.56, 0.46),
				Color(0.84, 0.74, 0.60),
				Color(0.74, 0.50, 0.40),
				Color(0.86, 0.82, 0.76),
			]
			var roof_pal := [
				Color(0.62, 0.30, 0.20),
				Color(0.54, 0.26, 0.18),
				Color(0.30, 0.33, 0.38),
				Color(0.58, 0.32, 0.20),
				Color(0.46, 0.28, 0.22),
			]
			return {"wall": wall_pal[h], "roof": roof_pal[(h + 1) % 5]}


func _poly_area(pts: PackedVector2Array) -> float:
	var s := 0.0
	var n := pts.size()
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return absf(s) * 0.5


func _compute_obb(pts: PackedVector2Array, cx: float, cz: float) -> Dictionary:
	var best_len := 0.0
	var best_ang := 0.0
	var n := pts.size()
	for i in range(n):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		var l := p0.distance_to(p1)
		if l > best_len:
			best_len = l
			best_ang = atan2(p1.y - p0.y, p1.x - p0.x)
	var ca := cos(-best_ang)
	var sa := sin(-best_ang)
	var min_x := 1e9; var max_x := -1e9
	var min_z := 1e9; var max_z := -1e9
	for p in pts:
		var rx := (p.x - cx) * ca - (p.y - cz) * sa
		var rz := (p.x - cx) * sa + (p.y - cz) * ca
		min_x = minf(min_x, rx); max_x = maxf(max_x, rx)
		min_z = minf(min_z, rz); max_z = maxf(max_z, rz)
	var obb_w := max_x - min_x
	var obb_d := max_z - min_z
	var area := _poly_area(pts)
	return {
		"w": obb_w,
		"d": obb_d,
		"ang": best_ang,
		"fill": area / maxf(obb_w * obb_d, 1.0),
	}


func _add_plinth_extrusion(plinth_buf: Dictionary, pts2: PackedVector2Array, cx: float, cz: float, base_y: float, top_y: float, col: Color) -> void:
	var n_pts := pts2.size()
	for i in range(n_pts):
		var p0 := pts2[i]
		var p1 := pts2[(i + 1) % n_pts]
		var edge := p1 - p0
		var elen := edge.length()
		if elen < 0.05:
			continue
		var out_n := Vector3(-edge.y, 0.0, edge.x).normalized()
		var to_mid := Vector2((p0.x + p1.x) * 0.5 - cx, (p0.y + p1.y) * 0.5 - cz)
		if out_n.x * to_mid.x + out_n.z * to_mid.y < 0.0:
			out_n = -out_n
		var vb0 := Vector3(p0.x, base_y, p0.y)
		var vb1 := Vector3(p1.x, base_y, p1.y)
		var vt0 := Vector3(p0.x, top_y, p0.y)
		var vt1 := Vector3(p1.x, top_y, p1.y)
		var u1 := elen / 3.5
		var v1 := (top_y - base_y) / 3.0
		_add_tri(plinth_buf, vb0, vb1, vt1, out_n, Vector2(0, v1), Vector2(u1, v1), Vector2(u1, 0), col)
		_add_tri(plinth_buf, vb0, vt1, vt0, out_n, Vector2(0, v1), Vector2(u1, 0), Vector2(0, 0), col)
	var tris := Geometry2D.triangulate_polygon(pts2)
	for k in range(0, tris.size(), 3):
		var a2 := pts2[tris[k]]; var b2 := pts2[tris[k + 1]]; var c2 := pts2[tris[k + 2]]
		_add_tri(plinth_buf, Vector3(a2.x, top_y, a2.y), Vector3(b2.x, top_y, b2.y), Vector3(c2.x, top_y, c2.y), Vector3.UP, a2 * 0.25, b2 * 0.25, c2 * 0.25, col)


func _build_buildings(buildings: Array) -> Array:
	var wall_buf := _new_buf()
	var roof_buf := _new_buf()
	var plinth_buf := _new_buf()
	var col_faces := PackedVector3Array()
	var glb_parent := Node3D.new()
	glb_parent.name = "SJW_PolishedBuildings"
	world_root.add_child(glb_parent)

	var core_boxes: Array = []
	var smoke_count := 0

	for b_raw in buildings:
		if not (b_raw is Dictionary):
			continue
		var b := b_raw as Dictionary
		var pts_raw: Array = b.get("pts", [])
		if pts_raw.size() < 3:
			continue
		var kind := str(b.get("kind", "house"))
		var bid := int(b.get("id", 0))
		var wall_h := float(b.get("wall_h", 5.2))
		var roof_h := float(b.get("roof_h", 2.2))

		var pts2 := PackedVector2Array()
		var min_y := 9999.0; var max_y := -9999.0
		var cx := 0.0; var cz := 0.0
		var min_x := 1e9; var max_x := -1e9; var min_z := 1e9; var max_z := -1e9
		for p in pts_raw:
			var px := float(p[0]); var pz := float(p[1])
			pts2.append(Vector2(px, pz))
			var gy := sample_ground_height(px, pz)
			min_y = minf(min_y, gy); max_y = maxf(max_y, gy)
			min_x = minf(min_x, px); max_x = maxf(max_x, px)
			min_z = minf(min_z, pz); max_z = maxf(max_z, pz)
			cx += px; cz += pz
		cx /= float(pts2.size()); cz /= float(pts2.size())
		var cy := sample_ground_height(cx, cz)
		min_y = minf(min_y, cy); max_y = maxf(max_y, cy)

		var base_y := min_y - 2.8
		var eave_y := max_y + wall_h
		var dist_center := Vector2(cx, cz).length()
		if dist_center < 165.0:
			core_boxes.append([min_x, max_x, min_z, max_z])

		# Exact OSM footprint physics collider (always active)
		var n_pts := pts2.size()
		for i in range(n_pts):
			var p0 := pts2[i]; var p1 := pts2[(i + 1) % n_pts]
			var v_b0 := Vector3(p0.x, base_y, p0.y)
			var v_b1 := Vector3(p1.x, base_y, p1.y)
			var v_t0 := Vector3(p0.x, eave_y, p0.y)
			var v_t1 := Vector3(p1.x, eave_y, p1.y)
			col_faces.append(v_b0); col_faces.append(v_t1); col_faces.append(v_b1)
			col_faces.append(v_b0); col_faces.append(v_t0); col_faces.append(v_t1)

		# 1. Special landmark: Sint-Joriskerk using polished distant_church_spire.glb!
		if kind == "church":
			var plinth_top := max_y + 0.45
			_add_plinth_extrusion(plinth_buf, pts2, cx, cz, base_y, plinth_top, Color(0.88, 0.84, 0.76))
			var church_node: Node3D = loader.instantiate_glb("distant_church_spire")
			_strip_colliders(church_node)
			var sc := Vector3(2.25, 1.24, 2.35)
			church_node.scale = sc
			# Compensate native local X center offset (-1.435m) so nave centers on church footprint
			church_node.position = Vector3(cx + 1.435 * sc.x, plinth_top - 0.15, cz)
			# Subtle Brabant limestone warm tint
			for c in church_node.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
					var cmi := c as MeshInstance3D
					for s in range(cmi.mesh.get_surface_count()):
						var cm := cmi.get_active_material(s)
						if cm != null and cm.resource_name.to_lower().find("stone") != -1:
							cmi.set_surface_override_material(s, _get_material_variant(cm, "church_stone", Color(0.98, 0.92, 0.82)))
			glb_parent.add_child(church_node)
			_glb_bldg_count += 1
			continue

		# 2. Core village buildings (<= 125m): swap in polished Flemish cottage / tavern / smithy GLBs!
		var obb := _compute_obb(pts2, cx, cz)
		var obb_w: float = obb["w"]
		var obb_d: float = obb["d"]
		var fill_r: float = obb["fill"]
		if (
			dist_center <= CORE_GLB_RADIUS
			and n_pts <= 8
			and fill_r >= 0.56
			and obb_w >= 4.4 and obb_w <= 19.5
			and obb_d >= 3.4 and obb_d <= 14.5
		):
			var asset := "flemish_cottage_a"
			var nw := 6.4; var nd := 5.4; var nh := 9.1
			if kind in ["public", "apartments"] or (obb_w >= 11.8 and obb_d >= 7.2):
				asset = "village_tavern"; nw = 9.5; nd = 6.0; nh = 9.7
			elif kind in ["farm", "station", "outbuilding"]:
				asset = "smithy_workshop"; nw = 6.5; nd = 4.8; nh = 6.0
			elif absi(bid) % 2 == 1:
				asset = "flemish_cottage_b"; nw = 6.7; nd = 5.4; nh = 9.55

			var glb_base_y := lerpf(min_y, max_y, 0.72)
			_add_plinth_extrusion(plinth_buf, pts2, cx, cz, base_y, glb_base_y + 0.14, Color(0.80, 0.76, 0.70))

			var bnode: Node3D = loader.instantiate_glb(asset)
			_strip_colliders(bnode)
			_apply_building_palette_variant(bnode, bid)
			bnode.position = Vector3(cx, glb_base_y, cz)
			var rot_y := -float(obb["ang"])
			# Face front (+Z) toward Sint-Jorisplein/church side
			var fwd := Vector2(sin(rot_y), cos(rot_y))
			var to_center := Vector2(-cx, -cz)
			if fwd.dot(to_center) < 0.0:
				rot_y += PI
			bnode.rotation = Vector3(0.0, rot_y, 0.0)
			bnode.scale = Vector3(
				clampf(obb_w / nw, 0.78, 1.55),
				clampf((wall_h + roof_h) / nh, 0.78, 1.28),
				clampf(obb_d / nd, 0.78, 1.48)
			)
			glb_parent.add_child(bnode)
			_glb_bldg_count += 1
			if smoke_count < 4 and dist_center < 72.0 and asset in ["village_tavern", "flemish_cottage_a", "flemish_cottage_b"]:
				_add_chimney_smoke(bnode, Vector3(1.6, nh * 0.72, -0.4))
				smoke_count += 1
			continue

		# 3. Outer village (>125m) or irregular footprint: fast batched extruded OSM placeholder
		var colors := _building_colors(kind, bid)
		var w_col: Color = colors["wall"]
		var r_col: Color = colors["roof"]
		var plinth_col := w_col * 0.65
		var is_tall_slope := (max_y - min_y) > 0.7
		var use_col := plinth_col if is_tall_slope else w_col

		for i in range(n_pts):
			var p0 := pts2[i]; var p1 := pts2[(i + 1) % n_pts]
			var edge := p1 - p0
			var elen := edge.length()
			if elen < 0.05:
				continue
			var out_n := Vector3(-edge.y, 0.0, edge.x).normalized()
			var to_mid := Vector2((p0.x + p1.x) * 0.5 - cx, (p0.y + p1.y) * 0.5 - cz)
			if out_n.x * to_mid.x + out_n.z * to_mid.y < 0.0:
				out_n = -out_n
			var v_b0 := Vector3(p0.x, base_y, p0.y)
			var v_b1 := Vector3(p1.x, base_y, p1.y)
			var v_t0 := Vector3(p0.x, eave_y, p0.y)
			var v_t1 := Vector3(p1.x, eave_y, p1.y)
			var u1 := elen / 4.0
			var v1 := (eave_y - base_y) / 3.5
			_add_tri(wall_buf, v_b0, v_b1, v_t1, out_n, Vector2(0, v1), Vector2(u1, v1), Vector2(u1, 0), use_col)
			_add_tri(wall_buf, v_b0, v_t1, v_t0, out_n, Vector2(0, v1), Vector2(u1, 0), Vector2(0, 0), use_col)

		if kind == "outbuilding" or roof_h < 0.9:
			var tris := Geometry2D.triangulate_polygon(pts2)
			for k in range(0, tris.size(), 3):
				var a2 := pts2[tris[k]]; var b2 := pts2[tris[k + 1]]; var c2 := pts2[tris[k + 2]]
				_add_tri(roof_buf, Vector3(a2.x, eave_y + 0.14, a2.y), Vector3(b2.x, eave_y + 0.14, b2.y), Vector3(c2.x, eave_y + 0.14, c2.y), Vector3.UP, a2 * 0.25, b2 * 0.25, c2 * 0.25, r_col)
		elif n_pts == 4:
			var e01 := pts2[0].distance_to(pts2[1])
			var e12 := pts2[1].distance_to(pts2[2])
			var p_a := pts2[0] if e01 >= e12 else pts2[1]
			var p_b := pts2[1] if e01 >= e12 else pts2[2]
			var p_c := pts2[2] if e01 >= e12 else pts2[3]
			var p_d := pts2[3] if e01 >= e12 else pts2[0]
			var end_ad := (p_a + p_d) * 0.5
			var end_bc := (p_b + p_c) * 0.5
			var r0_2 := end_ad.lerp(end_bc, 0.22)
			var r1_2 := end_bc.lerp(end_ad, 0.22)
			var ry := eave_y + roof_h
			var va := Vector3(p_a.x, eave_y, p_a.y); var vb := Vector3(p_b.x, eave_y, p_b.y)
			var vc := Vector3(p_c.x, eave_y, p_c.y); var vd := Vector3(p_d.x, eave_y, p_d.y)
			var r0 := Vector3(r0_2.x, ry, r0_2.y); var r1 := Vector3(r1_2.x, ry, r1_2.y)
			var s1n := (vb - va).cross(r0 - va); if s1n.y < 0.0: s1n = -s1n
			var s2n := (vd - vc).cross(r1 - vc); if s2n.y < 0.0: s2n = -s2n
			var e1n := (va - vd).cross(r0 - vd); if e1n.y < 0.0: e1n = -e1n
			var e2n := (vc - vb).cross(r1 - vb); if e2n.y < 0.0: e2n = -e2n
			_add_tri(roof_buf, va, vb, r1, s1n, Vector2(0, 0), Vector2(2, 0), Vector2(1.5, 1), r_col)
			_add_tri(roof_buf, va, r1, r0, s1n, Vector2(0, 0), Vector2(1.5, 1), Vector2(0.5, 1), r_col)
			_add_tri(roof_buf, vc, vd, r0, s2n, Vector2(0, 0), Vector2(2, 0), Vector2(1.5, 1), r_col)
			_add_tri(roof_buf, vc, r0, r1, s2n, Vector2(0, 0), Vector2(1.5, 1), Vector2(0.5, 1), r_col)
			_add_tri(roof_buf, vd, va, r0, e1n, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), r_col * 0.92)
			_add_tri(roof_buf, vb, vc, r1, e2n, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), r_col * 0.92)
		elif n_pts <= 8 and Geometry2D.is_point_in_polygon(Vector2(cx, cz), pts2):
			var apex := Vector3(cx, eave_y + roof_h, cz)
			for i in range(n_pts):
				var p0 := pts2[i]; var p1 := pts2[(i + 1) % n_pts]
				var v0 := Vector3(p0.x, eave_y, p0.y); var v1 := Vector3(p1.x, eave_y, p1.y)
				var rn := (v1 - v0).cross(apex - v0); if rn.y < 0.0: rn = -rn
				_add_tri(roof_buf, v0, v1, apex, rn, Vector2(0, 0), Vector2(1.2, 0), Vector2(0.6, 1.0), r_col)
		else:
			var tris := Geometry2D.triangulate_polygon(pts2)
			for k in range(0, tris.size(), 3):
				var a2 := pts2[tris[k]]; var b2 := pts2[tris[k + 1]]; var c2 := pts2[tris[k + 2]]
				_add_tri(roof_buf, Vector3(a2.x, eave_y + 0.16, a2.y), Vector3(b2.x, eave_y + 0.16, b2.y), Vector3(c2.x, eave_y + 0.16, c2.y), Vector3.UP, a2 * 0.25, b2 * 0.25, c2 * 0.25, r_col)

	var wall_mat: StandardMaterial3D = loader.make_pbr_material("brick_flemish", Vector3(1, 1, 1), 0.88, 0.65)
	wall_mat.vertex_color_use_as_albedo = true; wall_mat.vertex_color_is_srgb = true
	_commit_buf(wall_buf, "SJW_OuterBuildings_Walls", wall_mat, true)

	var plinth_mat: StandardMaterial3D = loader.make_pbr_material("stone_masonry", Vector3(1, 1, 1), 0.84, 0.90)
	plinth_mat.vertex_color_use_as_albedo = true; plinth_mat.vertex_color_is_srgb = true
	plinth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_buf(plinth_buf, "SJW_Buildings_Plinths", plinth_mat, true)

	var roof_mat := StandardMaterial3D.new()
	roof_mat.vertex_color_use_as_albedo = true; roof_mat.vertex_color_is_srgb = true; roof_mat.roughness = 0.86
	roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_buf(roof_buf, "SJW_OuterBuildings_Roofs", roof_mat, true)

	if not col_faces.is_empty():
		var sb := StaticBody3D.new()
		sb.name = "SJW_BuildingsCollider"
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		cs.shape = shape
		sb.add_child(cs)
		world_root.add_child(sb)

	return core_boxes


func _build_trees(trees: Array) -> void:
	if trees.is_empty():
		return
	var parts := _extract_visual_meshes("stylized_oak_tree")
	var trunk_info: Dictionary = {}
	var canopy_info: Dictionary = {}
	for pt in parts:
		var pn := str(pt["name"]).to_lower()
		if pn.find("trunk") != -1:
			trunk_info = pt
		elif pn.find("canopy") != -1 or pn.find("card") != -1:
			canopy_info = pt

	if trunk_info.is_empty() or canopy_info.is_empty():
		push_warning("Village3DSJWBuilder: Could not extract stylized_oak_tree submeshes")
		return

	var trunk_mesh: Mesh = trunk_info["mesh"]
	var trunk_local: Transform3D = trunk_info["transform"]
	var canopy_mesh: Mesh = canopy_info["mesh"]
	var canopy_local: Transform3D = canopy_info["transform"]
	var base_canopy_mat: Material = (canopy_info["materials"] as Array)[0] if not (canopy_info["materials"] as Array).is_empty() else null

	# 3 subtly altered foliage tints for natural Meerdaalwoud canopy richness
	var canopy_tints := [
		Color(0.92, 0.98, 0.86), # Lush Flemish oak green
		Color(0.72, 0.86, 0.66), # Deep Meerdaalwoud woodland green
		Color(1.06, 0.95, 0.70), # Sunlit olive-gold oak
	]
	var canopy_xfs: Array = [[], [], []]

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.instance_count = trees.size()
	trunk_mm.mesh = trunk_mesh

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260417
	for i in range(trees.size()):
		var t_raw = trees[i]
		var tx := float(t_raw[0])
		var tz := float(t_raw[1])
		var sc := float(t_raw[2]) if t_raw.size() >= 3 else 1.0
		var gy := sample_ground_height(tx, tz) - 0.35
		var yaw := rng.randf() * TAU
		var lean_x := rng.randf_range(-0.05, 0.05)
		var lean_z := rng.randf_range(-0.05, 0.05)
		var sx := sc * rng.randf_range(0.78, 1.24)
		var sy := sc * rng.randf_range(0.84, 1.32)
		var root_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean_x) * Basis(Vector3.FORWARD, lean_z)
		var root_xf := Transform3D(root_basis.scaled(Vector3(sx, sy, sx)), Vector3(tx, gy, tz))
		trunk_mm.set_instance_transform(i, root_xf * trunk_local)
		canopy_xfs[rng.randi() % 3].append(root_xf * canopy_local)

	var t_inst := MultiMeshInstance3D.new()
	t_inst.name = "SJW_OakTrees_Trunks"
	t_inst.multimesh = trunk_mm
	t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not (trunk_info["materials"] as Array).is_empty():
		t_inst.material_override = _get_material_variant(trunk_info["materials"][0], "oak_bark", Color(0.95, 0.90, 0.85))
	world_root.add_child(t_inst)

	for ci in range(3):
		var list: Array = canopy_xfs[ci]
		if list.is_empty():
			continue
		var cmm := MultiMesh.new()
		cmm.transform_format = MultiMesh.TRANSFORM_3D
		cmm.instance_count = list.size()
		cmm.mesh = canopy_mesh
		for k in range(list.size()):
			cmm.set_instance_transform(k, list[k])
		var c_inst := MultiMeshInstance3D.new()
		c_inst.name = "SJW_OakTrees_Canopy_%d" % ci
		c_inst.multimesh = cmm
		c_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if base_canopy_mat is StandardMaterial3D:
			var cmat := (base_canopy_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			cmat.albedo_color = cmat.albedo_color * canopy_tints[ci]
			cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			cmat.alpha_scissor_threshold = 0.44
			cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			cmat.roughness = maxf(cmat.roughness, 0.74)
			cmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			c_inst.material_override = cmat
		world_root.add_child(c_inst)


func _scatter_core_bushes(trees: Array, core_boxes: Array) -> void:
	var parts := _extract_visual_meshes("stylized_bush")
	var leaf_info: Dictionary = {}
	var flw_info: Dictionary = {}
	for pt in parts:
		var pn := str(pt["name"]).to_lower()
		if pn.find("flower") != -1:
			flw_info = pt
		else:
			leaf_info = pt
	if leaf_info.is_empty():
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 771122
	var leaf_xfs: Array[Transform3D] = []
	var flw_xfs: Array[Transform3D] = []

	# Scatter lush bushes along tree edges in Meerdaalwoud and near church/core yards
	for i in range(0, trees.size(), 6):
		var t_raw = trees[i]
		var tx := float(t_raw[0]) + rng.randf_range(-4.2, 4.2)
		var tz := float(t_raw[1]) + rng.randf_range(-4.2, 4.2)
		if Vector2(tx - _spawn_xz.x, tz - _spawn_xz.y).length() < 5.0:
			continue
		var blocked := false
		for bb in core_boxes:
			if tx >= bb[0] - 0.6 and tx <= bb[1] + 0.6 and tz >= bb[2] - 0.6 and tz <= bb[3] + 0.6:
				blocked = true
				break
		if blocked:
			continue
		var gy := sample_ground_height(tx, tz) + 0.10
		var sc := rng.randf_range(0.72, 1.32)
		var rxf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(tx, gy, tz))
		leaf_xfs.append(rxf * (leaf_info["transform"] as Transform3D))
		if not flw_info.is_empty():
			flw_xfs.append(rxf * (flw_info["transform"] as Transform3D))
		if leaf_xfs.size() >= 220:
			break

	if leaf_xfs.is_empty():
		return

	var lmm := MultiMesh.new()
	lmm.transform_format = MultiMesh.TRANSFORM_3D
	lmm.instance_count = leaf_xfs.size()
	lmm.mesh = leaf_info["mesh"]
	for k in range(leaf_xfs.size()):
		lmm.set_instance_transform(k, leaf_xfs[k])
	var li := MultiMeshInstance3D.new()
	li.name = "SJW_Bushes_Leaves"
	li.multimesh = lmm
	li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not (leaf_info["materials"] as Array).is_empty():
		var bm: Material = leaf_info["materials"][0]
		if bm is StandardMaterial3D:
			var d := (bm as StandardMaterial3D).duplicate() as StandardMaterial3D
			d.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			d.alpha_scissor_threshold = 0.44
			d.cull_mode = BaseMaterial3D.CULL_DISABLED
			d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			li.material_override = d
	world_root.add_child(li)

	if not flw_info.is_empty() and not flw_xfs.is_empty():
		var fmm := MultiMesh.new()
		fmm.transform_format = MultiMesh.TRANSFORM_3D
		fmm.instance_count = flw_xfs.size()
		fmm.mesh = flw_info["mesh"]
		for k in range(flw_xfs.size()):
			fmm.set_instance_transform(k, flw_xfs[k])
		var fi := MultiMeshInstance3D.new()
		fi.name = "SJW_Bushes_Flowers"
		fi.multimesh = fmm
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not (flw_info["materials"] as Array).is_empty():
			fi.material_override = flw_info["materials"][0]
		world_root.add_child(fi)


func _place_glb_prop(asset_name: String, x: float, z: float, yaw_deg: float, sc: float = 1.0, col_size: Vector3 = Vector3.ZERO, y_off: float = 0.0) -> Node3D:
	var node: Node3D = loader.instantiate_glb(asset_name)
	node.position = Vector3(x, sample_ground_height(x, z) + y_off, z)
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	node.scale = Vector3.ONE * sc
	if col_size != Vector3.ZERO:
		loader.ensure_static_collider(node, col_size, Vector3(0.0, col_size.y * 0.5, 0.0))
	world_root.add_child(node)
	return node


func _place_lantern(x: float, z: float, yaw_deg: float) -> void:
	var post := _place_glb_prop("lantern_post", x, z, yaw_deg, 1.0, Vector3(0.45, 3.2, 0.45))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.36)
	light.light_energy = 1.15
	light.omni_range = 12.0
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.position = Vector3(0.0, 2.90, -0.72)
	post.add_child(light)
	lantern_lights.append(light)


func _place_plaza_dressing() -> void:
	# Centerpiece stone well on Sint-Jorisplein (clear of spawn at 8.0, 19.5)
	_place_glb_prop("village_stone_well", 12.8, 14.2, 18.0, 1.0, Vector3(1.8, 2.8, 1.8))

	# Market stalls flanking the plaza
	_place_glb_prop("market_stall", 16.5, 18.8, -110.0, 1.0, Vector3(3.2, 2.5, 1.2))
	var stall2 := _place_glb_prop("market_stall", 1.8, 15.2, 25.0, 1.0, Vector3(3.2, 2.5, 1.2))
	# Subtle awning variation on the second stall
	for c in stall2.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var smi := c as MeshInstance3D
			for s in range(smi.mesh.get_surface_count()):
				var sm := smi.get_active_material(s)
				if sm != null and sm.resource_name.to_lower().find("red") != -1:
					smi.set_surface_override_material(s, _get_material_variant(sm, "awning_alt", Color(0.28, 0.62, 0.36)))

	# Tavern outdoor trestle tables & benches
	_place_glb_prop("tavern_table_bench", -0.5, 20.5, 12.0, 0.95, Vector3(2.0, 0.9, 1.7))
	_place_glb_prop("tavern_table_bench", 15.2, 22.8, -22.0, 0.95, Vector3(2.0, 0.9, 1.7))

	# Wooden horse carts parked along Sint-Jorisplein & Leuvensestraat
	_place_glb_prop("wooden_horse_cart", 20.2, 11.8, 48.0, 1.0, Vector3(1.8, 1.6, 3.0))
	_place_glb_prop("wooden_horse_cart", 24.4, -22.0, 14.0, 1.0, Vector3(1.8, 1.6, 3.0))

	# 8 Lantern posts lighting Sint-Jorisplein & Leuvensestraat
	_place_lantern(5.2, 15.6, 0.0)
	_place_lantern(18.0, 14.2, -90.0)
	_place_lantern(10.5, 24.0, 180.0)
	_place_lantern(22.4, 2.0, -90.0)
	_place_lantern(23.0, -14.0, -90.0)
	_place_lantern(23.8, -32.0, -85.0)
	_place_lantern(-20.2, 11.0, 90.0)
	_place_lantern(-21.5, -6.0, 95.0)

	# Short timber fence border along church south garden
	for i in range(6):
		_place_glb_prop("timber_fence_section", -6.0 + float(i) * 2.95, 12.8, 4.0, 1.0, Vector3(2.9, 1.2, 0.3))

	# Festival bunting garlands overhead across the church plaza
	_place_glb_prop("bunting_garland", 9.0, 17.5, -18.0, 1.15, Vector3.ZERO, 4.8)
	_place_glb_prop("bunting_garland", 15.5, 15.2, 62.0, 1.0, Vector3.ZERO, 4.7)

	# Moored bobbing rowboats on two real OSM water ponds
	var boat_spots := [
		[-269.9, -318.9, 24.0],
		[-357.0, -15.0, -40.0],
	]
	for bi in range(boat_spots.size()):
		var bs: Array = boat_spots[bi]
		var boat := _place_glb_prop("wooden_rowboat", float(bs[0]), float(bs[1]), float(bs[2]), 1.15, Vector3.ZERO, 0.14)
		_bobbing_boats.append({"node": boat, "base_y": boat.position.y, "phase": float(bi) * 1.9})


func _place_map_props(props: Array) -> void:
	# Props authored in tools/sjw_map_builder.html: {asset, x, z, yaw_deg, scale}
	var boat_idx := 0
	for raw in props:
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw
		var asset := str(p.get("asset", ""))
		var px := float(p.get("x", 0.0))
		var pz := float(p.get("z", 0.0))
		var yaw := float(p.get("yaw_deg", 0.0))
		var sc := clampf(float(p.get("scale", 1.0)), 0.3, 4.0)
		match asset:
			"lantern_post":
				_place_lantern(px, pz, yaw)
			"crate", "barrel", "keg":
				_prop_spawns.append({"kind": asset, "pos": Vector3(px, sample_ground_height(px, pz) + 0.04, pz), "yaw": yaw})
			"wooden_rowboat":
				var boat := _place_glb_prop(asset, px, pz, yaw, sc, Vector3.ZERO, 0.14)
				_bobbing_boats.append({"node": boat, "base_y": boat.position.y, "phase": float(boat_idx) * 1.9})
				boat_idx += 1
			"bunting_garland":
				_place_glb_prop(asset, px, pz, yaw, sc, Vector3.ZERO, 4.7)
			_:
				if asset in MAP_PROP_GLBS:
					var col := Vector3.ZERO
					match asset:
						"village_stone_well": col = Vector3(1.8, 2.8, 1.8)
						"market_stall": col = Vector3(3.2, 2.5, 1.2)
						"tavern_table_bench": col = Vector3(2.0, 0.9, 1.7)
						"wooden_horse_cart": col = Vector3(1.8, 1.6, 3.0)
						"timber_fence_section": col = Vector3(2.9, 1.2, 0.3)
					_place_glb_prop(asset, px, pz, yaw, sc, col * sc)
	reset_physics_props()


func _spawn_physics_props() -> void:
	# Cluster polished crates, barrels & powder kegs near well & market stalls (>= 4m clear of player spawn)
	var defs := [
		["crate", 14.8, 13.6, 15.0],
		["crate", 14.8, 13.6, 32.0],
		["barrel", 11.2, 13.0, 8.0],
		["barrel", 10.6, 12.4, 48.0],
		["keg", 16.0, 15.6, 0.0],
		["crate", 3.8, 14.2, -18.0],
		["barrel", 0.4, 14.6, 22.0],
		["keg", 1.2, 17.0, 0.0],
		["crate", 18.2, 19.6, 40.0],
		["barrel", 18.8, 18.8, 10.0],
		["keg", 21.4, 10.2, 0.0],
		["crate", 12.6, 22.6, -12.0],
	]
	for idx in range(defs.size()):
		var d: Array = defs[idx]
		var kind: String = d[0]
		var px := float(d[1])
		var pz := float(d[2])
		var extra_y := 0.78 if idx == 1 else 0.04
		var pos := Vector3(px, sample_ground_height(px, pz) + extra_y, pz)
		_prop_spawns.append({"kind": kind, "pos": pos, "yaw": float(d[3])})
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
