class_name Village3DSJWBuilder
extends RefCounted

## Builds real-world current-day Sint-Joris-Weert (Oud-Heverlee, Belgium) from
## cached OpenStreetMap geometry + official Flanders 1m LiDAR DTM elevation
## (res://data/sint_joris_weert_3d.json) using fast batched placeholder meshes:
##   - 180x180 continuous LiDAR terrain ArrayMesh + HeightMapShape3D collider
##   - Stone main roads & dirt/gravel smaller roads draped with sloped skirts
##   - Railway ballast & rails along the Sint-Joris-Weert rail line
##   - Every real OSM building footprint extruded with deep hillside foundations
##     + pitched/hipped placeholder roofs + Sint-Joriskerk tower & spire landmark
##   - MultiMeshInstance3D placeholder trees & Meerdaalwoud forest
##   - Water ponds & interactive physics props near Sint-Jorisplein

const DATA_PATH := "res://data/sint_joris_weert_3d.json"

var loader
var world_root: Node3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var lantern_lights: Array[OmniLight3D] = []
var physics_props: Array[RigidBody3D] = []
var _prop_spawns: Array[Dictionary] = []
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
var _spawn_xz: Vector2 = Vector2(-16.5, 22.0)


func build(parent_root: Node3D, asset_loader) -> void:
	world_root = parent_root
	loader = asset_loader
	lantern_lights.clear()
	physics_props.clear()
	_prop_spawns.clear()

	var data := _load_map_data()
	if data.is_empty():
		push_error("Village3DSJWBuilder: Failed to load %s" % DATA_PATH)
		return

	_setup_lighting_and_sky()
	_build_terrain(data)
	_build_perimeter_bounds()
	_build_roads(data.get("roads", []))
	_build_railways(data.get("railways", []))
	_build_water(data.get("water_polys", []), data.get("waterways", []))
	_build_buildings(data.get("buildings", []))
	_build_trees(data.get("trees", []))
	_spawn_physics_props()
	set_time_mood("afternoon")


func _load_map_data() -> Dictionary:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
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
	var sp = _meta.get("player_spawn_xz", [-16.5, 22.0])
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
	return Vector3(_spawn_xz.x, sample_ground_height(_spawn_xz.x, _spawn_xz.y) + 0.25, _spawn_xz.y)


func get_church_center() -> Vector3:
	var cx := float(_church_info.get("cx", 4.6))
	var cz := float(_church_info.get("cz", -3.8))
	return Vector3(cx, sample_ground_height(cx, cz), cz)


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
	return _meta.duplicate()


func update_ambient_motion(_time_sec: float) -> void:
	pass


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
	env.glow_hdr_threshold = 1.9
	env.fog_enabled = true
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.32
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05

	world_env = WorldEnvironment.new()
	world_env.name = "SJWEnvironment"
	world_env.environment = env
	world_root.add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 180.0
	sun_light.directional_shadow_fade_start = 0.80
	sun_light.shadow_bias = 0.035
	sun_light.shadow_normal_bias = 1.5
	sun_light.shadow_blur = 1.2
	world_root.add_child(sun_light)

	# Subtle warm church-square lantern for night mood readability
	var church_c := get_church_center()
	var sq_light := OmniLight3D.new()
	sq_light.position = Vector3(_spawn_xz.x + 2.0, sample_ground_height(_spawn_xz.x + 2.0, _spawn_xz.y - 3.0) + 4.8, _spawn_xz.y - 3.0)
	sq_light.light_color = Color(1.0, 0.78, 0.46)
	sq_light.omni_range = 34.0
	sq_light.light_energy = 0.6
	world_root.add_child(sq_light)
	lantern_lights.append(sq_light)

	var ch_light := OmniLight3D.new()
	ch_light.position = church_c + Vector3(0.0, 14.0, 0.0)
	ch_light.light_color = Color(1.0, 0.82, 0.52)
	ch_light.omni_range = 42.0
	ch_light.light_energy = 0.4
	world_root.add_child(ch_light)
	lantern_lights.append(ch_light)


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
			env.fog_density = 0.0014
			_set_lantern_energy(2.6)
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
			env.fog_density = 0.0018
			_set_lantern_energy(4.5)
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
			env.fog_density = 0.00085
			_set_lantern_energy(0.6)


