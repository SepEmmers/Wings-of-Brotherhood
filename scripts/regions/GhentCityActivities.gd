extends RefCounted

## All interactive district activities, minigame bridges, canonical story tie-ins,
## Guild-Pit arena bouts, native RAGE Tax-Wagon Escort ambush & strongbox drop,
## 4-Pier Canal Ferry, and Overhead Ziplines for The Grand Metropolis of Ghent (`ghent_city`).
## All stolen/purchased goods remain physically grounded in-world or fenced locally for Groschen.

const MapData := preload("res://scripts/regions/GhentCityMapData.gd")
const PlayerCombatHelperScript := preload("res://scripts/systems/PlayerCombatHelper.gd")
const BurnoutDialogueDataScript := preload("res://scripts/data/BurnoutDialogueData.gd")

const ALARM_BELL_POS := Vector2(4398.0, 648.0)
const BELFRY_BELL_POS := Vector2(3316.0, 2436.0)
const CRANE_BASE_POS := Vector2(2526.0, 1416.0)
const SCAFFOLD_RECTS: Array[Rect2] = [
	Rect2(1060.0, 2088.0, 84.0, 64.0),
	Rect2(1188.0, 2104.0, 68.0, 48.0),
]


# ==============================================================================
# LIGHTWEIGHT MEDIEVAL PARCHMENT CHOICE POPUP (clickable + [1]-[5] / [Esc])
# ==============================================================================

static func is_choice_menu_open(r) -> bool:
	if r == null or not r.has_meta("ghent_choice_layer"):
		return false
	var panel = r.get_meta("ghent_choice_layer")
	return panel != null and is_instance_valid(panel) and bool(panel.visible)


static func close_choice_menu(r) -> void:
	if r != null and r.has_meta("ghent_choice_layer"):
		var layer = r.get_meta("ghent_choice_layer")
		if layer != null and is_instance_valid(layer):
			layer.visible = false
	if r != null:
		r.set_meta("ghent_choice_callbacks", [])
		if r.player != null and r.ui != null and not r.ui.is_blocking_gameplay():
			r.player.can_move = true


static func open_choice_menu(r, title_txt: String, sub_txt: String, options: Array[Dictionary]) -> void:
	if r == null:
		return
	var layer: CanvasLayer = r.get_meta("ghent_choice_layer") if r.has_meta("ghent_choice_layer") else null
	if layer == null or not is_instance_valid(layer):
		layer = CanvasLayer.new()
		layer.name = "GhentChoiceLayer"
		layer.layer = 4
		r.add_child(layer)
		r.set_meta("ghent_choice_layer", layer)
	for ch in layer.get_children():
		ch.queue_free()

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.02, 0.04, 0.45)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(backdrop)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(460.0, 120.0)
	panel.offset_left = -230.0
	panel.offset_right = 230.0
	panel.offset_top = -140.0
	panel.offset_bottom = 140.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.08, 0.07, 0.96)
	sb.border_color = Color(0.80, 0.63, 0.30, 0.96)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = title_txt
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", Color(0.97, 0.86, 0.54))
	vbox.add_child(title_lbl)

	if not sub_txt.is_empty():
		var sub_lbl := Label.new()
		sub_lbl.text = sub_txt
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_lbl.add_theme_font_size_override("font_size", 12)
		sub_lbl.add_theme_color_override("font_color", Color(0.84, 0.79, 0.68))
		vbox.add_child(sub_lbl)

	var cbs: Array[Callable] = []
	for i in range(options.size()):
		var opt: Dictionary = options[i]
		var cb: Callable = opt.get("callback", Callable())
		cbs.append(cb)
		var btn := Button.new()
		btn.text = "[%d] %s" % [i + 1, str(opt.get("label", "Option"))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.disabled = bool(opt.get("disabled", false))
		var idx: int = i
		btn.pressed.connect(func():
			SoundManager.play_ui_click()
			close_choice_menu(r)
			if idx < cbs.size() and cbs[idx].is_valid():
				cbs[idx].call()
		)
		vbox.add_child(btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "[Esc] Leave"
	cancel_btn.pressed.connect(func():
		SoundManager.play_ui_click()
		close_choice_menu(r)
	)
	vbox.add_child(cancel_btn)

	r.set_meta("ghent_choice_callbacks", cbs)
	layer.visible = true
	if r.player != null:
		r.player.can_move = false


static func handle_choice_input(r, event: InputEvent) -> bool:
	if not is_choice_menu_open(r):
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			SoundManager.play_ui_click()
			close_choice_menu(r)
			return true
		var key_idx: int = -1
		match event.keycode:
			KEY_1: key_idx = 0
			KEY_2: key_idx = 1
			KEY_3: key_idx = 2
			KEY_4: key_idx = 3
			KEY_5: key_idx = 4
		if key_idx >= 0:
			var cbs: Array = r.get_meta("ghent_choice_callbacks", []) if r.has_meta("ghent_choice_callbacks") else []
			if key_idx < cbs.size():
				var cb: Callable = cbs[key_idx]
				SoundManager.play_ui_click()
				close_choice_menu(r)
				if cb.is_valid():
					cb.call()
				return true
	return true


# ==============================================================================
# 1. KRAANLEI HARBOUR WINCH CRANE (+ KnotMinigame Supercharge)
# ==============================================================================

static func on_interact_harbour_crane(r) -> void:
	if not r.crane_rigged:
		open_choice_menu(
			r,
			"Kraanlei Harbour Winch Crane",
			"Crane-Master Joost eyes the frayed hemp hoist. Splice a proper knot to supercharge the winch, or swing the boom as-is.",
			[
				{"label": "Rig & Supercharge Hoist (Knot Minigame — +8 Groschen)", "callback": func(): start_crane_knot_rig(r)},
				{"label": "Swing & Drop Hoist Crate Now", "callback": func(): operate_harbour_crane(r)},
			]
		)
	else:
		operate_harbour_crane(r)


static func start_crane_knot_rig(r) -> void:
	if r.ui == null:
		complete_crane_rig(r)
		return
	r.ui.open_knot_minigame(
		"dragon_splice",
		func(): complete_crane_rig(r),
		func():
			SoundManager.play_knot_snag()
			r.spawn_sparks(CRANE_BASE_POS, Color(0.95, 0.42, 0.28), 10)
	)


static func complete_crane_rig(r) -> void:
	r.crane_rigged = true
	GameState.player_coins += 8
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	r.spawn_sparks(CRANE_BASE_POS, Color(0.98, 0.84, 0.34), 18)
	if r.ui != null:
		r.ui.refresh_hud()
		r.ui.show_dialogue([
			{"speaker": "Crane-Master Joost", "portrait": "portrait_quartermaster.png", "text": "By Saint Bavo, that splice holds like iron! Swing that boom whenever a Leie barge glides underneath—or drop a crate on any catchpole prowling the quay."}
		])


static func operate_harbour_crane(r) -> bool:
	r.crane_angle = fmod(r.crane_angle + PI * 0.5, TAU)
	r.crane_hoist_pos = CRANE_BASE_POS + Vector2(cos(r.crane_angle), sin(r.crane_angle)) * 96.0
	SoundManager.play_knot_cinch()
	r.spawn_sparks(r.crane_hoist_pos, Color(0.96, 0.80, 0.34), 14)

	var hit_barge: bool = false
	for b: Dictionary in r.get_barges():
		var br: Rect2 = b["rect"]
		if br.get_center().distance_to(r.crane_hoist_pos) <= 155.0:
			hit_barge = true
			break
	if hit_barge:
		var payout: int = 20 if r.crane_rigged else 12
		GameState.player_coins += payout
		GameState.emit_signal("state_updated")
		SoundManager.play_chime()
		r.spawn_sparks(r.crane_hoist_pos, Color(1.0, 0.88, 0.36), 20)
		if r.ui != null:
			r.ui.refresh_hud()
		return true

	# Heavy crate drop can stun nearby Watch/Inquisitors or damage Tax-Wagon
	var stunned_any: bool = false
	for ag: Dictionary in r.organic_crime.agents:
		if int(ag["hp"]) > 0 and Vector2(ag["pos"]).distance_to(r.crane_hoist_pos) <= 125.0:
			ag["hp"] = maxi(0, int(ag["hp"]) - 2)
			ag["stun_t"] = maxf(float(ag["stun_t"]), 4.0)
			ag["bark"] = "My ribs—who dropped that crate?!"
			ag["bark_t"] = 2.4
			stunned_any = true
	if not r.tax_wagon.is_empty() and not bool(r.tax_wagon.get("looted", false)):
		if Vector2(r.tax_wagon["pos"]).distance_to(r.crane_hoist_pos) <= 145.0:
			damage_tax_wagon(r, 3, r.crane_hoist_pos)
			stunned_any = true
	if stunned_any:
		SoundManager.play_cage_break()
		if r.director != null:
			r.director.trigger_camera_shake(6.5, 0.25)
		r.organic_crime.report_crime(r, "assault", r.crane_hoist_pos, "", 30.0)
	return true


# ==============================================================================
# 2. GRAVENSTEEN DRAWBRIDGE, CULVERT & EVIDENCE VAULT HEIST
# ==============================================================================

static func toggle_gravensteen_drawbridge(r, force_open: bool = false) -> void:
	var next_open: bool = true if force_open else (not r.drawbridge_open)
	if r.drawbridge_open == next_open:
		return
	r.drawbridge_open = next_open
	r.set_body_collision_enabled(r.drawbridge_body, not r.drawbridge_open)
	SoundManager.play_cage_break()
	SoundManager.play_door()
	r.spawn_sparks(Vector2(736.0, 1068.0), Color(0.95, 0.82, 0.42), 16)
	if r.director != null:
		r.director.trigger_camera_shake(4.0, 0.20)


static func on_interact_evidence_chest(r) -> void:
	if r.evidence_chest_opened:
		if r.ui != null:
			r.ui.show_dialogue([
				{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(), "text": "Already cleaned out the Bailiff's lockbox. Nothing left but wax seals and dust."}
			])
		return
	r.evidence_chest_opened = true
	GameState.set_meta("ghent_int_grav_chest", true)
	GameState.player_coins += 30
	GameState.add_item("Bailiff's Confiscated Contraband")
	GameState.add_dragon_bond(6)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(1032.0, 844.0), Color(1.0, 0.86, 0.36), 22)
	r.organic_crime.report_crime(r, "theft", Vector2(1032.0, 844.0), "npc_grav_inq2", 38.0)
	if r.ui != null:
		r.ui.refresh_hud()
		r.ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Thirty bright Groschen and smuggled Flemish silks! The Bailiff hoards better than a magpie."}
		])


