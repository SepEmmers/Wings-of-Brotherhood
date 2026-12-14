extends "res://scripts/regions/RegionBase.gd"

## 8-Wing Cutaway Interior Suite for The Grand Metropolis of Ghent (`ghent_interiors`).
## Houses 8 isolated 960 x 720 cutaway interior wings arranged in a 4 x 2 grid:
##   "tavern"      -> The Crooked Loom Tavern (Fence Joris, bribe, indoor brawl)
##   "gravensteen" -> Gravensteen Bailiff's Hall & Evidence Room (chest, Inquisitors, culvert)
##   "ghent_vault" -> The Underground Ghent Vault (3 entry points, weight plate/lever gate, Vane's Blood-Ledger)
##   "st_bavo"     -> St. Bavo's Cathedral (stealable gilded candelabras, confessional cipher, zealots)
##   "belfry"      -> Ghent Belfry Clockwork & Bell-Chamber (Great Bell Rope lure, Charter Strongbox)
##   "vleeshuis"   -> Groot Vleeshuis Great Butchers' Hall (ButcherMinigamePanel carving block)
##   "foundry"     -> Master Smith's Foundry & Boiler Works (physical stealable Copper Boilers, pitch kegs)
##   "beguinage"   -> St. Elisabeth Beguinage Chapel & Apothecary (cellar culvert, 4-hour Rest Cot)

const MapData := preload("res://scripts/regions/GhentInteriorsMapData.gd")
const DrawHelper := preload("res://scripts/regions/GhentInteriorsDraw.gd")
const GhentCityMapData := preload("res://scripts/regions/GhentCityMapData.gd")
const GhentActivities := preload("res://scripts/regions/GhentCityActivities.gd")
const GhentInteriorsHD2DStageScript := preload("res://scripts/hd2d/GhentInteriorsHD2DStage.gd")

var current_wing_id: String = "tavern"
var current_entry_kind: String = "door"
var return_spawn: Vector2 = Vector2(2860.0, 1568.0)
var return_facing: Vector2 = Vector2.DOWN

var static_colliders: Array[Rect2] = []
var townsfolk_states: Array[Dictionary] = []
var wing_lights: Array[PointLight2D] = []
var fx_sparks: Array[Dictionary] = []
var bell_wave_rings: Array[Dictionary] = []

# Persistent wing state (mirrors GameState meta so re-entering preserves progress)
var vault_gate_open: bool = false
var vault_plate_pressed: bool = false
var vault_lever_pulled: bool = false
var vault_ledger_claimed: bool = false
var evidence_chest_opened: bool = false
var belfry_strongbox_opened: bool = false
var belfry_bell_ring_t: float = 0.0
var beguinage_stash_claimed: bool = false
var st_bavo_cipher_read: bool = false

var _exit_cd: float = 0.0
var hd2d_stage = null


func _ready() -> void:
	colliders = StaticBody2D.new()
	add_child(colliders)

	DrawHelper.setup_layers(self)

	hd2d_stage = GhentInteriorsHD2DStageScript.new()
	add_child(hd2d_stage)
	hd2d_stage.setup(self, assets)


