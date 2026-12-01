class_name HD2DRoadConvoys
extends RefCounted

## Ambient Wandering Road Travelers & Horse-Drawn Merchant Cart Convoys.
## Populates the unified open-world borderland connector roads between
## Bruges, Outskirts, Ghent, Brabant Fens, Louvain, Old Heverlee, Sanctuary,
## and Meuse Crossroads with pooled 3D horse-drawn carts and walking pilgrims.
##
## Strictly Octopath HD-2D: 3D timber wagons, spinning spoked wheels, cargo &
## warm dusk lanterns paired with Y-billboarded 2D pixel-art horses & travelers.
## Yields smoothly when the Boy or Golden Dragon steps onto the road, hastens
## during rain, respects Book I's C3 toll-chain barrier, and distance-culls cleanly.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")

const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"
const TEX_CANVAS := "res://assets/hd2d/textures/tex_sail_canvas.png"

const CULL_DIST_M := 64.0
const CULL_DIST_SQ := CULL_DIST_M * CULL_DIST_M
const C3_TOLL_STOP_X := 3920.0

static var _routes_cache: Array[Dictionary] = []


static func _get_routes() -> Array[Dictionary]:
	if not _routes_cache.is_empty():
		return _routes_cache
	_routes_cache = [
		{
			"id": "bruges_outskirts",
			"pts": [
				Vector2(2252.0, 2510.0),
				Vector2(2252.0, 2452.0),
				Vector2(3260.0, 2452.0),
				Vector2(3260.0, 1900.0),
			],
			"c3_gated": false,
		},
		{
			"id": "bruges_ghent",
			"pts": [
				Vector2(3260.0, 2460.0),
				Vector2(3260.0, 4400.0),
				Vector2(4980.0, 4400.0),
			],
			"c3_gated": true,
		},
		{
			"id": "ghent_fens",
			"pts": [
				Vector2(10760.0, 4460.0),
				Vector2(11580.0, 4460.0),
			],
			"c3_gated": false,
		},
		{
			"id": "fens_louvain",
			"pts": [
				Vector2(13600.0, 4460.0),
				Vector2(14480.0, 4460.0),
			],
			"c3_gated": false,
		},
		{
			"id": "louvain_heverlee",
			"pts": [
				Vector2(15450.0, 5460.0),
				Vector2(15450.0, 5980.0),
			],
			"c3_gated": false,
		},
		{
			"id": "heverlee_meuse",
			"pts": [
				Vector2(16520.0, 6964.0),
				Vector2(17960.0, 6964.0),
			],
			"c3_gated": false,
		},
		{
			"id": "sanctuary_pines",
			"pts": [
				Vector2(7040.0, 1264.0),
				Vector2(7960.0, 1264.0),
			],
			"c3_gated": false,
		},
	]
	for r: Dictionary in _routes_cache:
		var pts: Array = r["pts"]
		var lens: Array[float] = [0.0]
		var total: float = 0.0
		for i in range(1, pts.size()):
			total += Vector2(pts[i - 1]).distance_to(Vector2(pts[i]))
			lens.append(total)
		r["cum_len"] = lens
		r["total_len"] = maxf(1.0, total)
	return _routes_cache


static func _sample_route(route: Dictionary, dist_px: float) -> Dictionary:
	var pts: Array = route["pts"]
	var lens: Array = route["cum_len"]
	var total: float = float(route["total_len"])
	var d: float = clampf(dist_px, 0.0, total)
	for i in range(1, pts.size()):
		if d <= float(lens[i]) or i == pts.size() - 1:
			var seg_len: float = maxf(0.001, float(lens[i]) - float(lens[i - 1]))
			var frac: float = clampf((d - float(lens[i - 1])) / seg_len, 0.0, 1.0)
			var p0: Vector2 = Vector2(pts[i - 1])
			var p1: Vector2 = Vector2(pts[i])
			var tangent: Vector2 = (p1 - p0).normalized()
			return {"pos": p0.lerp(p1, frac), "dir": tangent}
	return {"pos": Vector2(pts[0]), "dir": Vector2.RIGHT}