func _set_lantern_energy(energy: float) -> void:
	for l in lantern_lights:
		if is_instance_valid(l):
			l.light_energy = energy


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
	var base := Color(0.68, 0.78, 0.50) # Dijle valley meadow
	match ch:
		"1": base = Color(0.42, 0.52, 0.34) # Meerdaalwoud mossy forest floor
		"2": base = Color(0.70, 0.74, 0.56) # Village lawns / gardens
		"3": base = Color(0.78, 0.74, 0.46) # Farmland / arable fields
		"4": base = Color(0.56, 0.68, 0.44) # Park / cemetery green
	var steep := clampf((0.96 - slope_ny) * 3.8, 0.0, 0.45)
	return base.lerp(Color(0.54, 0.48, 0.36), steep)


func _build_terrain(_data: Dictionary) -> void:
	if _grid_w < 2 or _grid_h < 2:
		return
	var step_x := _width_m / float(_grid_w - 1)
	var step_z := _height_m / float(_grid_h - 1)

	# Precompute vertex positions, smooth central-difference normals, and biome colors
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

	# Physics collider matching exact grid heights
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

		# Convert polyline and slightly extend ends for clean junctions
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
				# Top road deck
				_add_tri(buf, prev_le, prev_re, cur_re, road_n, Vector2(0, prev_v), Vector2(u_w, prev_v), Vector2(u_w, v_coord), col)
				_add_tri(buf, prev_le, cur_re, cur_le, road_n, Vector2(0, prev_v), Vector2(u_w, v_coord), Vector2(0, v_coord), col)
				# Left skirt (hides edge gap on steep side-slopes)
				var ln := Vector3(-right.x, 0.35, -right.y)
				var skirt_col := col * 0.72
				_add_tri(buf, prev_ls, prev_le, cur_le, ln, Vector2(-0.2, prev_v), Vector2(0, prev_v), Vector2(0, v_coord), skirt_col)
				_add_tri(buf, prev_ls, cur_le, cur_ls, ln, Vector2(-0.2, prev_v), Vector2(0, v_coord), Vector2(-0.2, v_coord), skirt_col)
				# Right skirt
				var rn := Vector3(right.x, 0.35, right.y)
				_add_tri(buf, prev_re, prev_rs, cur_rs, rn, Vector2(u_w, prev_v), Vector2(u_w + 0.2, prev_v), Vector2(u_w + 0.2, v_coord), skirt_col)
				_add_tri(buf, prev_re, cur_rs, cur_re, rn, Vector2(u_w, prev_v), Vector2(u_w + 0.2, v_coord), Vector2(u_w, v_coord), skirt_col)

			prev_ls = cur_ls
			prev_le = cur_le
			prev_re = cur_re
			prev_rs = cur_rs
			prev_v = v_coord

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
		var prev_bl := Vector3.ZERO
		var prev_br := Vector3.ZERO
		var prev_l1 := Vector3.ZERO
		var prev_l2 := Vector3.ZERO
		var prev_r1 := Vector3.ZERO
		var prev_r2 := Vector3.ZERO
		for i in range(pts_raw.size()):
			var p := Vector2(float(pts_raw[i][0]), float(pts_raw[i][1]))
			var tang := Vector2.ZERO
			if i == 0:
				tang = Vector2(float(pts_raw[1][0]), float(pts_raw[1][1])) - p
			else:
				tang = p - Vector2(float(pts_raw[i - 1][0]), float(pts_raw[i - 1][1]))
			if tang.length_squared() < 1e-6:
				tang = Vector2(1, 0)
			else:
				tang = tang.normalized()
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
			prev_bl = bl; prev_br = br
			prev_l1 = l1; prev_l2 = l2
			prev_r1 = r1; prev_r2 = r2

	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true
	bmat.vertex_color_is_srgb = true
	bmat.roughness = 0.96
	_commit_buf(ballast_buf, "SJW_Railway_Ballast", bmat, false)

	var rmat := StandardMaterial3D.new()
	rmat.vertex_color_use_as_albedo = true
	rmat.vertex_color_is_srgb = true
	rmat.metallic = 0.72
	rmat.roughness = 0.38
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
			var px := float(p[0])
			var pz := float(p[1])
			pts2.append(Vector2(px, pz))
			min_y = minf(min_y, sample_ground_height(px, pz))
		var wy := min_y + 0.14
		var tris := Geometry2D.triangulate_polygon(pts2)
		var col := Color(0.16, 0.34, 0.38)
		for k in range(0, tris.size(), 3):
			var p0 := pts2[tris[k]]
			var p1 := pts2[tris[k + 1]]
			var p2 := pts2[tris[k + 2]]
			_add_tri(
				buf,
				Vector3(p0.x, wy, p0.y),
				Vector3(p1.x, wy, p1.y),
				Vector3(p2.x, wy, p2.y),
				Vector3.UP,
				Vector2(p0.x * 0.1, p0.y * 0.1),
				Vector2(p1.x * 0.1, p1.y * 0.1),
				Vector2(p2.x * 0.1, p2.y * 0.1),
				col
			)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.16, 0.34, 0.38, 0.86)
	wmat.roughness = 0.14
	wmat.metallic = 0.25
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_commit_buf(buf, "SJW_Water", wmat, false)


