@tool
class_name FoliageMeshLibrary
extends RefCounted

## Procedural ArrayMesh & Silhouette Texture Library for the Seamless Foliage Pipeline.
## Provides:
## - Single-draw-call merged grass & wildflower ArrayMesh (4 variants tagged via UV2.x)
##   using narrow full-geometry tapered 3D blades (3-7 vertices per blade, zero alpha overdraw)
## - Upright 2-triangle shadow & distant impostor quad mesh
## - Species-matched tree silhouette + distant impostor ImageTextures (dappled canopy alpha)
## - Fallback procedural tree LOD0 / LOD1 meshes with transferred spherical canopy normals

const VARIANT_BLADE_SHORT := 0
const VARIANT_BLADE_TALL := 1
const VARIANT_CLOVER_PATCH := 2
const VARIANT_GRASS_TUFT := 2 # Alias kept for backwards compatibility
const VARIANT_WILDFLOWER := 3

static var _cached_merged_grass: ArrayMesh = null
static var _cached_grass_lod0: ArrayMesh = null
static var _cached_clover_lod0: ArrayMesh = null
static var _cached_flower_lod0: ArrayMesh = null
static var _cached_grass_lod1: ArrayMesh = null
static var _cached_grass_lod2: ArrayMesh = null
static var _cached_impostor_quads: Dictionary = {}
static var _cached_trimmed_hulls: Dictionary = {}
static var _cached_shadow_proxies: Dictionary = {}
static var _cached_silhouette_tex: Dictionary = {}
static var _cached_top_crown_tex: Dictionary = {}


## Returns a single merged ArrayMesh containing 4 dense foliage variants:
## - Variant 0 (UV2.x = 0): Lush 6-blade interlocking meadow grass carpet tuft
## - Variant 1 (UV2.x = 1): Tall 5-blade arching pasture grass / sedge fan
## - Variant 2 (UV2.x = 2): Ground-hugging 3-leaf clover carpet with companion grass & clover blooms
## - Variant 3 (UV2.x = 3): Multi-stem wildflower bouquet (3-4 blossoms w/ golden centers + base grass)
## Vertex layout:
## - UV.x: 0..1 across blade/leaflet width (curved cross-section specular normal)
## - UV.y: 0..1 root to tip (terrain color blend, root AO, wind bend, BACKLIGHT)
## - UV2.x: variant ID (0..3) matched against INSTANCE_CUSTOM.a for single-draw-call selection
## - UV2.y: surface mask (0.0 = grass/stem/clover leaf, 0.55 = warm flower center, 1.0 = vibrant petals)
## - NORMAL: blade/leaflet local cross-width axis for curved specular lighting
static func get_merged_grass_flower_mesh() -> ArrayMesh:
	if _cached_merged_grass != null:
		return _cached_merged_grass

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Variant 0: Dense 6-blade interlocking meadow carpet fan (18 triangles, zero alpha overdraw)
	for i in range(6):
		var ang := (float(i) / 6.0) * TAU + float(i % 2) * 0.28 + 0.14
		var dir := Vector2(cos(ang), sin(ang))
		var r_off := 0.05 + float(i % 3) * 0.065
		var base := Vector3(dir.x * r_off, 0.0, dir.y * r_off)
		var h := 0.27 + float((i * 5) % 4) * 0.052
		var bend := 0.14 + float(i % 2) * 0.095
		var w := 0.076 + float(i % 2) * 0.014
		_append_tapered_blade_5v(st, base, dir, w, h, bend, VARIANT_BLADE_SHORT, 0.0)

	# Variant 1: Tall 5-blade arching pasture grass / sedge plume (25 triangles)
	for i in range(5):
		var ang := (float(i) / 5.0) * TAU + 0.22 + float(i % 2) * 0.19
		var dir := Vector2(cos(ang), sin(ang))
		var r_off := 0.04 + float(i % 2) * 0.07
		var base := Vector3(dir.x * r_off, 0.0, dir.y * r_off)
		var h := 0.46 + float(i % 3) * 0.11
		var bend := 0.24 + float(i % 2) * 0.11
		_append_curved_blade_7v(st, base, dir, 0.070, h, bend, VARIANT_BLADE_TALL, 0.0)

	# Variant 2: Lush 3-leaf Clover Carpet (5 shamrock sprigs + 2 soft clover blooms + 4 base grass blades)
	var clover_spots := [
		[Vector2(0.0, 0.0), 0.17, 0.0],
		[Vector2(0.18, 0.11), 0.14, 1.15],
		[Vector2(-0.17, 0.13), 0.15, 2.35],
		[Vector2(-0.14, -0.16), 0.13, 3.85],
		[Vector2(0.16, -0.14), 0.16, 5.10],
	]
	for cs in clover_spots:
		var pos2: Vector2 = cs[0]
		_append_clover_sprig(st, Vector3(pos2.x, 0.0, pos2.y), float(cs[1]), 0.082, float(cs[2]), VARIANT_CLOVER_PATCH)
	# Two round pom-pom clover blossoms peeking above the shamrock leaves
	_append_clover_bloom(st, Vector3(0.06, 0.22, -0.04), 0.042, VARIANT_CLOVER_PATCH)
	_append_clover_bloom(st, Vector3(-0.11, 0.19, 0.09), 0.036, VARIANT_CLOVER_PATCH)
	# Four fine grass blades weaving through the clover bed so edges blend naturally
	for i in range(4):
		var ang := (float(i) / 4.0) * TAU + 0.52
		var dir := Vector2(cos(ang), sin(ang))
		_append_tapered_blade_5v(st, Vector3(dir.x * 0.19, 0.0, dir.y * 0.19), dir, 0.062, 0.25 + float(i % 2) * 0.06, 0.14, VARIANT_CLOVER_PATCH, 0.0)

	# Variant 3: Multi-Stem Wildflower Bouquet (3 staggered blossoms w/ golden centers + 5 lush base blades)
	var flower_stems := [
		[Vector2(0.0, 0.02), Vector2(0.15, 0.98), 0.42, 0.095, 0.112],
		[Vector2(0.16, -0.10), Vector2(0.86, -0.50), 0.35, 0.110, 0.098],
		[Vector2(-0.15, -0.08), Vector2(-0.82, -0.56), 0.31, 0.105, 0.092],
	]
	for fs in flower_stems:
		var b2: Vector2 = fs[0]
		var d2: Vector2 = (fs[1] as Vector2).normalized()
		var fh: float = float(fs[2])
		var fb: float = float(fs[3])
		var fr: float = float(fs[4])
		var b3 := Vector3(b2.x, 0.0, b2.y)
		_append_tapered_blade_5v(st, b3, d2, 0.028, fh, fb, VARIANT_WILDFLOWER, 0.0)
		var head_pos := b3 + Vector3(d2.x * fb, fh - 0.01, d2.y * fb)
		_append_wildflower_head(st, head_pos, fr, VARIANT_WILDFLOWER)
	# Companion meadow blades grounding the flower bouquet
	for i in range(5):
		var ang := (float(i) / 5.0) * TAU + 0.38
		var dir := Vector2(cos(ang), sin(ang))
		_append_tapered_blade_5v(st, Vector3(dir.x * 0.12, 0.0, dir.y * 0.12), dir, 0.068, 0.26 + float(i % 3) * 0.05, 0.15, VARIANT_WILDFLOWER, 0.0)

	_cached_merged_grass = st.commit()
	return _cached_merged_grass