func enter_region(opts: Dictionary = {}) -> void:
	GhentActivities.close_choice_menu(self)
	fx_sparks.clear()
	bell_wave_rings.clear()
	_exit_cd = 0.65
	portal_cooldown = 0.65

	current_wing_id = MapData.normalize_wing_id(str(opts.get("wing_id", "tavern")))
	current_entry_kind = str(opts.get("entry_kind", "door")).strip_edges().to_lower()
	if current_entry_kind.is_empty():
		current_entry_kind = "door"

	if opts.has("return_spawn") and opts["return_spawn"] is Vector2:
		return_spawn = Vector2(opts["return_spawn"])
	else:
		return_spawn = _resolve_exterior_return_spawn(current_wing_id, current_entry_kind)
	if opts.has("return_facing") and opts["return_facing"] is Vector2:
		return_facing = Vector2(opts["return_facing"])
	else:
		return_facing = Vector2.DOWN

	GameState.active_perspective = "boy"
	GameState.book2_started = true
	if GameState.active_companion_stage < 1:
		GameState.active_companion_stage = 1
		GameState.brabant_hatched = true

	_load_persistent_flags()
	if current_wing_id == "ghent_vault" and current_entry_kind == "culvert":
		vault_gate_open = true
		vault_lever_pulled = true
		GameState.set_meta("ghent_int_vault_gate_open", true)

	_rebuild_colliders()
	_rebuild_wing_lights()
	_init_wing_npcs()
	_build_wing_interactables()
	init_sandbox_systems("ghent_interiors_" + current_wing_id)
	for pspec: Dictionary in MapData.get_wing_sandbox_props(current_wing_id):
		sandbox_physics.spawn_prop(pspec)

	var sp_info: Dictionary = MapData.get_spawn_for(current_wing_id, current_entry_kind)
	var spawn_pos: Vector2 = opts.get("spawn", Vector2(sp_info["pos"]))
	var face_dir: Vector2 = opts.get("facing", Vector2(sp_info["facing"]))

	if player != null:
		player.position = spawn_pos
		player.facing = face_dir
		player.visible = true
		player.cutscene_hidden = false
		player.can_move = true
		player.set_carry_prop("", "")
	if director != null and director.companion != null and GameState.companion_posture != "stay":
		director.companion.global_position = spawn_pos - face_dir * 26.0

	_clamp_camera_to_active_wing(spawn_pos)

	if ui != null:
		ui.set_hud_visible(true)
		ui.set_flight_hud_mode(false)
		ui.update_world_map_state("ghent_interiors", player.position if player != null else spawn_pos)
		ui.refresh_hud()
		if ui.border_banner != null:
			ui.border_banner.show_banner(
				String(MapData.WING_TITLES.get(current_wing_id, "Ghent Interior")),
				String(MapData.WING_SUBTITLES.get(current_wing_id, "")),
				2.0
			)

	SoundManager.set_ambience(get_ambience_track())
	if hd2d_stage != null:
		hd2d_stage.on_region_enter(opts)
	queue_redraw()
	queue_foreground_redraw()


func exit_region() -> void:
	GhentActivities.close_choice_menu(self)
	if sandbox_physics != null:
		sandbox_physics.harvest_towed_loot_on_exit()
	if hd2d_stage != null:
		hd2d_stage.on_region_exit()
	if director != null and director.companion != null:
		director.companion.clear_hint_context()


func _resolve_exterior_return_spawn(wing_id: String, entry_kind: String) -> Vector2:
	var city_map_helper: RefCounted = GhentCityMapData.new()
	if city_map_helper != null and city_map_helper.has_method("get_interior_doorway_return"):
		var res: Variant = city_map_helper.call("get_interior_doorway_return", wing_id, entry_kind)
		if res is Vector2:
			return Vector2(res)
		if res is Dictionary and res.has("spawn") and res["spawn"] is Vector2:
			return Vector2(res["spawn"])
	return MapData.get_fallback_return_spawn(wing_id, entry_kind)


func _load_persistent_flags() -> void:
	vault_gate_open = GameState.has_meta("ghent_int_vault_gate_open") and bool(GameState.get_meta("ghent_int_vault_gate_open"))
	vault_lever_pulled = vault_gate_open
	vault_plate_pressed = false
	vault_ledger_claimed = GameState.inventory.has("Vane's Ghent Blood-Ledger") or (GameState.has_meta("ghent_int_vault_ledger") and bool(GameState.get_meta("ghent_int_vault_ledger")))
	evidence_chest_opened = GameState.has_meta("ghent_int_grav_chest") and bool(GameState.get_meta("ghent_int_grav_chest"))
	belfry_strongbox_opened = GameState.has_meta("ghent_int_belfry_box") and bool(GameState.get_meta("ghent_int_belfry_box"))
	beguinage_stash_claimed = GameState.has_meta("ghent_int_beg_stash") and bool(GameState.get_meta("ghent_int_beg_stash"))
	st_bavo_cipher_read = GameState.has_meta("ghent_int_bavo_cipher") and bool(GameState.get_meta("ghent_int_bavo_cipher"))


func _clamp_camera_to_active_wing(focus_pos: Vector2) -> void:
	if director == null or director.camera == null:
		return
	var cell: Rect2 = MapData.get_wing_cell_rect(current_wing_id)
	director.camera.limit_left = int(cell.position.x)
	director.camera.limit_right = int(cell.end.x)
	director.camera.limit_top = int(cell.position.y)
	director.camera.limit_bottom = int(cell.end.y)
	director.camera.position = focus_pos
	director.camera.reset_smoothing()


