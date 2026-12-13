extends RefCounted

## HD-2D 3D diorama builder & runtime sync for Brabant Mill Farmstead (Milestones F1 & F2):
## - Mail Perch, Travel Signpost, Roofed Seed Shed
## - 5-Tier Scaling Dragon Shiny Hoard Mound (gold coins, chalices, helm, crown & shimmer)
## - 8 Interactive 3D Crop Plots (charred/tilled soil, crop sprites, ember flecks, crows)
## - 2 3D Fenced Livestock Pens (timber posts/rails, troughs, hay bales & 12 pooled Sprite3D animals)

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const DioramaBuilder := preload("res://scripts/hd2d/BrabantFensHD2DBuilder.gd")
const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")
const FarmMgrScript := preload("res://scripts/systems/FarmHomesteadManager.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")

const TEX_DIR := "res://assets/hd2d/textures/"


static func build(world_3d: Node3D, assets) -> Dictionary:
	var farm_root := Node3D.new()
	farm_root.name = "FarmsteadHD2D"
	farm_root.visible = true
	world_3d.add_child(farm_root)

	var farm_static_root := Node3D.new()
	farm_static_root.name = "FarmStaticProps"
	farm_root.add_child(farm_static_root)

	# 1. Kestrel Angry Mail Perch
	var mail_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.MAIL_PERCH_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.MAIL_PERCH_POS))
	var mail_grp := Node3D.new()
	mail_grp.position = mail_pos
	farm_static_root.add_child(mail_grp)
	var m_plinth := HD2DLib.make_textured_cylinder(0.24, 0.30, 0.14, TEX_DIR + "tex_weir_stone.png", 0.8)
	m_plinth.position = Vector3(0.0, 0.07, 0.0)
	mail_grp.add_child(m_plinth)
	var m_post := HD2DLib.make_textured_box(Vector3(0.16, 1.05, 0.16), TEX_DIR + "tex_dark_timber.png", 0.8)
	m_post.position = Vector3(0.0, 0.56, 0.0)
	mail_grp.add_child(m_post)
	var m_bar := HD2DLib.make_textured_box(Vector3(0.76, 0.12, 0.14), TEX_DIR + "tex_oak_planks.png", 0.8)
	m_bar.position = Vector3(0.0, 0.98, 0.0)
	mail_grp.add_child(m_bar)
	var m_finial := HD2DLib.make_color_box(Vector3(0.14, 0.14, 0.14), Color(0.92, 0.72, 0.24), 0.28, Color(0.96, 0.76, 0.28), 0.18, 0.75)
	m_finial.position = Vector3(0.0, 1.12, 0.0)
	mail_grp.add_child(m_finial)
	for cap_x: float in [-0.40, 0.40]:
		var cap := HD2DLib.make_color_box(Vector3(0.06, 0.14, 0.16), Color(0.86, 0.66, 0.22), 0.30, Color.BLACK, 0.0, 0.72)
		cap.position = Vector3(cap_x, 0.98, 0.0)
		mail_grp.add_child(cap)

	# Dynamic bobbing leather courier satchel & crimson wax seal
	var mail_dyn := Node3D.new()
	mail_dyn.position = mail_pos
	farm_root.add_child(mail_dyn)
	var m_bag := Node3D.new()
	m_bag.position = Vector3(0.0, 0.88, 0.07)
	mail_dyn.add_child(m_bag)
	for sx: float in [-0.12, 0.12]:
		var strap := HD2DLib.make_color_box(Vector3(0.04, 0.16, 0.04), Color(0.28, 0.18, 0.12), 0.86)
		strap.position = Vector3(sx, -0.04, 0.0)
		m_bag.add_child(strap)
	var bag_body := HD2DLib.make_textured_box(Vector3(0.36, 0.28, 0.16), TEX_DIR + "tex_burlap_weave.png", 1.1, 0.85, Color(0.58, 0.36, 0.22))
	bag_body.position = Vector3(0.0, -0.22, 0.0)
	m_bag.add_child(bag_body)
	var bag_flap := HD2DLib.make_color_box(Vector3(0.38, 0.13, 0.17), Color(0.88, 0.82, 0.68), 0.82)
	bag_flap.position = Vector3(0.0, -0.14, 0.02)
	bag_flap.rotation_degrees.x = -8.0
	m_bag.add_child(bag_flap)
	var m_seal := HD2DLib.make_color_box(Vector3(0.11, 0.11, 0.04), Color(0.76, 0.14, 0.16), 0.40, Color(0.95, 0.28, 0.20), 0.55)
	m_seal.position = Vector3(0.0, -0.22, 0.11)
	m_bag.add_child(m_seal)

	# 2. Farmstead Travel Signpost (with stone plinth & pointed arrow fingerboards)
	var sign_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.TRAVEL_POST_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.TRAVEL_POST_POS))
	var sign_grp := Node3D.new()
	sign_grp.position = sign_pos
	farm_static_root.add_child(sign_grp)
	var s_plinth := HD2DLib.make_textured_cylinder(0.22, 0.28, 0.14, TEX_DIR + "tex_weir_stone.png", 0.8)
	s_plinth.position = Vector3(0.0, 0.07, 0.0)
	sign_grp.add_child(s_plinth)
	var s_post := HD2DLib.make_textured_box(Vector3(0.16, 1.30, 0.16), TEX_DIR + "tex_dark_timber.png", 0.8)
	s_post.position = Vector3(0.0, 0.69, 0.0)
	sign_grp.add_child(s_post)
	for sb_spec in [
		[Vector3(0.18, 1.14, 0.05), 14.0, 1.0],
		[Vector3(-0.18, 0.90, -0.05), -18.0, -1.0],
		[Vector3(0.16, 0.66, 0.04), 24.0, 1.0],
	]:
		var board_grp := Node3D.new()
		board_grp.position = sb_spec[0]
		board_grp.rotation_degrees.y = float(sb_spec[1])
		sign_grp.add_child(board_grp)
		var bdir := float(sb_spec[2])
		var board := HD2DLib.make_textured_box(Vector3(0.56, 0.16, 0.07), TEX_DIR + "tex_oak_planks.png", 0.85)
		board_grp.add_child(board)
		var tip := HD2DLib.make_textured_cylinder(0.01, 0.08, 0.14, TEX_DIR + "tex_oak_planks.png", 0.85)
		tip.position = Vector3(bdir * 0.34, 0.0, 0.0)
		tip.rotation_degrees.z = -90.0 * bdir
		board_grp.add_child(tip)
		var strap := HD2DLib.make_color_box(Vector3(0.08, 0.17, 0.09), Color(0.24, 0.25, 0.28), 0.55, Color.BLACK, 0.0, 0.55)
		strap.position = Vector3(-bdir * 0.14, 0.0, 0.0)
		board_grp.add_child(strap)

	# 3. Roofed Homestead Seed Shed & Open Bound Ledger Stall
	var shed_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.SEED_SHED_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.SEED_SHED_POS))
	var shed := Node3D.new()
	shed.position = shed_pos
	farm_static_root.add_child(shed)
	for px in [-0.84, 0.84]:
		for pz in [-0.54, 0.54]:
			var post := HD2DLib.make_textured_box(Vector3(0.14, 1.42, 0.14), TEX_DIR + "tex_dark_timber.png", 0.8)
			post.position = Vector3(px, 0.71, pz)
			shed.add_child(post)
			if pz > 0.0:
				var brace := HD2DLib.make_textured_box(Vector3(0.32, 0.08, 0.08), TEX_DIR + "tex_dark_timber.png", 0.8)
				brace.position = Vector3(px - signf(px) * 0.14, 1.24, pz)
				brace.rotation_degrees.z = signf(px) * 40.0
				shed.add_child(brace)
	for side in [-1.0, 1.0]:
		var slope := HD2DLib.make_textured_box(Vector3(1.22, 0.14, 1.54), TEX_DIR + "tex_straw_thatch.png", 0.72)
		slope.position = Vector3(side * 0.48, 1.62, 0.0)
		slope.rotation_degrees.z = -side * 28.0
		shed.add_child(slope)
	var ridge_beam := HD2DLib.make_textured_box(Vector3(0.16, 0.14, 1.58), TEX_DIR + "tex_dark_timber.png", 0.8)
	ridge_beam.position = Vector3(0.0, 1.88, 0.0)
	shed.add_child(ridge_beam)
	var counter := HD2DLib.make_textured_box(Vector3(1.74, 0.56, 0.84), TEX_DIR + "tex_oak_planks.png", 0.75)
	counter.position = Vector3(0.0, 0.28, 0.08)
	shed.add_child(counter)

	# Sculpted tied burlap seed sacks (one open showing golden barley grain)
	for sk_spec in [
		[Vector3(-0.54, 0.74, 0.04), Color(0.95, 0.88, 0.74), true],
		[Vector3(-0.18, 0.72, -0.06), Color(0.84, 0.74, 0.56), true],
		[Vector3(-0.36, 0.68, 0.24), Color(0.78, 0.66, 0.48), false],
	]:
		var spos: Vector3 = sk_spec[0]
		var s_body := HD2DLib.make_textured_cylinder(0.16, 0.20, 0.34, TEX_DIR + "tex_burlap_weave.png", 0.95, 0.90, sk_spec[1])
		s_body.position = spos
		shed.add_child(s_body)
		var tie := HD2DLib.make_color_box(Vector3(0.24, 0.05, 0.24), Color(0.38, 0.24, 0.14), 0.90)
		tie.position = spos + Vector3(0.0, 0.14, 0.0)
		shed.add_child(tie)
		if bool(sk_spec[2]):
			var ruff := HD2DLib.make_textured_cylinder(0.13, 0.08, 0.10, TEX_DIR + "tex_burlap_weave.png", 1.1, 0.90, sk_spec[1])
			ruff.position = spos + Vector3(0.0, 0.20, 0.0)
			shed.add_child(ruff)
		else:
			var grain := HD2DLib.make_color_box(Vector3(0.20, 0.06, 0.20), Color(0.92, 0.76, 0.28), 0.82)
			grain.position = spos + Vector3(0.0, 0.18, 0.0)
			shed.add_child(grain)

	# Open bound Homestead Ledger + stoneware inkpot
	var ledger_cov := HD2DLib.make_color_box(Vector3(0.46, 0.05, 0.34), Color(0.36, 0.20, 0.14), 0.85)
	ledger_cov.position = Vector3(0.42, 0.58, 0.12)
	ledger_cov.rotation_degrees.x = 12.0
	shed.add_child(ledger_cov)
	for pg_x: float in [-0.10, 0.10]:
		var page := HD2DLib.make_color_box(Vector3(0.19, 0.04, 0.29), Color(0.95, 0.90, 0.76), 0.78)
		page.position = Vector3(0.42 + pg_x, 0.61, 0.12)
		page.rotation_degrees = Vector3(12.0, 0.0, -pg_x * 45.0)
		shed.add_child(page)
	var inkpot := HD2DLib.make_color_box(Vector3(0.09, 0.11, 0.09), Color(0.22, 0.24, 0.28), 0.45)
	inkpot.position = Vector3(0.70, 0.61, 0.16)
	shed.add_child(inkpot)
	# Hanging brass shed lantern under right eave
	var lan_chain := HD2DLib.make_color_box(Vector3(0.04, 0.20, 0.04), Color(0.20, 0.20, 0.24), 0.50)
	lan_chain.position = Vector3(0.68, 1.32, 0.48)
	shed.add_child(lan_chain)
	var lan_glow := HD2DLib.make_color_box(Vector3(0.14, 0.18, 0.14), Color(0.98, 0.80, 0.34), 0.25, Color(1.0, 0.78, 0.32), 1.45)
	lan_glow.position = Vector3(0.68, 1.16, 0.48)
	lan_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shed.add_child(lan_glow)
	var shed_halo := HD2DLib.make_soft_glow_halo(shed_pos + Vector3(0.68, 1.16, 0.48), 0.55, Color(1.0, 0.82, 0.38), 0.28)
	farm_root.add_child(shed_halo)

	# 4. 5-Tier Scaling Dragon Shiny Hoard Mound
	var hoard_pack := _build_hoard_mound(farm_root, farm_static_root)

	# 5. 8 Interactive 3D Crop Plots (static timber frames go to farm_static_root)
	var plot_nodes := _build_crop_plots(farm_root, farm_static_root, assets)

	# 6. 2 3D Fenced Livestock Pens (static) + 12 Pooled Sprite3D Livestock Actors (dynamic)
	var livestock_pool := _build_livestock_pens_and_pool(farm_root, farm_static_root, assets)

	# 7. Phase 4 Medieval-Dragon Automation Contraptions (visible once built)
	var auto_pack := _build_automation_stations(farm_root, assets)

	# Batch all static farm boxes (~100+ draw calls) into ~4-6 merged chunk meshes
	MeshBatcher.bake_static_diorama_meshes(farm_static_root, {}, 36.0)
	farm_root.visible = GameState.post_leuven_flipped

	var out := {
		"farm_root": farm_root,
		"farm_mail_bag": m_bag,
		"farm_plot_nodes": plot_nodes,
		"farm_livestock_pool": livestock_pool,
		"_last_tier": -1,
	}
	out.merge(hoard_pack)
	out.merge(auto_pack)
	return out


