extends Node

## Shared runtime host for Octopath-style HD-2D 3D dioramas.
## Manages the CanvasLayer 1 SubViewport + tilt-shift post-process, persistent &
## override 2D/HD-2D toggle state ([H] / Settings), rigid follow spherical orbit
## camera (RMB/MMB/Arrows with Arrow X/Y invert + Scroll zoom + [O] Vista/Reset),
## PlayerBoy 3D mirroring, projected prompt bubbles, and a 6-slot OmniLight3D pooler
## compliant with Godot 4.3 GL Compatibility per-surface light caps.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const CameraRig := preload("res://scripts/hd2d/HD2DCameraRig.gd")
const MeshBatcher := preload("res://scripts/hd2d/HD2DMeshBatcher.gd")
const MAX_POOLED_LIGHTS := 6

var region = null
var assets = null
var wide_vista: bool = false
var _region_active: bool = false
var _force_mode: int = 0  # 0 = follow GameState.hd2d_mode_enabled, 1 = force HD-2D, -1 = force 2D

var default_yaw_deg: float = 0.0
var default_pitch_deg: float = 34.5
var default_dist: float = 15.2
var default_fov_deg: float = 34.0
var vista_pitch_deg: float = 38.0
var vista_dist: float = 27.5
var vista_fov_deg: float = 36.0
var min_pitch_deg: float = 8.0
var max_pitch_deg: float = 74.0
var min_dist: float = 4.5
var max_dist: float = 32.0
var px_per_m: float = 48.0
var boy_base_pixel_size: float = 0.056
var camera_collision_enabled: bool = true

var canvas_layer: CanvasLayer
var viewport_container: SubViewportContainer
var subviewport: SubViewport
var world_3d: Node3D
var cam_3d: Camera3D
var tilt_mat: ShaderMaterial
var prompt_overlay: _PromptOverlay

var _handles: Dictionary = {}
var _boy_spr: Sprite3D
var _boy_carry_spr: Sprite3D
var _boy_sling_spr: Sprite3D
var _boy_held_spr: Sprite3D
var _slash_spr: Sprite3D
var _rope_mesh: MeshInstance3D
var _comp_spr: Sprite3D
var _comp_eat_morsel_spr: Sprite3D
var _comp_gold_sense_halo: MeshInstance3D
var _comp_ember_orbs: Array[MeshInstance3D] = []
var _pooled_lights: Array[OmniLight3D] = []
var _cutaway_walls: Array[Node3D] = []

var _cam_rig: CameraRig = CameraRig.new()
var _cam_snapped: bool = false
var _cam_focus: Vector3 = Vector3.ZERO
var _cam_yaw: float = 0.0
var _cam_yaw_cur: float = 0.0
var _cam_pitch: float = deg_to_rad(34.5)
var _cam_pitch_cur: float = deg_to_rad(34.5)
var _cam_dist: float = 15.2
var _cam_dist_cur: float = 15.2
var _mouse_dragging: bool = false
var _drag_button: int = 0
var _drag_total_px: float = 0.0
var _saved_arrow_events: Dictionary = {}
var _arrows_captured: bool = false
var _last_blur_strength: float = -1.0
var _last_focus_band: float = -1.0


class _PromptOverlay extends Node2D:
	var stage = null

	func _draw() -> void:
		if stage == null or not stage.is_stage_visible():
			return
		stage.draw_projected_prompts(self)


func setup(region_ref, assets_ref) -> void:
	region = region_ref
	assets = assets_ref
	_cam_yaw = deg_to_rad(default_yaw_deg)
	_cam_yaw_cur = _cam_yaw
	_cam_pitch = deg_to_rad(default_pitch_deg)
	_cam_pitch_cur = _cam_pitch
	_cam_dist = default_dist
	_cam_dist_cur = _cam_dist
	if DisplayServer.get_name() == "headless":
		return

	canvas_layer = CanvasLayer.new()
	canvas_layer.name = "HD2DLayer"
	canvas_layer.layer = 1
	canvas_layer.visible = false
	add_child(canvas_layer)

	viewport_container = SubViewportContainer.new()
	viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tilt_mat = ShaderMaterial.new()
	tilt_mat.shader = load("res://assets/shaders/hd2d_tilt_shift.gdshader")
	viewport_container.material = tilt_mat
	canvas_layer.add_child(viewport_container)

	subviewport = SubViewport.new()
	subviewport.own_world_3d = true
	subviewport.size = Vector2i(1280, 720)
	subviewport.msaa_3d = Viewport.MSAA_DISABLED
	subviewport.positional_shadow_atlas_size = 0
	subviewport.handle_input_locally = false
	subviewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport_container.add_child(subviewport)

	world_3d = Node3D.new()
	world_3d.name = "DioramaWorld3D"
	subviewport.add_child(world_3d)

	cam_3d = Camera3D.new()
	cam_3d.fov = default_fov_deg
	cam_3d.near = 0.45
	cam_3d.far = 160.0
	cam_3d.current = true
	world_3d.add_child(cam_3d)

	_handles = _on_build_diorama()
	_cam_rig.rebuild_occluders(world_3d)
	_cam_rig.reset_state(default_dist)
	MeshBatcher.bake_static_diorama_meshes(world_3d, _handles, 24.0)
	_cam_rig.mark_queued_free_as_static_baked()
	_init_light_pool()
	_create_boy_3d_actors()
	_on_create_dynamic_actors()

	prompt_overlay = _PromptOverlay.new()
	prompt_overlay.stage = self
	canvas_layer.add_child(prompt_overlay)
	_sync_visibility()