# ==============================================================================
# 3. THE CROOKED LOOM TAVERN & FENCE JORIS (Local Fence for Groschen)
# ==============================================================================

static func on_interact_tavern_fence(r) -> void:
	var has_bribe: bool = GameState.player_coins >= 25
	var has_keg_coin: bool = GameState.player_coins >= 10
	open_choice_menu(
		r,
		"The Crooked Loom — Fence Joris",
		"Joris leans over an ale cask with a brass balance scale. \"Coin, silence, or chaos—pick your poison, lad.\"",
		[
			{"label": "Fence Stolen Shiny Loot & Contraband for Groschen", "callback": func(): fence_stolen_loot(r)},
			{"label": "Bribe Joris to Wipe Grudges & Heat (25 Groschen)", "disabled": not has_bribe, "callback": func(): bribe_fence_clear_heat(r)},
			{"label": "Smash a Tavern Mug (Spark a Patershol Brawl!)", "callback": func(): spark_tavern_brawl(r)},
			{"label": "Buy Black-Market Powder Keg (10 Groschen)", "disabled": not has_keg_coin, "callback": func(): buy_black_market_keg(r)},
		]
	)


static func fence_stolen_loot(r) -> int:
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
			total += 22

	# Also fence any physically carried or nearby stolen shiny props / copper boilers locally
	for i in range(r.sandbox_physics.props.size() - 1, -1, -1):
		var p: Dictionary = r.sandbox_physics.props[i]
		var sv: int = int(p.get("shiny_value", 0))
		if sv <= 0 or bool(p.get("detonated", false)):
			continue
		var near_tavern: bool = Vector2(p["pos"]).distance_to(Vector2(2952.0, 624.0)) <= 165.0 or bool(p.get("carried", false))
		if near_tavern:
			total += sv
			if bool(p.get("carried", false)):
				r.sandbox_physics.carried_prop_id = ""
				if r.player != null:
					r.player.set_carry_prop("", "")
			r.sandbox_physics.props.remove_at(i)

	if total <= 0:
		if r.ui != null:
			r.ui.show_dialogue([
				{"speaker": "Fence Joris", "portrait": "portrait_quartermaster.png", "text": "Empty pockets, lad. Lift something gilded from Gravensteen, St. Bavo, or the Scheldt Vault and bring it right here."}
			])
		return 0

	GameState.player_coins += total
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(2952.0, 624.0), Color(1.0, 0.86, 0.32), 18)
	if r.ui != null:
		r.ui.refresh_hud()
		r.ui.show_dialogue([
			{"speaker": "Fence Joris", "portrait": "portrait_quartermaster.png", "text": "Clean silver, no questions asked. That's %d Groschen straight into your purse." % total}
		])
	return total


static func bribe_fence_clear_heat(r) -> bool:
	if GameState.player_coins < 25:
		return false
	GameState.player_coins -= 25
	GameState.npc_grudges.clear()
	GameState.district_notoriety["ghent_city"] = 0.0
	GameState.city_heat = 0.0
	GameState.emit_signal("state_updated")
	for ag: Dictionary in r.organic_crime.agents:
		if str(ag["state"]) in ["pursue_player", "brawl_player", "flee_to_guard"]:
			ag["state"] = "normal"
			ag["bark"] = ""
			ag["bark_t"] = 0.0
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(2952.0, 624.0), Color(0.55, 0.92, 0.72), 16)
	if r.ui != null:
		r.ui.refresh_hud()
		r.ui.show_dialogue([
			{"speaker": "Fence Joris", "portrait": "portrait_quartermaster.png", "text": "Consider the Watch blind and the merchants suddenly forgetful. Walk easy through Ghent."}
		])
	return true


static func spark_tavern_brawl(r) -> void:
	var origin: Vector2 = Vector2(2952.0, 640.0)
	SoundManager.play_cage_break()
	r.spawn_sparks(origin, Color(0.96, 0.62, 0.28), 16)
	r.organic_crime.trigger_faction_hit(r, "smuggler", "watch", origin)
	r.organic_crime.trigger_faction_hit(r, "civilian", "watch", origin)
	if r.director != null:
		r.director.trigger_camera_shake(5.0, 0.25)


static func buy_black_market_keg(r) -> bool:
	if GameState.player_coins < 10:
		return false
	GameState.player_coins -= 10
	GameState.emit_signal("state_updated")
	var pos: Vector2 = (Vector2(r.player.position) + Vector2(24.0, 12.0)) if r.player != null else Vector2(2960.0, 668.0)
	r.sandbox_physics.spawn_prop({
		"kind": "powder_keg",
		"name": "Smuggler Powder Keg",
		"tex": "prop_barrel.png",
		"pos": pos,
		"weight": 1.4,
		"flammable": true,
		"explosive": true,
		"tint": Color(1.0, 0.50, 0.36),
	})
	SoundManager.play_crate_pickup()
	if r.ui != null:
		r.ui.refresh_hud()
	return true


# ==============================================================================
# 4. VRIJDAGMARKT MARKET STALLS, TARGET-THROW WAGER & LIVESTOCK
# ==============================================================================

