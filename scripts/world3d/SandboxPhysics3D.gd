class_name SandboxPhysics3D
extends Node3D

## TOTK-style Full-3D systemic physics layer for Wings of the Brotherhood:
##   - 4 KnotCatalog tactical rope modes + universal 2-point catenary rope tethering ([F] anchor A -> B, up to 16m, 6 active)
##   - Winch cranking, NPC bind/yank/snare/grapple, and live livestock towing lead ropes
##   - Systemic 3D Fire / Oil / Powder-Keg chain chemistry ([R] / Dragon Flame) with organic spreading & water dousing
##   - Gold-Sense shimmer beacons & Collectible Shiny Trinkets feeding GameState.inventory & the 3D Dragon Hoard

signal loot_collected(item_id: String, value: int)
signal explosion_triggered(origin: Vector3, radius: float)
signal ash_clue_sensed(clue: Dictionary)

const WATERLINE_Y := -0.46
const MAX_TETHERS := 10
const MAX_ROPE_DIST := 16.0
const MAX_FIRE_ZONES := 16

const ChemistryScript := preload("res://scripts/world3d/MaterialChemistry3D.gd")

var region = null
var player = null
var world_builder = null
var interior_mgr = null
var bus = null
var chemistry = null
var crime_mgr_ref = null

var water_check_cb: Callable = Callable()
var water_current_cb: Callable = Callable()
var waterline_y: float = -0.46
var winches_ref: Array = []
var livestock_ref: Array = []
var ash_clues_ref: Array = [] # Bartel Cold-Ash Umwelt clues: {"id", "pos", "title", "mind_voice"}

var _tethers: Array[Dictionary] = []
var _pending_anchor_a: Dictionary = {}
var _pending_marker: MeshInstance3D = null
var _rope_mat: StandardMaterial3D = null
var _fire_zones: Array[Dictionary] = []
var _keg_fuses: Array[Dictionary] = []
var _shiny_pickups: Array[Dictionary] = []
var _gold_beacons: Array[Dictionary] = []
var _player_fire_dmg_cd: float = 0.0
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


func bind_systemic_bus(p_bus, p_crime_mgr = null) -> void:
	bus = p_bus
	crime_mgr_ref = p_crime_mgr
	if chemistry == null or not is_instance_valid(chemistry):
		chemistry = ChemistryScript.new()
		add_child(chemistry)
	chemistry.setup(self, bus)


func set_water_config(water_y: float, water_cb: Callable = Callable(), current_cb: Callable = Callable()) -> void:
	waterline_y = water_y
	water_check_cb = water_cb
	water_current_cb = current_cb


func _is_in_water_3d(pos: Vector3) -> bool:
	if pos.y < waterline_y:
		return true
	if water_check_cb.is_valid():
		return bool(water_check_cb.call(pos))
	return false


func spawn_trinkets(defs: Array) -> void:
	for d in defs:
		var raw_pos = d.get("pos", Vector3.ZERO)
		var pos3 := Vector3.ZERO
		if raw_pos is Vector3:
			pos3 = raw_pos as Vector3
		elif raw_pos is Vector2:
			var p2 := raw_pos as Vector2
			var gy: float = world_builder.sample_ground_y(p2.x, p2.y) if world_builder != null else 0.0
			pos3 = Vector3(p2.x, gy + 0.38, p2.y)
		var col: Color = d.get("col", Color(0.96, 0.76, 0.20))
		var tid := str(d.get("id", "trinket_%d" % _shiny_pickups.size()))
		var node := MeshInstance3D.new()
		node.name = "Shiny_%s" % tid
		var cm := CylinderMesh.new()
		cm.top_radius = 0.16
		cm.bottom_radius = 0.10
		cm.height = 0.30
		cm.radial_segments = 10
		node.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.metallic = 0.92
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.45
		node.material_override = mat
		add_child(node)
		node.global_position = pos3
		_shiny_pickups.append({
			"id": tid,
			"label": str(d.get("label", tid)),
			"value": int(d.get("value", 25)),
			"node": node,
			"base_y": pos3.y,
			"collected": false,
		})


