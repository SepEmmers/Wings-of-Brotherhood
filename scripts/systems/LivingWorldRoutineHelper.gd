class_name LivingWorldRoutineHelper
extends RefCounted

## Universal Phase 5 scheduled NPC routine, gossip, rain-shelter, lantern-carrying,
## and dragon-flyover reaction controller synced 2-way with OrganicCrimeHelper.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")

const DEFAULT_BARKS: Dictionary = {
	"dawn": [
		"Fresh bread before the toll-bells ring.",
		"Dew's still heavy on the cobbles.",
		"Another morning on the Meuse road.",
	],
	"day": [
		"Good price on wool this week, they say.",
		"Carts from Namur are running late again.",
		"Mind the puddles by the bridge stones.",
	],
	"dusk": [
		"Time for a warm hearth and dark ale.",
		"Sun's dropping fast behind the ridge.",
		"Shutters up before the night mist rolls in.",
	],
	"night": [
		"Keep your lantern trimmed—roads turn slick.",
		"Quiet watch tonight, thank the saints.",
		"Best be indoors before midnight strikes.",
	],
	"rain": [
		"By the saints, this downpour soaked my cloak!",
		"Under the eaves, quick now!",
		"Rain like this turns the lane to mud.",
	],
	"storm": [
		"Did you see that flash over the belfry?!",
		"Inside, inside—this squall's tearing shutters loose!",
		"Heaven keep the barges on the canal tonight!",
	],
	"dragon": [
		"Merciful heaven—look at the wings on that beast!",
		"A black-and-gold dragon, right overhead!",
		"Clear the lane! That shadow's huge!",
	],
	"helped": [
		"That's the lad who lent a hand earlier—bless him.",
		"Good heart on that boy, rare enough these days.",
		"Word travels fast when someone does a fair turn.",
	],
	"notoriety": [
		"Keep your purse tight—watchmen are restless today.",
		"Trouble's been following that boy down the quay.",
		"Best not catch the bailiff's eye this afternoon.",
	],
	"follow_warn": [
		"Quit tailing me, boy—find your own lane!",
		"Are you following me? Back off now!",
		"Step back, lad—you're crowding my heels!",
	],
	"rain_onset": [
		"Skies just broke—under the eaves, quick!",
		"Blast this Flemish squall! Run for cover!",
		"Rain's coming down hard—shelter now!",
	],
}

const GOSSIP_EXCHANGES: Dictionary = {
	"clear": [
		["Heard wool from Ghent doubled at the market hall.", "Aye, and the weavers still grumble at the toll."],
		["Barges from Port of Bruges made good tide today.", "About time—the coopers were down to wet oak."],
		["Quiet cobbles make for an honest day's haul.", "Touch wood, friend—the week's still young."],
	],
	"rain": [
		["My boots are soaked clear through the sole.", "Same here—Flanders mud swallows everything."],
		["This rain'll swell the canal before dusk.", "Let the bargees worry; I'm staying under eaves."],
	],
	"helped": [
		["Did you hear that lad helped out on the lane earlier?", "Aye—rare to see young folk lend a hand anymore."],
		["Good turn that boy did—folk are talking warmly.", "Makes a welcome change from brawls and taxes."],
	],
	"dragon": [
		["Swear on the saints, I saw black scales trimmed in gold!", "Hush—speak loud and the Inquisitors'll hear you."],
		["Wings broad as a barge sail, gliding right past the belfry!", "Keep your eyes down and your lantern lit, friend."],
	],
	"notoriety": [
		["Watchmen doubled patrols after that commotion.", "No wonder—some troublemaker's got the whole ward on edge."],
		["Heard the bailiff's furious about the mess in the square.", "Best keep clear till tempers cool."],
	],
	"tavern": [
		["First pint's earned after hauling oak all afternoon.", "Pour two—my shoulders ache from the cobbles."],
		["Warm hearth beats the night mist every time.", "Amen to that—leave the lanes to the watch."],
	],
}

