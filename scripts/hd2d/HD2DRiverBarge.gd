class_name HD2DRiverBarge
extends RefCounted

## 3D HD-2D River Barge Piers, Continuous Borderland River Channels & Real-Time Sailing Barge.
## - Places moored 3D timber river-barges & brass quay bell-posts at all 6 bridge-free piers.
## - Builds continuous 3D water channels along the borderland stretches of RiverTravelSystem.RIVER_LEGS
##   so the barge always visibly sails across real flowing water between cities & countryside.
## - Renders the active sailing barge with Bargemaster Willem & foam wakes while the REAL Boy
##   physically hops onto and stands on the deck in real time!

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")
const Drawbridge3D := preload("res://scripts/hd2d/HD2DFlemishDrawbridge.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"

const CULL_DIST_M := 66.0
const CULL_DIST_SQ := CULL_DIST_M * CULL_DIST_M
const WAKE_POOL_COUNT := 14

static var _wake_tex: Texture2D = null


static func _get_wake_tex() -> Texture2D:
	if _wake_tex != null:
		return _wake_tex
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var d := Vector2((float(x) - half) / half, (float(y) - half) / half).length()
			var ring := exp(-pow((d - 0.72) / 0.16, 2.0))
			var core := clampf(1.0 - smoothstep(0.0, 0.55, d), 0.0, 1.0) * 0.45
			var a := clampf(ring + core, 0.0, 1.0) * (1.0 - smoothstep(0.88, 1.0, d))
			img.set_pixel(x, y, Color(0.92, 0.97, 1.0, a))
	_wake_tex = ImageTexture.create_from_image(img)
	return _wake_tex


static func _global_2d_to_3d(p2d: Vector2, y_val: float) -> Vector3:
	return Vector3(
		(p2d.x - Atlas.GLOBAL_3D_ORIGIN_2D.x) / Atlas.CANONICAL_PX_PER_M,
		y_val,
		(p2d.y - Atlas.GLOBAL_3D_ORIGIN_2D.y) / Atlas.CANONICAL_PX_PER_M
	)


static func _build_barge_mesh(parent: Node3D, assets) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)

	# Compact oak river-barge hull sized cleanly for canals & rivers (1.36m x 2.85m)
	var hull := HD2DLib.make_textured_box(Vector3(1.36, 0.42, 2.85), TEX_OAK, 0.80, 0.88, Color(0.76, 0.58, 0.40))
	hull.position = Vector3(0.0, 0.16, 0.0)
	root.add_child(hull)

	for sx: float in [-0.63, 0.63]:
		var gunwale := HD2DLib.make_textured_box(Vector3(0.10, 0.22, 2.82), TEX_TIMBER, 0.85, 0.88)
		gunwale.position = Vector3(sx, 0.44, 0.0)
		root.add_child(gunwale)
	var prow := HD2DLib.make_textured_box(Vector3(0.88, 0.34, 0.48), TEX_TIMBER, 0.85, 0.88)
	prow.position = Vector3(0.0, 0.25, 1.50)
	root.add_child(prow)
	var stern := HD2DLib.make_textured_box(Vector3(1.20, 0.32, 0.30), TEX_TIMBER, 0.85, 0.88)
	stern.position = Vector3(0.0, 0.32, -1.36)
	root.add_child(stern)

	# River-guild pennant mast mounted on a hinged pivot so it folds cleanly under city stone bridges
	var mast_pivot := Node3D.new()
	mast_pivot.position = Vector3(-0.36, 0.36, 0.52)
	root.add_child(mast_pivot)
	var mast := HD2DLib.make_textured_box(Vector3(0.09, 1.60, 0.09), TEX_TIMBER, 0.88, 0.86)
	mast.position = Vector3(0.0, 0.80, 0.0)
	mast_pivot.add_child(mast)
	var pennant := HD2DLib.make_color_box(Vector3(0.04, 0.28, 0.64), Color(0.20, 0.42, 0.72), 0.78)
	pennant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pennant.position = Vector3(0.0, 1.38, -0.32)
	mast_pivot.add_child(pennant)
	var trim := HD2DLib.make_color_box(Vector3(0.05, 0.07, 0.64), Color(0.92, 0.74, 0.26), 0.48)
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trim.position = Vector3(0.0, 1.38, -0.32)
	mast_pivot.add_child(trim)

	# Cargo cask at aft-left
	var cask := HD2DLib.make_textured_box(Vector3(0.50, 0.40, 0.48), TEX_OAK, 0.86, 0.86, Color(0.70, 0.52, 0.34))
	cask.position = Vector3(-0.28, 0.52, -0.78)
	root.add_child(cask)

	# Warm brass bow lantern
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.98, 0.80, 0.36)
	lmat.roughness = 0.28
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.76, 0.30)
	lmat.emission_energy_multiplier = 0.65
	var lant := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.15, 0.20, 0.15)
	lant.mesh = lb
	lant.material_override = lmat
	lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lant.position = Vector3(0.0, 0.68, 1.56)
	root.add_child(lant)

	# Bargemaster Willem at the stern rudder
	var skipper := Sprite3D.new()
	skipper.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	skipper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	skipper.shaded = true
	skipper.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	skipper.pixel_size = 0.044
	skipper.position = Vector3(0.24, 1.04, -0.96)
	if assets != null:
		skipper.texture = assets.get_tex("npc_shipmaster.png", "npc_city_sailor.png")
	root.add_child(skipper)

	return {
		"root": root,
		"lantern_mat": lmat,
		"pennant": pennant,
		"mast_pivot": mast_pivot,
		"skipper": skipper,
	}