func _rebuild_colliders() -> void:
	for c in colliders.get_children():
		c.queue_free()
	static_colliders = MapData.get_static_colliders_for_wing(current_wing_id, vault_gate_open)
	for crect: Rect2 in static_colliders:
		add_box_collider(colliders, crect)


func _rebuild_wing_lights() -> void:
	for pl: PointLight2D in wing_lights:
		if pl != null and is_instance_valid(pl):
			pl.queue_free()
	wing_lights.clear()
	for ld: Dictionary in MapData.get_wing_lights(current_wing_id):
		var lpos: Vector2 = Vector2(ld["pos"])
		var lcol: Color = Color(ld.get("color", Color(1.0, 0.78, 0.40)))
		var pl: PointLight2D = assets.make_point_light(lpos, 2.7, lcol, 0.82)
		add_child(pl)
		wing_lights.append(pl)


func _init_wing_npcs() -> void:
	townsfolk_states.clear()
	for raw: Dictionary in MapData.get_wing_npcs(current_wing_id):
		var d: Dictionary = raw.duplicate(true)
		d["dir"] = Vector2.DOWN
		d["wp_idx"] = 0
		d["hp"] = 3
		townsfolk_states.append(d)


func _build_wing_interactables() -> void:
	interactables.clear()
	match current_wing_id:
		"tavern":
			interactables.append({
				"id": "int_tavern_joris",
				"name": "Speak with Fence Joris",
				"pos": MapData.get_tavern_joris_pos(),
				"radius": 84.0,
				"callback": _on_interact_fence_joris,
			})
		"gravensteen":
			interactables.append({
				"id": "int_grav_chest",
				"name": "Bailiff's Confiscated Evidence Chest",
				"pos": MapData.get_gravensteen_chest_pos(),
				"radius": 74.0,
				"callback": _on_interact_evidence_chest,
			})
		"ghent_vault":
			interactables.append({
				"id": "int_vault_lever",
				"name": "Iron Vault Gate Lever",
				"pos": MapData.get_vault_lever_pos(),
				"radius": 68.0,
				"callback": _on_interact_vault_lever,
			})
			interactables.append({
				"id": "int_vault_ledger",
				"name": "Vane's Ghent Blood-Ledger & Clara's Tag",
				"pos": MapData.get_vault_ledger_pos(),
				"radius": 76.0,
				"callback": _on_interact_vault_ledger,
			})
		"st_bavo":
			interactables.append({
				"id": "int_bavo_confessional",
				"name": "Inspect Confessional Cipher Note",
				"pos": MapData.get_st_bavo_confessional_pos(),
				"radius": 74.0,
				"callback": _on_interact_confessional_cipher,
			})
		"belfry":
			interactables.append({
				"id": "int_belfry_rope",
				"name": "Pull Great Bell Roland Rope",
				"pos": MapData.get_belfry_bell_rope_pos(),
				"radius": 78.0,
				"callback": _on_pull_belfry_bell,
			})
			interactables.append({
				"id": "int_belfry_box",
				"name": "Locked Brotherhood Charter Strongbox",
				"pos": MapData.get_belfry_strongbox_pos(),
				"radius": 72.0,
				"callback": _on_interact_belfry_strongbox,
			})
		"vleeshuis":
			interactables.append({
				"id": "int_vleeshuis_block",
				"name": "Master Butcher's Chopping Block",
				"pos": MapData.get_vleeshuis_block_pos(),
				"radius": 84.0,
				"callback": _on_interact_chopping_block,
			})
		"foundry":
			interactables.append({
				"id": "int_foundry_smith",
				"name": "Master Smith Willem & Anvil",
				"pos": MapData.get_foundry_anvil_pos(),
				"radius": 82.0,
				"callback": _on_interact_master_smith,
			})
		"beguinage":
			interactables.append({
				"id": "int_beguinage_cot",
				"name": "Rest on Infirmary Cot (4 Hours)",
				"pos": MapData.get_beguinage_cot_pos(),
				"radius": 76.0,
				"callback": _on_interact_rest_cot,
			})
			interactables.append({
				"id": "int_beguinage_culvert",
				"name": "Hidden Cellar Culvert",
				"pos": MapData.get_beguinage_culvert_pos(),
				"radius": 74.0,
				"callback": _on_interact_beguinage_culvert,
			})


func handle_region_input(event: InputEvent) -> bool:
	if GhentActivities.handle_choice_input(self, event):
		return true
	if hd2d_stage != null and hd2d_stage.handle_input(event):
		return true
	return false