var citizens: Array[Dictionary] = []
var _chatter_cd: float = 4.0
var _gossip_pair_cd: float = 5.5
var _dragon_react_cd: float = 0.0
var _rain_onset_barked: bool = false


func setup(region, specs: Array[Dictionary]) -> void:
	citizens.clear()
	_chatter_cd = 4.0
	_gossip_pair_cd = 5.5
	_dragon_react_cd = 0.0
	_rain_onset_barked = false

	for i in range(specs.size()):
		var raw: Dictionary = specs[i]
		var cid: String = str(raw.get("id", "living_npc_%d" % i))
		var cname: String = str(raw.get("name", "Townsfolk"))
		var role: String = str(raw.get("role", "townsfolk"))
		var tex: String = str(raw.get("tex", "npc_city_burgher"))
		var default_fac: String = "watch" if role == "guard" else "civilian"
		var faction: String = str(raw.get("faction", default_fac))
		var default_courage: float = 0.62 if role == "guard" else 0.36
		var courage: float = float(raw.get("courage", default_courage))

		var home_pos: Vector2 = Vector2(raw.get("home_pos", raw.get("work_pos", Vector2.ZERO)))
		var work_pos: Vector2 = Vector2(raw.get("work_pos", home_pos))
		var tavern_pos: Vector2 = Vector2(raw.get("tavern_pos", work_pos))
		var shelter_pos: Vector2 = Vector2(raw.get("shelter_pos", home_pos))

		var patrol_pts: Array[Vector2] = []
		var raw_pts = raw.get("patrol_pts", [])
		if raw_pts is Array:
			for pt_v in raw_pts:
				if pt_v is Vector2:
					patrol_pts.append(pt_v)

		var spd: float = float(raw.get("spd", 38.0))
		var barks: Dictionary = {}
		var raw_barks = raw.get("barks", {})
		if raw_barks is Dictionary:
			barks = raw_barks.duplicate(true)

		var start_pos: Vector2 = Vector2(raw.get("pos", patrol_pts[0] if (role == "guard" and not patrol_pts.is_empty()) else work_pos))
		var c: Dictionary = {
			"id": cid,
			"name": cname,
			"role": role,
			"tex": tex,
			"faction": faction,
			"courage": courage,
			"home_pos": home_pos,
			"work_pos": work_pos,
			"tavern_pos": tavern_pos,
			"shelter_pos": shelter_pos,
			"patrol_pts": patrol_pts,
			"spd": spd,
			"barks": barks,
			"hp": int(raw.get("hp", 3)),
			"pos": start_pos,
			"dir": Vector2.DOWN,
			"moving": false,
			"phase": randf() * TAU,
			"wp_idx": 0,
			"activity": "patrol" if role == "guard" else "work",
			"pause_t": randf_range(0.6, 2.6),
			"bark": "",
			"bark_t": 0.0,
			"hop_t": 0.0,
			"carrying_lantern": false,
			"slot_tag": "day",
			"micro_behavior": "patrol_watch" if role == "guard" else "work_craft",
			"pending_reply": "",
			"pending_reply_t": 0.0,
			"pending_reply_pos": Vector2.INF,
			"follow_warn_cd": 0.0,
		}
		citizens.append(c)

	register_with_crime(region)


func register_with_crime(region) -> void:
	if region == null:
		return
	var oc = region.get("organic_crime")
	if oc == null:
		return
	for c: Dictionary in citizens:
		var cid: String = str(c["id"])
		var existing: Dictionary = oc.find_agent(cid)
		if existing.is_empty():
			var role: String = str(c.get("role", "townsfolk"))
			oc.register_agent({
				"id": cid,
				"name": str(c["name"]),
				"faction": str(c["faction"]),
				"courage": float(c["courage"]),
				"greed": 0.20 if role == "guard" else 0.45,
				"pos": Vector2(c["pos"]),
				"dir": Vector2(c["dir"]),
				"hp": int(c.get("hp", 3)),
				"ref_dict": c,
			})