## Lean Dedicated LOD0 Grass Tuft (12 triangles, zero collapsed waste):
## 4 interlocking 5-vertex arched meadow blades with varied heights for lush near-field volume.
static func get_grass_lod0_mesh() -> ArrayMesh:
	if _cached_grass_lod0 != null:
		return _cached_grass_lod0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var specs := [
		[0.18, 0.05, 0.088, 0.30, 0.14],
		[1.62, 0.09, 0.092, 0.38, 0.19],
		[3.24, 0.07, 0.086, 0.33, 0.16],
		[4.78, 0.10, 0.090, 0.44, 0.23],
	]
	for sp in specs:
		var ang := float(sp[0])
		var dir := Vector2(cos(ang), sin(ang))
		var base := Vector3(dir.x * float(sp[1]), 0.0, dir.y * float(sp[1]))
		_append_tapered_blade_5v(st, base, dir, float(sp[2]), float(sp[3]), float(sp[4]), 0, 0.0)
	_cached_grass_lod0 = st.commit()
	return _cached_grass_lod0


## Lean Dedicated LOD0 Clover Carpet Patch (22 triangles):
## 3 three-leaf shamrock sprigs (12 tris) + 2 companion grass blades (6 tris) + 1 clover bloom (4 tris).
static func get_clover_lod0_mesh() -> ArrayMesh:
	if _cached_clover_lod0 != null:
		return _cached_clover_lod0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spots := [
		[Vector2(0.0, 0.0), 0.17, 0.0],
		[Vector2(0.18, 0.12), 0.15, 2.05],
		[Vector2(-0.17, 0.11), 0.14, 4.18],
	]
	var uv2_leaf := Vector2(0.0, 0.0)
	for cs in spots:
		var p2: Vector2 = cs[0]
		var stem_h := float(cs[1])
		var yaw := float(cs[2])
		var base := Vector3(p2.x, 0.0, p2.y)
		# 1-triangle slender petiole stem
		var s_side := Vector3(-sin(yaw), 0.0, cos(yaw)) * 0.014
		var top := base + Vector3(cos(yaw) * 0.02, stem_h, sin(yaw) * 0.02)
		for v in [[base - s_side, Vector2(0.0, 0.0)], [base + s_side, Vector2(1.0, 0.0)], [top, Vector2(0.5, 0.7)]]:
			st.set_normal(s_side.normalized())
			st.set_uv(v[1])
			st.set_uv2(uv2_leaf)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])
		# 3 broad rounded-fan clover leaflets (1 tri each -> crisp shamrock silhouette!)
		var leaf_len := 0.105
		for li in range(3):
			var a := yaw + (float(li) / 3.0) * TAU
			var dir := Vector3(cos(a), 0.16, sin(a)).normalized()
			var side := Vector3(-sin(a), 0.0, cos(a))
			var p_l := top + dir * leaf_len - side * (leaf_len * 0.56) + Vector3(0.0, 0.008, 0.0)
			var p_r := top + dir * leaf_len + side * (leaf_len * 0.56) + Vector3(0.0, 0.008, 0.0)
			for v in [[top, Vector2(0.5, 0.58)], [p_l, Vector2(0.0, 0.94)], [p_r, Vector2(1.0, 0.94)]]:
				st.set_normal(side)
				st.set_uv(v[1])
				st.set_uv2(uv2_leaf)
				st.set_color(Color.WHITE)
				st.add_vertex(v[0])
	# 1 crisp crossed clover blossom (4 tris)
	var bc := Vector3(0.05, 0.21, -0.05)
	var br := 0.045
	var uv2_bloom := Vector2(0.0, 1.0)
	for i in range(2):
		var a := float(i) * (PI * 0.5) + 0.35
		var side := Vector3(cos(a), 0.0, sin(a))
		var p_bot := bc + Vector3(0.0, -br * 0.65, 0.0)
		var p_top := bc + Vector3(0.0, br * 0.85, 0.0)
		var p_l := bc - side * br
		var p_r := bc + side * br
		for v in [
			[p_bot, Vector2(0.5, 0.72)], [p_l, Vector2(0.0, 0.88)], [p_top, Vector2(0.5, 1.0)],
			[p_bot, Vector2(0.5, 0.72)], [p_top, Vector2(0.5, 1.0)], [p_r, Vector2(1.0, 0.88)],
		]:
			st.set_normal(side)
			st.set_uv(v[1])
			st.set_uv2(uv2_bloom)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])
	# 2 companion blades weaving through the clover bed (6 tris)
	for i in range(2):
		var ang := float(i) * PI + 0.75
		var dir := Vector2(cos(ang), sin(ang))
		_append_tapered_blade_5v(st, Vector3(dir.x * 0.16, 0.0, dir.y * 0.16), dir, 0.072, 0.26 + float(i) * 0.05, 0.14, 0, 0.0)
	_cached_clover_lod0 = st.commit()
	return _cached_clover_lod0