static func _global_2d_to_3d(p2d: Vector2, y_val: float) -> Vector3:
	return Vector3(
		(p2d.x - Atlas.GLOBAL_3D_ORIGIN_2D.x) / Atlas.CANONICAL_PX_PER_M,
		y_val,
		(p2d.y - Atlas.GLOBAL_3D_ORIGIN_2D.y) / Atlas.CANONICAL_PX_PER_M
	)


static func _make_sprite(assets, tex_name: String, fallback: String, px_size: float) -> Sprite3D:
	var spr := Sprite3D.new()
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.shaded = true
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.pixel_size = px_size
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if assets != null:
		var t: Texture2D = assets.get_tex(tex_name, fallback)
		if t != null:
			spr.texture = t
	return spr


static func _build_merchant_cart(root: Node3D, assets, cargo_kind: String, driver_tex: String) -> Dictionary:
	var pivot := Node3D.new()
	root.add_child(pivot)

	# 3D wagon chassis & timber bed
	var cart_body := Node3D.new()
	pivot.add_child(cart_body)

	var bed := HD2DLib.make_textured_box(Vector3(1.18, 0.14, 1.92), TEX_OAK, 0.85, 0.88)
	bed.position = Vector3(0.0, 0.56, 0.0)
	cart_body.add_child(bed)

	# Timber side rails
	for sx: float in [-0.56, 0.56]:
		var rail := HD2DLib.make_textured_box(Vector3(0.09, 0.42, 1.88), TEX_TIMBER, 0.85, 0.88)
		rail.position = Vector3(sx, 0.82, 0.0)
		cart_body.add_child(rail)
	var tail := HD2DLib.make_textured_box(Vector3(1.16, 0.38, 0.09), TEX_TIMBER, 0.85, 0.88)
	tail.position = Vector3(0.0, 0.80, -0.92)
	cart_body.add_child(tail)
	var bench := HD2DLib.make_textured_box(Vector3(1.10, 0.12, 0.34), TEX_OAK, 0.88, 0.86)
	bench.position = Vector3(0.0, 0.94, 0.72)
	cart_body.add_child(bench)

	# Draft shafts extending forward toward horse
	for sx: float in [-0.36, 0.36]:
		var shaft := HD2DLib.make_textured_box(Vector3(0.07, 0.07, 1.45), TEX_OAK, 0.88, 0.86)
		shaft.position = Vector3(sx, 0.62, 1.56)
		cart_body.add_child(shaft)

	# Cargo load (covered canvas tilt, wine barrels, or Flemish cloth bales)
	if cargo_kind == "covered":
		var tilt_col := Color(0.84, 0.78, 0.66)
		var arch := HD2DLib.make_textured_box(Vector3(1.14, 0.76, 1.52), TEX_CANVAS, 0.72, 0.90, tilt_col)
		arch.position = Vector3(0.0, 1.30, -0.14)
		cart_body.add_child(arch)
		var ridge := HD2DLib.make_textured_box(Vector3(0.88, 0.24, 1.54), TEX_CANVAS, 0.72, 0.90, tilt_col.lightened(0.06))
		ridge.position = Vector3(0.0, 1.76, -0.14)
		cart_body.add_child(ridge)
	elif cargo_kind == "barrels":
		for bi in range(3):
			var bz := -0.52 + float(bi) * 0.46
			var cask := HD2DLib.make_textured_box(Vector3(0.86, 0.52, 0.38), TEX_OAK, 0.88, 0.86, Color(0.76, 0.56, 0.36))
			cask.position = Vector3(0.0, 0.88, bz)
			cart_body.add_child(cask)
	else:
		var bale_cols := [Color(0.68, 0.22, 0.20), Color(0.24, 0.38, 0.58), Color(0.82, 0.66, 0.28)]
		for ci in range(3):
			var bale := HD2DLib.make_color_box(Vector3(0.92, 0.34, 0.42), bale_cols[ci], 0.88)
			bale.position = Vector3(0.0, 0.80 + float(ci % 2) * 0.26, -0.46 + float(ci) * 0.40)
			cart_body.add_child(bale)

	# 4 rotating timber wheels
	var wheels: Array[Node3D] = []
	for wx: float in [-0.66, 0.66]:
		for wz: float in [-0.56, 0.54]:
			var wp := Node3D.new()
			wp.position = Vector3(wx, 0.42, wz)
			cart_body.add_child(wp)
			var rim := HD2DLib.make_color_box(Vector3(0.09, 0.76, 0.76), Color(0.28, 0.20, 0.13), 0.88)
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wp.add_child(rim)
			var spoke := HD2DLib.make_color_box(Vector3(0.11, 0.72, 0.10), Color(0.46, 0.34, 0.20), 0.86)
			spoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wp.add_child(spoke)
			var spoke2 := HD2DLib.make_color_box(Vector3(0.11, 0.10, 0.72), Color(0.46, 0.34, 0.20), 0.86)
			spoke2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wp.add_child(spoke2)
			wheels.append(wp)

	# Warm brass side-lantern (scales emission at dusk/night/rain)
	var lant_mat := StandardMaterial3D.new()
	lant_mat.albedo_color = Color(0.96, 0.78, 0.36)
	lant_mat.roughness = 0.30
	lant_mat.emission_enabled = true
	lant_mat.emission = Color(1.0, 0.74, 0.28)
	lant_mat.emission_energy_multiplier = 0.2
	var lant := MeshInstance3D.new()
	var lbox := BoxMesh.new()
	lbox.size = Vector3(0.14, 0.20, 0.14)
	lant.mesh = lbox
	lant.material_override = lant_mat
	lant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lant.position = Vector3(0.62, 1.18, 0.76)
	cart_body.add_child(lant)

	# Y-billboarded living horse + walking/seated driver
	var horse_spr := _make_sprite(assets, "animal_horse_e.png", "animal_horse_e.png", 0.044)
	horse_spr.position = Vector3(0.0, 0.92, 2.05)
	pivot.add_child(horse_spr)

	var driver_spr := _make_sprite(assets, driver_tex, "npc_city_porter.png", 0.044)
	driver_spr.position = Vector3(0.0, 1.48, 0.74)
	pivot.add_child(driver_spr)

	return {
		"pivot": pivot,
		"cart_body": cart_body,
		"wheels": wheels,
		"lantern_mat": lant_mat,
		"horse_spr": horse_spr,
		"driver_spr": driver_spr,
	}