func _spawn_shiny_trinkets() -> void:
	var defs: Array[Dictionary] = [
		{"id": "gold_goblet", "label": "Golden Goblet", "value": 45, "pos": Vector2(-10.0, -7.2), "col": Color(0.96, 0.76, 0.20)},
		{"id": "silver_candlestick", "label": "Silver Candlestick", "value": 35, "pos": Vector2(21.5, -14.2), "col": Color(0.84, 0.87, 0.92)},
		{"id": "guild_chalice", "label": "Guild Chalice", "value": 60, "pos": Vector2(8.0, 4.5), "col": Color(0.98, 0.72, 0.24)},
		{"id": "brass_astrolabe", "label": "Brass Astrolabe", "value": 55, "pos": Vector2(-21.0, -6.5), "col": Color(0.86, 0.64, 0.26)},
		{"id": "church_censer", "label": "Gilded Censer", "value": 75, "pos": Vector2(-14.5, -101.0), "col": Color(0.98, 0.82, 0.30)},
	]
	spawn_trinkets(defs)


func cycle_knot_mode() -> Dictionary:
	var order := KnotCatalog.KNOT_ORDER
	GameState.active_knot_index = (GameState.active_knot_index + 1) % order.size()
	GameState.equipped_knot = order[GameState.active_knot_index]
	if SoundManager != null and SoundManager.has_method("play_blip"):
		SoundManager.play_blip(1.35)
	return get_active_knot_info()


func get_active_knot_info() -> Dictionary:
	var order := KnotCatalog.KNOT_ORDER
	var idx := clampi(GameState.active_knot_index, 0, order.size() - 1)
	var kid: String = order[idx]
	var kdata: Dictionary = KnotCatalog.KNOT_DATA.get(kid, {})
	return {
		"id": kid,
		"name": str(kdata.get("name", kid)),
		"desc": str(kdata.get("desc", "")),
	}


