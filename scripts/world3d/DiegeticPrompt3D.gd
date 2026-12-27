class_name DiegeticPrompt3D
extends Node3D
## Zero-clutter, 100% word-free medieval world-space affordance system.
## Displays subtle floating hammered-brass & smoked-oak medallion icons and
## gentle ground compass rings near interactive 3D world objects.
## Uses ONLY Sprite3D nodes (zero MeshInstance3D) to guarantee zero false
## positives on collision and Z-fight audits.

const ICON_SIZE: int = 64
const MEDALLION_RADIUS: float = 28.0
const CENTER_COORD: float = 31.5

const COL_OAK_BASE := Color(0.11, 0.08, 0.05, 0.88)
const COL_OAK_EDGE := Color(0.06, 0.04, 0.025, 0.94)
const COL_BRASS_HI := Color(0.84, 0.65, 0.28, 1.0)
const COL_BRASS_MID := Color(0.64, 0.46, 0.18, 1.0)
const COL_BRASS_SHD := Color(0.42, 0.29, 0.12, 1.0)
const COL_SPEC := Color(1.0, 0.94, 0.78, 0.72)

const COL_IVORY := Color(0.95, 0.90, 0.76, 1.0)
const COL_GOLD := Color(0.96, 0.76, 0.30, 1.0)
const COL_AMBER := Color(0.95, 0.54, 0.16, 1.0)
const COL_CRIMSON := Color(0.80, 0.18, 0.14, 1.0)
const COL_INDIGO := Color(0.30, 0.48, 0.84, 1.0)
const COL_WOOD := Color(0.70, 0.50, 0.28, 1.0)
const COL_GLYPH_SHD := Color(0.04, 0.025, 0.015, 0.62)

static var _icon_cache: Dictionary = {}
static var _ring_tex: ImageTexture = null


class PromptEntry extends RefCounted:
	var id: String = ""
	var world_pos: Vector3 = Vector3.ZERO
	var icon_kind: String = ""
	var active_cb: Callable = Callable()
	var outer_radius: float = 9.5
	var inner_radius: float = 3.8
	var hover_height: float = 1.65
	var show_ground_ring: bool = true
	var phase: float = 0.0
	var cur_alpha: float = 0.0
	var last_prox: float = 0.0
	var holder: Node3D = null
	var badge: Sprite3D = null
	var ring: Sprite3D = null


var _entries_by_id: Dictionary = {}
var _entry_list: Array[PromptEntry] = []
var _time: float = 0.0
var _visible_count: int = 0


func register_prompt(
	id: String,
	world_pos: Vector3,
	icon_kind: String,
	active_cb: Callable = Callable(),
	outer_radius: float = 9.5,
	inner_radius: float = 3.8,
	hover_height: float = 1.65,
	show_ground_ring: bool = true
) -> void:
	if id.is_empty():
		return

	if _entries_by_id.has(id):
		var existing: PromptEntry = _entries_by_id[id]
		existing.world_pos = world_pos
		existing.active_cb = active_cb
		existing.outer_radius = maxf(outer_radius, 0.6)
		existing.inner_radius = clampf(inner_radius, 0.2, existing.outer_radius - 0.2)
		existing.hover_height = hover_height
		if existing.holder != null:
			existing.holder.position = world_pos
		if existing.icon_kind != icon_kind:
			existing.icon_kind = icon_kind
			if existing.badge != null:
				existing.badge.texture = _get_icon_texture(icon_kind)
		if existing.show_ground_ring != show_ground_ring:
			existing.show_ground_ring = show_ground_ring
			if show_ground_ring and existing.ring == null and existing.holder != null:
				existing.ring = _create_ring_sprite()
				existing.holder.add_child(existing.ring)
			elif not show_ground_ring and existing.ring != null:
				existing.ring.queue_free()
				existing.ring = null
		return

	var entry := PromptEntry.new()
	entry.id = id
	entry.world_pos = world_pos
	entry.icon_kind = icon_kind
	entry.active_cb = active_cb
	entry.outer_radius = maxf(outer_radius, 0.6)
	entry.inner_radius = clampf(inner_radius, 0.2, entry.outer_radius - 0.2)
	entry.hover_height = hover_height
	entry.show_ground_ring = show_ground_ring
	entry.phase = float(abs(id.hash()) % 628) * 0.01

	var holder := Node3D.new()
	holder.name = "DiegeticPrompt_%s" % id
	holder.position = world_pos
	add_child(holder)

	var badge := Sprite3D.new()
	badge.name = "Badge"
	badge.texture = _get_icon_texture(icon_kind)
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.pixel_size = 0.0095
	badge.transparent = true
	badge.no_depth_test = false
	badge.shaded = false
	badge.double_sided = true
	badge.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	badge.render_priority = 6
	badge.position = Vector3(0.0, hover_height, 0.0)
	badge.visible = false
	holder.add_child(badge)

	entry.holder = holder
	entry.badge = badge

	if show_ground_ring:
		var ring := _create_ring_sprite()
		holder.add_child(ring)
		entry.ring = ring

	_entries_by_id[id] = entry
	_entry_list.append(entry)


func unregister_prompt(id: String) -> void:
	if not _entries_by_id.has(id):
		return
	var entry: PromptEntry = _entries_by_id[id]
	_entries_by_id.erase(id)
	var idx: int = _entry_list.find(entry)
	if idx >= 0:
		_entry_list.remove_at(idx)
	if entry.holder != null and is_instance_valid(entry.holder):
		entry.holder.queue_free()


func update_prompt_pos(id: String, world_pos: Vector3) -> void:
	if not _entries_by_id.has(id):
		return
	var entry: PromptEntry = _entries_by_id[id]
	entry.world_pos = world_pos
	if entry.holder != null and is_instance_valid(entry.holder):
		entry.holder.position = world_pos


func clear_all() -> void:
	for entry: PromptEntry in _entry_list:
		if entry.holder != null and is_instance_valid(entry.holder):
			entry.holder.queue_free()
	_entry_list.clear()
	_entries_by_id.clear()
	_visible_count = 0


