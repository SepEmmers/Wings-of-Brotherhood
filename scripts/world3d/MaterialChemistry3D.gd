class_name MaterialChemistry3D
extends Node3D

## TOTK-inspired IRL-faithful medieval material & elemental chemistry engine.
## Handles:
##   - Material classification (wood, hay, oil, water, flour, powder, metal, cloth, stone, flesh, food_raw)
##   - Dynamic oil slicks (flammable, NPCs slip on OIL only — never plain water!)
##   - IRL Grease/Oil-Fire Boilover Explosions (splashing water onto a burning oil fire EXPLODES!)
##   - Water puddles & Weather coupling (rain dampens non-oil fires; water washes soot/blood)
##   - Flour dust clouds (detonate violently when exposed to fire/torch/explosion)
##   - Directional Wind / Dragon Wing-Gust (fans fires downwind, pushes smoke/props/boats)
##   - Wood charring/destruction, raw food roasting, iron-lock melting (Stage 3+ flame), and momentum impact KO

signal oil_boilover_triggered(origin: Vector3, radius: float)
signal prop_shattered(prop_name: String, material_kind: String, origin: Vector3)

const MAX_OIL_PUDDLES := 10
const MAX_WATER_PUDDLES := 10
const MAX_FLOUR_CLOUDS := 6
const OIL_PUDDLE_LIFE := 90.0
const WATER_PUDDLE_LIFE := 35.0
const FLOUR_CLOUD_LIFE := 5.0
const IMPACT_KO_SPEED := 4.4
const IMPACT_SMASH_SPEED := 4.0

var physics_ref = null # SandboxPhysics3D
var bus_ref = null # SystemicWorldBus3D
var _prop_burn_hp: Dictionary = {} # instance_id -> float
var _prop_prev_vel: Dictionary = {} # instance_id -> Vector3
var _charred_debris: Array[Dictionary] = []
var _oil_mat: StandardMaterial3D = null
var _water_mat: StandardMaterial3D = null
var _flour_mat: StandardMaterial3D = null


func setup(p_physics, p_bus) -> void:
	name = "MaterialChemistry3D"
	physics_ref = p_physics
	bus_ref = p_bus

	_oil_mat = StandardMaterial3D.new()
	_oil_mat.albedo_color = Color(0.08, 0.06, 0.04, 0.86)
	_oil_mat.metallic = 0.25
	_oil_mat.roughness = 0.14
	_oil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_water_mat = StandardMaterial3D.new()
	_water_mat.albedo_color = Color(0.18, 0.36, 0.44, 0.56)
	_water_mat.roughness = 0.10
	_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_flour_mat = StandardMaterial3D.new()
	_flour_mat.albedo_color = Color(0.95, 0.92, 0.84, 0.46)
	_flour_mat.roughness = 1.0
	_flour_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flour_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