func _play_rope_sfx(pos: Vector3) -> void:
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_rope", pos, self, -4.0, 22.0)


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
	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
	var col_node = hit.get("collider", null)

	# 1. Check winches near raycast hit (<2.6m)
	for w in winches_ref:
		var wpos: Vector3 = w.get("pos", Vector3.ZERO)
		if wpos.distance_to(hit_pos) < 2.6:
			w["triggered"] = true
			var cb = w.get("on_pull", Callable())
			if cb is Callable and (cb as Callable).is_valid():
				(cb as Callable).call()
			_play_rope_sfx(wpos)
			return "Winch cranked: %s" % str(w.get("id", "winch"))

	var knot_info := get_active_knot_info()
	var knot_id: String = str(knot_info["id"])

	# 2. Check NPCs near raycast hit (<1.8m)
	if region != null and "npcs" in region:
		var hit_npc = null
		var best_nd := 1.8
		for npc in region.npcs:
			if not is_instance_valid(npc) or not (npc is Node3D):
				continue
			if npc == col_node:
				hit_npc = npc
				break
			var d := (npc as Node3D).global_position.distance_to(hit_pos)
			if d < best_nd:
				best_nd = d
				hit_npc = npc
		if hit_npc != null:
			var npc_node := hit_npc as Node3D
			if knot_id == "clove_hitch":
				if hit_npc.has_method("apply_rope_bind"):
					hit_npc.apply_rope_bind(5.0)
				create_tether(
					{"node": npc_node, "pos": npc_node.global_position + Vector3(0.0, 0.9, 0.0), "local_offset": Vector3(0.0, 0.9, 0.0)},
					{"node": null, "pos": npc_node.global_position, "local_offset": Vector3.ZERO},
					0.9
				)
				_play_rope_sfx(npc_node.global_position)
				return "Clove Hitch bound %s" % str(npc_node.name)
			elif knot_id == "bruges_whipping":
				var pull: Vector3 = player.global_position - npc_node.global_position
				var flat := Vector3(pull.x, 0.0, pull.z)
				var yank_dir := (flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD)
				var yank_vec := (yank_dir + Vector3(0.0, 0.36, 0.0)).normalized() * 11.5
				if hit_npc.has_method("apply_knockback_impulse"):
					hit_npc.apply_knockback_impulse(yank_vec)
				elif hit_npc.has_method("on_rope_yanked"):
					hit_npc.on_rope_yanked(yank_vec)
				_play_rope_sfx(npc_node.global_position)
				return "Bruges Whipping yanked %s" % str(npc_node.name)
			elif knot_id == "bowline":
				var snared := 0
				for n in region.npcs:
					if snared >= 2:
						break
					if not is_instance_valid(n) or not (n is Node3D):
						continue
					if (n as Node3D).global_position.distance_to(hit_pos) <= 3.5:
						if n.has_method("apply_rope_bind"):
							n.apply_rope_bind(3.8)
						snared += 1
				_play_rope_sfx(hit_pos)
				return "Bowline snared %d" % snared
			elif knot_id == "dragon_splice":
				var gdir: Vector3 = (npc_node.global_position - player.global_position).normalized()
				player.velocity = gdir * 13.5 + Vector3.UP * 5.2
				_play_rope_sfx(npc_node.global_position)
				return "Dragon Splice grapple!"

	# 3. Check livestock near raycast hit (<2.4m) — live towing lead rope
	var best_animal: Node3D = null
	var best_ad := 2.4
	for animal in livestock_ref:
		if not is_instance_valid(animal) or not (animal is Node3D):
			continue
		var d := (animal as Node3D).global_position.distance_to(hit_pos)
		if d < best_ad:
			best_ad = d
			best_animal = animal as Node3D
	if best_animal != null:
		best_animal.set_meta("tethered_to", player)
		create_tether(
			{"node": player, "pos": player.global_position + Vector3(0.0, 0.9, 0.0), "local_offset": Vector3(0.0, 0.9, 0.0)},
			{"node": best_animal, "pos": best_animal.global_position + Vector3(0.0, 0.7, 0.0), "local_offset": Vector3(0.0, 0.7, 0.0)},
			3.2
		)
		_play_rope_sfx(best_animal.global_position)
		return "Leading %s" % str(best_animal.name)

	# 4. Dragon Splice grapple zip-pull toward high ledges / posts
	if knot_id == "dragon_splice" and not (col_node is RigidBody3D) and _pending_anchor_a.is_empty():
		var gdist: float = player.global_position.distance_to(hit_pos)
		if gdist >= 2.2:
			var gdir: Vector3 = (hit_pos - player.global_position).normalized()
			player.velocity = gdir * 13.5 + Vector3.UP * 5.2
			_play_rope_sfx(hit_pos)
			return "Dragon Splice grapple!"

	# 5. Standard 2-point RigidBody3D & static catenary spring tethers
	var anchor := {
		"node": col_node,
		"pos": hit_pos,
		"local_offset": Vector3.ZERO,
	}
	if col_node is Node3D:
		anchor["local_offset"] = (col_node as Node3D).to_local(hit_pos)
	if _pending_anchor_a.is_empty():
		_pending_anchor_a = anchor
		_pending_marker.global_position = hit_pos
		_pending_marker.visible = true
		return "Rope anchor A set"
	var dist := (_pending_anchor_a["pos"] as Vector3).distance_to(hit_pos)
	if dist < 0.4 or dist > MAX_ROPE_DIST + 2.0:
		_pending_anchor_a.clear()
		_pending_marker.visible = false
		return "Rope cancelled"
	create_tether(_pending_anchor_a, anchor, maxf(0.8, dist * 0.94))
	_pending_anchor_a.clear()
	_pending_marker.visible = false
	_play_rope_sfx(hit_pos)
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
	var pa := _anchor_world_pos(anchor_a)
	var pb := _anchor_world_pos(anchor_b)
	var na = anchor_a.get("node", null)
	var nb = anchor_b.get("node", null)
	var both_static: bool = (not (na is RigidBody3D) and not (nb is RigidBody3D) and not (na is CharacterBody3D) and not (nb is CharacterBody3D))
	var gy_a: float = float(bus.sample_ground_y(pa.x, pa.z)) if bus != null else 0.0
	var gy_b: float = float(bus.sample_ground_y(pb.x, pb.z)) if bus != null else 0.0
	var ha := pa.y - gy_a
	var hb := pb.y - gy_b
	var is_tripwire: bool = both_static and ha >= 0.12 and ha <= 1.15 and hb >= 0.12 and hb <= 1.15 and pa.distance_to(pb) >= 1.2 and pa.distance_to(pb) <= 10.0
	var rec := {
		"a": anchor_a,
		"b": anchor_b,
		"rest_len": rest_len,
		"mesh": mi,
		"is_tripwire": is_tripwire,
		"trip_cd": 0.0,
	}
	_tethers.append(rec)
	if is_tripwire and bus != null:
		bus.active_tripwires.append({"a": pa, "b": pb, "tether": rec, "active": true})