func _exit_tree() -> void:
	_set_arrow_keys_captured(false)


func _on_build_diorama() -> Dictionary:
	return {}


func _on_create_dynamic_actors() -> void:
	pass


func _on_sync_stage(_delta: float, _t_now: float) -> void:
	pass


func _should_hide_stage() -> bool:
	return false


func _ground_y_at(_p2d: Vector2) -> float:
	return 0.0


func _to_3d(p2d: Vector2, y_val: float = NAN) -> Vector3:
	var y: float = _ground_y_at(p2d) if is_nan(y_val) else y_val
	return Vector3(p2d.x / px_per_m, y, p2d.y / px_per_m)


func _from_3d_xz(pos3: Vector3) -> Vector2:
	var origin3 := _to_3d(Vector2.ZERO, 0.0)
	return Vector2((pos3.x - origin3.x) * px_per_m, (pos3.z - origin3.z) * px_per_m)


func _ground_y_at_3d(pos3: Vector3) -> float:
	return _ground_y_at(_from_3d_xz(pos3))


func rebuild_camera_occluders() -> void:
	if _cam_rig != null and world_3d != null:
		_cam_rig.rebuild_occluders(world_3d)


func _get_boy_carry_fallback_tex() -> String:
	return "prop_dragon_egg_held.png"


func _compute_camera_focus() -> Dictionary:
	var ppos: Vector2 = region.player.position if (region != null and region.player != null) else Vector2.ZERO
	var focus2: Vector2 = ppos
	var focus_y: float = _ground_y_at(ppos) + 0.85
	var dist_mult := 1.0
	var is_dlg: bool = region != null and region.ui != null and region.ui.dialogue_active and not region.ui.cutscene_active
	var comp = region.director.companion if (region != null and region.director != null) else null
	if is_dlg and region.last_interacted_pos is Vector2:
		var ipos: Vector2 = region.last_interacted_pos
		if ipos.is_finite() and ipos.distance_to(ppos) <= 190.0:
			focus2 = ppos.lerp(ipos, 0.45)
	elif not is_dlg and comp != null and comp.is_companion_enabled() and GameState.active_perspective != "anna":
		if comp._cmd_phase != "":
			var cpos: Vector2 = comp.global_position
			var c_tgt: Vector2 = comp._cmd_target_pos
			var cmd_mid: Vector2 = cpos.lerp(c_tgt, 0.55)
			focus2 = ppos.lerp(cmd_mid, 0.42)
			dist_mult = 0.94
		elif comp._eat_active:
			var epos: Vector2 = comp.global_position
			focus2 = ppos.lerp(epos, 0.38)
			dist_mult = 0.88
	return {"pos2": focus2, "focus_y": focus_y, "is_dlg": is_dlg, "dist_mult": dist_mult}


func _on_draw_extra_prompts(_canvas: Node2D, _font: Font, _blocked: bool) -> void:
	pass


func _init_light_pool() -> void:
	_pooled_lights = HD2DLib.create_light_pool(world_3d, MAX_POOLED_LIGHTS)


func hide_pooled_lights() -> void:
	for lgt: OmniLight3D in _pooled_lights:
		if lgt != null:
			lgt.visible = false


func sync_pooled_lights(candidates: Array, focus_pos3: Vector3, t_now: float, max_dist: float = 28.0) -> void:
	HD2DLib.sync_light_pool(_pooled_lights, candidates, focus_pos3, cam_3d, t_now, max_dist)


func make_vision_cone_instance() -> Dictionary:
	var cone_mesh := ArrayMesh.new()
	var cone_mi := MeshInstance3D.new()
	cone_mi.mesh = cone_mesh
	cone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone_mi.visible = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = Color.WHITE
	mat.render_priority = 4
	cone_mi.material_override = mat
	if world_3d != null:
		world_3d.add_child(cone_mi)
	return {"mi": cone_mi, "mesh": cone_mesh}