static func on_interact_market_stall(r, stall: Dictionary) -> void:
	var price: int = int(stall.get("price", 6))
	var item_name: String = str(stall.get("item_name", "Market Goods"))
	var vendor_name: String = str(stall.get("vendor_name", "Merchant"))
	var stall_pos: Vector2 = Vector2(stall.get("pos", Vector2.ZERO))
	var stall_id: String = str(stall.get("id", ""))
	var vendor_id: String = "npc_vrij_" + str(stall.get("kind", "baker"))
	open_choice_menu(
		r,
		str(stall.get("name", "Vrijdagmarkt Stall")),
		"%s eyes you over the counter. \"%s — %d Groschen.\"" % [vendor_name, item_name, price],
		[
			{
				"label": "Buy %s (%d Groschen)" % [item_name, price],
				"disabled": GameState.player_coins < price,
				"callback": func(): _buy_from_stall(r, stall_id, item_name, price, stall_pos),
			},
			{
				"label": "Snatch %s & Bolt! (Steal)" % item_name,
				"callback": func(): _steal_from_stall(r, stall_id, item_name, vendor_id, stall_pos),
			},
		]
	)


static func _buy_from_stall(r, stall_id: String, item_name: String, price: int, pos: Vector2) -> void:
	if GameState.player_coins < price:
		return
	GameState.player_coins -= price
	_grant_stall_reward(stall_id, item_name)
	SoundManager.play_chime()
	r.spawn_sparks(pos, Color(0.96, 0.86, 0.42), 10)
	if r.ui != null:
		r.ui.refresh_hud()


static func _steal_from_stall(r, stall_id: String, item_name: String, vendor_id: String, pos: Vector2) -> void:
	_grant_stall_reward(stall_id, item_name)
	GameState.add_npc_grudge(vendor_id, 45.0)
	SoundManager.play_dodge()
	r.spawn_sparks(pos, Color(0.95, 0.34, 0.24), 12)
	r.organic_crime.report_crime(r, "theft", pos, vendor_id, 30.0)
	if r.ui != null:
		r.ui.refresh_hud()


static func _grant_stall_reward(stall_id: String, item_name: String) -> void:
	match stall_id:
		"stall_baker", "stall_butcher", "stall_cheese":
			GameState.raw_rations += 2
			GameState.boy_hp = mini(GameState.boy_max_hp, GameState.boy_hp + 1)
		"stall_alchemist":
			GameState.smoke_pellets += 1
			GameState.add_item(item_name)
		_:
			GameState.add_item(item_name)
	GameState.emit_signal("state_updated")


static func on_interact_target_wager(r) -> void:
	if bool(r.wager_state.get("active", false)):
		return
	start_target_wager(r)


static func start_target_wager(r) -> void:
	var targets: Array[Dictionary] = [
		{"pos": Vector2(3948.0, 1044.0), "hit": false},
		{"pos": Vector2(3948.0, 1080.0), "hit": false},
		{"pos": Vector2(3948.0, 1116.0), "hit": false},
		{"pos": Vector2(3982.0, 1062.0), "hit": false},
		{"pos": Vector2(3982.0, 1098.0), "hit": false},
	]
	r.wager_state = {
		"active": true,
		"time_left": 20.0,
		"hits": 0,
		"total": targets.size(),
		"targets": targets,
	}
	# Ensure fresh throwable crates sit ready in the lane
	for offset_y: float in [-18.0, 22.0]:
		r.sandbox_physics.spawn_prop({
			"kind": "crate",
			"name": "Wager Throw Crate",
			"tex": "prop_crate.png",
			"pos": Vector2(3754.0, 1078.0 + offset_y),
			"weight": 0.95,
			"flammable": true,
		})
	SoundManager.play_ship_bell()
	r.spawn_sparks(Vector2(3740.0, 1078.0), Color(0.98, 0.84, 0.34), 14)
	if r.ui != null and r.ui.border_banner != null:
		r.ui.border_banner.show_banner("TARGET-THROW WAGER", "Smash 5 jugs in 20 seconds!", 2.2)


static func step_target_wager(r, delta: float) -> void:
	if not bool(r.wager_state.get("active", false)):
		return
	r.wager_state["time_left"] = maxf(0.0, float(r.wager_state["time_left"]) - delta)
	var targets: Array = r.wager_state.get("targets", [])
	for p: Dictionary in r.sandbox_physics.props:
		if bool(p.get("carried", false)) or bool(p.get("detonated", false)):
			continue
		var spd: float = Vector2(p.get("vel", Vector2.ZERO)).length()
		if spd < 40.0 and float(p.get("z_height", 0.0)) < 1.0:
			continue
		var ppos: Vector2 = Vector2(p["pos"])
		for tg: Dictionary in targets:
			if bool(tg["hit"]):
				continue
			if ppos.distance_to(Vector2(tg["pos"])) <= 30.0:
				tg["hit"] = true
				r.wager_state["hits"] = int(r.wager_state["hits"]) + 1
				SoundManager.play_cage_break()
				SoundManager.play_chime()
				r.spawn_sparks(Vector2(tg["pos"]), Color(1.0, 0.82, 0.30), 16)
				if int(r.wager_state["hits"]) >= int(r.wager_state["total"]):
					_finish_target_wager(r)
					return
	if float(r.wager_state["time_left"]) <= 0.0:
		_finish_target_wager(r)


static func _finish_target_wager(r) -> void:
	r.wager_state["active"] = false
	var hits: int = int(r.wager_state.get("hits", 0))
	var total: int = int(r.wager_state.get("total", 5))
	var prize: int = 25 if hits >= total else (10 if hits >= 3 else 0)
	if prize > 0:
		GameState.player_coins += prize
		GameState.emit_signal("state_updated")
		SoundManager.play_chime()
	if r.ui != null:
		r.ui.refresh_hud()
		if r.ui.border_banner != null:
			var sub: String = "Won %d Groschen! (%d/%d jugs)" % [prize, hits, total] if prize > 0 else "Only %d/%d jugs smashed. Try again!" % [hits, total]
			r.ui.border_banner.show_banner("WAGER COMPLETE", sub, 2.2)


# ==============================================================================
# 5. BELFRY BELL & VRIJDAGMARKT ALARM ROPE (+ Witness Sprint Logic)
# ==============================================================================

static func ring_belfry_bell(r, from_interior: bool = false) -> void:
	if not from_interior:
		SoundManager.play_church_bell()
		if r.director != null:
			r.director.trigger_camera_shake(5.5, 0.35)
	for k in range(3):
		r.bell_wave_rings.append({
			"pos": BELFRY_BELL_POS,
			"age": -float(k) * 0.42,
			"max_age": 2.4,
			"max_radius": 680.0,
		})
	r.spawn_sparks(BELFRY_BELL_POS, Color(0.98, 0.86, 0.42), 20)
	# Lure nearby Watch & Inquisitors toward the Belfry plaza!
	for ag: Dictionary in r.organic_crime.agents:
		if str(ag["faction"]) in ["watch", "inquisitor"] and int(ag["hp"]) > 0:
			var d: float = Vector2(ag["pos"]).distance_to(BELFRY_BELL_POS)
			if d <= 760.0:
				ag["state"] = "normal"
				ag["bark"] = "Great Bell Roland?! Check the Belfry!"
				ag["bark_t"] = 2.8
				var rd = ag.get("ref_dict", null)
				if rd is Dictionary:
					rd["lure_pos"] = BELFRY_BELL_POS + Vector2(randf_range(-60.0, 60.0), randf_range(20.0, 70.0))
					rd["lure_t"] = 10.0


static func cut_or_sabotage_alarm_rope(r) -> void:
	if r.alarm_rope_cut:
		return
	r.alarm_rope_cut = true
	SoundManager.play_knot_snag()
	SoundManager.play_cage_break()
	r.spawn_sparks(ALARM_BELL_POS, Color(0.95, 0.78, 0.34), 16)
	if r.ui != null and r.ui.border_banner != null:
		r.ui.border_banner.show_banner("ALARM ROPE SEVERED", "Witnesses cannot ring the Vrijdagmarkt bell", 2.0)