func step_region(delta: float) -> void:
	if not is_inside_tree() or director == null or director.active_region != self:
		return
	_exit_cd = maxf(0.0, _exit_cd - delta)
	belfry_bell_ring_t = maxf(0.0, belfry_bell_ring_t - delta)
	_step_fx(delta)
	_step_npcs(delta)
	step_sandbox_systems(delta)

	if current_wing_id == "ghent_vault":
		_step_vault_weight_plate()
	if _step_exit_portals():
		return

	if director != null and director.camera != null and player != null:
		director.camera.position = player.position
	if player != null and player.visible:
		update_nearest_interactable(player.position)
	if not is_hd2d_stage_visible():
		queue_redraw()
		queue_foreground_redraw()
	if hd2d_stage != null:
		hd2d_stage.step(delta, Time.get_ticks_msec() * 0.001)


func _step_npcs(delta: float) -> void:
	for i in range(townsfolk_states.size()):
		var npc: Dictionary = townsfolk_states[i]
		var ag: Dictionary = organic_crime.find_agent(String(npc["id"]))
		if not ag.is_empty():
			npc["pos"] = Vector2(ag["pos"])
			npc["dir"] = Vector2(ag["dir"])
			if String(ag.get("state", "normal")) != "normal" or int(ag.get("hp", 3)) <= 0:
				continue
		var spd: float = float(npc.get("speed", 0.0))
		var wps: Array = npc.get("waypoints", [])
		if spd <= 1.0 or wps.size() < 2:
			continue
		var wp_idx: int = int(npc.get("wp_idx", 0)) % wps.size()
		var target: Vector2 = Vector2(wps[wp_idx])
		var cur: Vector2 = Vector2(npc["pos"])
		var diff: Vector2 = target - cur
		if diff.length() <= 8.0:
			npc["wp_idx"] = (wp_idx + 1) % wps.size()
		else:
			var step_v: Vector2 = diff.normalized() * spd * delta
			npc["pos"] = cur + step_v
			npc["dir"] = diff.normalized()
			if not ag.is_empty():
				ag["pos"] = npc["pos"]
				ag["dir"] = npc["dir"]


func _step_vault_weight_plate() -> void:
	var plate_p: Vector2 = MapData.get_vault_plate_pos()
	var pressed: bool = false
	if player != null and player.visible and player.position.distance_to(plate_p) <= 28.0:
		pressed = true
	if not pressed:
		for p: Dictionary in sandbox_physics.props:
			if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
				continue
			if Vector2(p["pos"]).distance_to(plate_p) <= 32.0:
				pressed = true
				break
	if pressed and not vault_plate_pressed:
		vault_plate_pressed = true
		_open_vault_gate("The bronze weight plate sinks with a resonant iron clank!")
	elif not pressed and vault_plate_pressed and not vault_lever_pulled:
		vault_plate_pressed = false


func _open_vault_gate(banner_sub: String) -> void:
	if vault_gate_open:
		return
	vault_gate_open = true
	GameState.set_meta("ghent_int_vault_gate_open", true)
	_rebuild_colliders()
	SoundManager.play_cage_break()
	SoundManager.play_door()
	SoundManager.play_chime()
	spawn_sparks(MapData.get_vault_gate_rect().get_center(), Color(0.98, 0.84, 0.36), 22)
	if director != null:
		director.trigger_camera_shake(4.5, 0.30)
	if ui != null and ui.border_banner != null:
		ui.border_banner.show_banner("VAULT GATE UNLATCHED", banner_sub, 2.0)


func _step_exit_portals() -> bool:
	if _exit_cd > 0.0 or player == null or not player.visible:
		return false
	if ui != null and ui.is_blocking_gameplay():
		return false
	var ppos: Vector2 = player.position
	var main_ex: Rect2 = MapData.get_exit_rect(current_wing_id)
	if main_ex.grow(4.0).has_point(ppos):
		_exit_to_ghent_city(return_spawn, return_facing)
		return true
	for sec: Dictionary in MapData.get_secondary_exits(current_wing_id):
		var sr: Rect2 = Rect2(sec["rect"])
		if sr.grow(4.0).has_point(ppos):
			var ek: String = String(sec.get("entry_kind", "culvert"))
			var out_pos: Vector2 = _resolve_exterior_return_spawn(current_wing_id, ek)
			_exit_to_ghent_city(out_pos, Vector2.DOWN)
			return true
	return false