## Lean Dedicated LOD0 Wildflower Bouquet (28 triangles vs 72 previously — 2.6x lighter!):
## 3 staggered stems w/ crisp 6-petal star blossoms & raised pollen centers + 2 grounding grass blades.
static func get_flower_lod0_mesh() -> ArrayMesh:
	if _cached_flower_lod0 != null:
		return _cached_flower_lod0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stems := [
		[Vector2(0.0, 0.02), Vector2(0.15, 0.98), 0.43, 0.095, 0.118],
		[Vector2(0.16, -0.10), Vector2(0.86, -0.50), 0.35, 0.110, 0.102],
		[Vector2(-0.15, -0.08), Vector2(-0.82, -0.56), 0.31, 0.105, 0.096],
	]
	var uv2_stem := Vector2(0.0, 0.0)
	var uv2_petal := Vector2(0.0, 1.0)
	var uv2_center := Vector2(0.0, 0.55)
	for fs in stems:
		var b2: Vector2 = fs[0]
		var d2: Vector2 = (fs[1] as Vector2).normalized()
		var fh := float(fs[2])
		var fb := float(fs[3])
		var fr := float(fs[4])
		var b3 := Vector3(b2.x, 0.0, b2.y)
		var perp := Vector3(-d2.y, 0.0, d2.x)
		var head := b3 + Vector3(d2.x * fb, fh, d2.y * fb)
		# 1-triangle slender stem
		for v in [[b3 - perp * 0.018, Vector2(0.0, 0.0)], [b3 + perp * 0.018, Vector2(1.0, 0.0)], [head, Vector2(0.5, 0.85)]]:
			st.set_normal(perp)
			st.set_uv(v[1])
			st.set_uv2(uv2_stem)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])
		# 6 crisp single-triangle star petals (6 tris) + 1 raised pollen center cap (1 tri) = 7 tris/head
		for pi in range(6):
			var a := (float(pi) / 6.0) * TAU
			var pdir := Vector3(cos(a), 0.24, sin(a)).normalized()
			var pside := Vector3(-sin(a), 0.0, cos(a))
			var p_l := head + pdir * (fr * 0.24) - pside * (fr * 0.32)
			var p_r := head + pdir * (fr * 0.24) + pside * (fr * 0.32)
			var p_tip := head + pdir * fr + Vector3(0.0, fr * 0.10, 0.0)
			for v in [[p_l, Vector2(0.0, 0.84)], [p_r, Vector2(1.0, 0.84)], [p_tip, Vector2(0.5, 1.0)]]:
				st.set_normal(pside)
				st.set_uv(v[1])
				st.set_uv2(uv2_petal)
				st.set_color(Color.WHITE)
				st.add_vertex(v[0])
		var cr := fr * 0.34
		var c0 := head + Vector3(0.0, 0.022, -cr)
		var c1 := head + Vector3(cr * 0.866, 0.022, cr * 0.5)
		var c2 := head + Vector3(-cr * 0.866, 0.022, cr * 0.5)
		for v in [[c0, Vector2(0.5, 0.95)], [c1, Vector2(0.85, 0.88)], [c2, Vector2(0.15, 0.88)]]:
			st.set_normal(Vector3.UP)
			st.set_uv(v[1])
			st.set_uv2(uv2_center)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])
	# 2 lean 2-triangle grounding blades (4 tris)
	for i in range(2):
		var ang := float(i) * PI + 0.65
		var dir := Vector2(cos(ang), sin(ang))
		_append_wide_blade_4v(st, Vector3(dir.x * 0.10, 0.0, dir.y * 0.10), dir, 0.075, 0.27, 0.12)
	_cached_flower_lod0 = st.commit()
	return _cached_flower_lod0


## Ghost-of-Tsushima Widened Mid-Range Grass Tuft (LOD1: ONLY 4 triangles!):
## 2 crossed wide curved blades (2 tris each) preserve full silhouette coverage at 18-98m with zero shimmer.
static func get_grass_lod1_mesh() -> ArrayMesh:
	if _cached_grass_lod1 != null:
		return _cached_grass_lod1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_wide_blade_4v(st, Vector3(-0.05, 0.0, 0.03), Vector2(0.92, 0.38), 0.34, 0.40, 0.20)
	_append_wide_blade_4v(st, Vector3(0.06, 0.0, -0.04), Vector2(-0.42, 0.90), 0.32, 0.34, 0.17)
	_cached_grass_lod1 = st.commit()
	return _cached_grass_lod1


## Ultra-Lean Far Horizon Meadow Mat (LOD2: ONLY 2 triangles!):
## 2 broad, low-profile crossed grass fins (64-175m) merge into a soft velvety carpet on distant hills
## without looking like sparse spikes.
static func get_grass_lod2_mesh() -> ArrayMesh:
	if _cached_grass_lod2 != null:
		return _cached_grass_lod2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv2 := Vector2(0.0, 0.0)
	for i in range(2):
		var a := float(i) * (PI * 0.5) + 0.42
		var side := Vector3(cos(a), 0.0, sin(a))
		var fwd := Vector3(-sin(a), 0.0, cos(a))
		var hw := 0.58
		var h := 0.30 if i == 0 else 0.25
		var p0 := -side * hw
		var p1 := side * hw
		var tip := fwd * 0.12 + Vector3(0.0, h, 0.0)
		for v in [[p0, Vector2(0.0, 0.0)], [p1, Vector2(1.0, 0.0)], [tip, Vector2(0.5, 1.0)]]:
			st.set_normal(side)
			st.set_uv(v[1])
			st.set_uv2(uv2)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])
	_cached_grass_lod2 = st.commit()
	return _cached_grass_lod2


static func _append_wide_blade_4v(
	st: SurfaceTool,
	base_pos: Vector3,
	dir_xz: Vector2,
	width: float,
	height: float,
	bend: float
) -> void:
	var dir := dir_xz.normalized()
	var perp := Vector3(-dir.y, 0.0, dir.x)
	var fwd := Vector3(dir.x, 0.0, dir.y)
	var hw := width * 0.5
	var uv2 := Vector2(0.0, 0.0)
	var p0 := base_pos - perp * hw
	var p1 := base_pos + perp * hw
	var p2 := base_pos - perp * (hw * 0.48) + fwd * (bend * 0.42) + Vector3(0.0, height * 0.52, 0.0)
	var p3 := base_pos + perp * (hw * 0.48) + fwd * (bend * 0.42) + Vector3(0.0, height * 0.52, 0.0)
	var tip := base_pos + fwd * bend + Vector3(0.0, height, 0.0)
	# 2-triangle lean curved blade (lower trapezoid split + upper tip, actually 2 tris: base-mid + tip)
	var p_mid := (p2 + p3) * 0.5
	for v in [
		[p0, Vector2(0.0, 0.0)], [p1, Vector2(1.0, 0.0)], [p3, Vector2(0.85, 0.52)],
		[p0, Vector2(0.0, 0.0)], [p3, Vector2(0.85, 0.52)], [tip, Vector2(0.5, 1.0)],
	]:
		st.set_normal(perp)
		st.set_uv(v[1])
		st.set_uv2(uv2)
		st.set_color(Color.WHITE)
		st.add_vertex(v[0])
	var _unused := p_mid