func build_vision_cone_mesh(
	cone_mesh: ArrayMesh,
	origin2: Vector2,
	facing: Vector2,
	max_dist: float,
	half_fov: float,
	blockers: Array[Rect2],
	col: Color,
	y_height: float = 0.085,
	segs: int = 18
) -> void:
	if cone_mesh == null or region == null:
		return
	cone_mesh.clear_surfaces()
	var dir_n := facing.normalized() if facing.length_squared() > 0.001 else Vector2.DOWN
	var base_ang := dir_n.angle()
	var edge_col := Color(col.r, col.g, col.b, col.a * 0.45)
	var origin3 := _to_3d(origin2, y_height)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var prev3 := origin3
	for k in range(segs + 1):
		var a := base_ang - half_fov + (half_fov * 2.0) * (float(k) / float(segs))
		var rdir := Vector2.from_angle(a)
		var hit2: Vector2 = region.cast_vision_ray(origin2, rdir, max_dist, blockers)
		var cur3 := _to_3d(hit2, y_height)
		if k > 0:
			verts.append(origin3)
			verts.append(prev3)
			verts.append(cur3)
			cols.append(col)
			cols.append(edge_col)
			cols.append(edge_col)
		prev3 = cur3
	if verts.size() >= 3:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		cone_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _create_boy_3d_actors() -> void:
	var init_tex_name := "boy17_down_0.png" if GameState.boy_age >= 17 else "boy_down_0.png"
	_boy_spr = HD2DLib.make_sprite3d(assets.get_tex(init_tex_name, "boy_down_0.png"), init_tex_name, boy_base_pixel_size, true, 0.0, true, true, 0.36, 0.24)
	world_3d.add_child(_boy_spr)

	var carry_fb := _get_boy_carry_fallback_tex()
	_boy_carry_spr = HD2DLib.make_sprite3d(assets.get_tex(carry_fb), carry_fb, 0.048, false)
	_boy_carry_spr.visible = false
	world_3d.add_child(_boy_carry_spr)

	_boy_sling_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_hatchling_sling_down.png", carry_fb), "prop_hatchling_sling_down.png", 0.048, false)
	_boy_sling_spr.visible = false
	world_3d.add_child(_boy_sling_spr)

	_boy_held_spr = HD2DLib.make_sprite3d(assets.get_tex(carry_fb), carry_fb, 0.044, false, 0.25)
	_boy_held_spr.visible = false
	world_3d.add_child(_boy_held_spr)

	_slash_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_slash_arc.png"), "prop_slash_arc.png", 0.052, false, 1.4, false)
	_slash_spr.rotation_degrees.x = -55.0
	_slash_spr.visible = false
	world_3d.add_child(_slash_spr)

	_rope_mesh = HD2DLib.make_color_box(Vector3(0.08, 0.08, 1.0), Color(0.84, 0.70, 0.40), 0.75)
	_rope_mesh.visible = false
	world_3d.add_child(_rope_mesh)

	_comp_spr = HD2DLib.make_sprite3d(assets.get_tex("dragon_gold_s1_down_0.png"), "dragon_gold_s1_down_0.png", 0.048, true, 0.0, true, true, 0.30, 0.20)
	_comp_spr.visible = false
	world_3d.add_child(_comp_spr)

	_comp_eat_morsel_spr = HD2DLib.make_sprite3d(assets.get_tex("prop_meat_cut.png"), "prop_meat_cut.png", 0.044, false)
	_comp_eat_morsel_spr.visible = false
	world_3d.add_child(_comp_eat_morsel_spr)

	_comp_gold_sense_halo = HD2DLib.make_soft_glow_halo(Vector3.ZERO, 0.48, Color(0.98, 0.84, 0.34), 0.34)
	_comp_gold_sense_halo.visible = false
	world_3d.add_child(_comp_gold_sense_halo)

	_comp_ember_orbs.clear()
	for _i in range(12):
		var orb := HD2DLib.make_glow_bulb(Vector3.ZERO, 0.09, Color(1.0, 0.68, 0.24), 2.6)
		orb.visible = false
		world_3d.add_child(orb)
		_comp_ember_orbs.append(orb)


func is_hd2d_active() -> bool:
	if _force_mode > 0:
		return true
	if _force_mode < 0:
		return false
	return GameState.hd2d_mode_enabled


func is_stage_visible() -> bool:
	if not _region_active or not is_hd2d_active() or canvas_layer == null:
		return false
	if _should_hide_stage():
		return false
	return true


func on_region_enter(opts: Dictionary = {}) -> void:
	_region_active = true
	if bool(opts.get("force_2d", false)):
		_force_mode = -1
	elif bool(opts.get("force_hd2d", false)):
		_force_mode = 1
	else:
		_force_mode = 0
	_mouse_dragging = false
	_collect_cutaway_walls()
	set_wide_vista(bool(opts.get("wide_vista", false)))
	_sync_visibility()
	step(0.0, Time.get_ticks_msec() * 0.001)
	snap_camera()


func on_region_exit() -> void:
	_region_active = false
	_force_mode = 0
	_mouse_dragging = false
	_sync_visibility()


func set_hd2d_enabled(enabled: bool, persist: bool = false) -> void:
	_mouse_dragging = false
	if persist:
		_force_mode = 0
		GameState.hd2d_mode_enabled = enabled
		GameState.apply_and_save_settings()
	else:
		_force_mode = 1 if enabled else -1
	_sync_visibility()
	if is_stage_visible():
		step(0.0, Time.get_ticks_msec() * 0.001)


func clear_hd2d_override() -> void:
	_force_mode = 0
	_sync_visibility()