static func _build_bell_post(parent: Node3D, pos3: Vector3) -> Node3D:
	var post := Node3D.new()
	post.position = pos3
	parent.add_child(post)

	var bollard := HD2DLib.make_textured_box(Vector3(0.24, 1.38, 0.24), TEX_TIMBER, 0.85, 0.88)
	bollard.position = Vector3(0.0, 0.69, 0.0)
	post.add_child(bollard)

	var arm := HD2DLib.make_textured_box(Vector3(0.58, 0.10, 0.12), TEX_OAK, 0.86, 0.86)
	arm.position = Vector3(0.22, 1.28, 0.0)
	post.add_child(arm)

	var bell := HD2DLib.make_color_box(Vector3(0.20, 0.24, 0.20), Color(0.88, 0.70, 0.24), 0.34, Color(0.55, 0.42, 0.12), 0.25, 0.72)
	bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bell.position = Vector3(0.42, 1.10, 0.0)
	post.add_child(bell)

	return post


static func _build_borderland_river_channels(parent: Node3D) -> void:
	# Only add borderland river ribbons where BorderlandConnectorLayer has no existing water
	# (C1, C2, C3, C6, C7 already have real sunken water planes), kept cleanly at water depth!
	var border_strips: Array[Dictionary] = [
		# C8/C9 Dijle-Meuse Borderland River Channel (Louvain South -> Meuse River)
		{"a": Vector2(14896.0, 5540.0),"b": Vector2(14896.0, 7220.0),"w": 152.0, "y": -0.82},
		{"a": Vector2(14860.0, 7192.0),"b": Vector2(18310.0, 7192.0),"w": 168.0, "y": -0.82},
	]
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.16, 0.38, 0.52, 0.88)
	wmat.roughness = 0.22
	wmat.metallic = 0.14
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for st: Dictionary in border_strips:
		var a2: Vector2 = st["a"]
		var b2: Vector2 = st["b"]
		var mid2: Vector2 = (a2 + b2) * 0.5
		var span_px: float = a2.distance_to(b2)
		var w_m: float = float(st["w"]) / Atlas.CANONICAL_PX_PER_M
		var l_m: float = span_px / Atlas.CANONICAL_PX_PER_M
		var pm := PlaneMesh.new()
		pm.size = Vector2(w_m, l_m)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = wmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = _global_2d_to_3d(mid2, float(st["y"]))
		var dir2: Vector2 = (b2 - a2).normalized()
		mi.rotation.y = atan2(dir2.x, dir2.y)
		parent.add_child(mi)