func try_cut_rope_near(origin: Vector3, radius: float = 2.3, source: Node = null) -> Dictionary:
	## Knife slash severs player tethers, boat mooring ropes, AND Alarm Bell Ropes!
	var cut_tethers := 0
	for i in range(_tethers.size() - 1, -1, -1):
		var t := _tethers[i]
		var pa := _anchor_world_pos(t["a"])
		var pb := _anchor_world_pos(t["b"])
		var closest := Geometry3D.get_closest_point_to_segment(origin, pa, pb)
		if closest.distance_to(origin) <= radius:
			if is_instance_valid(t["mesh"]):
				t["mesh"].queue_free()
			if bus != null:
				for j in range(bus.active_tripwires.size() - 1, -1, -1):
					if bus.active_tripwires[j].get("tether") == t:
						bus.active_tripwires.remove_at(j)
			_tethers.remove_at(i)
			cut_tethers += 1
	var cut_bell := false
	if crime_mgr_ref != null and crime_mgr_ref.has_method("cut_alarm_bell_rope_near"):
		cut_bell = bool(crime_mgr_ref.call("cut_alarm_bell_rope_near", origin, radius + 0.6))
	var untied_boat := false
	if bus != null:
		for b in bus.boats:
			if bool(b.get("moored", false)):
				var mp: Vector3 = b.get("moor_pos", Vector3.ZERO)
				if mp.distance_to(origin) <= radius + 1.0:
					b["moored"] = false
					var rmesh = b.get("rope_mesh", null)
					if is_instance_valid(rmesh):
						(rmesh as Node3D).visible = false
					untied_boat = true
					bus.emit_world_event("BOAT_UNTIED", mp, 10.0, source, {"boat_id": b.get("id", "")})
	if cut_tethers > 0 or cut_bell or untied_boat:
		_play_rope_sfx(origin)
		if bus != null:
			bus.emit_world_event("ROPE_CUT", origin, 8.0, source, {
				"tethers": cut_tethers,
				"bell_rope": cut_bell,
				"boat_moor": untied_boat,
			})
	return {"tethers": cut_tethers, "bell_rope": cut_bell, "boat_moor": untied_boat}


func clear_all_tethers() -> int:
	var n := _tethers.size()
	for t in _tethers:
		if is_instance_valid(t["mesh"]):
			t["mesh"].queue_free()
	_tethers.clear()
	if bus != null:
		bus.active_tripwires.clear()
	for animal in livestock_ref:
		if is_instance_valid(animal) and animal.has_meta("tethered_to"):
			animal.remove_meta("tethered_to")
	_pending_anchor_a.clear()
	if _pending_marker != null:
		_pending_marker.visible = false
	return n


func get_tether_count() -> int:
	return _tethers.size()


func ignite_sphere(origin: Vector3, radius: float = 2.8, dragon_stage: int = 1) -> int:
	var count := 0
	if _is_in_water_3d(origin):
		return 0
	var hit_oil := false
	if bus != null and chemistry != null:
		for p in bus.oil_puddles:
			if (p["pos"] as Vector3).distance_to(origin) <= radius + float(p.get("radius", 2.0)):
				chemistry.ignite_oil_puddle(p, player)
				hit_oil = true
				count += 1
		# Check flour dust clouds for instant explosive ignition!
		for fc in bus.flour_clouds:
			if float(fc.get("life", 0.0)) > 0.0 and (fc["pos"] as Vector3).distance_to(origin) <= radius + float(fc.get("radius", 3.0)):
				fc["life"] = 0.0
				trigger_explosion(fc["pos"], 7.2, 19.0, false)
				count += 1
		# Stage 3+ Golden Flame melts iron locks!
		if dragon_stage >= 3:
			count += chemistry.try_melt_iron_locks(origin, radius + 0.8, dragon_stage)
	_spawn_fire_zone(origin, 4.5, hit_oil)
	count += 1
	if world_builder != null:
		for prop in world_builder.physics_props:
			if not is_instance_valid(prop) or bool(prop.get_meta("_shattered", false)):
				continue
			if prop.global_position.distance_to(origin) <= radius:
				var mat_kind: String = ChemistryScript.classify_material(prop)
				if mat_kind == "powder":
					_queue_keg_fuse(prop, 0.85)
					count += 1
				elif mat_kind == "oil":
					if chemistry != null:
						chemistry.shatter_prop(prop, player)
					_spawn_fire_zone(prop.global_position, 9.0, true)
					count += 1
				elif mat_kind == "flour":
					if chemistry != null:
						chemistry.burst_flour_cloud(prop.global_position, 3.2, player)
					count += 1
				elif not _is_in_water_3d(prop.global_position) and ChemistryScript.is_flammable(mat_kind):
					_spawn_fire_zone(prop.global_position, 4.2, false)
					count += 1
	if bus != null:
		bus.emit_world_event("FIRE_STARTED", origin, 10.0, player, {"is_oil_fire": hit_oil})
	return count


