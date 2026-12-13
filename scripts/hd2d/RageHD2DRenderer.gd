extends RefCounted

## Pure HD-2D 3D renderer for `RageRuntimeBridge` snapshots:
## - 6-part camera-space jointed Euphoria pixel puppets (leg_l/leg_r split) + landing dust
## - Delegates 14-part articulated Draft Horse, spoked breakable wagons, 3D reins,
##   and 32-slot DetachedPart pool to RageCartBuilder3D.gd
## - Shared-material multi-stage destructible stalls/crates/fences/kegs w/ ground wreckage
## - Batched 96-instance MultiMeshInstance3D wood/ember splinters (1 draw call)
## - Batched 72-instance MultiMeshInstance3D coastal rain streaks (1 draw call)
## - 8-slot Dynamic Random Encounter Actor Sprite3D pool synced from RageRuntimeBridge

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const CartBuilder := preload("res://scripts/hd2d/RageCartBuilder3D.gd")
const HorseMount3D := preload("res://scripts/hd2d/RageHorseMount3D.gd")

const MAX_PUPPET_SLOTS := 16
const MAX_VEH_SLOTS := 6
const MAX_PROP_SLOTS := 24
const MAX_SPLINTER_SLOTS := 96
const MAX_FIRE_SLOTS := 16
const MAX_RAIN_SLOTS := 72
const MAX_ENC_ACTOR_SLOTS := 8

const SPLINTER_COLORS: Array[Color] = [
	Color(0.52, 0.34, 0.18),
	Color(0.64, 0.47, 0.27),
	Color(0.36, 0.23, 0.13),
	Color(0.84, 0.78, 0.66),
	Color(0.95, 0.46, 0.14),
]

static var _atlas_cache: Dictionary = {}
static var _limb_mat_cache: Dictionary = {}
static var _prop_res_cache: Dictionary = {}