static func create_rig(parent: Node3D, assets) -> Dictionary:
	var root := Node3D.new()
	root.name = "HD2DRoadConvoys"
	parent.add_child(root)

	var routes := _get_routes()
	var carts: Array[Dictionary] = []
	var cart_specs := [
		{"route_idx": 0, "frac": 0.22, "dir": 1.0, "speed": 58.0, "cargo": "covered", "driver": "npc_city_merchant.png", "lane": 16.0},
		{"route_idx": 1, "frac": 0.18, "dir": 1.0, "speed": 54.0, "cargo": "barrels", "driver": "npc_city_porter.png", "lane": -16.0},
		{"route_idx": 2, "frac": 0.45, "dir": 1.0, "speed": 56.0, "cargo": "cloth",   "driver": "npc_city_merchant.png", "lane": 15.0},
		{"route_idx": 3, "frac": 0.55, "dir": -1.0,"speed": 52.0, "cargo": "covered", "driver": "npc_city_porter.png", "lane": -15.0},
		{"route_idx": 5, "frac": 0.35, "dir": 1.0, "speed": 60.0, "cargo": "barrels", "driver": "npc_city_merchant.png", "lane": 16.0},
	]
	for i in range(cart_specs.size()):
		var sp: Dictionary = cart_specs[i]
		var r_idx: int = int(sp["route_idx"])
		var route: Dictionary = routes[r_idx]
		var built := _build_merchant_cart(root, assets, String(sp["cargo"]), String(sp["driver"]))
		built["route_idx"] = r_idx
		built["dist"] = float(route["total_len"]) * float(sp["frac"])
		built["dir"] = float(sp["dir"])
		built["speed"] = float(sp["speed"])
		built["lane"] = float(sp["lane"])
		built["wheel_rot"] = 0.0
		built["phase"] = float(i) * 1.37
		carts.append(built)

	var pilgrims: Array[Dictionary] = []
	var pilgrim_specs := [
		{"route_idx": 0, "frac": 0.68, "dir": -1.0, "speed": 34.0, "tex": "npc_city_friar.png",    "lane": -24.0, "lantern": true},
		{"route_idx": 1, "frac": 0.62, "dir": -1.0, "speed": 36.0, "tex": "npc_city_scholar.png",  "lane": 24.0,  "lantern": true},
		{"route_idx": 1, "frac": 0.34, "dir": 1.0,  "speed": 32.0, "tex": "npc_city_woman.png",    "lane": -24.0, "lantern": false},
		{"route_idx": 2, "frac": 0.25, "dir": -1.0, "speed": 35.0, "tex": "npc_city_porter.png",   "lane": -22.0, "lantern": true},
		{"route_idx": 3, "frac": 0.22, "dir": 1.0,  "speed": 34.0, "tex": "npc_city_friar.png",    "lane": 22.0,  "lantern": true},
		{"route_idx": 4, "frac": 0.48, "dir": 1.0,  "speed": 33.0, "tex": "npc_city_scholar.png",  "lane": 18.0,  "lantern": true},
		{"route_idx": 5, "frac": 0.72, "dir": -1.0, "speed": 36.0, "tex": "npc_city_weaver.png",   "lane": -22.0, "lantern": false},
		{"route_idx": 5, "frac": 0.15, "dir": 1.0,  "speed": 31.0, "tex": "npc_city_friar.png",    "lane": 24.0,  "lantern": true},
		{"route_idx": 6, "frac": 0.50, "dir": 1.0,  "speed": 33.0, "tex": "npc_city_scholar.png",  "lane": 18.0,  "lantern": true},
	]
	for pi in range(pilgrim_specs.size()):
		var psp: Dictionary = pilgrim_specs[pi]
		var r_idx: int = int(psp["route_idx"])
		var route: Dictionary = routes[r_idx]
		var holder := Node3D.new()
		root.add_child(holder)
		var spr := _make_sprite(assets, String(psp["tex"]), "npc_city_porter.png", 0.044)
		spr.position = Vector3(0.0, 0.88, 0.0)
		holder.add_child(spr)

		var lmat: StandardMaterial3D = null
		var lmesh: MeshInstance3D = null
		if bool(psp["lantern"]):
			lmat = StandardMaterial3D.new()
			lmat.albedo_color = Color(0.98, 0.80, 0.38)
			lmat.emission_enabled = true
			lmat.emission = Color(1.0, 0.74, 0.26)
			lmat.emission_energy_multiplier = 0.0
			lmesh = MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(0.11, 0.15, 0.11)
			lmesh.mesh = lb
			lmesh.material_override = lmat
			lmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lmesh.position = Vector3(0.32, 0.78, 0.12)
			holder.add_child(lmesh)

		pilgrims.append({
			"holder": holder,
			"spr": spr,
			"lantern_mat": lmat,
			"lantern_mesh": lmesh,
			"route_idx": r_idx,
			"dist": float(route["total_len"]) * float(psp["frac"]),
			"dir": float(psp["dir"]),
			"speed": float(psp["speed"]),
			"lane": float(psp["lane"]),
			"phase": float(pi) * 1.91,
		})

	return {
		"root": root,
		"carts": carts,
		"pilgrims": pilgrims,
	}


