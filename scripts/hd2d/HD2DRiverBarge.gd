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
const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"

const CULL_DIST_M := 66.0
const CULL_DIST_SQ := CULL_DIST_M * CULL_DIST_M
const WAKE_POOL_COUNT := 18

static var _wake_tex: Texture2D = null
static var _barge_oak_mesh: ArrayMesh = null
static var _barge_timber_mesh: ArrayMesh = null
static var _bell_post_timber_mesh: ArrayMesh = null
static var _bell_post_accent_mesh: ArrayMesh = null
static var _bell_post_accent_mat: StandardMaterial3D = null
static var _lantern_box_mesh: BoxMesh = null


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


static func _append_vcol_box(st: SurfaceTool, xf: Transform3D, sz: Vector3, col: Color) -> void:
	var bm: ArrayMesh = HD2DLib.MeshBatcher.make_uv_box_mesh(sz, 0.5)
	var arrays: Array = bm.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n_mat: Basis = xf.basis.inverse().transposed()
	for idx: int in indices:
		st.set_color(col)
		if idx < norms.size():
			st.set_normal((n_mat * norms[idx]).normalized())
		st.add_vertex(xf * verts[idx])


static func _ensure_cached_barge_meshes() -> void:
	if _barge_oak_mesh != null:
		return
	var st_oak := SurfaceTool.new()
	st_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Compact oak river-barge hull + cross-thwart deck ribs + aft cargo cask (1 draw call!)
	st_oak.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.36, 0.42, 2.85), 0.80), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.16, 0.0)))
	for rz: float in [-0.72, 0.0, 0.72]:
		st_oak.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.18, 0.06, 0.14), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.39, rz)))
	st_oak.append_from(HD2DLib.MeshBatcher.make_uv_cylinder_mesh(0.22, 0.25, 0.46, 0.84, 8), 0, Transform3D(Basis.IDENTITY, Vector3(-0.30, 0.56, -0.78)))
	_barge_oak_mesh = st_oak.commit()

	var st_tim := SurfaceTool.new()
	st_tim.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-0.63, 0.63]:
		st_tim.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.10, 0.22, 2.82), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(sx, 0.44, 0.0)))
	st_tim.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.88, 0.34, 0.48), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 1.50)))
	st_tim.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(1.20, 0.32, 0.30), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.32, -1.36)))
	# Stern tiller beam & bow mooring bitt
	st_tim.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.08, 0.12, 0.56), 0.86), 0, Transform3D(Basis.IDENTITY, Vector3(0.10, 0.54, -1.24)))
	st_tim.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.14, 0.26, 0.14), 0.86), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.50, 1.38)))
	_barge_timber_mesh = st_tim.commit()

	# Batched River-Guild Pier Post static geometry (gallows bollard, arm, mooring cleat)
	var st_pt := SurfaceTool.new()
	st_pt.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_pt.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.24, 1.68, 0.24), 0.85), 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.84, 0.0)))
	st_pt.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.68, 0.10, 0.12), 0.86), 0, Transform3D(Basis.IDENTITY, Vector3(0.26, 1.54, 0.0)))
	st_pt.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.36, 0.10, 0.12), 0.86), 0, Transform3D(Basis.IDENTITY, Vector3(-0.22, 1.38, 0.0)))
	st_pt.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(Vector3(0.26, 0.54, 0.26), 0.86), 0, Transform3D(Basis.IDENTITY, Vector3(-0.48, 0.27, 0.0)))
	_bell_post_timber_mesh = st_pt.commit()

	var st_pa := SurfaceTool.new()
	st_pa.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Gleaming brass quay bell + River-Guild blue-and-gold pennant plaque + coiled hemp hawser
	_append_vcol_box(st_pa, Transform3D(Basis.IDENTITY, Vector3(0.48, 1.34, 0.0)), Vector3(0.22, 0.26, 0.22), Color(0.88, 0.70, 0.24))
	_append_vcol_box(st_pa, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.12, 0.15)), Vector3(0.30, 0.36, 0.05), Color(0.20, 0.42, 0.72))
	_append_vcol_box(st_pa, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.12, 0.16)), Vector3(0.30, 0.08, 0.05), Color(0.92, 0.74, 0.26))
	_append_vcol_box(st_pa, Transform3D(Basis.IDENTITY, Vector3(-0.48, 0.18, 0.0)), Vector3(0.38, 0.14, 0.38), Color(0.68, 0.56, 0.36))
	_bell_post_accent_mesh = st_pa.commit()

	_bell_post_accent_mat = StandardMaterial3D.new()
	_bell_post_accent_mat.vertex_color_use_as_albedo = true
	_bell_post_accent_mat.vertex_color_is_srgb = true
	_bell_post_accent_mat.roughness = 0.46
	_bell_post_accent_mat.metallic = 0.38

	_lantern_box_mesh = BoxMesh.new()
	_lantern_box_mesh.size = Vector3(0.15, 0.20, 0.15)


