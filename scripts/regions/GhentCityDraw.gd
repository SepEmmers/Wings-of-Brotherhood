extends RefCounted

## High-craft, 60-FPS 2D rendering layer for The Grand Metropolis of Ghent (`5760 x 4320`).
## Uses RegionBase static ground chunk baking (exact 8x6 720px chunks), batched repeating
## water, strict camera frustum culling, transform-free sprite flips, unified Y-sorting,
## and diegetic visual feedback for all 10 districts and sandbox activities.

const MapData := preload("res://scripts/regions/GhentCityMapData.gd")
const BoatsScript := preload("res://scripts/regions/GhentCityBoats.gd")


static func setup_layers(r) -> void:
	r.setup_static_ground_chunks(
		Rect2(0.0, 0.0, MapData.WORLD_W, MapData.WORLD_H),
		func(canvas: Node2D): _draw_static_ground(r, canvas),
		720,
		-3,
		false
	)
	r.setup_water_layer(MapData.get_water_rects(), 32.0, -2)
	r.ensure_foreground_layer(func(fg: Node2D): _draw_foreground(r, fg), 18)


static func _draw_static_ground(r, canvas: Node2D) -> void:
	var assets = r.assets
	var world_rect := Rect2(0.0, 0.0, MapData.WORLD_W, MapData.WORLD_H)
	var interior := Rect2(96.0, 96.0, MapData.WORLD_W - 192.0, MapData.WORLD_H - 192.0)

	# 1. Outer Flemish meadow beyond the fortified city walls
	assets.draw_grass_zone(canvas, world_rect, false, 23, [interior.grow(16.0)])

	var cob_a: Texture2D = assets.get_tex("tile_louvain_cobble.png", "tile_cobble.png")
	var cob_b: Texture2D = assets.get_tex("tile_louvain_cobble_2.png", "tile_cobble_2.png")
	var dark_cob: Texture2D = assets.get_tex("tile_cobble.png")
	var slate_a: Texture2D = assets.get_tex("tile_catacomb_stone.png", "tile_frost_slate.png")
	var slate_b: Texture2D = assets.get_tex("tile_catacomb_stone_2.png", "tile_cobble_2.png")
	var brick_tex: Texture2D = assets.get_tex("tile_red_brick_path.png", "tile_louvain_cobble_2.png")
	var sand_a: Texture2D = assets.get_tex("tile_sandstone_flag.png", "tile_louvain_cobble.png")
	var sand_b: Texture2D = assets.get_tex("tile_sandstone_flag_2.png", "tile_sandstone_flag.png")
	var cath_a: Texture2D = assets.get_tex("tile_cathedral_flag.png", "tile_sandstone_flag.png")
	var cath_b: Texture2D = assets.get_tex("tile_cathedral_flag_2.png", "tile_sandstone_flag_2.png")
	var wharf_tex: Texture2D = assets.get_tex("tile_wharf.png")
	var dirt_tex: Texture2D = assets.get_tex("tile_dirt_path.png", "tile_forest_dirt.png")

	# 2. Base interior city cobbles
	canvas.draw_rect(interior.grow(6.0), Color(0.18, 0.17, 0.19))
	assets.draw_varied_tiled_rect(canvas, interior, cob_a, cob_b, 32.0, 7, dark_cob)

	# 3. Distinct district ground identities (no copy-pasted grey grid!)
	for d: Dictionary in MapData.get_districts():
		var did := String(d["id"])
		var dr: Rect2 = d["rect"]
		if did == "gatehouses":
			continue
		match String(d.get("ground_style", "cobble")):
			"fortress_stone":
				assets.draw_varied_tiled_rect(canvas, dr, slate_a, slate_b, 32.0, 11, dark_cob)
				canvas.draw_rect(dr, Color(0.12, 0.14, 0.18, 0.14))
			"alley_cobble":
				assets.draw_varied_tiled_rect(canvas, dr, brick_tex, cob_b, 32.0, 13, cob_a)
				canvas.draw_rect(dr, Color(0.24, 0.14, 0.08, 0.10))
			"market_flagstone":
				assets.draw_varied_tiled_rect(canvas, dr, sand_a, sand_b, 32.0, 17, cob_a)
				canvas.draw_rect(dr, Color(0.58, 0.48, 0.30, 0.08))
			"quay_cobble":
				assets.draw_varied_tiled_rect(canvas, dr, cob_a, dark_cob, 32.0, 19, slate_b)
			"civic_sandstone":
				assets.draw_varied_tiled_rect(canvas, dr, cath_a, cath_b, 32.0, 23, sand_a)
				canvas.draw_rect(dr, Color(0.82, 0.74, 0.56, 0.08))
			"soot_brick":
				assets.draw_varied_tiled_rect(canvas, dr, brick_tex, dark_cob, 32.0, 29, slate_a)
				canvas.draw_rect(dr, Color(0.12, 0.08, 0.07, 0.22))
			"cloister_grass":
				assets.draw_varied_tiled_rect(canvas, dr, cob_b, sand_a, 32.0, 31)
			"arena_sand":
				assets.draw_varied_tiled_rect(canvas, dr, cob_b, dirt_tex, 32.0, 37)
				canvas.draw_rect(dr, Color(0.42, 0.32, 0.18, 0.12))
			"dock_timber":
				assets.draw_varied_tiled_rect(canvas, dr, dark_cob, slate_b, 32.0, 41)
				canvas.draw_rect(dr, Color(0.08, 0.10, 0.14, 0.14))

	# 4. Enclosed garden lawns & pasture meadows (Beguinage, Livestock Pasture, St. Bavo Garth, etc.)
	var lawns: Array[Rect2] = MapData.get_garden_lawns()
	for idx in range(lawns.size()):
		var lawn: Rect2 = lawns[idx]
		canvas.draw_rect(lawn.grow(4.0), Color(0.24, 0.22, 0.19))
		assets.draw_grass_zone(canvas, lawn, true, 31 + idx * 11, [])

	# Beguinage Cloister gravel cross-paths & herb garden borders
	var beg_f: Vector2 = MapData.FOUNTAIN_BEGUINAGE_POS
	for gpath: Rect2 in [
		Rect2(beg_f.x - 36.0, 1800.0, 72.0, 1080.0),
		Rect2(3960.0, beg_f.y - 36.0, 1520.0, 72.0),
	]:
		if dirt_tex != null:
			assets.draw_varied_tiled_rect(canvas, gpath, sand_a, dirt_tex, 32.0, 43)
		canvas.draw_rect(gpath, Color(0.48, 0.44, 0.36, 0.50), false, 1.5)

	# 5. Primary Avenues, Boulevards & District Lanes
	for rd: Rect2 in MapData.get_roads():
		canvas.draw_rect(rd.grow(3.0), Color(0.18, 0.16, 0.15, 0.85))
		assets.draw_varied_tiled_rect(canvas, rd, cob_a, cob_b, 32.0, 9)
		canvas.draw_rect(rd, Color(0.60, 0.52, 0.38, 0.38), false, 1.5)

	# 6. Korenlei & Graslei Timber Wharf Aprons + Limestone Curb Seams
	if wharf_tex != null:
		var koren_apron := Rect2(2574.0, 1380.0, 44.0, 1240.0)
		var gras_apron := Rect2(2782.0, 1416.0, 44.0, 1240.0)
		assets.draw_tiled_rect(canvas, koren_apron, wharf_tex, 32.0)
		assets.draw_tiled_rect(canvas, gras_apron, wharf_tex, 32.0)
		assets.draw_wharf_curb_seam(canvas, 2574.0, 1380.0, 2620.0)
		assets.draw_wharf_curb_seam(canvas, 2826.0, 1416.0, 2656.0)

	# 7. Distinct Handcrafted Plazas
	for pl: Dictionary in MapData.get_plazas():
		var pr: Rect2 = pl["rect"]
		var style := String(pl.get("style", "cobble"))
		canvas.draw_rect(pr.grow(4.0), Color(0.20, 0.18, 0.18))
		match style:
			"fortress_stone":
				assets.draw_varied_tiled_rect(canvas, pr, slate_a, slate_b, 32.0, 11)
				canvas.draw_rect(pr, Color(0.52, 0.54, 0.58, 0.55), false, 2.0)
				var fx := pr.position.x + 64.0
				while fx < pr.end.x - 16.0:
					canvas.draw_line(Vector2(fx, pr.position.y + 4.0), Vector2(fx, pr.end.y - 4.0), Color(0.14, 0.15, 0.18, 0.25), 1.0)
					fx += 64.0
			"market_flagstone":
				assets.draw_varied_tiled_rect(canvas, pr, sand_a, sand_b, 32.0, 13)
				canvas.draw_rect(pr, Color(0.72, 0.58, 0.34, 0.65), false, 2.0)
				# Subtle market bay stone lines
				for mx in [4080.0, 4440.0, 4800.0]:
					canvas.draw_line(Vector2(mx, pr.position.y + 12.0), Vector2(mx, pr.end.y - 12.0), Color(0.32, 0.26, 0.18, 0.22), 1.5)
			"civic_sandstone":
				assets.draw_varied_tiled_rect(canvas, pr, cath_a, cath_b, 32.0, 15)
				canvas.draw_rect(pr, Color(0.78, 0.66, 0.42, 0.72), false, 2.4)
				# Ceremonial diamond stone paving inlay
				var step_d := 96.0
				var dy := pr.position.y + 48.0
				while dy < pr.end.y - 24.0:
					var dx := pr.position.x + 48.0
					while dx < pr.end.x - 24.0:
						var c := Vector2(dx, dy)
						var pts := PackedVector2Array([c + Vector2(0, -18), c + Vector2(18, 0), c + Vector2(0, 18), c + Vector2(-18, 0)])
						canvas.draw_colored_polygon(pts, Color(0.56, 0.48, 0.36, 0.16))
						dx += step_d
					dy += step_d
			"soot_brick":
				assets.draw_varied_tiled_rect(canvas, pr, brick_tex, dark_cob, 32.0, 19)
				canvas.draw_rect(pr, Color(0.10, 0.07, 0.06, 0.32))
				# Forge slag pad & cart tracks
				canvas.draw_circle(Vector2(764.0, 2158.0), 54.0, Color(0.14, 0.09, 0.07, 0.68))
				canvas.draw_arc(Vector2(764.0, 2158.0), 54.0, 0.0, TAU, 24, Color(0.62, 0.30, 0.14, 0.40), 2.0)
				canvas.draw_line(Vector2(pr.position.x + 16.0, pr.position.y + 120.0), Vector2(pr.end.x - 16.0, pr.position.y + 120.0), Color(0.12, 0.10, 0.10, 0.55), 3.0)
				canvas.draw_line(Vector2(pr.position.x + 16.0, pr.position.y + 148.0), Vector2(pr.end.x - 16.0, pr.position.y + 148.0), Color(0.12, 0.10, 0.10, 0.55), 3.0)
			"arena_sand":
				if dirt_tex != null:
					assets.draw_varied_tiled_rect(canvas, pr, dirt_tex, sand_b, 32.0, 21)
				canvas.draw_rect(pr, Color(0.84, 0.68, 0.36, 0.28))
				canvas.draw_rect(pr, Color(0.54, 0.36, 0.18, 0.80), false, 3.0)
				# Painted chalk duel ring & center cross inside Guild-Pit
				var ac: Vector2 = MapData.GUILD_PIT_CENTER
				canvas.draw_arc(ac, 132.0, 0.0, TAU, 40, Color(0.92, 0.86, 0.72, 0.58), 3.0)
				canvas.draw_arc(ac, 64.0, 0.0, TAU, 28, Color(0.82, 0.28, 0.22, 0.45), 2.0)
				canvas.draw_line(ac - Vector2(22, 0), ac + Vector2(22, 0), Color(0.92, 0.86, 0.72, 0.55), 2.0)
				canvas.draw_line(ac - Vector2(0, 22), ac + Vector2(0, 22), Color(0.92, 0.86, 0.72, 0.55), 2.0)
			"dock_timber":
				if wharf_tex != null:
					assets.draw_tiled_rect(canvas, pr, wharf_tex, 32.0)
				else:
					assets.draw_varied_tiled_rect(canvas, pr, cob_b, dark_cob, 32.0, 25)
				canvas.draw_rect(pr, Color(0.28, 0.22, 0.16, 0.72), false, 2.0)
			_:
				assets.draw_varied_tiled_rect(canvas, pr, cob_b, cob_a, 32.0, 27)
				canvas.draw_rect(pr, Color(0.58, 0.52, 0.42, 0.55), false, 2.0)

	# 8. Target-Throw Wager Lane markings & Livestock Pen dirt yard
	var wager_r: Rect2 = MapData.TARGET_WAGER_LANE_RECT
	canvas.draw_rect(wager_r, Color(0.30, 0.22, 0.14, 0.26))
	canvas.draw_rect(wager_r, Color(0.76, 0.60, 0.32, 0.65), false, 2.0)
	canvas.draw_line(Vector2(wager_r.position.x + 110.0, wager_r.position.y + 8.0), Vector2(wager_r.position.x + 110.0, wager_r.end.y - 8.0), Color(0.95, 0.88, 0.68, 0.62), 2.0)

	var pen_r: Rect2 = MapData.LIVESTOCK_PEN_RECT
	if dirt_tex != null:
		assets.draw_varied_tiled_rect(canvas, pen_r.grow(-18.0), dirt_tex, sand_b, 32.0, 47)
	canvas.draw_rect(pen_r.grow(-18.0), Color(0.36, 0.26, 0.14, 0.24))

	# 9. Fountain stone aprons (Three Towers & Beguinage)
	for fpos: Vector2 in [MapData.FOUNTAIN_THREE_TOWERS_POS, MapData.FOUNTAIN_BEGUINAGE_POS]:
		canvas.draw_circle(fpos + Vector2(0, 3), 50.0, Color(0.18, 0.16, 0.16, 0.62))
		canvas.draw_circle(fpos, 46.0, Color(0.54, 0.48, 0.40))
		canvas.draw_arc(fpos, 46.0, 0.0, TAU, 32, Color(0.28, 0.24, 0.20), 2.2)

	# 10. Crisp stone embankment coping around Leie River, Canals & Gravensteen Moat
	for wr: Rect2 in MapData.get_water_rects():
		canvas.draw_rect(wr.grow(9.0), Color(0.22, 0.21, 0.23))
		canvas.draw_rect(wr.grow(4.0), Color(0.46, 0.43, 0.40))