func _building_colors(kind: String, bid: int) -> Dictionary:
	var h := absi(bid) % 5
	match kind:
		"church":
			return {"wall": Color(0.84, 0.80, 0.72), "roof": Color(0.24, 0.27, 0.33)}
		"public":
			return {"wall": Color(0.80, 0.75, 0.66), "roof": Color(0.28, 0.31, 0.36)}
		"station":
			return {"wall": Color(0.76, 0.48, 0.38), "roof": Color(0.26, 0.28, 0.32)}
		"apartments":
			return {"wall": Color(0.74, 0.68, 0.60), "roof": Color(0.30, 0.30, 0.33)}
		"farm":
			return {"wall": Color(0.68, 0.48, 0.38), "roof": Color(0.50, 0.26, 0.18)}
		"outbuilding":
			return {"wall": Color(0.62, 0.58, 0.52), "roof": Color(0.34, 0.35, 0.36)}
		_:
			var wall_pal := [
				Color(0.86, 0.78, 0.66),
				Color(0.78, 0.56, 0.46),
				Color(0.82, 0.72, 0.58),
				Color(0.74, 0.50, 0.40),
				Color(0.84, 0.80, 0.74),
			]
			var roof_pal := [
				Color(0.62, 0.30, 0.20),
				Color(0.54, 0.26, 0.18),
				Color(0.32, 0.34, 0.38),
				Color(0.58, 0.32, 0.20),
				Color(0.46, 0.28, 0.22),
			]
			return {"wall": wall_pal[h], "roof": roof_pal[(h + 1) % 5]}


