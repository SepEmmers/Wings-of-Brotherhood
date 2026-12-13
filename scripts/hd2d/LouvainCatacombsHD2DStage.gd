extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Louvain Abbey Cathedral & Catacombs (`louvain_catacombs`).
## Manages the 3-floor dungeon wings (Nave, Catacombs, Library), clean camera snaps
## on floor transitions, sliding High Altar & 16 sarcophagi, dart bolts, flame halos,
## and 6-slot pooled interior lighting.

const DioramaBuilder := preload("res://scripts/hd2d/LouvainCatacombsHD2DBuilder.gd")
const MapData := preload("res://scripts/regions/LouvainCatacombsMapData.gd")

const MAX_BOLT_SLOTS := 12

var _last_floor: int = -1
var _bolt_pool: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 36.0
	default_dist = 14.0
	default_fov_deg = 38.0
	vista_pitch_deg = 40.0
	vista_dist = 18.0
	min_dist = 6.5
	max_dist = 20.0
	world_3d.name = "LouvainCatacombsDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_bolt_pool.clear()
	for i in range(MAX_BOLT_SLOTS):
		var bolt := HD2DLib.make_color_box(Vector3(0.08, 0.08, 0.42), Color(0.95, 0.36, 0.28), 0.35, Color(0.95, 0.36, 0.28), 1.4)
		bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bolt.name = "TrapBolt_%d" % i
		bolt.visible = false
		world_3d.add_child(bolt)
		_bolt_pool.append(bolt)


func on_region_enter(opts: Dictionary = {}) -> void:
	_last_floor = -1
	if region != null:
		var fl: int = clampi(int(region.current_floor), 0, 2)
		_apply_floor_isolation(fl)
		_apply_room_camera_bounds(fl)
		_last_floor = fl
	super.on_region_enter(opts)


func _apply_floor_isolation(active_floor: int) -> void:
	var floor_roots: Dictionary = _handles.get("floor_roots", {})
	for k in floor_roots.keys():
		var fr = floor_roots[k]
		if fr is Node3D:
			(fr as Node3D).visible = (int(k) == active_floor)


func _apply_room_camera_bounds(active_floor: int) -> void:
	if has_method("set_interior_room_bounds"):
		var bounds: Array[Rect2] = MapData.get_chamber_bounds()
		var b2d: Rect2 = bounds[clampi(active_floor, 0, bounds.size() - 1)]
		var p0: Vector3 = _to_3d(b2d.position, 0.0)
		var p1: Vector3 = _to_3d(b2d.end, 0.0)
		var room_xz := Rect2(minf(p0.x, p1.x), minf(p0.z, p1.z), absf(p1.x - p0.x), absf(p1.z - p0.z))
		call("set_interior_room_bounds", room_xz)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	var fl: int = clampi(int(region.current_floor), 0, 2)
	if fl != _last_floor:
		_last_floor = fl
		_cam_snapped = false
		_apply_floor_isolation(fl)
		_apply_room_camera_bounds(fl)

	_sync_mood(fl)
	if fl == 0:
		_sync_wing0_nave(t_now)
	elif fl == 1:
		_sync_wing1_catacombs(t_now)
	else:
		_sync_wing2_library()
	_sync_lights(fl, t_now)


func _sync_mood(fl: int) -> void:
	var env_pack: Dictionary = _handles.get("env_pack", {})
	var sun: DirectionalLight3D = env_pack.get("sun")
	var env: Environment = env_pack.get("env")
	if fl == 0:
		var k: float = float(region.nave_candles_lit_count()) / 4.0
		if sun != null:
			sun.light_energy = lerpf(0.32, 0.58, k)
			sun.light_color = Color(0.68, 0.76, 0.96).lerp(Color(0.94, 0.88, 0.80), k)
		if env != null:
			env.ambient_light_energy = lerpf(0.32, 0.48, k)
	elif fl == 1:
		if sun != null:
			sun.light_energy = 0.26
			sun.light_color = Color(0.60, 0.68, 0.88)
		if env != null:
			env.ambient_light_energy = 0.28
	else:
		if sun != null:
			sun.light_energy = 0.48
			sun.light_color = Color(0.92, 0.84, 0.74)
		if env != null:
			env.ambient_light_energy = 0.44


func _sync_wing0_nave(t_now: float) -> void:
	var slide_k: float = float(region.altar_slide_k)
	var altar_pivot = _handles.get("high_altar_pivot")
	if altar_pivot is Node3D:
		(altar_pivot as Node3D).position = _to_3d(MapData.ALTAR_POS + Vector2(-64.0 * slide_k, 0.0), 0.0)
	var stairs = _handles.get("nave_crypt_stairs")
	if stairs is Node3D:
		(stairs as Node3D).visible = slide_k > 0.05

	var flames: Array = _handles.get("nave_candle_flames", [])
	for i in range(flames.size()):
		var fg: Node3D = flames[i]
		var lit: bool = i < region.nave_candles.size() and bool(region.nave_candles[i])
		fg.visible = lit
		if lit:
			var sc := 0.92 + 0.10 * sin(t_now * 9.0 + float(i) * 1.7)
			fg.scale = Vector3(sc, sc, sc)