## Builds a standalone tapered 5-vertex or 7-vertex single grass blade (for custom single-variant layers).
static func build_single_blade_mesh(width: float = 0.07, height: float = 0.38, bend: float = 0.14, seven_vert: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if seven_vert:
		_append_curved_blade_7v(st, Vector3.ZERO, Vector2(0.0, 1.0), width, height, bend, 0, 0.0)
	else:
		_append_tapered_blade_5v(st, Vector3.ZERO, Vector2(0.0, 1.0), width, height, bend, 0, 0.0)
	return st.commit()


## Builds a centered upright 2-triangle quad for shadow impostors and distant tree billboards.
## UV.y = 1.0 at base (y = y_offset), UV.y = 0.0 at crown top (y = y_offset + height).
static func get_upright_impostor_quad(width: float = 6.4, height: float = 8.4, y_offset: float = -0.35) -> ArrayMesh:
	var key := "%d_%d_%d" % [int(round(width * 100.0)), int(round(height * 100.0)), int(round(y_offset * 100.0))]
	if _cached_impostor_quads.has(key):
		return _cached_impostor_quads[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var y0 := y_offset
	var y1 := y_offset + height

	var p_bl := Vector3(-hw, y0, 0.0)
	var p_br := Vector3(hw, y0, 0.0)
	var p_tr := Vector3(hw, y1, 0.0)
	var p_tl := Vector3(-hw, y1, 0.0)

	var verts := [
		[p_bl, Vector2(0.0, 1.0)],
		[p_br, Vector2(1.0, 1.0)],
		[p_tr, Vector2(1.0, 0.0)],
		[p_bl, Vector2(0.0, 1.0)],
		[p_tr, Vector2(1.0, 0.0)],
		[p_tl, Vector2(0.0, 0.0)],
	]
	for v in verts:
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(v[1])
		st.set_color(Color.WHITE)
		st.add_vertex(v[0])

	var mesh := st.commit()
	_cached_impostor_quads[key] = mesh
	return mesh


## Builds a GTA 6-style tightly trimmed 8-vertex convex silhouette hull (6 triangles) for distant
## tree impostors, slashing wasted transparent corner fill-rate during aerial overflight.
static func get_trimmed_impostor_hull(width: float = 6.8, height: float = 8.6, y_offset: float = -0.35) -> ArrayMesh:
	var key := "%d_%d_%d" % [int(round(width * 100.0)), int(round(height * 100.0)), int(round(y_offset * 100.0))]
	if _cached_trimmed_hulls.has(key):
		return _cached_trimmed_hulls[key] as ArrayMesh

	# 8-vertex rounded octagon silhouette hull in normalized (u, v) where u in [0..1], v=0 top, v=1 bottom:
	# Trims ~34% empty corner pixels while holding a natural rounded crown silhouette from overhead flight!
	var ring_uvs: Array[Vector2] = [
		Vector2(0.24, 0.96), # 0: lower-left base
		Vector2(0.76, 0.96), # 1: lower-right base
		Vector2(0.97, 0.66), # 2: lower-right crown hip
		Vector2(0.97, 0.32), # 3: upper-right crown shoulder
		Vector2(0.74, 0.04), # 4: top-right crown crest
		Vector2(0.26, 0.04), # 5: top-left crown crest
		Vector2(0.03, 0.32), # 6: upper-left crown shoulder
		Vector2(0.03, 0.66), # 7: lower-left crown hip
	]
	var pts: Array[Vector3] = []
	for uv in ring_uvs:
		var px := (uv.x - 0.5) * width
		var py := y_offset + (1.0 - uv.y) * height
		pts.append(Vector3(px, py, 0.0))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Triangle fan from vertex 0 -> 6 triangles total, strictly convex
	for i in range(1, ring_uvs.size() - 1):
		for vi in [0, i, i + 1]:
			st.set_normal(Vector3(0.0, 0.0, 1.0))
			st.set_uv(ring_uvs[vi])
			st.set_color(Color.WHITE)
			st.add_vertex(pts[vi])

	var mesh := st.commit()
	_cached_trimmed_hulls[key] = mesh
	return mesh


## Builds a flight-safe 6-triangle Cross-Card (X-shape) + Horizontal Crown Cap shadow proxy mesh
## for SHADOW_CASTING_SETTING_SHADOWS_ONLY. Prevents tree shadows thinning into razor lines
## when viewed from high altitude or under near-noon sun angles!
## UV2.x = 0.0 on the 2 intersecting vertical cards; UV2.x = 1.0 on the horizontal crown cap.
static func get_cross_cap_shadow_proxy(width: float = 6.8, height: float = 8.6, y_offset: float = -0.35) -> ArrayMesh:
	var key := "%d_%d_%d" % [int(round(width * 100.0)), int(round(height * 100.0)), int(round(y_offset * 100.0))]
	if _cached_shadow_proxies.has(key):
		return _cached_shadow_proxies[key] as ArrayMesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var y0 := y_offset
	var y1 := y_offset + height

	# Card A (along X axis, rotated +45 deg) & Card B (orthogonal -45 deg) -> 4 triangles total
	for angle_deg in [45.0, -45.0]:
		var a := deg_to_rad(angle_deg)
		var rx := cos(a) * hw
		var rz := sin(a) * hw
		var p_bl := Vector3(-rx, y0, -rz)
		var p_br := Vector3(rx, y0, rz)
		var p_tr := Vector3(rx, y1, rz)
		var p_tl := Vector3(-rx, y1, -rz)
		for v in [
			[p_bl, Vector2(0.0, 1.0)], [p_br, Vector2(1.0, 1.0)], [p_tr, Vector2(1.0, 0.0)],
			[p_bl, Vector2(0.0, 1.0)], [p_tr, Vector2(1.0, 0.0)], [p_tl, Vector2(0.0, 0.0)],
		]:
			st.set_normal(Vector3(0.0, 1.0, 0.0))
			st.set_uv(v[1])
			st.set_uv2(Vector2(0.0, 0.0))
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])

	# Horizontal Crown Cap at 62% height (2 triangles) -> solid round shadow at noon & overhead flight!
	var cap_y := y0 + height * 0.62
	var cap_r := hw * 0.88
	var c0 := Vector3(-cap_r, cap_y, -cap_r)
	var c1 := Vector3(cap_r, cap_y, -cap_r)
	var c2 := Vector3(cap_r, cap_y, cap_r)
	var c3 := Vector3(-cap_r, cap_y, cap_r)
	for v in [
		[c0, Vector2(0.0, 0.0)], [c1, Vector2(1.0, 0.0)], [c2, Vector2(1.0, 1.0)],
		[c0, Vector2(0.0, 0.0)], [c2, Vector2(1.0, 1.0)], [c3, Vector2(0.0, 1.0)],
	]:
		st.set_normal(Vector3.UP)
		st.set_uv(v[1])
		st.set_uv2(Vector2(1.0, 0.0))
		st.set_color(Color.WHITE)
		st.add_vertex(v[0])

	var mesh := st.commit()
	_cached_shadow_proxies[key] = mesh
	return mesh