static func create_rig(parent: Node3D, assets) -> Dictionary:
	var root := Node3D.new()
	root.name = "HD2DRiverBarges"
	parent.add_child(root)

	_build_borderland_river_channels(root)

	var moored: Array[Dictionary] = []
	for i in range(RiverTravel.PIERS.size()):
		var p: Dictionary = RiverTravel.PIERS[i]
		var rid: String = String(p["rid"])
		var off: Vector2 = Atlas.get_region_offset(rid)
		var base_y: float = float(Atlas.get_region_meta(rid).get("base_elevation_m", 0.0))
		var wy: float = base_y + float(p["water_y_offset"])
		var dock_p3 := _global_2d_to_3d(off + Vector2(p["dock_local"]), wy)
		var pier_p3 := _global_2d_to_3d(off + Vector2(p["pier_local"]), base_y)
		var barge := _build_barge_mesh(root, assets)
		var broot: Node3D = barge["root"]
		broot.position = dock_p3
		var ddir: Vector2 = Vector2(p["depart_dir"])
		broot.rotation.y = atan2(ddir.x, ddir.y)

		var bell_post := _build_bell_post(root, pier_p3)
		moored.append({
			"rid": rid,
			"barge": barge,
			"bell_post": bell_post,
			"dock_p3": dock_p3,
			"water_y": wy,
			"phase": float(i) * 1.43,
		})

	# Active real-time sailing voyage barge (Boy stands visibly on its deck!)
	var voyage_barge := _build_barge_mesh(root, assets)
	(voyage_barge["root"] as Node3D).visible = false

	# Pooled foam wake sprites
	var wakes: Array[Dictionary] = []
	var wtex := _get_wake_tex()
	for wi in range(WAKE_POOL_COUNT):
		var spr := Sprite3D.new()
		spr.texture = wtex
		spr.axis = Vector3.AXIS_Y
		spr.pixel_size = 0.044
		spr.shaded = false
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.visible = false
		root.add_child(spr)
		wakes.append({"spr": spr, "active": false, "age": 0.0, "max_age": 0.95})

	return {
		"root": root,
		"moored": moored,
		"voyage_barge": voyage_barge,
		"wakes": wakes,
		"wake_cursor": 0,
		"wake_acc": 0.0,
	}


static func get_voyage_boy_pos_3d(t_now: float) -> Vector3:
	if not RiverTravel.is_voyage_active():
		return Vector3.INF
	var b2d: Vector2 = Vector2(RiverTravel.voyage["boy_global_2d"])
	var wy: float = float(RiverTravel.voyage["water_y"])
	var hop_h: float = float(RiverTravel.voyage.get("hop_height_m", 0.0))
	var phase: int = int(RiverTravel.voyage.get("phase", 0))
	var bob: float = sin(t_now * 4.0) * 0.055 if phase == RiverTravel.PHASE_SAILING else 0.0
	var deck_h: float = 0.42 + bob
	var vault_h: float = 0.0
	if phase == RiverTravel.PHASE_SAILING:
		var vs: Dictionary = RiverTravel.get_city_bridge_vault_state(b2d)
		vault_h = float(vs.get("vault_h", 0.0))
	return _global_2d_to_3d(b2d, wy + deck_h + hop_h + vault_h)


static func get_voyage_focus_3d() -> Vector3:
	if not RiverTravel.is_voyage_active():
		return Vector3.INF
	var g2d: Vector2 = Vector2(RiverTravel.voyage["cur_global_2d"])
	var wy: float = float(RiverTravel.voyage["water_y"])
	return _global_2d_to_3d(g2d, wy + 0.95)


