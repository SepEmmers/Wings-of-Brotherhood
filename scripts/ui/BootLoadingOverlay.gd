class_name BootLoadingOverlay
extends CanvasLayer

## Animated obsidian-and-gold medieval boot loading screen shown immediately on
## startup instead of a grey screen while sprites, audio, and 3D diorama load.

var _canvas: _BootCanvas = null
var _target_progress: float = 0.04
var _display_progress: float = 0.0
var _status_text: String = "Awakening Port of Bruges..."
var _anim_t: float = 0.0
var _fading_out: bool = false
var _fade_alpha: float = 1.0
var _fade_dur: float = 0.55
var _crest_tex: Texture2D = null
var _title_font: Font = null
var _embers: Array[Dictionary] = []


class _BootCanvas extends Control:
	var owner_layer: BootLoadingOverlay = null

	func _draw() -> void:
		if owner_layer != null:
			owner_layer._draw_overlay(self)


func _ready() -> void:
	layer = 100
	name = "BootLoadingOverlay"
	_load_crest_and_font()
	_init_embers()

	_canvas = _BootCanvas.new()
	_canvas.owner_layer = self
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)


func _load_crest_and_font() -> void:
	var abs_p := ProjectSettings.globalize_path("res://assets/branding/app_icon.png")
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			_crest_tex = ImageTexture.create_from_image(img)
	if _crest_tex == null and ResourceLoader.exists("res://assets/branding/app_icon.png"):
		_crest_tex = load("res://assets/branding/app_icon.png") as Texture2D

	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Georgia", "Segoe UI", "Noto Sans", "Arial"])
	sf.multichannel_signed_distance_field = true
	_title_font = sf


func _init_embers() -> void:
	_embers.clear()
	for i in range(34):
		var fi := float(i)
		_embers.append({
			"x": fmod(fi * 0.6180339, 1.0),
			"phase": fmod(fi * 0.3719, 1.0),
			"speed": 0.055 + fmod(fi * 0.019, 0.075),
			"drift": (fmod(fi * 0.43, 1.0) - 0.5) * 28.0,
			"size": 1.6 + fmod(fi * 0.73, 2.2),
		})


func set_progress(target: float, status_text: String = "") -> void:
	_target_progress = clampf(target, _target_progress, 1.0)
	if not status_text.is_empty():
		_status_text = status_text
	if _canvas != null:
		_canvas.queue_redraw()


func set_preview_progress(progress: float, status_text: String = "Forging HD-2D Flanders Diorama...") -> void:
	_target_progress = clampf(progress, 0.0, 1.0)
	_display_progress = _target_progress
	_status_text = status_text
	_anim_t = 1.65
	if _canvas != null:
		_canvas.queue_redraw()


func fade_out_and_free(duration: float = 0.55) -> void:
	_target_progress = 1.0
	_display_progress = 1.0
	_fading_out = true
	_fade_dur = maxf(0.15, duration)
	if _canvas != null:
		_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_anim_t += delta
	_display_progress = move_toward(_display_progress, _target_progress, delta * 2.2)
	if _fading_out:
		_fade_alpha = move_toward(_fade_alpha, 0.0, delta / _fade_dur)
		if _fade_alpha <= 0.005:
			queue_free()
			return
	if _canvas != null:
		_canvas.modulate.a = _fade_alpha
		_canvas.queue_redraw()