## Procedurally bakes a species-matched top-down dappled crown RGBA texture used by the
## horizontal shadow cap and overhead flyover impostor blend.
static func get_tree_top_crown_texture(species: String = "oak", tex_size: int = 128) -> ImageTexture:
	var key := "top_%s_%d" % [species, tex_size]
	if _cached_top_crown_tex.has(key):
		return _cached_top_crown_tex[key] as ImageTexture

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("top_crown_" + species)

	var leaf_dark := Color(0.11, 0.21, 0.08, 1.0)
	var leaf_light := Color(0.29, 0.42, 0.14, 1.0)
	var rad_scale := 0.40
	match species:
		"poplar":
			rad_scale = 0.26
			leaf_dark = Color(0.10, 0.20, 0.09, 1.0)
			leaf_light = Color(0.27, 0.40, 0.14, 1.0)
		"willow":
			rad_scale = 0.42
			leaf_dark = Color(0.13, 0.23, 0.10, 1.0)
			leaf_light = Color(0.31, 0.41, 0.16, 1.0)
		"birch":
			rad_scale = 0.34
			leaf_dark = Color(0.14, 0.25, 0.09, 1.0)
			leaf_light = Color(0.35, 0.47, 0.16, 1.0)

	var n_lobes := 15
	var lx_arr := PackedFloat32Array()
	var ly_arr := PackedFloat32Array()
	var inv_r_arr := PackedFloat32Array()
	lx_arr.resize(n_lobes)
	ly_arr.resize(n_lobes)
	inv_r_arr.resize(n_lobes)
	for li in range(14):
		var a := (float(li) / 14.0) * TAU + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.12, 0.68) * rad_scale
		lx_arr[li] = 0.5 + cos(a) * r
		ly_arr[li] = 0.5 + sin(a) * r
		inv_r_arr[li] = 1.0 / maxf(rng.randf_range(0.14, 0.22) * (rad_scale / 0.36), 0.01)
	lx_arr[14] = 0.5
	ly_arr[14] = 0.5
	inv_r_arr[14] = 1.0 / maxf(rad_scale * 0.72, 0.01)

	var buf := PackedByteArray()
	buf.resize(tex_size * tex_size * 4)
	var inv_sz := 1.0 / float(tex_size)
	var inv_rad := 1.0 / maxf(rad_scale, 0.05)
	var dr := leaf_light.r - leaf_dark.r
	var dg := leaf_light.g - leaf_dark.g
	var db := leaf_light.b - leaf_dark.b

	for py in range(tex_size):
		var v := (float(py) + 0.5) * inv_sz
		var cv34 := cos(v * 34.0) * 1.7
		var v41 := v * 41.0
		var v_lit := (0.5 - v) * 0.25
		var row_off := py * tex_size
		for px in range(tex_size):
			var u := (float(px) + 0.5) * inv_sz
			var dens := 0.0
			for li in range(n_lobes):
				var inv_r := inv_r_arr[li]
				var dx := (u - lx_arr[li]) * inv_r
				var dy := (v - ly_arr[li]) * inv_r
				var d2 := dx * dx + dy * dy
				if d2 < 1.0:
					var m := 1.0 - d2
					dens += m * m
			if dens < 0.08:
				continue
			var leaf_n := sin(u * 44.0 + cv34) * cos(v41 - sin(u * 31.0) * 1.5)
			var a := clampf((dens - 0.22 + leaf_n * 0.13) * 3.1, 0.0, 1.0)
			if a > 0.35:
				var du := u - 0.5
				var dv := v - 0.5
				var dist_c := sqrt(du * du + dv * dv) * inv_rad
				var lit := clampf(1.0 - dist_c * 0.45 + v_lit + leaf_n * 0.14, 0.0, 1.0)
				var p4 := (row_off + px) * 4
				buf[p4] = clampi(int((leaf_dark.r + dr * lit) * 255.0 + 0.5), 0, 255)
				buf[p4 + 1] = clampi(int((leaf_dark.g + dg * lit) * 255.0 + 0.5), 0, 255)
				buf[p4 + 2] = clampi(int((leaf_dark.b + db * lit) * 255.0 + 0.5), 0, 255)
				buf[p4 + 3] = clampi(int(a * 255.0 + 0.5), 0, 255)

	var img := Image.create_from_data(tex_size, tex_size, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cached_top_crown_tex[key] = tex
	return tex


## Procedurally bakes a crisp species-matched RGBA tree impostor / shadow silhouette ImageTexture.
## Works immediately for both SHADOWS_ONLY shadow impostors and LOD2 distant impostors.
static func get_tree_impostor_texture(species: String = "oak", tex_size: int = 128) -> ImageTexture:
	var key := "%s_%d" % [species, tex_size]
	if _cached_silhouette_tex.has(key):
		return _cached_silhouette_tex[key] as ImageTexture

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("impostor_" + species)

	# Species silhouette profile parameters (normalized in 0..1 image space, y=0 top, y=1 bottom)
	var trunk_w := 0.065
	var trunk_top := 0.58
	var crown_cy := 0.36
	var crown_rx := 0.36
	var crown_ry := 0.30
	var bark_col := Color(0.28, 0.22, 0.17, 1.0)
	var leaf_dark := Color(0.16, 0.28, 0.11, 1.0)
	var leaf_light := Color(0.42, 0.56, 0.22, 1.0)
	var lobe_count := 14

	match species:
		"poplar":
			trunk_w = 0.050
			trunk_top = 0.72
			crown_cy = 0.44
			crown_rx = 0.18
			crown_ry = 0.40
			leaf_dark = Color(0.15, 0.27, 0.12, 1.0)
			leaf_light = Color(0.38, 0.54, 0.21, 1.0)
			lobe_count = 12
		"willow":
			trunk_w = 0.072
			trunk_top = 0.62
			crown_cy = 0.44
			crown_rx = 0.40
			crown_ry = 0.34
			leaf_dark = Color(0.19, 0.30, 0.14, 1.0)
			leaf_light = Color(0.45, 0.55, 0.25, 1.0)
			lobe_count = 16
		"birch":
			trunk_w = 0.044
			trunk_top = 0.64
			crown_cy = 0.35
			crown_rx = 0.28
			crown_ry = 0.31
			bark_col = Color(0.76, 0.73, 0.68, 1.0)
			leaf_dark = Color(0.20, 0.34, 0.13, 1.0)
			leaf_light = Color(0.50, 0.64, 0.24, 1.0)
			lobe_count = 13

	# Pre-generate organic foliage lobes in typed packed arrays for fast inner loop
	var n_lobes := lobe_count + 1
	var lx_arr := PackedFloat32Array()
	var ly_arr := PackedFloat32Array()
	var inv_rx_arr := PackedFloat32Array()
	var inv_ry_arr := PackedFloat32Array()
	lx_arr.resize(n_lobes)
	ly_arr.resize(n_lobes)
	inv_rx_arr.resize(n_lobes)
	inv_ry_arr.resize(n_lobes)
	var aspect := crown_ry / maxf(crown_rx, 0.05)
	for li in range(lobe_count):
		var a := (float(li) / float(lobe_count)) * TAU + rng.randf_range(-0.22, 0.22)
		var r_frac := rng.randf_range(0.18, 0.72)
		lx_arr[li] = 0.5 + cos(a) * crown_rx * r_frac
		ly_arr[li] = crown_cy + sin(a) * crown_ry * r_frac
		var lr := maxf(rng.randf_range(0.12, 0.21) * (crown_rx / 0.34), 0.075)
		inv_rx_arr[li] = 1.0 / lr
		inv_ry_arr[li] = 1.0 / (lr * aspect)
	# Core crown mass
	var core_r := maxf(minf(crown_rx, crown_ry) * 0.78, 0.05)
	lx_arr[lobe_count] = 0.5
	ly_arr[lobe_count] = crown_cy
	inv_rx_arr[lobe_count] = 1.0 / core_r
	inv_ry_arr[lobe_count] = 1.0 / (core_r * aspect)

	var buf := PackedByteArray()
	buf.resize(tex_size * tex_size * 4)
	var inv_sz := 1.0 / float(tex_size)
	var inv_tw := 1.0 / maxf(trunk_w, 0.01)
	var inv_trunk_span := 1.0 / maxf(1.0 - trunk_top, 0.01)
	var inv_crown_h := 1.0 / maxf(crown_ry * 2.1, 0.1)
	var dr := leaf_light.r - leaf_dark.r
	var dg := leaf_light.g - leaf_dark.g
	var db := leaf_light.b - leaf_dark.b

	for py in range(tex_size):
		var v := (float(py) + 0.5) * inv_sz
		var sv31 := sin(v * 31.0) * 1.8
		var v43 := v * 43.0
		var v_top_lit := clampf(1.0 - (v - (crown_cy - crown_ry)) * inv_crown_h, 0.0, 1.0) * 0.72
		var in_trunk_y := (v >= trunk_top and v <= 0.99)
		var half_tw := 0.0
		if in_trunk_y:
			var ft := clampf((v - 0.80) * 5.0, 0.0, 1.0)
			var flare := 1.0 + ft * ft * 0.75
			half_tw = trunk_w * 0.5 * flare * lerpf(0.72, 1.0, (v - trunk_top) * inv_trunk_span)
		var row_off := py * tex_size
		for px in range(tex_size):
			var u := (float(px) + 0.5) * inv_sz
			var in_trunk := in_trunk_y and absf(u - 0.5) <= half_tw

			var density := 0.0
			for li in range(n_lobes):
				var dx := (u - lx_arr[li]) * inv_rx_arr[li]
				var dy := (v - ly_arr[li]) * inv_ry_arr[li]
				var d2 := dx * dx + dy * dy
				if d2 < 1.0:
					var m := 1.0 - d2
					density += m * m

			if density >= 0.06:
				var leaf_n := sin(u * 47.0 + sv31) * cos(v43 - cos(u * 29.0) * 1.6)
				var alpha_f := clampf((density - 0.20 + leaf_n * 0.14) * 3.2, 0.0, 1.0)
				if alpha_f > 0.35:
					var lit := clampf(v_top_lit + (0.5 - absf(u - 0.5)) * 0.35 + leaf_n * 0.12, 0.0, 1.0)
					var p4 := (row_off + px) * 4
					buf[p4] = clampi(int((leaf_dark.r + dr * lit) * 255.0 + 0.5), 0, 255)
					buf[p4 + 1] = clampi(int((leaf_dark.g + dg * lit) * 255.0 + 0.5), 0, 255)
					buf[p4 + 2] = clampi(int((leaf_dark.b + db * lit) * 255.0 + 0.5), 0, 255)
					buf[p4 + 3] = clampi(int(alpha_f * 255.0 + 0.5), 0, 255)
					continue
			if in_trunk:
				var shade := 0.78 + 0.22 * (1.0 - absf(u - 0.5) * inv_tw)
				var p4 := (row_off + px) * 4
				buf[p4] = clampi(int(bark_col.r * shade * 255.0 + 0.5), 0, 255)
				buf[p4 + 1] = clampi(int(bark_col.g * shade * 255.0 + 0.5), 0, 255)
				buf[p4 + 2] = clampi(int(bark_col.b * shade * 255.0 + 0.5), 0, 255)
				buf[p4 + 3] = 255

	var img := Image.create_from_data(tex_size, tex_size, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cached_silhouette_tex[key] = tex
	return tex


## Generates a procedural alpha-scissored leaf cluster texture for standalone fallback test scenes.
static func get_fallback_leaf_cluster_texture(tex_size: int = 128) -> ImageTexture:
	var key := "__fallback_leaf_card_%d" % tex_size
	if _cached_silhouette_tex.has(key):
		return _cached_silhouette_tex[key] as ImageTexture

	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 88421

	var leaves: Array = []
	for _i in range(28):
		var a := rng.randf_range(0.0, TAU)
		var r := sqrt(rng.randf()) * 0.36
		var cx := 0.5 + cos(a) * r
		var cy := 0.5 + sin(a) * r
		var rx := rng.randf_range(0.08, 0.15)
		var ry := rng.randf_range(0.06, 0.11)
		var rot := rng.randf_range(0.0, TAU)
		var shade := rng.randf_range(0.78, 1.12)
		leaves.append([cx, cy, rx, ry, cos(rot), sin(rot), shade])

	for py in range(tex_size):
		var v := (float(py) + 0.5) / float(tex_size)
		for px in range(tex_size):
			var u := (float(px) + 0.5) / float(tex_size)
			var best_a := 0.0
			var best_s := 1.0
			for lf in leaves:
				var dx := u - float(lf[0])
				var dy := v - float(lf[1])
				var ca := float(lf[4])
				var sa := float(lf[5])
				var lx := (dx * ca + dy * sa) / float(lf[2])
				var ly := (-dx * sa + dy * ca) / float(lf[3])
				var d := lx * lx + ly * ly
				if d < 1.0:
					var a := clampf((1.0 - d) * 3.0, 0.0, 1.0)
					if a > best_a:
						best_a = a
						best_s = float(lf[6]) * (0.86 + 0.14 * (1.0 - d))
			if best_a > 0.05:
				var c := Color(0.32 * best_s, 0.48 * best_s, 0.17 * best_s, best_a)
				img.set_pixel(px, py, c)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cached_silhouette_tex[key] = tex
	return tex


## Builds lightweight procedural tree LOD0 / LOD1 ArrayMeshes (bark + transferred-normal canopy)
## for fallback / standalone scenes when no Blender GLB tree assets are supplied.
static func build_fallback_tree_lods(seed_val: int = 101) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st_b0 := SurfaceTool.new()
	st_b0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l0 := SurfaceTool.new()
	st_l0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b1 := SurfaceTool.new()
	st_b1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l1 := SurfaceTool.new()
	st_l1.begin(Mesh.PRIMITIVE_TRIANGLES)

	var h_trunk := 3.2
	var r_base := 0.44
	var crown_center := Vector3(0.0, 5.1, 0.0)
	var crown_r := 3.3

	# Simple tapered cylinder trunk (LOD0 = 7 segs, LOD1 = 5 segs)
	_append_simple_trunk(st_b0, h_trunk, r_base, 7)
	_append_simple_trunk(st_b1, h_trunk + 0.8, r_base * 0.92, 5)

	# 5 main crown sub-clusters with transferred spherical/hemisphere canopy normals
	var cluster_centers := [
		Vector3(0.0, 5.6, 0.0),
		Vector3(1.8, 4.7, 0.9),
		Vector3(-1.7, 4.9, 1.1),
		Vector3(0.8, 4.6, -1.8),
		Vector3(-1.3, 4.5, -1.4),
	]
	for cc in cluster_centers:
		_append_transferred_leaf_cards(st_l0, cc, crown_center, crown_r, 1.85, 14, 1.75, rng)
		_append_transferred_leaf_cards(st_l1, cc, crown_center, crown_r, 2.20, 6, 2.45, rng)

	st_b0.generate_normals()
	st_b1.generate_normals()

	return {
		"lod0_bark": st_b0.commit(),
		"lod0_leaf": st_l0.commit(),
		"lod1_bark": st_b1.commit(),
		"lod1_leaf": st_l1.commit(),
		"impostor_width": 6.8,
		"impostor_height": 8.2,
		"trunk_radius": r_base,
		"trunk_height": h_trunk,
	}


# ---------------------------------------------------------------------------
# Private Blade & Foliage Primitives
# ---------------------------------------------------------------------------

static func _append_tapered_blade_5v(
	st: SurfaceTool,
	base_pos: Vector3,
	dir_xz: Vector2,
	width: float,
	height: float,
	bend: float,
	variant_id: int,
	petal_mask: float
) -> void:
	var dir := dir_xz.normalized()
	var perp := Vector3(-dir.y, 0.0, dir.x) # Cross-width normal axis stored in vertex NORMAL
	var fwd := Vector3(dir.x, 0.0, dir.y)
	var hw := width * 0.5
	var uv2 := Vector2(float(variant_id), petal_mask)

	var p0 := base_pos - perp * hw
	var p1 := base_pos + perp * hw
	var p2 := base_pos - perp * (hw * 0.58) + fwd * (bend * 0.38) + Vector3(0.0, height * 0.52, 0.0)
	var p3 := base_pos + perp * (hw * 0.58) + fwd * (bend * 0.38) + Vector3(0.0, height * 0.52, 0.0)
	var tip := base_pos + fwd * bend + Vector3(0.0, height, 0.0)

	var tris := [
		[p0, Vector2(0.0, 0.0)], [p1, Vector2(1.0, 0.0)], [p3, Vector2(1.0, 0.52)],
		[p0, Vector2(0.0, 0.0)], [p3, Vector2(1.0, 0.52)], [p2, Vector2(0.0, 0.52)],
		[p2, Vector2(0.0, 0.52)], [p3, Vector2(1.0, 0.52)], [tip, Vector2(0.5, 1.0)],
	]
	for v in tris:
		st.set_normal(perp)
		st.set_uv(v[1])
		st.set_uv2(uv2)
		st.set_color(Color.WHITE)
		st.add_vertex(v[0])


static func _append_curved_blade_7v(
	st: SurfaceTool,
	base_pos: Vector3,
	dir_xz: Vector2,
	width: float,
	height: float,
	bend: float,
	variant_id: int,
	petal_mask: float
) -> void:
	var dir := dir_xz.normalized()
	var perp := Vector3(-dir.y, 0.0, dir.x)
	var fwd := Vector3(dir.x, 0.0, dir.y)
	var hw := width * 0.5
	var uv2 := Vector2(float(variant_id), petal_mask)

	var p0 := base_pos - perp * hw
	var p1 := base_pos + perp * hw
	var p2 := base_pos - perp * (hw * 0.78) + fwd * (bend * 0.22) + Vector3(0.0, height * 0.35, 0.0)
	var p3 := base_pos + perp * (hw * 0.78) + fwd * (bend * 0.22) + Vector3(0.0, height * 0.35, 0.0)
	var p4 := base_pos - perp * (hw * 0.42) + fwd * (bend * 0.62) + Vector3(0.0, height * 0.72, 0.0)
	var p5 := base_pos + perp * (hw * 0.42) + fwd * (bend * 0.62) + Vector3(0.0, height * 0.72, 0.0)
	var tip := base_pos + fwd * bend + Vector3(0.0, height, 0.0)

	var tris := [
		[p0, Vector2(0.0, 0.0)], [p1, Vector2(1.0, 0.0)], [p3, Vector2(1.0, 0.35)],
		[p0, Vector2(0.0, 0.0)], [p3, Vector2(1.0, 0.35)], [p2, Vector2(0.0, 0.35)],
		[p2, Vector2(0.0, 0.35)], [p3, Vector2(1.0, 0.35)], [p5, Vector2(1.0, 0.72)],
		[p2, Vector2(0.0, 0.35)], [p5, Vector2(1.0, 0.72)], [p4, Vector2(0.0, 0.72)],
		[p4, Vector2(0.0, 0.72)], [p5, Vector2(1.0, 0.72)], [tip, Vector2(0.5, 1.0)],
	]
	for v in tris:
		st.set_normal(perp)
		st.set_uv(v[1])
		st.set_uv2(uv2)
		st.set_color(Color.WHITE)
		st.add_vertex(v[0])


static func _append_clover_sprig(
	st: SurfaceTool,
	base_pos: Vector3,
	stem_h: float,
	leaf_len: float,
	yaw_offset: float,
	variant_id: int
) -> void:
	# Short slender clover petiole stem
	_append_tapered_blade_5v(st, base_pos, Vector2(cos(yaw_offset), sin(yaw_offset)), 0.018, stem_h, 0.025, variant_id, 0.0)
	var top := base_pos + Vector3(cos(yaw_offset) * 0.02, stem_h, sin(yaw_offset) * 0.02)
	var uv2 := Vector2(float(variant_id), 0.0)

	# Three broad rounded-diamond clover leaflets at 120-degree intervals
	for li in range(3):
		var a := yaw_offset + (float(li) / 3.0) * TAU
		var dir := Vector3(cos(a), 0.18, sin(a)).normalized()
		var side := Vector3(-sin(a), 0.0, cos(a))
		var p_stem := top
		var p_l := top + dir * (leaf_len * 0.58) - side * (leaf_len * 0.44) + Vector3(0.0, 0.012, 0.0)
		var p_r := top + dir * (leaf_len * 0.58) + side * (leaf_len * 0.44) + Vector3(0.0, 0.012, 0.0)
		var p_tip := top + dir * leaf_len + Vector3(0.0, -0.008, 0.0)
		var tris := [
			[p_stem, Vector2(0.5, 0.55)], [p_l, Vector2(0.0, 0.80)], [p_tip, Vector2(0.5, 0.96)],
			[p_stem, Vector2(0.5, 0.55)], [p_tip, Vector2(0.5, 0.96)], [p_r, Vector2(1.0, 0.80)],
		]
		for v in tris:
			st.set_normal(side)
			st.set_uv(v[1])
			st.set_uv2(uv2)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])


