extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D controller for Haunted Old Heverlee Woods (`old_heverlee`).
## Syncs Inquisitor scouts, enemy crossbow bolts, spark FX, ambush Gold-Sense aura,
## burnable dry bramble barrier, Overlook Campfire, Kestrel perch, and 6-slot pooled lights.

const DioramaBuilder := preload("res://scripts/hd2d/OldHeverleeHD2DBuilder.gd")
const MapData := preload("res://scripts/regions/OldHeverleeMapData.gd")

const MAX_SCOUT_SLOTS := 4
const MAX_BOLT_SLOTS := 12
const MAX_SPARK_SLOTS := 32

var _scout_slots: Array[Dictionary] = []
var _bolt_pool: Array[MeshInstance3D] = []
var _spark_pool: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = DioramaBuilder.PX_PER_M
	default_pitch_deg = 30.5
	default_dist = 21.5
	default_fov_deg = 39.0
	vista_pitch_deg = 35.0
	vista_dist = 38.0
	vista_fov_deg = 43.0
	max_dist = 46.0
	boy_base_pixel_size = 0.056
	world_3d.name = "OldHeverleeDiorama3D"
	return DioramaBuilder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return DioramaBuilder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return DioramaBuilder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_scout_slots.clear()
	for _i in range(MAX_SCOUT_SLOTS):
		var spr := HD2DLib.make_sprite3d(assets.get_tex("npc_watchman.png"), "npc_watchman.png", 0.054, true, 0.0, true, true, 0.34, 0.22)
		spr.visible = false
		world_3d.add_child(spr)
		var ring := HD2DLib.make_color_box(Vector3(0.68, 0.04, 0.68), Color(0.95, 0.72, 0.24), 0.5, Color(0.95, 0.72, 0.24), 1.2)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		world_3d.add_child(ring)
		_scout_slots.append({"spr": spr, "ring": ring})

	_bolt_pool.clear()
	var bolt_mat := StandardMaterial3D.new()
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mat.albedo_color = Color(0.96, 0.36, 0.26)
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.08, 0.08, 0.38)
	for _bi in range(MAX_BOLT_SLOTS):
		var bmi := MeshInstance3D.new()
		bmi.mesh = bmesh
		bmi.material_override = bolt_mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.visible = false
		world_3d.add_child(bmi)
		_bolt_pool.append(bmi)

	_spark_pool.clear()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.11, 0.11, 0.11)
	for _si in range(MAX_SPARK_SLOTS):
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color.WHITE
		var smi := MeshInstance3D.new()
		smi.mesh = smesh
		smi.material_override = smat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		world_3d.add_child(smi)
		_spark_pool.append(smi)


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	_sync_landmarks(t_now)
	_sync_scouts()
	_sync_bolts_and_sparks()
	_sync_lights(t_now)


func _sync_landmarks(t_now: float) -> void:
	var briar_spr = _handles.get("briar_spr")
	if briar_spr is Sprite3D:
		(briar_spr as Sprite3D).visible = not GameState.heverlee_briar_burned

	var ambush_halo = _handles.get("ambush_halo")
	if ambush_halo is MeshInstance3D:
		var halo := ambush_halo as MeshInstance3D
		halo.visible = not GameState.heverlee_ambush_inspected
		if halo.visible:
			var sc := 0.90 + 0.20 * sin(t_now * 3.8)
			halo.scale = Vector3(sc, sc, sc)

	var fire_spr = _handles.get("fire_spr")
	if fire_spr is Sprite3D:
		var fname := "prop_campfire_%d.png" % (int(t_now * 6.0) % 2)
		HD2DLib.apply_sprite3d_frame(fire_spr as Sprite3D, assets.get_tex(fname, "prop_campfire_0.png"), fname, 0.65)

	var kestrel_spr = _handles.get("kestrel_spr")
	if kestrel_spr is Sprite3D:
		var kspr := kestrel_spr as Sprite3D
		var show_k: bool = GameState.boy_heverlee_relic_found and not GameState.heverlee_kestrel_sent
		kspr.visible = show_k
		if show_k:
			var kname := "dragon_greyling_y5_%d.png" % (int(t_now * 4.0) % 2)
			HD2DLib.apply_sprite3d_frame(kspr, assets.get_tex(kname, "dragon_greyling_0.png"), kname)
			var ky := _ground_y_at(MapData.KESTREL_ROCK_POS) + sin(t_now * 3.0) * 0.04
			kspr.position = _to_3d(MapData.KESTREL_ROCK_POS, ky)