static func _build_hoard_mound(farm_root: Node3D, farm_static_root: Node3D) -> Dictionary:
	var hoard_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.HOARD_ALCOVE_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.HOARD_ALCOVE_POS))
	var hoard_static := Node3D.new()
	hoard_static.position = hoard_pos
	farm_static_root.add_child(hoard_static)

	var h_pad := HD2DLib.make_textured_box(Vector3(2.25, 0.14, 1.55), TEX_DIR + "tex_straw_thatch.png", 0.72)
	h_pad.position = Vector3(0.0, 0.07, 0.0)
	h_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hoard_static.add_child(h_pad)
	for hx in [-1.12, 1.12]:
		var rail := HD2DLib.make_textured_box(Vector3(0.12, 0.26, 1.62), TEX_DIR + "tex_dark_timber.png", 0.8)
		rail.position = Vector3(hx, 0.13, 0.0)
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoard_static.add_child(rail)
	for hz in [-0.78, 0.78]:
		var rail_fb := HD2DLib.make_textured_box(Vector3(2.36, 0.24, 0.10), TEX_DIR + "tex_dark_timber.png", 0.8)
		rail_fb.position = Vector3(0.0, 0.12, hz)
		rail_fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoard_static.add_child(rail_fb)
	var drape := HD2DLib.make_color_box(Vector3(0.74, 0.16, 0.26), Color(0.68, 0.14, 0.16), 0.78)
	drape.position = Vector3(0.0, 0.14, 0.72)
	hoard_static.add_child(drape)

	var gold_mat := StandardMaterial3D.new()
	gold_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	gold_mat.albedo_texture = HD2DLib.load_png(TEX_DIR + "tex_gold_hoard.png")
	gold_mat.normal_enabled = true
	gold_mat.normal_texture = HD2DLib.load_png(TEX_DIR + "tex_gold_hoard_n.png")
	gold_mat.normal_scale = 1.25
	gold_mat.metallic = 0.72
	gold_mat.roughness = 0.30
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(0.98, 0.76, 0.20)
	gold_mat.emission_energy_multiplier = 0.22

	var hoard := Node3D.new()
	hoard.position = hoard_pos
	farm_root.add_child(hoard)

	var tiers: Array[Node3D] = []
	# Tier 0: Starter sloped coin pile & stacked Groschen coin pillars
	var t0 := Node3D.new()
	var c0 := MeshInstance3D.new()
	c0.mesh = MeshBatcher.make_uv_cylinder_mesh(0.18, 0.44, 0.16, 1.3, 8)
	c0.material_override = gold_mat
	c0.position = Vector3(-0.20, 0.20, 0.06)
	t0.add_child(c0)
	for sp_x: float in [-0.48, 0.14, 0.26]:
		var stk := MeshInstance3D.new()
		stk.mesh = MeshBatcher.make_uv_cylinder_mesh(0.07, 0.07, 0.16, 1.8, 8)
		stk.material_override = gold_mat
		stk.position = Vector3(sp_x, 0.22, 0.24)
		t0.add_child(stk)
	hoard.add_child(t0)
	tiers.append(t0)

	# Tier 1: Glinting Chalice Heap (Stage 2)
	var t1 := Node3D.new()
	var m1 := MeshInstance3D.new()
	m1.mesh = MeshBatcher.make_uv_cylinder_mesh(0.32, 0.68, 0.26, 1.2, 10)
	m1.material_override = gold_mat
	m1.position = Vector3(0.08, 0.27, -0.04)
	t1.add_child(m1)
	# Sculpted Silver Goblet Chalice
	var chal_foot := HD2DLib.make_color_box(Vector3(0.20, 0.05, 0.20), Color(0.86, 0.88, 0.94), 0.20, Color(0.75, 0.82, 0.96), 0.25, 0.88)
	chal_foot.position = Vector3(0.56, 0.18, 0.28)
	t1.add_child(chal_foot)
	var chal_stem := HD2DLib.make_color_box(Vector3(0.07, 0.16, 0.07), Color(0.86, 0.88, 0.94), 0.20, Color.BLACK, 0.0, 0.88)
	chal_stem.position = Vector3(0.56, 0.28, 0.28)
	t1.add_child(chal_stem)
	var chal_cup := HD2DLib.make_color_box(Vector3(0.22, 0.18, 0.22), Color(0.92, 0.94, 0.98), 0.18, Color(0.85, 0.90, 1.0), 0.35, 0.90)
	chal_cup.position = Vector3(0.56, 0.42, 0.28)
	t1.add_child(chal_cup)
	var chal_rim := HD2DLib.make_color_box(Vector3(0.24, 0.04, 0.24), Color(0.98, 0.82, 0.26), 0.22, Color(1.0, 0.84, 0.28), 0.45, 0.85)
	chal_rim.position = Vector3(0.56, 0.51, 0.28)
	t1.add_child(chal_rim)
	hoard.add_child(t1)
	tiers.append(t1)

	# Tier 2: Gilded Candlestick Pile & Iron-Banded Chest
	var t2 := Node3D.new()
	var m2 := MeshInstance3D.new()
	m2.mesh = MeshBatcher.make_uv_cylinder_mesh(0.42, 0.90, 0.36, 1.15, 10)
	m2.material_override = gold_mat
	m2.position = Vector3(0.0, 0.36, 0.0)
	t2.add_child(m2)
	for cx in [-0.58, 0.62]:
		var base_c := HD2DLib.make_color_box(Vector3(0.18, 0.06, 0.18), Color(0.98, 0.82, 0.26), 0.22, Color(1.0, 0.84, 0.28), 0.45, 0.86)
		base_c.position = Vector3(cx, 0.32, -0.26)
		t2.add_child(base_c)
		var shaft_c := HD2DLib.make_color_box(Vector3(0.07, 0.36, 0.07), Color(0.98, 0.82, 0.26), 0.22, Color(1.0, 0.84, 0.28), 0.45, 0.86)
		shaft_c.position = Vector3(cx, 0.50, -0.26)
		t2.add_child(shaft_c)
		var arm_c := HD2DLib.make_color_box(Vector3(0.28, 0.05, 0.06), Color(0.98, 0.82, 0.26), 0.22, Color.BLACK, 0.0, 0.86)
		arm_c.position = Vector3(cx, 0.62, -0.26)
		t2.add_child(arm_c)
		for tx: float in [-0.10, 0.0, 0.10]:
			var taper := HD2DLib.make_color_box(Vector3(0.04, 0.14, 0.04), Color(0.96, 0.92, 0.80), 0.78)
			taper.position = Vector3(cx + tx, 0.71, -0.26)
			t2.add_child(taper)
			var flm := HD2DLib.make_color_box(Vector3(0.04, 0.06, 0.04), Color(1.0, 0.82, 0.28), 0.20, Color(1.0, 0.78, 0.24), 1.8)
			flm.position = Vector3(cx + tx, 0.81, -0.26)
			flm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			t2.add_child(flm)
	hoard.add_child(t2)
	tiers.append(t2)

	# Tier 3: Vault-Worthy Gold Mound (Stage 3) & Knight's Plumed Helm
	var t3 := Node3D.new()
	var m3 := MeshInstance3D.new()
	m3.mesh = MeshBatcher.make_uv_cylinder_mesh(0.50, 1.02, 0.48, 1.1, 10)
	m3.material_override = gold_mat
	m3.position = Vector3(0.0, 0.56, -0.02)
	t3.add_child(m3)
	var helm_dome := HD2DLib.make_color_box(Vector3(0.30, 0.28, 0.30), Color(0.76, 0.80, 0.88), 0.24, Color.BLACK, 0.0, 0.90)
	helm_dome.position = Vector3(-0.36, 0.88, 0.22)
	helm_dome.rotation_degrees.y = 18.0
	t3.add_child(helm_dome)
	var helm_crest := HD2DLib.make_color_box(Vector3(0.08, 0.16, 0.34), Color(0.98, 0.82, 0.26), 0.22, Color(1.0, 0.84, 0.28), 0.40, 0.86)
	helm_crest.position = Vector3(-0.36, 1.04, 0.22)
	helm_crest.rotation_degrees.y = 18.0
	t3.add_child(helm_crest)
	hoard.add_child(t3)
	tiers.append(t3)

	# Tier 4: Sovereign Dragon Mountain (Stage 4) + Royal Crown + Ruby Apex
	var t4 := Node3D.new()
	var peak := MeshInstance3D.new()
	peak.mesh = MeshBatcher.make_uv_cylinder_mesh(0.22, 0.64, 0.54, 1.1, 10)
	peak.material_override = gold_mat
	peak.position = Vector3(0.0, 0.96, -0.04)
	t4.add_child(peak)
	var crown_band := HD2DLib.make_color_box(Vector3(0.32, 0.12, 0.32), Color(1.0, 0.86, 0.28), 0.18, Color(1.0, 0.88, 0.36), 0.70, 0.90)
	crown_band.position = Vector3(0.24, 1.24, 0.12)
	crown_band.rotation_degrees = Vector3(10.0, 22.0, -14.0)
	t4.add_child(crown_band)
	var ruby := HD2DLib.make_color_box(Vector3(0.22, 0.22, 0.22), Color(0.94, 0.14, 0.20), 0.15, Color(1.0, 0.24, 0.26), 1.65, 0.5)
	ruby.position = Vector3(0.0, 1.32, -0.04)
	ruby.rotation_degrees = Vector3(24.0, 38.0, 18.0)
	t4.add_child(ruby)
	hoard.add_child(t4)
	tiers.append(t4)

	var hoard_halo := HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.65, 0.0), 0.75, Color(1.0, 0.84, 0.32), 0.32)
	hoard.add_child(hoard_halo)
	var hoard_embers := HD2DLib.make_ember_particles(Vector3(0.65, 0.22, 0.45), 10)
	hoard_embers.position = Vector3(0.0, 0.55, 0.0)
	hoard_embers.emitting = false
	hoard_embers.visible = false
	hoard.add_child(hoard_embers)

	return {
		"farm_hoard_tiers": tiers,
		"farm_hoard_halo": hoard_halo,
		"farm_hoard_embers": hoard_embers,
	}