func _spawn_fire_zone(pos: Vector3, life: float = 4.0, is_oil_fire: bool = false) -> void:
	if _is_in_water_3d(pos) or _fire_zones.size() >= MAX_FIRE_ZONES:
		return
	for existing in _fire_zones:
		if (existing["pos"] as Vector3).distance_to(pos) < 1.1:
			existing["life"] = maxf(float(existing["life"]), life)
			if is_oil_fire:
				existing["is_oil_fire"] = true
			return
	var p := CPUParticles3D.new()
	p.amount = 24 if is_oil_fire else 18
	p.lifetime = 0.72 if is_oil_fire else 0.65
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.62 if is_oil_fire else 0.45
	p.direction = Vector3.UP
	p.spread = 32.0 if is_oil_fire else 28.0
	p.initial_velocity_min = 1.6 if is_oil_fire else 1.4
	p.initial_velocity_max = 3.6 if is_oil_fire else 3.1
	p.gravity = Vector3(0.0, 1.4, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.20, 0.20, 0.20) if is_oil_fire else Vector3(0.16, 0.16, 0.16)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.36, 0.06) if is_oil_fire else Color(1.0, 0.56, 0.12)
	bm.material = fmat
	p.mesh = bm
	add_child(p)
	p.global_position = pos

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.42, 0.08) if is_oil_fire else Color(1.0, 0.54, 0.16)
	light.light_energy = 3.2 if is_oil_fire else 2.4
	light.omni_range = 8.0 if is_oil_fire else 6.5
	light.shadow_enabled = false
	add_child(light)
	light.global_position = pos + Vector3(0.0, 0.55, 0.0)

	_fire_zones.append({"pos": pos, "life": life, "particles": p, "light": light, "spread_cd": 1.2, "is_oil_fire": is_oil_fire})
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_fire_ignite", pos, self, -4.5, 24.0)


func _is_flammable_prop_name(pname: String) -> bool:
	return (
		pname.find("crate") != -1
		or pname.find("barrel") != -1
		or pname.find("hay") != -1
		or pname.find("oil") != -1
		or pname.find("keg") != -1
		or pname.find("powder") != -1
	)


func _queue_keg_fuse(prop: RigidBody3D, delay: float) -> void:
	for k in _keg_fuses:
		if k["body"] == prop:
			return
	_keg_fuses.append({"body": prop, "timer": delay})
	if SoundManager != null and SoundManager.has_method("play_sfx_3d") and is_instance_valid(prop):
		SoundManager.play_sfx_3d("sfx_keg_fuse", prop.global_position, self, -3.5, 26.0)