static func draw_city(r) -> void:
	draw_region(r)


static func draw_region(r) -> void:
	var assets = r.assets
	var font: Font = assets.get_ui_font() if assets != null else ThemeDB.fallback_font
	var t_now: float = float(Time.get_ticks_msec()) * 0.001
	var cam_rect: Rect2 = r.get_camera_rect(220.0)

	# 1. Bridges & Gravensteen Animated Drawbridge
	_draw_bridges(r, assets, t_now, cam_rect)

	# 2. Flammable Ground Oil Slicks
	_draw_oil_slicks(r, t_now, cam_rect)

	# 3. Patrolling Leie River Barges, Wake Ripples, Hop Ring & 4 Water-Taxi Ferry Piers
	_draw_canal_boats(r, t_now, cam_rect)
	_draw_ferry_piers_and_anim(r, assets, font, t_now, cam_rect)

	# 4. City Fortifications, Bastions, Gatehouses & Breachable Ghent Vault Wall
	_draw_walls(r, assets, t_now, cam_rect)

	# 5. Unified Y-Sorted World Drawables (Buildings, Stalls, Props, Fountains, Lanterns, NPCs, Livestock, Tax-Wagon, Arena Fighters, Kestrel)
	var drawables: Array[Dictionary] = []
	_collect_architecture_and_props(r, cam_rect, drawables)
	_collect_actors_and_vehicles(r, t_now, cam_rect, drawables)
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))

	for item: Dictionary in drawables:
		_render_drawable(r, assets, font, t_now, item)

	# 6. Target-Throw Wager Overlay (jugs & radial timer ring)
	_draw_wager_overlay(r, t_now, cam_rect)

	# 7. Chimney Smoke Plumes & Combat/Activity Sparks
	var chimneys: Array[Vector2] = MapData.get_chimney_positions()
	for ci in range(chimneys.size()):
		var cpos: Vector2 = chimneys[ci]
		if cam_rect.has_point(cpos):
			assets.draw_chimney_smoke(r, cpos, ci % 2)

	var sparks = r.get("combat_sparks")
	if sparks is Array:
		for sp in sparks:
			var sp_p := Vector2(sp.get("pos", Vector2.ZERO))
			if not cam_rect.has_point(sp_p):
				continue
			var max_t := maxf(0.05, float(sp.get("max_t", sp.get("max_life", 0.4))))
			var cur_t := float(sp.get("t", sp.get("life", 0.2)))
			var col: Color = sp.get("col", Color(1.0, 0.84, 0.36))
			col.a *= clampf(cur_t / max_t, 0.0, 1.0)
			r.draw_circle(sp_p, float(sp.get("sz", 2.8)), col)

	r.queue_foreground_redraw()