static func _build_crop_plots(farm_root: Node3D, farm_static_root: Node3D, assets) -> Array[Dictionary]:
	var plot_nodes: Array[Dictionary] = []
	var char_mat := StandardMaterial3D.new()
	char_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	char_mat.albedo_texture = HD2DLib.load_png(TEX_DIR + "tex_charred_soil.png")
	char_mat.normal_enabled = true
	char_mat.normal_texture = HD2DLib.load_png(TEX_DIR + "tex_charred_soil_n.png")
	char_mat.normal_scale = 1.25
	char_mat.albedo_color = Color(0.92, 0.86, 0.84)
	char_mat.emission_enabled = true
	char_mat.emission = Color(0.92, 0.38, 0.10)
	char_mat.emission_energy_multiplier = 0.24
	char_mat.roughness = 0.94

	for i in range(FarmCatalogScript.PLOT_POSITIONS.size()):
		var p2d: Vector2 = FarmCatalogScript.PLOT_POSITIONS[i]
		var p3d: Vector3 = DioramaBuilder.to_3d(p2d, DioramaBuilder.ground_y_at(p2d))

		var frame_grp := Node3D.new()
		frame_grp.position = p3d
		farm_static_root.add_child(frame_grp)
		for f_spec in [
			[Vector3(0.0, 0.06, -0.82), Vector3(1.74, 0.12, 0.10)],
			[Vector3(0.0, 0.06, 0.82), Vector3(1.74, 0.12, 0.10)],
			[Vector3(-0.82, 0.06, 0.0), Vector3(0.10, 0.12, 1.54)],
			[Vector3(0.82, 0.06, 0.0), Vector3(0.10, 0.12, 1.54)],
		]:
			var rail := HD2DLib.make_textured_box(f_spec[1], TEX_DIR + "tex_dark_timber.png", 0.85)
			rail.position = f_spec[0]
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			frame_grp.add_child(rail)
		for cx: float in [-0.82, 0.82]:
			for cz: float in [-0.82, 0.82]:
				var peg := HD2DLib.make_textured_box(Vector3(0.14, 0.18, 0.14), TEX_DIR + "tex_oak_planks.png", 0.90)
				peg.position = Vector3(cx, 0.09, cz)
				peg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				frame_grp.add_child(peg)

		var p_grp := Node3D.new()
		p_grp.position = p3d
		farm_root.add_child(p_grp)

		var soil_mesh := HD2DLib.make_textured_box(Vector3(1.52, 0.08, 1.52), TEX_DIR + "tex_tilled_soil.png", 0.85, 0.94, Color(0.94, 0.88, 0.82))
		soil_mesh.position = Vector3(0.0, 0.04, 0.0)
		soil_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p_grp.add_child(soil_mesh)
		var soil_mat: Material = soil_mesh.material_override
		for fz: float in [-0.46, 0.0, 0.46]:
			var furrow := HD2DLib.make_textured_box(Vector3(1.42, 0.04, 0.22), TEX_DIR + "tex_tilled_soil.png", 0.95, 0.92, Color(0.86, 0.78, 0.72))
			furrow.position = Vector3(0.0, 0.08, fz)
			furrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			soil_mesh.add_child(furrow)

		var locked_mound := Node3D.new()
		locked_mound.visible = false
		p_grp.add_child(locked_mound)
		var weed_base := HD2DLib.make_textured_box(Vector3(1.44, 0.11, 1.44), TEX_DIR + "tex_fen_moss.png", 0.72, 0.94, Color(0.76, 0.84, 0.68))
		weed_base.position = Vector3(0.0, 0.055, 0.0)
		weed_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		locked_mound.add_child(weed_base)
		for wx_z in [
			[Vector3(-0.34, 0.12, -0.28), Vector3(1.25, 0.72, 1.05), 18.0],
			[Vector3(0.32, 0.11, 0.22), Vector3(1.10, 0.65, 1.20), -28.0],
			[Vector3(-0.16, 0.12, 0.34), Vector3(1.15, 0.60, 0.90), 42.0],
		]:
			var rock := HD2DLib.make_textured_box(Vector3(0.28, 0.16, 0.24), TEX_DIR + "tex_weir_stone.png", 0.95)
			rock.position = wx_z[0]
			rock.scale = wx_z[1]
			rock.rotation_degrees.y = float(wx_z[2])
			locked_mound.add_child(rock)
		for tx_z in [
			[Vector3(0.24, 0.15, -0.26), 1.0],
			[Vector3(-0.36, 0.16, 0.14), 1.15],
			[Vector3(0.02, 0.14, 0.04), 0.95],
		]:
			var tuft := HD2DLib.make_textured_cylinder(0.04, 0.24, 0.22, TEX_DIR + "tex_leaf_canopy.png", 0.90, 0.90, Color(0.76, 0.90, 0.66))
			tuft.position = tx_z[0]
			var tsc := float(tx_z[1])
			tuft.scale = Vector3(tsc, tsc, tsc)
			locked_mound.add_child(tuft)

		var char_embers := HD2DLib.make_ember_particles(Vector3(0.55, 0.12, 0.55), 5)
		char_embers.position = Vector3(0.0, 0.16, 0.0)
		char_embers.emitting = false
		char_embers.visible = false
		p_grp.add_child(char_embers)

		var crop_sprs: Array[Sprite3D] = []
		for cp_off: Vector3 in [Vector3(-0.34, 0.09, -0.26), Vector3(0.32, 0.09, -0.18), Vector3(-0.02, 0.09, 0.30)]:
			var cspr := HD2DLib.make_sprite3d(assets.get_tex("prop_crop_sprout.png"), "prop_crop_sprout.png", 0.044, false)
			cspr.position = cp_off
			cspr.visible = false
			p_grp.add_child(cspr)
			crop_sprs.append(cspr)

		var ripe_halo := HD2DLib.make_soft_glow_halo(Vector3(0.0, 0.55, 0.0), 0.48, Color(1.0, 0.86, 0.36), 0.24)
		ripe_halo.visible = false
		p_grp.add_child(ripe_halo)

		var crow_spr := HD2DLib.make_sprite3d(assets.get_tex("prop_farm_crow_0.png"), "prop_farm_crow_0.png", 0.052, false)
		crow_spr.position = Vector3(0.32, 0.18, -0.18)
		crow_spr.visible = false
		p_grp.add_child(crow_spr)

		plot_nodes.append({
			"soil_mesh": soil_mesh,
			"soil_mat": soil_mat,
			"char_mat": char_mat,
			"locked_mound": locked_mound,
			"char_embers": char_embers,
			"crop_sprs": crop_sprs,
			"ripe_halo": ripe_halo,
			"crow_spr": crow_spr,
			"last_crop_key": "",
			"last_crow_frame": -1,
			"last_charred": -1,
		})
	return plot_nodes