static func step_witness_alarm_sprints(r, delta: float) -> void:
	for ag: Dictionary in r.organic_crime.agents:
		if str(ag["state"]) != "flee_to_guard" or int(ag["hp"]) <= 0 or float(ag["stun_t"]) > 0.0:
			continue
		var apos: Vector2 = Vector2(ag["pos"])
		var d_bell: float = apos.distance_to(ALARM_BELL_POS)
		if d_bell <= 680.0:
			var mv: Vector2 = r.compute_nav_move_dir(apos, ALARM_BELL_POS, r.static_colliders, 10.0)
			ag["pos"] = r.steer_and_move_actor(apos, mv, 126.0, delta, r.static_colliders, 10.0)
			ag["dir"] = mv
			if Vector2(ag["pos"]).distance_to(ALARM_BELL_POS) <= 44.0:
				if r.alarm_rope_cut:
					ag["state"] = "normal"
					ag["bark"] = "The alarm rope's been cut!"
					ag["bark_t"] = 2.8
				else:
					ag["state"] = "normal"
					ag["bark"] = "SOUND THE BELL! WATCHMEN!"
					ag["bark_t"] = 2.6
					SoundManager.play_alert_horn()
					r.bell_wave_rings.append({"pos": ALARM_BELL_POS, "age": 0.0, "max_age": 1.8, "max_radius": 520.0})
					GameState.add_district_notoriety("ghent_city", 10.0)
					for guard: Dictionary in r.organic_crime.agents:
						if str(guard["faction"]) in ["watch", "inquisitor"] and int(guard["hp"]) > 0:
							if Vector2(guard["pos"]).distance_to(ALARM_BELL_POS) <= 640.0:
								guard["state"] = "pursue_player"
								guard["chase_lose_t"] = 10.0
								guard["bark"] = "To Vrijdagmarkt! Seal the square!"
								guard["bark_t"] = 2.4


# ==============================================================================
# 6. FOUNDRY FORGE, COLLAPSIBLE SCAFFOLDING & OIL SLICKS
# ==============================================================================

static func on_interact_master_forge(r) -> void:
	open_choice_menu(
		r,
		"Master Smith Willem's Forge",
		"Willem wipes soot from his brow. \"Need a riveted copper boiler? Pay coin and haul it yourself—or let your little fire-breather stoke my crucible.\"",
		[
			{
				"label": "Buy Riveted Copper Boiler (20 Groschen — Spawns at Forge)",
				"disabled": GameState.player_coins < 20,
				"callback": func():
					GameState.player_coins -= 20
					GameState.emit_signal("state_updated")
					r.sandbox_physics.spawn_prop({
						"kind": "copper_boiler",
						"name": "Riveted Copper Boiler",
						"tex": "prop_barrel.png",
						"pos": Vector2(786.0, 2178.0),
						"weight": 1.65,
						"flammable": false,
						"shiny_value": 40,
						"tint": Color(0.88, 0.56, 0.34),
					})
					SoundManager.play_chime()
					r.spawn_sparks(Vector2(786.0, 2178.0), Color(0.98, 0.72, 0.26), 16)
					if r.ui != null:
						r.ui.refresh_hud()
						r.ui.show_dialogue([
							{"speaker": "Master Smith Willem", "portrait": "portrait_quartermaster.png", "text": "Fresh off the anvil, right beside my hearth. Carry it, rope it to a wagon, or load it onto a barge—she's yours."}
						]),
			},
			{
				"label": "Stoke Crucible with Dragon Heat (+15 Groschen Tip)",
				"callback": func():
					GameState.player_coins += 15
					GameState.add_dragon_bond(4)
					GameState.emit_signal("state_updated")
					SoundManager.play_oven_crackle()
					SoundManager.play_chime()
					r.spawn_sparks(Vector2(764.0, 2160.0), Color(1.0, 0.56, 0.18), 22)
					if r.ui != null:
						r.ui.refresh_hud()
						r.ui.show_dialogue([
							{"speaker": "Master Smith Willem", "portrait": "portrait_quartermaster.png", "text": "Hah! That little soot-wyrm melts bronze twice as fast as oak charcoal. Take fifteen Groschen and don't tell the guild."}
						]),
			},
		]
	)


static func try_collapse_scaffold(r, tip_pos: Vector2) -> bool:
	for i in range(SCAFFOLD_RECTS.size()):
		if bool(r.scaffolds_collapsed.get(i, false)):
			continue
		var sr: Rect2 = SCAFFOLD_RECTS[i]
		if sr.grow(42.0).has_point(tip_pos):
			r.scaffolds_collapsed[i] = true
			var ctr: Vector2 = sr.get_center()
			SoundManager.play_cage_break()
			if r.director != null:
				r.director.trigger_camera_shake(7.0, 0.30)
			r.spawn_sparks(ctr, Color(0.86, 0.64, 0.36), 24)
			for ag: Dictionary in r.organic_crime.agents:
				if int(ag["hp"]) > 0 and Vector2(ag["pos"]).distance_to(ctr) <= 135.0:
					ag["hp"] = maxi(0, int(ag["hp"]) - 2)
					ag["stun_t"] = maxf(float(ag["stun_t"]), 4.2)
					ag["bark"] = "Timber—watch out!"
					ag["bark_t"] = 2.4
			r.organic_crime.report_crime(r, "assault", ctr, "", 28.0)
			return true
	return false


static func step_oil_slicks_and_breach(r, delta: float) -> void:
	# Age ignited oil slicks & spread fire to nearby kegs
	for oid in r.oil_slicks_ignited.keys():
		var t_left: float = float(r.oil_slicks_ignited[oid]) - delta
		if t_left <= 0.0:
			r.oil_slicks_ignited.erase(oid)
		else:
			r.oil_slicks_ignited[oid] = t_left

	for slick: Dictionary in MapData.get_oil_slicks():
		var oid: String = str(slick["id"])
		if r.oil_slicks_ignited.has(oid):
			continue
		var spos: Vector2 = Vector2(slick["pos"])
		var srad: float = float(slick["radius"])
		var lit: bool = false
		for fp: Dictionary in r.sandbox_physics.fire_patches:
			if Vector2(fp["pos"]).distance_to(spos) <= srad + 20.0:
				lit = true
				break
		if not lit:
			for p: Dictionary in r.sandbox_physics.props:
				if float(p.get("burning_t", 0.0)) > 0.0 and Vector2(p["pos"]).distance_to(spos) <= srad + 18.0:
					lit = true
					break
		if lit:
			r.oil_slicks_ignited[oid] = 7.0
			r.sandbox_physics.ignite_at(r, spos, srad + 24.0)
			r.spawn_sparks(spos, Color(1.0, 0.54, 0.16), 20)

	# Check if any powder-keg blast hits the weakened Ghent Vault west wall!
	if not r.vault_wall_breached:
		var breach_ctr: Vector2 = MapData.GHENT_VAULT_BREACH_WALL_RECT.get_center()
		for bf: Dictionary in r.sandbox_physics.blast_fx:
			if Vector2(bf["pos"]).distance_to(breach_ctr) <= float(bf.get("radius", 115.0)) + 48.0:
				breach_ghent_vault_wall(r)
				break


static func breach_ghent_vault_wall(r) -> void:
	if r.vault_wall_breached:
		return
	r.vault_wall_breached = true
	r.vault_breached = true
	GameState.set_meta("ghent_vault_wall_breached", true)
	r.set_body_collision_enabled(r.vault_breach_body, false)
	for i in range(r.static_colliders.size() - 1, -1, -1):
		if r.static_colliders[i] == MapData.GHENT_VAULT_BREACH_WALL_RECT:
			r.static_colliders.remove_at(i)
	SoundManager.play_cage_break()
	SoundManager.play_chime()
	r.spawn_sparks(MapData.GHENT_VAULT_BREACH_WALL_RECT.get_center(), Color(1.0, 0.72, 0.28), 28)
	if r.director != null:
		r.director.trigger_camera_shake(9.0, 0.38)
	if r.ui != null and r.ui.border_banner != null:
		r.ui.border_banner.show_banner("GHENT VAULT BREACHED", "The weakened west masonry collapsed — step through the gap!", 2.4)


