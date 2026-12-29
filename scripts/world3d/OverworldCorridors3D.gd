class_name OverworldCorridors3D
extends Node3D

## Continuous GTA-style open-world countryside connecting all 4 playable 3D districts
## into ONE unbroken 1.6km medieval Flemish landscape (metric: 1 unit = 1m):
##   - Port of Bruges   : origin (-560, 0, 0), world X [-584..-514], Z [-38..+38]
##   - Ghent City       : origin (-200, 0, 0), world X [-340..-60],  Z [-140..+140]
##   - Brabant Fens     : origin (+320, 0, 0), world X [+128..+512], Z [-192..+192]
##   - Heverlee Valley  : origin (+820, 0, 0), world X [+668..+972], Z [-152..+152]

const GhentMath := preload("res://scripts/world3d/GhentTerrainMath3D.gd")
const BrabantMath := preload("res://scripts/world3d/BrabantTerrainMath3D.gd")
const SeamlessGrassShader := preload("res://assets/shaders/foliage/seamless_grass.gdshader")

const WATER_Y := -0.48
const WORLD_Z_HALF := 220.0
const VAART_HALF_WIDTH := 9.2

# Continuous navigable Flanders Shipping Canal ("Vaart") polyline across south aprons & corridors
# Links Bruges Zwin (-576, 38) -> Corridor A Canal (-428, 164) -> Ghent Leie (-200, 142) ->
# Corridor B Brook (+35, 174) -> Brabant Reed-Fens River (+235, 192)
const VAART_MAIN_PTS: Array[Vector2] = [
	Vector2(-576.0, 36.0),
	Vector2(-570.0, 96.0),
	Vector2(-548.0, 144.0),
	Vector2(-504.0, 162.0),
	Vector2(-428.0, 164.0),
	Vector2(-320.0, 164.0),
	Vector2(-200.0, 164.0),
	Vector2(-68.0, 166.0),
	Vector2(35.0, 176.0),
	Vector2(138.0, 206.0),
	Vector2(235.0, 207.0),
]

# District world footprints
const BRUGES_ORIGIN := Vector3(-560.0, 0.0, 0.0)
const GHENT_ORIGIN := Vector3(-200.0, 0.0, 0.0)
const BRABANT_ORIGIN := Vector3(320.0, 0.0, 0.0)
const HEVERLEE_ORIGIN := Vector3(820.0, 0.0, 0.0)

var _loader = null
var _mat_cache: Dictionary = {}
var _terrain_shader_mat: ShaderMaterial = null
var _water_shader_mat: ShaderMaterial = null
var _reed_shader_mat: ShaderMaterial = null
var _proxies: Dictionary = {}
var _proxy_sails: Array[Node3D] = []
var story_hotspots: Array[Dictionary] = []
var _corridor_ash_clues: Array[Dictionary] = []
var _ash_ember_nodes: Array[Node3D] = []


func build(asset_loader) -> void:
	_loader = asset_loader
	name = "OverworldCorridors3D"
	_proxies.clear()
	_proxy_sails.clear()
	story_hotspots.clear()
	_corridor_ash_clues.clear()
	_ash_ember_nodes.clear()

	_terrain_shader_mat = _make_corridor_terrain_shader()

	var terrain_root := Node3D.new()
	terrain_root.name = "CorridorTerrains"
	add_child(terrain_root)

	# 1. Three scenic countryside corridor strips seamlessly bridging all 4 districts (exact butt seams, zero overlap!)
	_build_corridor_mesh(terrain_root, "CorridorA_BrugesGhent", -514.0, -342.0, -WORLD_Z_HALF, WORLD_Z_HALF, 44, 52)
	_build_corridor_mesh(terrain_root, "CorridorB_GhentBrabant", -58.0, 122.0, -WORLD_Z_HALF, WORLD_Z_HALF, 48, 52)
	_build_corridor_mesh(terrain_root, "CorridorC_BrabantHeverlee", 518.0, 658.0, -WORLD_Z_HALF, WORLD_Z_HALF, 40, 52)

	# Continuous meadow aprons flanking Bruges, Ghent, Brabant, and Heverlee to ±220m Z
	_build_corridor_mesh(terrain_root, "BrugesApron_North", -584.0, -514.0, -WORLD_Z_HALF, -38.0, 18, 28)
	_build_corridor_mesh(terrain_root, "BrugesApron_South", -584.0, -514.0, 38.0, WORLD_Z_HALF, 24, 34)
	_build_corridor_mesh(terrain_root, "GhentApron_North", -342.0, -58.0, -WORLD_Z_HALF, -142.0, 36, 16)
	_build_corridor_mesh(terrain_root, "GhentApron_South", -342.0, -58.0, 142.0, WORLD_Z_HALF, 44, 24)
	_build_corridor_mesh(terrain_root, "BrabantApron_North", 122.0, 518.0, -WORLD_Z_HALF, -198.0, 40, 10)
	_build_corridor_mesh(terrain_root, "BrabantApron_South", 122.0, 518.0, 198.0, WORLD_Z_HALF, 44, 14)
	_build_corridor_mesh(terrain_root, "HeverleeApron_North", 658.0, 982.0, -WORLD_Z_HALF, -162.0, 32, 16)
	_build_corridor_mesh(terrain_root, "HeverleeApron_South", 658.0, 982.0, 162.0, WORLD_Z_HALF, 32, 16)
	# Subtle east border meadow closing Heverlee to world bound x = +995
	_build_corridor_mesh(terrain_root, "HeverleeApron_East", 982.0, 1004.0, -WORLD_Z_HALF, WORLD_Z_HALF, 10, 40)

	# 2. Unified North Sea, Flanders drainage-canal & Shipping Vaart animated water planes
	_build_overworld_water()

	# 2b. Swaying bankside reed/cattail clusters & water lilies along Corridor A/B canals & Shipping Vaart
	_build_corridor_water_reeds_and_lilies()

	# 3. Scenic corridor landmarks, culvert bridges, trees, shrines, carts, fences & mileposts
	var props_root := Node3D.new()
	props_root.name = "CorridorScenery"
	add_child(props_root)
	_populate_corridor_a_scenery(props_root)
	_populate_corridor_b_scenery(props_root)
	_populate_corridor_c_scenery(props_root)
	_populate_bruges_apron_scenery(props_root)

	# 4. Unified outer Kingdom perimeter bounds (1,605m x 480m — ZERO walls between districts!)
	_build_kingdom_world_bounds()

	# 5. Unified Grand Kingdom Flanders Horizon Ring + distant spires
	_build_flanders_horizon_ring()

	# 6. Four lightweight distant district skyline proxies
	_build_district_proxies()


func set_district_streamed(region_id: String, is_streamed: bool) -> void:
	if _proxies.has(region_id):
		var proxy: Node3D = _proxies[region_id] as Node3D
		if proxy != null and is_instance_valid(proxy):
			proxy.visible = not is_streamed


func update_ambient_motion(time_sec: float) -> void:
	if _water_shader_mat != null:
		_water_shader_mat.set_shader_parameter("time_sec", time_sec)
	if _mat_cache.has("vaart_water_mat"):
		(_mat_cache["vaart_water_mat"] as ShaderMaterial).set_shader_parameter("time_sec", time_sec)
	for i in range(_proxy_sails.size()):
		var sails: Node3D = _proxy_sails[i]
		if sails != null and is_instance_valid(sails):
			sails.rotation.z = time_sec * (0.48 + float(i) * 0.09)
	for i in range(_ash_ember_nodes.size()):
		var em: Node3D = _ash_ember_nodes[i]
		if em != null and is_instance_valid(em):
			var pulse := 0.88 + 0.16 * sin(time_sec * 2.6 + float(i) * 1.3)
			em.scale = Vector3(pulse, pulse, pulse)


func update_water_wake(pos: Vector3, vel: Vector3, active: bool, splash_pulse: float = 0.0) -> void:
	var mats: Array[ShaderMaterial] = []
	if _water_shader_mat != null:
		mats.append(_water_shader_mat)
	if _mat_cache.has("vaart_water_mat"):
		mats.append(_mat_cache["vaart_water_mat"] as ShaderMaterial)
	for sm in mats:
		sm.set_shader_parameter("swimmer_pos", pos)
		sm.set_shader_parameter("swimmer_vel", Vector2(vel.x, vel.z))
		sm.set_shader_parameter("swimmer_in_water", 1.0 if active else 0.0)
		sm.set_shader_parameter("swimmer_splash_t", clampf(splash_pulse, 0.0, 1.0))


func sample_corridor_water_current(world_pos: Vector3) -> Vector3:
	var wx := world_pos.x
	var wz := world_pos.z
	if vaart_signed_dist(wx, wz) < 2.5:
		# Flanders Shipping Canal flows steadily westward toward Bruges Zwin Estuary
		if wx < -550.0 and wz < 130.0:
			return Vector3(-0.22, 0.0, -0.78)
		return Vector3(-0.82, 0.0, 0.0)
	# Corridor A Drainage Canal flows south into the Vaart
	if absf(wx - (-428.0 + 5.5 * sin(wz * 0.018))) < 10.5:
		return Vector3(0.08 * cos(wz * 0.018), 0.0, 0.95)
	# Corridor B Meadow Brook flows south into the Vaart
	if absf(wx - (35.0 + 6.5 * cos(wz * 0.015))) < 8.5:
		return Vector3(-0.08 * sin(wz * 0.015), 0.0, 1.05)
	return Vector3.ZERO


func update_foliage_actors(player_pos: Vector3, dragon_pos: Vector3, dragon_scale: float) -> void:
	if _reed_shader_mat == null:
		return
	_reed_shader_mat.set_shader_parameter("u_player_pos", player_pos)
	_reed_shader_mat.set_shader_parameter("u_dragon_pos", dragon_pos)
	_reed_shader_mat.set_shader_parameter("u_dragon_radius", clampf(1.85 * dragon_scale, 1.8, 5.5))


static func _sd_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / maxf(ba.dot(ba), 0.0001), 0.0, 1.0)
	return (pa - ba * h).length()


func vaart_signed_dist(wx: float, wz: float) -> float:
	if wz < 24.0 or wx < -592.0 or wx > 260.0:
		return 999.0
	var p := Vector2(wx, wz)
	var best := 999.0
	for i in range(VAART_MAIN_PTS.size() - 1):
		var d := _sd_seg_2d(p, VAART_MAIN_PTS[i], VAART_MAIN_PTS[i + 1])
		if d < best:
			best = d
	# Short north feeder spurs linking Ghent River Leie (-200, 140..164) & Brabant River (+235, 190..207)
	best = minf(best, _sd_seg_2d(p, Vector2(-200.0, 140.0), Vector2(-200.0, 164.0)))
	best = minf(best, _sd_seg_2d(p, Vector2(234.6, 190.0), Vector2(235.0, 207.0)))
	return best - VAART_HALF_WIDTH


func _carve_vaart(wx: float, wz: float, h: float) -> float:
	var vd := vaart_signed_dist(wx, wz)
	if vd < 4.8:
		var vt := smoothstep(-1.4, 4.8, vd)
		return lerpf(-1.95, h, vt)
	return h


func get_story_hotspots() -> Array[Dictionary]:
	return story_hotspots


func get_ash_clues() -> Array[Dictionary]:
	return _corridor_ash_clues


func sample_corridor_surface(world_pos: Vector3) -> String:
	var wx: float = world_pos.x
	var wz: float = world_pos.z
	var rd: float = _road_distance(wx, wz)
	if rd < 2.2:
		return "cobble"
	if rd < 4.4:
		return "dirt"
	return "grass"