static func _build_livestock_pens_and_pool(farm_root: Node3D, farm_static_root: Node3D, assets) -> Array[Sprite3D]:
	for pen: Dictionary in FarmCatalogScript.PEN_SPECS:
		var pen_id := int(pen["id"])
		var r: Rect2 = Rect2(pen["rect"])
		var x0 := r.position.x / DioramaBuilder.PX_PER_M
		var x1 := r.end.x / DioramaBuilder.PX_PER_M
		var z0 := r.position.y / DioramaBuilder.PX_PER_M
		var z1 := r.end.y / DioramaBuilder.PX_PER_M
		var gp: Vector2 = Vector2(pen["gate_pos"]) / DioramaBuilder.PX_PER_M
		var pen_grp := Node3D.new()
		farm_static_root.add_child(pen_grp)

		# Corner + mid-span posts
		var x_posts: Array[float] = [x0, (x0 + x1) * 0.5, x1]
		var z_posts: Array[float] = [z0, (z0 + z1) * 0.5, z1]
		for px: float in x_posts:
			for pz: float in [z0, z1]:
				var post := HD2DLib.make_textured_box(Vector3(0.15, 0.86, 0.15), TEX_DIR + "tex_dark_timber.png", 0.8)
				post.position = Vector3(px, 0.43, pz)
				pen_grp.add_child(post)
		for pz: float in [z_posts[1]]:
			for px: float in [x0, x1]:
				var post_s := HD2DLib.make_textured_box(Vector3(0.15, 0.86, 0.15), TEX_DIR + "tex_dark_timber.png", 0.8)
				post_s.position = Vector3(px, 0.43, pz)
				pen_grp.add_child(post_s)

		for ry in [0.32, 0.64]:
			# North rail (split around gate for Pen 0)
			if pen_id == 0:
				var g_l := maxf(0.12, (gp.x - 0.48) - x0)
				var g_r := maxf(0.12, x1 - (gp.x + 0.48))
				var nl := HD2DLib.make_textured_box(Vector3(g_l, 0.09, 0.10), TEX_DIR + "tex_oak_planks.png", 0.75)
				nl.position = Vector3(x0 + g_l * 0.5, ry, z0)
				nl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pen_grp.add_child(nl)
				var nr := HD2DLib.make_textured_box(Vector3(g_r, 0.09, 0.10), TEX_DIR + "tex_oak_planks.png", 0.75)
				nr.position = Vector3(x1 - g_r * 0.5, ry, z0)
				nr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pen_grp.add_child(nr)
			else:
				var n_rail := HD2DLib.make_textured_box(Vector3(x1 - x0, 0.09, 0.10), TEX_DIR + "tex_oak_planks.png", 0.75)
				n_rail.position = Vector3((x0 + x1) * 0.5, ry, z0)
				n_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pen_grp.add_child(n_rail)

			var s_rail := HD2DLib.make_textured_box(Vector3(x1 - x0, 0.09, 0.10), TEX_DIR + "tex_oak_planks.png", 0.75)
			s_rail.position = Vector3((x0 + x1) * 0.5, ry, z1)
			s_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pen_grp.add_child(s_rail)

			# West rail (split around gate for Pen 1)
			if pen_id == 1:
				var gw_t := maxf(0.12, (gp.y - 0.48) - z0)
				var gw_b := maxf(0.12, z1 - (gp.y + 0.48))
				var wt := HD2DLib.make_textured_box(Vector3(0.10, 0.09, gw_t), TEX_DIR + "tex_oak_planks.png", 0.75)
				wt.position = Vector3(x0, ry, z0 + gw_t * 0.5)
				wt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pen_grp.add_child(wt)
				var wb := HD2DLib.make_textured_box(Vector3(0.10, 0.09, gw_b), TEX_DIR + "tex_oak_planks.png", 0.75)
				wb.position = Vector3(x0, ry, z1 - gw_b * 0.5)
				wb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pen_grp.add_child(wb)
			else:
				var w_rail := HD2DLib.make_textured_box(Vector3(0.10, 0.09, z1 - z0), TEX_DIR + "tex_oak_planks.png", 0.75)
				w_rail.position = Vector3(x0, ry, (z0 + z1) * 0.5)
				w_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pen_grp.add_child(w_rail)

			var e_rail := HD2DLib.make_textured_box(Vector3(0.10, 0.09, z1 - z0), TEX_DIR + "tex_oak_planks.png", 0.75)
			e_rail.position = Vector3(x1, ry, (z0 + z1) * 0.5)
			e_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pen_grp.add_child(e_rail)

		for g_off in [-0.48, 0.48]:
			var gpost := HD2DLib.make_textured_box(Vector3(0.18, 0.96, 0.18), TEX_DIR + "tex_dark_timber.png", 0.8)
			gpost.position = Vector3(gp.x + (g_off if pen_id == 0 else 0.0), 0.48, gp.y + (0.0 if pen_id == 0 else g_off))
			pen_grp.add_child(gpost)
		# Swung-open wooden gate leaf
		var gate_leaf := HD2DLib.make_textured_box(Vector3(0.84, 0.46, 0.08), TEX_DIR + "tex_oak_planks.png", 0.85)
		if pen_id == 0:
			gate_leaf.position = Vector3(gp.x - 0.54, 0.42, gp.y - 0.36)
			gate_leaf.rotation_degrees.y = -48.0
		else:
			gate_leaf.position = Vector3(gp.x - 0.36, 0.42, gp.y - 0.54)
			gate_leaf.rotation_degrees.y = 42.0
		pen_grp.add_child(gate_leaf)

		# Hollowed-rim oak watering trough with iron corner straps
		var tr_c := Vector3(x1 - 0.85, 0.0, z0 + 0.65)
		var tr_bot := HD2DLib.make_textured_box(Vector3(0.96, 0.08, 0.44), TEX_DIR + "tex_oak_planks.png", 0.8)
		tr_bot.position = tr_c + Vector3(0.0, 0.04, 0.0)
		pen_grp.add_child(tr_bot)
		for rim_s in [
			[Vector3(0.0, 0.18, -0.19), Vector3(0.96, 0.22, 0.06)],
			[Vector3(0.0, 0.18, 0.19), Vector3(0.96, 0.22, 0.06)],
			[Vector3(-0.45, 0.18, 0.0), Vector3(0.06, 0.22, 0.34)],
			[Vector3(0.45, 0.18, 0.0), Vector3(0.06, 0.22, 0.34)],
		]:
			var rw := HD2DLib.make_textured_box(rim_s[1], TEX_DIR + "tex_oak_planks.png", 0.85)
			rw.position = tr_c + rim_s[0]
			pen_grp.add_child(rw)
		var water := HD2DLib.make_color_box(Vector3(0.82, 0.06, 0.30), Color(0.24, 0.54, 0.74), 0.20)
		water.position = tr_c + Vector3(0.0, 0.22, 0.0)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pen_grp.add_child(water)
		# Twine-banded golden hay bale
		var hay_c := Vector3(x0 + 0.72, 0.23, z1 - 0.65)
		var hay := HD2DLib.make_textured_box(Vector3(0.68, 0.46, 0.52), TEX_DIR + "tex_straw_thatch.png", 0.78)
		hay.position = hay_c
		pen_grp.add_child(hay)
		for bx: float in [-0.18, 0.18]:
			var band := HD2DLib.make_color_box(Vector3(0.05, 0.48, 0.54), Color(0.42, 0.28, 0.16), 0.90)
			band.position = hay_c + Vector3(bx, 0.0, 0.0)
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pen_grp.add_child(band)

	var pool: Array[Sprite3D] = []
	for _i in range(12):
		var spr := HD2DLib.make_sprite3d(assets.get_tex("animal_chicken_0.png"), "animal_chicken_0.png", 0.044, true, 0.0, true, true, 0.26, 0.18)
		spr.visible = false
		spr.set_meta("_last_tex", "")
		farm_root.add_child(spr)
		pool.append(spr)
	return pool