# ==============================================================================
# 7. BEGUINAGE CLOISTER & 8. CHALK WANTED BOARD
# ==============================================================================

static func on_interact_beguinage_bench(r) -> void:
	GameState.boy_hp = GameState.boy_max_hp
	GameState.city_heat = maxf(0.0, GameState.city_heat - 25.0)
	GameState.add_district_notoriety("ghent_city", -12.0)
	for ag: Dictionary in r.organic_crime.agents:
		if str(ag["state"]) in ["pursue_player", "flee_to_guard"] and Vector2(ag["pos"]).distance_to(Vector2(4520.0, 2368.0)) <= 700.0:
			ag["state"] = "normal"
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(4520.0, 2368.0), Color(0.62, 0.94, 0.72), 16)
	if r.ui != null:
		r.ui.refresh_hud()
		if r.ui.border_banner != null:
			r.ui.border_banner.show_banner("CLOISTER REST", "Vitality restored & local heat cooled", 1.9)


static func claim_beguinage_culvert_stash(r) -> void:
	if r.beguinage_stash_claimed:
		return
	r.beguinage_stash_claimed = true
	GameState.set_meta("ghent_int_beg_stash", true)
	GameState.smoke_pellets += 2
	GameState.raw_rations += 2
	GameState.add_item("Alchemical Smoke Flask")
	GameState.add_dragon_bond(6)
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(4834.0, 2838.0), Color(0.56, 0.94, 0.80), 18)
	if r.ui != null:
		r.ui.refresh_hud()


static func on_interact_wanted_board(r) -> void:
	r.wanted_posters_cleared += 1
	GameState.bounty_posters_torn += 1
	GameState.city_heat = maxf(0.0, GameState.city_heat - 15.0)
	GameState.add_district_notoriety("ghent_city", -15.0)
	SoundManager.play_journal()
	r.spawn_sparks(Vector2(3046.0, 2512.0), Color(0.95, 0.90, 0.74), 14)
	if r.ui != null:
		r.ui.refresh_hud()
		var not_val: int = int(roundf(GameState.get_district_notoriety("ghent_city")))
		r.ui.show_parchment_note(
			"Ghent Civic Chalk Board",
			"Sketches torn down! Local word-of-mouth notoriety now %d%%.\n\nPROCLAMATION: Inquisitor Vane's ironbound Tax-Wagon patrols the Grand Boulevard hourly between Brugsepoort, Sint-Michielsbrug, and Three Towers Plaza. Citizens are warned to clear the cobblestones." % not_val,
			"Aldermen of Ghent — Three Towers Square"
		)


# ==============================================================================
# 9. GROOT VLEESHUIS CARVING SHIFT (ButcherMinigamePanel)
# ==============================================================================

static func on_interact_vleeshuis_shift(r) -> void:
	if r.ui == null:
		complete_vleeshuis_shift(r)
		return
	r.ui.open_butcher_minigame(
		func(): complete_vleeshuis_shift(r),
		func(): SoundManager.play_ui_click()
	)


static func complete_vleeshuis_shift(r) -> void:
	GameState.player_coins += 18
	GameState.raw_rations += 3
	GameState.add_dragon_bond(4)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(3324.0, 1924.0), Color(0.98, 0.78, 0.34), 18)
	if r.ui != null:
		r.ui.refresh_hud()
		r.ui.show_dialogue([
			{"speaker": "Guildmaster Roel", "portrait": "portrait_baker.png", "text": "Cleanest cuts in Groot Vleeshuis! Take eighteen Groschen and three prime mutton quarters for the road."}
		])


# ==============================================================================
# 10. CANONICAL STORY TIE-IN: KESTREL COURIER PERCH & THE GHENT VAULT
# ==============================================================================

static func on_interact_kestrel_perch(r) -> void:
	SoundManager.play_hatch_chirp()
	r.spawn_sparks(MapData.KESTREL_PERCH_POS, Color(0.98, 0.86, 0.42), 16)
	if r.ui == null:
		return
	r.ui.show_dialogue(BurnoutDialogueDataScript.get_ghent_kestrel_dispatch_lines())


static func unlock_vault_via_culvert(r) -> void:
	if r.vault_gate_open:
		return
	r.vault_gate_open = true
	GameState.set_meta("ghent_int_vault_gate_open", true)
	r.set_body_collision_enabled(r.vault_gate_body, false)
	SoundManager.play_cage_break()
	SoundManager.play_door()
	SoundManager.play_chime()
	r.spawn_sparks(MapData.GHENT_VAULT_CULVERT_POS, Color(0.98, 0.84, 0.36), 16)
	r.spawn_sparks(Vector2(4960.0, 3232.0), Color(0.68, 0.96, 0.72), 18)
	if r.ui != null and r.ui.border_banner != null:
		r.ui.border_banner.show_banner("GHENT VAULT UNLATCHED", "Your hatchling threw the north gate bolt!", 2.2)


static func on_interact_vault_ledger(r) -> void:
	if r.vault_ledger_claimed:
		if r.ui != null:
			r.ui.show_dialogue([
				{"speaker": GameState.player_name, "portrait": GameState.get_boy_portrait(), "text": "We already took Vane's Blood-Ledger and Clara's Ropewalk Tag. Time to keep moving before more Catchpoles arrive."}
			])
		return
	r.vault_ledger_claimed = true
	GameState.set_meta("ghent_int_vault_ledger", true)
	GameState.player_coins += 40
	GameState.add_item("Vane's Ghent Blood-Ledger")
	GameState.add_item("Clara's Ropewalk Tag")
	GameState.add_dragon_bond(15)
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	r.spawn_sparks(Vector2(4960.0, 3538.0), Color(1.0, 0.86, 0.32), 28)
	r.organic_crime.report_crime(r, "theft", Vector2(4960.0, 3538.0), "npc_vault_inq1", 45.0)
	if r.ui != null:
		r.ui.refresh_hud()
		r.ui.show_dialogue(BurnoutDialogueDataScript.get_ghent_vault_discovery_lines())


# ==============================================================================
# 11. 4-PIER CANAL WATER-TAXI (`Ferryman Pieter`)
# ==============================================================================

static func on_interact_ferry_pier(r, origin_pier: Dictionary) -> void:
	var piers: Array[Dictionary] = MapData.get_ferry_piers()
	var origin_id: String = str(origin_pier["id"])
	var options: Array[Dictionary] = []
	for p: Dictionary in piers:
		if str(p["id"]) == origin_id:
			continue
		var dest: Dictionary = p
		options.append({
			"label": "Sail to %s (Free River Passage)" % str(dest["name"]),
			"callback": func(): start_ferry_ride(r, origin_pier, dest),
		})
	open_choice_menu(
		r,
		"Canal Water-Taxi — %s" % str(origin_pier["name"]),
		"Ferryman Pieter steadies his timber skiff against the stone bollard. \"Where along the Leie and Scheldt?\"",
		options
	)


static func start_ferry_ride(r, origin_pier: Dictionary, dest_pier: Dictionary) -> void:
	r.ferry_anim = {
		"active": true,
		"from": Vector2(origin_pier["dock_pos"]),
		"to": Vector2(dest_pier["dock_pos"]),
		"t": 0.0,
		"dest_spawn": Vector2(dest_pier["spawn_pos"]),
		"dest_name": str(dest_pier["name"]),
	}
	if r.player != null:
		r.player.can_move = false
		r.player.collision_mask = 0
		r.player.z_index = 12
	SoundManager.play_splash()
	SoundManager.play_ship_bell()


