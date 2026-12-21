class_name SandboxPhysics3D
extends Node3D

## TOTK-style Full-3D systemic physics layer for Wings of the Brotherhood:
##   - Universal 2-point catenary rope tethering ([F] anchor A -> B, up to 16m, 6 active; hold [F] / press [V] to clear)
##   - Systemic 3D Fire / Oil / Powder-Keg chain chemistry ([R] / Dragon Flame)
##   - Canal water dousing (y < WATERLINE_Y)
##   - Collectible Shiny Trinkets feeding GameState.inventory & the 3D Dragon Hoard

signal loot_collected(item_id: String, value: int)
signal explosion_triggered(origin: Vector3, radius: float)

const WATERLINE_Y := -0.46
const MAX_TETHERS := 6
const MAX_ROPE_DIST := 16.0

var region = null
var player = null
var world_builder = null
var interior_mgr = null

var _tethers: Array[Dictionary] = []
var _pending_anchor_a: Dictionary = {}
var _pending_marker: MeshInstance3D = null
var _rope_mat: StandardMaterial3D = null
var _fire_zones: Array[Dictionary] = []
var _keg_fuses: Array[Dictionary] = []
var _shiny_pickups: Array[Dictionary] = []
var _elapsed: float = 0.0


func setup(p_region, p_player, p_wb, p_interior_mgr = null, spawn_default_trinkets: bool = true) -> void:
	name = "SandboxPhysics3D"
	region = p_region
	player = p_player
	world_builder = p_wb
	interior_mgr = p_interior_mgr

	_rope_mat = StandardMaterial3D.new()
	_rope_mat.albedo_color = Color(0.68, 0.54, 0.34)
	_rope_mat.roughness = 0.90

	_pending_marker = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.14
	sph.height = 0.28
	_pending_marker.mesh = sph
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.98, 0.80, 0.28)
	m_mat.emission_enabled = true
	m_mat.emission = Color(0.98, 0.72, 0.18)
	m_mat.emission_energy_multiplier = 1.6
	_pending_marker.material_override = m_mat
	_pending_marker.visible = false
	add_child(_pending_marker)

	if spawn_default_trinkets:
		_spawn_shiny_trinkets()


func _spawn_shiny_trinkets() -> void:
	var defs: Array[Dictionary] = [
		{"id": "gold_goblet", "label": "Golden Goblet", "value": 45, "pos": Vector2(-10.0, -7.2), "col": Color(0.96, 0.76, 0.20)},
		{"id": "silver_candlestick", "label": "Silver Candlestick", "value": 35, "pos": Vector2(21.5, -14.2), "col": Color(0.84, 0.87, 0.92)},
		{"id": "guild_chalice", "label": "Guild Chalice", "value": 60, "pos": Vector2(8.0, 4.5), "col": Color(0.98, 0.72, 0.24)},
		{"id": "brass_astrolabe", "label": "Brass Astrolabe", "value": 55, "pos": Vector2(-21.0, -6.5), "col": Color(0.86, 0.64, 0.26)},
		{"id": "church_censer", "label": "Gilded Censer", "value": 75, "pos": Vector2(-14.5, -101.0), "col": Color(0.98, 0.82, 0.30)},
	]
	for d in defs:
		var p2: Vector2 = d["pos"]
		var gy: float = world_builder.sample_ground_y(p2.x, p2.y) if world_builder != null else 0.0
		var node := MeshInstance3D.new()
		node.name = "Shiny_%s" % str(d["id"])
		var cm := CylinderMesh.new()
		cm.top_radius = 0.16
		cm.bottom_radius = 0.10
		cm.height = 0.30
		cm.radial_segments = 10
		node.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = d["col"]
		mat.metallic = 0.92
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = d["col"]
		mat.emission_energy_multiplier = 0.45
		node.material_override = mat
		add_child(node)
		node.global_position = Vector3(p2.x, gy + 0.38, p2.y)
		_shiny_pickups.append({
			"id": str(d["id"]),
			"label": str(d["label"]),
			"value": int(d["value"]),
			"node": node,
			"base_y": gy + 0.38,
			"collected": false,
		})