func sample_corridor_ground_y(wx: float, wz: float) -> float:
	# West of Bruges harbor edge drops cleanly into the Zwin Estuary / North Sea
	if wx < -584.0:
		return -2.20

	# Corridor A: Bruges (-514) <-> Ghent (-342)
	if wx >= -514.0 and wx <= -342.0:
		var t := clampf((wx + 514.0) / 172.0, 0.0, 1.0)
		var h_w := 0.0
		var h_e := _sample_ghent_seam_y(-142.0, wz)
		var base := lerpf(h_w, h_e, smoothstep(0.0, 1.0, t))
		var rd := _corridor_a_road_dist(wx, wz)
		var road_mask := smoothstep(4.2, 24.0, rd)
		var hill := _flanders_pasture_hills(wx, wz) * road_mask * sin(t * PI)
		var h := base + hill
		# Keep roadbed softly crowned around +0.55m across the polder flats
		var crown_w := (1.0 - smoothstep(1.8, 7.0, rd)) * sin(t * PI) * 0.72
		h = lerpf(h, lerpf(h_w, h_e, t) + 0.35, crown_w)
		# Flanders drainage canal cutting cleanly under the culvert bridge at wx = -428
		var canal_d := absf(wx - (-428.0 + 5.5 * sin(wz * 0.018))) - 7.5
		if canal_d < 4.5:
			var ct := smoothstep(-1.5, 4.5, canal_d)
			h = lerpf(-1.85, h, ct)
		return _carve_vaart(wx, wz, h)

	# Corridor B: Ghent (-58) <-> Brabant (+122)
	if wx >= -58.0 and wx <= 122.0:
		var t := clampf((wx + 58.0) / 180.0, 0.0, 1.0)
		var h_w := _sample_ghent_seam_y(142.0, wz)
		var h_e := _sample_brabant_seam_y(-198.0, wz)
		var base := lerpf(h_w, h_e, smoothstep(0.0, 1.0, t))
		var rd := _corridor_b_road_dist(wx, wz)
		var road_mask := smoothstep(4.5, 26.0, rd)
		var hill := _flanders_pasture_hills(wx, wz) * road_mask * sin(t * PI)
		var h := base + hill
		var crown_w := (1.0 - smoothstep(1.8, 7.5, rd)) * sin(t * PI) * 0.55
		h = lerpf(h, lerpf(h_w, h_e, t) + 0.22, crown_w)
		# Meadow brook cutting under the stone brook culvert at wx = +35
		var brook_d := absf(wx - (35.0 + 6.5 * cos(wz * 0.015))) - 5.5
		if brook_d < 4.0:
			var bt := smoothstep(-1.2, 4.0, brook_d)
			h = lerpf(-1.55, h, bt)
		return _carve_vaart(wx, wz, h)

	# Corridor C: Brabant (+518) <-> Heverlee (+668)
	if wx >= 518.0 and wx <= 668.0:
		var t := clampf((wx - 518.0) / 150.0, 0.0, 1.0)
		var h_w := _sample_brabant_seam_y(198.0, wz)
		var h_e := _sample_heverlee_seam_y(-152.0, wz)
		var base := lerpf(h_w, h_e, smoothstep(0.0, 1.0, t))
		var rd := _corridor_c_road_dist(wx, wz)
		var road_mask := smoothstep(4.5, 24.0, rd)
		var hill := _flanders_pasture_hills(wx, wz) * road_mask * sin(t * PI)
		var h := base + hill
		var crown_w := (1.0 - smoothstep(1.8, 7.0, rd)) * sin(t * PI) * 0.45
		h = lerpf(h, lerpf(h_w, h_e, t) + 0.15, crown_w)
		return h

	# Bruges North/South polder meadow aprons (X in [-584..-514], |Z| >= 38)
	if wx >= -584.0 and wx < -514.0:
		var coast_t := smoothstep(-584.0, -562.0, wx)
		var z_dist := maxf(0.0, absf(wz) - 38.0)
		var apron_blend := smoothstep(0.0, 26.0, z_dist)
		var polder_h := (0.28 + 1.85 * apron_blend + _flanders_pasture_hills(wx, wz) * 0.55 * apron_blend)
		return _carve_vaart(wx, wz, lerpf(-1.15, polder_h, coast_t))

	# Ghent North/South skirts
	if wx >= -342.0 and wx <= -58.0:
		var edge_z := -142.0 if wz < 0.0 else 142.0
		var seam_y := _sample_ghent_seam_y(wx + 200.0, edge_z)
		var out_t := smoothstep(0.0, 32.0, maxf(0.0, absf(wz) - 142.0))
		return _carve_vaart(wx, wz, seam_y + _flanders_pasture_hills(wx, wz) * 0.65 * out_t)

	# Brabant North/South skirts
	if wx >= 122.0 and wx <= 518.0:
		var edge_z := -198.0 if wz < 0.0 else 198.0
		var seam_y := _sample_brabant_seam_y(wx - 320.0, edge_z)
		var out_t := smoothstep(0.0, 22.0, maxf(0.0, absf(wz) - 198.0))
		return _carve_vaart(wx, wz, seam_y + _flanders_pasture_hills(wx, wz) * 0.55 * out_t)

	# Heverlee North/South/East skirts
	if wx >= 668.0:
		var lx := clampf(wx - 820.0, -152.0, 152.0)
		var lz := clampf(wz, -152.0, 152.0)
		var seam_y := _sample_heverlee_seam_y(lx, lz)
		var out_d := maxf(maxf(0.0, absf(wz) - 152.0), maxf(0.0, wx - 972.0))
		var out_t := smoothstep(0.0, 28.0, out_d)
		return seam_y + _flanders_pasture_hills(wx, wz) * 0.55 * out_t

	return 0.5


func _corridor_a_road_z(wx: float) -> float:
	var t := clampf((wx + 514.0) / 174.0, 0.0, 1.0)
	return 4.0 + 4.8 * sin(t * PI)


func _corridor_a_road_dist(wx: float, wz: float) -> float:
	if wx < -516.0 or wx > -338.0:
		return 999.0
	return absf(wz - _corridor_a_road_z(wx))


func _corridor_b_road_z(wx: float) -> float:
	var t := clampf((wx + 60.0) / 188.0, 0.0, 1.0)
	return lerpf(4.0, 14.0, smoothstep(0.0, 1.0, t)) + 5.2 * sin(t * TAU)


func _corridor_b_road_dist(wx: float, wz: float) -> float:
	if wx < -62.0 or wx > 130.0:
		return 999.0
	return absf(wz - _corridor_b_road_z(wx))


func _corridor_c_road_z(wx: float) -> float:
	var t := clampf((wx - 512.0) / 156.0, 0.0, 1.0)
	return 10.0 + 4.4 * sin(t * PI)


func _corridor_c_road_dist(wx: float, wz: float) -> float:
	if wx < 510.0 or wx > 670.0:
		return 999.0
	return absf(wz - _corridor_c_road_z(wx))


func _road_distance(wx: float, wz: float) -> float:
	return minf(_corridor_a_road_dist(wx, wz), minf(_corridor_b_road_dist(wx, wz), _corridor_c_road_dist(wx, wz)))


func _flanders_pasture_hills(wx: float, wz: float) -> float:
	var ridge := sin(wx * 0.017 + 0.4) * cos(wz * 0.015 - 0.5) * 4.2
	var roll := sin(wx * 0.036 - wz * 0.028) * 1.9
	return maxf(-0.35, 1.85 + ridge + roll)


func _sample_ghent_seam_y(local_x: float, local_z: float) -> float:
	return GhentMath.sample_ground_y(clampf(local_x, -140.0, 140.0), clampf(local_z, -140.0, 140.0))


func _sample_brabant_seam_y(local_x: float, local_z: float) -> float:
	return BrabantMath.sample_ground_y(clampf(local_x, -192.0, 192.0), clampf(local_z, -192.0, 192.0))


func _sample_heverlee_seam_y(local_x: float, local_z: float) -> float:
	# Mirrors Village3DWorldBuilder.sample_ground_y exactly for seamless seam continuity
	var x := clampf(local_x, -152.0, 152.0)
	var z := clampf(local_z, -152.0, 152.0)
	var dist_core := sqrt(x * x + z * z)
	var core_mask := smoothstep(22.0, 32.0, dist_core)
	var canal_mask := smoothstep(0.8, 6.0, maxf(0.0, absf(x - 16.0) - 5.2))
	var d_green := Vector2(x + 2.0, z + 46.0).length()
	var green_h := (1.0 - smoothstep(7.0, 18.0, d_green)) * 0.45
	var d_church := Vector2(x + 16.0, z + 112.0).length()
	var church_h := (1.0 - smoothstep(20.0, 46.0, d_church)) * 6.50
	var d_mill := Vector2(x - 112.0, z + 24.0).length()
	var mill_h := (1.0 - smoothstep(12.0, 44.0, d_mill)) * 8.50
	var d_farm := Vector2(x + 100.0, z - 24.0).length()
	var farm_h := (1.0 - smoothstep(22.0, 50.0, d_farm)) * 1.85
	var d_wood := Vector2(x - 86.0, z - 78.0).length()
	var wood_h := (1.0 - smoothstep(14.0, 40.0, d_wood)) * 3.20
	var d_nw := Vector2(x + 86.0, z + 92.0).length()
	var nw_h := (1.0 - smoothstep(12.0, 36.0, d_nw)) * 2.20
	var wave := (sin(x * 0.042 + 0.5) * cos(z * 0.038 - 0.3) * 0.5 + 0.5) * 0.75
	var meadow_h := wave * smoothstep(34.0, 60.0, dist_core)
	return maxf(0.0, (green_h + church_h + mill_h + farm_h + wood_h + nw_h + meadow_h) * core_mask * canal_mask)


# ---------------------------------------------------------------------------
# Subdivided Vertex-Colored PBR Terrain Strips + Trimesh Collision
# ---------------------------------------------------------------------------

func _build_corridor_mesh(parent: Node3D, mname: String, x0: float, x1: float, z0: float, z1: float, nx: int, nz: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid: Array = []
	var eps := 0.85
	for iz in range(nz + 1):
		var tz := float(iz) / float(nz)
		var wz := lerpf(z0, z1, tz)
		var row: Array = []
		for ix in range(nx + 1):
			var tx := float(ix) / float(nx)
			var wx := lerpf(x0, x1, tx)
			var wy := sample_corridor_ground_y(wx, wz)
			var hl := sample_corridor_ground_y(wx - eps, wz)
			var hr := sample_corridor_ground_y(wx + eps, wz)
			var hd := sample_corridor_ground_y(wx, wz - eps)
			var hu := sample_corridor_ground_y(wx, wz + eps)
			var nrm := Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()
			var rd := _road_distance(wx, wz)
			var w_cobble := 1.0 - smoothstep(1.3, 2.8, rd)
			var w_dirt := clampf((1.0 - smoothstep(2.4, 5.2, rd)) * (1.0 - w_cobble * 0.75), 0.0, 1.0)
			# Subtle wet bank darkening near corridor drainage canal / brook
			var w_bank := 0.0
			if wy < 0.08:
				w_bank = clampf(smoothstep(0.08, -0.55, wy), 0.0, 1.0)
			w_dirt = clampf(maxf(w_dirt, w_bank * 0.85), 0.0, 1.0)
			var w_gold := clampf(0.5 + 0.5 * sin(wx * 0.022 + wz * 0.019), 0.0, 1.0)
			row.append([Vector3(wx, wy, wz), Vector2(wx * 0.08, wz * 0.08), nrm, Color(w_cobble, w_dirt, w_gold, 1.0)])
		grid.append(row)

	for iz in range(nz):
		for ix in range(nx):
			var a = grid[iz][ix]
			var b = grid[iz][ix + 1]
			var c = grid[iz + 1][ix + 1]
			var d = grid[iz + 1][ix]
			for v in [a, b, c, a, c, d]:
				st.set_normal(v[2])
				st.set_color(v[3])
				st.set_uv(v[1])
				st.add_vertex(v[0])

	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = mname
	mi.mesh = st.commit()
	mi.material_override = _terrain_shader_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.create_trimesh_collision()
	for ch in mi.get_children():
		if ch is StaticBody3D:
			ch.name = mname + "_Col"
			for sub in ch.get_children():
				if sub is CollisionShape3D:
					var cs := sub as CollisionShape3D
					if cs.shape is ConcavePolygonShape3D:
						(cs.shape as ConcavePolygonShape3D).backface_collision = true


func _make_corridor_terrain_shader() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D tex_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_cobble_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_wp;
varying vec4 v_col;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = COLOR;
}