static func _ensure_prop_res_cache() -> Dictionary:
	if not _prop_res_cache.is_empty():
		return _prop_res_cache
	var oak_ref := HD2DLib.make_textured_box(Vector3(0.55, 0.52, 0.55), "res://assets/hd2d/textures/tex_oak_planks.png", 0.9, 0.85)
	var oak_wreck_ref := HD2DLib.make_textured_box(Vector3(0.95, 0.08, 0.26), "res://assets/hd2d/textures/tex_oak_planks.png", 0.9, 0.90, Color(0.76, 0.68, 0.58))
	var keg_ref := HD2DLib.make_textured_cylinder(0.22, 0.24, 0.56, "res://assets/hd2d/textures/tex_oak_planks.png", 1.0, 0.84, Color(0.95, 0.48, 0.36))
	var make_mat := func(col: Color, rough: float = 0.88, metal: float = 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		return m
	var make_box := func(sz: Vector3) -> BoxMesh:
		var bm := BoxMesh.new()
		bm.size = sz
		return bm
	_prop_res_cache = {
		"mat_oak": oak_ref.material_override,
		"mat_oak_wreck": oak_wreck_ref.material_override,
		"mat_keg": keg_ref.material_override,
		"mat_post": make_mat.call(Color(0.36, 0.23, 0.12), 0.86),
		"mat_awning_r": make_mat.call(Color(0.78, 0.22, 0.18), 0.88),
		"mat_awning_w": make_mat.call(Color(0.92, 0.86, 0.72), 0.88),
		"mat_fence_post": make_mat.call(Color(0.40, 0.26, 0.14), 0.88),
		"mat_fence_rail": make_mat.call(Color(0.52, 0.35, 0.18), 0.88),
		"mat_iron": make_mat.call(Color(0.18, 0.18, 0.20), 0.45, 0.55),
		"mat_scrap": make_mat.call(Color(0.82, 0.74, 0.62), 0.94),
		"mat_scorch": make_mat.call(Color(0.12, 0.10, 0.10), 0.96),
		"mat_stave": make_mat.call(Color(0.24, 0.16, 0.10), 0.90),
		"m_crate": oak_ref.mesh,
		"m_keg": keg_ref.mesh,
		"m_stall_counter": make_box.call(Vector3(1.15, 0.48, 0.62)),
		"m_stall_post": make_box.call(Vector3(0.07, 1.05, 0.07)),
		"m_stall_stripe": make_box.call(Vector3(0.24, 0.08, 0.78)),
		"m_fence_post": make_box.call(Vector3(0.10, 0.66, 0.10)),
		"m_fence_rail": make_box.call(Vector3(0.92, 0.09, 0.07)),
		"m_keg_band": make_box.call(Vector3(0.46, 0.05, 0.46)),
		"m_stall_w_plank": oak_wreck_ref.mesh,
		"m_stall_w_post": make_box.call(Vector3(0.08, 0.52, 0.08)),
		"m_stall_w_scrap": make_box.call(Vector3(0.46, 0.03, 0.36)),
		"m_crate_w_slat": make_box.call(Vector3(0.48, 0.05, 0.14)),
		"m_fence_w_stump": make_box.call(Vector3(0.10, 0.24, 0.10)),
		"m_fence_w_rail": make_box.call(Vector3(0.86, 0.08, 0.07)),
		"m_keg_w_scorch": make_box.call(Vector3(0.62, 0.02, 0.62)),
		"m_keg_w_stave": make_box.call(Vector3(0.40, 0.04, 0.10)),
	}
	oak_ref.free()
	oak_wreck_ref.free()
	keg_ref.free()
	return _prop_res_cache


static func _make_shared_mi(mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	return mi


static func build_rig(world_3d: Node3D, assets) -> Dictionary:
	var root := Node3D.new()
	root.name = "RageHD2DRoot"
	world_3d.add_child(root)

	# 1. 6-Part Jointed Euphoria Pixel Puppet Pool + Cobble Impact Dust
	var puppets: Array[Dictionary] = []
	var fb_tex: Texture2D = assets.get_tex("npc_guard_0.png") if assets != null else null
	var impact_mesh := SphereMesh.new()
	impact_mesh.radius = 0.24
	impact_mesh.height = 0.14
	var impact_mat := StandardMaterial3D.new()
	impact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	impact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	impact_mat.albedo_color = Color(0.68, 0.60, 0.48, 0.34)
	var limb_offsets := {
		"leg_l": Vector3(0.0, -0.14, 0.015),
		"leg_r": Vector3(0.0, -0.14, -0.015),
		"torso": Vector3(0.0, 0.0, 0.0),
		"head": Vector3(0.0, 0.16, 0.01),
		"arm_l": Vector3(0.0, -0.11, 0.02),
		"arm_r": Vector3(0.0, -0.11, -0.02),
	}
	var puppets_group := Node3D.new()
	puppets_group.name = "PuppetsPool"
	root.add_child(puppets_group)
	for _pi in range(MAX_PUPPET_SLOTS):
		var p_root := Node3D.new()
		p_root.visible = false
		puppets_group.add_child(p_root)
		var shadow := HD2DLib.make_contact_shadow(0.36, 0.22, 0.50, 0.03)
		p_root.add_child(shadow)
		var dust := MeshInstance3D.new()
		dust.mesh = impact_mesh
		dust.material_override = impact_mat
		dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dust.visible = false
		p_root.add_child(dust)
		var limbs := {}
		for part: String in ["leg_l", "leg_r", "torso", "head", "arm_l", "arm_r"]:
			var holder := Node3D.new()
			p_root.add_child(holder)
			var spr := Sprite3D.new()
			spr.pixel_size = 0.050
			spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			spr.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			spr.position = limb_offsets[part]
			holder.add_child(spr)
			limbs[part] = {"holder": holder, "spr": spr}
		puppets.append({"root": p_root, "shadow": shadow, "dust": dust, "limbs": limbs, "tex": fb_tex})

	# 2. Multi-Part Breakable 3D Horse-Carts, Canal Barges & Detached Part Pool
	var vehicles: Array[Dictionary] = []
	var veh_group := Node3D.new()
	veh_group.name = "VehiclesPool"
	root.add_child(veh_group)
	for _vi in range(MAX_VEH_SLOTS):
		vehicles.append(CartBuilder.build_vehicle_slot(veh_group))
	var detached_group := Node3D.new()
	detached_group.name = "DetachedPartsPool"
	root.add_child(detached_group)
	var detached_pool := CartBuilder.build_detached_pool(detached_group, 32)

	# 3. Sculpted 3D Destructibles + Persistent Broken Ground Wreckage (shared meshes/materials!)
	var res := _ensure_prop_res_cache()
	var props: Array[Dictionary] = []
	var props_group := Node3D.new()
	props_group.name = "DestructiblesPool"
	root.add_child(props_group)
	for _di in range(MAX_PROP_SLOTS):
		var d_root := Node3D.new()
		d_root.visible = false
		props_group.add_child(d_root)
		var stall := _make_stall_3d(d_root, res)
		var crate := _make_shared_mi(res["m_crate"], res["mat_oak"], Vector3(0.0, 0.26, 0.0))
		d_root.add_child(crate)
		var fence := _make_fence_3d(d_root, res)
		var keg := _make_keg_3d(d_root, res)
		var stall_wreck := _make_stall_wreck_3d(d_root, res)
		var crate_wreck := _make_crate_wreck_3d(d_root, res)
		var fence_wreck := _make_fence_wreck_3d(d_root, res)
		var keg_wreck := _make_keg_wreck_3d(d_root, res)
		props.append({
			"root": d_root,
			"stall": stall, "crate": crate, "fence": fence, "keg": keg,
			"stall_wreck": stall_wreck, "crate_wreck": crate_wreck, "fence_wreck": fence_wreck, "keg_wreck": keg_wreck,
		})

	# 4. Batched 96-Instance MultiMesh Wood & Scorch Splinters (replaces 96 MeshInstance3Ds!)
	var splinter_mm := MultiMesh.new()
	splinter_mm.transform_format = MultiMesh.TRANSFORM_3D
	splinter_mm.use_colors = true
	splinter_mm.instance_count = MAX_SPLINTER_SLOTS
	splinter_mm.visible_instance_count = 0
	var splinter_box := BoxMesh.new()
	splinter_box.size = Vector3(0.26, 0.032, 0.068)
	splinter_mm.mesh = splinter_box
	var splinter_mat := StandardMaterial3D.new()
	splinter_mat.vertex_color_use_as_albedo = true
	splinter_mat.roughness = 0.86
	var splinter_mmi := MultiMeshInstance3D.new()
	splinter_mmi.name = "SplinterMultiMesh"
	splinter_mmi.multimesh = splinter_mm
	splinter_mmi.material_override = splinter_mat
	splinter_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splinter_mmi.visible = false
	root.add_child(splinter_mmi)

	# 5. 16-Slot Live FirePool (soft char decal + layered orange/crimson flame tongues + rain-steam)
	var fires: Array[Dictionary] = []
	var fires_group := Node3D.new()
	fires_group.name = "FiresPool"
	root.add_child(fires_group)
	var f_char_m := CylinderMesh.new()
	f_char_m.top_radius = 0.46
	f_char_m.bottom_radius = 0.48
	f_char_m.height = 0.015
	var f_char_mat := StandardMaterial3D.new()
	f_char_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_char_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_char_mat.albedo_color = Color(0.12, 0.08, 0.07, 0.34)
	var f_outer_m := CylinderMesh.new()
	f_outer_m.top_radius = 0.01
	f_outer_m.bottom_radius = 0.24
	f_outer_m.height = 0.52
	var f_outer_mat := StandardMaterial3D.new()
	f_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_outer_mat.emission_enabled = true
	f_outer_mat.emission = Color(0.98, 0.28, 0.06)
	f_outer_mat.emission_energy_multiplier = 2.2
	f_outer_mat.albedo_color = Color(0.96, 0.32, 0.08, 0.78)
	var f_core_m := CylinderMesh.new()
	f_core_m.top_radius = 0.01
	f_core_m.bottom_radius = 0.13
	f_core_m.height = 0.40
	var f_core_mat := StandardMaterial3D.new()
	f_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_core_mat.emission_enabled = true
	f_core_mat.emission = Color(1.0, 0.62, 0.14)
	f_core_mat.emission_energy_multiplier = 2.6
	f_core_mat.albedo_color = Color(1.0, 0.72, 0.22)
	var f_steam_m := SphereMesh.new()
	f_steam_m.radius = 0.16
	f_steam_m.height = 0.22
	var f_steam_mat := StandardMaterial3D.new()
	f_steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_steam_mat.albedo_color = Color(0.84, 0.88, 0.92, 0.36)
	for _fi in range(MAX_FIRE_SLOTS):
		var f_root := Node3D.new()
		f_root.visible = false
		fires_group.add_child(f_root)
		var cmi := MeshInstance3D.new()
		cmi.mesh = f_char_m
		cmi.material_override = f_char_mat
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cmi.position = Vector3(0.0, 0.015, 0.0)
		f_root.add_child(cmi)
		var emi := Node3D.new()
		f_root.add_child(emi)
		for ti in range(3):
			var off3 := Vector3(0.0, 0.26, 0.0) if ti == 0 else Vector3(-0.18 if ti == 1 else 0.18, 0.20, 0.10 if ti == 1 else -0.10)
			var ts := 1.0 if ti == 0 else 0.68
			var omi := MeshInstance3D.new()
			omi.mesh = f_outer_m
			omi.material_override = f_outer_mat
			omi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			omi.position = off3
			omi.scale = Vector3(ts, ts, ts)
			emi.add_child(omi)
			var imi := MeshInstance3D.new()
			imi.mesh = f_core_m
			imi.material_override = f_core_mat
			imi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			imi.position = off3 * 0.82
			imi.scale = Vector3(ts, ts, ts)
			emi.add_child(imi)
		var st_arr: Array[MeshInstance3D] = []
		for _sti in range(2):
			var stmi := MeshInstance3D.new()
			stmi.mesh = f_steam_m
			stmi.material_override = f_steam_mat
			stmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stmi.visible = false
			f_root.add_child(stmi)
			st_arr.append(stmi)
		fires.append({"root": f_root, "core": emi, "steam": st_arr})

	# 6. 32-Slot Cobble/Mud Hoofprint & Wheel-Rut Pool
	var tracks_group := Node3D.new()
	tracks_group.name = "TracksPool"
	root.add_child(tracks_group)
	var tracks := HorseMount3D.build_track_pool(tracks_group, 32)

	# 7. Batched 72-Instance MultiMesh Coastal Rain Streaks (replaces 72 MeshInstance3Ds!)
	var rain_mm := MultiMesh.new()
	rain_mm.transform_format = MultiMesh.TRANSFORM_3D
	rain_mm.instance_count = MAX_RAIN_SLOTS
	rain_mm.visible_instance_count = 0
	var rmesh := BoxMesh.new()
	rmesh.size = Vector3(0.012, 0.95, 0.012)
	rain_mm.mesh = rmesh
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.78, 0.88, 0.98, 0.34)
	var rain_mmi := MultiMeshInstance3D.new()
	rain_mmi.name = "RainMultiMesh"
	rain_mmi.multimesh = rain_mm
	rain_mmi.material_override = rmat
	rain_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_mmi.visible = false
	root.add_child(rain_mmi)

	# 8. 8-Slot Dynamic Random Encounter Actor Sprite3D Pool
	var enc_actors: Array[Dictionary] = []
	var enc_group := Node3D.new()
	enc_group.name = "EncounterActorsPool"
	root.add_child(enc_group)
	for _ei in range(MAX_ENC_ACTOR_SLOTS):
		var espr := HD2DLib.make_sprite3d(fb_tex, "npc_city_burgher_0.png", 0.048, true, 0.0, true, false)
		espr.visible = false
		enc_group.add_child(espr)
		var eshad := HD2DLib.make_contact_shadow(0.32, 0.20, 0.44, 0.025)
		eshad.visible = false
		enc_group.add_child(eshad)
		enc_actors.append({"spr": espr, "shadow": eshad})

	return {
		"root": root,
		"puppets": puppets,
		"vehicles": vehicles,
		"detached": detached_pool,
		"props": props,
		"splinters_mmi": splinter_mmi,
		"fires": fires,
		"tracks": tracks,
		"rain_mmi": rain_mmi,
		"enc_actors": enc_actors,
	}


static func _make_stall_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var s_root := Node3D.new()
	parent.add_child(s_root)
	s_root.add_child(_make_shared_mi(res["m_stall_counter"], res["mat_oak"], Vector3(0.0, 0.24, 0.0)))
	for px: float in [-0.50, 0.50]:
		for pz: float in [-0.25, 0.25]:
			s_root.add_child(_make_shared_mi(res["m_stall_post"], res["mat_post"], Vector3(px, 0.52, pz)))
	for si in range(5):
		var mat: Material = res["mat_awning_r"] if si % 2 == 0 else res["mat_awning_w"]
		s_root.add_child(_make_shared_mi(res["m_stall_stripe"], mat, Vector3(-0.48 + si * 0.24, 1.06, 0.0), Vector3(12.0, 0.0, 0.0)))
	return s_root


static func _make_fence_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var f_root := Node3D.new()
	parent.add_child(f_root)
	for px: float in [-0.36, 0.36]:
		f_root.add_child(_make_shared_mi(res["m_fence_post"], res["mat_fence_post"], Vector3(px, 0.33, 0.0)))
	for ry: float in [0.24, 0.48]:
		f_root.add_child(_make_shared_mi(res["m_fence_rail"], res["mat_fence_rail"], Vector3(0.0, ry, 0.0)))
	return f_root


static func _make_keg_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var k_root := Node3D.new()
	parent.add_child(k_root)
	k_root.add_child(_make_shared_mi(res["m_keg"], res["mat_keg"], Vector3(0.0, 0.28, 0.0)))
	for by: float in [0.14, 0.42]:
		k_root.add_child(_make_shared_mi(res["m_keg_band"], res["mat_iron"], Vector3(0.0, by, 0.0)))
	return k_root


static func _make_stall_wreck_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	w.add_child(_make_shared_mi(res["m_stall_w_plank"], res["mat_oak_wreck"], Vector3(-0.12, 0.05, 0.08), Vector3(4.0, 16.0, -5.0)))
	w.add_child(_make_shared_mi(res["m_stall_w_post"], res["mat_post"], Vector3(-0.42, 0.08, -0.18), Vector3(24.0, 12.0, 74.0)))
	w.add_child(_make_shared_mi(res["m_stall_w_scrap"], res["mat_scrap"], Vector3(0.24, 0.04, -0.06), Vector3(0.0, -28.0, 3.0)))
	return w


static func _make_crate_wreck_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	for i in range(3):
		w.add_child(_make_shared_mi(
			res["m_crate_w_slat"],
			res["mat_oak"],
			Vector3(-0.12 + float(i) * 0.12, 0.03 + float(i) * 0.015, (float(i) - 1.0) * 0.14),
			Vector3(0.0, float(i) * 38.0 - 25.0, float(i) * 6.0)
		))
	return w


static func _make_fence_wreck_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	w.add_child(_make_shared_mi(res["m_fence_w_stump"], res["mat_fence_post"], Vector3(-0.34, 0.12, 0.0), Vector3(0.0, 0.0, 12.0)))
	w.add_child(_make_shared_mi(res["m_fence_w_rail"], res["mat_fence_rail"], Vector3(0.12, 0.05, 0.08), Vector3(4.0, 22.0, -4.0)))
	return w


static func _make_keg_wreck_3d(parent: Node3D, res: Dictionary) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	w.add_child(_make_shared_mi(res["m_keg_w_scorch"], res["mat_scorch"], Vector3(0.0, 0.015, 0.0)))
	for si in range(2):
		w.add_child(_make_shared_mi(
			res["m_keg_w_stave"],
			res["mat_stave"],
			Vector3((float(si) - 0.5) * 0.28, 0.03, (0.5 - float(si)) * 0.16),
			Vector3(0.0, 28.0 + float(si) * 52.0, 0.0)
		))
	return w


static func _get_limb_tex(base_tex: Texture2D, part: String) -> AtlasTexture:
	if base_tex == null:
		return null
	var tid := base_tex.get_rid().get_id()
	var key := "%d|%s" % [tid, part]
	if _atlas_cache.has(key):
		return _atlas_cache[key]
	var w := float(base_tex.get_width())
	var h := float(base_tex.get_height())
	var reg: Rect2
	if w >= 22.0 and h >= 24.0:
		match part:
			"head": reg = Rect2(4, 0, 16, 13)
			"torso": reg = Rect2(6, 13, 12, 7)
			"arm_l": reg = Rect2(2, 13, 5, 7)
			"arm_r": reg = Rect2(17, 13, 5, 7)
			"leg_l": reg = Rect2(6, 19, 6, 8)
			_: reg = Rect2(12, 19, 6, 8)
	else:
		reg = Rect2(0, 0, w, h)
	var at := AtlasTexture.new()
	at.atlas = base_tex
	at.region = reg
	_atlas_cache[key] = at
	return at


static func _get_limb_mat(at: AtlasTexture) -> StandardMaterial3D:
	if at == null:
		return null
	var key := at.get_rid().get_id()
	if _limb_mat_cache.has(key):
		return _limb_mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.albedo_texture = at
	mat.roughness = 0.72
	_limb_mat_cache[key] = mat
	return mat


static func sync_rig(rig: Dictionary, host, to_3d_cb: Callable, ground_y_cb: Callable, px_per_m: float, t_now: float) -> void:
	if rig.is_empty() or host == null or host.region == null:
		return
	var bridge = host.region.get("rage_bridge")
	if bridge == null or not bridge.is_native_active():
		return
	var env_s: PackedFloat32Array = bridge.get_env_state()
	var wetness := env_s[3] if env_s.size() >= 4 else 0.0
	var rain_i := env_s[2] if env_s.size() >= 3 else 0.0

	_sync_puppets(rig, host, bridge, to_3d_cb, ground_y_cb, px_per_m)

	var vslots: Array = rig["vehicles"]
	var vsnap: PackedFloat32Array = bridge.get_vehicles_snapshot()
	var vstride := 20
	var vcnt := mini(vsnap.size() / vstride, vslots.size())
	var track_pts: Array = []
	for vi in range(vcnt):
		var vb := vi * vstride
		CartBuilder.sync_vehicle_slot(vslots[vi], host, vsnap, vb, to_3d_cb, ground_y_cb, px_per_m, t_now, wetness)
		var vk := int(vsnap[vb + 1])
		var vspd := Vector2(vsnap[vb + 8], vsnap[vb + 9]).length()
		if vk != 2 and vspd > 42.0:
			track_pts.append({"pos2": Vector2(vsnap[vb + 5], vsnap[vb + 6]), "hdg": vsnap[vb + 7]})
	for rem_v in range(vcnt, vslots.size()):
		(vslots[rem_v]["root"] as Node3D).visible = false

	var detached_pool: Array[Dictionary] = rig["detached"]
	CartBuilder.sync_detached_pool(detached_pool, bridge.get_detached_parts_snapshot(), to_3d_cb, ground_y_cb, px_per_m)
	_sync_destructibles_and_splinters(rig, bridge, to_3d_cb, ground_y_cb, px_per_m)
	_sync_fires(rig, bridge, to_3d_cb, ground_y_cb, px_per_m, rain_i, t_now)
	HorseMount3D.update_tracks(rig["tracks"], 0.016, track_pts, to_3d_cb, ground_y_cb)
	_sync_rain(rig, host, rain_i, t_now)
	_sync_encounter_actors(rig, host, bridge, to_3d_cb, ground_y_cb, t_now)


static func _collect_visible_npc_sprites(host) -> Array[Sprite3D]:
	var out: Array[Sprite3D] = []
	for prop_name in ["_townsfolk_sprs", "_enemy_sprs", "_guard_sprs", "_npc_sprs", "_citizen_sprs", "_patrol_sprs"]:
		var arr = host.get(prop_name)
		if arr is Array:
			for s in arr:
				if s is Sprite3D and s.visible:
					out.append(s)
	return out


static func _joint_angle_cam(origin3: Vector3, limb3: Vector3, cam_right: Vector3, point_down: bool = false) -> float:
	var d := limb3 - origin3
	var sx := d.dot(cam_right)
	var sy := d.y
	if sx * sx + sy * sy < 0.001:
		return 0.0
	if point_down:
		return atan2(sx, -sy)
	return atan2(-sx, sy)


static func _sync_puppets(rig: Dictionary, host, bridge, to_3d_cb: Callable, ground_y_cb: Callable, px_per_m: float) -> void:
	var puppets: Array = rig["puppets"]
	var snap: PackedFloat32Array = bridge.get_actors_snapshot()
	var stride := 24
	var count := snap.size() / stride
	var npc_sprs := _collect_visible_npc_sprites(host)
	var yaw: float = float(host.get("_cam_yaw_cur"))
	var cam_right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var pi := 0

	for i in range(count):
		if pi >= puppets.size():
			break
		var b := i * stride
		var rid := int(snap[b])
		var st := int(snap[b + 1])
		if st == 0 or st == 5:
			continue

		var torso2 := Vector2(snap[b + 2], snap[b + 3])
		var gy: float = float(ground_y_cb.call(torso2))
		var torso3: Vector3 = to_3d_cb.call(torso2, gy + snap[b + 4] / px_per_m)

		var base_tex: Texture2D = host.assets.get_tex(str(bridge.actor_tex_map.get(rid, "npc_guard_0.png")))
		var best_spr: Sprite3D = null
		var best_d := 1.45
		for ns: Sprite3D in npc_sprs:
			var d := Vector2(ns.position.x - torso3.x, ns.position.z - torso3.z).length()
			if d < best_d:
				best_d = d
				best_spr = ns
		if best_spr != null:
			if best_spr.texture != null:
				base_tex = best_spr.texture
			best_spr.visible = false

		var slot: Dictionary = puppets[pi]
		pi += 1
		var p_root: Node3D = slot["root"]
		p_root.visible = true
		(slot["shadow"] as MeshInstance3D).position = Vector3(torso3.x, gy + 0.03, torso3.z)

		var spd2 := Vector2(snap[b + 21], snap[b + 22]).length()
		var dust: MeshInstance3D = slot["dust"]
		dust.visible = (snap[b + 4] < 6.0 and spd2 > 45.0)
		if dust.visible:
			dust.position = Vector3(torso3.x, gy + 0.08, torso3.z)

		var head3: Vector3 = to_3d_cb.call(Vector2(snap[b + 6], snap[b + 7]), gy + snap[b + 8] / px_per_m)
		var arml3: Vector3 = to_3d_cb.call(Vector2(snap[b + 9], snap[b + 10]), gy + snap[b + 11] / px_per_m)
		var armr3: Vector3 = to_3d_cb.call(Vector2(snap[b + 12], snap[b + 13]), gy + snap[b + 14] / px_per_m)
		var legl3: Vector3 = to_3d_cb.call(Vector2(snap[b + 15], snap[b + 16]), gy + snap[b + 17] / px_per_m)
		var legr3: Vector3 = to_3d_cb.call(Vector2(snap[b + 18], snap[b + 19]), gy + snap[b + 20] / px_per_m)
		var hip_mid := (legl3 + legr3) * 0.5
		var fall_ang := snap[b + 23]

		var torso_ang := _joint_angle_cam(hip_mid, head3, cam_right, false)
		if snap[b + 4] < 5.0 and st != 6 and absf(torso_ang) < 1.05:
			var fall_side := 1.0 if Vector2(cos(fall_ang), sin(fall_ang)).rotated(yaw).x >= 0.0 else -1.0
			torso_ang = -fall_side * 1.32

		var joints := {
			"torso": torso3,
			"head": torso3.lerp(head3, 0.48),
			"arm_l": torso3 + cam_right * -0.14,
			"arm_r": torso3 + cam_right * 0.14,
			"leg_l": torso3 + Vector3(0.0, -0.06, 0.0) + cam_right * -0.06,
			"leg_r": torso3 + Vector3(0.0, -0.06, 0.0) + cam_right * 0.06,
		}
		var rots := {
			"torso": torso_ang,
			"head": torso_ang if (snap[b + 4] < 5.0 and st != 6) else clampf(_joint_angle_cam(torso3, head3, cam_right, false), -1.45, 1.45),
			"arm_l": _joint_angle_cam(torso3, arml3, cam_right, true),
			"arm_r": _joint_angle_cam(torso3, armr3, cam_right, true),
			"leg_l": _joint_angle_cam(torso3, legl3, cam_right, true),
			"leg_r": _joint_angle_cam(torso3, legr3, cam_right, true),
		}
		var limbs: Dictionary = slot["limbs"]
		for part: String in limbs.keys():
			var lentry: Dictionary = limbs[part]
			var holder: Node3D = lentry["holder"]
			var lspr: Sprite3D = lentry["spr"]
			var at := _get_limb_tex(base_tex, part)
			lspr.texture = at
			lspr.material_override = _get_limb_mat(at)
			holder.position = joints[part]
			holder.rotation = Vector3(0.0, yaw, float(rots[part]))

	for rem in range(pi, puppets.size()):
		(puppets[rem]["root"] as Node3D).visible = false


static func _sync_destructibles_and_splinters(rig: Dictionary, bridge, to_3d_cb: Callable, ground_y_cb: Callable, px_per_m: float) -> void:
	var pslots: Array = rig["props"]
	var psnap: PackedFloat32Array = bridge.get_props_snapshot()
	var pstride := 8
	var pcount := psnap.size() / pstride
	var pi := 0
	for i in range(pcount):
		if pi >= pslots.size():
			break
		var b := i * pstride
		var pid := int(psnap[b])
		var mat_k := int(psnap[b + 1])
		var pos2 := Vector2(psnap[b + 2], psnap[b + 3])
		var intact := psnap[b + 5] >= 0.5
		var burn_t := psnap[b + 6]
		var hp := psnap[b + 7]

		var slot: Dictionary = pslots[pi]
		pi += 1
		var d_root: Node3D = slot["root"]
		d_root.visible = true
		d_root.position = to_3d_cb.call(pos2, float(ground_y_cb.call(pos2)))
		if intact:
			var dent := 1.0 - clampf(hp / 100.0, 0.0, 1.0)
			var jitter := sin(float(pid) + burn_t * 16.0) * 0.04 if burn_t > 0.0 else 0.0
			d_root.rotation = Vector3(dent * 0.14 + jitter, 0.0, -dent * 0.18 - jitter)
		else:
			d_root.rotation = Vector3(0.0, fmod(float(pid) * 1.15, TAU), 0.0)

		(slot["stall"] as Node3D).visible = (intact and mat_k == 0)
		(slot["crate"] as Node3D).visible = (intact and mat_k == 1)
		(slot["fence"] as Node3D).visible = (intact and mat_k == 2)
		(slot["keg"] as Node3D).visible = (intact and mat_k == 3)
		(slot["stall_wreck"] as Node3D).visible = ((not intact) and mat_k == 0)
		(slot["crate_wreck"] as Node3D).visible = ((not intact) and mat_k == 1)
		(slot["fence_wreck"] as Node3D).visible = ((not intact) and mat_k == 2)
		(slot["keg_wreck"] as Node3D).visible = ((not intact) and mat_k == 3)
	for rem_p in range(pi, pslots.size()):
		(pslots[rem_p]["root"] as Node3D).visible = false

	# Batched MultiMesh splinters (1 draw call instead of 96!)
	var splinter_mmi: MultiMeshInstance3D = rig.get("splinters_mmi", null)
	if splinter_mmi != null and splinter_mmi.multimesh != null:
		var mm: MultiMesh = splinter_mmi.multimesh
		var ssnap: PackedFloat32Array = bridge.get_splinters_snapshot()
		var sstride := 8
		var scount := mini(ssnap.size() / sstride, MAX_SPLINTER_SLOTS)
		mm.visible_instance_count = scount
		splinter_mmi.visible = scount > 0
		for i in range(scount):
			var b := i * sstride
			var pos2 := Vector2(ssnap[b], ssnap[b + 1])
			var z_px := ssnap[b + 2]
			var rot := ssnap[b + 3]
			var sc := ssnap[b + 4]
			var life_r := ssnap[b + 5]
			var mat_k := int(ssnap[b + 6])
			var p3: Vector3 = to_3d_cb.call(pos2, float(ground_y_cb.call(pos2)) + z_px / px_per_m)
			var euler := Vector3(0.06, rot, 0.04) if z_px <= 2.2 else Vector3(rot * 0.7, rot, rot * 0.5)
			var fsc := sc * minf(1.0, life_r * 3.0)
			var aspect := Vector3(1.15 if (i % 2 == 0) else 0.85, 1.0, 0.85 if (i % 3 == 0) else 1.2)
			var xf := Transform3D(Basis.from_euler(euler).scaled(aspect * fsc), p3)
			mm.set_instance_transform(i, xf)
			var sm_idx := i % 3
			if mat_k == 3:
				sm_idx = 4 if (i % 2 == 0) else 2
			elif mat_k == 0 and (i % 5 == 0):
				sm_idx = 3
			mm.set_instance_color(i, SPLINTER_COLORS[sm_idx])


static func _sync_fires(rig: Dictionary, bridge, to_3d_cb: Callable, ground_y_cb: Callable, px_per_m: float, rain_i: float, t_now: float) -> void:
	var fslots: Array = rig["fires"]
	var fsnap: PackedFloat32Array = bridge.get_fire_zones_snapshot()
	var fstride := 5
	var fcnt := mini(fsnap.size() / fstride, fslots.size())
	for fi in range(fcnt):
		var b := fi * fstride
		var pos2 := Vector2(fsnap[b], fsnap[b + 1])
		var rad_m := maxf(0.45, fsnap[b + 2] / px_per_m)
		var inten := fsnap[b + 3]
		var slot: Dictionary = fslots[fi]
		var f_root: Node3D = slot["root"]
		f_root.visible = true
		f_root.position = to_3d_cb.call(pos2, float(ground_y_cb.call(pos2)))
		f_root.scale = Vector3(rad_m * 0.72, 1.0, rad_m * 0.72)
		var core: Node3D = slot["core"]
		var pulse := inten * (0.88 + 0.22 * sin(t_now * 13.0 + float(fi) * 1.7))
		core.scale = Vector3(clampf(pulse, 0.35, 1.25), clampf(pulse * 1.15, 0.30, 1.50), clampf(pulse, 0.35, 1.25))
		core.rotation.y = sin(t_now * 9.0 + float(fi)) * 0.28
		var st_arr: Array = slot["steam"]
		for si in range(st_arr.size()):
			var stmi: MeshInstance3D = st_arr[si]
			stmi.visible = (rain_i > 0.10 and inten > 0.08)
			if stmi.visible:
				var lift := fmod(t_now * 1.6 + float(si) * 0.5, 1.0)
				stmi.position = Vector3((float(si) - 0.5) * 0.25, 0.25 + lift * 0.95, 0.0)
	for rem_f in range(fcnt, fslots.size()):
		(fslots[rem_f]["root"] as Node3D).visible = false


static func _sync_rain(rig: Dictionary, host, rain_i: float, t_now: float) -> void:
	var rain_mmi: MultiMeshInstance3D = rig.get("rain_mmi", null)
	if rain_mmi == null or rain_mmi.multimesh == null:
		return
	var show := rain_i > 0.08
	var active_cnt := mini(int(ceilf(rain_i * float(MAX_RAIN_SLOTS))), MAX_RAIN_SLOTS) if show else 0
	rain_mmi.visible = active_cnt > 0
	rain_mmi.multimesh.visible_instance_count = active_cnt
	if active_cnt <= 0:
		return
	var focus: Vector3 = host.get("_cam_focus")
	var rain_basis := Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(15.0)))
	var mm: MultiMesh = rain_mmi.multimesh
	for i in range(active_cnt):
		var fi := float(i)
		var rx := fmod(fi * 2.93, 18.0) - 9.0
		var rz := fmod(fi * 4.71, 14.0) - 7.0
		var ry := 7.0 - fmod(t_now * (13.0 + rain_i * 5.0) + fi * 0.77, 7.6)
		mm.set_instance_transform(i, Transform3D(rain_basis, focus + Vector3(rx, ry, rz)))