static func step_ferry_ride(r, delta: float) -> void:
	if not bool(r.ferry_anim.get("active", false)):
		return
	r.ferry_anim["t"] = minf(1.0, float(r.ferry_anim["t"]) + delta / 0.85)
	var t: float = float(r.ferry_anim["t"])
	var ease_t: float = t * t * (3.0 - 2.0 * t)
	var cur: Vector2 = Vector2(r.ferry_anim["from"]).lerp(Vector2(r.ferry_anim["to"]), ease_t)
	if r.player != null:
		r.player.position = cur
	if t >= 1.0:
		r.ferry_anim["active"] = false
		if r.player != null:
			r.player.position = Vector2(r.ferry_anim["dest_spawn"])
			r.player.can_move = true
			r.player.collision_mask = 1
			r.player.z_index = 10
		SoundManager.play_step(true, "wood")
		r.spawn_sparks(r.player.position if r.player != null else cur, Color(0.76, 0.88, 0.96), 10)


# ==============================================================================
# 12. 3 OVERHEAD HOIST ZIPLINES
# ==============================================================================

static func try_start_zipline(r, ref_pos: Vector2) -> bool:
	if bool(r.zipline_state.get("active", false)) or r.player == null:
		return false
	for zl: Dictionary in MapData.get_ziplines():
		var p_from: Vector2 = Vector2(zl["from"])
		var p_to: Vector2 = Vector2(zl["to"])
		if ref_pos.distance_to(p_from) <= 88.0 or r.player.position.distance_to(p_from) <= 78.0:
			_launch_zipline(r, str(zl["id"]), p_from, p_to, float(zl.get("altitude", 84.0)))
			return true
		if ref_pos.distance_to(p_to) <= 88.0 or r.player.position.distance_to(p_to) <= 78.0:
			_launch_zipline(r, str(zl["id"]), p_to, p_from, float(zl.get("altitude", 84.0)))
			return true
	return false


static func _launch_zipline(r, zid: String, start_p: Vector2, end_p: Vector2, alt: float) -> void:
	r.zipline_state = {
		"active": true,
		"id": zid,
		"from": start_p,
		"to": end_p,
		"t": 0.0,
		"altitude": alt,
	}
	if r.player != null:
		r.player.can_move = false
		r.player.collision_mask = 0
		r.player.z_index = 20
		r.player.facing = (end_p - start_p).normalized()
	SoundManager.play_knot_cinch()
	SoundManager.play_rope()
	r.spawn_sparks(start_p, Color(0.98, 0.84, 0.36), 14)


static func step_zipline(r, delta: float) -> void:
	if not bool(r.zipline_state.get("active", false)) or r.player == null:
		return
	var dist: float = Vector2(r.zipline_state["from"]).distance_to(Vector2(r.zipline_state["to"]))
	var dur: float = clampf(dist / 520.0, 0.65, 1.45)
	r.zipline_state["t"] = minf(1.0, float(r.zipline_state["t"]) + delta / dur)
	var t: float = float(r.zipline_state["t"])
	var pos: Vector2 = Vector2(r.zipline_state["from"]).lerp(Vector2(r.zipline_state["to"]), t)
	r.player.position = pos
	if r.player.sprite != null and r.player.has_method("_base_sprite_y"):
		var lift: float = sin(t * PI) * minf(42.0, float(r.zipline_state["altitude"]) * 0.48)
		r.player.sprite.position.y = r.player._base_sprite_y() - lift
	if t >= 1.0:
		r.zipline_state["active"] = false
		r.player.can_move = true
		r.player.collision_mask = 1
		r.player.z_index = 10
		if r.player.sprite != null and r.player.has_method("_base_sprite_y"):
			r.player.sprite.position.y = r.player._base_sprite_y()
		SoundManager.play_step(true, "cobble")
		r.spawn_sparks(pos, Color(0.96, 0.84, 0.42), 14)


# ==============================================================================
# 13. LIVE ROAMING INQUISITOR TAX-WAGON ESCORT (RAGE Fifth-Wheel + Fallback)
# ==============================================================================

static func init_tax_wagon(r) -> void:
	var route: Array[Vector2] = MapData.get_tax_wagon_route()
	var start_p: Vector2 = route[1] if route.size() > 1 else (route[0] if not route.is_empty() else Vector2(1800.0, 1520.0))
	r.tax_wagon = {
		"pos": start_p,
		"dir": Vector2.RIGHT,
		"wp_idx": 2 % maxi(1, route.size()),
		"hp": 6,
		"max_hp": 6,
		"looted": false,
		"disabled": false,
		"stopped_t": 0.0,
		"hurt_flash": 0.0,
		"guards": [
			{"pos": start_p + Vector2(-42.0, -18.0), "dir": Vector2.RIGHT},
			{"pos": start_p + Vector2(-42.0, 20.0), "dir": Vector2.RIGHT},
		],
	}


static func step_tax_wagon(r, delta: float) -> void:
	if r.tax_wagon.is_empty():
		return
	r.tax_wagon["hurt_flash"] = maxf(0.0, float(r.tax_wagon.get("hurt_flash", 0.0)) - delta)

	# Prefer native C++20 RAGE Fifth-Wheel Wagon steering when active
	if r.rage_bridge != null and r.rage_bridge.is_native_active() and r.tax_wagon_veh_id >= 0:
		if _step_rage_tax_wagon(r, delta):
			return

	# Lightweight 2D/fallback waypoint patrol when RAGE native core is unavailable
	if bool(r.tax_wagon.get("looted", false)) or bool(r.tax_wagon.get("disabled", false)):
		return
	var wpos: Vector2 = Vector2(r.tax_wagon["pos"])
	for bf: Dictionary in r.sandbox_physics.blast_fx:
		if Vector2(bf["pos"]).distance_to(wpos) <= float(bf.get("radius", 115.0)) + 26.0 and float(r.tax_wagon["hurt_flash"]) <= 0.0:
			damage_tax_wagon(r, 3, Vector2(bf["pos"]))
			if bool(r.tax_wagon.get("disabled", false)):
				return

	if float(r.tax_wagon.get("stopped_t", 0.0)) > 0.0:
		r.tax_wagon["stopped_t"] = maxf(0.0, float(r.tax_wagon["stopped_t"]) - delta)
		return

	var route: Array[Vector2] = MapData.get_tax_wagon_route()
	if route.is_empty():
		return
	var wi: int = int(r.tax_wagon["wp_idx"]) % route.size()
	var goal: Vector2 = route[wi]
	var diff: Vector2 = goal - wpos
	if diff.length() <= 14.0:
		r.tax_wagon["pos"] = goal
		r.tax_wagon["wp_idx"] = (wi + 1) % route.size()
	else:
		var nd: Vector2 = diff.normalized()
		r.tax_wagon["dir"] = nd
		r.tax_wagon["pos"] = wpos + nd * 58.0 * delta

	_sync_wagon_escort_guards(r)


