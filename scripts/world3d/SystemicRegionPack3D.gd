class_name SystemicRegionPack3D
extends Node3D

## Unified single-source-of-truth attachable GTA6/RDR2/TOTK Systemic Freedom Pack.
## Any Full-3D region (Brabant Fens, Ghent Korenlei, Heverlee Valley, Port of Bruges)
## attaches this node in ~10 lines and automatically receives:
##   - SystemicWorldBus3D
##   - MaterialChemistry3D (inside SandboxPhysics3D: IRL oil-fire boilover, oil-only slip, rain/wind/flour/impact KO)
##   - WorldToys3D (steerable boats, stealable non-owned horses/carts, wall torches, hideable haystacks, chemistry props, coin toss)
##   - DragonPartnerController3D (GTA 6 Partner AI: Split Up, Distract Watch, Whistle Regroup, Haul Cattle/Loot, Fence Loot, Guard)
##   - WorldCleanupCrew3D (in-universe Town Carpenter & Street Sweeper)
##   - GTA/RDR2 Story-Essential NPC protection & indirect-kill failstate wiring
##   - Full-Confiscation Watch Lockup Cell + Cuttable Alarm Bell Ropes

signal systemic_notice(msg: String)

const BusScript := preload("res://scripts/world3d/SystemicWorldBus3D.gd")
const ToysScript := preload("res://scripts/world3d/WorldToys3D.gd")
const PartnerScript := preload("res://scripts/world3d/DragonPartnerController3D.gd")
const CleanupScript := preload("res://scripts/world3d/WorldCleanupCrew3D.gd")
const StoryDirectorScript := preload("res://scripts/world3d/StoryDirector3D.gd")

var region = null
var bus = null
var toys = null
var partner = null
var cleanup_crew = null
var story_director = null


func attach_to_region(p_region: Node, cfg: Dictionary = {}) -> void:
	name = "SystemicRegionPack3D"
	region = p_region
	var reg_id: String = str(cfg.get("region_id", region.region_id if "region_id" in region else "brabant_fens"))
	var sample_cb: Callable = cfg.get("sample_ground_cb", Callable())
	var water_y: float = float(cfg.get("waterline_y", -0.46))
	var water_cb: Callable = cfg.get("water_check_cb", Callable())

	# 1. SystemicWorldBus3D
	bus = BusScript.new()
	add_child(bus)
	bus.setup(region, reg_id, sample_cb)
	bus.story_npc_killed.connect(_on_story_npc_killed)

	var player = region.player if "player" in region else null
	var dragon = region.dragon if "dragon" in region else null
	var wb = region.world_builder if "world_builder" in region else null
	var sp = region.sandbox_physics if "sandbox_physics" in region else null
	var cm = region.crime_mgr if "crime_mgr" in region else null
	var lw = region.living_world if "living_world" in region else null
	var im = region.interior_mgr if "interior_mgr" in region else null
	var npcs_arr: Array = region.npcs if "npcs" in region else []

	# 2. Bind SandboxPhysics3D + MaterialChemistry3D
	if sp != null and sp.has_method("bind_systemic_bus"):
		sp.bind_systemic_bus(bus, cm)

	# 3. Bind OrganicCrime3D to bus (and ensure Lockup Cell + Bell Ropes are synced)
	if cm != null:
		cm.bus = bus
		if cm.lockup_cell_door != null and is_instance_valid(cm.lockup_cell_door):
			cm.lockup_cell_door.bus_ref = bus
			if not bus.lockable_doors.has(cm.lockup_cell_door):
				bus.lockable_doors.append(cm.lockup_cell_door)
		if cm.lockup_cell_pos != Vector3.INF and bus.lockup_cell.is_empty():
			bus.lockup_cell = {
				"cell_pos": cm.lockup_cell_pos,
				"door": cm.lockup_cell_door,
				"key_pos": cm.lockup_key_pos,
				"key_node": cm.lockup_key_node,
				"vent_pos": cm.lockup_vent_pos,
				"evidence_chest_pos": cm.evidence_chest_pos,
				"active_imprisoned": GameState.is_imprisoned,
			}

	# 4. Bind interior PushDoor3D instances (optionally lock designated doors for multi-method break-ins!)
	var lock_door_ids: Array = cfg.get("locked_door_ids", [])
	if im != null and "push_doors" in im:
		for d in im.push_doors:
			if is_instance_valid(d):
				d.bus_ref = bus
				if not bus.lockable_doors.has(d):
					bus.lockable_doors.append(d)
				if lock_door_ids.has(str(d.door_id)) and d.has_method("set_locked"):
					var vent_p: Vector3 = (d as Node3D).global_position + Vector3(1.4, 0.4, 0.4)
					d.call("set_locked", true, "wood_bolt", bus, vent_p)

	# 5. WorldToys3D (steerable boats, stealable horses/carts, wall torches, haystacks, chemistry props)
	toys = ToysScript.new()
	add_child(toys)
	toys.setup(bus, sp, wb, player, dragon, water_y, water_cb)
	toys.farm_paddock_pos = cfg.get("farm_paddock_pos", Vector3.INF)
	toys.toy_notice.connect(func(msg): _forward_notice(msg))

	for bdef in cfg.get("boats", []):
		toys.spawn_boat(str(bdef.get("id", "boat")), bdef.get("pos", Vector3.ZERO), float(bdef.get("yaw", 0.0)), bool(bdef.get("is_barge", false)))
	for hdef in cfg.get("stealable_horses", []):
		toys.spawn_stealable_horse(str(hdef.get("id", "horse")), hdef.get("pos", Vector3.ZERO), float(hdef.get("yaw", 0.0)), bool(hdef.get("with_cart", false)))
	for tdef in cfg.get("wall_torches", []):
		toys.spawn_wall_torch(str(tdef.get("id", "torch")), tdef.get("pos", Vector3.ZERO))
	for sdef in cfg.get("hiding_spots", []):
		toys.spawn_hiding_spot(str(sdef.get("id", "hay")), str(sdef.get("kind", "haystack")), sdef.get("pos", Vector3.ZERO))
	for cdef in cfg.get("chemistry_props", []):
		toys.spawn_chemistry_prop(str(cdef.get("id", "prop")), str(cdef.get("mat", "oil")), cdef.get("pos", Vector3.ZERO))

	bus.farm_drop_points = cfg.get("farm_drop_points", {})

	# 6. GTA 6-Style DragonPartnerController3D (Zero character switching!)
	if dragon != null:
		partner = PartnerScript.new()
		add_child(partner)
		partner.setup(dragon, player, bus, npcs_arr)
		partner.partner_order_changed.connect(func(ord_name, det): _forward_notice("Dragon [%s]: %s" % [ord_name, det]))
		partner.partner_delivery_completed.connect(func(mode, lbl, val):
			if mode == "fence":
				_forward_notice("Dragon fenced %s (+%d coins)" % [lbl, val])
			else:
				_forward_notice("Dragon hauled %s to Brabant Farm (+%d Hoard)" % [lbl, val])
		)

	# 7. Wire player, NPCs & LivingWorld3D references
	if player != null:
		player.bus_ref = bus
		player.world_toys_ref = toys
		player.partner_ctrl_ref = partner

	var story_names: Array = cfg.get("story_protected_names", ["Bailiff Vermeer", "Miller Willem", "Uncle Willem", "Clara"])
	for npc in npcs_arr:
		if not is_instance_valid(npc):
			continue
		if "bus_ref" in npc:
			npc.bus_ref = bus
		if "physics_ref" in npc:
			npc.physics_ref = sp
		if "story_protected" in npc:
			var nm := str(npc.get("npc_name"))
			for sn in story_names:
				if nm.to_lower().contains(str(sn).to_lower()):
					npc.story_protected = true
					break

	if lw != null:
		lw._bus_ref = bus
		lw._physics_ref = sp
		lw._toys_ref = toys
		lw._world_builder_ref = wb
		lw._region_id = reg_id

	# 8. In-Universe Repair & Cleanup Crew (Town Carpenter & Street Sweeper)
	cleanup_crew = CleanupScript.new()
	add_child(cleanup_crew)
	var home_pos: Vector3 = cfg.get("handyman_home", Vector3(36.0, 0.0, 14.0))
	home_pos.y = bus.sample_ground_y(home_pos.x, home_pos.z)
	cleanup_crew.setup(bus, cm, home_pos)
	cleanup_crew.repair_completed.connect(func(_jid, kind, _p):
		if kind == "door_broken":
			_forward_notice("Town carpenter repaired a broken door.")
		elif kind == "bell_rope_cut":
			_forward_notice("Town carpenter re-strung the alarm bell rope.")
	)

	# 9. Data-Driven GTA 6 Story Director, Kestrel Mail, Bartel Ash-Clues & Unmarked Secrets
	story_director = StoryDirectorScript.new()
	add_child(story_director)
	story_director.setup(region, reg_id, bus, sp, sample_cb)
	story_director.story_notice.connect(func(msg): _forward_notice(msg))