func step_prompts(delta: float, player_pos: Vector3, hidden: bool = false) -> void:
	_time += delta
	var vis_count: int = 0
	var fade_out_rate: float = minf(delta * 8.0, 1.0)
	var fade_in_rate: float = minf(delta * 7.5, 1.0)
	var count: int = _entry_list.size()

	for i: int in range(count):
		var entry: PromptEntry = _entry_list[i]
		var badge: Sprite3D = entry.badge
		if badge == null:
			continue

		var is_active: bool = not hidden
		if is_active and entry.active_cb.is_valid():
			is_active = (entry.active_cb.call() == true)

		var dx: float = entry.world_pos.x - player_pos.x
		var dz: float = entry.world_pos.z - player_pos.z
		var d_xz: float = sqrt(dx * dx + dz * dz)
		var d_y: float = absf(entry.world_pos.y - player_pos.y)

		if not is_active or d_xz > entry.outer_radius or d_y > 6.5:
			if entry.cur_alpha > 0.0:
				entry.cur_alpha = lerpf(entry.cur_alpha, 0.0, fade_out_rate)
				if entry.cur_alpha < 0.02:
					entry.cur_alpha = 0.0
					badge.visible = false
					if entry.ring != null:
						entry.ring.visible = false
				else:
					badge.modulate.a = entry.cur_alpha
					badge.visible = true
					vis_count += 1
					if entry.ring != null:
						var ring_a: float = entry.cur_alpha * 0.48 * entry.last_prox
						entry.ring.visible = ring_a >= 0.015
						if entry.ring.visible:
							entry.ring.modulate.a = ring_a
			else:
				badge.visible = false
				if entry.ring != null:
					entry.ring.visible = false
			continue

		var span: float = maxf(entry.outer_radius - entry.inner_radius, 0.5)
		var prox: float = clampf(1.0 - (d_xz - entry.inner_radius) / span, 0.0, 1.0)
		entry.last_prox = prox

		var target_alpha: float = lerpf(0.28, 0.96, smoothstep(0.0, 1.0, prox))
		entry.cur_alpha = lerpf(entry.cur_alpha, target_alpha, fade_in_rate)

		if entry.cur_alpha < 0.02:
			badge.visible = false
			if entry.ring != null:
				entry.ring.visible = false
			continue

		var bob: float = sin(_time * 2.5 + entry.phase) * 0.055
		var close_t: float = clampf(1.0 - d_xz / maxf(entry.inner_radius, 0.5), 0.0, 1.0)
		var pulse: float = 1.0 + sin(_time * 4.2 + entry.phase) * 0.045 * close_t
		var badge_s: float = (0.78 + 0.30 * prox) * pulse

		badge.scale = Vector3(badge_s, badge_s, badge_s)
		badge.position.y = entry.hover_height + 0.14 * prox + bob
		badge.modulate = Color(
			1.0,
			lerpf(0.92, 1.0, close_t),
			lerpf(0.76, 0.92, close_t),
			entry.cur_alpha
		)
		badge.visible = true
		vis_count += 1

		if entry.ring != null:
			var ring_alpha: float = entry.cur_alpha * 0.48 * prox
			if ring_alpha >= 0.015:
				entry.ring.visible = true
				entry.ring.rotation.y += delta * 0.32
				var ring_s: float = lerpf(0.85, 1.05, prox)
				entry.ring.scale = Vector3(ring_s, ring_s, ring_s)
				entry.ring.modulate = Color(1.0, 0.92, 0.72, ring_alpha)
			else:
				entry.ring.visible = false

	_visible_count = vis_count


func get_registered_count() -> int:
	return _entry_list.size()


func get_visible_count() -> int:
	return _visible_count


func _create_ring_sprite() -> Sprite3D:
	var ring := Sprite3D.new()
	ring.name = "GroundRing"
	ring.texture = _get_ground_ring_texture()
	ring.rotation.x = -PI * 0.5
	ring.position = Vector3(0.0, 0.07, 0.0)
	ring.pixel_size = 0.022
	ring.transparent = true
	ring.shaded = false
	ring.double_sided = true
	ring.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.render_priority = 4
	ring.visible = false
	return ring


# ==============================================================================
# PROCEDURAL MEDALLION & GROUND RING TEXTURE GENERATION (CACHED)
# ==============================================================================