static func _draw_bridges(r, assets, t_now: float, cam_rect: Rect2) -> void:
	var db_anim: float = float(r.get("drawbridge_anim")) if r.get("drawbridge_anim") != null else 1.0
	var wake_tex: Texture2D = assets.get_tex("prop_pier_wake_%d.png" % (int(t_now * 4.0) % 2))
	for br: Dictionary in MapData.get_bridges():
		var br_rect: Rect2 = br["rect"]
		if not cam_rect.intersects(br_rect.grow(36.0)):
			continue
		if bool(br.get("drawbridge", false)):
			# Gravensteen Moat Drawbridge: animates cleanly between raised (0.0) and lowered (1.0)
			var lowered := clampf(db_anim, 0.0, 1.0)
			# Stone abutments at north & south ends
			r.draw_rect(Rect2(br_rect.position.x - 4.0, br_rect.position.y - 4.0, br_rect.size.x + 8.0, 14.0), Color(0.36, 0.35, 0.38))
			r.draw_rect(Rect2(br_rect.position.x - 4.0, br_rect.end.y - 10.0, br_rect.size.x + 8.0, 14.0), Color(0.36, 0.35, 0.38))
			if lowered > 0.05:
				var deck_h := br_rect.size.y * lowered
				var deck_r := Rect2(br_rect.position.x + 6.0, br_rect.position.y, br_rect.size.x - 12.0, deck_h)
				r.draw_rect(deck_r, Color(0.34, 0.22, 0.13))
				r.draw_rect(deck_r, Color(0.16, 0.11, 0.08), false, 2.0)
				var py := deck_r.position.y + 10.0
				while py < deck_r.end.y - 4.0:
					r.draw_line(Vector2(deck_r.position.x + 2.0, py), Vector2(deck_r.end.x - 2.0, py), Color(0.22, 0.14, 0.09), 1.5)
					py += 11.0
			else:
				# Raised timber leaf flat against the barbican gatehouse
				var leaf_r := Rect2(br_rect.position.x + 8.0, br_rect.position.y - 16.0, br_rect.size.x - 16.0, 22.0)
				r.draw_rect(leaf_r, Color(0.28, 0.18, 0.11))
				r.draw_rect(leaf_r, Color(0.60, 0.58, 0.56), false, 2.0)
			# Iron chains connecting barbican piers to drawbridge corners
			var chain_end_y := br_rect.position.y + maxf(10.0, br_rect.size.y * lowered - 10.0)
			r.draw_line(Vector2(br_rect.position.x + 12.0, br_rect.position.y - 12.0), Vector2(br_rect.position.x + 14.0, chain_end_y), Color(0.24, 0.25, 0.28), 2.6)
			r.draw_line(Vector2(br_rect.end.x - 12.0, br_rect.position.y - 12.0), Vector2(br_rect.end.x - 14.0, chain_end_y), Color(0.24, 0.25, 0.28), 2.6)
		else:
			var br_tex: Texture2D = assets.get_tex(String(br["tex"]), "prop_stone_bridge_h.png")
			if br_tex != null:
				r.draw_texture_rect(br_tex, br_rect, false)
			if wake_tex != null:
				r.draw_texture_rect(wake_tex, Rect2(br_rect.position + Vector2(-8.0, br_rect.size.y * 0.40), Vector2(22.0, 22.0)), false)


static func _draw_oil_slicks(r, t_now: float, cam_rect: Rect2) -> void:
	for slick: Dictionary in MapData.get_oil_slicks():
		var sp: Vector2 = slick["pos"]
		var rad: float = float(slick["radius"])
		if not cam_rect.intersects(Rect2(sp - Vector2(rad, rad), Vector2(rad * 2.0, rad * 2.0))):
			continue
		var shimmer := 0.5 + 0.5 * sin(t_now * 2.6 + sp.x * 0.03)
		r.draw_circle(sp, rad, Color(0.07, 0.06, 0.09, 0.58))
		r.draw_circle(sp + Vector2(-rad * 0.18, -rad * 0.12), rad * 0.62, Color(0.18, 0.14, 0.24, 0.34 + shimmer * 0.14))
		r.draw_arc(sp, rad * 0.78, 0.2, 2.2, 14, Color(0.62, 0.44, 0.24, 0.32 + shimmer * 0.18), 1.8)


static func _draw_canal_boats(r, t_now: float, cam_rect: Rect2) -> void:
	# 1. Trailing wake ripples
	var wakes: Array = r.get_meta("boat_wakes", []) if r.has_meta("boat_wakes") else []
	for wk in wakes:
		var wp := Vector2(wk.get("pos", Vector2.ZERO))
		if not cam_rect.has_point(wp):
			continue
		var frac := clampf(float(wk.get("age", 0.0)) / maxf(0.1, float(wk.get("max_age", 0.95))), 0.0, 1.0)
		var horiz_w := bool(wk.get("horiz", false))
		var col := Color(0.84, 0.96, 1.0, (1.0 - frac) * 0.48)
		var rx := (10.0 + frac * 11.0) if not horiz_w else (4.0 + frac * 6.0)
		var ry := (4.0 + frac * 6.0) if not horiz_w else (10.0 + frac * 11.0)
		r.draw_line(wp - Vector2(rx, 0), wp + Vector2(rx, 0), col, 1.4)
		r.draw_arc(wp, maxf(rx, ry), 0.0, TAU, 14, col * Color(1, 1, 1, 0.55), 1.0)

	# 2. Patrolling Leie River Barges
	var boats: Array = BoatsScript.get_boats(r)
	if boats.is_empty():
		boats = MapData.get_barge_routes()
	var boarded_idx: int = BoatsScript.get_boarded_idx(r)
	for i in range(boats.size()):
		var bt: Dictionary = boats[i]
		var br: Rect2 = bt["rect"]
		if not cam_rect.intersects(br.grow(28.0)):
			continue
		var ph := float(bt.get("bob_phase", bt.get("phase", 0.0)))
		var horiz := bool(bt.get("horiz", false))
		var bob := sin(t_now * 2.0 + ph) * 1.5
		var bpos := br.position + (Vector2(0.0, bob) if horiz else Vector2(bob * 0.45, sin(t_now * 1.5 + ph) * 1.2))
		var rect := Rect2(bpos, br.size)
		var rip_w := 2.2 + sin(t_now * 3.0 + ph) * 1.0
		r.draw_rect(rect.grow(rip_w), Color(0.76, 0.92, 0.98, 0.24), false, 1.5)
		var tname := String(bt.get("tex", "prop_canal_barge_v.png"))
		var btex: Texture2D = r.assets.get_tex(tname, "prop_canal_barge_v.png")
		if btex != null:
			r.draw_texture_rect(btex, rect.grow_individual(3.0, 4.0, 3.0, 4.0), false)
		if i == boarded_idx:
			r.draw_rect(rect.grow(2.0), Color(0.96, 0.84, 0.38, 0.45), false, 1.8)

	# 3. Diegetic Hop Landing Ring
	var hop_cand: Dictionary = BoatsScript.find_hop_candidate(r)
	if bool(hop_cand.get("valid", false)):
		var tpos := Vector2(hop_cand["target_pos"])
		var pulse := 0.5 + 0.5 * sin(t_now * 6.0)
		var ring_col := Color(0.45, 0.96, 0.68, 0.55 + pulse * 0.35) if boarded_idx >= 0 else Color(0.98, 0.86, 0.38, 0.55 + pulse * 0.35)
		r.draw_circle(tpos, 10.0 + pulse * 2.5, ring_col * Color(1, 1, 1, 0.22))
		r.draw_arc(tpos, 10.0 + pulse * 2.5, 0.0, TAU, 18, ring_col, 1.8)
		r.draw_circle(tpos, 2.5, ring_col)


static func _draw_ferry_piers_and_anim(r, assets, _font: Font, t_now: float, cam_rect: Rect2) -> void:
	var skiff_tex: Texture2D = assets.get_tex("prop_ferry_skiff.png", "prop_canal_barge_h.png")
	var bollard_tex: Texture2D = assets.get_tex("prop_bollard.png")
	for pier: Dictionary in MapData.get_ferry_piers():
		var ppos := Vector2(pier["pos"])
		var dpos := Vector2(pier["dock_pos"])
		if not cam_rect.intersects(Rect2(ppos - Vector2(96, 96), Vector2(192, 192))):
			continue
		# Small timber landing jetty linking quay to water
		var jetty_r := Rect2(minf(ppos.x, dpos.x) - 18.0, minf(ppos.y, dpos.y) - 12.0, absf(dpos.x - ppos.x) + 36.0, absf(dpos.y - ppos.y) + 24.0)
		r.draw_rect(jetty_r, Color(0.32, 0.22, 0.13, 0.92))
		r.draw_rect(jetty_r, Color(0.18, 0.12, 0.08), false, 1.5)
		if bollard_tex != null:
			r.draw_texture_rect(bollard_tex, Rect2(ppos - Vector2(12, 18), Vector2(24, 28)), false)
		# Gently bobbing moored ferry skiff
		var bob := sin(t_now * 2.4 + ppos.x * 0.02) * 1.8
		var s_rect := Rect2(dpos - Vector2(28.0, 15.0 - bob), Vector2(56.0, 30.0))
		r.draw_rect(s_rect.grow(2.0), Color(0.76, 0.92, 0.98, 0.24), false, 1.2)
		if skiff_tex != null:
			r.draw_texture_rect(skiff_tex, s_rect, false)

	# Gliding Ferry Skiff during active water-taxi ride
	var fa = r.get("ferry_anim")
	if fa is Dictionary and bool(fa.get("active", false)):
		var ft := clampf(float(fa.get("t", 0.0)), 0.0, 1.0)
		var fpos := Vector2(fa.get("from", Vector2.ZERO)).lerp(Vector2(fa.get("to", Vector2.ZERO)), ft)
		if cam_rect.has_point(fpos):
			r.draw_arc(fpos, 26.0 + sin(t_now * 8.0) * 3.0, 0.0, TAU, 20, Color(0.76, 0.94, 1.0, 0.45), 1.8)
			if skiff_tex != null:
				var flip_s := (Vector2(fa.get("to", Vector2.ZERO)).x < Vector2(fa.get("from", Vector2.ZERO)).x)
				var stex: Texture2D = assets.get_tex_flipped("prop_ferry_skiff.png") if flip_s else skiff_tex
				r.draw_texture_rect(stex, Rect2(fpos - Vector2(30, 16), Vector2(60, 32)), false)