static func sync(handles: Dictionary, _region, assets, t_now: float) -> void:
	var farm_root: Node3D = handles.get("farm_root")
	if farm_root == null:
		return
	farm_root.visible = GameState.post_leuven_flipped
	if not farm_root.visible:
		return

	var mail_bag: Node3D = handles.get("farm_mail_bag")
	if mail_bag != null:
		mail_bag.rotation.z = sin(t_now * 2.2) * 0.06

	if GameState.farm_plots.is_empty():
		GameState.ensure_farm_initialized()

	# Sync Hoard Mound 5-tier visuals
	var tier := FarmCatalogScript.get_hoard_tier(GameState.farm_hoard_value)
	if int(handles.get("_last_tier", -1)) != tier:
		handles["_last_tier"] = tier
		var h_tiers: Array = handles.get("farm_hoard_tiers", [])
		for ti in range(h_tiers.size()):
			(h_tiers[ti] as Node3D).visible = (ti <= tier)
	var h_halo: MeshInstance3D = handles.get("farm_hoard_halo")
	if h_halo != null:
		var hsc := 0.85 + float(tier) * 0.28 + sin(t_now * 4.0) * 0.08
		h_halo.scale = Vector3(hsc, hsc, hsc)
	var h_embers: GPUParticles3D = handles.get("farm_hoard_embers")
	if h_embers != null:
		var emit_h := (tier >= 1)
		h_embers.emitting = emit_h
		h_embers.visible = emit_h

	# Sync 8 Crop Plots
	var pnodes: Array = handles.get("farm_plot_nodes", [])
	for i in range(mini(pnodes.size(), GameState.farm_plots.size())):
		var pn: Dictionary = pnodes[i]
		var plot: Dictionary = GameState.farm_plots[i]
		var st := str(plot.get("state", "untilled"))
		var unlocked := bool(plot.get("unlocked", true)) and st != "locked"
		var charred := bool(plot.get("charred", false))

		var locked_mound: Node3D = pn["locked_mound"]
		locked_mound.visible = not unlocked

		var soil_mesh: MeshInstance3D = pn["soil_mesh"]
		soil_mesh.visible = unlocked and (st != "untilled")
		var char_k := 1 if charred else 0
		if int(pn["last_charred"]) != char_k:
			pn["last_charred"] = char_k
			var target_mat: Material = pn["char_mat"] if charred else pn["soil_mat"]
			soil_mesh.material_override = target_mat
			for ch in soil_mesh.get_children():
				if ch is MeshInstance3D:
					(ch as MeshInstance3D).material_override = target_mat
		var char_embers: GPUParticles3D = pn["char_embers"]
		var emit_c := unlocked and charred and (st != "untilled")
		char_embers.emitting = emit_c
		char_embers.visible = emit_c

		var crop_sprs: Array = pn["crop_sprs"]
		var ripe_halo: MeshInstance3D = pn["ripe_halo"]
		if unlocked and (st == "planted" or st == "ripe"):
			var cid := str(plot.get("crop_id", "turnip"))
			var crop := FarmCatalogScript.get_crop(cid)
			var gr := float(plot.get("growth", 0.0))
			var cname := str(crop.get("sprite", "prop_crop_turnip.png")) if (st == "ripe" or gr >= 0.55) else "prop_crop_sprout.png"
			var em := 0.14 if st == "ripe" else 0.0
			var ckey := "%s|%.2f" % [cname, em]
			var tex_c: Texture2D = assets.get_tex(cname)
			var need_apply := str(pn["last_crop_key"]) != ckey
			if need_apply:
				pn["last_crop_key"] = ckey
			var sc := 1.08 if st == "ripe" else lerpf(0.70, 0.96, gr)
			for ci in range(crop_sprs.size()):
				var cspr: Sprite3D = crop_sprs[ci]
				cspr.visible = true
				if need_apply:
					HD2DLib.apply_sprite3d_frame(cspr, tex_c, cname, em)
				var vsc := sc * (0.92 if ci == 1 else (0.88 if ci == 0 else 1.04))
				cspr.scale = Vector3(vsc, vsc, vsc)
			ripe_halo.visible = (st == "ripe")
		else:
			for cspr: Sprite3D in crop_sprs:
				cspr.visible = false
			ripe_halo.visible = false

		var crow_spr: Sprite3D = pn["crow_spr"]
		var has_crow := unlocked and bool(plot.get("has_crow", false))
		crow_spr.visible = has_crow
		if has_crow:
			var cf := int(t_now * 4.5) % 2
			if int(pn["last_crow_frame"]) != cf:
				pn["last_crow_frame"] = cf
				var cfn := "prop_farm_crow_%d.png" % cf
				HD2DLib.apply_sprite3d_frame(crow_spr, assets.get_tex(cfn), cfn, 0.0)
			crow_spr.position.y = 0.16 + absf(sin(t_now * 5.0)) * 0.12

	# Sync Pooled Livestock Sprite3Ds (only reapply texture when frame changes)
	var lpool: Array = handles.get("farm_livestock_pool", [])
	for li in range(lpool.size()):
		var lspr: Sprite3D = lpool[li]
		if li >= GameState.farm_livestock.size():
			lspr.visible = false
			continue
		var anim: Dictionary = GameState.farm_livestock[li]
		var akind := str(anim.get("kind", "chicken"))
		var info := FarmCatalogScript.get_livestock(akind)
		var frame_idx := int(t_now * 2.8 + float(li) * 0.7) % 2
		var fname := "%s_%d.png" % [str(info.get("sprite_prefix", "animal_chicken")), frame_idx]
		var ap2d := Vector2(anim.get("pos", Vector2.ZERO))
		lspr.visible = true
		lspr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if akind == "chicken" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		lspr.pixel_size = float(info.get("pixel_size", 0.052))
		lspr.flip_h = Vector2(anim.get("dir", Vector2.RIGHT)).x < 0.0
		lspr.position = DioramaBuilder.to_3d(ap2d, DioramaBuilder.ground_y_at(ap2d))
		if str(lspr.get_meta("_last_tex", "")) != fname:
			lspr.set_meta("_last_tex", fname)
			HD2DLib.apply_sprite3d_frame(lspr, assets.get_tex(fname), fname, 0.0)

	# Sync Phase 4 Medieval-Dragon Automation Contraptions
	_sync_automation_stations(handles, assets, t_now)