static func _get_icon_texture(icon_kind: String) -> ImageTexture:
	if _icon_cache.has(icon_kind):
		return _icon_cache[icon_kind] as ImageTexture

	var img := Image.create(ICON_SIZE, ICON_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	_paint_medallion_base(img)
	_paint_glyph(img, icon_kind)

	var tex := ImageTexture.create_from_image(img)
	_icon_cache[icon_kind] = tex
	return tex


static func _get_ground_ring_texture() -> ImageTexture:
	if _ring_tex != null:
		return _ring_tex

	var img := Image.create(ICON_SIZE, ICON_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var cx: float = CENTER_COORD
	var cy: float = CENTER_COORD

	for y: int in range(ICON_SIZE):
		for x: int in range(ICON_SIZE):
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			var dist: float = sqrt(dx * dx + dy * dy)
			var ang: float = atan2(dy, dx)

			var alpha: float = 0.0
			# Soft outer compass halo
			var outer_d: float = absf(dist - 25.0)
			if outer_d < 3.0:
				var dash: float = 0.55 + 0.45 * smoothstep(-0.2, 0.35, cos(ang * 12.0))
				alpha = maxf(alpha, (1.0 - outer_d / 3.0) * 0.72 * dash)

			# Crisp inner hairline brass ring
			var inner_d: float = absf(dist - 20.5)
			if inner_d < 1.35:
				alpha = maxf(alpha, (1.0 - inner_d / 1.35) * 0.55)

			if alpha > 0.005:
				var warm: float = 0.85 + 0.15 * cos(ang * 4.0)
				img.set_pixel(x, y, Color(
					COL_BRASS_HI.r * warm,
					COL_BRASS_HI.g * warm,
					COL_BRASS_HI.b * warm,
					clampf(alpha, 0.0, 1.0)
				))

	# 4 subtle cardinal brass compass ticks (N/S/E/W)
	for k: int in range(4):
		var a: float = float(k) * (PI * 0.5)
		var ca: float = cos(a)
		var sa: float = sin(a)
		_draw_thick_line(
			img,
			cx + ca * 18.5, cy + sa * 18.5,
			cx + ca * 28.5, cy + sa * 28.5,
			1.2,
			Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.85)
		)
		_draw_disc(img, cx + ca * 25.0, cy + sa * 25.0, 1.8, Color(COL_IVORY.r, COL_IVORY.g, COL_IVORY.b, 0.90))

	_ring_tex = ImageTexture.create_from_image(img)
	return _ring_tex


static func _paint_medallion_base(img: Image) -> void:
	var cx: float = CENTER_COORD
	var cy: float = CENTER_COORD

	for y: int in range(ICON_SIZE):
		for x: int in range(ICON_SIZE):
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			var dist: float = sqrt(dx * dx + dy * dy)
			if dist > MEDALLION_RADIUS + 1.2:
				continue

			# Directional light from top-left (-0.707, -0.707) for hammered brass sheen
			var ndx: float = dx / maxf(dist, 0.001)
			var ndy: float = dy / maxf(dist, 0.001)
			var light_dot: float = clampf((-ndx * 0.72 - ndy * 0.72) * 0.5 + 0.5, 0.0, 1.0)

			var col := Color(0.0, 0.0, 0.0, 0.0)

			if dist <= 22.8:
				# Smoked-oak interior with subtle radial vignette and warm center glow
				var r_t: float = clampf(dist / 22.8, 0.0, 1.0)
				var vig: float = r_t * r_t
				col = COL_OAK_BASE.lerp(COL_OAK_EDGE, vig)
				# Subtle wood-grain horizontal micro-variation
				var grain: float = sin(float(y) * 1.4 + sin(float(x) * 0.25) * 1.2) * 0.014
				col.r = clampf(col.r + grain, 0.0, 1.0)
				col.g = clampf(col.g + grain * 0.75, 0.0, 1.0)
				col.b = clampf(col.b + grain * 0.5, 0.0, 1.0)
				# Subtle inner shadow bevel right inside the brass ring
				if dist > 20.6:
					var shd_t: float = (dist - 20.6) / 2.2
					col = col.lerp(Color(0.03, 0.02, 0.01, 0.96), shd_t * 0.65)
			elif dist <= 24.4:
				# Inner recessed brass groove (shadowed)
				col = COL_BRASS_SHD.lerp(COL_BRASS_MID, light_dot * 0.55)
			elif dist <= 27.4:
				# Primary hammered-brass outer bezel rim
				var rim_t: float = absf(dist - 25.9) / 1.5
				var hammer: float = 0.94 + 0.06 * sin(atan2(dy, dx) * 18.0)
				var base_brass: Color = COL_BRASS_SHD.lerp(COL_BRASS_HI, light_dot * 0.85 + 0.15)
				col = base_brass.lerp(COL_BRASS_SHD, rim_t * 0.35)
				col.r = clampf(col.r * hammer, 0.0, 1.0)
				col.g = clampf(col.g * hammer, 0.0, 1.0)
				col.b = clampf(col.b * hammer, 0.0, 1.0)
				# Top-left specular glint along outer bevel
				if light_dot > 0.80 and rim_t < 0.65:
					var spec_t: float = (light_dot - 0.80) / 0.20 * (1.0 - rim_t / 0.65)
					col = col.lerp(COL_SPEC, spec_t * 0.75)
					col.a = 1.0
			else:
				# Darkened outer coin edge with smooth anti-aliased falloff
				var edge_a: float = clampf(1.0 - (dist - 27.4) / 1.1, 0.0, 1.0)
				col = Color(0.18, 0.12, 0.05, edge_a)

			if col.a > 0.004:
				img.set_pixel(x, y, col)

	# 4 tiny hammered brass cardinal studs on the outer bezel
	for k: int in range(4):
		var a: float = float(k) * (PI * 0.5)
		_draw_disc(img, cx + cos(a) * 25.8, cy + sin(a) * 25.8, 1.05, COL_SPEC)


static func _paint_glyph(img: Image, icon_kind: String) -> void:
	match icon_kind:
		"winch":
			_glyph_winch(img)
		"culvert":
			_glyph_culvert(img)
		"campfire":
			_glyph_campfire(img)
		"knot":
			_glyph_knot(img)
		"crane":
			_glyph_crane(img)
		"shrine":
			_glyph_shrine(img)
		"ledger":
			_glyph_ledger(img)
		"crop":
			_glyph_crop(img)
		"trap":
			_glyph_trap(img)
		"bell":
			_glyph_bell(img)
		"poster":
			_glyph_poster(img)
		"dye":
			_glyph_dye(img)
		"chest":
			_glyph_chest(img)
		"barge":
			_glyph_barge(img)
		"border":
			_glyph_border(img)
		"horse":
			_glyph_horse(img)
		"door":
			_glyph_door(img)
		_:
			_glyph_fallback(img)


# --- 1. WINCH: spoked timber winch wheel with axle & taut vertical rope ---
static func _glyph_winch(img: Image) -> void:
	var wx: float = 29.0
	var wy: float = 31.0
	# Taut vertical rope descending from right side of wheel
	_draw_thick_line(img, 41.0, 31.0, 41.0, 46.5, 1.5, COL_GOLD)
	_draw_disc(img, 41.0, 46.5, 2.0, COL_IVORY)
	# 6 protruding capstan spokes
	for i: int in range(6):
		var a: float = float(i) * (PI / 3.0) + 0.25
		_draw_thick_line(
			img,
			wx + cos(a) * 3.0, wy + sin(a) * 3.0,
			wx + cos(a) * 14.5, wy + sin(a) * 14.5,
			1.4,
			COL_WOOD
		)
		_draw_disc(img, wx + cos(a) * 14.5, wy + sin(a) * 14.5, 1.4, COL_GOLD)
	# Outer wheel rim
	_draw_ring(img, wx, wy, 10.5, 2.2, COL_IVORY)
	# Brass axle hub
	_draw_disc(img, wx, wy, 3.8, COL_GOLD)
	_draw_disc(img, wx, wy, 1.5, COL_OAK_EDGE)


# --- 2. CULVERT: arched iron drainage grate bars with two glowing drake-eye glints ---
static func _glyph_culvert(img: Image) -> void:
	var cx: float = 31.5
	# Dark interior recess behind grate
	_draw_disc(img, cx, 31.0, 12.5, Color(0.03, 0.02, 0.015, 0.90))
	_draw_rect(img, 19.0, 31.0, 25.0, 13.0, Color(0.03, 0.02, 0.015, 0.90))
	# Two glowing golden drake-eye glints peering from behind the grate
	_draw_disc(img, 27.0, 29.0, 3.6, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.45))
	_draw_disc(img, 36.0, 29.0, 3.6, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.45))
	_draw_disc(img, 27.0, 29.0, 1.9, COL_GOLD)
	_draw_disc(img, 36.0, 29.0, 1.9, COL_GOLD)
	_draw_disc(img, 27.0, 29.0, 0.9, COL_IVORY)
	_draw_disc(img, 36.0, 29.0, 0.9, COL_IVORY)
	# Vertical iron grate bars
	_draw_thick_line(img, 24.0, 21.5, 24.0, 44.0, 1.25, COL_IVORY)
	_draw_thick_line(img, 31.5, 18.5, 31.5, 44.0, 1.25, COL_IVORY)
	_draw_thick_line(img, 39.0, 21.5, 39.0, 44.0, 1.25, COL_IVORY)
	# Horizontal tie bar
	_draw_thick_line(img, 19.0, 36.5, 44.0, 36.5, 1.2, COL_GOLD)
	# Arched stone/iron culvert frame
	_draw_arc(img, cx, 31.0, 13.0, PI, TAU, 2.0, COL_IVORY)
	_draw_thick_line(img, 18.5, 31.0, 18.5, 44.5, 2.0, COL_IVORY)
	_draw_thick_line(img, 44.5, 31.0, 44.5, 44.5, 2.0, COL_IVORY)
	_draw_thick_line(img, 16.5, 44.5, 46.5, 44.5, 2.0, COL_GOLD)


# --- 3. CAMPFIRE: layered golden-amber hearth flame tongue over crossed firewood logs ---
static func _glyph_campfire(img: Image) -> void:
	# Crossed firewood logs
	_draw_thick_line(img, 19.0, 44.0, 44.0, 37.5, 2.2, COL_WOOD)
	_draw_thick_line(img, 19.0, 37.5, 44.0, 44.0, 2.2, COL_BRASS_HI)
	# Outer amber flame tongue
	_draw_disc(img, 31.5, 33.5, 9.0, COL_AMBER)
	_draw_tri(img, Vector2(22.5, 32.5), Vector2(40.5, 32.5), Vector2(31.5, 15.5), COL_AMBER)
	_draw_tri(img, Vector2(23.5, 35.0), Vector2(31.0, 27.0), Vector2(24.5, 20.5), COL_AMBER)
	_draw_tri(img, Vector2(39.5, 35.0), Vector2(32.0, 27.0), Vector2(38.5, 22.0), COL_AMBER)
	# Mid golden flame
	_draw_disc(img, 31.5, 34.5, 6.2, COL_GOLD)
	_draw_tri(img, Vector2(25.3, 34.0), Vector2(37.7, 34.0), Vector2(31.5, 20.0), COL_GOLD)
	# Bright ivory inner hearth core
	_draw_disc(img, 31.5, 36.0, 3.2, COL_IVORY)
	_draw_tri(img, Vector2(28.4, 35.5), Vector2(34.6, 35.5), Vector2(31.5, 27.0), COL_IVORY)


# --- 4. KNOT: upright figure-8 double-loop nautical hemp rope knot with frayed tails ---
static func _glyph_knot(img: Image) -> void:
	const HEMP_HI := Color(0.92, 0.78, 0.46, 1.0)
	const HEMP_MID := Color(0.74, 0.56, 0.28, 1.0)
	const HEMP_SHD := Color(0.28, 0.18, 0.07, 0.90)
	const HEMP_TIP := Color(0.96, 0.88, 0.66, 1.0)

	var cx: float = 31.5
	var top_cy: float = 24.5
	var bot_cy: float = 38.5
	var loop_r: float = 6.7

	# Two short curved frayed rope tails: top-right & bottom-left
	# Top-right tail curving out from upper bight
	_draw_thick_line(img, 36.8, 20.8, 42.0, 17.8, 2.2, HEMP_SHD)
	_draw_thick_line(img, 36.8, 20.6, 41.8, 17.6, 1.6, HEMP_MID)
	_draw_thick_line(img, 37.0, 20.3, 41.5, 17.4, 1.0, HEMP_HI)
	# Frayed top-right strands
	_draw_thick_line(img, 41.8, 17.6, 45.6, 15.8, 0.85, HEMP_HI)
	_draw_thick_line(img, 41.8, 17.6, 45.8, 18.4, 0.80, HEMP_MID)
	_draw_thick_line(img, 42.0, 17.4, 44.6, 14.2, 0.70, HEMP_TIP)

	# Bottom-left tail curving out from lower bight
	_draw_thick_line(img, 26.2, 42.2, 21.0, 45.2, 2.2, HEMP_SHD)
	_draw_thick_line(img, 26.2, 42.4, 21.2, 45.4, 1.6, HEMP_MID)
	_draw_thick_line(img, 26.0, 42.7, 21.5, 45.6, 1.0, HEMP_HI)
	# Frayed bottom-left strands
	_draw_thick_line(img, 21.2, 45.4, 17.4, 47.2, 0.85, HEMP_HI)
	_draw_thick_line(img, 21.2, 45.4, 17.2, 44.6, 0.80, HEMP_MID)
	_draw_thick_line(img, 21.0, 45.6, 18.4, 48.8, 0.70, HEMP_TIP)

	# Dark rope twist shadow backing under both stacked figure-8 bights
	_draw_ring(img, cx, top_cy, loop_r, 4.4, HEMP_SHD)
	_draw_ring(img, cx, bot_cy, loop_r, 4.4, HEMP_SHD)

	# Warm golden-hemp stacked upper & lower bights (distinct upright "8" silhouette)
	_draw_ring(img, cx, top_cy, loop_r, 3.0, HEMP_MID)
	_draw_ring(img, cx, bot_cy, loop_r, 3.0, HEMP_MID)
	_draw_ring(img, cx - 0.3, top_cy - 0.3, loop_r, 1.9, HEMP_HI)
	_draw_ring(img, cx - 0.3, bot_cy - 0.3, loop_r, 1.9, HEMP_HI)

	# Subtle dark rope-twist lay notches around both loops
	for i: int in range(6):
		var a: float = float(i) * (TAU / 6.0) + 0.35
		var tx: float = cx + cos(a) * loop_r
		var ty_top: float = top_cy + sin(a) * loop_r
		var ty_bot: float = bot_cy + sin(a) * loop_r
		var nx: float = -sin(a) * 1.1
		var ny: float = cos(a) * 1.1
		_draw_thick_line(img, tx - nx, ty_top - ny, tx + nx, ty_top + ny, 0.55, HEMP_SHD)
		_draw_thick_line(img, tx - nx, ty_bot - ny, tx + nx, ty_bot + ny, 0.55, HEMP_SHD)

	# Clean over-under rope cinch right at the narrow figure-8 waist (31.5, 31.5)
	_draw_thick_line(img, 28.4, 30.2, 34.6, 32.8, 2.3, HEMP_SHD)
	_draw_thick_line(img, 28.6, 30.3, 34.4, 32.7, 1.4, HEMP_HI)
	_draw_disc(img, cx, 31.5, 1.3, HEMP_TIP)


# --- 5. CRANE: pulley wheel at top with curved forged iron hoist hook below ---
static func _glyph_crane(img: Image) -> void:
	# Top shackle & pulley wheel
	_draw_thick_line(img, 31.5, 14.5, 31.5, 18.0, 1.5, COL_GOLD)
	_draw_ring(img, 31.5, 22.5, 5.2, 2.0, COL_IVORY)
	_draw_disc(img, 31.5, 22.5, 2.0, COL_GOLD)
	# Cable & hook shank
	_draw_thick_line(img, 31.5, 27.5, 31.5, 35.0, 1.8, COL_GOLD)
	# Curved forged iron hoist hook
	_draw_arc(img, 31.5, 40.2, 5.8, -0.45 * PI, 0.92 * PI, 2.2, COL_IVORY)
	# Hook barb tip
	_draw_tri(img, Vector2(24.0, 39.0), Vector2(27.8, 37.2), Vector2(26.2, 41.8), COL_IVORY)


# --- 6. SHRINE: radiant winged golden dragon sigil / sunburst crest ---
static func _glyph_shrine(img: Image) -> void:
	var cx: float = 31.5
	var cy: float = 31.5
	# Subtle radial sunburst rays
	for i: int in range(8):
		var a: float = float(i) * (PI * 0.25)
		_draw_thick_line(
			img,
			cx + cos(a) * 6.0, cy + sin(a) * 6.0,
			cx + cos(a) * 16.5, cy + sin(a) * 16.5,
			0.9,
			Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55)
		)
	# Swept dragon wings (left & right)
	_draw_tri(img, Vector2(31.5, 33.5), Vector2(15.5, 21.5), Vector2(20.5, 34.5), COL_GOLD)
	_draw_tri(img, Vector2(31.5, 33.5), Vector2(47.5, 21.5), Vector2(42.5, 34.5), COL_GOLD)
	_draw_tri(img, Vector2(31.5, 35.5), Vector2(18.0, 32.0), Vector2(24.5, 39.5), COL_IVORY)
	_draw_tri(img, Vector2(31.5, 35.5), Vector2(45.0, 32.0), Vector2(38.5, 39.5), COL_IVORY)
	# Central dragon spine, tail & horned crest
	_draw_tri(img, Vector2(28.5, 25.0), Vector2(34.5, 25.0), Vector2(31.5, 16.5), COL_IVORY)
	_draw_tri(img, Vector2(29.0, 34.0), Vector2(34.0, 34.0), Vector2(31.5, 46.5), COL_GOLD)
	_draw_disc(img, cx, 31.0, 3.2, COL_IVORY)
	_draw_disc(img, cx, 31.0, 1.6, COL_AMBER)


# --- 7. LEDGER: open stitched parchment ledger book with small crimson wax seal dot ---
static func _glyph_ledger(img: Image) -> void:
	# Book leather cover backing
	_draw_rect(img, 16.0, 22.0, 31.0, 21.0, COL_WOOD)
	# Left & right open parchment pages
	_draw_rect(img, 17.5, 23.0, 13.0, 18.5, COL_IVORY)
	_draw_rect(img, 32.5, 23.0, 13.0, 18.5, COL_IVORY)
	# Center stitched spine
	_draw_thick_line(img, 31.5, 22.5, 31.5, 42.5, 1.3, COL_OAK_EDGE)
	_draw_thick_line(img, 30.0, 27.0, 33.0, 27.0, 0.9, COL_GOLD)
	_draw_thick_line(img, 30.0, 32.5, 33.0, 32.5, 0.9, COL_GOLD)
	_draw_thick_line(img, 30.0, 38.0, 33.0, 38.0, 0.9, COL_GOLD)
	# Subtle decorative ruled lines (pure geometry, zero text)
	for row: int in range(3):
		var ry: float = 26.5 + float(row) * 4.5
		_draw_thick_line(img, 20.0, ry, 28.0, ry, 0.75, COL_BRASS_SHD)
		if row < 2:
			_draw_thick_line(img, 35.0, ry, 43.0, ry, 0.75, COL_BRASS_SHD)
	# Crimson wax seal dot on lower-right page
	_draw_thick_line(img, 39.5, 37.0, 38.0, 42.5, 1.0, COL_CRIMSON)
	_draw_thick_line(img, 41.0, 37.0, 42.5, 42.5, 1.0, COL_CRIMSON)
	_draw_disc(img, 40.2, 36.8, 3.0, COL_CRIMSON)
	_draw_ring(img, 40.2, 36.8, 1.7, 0.7, COL_GOLD)


# --- 8. CROP: golden tied wheat sheaf with three fanned stalks ---
static func _glyph_crop(img: Image) -> void:
	# Three fanned stalks (flared at base, gathered at waist, fanned at ears)
	_draw_thick_line(img, 26.5, 45.0, 31.5, 35.0, 1.3, COL_GOLD)
	_draw_thick_line(img, 31.5, 45.5, 31.5, 18.0, 1.4, COL_GOLD)
	_draw_thick_line(img, 36.5, 45.0, 31.5, 35.0, 1.3, COL_GOLD)
	_draw_thick_line(img, 31.5, 35.0, 22.0, 20.0, 1.3, COL_GOLD)
	_draw_thick_line(img, 31.5, 35.0, 41.0, 20.0, 1.3, COL_GOLD)
	# Wheat ear kernels along each of the 3 upper stalks
	for step: int in range(3):
		var t: float = float(step)
		# Center ear
		_draw_disc(img, 31.5, 17.5 + t * 3.8, 2.2, COL_IVORY)
		# Left ear
		_draw_disc(img, 21.5 + t * 2.1, 19.5 + t * 3.4, 2.0, COL_GOLD)
		# Right ear
		_draw_disc(img, 41.5 - t * 2.1, 19.5 + t * 3.4, 2.0, COL_GOLD)
	# Binding twine sash around waist
	_draw_thick_line(img, 26.0, 35.0, 37.0, 35.0, 2.0, COL_IVORY)


# --- 9. TRAP: tensioned timber catch / notched gear mechanism with taut trip-line ---
static func _glyph_trap(img: Image) -> void:
	var gx: float = 31.0
	var gy: float = 30.5
	# Taut diagonal trip-line + ground stake
	_draw_thick_line(img, 16.5, 43.0, 25.0, 35.5, 1.3, COL_GOLD)
	_draw_thick_line(img, 16.5, 39.5, 16.5, 45.5, 1.8, COL_WOOD)
	# Notched ratchet gear teeth (8 teeth)
	for i: int in range(8):
		var a: float = float(i) * (PI * 0.25)
		_draw_thick_line(
			img,
			gx + cos(a) * 7.2, gy + sin(a) * 7.2,
			gx + cos(a) * 11.2, gy + sin(a) * 11.2,
			1.8,
			COL_IVORY
		)
	_draw_ring(img, gx, gy, 7.6, 2.2, COL_IVORY)
	_draw_disc(img, gx, gy, 2.5, COL_GOLD)
	# Tensioned timber trigger pawl engaging top-right tooth
	_draw_thick_line(img, 37.5, 22.0, 46.5, 27.5, 2.0, COL_GOLD)
	_draw_disc(img, 45.5, 27.0, 2.0, COL_IVORY)


# --- 10. BELL: flared brass alarm bell with hanging clapper & small sound arcs ---
static func _glyph_bell(img: Image) -> void:
	# Crown suspension loop
	_draw_ring(img, 31.5, 18.5, 2.6, 1.3, COL_GOLD)
	# Bell dome & flared skirt
	_draw_disc(img, 31.5, 25.5, 6.8, COL_GOLD)
	_draw_tri(img, Vector2(24.7, 25.0), Vector2(38.3, 25.0), Vector2(20.0, 39.0), COL_GOLD)
	_draw_tri(img, Vector2(38.3, 25.0), Vector2(20.0, 39.0), Vector2(43.0, 39.0), COL_GOLD)
	# Inner highlight ridge on bell
	_draw_thick_line(img, 28.5, 24.0, 25.5, 36.5, 1.3, COL_IVORY)
	# Flared lip rim
	_draw_thick_line(img, 19.0, 39.0, 44.0, 39.0, 2.0, COL_IVORY)
	# Hanging clapper
	_draw_thick_line(img, 31.5, 39.5, 31.5, 42.5, 1.3, COL_IVORY)
	_draw_disc(img, 31.5, 43.2, 2.4, COL_IVORY)
	# Small sound arcs on left & right
	_draw_arc(img, 20.5, 30.5, 5.5, 0.72 * PI, 1.28 * PI, 1.1, COL_IVORY)
	_draw_arc(img, 42.5, 30.5, 5.5, -0.28 * PI, 0.28 * PI, 1.1, COL_IVORY)


# --- 11. POSTER: curled parchment sheet with crimson wax stamp ---
static func _glyph_poster(img: Image) -> void:
	# Curled parchment backing
	_draw_rect(img, 21.5, 18.0, 20.0, 26.0, COL_IVORY)
	# Top scroll curl & bottom curled corner
	_draw_thick_line(img, 20.5, 18.0, 42.5, 18.0, 2.0, COL_GOLD)
	_draw_tri(img, Vector2(35.5, 44.0), Vector2(41.5, 44.0), Vector2(41.5, 38.0), COL_OAK_EDGE)
	_draw_tri(img, Vector2(35.5, 44.0), Vector2(35.5, 38.0), Vector2(41.5, 38.0), COL_WOOD)
	# Decorative seal banner bars (pure geometry, zero text)
	_draw_thick_line(img, 25.0, 23.0, 38.0, 23.0, 1.2, COL_BRASS_SHD)
	_draw_thick_line(img, 25.0, 27.0, 36.0, 27.0, 1.0, COL_BRASS_SHD)
	_draw_thick_line(img, 25.0, 30.5, 37.5, 30.5, 1.0, COL_BRASS_SHD)
	# Bold crimson wax stamp
	_draw_disc(img, 30.5, 37.5, 3.8, COL_CRIMSON)
	_draw_ring(img, 30.5, 37.5, 2.1, 0.75, COL_GOLD)


# --- 12. DYE: round steaming indigo dye vat with two wavy vapor curls ---
static func _glyph_dye(img: Image) -> void:
	# Cauldron / wooden dye vat body
	_draw_disc(img, 31.5, 37.0, 10.5, COL_WOOD)
	_draw_rect(img, 21.0, 30.5, 21.0, 8.0, COL_WOOD)
	# Iron hoop bands
	_draw_thick_line(img, 20.8, 35.5, 42.2, 35.5, 1.4, COL_IVORY)
	_draw_thick_line(img, 22.0, 41.0, 41.0, 41.0, 1.3, COL_GOLD)
	# Rim & glowing indigo dye surface
	_draw_thick_line(img, 20.0, 30.5, 43.0, 30.5, 2.2, COL_IVORY)
	_draw_thick_line(img, 22.5, 30.5, 40.5, 30.5, 2.4, COL_INDIGO)
	# Two wavy vapor curls rising from dye surface
	_draw_arc(img, 27.5, 24.5, 2.6, 0.5 * PI, 1.5 * PI, 1.2, COL_IVORY)
	_draw_arc(img, 27.5, 19.5, 2.6, -0.5 * PI, 0.5 * PI, 1.2, COL_IVORY)
	_draw_arc(img, 36.0, 24.5, 2.6, 0.5 * PI, 1.5 * PI, 1.2, COL_IVORY)
	_draw_arc(img, 36.0, 19.5, 2.6, -0.5 * PI, 0.5 * PI, 1.2, COL_IVORY)


# --- 13. CHEST: iron-banded coffer silhouette with gold keyhole ---
static func _glyph_chest(img: Image) -> void:
	# Coffer body & domed lid
	_draw_rect(img, 18.5, 28.5, 26.0, 14.5, COL_WOOD)
	_draw_rect(img, 19.5, 22.0, 24.0, 6.5, COL_BRASS_HI)
	# Outer ivory framing
	_draw_thick_line(img, 18.5, 28.5, 44.5, 28.5, 1.6, COL_IVORY)
	_draw_thick_line(img, 18.5, 43.0, 44.5, 43.0, 1.6, COL_IVORY)
	_draw_thick_line(img, 19.5, 22.0, 43.5, 22.0, 1.6, COL_IVORY)
	# Vertical iron bands
	_draw_thick_line(img, 23.5, 22.0, 23.5, 43.0, 1.8, COL_IVORY)
	_draw_thick_line(img, 39.5, 22.0, 39.5, 43.0, 1.8, COL_IVORY)
	# Gold lock escutcheon & keyhole
	_draw_rect(img, 28.8, 27.0, 5.4, 7.2, COL_GOLD)
	_draw_disc(img, 31.5, 29.6, 1.3, COL_OAK_EDGE)
	_draw_thick_line(img, 31.5, 30.2, 31.5, 32.8, 0.9, COL_OAK_EDGE)


# --- 14. BARGE: curved wooden river barge hull over two wave crests + diagonal oar ---
static func _glyph_barge(img: Image) -> void:
	# Small cargo crate silhouette on deck
	_draw_rect(img, 25.5, 24.5, 9.0, 5.5, COL_WOOD)
	_draw_thick_line(img, 25.5, 24.5, 34.5, 24.5, 1.1, COL_GOLD)
	# Curved wooden river barge hull
	_draw_tri(img, Vector2(16.5, 30.0), Vector2(46.5, 30.0), Vector2(22.0, 37.0), COL_IVORY)
	_draw_tri(img, Vector2(46.5, 30.0), Vector2(22.0, 37.0), Vector2(41.0, 37.0), COL_IVORY)
	_draw_thick_line(img, 16.5, 30.0, 46.5, 30.0, 1.4, COL_GOLD)
	# Diagonal steering oar
	_draw_thick_line(img, 35.0, 23.0, 46.0, 39.5, 1.4, COL_GOLD)
	_draw_disc(img, 46.0, 39.5, 1.8, COL_GOLD)
	# Two gentle wave crests below hull
	_draw_arc(img, 23.0, 43.0, 5.5, 1.15 * PI, 1.85 * PI, 1.3, COL_IVORY)
	_draw_arc(img, 34.0, 43.0, 5.5, 1.15 * PI, 1.85 * PI, 1.3, COL_IVORY)
	_draw_arc(img, 28.5, 47.0, 5.5, 1.15 * PI, 1.85 * PI, 1.1, COL_GOLD)


# --- 15. BORDER: carved Flemish compass-rose / milestone wayfinder chevron ---
static func _glyph_border(img: Image) -> void:
	var cx: float = 31.5
	var cy: float = 31.5
	# Subtle brass compass ring
	_draw_ring(img, cx, cy, 10.5, 1.3, COL_GOLD)
	# 4-point carved compass-rose star
	_draw_tri(img, Vector2(cx - 3.6, cy), Vector2(cx + 3.6, cy), Vector2(cx, 15.5), COL_IVORY)
	_draw_tri(img, Vector2(cx - 3.6, cy), Vector2(cx + 3.6, cy), Vector2(cx, 47.5), COL_GOLD)
	_draw_tri(img, Vector2(cx, cy - 3.6), Vector2(cx, cy + 3.6), Vector2(15.5, cy), COL_GOLD)
	_draw_tri(img, Vector2(cx, cy - 3.6), Vector2(cx, cy + 3.6), Vector2(47.5, cy), COL_IVORY)
	# Center boss rivet
	_draw_disc(img, cx, cy, 2.8, COL_GOLD)
	_draw_disc(img, cx, cy, 1.3, COL_OAK_EDGE)


# --- 16. HORSE: curved forged-iron stirrup & bridle ring ---
static func _glyph_horse(img: Image) -> void:
	# Top bridle ring
	_draw_ring(img, 31.5, 19.5, 3.6, 1.6, COL_GOLD)
	# Stirrup neck
	_draw_thick_line(img, 31.5, 23.0, 31.5, 26.0, 1.8, COL_IVORY)
	# Sweeping forged-iron stirrup arch
	_draw_arc(img, 31.5, 35.5, 10.0, PI, TAU, 2.0, COL_IVORY)
	_draw_thick_line(img, 21.5, 35.5, 21.5, 42.0, 2.0, COL_IVORY)
	_draw_thick_line(img, 41.5, 35.5, 41.5, 42.0, 2.0, COL_IVORY)
	# Flat stirrup foot tread bar
	_draw_thick_line(img, 19.5, 42.0, 43.5, 42.0, 2.4, COL_GOLD)


# --- 17. DOOR: forged brass ring knocker on escutcheon plate ---
static func _glyph_door(img: Image) -> void:
	# Ornate diamond/shield escutcheon backplate
	_draw_tri(img, Vector2(24.5, 26.5), Vector2(38.5, 26.5), Vector2(31.5, 16.5), COL_GOLD)
	_draw_tri(img, Vector2(24.5, 26.5), Vector2(38.5, 26.5), Vector2(31.5, 35.5), COL_GOLD)
	# Top & bottom rivets
	_draw_disc(img, 31.5, 20.5, 1.3, COL_OAK_EDGE)
	# Heavy hanging brass knocker ring
	_draw_ring(img, 31.5, 35.0, 9.2, 2.3, COL_IVORY)
	# Central mounting boss over top of ring
	_draw_disc(img, 31.5, 26.0, 3.2, COL_IVORY)
	_draw_disc(img, 31.5, 26.0, 1.5, COL_BRASS_SHD)


# --- FALLBACK: four-point hammered brass diamond crest ---
static func _glyph_fallback(img: Image) -> void:
	var cx: float = 31.5
	var cy: float = 31.5
	_draw_ring(img, cx, cy, 9.5, 1.6, COL_GOLD)
	_draw_tri(img, Vector2(cx - 4.0, cy), Vector2(cx + 4.0, cy), Vector2(cx, cy - 11.0), COL_IVORY)
	_draw_tri(img, Vector2(cx - 4.0, cy), Vector2(cx + 4.0, cy), Vector2(cx, cy + 11.0), COL_IVORY)
	_draw_disc(img, cx, cy, 2.5, COL_GOLD)


# ==============================================================================
# CLEAN ANTI-ALIASED RASTER PRIMITIVES
# ==============================================================================

static func _blend_px(img: Image, x: int, y: int, col: Color, cov: float) -> void:
	if x < 0 or x >= ICON_SIZE or y < 0 or y >= ICON_SIZE:
		return
	var a: float = col.a * clampf(cov, 0.0, 1.0)
	if a <= 0.004:
		return
	var dst: Color = img.get_pixel(x, y)
	var out_a: float = a + dst.a * (1.0 - a)
	if out_a <= 0.001:
		return
	var out_r: float = (col.r * a + dst.r * dst.a * (1.0 - a)) / out_a
	var out_g: float = (col.g * a + dst.g * dst.a * (1.0 - a)) / out_a
	var out_b: float = (col.b * a + dst.b * dst.a * (1.0 - a)) / out_a
	img.set_pixel(x, y, Color(out_r, out_g, out_b, out_a))


static func _draw_disc(img: Image, cx: float, cy: float, radius: float, col: Color) -> void:
	var x0: int = maxi(0, int(floor(cx - radius - 1.5)))
	var x1: int = mini(ICON_SIZE - 1, int(ceil(cx + radius + 1.5)))
	var y0: int = maxi(0, int(floor(cy - radius - 1.5)))
	var y1: int = mini(ICON_SIZE - 1, int(ceil(cy + radius + 1.5)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var d: float = sqrt((float(x) - cx) * (float(x) - cx) + (float(y) - cy) * (float(y) - cy))
			var cov: float = clampf(radius + 0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(img, x, y, col, cov)


static func _draw_ring(img: Image, cx: float, cy: float, radius: float, thickness: float, col: Color) -> void:
	var half_t: float = maxf(thickness * 0.5, 0.4)
	var pad: float = radius + half_t + 1.5
	var x0: int = maxi(0, int(floor(cx - pad)))
	var x1: int = mini(ICON_SIZE - 1, int(ceil(cx + pad)))
	var y0: int = maxi(0, int(floor(cy - pad)))
	var y1: int = mini(ICON_SIZE - 1, int(ceil(cy + pad)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var d: float = absf(sqrt((float(x) - cx) * (float(x) - cx) + (float(y) - cy) * (float(y) - cy)) - radius)
			var cov: float = clampf(half_t + 0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(img, x, y, col, cov)


static func _draw_thick_line(img: Image, x1: float, y1: float, x2: float, y2: float, half_width: float, col: Color) -> void:
	var hw: float = maxf(half_width, 0.45)
	var min_x: int = maxi(0, int(floor(minf(x1, x2) - hw - 1.5)))
	var max_x: int = mini(ICON_SIZE - 1, int(ceil(maxf(x1, x2) + hw + 1.5)))
	var min_y: int = maxi(0, int(floor(minf(y1, y2) - hw - 1.5)))
	var max_y: int = mini(ICON_SIZE - 1, int(ceil(maxf(y1, y2) + hw + 1.5)))
	var vx: float = x2 - x1
	var vy: float = y2 - y1
	var len_sq: float = vx * vx + vy * vy

	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var px: float = float(x) - x1
			var py: float = float(y) - y1
			var t: float = 0.0
			if len_sq > 0.0001:
				t = clampf((px * vx + py * vy) / len_sq, 0.0, 1.0)
			var dx: float = px - vx * t
			var dy: float = py - vy * t
			var d: float = sqrt(dx * dx + dy * dy)
			var cov: float = clampf(hw + 0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(img, x, y, col, cov)


static func _draw_rect(img: Image, rx: float, ry: float, rw: float, rh: float, col: Color) -> void:
	var x0: int = maxi(0, int(floor(rx)))
	var x1: int = mini(ICON_SIZE - 1, int(ceil(rx + rw)))
	var y0: int = maxi(0, int(floor(ry)))
	var y1: int = mini(ICON_SIZE - 1, int(ceil(ry + rh)))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var cx_cov: float = clampf(minf(float(x) - rx + 0.5, rx + rw - float(x) + 0.5), 0.0, 1.0)
			var cy_cov: float = clampf(minf(float(y) - ry + 0.5, ry + rh - float(y) + 0.5), 0.0, 1.0)
			var cov: float = cx_cov * cy_cov
			if cov > 0.0:
				_blend_px(img, x, y, col, cov)


static func _draw_tri(img: Image, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var min_x: int = maxi(0, int(floor(minf(a.x, minf(b.x, c.x)) - 1.0)))
	var max_x: int = mini(ICON_SIZE - 1, int(ceil(maxf(a.x, maxf(b.x, c.x)) + 1.0)))
	var min_y: int = maxi(0, int(floor(minf(a.y, minf(b.y, c.y)) - 1.0)))
	var max_y: int = mini(ICON_SIZE - 1, int(ceil(maxf(a.y, maxf(b.y, c.y)) + 1.0)))

	var area: float = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	if absf(area) < 0.001:
		return
	var sgn: float = 1.0 if area > 0.0 else -1.0

	var ab_len: float = maxf(a.distance_to(b), 0.001)
	var bc_len: float = maxf(b.distance_to(c), 0.001)
	var ca_len: float = maxf(c.distance_to(a), 0.001)

	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var px: float = float(x)
			var py: float = float(y)
			var e0: float = ((b.x - a.x) * (py - a.y) - (b.y - a.y) * (px - a.x)) * sgn / ab_len
			var e1: float = ((c.x - b.x) * (py - b.y) - (c.y - b.y) * (px - b.x)) * sgn / bc_len
			var e2: float = ((a.x - c.x) * (py - c.y) - (a.y - c.y) * (px - c.x)) * sgn / ca_len
			var min_e: float = minf(e0, minf(e1, e2))
			var cov: float = clampf(min_e + 0.5, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(img, x, y, col, cov)


static func _draw_arc(
	img: Image,
	cx: float,
	cy: float,
	radius: float,
	start_angle: float,
	end_angle: float,
	thickness: float,
	col: Color
) -> void:
	var span: float = absf(end_angle - start_angle)
	var steps: int = maxi(8, int(ceil(span * radius * 0.75)))
	var hw: float = maxf(thickness * 0.5, 0.45)
	var prev_x: float = cx + cos(start_angle) * radius
	var prev_y: float = cy + sin(start_angle) * radius
	for i: int in range(1, steps + 1):
		var t: float = float(i) / float(steps)
		var ang: float = lerpf(start_angle, end_angle, t)
		var nx: float = cx + cos(ang) * radius
		var ny: float = cy + sin(ang) * radius
		_draw_thick_line(img, prev_x, prev_y, nx, ny, hw, col)
		prev_x = nx
		prev_y = ny