static func _draw_tile_clipped(canvas: Node2D, tex: Texture2D, wr: Rect2, horiz: bool) -> void:
	if tex == null:
		canvas.draw_rect(wr, Color(0.36, 0.34, 0.34))
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if horiz:
		var px := wr.position.x
		while px < wr.end.x - 0.5:
			var step_w := minf(tw, wr.end.x - px)
			canvas.draw_texture_rect_region(tex, Rect2(px, wr.position.y, step_w, wr.size.y), Rect2(0.0, 0.0, step_w, th))
			px += tw
	else:
		var py := wr.position.y
		while py < wr.end.y - 0.5:
			var step_h := minf(th, wr.end.y - py)
			canvas.draw_texture_rect_region(tex, Rect2(wr.position.x, py, wr.size.x, step_h), Rect2(0.0, 0.0, tw, step_h))
			py += th


static func _draw_wall_brazier(canvas: Node2D, assets, center_pos: Vector2, t_now: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t_now * 7.6 + center_pos.x * 0.11 + center_pos.y * 0.07)
	canvas.draw_circle(center_pos + Vector2(0, -4), 16.0 + pulse * 4.0, Color(1.0, 0.62, 0.18, 0.16 + pulse * 0.08))
	var bt: Texture2D = assets.get_tex("prop_wall_brazier.png")
	if bt != null:
		canvas.draw_texture_rect(bt, Rect2(center_pos - Vector2(9, 13), Vector2(18, 22)), false)


static func _draw_gate_arch_top(canvas: Node2D, assets, gr: Rect2, kind: String) -> void:
	if assets == null:
		return
	var is_horiz_span := gr.size.x >= gr.size.y
	if kind == "watergate":
		if is_horiz_span:
			var wtex: Texture2D = assets.get_tex("prop_watergate_arch_h.png")
			if wtex != null:
				canvas.draw_texture_rect(wtex, Rect2(gr.position.x + 8.0, gr.position.y - 6.0, gr.size.x - 16.0, gr.size.y + 8.0), false)
		else:
			var wtex_v: Texture2D = assets.get_tex("prop_watergate_arch_v.png")
			if wtex_v != null:
				canvas.draw_texture_rect(wtex_v, Rect2(gr.position.x - 6.0, gr.position.y + 8.0, gr.size.x + 8.0, gr.size.y - 16.0), false)
		return
	if is_horiz_span:
		var gtex: Texture2D = assets.get_tex("prop_gatehouse_arch_h.png")
		if gtex != null:
			var pw := minf(48.0, gr.size.x * 0.28)
			canvas.draw_texture_rect(gtex, Rect2(gr.position.x + pw - 8.0, gr.position.y - 4.0, gr.size.x - pw * 2.0 + 16.0, minf(44.0, gr.size.y * 0.64)), false)
	else:
		var gtex_v: Texture2D = assets.get_tex("prop_gatehouse_arch_v.png")
		if gtex_v != null:
			var ph := minf(48.0, gr.size.y * 0.28)
			canvas.draw_texture_rect(gtex_v, Rect2(gr.position.x - 6.0, gr.position.y + ph - 8.0, gr.size.x + 12.0, gr.size.y - ph * 2.0 + 16.0), false)


static func _draw_walls(r, assets, t_now: float, cam_rect: Rect2) -> void:
	var wall_h: Texture2D = assets.get_tex("prop_wall_h.png")
	var wall_v: Texture2D = assets.get_tex("prop_wall_v.png")
	var gwall_h: Texture2D = assets.get_tex("prop_garden_wall_h.png")
	var gwall_v: Texture2D = assets.get_tex("prop_garden_wall_v.png")
	var round_tex: Texture2D = assets.get_tex("prop_bastion_round.png")
	var sq_tex: Texture2D = assets.get_tex("prop_bastion_square.png")
	var pier_h: Texture2D = assets.get_tex("prop_gatehouse_pier_h.png")
	var pier_v: Texture2D = assets.get_tex("prop_gatehouse_pier_v.png")
	var banner_tex: Texture2D = assets.get_tex("prop_wall_banner.png")
	var vault_breached := bool(r.get("vault_breached"))
	var vault_gate_open := bool(r.get("vault_gate_open"))
	var portcullis_h: Texture2D = assets.get_tex("prop_portcullis_h.png")

	for w: Dictionary in MapData.get_walls():
		var wr: Rect2 = w["rect"]
		if not cam_rect.intersects(wr.grow(28.0)):
			continue
		var kind := String(w["kind"])
		if kind == "wall":
			var is_h := wr.size.x >= wr.size.y
			var is_brick := (wr.size.y if is_h else wr.size.x) < 27.0
			var wtex: Texture2D = (gwall_h if is_brick else wall_h) if is_h else (gwall_v if is_brick else wall_v)
			_draw_tile_clipped(r, wtex, wr, is_h)
		elif kind == "breachable":
			if vault_breached:
				# Blasted rubble flanking open breach into the Ghent Vault
				for k in range(5):
					var ry := wr.position.y + 12.0 + float(k) * 24.0
					r.draw_circle(Vector2(wr.position.x + (4.0 if k % 2 == 0 else 22.0), ry), 6.5, Color(0.28, 0.24, 0.22, 0.85))
			else:
				_draw_tile_clipped(r, wall_v, wr, false)
				# Diegetic soot & glowing fissure cracks showing powder-keg vulnerability
				var glow := 0.55 + 0.45 * sin(t_now * 3.8)
				var cx := wr.get_center().x
				r.draw_line(Vector2(cx - 5.0, wr.position.y + 16.0), Vector2(cx + 6.0, wr.position.y + 52.0), Color(0.10, 0.08, 0.08, 0.92), 3.0)
				r.draw_line(Vector2(cx + 6.0, wr.position.y + 52.0), Vector2(cx - 4.0, wr.end.y - 18.0), Color(0.10, 0.08, 0.08, 0.92), 3.0)
				r.draw_line(Vector2(cx - 5.0, wr.position.y + 16.0), Vector2(cx + 6.0, wr.position.y + 52.0), Color(0.95, 0.54, 0.20, 0.42 + glow * 0.35), 1.4)
				r.draw_line(Vector2(cx + 6.0, wr.position.y + 52.0), Vector2(cx - 4.0, wr.end.y - 18.0), Color(0.95, 0.54, 0.20, 0.42 + glow * 0.35), 1.4)
		elif kind == "tower_round":
			if round_tex != null:
				r.draw_texture_rect(round_tex, wr.grow(6.0), false)
			_draw_wall_brazier(r, assets, wr.get_center() + Vector2(0, 6), t_now)
		elif kind == "tower_square":
			if sq_tex != null:
				r.draw_texture_rect(sq_tex, wr.grow(6.0), false)
			if banner_tex != null:
				r.draw_texture_rect(banner_tex, Rect2(wr.get_center().x - 8.0, wr.position.y + wr.size.y * 0.42, 16.0, 26.0), false)
		elif kind == "gatehouse" or kind == "watergate":
			var is_hg := wr.size.x >= wr.size.y
			if is_hg:
				var pw := minf(52.0, roundf(wr.size.x * 0.30)) if kind == "gatehouse" else 30.0
				var ph_extra := 34.0 if kind == "gatehouse" else 8.0
				var left_p := Rect2(wr.position.x - 6.0, wr.position.y - ph_extra, pw, wr.size.y + ph_extra)
				var right_p := Rect2(wr.end.x - pw + 6.0, wr.position.y - ph_extra, pw, wr.size.y + ph_extra)
				if pier_h != null:
					r.draw_texture_rect(pier_h, left_p, false)
					r.draw_texture_rect(pier_h, right_p, false)
				if banner_tex != null and kind == "gatehouse":
					r.draw_texture_rect(banner_tex, Rect2(left_p.get_center().x - 8.0, wr.position.y + 6.0, 16.0, 26.0), false)
					r.draw_texture_rect(banner_tex, Rect2(right_p.get_center().x - 8.0, wr.position.y + 6.0, 16.0, 26.0), false)
				_draw_wall_brazier(r, assets, Vector2(left_p.position.x + 12.0, wr.end.y - 4.0), t_now)
				_draw_wall_brazier(r, assets, Vector2(right_p.end.x - 12.0, wr.end.y - 4.0), t_now)
				# Ghent Vault North Gatehouse iron portcullis when locked
				if wr.position.y > 3150.0 and wr.position.x > 4800.0 and not vault_gate_open:
					var gate_gap := Rect2(wr.position.x + pw - 4.0, wr.position.y + 12.0, wr.size.x - pw * 2.0 + 8.0, 32.0)
					if portcullis_h != null:
						r.draw_texture_rect(portcullis_h, gate_gap, false)
					else:
						r.draw_rect(gate_gap, Color(0.22, 0.24, 0.28, 0.90))
			else:
				var ph := minf(48.0, roundf(wr.size.y * 0.28)) if kind == "gatehouse" else 28.0
				var top_p := Rect2(wr.position.x - 4.0, wr.position.y - 4.0, wr.size.x + 8.0, ph)
				var bot_p := Rect2(wr.position.x - 4.0, wr.end.y - ph + 4.0, wr.size.x + 8.0, ph)
				if pier_v != null:
					r.draw_texture_rect(pier_v, top_p, false)
					r.draw_texture_rect(pier_v, bot_p, false)
				_draw_wall_brazier(r, assets, Vector2(top_p.get_center().x, top_p.end.y - 4.0), t_now)
				_draw_wall_brazier(r, assets, Vector2(bot_p.get_center().x, bot_p.position.y + 10.0), t_now)
			_draw_gate_arch_top(r, assets, wr, kind)