static func _make_pooled_metal_mat(col: Color, metallic: float, rough: float, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


static func _build_automation_stations(farm_root: Node3D, assets) -> Dictionary:
	# Pooled shared materials to keep draw/material overhead lean
	var copper_mat := _make_pooled_metal_mat(Color(0.84, 0.44, 0.22), 0.86, 0.24, Color(0.92, 0.42, 0.14), 0.08)
	var brass_mat := _make_pooled_metal_mat(Color(0.88, 0.72, 0.30), 0.84, 0.28)
	var iron_mat := _make_pooled_metal_mat(Color(0.24, 0.25, 0.29), 0.62, 0.52)
	var ember_mat := _make_pooled_metal_mat(Color(1.0, 0.48, 0.14), 0.05, 0.40, Color(1.0, 0.46, 0.12), 1.45)
	var rope_mat := _make_pooled_metal_mat(Color(0.68, 0.56, 0.36), 0.0, 0.90)

	# 1. Great Mill Waterwheel (rotates smoothly in millrace with splash motes)
	var wheel_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.WATERWHEEL_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.WATERWHEEL_POS))
	var wheel_root := Node3D.new()
	wheel_root.name = "AutoWaterwheelRoot"
	wheel_root.position = wheel_pos
	wheel_root.visible = false
	farm_root.add_child(wheel_root)

	# Stone weir flume & timber A-frame bearings
	var flume_base := HD2DLib.make_textured_box(Vector3(1.55, 0.22, 2.25), TEX_DIR + "tex_weir_stone.png", 0.75)
	flume_base.position = Vector3(0.0, 0.05, 0.0)
	flume_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wheel_root.add_child(flume_base)
	var race_water := HD2DLib.make_color_box(Vector3(1.22, 0.10, 2.15), Color(0.18, 0.44, 0.62), 0.18)
	race_water.position = Vector3(0.0, 0.15, 0.0)
	race_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wheel_root.add_child(race_water)
	for sx: float in [-0.72, 0.72]:
		var pier := HD2DLib.make_textured_box(Vector3(0.20, 1.48, 0.24), TEX_DIR + "tex_dark_timber.png", 0.8)
		pier.position = Vector3(sx, 0.74, 0.0)
		wheel_root.add_child(pier)
	var torque_shaft := HD2DLib.make_textured_cylinder(0.11, 0.11, 2.40, TEX_DIR + "tex_dark_timber.png", 0.8)
	torque_shaft.rotation_degrees.z = 90.0
	torque_shaft.position = Vector3(0.80, 1.24, 0.0)
	torque_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wheel_root.add_child(torque_shaft)

	var wheel_rotor := Node3D.new()
	wheel_rotor.position = Vector3(0.0, 1.24, 0.0)
	wheel_root.add_child(wheel_rotor)
	var hub := MeshInstance3D.new()
	hub.mesh = MeshBatcher.make_uv_cylinder_mesh(0.22, 0.22, 1.05, 1.0, 8)
	hub.material_override = iron_mat
	hub.rotation_degrees.z = 90.0
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wheel_rotor.add_child(hub)
	for si in range(4):
		var spoke := HD2DLib.make_textured_box(Vector3(0.88, 2.44, 0.14), TEX_DIR + "tex_dark_timber.png", 0.8)
		spoke.rotation_degrees.x = float(si) * 45.0
		spoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wheel_rotor.add_child(spoke)
	for pi in range(10):
		var ang := float(pi) * TAU / 10.0
		var paddle := HD2DLib.make_textured_box(Vector3(0.92, 0.14, 0.68), TEX_DIR + "tex_oak_planks.png", 0.8)
		paddle.position = Vector3(0.0, cos(ang) * 1.16, sin(ang) * 1.16)
		paddle.rotation.x = ang
		paddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wheel_rotor.add_child(paddle)

	var wheel_splash := HD2DLib.make_sea_spray_particles(Vector3(0.55, 0.16, 0.70), 14)
	wheel_splash.position = Vector3(0.0, 0.30, 0.65)
	wheel_root.add_child(wheel_splash)

	# 2. Dragon-Fired Copper Boiler Still (copper alembic + brass pipes + ember glow + steam)
	var boiler_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.BOILER_STILL_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.BOILER_STILL_POS))
	var boiler_root := Node3D.new()
	boiler_root.name = "AutoBoilerStillRoot"
	boiler_root.position = boiler_pos
	boiler_root.visible = false
	farm_root.add_child(boiler_root)

	var hearth := HD2DLib.make_textured_box(Vector3(1.55, 0.44, 1.25), TEX_DIR + "tex_weir_stone.png", 0.75)
	hearth.position = Vector3(0.0, 0.22, 0.0)
	boiler_root.add_child(hearth)
	var firebox := MeshInstance3D.new()
	var fb_box := BoxMesh.new()
	fb_box.size = Vector3(0.62, 0.28, 0.14)
	firebox.mesh = fb_box
	firebox.material_override = ember_mat
	firebox.position = Vector3(-0.22, 0.24, 0.60)
	firebox.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boiler_root.add_child(firebox)

	var vessel := MeshInstance3D.new()
	vessel.mesh = MeshBatcher.make_uv_cylinder_mesh(0.42, 0.48, 0.86, 1.0, 12)
	vessel.material_override = copper_mat
	vessel.position = Vector3(-0.22, 0.86, 0.0)
	boiler_root.add_child(vessel)
	var dome := MeshInstance3D.new()
	dome.mesh = MeshBatcher.make_uv_cylinder_mesh(0.18, 0.42, 0.36, 1.0, 12)
	dome.material_override = copper_mat
	dome.position = Vector3(-0.22, 1.46, 0.0)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boiler_root.add_child(dome)
	var neck := MeshInstance3D.new()
	var neck_m := BoxMesh.new()
	neck_m.size = Vector3(0.82, 0.10, 0.10)
	neck.mesh = neck_m
	neck.material_override = brass_mat
	neck.position = Vector3(0.20, 1.56, 0.0)
	neck.rotation_degrees.z = -18.0
	neck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boiler_root.add_child(neck)
	var down_pipe := MeshInstance3D.new()
	var dp_m := BoxMesh.new()
	dp_m.size = Vector3(0.09, 0.62, 0.09)
	down_pipe.mesh = dp_m
	down_pipe.material_override = brass_mat
	down_pipe.position = Vector3(0.56, 1.18, 0.0)
	down_pipe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boiler_root.add_child(down_pipe)
	var cond_vat := HD2DLib.make_textured_cylinder(0.28, 0.30, 0.66, TEX_DIR + "tex_oak_planks.png", 0.85)
	cond_vat.position = Vector3(0.56, 0.76, 0.0)
	cond_vat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boiler_root.add_child(cond_vat)

	var boiler_casks: Array[Node3D] = []
	for ci in range(4):
		var cpos := Vector3(-0.62 + float(ci % 2) * 0.42, 0.22 + float(ci / 2) * 0.34, 0.82)
		var cask := HD2DLib.make_textured_cylinder(0.16, 0.18, 0.34, TEX_DIR + "tex_oak_planks.png", 0.90)
		cask.position = cpos
		cask.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cask.visible = false
		boiler_root.add_child(cask)
		boiler_casks.append(cask)

	var boiler_halo := HD2DLib.make_soft_glow_halo(Vector3(-0.22, 0.34, 0.68), 0.70, Color(1.0, 0.56, 0.18), 0.28)
	boiler_root.add_child(boiler_halo)
	var boiler_steam := HD2DLib.make_smoke_particles(Vector3(0.16, 0.10, 0.16), 10)
	boiler_steam.position = Vector3(-0.22, 1.66, 0.0)
	boiler_root.add_child(boiler_steam)

	# 3. Overhead Rope-Pulley Conveyor (timber A-frames + catenary rope + gliding basket)
	var p_start: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.PULLEY_START_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.PULLEY_START_POS))
	var p_end: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.PULLEY_END_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.PULLEY_END_POS))
	var pulley_root := Node3D.new()
	pulley_root.name = "AutoPulleyConveyorRoot"
	pulley_root.visible = false
	farm_root.add_child(pulley_root)

	var pulley_wheels: Array[MeshInstance3D] = []
	var top_a := p_start + Vector3(0.0, 2.35, 0.0)
	var top_b := p_end + Vector3(0.0, 2.35, 0.0)
	for base_pt: Vector3 in [p_start, p_end]:
		var frame := Node3D.new()
		frame.position = base_pt
		pulley_root.add_child(frame)
		for leg_z: float in [-0.36, 0.36]:
			var leg := HD2DLib.make_textured_box(Vector3(0.14, 2.52, 0.14), TEX_DIR + "tex_dark_timber.png", 0.8)
			leg.position = Vector3(0.0, 1.22, leg_z)
			leg.rotation_degrees.x = -signf(leg_z) * 14.0
			frame.add_child(leg)
		var cap := HD2DLib.make_textured_box(Vector3(0.24, 0.14, 0.62), TEX_DIR + "tex_oak_planks.png", 0.85)
		cap.position = Vector3(0.0, 2.42, 0.0)
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame.add_child(cap)
		var pw := MeshInstance3D.new()
		pw.mesh = MeshBatcher.make_uv_cylinder_mesh(0.26, 0.26, 0.12, 1.0, 10)
		pw.material_override = brass_mat
		pw.position = Vector3(0.0, 2.32, 0.0)
		pw.rotation_degrees.x = 90.0
		pw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame.add_child(pw)
		pulley_wheels.append(pw)

	var span_vec := top_b - top_a
	var span_len := span_vec.length()
	var rope_mesh := MeshInstance3D.new()
	var r_box := BoxMesh.new()
	r_box.size = Vector3(0.06, 0.06, span_len)
	rope_mesh.mesh = r_box
	rope_mesh.material_override = rope_mat
	rope_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope_mesh.position = (top_a + top_b) * 0.5
	pulley_root.add_child(rope_mesh)
	rope_mesh.look_at(top_b, Vector3.UP)

	var basket := Node3D.new()
	basket.position = (top_a + top_b) * 0.5
	pulley_root.add_child(basket)
	var b_hanger := MeshInstance3D.new()
	var bh_m := BoxMesh.new()
	bh_m.size = Vector3(0.05, 0.58, 0.05)
	b_hanger.mesh = bh_m
	b_hanger.material_override = rope_mat
	b_hanger.position = Vector3(0.0, -0.29, 0.0)
	b_hanger.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	basket.add_child(b_hanger)
	var b_crate := HD2DLib.make_textured_box(Vector3(0.46, 0.34, 0.46), TEX_DIR + "tex_burlap_weave.png", 0.9, 0.85, Color(0.86, 0.72, 0.48))
	b_crate.position = Vector3(0.0, -0.68, 0.0)
	b_crate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	basket.add_child(b_crate)
	var b_crop := HD2DLib.make_color_box(Vector3(0.32, 0.14, 0.32), Color(0.76, 0.84, 0.34), 0.85)
	b_crop.position = Vector3(0.0, -0.48, 0.0)
	b_crop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	basket.add_child(b_crop)

	# 4. Lazy Hendrik NPC (lounging/tending beside the still with idle sway)
	var hendrik_pos: Vector3 = DioramaBuilder.to_3d(FarmCatalogScript.HENDRIK_POS, DioramaBuilder.ground_y_at(FarmCatalogScript.HENDRIK_POS))
	var hendrik_root := Node3D.new()
	hendrik_root.name = "AutoHendrikRoot"
	hendrik_root.position = hendrik_pos
	hendrik_root.visible = false
	farm_root.add_child(hendrik_root)

	var h_stool := HD2DLib.make_textured_cylinder(0.22, 0.24, 0.34, TEX_DIR + "tex_oak_planks.png", 0.85)
	h_stool.position = Vector3(0.36, 0.17, 0.12)
	h_stool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hendrik_root.add_child(h_stool)
	var h_jug := HD2DLib.make_textured_cylinder(0.09, 0.12, 0.22, TEX_DIR + "tex_burlap_weave.png", 1.0, 0.7, Color(0.76, 0.54, 0.36))
	h_jug.position = Vector3(0.36, 0.45, 0.12)
	h_jug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hendrik_root.add_child(h_jug)
	var hendrik_spr := HD2DLib.make_sprite3d(assets.get_tex("npc_city_apprentice_0.png"), "npc_city_apprentice_0.png", 0.056, true)
	hendrik_spr.set_meta("_last_tex", "npc_city_apprentice_0.png")
	hendrik_root.add_child(hendrik_spr)

	return {
		"auto_waterwheel_root": wheel_root,
		"auto_waterwheel_rotor": wheel_rotor,
		"auto_boiler_root": boiler_root,
		"auto_boiler_ember_mat": ember_mat,
		"auto_boiler_halo": boiler_halo,
		"auto_boiler_casks": boiler_casks,
		"auto_pulley_root": pulley_root,
		"auto_pulley_wheels": pulley_wheels,
		"auto_pulley_basket": basket,
		"auto_pulley_top_a": top_a,
		"auto_pulley_top_b": top_b,
		"auto_hendrik_root": hendrik_root,
		"auto_hendrik_spr": hendrik_spr,
	}


