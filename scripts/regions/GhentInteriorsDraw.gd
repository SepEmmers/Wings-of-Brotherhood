extends RefCounted

## Lightweight 2D fallback renderer for the 8-Wing Ghent Cutaway Interior Suite (`ghent_interiors`).
## HD-2D is the primary view (GhentInteriorsHD2DStage); this module bakes clean 720px static ground
## chunks once and renders active-wing furniture, NPCs, mechanisms, and spark FX when in 2D mode.

const MapData := preload("res://scripts/regions/GhentInteriorsMapData.gd")

const FLOOR_COLORS: Dictionary = {
	"tavern": Color(0.30, 0.20, 0.13),
	"gravensteen": Color(0.28, 0.29, 0.34),
	"ghent_vault": Color(0.20, 0.21, 0.26),
	"st_bavo": Color(0.34, 0.33, 0.37),
	"belfry": Color(0.32, 0.28, 0.23),
	"vleeshuis": Color(0.34, 0.24, 0.17),
	"foundry": Color(0.24, 0.20, 0.20),
	"beguinage": Color(0.46, 0.44, 0.39),
}


static func setup_layers(r) -> void:
	r.setup_static_ground_chunks(
		Rect2(Vector2.ZERO, MapData.WORLD_SIZE),
		func(canvas: Node2D): _draw_static_ground(r, canvas),
		720,
		-3,
		false
	)
	r.ensure_foreground_layer(func(fg: Node2D): _draw_foreground(r, fg), 18)


static func _draw_static_ground(r, canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, MapData.WORLD_SIZE), Color(0.05, 0.05, 0.08))
	for wid: String in MapData.WING_ORDER:
		var b: Rect2 = MapData.get_wing_bounds(wid)
		var fcol: Color = Color(FLOOR_COLORS.get(wid, Color(0.28, 0.26, 0.28)))
		canvas.draw_rect(b.grow(28.0), Color(0.14, 0.13, 0.16))
		canvas.draw_rect(b, fcol)
		canvas.draw_rect(b, fcol.lightened(0.18), false, 2.0)

		if wid == "st_bavo":
			var cx: float = b.get_center().x
			canvas.draw_rect(Rect2(cx - 42.0, b.position.y + 114.0, 84.0, b.size.y - 124.0), Color(0.48, 0.14, 0.16, 0.88))
		elif wid == "tavern":
			canvas.draw_rect(Rect2(b.end.x - 178.0, b.position.y + 20.0, 158.0, 160.0), Color(0.24, 0.15, 0.10))
		elif wid == "ghent_vault":
			var parts: Array[Rect2] = MapData.get_vault_partition_rects(true)
			for pr: Rect2 in parts:
				canvas.draw_rect(pr, Color(0.32, 0.34, 0.40))

		var ex: Rect2 = MapData.get_exit_rect(wid)
		canvas.draw_rect(ex, Color(0.42, 0.27, 0.16))
		canvas.draw_rect(ex, Color(0.84, 0.68, 0.32), false, 1.5)
		for sec: Dictionary in MapData.get_secondary_exits(wid):
			var sr: Rect2 = Rect2(sec["rect"])
			canvas.draw_rect(sr, Color(0.18, 0.22, 0.26))
			canvas.draw_rect(sr, Color(0.76, 0.66, 0.38), false, 1.5)

		if r.assets != null:
			var font: Font = r.assets.get_ui_font()
			r.assets.draw_label_shadowed(
				canvas,
				Vector2(b.get_center().x, b.position.y - 10.0),
				String(MapData.WING_TITLES.get(wid, wid)),
				font,
				12,
				Color(0.95, 0.88, 0.68),
				true
			)