static func classify_material(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return "stone"
	if node.has_meta("material"):
		return str(node.get_meta("material"))
	var n := str(node.name).to_lower()
	if n.contains("keg") or n.contains("powder") or bool(node.get_meta("explosive", false)):
		return "powder"
	if n.contains("oil") or n.contains("pitch") or n.contains("tallow") or n.contains("lantern"):
		return "oil"
	if n.contains("water") or n.contains("bucket") or n.contains("well") or n.contains("tub"):
		return "water"
	if n.contains("flour") or n.contains("grain") or n.contains("meal") or n.contains("sack"):
		return "flour"
	if n.contains("hay") or n.contains("straw") or n.contains("reed") or n.contains("thatch"):
		return "hay"
	if n.contains("meat") or n.contains("fish") or n.contains("apple") or n.contains("bread"):
		return "food_raw"
	if n.contains("crate") or n.contains("barrel") or n.contains("plank") or n.contains("chair") or n.contains("cart") or n.contains("door") or n.contains("boat") or n.contains("wood"):
		return "wood"
	if n.contains("iron") or n.contains("bell") or n.contains("anvil") or n.contains("boiler") or n.contains("chest"):
		return "metal"
	if n.contains("cloth") or n.contains("awning") or n.contains("banner") or n.contains("tent"):
		return "cloth"
	return "stone"


static func is_flammable(mat_kind: String) -> bool:
	return mat_kind in ["wood", "hay", "oil", "cloth", "powder", "flour"]


func spawn_oil_puddle(origin: Vector3, radius: float = 2.1, source: Node = null) -> Dictionary:
	if bus_ref == null:
		return {}
	if physics_ref != null and physics_ref.has_method("_is_in_water_3d") and bool(physics_ref.call("_is_in_water_3d", origin)):
		return {}
	var gy: float = float(bus_ref.sample_ground_y(origin.x, origin.z))
	var pos := Vector3(origin.x, maxf(gy, origin.y - 0.15) + 0.035, origin.z)
	for existing in bus_ref.oil_puddles:
		if (existing["pos"] as Vector3).distance_to(pos) < 1.2:
			existing["radius"] = minf(3.8, float(existing["radius"]) + 0.45)
			existing["life"] = OIL_PUDDLE_LIFE
			var em := existing.get("mesh", null) as MeshInstance3D
			if is_instance_valid(em):
				var s := float(existing["radius"]) / 2.1
				em.scale = Vector3(s, 1.0, s)
			return existing

	if bus_ref.oil_puddles.size() >= MAX_OIL_PUDDLES:
		var old: Dictionary = bus_ref.oil_puddles.pop_front()
		if is_instance_valid(old.get("mesh", null)):
			(old["mesh"] as Node).queue_free()

	var mi := MeshInstance3D.new()
	mi.name = "OilPuddle3D"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.04
	cyl.height = 0.03
	cyl.radial_segments = 16
	mi.mesh = cyl
	mi.material_override = _oil_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos

	var puddle := {
		"pos": pos,
		"radius": radius,
		"ignited": false,
		"life": OIL_PUDDLE_LIFE,
		"mesh": mi,
	}
	bus_ref.oil_puddles.append(puddle)
	bus_ref.register_repair_job("oil_spill", pos, mi, {"puddle": puddle})
	bus_ref.emit_world_event("OIL_SPILLED", pos, radius + 3.0, source, {"radius": radius})

	# Auto-ignite if spilled onto an existing fire!
	if physics_ref != null:
		for fz in physics_ref._fire_zones:
			if (fz["pos"] as Vector3).distance_to(pos) <= radius + 1.1:
				ignite_oil_puddle(puddle, source)
				break
	return puddle


func ignite_oil_puddle(puddle: Dictionary, source: Node = null) -> void:
	if puddle.is_empty() or bool(puddle.get("ignited", false)):
		return
	puddle["ignited"] = true
	puddle["life"] = minf(float(puddle.get("life", 20.0)), 14.0)
	var pos: Vector3 = puddle["pos"]
	if physics_ref != null and physics_ref.has_method("_spawn_fire_zone"):
		physics_ref.call("_spawn_fire_zone", pos, 12.0, true)
	if bus_ref != null:
		bus_ref.emit_world_event("FIRE_STARTED", pos, 10.0, source, {"is_oil_fire": true})


func splash_water(origin: Vector3, radius: float = 2.6, source: Node = null) -> Dictionary:
	## Splashes water at `origin`.
	## IRL CHEMISTRY: Water hitting an active OIL FIRE causes a violent STEAM BOILOVER EXPLOSION!
	## Water hitting a normal (wood/hay/cloth) fire cleanly douses it and washes soot/blood off.
	var doused := 0
	var boilover_origins: Array[Vector3] = []

	# 1. Inspect burning oil puddles first (collect boilover centers BEFORE spawning new fire droplets!)
	if bus_ref != null:
		for p in bus_ref.oil_puddles:
			if bool(p.get("ignited", false)) and (p["pos"] as Vector3).distance_to(origin) <= radius + float(p.get("radius", 2.0)):
				boilover_origins.append(p["pos"])
				p["life"] = 0.0

	# 2. Inspect existing fire zones (douse normal fires; queue oil fires for boilover)
	if physics_ref != null:
		for fz in physics_ref._fire_zones:
			var fp: Vector3 = fz["pos"]
			if fp.distance_to(origin) <= radius + 1.0:
				if bool(fz.get("is_oil_fire", false)):
					fz["life"] = 0.0
					var dup := false
					for bo in boilover_origins:
						if bo.distance_to(fp) < 1.2:
							dup = true
							break
					if not dup:
						boilover_origins.append(fp)
				else:
					fz["life"] = 0.0
					doused += 1

	# 3. Trigger boilovers AFTER existing-fire pass so newly sprayed oil droplets stay burning!
	for bo in boilover_origins:
		trigger_oil_boilover(bo, source)
	var boilovers := boilover_origins.size()

	# 3. Spawn clean water puddle (douses normal fire, cleans soot/blood, NEVER causes slipping)
	if bus_ref != null:
		var gy: float = float(bus_ref.sample_ground_y(origin.x, origin.z))
		var pos := Vector3(origin.x, maxf(gy, origin.y - 0.15) + 0.03, origin.z)
		if bus_ref.water_puddles.size() >= MAX_WATER_PUDDLES:
			var old: Dictionary = bus_ref.water_puddles.pop_front()
			if is_instance_valid(old.get("mesh", null)):
				(old["mesh"] as Node).queue_free()
		var mi := MeshInstance3D.new()
		mi.name = "WaterPuddle3D"
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius * 0.78
		cyl.bottom_radius = radius * 0.82
		cyl.height = 0.025
		cyl.radial_segments = 14
		mi.mesh = cyl
		mi.material_override = _water_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = pos
		bus_ref.water_puddles.append({"pos": pos, "radius": radius * 0.8, "life": WATER_PUDDLE_LIFE, "mesh": mi})
		bus_ref.emit_world_event("WATER_SPLASHED", pos, radius + 3.0, source, {"doused": doused, "boilovers": boilovers})

	# Wash soot/blood off player if caught in splash
	if physics_ref != null and physics_ref.player != null and is_instance_valid(physics_ref.player):
		if (physics_ref.player as Node3D).global_position.distance_to(origin) <= radius + 0.8:
			GameState.player_soot_blood = 0.0
	if SoundManager != null and SoundManager.has_method("play_splash"):
		SoundManager.play_splash()
	return {"doused": doused, "boilovers": boilovers}


func trigger_oil_boilover(origin: Vector3, source: Node = null) -> void:
	## Violent IRL grease/oil-fire boilover fireball when water flashes to steam under burning oil!
	if physics_ref != null and physics_ref.has_method("trigger_explosion"):
		physics_ref.trigger_explosion(origin, 7.6, 20.0, true)
		# Spray 4 flaming oil droplets outward in a ring
		for i in range(4):
			var ang := float(i) * (TAU * 0.25) + randf_range(-0.25, 0.25)
			var drop_pos := origin + Vector3(cos(ang) * 2.6, 0.15, sin(ang) * 2.6)
			physics_ref.call("_spawn_fire_zone", drop_pos, 6.5, true)
	if bus_ref != null:
		bus_ref.emit_world_event("OIL_BOILOVER", origin, 18.0, source, {"radius": 7.6})
	oil_boilover_triggered.emit(origin, 7.6)


func burst_flour_cloud(origin: Vector3, radius: float = 3.2, source: Node = null) -> Dictionary:
	if bus_ref == null:
		return {}
	if bus_ref.flour_clouds.size() >= MAX_FLOUR_CLOUDS:
		var old: Dictionary = bus_ref.flour_clouds.pop_front()
		if is_instance_valid(old.get("node", null)):
			(old["node"] as Node).queue_free()

	var mi := MeshInstance3D.new()
	mi.name = "FlourDustCloud3D"
	var sph := SphereMesh.new()
	sph.radius = radius * 0.72
	sph.height = radius * 1.15
	mi.mesh = sph
	mi.material_override = _flour_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = origin + Vector3(0.0, 0.85, 0.0)

	var cloud := {"pos": origin, "radius": radius, "life": FLOUR_CLOUD_LIFE, "node": mi}
	bus_ref.flour_clouds.append(cloud)

	# Instant dust detonation if near an active fire!
	if physics_ref != null:
		for fz in physics_ref._fire_zones:
			if (fz["pos"] as Vector3).distance_to(origin) <= radius + 1.2:
				cloud["life"] = 0.0
				physics_ref.trigger_explosion(origin, 7.2, 19.0, false)
				break
	return cloud


func apply_wind_gust(origin: Vector3, dir: Vector3, radius: float = 9.0, strength: float = 12.0, source: Node = null) -> Dictionary:
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.FORWARD
	else:
		flat_dir = flat_dir.normalized()

	var fanned_fires := 0
	var pushed_boats := 0
	var pushed_props := 0

	# 1. Fan active fires downwind into directional firestorms!
	if physics_ref != null:
		var new_jumps: Array[Dictionary] = []
		for fz in physics_ref._fire_zones:
			var fp: Vector3 = fz["pos"]
			if fp.distance_to(origin) <= radius:
				fz["life"] = minf(16.0, float(fz["life"]) + 3.0)
				var jump_pos := fp + flat_dir * clampf(strength * 0.24, 2.0, 4.2)
				if bus_ref != null:
					jump_pos.y = bus_ref.sample_ground_y(jump_pos.x, jump_pos.z) + 0.15
				new_jumps.append({"pos": jump_pos, "is_oil": bool(fz.get("is_oil_fire", false))})
				fanned_fires += 1
		for nj in new_jumps:
			physics_ref.call("_spawn_fire_zone", nj["pos"], 5.2, bool(nj["is_oil"]))

	# 2. Propel untied boats like a wind sail!
	if bus_ref != null:
		for b in bus_ref.boats:
			var bn = b.get("node", null)
			if not is_instance_valid(bn) or not (bn is Node3D):
				continue
			if (bn as Node3D).global_position.distance_to(origin) <= radius + 3.0:
				if not bool(b.get("moored", true)):
					var cur_v: Vector3 = b.get("vel", Vector3.ZERO)
					b["vel"] = cur_v + flat_dir * clampf(strength * 0.65, 4.0, 12.0)
					pushed_boats += 1

	# 3. Push loose physics props
	if physics_ref != null and physics_ref.world_builder != null and "physics_props" in physics_ref.world_builder:
		for prop in physics_ref.world_builder.physics_props:
			if not is_instance_valid(prop):
				continue
			if prop.global_position.distance_to(origin) <= radius:
				prop.apply_central_impulse((flat_dir + Vector3(0.0, 0.28, 0.0)).normalized() * strength * 0.9)
				pushed_props += 1

	if bus_ref != null:
		bus_ref.emit_world_event("WIND_GUST", origin, radius, source, {
			"dir": flat_dir,
			"strength": strength,
			"fanned_fires": fanned_fires,
			"pushed_boats": pushed_boats,
		})
	return {"fanned_fires": fanned_fires, "pushed_boats": pushed_boats, "pushed_props": pushed_props}


func check_oil_slip(actor_pos: Vector3, horizontal_speed: float) -> bool:
	## IRL-faithful slip check: ONLY oil puddles are slippery (never plain water!).
	if bus_ref == null or horizontal_speed < 1.9:
		return false
	var puddle: Dictionary = bus_ref.is_point_in_oil(actor_pos, 0.15)
	return not puddle.is_empty()


func shatter_prop(prop: RigidBody3D, source: Node = null) -> void:
	if not is_instance_valid(prop) or bool(prop.get_meta("_shattered", false)):
		return
	prop.set_meta("_shattered", true)
	var pos := prop.global_position
	var mat_kind := classify_material(prop)
	var pname := str(prop.name)

	match mat_kind:
		"oil":
			spawn_oil_puddle(pos, 2.2, source)
		"water":
			splash_water(pos, 2.8, source)
		"flour":
			burst_flour_cloud(pos, 3.4, source)
		"powder":
			if physics_ref != null:
				physics_ref.trigger_explosion(pos, 6.8, 18.0, false)
		"wood", "hay":
			_spawn_charred_debris(pos, mat_kind)

	if SoundManager != null and SoundManager.has_method("play_sfx_3d"):
		SoundManager.play_sfx_3d("sfx_hit", pos, self, -2.0, 24.0)
	prop.visible = false
	prop.freeze = true
	prop.collision_layer = 0
	prop.collision_mask = 0
	prop_shattered.emit(pname, mat_kind, pos)


func _spawn_charred_debris(pos: Vector3, mat_kind: String) -> void:
	if bus_ref == null:
		return
	var root := Node3D.new()
	root.name = "CharredDebris3D"
	var col := Color(0.16, 0.12, 0.09) if mat_kind == "wood" else Color(0.28, 0.24, 0.14)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	for i in range(3):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 0.08, 0.16)
		mi.mesh = bm
		mi.material_override = m
		mi.position = Vector3(randf_range(-0.4, 0.4), 0.05, randf_range(-0.4, 0.4))
		mi.rotation.y = randf() * TAU
		root.add_child(mi)
	add_child(root)
	var gy: float = float(bus_ref.sample_ground_y(pos.x, pos.z))
	root.global_position = Vector3(pos.x, gy, pos.z)
	_charred_debris.append({"node": root, "pos": root.global_position})
	bus_ref.register_repair_job("charred_debris", root.global_position, root)