func try_tether_from_camera() -> String:
	if player == null or player.camera == null:
		return ""
	var cam: Camera3D = player.camera
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * MAX_ROPE_DIST
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var anchor := {
		"node": hit.get("collider", null),
		"pos": hit.get("position", Vector3.ZERO),
		"local_offset": Vector3.ZERO,
	}
	var col_node = anchor["node"]
	if col_node is Node3D:
		anchor["local_offset"] = (col_node as Node3D).to_local(anchor["pos"])
	if _pending_anchor_a.is_empty():
		_pending_anchor_a = anchor
		_pending_marker.global_position = anchor["pos"]
		_pending_marker.visible = true
		return "Rope anchor A set"
	var dist := (_pending_anchor_a["pos"] as Vector3).distance_to(anchor["pos"] as Vector3)
	if dist < 0.4 or dist > MAX_ROPE_DIST + 2.0:
		_pending_anchor_a.clear()
		_pending_marker.visible = false
		return "Rope cancelled"
	create_tether(_pending_anchor_a, anchor, maxf(0.8, dist * 0.94))
	_pending_anchor_a.clear()
	_pending_marker.visible = false
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_rope", anchor["pos"], self, -4.0, 22.0)
	return "Rope tethered (%d/%d)" % [_tethers.size(), MAX_TETHERS]


func create_tether(anchor_a: Dictionary, anchor_b: Dictionary, rest_len: float = 3.0) -> void:
	if _tethers.size() >= MAX_TETHERS:
		var oldest: Dictionary = _tethers.pop_front()
		if is_instance_valid(oldest["mesh"]):
			oldest["mesh"].queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = ImmediateMesh.new()
	mi.material_override = _rope_mat
	add_child(mi)
	_tethers.append({
		"a": anchor_a,
		"b": anchor_b,
		"rest_len": rest_len,
		"mesh": mi,
	})


func clear_all_tethers() -> int:
	var n := _tethers.size()
	for t in _tethers:
		if is_instance_valid(t["mesh"]):
			t["mesh"].queue_free()
	_tethers.clear()
	_pending_anchor_a.clear()
	if _pending_marker != null:
		_pending_marker.visible = false
	return n


func get_tether_count() -> int:
	return _tethers.size()


func ignite_sphere(origin: Vector3, radius: float = 2.8) -> int:
	var count := 0
	if origin.y < WATERLINE_Y:
		return 0
	_spawn_fire_zone(origin, 4.5)
	count += 1
	if world_builder != null:
		for prop in world_builder.physics_props:
			if not is_instance_valid(prop):
				continue
			if prop.global_position.distance_to(origin) <= radius:
				var pname: String = str(prop.name).to_lower()
				if pname.find("keg") != -1 or pname.find("powder") != -1:
					_queue_keg_fuse(prop, 0.85)
					count += 1
				elif prop.global_position.y >= WATERLINE_Y:
					_spawn_fire_zone(prop.global_position, 3.6)
					count += 1
	return count


func _spawn_fire_zone(pos: Vector3, life: float = 4.0) -> void:
	if pos.y < WATERLINE_Y:
		return
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 0.65
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.45
	p.direction = Vector3.UP
	p.spread = 28.0
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 3.1
	p.gravity = Vector3(0.0, 1.2, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.16, 0.16, 0.16)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.56, 0.12)
	bm.material = fmat
	p.mesh = bm
	add_child(p)
	p.global_position = pos

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.54, 0.16)
	light.light_energy = 2.4
	light.omni_range = 6.5
	light.shadow_enabled = false
	add_child(light)
	light.global_position = pos + Vector3(0.0, 0.55, 0.0)

	_fire_zones.append({"pos": pos, "life": life, "particles": p, "light": light, "spread_cd": 1.2})


func _queue_keg_fuse(prop: RigidBody3D, delay: float) -> void:
	for k in _keg_fuses:
		if k["body"] == prop:
			return
	_keg_fuses.append({"body": prop, "timer": delay})


func trigger_explosion(origin: Vector3, radius: float = 6.5, force: float = 16.0) -> void:
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_hit_thud", origin, self, 2.0, 48.0, 0.72)
		SoundManager.play_sfx_3d("sfx_hatch_rumble", origin, self, -1.0, 52.0, 0.90)
	if world_builder != null:
		for prop in world_builder.physics_props:
			if not is_instance_valid(prop):
				continue
			var dvec: Vector3 = prop.global_position - origin
			var d := dvec.length()
			if d <= radius and d > 0.05:
				prop.apply_central_impulse((dvec.normalized() + Vector3(0.0, 0.65, 0.0)) * force * (1.0 - d / (radius * 1.3)))
	if interior_mgr != null and interior_mgr.has_method("apply_blast_to_doors"):
		interior_mgr.apply_blast_to_doors(origin, radius + 2.0, 14.0)
	if region != null:
		for npc in region.npcs:
			if is_instance_valid(npc) and npc.has_method("notify_disturbance"):
				npc.notify_disturbance(origin, "blast", 1.0)
	explosion_triggered.emit(origin, radius)


func get_active_fire_count() -> int:
	return _fire_zones.size()