static func draw_region_entities(r, t_now: float) -> void:
	var assets = r.assets
	if assets == null:
		return
	var font: Font = assets.get_ui_font()
	var wid: String = String(r.current_wing_id)

	if wid == "ghent_vault":
		var plate_p: Vector2 = MapData.get_vault_plate_pos()
		var pcol: Color = Color(0.94, 0.80, 0.34) if r.vault_plate_pressed else Color(0.56, 0.46, 0.26)
		r.draw_rect(Rect2(plate_p - Vector2(22.0, 22.0), Vector2(44.0, 44.0)), pcol)
		var lev_p: Vector2 = MapData.get_vault_lever_pos()
		var ltex: Texture2D = assets.get_tex("prop_medieval_lever_pulled.png" if r.vault_lever_pulled else "prop_medieval_lever.png", "prop_winch_post.png")
		if ltex != null:
			r.draw_texture_rect(ltex, Rect2(lev_p - Vector2(18.0, 22.0), Vector2(36.0, 44.0)), false)
		if not r.vault_gate_open:
			var gr: Rect2 = MapData.get_vault_gate_rect()
			r.draw_rect(gr, Color(0.24, 0.26, 0.32))
			r.draw_rect(gr, Color(0.68, 0.72, 0.78), false, 2.0)
	elif wid == "belfry":
		var rp: Vector2 = MapData.get_belfry_bell_rope_pos()
		r.draw_line(rp + Vector2(0.0, -56.0), rp + Vector2(0.0, 8.0), Color(0.84, 0.72, 0.44), 3.0)
		r.draw_circle(rp + Vector2(0.0, 8.0), 6.0, Color(0.94, 0.78, 0.34))
		for ring: Dictionary in r.bell_wave_rings:
			var age: float = float(ring.get("age", 0.0))
			if age > 0.0:
				var max_a: float = maxf(0.1, float(ring.get("max_age", 1.8)))
				var frac: float = clampf(age / max_a, 0.0, 1.0)
				r.draw_arc(Vector2(ring["pos"]), frac * float(ring.get("max_radius", 260.0)), 0.0, TAU, 36, Color(1.0, 0.88, 0.42, (1.0 - frac) * 0.65), 2.5)
	elif wid == "beguinage":
		var cp: Vector2 = MapData.get_beguinage_culvert_pos()
		var gtex: Texture2D = assets.get_tex("prop_dragon_vent_grate.png")
		if gtex != null:
			r.draw_texture_rect(gtex, Rect2(cp - Vector2(20.0, 18.0), Vector2(40.0, 36.0)), false)

	for f: Dictionary in MapData.get_wing_furniture(wid):
		var fr: Rect2 = Rect2(f["rect"])
		var tex: Texture2D = assets.get_tex(String(f.get("tex", "prop_crate.png")), "prop_crate.png")
		if tex != null:
			r.draw_texture_rect(tex, fr, false)
		else:
			r.draw_rect(fr, Color(0.45, 0.32, 0.22))

	for npc: Dictionary in r.townsfolk_states:
		var np: Vector2 = Vector2(npc.get("pos", Vector2.ZERO))
		var ntex_base: String = String(npc.get("tex", "npc_city_burgher"))
		var ntex: Texture2D = assets.get_tex(ntex_base + "_0.png")
		if ntex == null:
			ntex = assets.get_tex(ntex_base + ".png", "npc_city_burgher_0.png")
		if ntex != null:
			r.draw_texture_rect(ntex, Rect2(np - Vector2(14.0, 28.0), Vector2(28.0, 36.0)), false)

	for sp: Dictionary in r.fx_sparks:
		var col: Color = Color(sp["col"])
		col.a *= clampf(float(sp["life"]) / maxf(0.05, float(sp["max_life"])), 0.0, 1.0)
		r.draw_circle(Vector2(sp["pos"]), float(sp["sz"]), col)

	var _t_unused: float = t_now
	r.draw_interact_bubble_if_active(font)


static func _draw_foreground(r, fg: Node2D) -> void:
	if r.player == null or not r.player.visible or (r.ui != null and r.ui.is_blocking_gameplay()):
		return
	var font: Font = r.assets.get_ui_font()
	var wid: String = String(r.current_wing_id)
	var ex: Rect2 = MapData.get_exit_rect(wid)
	if r.player.position.distance_to(ex.get_center()) <= 92.0:
		r.assets.draw_interact_bubble(fg, ex.get_center() + Vector2(0.0, -28.0), "Exit to Ghent", font)