func step(region, delta: float, clock) -> void:
	if region == null or citizens.is_empty():
		return
	var dt: float = maxf(0.0, delta)
	_chatter_cd = maxf(0.0, _chatter_cd - dt)
	_gossip_pair_cd = maxf(0.0, _gossip_pair_cd - dt)
	_dragon_react_cd = maxf(0.0, _dragon_react_cd - dt)

	var slot: String = clock.get_schedule_slot() if clock != null else "day"
	var micro_phase: String = clock.get_micro_phase() if (clock != null and clock.has_method("get_micro_phase")) else "midday_peak"
	var raining: bool = clock != null and bool(clock.is_raining())
	var is_storm: bool = clock != null and int(clock.get("weather_kind")) >= 3
	var is_night_time: bool = clock != null and float(clock.get_lantern_gain()) >= 0.45
	var weather_age: float = float(clock.get("weather_transition_age")) if (clock != null and clock.get("weather_transition_age") != null) else 99.0
	if not raining:
		_rain_onset_barked = false

	var oc = region.get("organic_crime")
	var rb = region.get("rage_bridge")
	var cols: Array[Rect2] = _read_region_colliders(region)
	var bounds: Vector2 = _read_region_bounds(region)
	var ow_mounted: bool = bool(region.get("open_world_mounted"))
	var pnode = region.get("player")
	var player_pos: Vector2 = Vector2.INF
	if pnode != null:
		var raw_p := Vector2(pnode.position)
		player_pos = region.to_local_2d(raw_p) if (ow_mounted and region.has_method("to_local_2d")) else raw_p

	var dir_node = region.get("director")
	var cur_rid: String = str(dir_node.get("current_region_id")) if dir_node != null else ""
	var district_notoriety: float = float(GameState.get_district_notoriety(cur_rid)) if not cur_rid.is_empty() else 0.0

	var dragon_pos: Vector2 = Vector2.INF
	var dragon_flyover: bool = false
	var comp = dir_node.get("companion") if dir_node != null else null
	if comp != null and comp.has_method("is_companion_enabled") and bool(comp.is_companion_enabled()):
		if GameState.active_companion_stage >= 3 and GameState.companion_posture != "sling":
			var fh = comp.get("flight_helper")
			var is_mounted: bool = fh != null and bool(fh.get("mounted"))
			var alt_px: float = float(fh.get("altitude_px")) if (fh != null and fh.get("altitude_px") != null) else 0.0
			if is_mounted or alt_px > 6.0:
				dragon_flyover = true
				var raw_d := Vector2(comp.global_position)
				dragon_pos = region.to_local_2d(raw_d) if (ow_mounted and region.has_method("to_local_2d")) else raw_d

	for i in range(citizens.size()):
		var c: Dictionary = citizens[i]
		c["bark_t"] = maxf(0.0, float(c.get("bark_t", 0.0)) - dt)
		c["hop_t"] = maxf(0.0, float(c.get("hop_t", 0.0)) - dt)
		c["follow_warn_cd"] = maxf(0.0, float(c.get("follow_warn_cd", 0.0)) - dt)
		if float(c["bark_t"]) <= 0.0:
			c["bark"] = ""
		c["slot_tag"] = slot

		# Deliver queued 2-NPC call-and-response gossip reply
		var rep_t: float = float(c.get("pending_reply_t", 0.0))
		if rep_t > 0.0:
			rep_t = maxf(0.0, rep_t - dt)
			c["pending_reply_t"] = rep_t
			if rep_t <= 0.0 and not str(c.get("pending_reply", "")).is_empty():
				c["bark"] = str(c["pending_reply"])
				c["bark_t"] = 2.8
				c["hop_t"] = 0.22
				c["pending_reply"] = ""
				var rpos: Vector2 = Vector2(c.get("pending_reply_pos", Vector2.INF))
				if rpos.is_finite() and Vector2(c["pos"]).distance_to(rpos) > 3.0:
					c["dir"] = (rpos - Vector2(c["pos"])).normalized()
				c["micro_behavior"] = "gossip_talk"

		var cid: String = str(c["id"])
		var ag: Dictionary = oc.find_agent(cid) if oc != null else {}
		if not ag.is_empty():
			var ag_state: String = str(ag.get("state", "normal"))
			if ag_state != "normal" or float(ag.get("stun_t", 0.0)) > 0.0 or int(ag.get("hp", 1)) <= 0 or bool(ag.get("in_water", false)):
				c["carrying_lantern"] = false
				c["moving"] = false
				continue

		var cpos: Vector2 = Vector2(c["pos"])
		var role: String = str(c.get("role", "townsfolk"))
		var base_spd: float = float(c.get("spd", 38.0))
		var pts_v = c.get("patrol_pts", [])
		var pts: Array = pts_v if pts_v is Array else []

		var target_pos: Vector2 = Vector2(c["work_pos"])
		var move_spd: float = base_spd
		var activity: String = "work"
		var using_waypoints: bool = false
		var lantern_on: bool = false

		if role == "guard":
			activity = "patrol"
			lantern_on = is_night_time
			move_spd = base_spd * 0.78 if slot in ["dusk", "night"] else base_spd
			if not pts.is_empty():
				using_waypoints = true
				var widx: int = int(c.get("wp_idx", 0)) % pts.size()
				target_pos = Vector2(pts[widx])
			else:
				target_pos = Vector2(c["work_pos"])
		elif raining:
			activity = "shelter"
			target_pos = Vector2(c["shelter_pos"])
			move_spd = base_spd * 1.45
			lantern_on = is_night_time and cpos.distance_to(target_pos) > 14.0
		else:
			match slot:
				"dawn":
					activity = "work"
					target_pos = Vector2(c["work_pos"])
					lantern_on = is_night_time and cpos.distance_to(target_pos) > 14.0
				"day":
					activity = "work"
					if not pts.is_empty():
						using_waypoints = true
						var dwidx: int = int(c.get("wp_idx", 0)) % pts.size()
						target_pos = Vector2(pts[dwidx])
					else:
						target_pos = Vector2(c["work_pos"])
					lantern_on = false
				"dusk":
					activity = "tavern"
					target_pos = Vector2(c["tavern_pos"])
					lantern_on = is_night_time and cpos.distance_to(target_pos) > 14.0
				_:
					activity = "home"
					target_pos = Vector2(c["home_pos"])
					move_spd = base_spd * 0.92
					lantern_on = true

		var dist: float = cpos.distance_to(target_pos)
		var pause_t: float = float(c.get("pause_t", 0.0))

		if dist <= 14.0:
			c["moving"] = false
			pause_t -= dt
			if using_waypoints and not pts.is_empty():
				if pause_t <= 0.0:
					c["wp_idx"] = (int(c.get("wp_idx", 0)) + 1) % pts.size()
					c["pause_t"] = randf_range(2.2, 5.0)
				else:
					c["pause_t"] = pause_t
			else:
				if pause_t <= 0.0:
					c["pause_t"] = randf_range(2.6, 5.6)
					var look_pt: Vector2 = _find_nearby_gossip_target(i, cpos, player_pos)
					if look_pt.is_finite():
						c["dir"] = (look_pt - cpos).normalized()
						if role != "guard" and slot == "day" and not raining:
							activity = "gossip"
					else:
						var ang: float = randf() * TAU
						c["dir"] = Vector2(cos(ang), sin(ang))
				else:
					c["pause_t"] = pause_t
			if role != "guard" and slot == "night" and not raining:
				lantern_on = false
		elif using_waypoints and pause_t > 0.0 and dist <= 22.0:
			c["moving"] = false
			c["pause_t"] = pause_t - dt
			if role != "guard" and slot == "day" and not raining:
				var g_pt: Vector2 = _find_nearby_gossip_target(i, cpos, player_pos)
				if g_pt.is_finite():
					c["dir"] = (g_pt - cpos).normalized()
					activity = "gossip"
		else:
			var to_t: Vector2 = (target_pos - cpos).normalized()
			var move_dir: Vector2 = to_t
			var next_pos: Vector2 = cpos
			if not cols.is_empty() and region.has_method("steer_and_move_actor"):
				if region.has_method("compute_nav_move_dir"):
					move_dir = region.compute_nav_move_dir(cpos, target_pos, cols, 10.0)
					if move_dir.length_squared() < 0.01:
						move_dir = to_t
				next_pos = region.steer_and_move_actor(cpos, move_dir, move_spd, dt, cols, 10.0)
			else:
				var step_len: float = minf(dist, move_spd * dt)
				next_pos = cpos + to_t * step_len
				next_pos.x = clampf(next_pos.x, 24.0, maxf(48.0, bounds.x - 24.0))
				next_pos.y = clampf(next_pos.y, 24.0, maxf(48.0, bounds.y - 24.0))

			var moved_d: float = next_pos.distance_to(cpos)
			if moved_d < 0.05 * move_spd * dt and using_waypoints and not pts.is_empty():
				c["wp_idx"] = (int(c.get("wp_idx", 0)) + 1) % pts.size()
				c["pause_t"] = randf_range(1.4, 2.8)
				c["moving"] = false
			else:
				c["pos"] = next_pos
				c["dir"] = move_dir if move_dir.length_squared() > 0.01 else to_t
				c["moving"] = true
				c["phase"] = float(c.get("phase", 0.0)) + dt * (move_spd * 0.14)

		c["activity"] = activity
		c["carrying_lantern"] = lantern_on
		c["micro_behavior"] = _compute_micro_behavior(role, activity, micro_phase, raining, bool(c.get("moving", false)))

		if not ag.is_empty():
			ag["pos"] = Vector2(c["pos"])
			ag["dir"] = Vector2(c["dir"])

		var live_pos: Vector2 = Vector2(c["pos"])
		var social_info: Dictionary = rb.get_actor_social(cid) if (rb != null and rb.has_method("get_actor_social")) else {}
		var mem_flags: int = int(ag.get("mem_flags", 0)) | int(social_info.get("mem_flags", 0))
		var follow_alert: bool = bool(social_info.get("follow_alert", false))

		# RDR2-style follow-paranoia warning if player closely shadows citizen > 4.5s
		if follow_alert and float(c.get("follow_warn_cd", 0.0)) <= 0.0 and player_pos.is_finite() and live_pos.distance_to(player_pos) <= 110.0:
			var fw_line: String = _pick_bark(c, "follow_warn")
			if not fw_line.is_empty():
				c["bark"] = fw_line
				c["bark_t"] = 2.8
				c["hop_t"] = 0.26
				c["dir"] = (player_pos - live_pos).normalized()
				c["follow_warn_cd"] = 14.0
		# Instant weather-onset shelter scramble exclamation
		elif raining and weather_age < 3.5 and not _rain_onset_barked and role != "guard" and player_pos.is_finite() and live_pos.distance_to(player_pos) <= 260.0:
			var ro_line: String = _pick_bark(c, "rain_onset")
			if not ro_line.is_empty():
				c["bark"] = ro_line
				c["bark_t"] = 2.8
				c["hop_t"] = 0.28
				_rain_onset_barked = true
		elif dragon_flyover and dragon_pos.is_finite() and _dragon_react_cd <= 0.0 and live_pos.distance_to(dragon_pos) <= 260.0:
			var d_line: String = _pick_bark(c, "dragon")
			if not d_line.is_empty():
				c["bark"] = d_line
				c["bark_t"] = 3.0
				c["hop_t"] = 0.36
				if live_pos.distance_to(dragon_pos) > 4.0:
					c["dir"] = (dragon_pos - live_pos).normalized()
				_dragon_react_cd = randf_range(7.5, 12.0)
		elif player_pos.is_finite() and _gossip_pair_cd <= 0.0 and not bool(c.get("moving", false)) and float(c["bark_t"]) <= 0.0 and live_pos.distance_to(player_pos) <= 240.0:
			if _try_start_gossip_exchange(i, live_pos, raining, slot, district_notoriety, mem_flags, rb):
				_gossip_pair_cd = randf_range(9.5, 15.0)
				_chatter_cd = maxf(_chatter_cd, 4.5)
		elif player_pos.is_finite() and _chatter_cd <= 0.0 and float(c["bark_t"]) <= 0.0 and live_pos.distance_to(player_pos) <= 220.0:
			var b_key: String = "storm" if is_storm else ("rain" if raining else slot)
			if (mem_flags & 1) != 0 and randf() < 0.45:
				b_key = "helped"
			elif district_notoriety >= 30.0 and randf() < 0.45:
				b_key = "notoriety"
			var a_line: String = _pick_bark(c, b_key)
			if not a_line.is_empty():
				c["bark"] = a_line
				c["bark_t"] = 2.8
				c["hop_t"] = 0.24
				if not bool(c.get("moving", false)) and live_pos.distance_to(player_pos) <= 120.0:
					c["dir"] = (player_pos - live_pos).normalized()
				_chatter_cd = randf_range(6.0, 10.5)

		if not ag.is_empty() and float(c["bark_t"]) > 0.0 and float(ag.get("bark_t", 0.0)) <= 0.0:
			ag["bark"] = str(c["bark"])
			ag["bark_t"] = float(c["bark_t"])