func _exit_to_ghent_city(dest_spawn: Vector2, dest_facing: Vector2) -> void:
	_exit_cd = 1.0
	SoundManager.play_door()
	if director != null:
		director.load_region("ghent_city", {"spawn": dest_spawn, "facing": dest_facing})


# === DRAGON COMMAND HOOK (Beguinage Cellar Culvert & Foundry / Vault) ===

func find_dragon_command_target(origin: Vector2, target_pos: Vector2, _aim: Vector2, _stage: int) -> Dictionary:
	var ppos: Vector2 = player.position if player != null else origin
	if current_wing_id == "beguinage" and not beguinage_stash_claimed:
		var cp: Vector2 = MapData.get_beguinage_culvert_pos()
		if minf(ppos.distance_to(cp), target_pos.distance_to(cp)) <= 130.0:
			return {"kind": "vent_crawl", "target_pos": cp, "stand_pos": cp + Vector2(-28.0, 20.0)}
	if current_wing_id == "ghent_vault" and not vault_gate_open:
		var lp: Vector2 = MapData.get_vault_lever_pos()
		if minf(ppos.distance_to(lp), target_pos.distance_to(lp)) <= 130.0:
			return {"kind": "ember_puff", "target_pos": lp, "stand_pos": lp + Vector2(-24.0, 24.0)}
	return {}


func on_dragon_command(origin: Vector2, target_pos: Vector2, _aim: Vector2, stage: int) -> bool:
	if current_wing_id == "beguinage" and not beguinage_stash_claimed:
		var cp: Vector2 = MapData.get_beguinage_culvert_pos()
		if origin.distance_to(cp) <= 95.0 or target_pos.distance_to(cp) <= 95.0:
			_claim_beguinage_cellar_stash()
			return true
	if current_wing_id == "ghent_vault" and not vault_gate_open:
		var lp: Vector2 = MapData.get_vault_lever_pos()
		if origin.distance_to(lp) <= 95.0 or target_pos.distance_to(lp) <= 95.0:
			vault_lever_pulled = true
			_open_vault_gate("Your hatchling tripped the vault gate release!")
			return true
	sandbox_physics.on_dragon_command(self, "ember_puff", origin, target_pos, stage)
	return false


# === WING INTERACTION HANDLERS ===

func _on_interact_fence_joris() -> void:
	var can_bribe: bool = GameState.player_coins >= 25
	GhentActivities.open_choice_menu(
		self,
		"The Crooked Loom — Fence Joris",
		"Joris taps his brass balance scale in the quiet back booth. \"Coin for shinies, silver for silence, or a broken tankard for a good old Patershol riot.\"",
		[
			{"label": "Sell Stolen Shinies & Contraband for Groschen", "callback": _fence_stolen_goods},
			{"label": "Bribe Joris to Wipe Local Witness Grudges (25 Groschen)", "disabled": not can_bribe, "callback": _bribe_clear_grudges},
			{"label": "Smash a Tankard on the Bar (Trigger Indoor Brawl!)", "callback": _trigger_indoor_brawl},
		]
	)


func _fence_stolen_goods() -> void:
	var total: int = 0
	var sellable: Array[String] = [
		"Bailiff's Confiscated Contraband",
		"Tax-Wagon Blood-Manifest",
		"Dyed Wool Cloak Bolt",
		"Alchemical Oil Flask",
		"Brotherhood Charter Seal",
	]
	for item_name: String in sellable:
		if GameState.inventory.has(item_name):
			GameState.remove_item(item_name)
			total += 24
	for i in range(sandbox_physics.props.size() - 1, -1, -1):
		var p: Dictionary = sandbox_physics.props[i]
		var sv: int = int(p.get("shiny_value", 0))
		if sv <= 0 or bool(p.get("detonated", false)):
			continue
		if bool(p.get("carried", false)) or Vector2(p["pos"]).distance_to(MapData.get_tavern_joris_pos()) <= 180.0:
			total += sv
			if bool(p.get("carried", false)):
				sandbox_physics.carried_prop_id = ""
				if player != null:
					player.set_carry_prop("", "")
			sandbox_physics.props.remove_at(i)
	if total <= 0:
		if ui != null:
			ui.show_dialogue([
				{"speaker": "Fence Joris", "portrait": "portrait_quartermaster.png", "text": "Nothing glittering in your pockets yet, lad. Bring me gilded altar ware, a Bailiff's seal, or a Foundry boiler and I'll weigh it fair."}
			])
		return
	GameState.player_coins += total
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_tavern_joris_pos(), Color(1.0, 0.86, 0.34), 20)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": "Fence Joris", "portrait": "portrait_quartermaster.png", "text": "Fine Flemish work—no marks left by sunset. That's %d Groschen straight into your purse." % total}
		])