static func _sync_automation_stations(handles: Dictionary, assets, t_now: float) -> void:
	var summary := FarmMgrScript.get_automation_summary()
	var built: Dictionary = summary.get("built", {})

	var w_root: Node3D = handles.get("auto_waterwheel_root")
	if w_root != null:
		var wb := bool(built.get("great_waterwheel", false))
		w_root.visible = wb
		if wb:
			var rotor: Node3D = handles.get("auto_waterwheel_rotor")
			if rotor != null:
				rotor.rotation.x = t_now * 1.65

	var b_root: Node3D = handles.get("auto_boiler_root")
	if b_root != null:
		var bb := bool(built.get("copper_boiler_still", false))
		b_root.visible = bb
		if bb:
			var fired := bool(summary.get("boiler_dragon_fired", false))
			var emat: StandardMaterial3D = handles.get("auto_boiler_ember_mat")
			if emat != null:
				var pulse := 0.85 + 0.25 * sin(t_now * (7.0 if fired else 3.2))
				emat.emission_energy_multiplier = (2.4 if fired else 1.25) * pulse
			var bhalo: MeshInstance3D = handles.get("auto_boiler_halo")
			if bhalo != null:
				var hsc := (1.22 if fired else 0.85) + 0.08 * sin(t_now * 4.5)
				bhalo.scale = Vector3(hsc, hsc, hsc)
			var casks: Array = handles.get("auto_boiler_casks", [])
			var cask_cnt := int(summary.get("moonshine_casks", 0))
			for ci in range(casks.size()):
				(casks[ci] as Node3D).visible = cask_cnt > ci * 2

	var p_root: Node3D = handles.get("auto_pulley_root")
	if p_root != null:
		var pb := bool(built.get("rope_pulley_conveyor", false))
		p_root.visible = pb
		if pb:
			var speed := 0.55 if bool(built.get("great_waterwheel", false)) else 0.36
			var u := 0.5 - 0.5 * cos(t_now * speed)
			var top_a: Vector3 = handles.get("auto_pulley_top_a", Vector3.ZERO)
			var top_b: Vector3 = handles.get("auto_pulley_top_b", Vector3.ZERO)
			var basket: Node3D = handles.get("auto_pulley_basket")
			if basket != null:
				var sag := sin(u * PI) * 0.18
				basket.position = top_a.lerp(top_b, u) - Vector3(0.0, sag, 0.0)
				basket.rotation.z = sin(t_now * 2.4) * 0.05
			for pw: MeshInstance3D in handles.get("auto_pulley_wheels", []):
				pw.rotation.y = t_now * speed * 4.2

	var h_root: Node3D = handles.get("auto_hendrik_root")
	if h_root != null:
		var hb := bool(built.get("slacker_brewery_hand", false))
		h_root.visible = hb
		if hb:
			var hspr: Sprite3D = handles.get("auto_hendrik_spr")
			if hspr != null:
				var hframe := int(t_now * 1.4) % 2
				var htex := "npc_city_apprentice_%d.png" % hframe
				if str(hspr.get_meta("_last_tex", "")) != htex:
					hspr.set_meta("_last_tex", htex)
					HD2DLib.apply_sprite3d_frame(hspr, assets.get_tex(htex), htex, 0.0)
				hspr.rotation.z = sin(t_now * 1.8) * 0.035