static func _collect_architecture_and_props(r, cam_rect: Rect2, out: Array[Dictionary]) -> void:
	for b: Dictionary in MapData.get_buildings():
		var br: Rect2 = b["rect"]
		if cam_rect.intersects(br.grow(28.0)):
			out.append({
				"kind": "bldg", "tex": String(b["tex"]), "rect": br,
				"sign": String(b.get("sign", "")), "spos": Vector2(b.get("spos", Vector2.ZERO)),
				"y": br.end.y,
			})

	for st: Dictionary in MapData.get_stalls():
		var sr: Rect2 = st["rect"]
		if cam_rect.intersects(sr.grow(20.0)):
			out.append({
				"kind": "stall", "tex": String(st["tex"]), "rect": sr,
				"awning": st.get("awning_color", Color(0.76, 0.34, 0.24)),
				"y": sr.end.y,
			})

	var collapsed_map = r.get("scaffolds_collapsed")
	for pr: Dictionary in MapData.get_props():
		var pr_r: Rect2 = pr["rect"]
		if not cam_rect.intersects(pr_r.grow(32.0)):
			continue
		var pkind := String(pr.get("kind", ""))
		var tname := String(pr["tex"])
		if tname == "prop_brick_bread_oven.png":
			out.append({"kind": "oven", "rect": pr_r, "y": pr_r.end.y})
		elif pkind == "fountain":
			out.append({"kind": "fountain", "pos": pr_r.get_center(), "y": pr_r.end.y})
		elif pkind == "harbour_crane":
			out.append({"kind": "crane", "tex": tname, "rect": pr_r, "y": pr_r.end.y})
		elif pkind == "anvil_forge":
			out.append({"kind": "anvil_forge", "tex": tname, "rect": pr_r, "y": pr_r.end.y})
		elif pkind == "alarm_bell_post":
			out.append({"kind": "alarm_bell", "tex": tname, "rect": pr_r, "y": pr_r.end.y})
		elif pkind == "wanted_board":
			out.append({"kind": "wanted_board", "tex": tname, "rect": pr_r, "y": pr_r.end.y})
		elif pkind == "scaffold":
			var sid := "%d_%d" % [int(pr_r.position.x), int(pr_r.position.y)]
			var is_col := (collapsed_map is Dictionary and bool(collapsed_map.get(sid, false)))
			out.append({"kind": "scaffold", "tex": tname, "rect": pr_r, "collapsed": is_col, "y": pr_r.end.y})
		elif pkind == "culvert" or pkind == "vault_culvert":
			out.append({"kind": "culvert", "tex": tname, "rect": pr_r, "y": pr_r.position.y + 4.0})
		elif pkind == "evidence_chest" or pkind == "vault_ledger_chest":
			var opened := bool(r.get("evidence_chest_opened")) if pkind == "evidence_chest" else bool(r.get("vault_ledger_claimed"))
			out.append({"kind": "chest", "tex": tname, "rect": pr_r, "opened": opened, "y": pr_r.end.y})
		else:
			out.append({"kind": "prop", "tex": tname, "rect": pr_r, "y": pr_r.end.y})

	# Kestrel Courier Perch on Korenlei/Graslei
	var kpos: Vector2 = MapData.KESTREL_PERCH_POS
	if cam_rect.has_point(kpos):
		out.append({"kind": "kestrel", "pos": kpos, "y": kpos.y + 8.0})

	var lanterns = r.get("lantern_positions")
	if not (lanterns is Array) or lanterns.is_empty():
		lanterns = MapData.get_lantern_positions()
	for lp_raw in lanterns:
		var lp := Vector2(lp_raw)
		if cam_rect.has_point(lp):
			out.append({"kind": "lantern", "pos": lp, "y": lp.y + 6.0})


static func _collect_actors_and_vehicles(r, t_now: float, cam_rect: Rect2, out: Array[Dictionary]) -> void:
	# 1. Living Ghent Citizens & Faction NPCs
	var npcs = r.get("townsfolk_states")
	if npcs is Array:
		for tf in npcs:
			var bpos := Vector2(tf.get("pos", Vector2.ZERO))
			if not cam_rect.has_point(bpos):
				continue
			var tpos: Vector2 = r.get_npc_yield_pos(String(tf.get("id", "")), bpos, 32.0, 12.0)
			out.append({"kind": "npc", "data": tf, "pos": tpos, "y": tpos.y + 11.0})

	# 2. Vrijdagmarkt & Caravan Livestock (cows, sheep, pigs, procedural chickens)
	var animals = r.get("livestock")
	if animals is Array:
		for lv in animals:
			if bool(lv.get("carried", false)):
				continue
			var lpos := Vector2(lv.get("pos", Vector2.ZERO))
			if not cam_rect.has_point(lpos):
				continue
			out.append({"kind": "livestock", "data": lv, "pos": lpos, "y": lpos.y + 10.0})

	# 3. Live Roaming Inquisitor Tax-Wagon Escort
	var tw = r.get("tax_wagon")
	if tw is Dictionary and not tw.is_empty():
		var wpos := Vector2(tw.get("pos", Vector2.ZERO))
		if cam_rect.intersects(Rect2(wpos - Vector2(96, 96), Vector2(192, 192))):
			out.append({"kind": "tax_wagon", "data": tw, "pos": wpos, "y": wpos.y + 22.0})
		var guards = tw.get("guards", [])
		if guards is Array:
			for g in guards:
				if int(g.get("hp", 1)) <= 0:
					continue
				var gpos := Vector2(g.get("pos", wpos))
				if cam_rect.has_point(gpos):
					out.append({"kind": "pit_enemy", "data": g, "pos": gpos, "y": gpos.y + 11.0})

	# 4. Guild-Pit Arena Sparring Fighters
	var pit_enemies = r.get("pit_enemies")
	if pit_enemies is Array:
		for pe in pit_enemies:
			if int(pe.get("hp", 0)) <= 0:
				continue
			var ep := Vector2(pe.get("pos", Vector2.ZERO))
			if cam_rect.has_point(ep):
				out.append({"kind": "pit_enemy", "data": pe, "pos": ep, "y": ep.y + 11.0})


