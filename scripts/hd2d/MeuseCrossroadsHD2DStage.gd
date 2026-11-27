extends "res://scripts/hd2d/HD2DRegionHost.gd"

## Runtime HD-2D stage controller for Meuse Toll-Bridge & Noble Crossroads (`meuse_crossroads`).
## Pools 14 billboard citizen sprites (`_townsfolk_sprs`, auto-hidden by RageHD2DRenderer on ragdoll),
## 14 handheld night-lantern orbs (`_lantern_orbs`), dynamic lantern bulbs & pooled OmniLight3Ds
## driven by WorldClockWeather, Smithy forge coal pulse, and projected border signs.

const Builder := preload("res://scripts/hd2d/MeuseCrossroadsHD2DBuilder.gd")
const MapData := preload("res://scripts/regions/MeuseCrossroadsMapData.gd")

const CITIZEN_POOL_SIZE := 14

var _townsfolk_sprs: Array[Sprite3D] = []
var _lantern_orbs: Array[MeshInstance3D] = []


func _on_build_diorama() -> Dictionary:
	px_per_m = Builder.PX_PER_M
	default_pitch_deg = 33.5
	default_dist = 15.8
	default_fov_deg = 36.0
	vista_pitch_deg = 36.0
	vista_dist = 34.0
	vista_fov_deg = 42.0
	max_dist = 44.0
	boy_base_pixel_size = 0.056
	world_3d.name = "MeuseCrossroadsDiorama3D"
	return Builder.build_diorama(world_3d, region, assets)


func _ground_y_at(p2d: Vector2) -> float:
	return Builder.ground_y_at(p2d)


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return Builder.to_3d(p2d, y)


func _on_create_dynamic_actors() -> void:
	_townsfolk_sprs.clear()
	_lantern_orbs.clear()
	var fallback_tex: Texture2D = assets.get_tex("npc_city_burgher_0.png") if assets != null else null
	for _i in range(CITIZEN_POOL_SIZE):
		var tspr := HD2DLib.make_sprite3d(fallback_tex, "npc_city_burgher_0.png", 0.050, true, 0.0, true, true, 0.34, 0.22)
		tspr.visible = false
		world_3d.add_child(tspr)
		_townsfolk_sprs.append(tspr)

		var orb := HD2DLib.make_glow_bulb(Vector3.ZERO, 0.095, Color(1.0, 0.80, 0.38), 2.3)
		orb.visible = false
		world_3d.add_child(orb)
		_lantern_orbs.append(orb)


func _get_lantern_gain() -> float:
	var wc = GameState.get("world_clock")
	if wc != null and wc.has_method("get_lantern_gain"):
		return clampf(float(wc.call("get_lantern_gain")), 0.0, 1.5)
	var tree: SceneTree = get_tree()
	if tree != null and tree.root != null:
		var wc_node := tree.root.get_node_or_null("WorldClockWeather")
		if wc_node != null and wc_node.has_method("get_lantern_gain"):
			return clampf(float(wc_node.call("get_lantern_gain")), 0.0, 1.5)
	return 0.35


func _on_sync_stage(_delta: float, t_now: float) -> void:
	if region == null:
		return
	var lr = region.get("living_routines")
	if lr != null and lr.has_method("sync_hd2d"):
		lr.sync_hd2d(_townsfolk_sprs, _lantern_orbs, self, assets, t_now)
	else:
		for i in range(_townsfolk_sprs.size()):
			_townsfolk_sprs[i].visible = false
		for j in range(_lantern_orbs.size()):
			_lantern_orbs[j].visible = false

	_sync_forge_and_lanterns(t_now)


func _sync_forge_and_lanterns(t_now: float) -> void:
	var gain: float = _get_lantern_gain()

	var forge_glow = _handles.get("forge_glow")
	if forge_glow is MeshInstance3D:
		var fmi: MeshInstance3D = forge_glow as MeshInstance3D
		var fmat := fmi.material_override as StandardMaterial3D
		if fmat != null:
			fmat.emission_energy_multiplier = 2.4 + 0.65 * sin(t_now * 6.4) + 0.25 * cos(t_now * 11.2)

	var specs = _handles.get("lantern_specs", [])
	var candidates: Array = []
	if specs is Array:
		for sp_var in specs:
			if not (sp_var is Dictionary):
				continue
			var sp: Dictionary = sp_var
			var always_on: bool = bool(sp.get("always_on", false))
			var eff_gain: float = 1.0 if always_on else gain
			var bulb = sp.get("bulb")
			if bulb is MeshInstance3D:
				var bmi: MeshInstance3D = bulb as MeshInstance3D
				bmi.visible = eff_gain > 0.04
				var bmat := bmi.material_override as StandardMaterial3D
				if bmat != null:
					bmat.emission_energy_multiplier = 2.5 * maxf(0.15, eff_gain)
			if eff_gain > 0.06:
				candidates.append({
					"pos": Vector3(sp.get("pos3", Vector3.ZERO)),
					"color": Color(sp.get("color", Color(1.0, 0.80, 0.40))),
					"energy": float(sp.get("base_energy", 2.2)) * eff_gain,
					"range": float(sp.get("range", 8.8)),
					"attenuation": 1.48,
					"flicker_phase": float(sp.get("flicker_phase", 0.0)),
					"flicker_amp": 0.10 if always_on else 0.07,
					"priority_bias": 2.0 if always_on else 0.0,
				})

	# Include active handheld citizen lanterns in pooled light candidates at night
	if gain > 0.28:
		for oi in range(_lantern_orbs.size()):
			var orb: MeshInstance3D = _lantern_orbs[oi]
			if orb.visible:
				candidates.append({
					"pos": orb.position + Vector3(0.0, 0.16, 0.0),
					"color": Color(1.0, 0.78, 0.38),
					"energy": 1.35 * gain,
					"range": 6.4,
					"attenuation": 1.60,
					"flicker_phase": float(oi) * 0.91,
					"flicker_amp": 0.06,
				})

	sync_pooled_lights(candidates, _cam_focus, t_now, 36.0)


func _on_draw_extra_prompts(canvas: Node2D, font: Font, blocked: bool) -> void:
	if blocked or region == null or region.player == null or assets == null:
		return
	var ppos: Vector2 = region.get_player_local_pos()
	var west_ctr: Vector2 = MapData.WEST_PORTAL_RECT.get_center()
	if ppos.distance_to(west_ctr) <= 165.0:
		var sp_w = _project_world_pt(west_ctr, 1.85)
		if sp_w is Vector2:
			assets.draw_interact_bubble(canvas, sp_w, "< Old Heverlee Woods", font)

	var east_sign: Vector2 = MapData.NAMUR_SIGN_POS
	if ppos.distance_to(east_sign) <= 165.0:
		var sp_e = _project_world_pt(east_sign, 1.85)
		if sp_e is Vector2:
			assets.draw_interact_bubble(canvas, sp_e, "Namur Road >", font)