static func _pick_horse_tex(assets, dir2: Vector2) -> Texture2D:
	if assets == null:
		return null
	if absf(dir2.x) >= absf(dir2.y):
		return assets.get_tex("animal_horse_e.png" if dir2.x >= 0.0 else "animal_horse_w.png", "animal_horse_e.png")
	return assets.get_tex("animal_horse_s.png" if dir2.y >= 0.0 else "animal_horse_n.png", "animal_horse_e.png")


static func sync_rig(
	rig: Dictionary,
	delta: float,
	t_now: float,
	cam_focus: Vector3,
	boy_pos_3d: Vector3,
	boy_vis: bool,
	dragon_pos_3d: Vector3,
	dragon_vis: bool,
	ground_y_fn: Callable,
	assets
) -> void:
	if rig.is_empty():
		return
	var root: Node3D = rig.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return

	var wc = GameState.world_clock
	var is_rain: bool = wc != null and wc.is_raining()
	var lantern_gain: float = wc.get_lantern_gain() if wc != null else 0.45
	var rain_pace: float = 1.22 if is_rain else 1.0
	var c3_locked: bool = not GameState.book2_started and not GameState.free_travel_unlocked
	var routes := _get_routes()

	# 1. Step Horse-Drawn Merchant Carts
	for c: Dictionary in rig.get("carts", []):
		var route: Dictionary = routes[int(c["route_idx"])]
		var total_len: float = float(route["total_len"])
		var dir_sign: float = float(c["dir"])
		var sample := _sample_route(route, float(c["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tan2: Vector2 = sample["dir"] * dir_sign
		var right2 := Vector2(-tan2.y, tan2.x)
		var lane_pos2 := pos2 + right2 * float(c["lane"])
		var approx_p3 := _global_2d_to_3d(lane_pos2, 0.0)

		# Check distance to camera for culling (still advance route dist cheaply)
		var dcx := approx_p3.x - cam_focus.x
		var dcz := approx_p3.z - cam_focus.z
		var near_cam: bool = (dcx * dcx + dcz * dcz) <= CULL_DIST_SQ
		var pivot: Node3D = c["pivot"]
		pivot.visible = near_cam

		# Yield smoothly if Boy or Dragon is right in front of the horse
		var speed_mul: float = rain_pace
		if near_cam:
			var fwd3 := Vector3(tan2.x, 0.0, tan2.y).normalized()
			if boy_vis:
				var to_boy := Vector3(boy_pos_3d.x - approx_p3.x, 0.0, boy_pos_3d.z - approx_p3.z)
				var bdist := to_boy.length()
				if bdist < 4.6 and (bdist < 2.2 or to_boy.normalized().dot(fwd3) > 0.35):
					speed_mul = 0.0
				elif bdist < 7.2 and to_boy.normalized().dot(fwd3) > 0.45:
					speed_mul *= 0.35
			if dragon_vis:
				var to_drg := Vector3(dragon_pos_3d.x - approx_p3.x, 0.0, dragon_pos_3d.z - approx_p3.z)
				if to_drg.length() < 5.8:
					speed_mul = 0.0

		var step_px: float = float(c["speed"]) * speed_mul * delta
		var next_d: float = float(c["dist"]) + dir_sign * step_px
		if next_d >= total_len:
			next_d = total_len
			c["dir"] = -1.0
		elif next_d <= 0.0:
			next_d = 0.0
			c["dir"] = 1.0
		# Respect Book I C3 toll-chain barrier
		if bool(route["c3_gated"]) and c3_locked:
			var next_sample := _sample_route(route, next_d)
			if Vector2(next_sample["pos"]).x >= C3_TOLL_STOP_X and dir_sign > 0.0:
				c["dir"] = -1.0
				next_d = float(c["dist"])
		c["dist"] = next_d

		if not near_cam:
			continue

		var gy: float = float(ground_y_fn.call(approx_p3)) if ground_y_fn.is_valid() else 0.0
		pivot.position = Vector3(approx_p3.x, gy, approx_p3.z)
		pivot.rotation.y = atan2(tan2.x, tan2.y)

		var moving: bool = speed_mul > 0.05
		var ph: float = float(c["phase"])
		if moving:
			c["wheel_rot"] = float(c["wheel_rot"]) + (step_px / Atlas.CANONICAL_PX_PER_M) / 0.38
		var wrot: float = float(c["wheel_rot"])
		for w: Node3D in c["wheels"]:
			w.rotation.x = wrot

		var cbody: Node3D = c["cart_body"]
		cbody.position.y = absf(sin(t_now * 7.5 + ph)) * (0.045 if moving else 0.008)

		var hspr: Sprite3D = c["horse_spr"]
		var htex := _pick_horse_tex(assets, tan2)
		if htex != null and hspr.texture != htex:
			hspr.texture = htex
		hspr.position.y = 0.92 + (absf(sin(t_now * 8.2 + ph)) * 0.08 if moving else sin(t_now * 2.0 + ph) * 0.015)

		var dspr: Sprite3D = c["driver_spr"]
		dspr.position.y = 1.48 + cbody.position.y
		dspr.flip_h = tan2.x < -0.15

		var lmat: StandardMaterial3D = c["lantern_mat"]
		var glow: float = clampf(lantern_gain * 1.9 + (0.65 if is_rain else 0.0), 0.15, 2.2)
		lmat.emission_energy_multiplier = glow * (0.90 + 0.10 * sin(t_now * 6.5 + ph))

	# 2. Step Wandering Pilgrims & Peddlers
	for p: Dictionary in rig.get("pilgrims", []):
		var route: Dictionary = routes[int(p["route_idx"])]
		var total_len: float = float(route["total_len"])
		var dir_sign: float = float(p["dir"])
		var sample := _sample_route(route, float(p["dist"]))
		var pos2: Vector2 = sample["pos"]
		var tan2: Vector2 = sample["dir"] * dir_sign
		var right2 := Vector2(-tan2.y, tan2.x)
		var lane_pos2 := pos2 + right2 * float(p["lane"])
		var approx_p3 := _global_2d_to_3d(lane_pos2, 0.0)

		var dcx := approx_p3.x - cam_focus.x
		var dcz := approx_p3.z - cam_focus.z
		var near_cam: bool = (dcx * dcx + dcz * dcz) <= CULL_DIST_SQ
		var holder: Node3D = p["holder"]
		holder.visible = near_cam

		var speed_mul: float = rain_pace
		var shy_offset := Vector3.ZERO
		if near_cam:
			if boy_vis:
				var to_boy := Vector3(boy_pos_3d.x - approx_p3.x, 0.0, boy_pos_3d.z - approx_p3.z)
				if to_boy.length() < 2.1:
					speed_mul = 0.0
			if dragon_vis:
				var from_drg := Vector3(approx_p3.x - dragon_pos_3d.x, 0.0, approx_p3.z - dragon_pos_3d.z)
				var dlen := from_drg.length()
				if dlen < 4.5 and dlen > 0.05:
					shy_offset = from_drg.normalized() * (4.5 - dlen) * 0.25
					speed_mul *= 1.35

		var step_px: float = float(p["speed"]) * speed_mul * delta
		var next_d: float = float(p["dist"]) + dir_sign * step_px
		if next_d >= total_len:
			next_d = total_len
			p["dir"] = -1.0
		elif next_d <= 0.0:
			next_d = 0.0
			p["dir"] = 1.0
		if bool(route["c3_gated"]) and c3_locked:
			var next_sample := _sample_route(route, next_d)
			if Vector2(next_sample["pos"]).x >= C3_TOLL_STOP_X and dir_sign > 0.0:
				p["dir"] = -1.0
				next_d = float(p["dist"])
		p["dist"] = next_d

		if not near_cam:
			continue

		var p3_final := approx_p3 + shy_offset
		var gy: float = float(ground_y_fn.call(p3_final)) if ground_y_fn.is_valid() else 0.0
		holder.position = Vector3(p3_final.x, gy, p3_final.z)

		var moving: bool = speed_mul > 0.05
		var ph: float = float(p["phase"])
		var spr: Sprite3D = p["spr"]
		spr.position.y = 0.88 + (absf(sin(t_now * 7.8 + ph)) * 0.085 if moving else 0.0)
		spr.flip_h = tan2.x < -0.10

		var lmat: StandardMaterial3D = p.get("lantern_mat")
		var lmesh: MeshInstance3D = p.get("lantern_mesh")
		if lmat != null and lmesh != null:
			var show_l: bool = lantern_gain > 0.35 or is_rain
			lmesh.visible = show_l
			if show_l:
				lmat.emission_energy_multiplier = clampf(lantern_gain * 1.85 + (0.55 if is_rain else 0.0), 0.3, 2.0)
				lmesh.position.x = -0.32 if spr.flip_h else 0.32