static func sync_rig(
	rig: Dictionary,
	delta: float,
	t_now: float,
	cam_focus: Vector3
) -> void:
	if rig.is_empty():
		return
	var root: Node3D = rig.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return

	Drawbridge3D.sync_all(delta)

	var wc = GameState.world_clock
	var lantern_gain: float = wc.get_lantern_gain() if wc != null else 0.45
	var is_rain: bool = wc != null and wc.is_raining()
	var lglow: float = clampf(lantern_gain * 2.1 + (0.65 if is_rain else 0.0), 0.25, 2.3)

	var sailing: bool = RiverTravel.is_voyage_active()
	var orig_rid: String = String(RiverTravel.voyage.get("origin_rid", ""))
	var dest_rid: String = String(RiverTravel.voyage.get("dest_rid", ""))
	var voyage_p3: Vector3 = Vector3.INF
	if sailing:
		voyage_p3 = _global_2d_to_3d(Vector2(RiverTravel.voyage["cur_global_2d"]), float(RiverTravel.voyage["water_y"]))

	# 1. Animate moored barges & quay bell-posts
	for m: Dictionary in rig.get("moored", []):
		var dp3: Vector3 = m["dock_p3"]
		var dcx := dp3.x - cam_focus.x
		var dcz := dp3.z - cam_focus.z
		var near_cam: bool = (dcx * dcx + dcz * dcz) <= CULL_DIST_SQ
		var b: Dictionary = m["barge"]
		var broot: Node3D = b["root"]
		var bpost: Node3D = m["bell_post"]
		bpost.visible = near_cam
		var near_voyage: bool = sailing and voyage_p3.is_finite() and (Vector2(dp3.x - voyage_p3.x, dp3.z - voyage_p3.z).length_squared() <= 81.0)
		var hide_for_voyage: bool = sailing and (String(m["rid"]) == orig_rid or String(m["rid"]) == dest_rid or near_voyage)
		broot.visible = near_cam and not hide_for_voyage
		if not broot.visible:
			continue
		var ph: float = float(m["phase"])
		broot.position = Vector3(dp3.x, float(m["water_y"]) + sin(t_now * 2.1 + ph) * 0.05, dp3.z)
		broot.rotation.z = sin(t_now * 1.6 + ph) * 0.032
		(b["lantern_mat"] as StandardMaterial3D).emission_energy_multiplier = lglow * (0.90 + 0.10 * sin(t_now * 6.0 + ph))
		(b["pennant"] as Node3D).rotation.y = sin(t_now * 3.8 + ph) * 0.22

	# 2. Animate active sailing voyage barge & stern foam wakes
	var vb: Dictionary = rig.get("voyage_barge", {})
	var vroot: Node3D = vb.get("root") as Node3D
	if vroot != null:
		vroot.visible = sailing
		if sailing:
			var g2d: Vector2 = Vector2(RiverTravel.voyage["cur_global_2d"])
			var dir2: Vector2 = Vector2(RiverTravel.voyage["dir_2d"])
			var wy: float = float(RiverTravel.voyage["water_y"])
			var vp3 := _global_2d_to_3d(g2d, wy + sin(t_now * 4.0) * 0.055)
			vroot.position = vp3
			vroot.rotation.y = atan2(dir2.x, dir2.y)
			vroot.rotation.z = sin(t_now * 3.2) * 0.042
			(vb["lantern_mat"] as StandardMaterial3D).emission_energy_multiplier = lglow
			(vb["pennant"] as Node3D).rotation.y = sin(t_now * 6.5) * 0.28
			var vs: Dictionary = RiverTravel.get_city_bridge_vault_state(g2d)
			var mfold: float = float(vs.get("mast_fold", 0.0))
			var mpiv = vb.get("mast_pivot")
			if mpiv is Node3D:
				(mpiv as Node3D).rotation.x = -mfold * 1.32
			var skip = vb.get("skipper")
			if skip is Sprite3D:
				# Bargemaster Willem ducks smoothly under city stone bridge arches
				(skip as Sprite3D).position.y = lerpf(1.04, 0.72, mfold)
				(skip as Sprite3D).scale.y = lerpf(1.0, 0.76, mfold)

			if int(RiverTravel.voyage.get("phase", 0)) == RiverTravel.PHASE_SAILING:
				var wacc: float = float(rig.get("wake_acc", 0.0)) + delta
				if wacc >= 0.09:
					wacc = 0.0
					var wakes: Array = rig.get("wakes", [])
					var wi: int = int(rig.get("wake_cursor", 0)) % wakes.size()
					rig["wake_cursor"] = (wi + 1) % wakes.size()
					var wk: Dictionary = wakes[wi]
					wk["active"] = true
					wk["age"] = 0.0
					var stern_off := Vector3(-dir2.x, 0.0, -dir2.y).normalized() * 1.52
					var wspr: Sprite3D = wk["spr"]
					wspr.position = Vector3(vp3.x + stern_off.x, wy + 0.04, vp3.z + stern_off.z)
					wspr.scale = Vector3.ONE * 0.58
					wspr.modulate = Color(0.92, 0.98, 1.0, 0.78)
					wspr.visible = true
				rig["wake_acc"] = wacc

	# 3. Step trailing wake foam
	for wk: Dictionary in rig.get("wakes", []):
		if not bool(wk["active"]):
			continue
		var age: float = float(wk["age"]) + delta
		var max_age: float = float(wk["max_age"])
		var spr: Sprite3D = wk["spr"]
		if age >= max_age:
			wk["active"] = false
			spr.visible = false
		else:
			wk["age"] = age
			var frac: float = age / max_age
			var sc := 0.58 + frac * 1.55
			spr.scale = Vector3(sc, sc, sc)
			spr.modulate.a = (1.0 - frac) * 0.75