func sync_hd2d(pool_sprs: Array[Sprite3D], lantern_orbs: Array[MeshInstance3D], host, assets, t_now: float) -> void:
	if host == null or assets == null:
		for spr: Sprite3D in pool_sprs:
			if spr != null:
				spr.visible = false
		for orb: MeshInstance3D in lantern_orbs:
			if orb != null:
				orb.visible = false
		return

	var is_wide: bool = bool(host.get("wide_vista"))
	var max_d: float = 58.0 if is_wide else 36.0
	var max_d_sq: float = max_d * max_d
	var cam_focus: Vector3 = Vector3(host._cam_focus)
	var yaw_cur: float = float(host._cam_yaw_cur)
	var right_xz: Vector3 = Vector3(cos(yaw_cur), 0.0, -sin(yaw_cur))

	for i in range(pool_sprs.size()):
		var spr: Sprite3D = pool_sprs[i]
		var orb: MeshInstance3D = lantern_orbs[i] if i < lantern_orbs.size() else null
		if i >= citizens.size():
			if spr != null:
				spr.visible = false
			if orb != null:
				orb.visible = false
			continue

		var c: Dictionary = citizens[i]
		var cpos: Vector2 = Vector2(c["pos"])
		var gy: float = float(host._ground_y_at(cpos))
		var p3: Vector3 = host._to_3d(cpos, gy)
		if p3.distance_squared_to(cam_focus) > max_d_sq:
			if spr != null:
				spr.visible = false
			if orb != null:
				orb.visible = false
			continue

		var moving: bool = bool(c.get("moving", false))
		var phase: float = float(c.get("phase", 0.0))
		var anim_f: int = (int(t_now * 6.5) % 2) if moving else (int(t_now * 2.1 + phase) % 2)
		var tex_prefix: String = str(c.get("tex", "npc_city_burgher"))
		var cand_name: String = "%s_%d.png" % [tex_prefix, anim_f]
		var fall_name: String = "%s_0.png" % tex_prefix
		var resolved_name: String = cand_name
		var tex_dict = assets.get("tex")
		if tex_dict is Dictionary and not tex_dict.has(resolved_name):
			resolved_name = fall_name if tex_dict.has(fall_name) else "npc_city_burgher_0.png"
		var tex_res: Texture2D = assets.get_tex(resolved_name, "npc_city_burgher_0.png")

		var dir2: Vector2 = Vector2(c.get("dir", Vector2.DOWN))
		var view_face: Vector2 = dir2.rotated(yaw_cur)
		var flip_x: bool = view_face.x < -0.1

		if spr != null:
			var mb: String = str(c.get("micro_behavior", "work_craft"))
			var stride_bob := 0.0
			if moving:
				stride_bob = absf(sin(phase * 1.45)) * 0.055
			elif mb == "work_craft":
				stride_bob = absf(sin(t_now * 4.4 + phase)) * 0.024
			elif mb == "market_hawk":
				stride_bob = maxf(0.0, sin(t_now * 3.6 + phase)) * 0.032
			elif mb in ["tavern_toast", "gossip_talk"]:
				stride_bob = sin(t_now * 2.8 + phase) * 0.018
			elif mb == "shelter_huddle":
				stride_bob = -0.025 + sin(t_now * 7.5 + phase) * 0.008
			var hop_t := float(c.get("hop_t", 0.0))
			var hop_y := sin(clampf(hop_t / 0.36, 0.0, 1.0) * PI) * 0.16 if hop_t > 0.0 else 0.0
			spr.visible = true
			spr.flip_h = flip_x
			spr.position = p3 + Vector3(0.0, stride_bob + hop_y, 0.0)
			HD2DLib.apply_sprite3d_frame(spr, tex_res, resolved_name)

		if orb != null:
			var lit: bool = bool(c.get("carrying_lantern", false))
			orb.visible = lit
			if lit:
				var side: float = -0.28 if flip_x else 0.28
				var bob_y: float = sin(t_now * 5.2 + phase) * 0.035
				orb.position = p3 + right_xz * side + Vector3(0.0, 0.72 + bob_y, 0.0)