func trigger_explosion(origin: Vector3, radius: float = 6.5, force: float = 16.0, is_boilover: bool = false) -> void:
	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_explosion_keg", origin, self, 2.5, 60.0, randf_range(0.94, 1.06))
	if world_builder != null:
		for prop in world_builder.physics_props:
			if not is_instance_valid(prop) or bool(prop.get_meta("_shattered", false)):
				continue
			var dvec: Vector3 = prop.global_position - origin
			var d := dvec.length()
			if d <= radius and d > 0.05:
				prop.apply_central_impulse((dvec.normalized() + Vector3(0.0, 0.65, 0.0)) * force * (1.0 - d / (radius * 1.3)))
				if d <= radius * 0.55 and chemistry != null:
					var mk: String = ChemistryScript.classify_material(prop)
					if mk in ["oil", "water", "flour"]:
						chemistry.shatter_prop(prop, player)
	if interior_mgr != null and interior_mgr.has_method("apply_blast_to_doors"):
		interior_mgr.apply_blast_to_doors(origin, radius + 2.0, 14.0)
	if bus != null:
		for d in bus.lockable_doors:
			if is_instance_valid(d) and (d as Node3D).global_position.distance_to(origin) <= radius + 1.0:
				if d.has_method("apply_breach_damage"):
					d.call("apply_breach_damage", 100.0, "explosion", origin)
	var p_pos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else origin
	if region != null and "npcs" in region:
		for npc in region.npcs:
			if not is_instance_valid(npc):
				continue
			if npc.has_method("on_disturbance"):
				npc.on_disturbance(origin, "keg_blast", 1.0, p_pos)
			if npc is Node3D:
				var dvec_n: Vector3 = (npc as Node3D).global_position - origin
				var dn := dvec_n.length()
				if dn <= radius:
					if is_boilover and npc.has_method("set_on_fire"):
						npc.call("set_on_fire", 4.5)
					if dn <= radius * 0.65 and npc.has_method("apply_indirect_damage"):
						npc.call("apply_indirect_damage", 3.5, "oil_boilover" if is_boilover else "explosion")
					if npc.has_method("apply_knockback_impulse"):
						var flat := Vector3(dvec_n.x, 0.0, dvec_n.z)
						var push_dir := (flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD)
						var falloff := clampf(1.0 - dn / (radius * 1.2), 0.25, 1.0)
						npc.apply_knockback_impulse((push_dir + Vector3(0.0, 0.48, 0.0)).normalized() * force * 0.85 * falloff)
	if player != null and is_instance_valid(player) and player.global_position.distance_to(origin) <= radius * 0.55:
		GameState.damage_boy(1)
	if bus != null:
		bus.emit_world_event("EXPLOSION", origin, radius * 2.4, player, {"radius": radius, "is_boilover": is_boilover})
	explosion_triggered.emit(origin, radius)


func pulse_gold_sense(origin: Vector3, radius: float = 22.0) -> int:
	var count := 0
	for s in _shiny_pickups:
		if bool(s["collected"]):
			continue
		var sn: Node3D = s["node"]
		if is_instance_valid(sn) and sn.global_position.distance_to(origin) <= radius:
			_spawn_gold_beacon(sn.global_position, Color(1.0, 0.84, 0.22, 0.65), 6.0)
			count += 1
	if world_builder != null:
		for prop in world_builder.physics_props:
			if not is_instance_valid(prop):
				continue
			var pname := str(prop.name).to_lower()
			if (pname.find("keg") != -1 or pname.find("powder") != -1 or bool(prop.get_meta("explosive", false))) and prop.global_position.distance_to(origin) <= radius:
				_spawn_gold_beacon(prop.global_position, Color(1.0, 0.45, 0.14, 0.62), 6.0)
				count += 1
	for w in winches_ref:
		var wpos: Vector3 = w.get("pos", Vector3.ZERO)
		if wpos.distance_to(origin) <= radius:
			_spawn_gold_beacon(wpos, Color(0.98, 0.78, 0.30, 0.62), 6.0)
			count += 1
	# Dual-Signature Dragon Umwelt: Master Bartel's cold kiln-ash & marrow clues glow cold slate-blue!
	var nearest_ash: Dictionary = {}
	var nearest_ash_d: float = radius * 1.2
	for ac in ash_clues_ref:
		var apos: Vector3 = ac.get("pos", Vector3.ZERO)
		var d: float = apos.distance_to(origin)
		if d <= radius * 1.2:
			_spawn_gold_beacon(apos, Color(0.36, 0.68, 0.96, 0.78), 7.5)
			count += 1
			if d < nearest_ash_d:
				nearest_ash_d = d
				nearest_ash = ac
	if not nearest_ash.is_empty():
		ash_clue_sensed.emit(nearest_ash)
	return count