static func _render_drawable(r, assets, font: Font, t_now: float, item: Dictionary) -> void:
	var kind := String(item["kind"])
	match kind:
		"bldg":
			var br: Rect2 = item["rect"]
			r.draw_circle(Vector2(br.position.x + br.size.x * 0.5, br.end.y - 4.0), br.size.x * 0.44, Color(0.05, 0.05, 0.08, 0.25))
			var btex: Texture2D = assets.get_tex(String(item["tex"]))
			if btex != null:
				r.draw_texture_rect(btex, br, false)
			var stxt := String(item.get("sign", ""))
			if stxt != "":
				_draw_wooden_sign(r, assets, Vector2(item["spos"]), stxt, font)
		"stall":
			var sr: Rect2 = item["rect"]
			r.draw_rect(Rect2(sr.position + Vector2(4, sr.size.y - 6), Vector2(sr.size.x - 8, 8)), Color(0.05, 0.05, 0.07, 0.26))
			var stex: Texture2D = assets.get_tex(String(item["tex"]))
			if stex != null:
				r.draw_texture_rect(stex, sr, false)
			# Colored striped merchant awning accent strip
			var aw_col: Color = item["awning"]
			var strip := Rect2(sr.position.x + 4.0, sr.position.y + 4.0, sr.size.x - 8.0, 10.0)
			r.draw_rect(strip, aw_col * Color(1, 1, 1, 0.88))
			var sx := strip.position.x + 8.0
			while sx < strip.end.x - 6.0:
				r.draw_rect(Rect2(sx, strip.position.y, 6.0, strip.size.y), Color(0.96, 0.93, 0.84, 0.65))
				sx += 14.0
		"prop":
			var pr: Rect2 = item["rect"]
			r.draw_circle(Vector2(pr.position.x + pr.size.x * 0.5, pr.end.y - 3.0), pr.size.x * 0.38, Color(0.05, 0.05, 0.07, 0.22))
			var ptex: Texture2D = assets.get_tex(String(item["tex"]))
			if ptex != null:
				r.draw_texture_rect(ptex, pr, false)
		"oven":
			assets.draw_bakery_oven_fx(r, item["rect"], t_now)
		"fountain":
			_draw_fountain(r, assets, t_now, Vector2(item["pos"]))
		"lantern":
			_draw_lantern(r, assets, t_now, Vector2(item["pos"]))
		"crane":
			_draw_harbour_crane(r, assets, t_now, item["rect"])
		"anvil_forge":
			_draw_anvil_forge(r, assets, t_now, item["rect"])
		"alarm_bell":
			_draw_alarm_bell_post(r, assets, t_now, item["rect"])
		"wanted_board":
			_draw_wanted_board(r, assets, item["rect"])
		"scaffold":
			_draw_scaffold(r, assets, String(item["tex"]), item["rect"], bool(item["collapsed"]))
		"culvert":
			var cr: Rect2 = item["rect"]
			var ctex: Texture2D = assets.get_tex(String(item["tex"]))
			if ctex != null:
				r.draw_texture_rect(ctex, cr, false)
			var sh := 0.5 + 0.5 * sin(t_now * 4.0 + cr.position.x * 0.05)
			r.draw_circle(cr.get_center(), 7.0 + sh * 2.5, Color(0.98, 0.80, 0.34, 0.16 + sh * 0.12))
		"chest":
			var chr: Rect2 = item["rect"]
			var chtex: Texture2D = assets.get_tex(String(item["tex"]))
			var tint := Color(0.65, 0.65, 0.68) if bool(item["opened"]) else Color.WHITE
			if chtex != null:
				r.draw_texture_rect(chtex, chr, false, tint)
			if not bool(item["opened"]):
				var gp := 0.5 + 0.5 * sin(t_now * 4.8)
				r.draw_arc(chr.get_center(), 16.0 + gp * 3.0, 0.0, TAU, 16, Color(0.98, 0.84, 0.36, 0.45 + gp * 0.30), 1.6)
		"kestrel":
			_draw_kestrel_perch(r, assets, t_now, Vector2(item["pos"]))
		"npc":
			_draw_npc(r, assets, font, t_now, item["data"], Vector2(item["pos"]))
		"livestock":
			_draw_livestock(r, assets, t_now, item["data"], Vector2(item["pos"]))
		"tax_wagon":
			_draw_tax_wagon(r, assets, t_now, item["data"], Vector2(item["pos"]))
		"pit_enemy":
			_draw_pit_enemy(r, assets, t_now, item["data"], Vector2(item["pos"]))


static func _draw_harbour_crane(r, assets, t_now: float, cr: Rect2) -> void:
	var ctex: Texture2D = assets.get_tex("prop_ghent_crane.png")
	if ctex != null:
		r.draw_texture_rect(ctex, cr, false)
	var angle: float = float(r.get("crane_angle")) if r.get("crane_angle") != null else -0.45
	var rigged := bool(r.get("crane_rigged"))
	var pivot := cr.position + Vector2(cr.size.x * 0.52, cr.size.y * 0.24)
	var jib_len := 76.0 if rigged else 58.0
	var tip := pivot + Vector2(cos(angle), sin(angle)) * jib_len
	# Rotating timber jib boom & rope hoist
	r.draw_line(pivot, tip, Color(0.24, 0.16, 0.10), 5.0)
	r.draw_line(pivot, tip, Color(0.56, 0.40, 0.22), 2.5)
	var sway := sin(t_now * 3.2) * 4.0
	var crate_pos := tip + Vector2(sway, 30.0)
	r.draw_line(tip, crate_pos, Color(0.84, 0.72, 0.42), 1.8)
	var crate_tex: Texture2D = assets.get_tex("prop_crate.png")
	if crate_tex != null:
		r.draw_texture_rect(crate_tex, Rect2(crate_pos - Vector2(12, 12), Vector2(24, 24)), false)
	if rigged:
		r.draw_circle(tip, 4.5, Color(0.98, 0.84, 0.36, 0.85))


static func _draw_anvil_forge(r, assets, t_now: float, ar: Rect2) -> void:
	var atex: Texture2D = assets.get_tex("prop_anvil_forge.png")
	if atex != null:
		r.draw_texture_rect(atex, ar, false)
	var pulse := 0.5 + 0.5 * sin(t_now * 9.0)
	var coal_p := ar.position + Vector2(ar.size.x * 0.76, ar.size.y * 0.45)
	r.draw_circle(coal_p, 11.0 + pulse * 4.0, Color(1.0, 0.44, 0.12, 0.24 + pulse * 0.14))
	r.draw_circle(coal_p, 4.0, Color(1.0, 0.86, 0.36, 0.78))


static func _draw_alarm_bell_post(r, assets, t_now: float, ar: Rect2) -> void:
	var ptex: Texture2D = assets.get_tex("prop_winch_post.png")
	if ptex != null:
		r.draw_texture_rect(ptex, ar, false)
	var bell_top := Vector2(ar.get_center().x, ar.position.y + 4.0)
	var cut := bool(r.get("alarm_rope_cut"))
	# Brass market alarm bell at crown
	r.draw_circle(bell_top, 6.5, Color(0.88, 0.70, 0.26))
	r.draw_arc(bell_top, 6.5, 0.0, TAU, 12, Color(0.32, 0.22, 0.10), 1.4)
	if not cut:
		var sway := sin(t_now * 2.5) * 1.5
		r.draw_line(bell_top + Vector2(0, 6), bell_top + Vector2(sway, 34.0), Color(0.84, 0.70, 0.38), 2.0)
	else:
		# Snapped rope stub
		r.draw_line(bell_top + Vector2(0, 6), bell_top + Vector2(3.0, 14.0), Color(0.62, 0.50, 0.30), 1.8)


static func _draw_wanted_board(r, assets, wr: Rect2) -> void:
	var wtex: Texture2D = assets.get_tex("prop_noticeboard.png")
	if wtex != null:
		r.draw_texture_rect(wtex, wr, false)
	# Crisp miniature chalk wanted flyers pinned to board
	r.draw_rect(Rect2(wr.position + Vector2(8, 10), Vector2(10, 12)), Color(0.92, 0.86, 0.72))
	r.draw_rect(Rect2(wr.position + Vector2(22, 12), Vector2(10, 12)), Color(0.90, 0.82, 0.66))
	r.draw_circle(wr.position + Vector2(13, 15), 2.2, Color(0.68, 0.20, 0.18))


static func _draw_scaffold(r, assets, tex_name: String, sr: Rect2, collapsed: bool) -> void:
	if collapsed:
		# Splintered collapsed timber beams on the cobbles
		r.draw_line(sr.position + Vector2(6, sr.size.y - 8), sr.end - Vector2(6, 12), Color(0.36, 0.24, 0.14), 5.0)
		r.draw_line(sr.position + Vector2(12, sr.size.y - 16), sr.end - Vector2(14, 6), Color(0.48, 0.34, 0.20), 4.0)
		return
	var stex: Texture2D = assets.get_tex(tex_name, "prop_foundry_gantry.png")
	if stex != null:
		r.draw_texture_rect(stex, sr, false)


static func _draw_kestrel_perch(r, assets, t_now: float, kpos: Vector2) -> void:
	var btex: Texture2D = assets.get_tex("prop_bollard.png")
	if btex != null:
		r.draw_texture_rect(btex, Rect2(kpos - Vector2(12, 16), Vector2(24, 28)), false)
	var kf := int(t_now * 3.0) % 2
	var ktex: Texture2D = assets.get_tex("cs_heist_kestrel_%d.png" % kf, "cs_heist_kestrel_0.png")
	var bob := sin(t_now * 3.5) * 2.0
	if ktex != null:
		r.draw_texture_rect(ktex, Rect2(kpos - Vector2(20, 44 - bob), Vector2(40, 36)), false)
	else:
		r.draw_circle(kpos + Vector2(0, -24 + bob), 9.0, Color(0.68, 0.74, 0.84))
	# Golden wax-seal dispatch shimmer
	var pulse := 0.5 + 0.5 * sin(t_now * 5.0)
	r.draw_arc(kpos + Vector2(0, -18), 16.0 + pulse * 4.0, 0.0, TAU, 18, Color(0.98, 0.84, 0.36, 0.35 + pulse * 0.30), 1.6)


static func _draw_npc(r, assets, font: Font, t_now: float, tf: Dictionary, tpos: Vector2) -> void:
	var moving := bool(tf.get("moving", false))
	var phase := float(tf.get("phase", 0.0))
	var anim_f := (int(t_now * 6.0) % 2) if moving else (int(t_now * 2.0 + phase) % 2)
	var flip_h := Vector2(tf.get("dir", Vector2.DOWN)).x < -0.1
	var tbase := String(tf.get("tex", "npc_city_burgher"))
	var frame_tex := "%s_%d.png" % [tbase, anim_f]
	var use_tex := frame_tex if assets.get_tex(frame_tex) != null else ("%s.png" % tbase)
	assets.draw_npc_sprite(r, tpos, use_tex, "", font, Color.WHITE, flip_h)

	# Subtle diegetic faction collar pip (inquisitor crimson, watch blue, smuggler amber)
	var fac := String(tf.get("faction", "townfolk"))
	if fac == "inquisitor":
		r.draw_circle(tpos + Vector2(0, -28), 3.0, Color(0.88, 0.20, 0.22, 0.88))
	elif fac == "watch":
		r.draw_circle(tpos + Vector2(0, -28), 2.8, Color(0.28, 0.56, 0.88, 0.85))
	elif fac == "smuggler":
		r.draw_circle(tpos + Vector2(0, -28), 2.6, Color(0.90, 0.66, 0.22, 0.85))

	# Stun / bound diegetic ring
	if float(tf.get("stun_t", 0.0)) > 0.0:
		r.draw_arc(tpos + Vector2(0, -10), 12.0, 0.0, TAU, 14, Color(0.92, 0.74, 0.28, 0.90), 2.2)