func set_wide_vista(wide: bool) -> void:
	wide_vista = wide
	_cam_yaw = deg_to_rad(default_yaw_deg)
	_cam_pitch = deg_to_rad(vista_pitch_deg if wide else default_pitch_deg)
	_cam_dist = vista_dist if wide else default_dist
	_cam_snapped = false


func set_orbit(yaw_deg: float, pitch_deg: float, dist: float) -> void:
	_cam_yaw = deg_to_rad(yaw_deg)
	_cam_pitch = clampf(deg_to_rad(pitch_deg), deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_cam_dist = clampf(dist, min_dist, max_dist)
	wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
	snap_camera()


func _sync_visibility() -> void:
	var vis := is_stage_visible()
	if canvas_layer != null:
		canvas_layer.visible = vis
	if subviewport != null:
		subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if vis else SubViewport.UPDATE_DISABLED
	if region != null and region.has_method("sync_2d_canvas_for_hd2d"):
		region.sync_2d_canvas_for_hd2d(vis)
	_set_arrow_keys_captured(vis)
	if not vis and region != null and region.player != null:
		if region.player.has_method("set_camera_yaw"):
			region.player.set_camera_yaw(0.0)
		else:
			region.player.set("camera_yaw_rad", 0.0)


func _set_arrow_keys_captured(capture: bool) -> void:
	if capture:
		if _arrows_captured or DisplayServer.get_name() == "headless":
			return
		_saved_arrow_events.clear()
		for action_name: String in ["move_up", "move_down", "move_left", "move_right"]:
			if not InputMap.has_action(action_name):
				continue
			var saved: Array[InputEvent] = []
			for ev: InputEvent in InputMap.action_get_events(action_name):
				if ev is InputEventKey:
					var kev := ev as InputEventKey
					var kc := kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode
					if kc in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
						saved.append(ev)
			for ev in saved:
				InputMap.action_erase_event(action_name, ev)
			if not saved.is_empty():
				_saved_arrow_events[action_name] = saved
		_arrows_captured = true
	else:
		if not _arrows_captured:
			return
		for action_name: String in _saved_arrow_events.keys():
			if not InputMap.has_action(action_name):
				continue
			var existing := InputMap.action_get_events(action_name)
			for ev: InputEvent in _saved_arrow_events[action_name]:
				if not existing.has(ev):
					InputMap.action_add_event(action_name, ev)
		_saved_arrow_events.clear()
		_arrows_captured = false


func _ensure_setup_valid() -> bool:
	return canvas_layer != null and cam_3d != null


func snap_camera() -> void:
	_cam_yaw_cur = _cam_yaw
	_cam_pitch_cur = _cam_pitch
	_cam_dist_cur = _cam_dist
	if _cam_rig != null:
		var ppos3 := _to_3d(region.player.position) if (region != null and region.player != null) else Vector3.ZERO
		_cam_rig.reset_state(_cam_dist, ppos3)
	_cam_snapped = false
	_update_camera(1.0)


func handle_input(event: InputEvent) -> bool:
	if not _ensure_setup_valid() or not _region_active:
		return false
	if region != null and region.ui != null and region.ui.is_blocking_gameplay():
		_mouse_dragging = false
		return false
	if _should_hide_stage():
		_mouse_dragging = false
		return false

	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_H:
			set_hd2d_enabled(not is_hd2d_active(), true)
			SoundManager.play_ui_click()
			if prompt_overlay != null:
				prompt_overlay.queue_redraw()
			return true
		if kev.keycode == KEY_O and is_hd2d_active():
			set_wide_vista(not wide_vista)
			SoundManager.play_ui_click()
			if prompt_overlay != null:
				prompt_overlay.queue_redraw()
			return true

	if not is_stage_visible():
		return false

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_dist = clampf(_cam_dist - 1.35, min_dist, max_dist)
			wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_dist = clampf(_cam_dist + 1.35, min_dist, max_dist)
			wide_vista = _cam_dist >= (default_dist + vista_dist) * 0.65
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_mouse_dragging = true
				_drag_button = mb.button_index
				_drag_total_px = 0.0
				return true
			elif _mouse_dragging and mb.button_index == _drag_button:
				_mouse_dragging = false
				if _drag_button == MOUSE_BUTTON_MIDDLE and _drag_total_px <= 6.0:
					wide_vista = false
					_cam_yaw = deg_to_rad(default_yaw_deg)
					_cam_pitch = deg_to_rad(default_pitch_deg)
					_cam_dist = default_dist
					SoundManager.play_ui_click()
				elif _drag_button == MOUSE_BUTTON_RIGHT and _drag_total_px <= 6.0 and region.player != null:
					var p = region.player
					if bool(p.get("can_move")) and bool(p.get("allow_tools")) and GameState.rope_unlocked and not GameState.carrying_crate and float(p.get("rope_timer")) <= 0.0 and float(p.get("dodge_timer")) <= 0.0:
						p.call("_trigger_rope_cast")
				return true

	if event is InputEventMouseMotion and _mouse_dragging:
		var mm := event as InputEventMouseMotion
		_drag_total_px += mm.relative.length()
		_cam_yaw -= mm.relative.x * 0.0065
		_cam_pitch = clampf(_cam_pitch + mm.relative.y * 0.0055, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		return true

	return false


func step(delta: float, t_now: float) -> void:
	if not _ensure_setup_valid():
		return
	_sync_visibility()
	if not is_stage_visible():
		return

	_on_sync_stage(delta, t_now)
	_update_camera(delta)
	sync_player_3d()
	sync_companion_3d(t_now)
	if prompt_overlay != null:
		prompt_overlay.queue_redraw()


func sync_player_3d() -> void:
	if region == null or region.player == null or _boy_spr == null:
		return
	var p: CharacterBody2D = region.player
	var show_p: bool = p.visible and not bool(p.get("cutscene_hidden"))
	_boy_spr.visible = show_p
	var gy: float = _ground_y_at(p.position)
	_boy_spr.position = _to_3d(p.position, gy)
	var p_spr: Sprite2D = p.get("sprite")
	if p_spr != null and p_spr.texture != null:
		var fname := HD2DLib.resolve_tex_name(assets, p_spr.texture)
		HD2DLib.apply_sprite3d_frame(_boy_spr, p_spr.texture, fname)
		_boy_spr.flip_h = p_spr.flip_h
		_boy_spr.modulate = p_spr.modulate
		_boy_spr.pixel_size = boy_base_pixel_size * (1.07 if GameState.boy_age >= 17 else 1.0)

	var right_xz := Vector3(cos(_cam_yaw_cur), 0.0, -sin(_cam_yaw_cur))
	var fwd_xz := Vector3(sin(_cam_yaw_cur), 0.0, cos(_cam_yaw_cur))

	var carry_spr: Sprite2D = p.get("carry_prop_sprite")
	if carry_spr != null and carry_spr.visible and carry_spr.texture != null and show_p:
		_boy_carry_spr.visible = true
		var cname := HD2DLib.resolve_tex_name(assets, carry_spr.texture)
		HD2DLib.apply_sprite3d_frame(_boy_carry_spr, carry_spr.texture, cname)
		_boy_carry_spr.flip_h = carry_spr.flip_h
		var off2: Vector2 = carry_spr.position
		var z_off: float = 0.12 if carry_spr.z_index >= 2 else -0.10
		_boy_carry_spr.position = _boy_spr.position + right_xz * (off2.x / px_per_m) + Vector3(0.0, maxf(0.12, -off2.y / px_per_m - 0.08), 0.0) + fwd_xz * z_off
	else:
		_boy_carry_spr.visible = false

	var sling_spr: Sprite2D = p.get("sling_sprite")
	if sling_spr != null and sling_spr.visible and sling_spr.texture != null and show_p:
		_boy_sling_spr.visible = true
		var sname := HD2DLib.resolve_tex_name(assets, sling_spr.texture)
		HD2DLib.apply_sprite3d_frame(_boy_sling_spr, sling_spr.texture, sname)
		_boy_sling_spr.flip_h = sling_spr.flip_h
		var soff2: Vector2 = sling_spr.position
		var sz_off: float = 0.08 if sling_spr.z_index >= 2 else -0.08
		_boy_sling_spr.position = _boy_spr.position + right_xz * (soff2.x / px_per_m) + Vector3(0.0, maxf(0.18, -soff2.y / px_per_m - 0.12), 0.0) + fwd_xz * sz_off
	else:
		_boy_sling_spr.visible = false

	var held_t: float = float(p.get("held_item_timer")) if p.get("held_item_timer") != null else 0.0
	var held_tex = p.get("held_item_tex")
	if show_p and held_t > 0.0 and held_tex is Texture2D:
		_boy_held_spr.visible = true
		var hname := HD2DLib.resolve_tex_name(assets, held_tex)
		HD2DLib.apply_sprite3d_frame(_boy_held_spr, held_tex, hname, 0.35)
		_boy_held_spr.position = _boy_spr.position + Vector3(0.0, 1.85, 0.0)
	else:
		_boy_held_spr.visible = false

	var k_timer: float = float(p.get("knife_timer"))
	if show_p and k_timer > 0.0:
		_slash_spr.visible = true
		var k_dur: float = maxf(0.01, float(p.get("knife_duration")))
		var kp: float = 1.0 - (k_timer / k_dur)
		var k_dir: Vector2 = Vector2(p.get("knife_dir"))
		var sl_pos2: Vector2 = p.position + k_dir * 26.0
		_slash_spr.position = _to_3d(sl_pos2, gy + 0.55)
		_slash_spr.rotation.y = -k_dir.angle()
		_slash_spr.modulate = Color(1.0, 0.92, 0.60, 1.0 - kp * 0.5)
	else:
		_slash_spr.visible = false

	var r_timer: float = float(p.get("rope_timer"))
	if show_p and r_timer > 0.0:
		var r_dur: float = maxf(0.01, float(p.get("rope_duration")))
		var rp: float = 1.0 - (r_timer / r_dur)
		var flight_p: float = maxf(0.0, (rp - 0.18) / 0.82)
		var reach: float = sin(minf(1.0, flight_p * 1.35) * PI * 0.5) if flight_p < 0.38 else maxf(0.0, 1.0 - (flight_p - 0.38) / 0.62)
		var r_max: float = float(p.get("rope_max_dist"))
		var r_dir2: Vector2 = Vector2(p.get("rope_dir"))
		var rlen: float = maxf(0.15, (reach * r_max) / px_per_m)
		_rope_mesh.visible = rp >= 0.18
		if _rope_mesh.visible:
			var rdir3: Vector3 = Vector3(r_dir2.x, 0.0, r_dir2.y).normalized()
			_rope_mesh.position = _boy_spr.position + Vector3(0.0, 0.55, 0.0) + rdir3 * (rlen * 0.5)
			_rope_mesh.scale = Vector3(1.0, 1.0, rlen)
			_rope_mesh.look_at(_rope_mesh.position + rdir3, Vector3.UP)
	else:
		_rope_mesh.visible = false


func sync_companion_3d(t_now: float) -> void:
	if _comp_spr == null:
		return
	var comp = region.director.companion if (region != null and region.director != null) else null
	if comp == null or not comp.is_companion_enabled() or GameState.active_perspective == "anna":
		_comp_spr.visible = false
		if _comp_eat_morsel_spr != null:
			_comp_eat_morsel_spr.visible = false
		if _comp_gold_sense_halo != null:
			_comp_gold_sense_halo.visible = false
		for orb: MeshInstance3D in _comp_ember_orbs:
			orb.visible = false
		return

	var vent_t: float = 0.0
	if region.get("vent_crawl_t") != null:
		vent_t = maxf(vent_t, float(region.get("vent_crawl_t")))
	if region.get("abbey_vent_crawl_t") != null:
		vent_t = maxf(vent_t, float(region.get("abbey_vent_crawl_t")))

	var show_dragon: bool = GameState.companion_posture != "sling" and vent_t <= 0.0
	_comp_spr.visible = show_dragon
	if show_dragon:
		var step_idx := int(comp.walk_phase) % 2 if comp.is_moving else (1 if fmod(comp._idle_t * 0.48, 1.0) > 0.68 else 0)
		var bob := (-2.2 * absf(sin(comp.walk_phase * 0.6))) if comp.is_moving else (-1.2 + sin(comp._idle_t * 1.45) * 1.9)
		var view_face: Vector2 = comp.facing.rotated(_cam_yaw_cur)
		var view_aim: Vector2 = comp._cmd_aim.rotated(_cam_yaw_cur)
		var dir_key := "down"
		var flip_x := false
		if absf(view_face.x) > 0.30 and absf(view_face.y) > 0.30:
			dir_key = "diag_down" if view_face.y >= 0.0 else "diag_up"
			flip_x = view_face.x < 0.0
		elif absf(view_face.x) > absf(view_face.y) * 1.05:
			dir_key = "side"
			flip_x = view_face.x < 0.0
		elif view_face.y < 0.0:
			dir_key = "up"
		var tex_key := "dragon_gold_s1_%s_%d.png" % [dir_key, step_idx]
		var lunge := Vector2.ZERO
		if comp._eat_active and comp._eat_t >= 0.32:
			flip_x = view_face.x < 0.0
			var is_open: bool = (comp._eat_t < 1.38) and (fmod(comp._eat_t - 0.32, 0.36) < 0.17)
			tex_key = "dragon_gold_s1_eat_%d.png" % (0 if is_open else 1)
			if is_open:
				lunge = comp.facing * 3.0
		elif comp._cmd_phase == "spew" and (absf(view_aim.x) >= 0.25 or view_aim.y >= 0.0):
			flip_x = view_aim.x < 0.0
			tex_key = "dragon_gold_s1_eat_0.png"
			lunge = comp._cmd_aim * 4.0

		var cpos2d: Vector2 = comp.global_position + lunge
		var cgy := _ground_y_at(cpos2d)
		_comp_spr.position = _to_3d(cpos2d, cgy + maxf(0.0, -bob * 0.045))
		_comp_spr.flip_h = flip_x
		_comp_spr.pixel_size = 0.048 + float(GameState.active_companion_stage - 1) * 0.008
		HD2DLib.apply_sprite3d_frame(_comp_spr, assets.get_tex(tex_key), tex_key)

	if _comp_gold_sense_halo != null:
		if comp._gold_sense_glow > 0.0:
			_comp_gold_sense_halo.visible = true
			var anchor := _comp_spr.position if show_dragon else (_boy_spr.position + Vector3(0, 0.65, 0))
			_comp_gold_sense_halo.position = anchor + Vector3(0.0, 1.05, 0.0)
			var sc := 0.85 + 0.30 * sin(t_now * 6.5)
			_comp_gold_sense_halo.scale = Vector3(sc, sc, sc)
		else:
			_comp_gold_sense_halo.visible = false

	if _comp_eat_morsel_spr != null:
		if comp._eat_active and comp._eat_t < 1.24:
			_comp_eat_morsel_spr.visible = true
			var mp: Vector2 = comp._eat_morsel_pos
			var arc_h := 0.0
			if comp._eat_t < 0.34:
				var pu := clampf(comp._eat_t / 0.34, 0.0, 1.0)
				mp = comp._eat_morsel_start.lerp(comp._eat_morsel_pos, pu)
				arc_h = sin(pu * PI) * 0.65
			_comp_eat_morsel_spr.position = _to_3d(mp, _ground_y_at(mp) + arc_h)
		else:
			_comp_eat_morsel_spr.visible = false

	var motes: Array = comp._ember_motes
	for oi in range(_comp_ember_orbs.size()):
		if oi < motes.size():
			var m: Dictionary = motes[oi]
			var w2: Vector2 = comp.global_position + Vector2(m["pos"])
			var orb := _comp_ember_orbs[oi]
			orb.visible = true
			orb.position = _to_3d(w2, _ground_y_at(w2) + 0.45)
			var os := clampf(float(m["life"]) / maxf(0.01, float(m["max_life"])), 0.25, 1.0)
			orb.scale = Vector3(os, os, os)
		else:
			_comp_ember_orbs[oi].visible = false


func _update_camera(delta: float) -> void:
	if cam_3d == null or region == null or region.player == null:
		return
	var focus_pack: Dictionary = _compute_camera_focus()
	var focus2: Vector2 = Vector2(focus_pack.get("pos2", region.player.position))
	var focus_y: float = float(focus_pack.get("focus_y", _ground_y_at(focus2) + 0.85))
	var is_dlg: bool = bool(focus_pack.get("is_dlg", false))
	var dist_mult: float = float(focus_pack.get("dist_mult", 1.0))

	var blocked: bool = region.ui != null and region.ui.is_blocking_gameplay()
	if not blocked and (region.ui == null or not region.ui.cutscene_active) and delta < 0.95:
		var yaw_in := (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)
		var pitch_in := (1.0 if Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0)
		if GameState.invert_cam_x_arrows:
			yaw_in = -yaw_in
		if GameState.invert_cam_y_arrows:
			pitch_in = -pitch_in
		if absf(yaw_in) > 0.01:
			_cam_yaw += yaw_in * delta * 1.85
		if absf(pitch_in) > 0.01:
			_cam_pitch = clampf(_cam_pitch + pitch_in * delta * 1.15, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	var target_dist := _cam_dist * (0.68 if is_dlg else dist_mult)
	var target_fov := minf(default_fov_deg - 2.0, 34.0) if is_dlg else (vista_fov_deg if wide_vista else default_fov_deg)
	var look_pt := _to_3d(focus2, focus_y)

	var is_snap: bool = (not _cam_snapped or delta >= 0.95)
	var allow_lead: bool = (not is_snap) and (not is_dlg) and (not blocked) and (region.ui == null or not bool(region.ui.cutscene_active))
	var ppos3 := _to_3d(region.player.position, focus_y)
	var lead_off := _cam_rig.compute_velocity_lead(ppos3, delta, allow_lead) if _cam_rig != null else Vector3.ZERO
	var target_focus := look_pt + lead_off

	var focus_alpha := 1.0 if is_snap else CameraRig.exp_alpha(CameraRig.FOCUS_SMOOTH_RATE, delta)
	var ang_alpha := 1.0 if is_snap else CameraRig.exp_alpha(CameraRig.ANGLE_SMOOTH_RATE, delta)
	var zoom_alpha := 1.0 if is_snap else CameraRig.exp_alpha(CameraRig.ZOOM_SMOOTH_RATE, delta)

	_cam_focus = target_focus if focus_alpha >= 0.99 else _cam_focus.lerp(target_focus, focus_alpha)
	_cam_yaw_cur = lerp_angle(_cam_yaw_cur, _cam_yaw, ang_alpha)
	_cam_pitch_cur = lerpf(_cam_pitch_cur, _cam_pitch, ang_alpha)
	_cam_dist_cur = lerpf(_cam_dist_cur, target_dist, zoom_alpha)

	var collision_ratio := 1.0
	if camera_collision_enabled and _cam_rig != null:
		var resolved := _cam_rig.resolve_camera_placement(
			_cam_focus,
			_cam_yaw_cur,
			_cam_pitch_cur,
			_cam_dist_cur,
			deg_to_rad(max_pitch_deg),
			delta,
			is_snap,
			Callable(self, "_ground_y_at_3d")
		)
		cam_3d.position = Vector3(resolved["cam_pos"])
		collision_ratio = float(resolved["collision_ratio"])
	else:
		var horiz := cos(_cam_pitch_cur) * _cam_dist_cur
		var vert := sin(_cam_pitch_cur) * _cam_dist_cur
		var offset := Vector3(sin(_cam_yaw_cur) * horiz, vert, cos(_cam_yaw_cur) * horiz)
		cam_3d.position = _cam_focus + offset

	var dyn_fov := target_fov - clampf((1.0 - collision_ratio) * 3.5, 0.0, 3.0)
	cam_3d.fov = dyn_fov if is_snap else lerpf(cam_3d.fov, dyn_fov, zoom_alpha)
	cam_3d.look_at(_cam_focus, Vector3.UP)
	_cam_snapped = true

	if region.player.has_method("set_camera_yaw"):
		region.player.set_camera_yaw(_cam_yaw_cur)
	else:
		region.player.set("camera_yaw_rad", _cam_yaw_cur)

	if tilt_mat != null:
		var base_blur: float = 0.90 if wide_vista else (1.75 if is_dlg else 1.25)
		var want_blur: float = base_blur * lerpf(0.60, 1.0, collision_ratio)
		var want_band: float = 0.30 if wide_vista else (0.24 if is_dlg else 0.27)
		if not is_equal_approx(_last_blur_strength, want_blur):
			_last_blur_strength = want_blur
			tilt_mat.set_shader_parameter("blur_strength", want_blur)
		if not is_equal_approx(_last_focus_band, want_band):
			_last_focus_band = want_band
			tilt_mat.set_shader_parameter("focus_band", want_band)

	_update_cutaway_walls(delta)


func _collect_cutaway_walls() -> void:
	_cutaway_walls.clear()
	if world_3d == null:
		return
	var queue: Array[Node] = [world_3d]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		if n is Node3D and not n.is_queued_for_deletion() and n.has_meta("cutaway_dir"):
			_cutaway_walls.append(n as Node3D)
		for c in n.get_children():
			queue.append(c)


func _update_cutaway_walls(delta: float) -> void:
	if _cutaway_walls.is_empty():
		return
	var cam_dir_2d := Vector2(sin(_cam_yaw_cur), cos(_cam_yaw_cur)).normalized()
	var step_w := 1.0 if delta >= 0.95 else clampf(delta * 10.0, 0.0, 1.0)
	for w in _cutaway_walls:
		if not is_instance_valid(w) or w.is_queued_for_deletion():
			continue
		var wdir: Vector2 = Vector2(w.get_meta("cutaway_dir", Vector2.ZERO))
		var blocked := wdir.dot(cam_dir_2d) > 0.32
		var base_y: float = float(w.get_meta("cutaway_base_y", w.position.y))
		var base_sy: float = float(w.get_meta("cutaway_base_sy", 1.0))
		var factor := 0.16 if blocked else 1.0
		var tgt_sy := base_sy * factor
		var tgt_y := base_y * factor
		w.scale.y = lerpf(w.scale.y, tgt_sy, step_w)
		w.position.y = lerpf(w.position.y, tgt_y, step_w)


func _project_world_pt(p2d: Vector2, extra_y: float = 1.65) -> Variant:
	if cam_3d == null or subviewport == null or not cam_3d.is_inside_tree():
		return null
	if subviewport.size.x < 4 or subviewport.size.y < 4:
		return null
	var w3 := _to_3d(p2d, _ground_y_at(p2d) + extra_y)
	if cam_3d.is_position_behind(w3):
		return null
	var sp: Vector2 = cam_3d.unproject_position(w3)
	if sp.x < -80.0 or sp.y < -80.0 or sp.x > float(subviewport.size.x) + 80.0 or sp.y > float(subviewport.size.y) + 80.0:
		return null
	return sp


func draw_projected_prompts(canvas: Node2D) -> void:
	if region == null or assets == null or region.player == null:
		return
	var ui = region.ui
	var font: Font = assets.get_ui_font()
	var blocked: bool = ui != null and ui.is_blocking_gameplay()

	if not blocked and region.player.visible:
		if not region.nearest_interactable.is_empty():
			var npos: Vector2 = region.nearest_interactable["pos"]
			var sp = _project_world_pt(npos, 1.85)
			if sp is Vector2:
				assets.draw_interact_bubble(canvas, sp, "[E] " + str(region.nearest_interactable["name"]), font)
		_on_draw_extra_prompts(canvas, font, blocked)

	if not blocked and (ui == null or not ui.cutscene_active):
		var vp_h := float(subviewport.size.y) if subviewport != null and subviewport.size.y > 0 else 720.0
		var pill_txt := "HD-2D  •  Drag RMB/MMB or Arrows: Orbit  •  Scroll: Zoom  •  [O] Reset/Vista  •  [H] 2D"
		var tsz := font.get_string_size(pill_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var box := Rect2(14.0, vp_h - 38.0, tsz.x + 20.0, 24.0)
		canvas.draw_rect(Rect2(box.position + Vector2(1, 2), box.size), Color(0.02, 0.02, 0.04, 0.55))
		canvas.draw_rect(box, Color(0.09, 0.08, 0.12, 0.88))
		canvas.draw_rect(box, Color(0.76, 0.60, 0.30, 0.85), false, 1.4)
		assets.draw_label_shadowed(canvas, Vector2(box.position.x + 10.0, box.position.y + 16.0), pill_txt, font, 11, Color(0.95, 0.90, 0.74), false)