func _add_box_prism(buf: Dictionary, center: Vector3, sx: float, sy: float, sz: float, col: Color, col_faces: PackedVector3Array) -> void:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var y0 := center.y
	var y1 := center.y + sy
	var b0 := Vector3(center.x - hx, y0, center.z - hz)
	var b1 := Vector3(center.x + hx, y0, center.z - hz)
	var b2 := Vector3(center.x + hx, y0, center.z + hz)
	var b3 := Vector3(center.x - hx, y0, center.z + hz)
	var t0 := Vector3(b0.x, y1, b0.z)
	var t1 := Vector3(b1.x, y1, b1.z)
	var t2 := Vector3(b2.x, y1, b2.z)
	var t3 := Vector3(b3.x, y1, b3.z)
	var sides := [
		[b0, b1, t1, t0, Vector3(0, 0, -1)],
		[b1, b2, t2, t1, Vector3(1, 0, 0)],
		[b2, b3, t3, t2, Vector3(0, 0, 1)],
		[b3, b0, t0, t3, Vector3(-1, 0, 0)],
	]
	for s in sides:
		var q0: Vector3 = s[0]; var q1: Vector3 = s[1]; var q2: Vector3 = s[2]; var q3: Vector3 = s[3]
		var nn: Vector3 = s[4]
		_add_tri(buf, q0, q1, q2, nn, Vector2(0, sy * 0.25), Vector2(sx * 0.25, sy * 0.25), Vector2(sx * 0.25, 0), col)
		_add_tri(buf, q0, q2, q3, nn, Vector2(0, sy * 0.25), Vector2(sx * 0.25, 0), Vector2(0, 0), col)
		col_faces.append(q0); col_faces.append(q2); col_faces.append(q1)
		col_faces.append(q0); col_faces.append(q3); col_faces.append(q2)