func try_melt_iron_locks(origin: Vector3, radius: float, dragon_stage: int) -> int:
	if dragon_stage < 3 or bus_ref == null:
		return 0
	var melted := 0
	for d in bus_ref.lockable_doors:
		if not is_instance_valid(d) or not (d is Node3D):
			continue
		if (d as Node3D).global_position.distance_to(origin) <= radius:
			if d.has_method("melt_iron_lock") and bool(d.call("melt_iron_lock")):
				melted += 1
	return melted


func try_roast_nearby_food(origin: Vector3, radius: float = 2.4) -> int:
	var roasted := 0
	if physics_ref == null or physics_ref.world_builder == null or not ("physics_props" in physics_ref.world_builder):
		return 0
	for prop in physics_ref.world_builder.physics_props:
		if not is_instance_valid(prop) or bool(prop.get_meta("roasted", false)):
			continue
		if classify_material(prop) == "food_raw" and prop.global_position.distance_to(origin) <= radius:
			prop.set_meta("roasted", true)
			prop.set_meta("material", "food_roasted")
			prop.set_meta("heal_amount", 2)
			for ch in prop.get_children():
				if ch is MeshInstance3D:
					var rm := StandardMaterial3D.new()
					rm.albedo_color = Color(0.58, 0.30, 0.14)
					rm.roughness = 0.65
					(ch as MeshInstance3D).material_override = rm
			roasted += 1
	return roasted


