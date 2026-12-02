class_name HD2DFlemishDrawbridge
extends RefCounted

## Medieval Flemish Counterweighted Drawbridge ("Ophaalbrug") for outside-city canal crossings.
## - Stone abutments sit cleanly on the two canal banks (zero protrusion into the barge channel).
## - Tall timber portal frame ("hameipoort") with pivoting overhead balance beam ("balans") and chains.
## - Hinged oak road deck ("val") swings upward to 74 deg as the river barge approaches,
##   clearing the entire canal channel and mast with zero clipping.

const HD2DLib := preload("res://scripts/hd2d/HD2DStageBuilder.gd")
const Atlas := preload("res://scripts/world/WorldAtlasData.gd")
const RiverTravel := preload("res://scripts/systems/RiverTravelSystem.gd")

const TEX_STONE := "res://assets/hd2d/textures/tex_weir_stone.png"
const TEX_OAK := "res://assets/hd2d/textures/tex_oak_planks.png"
const TEX_TIMBER := "res://assets/hd2d/textures/tex_dark_timber.png"

static var _drawbridges: Array[Dictionary] = []


static func clear_registry() -> void:
	_drawbridges.clear()


static func build(
	parent: Node3D,
	center_2d: Vector2,
	span_px: float,
	road_width_px: float,
	deck_y: float,
	water_y: float,
	road_runs_east_west: bool
) -> Node3D:
	var root := Node3D.new()
	root.name = "FlemishDrawbridge3D"
	root.position = Atlas.global_2d_to_3d(center_2d, 0.0)
	# Local +Z is the bridge crossing direction (from hinge bank -Z to landing bank +Z)
	# Local X is the road width perpendicular to the crossing
	root.rotation.y = (PI * 0.5) if road_runs_east_west else 0.0
	parent.add_child(root)

	var span_m: float = span_px / Atlas.CANONICAL_PX_PER_M
	var width_m: float = road_width_px / Atlas.CANONICAL_PX_PER_M
	var half_s: float = span_m * 0.5
	var seabed_y: float = water_y - 0.72
	var abut_h: float = maxf(0.45, deck_y - seabed_y)

	# 1. Two solid ashlar stone bank abutments outside the clear canal span
	for sz: float in [-1.0, 1.0]:
		var abut := HD2DLib.make_textured_box(Vector3(width_m + 0.45, abut_h, 0.85), TEX_STONE, 0.78, 0.90, Color(0.84, 0.84, 0.82))
		abut.position = Vector3(0.0, seabed_y + abut_h * 0.5, sz * (half_s + 0.42))
		root.add_child(abut)

	# 2. Tall timber portal frame ("hameipoort") on the hinge bank (z = -half_s - 0.18)
	var portal_z: float = -half_s - 0.18
	var post_h: float = 3.85
	var half_w: float = width_m * 0.5 + 0.12
	for sx: float in [-half_w, half_w]:
		var post := HD2DLib.make_textured_box(Vector3(0.24, post_h, 0.24), TEX_TIMBER, 0.85, 0.88)
		post.position = Vector3(sx, deck_y + post_h * 0.5, portal_z)
		root.add_child(post)
		# Diagonal back-brace into abutment
		var brace := HD2DLib.make_textured_box(Vector3(0.16, 2.2, 0.16), TEX_TIMBER, 0.85, 0.88)
		brace.position = Vector3(sx, deck_y + 1.0, portal_z - 0.48)
		brace.rotation.x = 0.42
		root.add_child(brace)

	var lintel := HD2DLib.make_textured_box(Vector3(width_m + 0.56, 0.26, 0.26), TEX_TIMBER, 0.85, 0.88)
	lintel.position = Vector3(0.0, deck_y + post_h - 0.14, portal_z)
	root.add_child(lintel)

	# 3. Overhead counterweighted balance beam ("balans") pivoting at top of portal
	var beam_pivot := Node3D.new()
	beam_pivot.position = Vector3(0.0, deck_y + post_h + 0.05, portal_z)
	root.add_child(beam_pivot)
	var beam_fwd: float = minf(span_m * 0.65, 3.2)
	var beam_back: float = 2.0
	for sx: float in [-half_w, half_w]:
		var arm := HD2DLib.make_textured_box(Vector3(0.18, 0.22, beam_fwd + beam_back), TEX_OAK, 0.86, 0.86, Color(0.84, 0.72, 0.56))
		arm.position = Vector3(sx, 0.0, (beam_fwd - beam_back) * 0.5)
		beam_pivot.add_child(arm)
	# Heavy iron-banded timber counterweight box at the rear of the balance beam
	var cw := HD2DLib.make_textured_box(Vector3(width_m + 0.42, 0.46, 0.52), TEX_TIMBER, 0.88, 0.85, Color(0.55, 0.46, 0.36))
	cw.position = Vector3(0.0, -0.06, -beam_back)
	beam_pivot.add_child(cw)
	var front_bar := HD2DLib.make_textured_box(Vector3(width_m + 0.40, 0.16, 0.16), TEX_TIMBER, 0.86, 0.86)
	front_bar.position = Vector3(0.0, 0.0, beam_fwd)
	beam_pivot.add_child(front_bar)

	# 4. Hinged oak road deck ("val") pivoting at (0, deck_y, -half_s)
	var deck_pivot := Node3D.new()
	deck_pivot.position = Vector3(0.0, deck_y, -half_s)
	root.add_child(deck_pivot)
	var deck_slab := HD2DLib.make_textured_box(Vector3(width_m, 0.22, span_m + 0.08), TEX_OAK, 0.78, 0.88, Color(0.86, 0.76, 0.62))
	deck_slab.position = Vector3(0.0, -0.11, half_s)
	deck_pivot.add_child(deck_slab)
	# Side timber curbs / low railings on the hinged leaf
	for sx: float in [-(width_m * 0.5 - 0.10), (width_m * 0.5 - 0.10)]:
		var rail := HD2DLib.make_textured_box(Vector3(0.14, 0.42, span_m), TEX_TIMBER, 0.86, 0.86)
		rail.position = Vector3(sx, 0.21, half_s)
		deck_pivot.add_child(rail)

	_drawbridges.append({
		"root": root,
		"center_2d": center_2d,
		"deck_pivot": deck_pivot,
		"beam_pivot": beam_pivot,
		"cur_open": 0.0,
	})
	return root