func _build_buildings(buildings: Array) -> void:
	var wall_buf := _new_buf()
	var roof_buf := _new_buf()
	var church_wall_buf := _new_buf()
	var col_faces := PackedVector3Array()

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
		var min_y := 9999.0
		var max_y := -9999.0
		var cx := 0.0
		var cz := 0.0
		for p in pts_raw:
			var px := float(p[0])
			var pz := float(p[1])
			pts2.append(Vector2(px, pz))
			var gy := sample_ground_height(px, pz)
			min_y = minf(min_y, gy)
			max_y = maxf(max_y, gy)
			cx += px
			cz += pz
		cx /= float(pts2.size())
		cz /= float(pts2.size())
		var cy := sample_ground_height(cx, cz)
		min_y = minf(min_y, cy)
		max_y = maxf(max_y, cy)

		var base_y := min_y - 2.8  # Deep foundation skirt so zero buildings ever float on steep slopes!
		var eave_y := max_y + wall_h
		var colors := _building_colors(kind, bid)
		var w_col: Color = colors["wall"]
		var r_col: Color = colors["roof"]
		var plinth_col := w_col * 0.62
		var target_wall_buf := church_wall_buf if kind == "church" else wall_buf

		var n_pts := pts2.size()
		for i in range(n_pts):
			var p0 := pts2[i]
			var p1 := pts2[(i + 1) % n_pts]
			var edge := p1 - p0
			var elen := edge.length()
			if elen < 0.05:
				continue
			# Compute outward horizontal normal for CCW ring in (x, z)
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

			# Slightly darker foundation below grade
			var is_tall_slope := (max_y - min_y) > 0.7
			var use_col := plinth_col if (is_tall_slope and kind != "church") else w_col
			_add_tri(target_wall_buf, v_b0, v_b1, v_t1, out_n, Vector2(0, v1), Vector2(u1, v1), Vector2(u1, 0), use_col)
			_add_tri(target_wall_buf, v_b0, v_t1, v_t0, out_n, Vector2(0, v1), Vector2(u1, 0), Vector2(0, 0), use_col)

			# Physics collider wall face
			col_faces.append(v_b0); col_faces.append(v_t1); col_faces.append(v_b1)
			col_faces.append(v_b0); col_faces.append(v_t0); col_faces.append(v_t1)

		# Roof generation (clean pitched/hipped ridge for rectangles, hipped pyramid for small convex, flat fallback otherwise)
		if kind == "outbuilding" or roof_h < 0.9:
			var tris := Geometry2D.triangulate_polygon(pts2)
			for k in range(0, tris.size(), 3):
				var a2 := pts2[tris[k]]
				var b2 := pts2[tris[k + 1]]
				var c2 := pts2[tris[k + 2]]
				_add_tri(roof_buf, Vector3(a2.x, eave_y + 0.14, a2.y), Vector3(b2.x, eave_y + 0.14, b2.y), Vector3(c2.x, eave_y + 0.14, c2.y), Vector3.UP, a2 * 0.25, b2 * 0.25, c2 * 0.25, r_col)
		elif n_pts == 4:
			var e01 := pts2[0].distance_to(pts2[1])
			var e12 := pts2[1].distance_to(pts2[2])
			var p_a: Vector2; var p_b: Vector2; var p_c: Vector2; var p_d: Vector2
			if e01 >= e12:
				# Long edges are 0-1 and 2-3
				p_a = pts2[0]; p_b = pts2[1]; p_c = pts2[2]; p_d = pts2[3]
			else:
				p_a = pts2[1]; p_b = pts2[2]; p_c = pts2[3]; p_d = pts2[0]
			var end_ad := (p_a + p_d) * 0.5
			var end_bc := (p_b + p_c) * 0.5
			var r0_2 := end_ad.lerp(end_bc, 0.22)
			var r1_2 := end_bc.lerp(end_ad, 0.22)
			var ry := eave_y + roof_h
			var va := Vector3(p_a.x, eave_y, p_a.y)
			var vb := Vector3(p_b.x, eave_y, p_b.y)
			var vc := Vector3(p_c.x, eave_y, p_c.y)
			var vd := Vector3(p_d.x, eave_y, p_d.y)
			var r0 := Vector3(r0_2.x, ry, r0_2.y)
			var r1 := Vector3(r1_2.x, ry, r1_2.y)
			var side1_n := (vb - va).cross(r0 - va)
			if side1_n.y < 0.0: side1_n = -side1_n
			var side2_n := (vd - vc).cross(r1 - vc)
			if side2_n.y < 0.0: side2_n = -side2_n
			var end1_n := (va - vd).cross(r0 - vd)
			if end1_n.y < 0.0: end1_n = -end1_n
			var end2_n := (vc - vb).cross(r1 - vb)
			if end2_n.y < 0.0: end2_n = -end2_n
			_add_tri(roof_buf, va, vb, r1, side1_n, Vector2(0, 0), Vector2(2, 0), Vector2(1.5, 1), r_col)
			_add_tri(roof_buf, va, r1, r0, side1_n, Vector2(0, 0), Vector2(1.5, 1), Vector2(0.5, 1), r_col)
			_add_tri(roof_buf, vc, vd, r0, side2_n, Vector2(0, 0), Vector2(2, 0), Vector2(1.5, 1), r_col)
			_add_tri(roof_buf, vc, r0, r1, side2_n, Vector2(0, 0), Vector2(1.5, 1), Vector2(0.5, 1), r_col)
			_add_tri(roof_buf, vd, va, r0, end1_n, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), r_col * 0.92)
			_add_tri(roof_buf, vb, vc, r1, end2_n, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), r_col * 0.92)
		elif n_pts <= 8 and Geometry2D.is_point_in_polygon(Vector2(cx, cz), pts2):
			var apex := Vector3(cx, eave_y + roof_h, cz)
			for i in range(n_pts):
				var p0 := pts2[i]
				var p1 := pts2[(i + 1) % n_pts]
				var v0 := Vector3(p0.x, eave_y, p0.y)
				var v1 := Vector3(p1.x, eave_y, p1.y)
				var rn := (v1 - v0).cross(apex - v0)
				if rn.y < 0.0: rn = -rn
				_add_tri(roof_buf, v0, v1, apex, rn, Vector2(0, 0), Vector2(1.2, 0), Vector2(0.6, 1.0), r_col)
		else:
			var tris := Geometry2D.triangulate_polygon(pts2)
			for k in range(0, tris.size(), 3):
				var a2 := pts2[tris[k]]
				var b2 := pts2[tris[k + 1]]
				var c2 := pts2[tris[k + 2]]
				var ry := eave_y + 0.16
				_add_tri(roof_buf, Vector3(a2.x, ry, a2.y), Vector3(b2.x, ry, b2.y), Vector3(c2.x, ry, c2.y), Vector3.UP, a2 * 0.25, b2 * 0.25, c2 * 0.25, r_col)
			# For Sint-Joriskerk, add a pitched nave roof centered over the main body so it closes flush onto the walls!
			if kind == "church":
				var na_x0 := -12.0; var na_x1 := 14.0
				var na_z0 := -6.6; var na_z1 := 6.6
				var ry0 := eave_y + 0.0
				var ry1 := eave_y + roof_h
				var v0 := Vector3(na_x0, ry0, na_z0); var v1 := Vector3(na_x1, ry0, na_z0)
				var v2 := Vector3(na_x1, ry0, na_z1); var v3 := Vector3(na_x0, ry0, na_z1)
				var r0 := Vector3(na_x0 + 1.5, ry1, 0.0); var r1 := Vector3(na_x1 - 2.2, ry1, 0.0)
				var sn_n := (v1 - v0).cross(r0 - v0)
				if sn_n.y < 0.0: sn_n = -sn_n
				var sn_s := (v3 - v2).cross(r1 - v2)
				if sn_s.y < 0.0: sn_s = -sn_s
				var sn_e := (v2 - v1).cross(r1 - v1)
				if sn_e.y < 0.0: sn_e = -sn_e
				var sn_w := (v0 - v3).cross(r0 - v3)
				if sn_w.y < 0.0: sn_w = -sn_w
				_add_tri(roof_buf, v0, v1, r1, sn_n, Vector2(0, 0), Vector2(3, 0), Vector2(2.6, 1.2), r_col)
				_add_tri(roof_buf, v0, r1, r0, sn_n, Vector2(0, 0), Vector2(2.6, 1.2), Vector2(0.4, 1.2), r_col)
				_add_tri(roof_buf, v2, v3, r0, sn_s, Vector2(0, 0), Vector2(3, 0), Vector2(2.6, 1.2), r_col)
				_add_tri(roof_buf, v2, r0, r1, sn_s, Vector2(0, 0), Vector2(2.6, 1.2), Vector2(0.4, 1.2), r_col)
				_add_tri(roof_buf, v1, v2, r1, sn_e, Vector2(0, 0), Vector2(1.5, 0), Vector2(0.75, 1.2), r_col * 0.90)
				_add_tri(roof_buf, v3, v0, r0, sn_w, Vector2(0, 0), Vector2(1.5, 0), Vector2(0.75, 1.2), r_col * 0.90)

		# Distinctive placeholder bell tower & spire for Sint-Joriskerk!
		if kind == "church":
			var tx := -12.0
			var tz := 0.0
			var tower_base_y := min_y - 2.5
			var tower_top_y := max_y + 22.0
			var tower_h := tower_top_y - tower_base_y
			_add_box_prism(church_wall_buf, Vector3(tx, tower_base_y, tz), 6.2, tower_h, 6.2, Color(0.86, 0.82, 0.74), col_faces)
			# Pointed octagonal/pyramidal dark-slate spire
			var spire_base := tower_top_y - 0.15
			var spire_tip := Vector3(tx, tower_top_y + 13.5, tz)
			var sr := 3.45
			var ring: Array[Vector3] = []
			for k in range(8):
				var ang := float(k) * (TAU / 8.0) + (PI / 8.0)
				ring.append(Vector3(tx + cos(ang) * sr, spire_base, tz + sin(ang) * sr))
			for k in range(8):
				var q0 := ring[k]
				var q1 := ring[(k + 1) % 8]
				var sn := (q1 - q0).cross(spire_tip - q0)
				if sn.y < 0.0: sn = -sn
				_add_tri(roof_buf, q0, q1, spire_tip, sn, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 2.0), Color(0.20, 0.23, 0.30))

			# Small golden finial cross atop spire
			var cross_mi := MeshInstance3D.new()
			cross_mi.name = "SJW_ChurchCross"
			var cm := BoxMesh.new()
			cm.size = Vector3(0.22, 2.2, 0.22)
			cross_mi.mesh = cm
			cross_mi.position = spire_tip + Vector3(0.0, 0.9, 0.0)
			var gmat := StandardMaterial3D.new()
			gmat.albedo_color = Color(0.95, 0.78, 0.32)
			gmat.metallic = 0.85
			gmat.roughness = 0.25
			cross_mi.material_override = gmat
			world_root.add_child(cross_mi)

			var cross_bar := MeshInstance3D.new()
			var cbm := BoxMesh.new()
			cbm.size = Vector3(1.25, 0.20, 0.20)
			cross_bar.mesh = cbm
			cross_bar.position = spire_tip + Vector3(0.0, 1.3, 0.0)
			cross_bar.material_override = gmat
			world_root.add_child(cross_bar)

	# Wait—also verify building wall normals don't flip when polygon winding varies; add a clean double-sided flag only for church roof/walls if needed.
	var wall_mat: StandardMaterial3D = loader.make_pbr_material("brick_flemish", Vector3(1, 1, 1), 0.88, 0.65)
	wall_mat.vertex_color_use_as_albedo = true
	wall_mat.vertex_color_is_srgb = true
	_commit_buf(wall_buf, "SJW_Buildings_Walls", wall_mat, true)

	var church_mat: StandardMaterial3D = loader.make_pbr_material("stone_masonry", Vector3(1, 1, 1), 0.82, 0.95)
	church_mat.vertex_color_use_as_albedo = true
	church_mat.vertex_color_is_srgb = true
	church_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_buf(church_wall_buf, "SJW_Church_Walls", church_mat, true)

	var roof_mat := StandardMaterial3D.new()
	roof_mat.vertex_color_use_as_albedo = true
	roof_mat.vertex_color_is_srgb = true
	roof_mat.roughness = 0.86
	roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit_buf(roof_buf, "SJW_Buildings_Roofs", roof_mat, true)

	if not col_faces.is_empty():
		var sb := StaticBody3D.new()
		sb.name = "SJW_BuildingsCollider"
		var cs := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		cs.shape = shape
		sb.add_child(cs)
		world_root.add_child(sb)