static func _append_clover_bloom(st: SurfaceTool, center: Vector3, radius: float, variant_id: int) -> void:
	# Compact 3D tufted clover flower head (crossed diamond florets)
	var uv2 := Vector2(float(variant_id), 1.0)
	for i in range(3):
		var a := (float(i) / 3.0) * PI
		var side := Vector3(cos(a), 0.0, sin(a))
		var p_bot := center + Vector3(0.0, -radius * 0.65, 0.0)
		var p_top := center + Vector3(0.0, radius * 0.85, 0.0)
		var p_l := center - side * radius
		var p_r := center + side * radius
		for v in [
			[p_bot, Vector2(0.5, 0.72)], [p_l, Vector2(0.0, 0.88)], [p_top, Vector2(0.5, 1.0)],
			[p_bot, Vector2(0.5, 0.72)], [p_top, Vector2(0.5, 1.0)], [p_r, Vector2(1.0, 0.88)],
		]:
			st.set_normal(side)
			st.set_uv(v[1])
			st.set_uv2(uv2)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])


static func _append_wildflower_head(st: SurfaceTool, center: Vector3, radius: float, variant_id: int) -> void:
	var uv2_petal := Vector2(float(variant_id), 1.0)
	var uv2_center := Vector2(float(variant_id), 0.55)
	var petals := 6
	for i in range(petals):
		var a := (float(i) / float(petals)) * TAU
		var dir := Vector3(cos(a), 0.22, sin(a)).normalized()
		var side := Vector3(-sin(a), 0.0, cos(a))
		var p_base := center
		var p_l := center + dir * (radius * 0.58) - side * (radius * 0.33)
		var p_r := center + dir * (radius * 0.58) + side * (radius * 0.33)
		var p_tip := center + dir * radius + Vector3(0.0, radius * 0.12, 0.0)
		var tris := [
			[p_base, Vector2(0.5, 0.78)], [p_l, Vector2(0.0, 0.90)], [p_tip, Vector2(0.5, 1.0)],
			[p_base, Vector2(0.5, 0.78)], [p_tip, Vector2(0.5, 1.0)], [p_r, Vector2(1.0, 0.90)],
		]
		for v in tris:
			st.set_normal(side)
			st.set_uv(v[1])
			st.set_uv2(uv2_petal)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])
	# Warm golden pollen center disc raised slightly above the petal base
	var cr := radius * 0.28
	var c_top := center + Vector3(0.0, 0.022, 0.0)
	for i in range(4):
		var a0 := (float(i) / 4.0) * TAU
		var a1 := (float(i + 1) / 4.0) * TAU
		var q0 := center + Vector3(cos(a0) * cr, 0.008, sin(a0) * cr)
		var q1 := center + Vector3(cos(a1) * cr, 0.008, sin(a1) * cr)
		for v in [[c_top, Vector2(0.5, 0.95)], [q0, Vector2(0.2, 0.85)], [q1, Vector2(0.8, 0.85)]]:
			st.set_normal(Vector3(cos(a0), 0.0, sin(a0)))
			st.set_uv(v[1])
			st.set_uv2(uv2_center)
			st.set_color(Color.WHITE)
			st.add_vertex(v[0])