func draw_2d(canvas: Node2D, assets) -> void:
	if canvas == null or assets == null:
		return
	var font: Font = assets.get_ui_font()
	var t_now: float = float(assets.time_elapsed)
	var tex_dict = assets.get("tex")

	for c: Dictionary in citizens:
		var cpos: Vector2 = Vector2(c["pos"])
		var moving: bool = bool(c.get("moving", false))
		var phase: float = float(c.get("phase", 0.0))
		var anim_f: int = (int(t_now * 6.5) % 2) if moving else (int(t_now * 2.1 + phase) % 2)
		var tex_prefix: String = str(c.get("tex", "npc_city_burgher"))
		var tname: String = "%s_%d.png" % [tex_prefix, anim_f]
		if tex_dict is Dictionary and not tex_dict.has(tname):
			var fall0: String = "%s_0.png" % tex_prefix
			tname = fall0 if tex_dict.has(fall0) else "npc_city_burgher_0.png"
		var dir2: Vector2 = Vector2(c.get("dir", Vector2.DOWN))
		var flip_h: bool = dir2.x < -0.1
		assets.draw_npc_sprite(canvas, cpos, tname, "", font, Color(0.95, 0.92, 0.84), flip_h)

		if bool(c.get("carrying_lantern", false)):
			var pulse: float = 0.5 + 0.5 * sin(t_now * 6.4 + phase)
			var lpos: Vector2 = cpos + Vector2(-11.0 if flip_h else 11.0, -10.0)
			canvas.draw_circle(lpos, 11.0 + pulse * 2.5, Color(1.0, 0.72, 0.24, 0.22 + pulse * 0.08))
			canvas.draw_circle(lpos, 3.2, Color(1.0, 0.90, 0.52, 0.95))