static func _step_rage_tax_wagon(r, delta: float) -> bool:
	var core: RefCounted = r.rage_bridge.ensure_core()
	if core == null:
		return false
	var vsnap: PackedFloat32Array = r.rage_bridge.get_vehicles_snapshot()
	var stride: int = 20
	var count: int = vsnap.size() / stride
	var found: bool = false
	var wpos: Vector2 = Vector2.ZERO
	var whdg: float = 0.0
	var bounce: float = 0.0
	var pmask: int = 15
	var driver: int = -1
	for vi in range(count):
		var vb: int = vi * stride
		if int(vsnap[vb]) == r.tax_wagon_veh_id:
			wpos = Vector2(vsnap[vb + 2], vsnap[vb + 3])
			whdg = vsnap[vb + 4]
			bounce = vsnap[vb + 14]
			pmask = int(vsnap[vb + 15])
			driver = int(vsnap[vb + 16])
			found = true
			break
	if not found:
		return false

	r.tax_wagon["pos"] = wpos
	r.tax_wagon["dir"] = Vector2.from_angle(whdg)
	_sync_wagon_escort_guards(r)

	# Check if sandbox powder-keg blast struck the RAGE Tax-Wagon
	if not bool(r.tax_wagon.get("disabled", false)):
		for bf: Dictionary in r.sandbox_physics.blast_fx:
			if Vector2(bf["pos"]).distance_to(wpos) <= float(bf.get("radius", 115.0)) + 30.0 and float(r.tax_wagon["hurt_flash"]) <= 0.0:
				damage_tax_wagon(r, 3, Vector2(bf["pos"]))

	var hijacked: bool = (r.tax_wagon_veh_id == r.rage_bridge.driving_vehicle_id) or (driver != -1)
	var wheel_broken: bool = (pmask & 15) != 15
	var hp_broken: bool = int(r.tax_wagon.get("hp", 6)) <= 0

	if hijacked:
		if not r.tax_strongbox_active and not r.tax_strongbox_claimed:
			drop_tax_wagon_strongbox(r, wpos, "Tax-Wagon hijacked! Strongbox jarred loose onto the cobbles!")
		return true

	if wheel_broken or hp_broken or bool(r.tax_wagon.get("disabled", false)):
		r.tax_wagon["disabled"] = true
		core.call("set_vehicle_controls", r.tax_wagon_veh_id, -1, 0.0, 0.0, true)
		if not r.tax_strongbox_active and not r.tax_strongbox_claimed:
			var reason: String = "A wagon wheel snapped! The Inquisitor Tax Strongbox tumbled free!" if wheel_broken else "Tax-Wagon disabled! Grab the Inquisitor Tax Strongbox!"
			drop_tax_wagon_strongbox(r, wpos, reason)
		return true

	if bounce > 0.25:
		core.call("set_vehicle_controls", r.tax_wagon_veh_id, -1, 0.0, 0.0, true)
		return true

	if float(r.tax_wagon.get("stopped_t", 0.0)) > 0.0:
		r.tax_wagon["stopped_t"] = maxf(0.0, float(r.tax_wagon["stopped_t"]) - delta)
		core.call("set_vehicle_controls", r.tax_wagon_veh_id, -1, 0.0, 0.0, true)
		return true

	var route: Array[Vector2] = MapData.get_tax_wagon_route()
	if route.is_empty():
		return true
	var wi: int = int(r.tax_wagon.get("wp_idx", 1)) % route.size()
	var prev_wi: int = posmod(wi - 1, route.size())
	var goal: Vector2 = route[wi]
	var prev_pt: Vector2 = route[prev_wi]

	# Stop cleanly if knocked far off its boulevard corridor
	var seg_closest: Vector2 = Geometry2D.get_closest_point_to_segment(wpos, prev_pt, goal)
	if wpos.distance_to(seg_closest) > 220.0:
		r.tax_wagon["disabled"] = true
		core.call("set_vehicle_controls", r.tax_wagon_veh_id, -1, 0.0, 0.0, true)
		if not r.tax_strongbox_active and not r.tax_strongbox_claimed:
			drop_tax_wagon_strongbox(r, wpos, "Tax-Wagon knocked off course! Its strongbox spilled onto the street!")
		return true

	if wpos.distance_to(goal) <= 72.0:
		wi = (wi + 1) % route.size()
		r.tax_wagon["wp_idx"] = wi
		goal = route[wi]

	var target_hdg: float = (goal - wpos).angle()
	var hdg_err: float = wrapf(target_hdg - whdg, -PI, PI)
	var steer: float = clampf(hdg_err * 1.45, -0.75, 0.75)
	var throttle: float = 0.28 if absf(hdg_err) > 0.75 else 0.40
	core.call("set_vehicle_controls", r.tax_wagon_veh_id, -1, throttle, steer, false)
	return true


static func _sync_wagon_escort_guards(r) -> void:
	var cur: Vector2 = Vector2(r.tax_wagon["pos"])
	var fdir: Vector2 = Vector2(r.tax_wagon["dir"]).normalized()
	if fdir.length_squared() < 0.01:
		fdir = Vector2.RIGHT
	var perp: Vector2 = Vector2(-fdir.y, fdir.x)
	var guards: Array = r.tax_wagon.get("guards", [])
	if guards.size() >= 2:
		guards[0]["pos"] = cur - fdir * 48.0 + perp * 22.0
		guards[0]["dir"] = fdir
		guards[1]["pos"] = cur - fdir * 48.0 - perp * 22.0
		guards[1]["dir"] = fdir


static func damage_tax_wagon(r, amt: int, hit_pos: Vector2 = Vector2.ZERO) -> void:
	if r.tax_wagon.is_empty() or bool(r.tax_wagon.get("looted", false)):
		return
	var spark_pos: Vector2 = hit_pos if hit_pos != Vector2.ZERO else Vector2(r.tax_wagon.get("pos", Vector2.ZERO))
	r.tax_wagon["hp"] = maxi(0, int(r.tax_wagon["hp"]) - amt)
	r.tax_wagon["hurt_flash"] = 0.30
	r.tax_wagon["stopped_t"] = maxf(float(r.tax_wagon.get("stopped_t", 0.0)), 3.2)
	SoundManager.play_cage_break()
	r.spawn_sparks(spark_pos, Color(1.0, 0.78, 0.30), 16)
	r.organic_crime.report_crime(r, "assault", Vector2(r.tax_wagon["pos"]), "", 40.0)
	if int(r.tax_wagon["hp"]) <= 0 and not r.tax_strongbox_active and not r.tax_strongbox_claimed:
		r.tax_wagon["disabled"] = true
		drop_tax_wagon_strongbox(r, Vector2(r.tax_wagon["pos"]), "The ironbound Tax Strongbox tumbled onto the cobblestones!")


static func drop_tax_wagon_strongbox(r, wpos: Vector2, banner_sub: String) -> void:
	if r.tax_strongbox_active or r.tax_strongbox_claimed:
		return
	var drop_p: Vector2 = wpos + Vector2(28.0, 24.0)
	r.tax_strongbox_active = true
	r.tax_strongbox_pos = drop_p
	SoundManager.play_cage_break()
	r.spawn_sparks(drop_p, Color(1.0, 0.86, 0.34), 24)
	if r.director != null:
		r.director.trigger_camera_shake(7.0, 0.30)
	if r.ui != null and r.ui.border_banner != null:
		r.ui.border_banner.show_banner("INQUISITOR STRONGBOX DROPPED", banner_sub, 2.5)


static func claim_tax_strongbox(r) -> void:
	if not r.tax_strongbox_active or r.tax_strongbox_claimed:
		return
	r.tax_strongbox_claimed = true
	r.tax_strongbox_active = false
	if not r.tax_wagon.is_empty():
		r.tax_wagon["looted"] = true
	GameState.player_coins += 35
	GameState.add_item("Tax-Wagon Blood-Manifest")
	GameState.emit_signal("state_updated")
	SoundManager.play_chime()
	r.spawn_sparks(r.tax_strongbox_pos, Color(1.0, 0.88, 0.36), 28)
	r.organic_crime.report_crime(r, "theft", r.tax_strongbox_pos, "", 38.0)
	if r.ui != null:
		r.ui.refresh_hud()
		if r.ui.border_banner != null:
			r.ui.border_banner.show_banner("TAX STRONGBOX LOOTED", "+35 Groschen & Blood-Manifest clue seized!", 2.4)
		r.ui.show_dialogue([
			{"speaker": GameState.gold_dragon_name, "portrait": GameState.get_hatchling_portrait(), "telepathic": true, "text": "Thirty-five shiny Groschen and a waxed Blood-Manifest stamped for Inquisitor Vane's Ghent Vault down by the Scheldt!"}
		])


# ==============================================================================
# 14. GUILD-PIT COMBAT ARENA (Tiered Sparring Waves)
# ==============================================================================

static func on_interact_guild_pit(r) -> void:
	if r.pit_active:
		return
	var next_wave: int = clampi(r.pit_wave + 1, 1, 3)
	var purse: int = 15 if next_wave == 1 else (25 if next_wave == 2 else 40)
	open_choice_menu(
		r,
		"Ghent Guild-Pit Arena — Promoter Gerrit",
		"Gerrit grins, tossing a leather purse. \"Step into the sand ring! Blade, dodge, and rope—survive Bout %d for %d Groschen.\"" % [next_wave, purse],
		[
			{"label": "Enter Bout %d (%d Groschen Purse)" % [next_wave, purse], "callback": func(): start_guild_pit_bout(r, next_wave)},
		]
	)