void fragment() {
	vec2 uv_g = v_wp.xz * 0.22;
	vec2 uv_d = v_wp.xz * 0.28;
	vec2 uv_c = v_wp.xz * 0.36;

	vec3 grass_a = texture(tex_grass, uv_g).rgb;
	vec3 grass_warm = grass_a * vec3(1.06, 0.98, 0.72);
	vec3 grass_rich = grass_a * vec3(0.76, 0.88, 0.62);
	vec3 g_col = mix(grass_rich, grass_warm, v_col.b * 0.72);

	vec3 d_col = texture(tex_dirt, uv_d).rgb * vec3(0.96, 0.88, 0.76);
	vec3 c_col = texture(tex_cobble, uv_c).rgb * vec3(0.92, 0.89, 0.82);

	vec3 alb = mix(g_col, d_col, v_col.g);
	alb = mix(alb, c_col, v_col.r);

	vec3 gn = texture(tex_grass_n, uv_g).rgb;
	vec3 dn = texture(tex_dirt_n, uv_d).rgb;
	vec3 cn = texture(tex_cobble_n, uv_c).rgb;
	vec3 nrm = mix(gn, dn, v_col.g);
	nrm = mix(nrm, cn, v_col.r);

	// Subtle distant macro meadow variation so 1.6km never tiles monotonously
	float macro = 0.90 + 0.14 * sin(v_wp.x * 0.011) * cos(v_wp.z * 0.013);
	ALBEDO = alb * macro;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.75;
	ROUGHNESS = mix(0.94, 0.86, v_col.r);
	SPECULAR = 0.14;
	METALLIC = 0.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var t_g := _load_tex("res://assets/models/village_poc/textures/grass_meadow_albedo.png")
	var t_gn := _load_tex("res://assets/models/village_poc/textures/grass_meadow_normal.png")
	var t_d := _load_tex("res://assets/models/village_poc/textures/dirt_path_albedo.png")
	var t_dn := _load_tex("res://assets/models/village_poc/textures/dirt_path_normal.png")
	var t_c := _load_tex("res://assets/models/village_poc/textures/cobble_stone_albedo.png")
	var t_cn := _load_tex("res://assets/models/village_poc/textures/cobble_stone_normal.png")
	if t_g != null:
		mat.set_shader_parameter("tex_grass", t_g)
	if t_gn != null:
		mat.set_shader_parameter("tex_grass_n", t_gn)
	if t_d != null:
		mat.set_shader_parameter("tex_dirt", t_d)
	if t_dn != null:
		mat.set_shader_parameter("tex_dirt_n", t_dn)
	if t_c != null:
		mat.set_shader_parameter("tex_cobble", t_c)
	if t_cn != null:
		mat.set_shader_parameter("tex_cobble_n", t_cn)
	return mat


# ---------------------------------------------------------------------------
# Unified North Sea & Flanders Corridor Water Planes (ZERO overlap with districts)
# ---------------------------------------------------------------------------

func _build_overworld_water() -> void:
	var wroot := Node3D.new()
	wroot.name = "OverworldWaterPlanes"
	wroot.set_meta("col_audit_exempt", true)
	wroot.set_meta("zfight_ignore", true)
	add_child(wroot)

	# Upgraded River-Leie-grade Forward+ animated water shader: dual-layer anisotropic wave normals,
	# Reverse-Z depth shore-foam reconstruction, warm golden-hour sky Fresnel reflections, and
	# live interactive swimmer / river-barge wake ripples!
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform float time_sec = 0.0;
uniform vec2 flow_dir = vec2(0.0, 1.0);
uniform float flow_speed = 1.05;
uniform vec3 shallow_col : source_color = vec3(0.055, 0.138, 0.128);
uniform vec3 mid_col : source_color = vec3(0.022, 0.078, 0.095);
uniform vec3 deep_col : source_color = vec3(0.010, 0.042, 0.062);
uniform vec3 sky_warm_col : source_color = vec3(0.56, 0.42, 0.26);
uniform vec3 foam_col : source_color = vec3(0.76, 0.72, 0.62);

uniform vec3 swimmer_pos = vec3(0.0, -99.0, 0.0);
uniform vec2 swimmer_vel = vec2(0.0, 0.0);
uniform float swimmer_in_water = 0.0;
uniform float swimmer_splash_t = 0.0;

varying vec3 v_wp;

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

float wave_h(vec2 p, float t, vec2 fdir) {
	vec2 fperp = vec2(-fdir.y, fdir.x);
	// Project into flow-aligned coordinates, then rotate octaves +/-16 deg so ripples interweave naturally (zero parallel striping!)
	vec2 fp = vec2(dot(p, fperp), dot(p, fdir));
	vec2 r1 = mat2(vec2(0.96, -0.28), vec2(0.28, 0.96)) * fp;
	vec2 r2 = mat2(vec2(0.95, 0.31), vec2(-0.31, 0.95)) * fp;
	float w1 = snoise(r1 * vec2(1.45, 0.48) - vec2(0.0, t * 0.92));
	float w2 = snoise(r2 * vec2(2.35, 0.82) - vec2(t * 0.10, t * 1.38) + 11.7);
	float w3 = snoise(fp * vec2(3.80, 1.45) + vec2(t * 0.08, -t * 1.85) + 27.4);
	return w1 * 0.50 + w2 * 0.32 + w3 * 0.18;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = (time_sec > 0.01 ? time_sec : TIME) * flow_speed;
	vec2 p = v_wp.xz;
	vec2 fdir = normalize(flow_dir + vec2(0.0001, 0.0));
	vec2 fperp = vec2(-fdir.y, fdir.x);

	float raw_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	vp.xyz /= max(vp.w, 0.0001);
	vec4 w_behind = INV_VIEW_MATRIX * vec4(vp.xyz, 1.0);
	float water_depth = clamp(v_wp.y - w_behind.y, 0.0, 4.0);

	float eps = 0.20;
	float h0 = wave_h(p, t, fdir);
	float nx = (h0 - wave_h(p + vec2(eps, 0.0), t, fdir)) * 0.22;
	float nz = (h0 - wave_h(p + vec2(0.0, eps), t, fdir)) * 0.22;

	// Subtle organic downstream current glints (broken up across two crossed noise angles — no harsh bands!)
	vec2 fp = vec2(dot(p, fperp), dot(p, fdir));
	float streak_a = snoise(fp * vec2(0.95, 0.34) - vec2(0.0, t * 1.12));
	float streak_b = snoise(fp * vec2(2.15, 0.72) + vec2(sin(fp.y * 0.18) * 0.6, -t * 1.55) + 19.3);
	float current_ribbon = smoothstep(0.68, 0.92, streak_a * 0.58 + streak_b * 0.42) * smoothstep(0.18, 0.75, water_depth);

	float wake_foam = 0.0;
	if (swimmer_in_water > 0.01) {
		vec2 d_sw = p - swimmer_pos.xz;
		float r_sw = length(d_sw);
		if (r_sw < 7.5) {
			vec2 rdir = d_sw / max(r_sw, 0.001);
			float ring = sin(r_sw * 7.5 - t * 8.5) * exp(-r_sw * 0.65) * swimmer_in_water;
			nx += rdir.x * ring * 0.34;
			nz += rdir.y * ring * 0.34;
			wake_foam = smoothstep(1.35, 0.25, r_sw) * 0.52 * swimmer_in_water;
			float sw_spd = length(swimmer_vel);
			if (sw_spd > 0.6) {
				vec2 fwd = swimmer_vel / sw_spd;
				float behind = -dot(d_sw, fwd);
				float side = abs(dot(d_sw, vec2(-fwd.y, fwd.x)));
				if (behind > 0.3 && behind < 7.0) {
					float v_band = exp(-pow((side - behind * 0.32) / 0.55, 2.0)) * smoothstep(7.0, 0.5, behind);
					wake_foam = max(wake_foam, v_band * 0.60 * swimmer_in_water);
				}
			}
		}
	}

	float depth_t = clamp(water_depth / 1.5, 0.0, 1.0);
	vec3 col = mix(shallow_col, mid_col, smoothstep(0.08, 0.42, depth_t));
	col = mix(col, deep_col, smoothstep(0.42, 0.90, depth_t));
	col += vec3(0.024, 0.042, 0.038) * current_ribbon;

	vec3 vn = normalize(NORMAL + TANGENT * nx + BINORMAL * nz);
	float fresnel = pow(1.0 - clamp(dot(vn, normalize(VIEW)), 0.0, 1.0), 4.0);
	col = mix(col, sky_warm_col, clamp(fresnel * 0.28, 0.0, 0.24));

	float shore_foam = (1.0 - smoothstep(0.02, 0.20, water_depth)) * smoothstep(0.56, 0.84, h0);
	float flow_foam = current_ribbon * 0.14;
	float total_foam = clamp(max(max(shore_foam * 0.52, wake_foam), flow_foam), 0.0, 0.82);
	col = mix(col, foam_col, total_foam);

	ALBEDO = col;
	NORMAL = vn;
	ROUGHNESS = 0.22;
	SPECULAR = 0.28;
	METALLIC = 0.0;
	ALPHA = clamp(mix(0.86, 0.97, smoothstep(0.0, 0.26, water_depth)), 0.0, 1.0);
}
"""
	_water_shader_mat = ShaderMaterial.new()
	_water_shader_mat.shader = sh
	_water_shader_mat.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
	_water_shader_mat.set_shader_parameter("flow_speed", 1.05)

	var vaart_water_mat: ShaderMaterial = _water_shader_mat.duplicate() as ShaderMaterial
	vaart_water_mat.set_shader_parameter("flow_dir", Vector2(-1.0, 0.0))
	vaart_water_mat.set_shader_parameter("flow_speed", 0.92)
	_mat_cache["vaart_water_mat"] = vaart_water_mat

	# Strictly outside all 4 district footprints (Y = -0.48m): [name, center, size, use_west_flow]
	var slabs := [
		["NorthSea_West", Vector2(-820.0, 0.0), Vector2(470.0, 960.0), true],
		["NorthSea_NW", Vector2(-578.0, -260.0), Vector2(12.0, 442.0), false],
		["NorthSea_SW", Vector2(-578.0, 260.0), Vector2(12.0, 442.0), false],
		["CorridorA_CanalWater", Vector2(-428.0, 0.0), Vector2(36.0, 440.0), false],
		["CorridorB_BrookWater", Vector2(35.0, 0.0), Vector2(32.0, 440.0), false],
		# Navigable South-Skirt Flanders Shipping Canal ("Vaart") slabs — zero overlap with districts!
		["BrugesSouth_VaartWater", Vector2(-548.0, 129.0), Vector2(68.0, 180.0), true],
		["CorridorA_VaartWater", Vector2(-428.0, 164.0), Vector2(174.0, 42.0), true],
		["GhentSouth_VaartWater", Vector2(-200.0, 166.0), Vector2(284.0, 46.0), true],
		["CorridorB_VaartWater", Vector2(32.0, 186.0), Vector2(180.0, 62.0), true],
		["BrabantSouth_VaartWater", Vector2(190.0, 209.0), Vector2(138.0, 22.0), true],
	]
	for s in slabs:
		var wname: String = str(s[0])
		var center: Vector2 = s[1]
		var sz: Vector2 = s[2]
		var pm := PlaneMesh.new()
		pm.size = sz
		pm.subdivide_width = 8
		pm.subdivide_depth = 8
		var mi := MeshInstance3D.new()
		mi.name = wname
		mi.mesh = pm
		mi.position = Vector3(center.x, WATER_Y, center.y)
		mi.material_override = vaart_water_mat if bool(s[3]) else _water_shader_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("col_audit_exempt", true)
		mi.set_meta("zfight_ignore", true)
		wroot.add_child(mi)


# ---------------------------------------------------------------------------
# Corridor Bankside Reed/Cattail Clusters & Floating Water Lilies
# ---------------------------------------------------------------------------

func _build_corridor_water_reeds_and_lilies() -> void:
	var froot := Node3D.new()
	froot.name = "CorridorWaterFoliage"
	froot.set_meta("col_audit_exempt", true)
	froot.set_meta("zfight_ignore", true)
	add_child(froot)

	var reed_mesh := _build_corridor_reed_mesh()
	_reed_shader_mat = ShaderMaterial.new()
	_reed_shader_mat.shader = SeamlessGrassShader
	_reed_shader_mat.set_shader_parameter("use_variant_collapse", false)
	_reed_shader_mat.set_shader_parameter("use_terrain_albedo_map", false)
	_reed_shader_mat.set_shader_parameter("use_terrain_normal_map", false)
	_reed_shader_mat.set_shader_parameter("use_biome_map", false)
	_reed_shader_mat.set_shader_parameter("fallback_ground_color", Color(0.16, 0.26, 0.10))
	_reed_shader_mat.set_shader_parameter("fade_start", 88.0)
	_reed_shader_mat.set_shader_parameter("fade_end", 120.0)
	_reed_shader_mat.set_shader_parameter("wind_strength", 0.19)
	_reed_shader_mat.set_shader_parameter("wind_speed", 1.25)
	_reed_shader_mat.set_shader_parameter("tip_tint", Color(0.46, 0.56, 0.22))
	_reed_shader_mat.set_shader_parameter("backlight_strength", 0.34)
	_reed_shader_mat.set_shader_parameter("biome_tip_mix", 0.55)
	_reed_shader_mat.set_shader_parameter("enable_uv_flutter", false)

	var rng := RandomNumberGenerator.new()
	rng.seed = 904411

	var reed_tfs: Array[Transform3D] = []
	var reed_cols: Array[Color] = []
	var lily_tfs: Array[Transform3D] = []
	var bloom_tfs: Array[Transform3D] = []

	# 1. Corridor A Drainage Canal banks (wx = -428 + 5.5*sin(wz*0.018), half-width 7.5m)
	var canal_a_bridge_z := _corridor_a_road_z(-428.0)
	for iz in range(260):
		var wz := lerpf(-185.0, 195.0, float(iz) / 259.0) + rng.randf_range(-0.7, 0.7)
		if absf(wz - canal_a_bridge_z) < 5.4:
			continue
		var cx := -428.0 + 5.5 * sin(wz * 0.018)
		for side in [-1.0, 1.0]:
			var bank_x := cx + float(side) * rng.randf_range(6.8, 9.2)
			if vaart_signed_dist(bank_x, wz) < 1.2:
				continue
			var ty := sample_corridor_ground_y(bank_x, wz)
			# Strictly hug the wet waterline bank (no open-water mid-channel stalks, no high dry hill stalks!)
			if ty < WATER_Y - 0.50 or ty > WATER_Y + 0.62:
				continue
			var ry := maxf(WATER_Y - 0.14, ty - 0.08)
			var rs := rng.randf_range(0.92, 1.48)
			reed_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.92, 1.30), rs)), Vector3(bank_x, ry, wz)))
			var rt := rng.randf_range(0.84, 1.12)
			reed_cols.append(Color(rt, rt * 1.02, rt * 0.88))
		if rng.randf() < 0.72:
			var side_l := -1.0 if rng.randf() < 0.5 else 1.0
			var base_lx := cx + side_l * rng.randf_range(4.8, 6.4)
			var cluster_n := rng.randi_range(2, 3)
			for ci in range(cluster_n):
				var lx := base_lx + rng.randf_range(-0.65, 0.65)
				var lz := wz + rng.randf_range(-0.75, 0.75)
				if absf(lz - canal_a_bridge_z) < 5.0:
					continue
				if sample_corridor_ground_y(lx, lz) > WATER_Y - 0.06:
					continue
				var ls := rng.randf_range(0.95, 1.55)
				lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, WATER_Y + 0.04, lz)))
				if ci == 0 and rng.randf() < 0.42:
					bloom_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.95, 1.32)), Vector3(lx, WATER_Y + 0.08, lz)))

	# 2. Corridor B Meadow Brook banks (wx = +35 + 6.5*cos(wz*0.015), half-width 5.5m)
	var brook_b_bridge_z := _corridor_b_road_z(35.0)
	for iz in range(210):
		var wz := lerpf(-185.0, 195.0, float(iz) / 209.0) + rng.randf_range(-0.7, 0.7)
		if absf(wz - brook_b_bridge_z) < 5.6:
			continue
		var cx := 35.0 + 6.5 * cos(wz * 0.015)
		for side in [-1.0, 1.0]:
			var bank_x := cx + float(side) * rng.randf_range(5.0, 7.4)
			if vaart_signed_dist(bank_x, wz) < 1.2:
				continue
			var ty := sample_corridor_ground_y(bank_x, wz)
			if ty < WATER_Y - 0.50 or ty > WATER_Y + 0.62:
				continue
			var ry := maxf(WATER_Y - 0.14, ty - 0.08)
			var rs := rng.randf_range(0.88, 1.44)
			reed_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.92, 1.28), rs)), Vector3(bank_x, ry, wz)))
			var rt := rng.randf_range(0.84, 1.12)
			reed_cols.append(Color(rt, rt * 1.02, rt * 0.88))
		if rng.randf() < 0.62:
			var side_l := -1.0 if rng.randf() < 0.5 else 1.0
			var lx := cx + side_l * rng.randf_range(3.3, 4.7)
			if sample_corridor_ground_y(lx, wz) <= WATER_Y - 0.06:
				var ls := rng.randf_range(0.90, 1.50)
				lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lx, WATER_Y + 0.04, wz)))
				if rng.randf() < 0.34:
					bloom_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.90, 1.26)), Vector3(lx, WATER_Y + 0.08, wz)))

	# 3. Navigable South-Skirt Flanders Shipping Canal ("Vaart") lush waterline reed banks
	for si in range(VAART_MAIN_PTS.size() - 1):
		var a: Vector2 = VAART_MAIN_PTS[si]
		var b: Vector2 = VAART_MAIN_PTS[si + 1]
		var seg_len := a.distance_to(b)
		var steps := maxi(10, int(seg_len / 2.2))
		var dir := (b - a).normalized()
		var perp := Vector2(-dir.y, dir.x)
		for k in range(steps):
			var frac := (float(k) + rng.randf_range(0.1, 0.9)) / float(steps)
			var mid := a.lerp(b, frac)
			for side in [-1.0, 1.0]:
				var pos2 := mid + perp * float(side) * rng.randf_range(VAART_HALF_WIDTH - 0.8, VAART_HALF_WIDTH + 1.4)
				if absf(pos2.x - (-428.0 + 5.5 * sin(pos2.y * 0.018))) < 8.5:
					continue
				if absf(pos2.x - (-200.0)) < 11.0 and pos2.y < 166.0:
					continue
				if absf(pos2.x - (35.0 + 6.5 * cos(pos2.y * 0.015))) < 7.0:
					continue
				if absf(pos2.x - 235.0) < 12.0 and pos2.y < 208.0:
					continue
				var ty := sample_corridor_ground_y(pos2.x, pos2.y)
				if ty < WATER_Y - 0.48 or ty > WATER_Y + 0.56:
					continue
				var ry := maxf(WATER_Y - 0.14, ty - 0.08)
				var rs := rng.randf_range(0.98, 1.56)
				reed_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rs, rs * rng.randf_range(0.95, 1.32), rs)), Vector3(pos2.x, ry, pos2.y)))
				var rt := rng.randf_range(0.84, 1.12)
				reed_cols.append(Color(rt, rt * 1.02, rt * 0.88))
			if rng.randf() < 0.48:
				var side_l := -1.0 if rng.randf() < 0.5 else 1.0
				var lp := mid + perp * side_l * rng.randf_range(6.2, 8.2)
				if sample_corridor_ground_y(lp.x, lp.y) <= WATER_Y - 0.06:
					var ls := rng.randf_range(0.95, 1.60)
					lily_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(ls, 1.0, ls)), Vector3(lp.x, WATER_Y + 0.04, lp.y)))
					if rng.randf() < 0.30:
						bloom_tfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.90, 1.26)), Vector3(lp.x, WATER_Y + 0.08, lp.y)))

	# Chunk reeds into spatial 96m X-bands for crisp frustum culling across the 1.6km kingdom
	var reed_buckets: Dictionary = {}
	var col_buckets: Dictionary = {}
	for i in range(reed_tfs.size()):
		var xf: Transform3D = reed_tfs[i]
		var bkey := Vector2i(int(floor(xf.origin.x / 96.0)), int(floor(xf.origin.z / 96.0)))
		if not reed_buckets.has(bkey):
			reed_buckets[bkey] = []
			col_buckets[bkey] = []
		(reed_buckets[bkey] as Array).append(xf)
		(col_buckets[bkey] as Array).append(reed_cols[i])

	for bk in reed_buckets.keys():
		var bv: Vector2i = bk
		var tfs: Array = reed_buckets[bk]
		var cols: Array = col_buckets[bk]
		var sum_p := Vector3.ZERO
		for xf_v in tfs:
			sum_p += (xf_v as Transform3D).origin
		var origin := sum_p / float(tfs.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = reed_mesh
		mm.instance_count = tfs.size()
		for k in range(tfs.size()):
			var w_xf: Transform3D = tfs[k]
			mm.set_instance_transform(k, Transform3D(w_xf.basis, w_xf.origin - origin))
			mm.set_instance_color(k, cols[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CorridorReeds_%d_%d" % [bv.x, bv.y]
		mmi.position = origin
		mmi.multimesh = mm
		mmi.material_override = _reed_shader_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 132.0
		mmi.set_meta("col_audit_exempt", true)
		mmi.set_meta("zfight_ignore", true)
		froot.add_child(mmi)

	# Spatially chunk floating lily pads & cream blossoms into 2D 96m x 96m tiles so
	# visibility_range_end evaluates per local centroid across both E-W and N-S corridors!
	if not lily_tfs.is_empty():
		var lm := CylinderMesh.new()
		lm.top_radius = 0.36
		lm.bottom_radius = 0.36
		lm.height = 0.028
		lm.radial_segments = 10
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color(0.18, 0.34, 0.13)
		lmat.roughness = 0.64
		lm.material = lmat
		var lily_buckets: Dictionary = {}
		for xf_l in lily_tfs:
			var lo := (xf_l as Transform3D).origin
			var lk := Vector2i(int(floor(lo.x / 96.0)), int(floor(lo.z / 96.0)))
			if not lily_buckets.has(lk):
				lily_buckets[lk] = []
			(lily_buckets[lk] as Array).append(xf_l)
		for lkey in lily_buckets.keys():
			var lv: Vector2i = lkey
			var ltfs: Array = lily_buckets[lkey]
			var lsum := Vector3.ZERO
			for xf_v in ltfs:
				lsum += (xf_v as Transform3D).origin
			var lorig := lsum / float(ltfs.size())
			var mm_l := MultiMesh.new()
			mm_l.transform_format = MultiMesh.TRANSFORM_3D
			mm_l.mesh = lm
			mm_l.instance_count = ltfs.size()
			for k in range(ltfs.size()):
				var w_xf: Transform3D = ltfs[k]
				mm_l.set_instance_transform(k, Transform3D(w_xf.basis, w_xf.origin - lorig))
			var mmi_l := MultiMeshInstance3D.new()
			mmi_l.name = "CorridorLilyPads_%d_%d" % [lv.x, lv.y]
			mmi_l.position = lorig
			mmi_l.multimesh = mm_l
			mmi_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi_l.visibility_range_end = 135.0
			mmi_l.set_meta("col_audit_exempt", true)
			mmi_l.set_meta("zfight_ignore", true)
			froot.add_child(mmi_l)

	if not bloom_tfs.is_empty():
		var bm := SphereMesh.new()
		bm.radius = 0.095
		bm.height = 0.08
		bm.radial_segments = 6
		bm.rings = 3
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.96, 0.92, 0.80)
		bmat.roughness = 0.62
		bm.material = bmat
		var bloom_buckets: Dictionary = {}
		for xf_b in bloom_tfs:
			var bo := (xf_b as Transform3D).origin
			var bbk := Vector2i(int(floor(bo.x / 96.0)), int(floor(bo.z / 96.0)))
			if not bloom_buckets.has(bbk):
				bloom_buckets[bbk] = []
			(bloom_buckets[bbk] as Array).append(xf_b)
		for bkey in bloom_buckets.keys():
			var bv2: Vector2i = bkey
			var btfs: Array = bloom_buckets[bkey]
			var bsum := Vector3.ZERO
			for xf_v in btfs:
				bsum += (xf_v as Transform3D).origin
			var borig := bsum / float(btfs.size())
			var mm_b := MultiMesh.new()
			mm_b.transform_format = MultiMesh.TRANSFORM_3D
			mm_b.mesh = bm
			mm_b.instance_count = btfs.size()
			for k in range(btfs.size()):
				var w_xf: Transform3D = btfs[k]
				mm_b.set_instance_transform(k, Transform3D(w_xf.basis, w_xf.origin - borig))
			var mmi_b := MultiMeshInstance3D.new()
			mmi_b.name = "CorridorLilyBlooms_%d_%d" % [bv2.x, bv2.y]
			mmi_b.position = borig
			mmi_b.multimesh = mm_b
			mmi_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi_b.visibility_range_end = 115.0
			mmi_b.set_meta("col_audit_exempt", true)
			mmi_b.set_meta("zfight_ignore", true)
			froot.add_child(mmi_b)


func _build_corridor_reed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_base := Color(0.14, 0.22, 0.09)
	var c_mid := Color(0.28, 0.39, 0.16)
	var c_tip := Color(0.46, 0.50, 0.22)
	var c_cat := Color(0.26, 0.15, 0.08)
	for i in range(5):
		var ang := (float(i) / 5.0) * TAU + 0.12
		var dir := Vector2(cos(ang), sin(ang))
		var base := Vector3(dir.x * 0.09, 0.0, dir.y * 0.09)
		var h := 0.90 + float(i % 3) * 0.18
		var splay := 0.14 + float(i % 2) * 0.10
		var perp := Vector3(-dir.y, 0.0, dir.x)
		var fwd := Vector3(dir.x, 0.0, dir.y)
		var p0 := base - perp * 0.036
		var p1 := base + perp * 0.036
		var p2 := base + perp * 0.020 + fwd * (splay * 0.48) + Vector3(0.0, h * 0.58, 0.0)
		var p3 := base - perp * 0.020 + fwd * (splay * 0.48) + Vector3(0.0, h * 0.58, 0.0)
		var tip := base + fwd * splay + Vector3(0.0, h, 0.0)
		for tri in [
			[p0, c_base, Vector2(0.0, 0.0)], [p1, c_base, Vector2(1.0, 0.0)], [p2, c_mid, Vector2(1.0, 0.58)],
			[p0, c_base, Vector2(0.0, 0.0)], [p2, c_mid, Vector2(1.0, 0.58)], [p3, c_mid, Vector2(0.0, 0.58)],
			[p3, c_mid, Vector2(0.0, 0.58)], [p2, c_mid, Vector2(1.0, 0.58)], [tip, c_tip, Vector2(0.5, 1.0)],
		]:
			st.set_normal(perp)
			st.set_uv(tri[2])
			st.set_uv2(Vector2.ZERO)
			st.set_color(tri[1])
			st.add_vertex(tri[0])
		if i < 2:
			var cb := base + Vector3(dir.x * splay * 0.72, h * 0.72, dir.y * splay * 0.72)
			var ct := base + Vector3(dir.x * splay * 0.90, h * 0.92, dir.y * splay * 0.90)
			var cp := perp * 0.044
			for tri in [
				[cb - cp, c_cat, Vector2(0.0, 0.75)], [cb + cp, c_cat, Vector2(1.0, 0.75)], [ct + cp, c_cat, Vector2(1.0, 0.95)],
				[cb - cp, c_cat, Vector2(0.0, 0.75)], [ct + cp, c_cat, Vector2(1.0, 0.95)], [ct - cp, c_cat, Vector2(0.0, 0.95)],
			]:
				st.set_normal(perp)
				st.set_uv(tri[2])
				st.set_uv2(Vector2(0.0, 1.0))
				st.set_color(tri[1])
				st.add_vertex(tri[0])
	return st.commit()


# ---------------------------------------------------------------------------
# Scenic Corridor Props, Culvert Bridges, Trees, Shrines, Carts & Mileposts
# ---------------------------------------------------------------------------

func _populate_corridor_a_scenery(parent: Node3D) -> void:
	var grp := Node3D.new()
	grp.name = "CorridorA_BrugesGhent_Props"
	parent.add_child(grp)

	# Stone canal culvert bridge crossing the Flanders drainage canal at wx = -428
	var canal_x := -428.0 + 5.5 * sin(4.0 * 0.018)
	var bridge_z := _corridor_a_road_z(canal_x)
	_build_culvert_bridge(grp, "PolderCulvertBridge", Vector3(canal_x, 0.0, bridge_z), 20.0, 7.4, 0.85)

	# Wayside shrine resting at a cobbled turnout east of Bruges
	_place_glb(grp, "wayside_shrine", "CorridorA_Shrine", Vector3(-474.0, 0.0, _corridor_a_road_z(-474.0) - 6.8), 18.0, 1.05, Vector3(2.2, 4.0, 2.2))

	# Wave A2: Inquisitor Wayside Toll-Barrier + Crashed Smuggler Wine-Cart
	_build_wayside_toll_barrier(grp, "CorridorA_TollBarrier", Vector2(-460.0, _corridor_a_road_z(-460.0)), false, "corridor_a_toll_barrier")
	_build_crashed_smuggler_cart(grp, "CorridorA_SmugglerCart", Vector2(-392.0, _corridor_a_road_z(-392.0) + 7.4))

	# Stone mileposts along Bruges-Ghent Steenweg
	_build_stone_milepost(grp, "Milepost_A1", Vector3(-488.0, 0.0, _corridor_a_road_z(-488.0) + 4.8))
	_build_stone_milepost(grp, "Milepost_A2", Vector3(-448.0, 0.0, _corridor_a_road_z(-448.0) - 4.8))
	_build_stone_milepost(grp, "Milepost_A3", Vector3(-378.0, 0.0, _corridor_a_road_z(-378.0) + 4.8))

	# Timber pasture fence runs flanking the causeway
	_place_fence_line(grp, "FenceA_N1", -502.0, -456.0, -8.5, 4)
	_place_fence_line(grp, "FenceA_S1", -496.0, -450.0, 8.8, 4)
	_place_fence_line(grp, "FenceA_N2", -404.0, -356.0, -8.8, 4)
	_place_fence_line(grp, "FenceA_S2", -402.0, -354.0, 8.8, 4)

	# Avenue of Flemish oaks & hedgerow bushes along the polder meadows
	var tree_spots := [
		[-502.0, -14.0, 1.12], [-482.0, 15.5, 1.24], [-462.0, -16.0, 1.08],
		[-445.0, 17.5, 1.18], [-405.0, -15.5, 1.28], [-386.0, 16.0, 1.14],
		[-364.0, -17.0, 1.22], [-352.0, 15.0, 1.05],
		# Background rolling hill groves
		[-492.0, -48.0, 1.48], [-465.0, 56.0, 1.56], [-418.0, -64.0, 1.60],
		[-385.0, 52.0, 1.42], [-368.0, -56.0, 1.54], [-476.0, -96.0, 1.72],
		[-392.0, 98.0, 1.65], [-442.0, 112.0, 1.68],
	]
	for i in range(tree_spots.size()):
		var tx: float = float(tree_spots[i][0])
		var dz: float = float(tree_spots[i][1])
		var sc: float = float(tree_spots[i][2])
		var tz: float = _corridor_a_road_z(tx) + dz
		_place_glb(grp, "stylized_oak_tree", "CorridorA_Oak_%d" % i, Vector3(tx, 0.0, tz), float(i) * 47.0, sc, Vector3(1.6, 5.5, 1.6))

	var bush_spots := [[-495.0, 7.6], [-469.0, -7.2], [-449.0, 8.2], [-398.0, -7.5], [-370.0, 8.0]]
	for i in range(bush_spots.size()):
		var bx: float = float(bush_spots[i][0])
		var bz: float = _corridor_a_road_z(bx) + float(bush_spots[i][1])
		_place_glb(grp, "stylized_bush", "CorridorA_Bush_%d" % i, Vector3(bx, 0.0, bz), float(i) * 63.0, 1.15, Vector3(1.4, 1.1, 1.4))


func _populate_corridor_b_scenery(parent: Node3D) -> void:
	var grp := Node3D.new()
	grp.name = "CorridorB_GhentBrabant_Props"
	parent.add_child(grp)

	# Low stone brook culvert bridge midway across the meadow brook at wx = +35
	var brook_x := 35.0 + 6.5 * cos(9.0 * 0.015)
	var bridge_z := _corridor_b_road_z(brook_x)
	_build_culvert_bridge(grp, "BrookCulvertBridge", Vector3(brook_x, 0.0, bridge_z), 17.5, 7.2, 0.92)

	# Roadside wayside shrine + resting wooden horse cart turnout
	_place_glb(grp, "wayside_shrine", "CorridorB_Shrine", Vector3(-16.0, 0.0, _corridor_b_road_z(-16.0) - 6.8), -22.0, 1.05, Vector3(2.2, 4.0, 2.2))
	_place_glb(grp, "wooden_horse_cart", "CorridorB_HorseCart", Vector3(74.0, 0.0, _corridor_b_road_z(74.0) + 6.4), 16.0, 1.0, Vector3(2.4, 1.8, 3.8))

	# Wave A2: Master Bartel's Crashed Ash-Cage Wreck beside the meadow brook (Dual-Signature Umwelt clue!)
	_build_bartel_ash_cage_wreck(grp, "CorridorB_BartelAshCageWreck", Vector2(56.0, _corridor_b_road_z(56.0) - 8.8))

	# Stone mileposts
	_build_stone_milepost(grp, "Milepost_B1", Vector3(-38.0, 0.0, _corridor_b_road_z(-38.0) + 4.8))
	_build_stone_milepost(grp, "Milepost_B2", Vector3(8.0, 0.0, _corridor_b_road_z(8.0) - 4.8))
	_build_stone_milepost(grp, "Milepost_B3", Vector3(92.0, 0.0, _corridor_b_road_z(92.0) + 4.8))

	# Timber fences
	_place_fence_line(grp, "FenceB_N1", -48.0, -2.0, -8.5, 4)
	_place_fence_line(grp, "FenceB_S1", -44.0, 4.0, 8.8, 4)
	_place_fence_line(grp, "FenceB_N2", 62.0, 114.0, -8.8, 4)
	_place_fence_line(grp, "FenceB_S2", 84.0, 116.0, 8.8, 3)

	# Flemish oak trees & hilltop woodland accents
	var tree_spots := [
		[-46.0, -15.5, 1.18], [-28.0, 15.0, 1.24], [-6.0, -17.0, 1.12],
		[14.0, 16.0, 1.20], [60.0, -15.5, 1.26], [82.0, 16.5, 1.15],
		[104.0, -16.0, 1.22], [116.0, 15.0, 1.10],
		[-32.0, -54.0, 1.56], [-4.0, 62.0, 1.62], [58.0, -68.0, 1.54],
		[96.0, 58.0, 1.66], [18.0, -96.0, 1.72], [78.0, -104.0, 1.62],
	]
	for i in range(tree_spots.size()):
		var tx: float = float(tree_spots[i][0])
		var dz: float = float(tree_spots[i][1])
		var sc: float = float(tree_spots[i][2])
		var tz: float = _corridor_b_road_z(tx) + dz
		_place_glb(grp, "stylized_oak_tree", "CorridorB_Oak_%d" % i, Vector3(tx, 0.0, tz), float(i) * 51.0, sc, Vector3(1.6, 5.5, 1.6))

	var bush_spots := [[-36.0, -7.2], [2.0, 7.6], [66.0, -7.8], [98.0, 7.6]]
	for i in range(bush_spots.size()):
		var bx: float = float(bush_spots[i][0])
		var bz: float = _corridor_b_road_z(bx) + float(bush_spots[i][1])
		_place_glb(grp, "stylized_bush", "CorridorB_Bush_%d" % i, Vector3(bx, 0.0, bz), float(i) * 71.0, 1.12, Vector3(1.4, 1.1, 1.4))


func _populate_corridor_c_scenery(parent: Node3D) -> void:
	var grp := Node3D.new()
	grp.name = "CorridorC_BrabantHeverlee_Props"
	parent.add_child(grp)

	_build_stone_milepost(grp, "Milepost_C1", Vector3(548.0, 0.0, _corridor_c_road_z(548.0) + 4.8))
	_build_stone_milepost(grp, "Milepost_C2", Vector3(632.0, 0.0, _corridor_c_road_z(632.0) - 4.8))
	_place_glb(grp, "wooden_horse_cart", "CorridorC_HorseCart", Vector3(592.0, 0.0, _corridor_c_road_z(592.0) - 6.6), -14.0, 1.0, Vector3(2.4, 1.8, 3.8))

	# Wave A2: Wayside Toll-Barrier & Van Dalen Bounty Post between Brabant and Heverlee
	_build_wayside_toll_barrier(grp, "CorridorC_TollBarrier", Vector2(568.0, _corridor_c_road_z(568.0)), true, "corridor_c_bounty_post")

	_place_fence_line(grp, "FenceC_N1", 528.0, 578.0, -8.5, 4)
	_place_fence_line(grp, "FenceC_S1", 532.0, 646.0, 8.8, 6)
	_place_fence_line(grp, "FenceC_N2", 612.0, 654.0, -8.5, 3)

	var tree_spots := [
		[530.0, -14.5, 1.14], [556.0, 15.0, 1.24], [578.0, -16.5, 1.20],
		[606.0, 16.0, 1.12], [628.0, -15.5, 1.26], [650.0, 15.0, 1.16],
		[546.0, -56.0, 1.54], [588.0, 62.0, 1.60], [634.0, -68.0, 1.58],
		[564.0, 102.0, 1.66], [618.0, -98.0, 1.62],
	]
	for i in range(tree_spots.size()):
		var tx: float = float(tree_spots[i][0])
		var dz: float = float(tree_spots[i][1])
		var sc: float = float(tree_spots[i][2])
		var tz: float = _corridor_c_road_z(tx) + dz
		_place_glb(grp, "stylized_oak_tree", "CorridorC_Oak_%d" % i, Vector3(tx, 0.0, tz), float(i) * 39.0, sc, Vector3(1.6, 5.5, 1.6))


func _populate_bruges_apron_scenery(parent: Node3D) -> void:
	var grp := Node3D.new()
	grp.name = "BrugesPolderAprons_Props"
	parent.add_child(grp)
	var oak_spots := [
		[-540.0, -62.0, 1.32], [-526.0, -86.0, 1.45], [-548.0, -124.0, 1.52],
		[-538.0, 66.0, 1.28], [-524.0, 94.0, 1.48], [-546.0, 132.0, 1.56],
	]
	for i in range(oak_spots.size()):
		var tx: float = float(oak_spots[i][0])
		var tz: float = float(oak_spots[i][1])
		var sc: float = float(oak_spots[i][2])
		_place_glb(grp, "stylized_oak_tree", "BrugesApron_Oak_%d" % i, Vector3(tx, 0.0, tz), float(i) * 55.0, sc, Vector3(1.6, 5.5, 1.6))


func _build_culvert_bridge(parent: Node3D, bname: String, center: Vector3, span_x: float, width_z: float, deck_y: float) -> void:
	var br := Node3D.new()
	br.name = bname
	br.position = Vector3(center.x, 0.0, center.z)
	parent.add_child(br)

	var mat_stone := _make_hd2d_pbr("CulvertStone", "tex_limestone_ashlar", Color(0.75, 0.71, 0.64), 0.38, 0.90, 0.0, 0.90)
	var mat_trim := _make_hd2d_pbr("CulvertTrim", "tex_limestone_ashlar", Color(0.84, 0.80, 0.72), 0.44, 0.88, 0.0, 0.78)
	var mat_dk := _make_hd2d_pbr("CulvertDark", "tex_weir_stone", Color(0.46, 0.45, 0.43), 0.40, 0.92, 0.0, 0.92)
	var mat_cob := _make_hd2d_pbr("CulvertCobble", "tex_flemish_cobble", Color(0.82, 0.78, 0.70), 0.46, 0.90, 0.0, 0.85)

	# 3-segment gently arched stone deck so players & horses roll smoothly across
	var segs := 5
	var dx := span_x / float(segs)
	for i in range(segs):
		var xa := -span_x * 0.5 + float(i) * dx
		var xb := xa + dx
		var xm := (xa + xb) * 0.5
		var ya := deck_y + 0.38 * sin((float(i) / float(segs)) * PI)
		var yb := deck_y + 0.38 * sin((float(i + 1) / float(segs)) * PI)
		var ym := (ya + yb) * 0.5
		var pitch := rad_to_deg(atan2(yb - ya, dx))
		var seg_l := sqrt(dx * dx + (yb - ya) * (yb - ya)) + 0.12
		var dw: float = width_z if (i % 2 == 0) else (width_z - 0.12)
		var dh: float = 0.68 if (i % 2 == 0) else 0.62
		_add_static_box(br, "Deck_%d" % i, Vector3(seg_l, dh, dw), Vector3(xm, ym - dh * 0.5, 0.0), mat_cob, true, Vector3(0.0, 0.0, pitch))
		for sz in [-1.0, 1.0]:
			var pz := float(sz) * (width_z * 0.5 - 0.28)
			var ptag := "N" if sz < 0.0 else "S"
			_add_static_box(br, "Parapet_%s_%d" % [ptag, i], Vector3(dx - 0.05, 0.88, 0.48), Vector3(xm, ym + 0.44, pz), mat_trim, true, Vector3(0.0, 0.0, pitch))
			_add_static_box(br, "Coping_%s_%d" % [ptag, i], Vector3(dx - 0.02, 0.15, 0.60), Vector3(xm, ym + 0.96, pz), mat_dk, true, Vector3(0.0, 0.0, pitch))

	# Twin masonry abutments anchoring into the canal banks
	for sx in [-1.0, 1.0]:
		var ax := float(sx) * (span_x * 0.34)
		var stag := "W" if sx < 0.0 else "E"
		_add_static_box(br, "Abutment_" + stag, Vector3(3.0, 3.2, width_z + 0.8), Vector3(ax, -0.55, 0.0), mat_dk, true)
		_add_static_cyl(br, "CutwaterS_" + stag, 0.85, 1.05, 2.66, Vector3(ax, -0.68, width_z * 0.5 + 0.55), mat_stone, true, Vector3(0.0, 45.0, 0.0), 4)
		_add_static_cyl(br, "CutwaterN_" + stag, 0.85, 1.05, 2.66, Vector3(ax, -0.68, -width_z * 0.5 - 0.55), mat_stone, true, Vector3(0.0, 45.0, 0.0), 4)


func _build_stone_milepost(parent: Node3D, mname: String, xz_pos: Vector3) -> void:
	var wy := sample_corridor_ground_y(xz_pos.x, xz_pos.z)
	var mat_stone := _make_hd2d_pbr("MilepostStone", "tex_limestone_ashlar", Color(0.76, 0.72, 0.64), 0.55, 0.90, 0.0, 0.88)
	var mat_cap := _make_hd2d_pbr("MilepostCap", "tex_weir_stone", Color(0.54, 0.52, 0.48), 0.60, 0.92, 0.0, 0.92)
	var mp := Node3D.new()
	mp.name = mname
	mp.position = Vector3(xz_pos.x, wy, xz_pos.z)
	parent.add_child(mp)
	_add_static_box(mp, "Plinth", Vector3(0.62, 0.24, 0.62), Vector3(0.0, 0.12, 0.0), mat_cap, true)
	_add_static_box(mp, "Shaft", Vector3(0.42, 0.92, 0.34), Vector3(0.0, 0.68, 0.0), mat_stone, true)
	_add_static_cyl(mp, "Crown", 0.05, 0.22, 0.28, Vector3(0.0, 1.28, 0.0), mat_cap, true, Vector3(0.0, 45.0, 0.0), 4)


func _place_fence_line(parent: Node3D, prefix: String, x_start: float, x_end: float, z_offset: float, count: int) -> void:
	if count <= 0:
		return
	var mat_oak := _make_hd2d_pbr("CorridorFenceOak", "tex_oak_planks", Color(0.74, 0.60, 0.46), 0.62, 0.90, 0.0, 0.85)
	var mat_dark := _make_hd2d_pbr("CorridorFenceDark", "tex_dark_timber", Color(0.48, 0.38, 0.30), 0.66, 0.92, 0.0, 0.88)
	var fg := Node3D.new()
	fg.name = prefix
	parent.add_child(fg)
	for i in range(count + 1):
		var tx := lerpf(x_start, x_end, float(i) / float(count))
		var tz := _road_z_for_x(tx) + z_offset
		var ty := sample_corridor_ground_y(tx, tz)
		_add_static_box(fg, "Post_%d" % i, Vector3(0.18, 1.24, 0.18), Vector3(tx, ty + 0.56, tz), mat_dark, true)
	for i in range(count):
		var xa := lerpf(x_start, x_end, float(i) / float(count))
		var xb := lerpf(x_start, x_end, float(i + 1) / float(count))
		var za := _road_z_for_x(xa) + z_offset
		var zb := _road_z_for_x(xb) + z_offset
		var xm := (xa + xb) * 0.5
		var zm := (za + zb) * 0.5
		var ym := sample_corridor_ground_y(xm, zm)
		var seg_l := Vector2(xb - xa, zb - za).length()
		var yaw := rad_to_deg(atan2(xb - xa, zb - za))
		_add_static_box(fg, "RailHi_%d" % i, Vector3(0.08, 0.12, maxf(0.4, seg_l - 0.16)), Vector3(xm, ym + 0.96, zm), mat_oak, false, Vector3(0.0, yaw, 0.0))
		_add_static_box(fg, "RailLo_%d" % i, Vector3(0.08, 0.12, maxf(0.4, seg_l - 0.16)), Vector3(xm, ym + 0.50, zm), mat_oak, false, Vector3(0.0, yaw, 0.0))


func _road_z_for_x(wx: float) -> float:
	if wx <= -340.0:
		return _corridor_a_road_z(wx)
	if wx <= 128.0:
		return _corridor_b_road_z(wx)
	return _corridor_c_road_z(wx)


# ---------------------------------------------------------------------------
# Wave A2: Seamless Corridor Storytelling Landmarks (Wrecks & Toll-Barriers)
# ---------------------------------------------------------------------------

func _build_wayside_toll_barrier(parent: Node3D, bname: String, road_xz: Vector2, with_bounty_post: bool, hotspot_id: String) -> void:
	var wy := sample_corridor_ground_y(road_xz.x, road_xz.y)
	var root := Node3D.new()
	root.name = bname
	root.position = Vector3(road_xz.x, wy, road_xz.y)
	parent.add_child(root)

	var mat_oak := _make_hd2d_pbr("TollOak", "tex_oak_planks", Color(0.64, 0.48, 0.34), 0.55, 0.88, 0.0, 0.85)
	var mat_dark := _make_hd2d_pbr("TollDark", "tex_dark_timber", Color(0.36, 0.28, 0.22), 0.58, 0.90, 0.0, 0.88)
	var mat_roof := _make_hd2d_pbr("TollSlate", "tex_slate_roof", Color(0.34, 0.36, 0.42), 0.48, 0.86, 0.0, 0.85)
	var mat_red := _make_hd2d_pbr("TollCrimson", "tex_oak_planks", Color(0.68, 0.16, 0.14), 0.60, 0.82, 0.0, 0.55)
	var mat_paper := StandardMaterial3D.new()
	mat_paper.albedo_color = Color(0.90, 0.84, 0.68)
	mat_paper.roughness = 0.82

	# Sentry booth tucked on north shoulder (z = -5.2m so road remains wide and rideable!)
	_add_static_box(root, "BoothBase", Vector3(2.1, 2.35, 1.9), Vector3(0.0, 1.18, -5.2), mat_oak, true)
	_add_static_box(root, "BoothRoof", Vector3(2.45, 0.32, 2.25), Vector3(0.0, 2.52, -5.2), mat_roof, true, Vector3(0.0, 0.0, 6.0))
	# Crimson Inquisition pennon mast beside booth
	_add_static_cyl(root, "PennonMast", 0.06, 0.08, 4.1, Vector3(-1.35, 2.05, -4.3), mat_dark, true, Vector3.ZERO, 6)
	_add_static_box(root, "PennonCloth", Vector3(1.15, 0.62, 0.06), Vector3(-0.72, 3.65, -4.3), mat_red, true)

	# Counterweighted wooden toll-boom raised at a 34-degree angle so riders/carts can squeeze under
	_add_static_box(root, "PivotPost", Vector3(0.28, 1.65, 0.28), Vector3(0.0, 0.82, -3.55), mat_dark, true)
	_add_static_box(root, "TollBoom", Vector3(0.16, 0.16, 5.4), Vector3(0.0, 2.38, -1.1), mat_red, true, Vector3(-34.0, 0.0, 0.0))
	_add_static_box(root, "CatchPost", Vector3(0.24, 1.25, 0.24), Vector3(0.0, 0.62, 3.65), mat_dark, true)

	# Stacked confiscated barrels by the sentry shoulder
	_add_static_cyl(root, "TollBarrelA", 0.34, 0.36, 0.86, Vector3(1.55, 0.43, -4.45), mat_oak, true, Vector3.ZERO, 8)
	_add_static_cyl(root, "TollBarrelB", 0.34, 0.36, 0.86, Vector3(2.35, 0.43, -4.65), mat_oak, true, Vector3.ZERO, 8)

	if with_bounty_post:
		_add_static_box(root, "BountyPost", Vector3(0.18, 2.15, 0.18), Vector3(1.45, 1.07, 4.2), mat_dark, true)
		_add_static_box(root, "BountyBoard", Vector3(0.92, 0.72, 0.08), Vector3(1.45, 1.62, 4.04), mat_oak, true)
		_add_static_box(root, "BountyWrit", Vector3(0.68, 0.52, 0.03), Vector3(1.45, 1.62, 3.96), mat_paper, false)

	story_hotspots.append({
		"id": hotspot_id,
		"kind": "discovery",
		"pos": Vector3(road_xz.x, wy, road_xz.y + (4.0 if with_bounty_post else -4.0)),
		"radius": 4.8,
	})


func _build_crashed_smuggler_cart(parent: Node3D, cname: String, xz: Vector2) -> void:
	var wy := sample_corridor_ground_y(xz.x, xz.y)
	var root := Node3D.new()
	root.name = cname
	root.position = Vector3(xz.x, wy, xz.y)
	root.rotation_degrees = Vector3(0.0, 28.0, 0.0)
	parent.add_child(root)

	var mat_oak := _make_hd2d_pbr("SmugCartOak", "tex_oak_planks", Color(0.58, 0.42, 0.28), 0.56, 0.90, 0.0, 0.85)
	var mat_dark := _make_hd2d_pbr("SmugCartDark", "tex_dark_timber", Color(0.32, 0.24, 0.18), 0.60, 0.92, 0.0, 0.88)

	# Tilted cart bed & snapped wheel
	_add_static_box(root, "CartBed", Vector3(2.8, 0.56, 1.45), Vector3(0.0, 0.64, 0.0), mat_oak, true, Vector3(16.0, 0.0, -12.0))
	_add_static_cyl(root, "SnappedWheel", 0.56, 0.56, 0.14, Vector3(-1.35, 0.12, 1.32), mat_dark, true, Vector3(78.0, 22.0, 0.0), 10)
	# Three spilled wine casks rolling down the verge
	_add_static_cyl(root, "WineCask1", 0.34, 0.38, 0.84, Vector3(1.65, 0.36, 0.95), mat_oak, true, Vector3(0.0, 35.0, 90.0), 8)
	_add_static_cyl(root, "WineCask2", 0.34, 0.38, 0.84, Vector3(2.35, 0.36, -0.45), mat_oak, true, Vector3(0.0, -18.0, 90.0), 8)
	_add_static_cyl(root, "WineCask3", 0.32, 0.35, 0.78, Vector3(-0.35, 0.42, 1.65), mat_dark, true, Vector3(8.0, 0.0, 0.0), 8)


func _build_bartel_ash_cage_wreck(parent: Node3D, wname: String, xz: Vector2) -> void:
	var wy := sample_corridor_ground_y(xz.x, xz.y)
	var root := Node3D.new()
	root.name = wname
	root.position = Vector3(xz.x, wy, xz.y)
	root.rotation_degrees = Vector3(0.0, -24.0, 0.0)
	parent.add_child(root)

	var mat_iron := _make_hd2d_pbr("AshCageIron", "tex_weir_stone", Color(0.20, 0.22, 0.26), 0.55, 0.46, 0.78, 0.80)
	var mat_oak := _make_hd2d_pbr("AshCageOak", "tex_dark_timber", Color(0.32, 0.24, 0.18), 0.55, 0.92, 0.0, 0.88)
	var mat_ash := StandardMaterial3D.new()
	mat_ash.albedo_color = Color(0.34, 0.54, 0.72)
	mat_ash.roughness = 0.62
	mat_ash.emission_enabled = true
	mat_ash.emission = Color(0.30, 0.62, 0.92)
	mat_ash.emission_energy_multiplier = 0.85
	var mat_scale := StandardMaterial3D.new()
	mat_scale.albedo_color = Color(0.14, 0.34, 0.40)
	mat_scale.metallic = 0.55
	mat_scale.roughness = 0.32

	# Overturned heavy iron dragon-transport cage chassis (tilted cleanly, zero coplanar faces)
	_add_static_box(root, "WagonChassis", Vector3(3.6, 0.32, 2.15), Vector3(0.0, 0.42, 0.0), mat_oak, true, Vector3(14.0, 0.0, -8.0))
	_add_static_box(root, "CageTopFrame", Vector3(3.4, 0.18, 2.02), Vector3(-0.14, 2.12, 0.28), mat_iron, true, Vector3(14.0, 0.0, -8.0))

	# Vertical bent iron bars (distinctly spaced along cage perimeter)
	var bar_xs := [-1.45, -0.52, 0.52, 1.45]
	for idx in range(bar_xs.size()):
		var bx: float = float(bar_xs[idx])
		var bend_z: float = 18.0 if idx == 1 else (-14.0 if idx == 2 else 0.0)
		_add_static_cyl(root, "CageBarN_%d" % idx, 0.055, 0.055, 1.72, Vector3(bx, 1.28, -0.82), mat_iron, true, Vector3(14.0, 0.0, bend_z), 6)
		_add_static_cyl(root, "CageBarS_%d" % idx, 0.055, 0.055, 1.72, Vector3(bx, 1.24, 0.94), mat_iron, true, Vector3(16.0, 0.0, -bend_z), 6)

	# Three spilled Master Bartel cold-ash casks + cold slate-blue ember residue pools
	_add_static_cyl(root, "AshCask1", 0.34, 0.36, 0.82, Vector3(2.35, 0.38, 0.85), mat_oak, true, Vector3(0.0, 42.0, 90.0), 8)
	_add_static_cyl(root, "AshCask2", 0.34, 0.36, 0.82, Vector3(2.85, 0.38, -0.55), mat_oak, true, Vector3(0.0, -24.0, 90.0), 8)
	_add_static_cyl(root, "AshCask3", 0.32, 0.34, 0.78, Vector3(-2.30, 0.42, 0.95), mat_oak, true, Vector3(12.0, 0.0, 0.0), 8)

	# Cold-ash residue shimmer mounds (exempt from collision/zfight)
	for a_idx in range(2):
		var mound := MeshInstance3D.new()
		mound.name = "ColdAshMound_%d" % a_idx
		var sm := SphereMesh.new()
		sm.radius = 0.42 if a_idx == 0 else 0.32
		sm.height = 0.24
		mound.mesh = sm
		mound.material_override = mat_ash
		mound.position = Vector3(2.45, 0.14, 1.42) if a_idx == 0 else Vector3(3.15, 0.12, -0.10)
		mound.set_meta("col_audit_exempt", true)
		mound.set_meta("zfight_ignore", true)
		root.add_child(mound)
		_ash_ember_nodes.append(mound)

	# Shed sea-wyrm scale wedged beside broken axle wheel
	_add_static_cyl(root, "BrokenAxleWheel", 0.62, 0.62, 0.14, Vector3(-1.95, 0.14, -1.25), mat_oak, true, Vector3(82.0, 14.0, 0.0), 10)
	_add_static_box(root, "ShedWyrmScale", Vector3(0.46, 0.08, 0.34), Vector3(-1.55, 0.26, -1.05), mat_scale, true, Vector3(12.0, 32.0, -10.0))

	var world_pos := Vector3(xz.x, wy, xz.y)
	story_hotspots.append({
		"id": "corridor_b_bartel_wreck",
		"kind": "discovery",
		"pos": world_pos,
		"radius": 5.2,
	})
	_corridor_ash_clues.append({
		"id": "ash_corridor_b_wreck",
		"pos": world_pos + Vector3(0.0, 1.0, 0.0),
		"title": "Bartel's Crashed Ash-Cage",
		"mind_voice": "Halt, %s. Overturned iron beside the brook. Smell that frost and scorched horn? A coastal wyrm fought its way out of Master Bartel's cage right here on the Ghent road." % GameState.player_name,
	})


func _place_glb(parent: Node3D, asset_name: String, inst_name: String, xz_pos: Vector3, yaw_deg: float, sc: float, fallback_col: Vector3) -> void:
	if _loader == null:
		return
	var wy := sample_corridor_ground_y(xz_pos.x, xz_pos.z)
	if wy < -0.15:
		return
	var inst: Node3D = _loader.instantiate_glb(asset_name)
	inst.name = inst_name
	inst.position = Vector3(xz_pos.x, wy - 0.06, xz_pos.z)
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	inst.scale = Vector3.ONE * sc
	_loader.ensure_static_collider(inst, fallback_col, Vector3(0.0, fallback_col.y * 0.5, 0.0))
	parent.add_child(inst)


# ---------------------------------------------------------------------------
# Unified Outer Kingdom Perimeter Bounds (1,605m x 480m — ZERO interior walls!)
# ---------------------------------------------------------------------------

func _build_kingdom_world_bounds() -> void:
	var bounds := StaticBody3D.new()
	bounds.name = "KingdomWorldBounds"
	add_child(bounds)
	var walls := [
		[Vector3(2.0, 28.0, 500.0), Vector3(-610.0, 12.0, 0.0)],
		[Vector3(2.0, 28.0, 500.0), Vector3(995.0, 12.0, 0.0)],
		[Vector3(1620.0, 28.0, 2.0), Vector3(192.5, 12.0, -240.0)],
		[Vector3(1620.0, 28.0, 2.0), Vector3(192.5, 12.0, 240.0)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[0] as Vector3
		cs.shape = bs
		cs.position = w[1] as Vector3
		bounds.add_child(cs)


# ---------------------------------------------------------------------------
# Grand Kingdom Flanders Horizon Ring (Misty rolling hills & distant spires)
# ---------------------------------------------------------------------------

func _build_flanders_horizon_ring() -> void:
	var horizon := Node3D.new()
	horizon.name = "FlandersHorizon"
	horizon.set_meta("col_audit_exempt", true)
	horizon.set_meta("zfight_ignore", true)
	add_child(horizon)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cx := 196.0
	var inner_rx := 806.0
	var inner_rz := 218.0
	var outer_rx := 1380.0
	var outer_rz := 740.0
	var rings := 12
	var segs := 88

	var pts: Array = []
	for ri in range(rings + 1):
		var rt := float(ri) / float(rings)
		var row: Array = []
		for si in range(segs):
			var ang := (float(si) / float(segs)) * TAU
			var dx := cos(ang)
			var dz := sin(ang)
			var sq := 1.0 / maxf(absf(dx), absf(dz))
			var sx := cx + dx * sq * inner_rx
			var sz := dz * sq * inner_rz
			var ox := cx + dx * outer_rx
			var oz := dz * outer_rz
			var blend := rt * rt * 0.45 + rt * 0.55
			var x := lerpf(sx, ox, blend)
			var z := lerpf(sz, oz, blend)
			# Keep western North Sea horizon open & low (x < -580)
			var sea_fade := smoothstep(-650.0, -420.0, x)
			var hill := (14.0 + sin(x * 0.008 + 0.5) * cos(z * 0.011 - 0.3) * 16.0 + sin(x * 0.019 - z * 0.015) * 6.5) * smoothstep(0.0, 0.38, rt) * sea_fade
			var y := lerpf(-0.9, hill, sea_fade)
			var patch := 0.5 + 0.5 * sin(x * 0.012 + z * 0.010)
			var col := Color(0.46, 0.56, 0.38).lerp(Color(0.64, 0.62, 0.44), patch)
			row.append([Vector3(x, y, z), Vector2(x * 0.012, z * 0.012), col])
		pts.append(row)

	for ri in range(rings):
		for si in range(segs):
			var sn := (si + 1) % segs
			var a = pts[ri][si]
			var b = pts[ri][sn]
			var c = pts[ri + 1][sn]
			var d = pts[ri + 1][si]
			for v in [a, c, b, a, d, c]:
				st.set_normal(Vector3.UP)
				st.set_color(v[2])
				st.set_uv(v[1])
				st.add_vertex(v[0])

	st.generate_normals()
	var hills := MeshInstance3D.new()
	hills.name = "KingdomHorizonHills"
	hills.mesh = st.commit()
	var hmat := StandardMaterial3D.new()
	hmat.vertex_color_use_as_albedo = true
	hmat.roughness = 0.95
	hmat.metallic = 0.0
	hmat.metallic_specular = 0.10
	hmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _loader != null:
		var alb: Texture2D = _loader.load_texture("grass_meadow_albedo.png")
		if alb != null:
			hmat.albedo_texture = alb
			hmat.uv1_triplanar = true
			hmat.uv1_world_triplanar = true
			hmat.uv1_scale = Vector3.ONE * 0.08
	hills.material_override = hmat
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hills.set_meta("col_audit_exempt", true)
	hills.set_meta("zfight_ignore", true)
	horizon.add_child(hills)

	# Distant Flemish church spires punctuating the misty horizon
	var spire_defs := [
		[Vector2(-380.0, -340.0), 1.9, 15.0],
		[Vector2(-95.0, -365.0), 2.3, 38.0],
		[Vector2(280.0, -390.0), 2.1, -18.0],
		[Vector2(760.0, -350.0), 2.0, 24.0],
		[Vector2(1140.0, -40.0), 2.5, -10.0],
		[Vector2(540.0, 355.0), 2.0, 42.0],
		[Vector2(-240.0, 345.0), 1.85, -32.0],
	]
	if _loader != null:
		for i in range(spire_defs.size()):
			var sp: Vector2 = spire_defs[i][0]
			var spire: Node3D = _loader.instantiate_glb("distant_church_spire")
			spire.name = "KingdomSpire_%d" % i
			spire.position = Vector3(sp.x, 8.0, sp.y)
			spire.rotation_degrees = Vector3(0.0, float(spire_defs[i][2]), 0.0)
			spire.scale = Vector3.ONE * float(spire_defs[i][1])
			_mark_exempt_recursive(spire)
			horizon.add_child(spire)


# ---------------------------------------------------------------------------
# Lightweight Distant District Skyline Proxies (visible until streamed in)
# ---------------------------------------------------------------------------

func _build_district_proxies() -> void:
	var mat_stone := _make_hd2d_pbr("ProxyStone", "tex_limestone_ashlar", Color(0.68, 0.64, 0.58), 0.16, 0.92, 0.0, 0.55)
	var mat_stone_dk := _make_hd2d_pbr("ProxyStoneDark", "tex_weir_stone", Color(0.42, 0.41, 0.40), 0.16, 0.94, 0.0, 0.60)
	var mat_brick := _make_hd2d_pbr("ProxyBrick", "tex_flemish_brick", Color(0.68, 0.50, 0.42), 0.18, 0.92, 0.0, 0.55)
	var mat_slate := _make_hd2d_pbr("ProxySlate", "tex_slate_roof", Color(0.24, 0.26, 0.30), 0.20, 0.90, 0.0, 0.45)
	var mat_clay := _make_hd2d_pbr("ProxyClay", "tex_clay_roof", Color(0.66, 0.38, 0.26), 0.20, 0.90, 0.0, 0.45)
	var mat_oak := _make_hd2d_pbr("ProxyOak", "tex_dark_timber", Color(0.46, 0.35, 0.26), 0.22, 0.92, 0.0, 0.50)
	var mat_sail := _make_hd2d_pbr("ProxySail", "tex_sail_canvas", Color(0.84, 0.78, 0.64), 0.25, 0.94, 0.0, 0.35)

	# 1. Port of Bruges Proxy (-560, 0, 0): Bruges Belfry + De Zwaan masts + harbor warehouses
	var p_bruges := Node3D.new()
	p_bruges.name = "Proxy_port_of_bruges"
	p_bruges.position = BRUGES_ORIGIN
	_add_proxy_box(p_bruges, "BrugesBelfryBase", Vector3(11.0, 26.0, 11.0), Vector3(18.0, 13.0, -24.0), mat_brick)
	_add_proxy_cyl(p_bruges, "BrugesBelfryOct", 4.2, 4.8, 15.0, Vector3(18.0, 33.0, -24.0), mat_stone, 8)
	_add_proxy_cyl(p_bruges, "BrugesBelfryCap", 0.5, 4.5, 9.0, Vector3(18.0, 44.5, -24.0), mat_slate, 8)
	_add_proxy_box(p_bruges, "DeZwaanHull", Vector3(6.8, 5.2, 22.0), Vector3(-16.8, 2.2, 4.0), mat_oak)
	_add_proxy_cyl(p_bruges, "DeZwaanMastMain", 0.35, 0.48, 22.0, Vector3(-16.8, 14.0, 4.0), mat_oak, 6)
	_add_proxy_cyl(p_bruges, "DeZwaanMastFore", 0.26, 0.36, 15.0, Vector3(-16.8, 10.5, -5.0), mat_oak, 6)
	_add_proxy_box(p_bruges, "DeZwaanYard", Vector3(12.0, 0.45, 0.45), Vector3(-16.8, 18.0, 4.0), mat_oak)
	_add_proxy_box(p_bruges, "WarehouseA", Vector3(10.0, 8.0, 18.0), Vector3(-2.0, 4.0, -15.5), mat_brick)
	_add_proxy_box(p_bruges, "WarehouseARoof", Vector3(10.8, 4.8, 18.6), Vector3(-2.0, 9.8, -15.5), mat_clay)
	_add_proxy_box(p_bruges, "HarborRowB", Vector3(11.0, 7.2, 16.0), Vector3(18.0, 3.6, 14.0), mat_stone)
	_add_proxy_box(p_bruges, "HarborRowBRoof", Vector3(11.6, 4.2, 16.4), Vector3(18.0, 8.8, 14.0), mat_slate)
	_register_proxy("port_of_bruges", p_bruges)

	# 2. Ghent City Proxy (-200, 0, 0): Gravensteen Keep + Ghent Belfry + Korenlei rooftops
	var p_ghent := Node3D.new()
	p_ghent.name = "Proxy_ghent_city"
	p_ghent.position = GHENT_ORIGIN
	_add_proxy_box(p_ghent, "GravensteenKeep", Vector3(20.0, 22.0, 18.0), Vector3(-56.0, 11.0, -54.0), mat_stone_dk)
	_add_proxy_cyl(p_ghent, "KeepTurretNW", 3.2, 3.4, 24.0, Vector3(-68.0, 12.0, -64.0), mat_stone_dk, 8)
	_add_proxy_cyl(p_ghent, "KeepTurretNE", 3.2, 3.4, 24.0, Vector3(-44.0, 12.0, -64.0), mat_stone_dk, 8)
	_add_proxy_cyl(p_ghent, "KeepTurretSW", 3.2, 3.4, 24.0, Vector3(-68.0, 12.0, -44.0), mat_stone_dk, 8)
	_add_proxy_cyl(p_ghent, "KeepTurretSE", 3.2, 3.4, 24.0, Vector3(-44.0, 12.0, -44.0), mat_stone_dk, 8)
	_add_proxy_box(p_ghent, "GhentBelfryTower", Vector3(10.5, 34.0, 10.5), Vector3(44.0, 17.0, -24.0), mat_stone)
	_add_proxy_cyl(p_ghent, "GhentBelfrySpire", 0.5, 5.2, 16.0, Vector3(44.0, 41.5, -24.0), mat_slate, 4, Vector3(0.0, 45.0, 0.0))
	_add_proxy_box(p_ghent, "StNickNave", Vector3(16.0, 13.0, 28.0), Vector3(46.0, 6.5, -48.0), mat_stone_dk)
	_add_proxy_cyl(p_ghent, "StNickSpire", 0.4, 4.4, 15.0, Vector3(46.0, 20.5, -48.0), mat_slate, 8)
	_add_proxy_box(p_ghent, "KorenleiRow", Vector3(10.0, 11.0, 54.0), Vector3(-25.0, 5.5, -18.0), mat_brick)
	_add_proxy_box(p_ghent, "GrasleiRow", Vector3(10.0, 11.0, 54.0), Vector3(25.0, 5.5, 16.0), mat_stone)
	_register_proxy("ghent_city", p_ghent)

	# 3. Brabant Fens Proxy (+320, 0, 0): Water-Mill + Bastion + Ridge Windmill & Church
	var p_brabant := Node3D.new()
	p_brabant.name = "Proxy_brabant_fens"
	p_brabant.position = BRABANT_ORIGIN
	_add_proxy_box(p_brabant, "BrabantMill", Vector3(12.0, 8.5, 10.0), Vector3(-62.0, 4.8, 14.0), mat_brick)
	_add_proxy_box(p_brabant, "BrabantMillRoof", Vector3(12.8, 4.8, 10.6), Vector3(-62.0, 10.8, 14.0), mat_slate)
	_add_proxy_box(p_brabant, "WeirBastion", Vector3(20.0, 15.0, 18.0), Vector3(68.0, 12.0, -86.0), mat_stone_dk)
	_add_proxy_cyl(p_brabant, "BastionTowerA", 3.4, 3.6, 18.0, Vector3(58.0, 13.5, -76.0), mat_stone_dk, 8)
	_add_proxy_cyl(p_brabant, "BastionTowerB", 3.4, 3.6, 18.0, Vector3(78.0, 13.5, -96.0), mat_stone_dk, 8)
	_add_proxy_cyl(p_brabant, "RidgeChurchSpire", 0.5, 4.2, 22.0, Vector3(96.0, 22.0, 82.0), mat_slate, 8)
	_add_proxy_box(p_brabant, "RidgeChurchNave", Vector3(14.0, 9.5, 12.0), Vector3(96.0, 13.5, 82.0), mat_stone)
	_add_windmill_proxy(p_brabant, Vector3(114.0, 9.6, 94.0), mat_oak, mat_sail)
	_register_proxy("brabant_fens", p_brabant)

	# 4. Heverlee Valley Proxy (+820, 0, 0): Church Hill Spire + Windmill Ridge + Village roofs
	var p_heverlee := Node3D.new()
	p_heverlee.name = "Proxy_heverlee_valley"
	p_heverlee.position = HEVERLEE_ORIGIN
	_add_proxy_box(p_heverlee, "StMartinNave", Vector3(16.0, 10.5, 22.0), Vector3(-16.0, 11.5, -112.0), mat_stone)
	_add_proxy_cyl(p_heverlee, "StMartinSpire", 0.45, 4.0, 22.0, Vector3(-16.0, 25.5, -112.0), mat_slate, 8)
	_add_windmill_proxy(p_heverlee, Vector3(112.0, 8.5, -24.0), mat_oak, mat_sail)
	_add_proxy_box(p_heverlee, "VillageClusterA", Vector3(14.0, 7.0, 12.0), Vector3(-14.0, 3.5, -4.0), mat_brick)
	_add_proxy_box(p_heverlee, "VillageClusterARoof", Vector3(14.8, 4.2, 12.8), Vector3(-14.0, 8.5, -4.0), mat_clay)
	_add_proxy_box(p_heverlee, "VillageClusterB", Vector3(12.0, 6.5, 11.0), Vector3(26.0, 3.2, -18.0), mat_stone)
	_add_proxy_box(p_heverlee, "VillageClusterBRoof", Vector3(12.8, 4.0, 11.8), Vector3(26.0, 7.8, -18.0), mat_clay)
	_register_proxy("heverlee_valley", p_heverlee)


func _add_windmill_proxy(parent: Node3D, base_pos: Vector3, mat_oak: Material, mat_sail: Material) -> void:
	_add_proxy_cyl(parent, "MillTower", 2.4, 3.8, 12.0, base_pos + Vector3(0.0, 6.0, 0.0), mat_oak, 8)
	var pivot := Node3D.new()
	pivot.name = "MillSailsPivot"
	pivot.position = base_pos + Vector3(-2.8, 9.8, 0.0)
	parent.add_child(pivot)
	_add_proxy_box(pivot, "SailBarV", Vector3(0.35, 14.0, 1.45), Vector3.ZERO, mat_sail)
	_add_proxy_box(pivot, "SailBarH", Vector3(0.35, 1.45, 14.0), Vector3(-0.36, 0.0, 0.0), mat_sail)
	_proxy_sails.append(pivot)


func _register_proxy(region_id: String, proxy: Node3D) -> void:
	_mark_exempt_recursive(proxy)
	add_child(proxy)
	_proxies[region_id] = proxy


func _mark_exempt_recursive(node: Node) -> void:
	node.set_meta("col_audit_exempt", true)
	node.set_meta("zfight_ignore", true)
	for ch in node.get_children():
		_mark_exempt_recursive(ch)


func _add_proxy_box(parent: Node3D, bname: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = bname
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_proxy_cyl(parent: Node3D, cname: String, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, segs: int = 8, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.name = cname
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# ---------------------------------------------------------------------------
# Shared Helpers (PBR materials, static collided primitives)
# ---------------------------------------------------------------------------

func _load_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		return load(res_path) as Texture2D
	return null


func _make_hd2d_pbr(key: String, tex_base: String, tint: Color, uv_scale: float = 0.50, rough: float = 0.88, metal: float = 0.0, normal_scale: float = 0.85) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.resource_name = key
	mat.albedo_color = tint
	var alb := _load_tex("res://assets/hd2d/textures/%s.png" % tex_base)
	if alb != null:
		mat.albedo_texture = alb
	var nrm := _load_tex("res://assets/hd2d/textures/%s_n.png" % tex_base)
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = normal_scale
	mat.roughness = rough
	mat.metallic = metal
	if metal <= 0.02:
		mat.metallic_specular = 0.14
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = mat
	return mat


func _add_static_box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material, cast_sh: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = box_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = box_name + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_static_cyl(parent: Node3D, cname: String, r_top: float, r_bot: float, height: float, pos: Vector3, mat: Material, cast_sh: bool = true, rot_deg: Vector3 = Vector3.ZERO, segs: int = 8) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = cname
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	mi.name = cname + "_Mesh"
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(r_top, r_bot)
	sh.height = height
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb
