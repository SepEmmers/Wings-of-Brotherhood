extends Node2D

## Shared base class for all modular world regions and flight sorties.
## Provides static chunk baking (SubViewport + frustum/light-culled Sprite2D grid),
## camera-rect frustum culling, batched water layers, and PointLight2D culling so every
## region renders efficiently by default.

const RegionNavHelperScript := preload("res://scripts/regions/RegionNavHelper.gd")
const RegionPortalHintDrawScript := preload("res://scripts/regions/RegionPortalHintDraw.gd")
const SandboxPhysicsHelperScript := preload("res://scripts/systems/SandboxPhysicsHelper.gd")
const OrganicCrimeHelperScript := preload("res://scripts/systems/OrganicCrimeHelper.gd")
const RageRuntimeBridgeScript := preload("res://scripts/systems/RageRuntimeBridge.gd")

var director: Node
var assets
var player: CharacterBody2D
var ui: CanvasLayer

var colliders: StaticBody2D
var npc_collider_body: StaticBody2D
var _npc_col_shapes: Array[CollisionShape2D] = []
var _npc_yield_offsets: Dictionary = {}
var _fg_layer: RegionForegroundLayer
var _portal_hint_layer: RegionForegroundLayer
var _portal_hint_was_near: bool = false
var _bubble_on_hint_layer: bool = false
var lights: Array[PointLight2D] = []
var interactables: Array[Dictionary] = []
var nearest_interactable: Dictionary = {}
var walk_portals: Array[Dictionary] = []
var portal_cooldown: float = 0.85
var last_interacted_pos: Vector2 = Vector2.INF
var last_interacted_id: String = ""
var roadblock_speaker_pos: Vector2 = Vector2.INF
var _roadblock_badge_pos: Vector2 = Vector2.INF
var _roadblock_badge_timer: float = 0.0
var _wayboard_style: StyleBox = null
var _hd2d_was_hiding_2d: bool = false

var _nav := RegionNavHelperScript.new()
var sandbox_physics = SandboxPhysicsHelperScript.new()
var organic_crime = OrganicCrimeHelperScript.new()
var rage_bridge = RageRuntimeBridgeScript.new()
var _sandbox_layer: RegionForegroundLayer = null

# Open-World coordinate bridge & streaming state
var world_offset: Vector2 = Vector2.ZERO
var open_world_mounted: bool = false
var _colliders_active: bool = true
var _static_ground_specs: Dictionary = {}


func get_player_local_pos() -> Vector2:
	if player == null:
		return Vector2.ZERO
	return player.position - world_offset


func set_player_local_pos(local_p: Vector2) -> void:
	if player != null:
		player.position = local_p + world_offset


func to_world_2d(local_p: Vector2) -> Vector2:
	return local_p + world_offset


func to_local_2d(global_p: Vector2) -> Vector2:
	return global_p - world_offset


func set_colliders_active(active: bool) -> void:
	_colliders_active = active
	set_body_collision_enabled(colliders, active)
	if not active:
		set_body_collision_enabled(npc_collider_body, false)


func is_hd2d_stage_visible() -> bool:
	if open_world_mounted and director != null:
		var wh = director.get("hd2d_world_host")
		if wh != null and wh.has_method("is_stage_visible") and bool(wh.is_stage_visible()):
			return true
	var st = get("hd2d_stage")
	return st != null and st.has_method("is_stage_visible") and bool(st.is_stage_visible())


func sync_2d_canvas_for_hd2d(hd2d_vis: bool) -> void:
	if not hd2d_vis:
		ensure_static_ground_baked()
	var chunks := get_node_or_null("StaticGroundChunks") as Node2D
	if chunks != null:
		chunks.visible = not hd2d_vis
	for prefix: String in _static_ground_specs.keys():
		if prefix == "StaticGround":
			continue
		var extra_chunks := get_node_or_null(prefix + "Chunks") as Node2D
		if extra_chunks != null:
			extra_chunks.visible = not hd2d_vis
	var water := get_node_or_null("EnvWaterLayer") as Node2D
	if water != null:
		water.visible = not hd2d_vis
	if _fg_layer != null and is_instance_valid(_fg_layer):
		_fg_layer.visible = not hd2d_vis
	if _sandbox_layer != null and is_instance_valid(_sandbox_layer):
		_sandbox_layer.visible = not hd2d_vis
	if _portal_hint_layer != null and is_instance_valid(_portal_hint_layer):
		_portal_hint_layer.visible = not hd2d_vis

	if _hd2d_was_hiding_2d and not hd2d_vis:
		_hd2d_was_hiding_2d = false
		step_water_layer()
		queue_redraw()
		queue_foreground_redraw()
		if _sandbox_layer != null and is_instance_valid(_sandbox_layer):
			_sandbox_layer.queue_redraw()
		update_region_lights(assets.time_elapsed if assets != null else 0.0)
		if _portal_hint_layer != null and is_instance_valid(_portal_hint_layer):
			_portal_hint_layer.queue_redraw()
	else:
		_hd2d_was_hiding_2d = hd2d_vis
		if hd2d_vis:
			update_region_lights(0.0)
			queue_redraw()
			if _fg_layer != null and is_instance_valid(_fg_layer):
				_fg_layer.queue_redraw()


func _exit_tree() -> void:
	release_static_ground_chunks()
	for spec_v in _static_ground_specs.values():
		if spec_v is Dictionary:
			var cd = (spec_v as Dictionary).get("custom_drawer", null)
			if cd is Node and is_instance_valid(cd) and (cd as Node).get_parent() == null:
				(cd as Node).free()
	_static_ground_specs.clear()


class RegionForegroundLayer extends Node2D:
	## Foreground overlay drawn above PlayerBoy (z_index = 18) for Y-sorted walk-behind roofs, arches, canopies, and foreground NPCs.
	var draw_cb: Callable
	var assets

	func _draw() -> void:
		if not draw_cb.is_valid():
			return
		if assets != null:
			assets.begin_world_text_pass(self)
		draw_cb.call(self)
		if assets != null:
			assets.flush_world_text_pass(self)


class StaticGroundCanvas extends Node2D:
	## One-shot canvas helper positioned inside a SubViewport so draw_cb uses world coords.
	var draw_cb: Callable

	func _draw() -> void:
		if draw_cb.is_valid():
			draw_cb.call(self)


class WaterBackdropLayer extends Node2D:
	## Batched repeating animated-water layer positioned below bridges/wharves.
	var assets
	var water_rects: Array[Rect2] = []
	var tile_px: float = 32.0
	var cam_rect: Rect2 = Rect2()

	func _draw() -> void:
		if assets == null:
			return
		for wr: Rect2 in water_rects:
			assets.draw_water_rect(self, wr, tile_px, cam_rect)


func initialize_region(dir_node: Node, assets_ref, player_ref: CharacterBody2D, ui_ref: CanvasLayer) -> void:
	director = dir_node
	assets = assets_ref
	player = player_ref
	ui = ui_ref
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not draw.is_connected(_on_region_draw_finished):
		draw.connect(_on_region_draw_finished)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		if not is_hd2d_stage_visible():
			ensure_static_ground_baked()
		if assets != null:
			assets.begin_world_text_pass(self)


func _on_region_draw_finished() -> void:
	if assets != null:
		assets.flush_world_text_pass(self)


func enter_region(_opts: Dictionary = {}) -> void:
	pass


func exit_region() -> void:
	pass


func step_region(_delta: float) -> void:
	pass


func handle_region_input(_event: InputEvent) -> bool:
	return false


func on_rope_cast_hit(_tip_pos: Vector2, _knot_id: String) -> void:
	pass


func on_knife_slash(_tip_pos: Vector2, _dir: Vector2) -> void:
	pass


func interact_with_nearest() -> bool:
	if sandbox_physics.is_player_carrying_prop() and player != null:
		return sandbox_physics.throw_carried_prop(self, player.facing)
	var p_loc := get_player_local_pos()
	if player != null:
		update_nearest_interactable(p_loc)
	if nearest_interactable.is_empty():
		return false
	var ipos: Vector2 = nearest_interactable.get("pos", Vector2.INF)
	if player != null and ipos.is_finite() and ipos.distance_to(p_loc) > 2.0:
		player.facing = (ipos - p_loc).normalized()
	last_interacted_pos = ipos
	last_interacted_id = str(nearest_interactable.get("id", ""))
	var cb: Callable = nearest_interactable["callback"]
	if cb.is_valid():
		cb.call()
		return true
	return false


func clear_dialogue_focus() -> void:
	roadblock_speaker_pos = Vector2.INF


func trigger_story_roadblock(npc_pos: Vector2, speaker_name: String, portrait_tex: String, line_text: String, push_delta: Vector2 = Vector2(0, 34), on_done: Callable = Callable()) -> void:
	ensure_portal_hint_layer()
	portal_cooldown = 0.80
	roadblock_speaker_pos = npc_pos
	last_interacted_pos = npc_pos
	_roadblock_badge_pos = npc_pos
	_roadblock_badge_timer = 0.72
	if player != null and npc_pos.distance_to(player.position) > 2.0:
		player.facing = (npc_pos - player.position).normalized()
	if _portal_hint_layer != null:
		_portal_hint_layer.queue_redraw()
	SoundManager.play_blip(1.55)
	var lines := [{
		"speaker": speaker_name,
		"portrait": portrait_tex,
		"text": line_text,
	}]
	var push_cb := func():
		roadblock_speaker_pos = Vector2.INF
		portal_cooldown = 0.75
		if player != null and push_delta.length_squared() > 0.1:
			player.position += push_delta
			player.facing = push_delta.normalized()
		if on_done.is_valid():
			on_done.call()
	if ui != null:
		ui.show_dialogue(lines, push_cb)
	elif push_cb.is_valid():
		push_cb.call()


func get_surface_at(_pos: Vector2) -> String:
	return "cobble"


func get_ambience_track() -> String:
	return "harbor"


func get_lighting_tint() -> Color:
	return Color(0.84, 0.76, 0.88)


func update_region_lights(_time_val: float) -> void:
	pass


func uses_standard_player_movement() -> bool:
	return true


func add_box_collider(parent: StaticBody2D, rect: Rect2) -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	col.shape = shape
	col.position = rect.position + rect.size * 0.5
	parent.add_child(col)


func set_body_collision_enabled(body: StaticBody2D, enabled: bool) -> void:
	if body == null:
		return
	var layer_val := 1 if enabled else 0
	body.collision_layer = layer_val
	body.collision_mask = layer_val


func get_active_npc_colliders() -> Array:
	return []


## Smoothly yields a friendly or ambient NPC slightly aside when the player brushes near them
## so they never pin the player in narrow streets or doorways.
func get_npc_yield_pos(key: String, base_pos: Vector2, yield_radius: float = 34.0, max_shift: float = 13.0) -> Vector2:
	var frame_now: int = Engine.get_process_frames()
	var entry: Dictionary = _npc_yield_offsets.get(key, {"offset": Vector2.ZERO, "frame": -1})
	var cur: Vector2 = entry.get("offset", Vector2.ZERO)
	if int(entry.get("frame", -1)) != frame_now:
		if player != null and player.visible:
			var delta_p: Vector2 = base_pos - get_player_local_pos()
			var d: float = delta_p.length()
			if d < yield_radius:
				var away: Vector2 = (delta_p / d) if d > 0.01 else Vector2.RIGHT
				var side_sign: float = 1.0 if (key.hash() % 2 == 0) else -1.0
				var side: Vector2 = Vector2(-away.y, away.x) * side_sign
				var weight: float = clampf(1.0 - d / yield_radius, 0.28, 1.0)
				var target: Vector2 = (away * 0.68 + side * 0.56).normalized() * max_shift * weight
				cur = cur.lerp(target, 0.22)
			else:
				cur = cur.lerp(Vector2.ZERO, 0.14)
		else:
			cur = Vector2.ZERO
		_npc_yield_offsets[key] = {"offset": cur, "frame": frame_now}
	return base_pos + cur


## Ensures a foreground draw layer above PlayerBoy (z_index = 18) for walk-behind roof gables & NPC depth.
func ensure_foreground_layer(draw_cb: Callable, z_ord: int = 18) -> RegionForegroundLayer:
	if _fg_layer != null and is_instance_valid(_fg_layer):
		_fg_layer.draw_cb = draw_cb
		return _fg_layer
	var existing := get_node_or_null("RegionForegroundLayer") as RegionForegroundLayer
	if existing != null:
		_fg_layer = existing
		_fg_layer.assets = assets
		_fg_layer.draw_cb = draw_cb
		return _fg_layer
	var fg := RegionForegroundLayer.new()
	fg.name = "RegionForegroundLayer"
	fg.z_as_relative = false
	fg.z_index = z_ord
	fg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fg.assets = assets
	fg.draw_cb = draw_cb
	add_child(fg)
	_fg_layer = fg
	return fg


func queue_foreground_redraw() -> void:
	if _fg_layer != null and is_instance_valid(_fg_layer):
		if is_hd2d_stage_visible():
			_fg_layer.visible = false
			return
		_fg_layer.queue_redraw()


## Draws only the upper roof/gable strip of a building on the foreground layer when PlayerBoy stands behind its eaves.
func draw_building_roof_overhang(fg: Node2D, rect: Rect2, tex: Texture2D, roof_ratio: float = 0.46) -> void:
	if player == null or not player.visible or tex == null:
		return
	var p_loc := get_player_local_pos()
	if p_loc.x < rect.position.x - 18.0 or p_loc.x > rect.end.x + 18.0:
		return
	if p_loc.y >= rect.end.y - 8.0 or p_loc.y < rect.position.y - 26.0:
		return
	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	var src_rect := Rect2(0.0, 0.0, tw, th * roof_ratio)
	var dst_rect := Rect2(rect.position, Vector2(rect.size.x, rect.size.y * roof_ratio))
	fg.draw_texture_rect_region(tex, dst_rect, src_rect)


func sync_npc_colliders() -> void:
	if npc_collider_body == null:
		npc_collider_body = StaticBody2D.new()
		npc_collider_body.name = "NpcColliderBody"
		add_child(npc_collider_body)

	var cut_active: bool = ui != null and bool(ui.get("cutscene_active"))
	var dash_active: bool = player != null and bool(player.get("winch_dash_active"))
	var move_ok: bool = player != null and player.visible and bool(player.get("can_move"))
	var enabled: bool = _colliders_active and move_ok and not dash_active and not cut_active
	set_body_collision_enabled(npc_collider_body, enabled)
	if not enabled:
		return

	var p_loc := get_player_local_pos()
	var specs: Array = get_active_npc_colliders()
	while _npc_col_shapes.size() < specs.size():
		var col := CollisionShape2D.new()
		var shp := CircleShape2D.new()
		shp.radius = 14.0
		col.shape = shp
		col.disabled = true
		npc_collider_body.add_child(col)
		_npc_col_shapes.append(col)

	const NPC_COL_ACTIVE_DIST_SQ := 240.0 * 240.0
	for i in range(_npc_col_shapes.size()):
		var col: CollisionShape2D = _npc_col_shapes[i]
		if i >= specs.size():
			col.disabled = true
			continue
		var item: Variant = specs[i]
		var center := Vector2.ZERO
		var rad := 14.0
		if item is Vector2:
			center = (item as Vector2) + Vector2(0.0, 4.0)
		elif item is Dictionary:
			var d: Dictionary = item as Dictionary
			var raw_pos := Vector2(d.get("pos", Vector2.ZERO))
			var yk := str(d.get("yield_key", ""))
			if yk != "":
				raw_pos = get_npc_yield_pos(yk, raw_pos)
			var off := Vector2(d.get("offset", Vector2(0.0, 4.0)))
			center = raw_pos + off
			rad = float(d.get("radius", 14.0))
		if center.distance_squared_to(p_loc) > NPC_COL_ACTIVE_DIST_SQ:
			col.disabled = true
			continue
		col.disabled = false
		col.position = center
		var shp := col.shape as CircleShape2D
		if shp != null and not is_equal_approx(shp.radius, rad):
			shp.radius = rad

		var delta_p: Vector2 = p_loc - center
		var min_dist := rad + 6.0
		var dlen := delta_p.length()
		if dlen < min_dist:
			var push_dir := (delta_p / dlen) if dlen > 0.01 else Vector2.DOWN
			p_loc = center + push_dir * min_dist
			set_player_local_pos(p_loc)


func get_interactable_pos(item: Dictionary) -> Vector2:
	return item["pos"]


func is_interactable_active(_id: String) -> bool:
	return true


func init_sandbox_systems(region_id: String) -> void:
	sandbox_physics.setup_for_region(self, region_id)
	organic_crime.setup_for_region(self, region_id)
	rage_bridge.setup_for_region(self, region_id)
	if _sandbox_layer == null or not is_instance_valid(_sandbox_layer):
		_sandbox_layer = RegionForegroundLayer.new()
		_sandbox_layer.name = "SandboxOverlayLayer"
		_sandbox_layer.z_as_relative = false
		_sandbox_layer.z_index = 12
		_sandbox_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sandbox_layer.assets = assets
		_sandbox_layer.draw_cb = func(canvas: Node2D):
			sandbox_physics.draw_sandbox(canvas, self, assets)
			organic_crime.draw_crime_overlays(canvas, self, assets)
		add_child(_sandbox_layer)


func is_rage_driving() -> bool:
	return rage_bridge != null and rage_bridge.is_player_driving()


func step_sandbox_systems(delta: float) -> void:
	sandbox_physics.step(delta, self)
	organic_crime.step(delta, self)
	if rage_bridge != null:
		rage_bridge.step(delta)
	if not is_hd2d_stage_visible() and _sandbox_layer != null and is_instance_valid(_sandbox_layer):
		_sandbox_layer.queue_redraw()


func update_nearest_interactable(pos: Vector2) -> void:
	nearest_interactable = {}
	var local_pos: Vector2 = get_player_local_pos() if (open_world_mounted and player != null and pos.is_equal_approx(player.position)) else pos
	if director != null and director.companion != null and director.companion.is_mounted():
		return
	if is_rage_driving():
		nearest_interactable = rage_bridge.get_nearest_vehicle_prompt(local_pos)
		return
	var best_dist := INF
	for item in interactables:
		if not is_interactable_active(item["id"]):
			continue
		var ipos := get_interactable_pos(item)
		var d := local_pos.distance_to(ipos)
		if d <= float(item["radius"]) and d < best_dist:
			best_dist = d
			nearest_interactable = item.duplicate()
			nearest_interactable["pos"] = ipos
	if nearest_interactable.is_empty():
		var comp = director.companion if director != null else null
		if comp != null and comp.is_companion_enabled() and GameState.active_companion_stage >= 3 and GameState.companion_posture != "sling":
			var comp_loc := to_local_2d(comp.global_position)
			if local_pos.distance_to(comp_loc) <= 84.0:
				nearest_interactable = {
					"id": "dragon_mount",
					"name": "Ride %s (Stage %d)" % [GameState.gold_dragon_name, GameState.active_companion_stage],
					"pos": comp_loc,
					"radius": 84.0,
					"callback": func(): comp.toggle_mount(),
				}
				return
		var veh_prompt: Dictionary = rage_bridge.get_nearest_vehicle_prompt(local_pos) if rage_bridge != null else {}
		if not veh_prompt.is_empty():
			nearest_interactable = veh_prompt
		elif sandbox_physics.is_player_carrying_prop():
			var cp: Dictionary = sandbox_physics.get_carried_prop()
			nearest_interactable = {"id": "sb_throw", "name": "Throw " + str(cp.get("name", "Prop")), "pos": local_pos, "radius": 42.0, "callback": func(): sandbox_physics.throw_carried_prop(self, player.facing)}
		else:
			var bw: Dictionary = organic_crime.find_nearest_bribeable_witness(local_pos, 56.0)
			if not bw.is_empty():
				var wid := str(bw["id"])
				var wlbl := "Silence Witness" if (GameState.active_companion_stage >= 1 and GameState.companion_posture != "sling") else "Bribe Witness (2g)"
				nearest_interactable = {"id": "sb_bribe", "name": wlbl, "pos": Vector2(bw["pos"]), "radius": 56.0, "callback": func(): organic_crime.bribe_or_intimidate_witness(self, wid)}
			else:
				var gp: Dictionary = sandbox_physics.find_nearest_grabbable_prop(local_pos, 50.0)
				if not gp.is_empty():
					var gid := str(gp["id"])
					nearest_interactable = {"id": "sb_grab_" + gid, "name": "Grab " + str(gp["name"]), "pos": Vector2(gp["pos"]), "radius": 50.0, "callback": func(): sandbox_physics.grab_prop(self, gid)}
	if not is_hd2d_stage_visible() and _portal_hint_layer != null and is_instance_valid(_portal_hint_layer):
		_portal_hint_layer.queue_redraw()


func clear_walk_portals() -> void:
	walk_portals.clear()
	portal_cooldown = 0.75


func ensure_portal_hint_layer() -> RegionForegroundLayer:
	if _portal_hint_layer != null and is_instance_valid(_portal_hint_layer):
		_portal_hint_layer.assets = assets
		return _portal_hint_layer
	_portal_hint_layer = RegionForegroundLayer.new()
	_portal_hint_layer.z_as_relative = false
	_portal_hint_layer.z_index = 22
	_portal_hint_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portal_hint_layer.assets = assets
	_portal_hint_layer.draw_cb = _draw_portal_hints
	add_child(_portal_hint_layer)
	return _portal_hint_layer


func register_walk_portal(id: String, rect: Rect2, move_dir_hint: Vector2, callback: Callable, sign_label: String = "", banner_title: String = "", banner_sub: String = "") -> void:
	walk_portals.append({
		"id": id,
		"rect": rect,
		"dir": move_dir_hint,
		"callback": callback,
		"sign_label": sign_label,
		"banner_title": banner_title,
		"banner_sub": banner_sub,
	})
	ensure_portal_hint_layer()


func is_portal_unlocked(_id: String) -> bool:
	return true


func _clean_wayboard_label(raw_lbl: String) -> String:
	return RegionPortalHintDrawScript.clean_wayboard_label(raw_lbl)


func _draw_portal_hints(canvas: Node2D) -> void:
	RegionPortalHintDrawScript.draw_portal_hints(self, canvas)


func step_walk_portals(delta: float) -> void:
	if _roadblock_badge_timer > 0.0:
		_roadblock_badge_timer = maxf(0.0, _roadblock_badge_timer - delta)
	var ppos: Vector2 = get_player_local_pos()
	if not is_hd2d_stage_visible() and _portal_hint_layer != null and player != null:
		var near_any := false
		for wp: Dictionary in walk_portals:
			if ppos.distance_to(wp["rect"].get_center()) <= 125.0:
				near_any = true
				break
		if near_any or _portal_hint_was_near or _roadblock_badge_timer > 0.0:
			_portal_hint_layer.queue_redraw()
		_portal_hint_was_near = near_any
	if portal_cooldown > 0.0:
		portal_cooldown = maxf(0.0, portal_cooldown - delta)
		return
	if player == null or not player.visible or ui == null or ui.is_blocking_gameplay():
		return
	var pvel: Vector2 = player.velocity
	for wp: Dictionary in walk_portals:
		var pid: String = str(wp.get("id", ""))
		if pid != "" and not is_interactable_active(pid):
			continue
		if open_world_mounted and bool(wp.get("is_open_world_portal", false)) and is_portal_unlocked(pid):
			continue
		var r: Rect2 = wp["rect"]
		if not r.has_point(ppos):
			continue
		var dhint: Vector2 = wp.get("dir", Vector2.ZERO)
		if dhint.length_squared() > 0.01 and pvel.length_squared() > 4.0 and pvel.normalized().dot(dhint.normalized()) < -0.15:
			continue
		var cb: Callable = wp["callback"]
		if cb.is_valid():
			var dir_ref := director
			var ui_ref := ui
			var old_rid: String = dir_ref.current_region_id if dir_ref != null else ""
			var b_title := str(wp.get("banner_title", ""))
			var b_sub := str(wp.get("banner_sub", ""))
			if rage_bridge != null:
				rage_bridge.prepare_portal_handoff(pid, Vector2.ZERO, dhint)
			portal_cooldown = 0.90
			cb.call()
			if dir_ref != null and dir_ref.current_region_id != old_rid and ui_ref != null and ui_ref.has_method("play_border_transition") and b_title != "":
				ui_ref.play_border_transition(b_title, b_sub)
			return


func get_interact_bubble_offset(_id: String) -> Vector2:
	return Vector2(0, -44)


## Draws the `[E]` prompt above the nearest active interactable onto the given canvas.
func draw_interact_bubble_if_active_on(canvas: Node2D, font: Font) -> void:
	if ui.is_blocking_gameplay() or nearest_interactable.is_empty():
		return
	var nid := str(nearest_interactable.get("id", ""))
	var off := get_interact_bubble_offset(nid)
	assets.draw_interact_bubble(canvas, nearest_interactable["pos"] + off, "[E] " + str(nearest_interactable["name"]), font)


func draw_interact_bubble_if_active(_font: Font) -> void:
	_bubble_on_hint_layer = true
	var hl := ensure_portal_hint_layer()
	hl.queue_redraw()


## Returns the live camera rectangle in region-local coordinates expanded by pad pixels for frustum culling.
func get_camera_rect(pad: float = 160.0) -> Rect2:
	var vp_size := Vector2(1280.0, 720.0)
	var center := Vector2(vp_size * 0.5)
	if player != null:
		center = player.position
	var zoom := Vector2(1.5, 1.5)
	if director != null and director.get("camera") != null:
		var cam: Camera2D = director.camera
		if cam.zoom.x > 0.01:
			zoom = cam.zoom
		center = cam.get_screen_center_position() if cam.is_inside_tree() else cam.position
	var vp: Viewport = get_viewport()
	if vp != null:
		var vr := vp.get_visible_rect().size
		if vr.x > 0.0 and vr.y > 0.0:
			vp_size = vr
	var half := (vp_size / zoom) * 0.5 + Vector2(pad, pad)
	return Rect2(center - half - world_offset, half * 2.0)


## Registers static world ground/geometry for lazy 2D SubViewport baking.
## When HD-2D mode is enabled, skips allocating the 2D SubViewport until 2D mode is actually displayed.
func setup_static_ground_chunks(bounds: Rect2, draw_cb: Callable = Callable(), chunk_size: int = 720, z_ord: int = -3, transparent_bg: bool = false, node_prefix: String = "StaticGround", custom_drawer: Node2D = null) -> SubViewport:
	_static_ground_specs[node_prefix] = {
		"bounds": bounds,
		"draw_cb": draw_cb,
		"chunk_size": chunk_size,
		"z_ord": z_ord,
		"transparent_bg": transparent_bg,
		"custom_drawer": custom_drawer,
	}
	var sv_name := node_prefix + "SV"
	var existing := get_node_or_null(sv_name) as SubViewport
	if existing != null:
		return existing
	if GameState != null and GameState.hd2d_mode_enabled:
		return null
	return _bake_static_ground_from_spec(node_prefix, _static_ground_specs[node_prefix])


func ensure_static_ground_baked(node_prefix: String = "") -> void:
	if node_prefix != "":
		if _static_ground_specs.has(node_prefix) and get_node_or_null(node_prefix + "SV") == null:
			_bake_static_ground_from_spec(node_prefix, _static_ground_specs[node_prefix])
		return
	for key: String in _static_ground_specs.keys():
		if get_node_or_null(key + "SV") == null:
			_bake_static_ground_from_spec(key, _static_ground_specs[key])


func release_static_ground_chunks(node_prefix: String = "") -> void:
	var prefixes: Array[String] = []
	if node_prefix != "":
		prefixes.append(node_prefix)
	else:
		for key: String in _static_ground_specs.keys():
			prefixes.append(key)
		if not prefixes.has("StaticGround"):
			prefixes.append("StaticGround")
	for pfx: String in prefixes:
		var sv := get_node_or_null(pfx + "SV") as SubViewport
		if sv != null and is_instance_valid(sv):
			sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
			sv.size = Vector2i(2, 2)
			sv.queue_free()
		var chunks := get_node_or_null(pfx + "Chunks") as Node2D
		if chunks != null and is_instance_valid(chunks):
			chunks.queue_free()


func _bake_static_ground_from_spec(node_prefix: String, spec: Dictionary) -> SubViewport:
	var sv_name := node_prefix + "SV"
	var existing := get_node_or_null(sv_name) as SubViewport
	if existing != null:
		return existing

	var bounds: Rect2 = Rect2(spec["bounds"])
	var draw_cb: Callable = spec["draw_cb"]
	var chunk_size: int = int(spec["chunk_size"])
	var z_ord: int = int(spec["z_ord"])
	var transparent_bg: bool = bool(spec["transparent_bg"])
	var custom_drawer: Node2D = spec.get("custom_drawer", null)

	var w := int(ceilf(maxf(1.0, bounds.size.x)))
	var h := int(ceilf(maxf(1.0, bounds.size.y)))
	var sv := SubViewport.new()
	sv.name = sv_name
	sv.size = Vector2i(w, h)
	sv.transparent_bg = transparent_bg
	sv.disable_3d = true
	sv.gui_disable_input = true
	sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE

	var drawer: Node2D = custom_drawer if (custom_drawer != null and is_instance_valid(custom_drawer)) else null
	if drawer == null:
		var sc := StaticGroundCanvas.new()
		sc.draw_cb = draw_cb
		drawer = sc
	drawer.name = node_prefix + "Drawer"
	drawer.position = -bounds.position
	drawer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	drawer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if drawer.get_parent() != null:
		drawer.get_parent().remove_child(drawer)
	sv.add_child(drawer)
	add_child(sv)

	var chunks_root := Node2D.new()
	chunks_root.name = node_prefix + "Chunks"
	chunks_root.z_index = z_ord
	chunks_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	chunks_root.visible = not is_hd2d_stage_visible()
	add_child(chunks_root)

	var sv_tex := sv.get_texture()
	var cols := int(ceilf(float(w) / float(chunk_size)))
	var rows := int(ceilf(float(h) / float(chunk_size)))
	for cy in range(rows):
		for cx in range(cols):
			var cw := mini(chunk_size, w - cx * chunk_size)
			var ch := mini(chunk_size, h - cy * chunk_size)
			var sp := Sprite2D.new()
			sp.centered = false
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.texture = sv_tex
			sp.region_enabled = true
			sp.region_rect = Rect2(cx * chunk_size, cy * chunk_size, cw, ch)
			sp.position = bounds.position + Vector2(float(cx * chunk_size), float(cy * chunk_size))
			chunks_root.add_child(sp)
	return sv


## Re-triggers a one-shot bake on an existing static ground SubViewport (e.g. phase transitions).
func rebake_static_ground_chunks(node_prefix: String = "StaticGround") -> void:
	var sv := get_node_or_null(node_prefix + "SV") as SubViewport
	if sv == null:
		if not is_hd2d_stage_visible():
			ensure_static_ground_baked(node_prefix)
		return
	var drawer := sv.get_node_or_null(node_prefix + "Drawer") as CanvasItem
	if drawer != null:
		drawer.queue_redraw()
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE


## Creates or fetches a batched animated-water backdrop layer for static water channels.
func setup_water_layer(rects: Array, tile_px: float = 32.0, z_ord: int = -3, node_name: String = "EnvWaterLayer") -> WaterBackdropLayer:
	var existing := get_node_or_null(node_name) as WaterBackdropLayer
	if existing != null:
		return existing
	var wl := WaterBackdropLayer.new()
	wl.name = node_name
	wl.assets = assets
	wl.water_rects.assign(rects)
	wl.tile_px = tile_px
	wl.z_index = z_ord
	wl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wl.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(wl)
	return wl


## Updates water layer visibility against the current camera frustum and queues redraw only when visible.
func step_water_layer(node_name: String = "EnvWaterLayer", pad: float = 120.0) -> void:
	var wl := get_node_or_null(node_name) as WaterBackdropLayer
	if wl == null:
		return
	if is_hd2d_stage_visible():
		wl.visible = false
		return
	var cam := get_camera_rect(pad)
	wl.cam_rect = cam
	var any_vis := false
	for wr: Rect2 in wl.water_rects:
		if cam.intersects(wr):
			any_vis = true
			break
	wl.visible = any_vis
	if any_vis:
		wl.queue_redraw()


## Culls off-screen or disabled PointLight2Ds using each light's actual radius (texture_scale * 64px).
func sync_light_frustum(light_list: Array[PointLight2D], enabled: bool = true, extra_pad: float = 24.0) -> void:
	if not enabled or is_hd2d_stage_visible():
		for pl: PointLight2D in light_list:
			pl.visible = false
		return
	var cam := get_camera_rect(0.0)
	for pl: PointLight2D in light_list:
		var rad := pl.texture_scale * 64.0 + extra_pad
		pl.visible = cam.grow(rad).has_point(pl.position)


## Builds an AStarGrid2D obstacle map once from static Rect2 colliders for obstacle-aware actor pathing.
func setup_navigation_grid(bounds: Rect2, colliders_list: Array[Rect2], agent_radius: float = 10.0, cell_px: float = 20.0) -> void:
	_nav.setup_navigation_grid(bounds, colliders_list, agent_radius, cell_px)


## Returns true if a padded straight corridor between from_pos and to_pos avoids all solid colliders.
func has_clear_line(from_pos: Vector2, to_pos: Vector2, colliders_list: Array[Rect2], inflate: float = 9.0) -> bool:
	return _nav.has_clear_line(from_pos, to_pos, colliders_list, inflate)


## Computes an obstacle-avoiding normalized move direction from from_pos to target_pos via LOS + AStarGrid2D.
func compute_nav_move_dir(from_pos: Vector2, target_pos: Vector2, colliders_list: Array[Rect2], agent_radius: float = 10.0) -> Vector2:
	return _nav.compute_nav_move_dir(from_pos, target_pos, colliders_list, agent_radius)


## Returns true when a circular actor footprint overlaps any static collider Rect2.
func point_hits_colliders(pt: Vector2, colliders_list: Array[Rect2], radius: float = 10.0) -> bool:
	return _nav.point_hits_colliders(pt, colliders_list, radius)


## Moves an actor cleanly around corners and peers using axis sliding + angular whisker steering.
func steer_and_move_actor(pos: Vector2, desired_dir: Vector2, speed: float, delta: float, colliders_list: Array[Rect2], radius: float = 10.0, peers: Array = [], self_ref: Variant = null) -> Vector2:
	return _nav.steer_and_move_actor(pos, desired_dir, speed, delta, colliders_list, radius, peers, self_ref)


func cast_vision_ray(origin: Vector2, dir: Vector2, max_dist: float, blockers: Array[Rect2]) -> Vector2:
	return _nav.cast_vision_ray(origin, dir, max_dist, blockers)


func can_vision_cone_see(eye_o: Vector2, look_dir: Vector2, target_o: Vector2, max_dist: float, half_fov: float, blockers: Array[Rect2], close_radius: float = 24.0) -> bool:
	return _nav.can_vision_cone_see(eye_o, look_dir, target_o, max_dist, half_fov, blockers, close_radius)


func draw_raycast_vision_cone(canvas: Node2D, eye_o: Vector2, look_dir: Vector2, max_dist: float, half_fov: float, blockers: Array[Rect2], fill_col: Color, line_col: Color, steps: int = 28) -> void:
	_nav.draw_raycast_vision_cone(canvas, eye_o, look_dir, max_dist, half_fov, blockers, fill_col, line_col, steps)