func _build_trees(trees: Array) -> void:
	if trees.is_empty():
		return
	var count := trees.size()

	# Placeholder trunk mesh (tapered 6-sided cylinder, base at y=0)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.30
	trunk_mesh.height = 3.4
	trunk_mesh.radial_segments = 6
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.30, 0.21, 0.14)
	trunk_mat.roughness = 0.94
	trunk_mesh.material = trunk_mat

	# Placeholder layered low-poly foliage crown (3 slightly offset blobs combined into a single simple cone/sphere cluster)
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 2.45
	canopy_mesh.height = 4.5
	canopy_mesh.radial_segments = 7
	canopy_mesh.rings = 5
	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.vertex_color_use_as_albedo = true
	canopy_mat.vertex_color_is_srgb = true
	canopy_mat.roughness = 0.90
	canopy_mat.albedo_color = Color(0.92, 0.94, 0.90) # Multiplied by per-instance MultiMesh color!
	canopy_mesh.material = canopy_mat

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.instance_count = count
	trunk_mm.mesh = trunk_mesh

	var canopy_mm := MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.use_colors = true
	canopy_mm.instance_count = count
	canopy_mm.mesh = canopy_mesh

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260417
	var greens := [
		Color(0.24, 0.38, 0.18),
		Color(0.29, 0.43, 0.20),
		Color(0.20, 0.33, 0.17),
		Color(0.34, 0.44, 0.21),
		Color(0.26, 0.36, 0.16),
	]

	for i in range(count):
		var t_raw = trees[i]
		var tx := float(t_raw[0])
		var tz := float(t_raw[1])
		var sc := float(t_raw[2]) if t_raw.size() >= 3 else 1.0
		var gy := sample_ground_height(tx, tz) - 0.30
		var yaw := rng.randf() * TAU
		var basis_t := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.25), sc))
		trunk_mm.set_instance_transform(i, Transform3D(basis_t, Vector3(tx, gy + 1.6 * sc, tz)))

		var cs_y := sc * rng.randf_range(0.92, 1.30)
		var basis_c := Basis(Vector3.UP, yaw).scaled(Vector3(sc * rng.randf_range(0.88, 1.22), cs_y, sc * rng.randf_range(0.88, 1.22)))
		canopy_mm.set_instance_transform(i, Transform3D(basis_c, Vector3(tx, gy + 4.4 * sc, tz)))
		canopy_mm.set_instance_color(i, greens[rng.randi() % greens.size()])

	var t_inst := MultiMeshInstance3D.new()
	t_inst.name = "SJW_Trees_Trunks"
	t_inst.multimesh = trunk_mm
	t_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world_root.add_child(t_inst)

	var c_inst := MultiMeshInstance3D.new()
	c_inst.name = "SJW_Trees_Canopies"
	c_inst.multimesh = canopy_mm
	c_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world_root.add_child(c_inst)