func _pick_bark(c: Dictionary, category: String) -> String:
	var custom_map = c.get("barks", {})
	if custom_map is Dictionary and custom_map.has(category):
		var arr = custom_map[category]
		if arr is Array and not arr.is_empty():
			return str(arr[randi() % arr.size()])
	if DEFAULT_BARKS.has(category):
		var def_arr: Array = DEFAULT_BARKS[category]
		if not def_arr.is_empty():
			return str(def_arr[randi() % def_arr.size()])
	return ""


func _find_nearby_gossip_target(self_idx: int, cpos: Vector2, player_pos: Vector2) -> Vector2:
	var best_pt: Vector2 = Vector2.INF
	var best_d: float = 92.0
	for j in range(citizens.size()):
		if j == self_idx:
			continue
		var opos: Vector2 = Vector2(citizens[j]["pos"])
		var d: float = cpos.distance_to(opos)
		if d > 8.0 and d < best_d:
			best_d = d
			best_pt = opos
	if player_pos.is_finite():
		var pd: float = cpos.distance_to(player_pos)
		if pd > 8.0 and pd < best_d:
			best_pt = player_pos
	return best_pt


func _compute_micro_behavior(role: String, activity: String, micro_phase: String, raining: bool, moving: bool) -> String:
	if role == "guard":
		return "patrol_watch"
	if raining or activity == "shelter":
		return "shelter_huddle"
	if activity == "tavern":
		return "tavern_toast"
	if activity == "home":
		return "curfew_hurry" if moving else "lantern_commute"
	if activity == "gossip":
		return "gossip_talk"
	if micro_phase in ["morning_market", "midday_peak"]:
		return "market_hawk" if role in ["merchant", "vendor", "baker"] else "work_craft"
	if micro_phase == "dusk_tavern":
		return "lantern_commute" if moving else "tavern_toast"
	return "work_craft"