func _bribe_clear_grudges() -> void:
	if GameState.player_coins < 25:
		return
	GameState.player_coins -= 25
	GameState.npc_grudges.clear()
	GameState.district_notoriety["ghent_city"] = 0.0
	GameState.city_heat = 0.0
	GameState.emit_signal("state_updated")
	for ag: Dictionary in organic_crime.agents:
		if String(ag.get("state", "")) in ["pursue_player", "brawl_player", "flee_to_guard"]:
			ag["state"] = "normal"
			ag["bark"] = ""
			ag["bark_t"] = 0.0
	SoundManager.play_chime()
	spawn_sparks(MapData.get_tavern_joris_pos(), Color(0.56, 0.94, 0.72), 18)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": "Fence Joris", "portrait": "portrait_quartermaster.png", "text": "Word's already down the alley. Witnesses suddenly remember nothing, and the Watch will look past your collar."}
		])


func _trigger_indoor_brawl() -> void:
	var ctr: Vector2 = MapData.get_wing_bounds("tavern").get_center()
	SoundManager.play_cage_break()
	spawn_sparks(ctr, Color(0.98, 0.64, 0.28), 22)
	organic_crime.trigger_faction_hit(self, "smuggler", "watch", ctr)
	organic_crime.trigger_faction_hit(self, "civilian", "watch", ctr)
	if director != null:
		director.trigger_camera_shake(5.5, 0.28)


func _on_interact_evidence_chest() -> void:
	if evidence_chest_opened:
		if ui != null:
			ui.show_dialogue([
				{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(), "text": "Only cracked wax seals left inside the Bailiff's lockbox."}
			])
		return
	evidence_chest_opened = true
	GameState.set_meta("ghent_int_grav_chest", true)
	GameState.player_coins += 30
	GameState.add_item("Bailiff's Confiscated Contraband")
	GameState.add_dragon_bond(6)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_gravensteen_chest_pos(), Color(1.0, 0.86, 0.36), 22)
	organic_crime.report_crime(self, "theft", MapData.get_gravensteen_chest_pos(), "int_grav_inq1", 36.0)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Thirty silver Groschen and confiscated Flemish broadcloth! Slip out through the west drain culvert if the Catchpoles turn around."}
		])


func _on_interact_vault_lever() -> void:
	vault_lever_pulled = true
	_open_vault_gate("The iron counterweight drops and the vault portcullis rises!")


func _on_interact_vault_ledger() -> void:
	if vault_ledger_claimed:
		if ui != null:
			ui.show_dialogue([
				{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(), "text": "We already secured Vane's Ghent Blood-Ledger and Clara's Ropewalk Tag."}
			])
		return
	vault_ledger_claimed = true
	GameState.set_meta("ghent_int_vault_ledger", true)
	GameState.player_coins += 40
	GameState.add_item("Vane's Ghent Blood-Ledger")
	GameState.add_item("Clara's Ropewalk Tag")
	GameState.add_dragon_bond(15)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_vault_ledger_pos(), Color(1.0, 0.86, 0.34), 28)
	organic_crime.report_crime(self, "theft", MapData.get_vault_ledger_pos(), "int_vault_inq2", 45.0)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(), "text": "Clara's brass Bruges Ropewalk tag—lashed straight to Inquisitor Vane's Ghent Blood-Ledger. They built this vault to lock away your egg, and now they're shipping blood-tithes south to Namur."},
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "The margins name Old Heverlee and the Meuse cliff-citadel. Our farm can wait one more road—we're bringing your sister home."}
		])