static func sync_all(delta: float) -> void:
	var i := _drawbridges.size() - 1
	while i >= 0:
		var db: Dictionary = _drawbridges[i]
		var r = db.get("root")
		if not is_instance_valid(r):
			_drawbridges.remove_at(i)
			i -= 1
			continue
		var tgt: float = RiverTravel.get_drawbridge_open_amount(Vector2(db["center_2d"]))
		var cur: float = float(db.get("cur_open", 0.0))
		# Snap quickly if delta is large or audit just parked the barge; smooth lift during live play
		var spd: float = 1.0 if delta >= 0.5 else clampf(delta * 4.5, 0.0, 1.0)
		if tgt >= 0.99 and cur < 0.05 and RiverTravel.is_voyage_active() and float(RiverTravel.voyage.get("dist", 1.0)) <= 0.01:
			# Parked audit shot right at/near the drawbridge: snap open immediately
			cur = tgt
		else:
			cur = lerpf(cur, tgt, spd)
		db["cur_open"] = cur
		var dp: Node3D = db["deck_pivot"]
		var bp: Node3D = db["beam_pivot"]
		# Swing deck UPWARD (negative X rotation lifts +Z leaf up into +Y!)
		dp.rotation.x = -cur * deg_to_rad(74.0)
		bp.rotation.x = -cur * deg_to_rad(42.0)
		i -= 1