static func _draw_livestock(r, assets, t_now: float, lv: Dictionary, lpos: Vector2) -> void:
	var kind := String(lv.get("kind", "sheep"))
	var tbase := String(lv.get("tex", ""))
	var moving := bool(lv.get("moving", false))
	var phase := float(lv.get("phase", 0.0))
	var flip_h := Vector2(lv.get("dir", Vector2.RIGHT)).x < -0.1
	var anim_f := (int(t_now * 5.0 + phase) % 2) if moving else (int(t_now * 1.6 + phase) % 2)
	r.draw_circle(lpos + Vector2(0, 6), 11.0 if kind == "cow" else 7.5, Color(0.05, 0.05, 0.07, 0.28))

	if tbase != "":
		var fname := "%s_%d.png" % [tbase, anim_f]
		var tex: Texture2D = assets.get_tex_flipped(fname, "%s_0.png" % tbase) if flip_h else assets.get_tex(fname, "%s_0.png" % tbase)
		if tex != null:
			var sz := Vector2(44, 34) if kind == "cow" else Vector2(30, 24)
			r.draw_texture_rect(tex, Rect2(lpos - Vector2(sz.x * 0.5, sz.y * 0.72), sz), false)
			return

	# Crisp procedural pixel-art chicken (speckled hen / barn rooster)
	var bob := -absf(sin(t_now * 7.5 + phase)) * (2.5 if moving else 0.8)
	var dx := -1.0 if flip_h else 1.0
	var body_col := Color(0.92, 0.88, 0.78) if int(phase * 10.0) % 2 == 0 else Color(0.76, 0.46, 0.24)
	r.draw_circle(lpos + Vector2(0, -4 + bob), 5.5, body_col)
	r.draw_circle(lpos + Vector2(dx * 4.5, -8 + bob), 3.2, body_col)
	# Red comb & yellow beak
	r.draw_circle(lpos + Vector2(dx * 4.5, -11.5 + bob), 1.8, Color(0.86, 0.20, 0.18))
	r.draw_line(lpos + Vector2(dx * 7.0, -8 + bob), lpos + Vector2(dx * 9.5, -7 + bob), Color(0.96, 0.76, 0.22), 2.0)
	# Feet
	r.draw_line(lpos + Vector2(-2, 1), lpos + Vector2(-2, 5), Color(0.88, 0.64, 0.20), 1.4)
	r.draw_line(lpos + Vector2(2, 1), lpos + Vector2(2, 5), Color(0.88, 0.64, 0.20), 1.4)


static func _draw_tax_wagon(r, assets, t_now: float, tw: Dictionary, wpos: Vector2) -> void:
	var looted := bool(tw.get("looted", false))
	var wdir := Vector2(tw.get("dir", Vector2.RIGHT))
	var flip_h := wdir.x < -0.1
	r.draw_rect(Rect2(wpos - Vector2(46, 12), Vector2(92, 34)), Color(0.05, 0.05, 0.08, 0.32))
	var wtex: Texture2D = assets.get_tex_flipped("prop_iron_chain_wagon.png") if flip_h else assets.get_tex("prop_iron_chain_wagon.png")
	var tint := Color(0.55, 0.52, 0.50) if looted else Color.WHITE
	if wtex != null:
		r.draw_texture_rect(wtex, Rect2(wpos - Vector2(48, 36), Vector2(96, 62)), false, tint)
	# Inquisitor crimson banner & brass treasury lockbox atop wagon
	if not looted:
		r.draw_rect(Rect2(wpos - Vector2(18, 28), Vector2(36, 14)), Color(0.68, 0.14, 0.16))
		r.draw_rect(Rect2(wpos - Vector2(18, 28), Vector2(36, 14)), Color(0.92, 0.76, 0.30), false, 1.5)
		var pulse := 0.5 + 0.5 * sin(t_now * 5.0)
		r.draw_circle(wpos + Vector2(0, -21), 3.0 + pulse * 1.2, Color(0.98, 0.86, 0.38, 0.90))
		# Diegetic HP pips when damaged
		var max_hp := maxi(1, int(tw.get("max_hp", 6)))
		var cur_hp := int(tw.get("hp", max_hp))
		if cur_hp < max_hp:
			var sx := wpos.x - float(max_hp) * 4.5
			for hi in range(max_hp):
				r.draw_rect(Rect2(sx + float(hi) * 9.0, wpos.y - 44.0, 7.0, 4.0), Color(0.95, 0.74, 0.24) if hi < cur_hp else Color(0.18, 0.14, 0.16, 0.8))


static func _draw_pit_enemy(r, assets, t_now: float, e: Dictionary, ep: Vector2) -> void:
	var edir := Vector2(e.get("dir", Vector2.DOWN)).normalized()
	var anim_f := int(t_now * 5.0) % 2
	var kind := String(e.get("kind", "brawler"))
	var gtex := ("npc_city_guard_%d.png" if kind == "shield" else "npc_church_hunter_%d.png") % anim_f
	var tex: Texture2D = assets.get_tex_flipped(gtex, "npc_church_hunter.png") if edir.x < -0.1 else assets.get_tex(gtex, "npc_church_hunter.png")
	r.draw_circle(ep + Vector2(0, 8), 10.0, Color(0.05, 0.06, 0.08, 0.30))
	var hurt_t := float(e.get("hurt_flash", 0.0))
	var stun_t := float(e.get("stun", 0.0))
	if tex != null:
		var col := Color(1.0, 0.45, 0.45) if hurt_t > 0.0 else (Color(0.84, 0.82, 0.96) if stun_t > 0.0 else Color.WHITE)
		r.draw_texture_rect(tex, Rect2(ep.x - 19.0, ep.y - 33.0, 38.0, 44.0), false, col)
	if String(e.get("state", "")) == "windup":
		var fa := edir.angle()
		r.draw_arc(ep + Vector2(0, -8), 26.0, fa - 0.95, fa + 0.95, 12, Color(0.98, 0.28, 0.22, 0.80), 3.0)
	if stun_t > 0.0:
		r.draw_arc(ep + Vector2(0, -10), 13.0, 0.0, TAU, 14, Color(0.95, 0.78, 0.30, 0.92), 2.4)
	var max_hp := maxi(1, int(e.get("max_hp", 3)))
	var cur_hp := int(e.get("hp", max_hp))
	var start_x := ep.x - float(max_hp) * 4.5
	for hi in range(max_hp):
		r.draw_rect(Rect2(start_x + float(hi) * 9.0, ep.y - 38.0, 7.0, 4.0), Color(0.92, 0.24, 0.22) if hi < cur_hp else Color(0.18, 0.14, 0.16, 0.75))


static func _draw_wager_overlay(r, t_now: float, cam_rect: Rect2) -> void:
	var lane: Rect2 = MapData.TARGET_WAGER_LANE_RECT
	if not cam_rect.intersects(lane.grow(48.0)):
		return
	var ws = r.get("wager_state")
	var active := (ws is Dictionary and bool(ws.get("active", false)))
	# Painted target rings on hay targets
	for tp: Vector2 in [Vector2(3982.0, 1060.0), Vector2(3982.0, 1112.0)]:
		r.draw_arc(tp, 14.0, 0.0, TAU, 16, Color(0.92, 0.24, 0.20, 0.80), 2.2)
		r.draw_arc(tp, 7.0, 0.0, TAU, 12, Color(0.98, 0.92, 0.74, 0.85), 2.0)
	if not active:
		return
	# Active wager clay target jugs + diegetic countdown ring
	var targets = ws.get("targets", [])
	if targets is Array:
		for tg in targets:
			if bool(tg.get("hit", false)):
				continue
			var pos := Vector2(tg.get("pos", Vector2.ZERO))
			var pulse := 0.5 + 0.5 * sin(t_now * 7.0)
			r.draw_circle(pos, 7.0, Color(0.78, 0.44, 0.22))
			r.draw_arc(pos, 10.0 + pulse * 2.5, 0.0, TAU, 14, Color(0.98, 0.84, 0.32, 0.85), 1.8)
	var time_frac := clampf(float(ws.get("time_left", 0.0)) / 20.0, 0.0, 1.0)
	var booth_p := Vector2(3710.0, 1024.0)
	r.draw_arc(booth_p, 18.0, -PI * 0.5, -PI * 0.5 + TAU * time_frac, 24, Color(0.98, 0.82, 0.30, 0.92), 3.0)