static func _append_simple_trunk(st: SurfaceTool, height: float, r_base: float, segs: int) -> void:
	var col_b := Color(0.32, 0.24, 0.18)
	var col_t := Color(0.46, 0.37, 0.28)
	var r_top := r_base * 0.42
	for s in range(segs):
		var a0 := (float(s) / float(segs)) * TAU
		var a1 := (float(s + 1) / float(segs)) * TAU
		var p0 := Vector3(cos(a0) * r_base, -0.35, sin(a0) * r_base)
		var p1 := Vector3(cos(a1) * r_base, -0.35, sin(a1) * r_base)
		var p2 := Vector3(cos(a1) * r_top, height, sin(a1) * r_top)
		var p3 := Vector3(cos(a0) * r_top, height, sin(a0) * r_top)
		for v in [[p0, col_b], [p1, col_b], [p2, col_t], [p0, col_b], [p2, col_t], [p3, col_t]]:
			st.set_color(v[1])
			st.add_vertex(v[0])


static func _append_transferred_leaf_cards(
	st: SurfaceTool,
	center: Vector3,
	crown_center: Vector3,
	crown_radius: float,
	cluster_radius: float,
	card_count: int,
	card_size: float,
	rng: RandomNumberGenerator
) -> void:
	var c_in := Color(0.52, 0.62, 0.42)
	var c_out := Color(0.96, 1.02, 0.78)
	for _i in range(card_count):
		var off := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 0.8), rng.randf_range(-1.0, 1.0))
		if off.length() > 1.0:
			off = off.normalized() * rng.randf_range(0.3, 1.0)
		var pos := center + off * cluster_radius
		var out_dir := (pos - crown_center).normalized()
		var nrm := (out_dir * 0.65 + Vector3.UP * 0.35).normalized()
		var lit_t := clampf((pos - crown_center).length() / maxf(crown_radius, 0.1) * 0.55 + ((pos.y - crown_center.y) / maxf(crown_radius, 0.1) * 0.5 + 0.5) * 0.45, 0.0, 1.0)
		var col := c_in.lerp(c_out, lit_t)

		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.75, 0.75))
		var hs := card_size * rng.randf_range(0.78, 1.22) * 0.5
		var p_bl := pos + basis * Vector3(-hs, -hs, 0.0)
		var p_br := pos + basis * Vector3(hs, -hs, 0.0)
		var p_tr := pos + basis * Vector3(hs, hs, 0.0)
		var p_tl := pos + basis * Vector3(-hs, hs, 0.0)

		for v in [
			[p_bl, Vector2(0.0, 1.0)], [p_br, Vector2(1.0, 1.0)], [p_tr, Vector2(1.0, 0.0)],
			[p_bl, Vector2(0.0, 1.0)], [p_tr, Vector2(1.0, 0.0)], [p_tl, Vector2(0.0, 0.0)],
		]:
			st.set_normal(nrm)
			st.set_color(col)
			st.set_uv(v[1])
			st.add_vertex(v[0])