static func _sync_encounter_actors(rig: Dictionary, host, bridge, to_3d_cb: Callable, ground_y_cb: Callable, t_now: float) -> void:
	var slots: Array = rig.get("enc_actors", [])
	if slots.is_empty():
		return
	var actors: Array = bridge.get_encounter_actors_render_list() if bridge.has_method("get_encounter_actors_render_list") else []
	var yaw: float = float(host.get("_cam_yaw_cur"))
	var assets = host.get("assets")
	var tex_dict = assets.get("tex") if assets != null else null
	var used := mini(actors.size(), slots.size())
	for i in range(used):
		var a: Dictionary = actors[i]
		var slot: Dictionary = slots[i]
		var spr: Sprite3D = slot["spr"]
		var shad: MeshInstance3D = slot["shadow"]
		var p2 := Vector2(a.get("pos", Vector2.ZERO))
		var gy: float = float(ground_y_cb.call(p2))
		var p3: Vector3 = to_3d_cb.call(p2, gy)
		var moving := bool(a.get("moving", false))
		var anim_f := (int(t_now * 6.5) % 2) if moving else (int(t_now * 2.1 + float(i)) % 2)
		var prefix := str(a.get("tex", "npc_city_burgher"))
		var fname := "%s_%d.png" % [prefix, anim_f]
		if tex_dict is Dictionary and not tex_dict.has(fname):
			var fall0 := "%s_0.png" % prefix
			fname = fall0 if tex_dict.has(fall0) else "npc_city_burgher_0.png"
		var tex_res: Texture2D = assets.get_tex(fname, "npc_city_burgher_0.png") if assets != null else null
		var dir2 := Vector2(a.get("dir", Vector2.DOWN))
		var flip_x := dir2.rotated(yaw).x < -0.1
		var bob := absf(sin(t_now * 7.0 + float(i))) * 0.055 if moving else sin(t_now * 2.5 + float(i)) * 0.014
		spr.visible = true
		spr.flip_h = flip_x
		spr.position = p3 + Vector3(0.0, bob, 0.0)
		if tex_res != null:
			HD2DLib.apply_sprite3d_frame(spr, tex_res, fname)
		shad.visible = true
		shad.position = Vector3(p3.x, gy + 0.025, p3.z)
	for rem in range(used, slots.size()):
		var slot_r: Dictionary = slots[rem]
		(slot_r["spr"] as Sprite3D).visible = false
		(slot_r["shadow"] as MeshInstance3D).visible = false
