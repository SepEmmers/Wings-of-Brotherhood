extends Control

## Medieval Rope & Knot Radial Selector Wheel (GTA / RDR2 style).
## Hold [4] (or physical bottom-left [Z] key — never collides with AZERTY Move Forward!) to open,
## move mouse toward any knot slice, and release to equip cleanly.

signal knot_selected(knot_index: int, knot_id: String, knot_name: String)

const KnotCatalogScript := preload("res://scripts/data/KnotCatalog.gd")

const OUTER_RADIUS := 138.0
const INNER_RADIUS := 42.0

var active: bool = false
var hovered_idx: int = -1
var _cursor_vec: Vector2 = Vector2.ZERO
var _font: Font = null


func _ready() -> void:
	name = "KnotRadialWheel3D"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func setup(ui_font: Font) -> void:
	_font = ui_font


func open_wheel() -> void:
	active = true
	visible = true
	_cursor_vec = Vector2.ZERO
	hovered_idx = clampi(GameState.active_knot_index, 0, KnotCatalogScript.KNOT_ORDER.size() - 1)
	queue_redraw()


func close_and_commit() -> Dictionary:
	if not active:
		return {}
	active = false
	visible = false
	var order := KnotCatalogScript.KNOT_ORDER
	var idx := clampi(hovered_idx if hovered_idx >= 0 else GameState.active_knot_index, 0, order.size() - 1)
	var kid: String = order[idx]
	GameState.active_knot_index = idx
	GameState.equipped_knot = kid
	var kdata: Dictionary = KnotCatalogScript.KNOT_DATA.get(kid, {})
	var kname := str(kdata.get("name", kid))
	GameState.emit_signal("knot_changed", kid)
	if SoundManager != null and SoundManager.has_method("play_blip"):
		SoundManager.play_blip(1.35)
	knot_selected.emit(idx, kid, kname)
	return {"index": idx, "id": kid, "name": kname}


func handle_mouse_motion(rel: Vector2) -> void:
	if not active:
		return
	_cursor_vec += rel * 0.85
	if _cursor_vec.length() > OUTER_RADIUS:
		_cursor_vec = _cursor_vec.normalized() * OUTER_RADIUS
	if _cursor_vec.length() >= 18.0:
		var order := KnotCatalogScript.KNOT_ORDER
		var count := order.size()
		# Slice 0 centered at TOP (-PI/2), advancing clockwise
		var ang := fposmod(atan2(_cursor_vec.y, _cursor_vec.x) + PI * 0.5 + (PI / float(count)), TAU)
		hovered_idx = int(floor(ang / (TAU / float(count)))) % count
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	var center := size * 0.5
	var order := KnotCatalogScript.KNOT_ORDER
	var count := order.size()
	if count <= 0:
		return

	# Subtle dark backdrop ring
	draw_circle(center, OUTER_RADIUS + 8.0, Color(0.05, 0.04, 0.06, 0.72))

	var slice_ang := TAU / float(count)
	for i in range(count):
		var a0 := -PI * 0.5 + float(i) * slice_ang - slice_ang * 0.5
		var a1 := a0 + slice_ang
		var is_hov := (i == hovered_idx)
		var is_eq := (i == GameState.active_knot_index)
		var fill_col := Color(0.26, 0.20, 0.12, 0.94) if is_hov else (Color(0.16, 0.14, 0.12, 0.88) if is_eq else Color(0.10, 0.09, 0.12, 0.84))
		var rim_col := Color(0.98, 0.82, 0.42, 1.0) if is_hov else (Color(0.68, 0.58, 0.34, 0.90) if is_eq else Color(0.42, 0.36, 0.28, 0.75))

		_draw_annular_slice(center, INNER_RADIUS + 3.0, OUTER_RADIUS - 2.0, a0 + 0.03, a1 - 0.03, fill_col, rim_col)

		var amid := 0.5 * (a0 + a1)
		var r_mid := (INNER_RADIUS + OUTER_RADIUS) * 0.54
		var lpos := center + Vector2(cos(amid), sin(amid)) * r_mid
		var kid: String = order[i]
		var kdata: Dictionary = KnotCatalogScript.KNOT_DATA.get(kid, {})
		var kname := str(kdata.get("name", kid))
		var fnt := _font if _font != null else ThemeDB.fallback_font
		if fnt != null:
			var tsz := fnt.get_string_size(kname, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			draw_string(fnt, lpos - Vector2(tsz.x * 0.5, -4.0), kname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.94, 0.74) if is_hov else Color(0.86, 0.82, 0.74))

	# Center hub + pointer dot
	draw_circle(center, INNER_RADIUS, Color(0.08, 0.07, 0.09, 0.94))
	draw_arc(center, INNER_RADIUS, 0.0, TAU, 28, Color(0.84, 0.68, 0.36, 0.92), 2.0, true)
	var fnt_c := _font if _font != null else ThemeDB.fallback_font
	if fnt_c != null:
		var lbl := "KNOTS"
		var tsz := fnt_c.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
		draw_string(fnt_c, center - Vector2(tsz.x * 0.5, -4.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.82, 0.48))

	if _cursor_vec.length() > 4.0:
		var tip := center + _cursor_vec.normalized() * minf(_cursor_vec.length(), INNER_RADIUS - 4.0)
		draw_circle(tip, 4.5, Color(1.0, 0.86, 0.42, 0.95))


func _draw_annular_slice(center: Vector2, r_in: float, r_out: float, a0: float, a1: float, fill_col: Color, rim_col: Color) -> void:
	var steps := 14
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var a := lerpf(a0, a1, float(i) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * r_out)
	for i in range(steps, -1, -1):
		var a := lerpf(a0, a1, float(i) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * r_in)
	draw_colored_polygon(pts, fill_col)
	draw_arc(center, r_out, a0, a1, steps, rim_col, 2.0, true)