func _spawn_physics_props() -> void:
	# Cluster a small set of interactive crates/barrels/powder kegs right by Sint-Jorisplein spawn
	var bx := _spawn_xz.x + 4.5
	var bz := _spawn_xz.y - 4.0
	var defs := [
		["crate", Vector3(bx, 0, bz)],
		["crate", Vector3(bx + 0.9, 0, bz + 0.2)],
		["crate", Vector3(bx + 0.4, 0, bz + 0.9)],
		["barrel", Vector3(bx + 2.2, 0, bz - 0.5)],
		["barrel", Vector3(bx + 2.9, 0, bz + 0.1)],
		["keg", Vector3(bx - 1.4, 0, bz + 1.2)],
		["keg", Vector3(bx + 3.6, 0, bz - 1.1)],
		["crate", Vector3(bx - 2.6, 0, bz - 1.5)],
		["barrel", Vector3(bx - 3.3, 0, bz - 0.8)],
		["crate", Vector3(bx + 1.2, 0, bz + 2.6)],
	]
	for d in defs:
		var kind: String = d[0]
		var xz: Vector3 = d[1]
		var pos := Vector3(xz.x, sample_ground_height(xz.x, xz.z) + 0.65, xz.z)
		_prop_spawns.append({"kind": kind, "pos": pos})
		_create_physics_prop(kind, pos)