func _sync_wing1_catacombs(t_now: float) -> void:
	var tflames: Array = _handles.get("crypt_torch_flames", [])
	for i in range(tflames.size()):
		var tf: Node3D = tflames[i]
		var lit: bool = i < region.crypt_torches.size() and bool(region.crypt_torches[i])
		tf.visible = lit
		if lit:
			var sc := 0.90 + 0.12 * sin(t_now * 8.5 + float(i) * 2.1)
			tf.scale = Vector3(sc, sc, sc)

	var graves: Dictionary = _handles.get("crypt_graves", {})
	var traps: Dictionary = _handles.get("crypt_traps", {})
	for g: Dictionary in MapData.get_graves_data():
		var gid := String(g["id"])
		var gp := Vector2(g["pos"])
		var off_y: float = float(region.grave_anim_offsets.get(gid, 0.0))
		if graves.has(gid):
			var sarc: Node3D = graves[gid]
			sarc.position = _to_3d(gp + Vector2(0.0, -off_y), 0.0)
		if traps.has(gid):
			var spk: Node3D = traps[gid]
			var revealed: bool = bool(region.grave_states.get(gid, false))
			spk.visible = revealed
			if revealed:
				var sprung: bool = float(region.under_grave_traps.get(gid, 0.0)) > 0.0
				spk.position.y = 0.06 if sprung else -0.14

	var lad = _handles.get("crypt_library_ladder")
	if lad is Node3D:
		(lad as Node3D).visible = GameState.louvain_crypt_ladder_open

	var tr_node = _handles.get("crypt_treasure_node")
	if tr_node is Node3D:
		(tr_node as Node3D).visible = GameState.louvain_crypt_treasure_open
	var tr_spr = _handles.get("crypt_treasure_spr")
	if tr_spr is Sprite3D:
		var ch_name := "prop_treasure_chest_open.png" if GameState.louvain_crypt_treasure_taken else "prop_treasure_chest_closed.png"
		HD2DLib.apply_sprite3d_frame(tr_spr as Sprite3D, assets.get_tex(ch_name), ch_name, 0.15)
	var tr_halo = _handles.get("crypt_treasure_halo")
	if tr_halo is MeshInstance3D:
		(tr_halo as MeshInstance3D).visible = GameState.louvain_crypt_treasure_open and not GameState.louvain_crypt_treasure_taken

	var bolts: Array = region.trap_bolts
	for bi in range(_bolt_pool.size()):
		var bmi: MeshInstance3D = _bolt_pool[bi]
		if bi < bolts.size() and int(region.current_floor) == 1:
			var db: Dictionary = bolts[bi]
			var bp := Vector2(db["pos"])
			var bd := Vector2(db["dir"])
			bmi.visible = true
			bmi.position = _to_3d(bp, 0.58)
			if bd.length_squared() > 0.01:
				bmi.look_at(bmi.position + Vector3(bd.x, 0.0, bd.y), Vector3.UP)
		else:
			bmi.visible = false


func _sync_wing2_library() -> void:
	var halos: Dictionary = _handles.get("library_lectern_halos", {})
	if halos.has("1422"):
		(halos["1422"] as MeshInstance3D).visible = GameState.louvain_found_1422
	if halos.has("1426"):
		(halos["1426"] as MeshInstance3D).visible = GameState.louvain_found_1426


func _sync_lights(fl: int, t_now: float) -> void:
	var candidates: Array = []
	if fl == 0:
		var candles := MapData.get_nave_candles()
		for i in range(candles.size()):
			if i < region.nave_candles.size() and bool(region.nave_candles[i]):
				candidates.append({
					"pos": _to_3d(candles[i], 1.25),
					"color": Color(1.0, 0.78, 0.38),
					"energy": 2.8,
					"range": 9.5,
					"attenuation": 1.4,
					"flicker_phase": float(i) * 1.4,
					"flicker_amp": 0.10,
					"priority_bias": 2.0,
				})
	elif fl == 1:
		var torches := MapData.get_crypt_torches()
		for i in range(torches.size()):
			if i < region.crypt_torches.size() and bool(region.crypt_torches[i]):
				candidates.append({
					"pos": _to_3d(torches[i], 1.25),
					"color": Color(1.0, 0.72, 0.32),
					"energy": 2.9,
					"range": 9.5,
					"attenuation": 1.4,
					"flicker_phase": float(i) * 1.7,
					"flicker_amp": 0.11,
					"priority_bias": 2.0,
				})
	else:
		for lp: Vector2 in [
			Vector2(2124, 290), Vector2(2676, 290), Vector2(2400, 420),
			Vector2(2124, 590), Vector2(2676, 590), Vector2(2400, 720),
		]:
			candidates.append({
				"pos": _to_3d(lp, 1.45),
				"color": Color(1.0, 0.80, 0.44),
				"energy": 2.2,
				"range": 8.5,
				"attenuation": 1.45,
				"flicker_phase": lp.x * 0.01,
				"flicker_amp": 0.05,
			})
	sync_pooled_lights(candidates, _cam_focus, t_now, 28.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if blocked or region == null or region.player == null or not region.player.visible:
		return
	var ppos: Vector2 = region.player.position
	var cmd_k := GameState.get_action_key_label("dragon_command")
	var push_k := GameState.get_action_key_label("rope_action")
	if int(region.current_floor) == 0:
		var candles := MapData.get_nave_candles()
		for i in range(candles.size()):
			if not bool(region.nave_candles[i]) and ppos.distance_to(candles[i]) <= 86.0:
				var sp = _project_world_pt(candles[i], 1.85)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, "[%s] Light Altar Candle" % cmd_k, font)
				return
	elif int(region.current_floor) == 1:
		var torches := MapData.get_crypt_torches()
		for i in range(torches.size()):
			if not bool(region.crypt_torches[i]) and ppos.distance_to(torches[i]) <= 86.0:
				var sp = _project_world_pt(torches[i], 1.85)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, "[%s] Kindle Crypt Torch" % cmd_k, font)
				return
		var g_near: Dictionary = region.find_pushable_grave_near(ppos)
		if not g_near.is_empty():
			var sp = _project_world_pt(Vector2(g_near["pos"]), 1.55)
			if sp is Vector2:
				assets.draw_interact_bubble(canvas, sp, "[%s] Push Tomb Slab" % push_k, font)