func _on_interact_confessional_cipher() -> void:
	st_bavo_cipher_read = true
	GameState.set_meta("ghent_int_bavo_cipher", true)
	SoundManager.play_journal()
	spawn_sparks(MapData.get_st_bavo_confessional_pos(), Color(0.96, 0.88, 0.62), 14)
	if ui != null:
		ui.show_parchment_note(
			"St. Bavo Confessional — Torn Cipher Slip",
			"[b]CANON'S CONFESSIONAL MARGINALIA:[/b]\n\n• Altar tithes and silver censers moved to the [b]Scheldt Vault[/b] under Inquisitor Vane's seal.\n• Vault portcullis responds to the [b]western bronze floor weight-plate[/b] or the eastern iron release lever.\n• Shipment departs for Namur once the next Belfry curfew tolls.",
			"St. Bavo Side Confessional"
		)


func _on_pull_belfry_bell() -> void:
	belfry_bell_ring_t = 3.2
	GameState.set_meta("ghent_belfry_bell_rung", true)
	GameState.set_meta("ghent_belfry_lure_time", Time.get_ticks_msec() * 0.001)
	SoundManager.play_church_bell()
	if director != null:
		director.trigger_camera_shake(7.5, 0.42)
	var rp: Vector2 = MapData.get_belfry_bell_rope_pos()
	for k in range(3):
		bell_wave_rings.append({"pos": rp, "age": -float(k) * 0.35, "max_age": 2.0, "max_radius": 290.0})
	spawn_sparks(rp, Color(1.0, 0.88, 0.42), 24)
	if ui != null and ui.border_banner != null:
		ui.border_banner.show_banner("GREAT BELL ROLAND TOLLED", "Plaza guards outside Ghent Belfry are drawn toward the square!", 2.4)


func _on_interact_belfry_strongbox() -> void:
	if belfry_strongbox_opened:
		if ui != null:
			ui.show_dialogue([
				{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(), "text": "The Brotherhood Charter Strongbox is already empty."}
			])
		return
	belfry_strongbox_opened = true
	GameState.set_meta("ghent_int_belfry_box", true)
	GameState.player_coins += 35
	GameState.add_item("Brotherhood Charter Seal")
	GameState.add_dragon_bond(8)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_belfry_strongbox_pos(), Color(1.0, 0.86, 0.36), 22)
	organic_crime.report_crime(self, "theft", MapData.get_belfry_strongbox_pos(), "int_belfry_keeper", 30.0)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Thirty-five Groschen and an old Brotherhood wax charter tucked beneath the bell-tower gears!"}
		])


func _on_interact_chopping_block() -> void:
	if ui == null:
		_complete_butcher_shift()
		return
	ui.open_butcher_minigame(
		func(): _complete_butcher_shift(),
		func(): SoundManager.play_ui_click()
	)


func _complete_butcher_shift() -> void:
	GameState.player_coins += 20
	GameState.raw_rations += 3
	GameState.add_dragon_bond(4)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_vleeshuis_block_pos(), Color(0.98, 0.78, 0.34), 20)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": "Guildmaster Roel", "portrait": "portrait_baker.png", "text": "Cleanest blade-work in Groot Vleeshuis! Take twenty Groschen and three fresh mutton quarters for your little soot-hound."}
		])


func _on_interact_master_smith() -> void:
	GhentActivities.open_choice_menu(
		self,
		"Master Smith's Foundry & Boiler Works",
		"Master Smith Willem points to the gleaming riveted copper boilers on his east workbenches. \"Haul one out yourself if you buy it—or stoke my blast-furnace with dragon heat for wages.\"",
		[
			{
				"label": "Stoke the Blast-Furnace with Dragon Heat (+15 Groschen)",
				"callback": func():
					GameState.player_coins += 15
					GameState.add_dragon_bond(5)
					GameState.emit_signal("state_updated")
					SoundManager.play_oven_crackle()
					SoundManager.play_chime()
					spawn_sparks(MapData.get_foundry_forge_pos(), Color(1.0, 0.56, 0.16), 24)
					if ui != null:
						ui.refresh_hud()
						ui.show_dialogue([
							{"speaker": "Master Smith Willem", "portrait": "portrait_quartermaster.png", "text": "By the Saints, that hatchling's ember burns hotter than a wagon of charcoal! Take fifteen Groschen—and mind the explosive pitch casks."}
						]),
			},
			{
				"label": "Pay 20 Groschen for Claim on an East-Bench Copper Boiler",
				"disabled": GameState.player_coins < 20,
				"callback": func():
					GameState.player_coins -= 20
					GameState.emit_signal("state_updated")
					for p: Dictionary in sandbox_physics.props:
						if String(p.get("kind", "")) == "copper_boiler":
							p["owner_faction"] = ""
							p["owner_id"] = ""
					SoundManager.play_chime()
					spawn_sparks(MapData.get_foundry_anvil_pos(), Color(0.98, 0.78, 0.34), 16)
					if ui != null:
						ui.refresh_hud()
						ui.show_dialogue([
							{"speaker": "Master Smith Willem", "portrait": "portrait_quartermaster.png", "text": "Fair coin, fair copper. Lift a boiler right off the east bench and carry it out—no guild man will stop you."}
						]),
			},
		]
	)