static func _build_barge_mesh(parent: Node3D, assets) -> Dictionary:
	_ensure_cached_barge_meshes()
	var root := Node3D.new()
	parent.add_child(root)

	# 2 batched static hull meshes instead of 7 individual boxes!
	var hull_mi := MeshInstance3D.new()
	hull_mi.mesh = _barge_oak_mesh
	hull_mi.material_override = HD2DLib.make_surface_material(TEX_OAK, 0.80, 0.88, Color(0.78, 0.60, 0.42), false)
	hull_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(hull_mi)

	var tim_mi := MeshInstance3D.new()
	tim_mi.mesh = _barge_timber_mesh
	tim_mi.material_override = HD2DLib.make_surface_material(TEX_TIMBER, 0.85, 0.88, Color(0.84, 0.76, 0.68), false)
	tim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(tim_mi)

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

	# Warm brass bow lantern
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.98, 0.80, 0.36)
	lmat.roughness = 0.28
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.76, 0.30)
	lmat.emission_energy_multiplier = 0.65
	var lant := MeshInstance3D.new()
	lant.mesh = _lantern_box_mesh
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


static func _build_bell_post(parent: Node3D, pos3: Vector3) -> Dictionary:
	_ensure_cached_barge_meshes()
	var post := Node3D.new()
	post.position = pos3
	parent.add_child(post)

	var tim := MeshInstance3D.new()
	tim.mesh = _bell_post_timber_mesh
	tim.material_override = HD2DLib.make_surface_material(TEX_TIMBER, 0.85, 0.88, Color(0.84, 0.76, 0.66), false)
	tim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	post.add_child(tim)

	var acc := MeshInstance3D.new()
	acc.mesh = _bell_post_accent_mesh
	acc.material_override = _bell_post_accent_mat
	acc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post.add_child(acc)

	# Warm dusk River-Guild pier lantern hanging from left bracket
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.98, 0.82, 0.38)
	lmat.roughness = 0.28
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.74, 0.28)
	lmat.emission_energy_multiplier = 0.65
	var lant := MeshInstance3D.new()
	lant.mesh = _lantern_box_mesh
	lant.material_override = lmat
	lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lant.position = Vector3(-0.34, 1.24, 0.0)
	post.add_child(lant)

	return {"root": post, "lantern_mat": lmat}


static func _append_sloped_water_strip(st: SurfaceTool, rect2d: Rect2, y_a: float, y_b: float, slope_along_x: bool) -> void:
	var y00: float = y_a
	var y10: float = y_b if slope_along_x else y_a
	var y01: float = y_a if slope_along_x else y_b
	var y11: float = y_b
	var p00: Vector3 = _global_2d_to_3d(Vector2(rect2d.position.x, rect2d.position.y), y00)
	var p10: Vector3 = _global_2d_to_3d(Vector2(rect2d.end.x, rect2d.position.y), y10)
	var p01: Vector3 = _global_2d_to_3d(Vector2(rect2d.position.x, rect2d.end.y), y01)
	var p11: Vector3 = _global_2d_to_3d(Vector2(rect2d.end.x, rect2d.end.y), y11)
	var up := Vector3.UP
	st.set_normal(up)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p00)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(p10)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p11)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p00)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(p11)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(p01)