static func start_guild_pit_bout(r, wave_num: int = 1) -> void:
	r.pit_active = true
	r.pit_wave = clampi(wave_num, 1, 3)
	r.pit_enemies.clear()
	r.pit_bolts.clear()
	var ctr: Vector2 = MapData.GUILD_PIT_CENTER
	if r.player != null:
		r.player.position = ctr + Vector2(140.0, 0.0)
		r.player.facing = Vector2.LEFT
	var specs: Array[Dictionary] = []
	if r.pit_wave == 1:
		specs = [
			_make_pit_enemy("brawler", ctr + Vector2(-120.0, -50.0)),
			_make_pit_enemy("brawler", ctr + Vector2(-120.0, 60.0)),
		]
	elif r.pit_wave == 2:
		specs = [
			_make_pit_enemy("shield", ctr + Vector2(-130.0, -60.0)),
			_make_pit_enemy("shield", ctr + Vector2(-130.0, 65.0)),
			_make_pit_enemy("arbalester", ctr + Vector2(-180.0, 0.0)),
		]
	else:
		specs = [
			_make_pit_enemy("shield", ctr + Vector2(-140.0, -75.0)),
			_make_pit_enemy("shield", ctr + Vector2(-140.0, 75.0)),
			_make_pit_enemy("brawler", ctr + Vector2(-60.0, -90.0)),
			_make_pit_enemy("arbalester", ctr + Vector2(-190.0, 0.0)),
		]
	r.pit_enemies.assign(specs)
	SoundManager.play_alert_horn()
	if r.ui != null and r.ui.border_banner != null:
		r.ui.border_banner.show_banner("GUILD-PIT BOUT %d" % r.pit_wave, "Defeat all challengers in the sand ring!", 2.0)


static func _make_pit_enemy(kind: String, pos: Vector2) -> Dictionary:
	var hp: int = 3 if kind == "shield" else 2
	return {
		"kind": kind,
		"pos": pos,
		"dir": Vector2.RIGHT,
		"hp": hp,
		"max_hp": hp,
		"state": "chase" if kind != "arbalester" else "reload",
		"timer": 0.65,
		"stun": 0.0,
		"hurt_flash": 0.0,
		"vel": Vector2.ZERO,
	}


static func step_guild_pit(r, delta: float) -> void:
	if not r.pit_active:
		return
	var ring: Rect2 = MapData.GUILD_PIT_RING_RECT.grow(-16.0)
	var living: int = 0
	for e: Dictionary in r.pit_enemies:
		if int(e["hp"]) <= 0:
			continue
		living += 1
		e["hurt_flash"] = maxf(0.0, float(e["hurt_flash"]) - delta)
		if float(e["stun"]) > 0.0:
			e["stun"] = maxf(0.0, float(e["stun"]) - delta)
			continue
		var ep: Vector2 = Vector2(e["pos"])
		var to_p: Vector2 = (Vector2(r.player.position) - ep) if r.player != null else Vector2.RIGHT
		var dist: float = to_p.length()
		var nd: Vector2 = to_p.normalized() if dist > 1.0 else Vector2.RIGHT
		var kind: String = str(e["kind"])
		if kind == "arbalester":
			e["dir"] = nd
			if dist > 220.0:
				ep += nd * 78.0 * delta
			elif dist < 110.0:
				ep -= nd * 70.0 * delta
			e["pos"] = Vector2(clampf(ep.x, ring.position.x, ring.end.x), clampf(ep.y, ring.position.y, ring.end.y))
			e["timer"] = float(e["timer"]) - delta
			if float(e["timer"]) <= 0.0:
				r.pit_bolts.append({"pos": Vector2(e["pos"]) + nd * 16.0, "dir": nd, "life": 1.4})
				SoundManager.play_bolt()
				e["timer"] = 1.65
		else:
			e["dir"] = nd
			if dist > 36.0:
				ep += nd * (96.0 if kind == "brawler" else 84.0) * delta
				e["pos"] = Vector2(clampf(ep.x, ring.position.x, ring.end.x), clampf(ep.y, ring.position.y, ring.end.y))
			else:
				e["timer"] = float(e["timer"]) - delta
				if float(e["timer"]) <= 0.0:
					e["timer"] = 1.05
					if r.player != null and not r.player.is_invulnerable():
						r.damage_player_in_pit(1)

	# Step bolts
	for i in range(r.pit_bolts.size() - 1, -1, -1):
		var bt: Dictionary = r.pit_bolts[i]
		bt["life"] = float(bt["life"]) - delta
		bt["pos"] = Vector2(bt["pos"]) + Vector2(bt["dir"]) * 340.0 * delta
		if float(bt["life"]) <= 0.0 or not MapData.GUILD_PIT_RING_RECT.grow(24.0).has_point(Vector2(bt["pos"])):
			r.pit_bolts.remove_at(i)
			continue
		if r.player != null and Vector2(bt["pos"]).distance_to(r.player.position) <= 18.0 and not r.player.is_invulnerable():
			r.pit_bolts.remove_at(i)
			r.damage_player_in_pit(1)

	if living == 0:
		r.pit_active = false
		r.pit_enemies.clear()
		r.pit_bolts.clear()
		var purse: int = 15 if r.pit_wave == 1 else (25 if r.pit_wave == 2 else 40)
		GameState.player_coins += purse
		GameState.boy_hp = GameState.boy_max_hp
		GameState.emit_signal("state_updated")
		SoundManager.play_chime()
		r.spawn_sparks(MapData.GUILD_PIT_CENTER, Color(1.0, 0.86, 0.32), 26)
		if r.pit_wave >= 3:
			r.pit_wave = 0
		if r.ui != null:
			r.ui.refresh_hud()
			if r.ui.border_banner != null:
				r.ui.border_banner.show_banner("GUILD-PIT VICTORY", "Claimed %d Groschen arena purse!" % purse, 2.3)


static func on_pit_knife_slash(r, tip_pos: Vector2) -> bool:
	if not r.pit_active or r.pit_enemies.is_empty():
		return false
	var hit: bool = false
	for e: Dictionary in r.pit_enemies:
		if int(e["hp"]) <= 0:
			continue
		var ep: Vector2 = Vector2(e["pos"])
		if ep.distance_to(tip_pos) <= 46.0:
			e["hp"] = maxi(0, int(e["hp"]) - 1)
			e["hurt_flash"] = 0.22
			e["stun"] = maxf(float(e["stun"]), 0.35)
			SoundManager.play_hit()
			r.spawn_sparks(ep, Color(0.98, 0.42, 0.28), 10)
			hit = true
	return hit


static func on_pit_rope_cast(r, tip_pos: Vector2, knot_id: String) -> bool:
	if not r.pit_active or r.pit_enemies.is_empty():
		return false
	var res: Dictionary = PlayerCombatHelperScript.resolve_knot_targets(knot_id, r.player.position, tip_pos, r.pit_enemies)
	if not bool(res.get("hit", false)):
		return false
	for b: Dictionary in res.get("bound", []):
		b["stun"] = 4.0
		b["hurt_flash"] = 0.16
		r.spawn_sparks(Vector2(b["pos"]), Color(0.96, 0.78, 0.30), 12)
	for y: Dictionary in res.get("yanked", []):
		y["stun"] = 2.8
		y["hurt_flash"] = 0.20
		r.spawn_sparks(Vector2(y["pos"]), Color(0.98, 0.46, 0.30), 12)
	for sn: Dictionary in res.get("snared", []):
		sn["stun"] = 2.6
		sn["hurt_flash"] = 0.16
		r.spawn_sparks(Vector2(sn["pos"]), Color(0.45, 0.90, 0.72), 10)
	SoundManager.play_knot_cinch()
	return true