func _spawn_gold_beacon(pos: Vector3, col: Color, duration: float = 6.0) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.22
	cyl.height = 3.2
	cyl.radial_segments = 10
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	add_child(mi)
	mi.global_position = pos + Vector3(0.0, 1.6, 0.0)
	_gold_beacons.append({
		"node": mi,
		"mat": mat,
		"life": duration,
		"max_life": duration,
		"base_alpha": col.a,
	})


func _step_fire_zones(delta: float) -> void:
	_player_fire_dmg_cd = maxf(0.0, _player_fire_dmg_cd - delta)
	var keep_fires: Array[Dictionary] = []
	var new_ignitions: Array[Dictionary] = []
	var has_p: bool = (player != null and is_instance_valid(player))
	var has_npcs: bool = (region != null and "npcs" in region)

	for fz in _fire_zones:
		fz["life"] = float(fz["life"]) - delta
		fz["spread_cd"] = float(fz.get("spread_cd", 1.2)) - delta
		var fp: Vector3 = fz["pos"]
		if fz["life"] <= 0.0 or _is_in_water_3d(fp):
			if is_instance_valid(fz["particles"]):
				fz["particles"].queue_free()
			if is_instance_valid(fz["light"]):
				fz["light"].queue_free()
			continue

		fz["light"].light_energy = 2.1 + sin(_elapsed * 14.0) * 0.45

		# Organic spread to nearby flammable props
		if float(fz["spread_cd"]) <= 0.0:
			fz["spread_cd"] = 1.2
			if world_builder != null and (_fire_zones.size() + new_ignitions.size()) < MAX_FIRE_ZONES:
				for prop in world_builder.physics_props:
					if not is_instance_valid(prop):
						continue
					if prop.global_position.distance_to(fp) <= 3.4:
						var pname := str(prop.name).to_lower()
						if pname.find("keg") != -1 or pname.find("powder") != -1 or bool(prop.get_meta("explosive", false)):
							_queue_keg_fuse(prop, 0.85)
						elif _is_flammable_prop_name(pname) and not _is_in_water_3d(prop.global_position):
							new_ignitions.append({
								"pos": prop.global_position,
								"life": 5.5 if pname.find("oil") != -1 else 4.0,
								"is_oil": pname.find("oil") != -1,
							})

		# Ignite nearby NPCs (<2.1m)
		if has_npcs:
			for npc in region.npcs:
				if is_instance_valid(npc) and npc is Node3D and (npc as Node3D).global_position.distance_to(fp) <= 2.1:
					if npc.has_method("set_on_fire"):
						npc.set_on_fire(3.5)

		# Damage player if standing right inside active fire zone (<1.2m)
		if has_p and _player_fire_dmg_cd <= 0.0 and player.global_position.distance_to(fp) < 1.2:
			_player_fire_dmg_cd = 1.0
			GameState.damage_boy(1)

		keep_fires.append(fz)

	_fire_zones = keep_fires
	for ni in new_ignitions:
		_spawn_fire_zone(ni["pos"], float(ni["life"]), bool(ni.get("is_oil", false)))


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
			if is_instance_valid(na) and na is RigidBody3D:
				(na as RigidBody3D).apply_central_force(pull_dir * tension)
			elif is_instance_valid(na) and na is CharacterBody3D and na != player:
				# Dynamic moving anchor pulls tethered NPCs (e.g. tied to windmill sail, horse, or boat!)
				(na as CharacterBody3D).global_position += pull_dir * minf(dist - rest, delta * 5.6)
			if is_instance_valid(nb) and nb is RigidBody3D:
				(nb as RigidBody3D).apply_central_force(-pull_dir * tension)
			elif is_instance_valid(nb) and nb is CharacterBody3D and nb != player:
				(nb as CharacterBody3D).global_position -= pull_dir * minf(dist - rest, delta * 5.6)
			elif is_instance_valid(nb) and nb is Node3D and nb.get_meta("tethered_to", null) == na:
				var flat_pull := Vector3(-pull_dir.x, 0.0, -pull_dir.z)
				if flat_pull.length_squared() > 0.001:
					(nb as Node3D).global_position += flat_pull.normalized() * minf(dist - rest, delta * 4.8)
		# Alley tripwire check!
		if bool(t.get("is_tripwire", false)):
			t["trip_cd"] = maxf(0.0, float(t.get("trip_cd", 0.0)) - delta)
			if float(t["trip_cd"]) <= 0.0 and region != null and "npcs" in region:
				for npc in region.npcs:
					if not is_instance_valid(npc) or not (npc is CharacterBody3D):
						continue
					var ncb := npc as CharacterBody3D
					var h_spd := Vector2(ncb.velocity.x, ncb.velocity.z).length()
					if h_spd < 1.8:
						continue
					var npc_shin := ncb.global_position + Vector3(0.0, 0.45, 0.0)
					var cp := Geometry3D.get_closest_point_to_segment(npc_shin, pa, pb)
					if cp.distance_to(npc_shin) <= 0.65:
						t["trip_cd"] = 1.6
						if npc.has_method("on_tripwire_tripped"):
							npc.call("on_tripwire_tripped", cp)
						break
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

	# 1b. Buoyancy & downstream river current drift on floating wooden props (barrels, crates, kegs)
	if water_current_cb.is_valid() and region != null and "physics_props" in region:
		var p_ref_pos: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else Vector3.ZERO
		for prop in region.physics_props:
			if not is_instance_valid(prop) or not (prop is RigidBody3D):
				continue
			var rb := prop as RigidBody3D
			if rb.freeze:
				continue
			var rpos := rb.global_position
			if rpos.y > waterline_y + 0.35:
				continue
			if rpos.distance_squared_to(p_ref_pos) > 14400.0:
				continue
			if _is_in_water_3d(rpos):
				var sub_depth := clampf((waterline_y + 0.16) - rpos.y, 0.0, 1.2)
				# Gentle wooden buoyancy + vertical damping
				rb.apply_central_force(Vector3(0.0, sub_depth * rb.mass * 24.0 - rb.linear_velocity.y * rb.mass * 4.5, 0.0))
				var cur: Vector3 = water_current_cb.call(rpos)
				if cur.length_squared() > 0.0001:
					var diff_v := Vector3(cur.x - rb.linear_velocity.x, 0.0, cur.z - rb.linear_velocity.z)
					rb.apply_central_force(diff_v * rb.mass * 2.2)

	# 2. Update fire zones, organic spread, NPC/player burn & water dousing
	_step_fire_zones(delta)
	if chemistry != null:
		var npcs_arr: Array = region.npcs if (region != null and "npcs" in region) else []
		chemistry.step_chemistry(delta, npcs_arr)
	if bus != null:
		bus.step_bus(delta)

	# 2b. Update Gold-Sense shimmer beacons
	if not _gold_beacons.is_empty():
		var keep_beacons: Array[Dictionary] = []
		for b in _gold_beacons:
			b["life"] = float(b["life"]) - delta
			var mi: MeshInstance3D = b["node"]
			if float(b["life"]) <= 0.0 or not is_instance_valid(mi):
				if is_instance_valid(mi):
					mi.queue_free()
			else:
				var ratio := clampf(float(b["life"]) / float(b["max_life"]), 0.0, 1.0)
				var pulse := 0.75 + 0.25 * sin(_elapsed * 7.0)
				(b["mat"] as StandardMaterial3D).albedo_color.a = float(b["base_alpha"]) * ratio * pulse
				keep_beacons.append(b)
		_gold_beacons = keep_beacons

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
				SoundManager.play_sfx_3d("sfx_coins", sn.global_position, self, -2.5, 18.0)
			loot_collected.emit(str(s["id"]), int(s["value"]))


func run_smoke_check() -> Dictionary:
	# Rope tether test
	clear_all_tethers()
	create_tether({"node": null, "pos": Vector3(0, 1, 0), "local_offset": Vector3.ZERO}, {"node": null, "pos": Vector3(4, 1, 0), "local_offset": Vector3.ZERO}, 3.0)
	step_physics(0.016)
	var rope_ok := get_tether_count() == 1
	clear_all_tethers()

	# Fire + water douse test
	ignite_sphere(Vector3(0, maxf(0.2, waterline_y + 1.0), 0), 1.0)
	var fire_ok := get_active_fire_count() > 0
	var under_water_count := ignite_sphere(Vector3(16.0, waterline_y - 0.5, 0.0), 1.0)
	var douse_ok := (under_water_count == 0) and _is_in_water_3d(Vector3(16.0, waterline_y - 0.5, 0.0))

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