func _draw_overlay(c: Control) -> void:
	var sz := c.size
	var w := sz.x if sz.x > 4.0 else 1280.0
	var h := sz.y if sz.y > 4.0 else 720.0
	var f: Font = _title_font if _title_font != null else ThemeDB.fallback_font

	# 1. Midnight obsidian backdrop + soft vertical twilight depth
	c.draw_rect(Rect2(0.0, 0.0, w, h), Color(0.047, 0.043, 0.071, 1.0))
	c.draw_rect(Rect2(0.0, h * 0.58, w, h * 0.42), Color(0.07, 0.055, 0.085, 0.45))

	# 2. Ornate double-gold corner filigree border matching boot_splash.png
	c.draw_rect(Rect2(18.0, 18.0, w - 36.0, h - 36.0), Color(0.55, 0.42, 0.19, 0.68), false, 2.0)
	c.draw_rect(Rect2(26.0, 26.0, w - 52.0, h - 52.0), Color(0.35, 0.27, 0.13, 0.50), false, 1.0)
	for cp: Vector2 in [Vector2(26.0, 26.0), Vector2(w - 26.0, 26.0), Vector2(26.0, h - 26.0), Vector2(w - 26.0, h - 26.0)]:
		c.draw_rect(Rect2(cp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.88, 0.68, 0.23, 0.92))

	# 3. Rising animated golden embers
	for e: Dictionary in _embers:
		var prog := fmod(float(e["phase"]) + _anim_t * float(e["speed"]), 1.0)
		var ex := float(e["x"]) * w + sin(_anim_t * 1.4 + float(e["phase"]) * TAU) * float(e["drift"])
		var ey := h - prog * (h * 0.86)
		var ea := sin(prog * PI) * (0.45 + 0.35 * sin(_anim_t * 4.2 + float(e["phase"]) * 12.0))
		c.draw_circle(Vector2(ex, ey), float(e["size"]), Color(0.98, 0.78, 0.32, clampf(ea, 0.05, 0.75)))

	var cx := w * 0.5
	var cy := h * 0.43
	var breath := 0.5 + 0.5 * sin(_anim_t * 2.4)

	# 4. Luminous golden halo & rotating heraldic compass rings behind crest
	c.draw_circle(Vector2(cx, cy), 124.0 + breath * 10.0, Color(0.86, 0.64, 0.22, 0.06 + breath * 0.04))
	c.draw_circle(Vector2(cx, cy), 96.0 + breath * 6.0, Color(0.94, 0.74, 0.28, 0.09 + breath * 0.05))

	_draw_rotating_ring(c, Vector2(cx, cy), 116.0, _anim_t * 0.32, 16, Color(0.84, 0.66, 0.26, 0.42))
	_draw_rotating_ring(c, Vector2(cx, cy), 104.0, -_anim_t * 0.48, 12, Color(0.24, 0.64, 0.56, 0.48))

	# 5. Brotherhood Medallion Crest
	if _crest_tex != null:
		var crest_sz := 184.0 + breath * 4.0
		var cr_rect := Rect2(Vector2(cx - crest_sz * 0.5, cy - crest_sz * 0.5), Vector2(crest_sz, crest_sz))
		c.draw_texture_rect(_crest_tex, cr_rect, false)

	# 6. Engraved Title + Subtitle
	var title_txt := "WINGS OF THE BROTHERHOOD"
	var sub_txt := "FLANDERS  ·  BRABANT  ·  THE GOLDEN PROPHECY"
	var tsz := f.get_string_size(title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
	var tx := cx - tsz.x * 0.5
	var ty := cy + 144.0
	c.draw_string(f, Vector2(tx + 2.0, ty + 3.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.02, 0.02, 0.04, 0.92))
	c.draw_string(f, Vector2(tx, ty), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.99, 0.88, 0.49))

	var ssz := f.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	c.draw_string(f, Vector2(cx - ssz.x * 0.5, ty + 26.0), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.84, 0.81, 0.72, 0.86))

	# 7. Carved-Gold Loading Progress Bar
	var bar_w := minf(460.0, w * 0.56)
	var bar_h := 10.0
	var bar_x := cx - bar_w * 0.5
	var bar_y := ty + 62.0
	var bar_rect := Rect2(bar_x, bar_y, bar_w, bar_h)
	c.draw_rect(bar_rect.grow(3.0), Color(0.08, 0.06, 0.09, 0.95))
	c.draw_rect(bar_rect.grow(3.0), Color(0.72, 0.56, 0.24, 0.88), false, 1.5)
	c.draw_rect(bar_rect, Color(0.14, 0.12, 0.16, 0.95))

	var fill_w := bar_w * clampf(_display_progress, 0.0, 1.0)
	if fill_w > 2.0:
		var fill_rect := Rect2(bar_x, bar_y, fill_w, bar_h)
		c.draw_rect(fill_rect, Color(0.88, 0.68, 0.22, 0.96))
		c.draw_rect(Rect2(bar_x, bar_y + 1.0, fill_w, 3.0), Color(1.0, 0.92, 0.56, 0.85))
		# Glowing ember spark at leading edge
		var tip := Vector2(bar_x + fill_w, bar_y + bar_h * 0.5)
		c.draw_circle(tip, 6.5, Color(1.0, 0.84, 0.34, 0.42))
		c.draw_circle(tip, 2.8, Color(1.0, 0.96, 0.78, 0.98))

	# 8. Status & Percentage Readout
	var pct := int(roundf(_display_progress * 100.0))
	var st_line := "%s  (%d%%)" % [_status_text, pct]
	var lsz := f.get_string_size(st_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	c.draw_string(f, Vector2(cx - lsz.x * 0.5, bar_y + 32.0), st_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.88, 0.82, 0.64, 0.90))


func _draw_rotating_ring(c: Control, center: Vector2, rad: float, base_ang: float, notches: int, col: Color) -> void:
	c.draw_arc(center, rad, 0.0, TAU, 48, Color(col.r, col.g, col.b, col.a * 0.55), 1.2)
	for i in range(notches):
		var a := base_ang + float(i) * (TAU / float(notches))
		var p0 := center + Vector2(cos(a), sin(a)) * (rad - 4.0)
		var p1 := center + Vector2(cos(a), sin(a)) * (rad + 4.0)
		c.draw_line(p0, p1, col, 1.5)