func evaluate_prop_impact(prop: RigidBody3D, impact_speed: float, npcs: Array, source: Node = null) -> Dictionary:
	## Evaluates high-momentum prop collisions: smashes oil/water/flour barrels,
	## detonates powder kegs, damages locked wooden doors, and KOs struck NPCs!
	if not is_instance_valid(prop) or impact_speed < IMPACT_SMASH_SPEED:
		return {"smashed": false, "ko_count": 0}
	var pos := prop.global_position
	var mat_kind := classify_material(prop)
	var ko_count := 0

	# Check NPC impact KO
	if impact_speed >= IMPACT_KO_SPEED:
		for npc in npcs:
			if not is_instance_valid(npc) or not (npc is Node3D):
				continue
			if (npc as Node3D).global_position.distance_to(pos) <= 1.55:
				if npc.has_method("apply_physics_ko"):
					npc.call("apply_physics_ko", pos, impact_speed, "falling_prop")
					ko_count += 1
				elif npc.has_method("apply_knockback_impulse"):
					npc.call("apply_knockback_impulse", Vector3(0.0, 2.0, 0.0))
					ko_count += 1
		if ko_count > 0 and bus_ref != null:
			bus_ref.emit_world_event("IMPACT_KO", pos, 10.0, source, {"ko_count": ko_count, "prop": str(prop.name)})

	# Check locked wooden door smash
	if bus_ref != null and impact_speed >= 5.2:
		for d in bus_ref.lockable_doors:
			if is_instance_valid(d) and (d as Node3D).global_position.distance_to(pos) <= 2.1:
				if d.has_method("apply_breach_damage"):
					d.call("apply_breach_damage", impact_speed * 6.5, "impact", pos)

	# Smash brittle material containers (oil, water, flour, powder)
	var smashed := false
	if mat_kind in ["oil", "water", "flour"]:
		shatter_prop(prop, source)
		smashed = true
	elif mat_kind == "powder" and impact_speed >= 6.5:
		shatter_prop(prop, source)
		smashed = true
	return {"smashed": smashed, "ko_count": ko_count}