static func _draw_fountain(r, assets, t_now: float, fpos: Vector2) -> void:
	var ftex: Texture2D = assets.get_tex("prop_stone_fountain.png")
	if ftex != null:
		r.draw_texture_rect(ftex, Rect2(fpos - Vector2(38, 38), Vector2(76, 76)), false)
	var rip_a := 10.0 + fmod(t_now * 9.0, 12.0)
	var alpha_a := clampf(1.0 - (rip_a - 10.0) / 12.0, 0.0, 0.55)
	r.draw_arc(fpos, rip_a, 0.0, TAU, 24, Color(0.74, 0.92, 0.98, alpha_a), 1.4)
	for ji in range(4):
		var ang := float(ji) * (PI * 0.5)
		var jv := Vector2(cos(ang), sin(ang))
		var spout_o := fpos + jv * 7.5 + Vector2(0, -5)
		var jet_pt := fpos + jv * (15.0 + sin(t_now * 6.5 + float(ji)) * 2.0)
		r.draw_line(spout_o, jet_pt, Color(0.78, 0.94, 1.0, 0.85), 1.5)
		r.draw_circle(jet_pt, 1.8, Color(0.92, 0.98, 1.0, 0.90))


static func _draw_lantern(r, assets, t_now: float, lp: Vector2) -> void:
	r.draw_circle(lp + Vector2(0, 2), 6.0, Color(0.04, 0.04, 0.06, 0.32))
	var lt: Texture2D = assets.get_tex("prop_lantern.png")
	if lt != null:
		r.draw_texture_rect(lt, Rect2(lp - Vector2(10, 24), Vector2(20, 28)), false)
	var pulse := 0.85 + 0.15 * sin(t_now * 5.2 + lp.x * 0.05)
	r.draw_circle(lp + Vector2(0, -16), 11.0 * pulse, Color(1.0, 0.74, 0.30, 0.18))
	r.draw_circle(lp + Vector2(0, -16), 2.8, Color(1.0, 0.90, 0.52, 0.82))


static func _draw_wooden_sign(canvas: Node2D, assets, center_pos: Vector2, text: String, font: Font) -> void:
	var use_font: Font = assets.get_ui_font() if assets != null else font
	var tw: float = use_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var pad_w: float = maxf(66.0, tw + 16.0)
	var plaque := Rect2(center_pos.x - pad_w * 0.5, center_pos.y - 11.0, pad_w, 16.0)
	canvas.draw_rect(Rect2(plaque.position + Vector2(1, 2), plaque.size), Color(0.03, 0.03, 0.05, 0.50))
	canvas.draw_rect(plaque, Color(0.20, 0.13, 0.08, 0.95))
	canvas.draw_rect(plaque, Color(0.68, 0.52, 0.28, 0.92), false, 1.0)
	if assets != null:
		assets.draw_label_shadowed(canvas, center_pos, text, use_font, 10, Color(0.95, 0.88, 0.64), true)


static func _draw_foreground(r, fg: Node2D) -> void:
	var assets = r.assets
	var font: Font = assets.get_ui_font() if assets != null else ThemeDB.fallback_font
	var t_now: float = float(Time.get_ticks_msec()) * 0.001
	var py: float = r.player.position.y if r.player != null else 0.0
	var cam_rect: Rect2 = r.get_camera_rect(180.0)

	# 1. Walk-behind building roof overhangs
	for b: Dictionary in MapData.get_buildings():
		var br: Rect2 = b["rect"]
		if py < br.end.y - 6.0 and py > br.position.y - 28.0 and cam_rect.intersects(br):
			var btex: Texture2D = assets.get_tex(String(b["tex"]))
			r.draw_building_roof_overhang(fg, br, btex, 0.46)

	# 2. Walk-behind gatehouse arches & bastion tops
	var round_tex: Texture2D = assets.get_tex("prop_bastion_round.png")
	var sq_tex: Texture2D = assets.get_tex("prop_bastion_square.png")
	for w: Dictionary in MapData.get_walls():
		var kind := String(w["kind"])
		var wr: Rect2 = w["rect"]
		if (kind == "tower_round" or kind == "tower_square") and py < wr.end.y - 8.0 and py > wr.position.y - 26.0 and cam_rect.intersects(wr.grow(8.0)):
			var btex_t := round_tex if kind == "tower_round" else sq_tex
			if btex_t != null:
				r.draw_building_roof_overhang(fg, wr.grow(6.0), btex_t, 0.46)
		elif (kind == "gatehouse" or kind == "watergate") and py < wr.end.y - 2.0 and cam_rect.intersects(wr.grow(14.0)):
			_draw_gate_arch_top(fg, assets, wr, kind)

	# 3. Walk-behind tree canopies (lime & pine trees)
	for pr: Dictionary in MapData.get_props():
		var tname := String(pr["tex"])
		if tname != "prop_pine_tree.png" and tname != "prop_lime_tree.png":
			continue
		var pr_r: Rect2 = pr["rect"]
		if py < pr_r.end.y - 8.0 and cam_rect.intersects(pr_r):
			var ttex: Texture2D = assets.get_tex(tname)
			if ttex != null:
				r.draw_building_roof_overhang(fg, pr_r, ttex, 0.60)

	# 4. Foreground NPCs standing south of player for razor-sharp Y-sorting
	var npcs = r.get("townsfolk_states")
	if npcs is Array:
		for tf in npcs:
			var tpos: Vector2 = r.get_npc_yield_pos(String(tf.get("id", "")), Vector2(tf.get("pos", Vector2.ZERO)), 32.0, 12.0)
			if tpos.y > py + 2.0 and cam_rect.has_point(tpos):
				_draw_npc(fg, assets, font, t_now, tf, tpos)

	# 5. 3 Overhead Hoist Zipline Cables & Active Zipline Pulley Carriage
	var ret_tex: Texture2D = assets.get_tex("prop_pixel_reticle.png")
	for zl: Dictionary in MapData.get_ziplines():
		var p_from := Vector2(zl["from"])
		var p_to := Vector2(zl["to"])
		var zbounds := Rect2(minf(p_from.x, p_to.x), minf(p_from.y, p_to.y), absf(p_to.x - p_from.x), absf(p_to.y - p_from.y)).grow(48.0)
		if not cam_rect.intersects(zbounds):
			continue
		var lift := Vector2(0.0, -34.0)
		# Cable shadow on ground
		fg.draw_line(p_from, p_to, Color(0.04, 0.04, 0.06, 0.22), 2.5)
		# Overhead taut hoist cable
		fg.draw_line(p_from + lift, p_to + lift, Color(0.16, 0.12, 0.09, 0.90), 3.6)
		fg.draw_line(p_from + lift, p_to + lift, Color(0.84, 0.70, 0.38, 0.95), 1.8)
		# Wooden anchor posts at both ends
		for ep: Vector2 in [p_from, p_to]:
			fg.draw_line(ep, ep + lift, Color(0.32, 0.22, 0.14), 5.0)
			fg.draw_circle(ep + lift, 5.0, Color(0.82, 0.66, 0.32))
			if ret_tex != null and r.player != null and r.player.position.distance_to(ep) < 160.0:
				var psz := 16.0 + sin(t_now * 5.0) * 2.5
				fg.draw_texture_rect(ret_tex, Rect2(ep + lift - Vector2(psz * 0.5, psz * 0.5), Vector2(psz, psz)), false, Color(0.98, 0.86, 0.38, 0.72))

	var zs = r.get("zipline_state")
	if zs is Dictionary and bool(zs.get("active", false)):
		var zt := clampf(float(zs.get("t", 0.0)), 0.0, 1.0)
		var zp := Vector2(zs.get("from", Vector2.ZERO)).lerp(Vector2(zs.get("to", Vector2.ZERO)), zt)
		fg.draw_line(zp + Vector2(0, -34.0), zp + Vector2(0, -10.0), Color(0.92, 0.78, 0.42), 2.2)
		fg.draw_circle(zp + Vector2(0, -34.0), 4.5, Color(0.98, 0.88, 0.44))

	# 6. Expanding Golden Acoustic Bell-Wave Rings (Ghent Belfry & Alarm Bell)
	var rings = r.get("bell_wave_rings")
	if rings is Array:
		for br in rings:
			var age := float(br.get("age", 0.0))
			if age < 0.0:
				continue
			var max_a := maxf(0.1, float(br.get("max_age", 2.4)))
			var max_r := float(br.get("max_radius", 340.0))
			var frac := clampf(age / max_a, 0.0, 1.0)
			var bpos_w := Vector2(br.get("pos", Vector2.ZERO))
			var cur_r := 18.0 + frac * max_r
			if cam_rect.intersects(Rect2(bpos_w - Vector2(cur_r, cur_r), Vector2(cur_r * 2.0, cur_r * 2.0))):
				fg.draw_arc(bpos_w, cur_r, 0.0, TAU, 44, Color(1.0, 0.88, 0.42, (1.0 - frac) * 0.75), 3.0)
				fg.draw_arc(bpos_w, cur_r * 0.82, 0.0, TAU, 36, Color(0.98, 0.78, 0.32, (1.0 - frac) * 0.38), 1.6)

	# 7. Portal hints & active [E] interact bubble on top
	r._draw_portal_hints(fg)
	r.draw_interact_bubble_if_active_on(fg, font)