func try_interact(player_pos: Vector3) -> bool:
	if story_director != null and story_director.has_method("try_interact"):
		if bool(story_director.try_interact(player_pos)):
			return true
	return false


func _process(delta: float) -> void:
	if toys != null:
		toys.step_toys(delta)
	if partner != null:
		partner.step_partner(delta)
	if cleanup_crew != null:
		cleanup_crew.step_cleanup(delta)
	if story_director != null:
		story_director.step_story(delta)


func handle_watch_capture() -> Dictionary:
	## Called when knocked out by Watch/Inquisitors: puts player in physical Lockup Cell
	## and confiscates 100% of coins & goods into the Evidence Chest!
	if region == null or not ("crime_mgr" in region) or region.crime_mgr == null:
		return {}
	if region.crime_mgr.has_method("imprison_player"):
		var conf: Dictionary = region.crime_mgr.imprison_player(region.player)
		_forward_notice("Locked in the Watch cell! Confiscated %d coins & %d items into the Evidence Chest." % [int(conf.get("coins", 0)), int(conf.get("items", 0))])
		return conf
	return {}


func _on_story_npc_killed(npc_name: String, cause: String) -> void:
	var msg := "%s died (%s). The trail goes cold." % [npc_name, cause.replace("_", " ")]
	_forward_notice(msg)
	if region != null and "director" in region and region.director != null and region.director.ui != null:
		if region.director.ui.has_method("show_death_screen"):
			var retry_cb := Callable(region, "_respawn_after_death") if region.has_method("_respawn_after_death") else Callable()
			region.director.ui.show_death_screen(msg, retry_cb)


func _forward_notice(msg: String) -> void:
	systemic_notice.emit(msg)
	if region != null and region.has_method("_emit_status"):
		region.call("_emit_status", msg)
