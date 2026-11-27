extends RefCounted

## Static helper extracted from RegionBase.gd to draw 2D portal wayboard signs & roadblock badges
## while keeping RegionBase.gd comfortably under the 800-line ceiling.


static func clean_wayboard_label(raw_lbl: String) -> String:
	var s := raw_lbl.strip_edges()
	for pref in ["<- ", "-> ", "^ ", "v ", "← ", "→ ", "↑ ", "↓ "]:
		if s.begins_with(pref):
			s = s.substr(pref.length()).strip_edges()
	for suf in [" ->", " <-", " →", " ←"]:
		if s.ends_with(suf):
			s = s.substr(0, s.length() - suf.length()).strip_edges()
	return s


static func draw_portal_hints(r: Node2D, canvas: Node2D) -> void:
	if r.is_hd2d_stage_visible():
		return
	if r._portal_hint_layer != null and is_instance_valid(r._portal_hint_layer) and canvas != r._portal_hint_layer:
		return
	var font: Font = r.assets.get_ui_font() if r.assets != null else ThemeDB.fallback_font
	if r._bubble_on_hint_layer:
		r.draw_interact_bubble_if_active_on(canvas, font)
	if r._roadblock_badge_timer > 0.0 and r._roadblock_badge_pos.is_finite() and r.assets != null:
		var badge_tex: Texture2D = r.assets.get_tex("ui_exclamation_badge.png")
		if badge_tex != null:
			var bob := sin(r._roadblock_badge_timer * 14.0) * 2.0
			canvas.draw_texture_rect(badge_tex, Rect2(r._roadblock_badge_pos + Vector2(-8.0, -52.0 - absf(bob)), Vector2(16.0, 18.0)), false)
	if r.player == null or not r.player.visible or (r.ui != null and r.ui.is_blocking_gameplay()):
		return
	var t_now: float = float(r.assets.time_elapsed) if r.assets != null else 0.0
	var pulse := 0.5 + 0.5 * sin(t_now * 4.4)
	if r._wayboard_style == null and r.assets != null:
		r._wayboard_style = r.assets.make_ui_9slice_style("ui_wayboard_9slice.png", 5.0, 10.0, 6.0)
	for wp: Dictionary in r.walk_portals:
		var pid := str(wp.get("id", ""))
		if pid != "" and not r.is_interactable_active(pid):
			continue
		if not r.is_portal_unlocked(pid):
			continue
		var rect: Rect2 = wp["rect"]
		var ctr := rect.get_center()
		if r.player.position.distance_to(ctr) > 120.0:
			continue
		var dhint: Vector2 = wp.get("dir", Vector2.ZERO)
		var dn := dhint.normalized() if dhint.length_squared() > 0.01 else Vector2.UP
		var arrow_name := "ui_wayboard_arrow_u.png"
		if absf(dn.x) >= absf(dn.y):
			arrow_name = "ui_wayboard_arrow_l.png" if dn.x < 0.0 else "ui_wayboard_arrow_r.png"
		else:
			arrow_name = "ui_wayboard_arrow_u.png" if dn.y < 0.0 else "ui_wayboard_arrow_d.png"
		var arrow_tex: Texture2D = r.assets.get_tex(arrow_name) if r.assets != null else null
		if GameState.hints_enabled and arrow_tex != null:
			var c_base := ctr + dn * (2.0 + pulse * 3.0)
			canvas.draw_texture_rect(arrow_tex, Rect2(c_base - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), false)
		var lbl := clean_wayboard_label(str(wp.get("sign_label", "")))
		if lbl != "":
			var has_arrow := arrow_tex != null
			var arrow_pad := 18.0 if has_arrow else 0.0
			var tw := maxf(font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 18.0 + arrow_pad, 84.0)
			var py := rect.end.y + 8.0 if dn.y < -0.5 else (rect.position.y - 28.0 if dn.y > 0.5 else ctr.y - 40.0)
			var px := clampf(ctr.x - tw * 0.5, 8.0, maxf(8.0, ctr.x + 200.0))
			if dn.x > 0.5:
				px = rect.position.x - tw - 8.0
			elif dn.x < -0.5:
				px = rect.end.x + 8.0
			var box := Rect2(px, py, tw, 22.0)
			canvas.draw_rect(Rect2(box.position + Vector2(1, 2), box.size), Color(0.03, 0.02, 0.02, 0.52))
			if r._wayboard_style != null:
				canvas.draw_style_box(r._wayboard_style, box)
			else:
				canvas.draw_rect(box, Color(0.24, 0.16, 0.10, 0.94))
				canvas.draw_rect(box, Color(0.76, 0.60, 0.30, 0.88), false, 1.2)
			var left_arrow := (dn.x < -0.5)
			var text_x := px + (24.0 if (has_arrow and left_arrow) else 9.0)
			if has_arrow:
				var ax := px + 7.0 if left_arrow else (px + tw - 18.0)
				canvas.draw_texture_rect(arrow_tex, Rect2(ax, py + 5.0, 11.0, 11.0), false)
			canvas.draw_string(font, Vector2(text_x, py + 15.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.96, 0.90, 0.72))