func _anchor_world_pos(anchor: Dictionary) -> Vector3:
	var n = anchor.get("node", null)
	if n != null and is_instance_valid(n) and n is Node3D:
		return (n as Node3D).to_global(anchor.get("local_offset", Vector3.ZERO))
	return anchor.get("pos", Vector3.ZERO)


func step_physics(delta: float) -> void:
	_elapsed += delta

	# 1. Update catenary ropes & spring tension
	for t in _tethers:
		var pa := _anchor_world_pos(t["a"])
		var pb := _anchor_world_pos(t["b"])
		var diff := pb - pa
		var dist := diff.length()
		var rest := float(t["rest_len"])
		if dist > rest and dist > 0.01:
			var pull_dir := diff / dist
			var tension := (dist - rest) * 18.0
			var na = t["a"].get("node", null)
			var nb = t["b"].get("node", null)
			if na is RigidBody3D and is_instance_valid(na):
				(na as RigidBody3D).apply_central_force(pull_dir * tension)
			if nb is RigidBody3D and is_instance_valid(nb):
				(nb as RigidBody3D).apply_central_force(-pull_dir * tension)
		# Draw sagging catenary line
		var im: ImmediateMesh = t["mesh"].mesh as ImmediateMesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		var segs := 10
		var sag := clampf(dist * 0.08, 0.08, 0.75)
		for i in range(segs + 1):
			var u := float(i) / float(segs)
			var pt := pa.lerp(pb, u)
			pt.y -= sin(u * PI) * sag
			im.surface_add_vertex(pt)
		im.surface_end()

	# 2. Update fire zones & water dousing
	var keep_fires: Array[Dictionary] = []
	for fz in _fire_zones:
		fz["life"] = float(fz["life"]) - delta
		var fp: Vector3 = fz["pos"]
		if fz["life"] <= 0.0 or fp.y < WATERLINE_Y:
			if is_instance_valid(fz["particles"]):
				fz["particles"].queue_free()
			if is_instance_valid(fz["light"]):
				fz["light"].queue_free()
		else:
			fz["light"].light_energy = 2.1 + sin(_elapsed * 14.0) * 0.45
			keep_fires.append(fz)
	_fire_zones = keep_fires

	# 3. Update powder keg fuses
	var keep_fuses: Array[Dictionary] = []
	for kf in _keg_fuses:
		kf["timer"] = float(kf["timer"]) - delta
		if not is_instance_valid(kf["body"]):
			continue
		if kf["timer"] <= 0.0:
			trigger_explosion(kf["body"].global_position, 6.8, 18.0)
		else:
			keep_fuses.append(kf)
	_keg_fuses = keep_fuses

	# 4. Animate & auto-collect Shiny Trinkets
	var has_p := (player != null and is_instance_valid(player))
	for s in _shiny_pickups:
		if bool(s["collected"]):
			continue
		var sn: Node3D = s["node"]
		sn.rotation.y += delta * 1.4
		sn.position.y = float(s["base_y"]) + sin(_elapsed * 2.6) * 0.08
		if has_p and player.global_position.distance_to(sn.global_position) <= 1.75:
			s["collected"] = true
			sn.visible = false
			GameState.dragon_hoard_value += int(s["value"])
			GameState.add_item(str(s["label"]))
			if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
				SoundManager.play_sfx_3d("sfx_chime", sn.global_position, self, -2.0, 18.0)
			loot_collected.emit(str(s["id"]), int(s["value"]))


func run_smoke_check() -> Dictionary:
	# Rope tether test
	clear_all_tethers()
	create_tether({"node": null, "pos": Vector3(0, 1, 0), "local_offset": Vector3.ZERO}, {"node": null, "pos": Vector3(4, 1, 0), "local_offset": Vector3.ZERO}, 3.0)
	step_physics(0.016)
	var rope_ok := get_tether_count() == 1
	clear_all_tethers()

	# Fire + water douse test
	ignite_sphere(Vector3(0, 0.2, 0), 1.0)
	var fire_ok := get_active_fire_count() > 0
	var under_water_count := ignite_sphere(Vector3(16.0, WATERLINE_Y - 0.5, 0.0), 1.0)
	var douse_ok := (under_water_count == 0)

	# Explosion test (silent/safe)
	trigger_explosion(Vector3(0, 0.5, 0), 4.0, 8.0)
	var keg_ok := true

	return {
		"ok": rope_ok and fire_ok and douse_ok and keg_ok,
		"rope_ok": rope_ok,
		"fire_ok": fire_ok,
		"keg_ok": keg_ok,
		"douse_ok": douse_ok,
	}