func _try_start_gossip_exchange(self_idx: int, cpos: Vector2, raining: bool, slot: String, notoriety: float, mem_flags: int, rb) -> bool:
	var partner_idx: int = -1
	var best_d: float = 96.0
	for j in range(citizens.size()):
		if j == self_idx:
			continue
		var other: Dictionary = citizens[j]
		if bool(other.get("moving", false)) or float(other.get("bark_t", 0.0)) > 0.0 or float(other.get("pending_reply_t", 0.0)) > 0.0:
			continue
		var d: float = cpos.distance_to(Vector2(other["pos"]))
		if d > 10.0 and d < best_d:
			best_d = d
			partner_idx = j
	if partner_idx < 0:
		return false

	var topic: String = "clear"
	if (mem_flags & 4) != 0:
		topic = "dragon"
	elif (mem_flags & 1) != 0:
		topic = "helped"
	elif notoriety >= 25.0:
		topic = "notoriety"
	elif raining:
		topic = "rain"
	elif slot == "dusk":
		topic = "tavern"

	var pairs: Array = GOSSIP_EXCHANGES.get(topic, GOSSIP_EXCHANGES["clear"])
	if pairs.is_empty():
		return false
	var chosen: Array = pairs[randi() % pairs.size()]
	var a: Dictionary = citizens[self_idx]
	var b: Dictionary = citizens[partner_idx]
	var bpos: Vector2 = Vector2(b["pos"])
	a["dir"] = (bpos - cpos).normalized()
	b["dir"] = (cpos - bpos).normalized()
	a["bark"] = str(chosen[0])
	a["bark_t"] = 2.8
	a["hop_t"] = 0.22
	a["micro_behavior"] = "gossip_talk"
	b["pending_reply"] = str(chosen[1])
	b["pending_reply_t"] = 2.0
	b["pending_reply_pos"] = cpos
	b["micro_behavior"] = "gossip_listen"
	if rb != null and rb.has_method("propagate_gossip"):
		rb.propagate_gossip(str(a["id"]), 130.0)
	return true


func _read_region_colliders(region) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for key: String in ["static_colliders", "solid_rects"]:
		var arr = region.get(key)
		if arr is Array and not arr.is_empty():
			out.assign(arr)
			return out
	return out


func _read_region_bounds(region) -> Vector2:
	for key: String in ["MAP_SIZE", "WORLD_SIZE", "REGION_SIZE"]:
		var v = region.get(key)
		if v is Vector2:
			return v
	var mw = region.get("MAP_W")
	var mh = region.get("MAP_H")
	if mw != null and mh != null:
		return Vector2(float(mw), float(mh))
	return Vector2(2880.0, 2160.0)