func step_chemistry(delta: float, npcs: Array) -> void:
	if bus_ref == null:
		return
	var is_raining := (GameState.world_clock != null and GameState.world_clock.is_raining())

	# 1. Step oil puddles (lifetime + fire ignition + NPC oil-slipping!)
	for i in range(bus_ref.oil_puddles.size() - 1, -1, -1):
		var p: Dictionary = bus_ref.oil_puddles[i]
		p["life"] = float(p.get("life", 0.0)) - delta
		var pp: Vector3 = p["pos"]
		var pr := float(p.get("radius", 2.0))
		if not bool(p.get("ignited", false)) and physics_ref != null:
			for fz in physics_ref._fire_zones:
				if (fz["pos"] as Vector3).distance_to(pp) <= pr + 0.9:
					ignite_oil_puddle(p)
					break
		# Check NPC slipping on oil (NEVER water!)
		for npc in npcs:
			if not is_instance_valid(npc) or not (npc is CharacterBody3D):
				continue
			var ncb := npc as CharacterBody3D
			var h_spd := Vector2(ncb.velocity.x, ncb.velocity.z).length()
			if h_spd >= 1.9 and absf(ncb.global_position.y - pp.y) < 1.35 and Vector2(ncb.global_position.x - pp.x, ncb.global_position.z - pp.z).length() <= pr:
				if npc.has_method("on_oil_slip"):
					npc.call("on_oil_slip", pp)
		if float(p["life"]) <= 0.0:
			var pm = p.get("mesh", null)
			if is_instance_valid(pm):
				(pm as Node).queue_free()
			bus_ref.oil_puddles.remove_at(i)

	# 2. Step water puddles (evaporate + clean player soot/blood)
	for i in range(bus_ref.water_puddles.size() - 1, -1, -1):
		var wp: Dictionary = bus_ref.water_puddles[i]
		wp["life"] = float(wp.get("life", 0.0)) - delta
		if float(wp["life"]) <= 0.0:
			var wm = wp.get("mesh", null)
			if is_instance_valid(wm):
				(wm as Node).queue_free()
			bus_ref.water_puddles.remove_at(i)

	# 3. Step flour dust clouds (detonate if fire enters!)
	for i in range(bus_ref.flour_clouds.size() - 1, -1, -1):
		var fc: Dictionary = bus_ref.flour_clouds[i]
		fc["life"] = float(fc.get("life", 0.0)) - delta
		var cp: Vector3 = fc["pos"]
		var cr := float(fc.get("radius", 3.0))
		if physics_ref != null and float(fc["life"]) > 0.0:
			for fz in physics_ref._fire_zones:
				if (fz["pos"] as Vector3).distance_to(cp) <= cr + 0.8:
					fc["life"] = 0.0
					physics_ref.trigger_explosion(cp, 7.2, 19.0, false)
					break
		if float(fc["life"]) <= 0.0:
			var fn = fc.get("node", null)
			if is_instance_valid(fn):
				(fn as Node).queue_free()
			bus_ref.flour_clouds.remove_at(i)

	# 4. Track high-speed RigidBody3D impacts & fire burn durability on wooden props/doors
	if physics_ref != null and physics_ref.world_builder != null and "physics_props" in physics_ref.world_builder:
		for prop in physics_ref.world_builder.physics_props:
			if not is_instance_valid(prop) or prop.freeze or bool(prop.get_meta("_shattered", false)):
				continue
			var pid: int = prop.get_instance_id()
			var prev_v: Vector3 = _prop_prev_vel.get(pid, prop.linear_velocity)
			var dv: float = (prop.linear_velocity - prev_v).length()
			_prop_prev_vel[pid] = prop.linear_velocity
			# Sudden deceleration from high velocity -> hard physical impact!
			if prev_v.length() >= IMPACT_SMASH_SPEED and dv >= 3.6:
				evaluate_prop_impact(prop, prev_v.length(), npcs)

	# 5. Burn wooden props, haystacks, doors, and roast nearby raw food
	if physics_ref != null:
		for fz in physics_ref._fire_zones:
			var fp: Vector3 = fz["pos"]
			# Weather rain dampening (non-oil fires decay 2.2x faster in rain!)
			if is_raining and not bool(fz.get("is_oil_fire", false)):
				fz["life"] = float(fz["life"]) - delta * 1.2
			try_roast_nearby_food(fp, 2.3)
			# Burn nearby hiding haystacks -> forces hidden player/bodies out!
			for sp in bus_ref.hiding_spots:
				if str(sp.get("kind", "")) == "haystack" and not bool(sp.get("burning", false)):
					if (sp["pos"] as Vector3).distance_to(fp) <= float(sp.get("radius", 1.8)) + 1.0:
						sp["burning"] = true
						bus_ref.emit_world_event("HAYSTACK_IGNITED", sp["pos"], 8.0, null, {"spot_id": sp["id"]})
			# Burn locked wooden doors!
			for d in bus_ref.lockable_doors:
				if is_instance_valid(d) and (d as Node3D).global_position.distance_to(fp) <= 2.3:
					if d.has_method("apply_breach_damage"):
						d.call("apply_breach_damage", delta * 18.0, "fire", fp)
			# Char wooden props to destruction
			if physics_ref.world_builder != null and "physics_props" in physics_ref.world_builder:
				for prop in physics_ref.world_builder.physics_props:
					if not is_instance_valid(prop) or bool(prop.get_meta("_shattered", false)):
						continue
					if prop.global_position.distance_to(fp) <= 1.85:
						var mk := classify_material(prop)
						if mk in ["wood", "hay"]:
							var pid: int = prop.get_instance_id()
							var hp := float(_prop_burn_hp.get(pid, 4.5)) - delta
							_prop_burn_hp[pid] = hp
							if hp <= 0.0:
								shatter_prop(prop)