static func _build_borderland_river_channels(parent: Node3D) -> void:
	# Batched HD-2D shader water channels strictly inside C8 & C9 borderland seams (never overlapping
	# Old Heverlee's dry interior) matching RiverTravelSystem elevations + stone bank curbs!
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	# C8 South Louvain -> Old Heverlee rim (sloping cleanly from Louvain's 0.60m up to C8's 1.68m)
	_append_sloped_water_strip(wst, Rect2(14820.0, 5520.0, 152.0, 360.0), 0.60, 1.68, false)
	# C9 Old Heverlee east rim -> Meuse Crossroads (sloping cleanly from 1.75m up to Meuse's 2.85m)
	_append_sloped_water_strip(wst, Rect2(16550.0, 7108.0, 720.0, 168.0), 1.75, 2.85, true)

	var sample_wp: MeshInstance3D = HD2DLib.make_water_plane(
		Vector2(4.0, 4.0),
		Color(0.10, 0.24, 0.34),
		Color(0.20, 0.42, 0.52),
		Color(0.76, 0.86, 0.88)
	)
	var water_mat: Material = sample_wp.material_override
	sample_wp.free()

	var wmi := MeshInstance3D.new()
	wmi.name = "BorderlandRiverWaterChannels"
	wmi.mesh = wst.commit()
	wmi.material_override = water_mat
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(wmi)

	# Batched stone bank curbs along the C8 & C9 borderland river reaches
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bank_r: Rect2 in [
		Rect2(14806.0, 5520.0, 16.0, 360.0),
		Rect2(14970.0, 5520.0, 16.0, 360.0),
	]:
		var sz := Vector3(bank_r.size.x / Atlas.CANONICAL_PX_PER_M, 1.15, bank_r.size.y / Atlas.CANONICAL_PX_PER_M)
		bst.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(sz, 0.72), 0, Transform3D(Basis.IDENTITY, _global_2d_to_3d(bank_r.get_center(), 1.25)))
	for bank_r2: Rect2 in [
		Rect2(16550.0, 7094.0, 720.0, 16.0),
		Rect2(16550.0, 7274.0, 720.0, 16.0),
	]:
		var sz2 := Vector3(bank_r2.size.x / Atlas.CANONICAL_PX_PER_M, 1.35, bank_r2.size.y / Atlas.CANONICAL_PX_PER_M)
		bst.append_from(HD2DLib.MeshBatcher.make_uv_box_mesh(sz2, 0.72), 0, Transform3D(Basis.IDENTITY, _global_2d_to_3d(bank_r2.get_center(), 2.25)))
	var bmi := MeshInstance3D.new()
	bmi.name = "BorderlandRiverBankCurbs"
	bmi.mesh = bst.commit()
	bmi.material_override = HD2DLib.make_surface_material(TEX_STONE, 0.72, 0.90, Color(0.80, 0.80, 0.78), false)
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(bmi)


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

		var bell_post_d := _build_bell_post(root, pier_p3)
		moored.append({
			"rid": rid,
			"barge": barge,
			"bell_post": bell_post_d["root"],
			"pier_lantern_mat": bell_post_d["lantern_mat"],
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
		var ph: float = float(m["phase"])
		if near_cam and m.has("pier_lantern_mat"):
			(m["pier_lantern_mat"] as StandardMaterial3D).emission_energy_multiplier = lglow * (0.90 + 0.10 * sin(t_now * 5.4 + ph))
		var near_voyage: bool = sailing and voyage_p3.is_finite() and (Vector2(dp3.x - voyage_p3.x, dp3.z - voyage_p3.z).length_squared() <= 81.0)
		var hide_for_voyage: bool = sailing and (String(m["rid"]) == orig_rid or String(m["rid"]) == dest_rid or near_voyage)
		broot.visible = near_cam and not hide_for_voyage
		if not broot.visible:
			continue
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
			var is_boost: bool = Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE)
			vroot.position = vp3
			vroot.rotation.y = atan2(dir2.x, dir2.y)
			vroot.rotation.z = sin(t_now * 3.2) * 0.042
			vroot.rotation.x = (-0.055 if is_boost else -0.018) + sin(t_now * 4.6) * 0.014
			(vb["lantern_mat"] as StandardMaterial3D).emission_energy_multiplier = lglow
			(vb["pennant"] as Node3D).rotation.y = sin(t_now * (9.5 if is_boost else 6.5)) * 0.28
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
				if wacc >= (0.065 if is_boost else 0.09):
					wacc = 0.0
					var wakes: Array = rig.get("wakes", [])
					var fwd_xz := Vector3(dir2.x, 0.0, dir2.y).normalized()
					var side_xz := Vector3(-fwd_xz.z, 0.0, fwd_xz.x)
					var wi: int = int(rig.get("wake_cursor", 0)) % wakes.size()
					var side_sign: float = 1.0 if (wi % 2 == 0) else -1.0
					rig["wake_cursor"] = (wi + 1) % wakes.size()
					var wk: Dictionary = wakes[wi]
					wk["active"] = true
					wk["age"] = 0.0
					var stern_off := -fwd_xz * 1.48 + side_xz * (side_sign * 0.36)
					var wspr: Sprite3D = wk["spr"]
					wspr.position = Vector3(vp3.x + stern_off.x, wy + 0.04, vp3.z + stern_off.z)
					wspr.scale = Vector3.ONE * (0.66 if is_boost else 0.56)
					wspr.modulate = Color(0.92, 0.98, 1.0, 0.80)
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