func _sync_scouts() -> void:
	var scouts: Array = region.scouts
	var slot_idx := 0
	for s in scouts:
		if slot_idx >= _scout_slots.size():
			break
		if not (s is Dictionary) or int(s.get("hp", 0)) <= 0:
			continue
		var slot: Dictionary = _scout_slots[slot_idx]
		slot_idx += 1
		var spr: Sprite3D = slot["spr"]
		var ring: MeshInstance3D = slot["ring"]
		var sp := Vector2(s.get("pos", Vector2.ZERO))
		var sdir := Vector2(s.get("dir", Vector2.DOWN))
		var ntex := "npc_inquisitor.png" if String(s.get("kind", "")) == "shield" else "npc_watchman.png"
		spr.visible = true
		spr.position = _to_3d(sp)
		spr.flip_h = sdir.rotated(_cam_yaw_cur).x < -0.1
		HD2DLib.apply_sprite3d_frame(spr, assets.get_tex(ntex), ntex)

		var bound := bool(s.get("permanently_bound", false))
		var snared := float(s.get("snared_t", 0.0)) > 0.0
		ring.visible = bound or snared
		if ring.visible:
			ring.position = _to_3d(sp, _ground_y_at(sp) + 0.05)
			var rmat := ring.material_override as StandardMaterial3D
			if rmat != null:
				var col := Color(0.95, 0.72, 0.24) if bound else Color(0.45, 0.90, 0.72)
				rmat.albedo_color = col
				rmat.emission = col

	for i in range(slot_idx, _scout_slots.size()):
		(_scout_slots[i]["spr"] as Sprite3D).visible = false
		(_scout_slots[i]["ring"] as MeshInstance3D).visible = false


func _sync_bolts_and_sparks() -> void:
	var bolts: Array = region.enemy_bolts
	for i in range(_bolt_pool.size()):
		var mi := _bolt_pool[i]
		if i < bolts.size():
			var b: Dictionary = bolts[i]
			var bp := Vector2(b.get("pos", Vector2.ZERO))
			var bdir := Vector2(b.get("dir", Vector2.RIGHT)).normalized()
			mi.visible = true
			mi.position = _to_3d(bp, _ground_y_at(bp) + 0.55)
			if bdir.length_squared() > 0.01:
				mi.look_at(mi.position + Vector3(bdir.x, 0.0, bdir.y), Vector3.UP)
		else:
			mi.visible = false

	var sparks: Array = region.fx_sparks
	for si in range(_spark_pool.size()):
		var smi := _spark_pool[si]
		if si < sparks.size():
			var sp: Dictionary = sparks[si]
			var c: Color = sp.get("col", Color.WHITE)
			var a := clampf(float(sp.get("life", 0.0)) / maxf(0.01, float(sp.get("max_life", 0.55))), 0.0, 1.0)
			var p2 := Vector2(sp.get("pos", Vector2.ZERO))
			smi.visible = true
			smi.position = _to_3d(p2, _ground_y_at(p2) + 0.35)
			smi.scale = Vector3.ONE * clampf(float(sp.get("sz", 2.5)) * 0.35 * a, 0.2, 1.5)
			var mat := smi.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_color = Color(c.r, c.g, c.b, a)
		else:
			smi.visible = false


func _sync_lights(t_now: float) -> void:
	var candidates: Array = [
		{
			"pos": _to_3d(MapData.OVERLOOK_FIRE_POS, _ground_y_at(MapData.OVERLOOK_FIRE_POS) + 0.85),
			"color": Color(1.0, 0.72, 0.30),
			"energy": 3.0,
			"range": 10.5,
			"attenuation": 1.4,
			"flicker_phase": 0.4,
			"flicker_amp": 0.11,
			"priority_bias": 2.0,
		},
		{
			"pos": _to_3d(MapData.CIPHER_TABLE_POS, 1.05),
			"color": Color(1.0, 0.80, 0.42),
			"energy": 2.1,
			"range": 8.0,
			"attenuation": 1.5,
			"flicker_phase": 1.7,
			"flicker_amp": 0.07,
		},
		{
			"pos": _to_3d(MapData.SHRINE_DOOR_RECT.get_center(), 1.15),
			"color": Color(0.96, 0.82, 0.44),
			"energy": 1.85,
			"range": 8.2,
			"attenuation": 1.5,
			"flicker_phase": 3.1,
			"flicker_amp": 0.05,
		},
	]
	sync_pooled_lights(candidates, _cam_focus, t_now, 42.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, _blocked: bool) -> void:
	if region == null or region.player == null:
		return
	var ppos: Vector2 = region.player.position
	for vp in region.walk_portals:
		if not (vp is Dictionary):
			continue
		var d: Dictionary = vp
		var r := Rect2(d.get("rect", Rect2()))
		var center := r.get_center()
		if ppos.distance_to(center) <= 82.0:
			var label := str(d.get("label", ""))
			if label != "":
				var sp = _project_world_pt(center, 1.90)
				if sp is Vector2:
					assets.draw_interact_bubble(canvas, sp, label, font)