static func draw_hd2d_prompts(stage, canvas: Node2D, font: Font, assets) -> void:
	if not GameState.post_leuven_flipped or stage.region == null or stage.region.player == null:
		return
	var ppos: Vector2 = stage.region.player.position
	var cmd_k := GameState.get_action_key_label("dragon_command")
	for plot: Dictionary in GameState.farm_plots:
		var pp := Vector2(plot["pos"])
		if ppos.distance_to(pp) <= 84.0:
			var msg := ""
			if bool(plot.get("has_crow", false)):
				msg = "[%s] Roast Crow & Char" % cmd_k
			elif str(plot.get("state", "")) in ["tilled", "planted"] and not bool(plot.get("charred", false)):
				msg = "[%s] Char-Fertilize (2x)" % cmd_k
			if msg != "":
				var sp = stage._project_world_pt(pp, 1.55)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, msg, font)
				return
	if FarmMgrScript.is_station_built("copper_boiler_still"):
		var bpos := FarmCatalogScript.BOILER_STILL_POS
		if ppos.distance_to(bpos) <= 96.0:
			var summary := FarmMgrScript.get_automation_summary()
			if not bool(summary.get("boiler_dragon_fired", false)):
				var sp_b = stage._project_world_pt(bpos, 1.75)
				if sp_b is Vector2:
					assets.draw_interact_bubble(canvas, sp_b, "[%s] Fire Copper Boiler Still" % cmd_k, font)