func _on_interact_rest_cot() -> void:
	GameState.boy_hp = GameState.boy_max_hp
	GameState.city_heat = maxf(0.0, GameState.city_heat - 35.0)
	GameState.add_district_notoriety("ghent_city", -20.0)
	if GameState.world_clock != null:
		GameState.world_clock.advance_hours(4.0, self)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_beguinage_cot_pos(), Color(0.62, 0.94, 0.74), 20)
	if ui != null:
		ui.refresh_hud()
		if ui.border_banner != null:
			ui.border_banner.show_banner("BEGUINAGE REST (+4 HOURS)", "Hearts restored & city heat cooled", 2.2)


func _on_interact_beguinage_culvert() -> void:
	if beguinage_stash_claimed:
		if ui != null:
			ui.show_dialogue([
				{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Nothing left down that cellar drain except dried thyme and moss."}
			])
		return
	_claim_beguinage_cellar_stash()


func _claim_beguinage_cellar_stash() -> void:
	if beguinage_stash_claimed:
		return
	beguinage_stash_claimed = true
	GameState.set_meta("ghent_int_beg_stash", true)
	GameState.smoke_pellets += 2
	GameState.raw_rations += 2
	GameState.boy_hp = GameState.boy_max_hp
	GameState.add_item("Beguinage Apothecary Elixir")
	GameState.add_dragon_bond(6)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	spawn_sparks(MapData.get_beguinage_culvert_pos(), Color(0.56, 0.94, 0.80), 20)
	if ui != null:
		ui.refresh_hud()
		ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Squeezed straight through the cellar culvert! Found two smoke-pellets and a sealed apothecary elixir."}
		])


func spawn_sparks(origin: Vector2, col: Color, count: int = 12) -> void:
	for _i in range(count):
		var a: float = randf() * TAU
		var s: float = randf_range(26.0, 90.0)
		fx_sparks.append({
			"pos": origin,
			"vel": Vector2(cos(a), sin(a)) * s,
			"life": randf_range(0.28, 0.54),
			"max_life": 0.54,
			"sz": randf_range(2.2, 3.8),
			"col": col,
		})


func _step_fx(delta: float) -> void:
	for i in range(fx_sparks.size() - 1, -1, -1):
		var sp: Dictionary = fx_sparks[i]
		sp["life"] = float(sp["life"]) - delta
		sp["pos"] = Vector2(sp["pos"]) + Vector2(sp["vel"]) * delta
		if float(sp["life"]) <= 0.0:
			fx_sparks.remove_at(i)
	for i in range(bell_wave_rings.size() - 1, -1, -1):
		var ring: Dictionary = bell_wave_rings[i]
		ring["age"] = float(ring["age"]) + delta
		if float(ring["age"]) >= float(ring["max_age"]):
			bell_wave_rings.remove_at(i)


func get_surface_at(_pos: Vector2) -> String:
	if current_wing_id in ["tavern", "vleeshuis", "belfry", "beguinage"]:
		return "wood"
	return "cobble"


func get_ambience_track() -> String:
	if current_wing_id in ["tavern", "foundry", "beguinage"]:
		return "amb_hearth"
	return "amb_catacombs"


func get_lighting_tint() -> Color:
	match current_wing_id:
		"tavern", "foundry":
			return Color(0.92, 0.80, 0.70)
		"ghent_vault", "gravensteen":
			return Color(0.62, 0.65, 0.76)
		"st_bavo":
			return Color(0.76, 0.80, 0.90)
		"beguinage":
			return Color(0.94, 0.92, 0.86)
		_:
			return Color(0.84, 0.82, 0.78)


func update_region_lights(_time_val: float) -> void:
	sync_light_frustum(wing_lights, true)


func _draw() -> void:
	if is_hd2d_stage_visible():
		return
	DrawHelper.draw_region_entities(self, Time.get_ticks_msec() * 0.001)