func _create_physics_prop(kind: String, pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = "SJWProp_%s_%d" % [kind, physics_props.size()]
	rb.position = pos
	rb.mass = 18.0 if kind == "barrel" else (12.0 if kind == "keg" else 14.0)
	rb.set_meta("prop_kind", kind)
	rb.set_meta("explosive", kind == "keg")

	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	if kind == "barrel" or kind == "keg":
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.34 if kind == "barrel" else 0.28
		cyl.height = 0.86 if kind == "barrel" else 0.68
		cs.shape = cyl
		var cm := CylinderMesh.new()
		cm.top_radius = cyl.radius
		cm.bottom_radius = cyl.radius
		cm.height = cyl.height
		mi.mesh = cm
		mat.albedo_color = Color(0.56, 0.14, 0.12) if kind == "keg" else Color(0.46, 0.32, 0.18)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(0.76, 0.72, 0.76)
		cs.shape = box
		var bm := BoxMesh.new()
		bm.size = box.size
		mi.mesh = bm
		mat.albedo_color = Color(0.60, 0.44, 0.26)
	mat.roughness = 0.82
	mi.material_override = mat
	rb.add_child(cs)
	rb.add_child(mi)
	world_root.add_child(rb)
	physics_props.append(rb)
	return rb


func reset_physics_props() -> void:
	for p in physics_props:
		if is_instance_valid(p):
			p.queue_free()
	physics_props.clear()
	for sp in _prop_spawns:
		_create_physics_prop(sp["kind"], sp["pos"])
